#!/bin/bash
set -euo pipefail

SERVICE="$1"
PHP_VERSION="$2"
MODE="$3"
DOMAIN="${4:-}"

src="stubs/laravel.$MODE.stub"
wrapper="stubs/compose.stub"
dst="compose.$SERVICE.yml"

if [ ! -f "$src" ] || [ ! -f "$wrapper" ]; then
  echo "Stub not found" >&2
  exit 1
fi

if [ -f "$dst" ]; then
  echo "Error: $dst already exists" >&2
  exit 1
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

sed -e "s/{{SERVICE}}/$SERVICE/g" \
    -e "s/{{PHP_VERSION}}/$PHP_VERSION/g" "$src" > "$tmp"

awk -v indent="    " -v file="$tmp" -v token="{{SERVICE}}" '
  {
    if (index($0, token)) {
      while ((getline line < file) > 0) print indent line;
      close(file);
    } else {
      print;
    }
  }
' "$wrapper" | sed '/^[[:space:]]*#/d' > "$dst"

if [ -z "$DOMAIN" ]; then
  # Auto-generate domain as service.test
  DOMAIN="$SERVICE.test"
fi

mkdir -p "traefik/dynamic"
sed -e "s/{{SERVICE}}/$SERVICE/g" \
    -e "s/{{DOMAIN}}/$DOMAIN/g" "stubs/traefik.conf.stub" > "traefik/dynamic/$SERVICE.yml"

# Add domain to hosts file using separate script
bash "$(dirname "$0")/add-to-hosts.sh" "$DOMAIN" "$SERVICE"

echo "Created $dst"
echo "Config: traefik/dynamic/$SERVICE.yml"
echo "Start: just up traefik $SERVICE"
