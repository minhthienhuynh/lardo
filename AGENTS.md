# Lardo

This file provides guidance to coding agents working with code in this repository. Lardo/Laradock is a Docker-based PHP/Laravel development environment. It orchestrates containers via Docker Compose using `just` as the task runner, with Traefik v3, Caddy, or Nginx as the reverse proxy. All services share the `proxy` network.

## Project Layout

- `compose.*.yml` — generated service definitions (all join the `sail`/`proxy` network).
- `proxy/` — live reverse-proxy configuration (`caddy/`, `nginx/`, `traefik/`); generated site/dynamic files stay gitignored locally.
- `runtimes/` — container images (`php/`, `rust/`, `sail/7.4/`, `sail/8.x/`).
- `scripts/` — automation: `install.sh` dispatcher, `install/<runtime>.sh`, `generate/` generators, `certs/` TLS scripts, `hosts/` hosts-file scripts, `lib/` shared helpers.
- `stubs/` — templates: `apps/<runtime>/` variant stubs (e.g. `apps/php/laravel.cli.stub`, `apps/rust/laravel.stub`), `services/`, `proxy/{caddy,nginx,traefik}/`, plus `compose.stub` wrapper.
- `justfile`, `justfile.compose.dist`, `justfile.sail.dist` — task runner (Compose + Sail surfaces).
- `tests/` — regression suites (`docker-scripts-test.sh`, `setup-scripts-test.sh`, `layout-test.sh`).

## Commands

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
just cargo <service> <args...>          # Run cargo as sail user
just php <service> <args...>            # Run php as sail user
just npm <service> <args...>            # Run npm as sail user
just run <service> <command...>         # Run a command in app container (Sail semantics)
just docker-compose <command> ...       # Raw Docker Compose wrapper escape hatch

# Setting up apps and services (generates compose.<name>.yml + proxy config)
just install <service> [--runtime=php|rust] [--php=<ver>] [--rust=<ver>] [--mode=cli|fpm] [--server=caddy|traefik|nginx] [--tls] [--no-cert] [--force] [--domain=<domain>]
just install my-app --runtime=rust --rust=1.99 --server=caddy --domain=my-app.test
just add <service...>        # Generate compose.<service>.yml from stubs/services/<service>.stub

