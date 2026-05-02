#!/bin/bash
set -euo pipefail

SERVICE="$1"
DOMAIN="$2"

mkdir -p "traefik/dynamic"
sed -e "s/{{SERVICE}}/$SERVICE/g" \
    -e "s/{{DOMAIN}}/$DOMAIN/g" "stubs/traefik.conf.stub" > "traefik/dynamic/$SERVICE.yml"
