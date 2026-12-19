#!/bin/bash
set -euo pipefail

SERVICE="$1"
DOMAIN="$2"
PORT="${3:-8000}"
STUB="${4:-stubs/proxy/traefik/reverse-proxy.yml.stub}"

dir="$(dirname "$0")"
# shellcheck source=scripts/lib/render-template.sh
. "$dir/../lib/render-template.sh"

render_template "$STUB" "proxy/traefik/dynamic/$SERVICE.yml" \
  "SERVICE=$SERVICE" "DOMAIN=$DOMAIN" "PORT=$PORT"
