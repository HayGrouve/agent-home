#!/usr/bin/env bash
# Scaffolds minimal agent files (AGENTS.md, CLAUDE.md) into a project repo.
# GLOSSARY.md is intentionally omitted so `domain-modeling` creates it lazily.
# Usage: ./scripts/init-project.sh <target-project-dir> [--force]

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE_DIR="$REPO_DIR/templates/new-project"

if [ $# -lt 1 ]; then
  echo "Usage: $0 <target-project-dir> [--force]" >&2
  exit 1
fi

TARGET_DIR="$1"
FORCE=false
if [ "${2:-}" = "--force" ]; then
  FORCE=true
fi

mkdir -p "$TARGET_DIR"
PROJECT_NAME="$(basename "$(cd "$TARGET_DIR" && pwd)")"

copy_template() {
  local name="$1"
  local src="$TEMPLATE_DIR/$name"
  local dst="$TARGET_DIR/$name"

  if [ -e "$dst" ] && [ "$FORCE" != "true" ]; then
    printf '  [skip]    %s (already exists; pass --force to overwrite)\n' "$dst"
    return 0
  fi

  sed "s/<Project Name>/$PROJECT_NAME/g" "$src" > "$dst"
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
