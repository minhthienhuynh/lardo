# Laravel Docker Environment

<p align="center">
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Laravel-Ready-green.svg" alt="Laravel Ready"></a>
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Docker-Compose-blue.svg" alt="Docker Compose"></a>
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Traefik-v3-orange.svg" alt="Traefik v3"></a>
</p>

## Introduction

A full PHP development environment for Docker, with an optional Sail-style Go runtime alongside PHP. It supports a variety of common services, all pre-configured to provide a wonderful PHP development environment.

**Features:**
- 🚀 **Multi-Application Support** - Run multiple Laravel applications simultaneously
- 🐹 **Go Runtime** - Sail-style Go server runtime (`--runtime=go`) alongside PHP
- 🔄 **Reverse Proxy** - Traefik v3 with automatic service discovery
- 📦 **Service Templates** - Pre-configured stubs for rapid deployment
- 🛠️ **Cross-Platform** - Works on Windows, macOS, and Linux
- ⚡ **Just Commands** - Simple task runner for common operations

## Table of Contents

- [Installation](#installation)
- [Getting Started](#getting-started)
- [Configuration](#configuration)
- [Services](#services)
- [Laravel Applications](#laravel-applications)
- [Go Applications](#go-applications)
- [Reverse Proxy](#reverse-proxy)
- [Commands](#commands)
- [Troubleshooting](#troubleshooting)

## Installation

### Prerequisites

Before you begin, ensure you have the following installed:

- [Docker](https://docs.docker.com/get-docker/) (20.10+)
- [Docker Compose](https://docs.docker.com/compose/install/) (v2.0+)
- [Just](https://github.com/casey/just) command runner

### Quick Start

1. **Clone the repository:**
   ```bash
   git clone https://gitlab.com/hmt-packages/laradock.git
   cd laradock
   ```

2. **Copy environment file:**
   ```bash
   cp .env.example .env
   ```

3. **Start your Laravel app with Caddy:**
   > `just install` configures an **existing** Laravel repo at `../www/my-app` (must contain `artisan` and `composer.json`); it does not scaffold a new app.

   ```bash
   just install my-app --php=8.5
   just up -d caddy my-app
   ```

   **Or with Traefik:**
   ```bash
   just install my-app --php=8.5 --mode=cli --server=traefik
   just up -d traefik my-app
   ```

   > `just up` runs in the foreground like `sail up`/`docker compose up`; pass `-d` to detach.

4. **Access your application:**
   - Add to hosts file: `127.0.0.1 my-app.test` (`just install` adds the hosts entry automatically)
   - Open: http://my-app.test

## Getting Started

### Project Structure

```
docker-env/             # Docker environment
├── proxy/              # Reverse proxy configs (caddy/, nginx/, traefik/)
├── runtimes/           # Runtime images (php/, go/, sail/)
├── scripts/            # Automation scripts (certs/, generate/, hosts/, install/, lib/)
├── stubs/              # Templates (apps/php/, apps/go/, services/, proxy/)
├── .env                # Environment variables
├── justfile            # Task runner commands
└── compose.*.yml       # Docker Compose service definitions

www/                    # Your Laravel applications (same level as docker-env)
├── my-app/             # Laravel application
├── my-api/             # Another Laravel application
└── my-shop/            # Yet another Laravel application
```

### Environment Configuration

The `.env` file contains all the configuration options:

```bash
# Proxy Ports
HTTP_PORT=80
HTTPS_PORT=443

# Traefik Dashboard Authentication (htpasswd hash; escape $ as $$)
TRAEFIK_DASHBOARD_AUTH_HASH=

# Database Credentials
MYSQL_ROOT_PASSWORD=root
MYSQL_DATABASE=default
MYSQL_USER=default
MYSQL_PASSWORD=secret

# Application Paths (relative to docker environment directory)
APP_CODE_PATH_HOST=../www
DATA_PATH_HOST=./data

# Prompt for missing values in `just install`: auto (TTY only) | always | never
LARDO_INTERACTIVE=auto

# Container user/group IDs (use `id -u` / `id -g` on your host)
WWWGROUP=1000
WWWUSER=1000
```

## Services

### Available Services

This environment provides a comprehensive set of services through Docker Compose:

#### Web Servers
- **Caddy** - Modern web server (HTTP by default, HTTPS via `--tls` with internal CA)
- **Nginx** - High-performance web server
- **Traefik** - Cloud-native reverse proxy

#### PHP Runtimes
- **PHP-FPM** - FastCGI Process Manager (7.4, 8.0, 8.1, 8.2, 8.3, 8.4, 8.5)
- **PHP-CLI** - Command Line Interface

#### Go Runtime
- **Go** - Sail-style Go server runtime (`runtimes/go/<version>/`, default `1.27`)

#### Databases
- **MySQL** - Popular relational database
- **PostgreSQL** - Advanced relational database
- **MariaDB** - MySQL-compatible database
- **MongoDB** - Document database

#### Caching & Queues
- **Redis** - In-memory data structure store
- **Valkey** - Redis-compatible cache
- **Memcached** - Distributed memory caching
- **RabbitMQ** - Message broker

#### Search & Analytics
- **Meilisearch** - Lightning-fast search engine
- **Typesense** - Open-source search engine

#### Development Tools
- **Mailpit** - Email testing tool
- **RustFS** - S3-compatible object storage
- **Soketi** - WebSocket server

### Service Management

Start services (foreground; add `-d` to detach):
```bash
just up [SERVICE...]
just up -d caddy my-app
```

Stop services:
```bash
just down [SERVICE...]
```

View service status:
```bash
just ps [SERVICE...]
```

View logs (native `docker compose logs`; add `-f` to follow):
```bash
just logs [OPTIONS] [SERVICE...]
```

Pull service images:
```bash
just pull [SERVICE...]
```

See the [Commands](#commands) section for the full Docker Compose and Laravel Sail command surfaces.

## Laravel Applications

### Creating Applications

`just install` configures an **existing** Laravel application at `${APP_CODE_PATH_HOST:-../www}/<service>` (for example `../www/my-app`). It generates `compose.<service>.yml`, the proxy config, and adds a hosts entry. Run it with flags or interactively (missing values are prompted when stdin is a TTY; control with `LARDO_INTERACTIVE=auto|always|never`).

#### Method 1: Using Caddy (Recommended)

Set up an existing Laravel application with Caddy web server:

```bash
# Interactive prompts (or pass flags)
just install my-app

# CLI mode (Artisan serve)
just install my-app --runtime=php --php=8.5 --mode=cli --server=caddy --domain=my-app.test

# FPM mode (PHP-FPM + Caddy)
just install my-app --runtime=php --php=8.5 --mode=fpm --server=caddy --domain=my-app.test

# HTTPS with Caddy internal CA
just install my-app --runtime=php --php=8.5 --mode=cli --server=caddy --tls --domain=my-app.test
```

`--tls` works with both CLI and FPM modes; Caddy uses its internal CA to issue a certificate for the domain.

`--force` re-runs setup and overwrites an existing `compose.<service>.yml` and proxy config (certs are kept unless missing):
```bash
just install my-app --force
```

Without `--force`, install refuses if either `compose.<service>.yml` or the target proxy config already exists and creates nothing.

#### Method 2: Using Traefik

Set up an existing Laravel application with Traefik:

```bash
# HTTP (default, no TLS; Traefik is CLI-only)
just install my-app --server=traefik --mode=cli

# HTTPS (generates a local cert when missing)
just install my-app --server=traefik --mode=cli --tls

# HTTPS using Traefik's default self-signed cert (skip cert generation)
just install my-app --server=traefik --mode=cli --tls --no-cert
```

Traefik mounts `proxy/traefik/certs` at `/certs` and loads TLS certificates from `proxy/traefik/dynamic/tls.yml`. `--tls` switches the app router to `websecure` (HTTPS on `HTTPS_PORT`) and auto-generates `proxy/traefik/certs/<domain>.crt`/`.key` via `scripts/certs/create.sh --target traefik` when missing (existing certs are preserved); `--no-cert` skips cert generation and uses Traefik's default cert. Without `--tls` the router uses `web` (HTTP on `HTTP_PORT`).

#### Method 3: Using Nginx

Set up an existing Laravel application with Nginx:

```bash
# HTTP (default)
just install my-app --server=nginx

# HTTPS (generates a local cert when missing)
just install my-app --server=nginx --tls

# FPM mode (HTTP or add --tls)
just install my-app --mode=fpm --server=nginx
```

`--tls` auto-generates `proxy/nginx/certs/<domain>.crt`/`.key` via `scripts/certs/create.sh` (mkcert when available, otherwise self-signed) when missing; existing certs are preserved.

To remove a cert (e.g. when retiring an app), use `scripts/certs/remove.sh` (missing certs exit 0; for Traefik, `proxy/traefik/dynamic/tls.yml` is rewritten from the remaining certs):
```bash
bash scripts/certs/remove.sh my-app.test --target nginx
bash scripts/certs/remove.sh my-app.test --target traefik
bash scripts/certs/remove.sh my-app.test --target both
```

Nginx mounts `proxy/nginx/sites` at `/etc/nginx/conf.d` (using the image's default `nginx.conf`) and `proxy/nginx/certs` at `/etc/nginx/certs`. HTTP sites listen on port 80 only; `--tls` sites listen on both 80 and 443 with SSL (`HTTP_PORT`/`HTTPS_PORT` are published by the container).

#### Method 4: Manual Configuration

1. **Generate service file:**
   ```bash
   just install my-app --runtime=php --php=8.5 --mode=cli --server=caddy --domain=my-app.test
   ```

2. **Add services from stubs:**
   ```bash
   just add mysql redis
   ```

3. **Customize the generated `compose.my-app.yml`:**
   ```yaml
   services:
     my-app:
       build:
         context: ./runtimes/php
         dockerfile: Dockerfile
         args:
           PHP_TAG: '8.5-cli'
       expose:
         - '8000'
       volumes:
         - '${APP_CODE_PATH_HOST}/my-app:/var/www/html'
       networks:
         - sail
   ```
   Traefik routing is generated as dynamic file config (`proxy/traefik/dynamic/my-app.yml`), not labels.

### Application Structure

`just install` expects your existing Laravel application to look like this:

```
www/
└── my-app/                  # Your Laravel application
    ├── app/
    ├── bootstrap/
    ├── config/
    ├── database/
    ├── public/
    ├── resources/
    ├── routes/
    ├── storage/
    ├── tests/
    ├── vendor/
    ├── .env
    ├── artisan
    ├── composer.json
    └── composer.lock
```

### Working with Applications

#### Accessing Application Shell

```bash
# Access application container (Sail-style; bash when available, else sh)
just shell my-app
just bash my-app

# Execute Artisan commands
just artisan my-app migrate
just artisan my-app make:controller UserController

# Raw Docker Compose exec with native options
just exec -e "APP_ENV=testing" my-app php artisan test
```

#### Common Laravel Commands

```bash
# Install dependencies
just composer my-app install

# Run migrations
just artisan my-app migrate

# Generate application key
just artisan my-app key:generate

# Clear caches
just artisan my-app cache:clear
just artisan my-app config:clear
just artisan my-app view:clear

# Run tests
just artisan my-app test
```

## Go Applications

`just install` also supports Sail-style Laravel Go applications via `--runtime=go`. The existing repository at `${APP_CODE_PATH_HOST:-../www}/<service>` must contain:

- `go.mod`
- `main.go`
- `bootstrap/app.go`
- `package.json`

```bash
just install my-app --runtime=go --go=1.27 --server=caddy --domain=my-app.test
just up -d caddy my-app
```

`--go` defaults to `1.27` and must match an existing `runtimes/go/<version>/Dockerfile`. The container runs a single server process (`npm run dev:server`) listening on `SERVER_HOST=0.0.0.0` / `SERVER_PORT=8000` inside the container; it is reachable only through the proxy (no app port is published). There is no FPM mode; `--tls` reuses the existing Caddy, Traefik, and Nginx proxy TLS stubs with TLS terminating at the proxy. The compose stub sets `LARAVEL_SAIL=1` so `laravel-vite-plugin` binds Vite to `0.0.0.0` when run manually. The image does not install the Laravel CLI; use `just go <service> <args...>` to run `go` in the app container (e.g. `just go my-app test ./...`, `just go my-app vet ./...`), or `just run my-app go run . <command>` for app commands.

Queue workers and Vite are not started automatically — run them manually with the existing recipes, and configure/publish Vite ports or HMR yourself (Lardo does not manage them):

```bash
just go my-app test ./...
just run my-app go run . migrate
just npm my-app run build
just shell my-app
```

## Reverse Proxy

### Traefik Configuration

Traefik automatically discovers services through Docker labels and routes traffic accordingly.

#### Dashboard Access

- **URL:** https://dashboard.traefik.test (entrypoint `websecure`, `tls=true`)
- **Authentication:** Basic Auth (configured via `TRAEFIK_DASHBOARD_AUTH_HASH`)
- **Certificate:** uses Traefik's default self-signed cert unless you generate one for `dashboard.traefik.test`:
  ```bash
  bash scripts/certs/create.sh dashboard.traefik.test --target traefik
  ```

Traefik only supports `--mode=cli`; PHP-FPM requires Caddy or Nginx (`--mode=fpm --server=caddy|nginx`).

#### Service Labels (optional)

`just install --server=traefik` writes dynamic file config (`proxy/traefik/dynamic/<service>.yml`), not labels. If you prefer Docker-provider discovery, add labels like these to your service instead:

```yaml
labels:
  - "traefik.enable=true"
  - "traefik.http.routers.my-app.rule=Host(`my-app.test`)"
  - "traefik.http.routers.my-app.entrypoints=web"
  - "traefik.http.services.my-app.loadbalancer.server.port=8000"
```

#### Dynamic Configuration

Create dynamic routing rules in `proxy/traefik/dynamic/`:

```yaml
# proxy/traefik/dynamic/my-app.yml
http:
  routers:
    my-app:
      rule: "Host(`my-app.test`)"
      service: "my-app"
      entrypoints:
        - web
  services:
    my-app:
      loadBalancer:
        servers:
          - url: "http://my-app:8000"
```

Traefik is CLI-only (no FPM); `just install --server=traefik --mode=cli` generates this config with `entrypoints: [web]` and fixed backend `my-app:8000`, and `--tls` switches to `websecure` + `tls: true`.

### Caddy Configuration

Caddy serves HTTP on `:80` by default; `--tls` switches the site to HTTPS using Caddy's internal CA:

```caddyfile
# proxy/caddy/sites/my-app.conf (HTTP)
my-app.test:80 {
    reverse_proxy my-app:8000
}

# proxy/caddy/sites/my-app.conf (HTTPS via --tls)
my-app.test {
    tls internal
    reverse_proxy my-app:8000
}
```

In FPM mode the backend port is fixed at `9000` (`php_fastcgi my-app:9000`); reverse proxy mode uses `my-app:8000`.

Caddy's `--tls` certificates are signed by its internal CA and stored in the `caddy_data` volume. To avoid browser warnings, export and trust `root.crt` from `/data/caddy/pki/authorities/local/root.crt` (e.g. `just docker-compose exec caddy cat /data/caddy/pki/authorities/local/root.crt`).

### Nginx Configuration

Nginx mounts `proxy/nginx/sites` at `/etc/nginx/conf.d` using the image's default `nginx.conf`; generated sites listen on port 80 by default:

- Reverse proxy (CLI mode): `proxy_pass http://my-app:8000`
- PHP-FPM mode: `fastcgi_pass my-app:9000`

`--tls` sites also listen on 443 ssl using `proxy/nginx/certs/<domain>.crt`/`.key` mounted at `/etc/nginx/certs`. `proxy/nginx/sites/00-upgrade-map.conf` defines the shared `map $http_upgrade $connection_upgrade` once; generated site configs reference `$connection_upgrade` without redeclaring the map. Logs go to container stdout/stderr (`just logs nginx`).

## Commands

### Service Management

| Command | Description |
|---------|-------------|
| `just up [OPTIONS] [services...]` | Start services in foreground (`sail up`/`docker compose up`; pass `-d` to detach) |
| `just down [OPTIONS] [services...]` | Stop and remove services |
| `just stop [services...]` | Stop services |
| `just start [services...]` | Start existing services |
| `just restart [services...]` | Restart services |
| `just logs [OPTIONS] [services...]` | View logs (`docker compose logs`; pass `-f` to follow) |
| `just build [OPTIONS] [services...]` | Build service images |
| `just pull [services...]` | Pull service images |
| `just ps [services...]` | List containers |
| `just ls` | List running Compose projects (`docker compose ls`) |
| `just exec [OPTIONS] <service> <command...>` | Execute a command in a running container |
| `just docker-compose <command> ...` | Raw Docker Compose wrapper escape hatch |

`justfile.compose.dist` exposes one recipe per documented Docker Compose subcommand: `alpha`, `attach`, `bridge`, `build`, `commit`, `config`, `cp`, `create`, `down`, `events`, `exec`, `export`, `images`, `kill`, `logs`, `ls`, `pause`, `port`, `ps`, `publish`, `pull`, `push`, `restart`, `rm`, `scale`, `start`, `stats`, `stop`, `top`, `unpause`, `up`, `version`, `volumes`, `wait`, `watch`. Each forwards `"$@"` unchanged to `just docker-compose <command>`, so native Docker Compose flags and service names work directly. `run` is intentionally reserved for Laravel Sail semantics (`just run <service> <command...>`); use `just docker-compose run ...` for native `docker compose run`.

`justfile.sail.dist` adds the Laravel Sail command/alias surface: `artisan` (`art`, `a`), `php`, `composer`, `cpx`, `bin`, `run`, `debug`, `test`, `phpunit`, `pest`, `pint`, `dusk`, `dusk-fails`, `tinker`, `go`, `node`, `npm`, `npx`, `pnpm`, `pnpx`, `yarn`, `bun`, `bunx`, `mysql`, `mariadb`, `psql`, `mongodb`, `redis`, `valkey`, `shell` (`bash`), `root-shell` (`root-bash`), `share`, and `open`.

### Docker Compose Wrapper

`just docker-compose <command> ...` is the raw escape hatch that calls `scripts/docker-compose.sh` with any Docker Compose command or option. `justfile.compose.dist` maps every documented Docker Compose subcommand (except `run`, which is shadowed by Sail) to `just docker-compose <command> "$@"`, so `just <command> ...` mirrors the official CLI; `just exec` is the Compose exec command.

The wrapper loads every `compose.*.yml` file in the project root and forwards all arguments unchanged to `docker compose`; service names are native Docker Compose service names. Every Docker Compose command and option is supported natively (no wrapper allowlist). Use standard Docker Compose ordering with options before service names:

```bash
just up --build my-app mysql
just logs --tail 100 my-app
just exec -u sail my-app php artisan migrate
just docker-compose run --rm my-app php artisan migrate
just pull my-app
```

The wrapper works from any directory, preserves argument quoting and Docker exit codes, does not echo argument or option values, and exits with a clear error if no `compose.*.yml` files exist. All compose files are loaded together, so keep service names unique and compose files valid.

### Laravel Sail Compatibility

`justfile.sail.dist` mirrors all Sail CLI commands and aliases, `justfile.compose.dist` mirrors the Compose CLI (including the Compose fallback commands Sail forwards), and `justfile` contains only global settings, help/default, and Lardo-specific scripts.

| Sail | `just` |
|------|--------|
| `sail up` | `just up` (foreground by default, same as Sail; use `just up -d` to detach) |
| `sail down` | `just down` |
| `sail stop` | `just stop` |
| `sail restart` | `just restart` |
| `sail ps` | `just ps` |
| `sail build --no-cache` | `just build --no-cache` |
| `sail logs` | `just logs` (no forced `-f`; use `just logs -f`) |
| `sail exec` | `just exec` |
| `sail artisan ...` | `just artisan <service> ...` (aliases `art`, `a`) |
| `sail php ...` | `just php <service> ...` |
| `sail composer ...` | `just composer <service> ...` |
| `sail cpx ...` | `just cpx <service> ...` |
| `sail bin ...` | `just bin <service> <command> ...` |
| `sail run ...` | `just run <service> <command> ...` |
| `sail debug ...` | `just debug <service> ...` |
| `sail test ...` | `just test <service> ...` |
| `sail phpunit ...` | `just phpunit <service> ...` |
| `sail pest ...` | `just pest <service> ...` |
| `sail pint ...` | `just pint <service> ...` |
| `sail dusk ...` | `just dusk <service> ...` |
| `sail dusk:fails` | `just dusk-fails <service> ...` |
| `sail tinker` | `just tinker <service> ...` |
| `sail node/npm/npx/pnpm/pnpx/yarn/bun/bunx ...` | `just node/npm/npx/pnpm/pnpx/yarn/bun/bunx <service> ...` |
| `sail mysql/mariadb/psql/mongodb/redis/valkey` | `just mysql/mariadb/psql/mongodb/redis/valkey` |
| `sail shell` / `sail bash` | `just shell <service> ...` / `just bash <service> ...` |
| `sail root-shell` / `sail root-bash` | `just root-shell <service> ...` / `just root-bash <service> ...` |
| `sail share` | `just share <service> ...` |
| `sail open` | `just open <service> ...` |
| `sail help` | `just help` |

Minimal-surface rule: use the same command name as Sail and only add the Laravel `<service>` as the first argument for app commands; there are no Lardo-only aliases. `sail up` maps to `just up` (foreground by default, same as Sail; `just up -d` starts detached) and `just logs` does not force `-f` (use `just logs -f`).

Lardo can have several Laravel services (`my-app`, `my-api`, `my-shop`...), so every app-targeting Sail recipe takes the Laravel service name as its first argument: `just artisan my-app migrate`, `just shell my-app`, `just run my-app php -v`, `just share my-app`, `just open my-app`, `just dusk my-app`, `just dusk-fails my-app`. `APP_USER` (default `sail`) is honored (`APP_USER=custom just shell my-app`); there is no app-service auto-detection env variable. Database CLI commands (`just mysql`, `just mariadb`, `just psql`, `just mongodb`, `just redis`, `just valkey`) target their canonical DB service names and take no app service argument. Compose commands accept optional service names and target all services when omitted (`just up`, `just down`, `just logs`, `just ps`), matching Sail; `just exec` requires a service argument per Docker Compose syntax.

`just run <service> <command>` executes a command inside the app container; use `just docker-compose run --rm my-app ...` for native `docker compose run`. `just docker-compose` is Lardo's host-side raw wrapper, not Sail's in-container `docker-compose` branch. `sail help` maps to `just help`, while `just -h`/`just --help` are `just`'s own flags; `sail dusk:fails` maps to `just dusk-fails` because `just` recipe names cannot contain `:`.

`just` loads `.env` (with shell environment variables taking precedence) for `APP_URL`, `APP_PORT`, `SAIL_SHARE_*`, and `APP_USER`, so `just share`/`just open`/Sail recipes see the same values as Sail.

Sail-style recipes (`artisan`, `php`, `composer`, `bin`, `run`, `go`, `npm`, `mysql`, ...) use `scripts/lib/sail-exec.sh`: they add `-T` to `docker compose exec` when stdin is not a TTY (CI/pipes) and forward `COLORTERM` into the container when set (inserted right after `exec`, matching Sail), matching Sail. `just artisan <service> schedule:run` always adds `-T`; `just cpx <service> ...` checks the container PHP version first and rejects PHP < 8.2; `just mongodb` uses `MONGODB_USERNAME`/`MONGODB_PASSWORD` with `MONGODB_INITDB_ROOT_*` fallback. Raw `just exec` remains argument-transparent (no automatic `-T`/`COLORTERM`).

### Application Management

| Command | Description |
|---------|-------------|
| `just install <service> [flags]` | Set up an existing Laravel repo (flags or interactive prompts; `--runtime=php` default, `--runtime=go` for Go) |
| `just add <service...>` | Generate `compose.<service>.yml` from `stubs/services/<service>.stub` |
| `just shell <service>` / `just bash <service>` | Access container shell (Sail-style, first arg is the Laravel service) |
| `just artisan <service> <args...>` | Run Artisan commands (`just art`/`just a` aliases) |
| `just composer <service> <args...>` | Run Composer |
| `just cpx <service> <args...>` | Run Composer package executor (PHP 8.2+) |
| `just node <service> <args...>` | Run Node |
| `just npm <service> <args...>` | Run npm |
| `just php <service> <args...>` | Run PHP |
| `just run <service> <command...>` | Run a command in the app container (Sail semantics) |
| `just go <service> <args...>` | Run `go` in a Go app container |
| `just exec [OPTIONS] <service> <command...>` | Raw Docker Compose exec |

### Container Exec Options

Syntax: `just exec [OPTIONS] <service> <command...>` (raw Compose exec; no Lardo-only helper aliases). Use `just shell <service>`, `just artisan <service> ...`, `just php <service> ...`, etc. for Sail-style commands with `-u ${APP_USER:-sail}`.

Docker Compose's native `exec` options are supported directly (`-d/--detach`, `-e/--env`, `--index`, `-T/--no-tty`, `--privileged`, `-u/--user`, `-w/--workdir`, `--dry-run`, and future Compose options); both `--flag value` and `--flag=value` follow Docker Compose behavior. Options go before the service/command per Docker Compose syntax. Arguments are preserved literally through `just` and the wrapper (no `eval`), env values are not printed by the wrapper, and Docker exit codes are propagated.

```bash
just exec -u sail my-app php artisan migrate
just exec -e "APP_ENV=testing" my-app php artisan test
just exec --workdir /var/www/html my-app ls -la
just exec --dry-run my-app php -v
```

### Network & Cleanup

Use native Docker Compose commands for network/container inspection and cleanup (`just ps`, `just logs`, `just down`, `just docker-compose ...`). Lardo-specific helper commands (`network`, `clean`, `reset`, `stop-all`, `restart-all`, `add-host`, `remove-host`, `compose-files`) were removed from `justfile` and can be re-added when needed; see `scripts/hosts/add.sh` / `scripts/hosts/remove.sh` for hosts management scripts.

### Examples

#### Using Caddy (Recommended)
```bash
# Set up and start Laravel service with Caddy
just install my-app --runtime=php --php=8.5 --mode=cli --server=caddy --domain=my-app.test
just add mysql redis
just up -d caddy my-app mysql redis

# Access application
# Add to hosts: 127.0.0.1 my-app.test
# Open: http://my-app.test
```

#### Using Traefik
```bash
# Set up and start Laravel service with Traefik (CLI only, HTTP)
just install my-app --runtime=php --php=8.5 --mode=cli --server=traefik --domain=my-app.test
# Or enable HTTPS with --tls (auto-generates a cert; add --no-cert for Traefik's default cert)
# just install my-app --runtime=php --php=8.5 --mode=cli --server=traefik --tls --domain=my-app.test
just add mysql redis
just up -d traefik my-app mysql redis

# Access Traefik dashboard: https://dashboard.traefik.test (basic auth; self-signed cert unless generated)
# Access application: http://my-app.test
```

#### Working with Applications
```bash
# View logs (native Compose ordering)
just logs --tail 100 my-app

# Access shell
just shell my-app

# Run Laravel commands
just artisan my-app migrate
just composer my-app install

# Clean up
just down my-app
```

## Troubleshooting

### Common Issues

#### Port Conflicts

**Problem:** Port already in use
```
Error: bind: address already in use
```

**Solution:** Change ports in `.env`:
```bash
HTTP_PORT=8080
HTTPS_PORT=8443
```

#### DNS Resolution

**Problem:** Domain not resolving
```
This site can't be reached
```

**Solution 1:** Add to your hosts file (requires admin rights):

Using the built-in hosts scripts (re-add `just add-host` if needed):
```bash
bash scripts/hosts/add.sh my-app.test
bash scripts/hosts/add.sh dashboard.traefik.test
```

Or manually edit hosts file:
```bash
# /etc/hosts (Linux/macOS) or C:\Windows\System32\drivers\etc\hosts (Windows)
127.0.0.1 my-app.test dashboard.traefik.test
```

**Solution 2:** Use Chrome host resolver rules (no admin rights required):

If you don't have admin rights to modify the hosts file, you can use Chrome's host resolver rules:

```bash
# Windows
"C:\Program Files\Google\Chrome\Application\chrome.exe" --host-resolver-rules="MAP *.test 127.0.0.1"

# macOS
/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome --host-resolver-rules="MAP *.test 127.0.0.1"

# Linux
google-chrome --host-resolver-rules="MAP *.test 127.0.0.1"
```

This maps all domains matching your `WILDCARD_DOMAIN` pattern to localhost. Replace `*.test` with your actual `WILDCARD_DOMAIN` value from `.env`.

**Alternative:** Create a Chrome shortcut with the host resolver rules:
1. Right-click Chrome shortcut → Properties
2. Add to Target: `--host-resolver-rules="MAP *.test 127.0.0.1"`
3. Save and use this shortcut to launch Chrome

#### Service Not Accessible

**Problem:** 404 from Traefik

**Solution:** Check the generated dynamic config `proxy/traefik/dynamic/my-app.yml` (or the labels if you use the Docker provider):
```yaml
http:
  routers:
    my-app:
      rule: "Host(`my-app.test`)"
      service: my-app
      entrypoints:
        - web
  services:
    my-app:
      loadBalancer:
        servers:
          - url: "http://my-app:8000"
```

#### Permission Issues

**Problem:** Permission denied in containers

**Solution:** Use sail user:
```bash
just composer my-app install
```

### Debug Commands

```bash
# Check service status
just ps

# View service logs
just logs traefik
just logs my-app

# Inspect network
docker network ls | grep proxy
docker network inspect proxy

# Check container processes
docker ps --filter "network=proxy"

# Test connectivity
just exec my-app curl -kI https://dashboard.traefik.test
```

### Getting Help

- Review service logs: `just logs <service>`
- Inspect network configuration: `docker network inspect proxy`
- Check the project repository: https://gitlab.com/hmt-packages/laradock

---

## License

This project is open-sourced software licensed under the [MIT license](https://opensource.org/licenses/MIT).