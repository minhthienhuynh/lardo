#!/bin/bash
set -euo pipefail

dir="$(dirname "$0")"
. "$dir/../lib/validate.sh"
. "$dir/../lib/wrap-stub.sh"

if [ "$#" -eq 0 ]; then
  services=""
  for stub in stubs/services/*.stub; do
    [ -f "$stub" ] || continue
    name="$(basename "$stub" .stub)"
    services="${services:+$services }$name"
  done
  echo "Available services: $services" >&2
  exit 1
fi

for service in "$@"; do
  validate_service_name "$service"

  stub="stubs/services/$service.stub"
  if [ ! -f "$stub" ]; then
    echo "Error: $stub not found" >&2
    exit 1
  fi

  if grep -q '{{' "$stub" || grep -q '}}' "$stub"; then
    echo "Error: $stub contains placeholders and cannot be used as a service stub" >&2
    exit 1
  fi

  if [ -f "compose.$service.yml" ]; then
    echo "Error: compose.$service.yml already exists" >&2
    exit 1
  fi
done

for service in "$@"; do
  wrap_stub "stubs/services/$service.stub" "$service" "" "compose.$service.yml"
  echo "Created compose.$service.yml"
done
