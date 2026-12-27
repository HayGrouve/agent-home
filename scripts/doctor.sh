#!/usr/bin/env bash
# Verifies that agent-home symlinks, skills, hooks, and configs are healthy.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ERRORS=0

pass() { printf '  [PASS] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1"; ERRORS=$((ERRORS + 1)); }

check_link() {
  local expected_src="$1"
  local dst="$2"
  if [ ! -L "$dst" ]; then
    fail "$dst is not a symlink (run ./scripts/install.sh)"
    return
  fi
  local actual
  actual="$(readlink "$dst")"
  if [ "$actual" != "$expected_src" ]; then
    fail "$dst points to '$actual', expected '$expected_src'"
    return
  fi
  if [ ! -e "$dst" ]; then
    fail "$dst is a broken symlink"
    return
  fi
  pass "$dst -> $expected_src"
}

echo "Checking agent-home health ($REPO_DIR)..."
echo ""
echo "==> Core symlinks"
check_link "$REPO_DIR/rules/global.md"             "$HOME/.claude/CLAUDE.md"
check_link "$REPO_DIR/config/claude/settings.json" "$HOME/.claude/settings.json"
check_link "$REPO_DIR/hooks/typecheck.sh"          "$HOME/.claude/hooks/typecheck.sh"
check_link "$REPO_DIR/docs/agents"                 "$HOME/.claude/docs/agents"
check_link "$REPO_DIR/rules/global.md"             "$HOME/.gemini/config/GEMINI.md"
check_link "$REPO_DIR/skills"                      "$HOME/.gemini/config/skills"

if [ -d "$HOME/.t3/userdata/providers/antigravity" ]; then
  for t3_cfg in "$HOME/.t3/userdata/providers/antigravity"/*/config; do
    [ -d "$t3_cfg" ] || continue
    check_link "$HOME/.gemini/config/GEMINI.md" "$t3_cfg/GEMINI.md"
    check_link "$HOME/.gemini/config/skills"    "$t3_cfg/skills"
  done
fi

echo ""
echo "==> Skills integrity"
SKILL_COUNT=0
for skill_dir in "$REPO_DIR/skills"/*; do
  [ -d "$skill_dir" ] || continue
  skill_name="$(basename "$skill_dir")"
  SKILL_COUNT=$((SKILL_COUNT + 1))

  if [ ! -f "$skill_dir/SKILL.md" ]; then
    fail "skills/$skill_name is missing SKILL.md"
  fi
  if [ ! -L "$HOME/.claude/skills/$skill_name" ] || [ "$(readlink "$HOME/.claude/skills/$skill_name")" != "$skill_dir" ]; then
    # shellcheck disable=SC2088 # the tilde is only shown to the user
    fail "~/.claude/skills/$skill_name is not linked to $skill_dir"
  fi
  if [ ! -L "$HOME/.agents/skills/$skill_name" ] || [ "$(readlink "$HOME/.agents/skills/$skill_name")" != "$skill_dir" ]; then
    # shellcheck disable=SC2088 # the tilde is only shown to the user
    fail "~/.agents/skills/$skill_name is not linked to $skill_dir"
  fi
done
pass "Checked $SKILL_COUNT shared skills across Claude Code, Antigravity, and ~/.agents"

echo ""
echo "==> Executables & JSON syntax"
if [ -x "$REPO_DIR/hooks/typecheck.sh" ]; then
  pass "hooks/typecheck.sh is executable"
else
  fail "hooks/typecheck.sh is not executable"
fi

if command -v jq >/dev/null 2>&1; then
  if jq empty "$REPO_DIR/config/claude/settings.json" >/dev/null 2>&1; then
    pass "config/claude/settings.json is valid JSON"
  else
    fail "config/claude/settings.json has invalid JSON"
  fi
fi

echo ""
if [ "$ERRORS" -eq 0 ]; then
  echo "All checks passed."
  exit 0
else
  echo "Found $ERRORS issue(s)."
  exit 1
fi
