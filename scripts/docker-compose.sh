#!/usr/bin/env bash

# Docker Compose Wrapper
# Loads every compose.*.yml file and forwards all arguments to Docker Compose.
# Usage: ./scripts/docker-compose.sh <docker compose command> [args...]

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

file_args=()
for compose_file in compose.*.yml; do
    if [ -f "$compose_file" ]; then
        file_args+=("-f" "$compose_file")
    fi
done

if [ "${#file_args[@]}" -eq 0 ]; then
    echo "No compose.*.yml files found in $PROJECT_ROOT" >&2
    exit 1
fi

exec docker compose "${file_args[@]}" "$@"
