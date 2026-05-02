#!/bin/bash
set -euo pipefail

SERVICE="$1"
PHP_VERSION="$2"
MODE="$3"
DOMAIN="${4:-}"

dir="$(dirname "$0")"
DOMAIN=$(bash "$dir/_gen-compose.sh" "$SERVICE" "$PHP_VERSION" "$MODE" "$DOMAIN")
bash "$dir/gen-caddy-site.sh" "$SERVICE" "$DOMAIN" "$MODE"
bash "$dir/add-to-hosts.sh" "$DOMAIN" "$SERVICE"

echo "Created compose.$SERVICE.yml"
echo "Config: caddy/sites/$SERVICE.conf"
echo "Start: just up caddy $SERVICE"
