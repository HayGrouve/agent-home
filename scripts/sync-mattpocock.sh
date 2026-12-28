#!/usr/bin/env bash
# Syncs published Matt Pocock skills (engineering + productivity) flat into
# agent-home/skills/, updates manifests/mattpocock-skills-lock.json, and re-runs
# scripts/install.sh so Claude Code, Antigravity, and ~/.agents/skills stay in sync.
# The Manifest records the upstream commit, because the version in upstream's
# plugin.json stays the same between releases.
# Checks everything upstream publishes first and changes nothing if a check fails.
# From a linked Worktree it syncs the files but does not install.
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
import hashlib, json, os, pathlib, re, shutil, signal, subprocess, sys, tempfile

src_root = pathlib.Path(sys.argv[1]).resolve()
repo_root = pathlib.Path(sys.argv[2]).resolve()
skills_dst = repo_root / "skills"
lock_path = repo_root / "manifests/mattpocock-skills-lock.json"
plugin_path = src_root / ".claude-plugin/plugin.json"


def abort(problems):
    sys.exit("Sync aborted, nothing was changed:\n" + "\n".join(f"  - {p}" for p in problems))


def read_json(path):
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        abort([f"cannot read {path}: {e}"])
    if not isinstance(data, dict):
        abort([f"{path} is not a JSON object"])
    return data


def is_safe_name(name):
    return re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", name) is not None


def check_skill(name, src_dir):
    if not is_safe_name(name):
        yield "unsafe skill name"
    if os.path.lexists(skills_dst / name) and name not in old_names:
        yield f"skills/{name} already exists and is not a Synced Skill"
    if not src_dir.is_dir():
        yield "folder is missing upstream"
        return
    for path in src_dir.rglob("*"):
        if path.is_symlink() and not (path.exists() and src_dir in path.resolve().parents):
            yield f"symlink {path.relative_to(src_dir)} is broken or points outside the skill"
    skill_md = src_dir / "SKILL.md"
    if not skill_md.is_file():
        yield "SKILL.md is missing upstream"
        return
    text = skill_md.read_text(encoding="utf-8", errors="replace")
    frontmatter = re.match(r"---[ \t]*\n(.*?)^---[ \t]*$", text, re.DOTALL | re.MULTILINE)
    for key in ("name", "description"):
        # The value may start on the next, indented line. Empty quotes do not count.
        value = rf"^{key}:(?:[ \t]*\n)?[ \t]+(?!(?:\"\"|'')[ \t]*$)\S"
        if not frontmatter or not re.search(value, frontmatter[1], re.MULTILINE):
            yield f"SKILL.md has no '{key}' in its frontmatter"


