#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

fail() { echo "FAIL: $*" >&2; FAIL=$((FAIL + 1)); }
pass() { echo "PASS: $*"; PASS=$((PASS + 1)); }

new_fixture() {
  TMP_DIR="$(mktemp -d)"
  mkdir -p "$TMP_DIR/scripts" "$TMP_DIR/stubs" "$TMP_DIR/bin" "$TMP_DIR/apps/myapp" "$TMP_DIR/apps/empty"
  cp "$REPO_ROOT/justfile" "$TMP_DIR/"
  cp "$REPO_ROOT/justfile.compose.dist" "$TMP_DIR/"
  cp "$REPO_ROOT/justfile.sail.dist" "$TMP_DIR/"
  cp -R "$REPO_ROOT/stubs/." "$TMP_DIR/stubs/"
  cp -R "$REPO_ROOT/scripts/." "$TMP_DIR/scripts/"
  cp -R "$REPO_ROOT/runtimes" "$TMP_DIR/runtimes"
  cat > "$TMP_DIR/scripts/hosts/add.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "${FAKE_HOSTS_ARGS_FILE:?}"
EOF
  chmod +x "$TMP_DIR/scripts/hosts/add.sh"
  touch "$TMP_DIR/apps/myapp/artisan" "$TMP_DIR/apps/myapp/composer.json"
  export FAKE_HOSTS_ARGS_FILE="$TMP_DIR/hosts-args"
  export APP_CODE_PATH_HOST="$TMP_DIR/apps"
  unset WILDCARD_DOMAIN LARDO_INTERACTIVE || true
}

cleanup_fixture() { rm -rf "$TMP_DIR"; }

run_just_from() {
  local cwd="$1"
  shift
  set +e
  OUTPUT="$(cd "$cwd" && PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" "$@" < /dev/null 2>&1)"
  STATUS=$?
  set -e
}

run_just_with_input_from() {
  local cwd="$1" input="$2"
  shift 2
  set +e
  OUTPUT="$(cd "$cwd" && printf '%b' "$input" | PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" "$@" 2>&1)"
  STATUS=$?
  set -e
}

create_rust_app() {
  local app="$1"
  mkdir -p "$TMP_DIR/apps/$app/src"
  : > "$TMP_DIR/apps/$app/Cargo.toml"
  : > "$TMP_DIR/apps/$app/src/main.rs"
  : > "$TMP_DIR/apps/$app/src/app.rs"
  : > "$TMP_DIR/apps/$app/package.json"
}

assert_status() {
  if [ "$STATUS" -eq "$1" ]; then
    pass "$CASE: status $1"
  else
    fail "$CASE: expected status $1, got $STATUS; output: $OUTPUT"
  fi
}

test_just_add_creates_compose_from_service_stub() {
  CASE="just add creates compose from service stub"
  run_just_from "$TMP_DIR" add mysql
  assert_status 0
  if [ ! -f "$TMP_DIR/compose.mysql.yml" ]; then
    fail "$CASE: compose.mysql.yml missing"
    return
  fi
  local content
  content="$(cat "$TMP_DIR/compose.mysql.yml")"
  if printf '%s\n' "$content" | grep -q '^services:$' \
    && printf '%s\n' "$content" | grep -q '^    mysql:$' \
    && printf '%s\n' "$content" | grep -Fq "    image: 'mysql:8.4'" \
    && printf '%s\n' "$content" | grep -q '^networks:$' \
    && printf '%s\n' "$content" | grep -q '^        name: proxy$'; then
    pass "$CASE: wrapped content"
  else
    fail "$CASE: unexpected content: $content"
  fi
}

test_just_add_creates_multiple_services() {
  CASE="just add creates multiple service compose files"
  run_just_from "$TMP_DIR" add mysql redis
  assert_status 0
  if [ -f "$TMP_DIR/compose.mysql.yml" ] && [ -f "$TMP_DIR/compose.redis.yml" ] \
    && grep -q '^    redis:$' "$TMP_DIR/compose.redis.yml"; then
    pass "$CASE: files"
  else
    fail "$CASE: expected compose.mysql.yml and compose.redis.yml"
  fi
}

test_just_add_no_args_lists_services() {
  CASE="just add no args lists available services"
  run_just_from "$TMP_DIR" add
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q 'mysql' \
    && printf '%s\n' "$OUTPUT" | grep -q 'redis'; then
    pass "$CASE: listed services and failed"
  else
    fail "$CASE: expected non-zero and service list; status=$STATUS output: $OUTPUT"
  fi
}

test_just_add_unknown_service_fails() {
  CASE="just add unknown service fails"
  run_just_from "$TMP_DIR" add unknown
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'stubs/services/unknown.stub'; then
    pass "$CASE: missing stub reported"
  else
    fail "$CASE: expected missing stub error; status=$STATUS output: $OUTPUT"
  fi
  if [ -e "$TMP_DIR/compose.unknown.yml" ]; then
    fail "$CASE: should not create compose.unknown.yml"
  else
    pass "$CASE: no compose file created"
  fi
}

test_just_add_does_not_overwrite_existing() {
  CASE="just add refuses to overwrite existing compose"
  run_just_from "$TMP_DIR" add mysql
  assert_status 0
  local before
  before="$(cat "$TMP_DIR/compose.mysql.yml")"
  run_just_from "$TMP_DIR" add mysql
  if [ "$STATUS" -ne 0 ] && [ "$(cat "$TMP_DIR/compose.mysql.yml")" = "$before" ]; then
    pass "$CASE: existing file preserved"
  else
    fail "$CASE: expected failure and unchanged file; status=$STATUS"
  fi
}

test_just_add_rejects_placeholder_stub() {
  CASE="just add rejects placeholder stub"
  cp "$TMP_DIR/stubs/apps/php/laravel.cli.stub" "$TMP_DIR/stubs/services/bad.stub"
  run_just_from "$TMP_DIR" add bad
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -qi 'placeholder' \
    && [ ! -e "$TMP_DIR/compose.bad.yml" ]; then
    pass "$CASE: placeholder rejected"
  else
    fail "$CASE: expected placeholder rejection; status=$STATUS output: $OUTPUT"
  fi
}

