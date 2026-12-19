# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Lardo/Laradock is a Docker-based PHP/Laravel development environment. It orchestrates containers via Docker Compose using `just` as the task runner, with Traefik v3 or Caddy as the reverse proxy. All services share the `proxy` network.

## Common Commands

```bash
# Service lifecycle
just up <services...>        # Start services in foreground (pass -d to detach)
just down <services...>      # Stop and remove services
just restart <services...>   # Restart services
just build <services...>     # Build service images
just pull <services...>      # Pull service images
just ps [services...]        # List containers
just logs <services...>      # View logs (pass -f to follow)

# Container access
just shell <service>                    # Interactive shell (bash > sh fallback)
just exec [OPTIONS] <service> <cmd...>  # Raw Docker Compose exec (options before service)
just artisan <service> <args...>        # Run php artisan as sail user
just composer <service> <args...>       # Run composer as sail user
just php <service> <args...>            # Run php as sail user
just npm <service> <args...>            # Run npm as sail user
just run <service> <command...>         # Run a command in app container (Sail semantics)
just docker-compose <command> ...       # Raw Docker Compose wrapper escape hatch

# Creating Laravel services (generates compose.<name>.yml + proxy config)
just add-laravel-caddy <name> <php_ver> cli|fpm [domain]
just add-laravel-traefik <name> <php_ver> [domain]

# Hosts management
just add-host <domain>
just remove-host <domain>

# Tests
bash tests/docker-scripts-test.sh
```

## Architecture

### Dynamic compose assembly

There is no monolithic `docker-compose.yml`. Services are defined in separate `compose.<name>.yml` files. `scripts/docker-compose.sh` loads every `compose.*.yml` in the project root, passes them as `-f` arguments, and `exec`s `docker compose "$@"`; it performs no service mapping or argument parsing. Each service compose file connects to the `proxy` network via the `sail` network alias.

Service names and options are resolved natively by Docker Compose; options should follow Docker Compose ordering (before service names). The wrapper resolves the project root, works from any cwd, errors when no compose files exist, does not log argument values, and preserves exit codes.

The old exec wrapper script no longer exists; exec commands flow through `docker compose exec` natively using all compose files. `just exec` is the Sail/Compose exec command; there are no Lardo-only exec helper aliases, legacy helper aliases, or build-and-start helper.

`justfile` imports `./justfile.compose.dist` and `./justfile.sail.dist`, sets global settings (`set shell := ["bash", "-c"]`, `set positional-arguments`, `set dotenv-load := true`), and owns `help`/`default` (with `default` first among recipes so bare `just` prints help) plus Lardo-specific recipes (`add-laravel*` generators, `add-host`/`remove-host`). It no longer overrides `up`/`logs`, has no legacy helper recipes, and uses Sail-style commands with a required `<service>` argument. Forwarding recipes use `"$@"` / `"${@:2}"` instead of `{{args}}`. Old helper recipes (`status`, `network`, `clean`, `reset`, `stop-all`, `restart-all`, `compose-files`, `manage-containers`) were removed and can be re-added when needed.

