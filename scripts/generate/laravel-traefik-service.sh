#!/bin/bash
set -euo pipefail

SERVICE="$1"
PHP_VERSION="$2"
MODE="$3"
DOMAIN="${4:-}"

dir="$(dirname "$0")"
DOMAIN=$(bash "$dir/compose-from-stub.sh" "$SERVICE" "$PHP_VERSION" "$MODE" "$DOMAIN")
bash "$dir/traefik-config.sh" "$SERVICE" "$DOMAIN"
bash "$dir/../hosts/add.sh" "$DOMAIN" "$SERVICE"

echo "Created compose.$SERVICE.yml"
echo "Config: proxy/traefik/dynamic/$SERVICE.yml"
echo "Start: just up -d traefik $SERVICE"
