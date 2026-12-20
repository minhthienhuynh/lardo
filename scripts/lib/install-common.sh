#!/usr/bin/env bash
# Shared install helpers for runtime installers (option validation, proxy config, hosts).

resolve_domain() {
  local service="$1" project_root="$2" domain="$3"
  local default_domain
  if [ -z "$domain" ]; then
    default_domain="$(default_domain_for "$service" "$project_root")"
    if interactive_enabled; then
      domain="$(prompt_value "Domain" "$default_domain")"
    fi
    domain="${domain:-$default_domain}"
  fi
  validate_domain "$domain" || return 1
  printf '%s' "$domain"
}

proxy_config_path() {
  local server="$1" service="$2"
  case "$server" in
    traefik) printf 'proxy/traefik/dynamic/%s.yml' "$service" ;;
    nginx) printf 'proxy/nginx/sites/%s.conf' "$service" ;;
    caddy) printf 'proxy/caddy/sites/%s.conf' "$service" ;;
    *) echo "Error: unknown server: $server" >&2; return 1 ;;
  esac
}

ensure_not_exists() {
  local path="$1" force="$2"
  if [ -f "$path" ] && [ "$force" -ne 1 ]; then
    echo "Error: $path already exists" >&2
    return 1
  fi
}

validate_proxy_options() {
  local mode="$1" server="$2"
  case "$mode" in
    cli|fpm) ;;
    *) echo "Error: invalid mode: $mode (expected cli or fpm)" >&2; return 1 ;;
  esac
  case "$server" in
    caddy|traefik|nginx) ;;
    *) echo "Error: invalid server: $server (expected caddy, traefik or nginx)" >&2; return 1 ;;
  esac
  if [ "$mode" = "fpm" ] && [ "$server" = "traefik" ]; then
    echo "Error: fpm mode requires --server=caddy or nginx (Traefik does not proxy FastCGI)" >&2
    return 1
  fi
}

apply_proxy_config() {
  local server="$1" service="$2" domain="$3" mode="$4" force="$5"
  ensure_not_exists "$(proxy_config_path "$server" "$service")" "$force"
  case "$server" in
    traefik)
      local stub="stubs/proxy/traefik/reverse-proxy.yml.stub"
      bash scripts/generate/traefik-config.sh "$service" "$domain" "$stub"
      echo "Config: proxy/traefik/dynamic/$service.yml"
      ;;
    nginx)
      local stub
      if [ "$mode" = "fpm" ]; then
        stub="stubs/proxy/nginx/php-fpm.conf.stub"
      else
        stub="stubs/proxy/nginx/reverse-proxy.conf.stub"
      fi
      bash scripts/generate/nginx-config.sh "$service" "$domain" "$stub"
      echo "Config: proxy/nginx/sites/$service.conf"
      ;;
    *)
      local stub
      if [ "$mode" = "fpm" ]; then
        stub="stubs/proxy/caddy/php-fpm.conf.stub"
      else
        stub="stubs/proxy/caddy/reverse-proxy.conf.stub"
      fi
      bash scripts/generate/caddy-config.sh "$service" "$domain" "$stub"
      echo "Config: proxy/caddy/sites/$service.conf"
      ;;
  esac
  bash scripts/hosts/add.sh "$domain" "$service"
}
