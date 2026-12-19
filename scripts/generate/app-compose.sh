#!/bin/bash
set -euo pipefail

SERVICE="$1"
RUNTIME="$2"
VARIANT="$3"
VERSION="$4"
DOMAIN="${5:-}"

dir="$(dirname "$0")"
. "$dir/../lib/wrap-stub.sh"

src="stubs/apps/$RUNTIME/$VARIANT.stub"
dst="compose.$SERVICE.yml"

if [ ! -f "$src" ]; then
  echo "Stub not found: $src" >&2
  exit 1
fi

wrap_stub "$src" "$SERVICE" "$VERSION" "$dst"

if [ -z "$DOMAIN" ]; then
  DOMAIN="$SERVICE.test"
fi

echo "$DOMAIN"
