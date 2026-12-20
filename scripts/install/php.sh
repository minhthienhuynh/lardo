#!/usr/bin/env bash
set -euo pipefail

SERVICE="$1"
shift

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
cd "$PROJECT_ROOT"

. "$SCRIPT_DIR/../lib/validate.sh"
. "$SCRIPT_DIR/../lib/prompt.sh"
. "$SCRIPT_DIR/../lib/install-common.sh"
validate_interactive

php_version=""
mode=""
server=""
domain=""
force=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --php=*) php_version="${1#*=}" ;;
    --mode=*) mode="${1#*=}" ;;
    --server=*) server="${1#*=}" ;;
    --domain=*) domain="${1#*=}" ;;
    --force) force=1 ;;
    *)
      echo "Error: unknown option: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ -z "$php_version" ]; then
  if interactive_enabled; then
    php_version="$(prompt_value "PHP version" "8.5")"
  fi
  php_version="${php_version:-8.5}"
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

if [ -z "$server" ]; then
  if interactive_enabled; then
    server="$(prompt_value "Server (caddy|traefik|nginx)" "caddy")"
  fi
  server="${server:-caddy}"
fi

validate_proxy_options "$mode" "$server"

domain="$(resolve_domain "$SERVICE" "$PROJECT_ROOT" "$domain")"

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

ensure_not_exists "compose.$SERVICE.yml" "$force"
ensure_not_exists "$(proxy_config_path "$server" "$SERVICE")" "$force"

DOMAIN=$(bash scripts/generate/app-compose.sh "$SERVICE" php "laravel.$mode" "$php_version" "$domain" "$force")

apply_proxy_config "$server" "$SERVICE" "$DOMAIN" "$mode" "$force"

echo "Created compose.$SERVICE.yml"
echo "Start: just up -d $server $SERVICE"
