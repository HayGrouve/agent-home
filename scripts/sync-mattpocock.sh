#!/usr/bin/env bash
# Syncs published Matt Pocock skills (engineering + productivity) flat into
# agent-home/skills/, updates manifests/mattpocock-skills-lock.json, and re-runs
# scripts/install.sh so Claude Code, Antigravity, and ~/.agents/skills stay in sync.
#
# Usage:
#   ./scripts/sync-mattpocock.sh                # clone latest from github.com/mattpocock/skills
#   ./scripts/sync-mattpocock.sh --from <path>  # sync from an existing local checkout or cache dir

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR=""
TMP_DIR=""

if [ "${1:-}" = "--from" ]; then
  if [ -z "${2:-}" ] || [ ! -d "$2" ]; then
    echo "Usage: $0 --from <existing-directory>" >&2
    exit 1
  fi
  SRC_DIR="$2"
elif [ -n "${1:-}" ]; then
  echo "Unknown argument: $1" >&2
  exit 1
else
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  echo "Cloning https://github.com/mattpocock/skills.git ..."
  git clone --depth 1 --quiet https://github.com/mattpocock/skills.git "$TMP_DIR/repo"
  SRC_DIR="$TMP_DIR/repo"
fi

python3 - "$SRC_DIR" "$REPO_DIR" << 'EOF'
import hashlib, json, pathlib, shutil, sys

src_root = pathlib.Path(sys.argv[1]).resolve()
repo_root = pathlib.Path(sys.argv[2]).resolve()
skills_dst = repo_root / "skills"
lock_path = repo_root / "manifests/mattpocock-skills-lock.json"

plugin_path = src_root / ".claude-plugin/plugin.json"
if not plugin_path.exists():
    sys.exit(f"Missing {plugin_path}")

plugin = json.loads(plugin_path.read_text())
old_lock = json.loads(lock_path.read_text()) if lock_path.exists() else {"skills": {}}
old_names = set(old_lock.get("skills", {}).keys())

new_lock_skills = {}
for rel in sorted(plugin["skills"], key=lambda r: pathlib.Path(r).name):
    src_dir = (src_root / rel).resolve()
    name = src_dir.name
    dst_dir = skills_dst / name
    if dst_dir.exists():
        shutil.rmtree(dst_dir)
    shutil.copytree(src_dir, dst_dir)
    skill_md = dst_dir / "SKILL.md"
    digest = hashlib.sha256(skill_md.read_bytes()).hexdigest()
    norm_rel = rel.lstrip("./") + "/SKILL.md"
    new_lock_skills[name] = {
        "source": "mattpocock/skills",
        "sourceType": "github",
        "version": plugin.get("version", "unknown"),
        "skillPath": norm_rel,
        "computedHash": digest,
    }

removed = old_names - set(new_lock_skills.keys())
for name in sorted(removed):
    stale_dir = skills_dst / name
    if stale_dir.exists():
        shutil.rmtree(stale_dir)
        print(f"  [removed] skills/{name} (no longer published upstream)")

lock_path.write_text(json.dumps({"version": 1, "skills": new_lock_skills}, indent=2) + "\n")
print(f"Synced {len(new_lock_skills)} Matt Pocock skills (v{plugin.get('version', 'unknown')}).")
EOF

"$REPO_DIR/scripts/install.sh"
