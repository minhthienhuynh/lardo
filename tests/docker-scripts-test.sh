#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

fail() { echo "FAIL: $*" >&2; FAIL=$((FAIL + 1)); }
pass() { echo "PASS: $*"; PASS=$((PASS + 1)); }

new_fixture() {
  TMP_DIR="$(mktemp -d)"
  mkdir -p "$TMP_DIR/scripts" "$TMP_DIR/bin"
  cp "$REPO_ROOT/scripts/docker-compose.sh" "$TMP_DIR/scripts/"
  cp -R "$REPO_ROOT/scripts/lib" "$TMP_DIR/scripts/"
  cp "$REPO_ROOT/justfile" "$TMP_DIR/"
  for dist in justfile.compose.dist justfile.sail.dist; do
    if [ -f "$REPO_ROOT/$dist" ]; then
      cp "$REPO_ROOT/$dist" "$TMP_DIR/"
    fi
  done
  touch "$TMP_DIR/compose.app.yml" "$TMP_DIR/compose.db.yml"
  cat > "$TMP_DIR/bin/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "${FAKE_DOCKER_ARGS_FILE:?}"
case "$*" in
  *"php -r echo PHP_MAJOR_VERSION"*) [ -n "${FAKE_DOCKER_PHP_VERSION:-}" ] && printf '%s\n' "$FAKE_DOCKER_PHP_VERSION" ;;
esac
exit "${FAKE_DOCKER_EXIT:-0}"
EOF
  cat > "$TMP_DIR/bin/xdg-open" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "${FAKE_OPEN_ARGS_FILE:?}"
EOF
  chmod +x "$TMP_DIR/bin/docker" "$TMP_DIR/bin/xdg-open"
  export FAKE_DOCKER_ARGS_FILE="$TMP_DIR/args"
  export FAKE_OPEN_ARGS_FILE="$TMP_DIR/open-args"
  unset FAKE_DOCKER_EXIT FAKE_DOCKER_PHP_VERSION APP_SERVICE APP_USER APP_URL APP_PORT COLORTERM \
    SAIL_SHARE_DASHBOARD SAIL_SHARE_SERVER_HOST SAIL_SHARE_SERVER_PORT \
    SAIL_SHARE_SUBDOMAIN SAIL_SHARE_DOMAIN SAIL_SHARE_SERVER SAIL_SHARE_TOKEN || true
}

cleanup_fixture() { rm -rf "$TMP_DIR"; }

run_script_from() {
  local cwd="$1" script="$2"
  shift 2
  set +e
  OUTPUT="$(cd "$cwd" && PATH="$TMP_DIR/bin:$PATH" bash "$TMP_DIR/scripts/$script" "$@" 2>&1)"
  STATUS=$?
  set -e
}

