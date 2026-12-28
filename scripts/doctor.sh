#!/usr/bin/env bash
# Verifies that agent-home symlinks, skills, hooks, and configs are healthy.
# In a linked Worktree it checks the files only, as install.sh does not link to it.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ERRORS=0
WARNINGS=0

pass() { printf '  [PASS] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1"; ERRORS=$((ERRORS + 1)); }
warn() { printf '  [WARN] %s\n' "$1"; WARNINGS=$((WARNINGS + 1)); }

# The links lead to the main checkout, so in a linked Worktree they say nothing
# about the files here.
in_linked_worktree() {
  [ -f "$REPO_DIR/.git" ] || return 1
  local dirs
  dirs="$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR \
    git -C "$REPO_DIR" rev-parse --path-format=absolute --git-dir --git-common-dir 2>/dev/null)" || return 1
  [ "${dirs%%$'\n'*}" != "${dirs##*$'\n'}" ]
}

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
# SKILL.md. This is not a YAML parser: it knows unquoted top-level keys with a
# value on the same line, on indented lines below, or in a block scalar (>- or |).
# Other forms count as missing, and other YAML errors go unnoticed.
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

# Reports links into this repo's skills/ whose skill is gone. install.sh prunes
# exactly these.
check_stale_skill_links() {
  local item target
  for item in "$1"/*; do
    if [ ! -L "$item" ] || [ -e "$item" ]; then continue; fi
    target="$(readlink "$item")"
    if [[ "$target" == "$REPO_DIR/skills/"* ]]; then
      fail "$item points to '$target', which does not exist (if the skill should exist, restore it first: git checkout HEAD -- skills/${target##*/}; then run ./scripts/install.sh, which removes links to missing skills)"
    fi
  done
}

# Checks that a Manifest parses and that every skill it lists has a SKILL.md. For
# Synced Skills, SKILL.md must also match its hash, the only one the Manifest has.
check_manifest() { # check_manifest <file> <Synced|Vendored> <note for the PASS line>
  local file="$1" kind="$2" note="$3"
  local errors_before="$ERRORS" count=0
  local entries hash name advice

  # -s also catches an empty file, which jq otherwise accepts.
  if ! entries="$(jq -rs --arg kind "$kind" '
      if length == 1 and (.[0].skills | type == "object" and ($kind == "Vendored" or length > 0))
      then .[0].skills | to_entries[] | "\(.value.computedHash) \(.key)"
        | if test("^\\S+ \\S") then . else error("empty name or hash") end
      else error("no skills") end' "$REPO_DIR/$file" 2>/dev/null)"; then
    fail "$file is missing, has invalid JSON, lists no skills, or has an empty skill name or hash (fix it or restore it with git)"
    return
  fi

  while read -r hash name; do
    [ -n "$hash" ] || continue # no entries
    count=$((count + 1))
    if [ ! -d "$REPO_DIR/skills/$name" ]; then
      advice="restore it: git checkout HEAD -- skills/$name; then run ./scripts/install.sh"
      [ "$kind" = Synced ] || advice="$advice; or remove its entry if you retired it on purpose"
      fail "skills/$name is listed in $file but does not exist ($advice)"
    elif [ ! -f "$REPO_DIR/skills/$name/SKILL.md" ]; then
      fail "skills/$name/SKILL.md is listed in $file but does not exist (restore it: git checkout HEAD -- skills/$name/SKILL.md)"
    elif [ "$kind" = Synced ] && ! sha256sum --check --status <<< "$hash  $REPO_DIR/skills/$name/SKILL.md"; then
      fail "skills/$name/SKILL.md differs from its hash in $file (discard uncommitted edits to this file: git checkout HEAD -- skills/$name/SKILL.md; or run ./scripts/sync-mattpocock.sh, which updates every Synced Skill to the latest upstream)"
    fi
  done <<< "$entries"
  [ "$ERRORS" -gt "$errors_before" ] || pass "$file: $count $kind Skills present, $note"
}

