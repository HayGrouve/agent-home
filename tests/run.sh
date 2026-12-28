#!/usr/bin/env bash
# Runs every test_* function in tests/*.test.sh, each in its own bash process
# with a clean environment and a throwaway HOME. Tests run in parallel.
# Exits non-zero if any test fails.
# Usage: ./tests/run.sh [tests/<name>.test.sh]   (TEST_JOBS=1 runs one at a time)

set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Half the cores, so that tests with time limits stay reliable.
MAX_JOBS="${TEST_JOBS:-$((($(nproc) + 1) / 2))}"
if ! [[ "$MAX_JOBS" =~ ^[1-9][0-9]*$ ]]; then
  echo "TEST_JOBS must be a whole number of 1 or more, not '$MAX_JOBS'." >&2
  exit 2
fi
PASSED=0
FAILED=0

if [ $# -gt 1 ] || { [ $# -eq 1 ] && [ ! -f "$1" ]; }; then
  echo "Usage: $0 [tests/<name>.test.sh]" >&2
  exit 1
elif [ $# -eq 1 ]; then
  FILES=("$(cd "$(dirname "$1")" && pwd)/$(basename "$1")")
else
  FILES=("$TESTS_DIR"/*.test.sh)
fi

SANDBOX_ROOT="$(mktemp -d)"
cleanup() {
  local pid
  for pid in $(jobs -rp); do kill -- "-$pid" 2>/dev/null || true; done
  chmod -R u+rwX "$SANDBOX_ROOT"
  rm -rf "$SANDBOX_ROOT"
}
trap cleanup EXIT
SANDBOX_ROOT="$(cd "$SANDBOX_ROOT" && pwd -P)"

pass() { printf '  [PASS] %s\n' "$1"; PASSED=$((PASSED + 1)); }
fail() { printf '  [FAIL] %s\n' "$1"; sed 's/^/         /' "$2"; FAILED=$((FAILED + 1)); }

# Loads lib.sh and a test file in a fresh sandbox, then runs a command there.
# env -i keeps the real HOME, git settings and tokens out of the tests.
# Exit code 0 is not enough to succeed: the command must also have returned (an
# early `exit 0` leaves no done file), and no assertion may have failed (a failed
# file cannot be hidden by `|| true` or a subshell).
in_sandbox() { # in_sandbox <sandbox> <test_file> <command...>
  local sandbox="$1"
  shift
  mkdir -p "$sandbox/home" "$sandbox/tmp"
  # shellcheck disable=SC2016 # expanded by the inner bash
  env -i PATH="$PATH" HOME="$sandbox/home" TMPDIR="$sandbox/tmp" SANDBOX="$sandbox" \
    bash -c 'source "$0"; source "$1"; shift; "$@"; : >"$SANDBOX/done"' "$TESTS_DIR/lib.sh" "$@" </dev/null || return 1
  [ -e "$sandbox/done" ] || { echo "exited with status 0 before finishing" >&2; return 1; }
  [ ! -e "$sandbox/failed" ]
}

# Runs a test in the background once fewer than MAX_JOBS are running. Leaves its
# output in <sandbox>.log and, only if it succeeded, <sandbox>.ok.
start_test() { # start_test <sandbox> <test_file> <name>
  while [ "$(jobs -rp | wc -l)" -ge "$MAX_JOBS" ]; do wait -n || true; done
  { if in_sandbox "$@" >"$1.log" 2>&1; then : >"$1.ok"; fi; } &
}

# Job control gives each test a process group, so that Ctrl-C can stop all of it.
set -m
for file in "${FILES[@]}"; do
  sandbox="$SANDBOX_ROOT/$(basename "$file" .test.sh)"
  if in_sandbox "$sandbox" "$file" compgen -A function test_ >"$sandbox.names" 2>"$sandbox.log"; then
    : >"$sandbox.ok"
    # Bash keeps only the last function of a name, so a duplicate would never run.
    sed -nE 's/^(function +)?(test_\w+) *(\(\)|\{).*/defined twice: \2/p' "$file" | sort | uniq -d >"$sandbox.twice"
    while read -r name; do start_test "$sandbox.$name" "$file" "$name"; done <"$sandbox.names"
  else
    echo "no test_* functions found, or the file failed to load" >>"$sandbox.log"
  fi
done
wait

# Shows the results in the order of the files, not in the order they finished.
for file in "${FILES[@]}"; do
  label="$(basename "$file" .test.sh)"
  sandbox="$SANDBOX_ROOT/$label"
  echo "==> $label"
  if [ ! -e "$sandbox.ok" ]; then
    fail "$label" "$sandbox.log"
    continue
  fi
  if [ -s "$sandbox.twice" ]; then
    fail "$label" "$sandbox.twice"
  fi
  while read -r name; do
    if [ -e "$sandbox.$name.ok" ]; then pass "$name"; else fail "$name" "$sandbox.$name.log"; fi
  done <"$sandbox.names"
done

echo ""
echo "$PASSED passed, $FAILED failed."
[ "$FAILED" -eq 0 ]
