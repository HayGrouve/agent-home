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
  assert_contains "$RUN_OUTPUT" "Synced 2 Matt Pocock skills (v9.9.9)."
  assert_eq "$(snapshot "$UPSTREAM/skills/engineering/tdd")" "$(snapshot "$REPO/skills/tdd")" "tdd"
  assert_eq "$(snapshot "$UPSTREAM/skills/aaa-valid")" "$(snapshot "$REPO/skills/aaa-valid")" "aaa-valid"
  [ ! -e "$REPO/skills/ask-matt" ] || fail "a skill dropped upstream is still there"
  assert_eq "$others" "$(snapshot "$REPO/skills/audit"; snapshot "$REPO/skills/shadcn")" "other skills"
  assert_eq "" "$(find "$REPO" -maxdepth 1 -name '.sync-*')" "leftover staging folder"

  hash_a="$(sha256sum "$UPSTREAM/skills/aaa-valid/SKILL.md" | cut -d ' ' -f 1)"
  hash_t="$(sha256sum "$UPSTREAM/skills/engineering/tdd/SKILL.md" | cut -d ' ' -f 1)"
  assert_eq '{
  "version": 1,
  "skills": {
    "aaa-valid": {
      "source": "mattpocock/skills",
      "sourceType": "github",
      "version": "9.9.9",
      "skillPath": "skills/aaa-valid/SKILL.md",
      "computedHash": "'"$hash_a"'"
    },
    "tdd": {
      "source": "mattpocock/skills",
      "sourceType": "github",
      "version": "9.9.9",
      "skillPath": "skills/engineering/tdd/SKILL.md",
      "computedHash": "'"$hash_t"'"
    }
  }
}' "$(cat "$REPO/manifests/mattpocock-skills-lock.json")" "Manifest"

  assert_link "$HOME/.claude/skills/aaa-valid" "$REPO/skills/aaa-valid"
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
  publish ./skills/aaa-valid ./skills/no-description ./skills/no-name
  assert_sync_aborts "no-description: SKILL.md has no 'description'" "no-name: SKILL.md has no 'name'"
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

test_empty_or_malformed_list_aborts() {
  setup_sync
  publish ./skills/aaa-valid
  local json
  for json in '{"skills": []}' '{}' '{"skills": "x"}' '{"skills": ["./skills/aaa-valid", 1]}' '[]' 'not json'; do
    printf '%s\n' "$json" > "$UPSTREAM/.claude-plugin/plugin.json"
    assert_sync_aborts "plugin.json"
  done
}

# Python runs sitecustomize.py from PYTHONPATH first, so the last rename can be made to fail.
test_failure_during_the_swap_is_rolled_back() {
  setup_sync
  publish ./skills/aaa-valid
  mkdir "$SANDBOX/py"
  cat > "$SANDBOX/py/sitecustomize.py" << 'PY'
import sys

def fail_to_write_manifest(event, args):
    if event == "os.rename" and str(args[1]).endswith("-lock.json"):
        raise OSError("disk trouble")

sys.addaudithook(fail_to_write_manifest)
PY
  local before
  before="$(snapshot "$REPO")"
  PYTHONPATH="$SANDBOX/py" sync_from_upstream
  assert_status 1
  assert_contains "$RUN_OUTPUT" "disk trouble"
  assert_eq "$before" "$(snapshot "$REPO")" "repo before and after"
}

test_linked_worktree_syncs_without_installing() {
  setup_sync
  publish ./skills/aaa-valid
  local main="$REPO"
  git -C "$main" worktree add --quiet -b sync "$SANDBOX/wt"
  REPO="$SANDBOX/wt"
  sync_from_upstream
  assert_status 0
  [ -f "$REPO/skills/aaa-valid/SKILL.md" ] || fail "the skill was not synced"
  assert_contains "$RUN_OUTPUT" "$main/scripts/install.sh"
  assert_eq "" "$(ls -A "$HOME/.claude" "$HOME/.agents" "$HOME/.gemini" 2>/dev/null || true)" "installed files"
}
