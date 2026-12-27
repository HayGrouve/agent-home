# agent-home

Central home repository for AI coding agent configuration (**Claude Code**, **Antigravity**, **T3 Code**, and `~/.agents/skills`) on WSL2/Linux.

Keeps individual project repos clean and focused while letting you bootstrap a brand-new PC in one command.

## What's Inside

- [`GLOSSARY.md`](./GLOSSARY.md) — Ubiquitous domain language for `agent-home`.
- [`WORKSPACE.md`](./WORKSPACE.md) — `~/projects` workspace layout, `онова за` pointers, and Project Directory Map.
- [`rules/global.md`](./rules/global.md) — Global Rules linked into Claude Code, Antigravity, and T3 Code.
- [`skills/`](./skills/) — Custom, Synced, and Vendored skills linked into Claude Code, Antigravity, T3 Code, and `~/.agents/skills`.
- [`hooks/`](./hooks/) — Lifecycle hooks (automatic TypeScript typecheck hook).
- [`docs/agents/`](./docs/agents/) — Default Agent Docs (`domain.md`, `issue-tracker.md`, `triage-labels.md`).
- [`docs/adr/`](./docs/adr/) — Architecture decision records for non-obvious wiring and tooling choices.
- [`config/`](./config/) — Portable harness settings (`config/claude/settings.json`, no secrets).
- [`manifests/`](./manifests/) — Upstream skill lockfiles (`mattpocock-skills-lock.json`, `agents-skill-lock.json`).
- [`templates/new-project/`](./templates/new-project/) — Minimal starter `AGENTS.md` and `CLAUDE.md` for new repos (`GLOSSARY.md` is created lazily via `domain-modeling`).
- [`THIRD_PARTY.md`](./THIRD_PARTY.md) — Where the bundled third-party skills come from.
- [`scripts/`](./scripts/) — `install.sh`, `doctor.sh`, `init-project.sh`, and `sync-mattpocock.sh`.

## Setup on a New PC / WSL Machine

```bash
mkdir -p ~/projects
git clone git@github.com:HayGrouve/agent-home.git ~/projects/agent-home
~/projects/agent-home/scripts/install.sh
~/projects/agent-home/scripts/doctor.sh
```

`install.sh` is idempotent: any existing non-symlink files at target locations are safely moved to `~/.agent-home-backups/<timestamp>/` before symlinking so nothing is lost and tool directories stay clean.

Audit checklists and the client project map live in a separate private repo, cloned to `~/projects/agent-home-private`. Nothing here needs it except the `/audit` skill.

## Daily Workflows

### Add a new project
```bash
~/projects/agent-home/scripts/init-project.sh ~/projects/my-new-app
```
This drops a minimal `AGENTS.md` and a 1-line `CLAUDE.md` (`@AGENTS.md`) into the project without touching existing files. `GLOSSARY.md` is created lazily by `domain-modeling` when domain terms first crystallise.

### Add a new Custom Skill
1. Create `skills/<skill-name>/SKILL.md` (with `name` and `description` YAML frontmatter).
2. Re-run `./scripts/install.sh` so Claude Code and `~/.agents/skills` get the new skill symlink (Antigravity sees it automatically via its directory symlink).
3. Run `./scripts/doctor.sh` and commit.

### Verify everything is wired cleanly
```bash
~/projects/agent-home/scripts/doctor.sh
```
