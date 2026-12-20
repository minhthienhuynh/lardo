# Docker Compose Management

import "./justfile.compose.dist"
import "./justfile.sail.dist"

set shell := ["bash", "-c"]
set positional-arguments
set dotenv-load := true

# Default recipe shows help
default:
    @just help

# Show help
help:
    #!/usr/bin/env bash
    cat <<'EOF'
    Lardo — Laravel Docker development environment

    Usage: just <recipe> [args...]
      just help                         Show this help
      just --list                       List all recipes

    Lardo
      add <service...>                  Generate compose.<service>.yml from stubs/services
      add-laravel <service> <php-version> <mode> <server> [domain]
      add-laravel-caddy <service> <php-version> [cli|fpm] [domain]
      add-laravel-caddy-cli <service> <php-version> [domain]
      add-laravel-caddy-fpm <service> <php-version> [domain]
      add-laravel-traefik <service> <php-version> [domain]
      add-host <domain> [service]       remove-host <domain> [service]

    Docker Compose — just <command> [args...]
      up  logs  down  stop  start  restart  pull  build
      exec [OPTIONS] <service> <command...>   ps   ls
      alpha attach bridge build commit config cp create down events exec
      export images kill logs ls pause port ps publish pull push restart rm scale
      start stats stop top unpause up version volumes wait watch
      Raw wrapper: just docker-compose <command> ...
      Native compose run: just docker-compose run ...

    Laravel Sail — APP_USER=sail; first arg is the Laravel service name
      artisan (art, a) <service> ...  php <service> ...  composer <service> ...
      cpx <service> ...  bin <service> <command> ...  run <service> <command> ...
      debug <service> ...  test <service> ...  phpunit <service> ...  pest <service> ...
      pint <service> ...  dusk <service> ...  dusk-fails <service> ...  tinker <service> ...
      node <service> ...  npm <service> ...  npx <service> ...  pnpm <service> ...
      pnpx <service> ...  yarn <service> ...  bun <service> ...  bunx <service> ...
      mysql  mariadb  psql  mongodb  redis  valkey
      shell (bash) <service> ...  root-shell (root-bash) <service> ...
      share <service> ...  open <service> ...
      Compose passthrough: just up, down, stop, restart, ps, build, logs, exec, ...

    Notes
      just up matches sail up / docker compose up (use -d for detached)
      just logs matches docker compose logs (use -f to follow)
      just ls runs docker compose ls; use `just docker-compose ...` for raw Compose
      just run is Sail (command in app container); use just docker-compose run for Docker Compose run
      Sail app commands require <service> first (multi-app); Compose service names optional
      just exec requires a service; APP_USER defaults to sail
      just loads .env (shell env overrides) for APP_URL/APP_PORT/SAIL_SHARE_*/APP_USER
      sail dusk:fails maps to just dusk-fails; just -h/--help is just's own help
      just docker-compose is Lardo's raw host-side wrapper

    Examples
      just add-laravel-caddy my-app 8.3 cli my-app.test
      just up -d my-app mysql
      just logs --tail 100 my-app
      just exec -u sail my-app php artisan migrate
      just artisan my-app migrate
      just shell my-app
      just run my-app php -v
      just docker-compose run --rm my-app php artisan migrate

    More: just --list
    EOF

# Generate compose.<service>.yml from stubs/services/<service>.stub
add *services:
    @bash scripts/generate/service-compose.sh "$@"

# Add domain to hosts file
add-host domain service="":
    bash scripts/hosts/add.sh {{domain}} {{service}}

# Remove domain from hosts file
remove-host domain service="":
    bash scripts/hosts/remove.sh {{domain}} {{service}}

# Generate Laravel service with different configurations
# Usage: just add-laravel <service> <php_version> <mode> <server> [domain]
# Modes: cli (Artisan CLI), fpm (PHP-FPM with web server)
# Servers: caddy, traefik
# Examples:
#   just add-laravel blog 8.3 cli caddy blog.test
#   just add-laravel api 8.2 fpm traefik api.example.com
add-laravel service="laravel" php_version="8.3" mode="cli" server="caddy" domain="":
    #!/usr/bin/env bash
    domain="{{domain}}"
    [ -z "$domain" ] && domain=$(grep '^WILDCARD_DOMAIN=' .env | cut -d'=' -f2 | sed 's/\*/{{service}}/')

    if [ "{{server}}" = "traefik" ]; then
        bash scripts/generate/laravel-traefik-service.sh {{service}} {{php_version}} {{mode}} "$domain"
    else
        bash scripts/generate/laravel-caddy-service.sh {{service}} {{php_version}} {{mode}} "$domain"
    fi

add-laravel-traefik service="laravel" php_version="8.3" domain="":
    just add-laravel {{service}} {{php_version}} cli traefik {{domain}}

add-laravel-caddy service="laravel" php_version="8.3" mode="cli" domain="":
    just add-laravel {{service}} {{php_version}} {{mode}} caddy {{domain}}

add-laravel-caddy-cli service="laravel" php_version="8.3" domain="":
    just add-laravel-caddy {{service}} {{php_version}} cli {{domain}}

add-laravel-caddy-fpm service="laravel" php_version="8.3" domain="":
    just add-laravel-caddy {{service}} {{php_version}} fpm {{domain}}
