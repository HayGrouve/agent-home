#!/usr/bin/env bash
# Tests for scripts/sync-mattpocock.sh, using a small fake upstream.

UPSTREAM="$SANDBOX/upstream"

add_skill() { # add_skill <path in the upstream checkout>
  mkdir -p "$UPSTREAM/$1"
  printf -- '---\nname: %s\ndescription: From upstream.\n---\n' "$(basename "$1")" > "$UPSTREAM/$1/SKILL.md"
}

publish() { # publish <path>... writes the upstream skill list
  local list
  list="$(printf ', "%s"' "$@")"
  mkdir -p "$UPSTREAM/.claude-plugin"
  printf '{"version": "9.9.9", "skills": [%s]}\n' "${list:2}" > "$UPSTREAM/.claude-plugin/plugin.json"
}

# A copy of the repo and an upstream with one valid skill, which sorts first.
# A sync that stops halfway has therefore already changed something.
setup_sync() {
  copy_repo
  add_skill skills/aaa-valid
}

sync_from_upstream() { run "$REPO/scripts/sync-mattpocock.sh" --from "$UPSTREAM"; }

assert_sync_aborts() { # assert_sync_aborts <text in the message>...
  local before text
  before="$(snapshot "$REPO")"
  sync_from_upstream
  assert_status 1
  assert_contains "$RUN_OUTPUT" "nothing was changed"
  for text in "$@"; do assert_contains "$RUN_OUTPUT" "$text"; done
  assert_eq "$before" "$(snapshot "$REPO")" "repo before and after"
  [ ! -e "$HOME/.claude" ] || fail "install.sh ran after an aborted sync"
}

test_sync_adds_updates_and_removes() {
  setup_sync
  add_skill skills/engineering/tdd
  mkdir "$UPSTREAM/skills/engineering/tdd/agents"
  printf 'extra\n' > "$UPSTREAM/skills/engineering/tdd/agents/extra.md"
  publish ./skills/engineering/tdd ./skills/aaa-valid
  local others hash_a hash_t
  others="$(snapshot "$REPO/skills/audit"; snapshot "$REPO/skills/shadcn")"

  sync_from_upstream
  assert_status 0
  assert_contains "$RUN_OUTPUT" "[removed] skills/ask-matt (no longer published upstream)"
  assert_not_contains "$RUN_OUTPUT" "[removed] skills/tdd"
  assert_contains "$RUN_OUTPUT" "Synced 2 Matt Pocock skills from an unknown commit (upstream calls it v9.9.9)."
  assert_eq "$(snapshot "$UPSTREAM/skills/engineering/tdd")" "$(snapshot "$REPO/skills/tdd")" "tdd"
  assert_eq "$(snapshot "$UPSTREAM/skills/aaa-valid")" "$(snapshot "$REPO/skills/aaa-valid")" "aaa-valid"
  [ ! -e "$REPO/skills/ask-matt" ] || fail "a skill dropped upstream is still there"
  assert_eq "$others" "$(snapshot "$REPO/skills/audit"; snapshot "$REPO/skills/shadcn")" "other skills"
  assert_eq "" "$(find "$REPO" -maxdepth 1 -name '.sync-*')" "leftover staging folder"

  hash_a="$(sha256sum "$UPSTREAM/skills/aaa-valid/SKILL.md" | cut -d ' ' -f 1)"
  hash_t="$(sha256sum "$UPSTREAM/skills/engineering/tdd/SKILL.md" | cut -d ' ' -f 1)"
  assert_eq '{
  "version": 1,
  "upstream": {
    "declaredVersion": "9.9.9",
    "commit": null,
    "committedAt": null
  },
  "skills": {
    "aaa-valid": {
      "source": "mattpocock/skills",
      "sourceType": "github",
      "skillPath": "skills/aaa-valid/SKILL.md",
      "computedHash": "'"$hash_a"'"
    },
    "tdd": {
      "source": "mattpocock/skills",
      "sourceType": "github",
      "skillPath": "skills/engineering/tdd/SKILL.md",
      "computedHash": "'"$hash_t"'"
    }
  }
}' "$(cat "$REPO/manifests/mattpocock-skills-lock.json")" "Manifest"

  assert_link "$HOME/.claude/skills/aaa-valid" "$REPO/skills/aaa-valid"
}

