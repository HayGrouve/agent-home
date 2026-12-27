# Directory symlink for Antigravity, per-skill symlinks for Claude Code and ~/.agents

`scripts/install.sh` symlinks the whole `skills/` directory to `~/.gemini/config/skills` (and T3 Code's Antigravity provider config), but creates individual symlinks per skill inside `~/.claude/skills/` and `~/.agents/skills/`. Claude Code stores harness-managed Runtime State such as `~/.claude/skills/synced/` directly inside `~/.claude/skills/`, so symlinking the parent directory would mix Runtime State into the Home Repo or break Claude's own skill sync.
