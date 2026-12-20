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

setup_tests=(
  test_just_add_creates_compose_from_service_stub
  test_just_add_creates_multiple_services
  test_just_add_no_args_lists_services
  test_just_add_unknown_service_fails
  test_just_add_does_not_overwrite_existing
  test_just_add_rejects_placeholder_stub
  test_just_add_rejects_invalid_name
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
