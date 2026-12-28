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

# Links the given folder under $HOME to a folder in the repo, as old setups did.
link_into_repo() { # link_into_repo <path under HOME> <path in repo>
  mkdir -p "$(dirname "$HOME/$1")"
  ln -s "$REPO/$2" "$HOME/$1"
}

assert_install_keeps_repo_and_passes_doctor() {
  local before
  before="$(snapshot "$REPO")"
  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_eq "$before" "$(snapshot "$REPO")" "repo before and after"
  assert_eq "" "$(git -C "$REPO" status --porcelain)" "git status"

  run "$REPO/scripts/doctor.sh"
  assert_status 0
}

test_skill_folders_linked_into_repo_become_real_folders() {
  copy_repo
  link_into_repo .claude/skills skills
  link_into_repo .agents/skills skills

  assert_install_keeps_repo_and_passes_doctor
  [ ! -L "$HOME/.claude/skills" ] || fail ".claude/skills is still a symlink"
  [ ! -L "$HOME/.agents/skills" ] || fail ".agents/skills is still a symlink"
  assert_link "$HOME/.agent-home-backups"/*/.claude/skills "$REPO/skills"
  assert_link "$HOME/.agent-home-backups"/*/.agents/skills "$REPO/skills"
}

test_other_folders_linked_into_repo_become_real_folders() {
  copy_repo
  link_into_repo .claude/hooks hooks
  link_into_repo .claude/docs docs
  link_into_repo .gemini/config config/antigravity
  link_into_repo .agents ""

  assert_install_keeps_repo_and_passes_doctor
}

test_folder_linked_into_repo_through_dotfiles() {
  copy_repo
  mkdir -p "$HOME/dotfiles"
  ln -s "$REPO/skills" "$HOME/dotfiles/skills"
  mkdir "$HOME/.claude"
  ln -s ../dotfiles/skills "$HOME/.claude/skills"

  assert_install_keeps_repo_and_passes_doctor
  assert_link "$HOME/dotfiles/skills" "$REPO/skills"
}

test_harness_home_inside_repo_is_refused() {
  copy_repo
  link_into_repo .claude config/claude
  local before_repo before_home
  before_repo="$(snapshot "$REPO")"
  before_home="$(snapshot "$HOME")"

  run "$REPO/scripts/install.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "$HOME/.claude must be a folder outside $REPO"
  assert_eq "$before_repo" "$(snapshot "$REPO")" "repo before and after"
  assert_eq "$before_home" "$(snapshot "$HOME")" "HOME before and after"
}

test_link_whose_parent_is_in_the_repo_is_refused() {
  copy_repo
  link_into_repo .t3/userdata/providers/antigravity/work ""
  local before
  before="$(snapshot "$REPO")"

  run "$REPO/scripts/install.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "refusing to touch"
  assert_eq "$before" "$(snapshot "$REPO")" "repo before and after"
}

test_realpath_without_m_is_refused_before_any_change() {
  copy_repo
  link_into_repo .claude/skills skills
  mkdir "$HOME/bin"
  # shellcheck disable=SC2016 # expanded by the fake realpath
  printf '#!/bin/sh\n[ "$1" != -m ] || { echo "illegal option -- m" >&2; exit 1; }\nexec %s "$@"\n' \
    "$(command -v realpath)" > "$HOME/bin/realpath"
  chmod +x "$HOME/bin/realpath"
  chmod -x "$REPO/hooks/typecheck.sh"
  local before
  before="$(snapshot "$HOME")"

  run env PATH="$HOME/bin:$PATH" "$REPO/scripts/install.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "'realpath -m' (GNU coreutils) is needed"
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"
}

test_skills_folder_linked_to_dotfiles_is_kept() {
  copy_repo
  mkdir -p "$HOME/.claude" "$HOME/dotfiles/skills/mine"
  ln -s "$HOME/dotfiles/skills" "$HOME/.claude/skills"

  assert_install_keeps_repo_and_passes_doctor
  assert_link "$HOME/.claude/skills" "$HOME/dotfiles/skills"
  assert_link "$HOME/dotfiles/skills/audit" "$REPO/skills/audit"
  [ -d "$HOME/dotfiles/skills/mine" ] || fail "the user's own skill is gone"
}

test_linked_worktree_is_refused_before_any_change() {
  copy_repo
  local worktree="$HOME/projects/agent home wt" before
  git -C "$REPO" worktree add --quiet "$worktree" -b topic
  chmod -x "$worktree/hooks/typecheck.sh"
  before="$(snapshot "$HOME")"

  run "$worktree/scripts/install.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "Run $REPO/scripts/install.sh instead"
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"

  run env GIT_DIR="$REPO/.git" "$worktree/scripts/install.sh"
  assert_status 1
  run env GIT_DIR="$REPO/.git/worktrees/agent home wt" "$REPO/scripts/install.sh"
  assert_status 0
}

test_install_works_without_git() {
  copy_repo
  rm -rf "$REPO/.git"
  run "$REPO/scripts/install.sh"
  assert_status 0

  # A copy without its own .git inside another project's linked Worktree.
  git init --quiet "$HOME/other"
  git -C "$HOME/other" commit --quiet --allow-empty --message first
  git -C "$HOME/other" worktree add --quiet "$HOME/other-wt" -b topic
  mv "$REPO" "$HOME/other-wt/agent-home"
  run "$HOME/other-wt/agent-home/scripts/install.sh"
  assert_status 0
}

