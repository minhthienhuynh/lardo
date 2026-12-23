#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

fail() { echo "FAIL: $*" >&2; FAIL=$((FAIL + 1)); }
pass() { echo "PASS: $*"; PASS=$((PASS + 1)); }

required_paths=(
  runtimes/php/Dockerfile
  runtimes/php/start-container
  runtimes/rust/1.99/Dockerfile
  runtimes/rust/1.99/start-container
  runtimes/rust/1.99/supervisord.conf
  runtimes/sail/7.4/Dockerfile
  runtimes/sail/8.x/Dockerfile
  proxy/caddy/Caddyfile
  proxy/nginx/sites/00-upgrade-map.conf
  proxy/traefik/dynamic/.gitkeep
  stubs/compose.stub
  stubs/apps/php/laravel.cli.stub
  stubs/apps/php/laravel.fpm.stub
  stubs/apps/php/laravel.sail.stub
  stubs/apps/rust/laravel.stub
  stubs/services/mysql.stub
  stubs/services/redis.stub
  stubs/proxy/caddy/reverse-proxy.conf.stub
  stubs/proxy/caddy/php-fpm.conf.stub
  stubs/proxy/caddy/reverse-proxy-tls.conf.stub
  stubs/proxy/caddy/php-fpm-tls.conf.stub
  stubs/proxy/traefik/reverse-proxy.yml.stub
  stubs/proxy/traefik/reverse-proxy-tls.yml.stub
  stubs/proxy/nginx/reverse-proxy.conf.stub
  stubs/proxy/nginx/php-fpm.conf.stub
  stubs/proxy/nginx/reverse-proxy-tls.conf.stub
  stubs/proxy/nginx/php-fpm-tls.conf.stub
  scripts/docker-compose.sh
  scripts/lib/wrap-stub.sh
  scripts/lib/render-template.sh
  scripts/lib/validate.sh
  scripts/generate/app-compose.sh
  scripts/generate/service-compose.sh
  scripts/generate/caddy-config.sh
  scripts/generate/traefik-config.sh
  scripts/generate/nginx-config.sh
  scripts/certs/create.sh
  scripts/certs/remove.sh
  scripts/hosts/add.sh
  scripts/hosts/remove.sh
  scripts/lib/prompt.sh
  scripts/lib/install-common.sh
  scripts/lib/tls-config.sh
  scripts/install.sh
  scripts/install/php.sh
  scripts/install/rust.sh
)

for path in "${required_paths[@]}"; do
  if [ -e "$REPO_ROOT/$path" ]; then
    pass "exists: $path"
  else
    fail "missing: $path"
  fi
done

removed_paths=(
  php
  sail
  caddy
  nginx
  traefik
  stubs/laravel.cli.stub
  stubs/laravel.fpm.stub
  stubs/laravel.sail.stub
  stubs/mysql.stub
  stubs/caddy_cli.conf.stub
  stubs/caddy_fpm.conf.stub
  stubs/proxy/caddy/cli.conf.stub
  stubs/proxy/caddy/fpm.conf.stub
  stubs/traefik.conf.stub
  proxy/nginx/nginx.conf
  proxy/caddy/sites/laravel.conf.example
  proxy/caddy/sites/reverse_proxy.conf.example
  proxy/nginx/sites/laravel.conf.example
  proxy/nginx/sites/octane.conf.example
  proxy/traefik/dynamic/conf.yml.example
  proxy/traefik/dynamic/minio.yml
  scripts/_gen-compose.sh
  scripts/gen-caddy-config.sh
  scripts/gen-caddy-site.sh
  scripts/gen-traefik-config.sh
  scripts/gen-laravel-caddy-service.sh
  scripts/gen-laravel-traefik-service.sh
  scripts/generate/caddy-site.sh
  scripts/generate/compose-from-stub.sh
  scripts/generate/laravel-caddy-service.sh
  scripts/generate/laravel-traefik-service.sh
  scripts/install-app.sh
  scripts/install/nginx.sh
  scripts/add-to-hosts.sh
  scripts/remove-from-hosts.sh
  scripts/log.sh
  scripts/lib/log.sh
)

