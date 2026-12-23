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
      install <service> [--runtime=php|rust] [--php=<ver>] [--rust=<ver>] [--mode=cli|fpm]
                        [--server=caddy|traefik|nginx] [--tls] [--no-cert] [--force] [--domain=<domain>]
      add <service...>                  Generate compose.<service>.yml from stubs/services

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
      cargo <service> <args...>       Run `cargo` in a Rust app container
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
      just install my-app
      just install my-app --force
      just install my-app --runtime=php --php=8.5 --mode=cli --server=caddy --domain=my-app.test
      just install my-app --runtime=rust --rust=1.99 --server=caddy --domain=my-app.test
      just install my-app --server=traefik --mode=cli --tls
      just install my-app --server=caddy --mode=cli --tls
      just install my-app --server=nginx --mode=cli --tls
      just install my-app --mode=fpm --server=nginx
      just add mysql redis
      just up -d my-app mysql
      just logs --tail 100 my-app
      just exec -u sail my-app php artisan migrate
      just artisan my-app migrate
      just cargo my-app test
      just shell my-app
      just run my-app php -v
      just docker-compose run --rm my-app php artisan migrate

    More: just --list
    EOF

# Generate compose.<service>.yml from stubs/services/<service>.stub
add *services:
    @bash scripts/generate/service-compose.sh "$@"

# Set up an existing Laravel repo in Lardo (flags or interactive prompts)
install *args:
    @bash scripts/install.sh "$@"