def upstream_commit(paths):
    """The commit that holds exactly the files we copy, or None if that is not certain."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}

    def git(*args):
        cmd = ["git", "--literal-pathspecs", "-C", str(src_root), *args]
        return subprocess.run(cmd, env=env, check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode().strip()

    try:
        if pathlib.Path(git("rev-parse", "--show-toplevel")).resolve() != src_root:
            return None  # a plain folder inside another repo
        if git("status", "--porcelain", "--ignored", "--untracked-files=all", "--", *paths):
            return None
        commit, date = git("log", "-1", "--format=%H %cI").split()
        return {"commit": commit, "committedAt": date}
    except (OSError, ValueError, subprocess.CalledProcessError):
        return None


plugin = read_json(plugin_path)
old_skills = read_json(lock_path).get("skills", {}) if lock_path.exists() else {}
if not isinstance(old_skills, dict):
    abort([f"'skills' in {lock_path} is not a JSON object"])
old_names = set(old_skills)
# Dropped skills are deleted by these names, so none may lead out of skills/.
unsafe = sorted(n for n in old_names if not is_safe_name(n))
if unsafe:
    abort([f"{lock_path} lists an unsafe skill name: {n!r}" for n in unsafe])

rels = plugin.get("skills")
if not isinstance(rels, list) or not all(isinstance(r, str) and r.isprintable() for r in rels):
    abort([f"'skills' in {plugin_path} is not a list of paths"])
if not rels:
    abort([f"'skills' in {plugin_path} is empty"])

problems = []
sources = {}
for rel in sorted(rels, key=lambda r: pathlib.Path(r).name):
    src_dir = (src_root / rel).resolve()
    name = src_dir.name
    if src_root not in src_dir.parents:
        problems.append(f"{rel!r}: path is outside the upstream checkout")
    elif name in sources:
        problems.append(f"{name}: published more than once")
    else:
        sources[name] = src_dir
        problems += [f"{name}: {p}" for p in check_skill(name, src_dir)]
if problems:
    abort(problems)

upstream = {
    "declaredVersion": plugin.get("version", "unknown"),
    **(upstream_commit([str(plugin_path), *map(str, sources.values())]) or {"commit": None, "committedAt": None}),
}
new_lock_skills = {}
removed = []
undo = []


def move(src, dst):
    undo.append((dst, src))  # first, so that an interrupted move is undone too
    os.rename(src, dst)


def roll_back():
    try:
        for dst, src in reversed(undo):
            if os.path.lexists(dst):
                os.rename(dst, src)
    except OSError as e:
        sys.exit(f"Sync failed and could not be undone: {e}\nRestore skills/ and manifests/ with git.")


def ignore_signals():
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, signal.SIG_IGN)


def interrupt(*_):
    ignore_signals()
    raise SystemExit("Sync interrupted, nothing was changed.")


for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    signal.signal(sig, interrupt)

try:
    # Copy everything next to skills/ first, so that the swap is only renames.
    tmp = tempfile.mkdtemp(prefix=".sync-staging-", dir=repo_root)
    try:
        new_dir, old_dir = pathlib.Path(tmp, "new"), pathlib.Path(tmp, "old")
        new_dir.mkdir()
        old_dir.mkdir()
        for name, src_dir in sources.items():
            shutil.copytree(src_dir, new_dir / name)
            new_lock_skills[name] = {
                "source": "mattpocock/skills",
                "sourceType": "github",
                "skillPath": f"{src_dir.relative_to(src_root).as_posix()}/SKILL.md",
                "computedHash": hashlib.sha256((new_dir / name / "SKILL.md").read_bytes()).hexdigest(),
            }
        new_lock = pathlib.Path(tmp, "new-lock.json")
        new_lock.write_text(json.dumps({"version": 1, "upstream": upstream, "skills": new_lock_skills}, indent=2) + "\n")

        try:
            for name in sorted(old_names | set(sources)):
                if os.path.lexists(skills_dst / name):
                    move(skills_dst / name, old_dir / name)
                    if name not in sources:
                        removed.append(name)
                if name in sources:
                    move(new_dir / name, skills_dst / name)
            ignore_signals()  # one step left, so finish it
            os.replace(new_lock, lock_path)
        except BaseException:
            ignore_signals()
            roll_back()
            raise
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
except OSError as e:
    abort([str(e)])

for name in removed:
    print(f"  [removed] skills/{name} (no longer published upstream)")
source = f"commit {upstream['commit'][:12]}" if upstream["commit"] else "an unknown commit"
print(f"Synced {len(new_lock_skills)} Matt Pocock skills from {source} (upstream calls it v{upstream['declaredVersion']}).")
if not upstream["commit"]:
    print("  [warning] The source is not a clean git checkout, so the Manifest records no commit.")
EOF

GIT_DIR_PATH="$(git -C "$REPO_DIR" rev-parse --path-format=absolute --git-dir 2>/dev/null || true)"
GIT_COMMON_PATH="$(git -C "$REPO_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
if [ "$GIT_DIR_PATH" != "$GIT_COMMON_PATH" ]; then
  echo "This is a linked Worktree, so nothing was installed."
  printf 'After merging, update the main checkout and run: %q\n' "${GIT_COMMON_PATH%/.git}/scripts/install.sh"
  exit 0
fi

"$REPO_DIR/scripts/install.sh"