# Tests
bash tests/docker-scripts-test.sh
bash tests/setup-scripts-test.sh
bash tests/layout-test.sh
```

## Architecture

### Dynamic compose assembly

There is no monolithic `docker-compose.yml`. Services are defined in separate `compose.<name>.yml` files. `scripts/docker-compose.sh` loads every `compose.*.yml` in the project root, passes them as `-f` arguments, and `exec`s `docker compose "$@"`; it performs no service mapping or argument parsing. Each service compose file connects to the `proxy` network via the `sail` network alias.

Service names and options are resolved natively by Docker Compose; options should follow Docker Compose ordering (before service names). The wrapper resolves the project root, works from any cwd, errors when no compose files exist, does not log argument values, and preserves exit codes.

The old exec wrapper script no longer exists; exec commands flow through `docker compose exec` natively using all compose files. `just exec` is the Sail/Compose exec command; there are no Lardo-only exec helper aliases, legacy helper aliases, or build-and-start helper.

`justfile` imports `./justfile.compose.dist` and `./justfile.sail.dist`, sets global settings (`set shell := ["bash", "-c"]`, `set positional-arguments`, `set dotenv-load := true`), owns `help`/`default` (with `default` first among recipes so bare `just` prints help), and contains only `install`/`add` plus Lardo-specific recipes. It no longer overrides `up`/`logs`, has no legacy helper recipes, and uses Sail-style commands with a required `<service>` argument. Forwarding recipes use `"$@"` / `"${@:2}"` instead of `{{args}}`. Old helper recipes (`status`, `network`, `clean`, `reset`, `stop-all`, `restart-all`, `add-host`, `remove-host`, `compose-files`) were removed and can be re-added when needed.

`justfile.compose.dist` maps every documented Docker Compose subcommand (except `run`, shadowed by Sail) to Lardo primitives, covering both Compose CLI parity and the Compose fallback commands Sail forwards; `justfile.sail.dist` maps every Laravel Sail CLI command/alias with required Laravel service first arg for app commands; Sail recipes honor `APP_USER` (default `sail`, loaded from `.env` via `dotenv-load`); `just dusk-fails` maps Sail `dusk:fails`. Neither dist file contains `set` directives or `help`/`default`. Note the complete Sail command surface: explicit Sail commands in `justfile.sail.dist` plus Compose fallback names (`up`, `down`, `stop`, `restart`, `ps`, `build`, `logs`, `exec`, etc.) from `justfile.compose.dist`, with documented exceptions (`just run` = Sail, `just docker-compose run` = Compose run; `just docker-compose` = host raw wrapper; `just dusk-fails` = `dusk:fails`; `just -h`/`--help` are just's own flags). No Lardo-only helper aliases or legacy build-and-start helper remain.

**To modify a service's container config**, edit its compose file directly.

### Service generation pipeline

Existing app repos are set up via `just install` and service stubs via `just add`:

1. `scripts/install.sh` — parses generic flags (`service`, `--runtime`) and dispatches to `scripts/install/<runtime>.sh`, forwarding runtime-specific flags; runtime installers parse their own flags and validate inputs (`scripts/install/php.sh` checks the existing repo at `${APP_CODE_PATH_HOST:-../www}/<service>` for `artisan` + `composer.json`; `scripts/install/rust.sh` checks `Cargo.toml`, `src/main.rs`, `src/app.rs`, `package.json`, defaults to `--rust=1.99`, rejects `--mode`, and calls `install_app ... rust laravel ... cli`)
2. `scripts/lib/wrap-stub.sh` — shared helper that substitutes `{{SERVICE}}`/`{{PHP_VERSION}}`/`{{RUST_VERSION}}`, wraps a stub in `stubs/compose.stub`, and refuses to overwrite an existing output file unless force is set (`render_template` lives in `scripts/lib/render-template.sh`; `validate.sh`/`prompt.sh` hold shared validation and prompt helpers; `scripts/lib/tls-config.sh` provides `write_traefik_tls_yml` used by the cert scripts)
3. `scripts/generate/app-compose.sh` — runtime/variant-aware app compose generator (`app-compose.sh <service> <runtime> <variant> <version> [domain] [force]`) using `stubs/apps/<runtime>/<variant>.stub`
4. `scripts/generate/service-compose.sh` — `just add <service...>` generator using `stubs/services/<service>.stub`
5. `scripts/generate/caddy-config.sh` — `caddy-config.sh <service> <domain> [stub]` generates `proxy/caddy/sites/<name>.conf`; stubs are `reverse-proxy.conf.stub`/`php-fpm.conf.stub` (HTTP, `{{DOMAIN}}:80`, fixed backend `{{SERVICE}}:8000` / `{{SERVICE}}:9000`) and `reverse-proxy-tls.conf.stub`/`php-fpm-tls.conf.stub` (bare `{{DOMAIN}}` + `tls internal`); it renders only `SERVICE`/`DOMAIN`
6. `scripts/generate/traefik-config.sh` — `traefik-config.sh <service> <domain> [stub]` generates `proxy/traefik/dynamic/<name>.yml` from `stubs/proxy/traefik/reverse-proxy.yml.stub` (or `reverse-proxy-tls.yml.stub` with `--tls`); backend port is fixed at `{{SERVICE}}:8000` (Traefik is CLI-only)
7. `scripts/generate/nginx-config.sh` — `nginx-config.sh <service> <domain> [stub]` generates `proxy/nginx/sites/<name>.conf` from `stubs/proxy/nginx/reverse-proxy.conf.stub` / `php-fpm.conf.stub` (HTTP, listen on 80 only, fixed backend `{{SERVICE}}:8000` / `{{SERVICE}}:9000`) or `reverse-proxy-tls.conf.stub` / `php-fpm-tls.conf.stub` (TLS, listen on 80 + 443 ssl with `/etc/nginx/certs/<domain>.crt`/`.key`); it renders only `SERVICE`/`DOMAIN`

`scripts/install/php.sh` validates the PHP repo, pre-checks that `compose.<service>.yml` and the target proxy config do not exist (unless `--force`), calls the app compose generator, then `scripts/lib/install-common.sh` (`resolve_domain`, `validate_proxy_options`, `apply_proxy_config`) which selects the proxy stub, generates certs when needed, calls the proxy config generator, and adds the hosts entry for the selected domain. Without `--force`, an existing compose file or proxy config causes install to refuse before creating anything; `--force` overwrites both (certs are kept unless missing). Defaults are `--php=8.5`, `--mode=cli`, `--server=caddy`; `--mode=fpm` is rejected for Traefik (`fpm mode requires --server=caddy or nginx (Traefik does not proxy FastCGI)`). Missing values are prompted interactively when stdin is available, controlled by `LARDO_INTERACTIVE` (`auto` default, `always`, or `never`). Future runtimes add `scripts/install/<runtime>.sh` and `stubs/apps/<runtime>/...` without touching the generic scripts. `--tls` is supported for `caddy`, `traefik`, and `nginx`. For Traefik, `--tls` selects `stubs/proxy/traefik/reverse-proxy-tls.yml.stub` (`websecure` + `tls: true`) and auto-generates missing `proxy/traefik/certs/<domain>.crt`/`.key` via `scripts/certs/create.sh --target traefik` (preserving existing certs); `--tls --no-cert` skips cert generation and uses Traefik's default cert; the default `stubs/proxy/traefik/reverse-proxy.yml.stub` uses the `web` entrypoint (HTTP). For Caddy, `--tls` selects the `*-tls.conf.stub` variant (`tls internal`, internal CA certs stored in the `caddy_data` volume). For Nginx, `--tls` selects the `*-tls.conf.stub` variant and auto-generates certs when missing.

**When adding a new PHP extension build arg**, update both `stubs/apps/php/laravel.cli.stub` and `stubs/apps/php/laravel.fpm.stub` (they share the same arg set but differ in PHP tag, WORKDIR, and supervisor command).

### PHP Dockerfile (`runtimes/php/Dockerfile`)

Single multi-stage Alpine build. PHP extensions are opt-in via build args (`INSTALL_BCMATH`, `INSTALL_GRPC`, etc.) using `mlocati/php-extension-installer`. Composer and Node are copied from their respective official images. `cpx` is installed globally via Composer on PHP 8.2+ (`cpx/cpx:^2.0` on 8.3+, `^1.0` on 8.2) and skipped on older PHP versions. `runtimes/sail/8.x/Dockerfile` is reference-only and keeps upstream cpx setup. The entrypoint is `start-container`, which runs supervisord (defaults to `artisan serve` on port 8000 for CLI mode, or `php-fpm -F` for FPM mode) or executes a passed command directly.

`just install` defaults to `--php=8.5` (validated as `X.Y`).

- **CLI mode**: `PHP_TAG=8.5-cli`, exposes port 8000, `SUPERVISOR_PHP_COMMAND=artisan serve`
- **FPM mode**: `PHP_TAG=8.5-fpm`, exposes port 9000, `SUPERVISOR_PHP_COMMAND=php-fpm -F`

### Rust runtime (`runtimes/rust/1.99/`)

Single multi-stage Alpine build: final image `rust:${RUST_VERSION}-alpine` (default `1.99`), with Node 24 copied from `node:${NODE_VERSION}-alpine` so `npm` is available. Installs `ca-certificates`, `git`, `gosu`, `supervisor`, `shadow`, `bash`, and `tzdata`; sets `TZ=UTC` and `CARGO_HOME=/home/sail/.cargo`; registers the workspace in system `git safe.directory`. Creates user `sail` (uid 1337) with `WWWGROUP` default `1000` using a non-unique group so host GIDs that already exist in Alpine do not fail the build, and `chown`s `/home/sail` to `sail:sail`.

`start-container` validates `SUPERVISOR_RUST_USER` is `sail` or `root`, remaps the `sail` UID to `WWWUSER` when provided (re-chowning `/home/sail`), ensures `CARGO_HOME` exists and is owned by `sail`, then executes passed arguments via `gosu sail` (or directly for `root`) or starts supervisord. `supervisord.conf` runs one `[program:rust]` as `SUPERVISOR_RUST_USER` in `WORKDIR` with `HOME=/home/sail`, `CARGO_HOME=/home/sail/.cargo`, stdout/stderr logs, and process-group shutdown (`stopasgroup`, `killasgroup`, `stopwaitsecs=25`).

`stubs/apps/rust/laravel.stub` mounts `${APP_CODE_PATH_HOST}/<service>` at `/var/www/html`, exposes port `8000` only (`expose`, no host `ports`), and sets `LARAVEL_SAIL=1`, `SERVER_HOST=0.0.0.0`, `SERVER_PORT=8000`, `SUPERVISOR_RUST_USER=sail`, and `SUPERVISOR_RUST_COMMAND="npm run dev:server"`. There is no FPM mode or Rust-specific TLS stub; `--tls` reuses the existing Caddy/Nginx/Traefik reverse-proxy TLS stubs and `--no-cert` remains Traefik-only. `just cargo <service> <args...>` runs `cargo` as `${APP_USER:-sail}`; `just npm` and `just run` cover manual Node and server commands. Dependencies (`npm install`), queue worker, scheduler, and Vite are not started automatically.

### Reverse proxy — one proxy at a time

**Traefik** (`compose.traefik.yml`): Docker socket mounted for auto-discovery via labels. Dynamic file config in `proxy/traefik/dynamic/` via `--providers.file.directory=/dynamic`. Traefik is CLI-only (`--mode=cli`; FPM is rejected — use Caddy/Nginx). Entrypoints `web` (HTTP) and `websecure` (HTTPS); no global HTTP→HTTPS redirect — per-app routers choose the entrypoint (`just install --server=traefik --mode=cli --tls` for HTTPS). Backend port is fixed at `{{SERVICE}}:8000`. TLS certs loaded from `proxy/traefik/dynamic/tls.yml` with certs mounted at `/certs`. Dashboard at `https://dashboard.traefik.test` (entrypoint `websecure`, basic auth; the old `DASHBOARD_PORT` mapping was removed since `api.insecure=false`). Uses Traefik's default cert unless a cert for `dashboard.traefik.test` is generated.

