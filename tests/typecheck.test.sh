#!/usr/bin/env bash
# Tests for hooks/typecheck.sh, with a fake tsc.

HOOK="$SOURCE_DIR/hooks/typecheck.sh"

# Creates $SANDBOX/<name> with a tsconfig.json and a fake tsc. The fake logs
# "<dir name> <last argument>" to $SANDBOX/calls and is driven by files next to
# the config it is given: <config>.run is executed, <config>.errors makes it fail.
make_project() { # make_project <name> [tsconfig content]
  local dir="$SANDBOX/$1" config='{}'
  [ $# -eq 1 ] || config="$2"
  mkdir -p "$dir/node_modules/.bin"
  printf '%s\n' "$config" > "$dir/tsconfig.json"
  cat > "$dir/node_modules/.bin/tsc" <<'EOF'
#!/usr/bin/env bash
config="${!#}"
echo "$(basename "$PWD") $config" >> "$SANDBOX/calls"
[ "$config" = . ] && config=tsconfig.json
[ -f "$config.run" ] && source "$config.run"
[ -f "$config.errors" ] || exit 0
cat "$config.errors"
exit 2
EOF
  chmod +x "$dir/node_modules/.bin/tsc"
}
export SANDBOX

break_config() { echo "a.ts(1,1): error TS2322: broken ${2:-}" > "$SANDBOX/$1.errors"; }
fix_config() { rm "$SANDBOX/$1.errors"; }
mark() { printf '{"session_id":"s","tool_input":{"file_path":"%s/%s/a.ts"}}' "$SANDBOX" "$1" | "$HOOK" mark; }
check() { "$HOOK" check <<< '{"session_id":"s"}'; }
calls() { cat "$SANDBOX/calls" 2>/dev/null || true; }

assert_silent_pass() {
  assert_status 0
  assert_eq "" "$RUN_OUTPUT" "output"
}

test_failing_project_is_rechecked_until_it_passes() {
  make_project app
  break_config app/tsconfig.json
  mark app
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "error TS2322: broken"
  assert_contains "$RUN_OUTPUT" "attempt 1/3"
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "attempt 2/3"

  fix_config app/tsconfig.json
  run check
  assert_silent_pass

  # Passing clears the attempts.
  break_config app/tsconfig.json
  mark app
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "attempt 1/3"
}

test_passing_project_leaves_the_list() {
  make_project good
  make_project bad
  break_config bad/tsconfig.json
  mark good
  mark bad
  run check
  assert_status 2
  run check
  assert_status 2
  assert_eq $'good .\nbad .\nbad .' "$(calls)" "tsc calls"
}

test_gives_up_after_three_attempts_and_tells_the_user() {
  # shellcheck disable=SC1003 # a folder name with a quote and a backslash
  local name='we"ird\app' i
  make_project "$name"
  break_config "$name/tsconfig.json"
  mark 'we\"ird\\app'
  for i in 1 2 3; do
    run check
    assert_status 2
    assert_contains "$RUN_OUTPUT" "attempt $i/3"
  done

  run check
  assert_status 0
  assert_eq "{\"systemMessage\":\"Typecheck: $SANDBOX/we\\\"ird\\\\app still has type errors after 3 attempts.\"}" "$RUN_OUTPUT" "message"
  run check
  assert_silent_pass

  # Giving up clears the attempts.
  mark 'we\"ird\\app'
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "attempt 1/3"
}

test_new_project_gets_its_own_attempts() {
  make_project old
  make_project new
  break_config old/tsconfig.json
  break_config new/tsconfig.json
  mark old
  for _ in 1 2 3; do run check; done

  mark new
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "$SANDBOX/new (attempt 1/3)"
  assert_contains "$RUN_OUTPUT" "$SANDBOX/old still has type errors after 3 attempts."

  fix_config new/tsconfig.json
  run check
  assert_status 0
  assert_eq "{\"systemMessage\":\"Typecheck: $SANDBOX/old still has type errors after 3 attempts.\"}" "$RUN_OUTPUT" "message"
}

test_edit_during_a_check_is_not_lost() {
  make_project app
  mark app
  # A parallel agent breaks the project after tsc has read it.
  declare -p HOOK > "$SANDBOX/app/tsconfig.json.run"
  declare -f mark >> "$SANDBOX/app/tsconfig.json.run"
  echo 'mark app; rm tsconfig.json.run; echo "error TS1: late" > tsconfig.json.errors; exit 0' >> "$SANDBOX/app/tsconfig.json.run"
  run check
  assert_silent_pass
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "error TS1: late"
}

test_solution_checks_every_referenced_project() {
  # shellcheck disable=SC2016 # "$schema" is literal
  make_project app '{
  // "files": ["comment.ts"],
  "$schema": "https://example.com/tsconfig", /* "include": ["x"] /* **/
  "compilerOptions" : { "paths": { "files": ["./x"] } },
  "references"
    : [ { "path" : "./tsconfig.app.json" }, {"path":"packages/lib",}, { "path": "./gone" }, ],
  "files": [ ],
}'
  mkdir -p "$SANDBOX/app/packages/lib" "$SANDBOX/app/packages/deep"
  echo '{"include":["src"]}' > "$SANDBOX/app/tsconfig.app.json"
  echo '{"include":["src"],"references":[{"path":"../deep"}]}' > "$SANDBOX/app/packages/lib/tsconfig.json"
  echo '{"files":[],"references":[{"path":"../lib"},{"path":"../.."}]}' > "$SANDBOX/app/packages/deep/tsconfig.json"
  break_config app/tsconfig.app.json one
  break_config app/packages/deep/tsconfig.json two
  mark app
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "broken one"
  assert_contains "$RUN_OUTPUT" "broken two"
  assert_eq "app .
app $SANDBOX/app/tsconfig.app.json
app $SANDBOX/app/packages/lib/tsconfig.json
app $SANDBOX/app/packages/deep/tsconfig.json" "$(calls)" "tsc calls"
}