recorded_commit() { jq -r '.upstream | "\(.commit) \(.committedAt)"' "$REPO/manifests/mattpocock-skills-lock.json"; }

test_manifest_records_the_upstream_commit() {
  setup_sync
  publish ./skills/aaa-valid
  git init --quiet "$UPSTREAM"
  git -C "$UPSTREAM" add --all
  GIT_COMMITTER_DATE="2026-01-02T03:04:05+00:00" git -C "$UPSTREAM" commit --quiet --message first
  printf 'unrelated\n' > "$UPSTREAM/notes.md" # not something the sync copies
  local expected
  expected="$(git -C "$UPSTREAM" log -1 --format='%H %cI')"

  sync_from_upstream
  assert_status 0
  assert_eq "$expected" "$(recorded_commit)" "recorded commit"
  assert_contains "$RUN_OUTPUT" "from commit ${expected:0:12} (upstream calls it v9.9.9)"
  assert_not_contains "$RUN_OUTPUT" "[warning]"
}

test_no_commit_is_recorded_for_files_that_are_not_committed() {
  setup_sync
  publish ./skills/aaa-valid
  git init --quiet "$UPSTREAM"
  git -C "$UPSTREAM" add --all
  git -C "$UPSTREAM" commit --quiet --message first

  printf 'ignored.md\n' > "$UPSTREAM/.git/info/exclude"
  printf 'x\n' > "$UPSTREAM/skills/aaa-valid/ignored.md"
  sync_from_upstream
  assert_status 0
  assert_eq "null null" "$(recorded_commit)" "commit with an ignored extra file"
  assert_contains "$RUN_OUTPUT" "[warning]"

  rm "$UPSTREAM/skills/aaa-valid/ignored.md"
  printf 'edited\n' >> "$UPSTREAM/skills/aaa-valid/SKILL.md"
  sync_from_upstream
  assert_status 0
  assert_eq "null null" "$(recorded_commit)" "commit with a local edit"

  # A plain copy inside another project's repo must not get that repo's commit.
  mkdir "$SANDBOX/other"
  rm -rf "$UPSTREAM/.git"
  mv "$UPSTREAM" "$SANDBOX/other/upstream"
  git init --quiet "$SANDBOX/other"
  git -C "$SANDBOX/other" add --all
  git -C "$SANDBOX/other" commit --quiet --message other
  UPSTREAM="$SANDBOX/other/upstream"
  sync_from_upstream
  assert_status 0
  assert_eq "null null" "$(recorded_commit)" "commit of a plain copy"
}

test_skill_path_keeps_a_leading_dot() {
  setup_sync
  add_skill .hidden/dotted
  publish ./.hidden/dotted
  sync_from_upstream
  assert_status 0
  assert_contains "$(cat "$REPO/manifests/mattpocock-skills-lock.json")" '"skillPath": ".hidden/dotted/SKILL.md"'
}

test_name_clash_aborts() {
  setup_sync
  add_skill skills/audit  # Custom Skill
  add_skill skills/shadcn # Vendored Skill
  publish ./skills/aaa-valid ./skills/audit ./skills/shadcn
  assert_sync_aborts "audit: skills/audit already exists" "shadcn: skills/shadcn already exists"
}

test_missing_folder_aborts() {
  setup_sync
  publish ./skills/aaa-valid ./skills/tdd
  assert_sync_aborts "tdd: folder is missing"
}

test_missing_skill_md_aborts() {
  setup_sync
  mkdir "$UPSTREAM/skills/tdd"
  publish ./skills/aaa-valid ./skills/tdd
  assert_sync_aborts "tdd: SKILL.md is missing"
}

