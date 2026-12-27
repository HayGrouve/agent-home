#!/usr/bin/env bash
# Idempotent bootstrap script for agent-home.
# Links global rules, skills, hooks, docs, and portable settings into
# Claude Code (~/.claude), Antigravity (~/.gemini/config), and ~/.agents.
# Existing real files/directories at target paths are backed up (*.bak-<timestamp>).

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="$HOME/.agent-home-backups/$TIMESTAMP"
BACKUPS=0

log_ok()   { printf '  [ok]     %s\n' "$1"; }
log_link() { printf '  [linked] %s -> %s\n' "$1" "$2"; }
log_bak()  { printf '  [backup] %s -> %s\n' "$1" "$2"; }

link_item() {
  local src="$1"
  local dst="$2"

  mkdir -p "$(dirname "$dst")"

  if [ -L "$dst" ]; then
    local current
    current="$(readlink "$dst")"
    if [ "$current" = "$src" ]; then
      log_ok "$dst"
      return 0
    fi
    rm "$dst"
  elif [ -e "$dst" ]; then
    local rel="${dst#"$HOME/"}"
    local bak="$BACKUP_ROOT/$rel"
    mkdir -p "$(dirname "$bak")"
    mv "$dst" "$bak"
    log_bak "$dst" "$bak"
    BACKUPS=$((BACKUPS + 1))
  fi

  ln -s "$src" "$dst"
  log_link "$dst" "$src"
}

prune_stale_skill_links() {
  local target_dir="$1"
  [ -d "$target_dir" ] || return 0
  for item in "$target_dir"/*; do
    [ -L "$item" ] || continue
    local target
    target="$(readlink "$item")"
    if [[ "$target" == "$REPO_DIR/skills/"* ]] && [ ! -e "$item" ]; then
      rm "$item"
      printf '  [pruned] stale skill symlink %s\n' "$item"
    fi
  done
}

echo "Installing agent-home from: $REPO_DIR"
chmod +x "$REPO_DIR/hooks/typecheck.sh" "$REPO_DIR/scripts/"*.sh

echo ""
echo "==> Claude Code (~/.claude)"
mkdir -p "$HOME/.claude/hooks" "$HOME/.claude/docs" "$HOME/.claude/skills"
link_item "$REPO_DIR/rules/global.md"            "$HOME/.claude/CLAUDE.md"
link_item "$REPO_DIR/config/claude/settings.json" "$HOME/.claude/settings.json"
link_item "$REPO_DIR/hooks/typecheck.sh"         "$HOME/.claude/hooks/typecheck.sh"
link_item "$REPO_DIR/docs/agents"                "$HOME/.claude/docs/agents"

for skill_dir in "$REPO_DIR/skills"/*; do
  [ -d "$skill_dir" ] || continue
  skill_name="$(basename "$skill_dir")"
  link_item "$skill_dir" "$HOME/.claude/skills/$skill_name"
done
prune_stale_skill_links "$HOME/.claude/skills"

echo ""
echo "==> Antigravity (~/.gemini/config)"
mkdir -p "$HOME/.gemini/config"
link_item "$REPO_DIR/rules/global.md" "$HOME/.gemini/config/GEMINI.md"
link_item "$REPO_DIR/skills"          "$HOME/.gemini/config/skills"

if [ -d "$HOME/.t3/userdata/providers/antigravity" ]; then
  echo ""
  echo "==> T3 Code Antigravity provider (~/.t3/userdata/providers/antigravity/*/config)"
  for t3_cfg in "$HOME/.t3/userdata/providers/antigravity"/*/config; do
    [ -d "$t3_cfg" ] || continue
    link_item "$HOME/.gemini/config/GEMINI.md" "$t3_cfg/GEMINI.md"
    link_item "$HOME/.gemini/config/skills"    "$t3_cfg/skills"
  done
fi

echo ""
echo "==> Shared ~/.agents/skills"
mkdir -p "$HOME/.agents/skills"
for skill_dir in "$REPO_DIR/skills"/*; do
  [ -d "$skill_dir" ] || continue
  skill_name="$(basename "$skill_dir")"
  link_item "$skill_dir" "$HOME/.agents/skills/$skill_name"
done
prune_stale_skill_links "$HOME/.agents/skills"

echo ""
echo "==> CLI readiness check"
for cmd in git gh pnpm node jq vercel clerk agent-browser; do
  if command -v "$cmd" >/dev/null 2>&1; then
    printf '  [found]   %s\n' "$cmd"
  else
    printf '  [missing] %s (optional on initial clone; install as needed)\n' "$cmd"
  fi
done

echo ""
if [ "$BACKUPS" -gt 0 ]; then
  echo "Done ($BACKUPS existing path(s) backed up to $BACKUP_ROOT)."
  echo "Once you confirm everything works via ./scripts/doctor.sh, you can remove $BACKUP_ROOT."
else
  echo "Done. All links are up to date."
fi
