#!/usr/bin/env bash
# Idempotent bootstrap script for agent-home.
# Links global rules, skills, hooks, docs, and portable settings into
# Claude Code (~/.claude), Antigravity (~/.gemini/config), and ~/.agents.
# Whatever is in the way, including symlinks that point elsewhere, is moved to
# ~/.agent-home-backups/<timestamp>-<pid>/ first.
# Usage: ./scripts/install.sh [--dry-run]

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_REAL="$(cd "$REPO_DIR" && pwd -P)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="$HOME/.agent-home-backups/$TIMESTAMP-$$"
BACKUPS=0
DRY_RUN=false
REPLACED_DIRS=() # dry run only: folders that a real run would replace

usage() {
  echo "Usage: $0 [--dry-run]"
  echo "  --dry-run   Print what would change without changing anything."
  echo "  -h, --help  Show this help."
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $arg" >&2; usage >&2; exit 1 ;;
  esac
done

log_ok()   { printf '  [ok]     %s\n' "$1"; }
log_link() { printf '  [linked] %s -> %s\n' "$1" "$2"; }
log_bak()  { printf '  [backup] %s -> %s\n' "$1" "$2"; }
die()      { printf 'Error: %s\n' "$1" >&2; exit 1; }

# True if the path, with all symlinks followed, is this repo or inside it.
in_repo() {
  [[ "$(realpath -m -- "$1")/" == "$REPO_REAL/"* ]]
}

# True for a file or a dangling symlink, false for a folder or a free path.
not_a_folder() {
  [ ! -d "$1" ] && { [ -L "$1" ] || [ -e "$1" ]; }
}

# A linked Worktree is temporary: links into it break once it is removed.
refuse_linked_worktree() {
  [ -f "$REPO_DIR/.git" ] || return 0
  unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
  local git_dir common_dir main
  git_dir="$(git -C "$REPO_DIR" rev-parse --path-format=absolute --git-dir 2>/dev/null)" ||
    die "$REPO_DIR may be a linked Worktree, but git cannot read it. Check that git is installed and works there, then re-run."
  common_dir="$(git -C "$REPO_DIR" rev-parse --path-format=absolute --git-common-dir)"
  [ "$git_dir" != "$common_dir" ] || return 0
  IFS= read -r main < <(git -C "$REPO_DIR" worktree list --porcelain)
  die "$REPO_DIR is a linked Worktree. Run ${main#worktree }/scripts/install.sh instead."
}

# Moves a file, folder or symlink (the link itself, not its target) to the backup folder.
back_up() {
  local path="$1"
  local bak="$BACKUP_ROOT/${path#"$HOME/"}"
  local label="$path"
  if [ -L "$path" ]; then
    label="$path (symlink to $(readlink "$path"))"
  fi
  if [ "$DRY_RUN" = false ]; then
    if [ "$BACKUPS" -eq 0 ]; then
      mkdir -p "$HOME/.agent-home-backups"
      mkdir "$BACKUP_ROOT" # no -p: never reuse the folder of another run
    fi
    mkdir -p "$(dirname "$bak")"
    mv "$path" "$bak"
  fi
  log_bak "$label" "$bak"
  BACKUPS=$((BACKUPS + 1))
}

# Makes sure a folder that holds individual links exists outside the repo.
# A symlink to a folder elsewhere, such as the user's dotfiles, is kept.
ensure_dir() {
  local dir="$1"
  if in_replaced_dir "$dir"; then
    return 0
  fi
  if { [ -L "$dir" ] && in_repo "$dir"; } || not_a_folder "$dir"; then
    back_up "$dir"
    if [ "$DRY_RUN" = true ]; then
      REPLACED_DIRS+=("$dir")
    fi
  fi
  if [ "$DRY_RUN" = false ]; then
    mkdir -p "$dir"
  fi
}

# In a dry run a replaced folder still shows its old content, so callers must not look inside.
in_replaced_dir() {
  local dir
  for dir in "${REPLACED_DIRS[@]}"; do
    [[ "$1/" != "$dir/"* ]] || return 0
  done
  return 1
}

link_item() {
  local src="$1"
  local dst="$2"

  if in_replaced_dir "$dst"; then
    log_link "$dst" "$src"
    return 0
  fi
  if in_repo "$(dirname "$dst")"; then
    die "refusing to touch $dst: its folder is inside $REPO_DIR."
  fi

  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    log_ok "$dst"
    return 0
  fi
  if [ -L "$dst" ] || [ -e "$dst" ]; then
    back_up "$dst"
  fi

  if [ "$DRY_RUN" = false ]; then
    ln -s "$src" "$dst"
  fi
  log_link "$dst" "$src"
}

prune_stale_skill_links() {
  local target_dir="$1"
  [ -d "$target_dir" ] || return 0
  if in_replaced_dir "$target_dir"; then
    return 0
  fi
  for item in "$target_dir"/*; do
    [ -L "$item" ] || continue
    local target
    target="$(readlink "$item")"
    if [[ "$target" == "$REPO_DIR/skills/"* ]] && [ ! -e "$item" ]; then
      if [ "$DRY_RUN" = false ]; then
        rm "$item"
      fi
      printf '  [pruned] stale skill symlink %s\n' "$item"
    fi
  done
}

refuse_linked_worktree
if ! realpath -m -- "$HOME" >/dev/null 2>&1; then
  die "'realpath -m' (GNU coreutils) is needed to protect $REPO_DIR from changes. Install it, then re-run."
fi
# Not replaced like the folders below: harnesses keep logins and history in them.
for dir in "$HOME" "$HOME/.claude" "$HOME/.gemini" "$HOME/.agent-home-backups"; do
  if in_repo "$dir" || not_a_folder "$dir"; then
    die "$dir must be a folder outside $REPO_DIR. Fix it by hand, then re-run."
  fi
done

echo "Installing agent-home from: $REPO_DIR"
if [ "$DRY_RUN" = true ]; then
  echo "Dry run: the lines below show what would happen. Nothing is changed."
else
  chmod +x "$REPO_DIR/hooks/typecheck.sh" "$REPO_DIR/scripts/"*.sh
fi

echo ""
echo "==> Claude Code (~/.claude)"
ensure_dir "$HOME/.claude"
ensure_dir "$HOME/.claude/hooks"
ensure_dir "$HOME/.claude/docs"
ensure_dir "$HOME/.claude/skills"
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
ensure_dir "$HOME/.gemini"
ensure_dir "$HOME/.gemini/config"
link_item "$REPO_DIR/rules/global.md" "$HOME/.gemini/config/GEMINI.md"
link_item "$REPO_DIR/skills"          "$HOME/.gemini/config/skills"

if [ -d "$HOME/.t3/userdata/providers/antigravity" ]; then
  echo ""
  echo "==> T3 Code Antigravity provider (~/.t3/userdata/providers/antigravity/*/config)"
  for t3_cfg in "$HOME/.t3/userdata/providers/antigravity"/*/config; do
    [ -d "$t3_cfg" ] || continue
    [ ! "$t3_cfg" -ef "$HOME/.gemini/config" ] || continue # would link to itself
    ensure_dir "$t3_cfg"
    link_item "$HOME/.gemini/config/GEMINI.md" "$t3_cfg/GEMINI.md"
    link_item "$HOME/.gemini/config/skills"    "$t3_cfg/skills"
  done
fi

echo ""
echo "==> Shared ~/.agents/skills"
ensure_dir "$HOME/.agents"
ensure_dir "$HOME/.agents/skills"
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
if [ "$DRY_RUN" = true ]; then
  echo "Dry run done. Nothing was changed; a real run would back up $BACKUPS existing path(s)."
elif [ "$BACKUPS" -gt 0 ]; then
  echo "Done ($BACKUPS existing path(s) backed up to $BACKUP_ROOT)."
  echo "Once you confirm everything works via ./scripts/doctor.sh, you can remove $BACKUP_ROOT."
else
  echo "Done. All links are up to date."
fi