test_just_add_rejects_invalid_name() {
  CASE="just add rejects invalid service name"
  run_just_from "$TMP_DIR" add '../evil'
  if [ "$STATUS" -ne 0 ] && [ ! -e "$TMP_DIR/compose.../evil.yml" ]; then
    pass "$CASE: invalid name rejected"
  else
    fail "$CASE: expected invalid name rejection; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_caddy_cli_with_flags() {
  CASE="just install with flags creates compose, caddy site, and hosts entry"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=caddy --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -q 'context: ./runtimes/php' "$TMP_DIR/compose.myapp.yml" \
    && grep -q "PHP_TAG: '8.5-cli'" "$TMP_DIR/compose.myapp.yml" \
    && grep -q 'myapp.test:80' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && grep -q 'reverse_proxy myapp:8000' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && ! grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: artifacts"
  else
    fail "$CASE: missing artifacts; output: $OUTPUT"
  fi
}

test_just_install_traefik_cli_with_flags() {
  CASE="just install with traefik/cli flags"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.2 --mode=cli --server=traefik --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -q "PHP_TAG: '8.2-cli'" "$TMP_DIR/compose.myapp.yml" \
    && grep -q 'Host(`myapp.test`)' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -q 'entrypoints:' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -q '        - web' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && ! grep -q 'tls: true' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -q 'url: "http://myapp:8000"' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: artifacts"
  else
    fail "$CASE: missing artifacts; output: $OUTPUT"
  fi
}

test_just_install_traefik_tls_with_flags() {
  CASE="just install with traefik + --tls uses websecure and generates cert"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.2 --mode=cli --server=traefik --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" ] \
    && grep -q '        - websecure' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -q 'tls: true' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && [ -f "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] \
    && [ -f "$TMP_DIR/proxy/traefik/certs/myapp.test.key" ] \
    && grep -q 'certFile: /certs/myapp.test.crt' "$TMP_DIR/proxy/traefik/dynamic/tls.yml"; then
    pass "$CASE: tls router and cert created"
  else
    fail "$CASE: expected websecure + tls + cert; output: $OUTPUT"
  fi
}

test_just_install_traefik_tls_rewrites_tls_yml_for_existing_cert() {
  CASE="just install with traefik + --tls rewrites tls.yml for existing cert"
  mkdir -p "$TMP_DIR/proxy/traefik/certs"
  printf 'existing cert\n' > "$TMP_DIR/proxy/traefik/certs/myapp.test.crt"
  printf 'existing key\n' > "$TMP_DIR/proxy/traefik/certs/myapp.test.key"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.2 --mode=cli --server=traefik --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/traefik/dynamic/tls.yml" ] \
    && grep -q 'certFile: /certs/myapp.test.crt' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && [ "$(cat "$TMP_DIR/proxy/traefik/certs/myapp.test.crt")" = "existing cert" ]; then
    pass "$CASE: tls.yml rewritten and cert preserved"
  else
    fail "$CASE: expected tls.yml for existing cert; output: $OUTPUT"
  fi
}

test_just_install_traefik_tls_no_cert() {
  CASE="just install with traefik + --tls --no-cert skips cert generation"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.2 --mode=cli --server=traefik --tls --no-cert --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" ] \
    && grep -q '        - websecure' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -q 'tls: true' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && [ ! -f "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] \
    && [ ! -f "$TMP_DIR/proxy/traefik/dynamic/tls.yml" ]; then
    pass "$CASE: default cert used, no files generated"
  else
    fail "$CASE: expected no cert generated; output: $OUTPUT"
  fi
}

test_just_install_no_cert_validation() {
  CASE="just install --no-cert requires --tls"
  run_just_from "$TMP_DIR" install myapp --runtime=php --server=traefik --no-cert --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q -- '--no-cert requires --tls'; then
    pass "$CASE: rejected without --tls"
  else
    fail "$CASE: expected rejection; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install --no-cert rejects non-traefik servers"
  run_just_from "$TMP_DIR" install myapp --runtime=php --server=caddy --tls --no-cert --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q -- '--no-cert is only supported with --server=traefik'; then
    pass "$CASE: rejected for caddy"
  else
    fail "$CASE: expected rejection; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_caddy_tls_with_flags() {
  CASE="just install with caddy + --tls uses internal CA"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/caddy/sites/myapp.conf" ] \
    && grep -q '^myapp.test {' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && grep -q 'reverse_proxy myapp:8000' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && ! grep -q 'myapp.test:80' "$TMP_DIR/proxy/caddy/sites/myapp.conf"; then
    pass "$CASE: tls site created"
  else
    fail "$CASE: expected tls internal; output: $OUTPUT"
  fi
}

test_just_install_caddy_fpm_tls_with_flags() {
  CASE="just install with caddy fpm + --tls keeps php_fastcgi on 9000"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=fpm --server=caddy --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/caddy/sites/myapp.conf" ] \
    && grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && grep -q 'php_fastcgi myapp:9000' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && ! grep -q 'myapp.test:80' "$TMP_DIR/proxy/caddy/sites/myapp.conf"; then
    pass "$CASE: fpm tls site created"
  else
    fail "$CASE: expected fpm tls; output: $OUTPUT"
  fi
}

test_just_install_nginx_tls_with_flags() {
  CASE="just install with nginx + --tls generates certs and tls site"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=nginx --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/nginx/sites/myapp.conf" ] \
    && [ -f "$TMP_DIR/proxy/nginx/certs/myapp.test.crt" ] \
    && [ -f "$TMP_DIR/proxy/nginx/certs/myapp.test.key" ] \
    && grep -q 'listen 443 ssl;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -q 'ssl_certificate     /etc/nginx/certs/myapp.test.crt;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -q 'ssl_certificate_key /etc/nginx/certs/myapp.test.key;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -q 'proxy_pass http://myapp:8000$suffix;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && ! grep -q 'map $http_upgrade' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: tls site and certs created"
  else
    fail "$CASE: expected nginx tls; output: $OUTPUT"
  fi
}