**Caddy** (`compose.caddy.yml`): `proxy/caddy/Caddyfile` imports `proxy/caddy/sites/*.conf`. Simpler — no Docker socket needed. Mounts `$PWD/../www` to serve app code and a `caddy_data` volume for Caddy state. HTTP stubs bind `{{DOMAIN}}:80`; `--tls` stubs use bare `{{DOMAIN}}` + `tls internal` (internal CA at `/data/caddy/pki/authorities/local/root.crt`). Backend ports are fixed: `{{SERVICE}}:8000` (reverse proxy) and `{{SERVICE}}:9000` (PHP-FPM). Logs go to container stdout/stderr (`just logs caddy`).

**Nginx** (`compose.nginx.yml`): `proxy/nginx/sites` is mounted at `/etc/nginx/conf.d` (image default `nginx.conf` includes `/etc/nginx/conf.d/*.conf`); `proxy/nginx/sites/00-upgrade-map.conf` defines the shared `map $http_upgrade $connection_upgrade`. Supports HTTP reverse proxy (`proxy_pass`) and PHP-FPM (`fastcgi_pass`). HTTP stubs listen on 80 only; `--tls` stubs listen on 80 + 443 ssl using `/etc/nginx/certs/<domain>.crt`/`.key` (mounted from `proxy/nginx/certs`). `--tls` auto-generates missing certs via `scripts/certs/create.sh --target nginx` and preserves existing certs. No host `logs/nginx` mount — proxy logs go to container stdout/stderr (`just logs nginx`).

