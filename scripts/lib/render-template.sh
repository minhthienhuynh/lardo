#!/bin/bash
# Render a template stub by replacing {{KEY}} tokens with literal values.
# Usage: render_template <stub_file> <output_file> KEY=value [KEY=value...]
#
# Values are inserted literally (no regex/sed replacement semantics).
# Output is written with mode 0644.

render_template() {
  local stub_file="$1"
  local output_file="$2"
  shift 2

  local tmp
  tmp="$(mktemp)"
  cp "$stub_file" "$tmp"

  local pair key value next
  for pair in "$@"; do
    key="${pair%%=*}"
    value="${pair#*=}"
    next="$(mktemp)"
    awk -v token="{{$key}}" -v replacement="$value" '
      {
        line = $0
        out = ""
        while ((idx = index(line, token)) > 0) {
          out = out substr(line, 1, idx - 1) replacement
          line = substr(line, idx + length(token))
        }
        print out line
      }
    ' "$tmp" > "$next"
    mv "$next" "$tmp"
  done

  mkdir -p "$(dirname "$output_file")"
  install -m 644 "$tmp" "$output_file"
  rm -f "$tmp"
}
