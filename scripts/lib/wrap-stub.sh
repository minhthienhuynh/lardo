#!/bin/bash
# Shared helper: wrap a service/app stub into a compose file.
# Usage: wrap_stub <stub_file> <service> <version> <output_file> [force]
#
# Expects to be run from the Lardo project root (stubs/compose.stub is the wrapper).

_wrap_stub_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/render-template.sh
. "$_wrap_stub_dir/render-template.sh"

wrap_stub() {
  local stub_file="$1"
  local service="$2"
  local version="$3"
  local output_file="$4"
  local force="${5:-0}"
  local wrapper="stubs/compose.stub"

  if [ ! -f "$stub_file" ] || [ ! -f "$wrapper" ]; then
    echo "Stub not found" >&2
    return 1
  fi

  if [ -f "$output_file" ] && [ "$force" -ne 1 ]; then
    echo "Error: $output_file already exists" >&2
    return 1
  fi

  local tmp_stub tmp_wrapped
  tmp_stub="$(mktemp)"
  tmp_wrapped="$(mktemp)"
  trap 'rm -f "$tmp_stub" "$tmp_wrapped"' RETURN

  render_template "$stub_file" "$tmp_stub" "SERVICE=$service" "PHP_VERSION=$version" "RUST_VERSION=$version"

  awk -v indent="    " -v file="$tmp_stub" -v token="{{SERVICE}}" '
    {
      if (index($0, token)) {
        while ((getline line < file) > 0) print indent line;
        close(file);
      } else {
        print;
      }
    }
  ' "$wrapper" | sed '/^[[:space:]]*#/d' > "$tmp_wrapped"

  install -m 644 "$tmp_wrapped" "$output_file"
  trap - RETURN
  rm -f "$tmp_stub" "$tmp_wrapped"
}