`justfile.compose.dist` maps every documented Docker Compose subcommand (except `run`, shadowed by Sail) to Lardo primitives, covering both Compose CLI parity and the Compose fallback commands Sail forwards; `justfile.sail.dist` maps every Laravel Sail CLI command/alias with required Laravel service first arg for app commands; Sail recipes honor `APP_USER` (default `sail`, loaded from `.env` via `dotenv-load`); `just dusk-fails` maps Sail `dusk:fails` (`just ls` maps to `docker compose ls`). Neither dist file contains `set` directives or `help`/`default`. Note the complete Sail command surface: explicit Sail commands in `justfile.sail.dist` plus Compose fallback names (`up`, `down`, `stop`, `restart`, `ps`, `build`, `logs`, `exec`, etc.) from `justfile.compose.dist`, with documented exceptions (`just run` = Sail, `just docker-compose run` = Compose run; `just docker-compose` = host raw wrapper; `just dusk-fails` = `dusk:fails`; `just -h`/`--help` are just's own flags). No Lardo-only helper aliases or legacy build-and-start helper remain.

**To modify a service's container config**, edit its compose file directly.

### Service generation pipeline

New Laravel services are generated from templates via a pipeline of scripts:

1. `scripts/generate/compose-from-stub.sh` — core generator: reads `stubs/apps/php/laravel.<mode>.stub` (cli or fpm), wraps it with `stubs/compose.stub`, substitutes `{{SERVICE}}` and `{{PHP_VERSION}}`, outputs `compose.<name>.yml`
2. `scripts/generate/caddy-site.sh` — generates `proxy/caddy/sites/<name>.conf` from `stubs/proxy/caddy/<mode>.conf.stub`
3. `scripts/generate/traefik-config.sh` — generates `proxy/traefik/dynamic/<name>.yml` from `stubs/proxy/traefik/reverse-proxy.yml.stub`

The entry-point scripts `scripts/generate/laravel-caddy-service.sh` and `scripts/generate/laravel-traefik-service.sh` call the compose generator first, then the proxy config generator, then `scripts/hosts/add.sh`; `just add-laravel*` recipes invoke them.

**When adding a new PHP extension build arg**, update both `stubs/apps/php/laravel.cli.stub` and `stubs/apps/php/laravel.fpm.stub` (they share the same arg set but differ in PHP tag, WORKDIR, and supervisor command).

### PHP Dockerfile (`runtimes/php/Dockerfile`)

Single multi-stage Alpine build. PHP extensions are opt-in via build args (`INSTALL_BCMATH`, `INSTALL_GRPC`, etc.) using `mlocati/php-extension-installer`. Composer and Node are copied from their respective official images. `cpx` is installed globally via Composer on PHP 8.2+ (`cpx/cpx:^2.0` on 8.3+, `^1.0` on 8.2) and skipped on older PHP versions. `runtimes/sail/8.x/Dockerfile` is reference-only and keeps upstream cpx setup. The entrypoint is `start-container`, which runs supervisord (defaults to `artisan serve` on port 8000 for CLI mode, or `php-fpm -F` for FPM mode) or executes a passed command directly.

- **CLI mode**: `PHP_TAG=8.3-cli`, exposes port 8000, `SUPERVISOR_PHP_COMMAND=artisan serve`
- **FPM mode**: `PHP_TAG=8.3-fpm`, exposes port 9000, `SUPERVISOR_PHP_COMMAND=php-fpm -F`

### Reverse proxy — two modes, never both active

**Traefik** (`compose.traefik.yml`): Docker socket mounted for auto-discovery via labels. Dynamic file config in `proxy/traefik/dynamic/` via `--providers.file.directory=/dynamic`. Dashboard at `traefik.test:8080` with basic auth.

**Caddy** (`compose.caddy.yml`): `proxy/caddy/Caddyfile` imports `proxy/caddy/sites/*.conf`. Simpler — no Docker socket needed. Mounts `$PWD/../www` to serve app code.

### Container user model

The `sail` user (uid 1337) runs PHP inside containers. Sail-style recipes (`artisan`, `php`, `shell`, ...) pass `-u ${APP_USER:-sail}` (default `sail`); raw `just exec` passes no user unless you specify `-u`. Permissions are set in `start-container` which `chown`s the working directory to `sail:sail`.

### Generated files are gitignored

`compose.*.yml`, `proxy/caddy/sites/*.conf`, `proxy/nginx/sites/*.conf`, and `proxy/traefik/dynamic/*.yml` are all in `.gitignore`. These are generated locally per developer.

## Environment

Copy `.env.example` to `.env`. Key variables:
- `APP_CODE_PATH_HOST` — path to Laravel source code (default `$PWD/../www`)
- `HTTP_PORT` / `HTTPS_PORT` / `DASHBOARD_PORT` — proxy ports (default 80/443/8080)
- `WILDCARD_DOMAIN` — auto-generates domain names from service name (default `*.test`)
- `DASHBOARD_AUTH_HASH` — htpasswd hash for Traefik dashboard basic auth
- `WWWGROUP` / `WWWUSER` — container user/group IDs

## Key files

| File | Purpose |
|------|---------|
| `justfile` | Global settings, help/default, and Lardo-specific scripts/overrides |
| `justfile.compose.dist` | Compose CLI recipes |
| `justfile.sail.dist` | Sail CLI recipes |
| `scripts/docker-compose.sh` | Thin wrapper loading all compose files and forwarding Docker Compose args |
| `scripts/generate/compose-from-stub.sh` | Service generator (stubs → `compose.<name>.yml`) |
| `scripts/generate/laravel-caddy-service.sh` | Full pipeline: compose → caddy site → hosts |
| `scripts/generate/laravel-traefik-service.sh` | Full pipeline: compose → traefik config → hosts |
| `scripts/hosts/add.sh` / `scripts/hosts/remove.sh` | Hosts file management scripts (`just add-host` / `just remove-host`) |
| `stubs/` | Templates: `apps/php/`, `services/`, `proxy/` |
| `runtimes/php/Dockerfile` | Single multi-stage PHP build with opt-in extensions |
| `runtimes/php/start-container` | Container entrypoint script |
| `runtimes/sail/` | Sail 7.4 and 8.x runtime images |
| `proxy/` | Caddy, Nginx, and Traefik proxy configurations |
| `compose.traefik.yml` | Traefik reverse proxy service definition |
| `compose.caddy.yml` | Caddy reverse proxy service definition |
| `tests/docker-scripts-test.sh` | Wrapper and just recipe regression suite |
