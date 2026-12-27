#!/usr/bin/env bash
# Helpers for tests/*.test.sh. tests/run.sh loads this file before each test.
#
# A test is a function named test_*. It starts with an empty $HOME, a private
# $TMPDIR, and `set -e` on, so any unexpected command failure fails the test.

set -eEuo pipefail
shopt -s inherit_errexit
trap 'echo "command failed at $(basename "${BASH_SOURCE[0]:-bash}"):$LINENO: $BASH_COMMAND" >&2' ERR

SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="$HOME/projects/agent-home" # filled by copy_repo
RUN_OUTPUT=""                    # stdout and stderr of the last `run`
RUN_STATUS=0                     # exit code of the last `run`

export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

# Copies the current working tree, uncommitted edits included, to $REPO and
# commits it there on a fresh `main`.
copy_repo() {
  mkdir -p "$REPO"
  tar -C "$SOURCE_DIR" --exclude=./.git -cf - . | tar -C "$REPO" -xf -
  git -C "$REPO" init --quiet --initial-branch=main
  git -C "$REPO" add --all
  git -C "$REPO" commit --quiet --message "test copy"
}

# Runs a command that may fail and records $RUN_OUTPUT and $RUN_STATUS.
run() {
  if RUN_OUTPUT="$("$@" 2>&1)"; then RUN_STATUS=0; else RUN_STATUS=$?; fi
}

# Prints every path under a directory with its mode, link target and content
# hash, for before/after comparison. Skips .git.
snapshot() {
  (
    cd "$1"
    find . -name .git -prune -o -printf '%p %M %l\n' | sort
    find . -name .git -prune -o -type f -exec sha256sum {} + | sort -k 2
  )
}

fail() {
  local i=0
  while [ "${BASH_SOURCE[$i]}" = "${BASH_SOURCE[0]}" ] && [ -n "${BASH_SOURCE[$((i + 1))]:-}" ]; do
    i=$((i + 1))
  done
  printf '%s:%s: %s\n' "$(basename "${BASH_SOURCE[$i]}")" "${BASH_LINENO[$((i - 1))]}" "$1" | tee -a "$SANDBOX/failed" >&2
  exit 1
}

assert_eq() { # assert_eq <expected> <actual> [what]
  [ "$1" = "$2" ] && return 0
  fail "${3:-values} differ (- expected, + actual)
$(diff -u <(printf '%s\n' "$1") <(printf '%s\n' "$2") | tail -n +4 || true)"
}

assert_status() { # assert_status <expected>, after `run`
  [ "$RUN_STATUS" -eq "$1" ] || fail "expected exit $1, got $RUN_STATUS. Output:
$RUN_OUTPUT"
}

assert_contains() { # assert_contains <text> <substring>
  [[ "$1" == *"$2"* ]] || fail "expected to find '$2' in:
$1"
}

assert_not_contains() { # assert_not_contains <text> <substring>
  [[ "$1" != *"$2"* ]] || fail "did not expect '$2' in:
$1"
}

assert_link() { # assert_link <path> <target>
  [ -L "$1" ] || fail "$1 is not a symlink"
  assert_eq "$2" "$(readlink "$1")" "target of $1"
}
