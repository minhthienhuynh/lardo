#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Error: service name is required" >&2
  exit 1
fi
SERVICE="$1"
shift

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
cd "$PROJECT_ROOT"

. "$SCRIPT_DIR/../lib/validate.sh"
. "$SCRIPT_DIR/../lib/prompt.sh"
validate_service_name "$SERVICE"
validate_interactive

php_version=""
mode=""
domain=""
tls=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --php=*) php_version="${1#*=}" ;;
    --mode=*) mode="${1#*=}" ;;
    --domain=*) domain="${1#*=}" ;;
    --tls) tls=1 ;;
    *)
      echo "Error: unknown option: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ -n "$php_version" ] && [[ ! "$php_version" =~ ^[0-9]+\.[0-9]+$ ]]; then
  echo "Error: invalid PHP version: $php_version" >&2
  exit 1
fi

if [ -z "$mode" ]; then
  mode="cli"
fi
case "$mode" in
  cli|fpm) ;;
  *) echo "Error: invalid mode: $mode (expected cli or fpm)" >&2; exit 1 ;;
esac

if [ -z "$domain" ]; then
  domain="$(default_domain_for "$SERVICE" "$PROJECT_ROOT")"
fi
validate_domain "$domain"

if [ "$mode" = "fpm" ]; then
  PORT=9000
  STUB="stubs/proxy/nginx/php-fpm.conf.stub"
  TLS_STUB="stubs/proxy/nginx/php-fpm-tls.conf.stub"
else
  PORT=8000
  STUB="stubs/proxy/nginx/reverse-proxy.conf.stub"
  TLS_STUB="stubs/proxy/nginx/reverse-proxy-tls.conf.stub"
fi

if [ "$tls" -eq 1 ]; then
  STUB="$TLS_STUB"
  if [ ! -f "proxy/nginx/certs/$domain.crt" ] || [ ! -f "proxy/nginx/certs/$domain.key" ]; then
    bash scripts/certs/generate.sh "$domain" --target nginx --force >/dev/null
  fi
fi

bash scripts/generate/nginx-site.sh "$SERVICE" "$domain" "$PORT" "$STUB"
bash scripts/hosts/add.sh "$domain" "$SERVICE"

echo "Created compose.$SERVICE.yml"
echo "Config: proxy/nginx/sites/$SERVICE.conf"
echo "Start: just up -d nginx $SERVICE"
