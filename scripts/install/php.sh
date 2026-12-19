#!/usr/bin/env bash
set -euo pipefail

SERVICE="$1"
shift

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
cd "$PROJECT_ROOT"

. "$SCRIPT_DIR/../lib/validate.sh"
. "$SCRIPT_DIR/../lib/prompt.sh"
validate_interactive

php_version=""
mode=""
server=""
domain=""
tls=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --php=*) php_version="${1#*=}" ;;
    --mode=*) mode="${1#*=}" ;;
    --server=*) server="${1#*=}" ;;
    --domain=*) domain="${1#*=}" ;;
    --tls) tls=1 ;;
    *)
      echo "Error: unknown option: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ -z "$php_version" ]; then
  if interactive_enabled; then
    php_version="$(prompt_value "PHP version" "8.3")"
  fi
  php_version="${php_version:-8.3}"
fi
if [[ ! "$php_version" =~ ^[0-9]+\.[0-9]+$ ]]; then
  echo "Error: invalid PHP version: $php_version" >&2
  exit 1
fi

if [ -z "$mode" ]; then
  if interactive_enabled; then
    mode="$(prompt_value "Mode (cli|fpm)" "cli")"
  fi
  mode="${mode:-cli}"
fi
case "$mode" in
  cli|fpm) ;;
  *) echo "Error: invalid mode: $mode (expected cli or fpm)" >&2; exit 1 ;;
esac

if [ -z "$server" ]; then
  if interactive_enabled; then
    server="$(prompt_value "Server (caddy|traefik|nginx)" "caddy")"
  fi
  server="${server:-caddy}"
fi
case "$server" in
  caddy|traefik|nginx) ;;
  *) echo "Error: invalid server: $server (expected caddy, traefik or nginx)" >&2; exit 1 ;;
esac

if [ "$mode" = "fpm" ] && [ "$server" = "traefik" ]; then
  echo "Error: fpm mode requires --server=caddy or nginx (Traefik does not proxy FastCGI)" >&2
  exit 1
fi

if [ -z "$domain" ]; then
  default_domain="$(default_domain_for "$SERVICE" "$PROJECT_ROOT")"
  if interactive_enabled; then
    domain="$(prompt_value "Domain" "$default_domain")"
  fi
  domain="${domain:-$default_domain}"
fi
validate_domain "$domain"

APP_BASE="${APP_CODE_PATH_HOST:-../www}"
if [[ "$APP_BASE" != /* ]]; then
  APP_BASE="$PROJECT_ROOT/$APP_BASE"
fi
REPO_DIR="$APP_BASE/$SERVICE"

if [ ! -d "$REPO_DIR" ]; then
  echo "Error: repository not found: $REPO_DIR" >&2
  exit 1
fi

if [ ! -f "$REPO_DIR/artisan" ]; then
  echo "Error: $REPO_DIR does not look like a Laravel app (missing artisan)" >&2
  exit 1
fi

if [ ! -f "$REPO_DIR/composer.json" ]; then
  echo "Error: $REPO_DIR does not look like a Laravel app (missing composer.json)" >&2
  exit 1
fi

if [ -f "compose.$SERVICE.yml" ]; then
  echo "Error: compose.$SERVICE.yml already exists" >&2
  exit 1
fi

DOMAIN=$(bash scripts/generate/app-compose.sh "$SERVICE" php "laravel.$mode" "$php_version" "$domain")

if [ "$mode" = "fpm" ]; then
  PORT=9000
  CADDY_STUB="stubs/proxy/caddy/php-fpm.conf.stub"
  CADDY_TLS_STUB="stubs/proxy/caddy/php-fpm-tls.conf.stub"
  NGINX_STUB="stubs/proxy/nginx/php-fpm.conf.stub"
  NGINX_TLS_STUB="stubs/proxy/nginx/php-fpm-tls.conf.stub"
else
  PORT=8000
  CADDY_STUB="stubs/proxy/caddy/reverse-proxy.conf.stub"
  CADDY_TLS_STUB="stubs/proxy/caddy/reverse-proxy-tls.conf.stub"
  NGINX_STUB="stubs/proxy/nginx/reverse-proxy.conf.stub"
  NGINX_TLS_STUB="stubs/proxy/nginx/reverse-proxy-tls.conf.stub"
fi

case "$server" in
  traefik)
    if [ "$tls" -eq 1 ]; then
      TRAEFIK_STUB="stubs/proxy/traefik/reverse-proxy-tls.yml.stub"
    else
      TRAEFIK_STUB="stubs/proxy/traefik/reverse-proxy.yml.stub"
    fi
    bash scripts/generate/traefik-config.sh "$SERVICE" "$DOMAIN" "$PORT" "$TRAEFIK_STUB"
    echo "Config: proxy/traefik/dynamic/$SERVICE.yml"
    ;;
  nginx)
    nginx_args=("$SERVICE" "--php=$php_version" "--mode=$mode" "--domain=$DOMAIN")
    if [ "$tls" -eq 1 ]; then
      nginx_args+=("--tls")
    fi
    exec bash scripts/install/nginx.sh "${nginx_args[@]}"
    ;;
  *)
    if [ "$tls" -eq 1 ]; then
      CADDY_STUB="$CADDY_TLS_STUB"
    fi
    bash scripts/generate/caddy-site.sh "$SERVICE" "$DOMAIN" "$CADDY_STUB"
    echo "Config: proxy/caddy/sites/$SERVICE.conf"
    ;;
esac
bash scripts/hosts/add.sh "$DOMAIN" "$SERVICE"

echo "Created compose.$SERVICE.yml"
echo "Start: just up -d $server $SERVICE"
