# Agent Home — Repo Rules

This repository is the single source of truth for global AI coding agent configuration across Harnesses (**Claude Code**, **Antigravity**, **T3 Code**, and `~/.agents/skills` clients). Read `GLOSSARY.md` for canonical terms and `docs/adr/` before changing wiring or skill-sync conventions.

## Core Rules
1. **Never commit secrets or Runtime State.** No `.credentials.json`, `.env*`, API tokens, session logs, history, or `~/.claude/skills/synced/`.
2. **Keep `skills/` clean and respect provenance.** Every direct child directory inside `skills/` MUST contain a `SKILL.md` with YAML frontmatter (`name`, `description`). Put Manifests in `manifests/`, never inside `skills/`. Never hand-edit Synced Skills tracked in `manifests/mattpocock-skills-lock.json`—`scripts/sync-mattpocock.sh` overwrites them.
3. **Edit once, link everywhere.** Global Rules live in `rules/global.md` and are symlinked to Claude Code, Antigravity, and T3 Code via `scripts/install.sh`.
4. **Keep scripts idempotent.** `scripts/install.sh` must be safe to re-run at any time—never delete user files without backing them up first.
5. **Verify after changes.** Run `./scripts/doctor.sh` after modifying symlinks, skills, hooks, or config files. After changing a script or hook, also run `./tests/run.sh`.
6. **This repo is public.** Nothing private goes in: no audit checklists, client details, open security holes, or personal data. Those live in the private repo `~/projects/agent-home-private` (`audits/`, `CLIENTS.md`). Never add that repo as a remote here or merge its history.
7. **Keep the project maps current.** When adding or retiring a project under `~/projects`, update `WORKSPACE.md`, or `~/projects/agent-home-private/CLIENTS.md` when it is a client or private project.
