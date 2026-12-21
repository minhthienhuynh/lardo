#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
cd "$PROJECT_ROOT"

. "$SCRIPT_DIR/../lib/validate.sh"
. "$SCRIPT_DIR/../lib/tls-config.sh"

usage() {
  cat <<'EOF'
Usage: scripts/certs/remove.sh <domain> [--target nginx|traefik|both] [--out <dir>]

Remove a TLS certificate and key for a local development domain.

Options:
  --target <name>  nginx (default), traefik, or both
  --out <dir>      Cert directory (default: proxy/<target>/certs)
  -h, --help       Show this help

For traefik, rewrites proxy/traefik/dynamic/tls.yml from the remaining certs.
Missing certificates are reported and the script exits 0.
EOF
}

domain=""
target="nginx"
out_dir=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --target) [ "$#" -ge 2 ] || { echo "Error: --target requires a value" >&2; exit 1; }; target="$2"; shift ;;
    --target=*) target="${1#*=}" ;;
    --out) [ "$#" -ge 2 ] || { echo "Error: --out requires a value" >&2; exit 1; }; out_dir="$2"; shift ;;
    --out=*) out_dir="${1#*=}" ;;
    -*) echo "Error: unknown option: $1" >&2; exit 1 ;;
    *)
      if [ -n "$domain" ]; then echo "Error: unexpected argument: $1" >&2; exit 1; fi
      domain="$1"
      ;;
  esac
  shift
done

[ -n "$domain" ] || { echo "Error: domain is required" >&2; usage >&2; exit 1; }
base_domain="${domain#\*.}"
validate_domain "$base_domain"

case "$target" in
  nginx|traefik|both) ;;
  *) echo "Error: invalid target: $target (expected nginx, traefik or both)" >&2; exit 1 ;;
esac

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

removed_any=0
for dir in "${dirs[@]}"; do
  crt_path="$dir/$cert_name"
  key_path="$dir/$key_name"
  if [ -f "$crt_path" ] || [ -f "$key_path" ]; then
    rm -f "$crt_path" "$key_path"
    echo "Removed $dir/$cert_name and $dir/$key_name"
    removed_any=1
  else
    echo "Certificate not found for $domain in $dir"
  fi
done

if [ -n "$traefik_dir" ]; then
  if [ "$traefik_dir" = "proxy/traefik/certs" ]; then
    write_traefik_tls_yml "$traefik_dir" "proxy/traefik/dynamic/tls.yml"
    echo "Traefik: updated proxy/traefik/dynamic/tls.yml"
  else
    echo "Traefik: cert directory $traefik_dir is not the compose mount proxy/traefik/certs; skipping tls.yml" >&2
  fi
fi

if [ "$removed_any" -eq 0 ]; then
  exit 0
fi
