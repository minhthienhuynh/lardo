#!/usr/bin/env bash
# Sail-compatible exec helper: adds -T on non-TTY stdin, forces -T when asked,
# forwards COLORTERM, and optionally checks the container PHP version.
# Usage: sail-exec [--force-tty] [--php-min X.Y] [--user USER] [--env KEY=VALUE]... [--] <service> <command...>

set -euo pipefail

_script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
_project_root="$(cd -- "$_script_dir/../.." && pwd)"

user=""
envs=()
force_tty=0
php_min=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --user)
      [ "$#" -ge 2 ] || { echo "Error: --user requires a value" >&2; exit 1; }
      user="$2"
      shift 2
      ;;
    --env)
      [ "$#" -ge 2 ] || { echo "Error: --env requires a value" >&2; exit 1; }
      envs+=("$2")
      shift 2
      ;;
    --force-tty)
      force_tty=1
      shift
      ;;
    --php-min)
      [ "$#" -ge 2 ] && [ -n "$2" ] || { echo "Error: --php-min requires a value" >&2; exit 1; }
      php_min="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Error: unknown option: $1" >&2
      exit 1
      ;;
    *)
      break
      ;;
  esac
done

if [ "$#" -lt 2 ]; then
  echo "Error: service and command are required" >&2
  exit 1
fi

service="$1"
shift

if [ -n "$php_min" ]; then
  case "$php_min" in
    [0-9]*.[0-9]*) ;;
    *)
      echo "Error: invalid --php-min value: $php_min" >&2
      exit 1
      ;;
  esac
  check_args=(exec)
  if [ -n "$user" ]; then
    check_args+=(-u "$user")
  fi
  check_args+=(-T "$service" php -r 'echo PHP_MAJOR_VERSION . "." . PHP_MINOR_VERSION;')
  set +e
  php_version="$(cd "$_project_root" && bash "$_project_root/scripts/docker-compose.sh" "${check_args[@]}" 2>/dev/null)"
  check_status=$?
  set -e
  if [ "$check_status" -ne 0 ] || [ -z "$php_version" ]; then
    echo "Error: service \"$service\" is not running" >&2
    exit 1
  fi
  case "$php_version" in
    [0-9]*.[0-9]*) ;;
    *)
      echo "Error: could not determine PHP version in service \"$service\"" >&2
      exit 1
      ;;
  esac
  php_major="${php_version%%.*}"
  php_rest="${php_version#*.}"
  php_minor="${php_rest%%.*}"
  min_major="${php_min%%.*}"
  min_minor="${php_min#*.}"
  if [ "$php_major" -lt "$min_major" ] \
    || { [ "$php_major" -eq "$min_major" ] && [ "$php_minor" -lt "$min_minor" ]; }; then
    echo "cpx is not supported on PHP $php_version. cpx requires PHP $php_min or higher." >&2
    exit 1
  fi
fi

args=(exec)
if [ -n "${COLORTERM:-}" ]; then
  args+=(-e "COLORTERM=$COLORTERM")
fi
if [ -n "$user" ]; then
  args+=(-u "$user")
fi
if [ "${#envs[@]}" -gt 0 ]; then
  for value in "${envs[@]}"; do
    args+=(-e "$value")
  done
fi
if [ "$force_tty" -eq 1 ] || [ ! -t 0 ]; then
  args+=(-T)
fi
args+=("$service" "$@")

cd "$_project_root"
exec bash "$_project_root/scripts/docker-compose.sh" "${args[@]}"
