#!/usr/bin/env bash
# Tests for scripts/install.sh.

test_fresh_install_passes_doctor() {
  copy_repo
  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_link "$HOME/.claude/CLAUDE.md" "$REPO/rules/global.md"

  run "$REPO/scripts/doctor.sh"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "All checks passed."
}

test_second_install_changes_nothing() {
  copy_repo
  run "$REPO/scripts/install.sh"
  assert_status 0
  local before
  before="$(snapshot "$HOME")"

  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_not_contains "$RUN_OUTPUT" "[linked]"
  assert_not_contains "$RUN_OUTPUT" "[backup]"
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"
}

test_existing_file_is_backed_up_and_linked() {
  copy_repo
  mkdir -p "$HOME/.claude"
  printf 'my own rules\n' > "$HOME/.claude/CLAUDE.md"

  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_link "$HOME/.claude/CLAUDE.md" "$REPO/rules/global.md"
  assert_eq "my own rules" "$(cat "$HOME/.agent-home-backups"/*/.claude/CLAUDE.md)" "backup"
}