run_just_from() {
  local cwd="$1"
  shift
  set +e
  OUTPUT="$(cd "$cwd" && PATH="$TMP_DIR/bin:$PATH" just --justfile "$TMP_DIR/justfile" "$@" < /dev/null 2>&1)"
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

assert_args() {
  local expected actual
  expected="$(printf '%s\n' "$@")"
  actual="$(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  if [ "$actual" = "$expected" ]; then
    pass "$CASE: argv"
  else
    fail "$CASE: argv mismatch; expected:"$'\n'"$expected"$'\n'"actual:"$'\n'"$actual"
  fi
}

test_wrapper_loads_all_compose_files() {
  CASE="wrapper loads all compose files"
  run_script_from "$TMP_DIR" docker-compose.sh logs --tail 100 app
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml logs --tail 100 app
}

test_wrapper_preserves_arguments() {
  CASE="wrapper preserves arguments"
  local payload='$(touch '"$TMP_DIR"'/injected)'
  run_script_from "$TMP_DIR" docker-compose.sh exec -e "FOO=hello world" app echo "$payload" 'a; b'
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -e "FOO=hello world" app echo "$payload" 'a; b'
  if [ -e "$TMP_DIR/injected" ]; then
    fail "$CASE: host command substitution executed"
  else
    pass "$CASE: no host side effect"
  fi
}

test_wrapper_does_not_log_env_values() {
  CASE="wrapper does not log env values"
  run_script_from "$TMP_DIR" docker-compose.sh exec -e "SECRET=TOP_SECRET" app env
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -e "SECRET=TOP_SECRET" app env
  if [[ "$OUTPUT" == *"TOP_SECRET"* ]]; then
    fail "$CASE: secret leaked"
  else
    pass "$CASE: secret hidden"
  fi
}

test_wrapper_passes_native_run_command() {
  CASE="wrapper passes native run command"
  run_script_from "$TMP_DIR" docker-compose.sh run --rm app php -v
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml run --rm app php -v
}

test_wrapper_no_compose_files() {
  CASE="wrapper no compose files"
  rm -f "$TMP_DIR"/compose.*.yml
  run_script_from "$TMP_DIR" docker-compose.sh ps
  assert_status 1
  [[ "$OUTPUT" == *"No compose.*.yml files found"* ]] && pass "$CASE: message" || fail "$CASE: missing message"
  if [ -e "$FAKE_DOCKER_ARGS_FILE" ]; then
    fail "$CASE: docker should not be invoked"
  else
    pass "$CASE: docker not invoked"
  fi
}

test_wrapper_preserves_exit_code() {
  CASE="wrapper preserves exit code"
  export FAKE_DOCKER_EXIT=7
  run_script_from "$TMP_DIR" docker-compose.sh down app
  assert_status 7
  assert_args compose -f compose.app.yml -f compose.db.yml down app
}

test_wrapper_from_outside_project() {
  CASE="wrapper from outside project"
  run_script_from "/" docker-compose.sh ps
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml ps
}

test_wrapper_no_args_passthrough() {
  CASE="wrapper no args passthrough"
  run_script_from "$TMP_DIR" docker-compose.sh
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml
}

wrapper_tests=(
  test_wrapper_loads_all_compose_files
  test_wrapper_preserves_arguments
  test_wrapper_does_not_log_env_values
  test_wrapper_passes_native_run_command
  test_wrapper_no_compose_files
  test_wrapper_preserves_exit_code
  test_wrapper_from_outside_project
  test_wrapper_no_args_passthrough
)

for test in "${wrapper_tests[@]}"; do
  new_fixture
  "$test"
  cleanup_fixture
done

test_just_exec_preserves_arguments() {
  CASE="just exec preserves arguments"
  local payload='$(touch '"$TMP_DIR"'/just-injected)'
  run_just_from "$TMP_DIR" exec app echo "hello world" "$payload" 'a; b'
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec app echo "hello world" "$payload" 'a; b'
  if [ -e "$TMP_DIR/just-injected" ]; then
    fail "$CASE: host command substitution executed"
  else
    pass "$CASE: no host side effect"
  fi
}

test_just_exec_does_not_echo_env_values() {
  CASE="just exec does not echo env values"
  run_just_from "$TMP_DIR" exec -e "SECRET=TOP SECRET" app env
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -e "SECRET=TOP SECRET" app env
  if [[ "$OUTPUT" == *"TOP SECRET"* ]]; then
    fail "$CASE: secret leaked"
  else
    pass "$CASE: secret hidden"
  fi
}

test_just_shell_and_root_shell_fall_back_to_sh() {
  CASE="just exec does not forward COLORTERM"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" COLORTERM=truecolor \
    just --justfile "$TMP_DIR/justfile" exec app echo hi < /dev/null 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec app echo hi

  CASE="just shell falls back to sh when bash is unavailable"
  run_just_from "$TMP_DIR" shell blog -c "php -v"
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog sh -c \
    'if command -v bash >/dev/null 2>&1; then exec bash "$@"; else exec sh "$@"; fi' -- -c "php -v"

  CASE="just root-shell falls back to sh when bash is unavailable"
  run_just_from "$TMP_DIR" root-shell blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u root -T blog sh -c \
    'if command -v bash >/dev/null 2>&1; then exec bash "$@"; else exec sh "$@"; fi' --

  CASE="just bash alias maps to shell"
  run_just_from "$TMP_DIR" bash blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog sh -c \
    'if command -v bash >/dev/null 2>&1; then exec bash "$@"; else exec sh "$@"; fi' --

  CASE="just root-bash alias maps to root shell"
  run_just_from "$TMP_DIR" root-bash blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u root -T blog sh -c \
    'if command -v bash >/dev/null 2>&1; then exec bash "$@"; else exec sh "$@"; fi' --
}

test_just_removed_helpers_are_gone() {
  local names=(build-up dce dc status network clean reset stop-all restart-all add-host remove-host compose-files manage-containers)
  local name
  for name in "${names[@]}"; do
    if (cd "$TMP_DIR" && just --justfile "$TMP_DIR/justfile" --show "$name" >/dev/null 2>&1); then
      fail "just $name should be removed"
      return
    fi
  done
  pass "removed helpers are gone"
}

test_just_docker_compose_passes_native_options() {
  CASE="just docker-compose passes native options"
  run_just_from "$TMP_DIR" docker-compose exec -u sail --dry-run app php -v
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail --dry-run app php -v
}

test_just_up_matches_compose() {
  CASE="just up forwards to compose up unchanged"
  run_just_from "$TMP_DIR" up app
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml up app

  CASE="just up -d passes native detach flag"
  run_just_from "$TMP_DIR" up -d app
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml up -d app
}

test_just_logs_matches_compose() {
  CASE="just logs forwards to compose logs unchanged"
  run_just_from "$TMP_DIR" logs --tail 100 app
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml logs --tail 100 app

  CASE="just logs -f passes native follow flag"
  run_just_from "$TMP_DIR" logs -f --tail 100 app
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml logs -f --tail 100 app
}

test_just_pull_forwards_pull() {
  CASE="just pull forwards pull"
  run_just_from "$TMP_DIR" pull app
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml pull app
}

test_just_maps_all_compose_subcommands() {
  local compose_commands=(
    alpha attach bridge build commit config cp create down events
    export images kill ls pause port ps publish pull push restart rm scale
    start stats stop top unpause version volumes wait watch
  )
  local cmd
  for cmd in "${compose_commands[@]}"; do
    CASE="just $cmd maps to compose $cmd"
    run_just_from "$TMP_DIR" "$cmd" sample-arg
    assert_status 0
    assert_args compose -f compose.app.yml -f compose.db.yml "$cmd" sample-arg
  done
}

test_just_exposes_full_sail_command_surface() {
  CASE="just exposes all Sail command names (explicit commands, aliases, and Compose fallbacks)"
  local names=(
    php bin run docker-compose composer cpx artisan art a go
    debug test phpunit pest pint dusk dusk-fails tinker
    node npm npx pnpm pnpx yarn bun bunx
    mysql mariadb psql mongodb redis valkey
    shell bash root-shell root-bash share open help
    up down stop restart ps build logs exec
  )
  local name
  for name in "${names[@]}"; do
    if ! (cd "$TMP_DIR" && just --justfile "$TMP_DIR/justfile" --show "$name" >/dev/null 2>&1); then
      fail "$CASE: missing recipe/alias '$name'"
      return
    fi
  done
  pass "$CASE"
}

test_just_sail_tool_commands_map_to_exec() {
  local commands=(php composer node npm npx pnpm pnpx yarn bun bunx)
  local cmd
  for cmd in "${commands[@]}"; do
    CASE="just $cmd maps to sail exec"
    run_just_from "$TMP_DIR" "$cmd" blog "arg with space"
    assert_status 0
    assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog "$cmd" "arg with space"
  done
}

test_just_sail_requires_service_argument() {
  CASE="just artisan requires service argument"
  run_just_from "$TMP_DIR" artisan
  if [ "$STATUS" -ne 0 ]; then
    pass "$CASE: missing service rejected"
  else
    fail "$CASE: expected error when service omitted, got args: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just run requires service and command"
  run_just_from "$TMP_DIR" run blog
  if [ "$STATUS" -ne 0 ]; then
    pass "$CASE: missing command rejected"
  else
    fail "$CASE: expected error when command omitted, got args: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just bin requires service and command"
  run_just_from "$TMP_DIR" bin blog
  if [ "$STATUS" -ne 0 ]; then
    pass "$CASE: missing command rejected"
  else
    fail "$CASE: expected error when command omitted, got args: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just go requires service argument"
  run_just_from "$TMP_DIR" go
  if [ "$STATUS" -ne 0 ]; then
    pass "$CASE: missing service rejected"
  else
    fail "$CASE: expected error when service omitted, got args: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi
}

test_sail_exec_helper_errors() {
  CASE="sail-exec requires service and command"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" bash "$TMP_DIR/scripts/lib/sail-exec.sh" < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 1 ] && printf '%s\n' "$OUTPUT" | grep -qF 'Error: service and command are required'; then
    pass "$CASE: missing args rejected"
  else
    fail "$CASE: expected error; status=$STATUS output: $OUTPUT"
  fi

  CASE="sail-exec rejects unknown option"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" bash "$TMP_DIR/scripts/lib/sail-exec.sh" --bogus blog go < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 1 ] && printf '%s\n' "$OUTPUT" | grep -qF 'Error: unknown option: --bogus'; then
    pass "$CASE: unknown option rejected"
  else
    fail "$CASE: expected error; status=$STATUS output: $OUTPUT"
  fi

  CASE="sail-exec requires a value for --php-min"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" bash "$TMP_DIR/scripts/lib/sail-exec.sh" --php-min < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 1 ] && printf '%s\n' "$OUTPUT" | grep -qF 'Error: --php-min requires a value'; then
    pass "$CASE: missing value rejected"
  else
    fail "$CASE: expected error; status=$STATUS output: $OUTPUT"
  fi

  CASE="sail-exec rejects malformed --php-min"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" bash "$TMP_DIR/scripts/lib/sail-exec.sh" --php-min abc blog cpx x < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 1 ] && printf '%s\n' "$OUTPUT" | grep -qF 'Error: invalid --php-min value: abc'; then
    pass "$CASE: malformed value rejected"
  else
    fail "$CASE: expected error; status=$STATUS output: $OUTPUT"
  fi

  CASE="sail-exec rejects non-numeric PHP version from container"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" FAKE_DOCKER_PHP_VERSION=unknown \
    bash "$TMP_DIR/scripts/lib/sail-exec.sh" --php-min 8.2 blog cpx x < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 1 ] && printf '%s\n' "$OUTPUT" | grep -qF 'Error: could not determine PHP version in service "blog"'; then
    pass "$CASE: non-numeric version rejected"
  else
    fail "$CASE: expected error; status=$STATUS output: $OUTPUT"
  fi

  CASE="sail-exec --force-tty always adds -T"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" bash "$TMP_DIR/scripts/lib/sail-exec.sh" --force-tty --user sail blog go test ./... < /dev/null 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog go test ./...
}

test_just_go_maps_to_exec() {
  CASE="just go maps to go exec"
  run_just_from "$TMP_DIR" go blog test ./...
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog go test ./...

  CASE="just go with no args runs go"
  run_just_from "$TMP_DIR" go blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog go

  CASE="sail recipes forward COLORTERM"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" COLORTERM=truecolor \
    just --justfile "$TMP_DIR/justfile" go blog test ./... < /dev/null 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -e COLORTERM=truecolor -u sail -T blog go test ./...
}

test_just_artisan_schedule_run_forces_tty() {
  CASE="just artisan schedule:run adds -T without TTY"
  run_just_from "$TMP_DIR" artisan blog schedule:run
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php artisan schedule:run

  CASE="just artisan schedule:run adds -T on a TTY"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" \
    script -qec "just --justfile '$TMP_DIR/justfile' artisan blog schedule:run" /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 0 ] && grep -qF -- '-T' "$FAKE_DOCKER_ARGS_FILE"; then
    pass "$CASE: -T present"
  else
    fail "$CASE: expected -T on TTY; status=$STATUS args: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just artisan normal command omits -T on a TTY"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" \
    script -qec "just --justfile '$TMP_DIR/justfile' artisan blog about" /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -eq 0 ] && ! grep -qF -- '-T' "$FAKE_DOCKER_ARGS_FILE"; then
    pass "$CASE: no -T"
  else
    fail "$CASE: expected no -T on TTY; status=$STATUS args: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi
}

test_just_cpx_checks_php_version() {
  CASE="just cpx runs after PHP >= 8.2 check"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" FAKE_DOCKER_PHP_VERSION=8.3 \
    just --justfile "$TMP_DIR/justfile" cpx blog php-cs-fixer fix ./src < /dev/null 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog cpx php-cs-fixer fix ./src

  CASE="just cpx rejects PHP below 8.2"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" FAKE_DOCKER_PHP_VERSION=8.1 \
    just --justfile "$TMP_DIR/justfile" cpx blog php-cs-fixer fix ./src < /dev/null 2>&1)"
  STATUS=$?
  set -e
  if [ "$STATUS" -ne 0 ] \
    && printf '%s\n' "$OUTPUT" | grep -qF 'cpx is not supported on PHP 8.1. cpx requires PHP 8.2 or higher.'; then
    pass "$CASE: rejected"
  else
    fail "$CASE: expected rejection; status=$STATUS output: $OUTPUT"
  fi
}

test_just_sail_artisan_commands_map_to_exec() {
  local names=(artisan art a)
  local name
  for name in "${names[@]}"; do
    CASE="just $name maps to artisan exec"
    run_just_from "$TMP_DIR" "$name" blog make:model "User Profile" --force
    assert_status 0
    assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php artisan make:model "User Profile" --force
  done
}

test_just_sail_extended_commands_map_to_exec() {
  CASE="just bin maps to vendor binary"
  run_just_from "$TMP_DIR" bin blog phpunit --filter foo
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog ./vendor/bin/phpunit --filter foo

  CASE="just run maps to app command"
  run_just_from "$TMP_DIR" run blog php -v
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php -v

  CASE="just debug adds xdebug env"
  run_just_from "$TMP_DIR" debug blog migrate
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -e XDEBUG_TRIGGER=1 -T blog php artisan migrate

  CASE="just test maps to artisan test"
  run_just_from "$TMP_DIR" test blog --group orders
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php artisan test --group orders

  CASE="just phpunit maps to vendor phpunit"
  run_just_from "$TMP_DIR" phpunit blog --filter foo
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php vendor/bin/phpunit --filter foo

  CASE="just pest maps to vendor pest"
  run_just_from "$TMP_DIR" pest blog --filter foo
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php vendor/bin/pest --filter foo

  CASE="just pint maps to vendor pint"
  run_just_from "$TMP_DIR" pint blog --test
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php vendor/bin/pint --test

  CASE="just tinker maps to artisan tinker"
  run_just_from "$TMP_DIR" tinker blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail -T blog php artisan tinker

  CASE="just root-shell maps to root bash"
  run_just_from "$TMP_DIR" root-shell blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u root -T blog sh -c \
    'if command -v bash >/dev/null 2>&1; then exec bash "$@"; else exec sh "$@"; fi' --

  CASE="just root-bash alias maps to root bash"
  run_just_from "$TMP_DIR" root-bash blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u root -T blog sh -c \
    'if command -v bash >/dev/null 2>&1; then exec bash "$@"; else exec sh "$@"; fi' --
}

test_just_sail_dusk_commands_map_to_exec() {
  CASE="just dusk maps to artisan dusk with env"
  run_just_from "$TMP_DIR" dusk blog --stop-on-failure
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail \
    -e APP_URL=http://blog -e DUSK_DRIVER_URL=http://selenium:4444/wd/hub -T \
    blog php artisan dusk --stop-on-failure

  CASE="just dusk-fails maps to artisan dusk:fails"
  run_just_from "$TMP_DIR" dusk-fails blog
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u sail \
    -e APP_URL=http://blog -e DUSK_DRIVER_URL=http://selenium:4444/wd/hub -T \
    blog php artisan dusk:fails
}

test_just_sail_database_commands_map_to_exec() {
  CASE="just mysql maps to mysql cli"
  run_just_from "$TMP_DIR" mysql
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T mysql bash -c \
    'MYSQL_PWD=${MYSQL_PASSWORD} mysql -u ${MYSQL_USER} ${MYSQL_DATABASE} ${MYSQL_EXTRA_OPTIONS} "$@"' --

  CASE="just mysql forwards extra args"
  run_just_from "$TMP_DIR" mysql -e "show tables"
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T mysql bash -c \
    'MYSQL_PWD=${MYSQL_PASSWORD} mysql -u ${MYSQL_USER} ${MYSQL_DATABASE} ${MYSQL_EXTRA_OPTIONS} "$@"' -- -e "show tables"

  CASE="just mariadb maps to mariadb cli"
  run_just_from "$TMP_DIR" mariadb
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T mariadb bash -c \
    'MYSQL_PWD=${MYSQL_PASSWORD} mariadb -u ${MYSQL_USER} ${MYSQL_DATABASE} "$@"' --

  CASE="just mariadb forwards extra args"
  run_just_from "$TMP_DIR" mariadb -e "show tables"
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T mariadb bash -c \
    'MYSQL_PWD=${MYSQL_PASSWORD} mariadb -u ${MYSQL_USER} ${MYSQL_DATABASE} "$@"' -- -e "show tables"

  CASE="just psql maps to psql cli"
  run_just_from "$TMP_DIR" psql
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T pgsql bash -c \
    'PGPASSWORD=${PGPASSWORD} psql -U ${POSTGRES_USER} ${POSTGRES_DB} "$@"' --

  CASE="just psql forwards extra args"
  run_just_from "$TMP_DIR" psql -c "select 1"
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T pgsql bash -c \
    'PGPASSWORD=${PGPASSWORD} psql -U ${POSTGRES_USER} ${POSTGRES_DB} "$@"' -- -c "select 1"

  CASE="just mongodb maps to mongosh"
  run_just_from "$TMP_DIR" mongodb
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T mongodb sh -c \
    'exec mongosh --port 27017 --username "${MONGODB_USERNAME:-$MONGODB_INITDB_ROOT_USERNAME}" --password "${MONGODB_PASSWORD:-$MONGODB_INITDB_ROOT_PASSWORD}" --authenticationDatabase admin "$@"' --

  CASE="just redis maps to redis-cli"
  run_just_from "$TMP_DIR" redis
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T redis redis-cli

  CASE="just valkey maps to valkey-cli"
  run_just_from "$TMP_DIR" valkey
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -T valkey valkey-cli
}

test_just_sail_uses_app_user_env() {
  CASE="sail recipes honor APP_USER"
  set +e
  OUTPUT="$(cd "$TMP_DIR" && PATH="$TMP_DIR/bin:$PATH" \
    APP_USER=custom \
    just --justfile "$TMP_DIR/justfile" artisan blog about < /dev/null 2>&1)"
  STATUS=$?
  set -e
  assert_status 0
  assert_args compose -f compose.app.yml -f compose.db.yml exec -u custom -T blog php artisan about
}

test_just_sail_share_and_open() {
  CASE="just share runs expose server for given service"
  run_just_from "$TMP_DIR" share blog --subdomain=demo
  assert_status 0
  if grep -q 'beyondcodegmbh/expose-server:latest' "$FAKE_DOCKER_ARGS_FILE" \
    && grep -q -- '--subdomain=demo' "$FAKE_DOCKER_ARGS_FILE"; then
    pass "$CASE: argv"
  else
    fail "$CASE: argv mismatch; got: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just open opens app url for given service"
  run_just_from "$TMP_DIR" open blog
  assert_status 0
  if [ -f "$FAKE_OPEN_ARGS_FILE" ] && [ "$(cat "$FAKE_OPEN_ARGS_FILE")" = "http://blog.test" ]; then
    pass "$CASE: url"
  else
    fail "$CASE: unexpected url: $(cat "$FAKE_OPEN_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just open preserves APP_URL path with APP_PORT"
  cat > "$TMP_DIR/.env" <<'EOF'
APP_URL=http://blog.test/admin
APP_PORT=8080
EOF
  run_just_from "$TMP_DIR" open blog
  assert_status 0
  if [ -f "$FAKE_OPEN_ARGS_FILE" ] && [ "$(cat "$FAKE_OPEN_ARGS_FILE")" = "http://blog.test:8080/admin" ]; then
    pass "$CASE: url"
  else
    fail "$CASE: unexpected url: $(cat "$FAKE_OPEN_ARGS_FILE" 2>/dev/null || true)"
  fi
}

test_just_loads_dotenv_for_share_and_open() {
  cat > "$TMP_DIR/.env" <<'EOF'
APP_URL=http://dotenv-blog.test
APP_PORT=8080
SAIL_SHARE_SUBDOMAIN=dotenv-demo
EOF

  CASE="just open reads APP_URL and APP_PORT from .env"
  run_just_from "$TMP_DIR" open blog
  assert_status 0
  if [ -f "$FAKE_OPEN_ARGS_FILE" ] && [ "$(cat "$FAKE_OPEN_ARGS_FILE")" = "http://dotenv-blog.test:8080" ]; then
    pass "$CASE: url"
  else
    fail "$CASE: unexpected url: $(cat "$FAKE_OPEN_ARGS_FILE" 2>/dev/null || true)"
  fi

  CASE="just share reads APP_PORT and SAIL_SHARE_SUBDOMAIN from .env"
  run_just_from "$TMP_DIR" share blog
  assert_status 0
  if grep -q 'host.docker.internal:8080' "$FAKE_DOCKER_ARGS_FILE" \
    && grep -q -- '--subdomain=dotenv-demo' "$FAKE_DOCKER_ARGS_FILE"; then
    pass "$CASE: argv"
  else
    fail "$CASE: argv mismatch; got: $(cat "$FAKE_DOCKER_ARGS_FILE" 2>/dev/null || true)"
  fi
}

test_just_help_lists_command_surface() {
  CASE="just help lists curated command surface"
  run_just_from "$TMP_DIR" help
  assert_status 0

  local expected=(
    "Lardo" "Docker Compose" "Laravel Sail" "Compose passthrough" "Notes" "Examples"
    "More: just --list" ".env" "APP_USER" "docker-compose"
    alpha attach bridge build commit config cp create down events exec
    export images kill logs ls pause port ps publish pull push restart rm scale
    start stats stop top unpause up version volumes wait watch
    artisan php composer cpx bin run debug test phpunit pest pint dusk dusk-fails tinker
    node npm npx pnpm pnpx yarn bun bunx
    mysql mariadb psql mongodb redis valkey
    shell root-shell share open docker-compose
    "(art, a)" "(bash)" "(root-bash)"
    "just docker-compose run"
    "go <service> <args...>"
    "just go my-app test ./..."
  )
  local item
  for item in "${expected[@]}"; do
    if ! printf '%s\n' "$OUTPUT" | grep -qF -- "$item"; then
      fail "$CASE: missing '$item'"
      return
    fi
  done
  pass "$CASE"
}

test_just_default_runs_help() {
  CASE="bare just runs help"
  run_just_from "$TMP_DIR"
  assert_status 0
  if printf '%s\n' "$OUTPUT" | grep -qF "More: just --list"; then
    pass "$CASE: help output"
  else
    fail "$CASE: expected help output, got: $OUTPUT"
  fi
}

just_tests=(
  test_just_exec_preserves_arguments
  test_just_exec_does_not_echo_env_values
  test_just_shell_and_root_shell_fall_back_to_sh
  test_just_removed_helpers_are_gone
  test_just_docker_compose_passes_native_options
  test_just_up_matches_compose
  test_just_logs_matches_compose
  test_just_pull_forwards_pull
  test_just_maps_all_compose_subcommands
  test_just_exposes_full_sail_command_surface
  test_just_sail_tool_commands_map_to_exec
  test_just_sail_requires_service_argument
  test_sail_exec_helper_errors
  test_just_go_maps_to_exec
  test_just_artisan_schedule_run_forces_tty
  test_just_cpx_checks_php_version
  test_just_sail_artisan_commands_map_to_exec
  test_just_sail_extended_commands_map_to_exec
  test_just_sail_dusk_commands_map_to_exec
  test_just_sail_database_commands_map_to_exec
  test_just_sail_uses_app_user_env
  test_just_sail_share_and_open
  test_just_loads_dotenv_for_share_and_open
  test_just_help_lists_command_surface
  test_just_default_runs_help
)

for test in "${just_tests[@]}"; do
  new_fixture
  "$test"
  cleanup_fixture
done

if [ "$FAIL" -gt 0 ]; then
  echo "$FAIL failure(s)" >&2
  exit 1
fi
echo "All tests passed ($PASS assertions)"