test_missing_frontmatter_aborts() {
  setup_sync
  add_skill skills/no-description
  sed -i '/^description:/d' "$UPSTREAM/skills/no-description/SKILL.md"
  add_skill skills/no-name
  sed -i 's/^name:.*/name:/' "$UPSTREAM/skills/no-name/SKILL.md"
  add_skill skills/empty-quotes
  sed -i "s/^name:.*/name: ''/; s/^description:.*/description: \"\" /" "$UPSTREAM/skills/empty-quotes/SKILL.md"
  publish ./skills/aaa-valid ./skills/no-description ./skills/no-name ./skills/empty-quotes
  assert_sync_aborts "no-description: SKILL.md has no 'description'" "no-name: SKILL.md has no 'name'" \
    "empty-quotes: SKILL.md has no 'name'" "empty-quotes: SKILL.md has no 'description'"
}

test_path_outside_checkout_aborts() {
  setup_sync
  add_skill ../elsewhere
  ln -s ../../elsewhere "$UPSTREAM/skills/linked"
  publish ./skills/aaa-valid ../elsewhere ./skills/linked
  assert_sync_aborts "'../elsewhere': path is outside" "'./skills/linked': path is outside"
}

test_symlink_out_of_the_skill_aborts() {
  setup_sync
  add_skill skills/tdd
  ln -s /etc/hostname "$UPSTREAM/skills/tdd/notes.md"
  publish ./skills/aaa-valid ./skills/tdd
  assert_sync_aborts "tdd: symlink notes.md"
}

test_duplicate_name_aborts() {
  setup_sync
  add_skill skills/engineering/tdd
  add_skill skills/productivity/tdd
  publish ./skills/aaa-valid ./skills/engineering/tdd ./skills/productivity/tdd
  assert_sync_aborts "tdd: published more than once"
}

test_unsafe_name_aborts() {
  setup_sync
  add_skill "skills/-rf x"
  publish ./skills/aaa-valid "./skills/-rf x"
  assert_sync_aborts "-rf x: unsafe skill name"
}

test_unsafe_name_in_the_old_manifest_aborts() {
  setup_sync
  publish ./skills/aaa-valid
  mkdir "$HOME/precious"
  printf 'mine\n' > "$HOME/precious/file"
  local manifest="$REPO/manifests/mattpocock-skills-lock.json" name
  for name in ../../../precious "$HOME/precious" .. . '' ../README.md; do
    jq -n --arg name "$name" '{version: 1, skills: {tdd: {}, ($name): {}}}' > "$manifest"
    assert_sync_aborts "lists an unsafe skill name: '$name'"
    assert_eq "mine" "$(cat "$HOME/precious/file")" "a file outside the repo"
  done
  printf '{"skills": ["tdd"]}' > "$manifest"
  assert_sync_aborts "is not a JSON object"
}

test_empty_or_malformed_list_aborts() {
  setup_sync
  publish ./skills/aaa-valid
  local json
  for json in '{"skills": []}' '{}' '{"skills": "x"}' '{"skills": ["./skills/aaa-valid", 1]}' '[]' 'not json'; do
    printf '%s\n' "$json" > "$UPSTREAM/.claude-plugin/plugin.json"
    assert_sync_aborts "plugin.json"
  done
}

# Runs the sync with extra code right after a given rename or replace. Python loads
# sitecustomize.py from PYTHONPATH before the sync's own code.
sync_with_code_after_rename() { # sync_with_code_after_rename <end of target path> <python statement>
  mkdir -p "$SANDBOX/py"
  cat > "$SANDBOX/py/sitecustomize.py" << PY
import os, signal

real_replace = os.replace

def replace(src, dst):
    real_replace(src, dst)
    if str(dst).endswith("$1"):
        $2

os.rename = os.replace = replace
PY
  PYTHONPATH="$SANDBOX/py" sync_from_upstream
}

