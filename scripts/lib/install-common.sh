#!/usr/bin/env bash
# Shared install helpers for runtime installers (option validation, proxy config, certs, hosts).

_install_common_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
. "$_install_common_dir/tls-config.sh"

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

resolve_server() {
  local server="$1"
  if [ -z "$server" ]; then
    if interactive_enabled; then
      server="$(prompt_value "Server (caddy|traefik|nginx)" "caddy")"
    fi
    server="${server:-caddy}"
  fi
  printf '%s' "$server"
}

validate_runtime_version() {
  local label="$1" version="$2"
  if [[ ! "$version" =~ ^[0-9]+\.[0-9]+$ ]]; then
    echo "Error: invalid $label version: $version" >&2
    return 1
  fi
}

resolve_repo_dir() {
  local service="$1" project_root="$2" app_base
  app_base="${APP_CODE_PATH_HOST:-../www}"
  if [[ "$app_base" != /* ]]; then
    app_base="$project_root/$app_base"
  fi
  printf '%s' "$app_base/$service"
}

require_repo_dir() {
  local repo_dir="$1"
  if [ ! -d "$repo_dir" ]; then
    echo "Error: repository not found: $repo_dir" >&2
    return 1
  fi
}

require_repo_file() {
  local repo_dir="$1" app_label="$2" file="$3"
  if [ ! -f "$repo_dir/$file" ]; then
    echo "Error: $repo_dir does not look like a $app_label app (missing $file)" >&2
    return 1
  fi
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
  local mode="$1" server="$2" tls="$3" no_cert="$4"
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
  if [ "$no_cert" -eq 1 ]; then
    if [ "$tls" -eq 0 ]; then
      echo "Error: --no-cert requires --tls" >&2
      return 1
    fi
    if [ "$server" != "traefik" ]; then
      echo "Error: --no-cert is only supported with --server=traefik" >&2
      return 1
    fi
  fi
}

proxy_stub() {
  local server="$1" mode="$2" tls="$3" variant
  if [ "$mode" = "fpm" ]; then
    variant="php-fpm"
  else
    variant="reverse-proxy"
  fi
  if [ "$server" = "traefik" ]; then
    if [ "$tls" -eq 1 ]; then
      printf 'stubs/proxy/traefik/reverse-proxy-tls.yml.stub'
    else
      printf 'stubs/proxy/traefik/reverse-proxy.yml.stub'
    fi
    return
  fi
  if [ "$tls" -eq 1 ]; then
    printf 'stubs/proxy/%s/%s-tls.conf.stub' "$server" "$variant"
  else
    printf 'stubs/proxy/%s/%s.conf.stub' "$server" "$variant"
  fi
}

apply_proxy_config() {
  local server="$1" service="$2" domain="$3" mode="$4" tls="$5" no_cert="$6" force="${7:-0}"
  ensure_not_exists "$(proxy_config_path "$server" "$service")" "$force"
  local stub
  stub="$(proxy_stub "$server" "$mode" "$tls")"
  case "$server" in
    traefik)
      if [ "$tls" -eq 1 ] && [ "$no_cert" -eq 0 ]; then
        if [ ! -f "proxy/traefik/certs/$domain.crt" ] || [ ! -f "proxy/traefik/certs/$domain.key" ]; then
          bash scripts/certs/create.sh "$domain" --target traefik --force >/dev/null
        fi
        write_traefik_tls_yml "proxy/traefik/certs" "proxy/traefik/dynamic/tls.yml"
      fi
      bash scripts/generate/traefik-config.sh "$service" "$domain" "$stub"
      echo "Config: proxy/traefik/dynamic/$service.yml"
      ;;
    nginx)
      if [ "$tls" -eq 1 ]; then
        if [ ! -f "proxy/nginx/certs/$domain.crt" ] || [ ! -f "proxy/nginx/certs/$domain.key" ]; then
          bash scripts/certs/create.sh "$domain" --target nginx --force >/dev/null
        fi
      fi
      bash scripts/generate/nginx-config.sh "$service" "$domain" "$stub"
      echo "Config: proxy/nginx/sites/$service.conf"
      ;;
    *)
      bash scripts/generate/caddy-config.sh "$service" "$domain" "$stub"
      echo "Config: proxy/caddy/sites/$service.conf"
      ;;
  esac
  bash scripts/hosts/add.sh "$domain" "$service"
}

install_app() {
  local service="$1" runtime="$2" variant="$3" version="$4" mode="$5" server="$6" domain="$7" tls="$8" no_cert="$9" force="${10}"
  ensure_not_exists "compose.$service.yml" "$force"
  ensure_not_exists "$(proxy_config_path "$server" "$service")" "$force"
  local resolved_domain
  resolved_domain=$(bash scripts/generate/app-compose.sh "$service" "$runtime" "$variant" "$version" "$domain" "$force")
  apply_proxy_config "$server" "$service" "$resolved_domain" "$mode" "$tls" "$no_cert" "$force"
  echo "Created compose.$service.yml"
  echo "Start: just up -d $server $service"
}
