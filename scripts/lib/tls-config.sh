#!/usr/bin/env bash
# Write proxy/traefik/dynamic/tls.yml listing every .crt/.key pair in a certs dir.
write_traefik_tls_yml() {
  local certs_dir="$1" tls_file="$2"
  mkdir -p "$(dirname "$tls_file")"
  {
    echo "tls:"
    echo "  certificates:"
    for crt in "$certs_dir"/*.crt; do
      [ -f "$crt" ] || continue
      local base
      base="$(basename "$crt" .crt)"
      [ -f "$certs_dir/$base.key" ] || continue
      echo "    - certFile: /certs/$base.crt"
      echo "      keyFile: /certs/$base.key"
    done
  } > "$tls_file"
}
