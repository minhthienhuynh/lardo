# Laravel Docker Environment

<p align="center">
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Laravel-Ready-green.svg" alt="Laravel Ready"></a>
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Docker-Compose-blue.svg" alt="Docker Compose"></a>
<a href="https://gitlab.com/hmt-packages/laradock"><img src="https://img.shields.io/badge/Traefik-v3-orange.svg" alt="Traefik v3"></a>
</p>

## Introduction

A full PHP development environment for Docker. It supports a variety of common services, all pre-configured to provide a wonderful PHP development environment.

**Features:**
- 🚀 **Multi-Application Support** - Run multiple Laravel applications simultaneously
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

   **Or with Traefik (CLI only, HTTP):**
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
├── runtimes/           # Runtime images (php/, sail/)
├── scripts/            # Automation scripts (generate/, hosts/, install/, lib/)
├── stubs/              # Templates (apps/php/, services/, proxy/)
├── .env                # Environment variables
├── justfile            # Task runner commands
└── compose.*.yml       # Docker Compose service definitions

www/                    # Your Laravel applications (same level as docker-env)
├── blog/               # Laravel application
├── api/                # Another Laravel application
└── shop/               # Yet another Laravel application
```

### Environment Configuration

The `.env` file contains all the configuration options:

```bash
# Proxy Ports
HTTP_PORT=80
HTTPS_PORT=443
DASHBOARD_PORT=8080

# Traefik Dashboard Authentication
DASHBOARD_AUTH_HASH=admin:$2y$10$...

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
```

## Services

### Available Services

This environment provides a comprehensive set of services through Docker Compose:

#### Web Servers
- **Caddy** - Modern web server (HTTP reverse proxy)
- **Nginx** - High-performance web server
- **Traefik** - Cloud-native reverse proxy

#### PHP Runtimes
- **PHP-FPM** - FastCGI Process Manager (7.4, 8.0, 8.1, 8.2, 8.3, 8.4, 8.5)
- **PHP-CLI** - Command Line Interface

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
- **MinIO** - S3-compatible object storage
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

`just install` configures an **existing** Laravel application at `${APP_CODE_PATH_HOST:-../www}/<service>` (default `../www/my-app`). It generates `compose.<service>.yml`, the proxy config, and adds a hosts entry. Run it with flags or interactively (missing values are prompted when stdin is a TTY; control with `LARDO_INTERACTIVE=auto|always|never`).

#### Method 1: Using Caddy (Recommended)

Set up an existing Laravel application with Caddy web server:

```bash
# Interactive prompts (or pass flags)
just install my-app

# CLI mode (Artisan serve)
just install my-app --runtime=php --php=8.5 --mode=cli --server=caddy --domain=my-app.test

# FPM mode (PHP-FPM + Caddy)
just install my-app --runtime=php --php=8.5 --mode=fpm --server=caddy --domain=my-app.test
```

`--force` re-runs setup and overwrites an existing `compose.<service>.yml` and proxy config:
```bash
just install my-app --force
```

Without `--force`, install refuses if either `compose.<service>.yml` or the target proxy config already exists and creates nothing.

#### Method 2: Using Traefik

Set up an existing Laravel application with Traefik (HTTP, CLI only):

```bash
just install my-app --server=traefik --mode=cli
```

Traefik is CLI-only (`--mode=fpm` is rejected with a clear error). `just install --server=traefik` writes dynamic file config `proxy/traefik/dynamic/<service>.yml` using the `web` (HTTP) entrypoint and fixed backend `my-app:8000`.

#### Method 3: Using Nginx

Set up an existing Laravel application with Nginx (HTTP):

```bash
# Reverse proxy (CLI mode)
just install my-app --server=nginx