test_foreign_symlinks_are_backed_up_and_logged() {
  copy_repo
  mkdir -p "$HOME/.claude" "$HOME/.gemini/config" "$HOME/dotfiles/skills"
  printf 'mine\n' > "$HOME/dotfiles/rules.md"
  ln -s ../dotfiles/rules.md "$HOME/.claude/CLAUDE.md"
  ln -s "$HOME/dotfiles/skills" "$HOME/.gemini/config/skills"
  ln -s /nonexistent/settings.json "$HOME/.claude/settings.json"

  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "[backup] $HOME/.claude/CLAUDE.md (symlink to ../dotfiles/rules.md) -> $HOME/.agent-home-backups/"
  assert_link "$HOME/.agent-home-backups"/*/.claude/CLAUDE.md ../dotfiles/rules.md
  assert_link "$HOME/.agent-home-backups"/*/.gemini/config/skills "$HOME/dotfiles/skills"
  assert_link "$HOME/.agent-home-backups"/*/.claude/settings.json /nonexistent/settings.json
  assert_eq "mine" "$(cat "$HOME/dotfiles/rules.md")" "link target"
  assert_link "$HOME/.claude/CLAUDE.md" "$REPO/rules/global.md"
}

test_backups_in_the_same_second_are_all_kept() {
  copy_repo
  mkdir -p "$HOME/bin" "$HOME/.claude"
  printf '#!/bin/sh\necho 20260101-000000\n' > "$HOME/bin/date"
  chmod +x "$HOME/bin/date"

  local text
  for text in first second; do
    rm -f "$HOME/.claude/CLAUDE.md"
    printf '%s\n' "$text" > "$HOME/.claude/CLAUDE.md"
    run env PATH="$HOME/bin:$PATH" "$REPO/scripts/install.sh"
    assert_status 0
  done
  assert_eq $'first\nsecond' "$(cat "$HOME/.agent-home-backups"/20260101-000000*/.claude/CLAUDE.md | sort)" "backups"
}

# Prints the decisions of an install, without the backup folder's unique name.
decisions() {
  printf '%s\n' "$RUN_OUTPUT" | grep -E '^  \[(ok|linked|backup|pruned)\]' | sed 's|\(/.agent-home-backups/\)[^/]*|\1X|'
}

test_dry_run_shows_the_real_decisions_and_changes_nothing() {
  copy_repo
  link_into_repo .claude/skills skills
  mkdir -p "$HOME/.agents/skills" "$HOME/.t3/userdata/providers/antigravity/work/config"
  ln -s "$REPO/skills/gone" "$HOME/.agents/skills/gone"
  ln -s "$REPO/skills/audit" "$HOME/.agents/skills/audit"
  ln -s /nonexistent "$HOME/.claude/docs"
  printf 'my own rules\n' > "$HOME/.claude/CLAUDE.md"
  chmod -x "$REPO/hooks/typecheck.sh"
  local before expected
  before="$(snapshot "$HOME")"

  run "$REPO/scripts/install.sh" --dry-run
  assert_status 0
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"
  expected="$(decisions)"
  assert_contains "$expected" "[pruned]"
  assert_contains "$expected" "[ok]"

  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_eq "$expected" "$(decisions)" "dry run and real run"
}

test_dry_run_on_an_empty_home_creates_nothing() {
  copy_repo
  run "$REPO/scripts/install.sh" --dry-run
  assert_status 0
  assert_contains "$RUN_OUTPUT" "[linked] $HOME/.claude/CLAUDE.md"
  assert_eq "projects" "$(ls -A "$HOME")" "HOME"
}

test_help_and_unknown_arguments() {
  copy_repo
  run "$REPO/scripts/install.sh" --help
  assert_status 0
  assert_contains "$RUN_OUTPUT" "--dry-run"

  run "$REPO/scripts/install.sh" --dry-run --bogus
  assert_status 1
  assert_contains "$RUN_OUTPUT" "Unknown argument: --bogus"
  assert_contains "$RUN_OUTPUT" "Usage:"
  assert_eq "" "$("$REPO/scripts/install.sh" --bogus 2>/dev/null || true)" "stdout"
  assert_eq "projects" "$(ls -A "$HOME")" "HOME"
}

test_paths_with_spaces() {
  HOME="$HOME/my home"
  REPO="$HOME/my projects/agent home"
  copy_repo
  link_into_repo .claude/skills skills
  mkdir -p "$HOME/.gemini/config"
  printf 'mine\n' > "$HOME/.gemini/config/GEMINI.md"

  assert_install_keeps_repo_and_passes_doctor
  assert_eq "mine" "$(cat "$HOME/.agent-home-backups"/*/.gemini/config/GEMINI.md)" "backup"

  local before
  before="$(snapshot "$HOME")"
  run "$REPO/scripts/install.sh"
  assert_status 0
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"
}

test_unreadable_git_link_is_refused_before_any_change() {
  copy_repo
  rm -rf "$REPO/.git"
  printf 'gitdir: %s/gone/.git/worktrees/topic\n' "$HOME" > "$REPO/.git"
  run "$REPO/scripts/install.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "may be a linked Worktree"
  assert_eq "projects" "$(ls -A "$HOME")" "HOME"
}

test_t3_config_linked_to_antigravity_does_not_link_to_itself() {
  copy_repo
  mkdir -p "$HOME/.gemini/config" "$HOME/.t3/userdata/providers/antigravity/work"
  ln -s "$HOME/.gemini/config" "$HOME/.t3/userdata/providers/antigravity/work/config"

  assert_install_keeps_repo_and_passes_doctor
  assert_link "$HOME/.gemini/config/GEMINI.md" "$REPO/rules/global.md"
  assert_link "$HOME/.gemini/config/skills" "$REPO/skills"
}
