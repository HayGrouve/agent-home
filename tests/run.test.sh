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