### Container user model

The `sail` user (uid 1337) runs PHP and Rust runtime processes inside containers. Sail-style recipes (`artisan`, `php`, `cargo`, `npm`, `shell`, ...) pass `-u ${APP_USER:-sail}` (default `sail`); raw `just exec` passes no user unless you specify `-u`. Runtime `start-container` scripts prepare permissions: the PHP entrypoint adjusts `storage`/`bootstrap/cache` and `/.composer`, while the Rust entrypoint remaps `sail` to `WWWUSER` when set and `chown`s `/home/sail` and `CARGO_HOME` to `sail`.

### Generated files are gitignored

`compose.*.yml`, `proxy/caddy/sites/*.conf`, `proxy/nginx/sites/*.conf`, `proxy/nginx/certs/`, `proxy/traefik/certs/`, and `proxy/traefik/dynamic/*.yml` are all in `.gitignore`. These are generated locally per developer. `proxy/nginx/sites/00-upgrade-map.conf` is tracked (force-added despite the `*.conf` rule) and `.gitkeep` files keep the empty config directories in git.

## Conventions

- Check sibling scripts/stubs before adding new code and match existing patterns. Be disciplined about new folders/files: organize cleanly by domain/runtime/proxy (e.g. `scripts/install/<runtime>.sh`, `stubs/apps/<runtime>/`), group small related helpers together instead of splitting every helper into its own file, and keep a stub and its generator/installer naming consistent.
- Keep installers and generators lean and single-purpose. Prefer direct domain names and shallow structure over speculative abstractions; shared flow belongs in `scripts/lib/` (e.g. `scripts/lib/install-common.sh`, `scripts/lib/tls-config.sh`).
- Use comments sparingly — only for a non-obvious *why*, never to narrate what the code does.
- Keep tests straightforward and focused on Lardo behavior (generated artifacts, argv forwarding, validation). Verify changes with the real test suites (`bash tests/docker-scripts-test.sh`, `bash tests/setup-scripts-test.sh`, `bash tests/layout-test.sh`); do not add throwaway scripts, and do not test upstream framework/container behavior itself.
- When adding a new runtime, follow that runtime's upstream docs for the installed version first; do not guess APIs from a different runtime or framework.

## Environment

