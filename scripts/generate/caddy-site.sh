#!/bin/bash
set -euo pipefail

SERVICE="$1"
DOMAIN="$2"
MODE="$3"

mkdir -p "proxy/caddy/sites"
sed -e "s/{{SERVICE}}/$SERVICE/g" \
    -e "s/{{DOMAIN}}/$DOMAIN/g" "stubs/proxy/caddy/$MODE.conf.stub" > "proxy/caddy/sites/$SERVICE.conf"