for path in "${removed_paths[@]}"; do
  if [ ! -e "$REPO_ROOT/$path" ]; then
    pass "removed: $path"
  else
    fail "old path still exists: $path"
  fi
done

while IFS= read -r script; do
  if bash -n "$script"; then
    pass "syntax: ${script#$REPO_ROOT/}"
  else
    fail "syntax: ${script#$REPO_ROOT/}"
  fi
done < <(find "$REPO_ROOT/scripts" -type f -name '*.sh' | sort)

stale_refs=$(grep -RInE 'scripts/(_gen-compose|gen-caddy-site|gen-traefik-config|gen-laravel-caddy-service|gen-laravel-traefik-service|add-to-hosts|remove-from-hosts|log|install-app)\.sh|scripts/generate/(compose-from-stub|laravel-caddy-service|laravel-traefik-service)\.sh|stubs/(laravel\.|caddy_|traefik\.conf\.stub)|stubs/proxy/caddy/(cli|fpm)\.conf\.stub' \
  "$REPO_ROOT/justfile" "$REPO_ROOT/README.md" "$REPO_ROOT/AGENTS.md" "$REPO_ROOT/CLAUDE.md" \
  "$REPO_ROOT"/compose.*.yml "$REPO_ROOT/scripts" "$REPO_ROOT/stubs" 2>/dev/null || true)
if [ -z "$stale_refs" ]; then
  pass "no stale script/stub path references"
else
  fail "stale references:"$'\n'"$stale_refs"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
cp -R "$REPO_ROOT/stubs" "$TMP_DIR/stubs"
mkdir -p "$TMP_DIR/proxy"