Copy `.env.example` to `.env`. Key variables:
- `APP_CODE_PATH_HOST` — path to Laravel source code (default `$PWD/../www`)
- `TRAEFIK_DASHBOARD_AUTH_HASH` — htpasswd hash for Traefik dashboard basic auth
- `HTTP_PORT` / `HTTPS_PORT` — proxy ports (default 80/443; used by Caddy, Nginx, and Traefik)
- `APP_PORT` — application port used by `just share`/`just open` (default 80)
- `WILDCARD_DOMAIN` — auto-generates domain names from service name (default `*.test`)
- `LARDO_INTERACTIVE` — `just install` prompt mode: `auto` (TTY only, default), `always`, or `never`
- `WWWGROUP` / `WWWUSER` — container user/group IDs (default `1000`; use `id -u` / `id -g` on your host)

## Key files

| File | Purpose |
|------|---------|
| `justfile` | Global settings, help/default, and Lardo-specific scripts/overrides |
| `justfile.compose.dist` | Compose CLI recipes |
| `justfile.sail.dist` | Sail CLI recipes |
| `scripts/docker-compose.sh` | Thin wrapper loading all compose files and forwarding Docker Compose args |
| `scripts/install.sh` | `just install` flag/prompt parser and runtime dispatcher |
| `scripts/install/php.sh` | PHP/Laravel repo validation and generator pipeline |
| `scripts/install/rust.sh` | Rust/Laravel repo validation and generator pipeline |
| `scripts/lib/install-common.sh` | Shared install helpers (`resolve_domain`, `resolve_server`, `validate_runtime_version`, `resolve_repo_dir`, `require_repo_dir`, `require_repo_file`, `proxy_stub`, `validate_proxy_options`, `apply_proxy_config`, `install_app`) |
| `scripts/lib/wrap-stub.sh` | Shared stub-to-compose wrapper helper (renders `SERVICE`/`PHP_VERSION`/`RUST_VERSION`) |
| `scripts/lib/render-template.sh` | Literal `{{KEY}}` template renderer |
| `scripts/lib/validate.sh` | Shared service/domain validation helpers |
| `scripts/lib/prompt.sh` | Shared prompt and domain-default helpers |
| `scripts/generate/app-compose.sh` | Runtime/variant-aware app compose generator (`compose.<name>.yml`) |
| `scripts/generate/service-compose.sh` | Service stub compose generator (`just add`) |
| `scripts/generate/caddy-config.sh` | Caddy site generator (`proxy/caddy/sites/<name>.conf`) |
| `scripts/generate/traefik-config.sh` | Traefik dynamic config generator (`proxy/traefik/dynamic/<name>.yml`) |
| `scripts/generate/nginx-config.sh` | Nginx site generator (`proxy/nginx/sites/<name>.conf`) |
| `scripts/certs/create.sh` | Local TLS cert generator (mkcert or openssl) for Nginx and Traefik (writes Traefik `tls.yml` only for the default `proxy/traefik/certs` mount; `--out` elsewhere skips it) |
| `scripts/certs/remove.sh` | Local TLS cert remover (updates Traefik `tls.yml`; missing cert exits 0; dedupes shared `--out`) |
| `scripts/lib/tls-config.sh` | Shared Traefik `tls.yml` writer (`write_traefik_tls_yml`) |
| `scripts/hosts/add.sh` / `scripts/hosts/remove.sh` | Hosts file management scripts (no `just` recipes currently) |
| `stubs/` | Templates: `apps/php/`, `apps/rust/`, `services/`, `proxy/` |
| `runtimes/php/Dockerfile` | Single multi-stage PHP build with opt-in extensions |
| `runtimes/php/start-container` | Container entrypoint script |
| `runtimes/rust/1.99/Dockerfile` | Rust + Node Alpine runtime image |
| `runtimes/rust/1.99/start-container` | Rust entrypoint with user validation/remap and `CARGO_HOME` setup |
| `runtimes/rust/1.99/supervisord.conf` | Supervisord program for `npm run dev:server` |
| `runtimes/sail/` | Sail 7.4 and 8.x runtime images |
| `proxy/` | Caddy, Nginx, and Traefik proxy configurations |
| `compose.traefik.yml` | Traefik reverse proxy service definition |
| `compose.caddy.yml` | Caddy reverse proxy service definition |
| `compose.nginx.yml` | Nginx reverse proxy service definition |
| `tests/docker-scripts-test.sh` | Wrapper and just recipe regression suite |
| `tests/setup-scripts-test.sh` | `just install` / `just add` regression suite |
| `tests/layout-test.sh` | Project layout and generator smoke tests |