echo "Checking agent-home health ($REPO_DIR)..."
echo ""
echo "==> Core symlinks"
CHECK_LINKS=true
if in_linked_worktree; then
  CHECK_LINKS=false
  warn "this is a linked Worktree: skipped every link (after merging, run doctor.sh in the main checkout)"
else
  check_link "$REPO_DIR/rules/global.md"             "$HOME/.claude/CLAUDE.md"
  check_link "$REPO_DIR/config/claude/settings.json" "$HOME/.claude/settings.json"
  check_link "$REPO_DIR/hooks/typecheck.sh"          "$HOME/.claude/hooks/typecheck.sh"
  check_link "$REPO_DIR/docs/agents"                 "$HOME/.claude/docs/agents"
  check_link "$REPO_DIR/rules/global.md"             "$HOME/.gemini/config/GEMINI.md"
  check_link "$REPO_DIR/skills"                      "$HOME/.gemini/config/skills"

  if [ -d "$HOME/.t3/userdata/providers/antigravity" ]; then
    for t3_cfg in "$HOME/.t3/userdata/providers/antigravity"/*/config; do
      [ -d "$t3_cfg" ] || continue
      [ ! "$t3_cfg" -ef "$HOME/.gemini/config" ] || continue
      check_link "$HOME/.gemini/config/GEMINI.md" "$t3_cfg/GEMINI.md"
      check_link "$HOME/.gemini/config/skills"    "$t3_cfg/skills"
    done
  fi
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
  [ "$CHECK_LINKS" = true ] || continue
  if [ ! -L "$HOME/.claude/skills/$skill_name" ] || [ "$(readlink "$HOME/.claude/skills/$skill_name")" != "$skill_dir" ]; then
    # shellcheck disable=SC2088 # the tilde is only shown to the user
    fail "~/.claude/skills/$skill_name is not linked to $skill_dir (run ./scripts/install.sh)"
  fi
  if [ ! -L "$HOME/.agents/skills/$skill_name" ] || [ "$(readlink "$HOME/.agents/skills/$skill_name")" != "$skill_dir" ]; then
    # shellcheck disable=SC2088 # the tilde is only shown to the user
    fail "~/.agents/skills/$skill_name is not linked to $skill_dir (run ./scripts/install.sh)"
  fi
done
if [ "$CHECK_LINKS" = true ]; then
  check_stale_skill_links "$HOME/.claude/skills"
  check_stale_skill_links "$HOME/.agents/skills"
fi
if command -v jq >/dev/null 2>&1; then
  check_manifest manifests/mattpocock-skills-lock.json Synced "each SKILL.md matches its hash (other files have no hash)"
  check_manifest manifests/agents-skill-lock.json Vendored "contents not compared"
else
  warn "jq not found: skipped Manifest JSON syntax, Manifest entries without a SKILL.md, and Synced Skill hashes (install jq to check them)"
fi
if [ "$ERRORS" -eq "$ERRORS_BEFORE_SKILLS" ]; then
  if [ "$CHECK_LINKS" = true ]; then
    pass "Checked $SKILL_COUNT shared skills across Claude Code, Antigravity, and ~/.agents"
  else
    pass "Checked $SKILL_COUNT shared skills, without their links"
  fi
fi

echo ""
echo "==> Executables & JSON syntax"
if [ -x "$REPO_DIR/hooks/typecheck.sh" ]; then
  pass "hooks/typecheck.sh is executable"
else
  fail "hooks/typecheck.sh is not executable"
fi

if command -v jq >/dev/null 2>&1; then
  # -s also catches an empty file, which jq otherwise accepts.
  if jq -es 'length == 1 and (.[0] | type == "object" and length > 0)' "$REPO_DIR/config/claude/settings.json" >/dev/null 2>&1; then
    pass "config/claude/settings.json is valid JSON"
  else
    fail "config/claude/settings.json is empty, has invalid JSON, or is not a JSON object with settings (fix it or restore it with git)"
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
