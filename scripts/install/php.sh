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
tls=0
no_cert=0
force=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --php=*) php_version="${1#*=}" ;;
    --mode=*) mode="${1#*=}" ;;
    --server=*) server="${1#*=}" ;;
    --domain=*) domain="${1#*=}" ;;
    --tls) tls=1 ;;
    --no-cert) no_cert=1 ;;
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
validate_runtime_version "PHP" "$php_version"

if [ -z "$mode" ]; then
  if interactive_enabled; then
    mode="$(prompt_value "Mode (cli|fpm)" "cli")"
  fi
  mode="${mode:-cli}"
fi

server="$(resolve_server "$server")"
validate_proxy_options "$mode" "$server" "$tls" "$no_cert"

domain="$(resolve_domain "$SERVICE" "$PROJECT_ROOT" "$domain")"

REPO_DIR="$(resolve_repo_dir "$SERVICE" "$PROJECT_ROOT")"
require_repo_dir "$REPO_DIR"
require_repo_file "$REPO_DIR" "Laravel" "artisan"
require_repo_file "$REPO_DIR" "Laravel" "composer.json"

install_app "$SERVICE" php "laravel.$mode" "$php_version" "$mode" "$server" "$domain" "$tls" "$no_cert" "$force"
