# AGENTS.md is canonical; CLAUDE.md is a one-line pointer

In every project repo (including `agent-home`), Project Rules live in `AGENTS.md` and `CLAUDE.md` contains only `@AGENTS.md`. Antigravity and T3 Code read `AGENTS.md` natively while Claude Code expands `@AGENTS.md`, giving every Harness identical rules from a single file without duplication.

## Consequences

- Upstream setup skills such as `setup-matt-pocock-skills` prefer editing `CLAUDE.md` when both files exist; always direct edits to `AGENTS.md` and leave `CLAUDE.md` as `@AGENTS.md`.
