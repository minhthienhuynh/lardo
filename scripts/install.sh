#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

. "$SCRIPT_DIR/lib/validate.sh"
. "$SCRIPT_DIR/lib/prompt.sh"
validate_interactive

usage() {
  cat <<'EOF'
Usage: just install <service> [options]

Set up an existing app repository in Lardo (generates compose, proxy config, hosts entry).

Options:
  --runtime=php|rust         Runtime (default: php; Rust apps: --runtime=rust)
  --server=caddy|traefik|nginx Reverse proxy (default: caddy)
  --tls                      Enable HTTPS for Caddy (internal CA), Traefik, or Nginx (local cert)
  --no-cert                  With --server=traefik --tls: use Traefik's default cert (skip cert generation)
  --force                    Overwrite existing compose and proxy config
  --domain=<domain>          Domain (default from WILDCARD_DOMAIN or <service>.test)
  -h, --help                 Show this help

Runtime options (PHP):
  --php=<version>            PHP version (default: 8.5)
  --mode=cli|fpm             PHP mode (default: cli; fpm requires --server=caddy or nginx)

Runtime options (Rust):
  --rust=<version>           Rust version (default: 1.99; no FPM mode)

Missing values are prompted interactively when stdin is available.
Set LARDO_INTERACTIVE=auto|always|never to control prompting.
EOF
}

service=""
runtime=""
forward=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --runtime=*)
      runtime="${1#*=}"
      ;;
    -*)
      forward+=("$1")
      ;;
    *)
      if [ -n "$service" ]; then
        echo "Error: unexpected argument: $1" >&2
        exit 1
      fi
      service="$1"
      ;;
  esac
  shift
done

if [ -z "$service" ]; then
  if interactive_enabled; then
    service="$(prompt_value "Service name" "")"
  fi
fi
[ -n "$service" ] || { echo "Error: service name is required" >&2; exit 1; }
validate_service_name "$service"

available_runtimes="$(cd "$PROJECT_ROOT/scripts/install" && printf '%s\n' *.sh | sed 's/\.sh$//' | paste -sd'|' -)"
if [ -z "$runtime" ]; then
  if interactive_enabled; then
    runtime="$(prompt_value "Runtime ($available_runtimes)" "php")"
  fi
  runtime="${runtime:-php}"
fi

installer="$PROJECT_ROOT/scripts/install/$runtime.sh"
[ -f "$installer" ] || { echo "Error: runtime '$runtime' is not supported yet (installer not found: $installer)" >&2; exit 1; }

exec bash "$installer" "$service" ${forward[@]+"${forward[@]}"}