test_just_install_nginx_fpm_tls_with_flags() {
  CASE="just install with nginx fpm + --tls keeps fastcgi_pass on 9000"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=fpm --server=nginx --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/nginx/sites/myapp.conf" ] \
    && grep -q 'listen 443 ssl;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -q 'fastcgi_pass myapp:9000;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: fpm tls site created"
  else
    fail "$CASE: expected nginx fpm tls; output: $OUTPUT"
  fi
}

test_just_install_nginx_reuses_existing_cert() {
  CASE="just install with nginx + --tls keeps existing cert"
  mkdir -p "$TMP_DIR/proxy/nginx/certs"
  printf 'existing cert\n' > "$TMP_DIR/proxy/nginx/certs/myapp.test.crt"
  printf 'existing key\n' > "$TMP_DIR/proxy/nginx/certs/myapp.test.key"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=nginx --tls --domain=myapp.test
  assert_status 0
  if [ "$(cat "$TMP_DIR/proxy/nginx/certs/myapp.test.crt")" = "existing cert" ] \
    && [ "$(cat "$TMP_DIR/proxy/nginx/certs/myapp.test.key")" = "existing key" ] \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: existing cert preserved"
  else
    fail "$CASE: existing cert overwritten"
  fi
}

test_just_install_nginx_multiple_sites_no_duplicate_map() {
  CASE="just install two nginx apps does not duplicate upstream map in sites"
  mkdir -p "$TMP_DIR/apps/myapp2"
  touch "$TMP_DIR/apps/myapp2/artisan" "$TMP_DIR/apps/myapp2/composer.json"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=nginx --domain=myapp.test
  assert_status 0
  run_just_from "$TMP_DIR" install myapp2 --runtime=php --php=8.5 --mode=cli --server=nginx --domain=myapp2.test
  assert_status 0
  if [ -f "$TMP_DIR/proxy/nginx/sites/myapp.conf" ] \
    && [ -f "$TMP_DIR/proxy/nginx/sites/myapp2.conf" ] \
    && [ "$(grep -h 'map $http_upgrade' "$TMP_DIR"/proxy/nginx/sites/*.conf | wc -l)" -eq 0 ] \
    && ! grep -q 'map $http_upgrade' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && ! grep -q 'map $http_upgrade' "$TMP_DIR/proxy/nginx/sites/myapp2.conf"; then
    pass "$CASE: both sites generated without duplicate map"
  else
    fail "$CASE: duplicate map or missing site; output: $OUTPUT"
  fi
}

test_just_install_nginx_cli_with_flags() {
  CASE="just install with nginx/cli flags"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=nginx --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -q "PHP_TAG: '8.5-cli'" "$TMP_DIR/compose.myapp.yml" \
    && grep -q 'listen 80;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -q 'server_name myapp.test;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && ! grep -q 'listen 443 ssl;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && ! grep -q 'ssl_certificate' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -q 'proxy_pass http://myapp:8000$suffix;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: artifacts"
  else
    fail "$CASE: missing artifacts; output: $OUTPUT"
  fi
}

test_just_install_nginx_fpm_with_flags() {
  CASE="just install with nginx/fpm flags"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=fpm --server=nginx --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -q "PHP_TAG: '8.5-fpm'" "$TMP_DIR/compose.myapp.yml" \
    && grep -q 'fastcgi_pass myapp:9000;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && ! grep -q 'ssl_certificate' "$TMP_DIR/proxy/nginx/sites/myapp.conf"; then
    pass "$CASE: artifacts"
  else
    fail "$CASE: missing artifacts; output: $OUTPUT"
  fi
}

test_just_install_rejects_traefik_fpm() {
  CASE="just install rejects traefik + fpm"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=fpm --server=traefik --domain=myapp.test
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q 'fpm mode requires --server=caddy' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ] \
    && [ ! -e "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" ]; then
    pass "$CASE: rejected without artifacts"
  else
    fail "$CASE: expected rejection; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_uses_defaults() {
  CASE="just install uses defaults for omitted options"
  run_just_from "$TMP_DIR" install myapp --runtime=php --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -q "PHP_TAG: '8.5-cli'" "$TMP_DIR/compose.myapp.yml" \
    && [ -f "$TMP_DIR/proxy/caddy/sites/myapp.conf" ]; then
    pass "$CASE: defaults applied"
  else
    fail "$CASE: defaults not applied; output: $OUTPUT"
  fi
  if printf '%s\n' "$OUTPUT" | grep -q '\[8.5\]'; then
    fail "$CASE: unexpected prompt output in non-TTY mode: $OUTPUT"
  else
    pass "$CASE: no prompts in non-TTY auto mode"
  fi
}

test_just_install_lardo_interactive_never() {
  CASE="just install with LARDO_INTERACTIVE=never does not prompt"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && printf 'ignored\n' | LARDO_INTERACTIVE=never PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" install myapp --domain=myapp.test 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  if printf '%s\n' "$OUTPUT" | grep -q '\[8.5\]'; then
    fail "$CASE: unexpected prompt output: $OUTPUT"
  else
    pass "$CASE: no prompt output"
  fi
  if grep -q "PHP_TAG: '8.5-cli'" "$TMP_DIR/compose.myapp.yml"; then
    pass "$CASE: default values applied"
  else
    fail "$CASE: default values not applied"
  fi
}

