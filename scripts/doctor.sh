#!/usr/bin/env bash
# Verifies that agent-home symlinks, skills, hooks, and configs are healthy.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ERRORS=0
WARNINGS=0

pass() { printf '  [PASS] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1"; ERRORS=$((ERRORS + 1)); }
warn() { printf '  [WARN] %s\n' "$1"; WARNINGS=$((WARNINGS + 1)); }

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

# Sets MISSING_KEYS to the required frontmatter keys that have no value in a
# SKILL.md. Reads only as much YAML as that needs: top-level keys whose value is
# on the same line, on indented lines below, or in a block scalar (>- or |).
find_missing_keys() {
  local key_re='^(name|description):([[:space:]]+(.*))?$'
  local indented_re='^[[:space:]]+(.*)$'
  local block_re='^[|>][-+0-9]*([[:space:]]+#.*)?$'
  local empty_re="^(\"[[:space:]]*\"|'[[:space:]]*'|~|null)?([[:space:]]*#.*)?\$"
  local line value key="" in_block="" closed="" has_name="" has_description=""

  {
    IFS= read -r line || true
    if [[ "$line" =~ ^---[[:space:]]*$ ]]; then
      while IFS= read -r line || [ -n "$line" ]; do
        line="${line%"${line##*[![:space:]]}"}" # trailing whitespace, CR included
        [ -n "$line" ] || continue
        if [ "$line" = "---" ]; then
          closed=1
          break
        elif [[ "$line" =~ $key_re ]]; then
          key="${BASH_REMATCH[1]}"
          value="${BASH_REMATCH[3]:-}"
          in_block=""
          if [[ "$value" =~ $block_re ]]; then
            in_block=1
            continue
          fi
        elif [ -n "$key" ] && [[ "$line" =~ $indented_re ]]; then
          value="${BASH_REMATCH[1]}"
        else
          key=""
          continue
        fi
        if [ -n "$in_block" ] || ! [[ "$value" =~ $empty_re ]]; then
          printf -v "has_$key" 1
        fi
      done
    fi
  } < "$1" || true # an unreadable file has no keys

  MISSING_KEYS=""
  [ -n "$closed" ] && [ -n "$has_name" ] || MISSING_KEYS="name"
  [ -n "$closed" ] && [ -n "$has_description" ] || MISSING_KEYS="${MISSING_KEYS:+$MISSING_KEYS and }description"
}

# Reports links that point at a skill this repo no longer has. install.sh prunes
# exactly these.
check_stale_skill_links() {
  local item target
  for item in "$1"/*; do
    [ -L "$item" ] && [ ! -e "$item" ] || continue
    target="$(readlink "$item")"
    if [[ "$target" == "$REPO_DIR/skills/"* ]]; then
      fail "$item points to '$target', which no longer exists (run ./scripts/install.sh to remove the link)"
    fi
  done
}

# Checks that a Manifest parses and that each entry has a folder in skills/. For
# Synced Skills it also compares SKILL.md, the only file the Manifest hashes.
check_manifest() { # check_manifest <file> <Synced|Vendored>
  local file="$1"
  local kind="$2"
  local errors_before="$ERRORS"
  local entries name hash actual="" count=0
  local skill_files=()

  # -s also catches an empty file, which jq otherwise accepts.
  if ! entries="$(jq -rs 'if length == 1 then .[0].skills | to_entries[] | [.key, .value.computedHash // ""] | @tsv
      else error("expected one JSON document") end' "$REPO_DIR/$file" 2>/dev/null)"; then
    fail "$file is missing, has invalid JSON, or has no \"skills\" object (fix it or restore it with git)"
    return
  fi

  while IFS=$'\t' read -r name hash; do
    [ -n "$name" ] || continue
    count=$((count + 1))
    if [ ! -d "$REPO_DIR/skills/$name" ]; then
      if [ "$kind" = Synced ]; then
        fail "skills/$name is listed in $file but does not exist (restore it with git, or run ./scripts/sync-mattpocock.sh)"
      else
        fail "skills/$name is listed in $file but does not exist (restore it with git, or remove the entry)"
      fi
    elif [ -f "$REPO_DIR/skills/$name/SKILL.md" ]; then
      skill_files+=("$name/SKILL.md")
    fi
  done <<< "$entries"

  if [ "$kind" = Vendored ]; then
    [ "$ERRORS" -gt "$errors_before" ] || pass "$file: $count Vendored Skills present (contents not compared)"
    return
  fi

  if [ "${#skill_files[@]}" -gt 0 ]; then
    actual="$(cd "$REPO_DIR/skills" && sha256sum -- "${skill_files[@]}")" || true
  fi
  while IFS=$'\t' read -r name hash; do
    [ -f "$REPO_DIR/skills/$name/SKILL.md" ] || continue
    if [[ $'\n'"$actual"$'\n' != *$'\n'"$hash  $name/SKILL.md"$'\n'* ]]; then
      fail "skills/$name/SKILL.md differs from its hash in $file (undo the edit with git, or run ./scripts/sync-mattpocock.sh to replace the skill)"
    fi
  done <<< "$entries"
  [ "$ERRORS" -gt "$errors_before" ] || pass "$file: $count Synced Skills present, each SKILL.md matches its hash (other files have no hash)"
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
ERRORS_BEFORE_SKILLS="$ERRORS"
for skill_dir in "$REPO_DIR/skills"/*; do
  [ -d "$skill_dir" ] || continue
  skill_name="${skill_dir##*/}"
  SKILL_COUNT=$((SKILL_COUNT + 1))

  if [ ! -f "$skill_dir/SKILL.md" ]; then
    fail "skills/$skill_name is missing SKILL.md"
  else
    find_missing_keys "$skill_dir/SKILL.md"
    if [ -n "$MISSING_KEYS" ]; then
      fail "skills/$skill_name/SKILL.md has no $MISSING_KEYS in its frontmatter (set it between the two --- lines at the top)"
    fi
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
check_stale_skill_links "$HOME/.claude/skills"
check_stale_skill_links "$HOME/.agents/skills"
if command -v jq >/dev/null 2>&1; then
  check_manifest manifests/mattpocock-skills-lock.json Synced
  check_manifest manifests/agents-skill-lock.json Vendored
else
  warn "jq not found: skipped Manifest JSON syntax, Manifest entries without a folder, and Synced Skill hashes (install jq to check them)"
fi
if [ "$ERRORS" -eq "$ERRORS_BEFORE_SKILLS" ]; then
  pass "Checked $SKILL_COUNT shared skills across Claude Code, Antigravity, and ~/.agents"
fi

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
else
  warn "jq not found: skipped the JSON syntax of config/claude/settings.json (install jq to check it)"
fi

echo ""
if [ "$ERRORS" -eq 0 ] && [ "$WARNINGS" -gt 0 ]; then
  echo "All checks passed. Some were skipped, see [WARN] above."
  exit 0
elif [ "$ERRORS" -eq 0 ]; then
  echo "All checks passed."
  exit 0
else
  echo "Found $ERRORS issue(s)."
  exit 1
fi
