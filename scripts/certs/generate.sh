#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
cd "$PROJECT_ROOT"

. "$SCRIPT_DIR/../lib/validate.sh"

usage() {
  cat <<'EOF'
Usage: scripts/certs/generate.sh <domain> [--target nginx|traefik|both] [--out <dir>] [--days <n>] [--force]

Generate a TLS certificate and key for a local development domain.

Options:
  --target <name>  nginx (default), traefik, or both
  --out <dir>      Cert output directory (default: proxy/<target>/certs)
  --days <n>       Validity in days for openssl fallback (default: 365)
  --force          Overwrite existing cert/key files
  -h, --help       Show this help

Uses mkcert when available (locally trusted), otherwise falls back to a
self-signed openssl certificate. For traefik, also writes
proxy/traefik/dynamic/tls.yml listing all certificates in the certs directory.
EOF
}

domain=""
target="nginx"
out_dir=""
days=365
force=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --target)
      [ "$#" -ge 2 ] || { echo "Error: --target requires a value" >&2; exit 1; }
      target="$2"
      shift
      ;;
    --target=*) target="${1#*=}" ;;
    --out)
      [ "$#" -ge 2 ] || { echo "Error: --out requires a value" >&2; exit 1; }
      out_dir="$2"
      shift
      ;;
    --out=*) out_dir="${1#*=}" ;;
    --days)
      [ "$#" -ge 2 ] || { echo "Error: --days requires a value" >&2; exit 1; }
      days="$2"
      shift
      ;;
    --days=*) days="${1#*=}" ;;
    --force) force=1 ;;
    -*)
      echo "Error: unknown option: $1" >&2
      exit 1
      ;;
    *)
      if [ -n "$domain" ]; then
        echo "Error: unexpected argument: $1" >&2
        exit 1
      fi
      domain="$1"
      ;;
  esac
  shift
done

[ -n "$domain" ] || { echo "Error: domain is required" >&2; usage >&2; exit 1; }

# Accept a plain domain or a wildcard like *.example.test
base_domain="${domain#\*.}"
validate_domain "$base_domain"

case "$target" in
  nginx|traefik|both) ;;
  *) echo "Error: invalid target: $target (expected nginx, traefik or both)" >&2; exit 1 ;;
esac

if [[ ! "$days" =~ ^[0-9]+$ ]] || [ "$days" -le 0 ]; then
  echo "Error: invalid days: $days" >&2
  exit 1
fi

safe_name="${domain//\*./wildcard.}"
safe_name="${safe_name//\*/wildcard}"
cert_name="$safe_name.crt"
key_name="$safe_name.key"

nginx_dir=""
traefik_dir=""
case "$target" in
  nginx) nginx_dir="${out_dir:-proxy/nginx/certs}" ;;
  traefik) traefik_dir="${out_dir:-proxy/traefik/certs}" ;;
  both)
    if [ -n "$out_dir" ]; then
      nginx_dir="$out_dir"
      traefik_dir="$out_dir"
    else
      nginx_dir="proxy/nginx/certs"
      traefik_dir="proxy/traefik/certs"
    fi
    ;;
esac

dirs=()
[ -n "$nginx_dir" ] && dirs+=("$nginx_dir")
if [ -n "$traefik_dir" ] && [ "$traefik_dir" != "$nginx_dir" ]; then
  dirs+=("$traefik_dir")
fi

if [ "$force" -eq 0 ]; then
  for dir in "${dirs[@]}"; do
    if [ -f "$dir/$cert_name" ] || [ -f "$dir/$key_name" ]; then
      echo "Error: certificate already exists in $dir (use --force to overwrite)" >&2
      exit 1
    fi
  done
fi

for dir in "${dirs[@]}"; do
  mkdir -p "$dir"
done

primary_dir="${dirs[0]}"
cert_file="$primary_dir/$cert_name"
key_file="$primary_dir/$key_name"

if command -v mkcert >/dev/null 2>&1; then
  mkcert -cert-file "$cert_file" -key-file "$key_file" "$domain"
  echo "Generated locally-trusted certificate with mkcert:"
else
  san="DNS:$domain"
  if [[ "$domain" != \*.* ]]; then
    san="$san,DNS:*.$domain"
  fi
  openssl req -x509 -nodes -days "$days" -newkey rsa:2048 \
    -keyout "$key_file" -out "$cert_file" \
    -subj "/CN=$domain" \
    -addext "subjectAltName=$san" >/dev/null 2>&1
  echo "Generated self-signed certificate with openssl:"
fi

chmod 600 "$key_file"
chmod 644 "$cert_file"

for dir in "${dirs[@]:1}"; do
  cp "$cert_file" "$dir/$cert_name"
  cp "$key_file" "$dir/$key_name"
  chmod 644 "$dir/$cert_name"
  chmod 600 "$dir/$key_name"
done

echo "  cert: $cert_file"
echo "  key:  $key_file"

if [ -n "$nginx_dir" ]; then
  echo "Nginx: ssl_certificate /etc/nginx/certs/$cert_name;"
  echo "       ssl_certificate_key /etc/nginx/certs/$key_name;"
fi

if [ -n "$traefik_dir" ]; then
  tls_file="proxy/traefik/dynamic/tls.yml"
  mkdir -p "$(dirname "$tls_file")"
  {
    echo "tls:"
    echo "  certificates:"
    for crt in "$traefik_dir"/*.crt; do
      [ -f "$crt" ] || continue
      base="$(basename "$crt" .crt)"
      [ -f "$traefik_dir/$base.key" ] || continue
      echo "    - certFile: /certs/$base.crt"
      echo "      keyFile: /certs/$base.key"
    done
  } > "$tls_file"
  echo "Traefik: wrote $tls_file (mount $traefik_dir at /certs)"
fi