test_just_install_lardo_interactive_invalid() {
  CASE="just install rejects invalid LARDO_INTERACTIVE"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && LARDO_INTERACTIVE=bogus PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" install myapp --runtime=php --domain=myapp.test < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'invalid LARDO_INTERACTIVE'; then
    pass "$CASE: invalid value rejected"
  else
    fail "$CASE: expected invalid value error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_domain_from_wildcard() {
  CASE="just install derives domain from WILDCARD_DOMAIN"
  printf 'WILDCARD_DOMAIN=*.test\n' > "$TMP_DIR/.env"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy
  assert_status 0
  if [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: wildcard domain used"
  else
    fail "$CASE: hosts args: $(cat "$FAKE_HOSTS_ARGS_FILE" 2>/dev/null || true)"
  fi
}

test_just_install_requires_service_when_stdin_closed() {
  CASE="just install requires service name when stdin is closed"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" install --runtime=php < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'service name is required'; then
    pass "$CASE: missing service rejected"
  else
    fail "$CASE: expected service error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_interactive_prompts() {
  CASE="just install reads interactive answers from stdin when LARDO_INTERACTIVE=always"
  mkdir -p "$TMP_DIR/apps/blog"
  touch "$TMP_DIR/apps/blog/artisan" "$TMP_DIR/apps/blog/composer.json"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && printf 'blog\nphp\n8.2\nfpm\ncaddy\nblog.test\n' | LARDO_INTERACTIVE=always PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" install 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  if [ -f "$TMP_DIR/compose.blog.yml" ] \
    && grep -q "PHP_TAG: '8.2-fpm'" "$TMP_DIR/compose.blog.yml" \
    && grep -q 'php_fastcgi blog:9000' "$TMP_DIR/proxy/caddy/sites/blog.conf" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "blog.test blog " ]; then
    pass "$CASE: prompt values applied"
  else
    fail "$CASE: prompt values not applied; output: $OUTPUT"
  fi
}

test_just_install_missing_repo() {
  CASE="just install fails when repo is missing"
  run_just_from "$TMP_DIR" install missingapp --runtime=php --php=8.3 --mode=cli --server=caddy --domain=missingapp.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'repository not found' \
    && printf '%s\n' "$OUTPUT" | grep -q "$TMP_DIR/apps/missingapp"; then
    pass "$CASE: missing repo reported"
  else
    fail "$CASE: expected missing repo error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_missing_artisan() {
  CASE="just install fails when artisan is missing"
  run_just_from "$TMP_DIR" install empty --runtime=php --php=8.3 --mode=cli --server=caddy --domain=empty.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'missing artisan'; then
    pass "$CASE: missing artisan reported"
  else
    fail "$CASE: expected missing artisan error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_missing_composer_json() {
  CASE="just install fails when composer.json is missing"
  mkdir -p "$TMP_DIR/apps/no-composer"
  touch "$TMP_DIR/apps/no-composer/artisan"
  run_just_from "$TMP_DIR" install no-composer --runtime=php --php=8.3 --mode=cli --server=caddy --domain=no-composer.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'missing composer.json'; then
    pass "$CASE: missing composer.json reported"
  else
    fail "$CASE: expected missing composer.json error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_refuses_existing_compose() {
  CASE="just install refuses to overwrite existing compose"
  printf 'keep me\n' > "$TMP_DIR/compose.myapp.yml"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=caddy --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && [ "$(cat "$TMP_DIR/compose.myapp.yml")" = "keep me" ]; then
    pass "$CASE: existing compose preserved"
  else
    fail "$CASE: expected failure and unchanged file; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_force_overwrites_existing_compose() {
  CASE="just install --force overwrites existing compose"
  printf 'keep me\n' > "$TMP_DIR/compose.myapp.yml"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=caddy --domain=myapp.test --force
  assert_status 0
  if grep -q "PHP_TAG: '8.5-cli'" "$TMP_DIR/compose.myapp.yml" \
    && ! grep -q 'keep me' "$TMP_DIR/compose.myapp.yml"; then
    pass "$CASE: compose replaced"
  else
    fail "$CASE: compose not replaced; content=$(cat "$TMP_DIR/compose.myapp.yml")"
  fi
}

test_just_install_refuses_existing_proxy_config_without_force() {
  CASE="just install refuses to overwrite existing proxy config without --force"
  mkdir -p "$TMP_DIR/proxy/caddy/sites"
  printf 'keep site\n' > "$TMP_DIR/proxy/caddy/sites/myapp.conf"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=caddy --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && [ "$(cat "$TMP_DIR/proxy/caddy/sites/myapp.conf")" = "keep site" ] && [ ! -e "$TMP_DIR/compose.myapp.yml" ]; then
    pass "$CASE: existing proxy config preserved and no compose created"
  else
    fail "$CASE: expected refusal and unchanged proxy config; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install --force overwrites existing proxy config"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=caddy --domain=myapp.test --force
  assert_status 0
  if grep -q 'reverse_proxy myapp:8000' "$TMP_DIR/proxy/caddy/sites/myapp.conf"; then
    pass "$CASE: proxy config replaced"
  else
    fail "$CASE: proxy config not replaced"
  fi
}

test_just_install_force_overwrites_nginx_and_traefik() {
  CASE="just install --force overwrites nginx site config and keeps certs"
  mkdir -p "$TMP_DIR/proxy/nginx/sites" "$TMP_DIR/proxy/nginx/certs"
  printf 'keep nginx\n' > "$TMP_DIR/proxy/nginx/sites/myapp.conf"
  printf 'existing cert\n' > "$TMP_DIR/proxy/nginx/certs/myapp.test.crt"
  printf 'existing key\n' > "$TMP_DIR/proxy/nginx/certs/myapp.test.key"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=nginx --tls --domain=myapp.test --force
  assert_status 0
  if grep -q 'listen 443 ssl;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && [ "$(cat "$TMP_DIR/proxy/nginx/certs/myapp.test.crt")" = "existing cert" ]; then
    pass "$CASE: nginx config replaced and cert preserved"
  else
    fail "$CASE: expected nginx config replaced; output: $OUTPUT"
  fi

  CASE="just install --force overwrites traefik config"
  mkdir -p "$TMP_DIR/proxy/traefik/dynamic"
  printf 'keep traefik\n' > "$TMP_DIR/proxy/traefik/dynamic/myapp.yml"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.5 --mode=cli --server=traefik --domain=myapp.test --force
  assert_status 0
  if grep -q 'Host(`myapp.test`)' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml"; then
    pass "$CASE: traefik config replaced"
  else
    fail "$CASE: traefik config not replaced"
  fi
}

test_just_install_invalid_options() {
  CASE="just install rejects invalid options"
  local args
  for args in \
    "--runtime=go --domain=myapp.test" \
    "--runtime=php --php=8 --domain=myapp.test" \
    "--runtime=php --mode=bad --domain=myapp.test" \
    "--runtime=php --server=unknown --domain=myapp.test" \
    "--unknown=value"; do
    # shellcheck disable=SC2086
    run_just_from "$TMP_DIR" install myapp $args
    if [ "$STATUS" -eq 0 ]; then
      fail "$CASE: accepted invalid args: $args"
      return
    fi
  done
  pass "$CASE: all invalid options rejected"
}

test_just_install_rejects_nginx_runtime() {
  CASE="just install rejects --runtime=nginx"
  run_just_from "$TMP_DIR" install myapp --runtime=nginx --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q "runtime 'nginx' is not supported"; then
    pass "$CASE: rejected"
  else
    fail "$CASE: expected unsupported runtime error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_help() {
  CASE="just install --help prints usage"
  run_just_from "$TMP_DIR" install --help
  if [ "$STATUS" -eq 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'Usage: just install' \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--force' \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--tls' \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--no-cert' \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--runtime=rust' \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--rust=<version>' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ]; then
    pass "$CASE: help printed"
  else
    fail "$CASE: expected help; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_rejects_bad_domain() {
  CASE="just install rejects domain with sed metacharacters"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy --domain='foo/;e touch PWNED;#'
  if [ "$STATUS" -ne 0 ] && [ ! -e "$TMP_DIR/PWNED" ] && [ ! -e "$TMP_DIR/compose.myapp.yml" ]; then
    pass "$CASE: injection rejected"
  else
    fail "$CASE: expected rejection; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install rejects domain with ampersand"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy --domain='a&b.test'
  if [ "$STATUS" -ne 0 ] && [ ! -e "$TMP_DIR/compose.myapp.yml" ]; then
    pass "$CASE: ampersand rejected"
  else
    fail "$CASE: expected rejection; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_env_wildcard_override() {
  CASE="just install honors WILDCARD_DOMAIN from shell environment"
  printf 'WILDCARD_DOMAIN=*.envfile\n' > "$TMP_DIR/.env"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && WILDCARD_DOMAIN='*.override' PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 0 ] && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.override myapp " ]; then
    pass "$CASE: env override wins"
  else
    fail "$CASE: status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_quoted_wildcard_in_env_file() {
  CASE="just install strips quotes from quoted WILDCARD_DOMAIN in .env"
  printf 'WILDCARD_DOMAIN="*.quoted"\n' > "$TMP_DIR/.env"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy
  assert_status 0
  if [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.quoted myapp " ] \
    && grep -q 'myapp.quoted:80' "$TMP_DIR/proxy/caddy/sites/myapp.conf"; then
    pass "$CASE: quotes stripped"
  else
    fail "$CASE: hosts=$(cat "$FAKE_HOSTS_ARGS_FILE" 2>/dev/null || true) config=$(cat "$TMP_DIR/proxy/caddy/sites/myapp.conf" 2>/dev/null || true)"
  fi
}

test_just_install_does_not_prompt_noninteractive_domain() {
  CASE="just install does not prompt for domain on non-TTY"
  run_just_from "$TMP_DIR" install myapp --runtime=php --php=8.3 --mode=cli --server=caddy
  assert_status 0
  if printf '%s\n' "$OUTPUT" | grep -q 'Domain \['; then
    fail "$CASE: unexpected domain prompt: $OUTPUT"
  else
    pass "$CASE: no prompt output"
  fi
}

test_just_install_dispatches_to_runtime_script() {
  CASE="just install forwards runtime-specific flags to runtime installer"
  cat > "$TMP_DIR/scripts/install/dummy.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "${FAKE_RUNTIME_ARGS_FILE:?}"
EOF
  chmod +x "$TMP_DIR/scripts/install/dummy.sh"
  export FAKE_RUNTIME_ARGS_FILE="$TMP_DIR/runtime-args"
  run_just_from "$TMP_DIR" install myapp --runtime=dummy --dummy-flag=1 --server=caddy
  if [ "$STATUS" -eq 0 ] \
    && [ "$(tr '\n' ' ' < "$FAKE_RUNTIME_ARGS_FILE")" = "myapp --dummy-flag=1 --server=caddy " ]; then
    pass "$CASE: dispatched"
  else
    fail "$CASE: status=$STATUS args=$(cat "$FAKE_RUNTIME_ARGS_FILE" 2>/dev/null || true) output: $OUTPUT"
  fi
  unset FAKE_RUNTIME_ARGS_FILE
}

test_cert_generate_traefik_tls_config() {
  CASE="cert generate writes traefik tls config"
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" myapp.test --target traefik --force >/dev/null 2>&1)
  if [ -f "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] && [ -f "$TMP_DIR/proxy/traefik/certs/myapp.test.key" ] \
    && grep -q 'certFile: /certs/myapp.test.crt' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && grep -q 'keyFile: /certs/myapp.test.key' "$TMP_DIR/proxy/traefik/dynamic/tls.yml"; then
    pass "$CASE: cert and tls.yml created"
  else
    fail "$CASE: missing cert or tls.yml"
  fi
}

test_cert_generate_custom_out_skips_traefik_tls_yml() {
  CASE="cert generate with custom --out skips traefik tls.yml"
  local tmp
  tmp="$(mktemp -d)"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" custom.test --target traefik --out "$tmp/certs" --force 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 0 ] \
    && [ -f "$tmp/certs/custom.test.crt" ] && [ -f "$tmp/certs/custom.test.key" ] \
    && [ ! -f "$TMP_DIR/proxy/traefik/dynamic/tls.yml" ] \
    && printf '%s\n' "$OUTPUT" | grep -qF 'skipping tls.yml'; then
    pass "$CASE: tls.yml untouched"
  else
    fail "$CASE: status=$STATUS output=$OUTPUT"
  fi
  rm -rf "$tmp"
}

test_cert_remove_removes_files_and_updates_tls() {
  CASE="cert remove deletes nginx and traefik certs and updates tls.yml"
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" myapp.test --target both >/dev/null 2>&1)
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" other.test --target traefik >/dev/null 2>&1)
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/remove.sh" myapp.test --target both >/dev/null 2>&1)
  if [ ! -f "$TMP_DIR/proxy/nginx/certs/myapp.test.crt" ] \
    && [ ! -f "$TMP_DIR/proxy/nginx/certs/myapp.test.key" ] \
    && [ ! -f "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] \
    && [ -f "$TMP_DIR/proxy/traefik/certs/other.test.crt" ] \
    && grep -q 'certFile: /certs/other.test.crt' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && ! grep -q 'myapp.test' "$TMP_DIR/proxy/traefik/dynamic/tls.yml"; then
    pass "$CASE: removed and tls.yml updated"
  else
    fail "$CASE: remove failed"
  fi
}

test_cert_remove_both_same_out_dir_once() {
  CASE="cert remove both with shared --out removes once"
  local out
  out="$TMP_DIR/shared-certs"
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" shared.test --target both --out "$out" >/dev/null 2>&1)
  set +e
  OUTPUT="$(cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/remove.sh" shared.test --target both --out "$out" 2>&1)"
  STATUS=$?
  set -e
  local removals
  removals="$(printf '%s\n' "$OUTPUT" | grep -c '^Removed ' || true)"
  if [ "$STATUS" -eq 0 ] \
    && [ ! -f "$out/shared.test.crt" ] && [ ! -f "$out/shared.test.key" ] \
    && [ "$removals" -eq 1 ] \
    && ! printf '%s\n' "$OUTPUT" | grep -q 'not found'; then
    pass "$CASE: single removal"
  else
    fail "$CASE: status=$STATUS removals=$removals output=$OUTPUT"
  fi
}

test_cert_remove_custom_out_skips_traefik_tls_yml() {
  CASE="cert remove with custom --out skips traefik tls.yml"
  local out
  out="$TMP_DIR/custom-certs"
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" custom.test --target traefik >/dev/null 2>&1)
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" custom.test --target traefik --out "$out" --force >/dev/null 2>&1)
  set +e
  OUTPUT="$(cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/remove.sh" custom.test --target traefik --out "$out" 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 0 ] \
    && [ ! -f "$out/custom.test.crt" ] && [ ! -f "$out/custom.test.key" ] \
    && grep -q 'certFile: /certs/custom.test.crt' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && printf '%s\n' "$OUTPUT" | grep -qF 'skipping tls.yml'; then
    pass "$CASE: tls.yml untouched"
  else
    fail "$CASE: status=$STATUS output=$OUTPUT"
  fi
}

test_cert_remove_missing_exits_zero() {
  CASE="cert remove missing domain exits 0"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/remove.sh" missing.test --target nginx 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'not found'; then
    pass "$CASE: idempotent"
  else
    fail "$CASE: status=$STATUS output=$OUTPUT"
  fi
}

test_cert_remove_last_traefik_keeps_empty_tls_yml() {
  CASE="cert remove last traefik cert keeps empty tls.yml"
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/create.sh" only.test --target traefik >/dev/null 2>&1)
  (cd "$TMP_DIR" && bash "$TMP_DIR/scripts/certs/remove.sh" only.test --target traefik >/dev/null 2>&1)
  if [ -f "$TMP_DIR/proxy/traefik/dynamic/tls.yml" ] \
    && grep -q '^tls:$' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && grep -q '^  certificates:$' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && ! grep -q 'certFile' "$TMP_DIR/proxy/traefik/dynamic/tls.yml"; then
    pass "$CASE: tls.yml kept empty"
  else
    fail "$CASE: tls.yml wrong"
  fi
}

test_just_install_rust_caddy_with_flags() {
  CASE="just install Rust with flags creates compose, caddy site, and hosts entry"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --rust=1.99 --server=caddy --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -Fq 'context: ./runtimes/rust/1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq "WWWGROUP: '\${WWWGROUP:-1000}'" "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq "WWWUSER: '\${WWWUSER:-1000}'" "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq "RUST_VERSION: '1.99'" "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'SERVER_HOST: 0.0.0.0' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'SERVER_PORT: 8000' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'LARAVEL_SAIL: 1' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'SUPERVISOR_RUST_COMMAND: npm run dev:server' "$TMP_DIR/compose.myapp.yml" \
    && ! grep -Eq '^[[:space:]]+ports:' "$TMP_DIR/compose.myapp.yml" \
    && grep -q 'myapp.test:80' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && grep -q 'reverse_proxy myapp:8000' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && ! grep -q 'tls internal' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: artifacts"
  else
    fail "$CASE: missing artifacts; output: $OUTPUT"
  fi
}

test_just_install_rust_nginx_tls() {
  CASE="just install Rust with nginx TLS uses reverse-proxy TLS stub"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --rust=1.99 --server=nginx --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'listen 443 ssl;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && grep -Fq 'proxy_pass http://myapp:8000$suffix;' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && ! grep -Fq 'fastcgi_pass' "$TMP_DIR/proxy/nginx/sites/myapp.conf" \
    && [ -f "$TMP_DIR/proxy/nginx/certs/myapp.test.crt" ] \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: TLS reverse-proxy site"
  else
    fail "$CASE: wrong nginx TLS site; output: $OUTPUT"
  fi
}

test_just_install_rust_traefik_tls() {
  CASE="just install Rust with traefik TLS uses reverse-proxy TLS stub"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --server=traefik --tls --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq '        - websecure' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -Fq 'tls: true' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -Fq 'url: "http://myapp:8000"' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && [ -f "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] \
    && grep -q 'certFile: /certs/myapp.test.crt' "$TMP_DIR/proxy/traefik/dynamic/tls.yml" \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: TLS router and cert"
  else
    fail "$CASE: wrong traefik TLS output; output: $OUTPUT"
  fi
}

test_just_install_rust_traefik_tls_no_cert() {
  CASE="just install Rust with traefik --tls --no-cert skips cert generation"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --server=traefik --tls --no-cert --domain=myapp.test
  assert_status 0
  if [ -f "$TMP_DIR/compose.myapp.yml" ] \
    && grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq '        - websecure' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && grep -Fq 'tls: true' "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" \
    && [ ! -e "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] \
    && [ ! -e "$TMP_DIR/proxy/traefik/certs/myapp.test.key" ] \
    && [ ! -e "$TMP_DIR/proxy/traefik/dynamic/tls.yml" ] \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: default cert used, no files generated"
  else
    fail "$CASE: expected no cert generated; output: $OUTPUT"
  fi
}

test_just_install_rust_defaults() {
  CASE="just install Rust defaults to Rust 1.99 and caddy"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --domain=myapp.test
  assert_status 0
  if grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'context: ./runtimes/rust/1.99' "$TMP_DIR/compose.myapp.yml" \
    && [ -f "$TMP_DIR/proxy/caddy/sites/myapp.conf" ] \
    && ! printf '%s\n' "$OUTPUT" | grep -q '\[1.99\]'; then
    pass "$CASE: defaults applied without prompt"
  else
    fail "$CASE: defaults not applied; output: $OUTPUT"
  fi
}

test_just_install_rust_interactive_defaults() {
  CASE="just install Rust interactive prompts default to Rust 1.99"
  create_rust_app myapp
  set +e
  OUTPUT="$(cd "$TMP_DIR" && printf '\n\n\n' | LARDO_INTERACTIVE=always PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" install myapp --runtime=rust 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  if grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && grep -Fq 'reverse_proxy myapp:8000' "$TMP_DIR/proxy/caddy/sites/myapp.conf" \
    && printf '%s\n' "$OUTPUT" | grep -q 'Rust version \[1.99\]' \
    && [ "$(tr '\n' ' ' < "$FAKE_HOSTS_ARGS_FILE")" = "myapp.test myapp " ]; then
    pass "$CASE: prompt defaults applied"
  else
    fail "$CASE: prompt defaults not applied; output: $OUTPUT"
  fi
}

test_just_install_rust_validates_repo() {
  CASE="just install Rust validates repository files"
  local file
  for file in Cargo.toml src/main.rs src/app.rs package.json; do
    rm -rf "$TMP_DIR/apps/rustcheck"
    create_rust_app rustcheck
    rm -f "$TMP_DIR/apps/rustcheck/$file"
    run_just_from "$TMP_DIR" install rustcheck --runtime=rust --rust=1.99 --server=caddy --domain=rustcheck.test
    if [ "$STATUS" -ne 0 ] \
      && printf '%s\n' "$OUTPUT" | grep -q "missing $file" \
      && [ ! -e "$TMP_DIR/compose.rustcheck.yml" ]; then
      pass "$CASE: missing $file"
    else
      fail "$CASE: expected missing $file; status=$STATUS output: $OUTPUT"
    fi
  done
}

test_just_install_rust_rejects_bad_version() {
  CASE="just install Rust rejects invalid or missing runtime versions"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --rust=latest --server=caddy --domain=myapp.test
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q 'invalid Rust version: latest' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ]; then
    pass "$CASE: invalid version format"
  else
    fail "$CASE: expected invalid version error; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install Rust rejects missing runtime directory"
  run_just_from "$TMP_DIR" install myapp --runtime=rust --rust=9.99 --server=caddy --domain=myapp.test
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q 'Rust runtime not found: runtimes/rust/9.99/Dockerfile' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ]; then
    pass "$CASE: missing runtime version"
  else
    fail "$CASE: expected missing version error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_rust_rejects_mode_and_bad_proxy_options() {
  CASE="just install Rust rejects --mode and invalid no-cert combinations"
  create_rust_app myapp
  run_just_from "$TMP_DIR" install myapp --runtime=rust --mode=fpm --server=caddy --domain=myapp.test
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q 'Rust runtime does not support --mode' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ] \
    && [ ! -e "$TMP_DIR/proxy/caddy/sites/myapp.conf" ] \
    && [ ! -e "$FAKE_HOSTS_ARGS_FILE" ]; then
    pass "$CASE: --mode rejected with no artifacts"
  else
    fail "$CASE: expected --mode rejection; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install Rust rejects --no-cert without --tls"
  run_just_from "$TMP_DIR" install myapp --runtime=rust --server=traefik --no-cert --domain=myapp.test
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--no-cert requires --tls' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ] \
    && [ ! -e "$TMP_DIR/proxy/traefik/dynamic/myapp.yml" ] \
    && [ ! -e "$TMP_DIR/proxy/traefik/dynamic/tls.yml" ] \
    && [ ! -e "$TMP_DIR/proxy/traefik/certs/myapp.test.crt" ] \
    && [ ! -e "$FAKE_HOSTS_ARGS_FILE" ]; then
    pass "$CASE: --no-cert without --tls rejected with no artifacts"
  else
    fail "$CASE: expected --no-cert validation error; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install Rust rejects --no-cert with nginx TLS"
  run_just_from "$TMP_DIR" install myapp --runtime=rust --server=nginx --tls --no-cert --domain=myapp.test
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -q -- '--no-cert is only supported with --server=traefik' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ] \
    && [ ! -e "$TMP_DIR/proxy/nginx/sites/myapp.conf" ] \
    && [ ! -e "$TMP_DIR/proxy/nginx/certs/myapp.test.crt" ] \
    && [ ! -e "$FAKE_HOSTS_ARGS_FILE" ]; then
    pass "$CASE: --no-cert with nginx rejected with no artifacts"
  else
    fail "$CASE: expected --no-cert server validation; status=$STATUS output: $OUTPUT"
  fi

  CASE="just install Rust rejects unknown options"
  run_just_from "$TMP_DIR" install myapp --runtime=rust --unknown=value --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && printf '%s\n' "$OUTPUT" | grep -q 'unknown option: --unknown=value' \
    && [ ! -e "$TMP_DIR/compose.myapp.yml" ] && [ ! -e "$FAKE_HOSTS_ARGS_FILE" ]; then
    pass "$CASE: unknown option rejected with no artifacts"
  else
    fail "$CASE: expected unknown option error; status=$STATUS output: $OUTPUT"
  fi
}

