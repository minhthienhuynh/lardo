#!/bin/bash
set -euo pipefail

SERVICE="$1"
DOMAIN="$2"

mkdir -p "proxy/traefik/dynamic"
sed -e "s/{{SERVICE}}/$SERVICE/g" \
    -e "s/{{DOMAIN}}/$DOMAIN/g" "stubs/proxy/traefik/reverse-proxy.yml.stub" > "proxy/traefik/dynamic/$SERVICE.yml"