test_failure_during_the_swap_is_rolled_back() {
  setup_sync
  publish ./skills/aaa-valid
  local before
  before="$(snapshot "$REPO")"
  sync_with_code_after_rename skills/aaa-valid 'raise OSError("disk trouble")'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "nothing was changed"
  assert_contains "$RUN_OUTPUT" "disk trouble"
  assert_not_contains "$RUN_OUTPUT" "Traceback"
  assert_eq "$before" "$(snapshot "$REPO")" "repo before and after"
}

test_failure_to_write_the_manifest_is_rolled_back() {
  setup_sync
  publish ./skills/aaa-valid
  local before
  before="$(snapshot "$REPO")"
  # The last skill to move takes the staged Manifest away with it.
  sync_with_code_after_rename old/writing-for-agents 'os.remove(f"{dst.parent.parent}/new-lock.json")'
  assert_status 1
  assert_contains "$RUN_OUTPUT" "nothing was changed"
  assert_contains "$RUN_OUTPUT" "new-lock.json"
  assert_eq "$before" "$(snapshot "$REPO")" "repo before and after"
}

test_signal_during_the_swap_is_rolled_back() {
  setup_sync
  publish ./skills/aaa-valid
  local before signal target
  before="$(snapshot "$REPO")"
  for signal in SIGTERM SIGHUP SIGINT; do
    for target in old/ask-matt skills/aaa-valid old/writing-for-agents; do
      sync_with_code_after_rename "$target" "os.kill(os.getpid(), signal.$signal)"
      assert_status 1
      assert_contains "$RUN_OUTPUT" "Sync interrupted, nothing was changed."
      assert_eq "$before" "$(snapshot "$REPO")" "repo before and after $signal at $target"
    done
  done

  sync_from_upstream
  assert_status 0
}

test_signal_at_the_manifest_step_lets_the_sync_finish() {
  local signal
  for signal in SIGTERM SIGHUP SIGINT; do
    REPO="$HOME/$signal"
    setup_sync
    publish ./skills/aaa-valid
    sync_with_code_after_rename manifests/mattpocock-skills-lock.json "os.kill(os.getpid(), signal.$signal)"
    assert_status 0
    assert_contains "$RUN_OUTPUT" "Synced 1 Matt Pocock skills"
    [ -f "$REPO/skills/aaa-valid/SKILL.md" ] || fail "the skill was not synced"
    [ ! -e "$REPO/skills/ask-matt" ] || fail "a skill dropped upstream is still there"
    assert_contains "$(cat "$REPO/manifests/mattpocock-skills-lock.json")" "skills/aaa-valid/SKILL.md"
    assert_eq "" "$(find "$REPO" -maxdepth 1 -name '.sync-*')" "leftover staging folder"
  done
}

test_leftover_staging_folder_is_ignored_by_git() {
  setup_sync
  publish ./skills/aaa-valid
  sync_with_code_after_rename skills/aaa-valid "os.kill(os.getpid(), signal.SIGKILL)"
  [ -n "$(find "$REPO" -maxdepth 1 -name '.sync-staging-*')" ] || fail "expected a leftover staging folder"
  assert_not_contains "$(git -C "$REPO" status --porcelain)" ".sync-staging-"
}

test_linked_worktree_syncs_without_installing() {
  REPO="$HOME/my projects/agent-home"
  setup_sync
  publish ./skills/aaa-valid
  git -C "$REPO" worktree add --quiet -b sync "$SANDBOX/wt"
  REPO="$SANDBOX/wt"
  sync_from_upstream
  assert_status 0
  [ -f "$REPO/skills/aaa-valid/SKILL.md" ] || fail "the skill was not synced"
  assert_contains "$RUN_OUTPUT" "run: $HOME/my\\ projects/agent-home/scripts/install.sh"
  assert_eq "" "$(ls -A "$HOME/.claude" "$HOME/.agents" "$HOME/.gemini" 2>/dev/null || true)" "installed files"
}