test_just_install_rust_refuses_existing_compose_and_proxy() {
  CASE="just install Rust --force overwrites existing compose"
  create_rust_app myapp
  printf 'keep me\n' > "$TMP_DIR/compose.myapp.yml"
  run_just_from "$TMP_DIR" install myapp --runtime=rust --server=caddy --domain=myapp.test
  if [ "$STATUS" -ne 0 ] && [ "$(cat "$TMP_DIR/compose.myapp.yml")" = "keep me" ]; then
    pass "$CASE: refuses without --force"
  else
    fail "$CASE: expected refusal; status=$STATUS output: $OUTPUT"
  fi
  run_just_from "$TMP_DIR" install myapp --runtime=rust --server=caddy --domain=myapp.test --force
  assert_status 0
  if grep -Fq 'image: myapp:rust-1.99' "$TMP_DIR/compose.myapp.yml" \
    && ! grep -q 'keep me' "$TMP_DIR/compose.myapp.yml"; then
    pass "$CASE: replaces compose with --force"
  else
    fail "$CASE: compose not replaced"
  fi

  CASE="just install Rust refuses existing proxy config without --force"
  create_rust_app proxyapp
  mkdir -p "$TMP_DIR/proxy/caddy/sites"
  printf 'keep site\n' > "$TMP_DIR/proxy/caddy/sites/proxyapp.conf"
  run_just_from "$TMP_DIR" install proxyapp --runtime=rust --server=caddy --domain=proxyapp.test
  if [ "$STATUS" -ne 0 ] \
    && [ "$(cat "$TMP_DIR/proxy/caddy/sites/proxyapp.conf")" = "keep site" ] \
    && [ ! -e "$TMP_DIR/compose.proxyapp.yml" ]; then
    pass "$CASE: proxy config preserved and no compose created"
  else
    fail "$CASE: expected proxy refusal; status=$STATUS output: $OUTPUT"
  fi
  run_just_from "$TMP_DIR" install proxyapp --runtime=rust --server=caddy --domain=proxyapp.test --force
  assert_status 0
  if grep -q 'reverse_proxy proxyapp:8000' "$TMP_DIR/proxy/caddy/sites/proxyapp.conf" \
    && grep -Fq 'image: proxyapp:rust-1.99' "$TMP_DIR/compose.proxyapp.yml"; then
    pass "$CASE: proxy config replaced with --force"
  else
    fail "$CASE: proxy config not replaced"
  fi
}