domain=$(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/app-compose.sh" demo php laravel.cli 8.3 demo.test)
if [ "$domain" = "demo.test" ] && [ -f "$TMP_DIR/compose.demo.yml" ] \
  && grep -q 'context: ./runtimes/php' "$TMP_DIR/compose.demo.yml"; then
  pass "compose generator smoke test"
else
  fail "compose generator smoke test (domain=$domain)"
fi

domain=$(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/app-compose.sh" demo rust laravel 1.99 demo.test 1)
if [ "$domain" = "demo.test" ] && [ -f "$TMP_DIR/compose.demo.yml" ] \
  && grep -Fq 'context: ./runtimes/rust/1.99' "$TMP_DIR/compose.demo.yml" \
  && grep -Fq 'image: demo:rust-1.99' "$TMP_DIR/compose.demo.yml" \
  && grep -Fq "RUST_VERSION: '1.99'" "$TMP_DIR/compose.demo.yml" \
  && grep -Fq "WWWGROUP: '\${WWWGROUP:-1000}'" "$TMP_DIR/compose.demo.yml" \
  && grep -Fq "WWWUSER: '\${WWWUSER:-1000}'" "$TMP_DIR/compose.demo.yml" \
  && grep -Fq 'SERVER_HOST: 0.0.0.0' "$TMP_DIR/compose.demo.yml" \
  && grep -Fq 'SERVER_PORT: 8000' "$TMP_DIR/compose.demo.yml" \
  && grep -Fq 'LARAVEL_SAIL: 1' "$TMP_DIR/compose.demo.yml" \
  && grep -Fq 'SUPERVISOR_RUST_USER: sail' "$TMP_DIR/compose.demo.yml" \
  && grep -Fq 'SUPERVISOR_RUST_COMMAND: npm run dev:server' "$TMP_DIR/compose.demo.yml" \
  && ! grep -Eq '^[[:space:]]+ports:' "$TMP_DIR/compose.demo.yml"; then
  pass "rust compose generator smoke test"
else
  fail "rust compose generator smoke test (domain=$domain)"
fi

(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/caddy-config.sh" demo demo.test stubs/proxy/caddy/reverse-proxy.conf.stub)
if [ -f "$TMP_DIR/proxy/caddy/sites/demo.conf" ] \
  && grep -q 'demo.test:80' "$TMP_DIR/proxy/caddy/sites/demo.conf" \
  && grep -q 'reverse_proxy demo:8000' "$TMP_DIR/proxy/caddy/sites/demo.conf" \
  && ! grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/demo.conf"; then
  pass "caddy http generator smoke test"
else
  fail "caddy http generator smoke test"
fi

(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/caddy-config.sh" demo demo.test stubs/proxy/caddy/reverse-proxy-tls.conf.stub)
if [ -f "$TMP_DIR/proxy/caddy/sites/demo.conf" ] \
  && grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/demo.conf" \
  && grep -q 'reverse_proxy demo:8000' "$TMP_DIR/proxy/caddy/sites/demo.conf" \
  && ! grep -q 'demo.test:80' "$TMP_DIR/proxy/caddy/sites/demo.conf"; then
  pass "caddy tls generator smoke test"
else
  fail "caddy tls generator smoke test"
fi

(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/nginx-config.sh" demo demo.test stubs/proxy/nginx/reverse-proxy.conf.stub)
if [ -f "$TMP_DIR/proxy/nginx/sites/demo.conf" ] \
  && grep -q 'listen 80;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && grep -q 'proxy_pass http://demo:8000$suffix;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -q 'map $http_upgrade' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -q '{{PORT}}' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -qE '^[[:space:]]*access_log[[:space:]]+off;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -qE '^[[:space:]]*error_log[[:space:]]' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -q 'ssl_certificate' "$TMP_DIR/proxy/nginx/sites/demo.conf"; then
  pass "nginx http generator smoke test"
else
  fail "nginx http generator smoke test"
fi

(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/nginx-config.sh" demo demo.test stubs/proxy/nginx/reverse-proxy-tls.conf.stub)
if [ -f "$TMP_DIR/proxy/nginx/sites/demo.conf" ] \
  && grep -q 'listen 443 ssl;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && grep -q 'ssl_certificate     /etc/nginx/certs/demo.test.crt;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && grep -q 'proxy_pass http://demo:8000$suffix;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -q 'map $http_upgrade' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -qE '^[[:space:]]*access_log[[:space:]]+off;' "$TMP_DIR/proxy/nginx/sites/demo.conf" \
  && ! grep -qE '^[[:space:]]*error_log[[:space:]]' "$TMP_DIR/proxy/nginx/sites/demo.conf"; then
  pass "nginx tls generator smoke test"
else
  fail "nginx tls generator smoke test"
fi

if grep -q 'map $http_upgrade $connection_upgrade' "$REPO_ROOT/proxy/nginx/sites/00-upgrade-map.conf"; then
  pass "nginx sites dir defines connection_upgrade map once"
else
  fail "nginx sites dir missing connection_upgrade map"
fi

if grep -Fq '${HTTP_PORT:-80}:80' "$REPO_ROOT/compose.nginx.yml" \
  && grep -Fq '${HTTPS_PORT:-443}:443' "$REPO_ROOT/compose.nginx.yml" \
  && grep -Fq 'proxy/nginx/sites:/etc/nginx/conf.d' "$REPO_ROOT/compose.nginx.yml" \
  && ! grep -Fq 'logs/nginx' "$REPO_ROOT/compose.nginx.yml" \
  && ! grep -Fq 'proxy/nginx/nginx.conf' "$REPO_ROOT/compose.nginx.yml"; then
  pass "nginx compose publishes HTTP_PORT/HTTPS_PORT, mounts conf.d, and has no host log mount"
else
  fail "nginx compose must publish HTTP_PORT/HTTPS_PORT, mount conf.d, and not mount logs/nginx or nginx.conf"
fi

(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/traefik-config.sh" demo demo.test stubs/proxy/traefik/reverse-proxy.yml.stub)
if [ -f "$TMP_DIR/proxy/traefik/dynamic/demo.yml" ] \
  && grep -q 'Host(`demo.test`)' "$TMP_DIR/proxy/traefik/dynamic/demo.yml" \
  && grep -q '        - web' "$TMP_DIR/proxy/traefik/dynamic/demo.yml" \
  && grep -q 'url: "http://demo:8000"' "$TMP_DIR/proxy/traefik/dynamic/demo.yml" \
  && ! grep -q '{{PORT}}' "$TMP_DIR/proxy/traefik/dynamic/demo.yml"; then
  pass "traefik generator smoke test"
else
  fail "traefik generator smoke test"
fi

traefik_stub_diff=$(diff <(sed -e 's/- websecure/- web/' -e '/tls: true/d' "$REPO_ROOT/stubs/proxy/traefik/reverse-proxy-tls.yml.stub") \
  "$REPO_ROOT/stubs/proxy/traefik/reverse-proxy.yml.stub" || true)
if [ -z "$traefik_stub_diff" ]; then
  pass "traefik http and tls stubs match except tls bits"
else
  fail "traefik stubs differ beyond tls: $traefik_stub_diff"
fi

caddy_stub_diff=$(diff <(sed -e '/^    tls internal$/d' -e 's/^{{DOMAIN}} {$/{{DOMAIN}}:80 {/' "$REPO_ROOT/stubs/proxy/caddy/reverse-proxy-tls.conf.stub") \
  "$REPO_ROOT/stubs/proxy/caddy/reverse-proxy.conf.stub" || true)
if [ -z "$caddy_stub_diff" ]; then
  pass "caddy http and tls stubs match except tls bits"
else
  fail "caddy stubs differ beyond tls: $caddy_stub_diff"
fi

nginx_reverse_diff=$(diff <(sed -e '/listen 443 ssl;/d' -e '/listen \[::\]:443 ssl;/d' -e '/ssl_certificate/d' "$REPO_ROOT/stubs/proxy/nginx/reverse-proxy-tls.conf.stub") \
  "$REPO_ROOT/stubs/proxy/nginx/reverse-proxy.conf.stub" || true)
if [ -z "$nginx_reverse_diff" ]; then
  pass "nginx reverse-proxy http and tls stubs match except tls bits"
else
  fail "nginx reverse-proxy stubs differ beyond tls: $nginx_reverse_diff"
fi

nginx_fpm_diff=$(diff <(sed -e '/listen 443 ssl;/d' -e '/listen \[::\]:443 ssl;/d' -e '/ssl_certificate/d' "$REPO_ROOT/stubs/proxy/nginx/php-fpm-tls.conf.stub") \
  "$REPO_ROOT/stubs/proxy/nginx/php-fpm.conf.stub" || true)
if [ -z "$nginx_fpm_diff" ]; then
  pass "nginx php-fpm http and tls stubs match except tls bits"
else
  fail "nginx php-fpm stubs differ beyond tls: $nginx_fpm_diff"
fi

if grep -Fq 'ARG RUST_VERSION=1.99' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'ARG NODE_VERSION=24' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'FROM rust:${RUST_VERSION}-alpine' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'FROM node:${NODE_VERSION}-alpine AS node' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile"; then
  pass "rust runtime uses Rust and Node Alpine base images"
else
  fail "rust runtime must use rust:\${RUST_VERSION}-alpine and node:\${NODE_VERSION}-alpine"
fi

if grep -Fq 'apk add --no-cache ca-certificates git gosu supervisor shadow bash tzdata' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'ENV CARGO_HOME=/home/sail/.cargo' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'ENV SUPERVISOR_RUST_COMMAND="npm run dev:server"' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'ENV TZ=UTC' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'git config --system --add safe.directory' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && ! grep -q 'git config --global' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile"; then
  pass "rust runtime packages, env, timezone, and system git safe.directory"
else
  fail "rust runtime missing required packages/env/timezone/git configuration"
fi

if grep -Fq 'ARG WWWGROUP=1000' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'groupadd --force --non-unique -g "${WWWGROUP}" sail' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && grep -Fq 'useradd -ms /bin/bash --no-user-group -g sail -u 1337 sail' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile"; then
  pass "rust runtime defaults WWWGROUP and accepts a colliding GID"
else
  fail "rust runtime should default WWWGROUP=1000 and tolerate a colliding GID"
fi

if ! grep -q 'laravel.com/install' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile" \
  && ! grep -q 'LARAVEL_CLI' "$REPO_ROOT/runtimes/rust/1.99/Dockerfile"; then
  pass "rust runtime has no Laravel CLI dependency"
else
  fail "rust runtime should not install Laravel CLI"
fi

if grep -Fq 'command=%(ENV_SUPERVISOR_RUST_COMMAND)s' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf" \
  && grep -Fq 'user=%(ENV_SUPERVISOR_RUST_USER)s' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf" \
  && grep -Fq 'CARGO_HOME="%(ENV_CARGO_HOME)s"' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf" \
  && grep -Fq 'stopasgroup=true' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf" \
  && grep -Fq 'killasgroup=true' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf" \
  && grep -Fq 'stopwaitsecs=25' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf" \
  && ! grep -q 'LARAVEL_SAIL' "$REPO_ROOT/runtimes/rust/1.99/supervisord.conf"; then
  pass "rust supervisord runs configured command and shuts down process groups"
else
  fail "rust supervisord configuration is incomplete"
fi

if grep -Fq 'set -e' "$REPO_ROOT/runtimes/rust/1.99/start-container" \
  && grep -Fq 'chown -R sail:sail "$CARGO_HOME"' "$REPO_ROOT/runtimes/rust/1.99/start-container"; then
  pass "rust entrypoint fails fast and recursively owns custom CARGO_HOME"
else
  fail "rust entrypoint should fail fast and own custom CARGO_HOME recursively"
fi

if [ "${LARDO_TEST_DOCKER_BUILD:-0}" = "1" ]; then
  rust_image="lardo-layout-test-rust:$$"
  rust_collision_image="lardo-layout-test-rust-collision:$$"
  if docker build -q -t "$rust_image" "$REPO_ROOT/runtimes/rust/1.99" >/dev/null \
    && docker run --rm --entrypoint sh "$rust_image" -c 'cargo --version >/dev/null && rustc --version >/dev/null && node --version >/dev/null && bash --version >/dev/null && git --version >/dev/null && git config --system --get-all safe.directory | grep -qx /var/www/html && [ "$(cat /etc/timezone)" = "UTC" ] && getent group sail | grep -q ":1000:" && [ "$(ls -ld "$CARGO_HOME" | awk "{print \$3}")" = "sail" ] && [ "$(ls -ld /home/sail | awk "{print \$3}")" = "sail" ]' \
    && [ "$(docker run --rm -e WWWUSER=1500 "$rust_image" sh -c 'test "$(id -u)" = "1500" && [ "$(stat -c %u /home/sail)" = "1500" ] && [ "$(stat -c %u "$CARGO_HOME")" = "1500" ] && id -u')" = "1500" ] \
    && docker run --rm -e WWWUSER=1500 -e CARGO_HOME=/tmp/custom-cargo "$rust_image" sh -c 'test "$(stat -c %u /tmp/custom-cargo)" = "$(id -u)"' \
    && ! docker run --rm -e SUPERVISOR_RUST_USER=bad "$rust_image" true >/dev/null 2>&1 \
    && ! docker run --rm -e WWWUSER=not-a-uid "$rust_image" true >/dev/null 2>&1; then
    pass "rust image build smoke test"
  else
    fail "rust image build smoke test"
  fi
  if docker build -q --build-arg WWWGROUP=0 -t "$rust_collision_image" "$REPO_ROOT/runtimes/rust/1.99" >/dev/null \
    && docker run --rm --entrypoint sh "$rust_collision_image" -c 'getent group sail | grep -q ":0:"'; then
    pass "rust image tolerates colliding GID"
  else
    fail "rust image should tolerate colliding GID"
  fi
  docker image rm -f "$rust_image" "$rust_collision_image" >/dev/null 2>&1 || true
fi

if [ "$FAIL" -gt 0 ]; then
  echo "$FAIL failure(s)" >&2
  exit 1
fi
echo "All layout tests passed ($PASS assertions)"
