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

go_version=""
server=""
domain=""
tls=0
no_cert=0
force=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --go=*) go_version="${1#*=}" ;;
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

if [ -z "$go_version" ]; then
  if interactive_enabled; then
    go_version="$(prompt_value "Go version" "1.27")"
  fi
  go_version="${go_version:-1.27}"
fi
validate_runtime_version "Go" "$go_version"

if [ ! -f "runtimes/go/$go_version/Dockerfile" ]; then
  echo "Error: Go runtime not found: runtimes/go/$go_version/Dockerfile" >&2
  exit 1
fi

server="$(resolve_server "$server")"
validate_proxy_options "cli" "$server" "$tls" "$no_cert"

domain="$(resolve_domain "$SERVICE" "$PROJECT_ROOT" "$domain")"

REPO_DIR="$(resolve_repo_dir "$SERVICE" "$PROJECT_ROOT")"
require_repo_dir "$REPO_DIR"
for file in go.mod main.go bootstrap/app.go package.json; do
  require_repo_file "$REPO_DIR" "Laravel Go" "$file"
done

install_app "$SERVICE" go laravel "$go_version" cli "$server" "$domain" "$tls" "$no_cert" "$force"