# FPM mode
just install my-app --mode=fpm --server=nginx
```

Nginx keeps the custom `proxy/nginx/nginx.conf` (mounted read-only) which includes `/etc/nginx/sites-available/*.conf`; `proxy/nginx/sites` is mounted at `/etc/nginx/sites-available`. Generated HTTP sites listen on port 80 only. `proxy/nginx/sites/00-upgrade-map.conf` defines the shared `map $http_upgrade $connection_upgrade` once so generated sites don't duplicate it.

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
└── my-app/                 # Your Laravel application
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

## Reverse Proxy

### Traefik Configuration

Traefik automatically discovers services through Docker labels and routes traffic accordingly. For apps set up with `just install --server=traefik`, routing is written as dynamic file config in `proxy/traefik/dynamic/` (see below). Traefik only supports CLI mode; PHP-FPM requires Caddy or Nginx.

#### Dashboard Access

- **URL:** http://traefik.test:8080
- **Authentication:** Basic Auth (configured via `DASHBOARD_AUTH_HASH`)

#### Service Labels (optional)

If you prefer Docker-provider discovery instead of dynamic file config, add these labels to your services:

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
      service: my-app
      entrypoints:
        - web
  services:
    my-app:
      loadBalancer:
        servers:
          - url: "http://my-app:8000"
```

Traefik is CLI-only (no FPM); `just install --server=traefik --mode=cli` generates this config with `entrypoints: [web]` and fixed backend `my-app:8000`.

### Caddy Configuration

Caddy serves HTTP on `:80` by default:

```caddyfile
# proxy/caddy/sites/my-app.conf
my-app.test:80 {
    reverse_proxy my-app:8000
}
```

In FPM mode the backend port is fixed at `9000` (`php_fastcgi my-app:9000`); reverse proxy mode uses `my-app:8000`.

### Nginx Configuration

Nginx uses the custom `proxy/nginx/nginx.conf` mounted read-only, which includes `/etc/nginx/sites-available/*.conf`; `proxy/nginx/sites` is mounted at `/etc/nginx/sites-available`. Generated sites listen on port 80 only:

- Reverse proxy (CLI mode): `proxy_pass http://my-app:8000`
- PHP-FPM mode: `fastcgi_pass my-app:9000`

`proxy/nginx/sites/00-upgrade-map.conf` defines the shared `map $http_upgrade $connection_upgrade` once; generated site configs reference `$connection_upgrade` without redeclaring the map.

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

`justfile.sail.dist` adds the Laravel Sail command/alias surface: `artisan` (`art`, `a`), `php`, `composer`, `cpx`, `bin`, `run`, `debug`, `test`, `phpunit`, `pest`, `pint`, `dusk`, `dusk-fails`, `tinker`, `node`, `npm`, `npx`, `pnpm`, `pnpx`, `yarn`, `bun`, `bunx`, `mysql`, `mariadb`, `psql`, `mongodb`, `redis`, `valkey`, `shell` (`bash`), `root-shell` (`root-bash`), `share`, and `open`.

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

### Application Management

| Command | Description |
|---------|-------------|
| `just install <service> [flags]` | Set up an existing Laravel repo (flags or interactive prompts) |
| `just add <service...>` | Generate `compose.<service>.yml` from `stubs/services/<service>.stub` |
| `just add-host <domain> [service]` / `just remove-host <domain> [service]` | Manage hosts file entries |
| `just shell <service>` / `just bash <service>` | Access container shell (Sail-style, first arg is the Laravel service) |
| `just artisan <service> <args...>` | Run Artisan commands (`just art`/`just a` aliases) |
| `just composer <service> <args...>` | Run Composer |
| `just cpx <service> <args...>` | Run Composer package executor (PHP 8.2+) |
| `just node <service> <args...>` | Run Node |
| `just npm <service> <args...>` | Run npm |
| `just php <service> <args...>` | Run PHP |
| `just run <service> <command...>` | Run a command in the app container (Sail semantics) |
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

Use native Docker Compose commands for network/container inspection and cleanup (`just ps`, `just logs`, `just down`, `just docker-compose ...`). Hosts management is available via `just add-host` / `just remove-host` (backed by `scripts/hosts/add.sh` / `scripts/hosts/remove.sh`). Lardo-specific helper commands (`network`, `clean`, `reset`, `stop-all`, `restart-all`, `compose-files`) were removed from `justfile` and can be re-added when needed.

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
just add mysql redis
just up -d traefik my-app mysql redis

# Access Traefik dashboard: http://traefik.test:8080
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
DASHBOARD_PORT=8081
```

#### DNS Resolution

**Problem:** Domain not resolving
```
This site can't be reached
```

**Solution 1:** Add to your hosts file (requires admin rights):

Using the built-in command:
```bash
just add-host my-app.test
just add-host traefik.test
```

Or manually edit hosts file:
```bash
# /etc/hosts (Linux/macOS) or C:\Windows\System32\drivers\etc\hosts (Windows)
127.0.0.1 my-app.test traefik.test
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
just exec my-app curl -I http://traefik.test:8080
```

### Getting Help

- Review service logs: `just logs <service>`
- Inspect network configuration: `docker network inspect proxy`
- Check the project repository: https://gitlab.com/hmt-packages/laradock

---

## License

This project is open-sourced software licensed under the [MIT license](https://opensource.org/licenses/MIT).