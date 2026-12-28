#!/usr/bin/env bash
# Scaffolds minimal agent files (AGENTS.md, CLAUDE.md) into a project repo.
# GLOSSARY.md is intentionally omitted so `domain-modeling` creates it lazily.
# With --force, files that are replaced are moved to
# ~/.agent-home-backups/<timestamp>-<pid>/ first.
# Usage: ./scripts/init-project.sh <target-project-dir> [--force]

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE_DIR="$REPO_DIR/templates/new-project"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="$HOME/.agent-home-backups/$TIMESTAMP-$$"
BACKUPS=0
FORCE=false
TARGETS=()

usage() {
  echo "Usage: $0 <target-project-dir> [--force]"
  echo "  --force     Replace existing files. The old ones are backed up first."
  echo "  -h, --help  Show this help."
}

usage_error() {
  echo "$1" >&2
  usage >&2
  exit 1
}

for arg in "$@"; do
  case "$arg" in
    --force) FORCE=true ;;
    -h|--help) usage; exit 0 ;;
    -*) usage_error "Unknown option: $arg" ;;
    *) TARGETS+=("$arg") ;;
  esac
done
if [ "${#TARGETS[@]}" -eq 0 ] || [ -z "${TARGETS[0]}" ]; then
  usage_error "Missing <target-project-dir>."
elif [ "${#TARGETS[@]}" -gt 1 ]; then
  usage_error "Unexpected argument: ${TARGETS[1]}"
fi

mkdir -p "${TARGETS[0]}"
TARGET_DIR="$(CDPATH='' cd "${TARGETS[0]}" && pwd)"
PROJECT_NAME="$(basename "$TARGET_DIR")"

# Moves a file or symlink (the link itself, not its target) to the backup folder.
back_up() {
  local path="$1"
  local bak="$BACKUP_ROOT/${path#"$HOME/"}"
  local label="$path"
  if [ -L "$path" ]; then
    label="$path (symlink to $(readlink "$path"))"
  fi
  if [ "$BACKUPS" -eq 0 ]; then
    mkdir -p "$HOME/.agent-home-backups"
    mkdir "$BACKUP_ROOT" # no -p: never reuse the folder of another run
  fi
  mkdir -p "$(dirname "$bak")"
  mv "$path" "$bak"
  printf '  [backup]  %s -> %s\n' "$label" "$bak"
  BACKUPS=$((BACKUPS + 1))
}

copy_template() {
  local name="$1"
  local dst="$TARGET_DIR/$name"
  local content
  content="$(cat "$TEMPLATE_DIR/$name")"

  if [ -e "$dst" ] || [ -L "$dst" ]; then
    if [ "$FORCE" != "true" ]; then
      printf '  [skip]    %s (already exists; pass --force to overwrite)\n' "$dst"
      return 0
    fi
    back_up "$dst"
  fi

  # The quotes keep characters such as & in the name literal.
  printf '%s\n' "${content//'<Project Name>'/"$PROJECT_NAME"}" > "$dst"
  printf '  [created] %s\n' "$dst"
}

echo "Scaffolding agent files in: $TARGET_DIR"
copy_template "AGENTS.md"
copy_template "CLAUDE.md"

echo ""
echo "Next steps:"
echo "  1. Fill in project-specific commands and conventions in $TARGET_DIR/AGENTS.md."
echo "  2. Add '$PROJECT_NAME' to the Project Directory Map in $REPO_DIR/WORKSPACE.md."
echo "  3. Let domain-modeling (or /grill-with-docs) create $TARGET_DIR/GLOSSARY.md lazily when terms crystallise."
