# Sync Matt Pocock skills flat instead of enabling the Claude plugin

We disable `mattpocock-skills@claude-plugins-official` in `config/claude/settings.json` and mirror those skills flat into `skills/` via `scripts/sync-mattpocock.sh`, tracked in `manifests/mattpocock-skills-lock.json`. This keeps Claude Code, Antigravity, T3 Code, and `~/.agents/skills` on the exact same pinned skill set instead of leaving non-Claude Harnesses without them.

## Consequences

- Never hand-edit a Synced Skill in `skills/`: `scripts/sync-mattpocock.sh` replaces every tracked folder wholesale on sync.
