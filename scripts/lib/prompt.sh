#!/usr/bin/env bash
# Shared prompt and domain helpers for install scripts.

# Validate LARDO_INTERACTIVE early (exits non-zero on invalid value).
validate_interactive() {
  case "${LARDO_INTERACTIVE:-auto}" in
    auto|always|never) ;;
    *)
      echo "Error: invalid LARDO_INTERACTIVE: $LARDO_INTERACTIVE (expected auto|always|never)" >&2
      return 1
      ;;
  esac
}

# Returns 0 when interactive prompting is enabled for the current invocation.
# LARDO_INTERACTIVE: auto (default, TTY only) | always | never
interactive_enabled() {
  case "${LARDO_INTERACTIVE:-auto}" in
    always) return 0 ;;
    never) return 1 ;;
    auto) [ -t 0 ] ;;
    *)
      echo "Error: invalid LARDO_INTERACTIVE: $LARDO_INTERACTIVE (expected auto|always|never)" >&2
      return 2
      ;;
  esac
}

# Print a prompt to stderr and the chosen value to stdout.
prompt_value() {
  local label="$1" default_value="$2" value=""
  if [ -n "$default_value" ]; then
    printf '%s [%s]: ' "$label" "$default_value" >&2
  else
    printf '%s: ' "$label" >&2
  fi
  IFS= read -r value || value=""
  printf '%s' "${value:-$default_value}"
}

strip_quotes() {
  local value="${1%$'\r'}"
  case "$value" in
    \"*\") value="${value:1:${#value}-2}" ;;
    \'*\') value="${value:1:${#value}-2}" ;;
  esac
  printf '%s' "$value"
}

# Resolve the default domain for a service from WILDCARD_DOMAIN / .env.
default_domain_for() {
  local service="$1" project_root="$2"
  local wildcard="${WILDCARD_DOMAIN:-}"
  if [ -z "$wildcard" ] && [ -f "$project_root/.env" ]; then
    wildcard="$(grep '^WILDCARD_DOMAIN=' "$project_root/.env" | head -n 1 | cut -d'=' -f2- || true)"
  fi
  wildcard="$(strip_quotes "$wildcard")"
  if [ -n "$wildcard" ]; then
    printf '%s' "${wildcard//\*/$service}"
  else
    printf '%s' "$service.test"
  fi
}
