#!/usr/bin/env bash
# Shared validation helpers for install and add scripts.

validate_service_name() {
  local service="$1"
  if [[ ! "$service" =~ ^[A-Za-z0-9_][A-Za-z0-9_-]*$ ]]; then
    echo "Error: invalid service name: $service" >&2
    return 1
  fi
}

validate_domain() {
  local domain="$1"
  if [[ ! "$domain" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]]; then
    echo "Error: invalid domain: $domain" >&2
    return 1
  fi
}
