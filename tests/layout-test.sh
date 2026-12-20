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
  runtimes/sail/7.4/Dockerfile
  runtimes/sail/8.x/Dockerfile
  proxy/caddy/Caddyfile
  proxy/nginx/nginx.conf
  proxy/nginx/sites/00-upgrade-map.conf
  proxy/traefik/dynamic/conf.yml.example
  stubs/compose.stub
  stubs/apps/php/laravel.cli.stub
  stubs/apps/php/laravel.fpm.stub
  stubs/apps/php/laravel.sail.stub
  stubs/services/mysql.stub
  stubs/services/redis.stub
  stubs/proxy/caddy/reverse-proxy.conf.stub
  stubs/proxy/caddy/php-fpm.conf.stub
  stubs/proxy/nginx/reverse-proxy.conf.stub
  stubs/proxy/nginx/php-fpm.conf.stub
  stubs/proxy/traefik/reverse-proxy.yml.stub
  scripts/docker-compose.sh
  scripts/lib/wrap-stub.sh
  scripts/lib/render-template.sh
  scripts/lib/validate.sh
  scripts/lib/prompt.sh
  scripts/generate/app-compose.sh
  scripts/generate/service-compose.sh
  scripts/generate/caddy-config.sh
  scripts/generate/traefik-config.sh
  scripts/generate/nginx-config.sh
  scripts/lib/install-common.sh
  scripts/install.sh
  scripts/install/php.sh
  scripts/hosts/add.sh
  scripts/hosts/remove.sh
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
  stubs/traefik.conf.stub
  scripts/_gen-compose.sh
  scripts/gen-caddy-site.sh
  scripts/generate/caddy-site.sh
  scripts/generate/compose-from-stub.sh
  scripts/generate/laravel-caddy-service.sh
  scripts/generate/laravel-traefik-service.sh
  stubs/proxy/caddy/cli.conf.stub
  stubs/proxy/caddy/fpm.conf.stub
  scripts/gen-traefik-config.sh
  scripts/gen-laravel-caddy-service.sh
  scripts/gen-laravel-traefik-service.sh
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

stale_refs=$(grep -RInE 'scripts/(_gen-compose|gen-caddy-site|gen-traefik-config|gen-laravel-caddy-service|gen-laravel-traefik-service|add-to-hosts|remove-from-hosts|log)\.sh|scripts/generate/(compose-from-stub|laravel-caddy-service|laravel-traefik-service)\.sh|stubs/(laravel\.|caddy_|traefik\.conf\.stub)|stubs/proxy/caddy/(cli|fpm)\.conf\.stub' \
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

(cd "$TMP_DIR" && bash "$REPO_ROOT/scripts/generate/caddy-config.sh" demo demo.test stubs/proxy/caddy/reverse-proxy.conf.stub)
if [ -f "$TMP_DIR/proxy/caddy/sites/demo.conf" ] \
  && grep -q 'demo.test:80' "$TMP_DIR/proxy/caddy/sites/demo.conf" \
  && grep -q 'reverse_proxy demo:8000' "$TMP_DIR/proxy/caddy/sites/demo.conf" \
  && ! grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/demo.conf"; then
  pass "caddy http generator smoke test"
else
  fail "caddy http generator smoke test"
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

if grep -q 'map $http_upgrade $connection_upgrade' "$REPO_ROOT/proxy/nginx/sites/00-upgrade-map.conf"; then
  pass "nginx sites dir defines connection_upgrade map once"
else
  fail "nginx sites dir missing connection_upgrade map"
fi

if grep -Fq '${HTTP_PORT:-80}:80' "$REPO_ROOT/compose.nginx.yml" \
  && ! grep -Fq 'logs/nginx' "$REPO_ROOT/compose.nginx.yml"; then
  pass "nginx compose publishes HTTP_PORT and has no host log mount"
else
  fail "nginx compose must publish HTTP_PORT and not mount logs/nginx"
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

if [ "$FAIL" -gt 0 ]; then
  echo "$FAIL failure(s)" >&2
  exit 1
fi
echo "All layout tests passed ($PASS assertions)"