test_add_laravel_recipes_removed() {
  CASE="add-laravel recipes are removed"
  local name
  for name in add-laravel add-laravel-caddy add-laravel-caddy-cli add-laravel-caddy-fpm add-laravel-traefik; do
    if (cd "$TMP_DIR" && just --justfile "$TMP_DIR/justfile" --show "$name" >/dev/null 2>&1); then
      fail "$CASE: recipe $name still exists"
      return
    fi
  done
  pass "$CASE: removed"
}

setup_tests=(
  test_just_add_creates_compose_from_service_stub
  test_just_add_creates_multiple_services
  test_just_add_no_args_lists_services
  test_just_add_unknown_service_fails
  test_just_add_does_not_overwrite_existing
  test_just_add_rejects_placeholder_stub
  test_just_add_rejects_invalid_name
  test_just_install_caddy_cli_with_flags
  test_just_install_traefik_cli_with_flags
  test_just_install_traefik_tls_with_flags
  test_just_install_traefik_tls_rewrites_tls_yml_for_existing_cert
  test_just_install_traefik_tls_no_cert
  test_just_install_no_cert_validation
  test_just_install_caddy_tls_with_flags
  test_just_install_caddy_fpm_tls_with_flags
  test_just_install_nginx_cli_with_flags
  test_just_install_nginx_fpm_with_flags
  test_just_install_nginx_tls_with_flags
  test_just_install_nginx_fpm_tls_with_flags
  test_just_install_nginx_reuses_existing_cert
  test_just_install_nginx_multiple_sites_no_duplicate_map
  test_just_install_rejects_traefik_fpm
  test_just_install_uses_defaults
  test_just_install_lardo_interactive_never
  test_just_install_lardo_interactive_invalid
  test_just_install_domain_from_wildcard
  test_just_install_requires_service_when_stdin_closed
  test_just_install_interactive_prompts
  test_just_install_missing_repo
  test_just_install_missing_artisan
  test_just_install_missing_composer_json
  test_just_install_refuses_existing_compose
  test_just_install_force_overwrites_existing_compose
  test_just_install_refuses_existing_proxy_config_without_force
  test_just_install_force_overwrites_nginx_and_traefik
  test_just_install_invalid_options
  test_just_install_rejects_bad_domain
  test_just_install_env_wildcard_override
  test_just_install_quoted_wildcard_in_env_file
  test_just_install_does_not_prompt_noninteractive_domain
  test_just_install_dispatches_to_runtime_script
  test_cert_generate_traefik_tls_config
  test_cert_generate_custom_out_skips_traefik_tls_yml
  test_cert_remove_removes_files_and_updates_tls
  test_cert_remove_both_same_out_dir_once
  test_cert_remove_custom_out_skips_traefik_tls_yml
  test_cert_remove_missing_exits_zero
  test_cert_remove_last_traefik_keeps_empty_tls_yml
  test_just_install_rejects_nginx_runtime
  test_just_install_help
  test_just_install_rust_caddy_with_flags
  test_just_install_rust_nginx_tls
  test_just_install_rust_traefik_tls
  test_just_install_rust_traefik_tls_no_cert
  test_just_install_rust_defaults
  test_just_install_rust_interactive_defaults
  test_just_install_rust_validates_repo
  test_just_install_rust_rejects_bad_version
  test_just_install_rust_rejects_mode_and_bad_proxy_options
  test_just_install_rust_refuses_existing_compose_and_proxy
  test_add_laravel_recipes_removed
)

for test in "${setup_tests[@]}"; do
  new_fixture
  "$test"
  cleanup_fixture
done

if [ "$FAIL" -gt 0 ]; then
  echo "$FAIL failure(s)" >&2
  exit 1
fi
echo "All setup tests passed ($PASS assertions)"