test_config_with_its_own_files_is_checked_alone() {
  make_project files '{"files":["a.ts"],"references":[{"path":"lib"}]}'
  make_project include '{"files":[],"include":["src"],"references":[{"path":"lib"}]}'
  make_project default '{"references":[{"path":"lib"}]}'
  local name
  for name in files include default; do
    mkdir "$SANDBOX/$name/lib"
    echo '{}' > "$SANDBOX/$name/lib/tsconfig.json"
    mark "$name"
  done
  run check
  assert_silent_pass
  assert_eq $'files .\ninclude .\ndefault .' "$(calls)" "tsc calls"
}

test_unbuilt_reference_does_not_block() {
  make_project app '{"files":[],"references":[{"path":"tsconfig.app.json"}]}'
  echo '{}' > "$SANDBOX/app/tsconfig.app.json"
  echo "a.ts(1,1): error TS6305: Output file has not been built" > "$SANDBOX/app/tsconfig.app.json.errors"
  mark app
  run check
  assert_status 0
  assert_eq "{\"systemMessage\":\"Typecheck: $SANDBOX/app was not fully checked: projects it references are not built (tsc -b).\"}" "$RUN_OUTPUT" "message"

  echo "a.ts(2,1): error TS2322: real" >> "$SANDBOX/app/tsconfig.app.json.errors"
  mark app
  run check
  assert_status 2
}

test_timeout_is_reported_and_is_not_an_attempt() {
  export TYPECHECK_TSC_LIMIT=1
  make_project app
  break_config app/tsconfig.json
  mark app
  run check
  assert_status 2

  echo 'sleep 30' > "$SANDBOX/app/tsconfig.json.run"
  run check
  assert_status 0
  assert_eq "{\"systemMessage\":\"Typecheck: $SANDBOX/app was not fully checked: tsc timed out.\"}" "$RUN_OUTPUT" "message"

  rm "$SANDBOX/app/tsconfig.json.run"
  run check
  assert_status 2
  assert_contains "$RUN_OUTPUT" "attempt 2/3"
}

test_timeout_does_not_slow_down_every_later_turn() {
  export TYPECHECK_TSC_LIMIT=1
  make_project app
  echo 'sleep 30' > "$SANDBOX/app/tsconfig.json.run"
  mark app
  run check
  assert_status 0
  assert_contains "$RUN_OUTPUT" "tsc timed out"
  run check
  assert_silent_pass
}

test_run_stays_inside_the_total_limit() {
  export TYPECHECK_TSC_LIMIT=2 TYPECHECK_TOTAL_LIMIT=3
  local name
  for name in one two three; do
    make_project "$name"
    echo 'sleep 30' > "$SANDBOX/$name/tsconfig.json.run"
    mark "$name"
  done
  SECONDS=0
  run check
  [ "$SECONDS" -le 5 ] || fail "took $SECONDS s"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "$SANDBOX/one was not fully checked: tsc timed out."
  assert_contains "$RUN_OUTPUT" "$SANDBOX/two was skipped for lack of time."
  assert_contains "$RUN_OUTPUT" "$SANDBOX/three was skipped for lack of time."

  # The skipped ones are checked next time.
  rm "$SANDBOX/two/tsconfig.json.run" "$SANDBOX/three/tsconfig.json.run" "$SANDBOX/calls"
  run check
  assert_silent_pass
  assert_eq $'two .\nthree .' "$(calls)" "tsc calls"
}

test_clean_project_and_project_without_tsc_are_silent() {
  make_project clean
  mkdir "$SANDBOX/bare"
  echo '{}' > "$SANDBOX/bare/tsconfig.json"
  mark clean
  mark bare
  run check
  assert_silent_pass
  assert_eq "clean ." "$(calls)" "tsc calls"
}
