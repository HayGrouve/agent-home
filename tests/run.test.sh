#!/usr/bin/env bash
# Tests for tests/run.sh: it must never report success for a test that did not
# run to the end. Uses a copy of the runner, so the fixtures stay out of real runs.

run_fixture() { # run_fixture <line of the test file...>
  mkdir -p "$HOME/tests"
  cp "$SOURCE_DIR/tests/run.sh" "$SOURCE_DIR/tests/lib.sh" "$HOME/tests/"
  printf '%s\n' "$@" > "$HOME/tests/fixture.test.sh"
  run "$HOME/tests/run.sh"
}

test_good_file_passes() {
  run_fixture 'test_a() { assert_eq 1 1; }' \
    'test_b() { run false; assert_status 1; }'
  assert_status 0
  assert_contains "$RUN_OUTPUT" "2 passed, 0 failed."
}

test_failed_assertion_fails() {
  run_fixture 'test_a() { assert_eq 1 2; }' \
    'test_b() { :; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "1 passed, 1 failed."
}

test_hidden_assertion_fails() {
  run_fixture 'test_a() { (assert_eq 1 2) || true; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "0 passed, 1 failed."
}

test_failed_command_fails() {
  run_fixture 'test_a() { false; :; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "0 passed, 1 failed."
}

test_early_exit_fails() {
  run_fixture 'test_a() { exit 0; assert_eq 1 2; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "[FAIL] test_a"
  assert_contains "$RUN_OUTPUT" "before finishing"
}

test_sourced_exit_fails() {
  echo 'exit 0' > "$TMPDIR/exits.sh"
  run_fixture "test_a() { source '$TMPDIR/exits.sh'; assert_eq 1 2; }"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "[FAIL] test_a"
}

test_top_level_exit_fails() {
  run_fixture 'exit 0' \
    'test_a() { :; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "[FAIL] fixture"
}

test_file_without_tests_fails() {
  run_fixture 'helper() { :; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "[FAIL] fixture"
}

test_duplicate_name_fails() {
  run_fixture 'test_a() { assert_eq 1 2; }' \
    'test_a() { :; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "defined twice: test_a"
}

test_tests_run_in_parallel_and_print_in_order() {
  export TEST_JOBS=2
  # Each test waits for the other, so they pass only if both run at once.
  # shellcheck disable=SC2016 # expanded by the fixture
  run_fixture 'meet() { : >"$SANDBOX/../$1"; timeout 10 bash -c "until [ -e \"$SANDBOX/../$2\" ]; do sleep 0.1; done"; }' \
    'test_a() { meet a b; sleep 0.5; }' \
    'test_b() { meet b a; assert_eq 1 2; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "  [PASS] test_a
  [FAIL] test_b"
  assert_contains "$RUN_OUTPUT" "1 passed, 1 failed."
}

test_one_job_runs_one_test_at_a_time() {
  export TEST_JOBS=1
  # shellcheck disable=SC2016 # expanded by the fixture
  run_fixture 'alone() { mkdir "$SANDBOX/../lock"; sleep 0.3; rmdir "$SANDBOX/../lock"; }' \
    'test_a() { alone; }' \
    'test_b() { alone; }'
  assert_status 0
}

test_killed_test_fails() {
  # shellcheck disable=SC2016 # expanded by the fixture
  run_fixture 'test_a() { kill -KILL "$$"; }'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "[FAIL] test_a"
}
