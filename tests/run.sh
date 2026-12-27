#!/usr/bin/env bash
# Runs every test_* function in tests/*.test.sh, each in its own bash process
# with a clean environment and a throwaway HOME. Exits non-zero if any fails.
# Usage: ./tests/run.sh [tests/<name>.test.sh]

set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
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
trap 'chmod -R u+rwX "$SANDBOX_ROOT"; rm -rf "$SANDBOX_ROOT"' EXIT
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

for file in "${FILES[@]}"; do
  label="$(basename "$file" .test.sh)"
  sandbox="$SANDBOX_ROOT/$label"
  log="$SANDBOX_ROOT/$label.log"
  echo "==> $label"

  if ! names="$(in_sandbox "$sandbox" "$file" compgen -A function test_ 2>"$log")"; then
    echo "no test_* functions found, or the file failed to load" >>"$log"
    fail "$label" "$log"
    continue
  fi

  # Bash keeps only the last function of a name, so a duplicate would never run.
  sed -nE 's/^(function +)?(test_\w+) *(\(\)|\{).*/defined twice: \2/p' "$file" | sort | uniq -d >"$log"
  if [ -s "$log" ]; then
    fail "$label" "$log"
  fi

  for name in $names; do
    if in_sandbox "$sandbox.$name" "$file" "$name" >"$log" 2>&1; then
      pass "$name"
    else
      fail "$name" "$log"
    fi
  done
done

echo ""
echo "$PASSED passed, $FAILED failed."
[ "$FAILED" -eq 0 ]
