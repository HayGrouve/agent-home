#!/usr/bin/env bash
# Tests for who may start a Skill: Claude, or only the user.

SETTINGS="$SOURCE_DIR/config/claude/settings.json"

# True if Claude may call the Skill, by its frontmatter and by skillOverrides.
claude_may_call() { # claude_may_call <skill>
  local override
  override="$(jq -r --arg name "$1" '.skillOverrides[$name] // "on"' "$SETTINGS")"
  [[ "$override" == on || "$override" == name-only ]] || return 1
  ! sed '1d; /^---$/q' "$SOURCE_DIR/skills/$1/SKILL.md" | grep -q '^disable-model-invocation: true$'
}

test_skills_that_other_skills_call_are_open_to_claude() {
  local called name
  called="$(grep -rhoE 'Skill tool with ["`][a-z-]+' "$SOURCE_DIR/skills" --include=SKILL.md | sed 's/.*["`]//' | sort -u)"
  assert_contains "$called" "code-review"
  for name in $called; do
    claude_may_call "$name" || fail "a Skill tells Claude to call $name, but Claude may not"
  done
}

test_unslop_is_manual_only() {
  ! claude_may_call unslop || fail "Claude may start unslop, which downloads and runs unpinned code"
}
