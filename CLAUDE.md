# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Lardo/Laradock is a Docker-based PHP/Laravel development environment. It orchestrates containers via Docker Compose using `just` as the task runner, with Traefik v3 or Caddy as the reverse proxy. All services share the `proxy` network.

## Common Commands

```bash
# Service lifecycle
just up <services...>        # Start services (adds -d automatically)
just down <services...>      # Stop and remove services
just restart <services...>   # Restart services
just build <services...>     # Build service images
just build-up <services...>  # Build then start
just status [services...]    # Show service status
just logs <services...>      # Follow logs

# Container access
just exec-shell <service>             # Interactive shell (bash > sh > root fallback)
just exec <service> <command...>      # Run command (default user)
just exec-sail <service> <command...> # Run command as sail user (uid 1337)
just exec-artisan <service> <args...> # Run php artisan
just exec-composer <service> <args...># Run composer
just exec-npm <service> <args...>     # Run npm

# Creating Laravel services (generates compose.<name>.yml + proxy config)
just add-laravel-caddy <name> <php_ver> cli|fpm [domain]
just add-laravel-traefik <name> <php_ver> [domain]

# Hosts management
just add-host <domain>
just remove-host <domain>

# Cleanup
just clean                  # Prune unused containers/images
just reset <services...>    # Down -v, clean, then up
```

## Architecture

### Dynamic compose assembly

There is no monolithic `docker-compose.yml`. Services are defined in separate `compose.<name>.yml` files. The `scripts/docker-compose.sh` script dynamically builds the `docker compose` command by passing multiple `-f compose.<service>.yml` flags. Each service compose file connects to the `proxy` network via the `sail` network alias.

**To modify a service's container config**, edit its compose file directly.

### Service generation pipeline

New Laravel services are generated from templates via a pipeline of scripts:

1. `scripts/_gen-compose.sh` — core generator: reads `stubs/laravel.<mode>.stub` (cli or fpm), wraps it with `stubs/compose.stub`, substitutes `{{SERVICE}}` and `{{PHP_VERSION}}`, outputs `compose.<name>.yml`
2. `scripts/gen-caddy-site.sh` — generates `caddy/sites/<name>.conf` from `stubs/caddy_<mode>.conf.stub`
3. `scripts/gen-traefik-config.sh` — generates `traefik/dynamic/<name>.yml` from `stubs/traefik.conf.stub`

The entry-point scripts `gen-laravel-caddy-service.sh` and `gen-laravel-traefik-service.sh` call the compose generator first, then the proxy config generator, then `add-to-hosts.sh`.

**When adding a new PHP extension build arg**, update both `stubs/laravel.cli.stub` and `stubs/laravel.fpm.stub` (they share the same arg set but differ in PHP tag, WORKDIR, and supervisor command).

### PHP Dockerfile (`php/Dockerfile`)

Single multi-stage Alpine build. PHP extensions are opt-in via build args (`INSTALL_BCMATH`, `INSTALL_GRPC`, etc.) using `mlocati/php-extension-installer`. Composer and Node are copied from their respective official images. The entrypoint is `start-container`, which runs supervisord (defaults to `artisan serve` on port 8000 for CLI mode, or `php-fpm -F` for FPM mode) or executes a passed command directly.

- **CLI mode**: `PHP_TAG=8.3-cli`, exposes port 8000, `SUPERVISOR_PHP_COMMAND=artisan serve`
- **FPM mode**: `PHP_TAG=8.3-fpm`, exposes port 9000, `SUPERVISOR_PHP_COMMAND=php-fpm -F`

### Reverse proxy — two modes, never both active

**Traefik** (`compose.traefik.yml`): Docker socket mounted for auto-discovery via labels. Dynamic file config in `traefik/dynamic/` via `--providers.file.directory=/dynamic`. Dashboard at `traefik.test:8080` with basic auth.

**Caddy** (`compose.caddy.yml`): `caddy/Caddyfile` imports `caddy/sites/*.conf`. Simpler — no Docker socket needed. Mounts `$PWD/../www` to serve app code.

### Container user model

The `sail` user (uid 1337) runs PHP inside containers. `exec-sail` passes `-u sail`. Permissions are set in `start-container` which `chown`s the working directory to `sail:sail`.

### Generated files are gitignored

`compose.*.yml`, `caddy/sites/*.conf`, `nginx/sites/*.conf`, and `traefik/dynamic/*.yml` are all in `.gitignore`. These are generated locally per developer.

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
| `justfile` | Task runner — imports `justfile.dist`, defines app-level recipes |
| `justfile.dist` | Base task runner — docker compose wrapper recipes |
| `scripts/docker-compose.sh` | Dynamic compose command assembler |
| `scripts/_gen-compose.sh` | Service generator (stubs → `compose.<name>.yml`) |
| `scripts/gen-laravel-caddy-service.sh` | Full pipeline: compose → caddy site → hosts |
| `scripts/gen-laravel-traefik-service.sh` | Full pipeline: compose → traefik config → hosts |
| `stubs/` | Templates for all service types (laravel, mysql, redis, etc.) |
| `php/Dockerfile` | Single multi-stage PHP build with opt-in extensions |
| `php/start-container` | Container entrypoint script |
| `compose.traefik.yml` | Traefik reverse proxy service definition |
| `compose.caddy.yml` | Caddy reverse proxy service definition |
