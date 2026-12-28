#!/usr/bin/env bash
# Tests for scripts/init-project.sh.

INIT="$SOURCE_DIR/scripts/init-project.sh"
PROJECT="$HOME/projects/my-app"

# Prints the path of the only backup folder.
backup_dir() {
  local dirs=("$HOME/.agent-home-backups"/*)
  if [ "${#dirs[@]}" -ne 1 ] || [ ! -d "${dirs[0]}" ]; then fail "expected one backup folder, got: ${dirs[*]}"; fi
  printf '%s\n' "${dirs[0]}"
}

test_new_project_gets_both_files() {
  run "$INIT" "$PROJECT"
  assert_status 0
  assert_eq "# my-app — Agent Instructions" "$(head -n 1 "$PROJECT/AGENTS.md")" "heading"
  assert_eq "$(tail -n +2 "$SOURCE_DIR/templates/new-project/AGENTS.md")" "$(tail -n +2 "$PROJECT/AGENTS.md")" "rest of AGENTS.md"
  assert_eq "@AGENTS.md" "$(cat "$PROJECT/CLAUDE.md")" "CLAUDE.md"
  [ ! -e "$HOME/.agent-home-backups" ] || fail "a backup folder was created for nothing"
}

test_special_characters_in_the_name_are_literal() {
  local name
  # shellcheck disable=SC2016 # must stay unexpanded
  for name in 'R&D' 'a\b' 'a|b' 'a\&b' '\1 $HOME *'; do
    run "$INIT" "$HOME/projects/$name"
    assert_status 0
    assert_eq "# $name — Agent Instructions" "$(head -n 1 "$HOME/projects/$name/AGENTS.md")" "heading"
  done
}

test_existing_files_are_kept_without_force() {
  mkdir -p "$PROJECT"
  printf 'my rules\n' > "$PROJECT/AGENTS.md"
  ln -s "$HOME/missing.md" "$PROJECT/CLAUDE.md"
  local before
  before="$(snapshot "$HOME")"

  run "$INIT" "$PROJECT"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "[skip]    $PROJECT/AGENTS.md"
  assert_contains "$RUN_OUTPUT" "[skip]    $PROJECT/CLAUDE.md"
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"
}

test_force_backs_up_replaced_files() {
  mkdir -p "$PROJECT"
  printf 'my rules\n' > "$PROJECT/AGENTS.md"
  printf 'my pointer\n' > "$PROJECT/CLAUDE.md"

  run "$INIT" "$PROJECT" --force
  assert_status 0
  local bak
  bak="$(backup_dir)"
  [[ "$(basename "$bak")" =~ ^[0-9]{8}-[0-9]{6}-[0-9]+$ ]] || fail "unexpected backup folder name: $bak"
  assert_eq "my rules" "$(cat "$bak/projects/my-app/AGENTS.md")" "AGENTS.md backup"
  assert_eq "my pointer" "$(cat "$bak/projects/my-app/CLAUDE.md")" "CLAUDE.md backup"
  assert_contains "$RUN_OUTPUT" "[backup]  $PROJECT/AGENTS.md -> $bak/projects/my-app/AGENTS.md"
  assert_contains "$RUN_OUTPUT" "[backup]  $PROJECT/CLAUDE.md -> $bak/projects/my-app/CLAUDE.md"
  assert_contains "$(cat "$PROJECT/AGENTS.md")" "# my-app"
  assert_eq "@AGENTS.md" "$(cat "$PROJECT/CLAUDE.md")" "CLAUDE.md"
}

test_relative_folder_is_backed_up_inside_the_backup_folder() {
  mkdir -p "$PROJECT" "$HOME/elsewhere"
  printf 'my rules\n' > "$PROJECT/AGENTS.md"
  cd "$HOME/elsewhere" || return
  run "$INIT" ../projects/my-app --force
  assert_status 0
  assert_eq "my rules" "$(cat "$(backup_dir)/projects/my-app/AGENTS.md")" "backup"
}

test_force_never_overwrites_a_backup() {
  mkdir -p "$PROJECT" "$HOME/bin"
  printf 'my rules\n' > "$PROJECT/AGENTS.md"
  printf '#!/bin/sh\necho 20260101-000000\n' > "$HOME/bin/date"
  chmod +x "$HOME/bin/date"
  # exec keeps the pid, so the script picks the name of a folder that exists.
  # shellcheck disable=SC2016 # expanded by the inner bash
  PATH="$HOME/bin:$PATH" run bash -c '
    bak="$HOME/.agent-home-backups/20260101-000000-$$/projects/my-app"
    mkdir -p "$bak"
    echo "older backup" > "$bak/AGENTS.md"
    exec "$@"' bash "$INIT" "$PROJECT" --force
  assert_eq "older backup" "$(cat "$(backup_dir)/projects/my-app/AGENTS.md")" "older backup"
  assert_status 1
  assert_eq "my rules" "$(cat "$PROJECT/AGENTS.md")" "AGENTS.md"
}

test_force_does_not_write_through_a_symlink() {
  mkdir -p "$PROJECT"
  printf 'shared rules\n' > "$HOME/shared.md"
  ln -s "$HOME/shared.md" "$PROJECT/AGENTS.md"
  ln -s "$HOME/missing.md" "$PROJECT/CLAUDE.md"

  run "$INIT" "$PROJECT" --force
  assert_status 0
  assert_eq "shared rules" "$(cat "$HOME/shared.md")" "link target"
  [ ! -e "$HOME/missing.md" ] || fail "wrote through a dangling symlink"
  if [ -L "$PROJECT/AGENTS.md" ] || [ -L "$PROJECT/CLAUDE.md" ]; then fail "a symlink was kept"; fi
  local bak
  bak="$(backup_dir)"
  assert_link "$bak/projects/my-app/AGENTS.md" "$HOME/shared.md"
  assert_link "$bak/projects/my-app/CLAUDE.md" "$HOME/missing.md"
  assert_contains "$RUN_OUTPUT" "$PROJECT/AGENTS.md (symlink to $HOME/shared.md)"
}

test_force_works_before_the_folder() {
  mkdir -p "$PROJECT"
  printf 'my rules\n' > "$PROJECT/AGENTS.md"
  cd "$HOME" || return
  run "$INIT" --force "$PROJECT"
  assert_status 0
  assert_contains "$(cat "$PROJECT/AGENTS.md")" "# my-app"
  assert_eq "my rules" "$(cat "$(backup_dir)/projects/my-app/AGENTS.md")" "backup"
}

test_help_prints_usage_and_creates_nothing() {
  cd "$HOME" || return
  local flag
  for flag in --help -h; do
    run "$INIT" "$flag"
    assert_status 0
    assert_contains "$RUN_OUTPUT" "Usage: $INIT <target-project-dir> [--force]"
  done
  run "$INIT" "$PROJECT" --help
  assert_status 0
  assert_eq "" "$(ls -A "$HOME")" "files in HOME"
}

# Expects exit 1, usage on stderr only, and nothing created.
assert_usage_error() { # assert_usage_error <message> <argument...>
  local message="$1" err="$TMPDIR/stderr"
  shift
  # shellcheck disable=SC2016 # expanded by the inner bash
  run bash -c '"$@" 2>"$0"' "$err" "$INIT" "$@"
  assert_status 1
  assert_eq "" "$RUN_OUTPUT" "stdout"
  assert_contains "$(cat "$err")" "$message"
  assert_contains "$(cat "$err")" "Usage: $INIT"
  assert_eq "" "$(ls -A "$HOME")" "files in HOME"
}

test_bad_arguments_fail_and_create_nothing() {
  cd "$HOME" || return
  assert_usage_error "Missing <target-project-dir>."
  assert_usage_error "Missing <target-project-dir>." --force
  assert_usage_error "Missing <target-project-dir>." ""
  assert_usage_error "Unknown option: --forec" "$PROJECT" --forec
  assert_usage_error "Unknown option: --forec" --forec "$PROJECT"
  assert_usage_error "Unknown option: -f" -f
  assert_usage_error "Unexpected argument: other" "$PROJECT" other
  assert_usage_error "Unexpected argument: other" "$PROJECT" other --force
}
