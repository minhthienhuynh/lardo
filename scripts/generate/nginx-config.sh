#!/bin/bash
set -euo pipefail

SERVICE="$1"
DOMAIN="$2"
STUB="${3:-stubs/proxy/nginx/reverse-proxy.conf.stub}"

dir="$(dirname "$0")"
# shellcheck source=scripts/lib/render-template.sh
. "$dir/../lib/render-template.sh"

render_template "$STUB" "proxy/nginx/sites/$SERVICE.conf" \
  "SERVICE=$SERVICE" "DOMAIN=$DOMAIN"
