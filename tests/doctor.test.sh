#!/usr/bin/env bash
# Tests for scripts/doctor.sh.

SYNCED_MANIFEST=manifests/mattpocock-skills-lock.json
VENDORED_MANIFEST=manifests/agents-skill-lock.json

# Installs a copy of the repo into the test's HOME, so doctor starts out healthy.
install_repo() {
  copy_repo
  run "$REPO/scripts/install.sh"
  assert_status 0
}

# Runs doctor and expects exactly one failure, containing every given text.
assert_one_failure() {
  run "$REPO/scripts/doctor.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "Found 1 issue(s)."
  local failure text
  failure="$(grep -F '[FAIL]' <<< "$RUN_OUTPUT")"
  for text in "$@"; do
    assert_contains "$failure" "$text"
  done
}

test_healthy_install_passes_and_changes_nothing() {
  REPO="$HOME/my projects/agent home"
  install_repo
  local before
  before="$(snapshot "$HOME")"

  run "$REPO/scripts/doctor.sh"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "[PASS] Checked "
  assert_contains "$RUN_OUTPUT" "All checks passed."
  assert_not_contains "$RUN_OUTPUT" "[FAIL]"
  assert_not_contains "$RUN_OUTPUT" "[WARN]"
  assert_eq "$before" "$(snapshot "$HOME")" "HOME before and after"
}

test_healthy_install_takes_under_a_second() {
  install_repo
  local start elapsed fastest=999999999
  for _ in 1 2 3; do # the fastest of three, so a busy machine does not fail this
    start="${EPOCHREALTIME/[^0-9]/}"
    run "$REPO/scripts/doctor.sh"
    elapsed=$((${EPOCHREALTIME/[^0-9]/} - start))
    assert_status 0
    [ "$elapsed" -ge "$fastest" ] || fastest="$elapsed"
  done
  [ "$fastest" -lt 1000000 ] || fail "doctor took $fastest microseconds"
}

test_missing_frontmatter_fails() {
  install_repo
  local content
  local no_name=(
    $'---\ndescription: text\n---\n'
    $'---\nname:\ndescription: text\n---\n'
    $'---\nname: ""\ndescription: text\n---\n'
    $'---\nmetadata:\n  name: nested\ndescription: text\n---\n'
  )
  local no_description=(
    $'---\nname: audit\n---\ndescription: in the body\n'
    $'---\nname: audit\ndescription: # comment\nlicense: MIT\n---\n'
    $'---\nname: audit\ndescription: >-\nlicense: MIT\n---\n'
    $'---\nname: audit\ndescription:\n\nmetadata:\n  author: me\n---\n'
  )
  local neither=(
    ''
    $'# Audit\n'
    $'---\nname: audit\ndescription: never closed\n'
  )

  for content in "${no_name[@]}"; do
    printf '%s' "$content" > "$REPO/skills/audit/SKILL.md"
    assert_one_failure "skills/audit/SKILL.md has no name in its frontmatter"
  done
  for content in "${no_description[@]}"; do
    printf '%s' "$content" > "$REPO/skills/audit/SKILL.md"
    assert_one_failure "skills/audit/SKILL.md has no description in its frontmatter"
  done
  for content in "${neither[@]}"; do
    printf '%s' "$content" > "$REPO/skills/audit/SKILL.md"
    assert_one_failure "skills/audit/SKILL.md has no name and description in its frontmatter"
  done
}

test_valid_frontmatter_styles_pass() {
  install_repo
  local content
  for content in \
    $'---\nname: audit\ndescription: >-\n  Folded text.\n---\n' \
    $'---\nname: audit\ndescription: |\n\n  # Literal text.\n---\n' \
    $'---\nname: audit\ndescription:\n  On the next line.\nlicense: MIT\n---\n' \
    $'---\ndescription: "Quoted: text"\nname: \'audit\'\n---' \
    $'---\r\nname: audit\r\ndescription: Windows line ends\r\n---\r\n'; do
    printf '%s' "$content" > "$REPO/skills/audit/SKILL.md"
    run "$REPO/scripts/doctor.sh"
    assert_status 0
  done
}

test_invalid_manifest_json_fails() {
  install_repo
  local manifest
  for manifest in "$SYNCED_MANIFEST" "$VENDORED_MANIFEST"; do
    printf '{ "skills": {' > "$REPO/$manifest"
    assert_one_failure "$manifest" "invalid JSON" "restore it with git"
    : > "$REPO/$manifest"
    assert_one_failure "$manifest" "invalid JSON"
    git -C "$REPO" checkout --quiet -- "$manifest"
  done
}

test_edited_synced_skill_fails() {
  install_repo
  printf '\nA local edit.\n' >> "$REPO/skills/tdd/SKILL.md"
  assert_one_failure "skills/tdd/SKILL.md differs from its hash" "./scripts/sync-mattpocock.sh"
}

test_edited_vendored_skill_passes() {
  install_repo
  printf '\nA deliberate local edit.\n' >> "$REPO/skills/shadcn/SKILL.md"
  run "$REPO/scripts/doctor.sh"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "contents not compared"
}

test_manifest_entry_without_folder_fails() {
  install_repo
  local name
  for name in tdd shadcn; do # one Synced, one Vendored
    rm -r "$REPO/skills/$name" "$HOME/.claude/skills/$name" "$HOME/.agents/skills/$name"
  done
  run "$REPO/scripts/doctor.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" "[FAIL] skills/tdd is listed in $SYNCED_MANIFEST but does not exist"
  assert_contains "$RUN_OUTPUT" "[FAIL] skills/shadcn is listed in $VENDORED_MANIFEST but does not exist"
  assert_contains "$RUN_OUTPUT" "Found 2 issue(s)."
}

test_dangling_link_into_repo_fails_until_install() {
  install_repo
  local dir
  for dir in "$HOME/.claude/skills" "$HOME/.agents/skills"; do
    ln -s "$REPO/skills/retired" "$dir/retired"
    ln -s "$HOME/elsewhere/gone" "$dir/not-ours"
    assert_one_failure "$dir/retired points to" "run ./scripts/install.sh"
    run "$REPO/scripts/install.sh"
    assert_status 0
    run "$REPO/scripts/doctor.sh"
    assert_status 0
  done
}

test_summary_passes_only_when_every_skill_does() {
  install_repo
  rm "$HOME/.claude/skills/audit"
  run "$REPO/scripts/doctor.sh"
  assert_status 1
  assert_contains "$RUN_OUTPUT" ".claude/skills/audit is not linked"
  assert_not_contains "$RUN_OUTPUT" "[PASS] Checked "
}

test_missing_jq_warns_without_failing() {
  install_repo
  local tool
  mkdir "$TMPDIR/bin"
  for tool in bash dirname readlink sha256sum; do
    ln -s "$(command -v "$tool")" "$TMPDIR/bin/$tool"
  done
  run env PATH="$TMPDIR/bin" "$REPO/scripts/doctor.sh"
  assert_status 0
  assert_contains "$RUN_OUTPUT" "[WARN] jq not found: skipped Manifest JSON syntax, Manifest entries without a folder, and Synced Skill hashes"
  assert_contains "$RUN_OUTPUT" "[WARN] jq not found: skipped the JSON syntax of config/claude/settings.json"
  assert_contains "$RUN_OUTPUT" "Some were skipped"
}
