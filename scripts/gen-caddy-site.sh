#!/bin/bash
set -euo pipefail

SERVICE="$1"
DOMAIN="$2"
MODE="$3"

mkdir -p "caddy/sites"
sed -e "s/{{SERVICE}}/$SERVICE/g" \
    -e "s/{{DOMAIN}}/$DOMAIN/g" "stubs/caddy_$MODE.conf.stub" > "caddy/sites/$SERVICE.conf"
