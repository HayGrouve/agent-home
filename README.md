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
- [`tests/`](./tests/) — Tests for the scripts and hooks. CI runs them.

## Setup on a New PC / WSL Machine

```bash
mkdir -p ~/projects
git clone git@github.com:HayGrouve/agent-home.git ~/projects/agent-home
~/projects/agent-home/scripts/install.sh
~/projects/agent-home/scripts/doctor.sh
```

Run `install.sh` from the main checkout. It refuses to run from a linked Worktree, because the links would break when the Worktree is removed.

`install.sh` is idempotent. Anything already at a target location, including a symlink that points elsewhere, is moved to `~/.agent-home-backups/<timestamp>-<pid>/` first, so nothing is lost.

To see what an install would change, without changing anything:
```bash
~/projects/agent-home/scripts/install.sh --dry-run
```

Audit checklists and the client project map live in a separate private repo, cloned to `~/projects/agent-home-private`. Nothing here needs it except the `/audit` skill.

## Daily Workflows

### Add a new project
```bash
~/projects/agent-home/scripts/init-project.sh ~/projects/my-new-app
```
This drops a minimal `AGENTS.md` and a 1-line `CLAUDE.md` (`@AGENTS.md`) into the project without touching existing files. Pass `--force` to replace them; the old files are moved to `~/.agent-home-backups/<timestamp>-<pid>/` first. `GLOSSARY.md` is created lazily by `domain-modeling` when domain terms first crystallise.

### Add a new Custom Skill
1. Create `skills/<skill-name>/SKILL.md` (with `name` and `description` YAML frontmatter).
2. Re-run `./scripts/install.sh` so Claude Code and `~/.agents/skills` get the new skill symlink (Antigravity sees it automatically via its directory symlink).
3. Run `./scripts/doctor.sh` and commit.

### Sync the Matt Pocock skills
```bash
~/projects/agent-home/scripts/sync-mattpocock.sh
```
This moves every Synced Skill to the latest upstream version. You cannot pick single skills. It:
- replaces each Synced Skill folder, so local edits to them are lost;
- adds skills that are new upstream and removes skills that upstream dropped;
- updates the Manifest `manifests/mattpocock-skills-lock.json`, with the upstream commit it copied;
- runs `install.sh`.

The commit is the exact version. `declaredVersion` is only what upstream's `plugin.json` says, and that number stays the same between releases.

Custom and Vendored Skills are never touched. If upstream publishes a skill with the same name as one of them, or a skill that is broken, the sync aborts and changes nothing.

From a linked Worktree it syncs the files but does not install. After merging, update the main checkout and run its `scripts/install.sh`.

Review the result with `git status` and `git diff` before you commit.

### Verify everything is wired cleanly
```bash
~/projects/agent-home/scripts/doctor.sh
```
It changes nothing and exits non-zero if a check fails. It checks that:
- every link that `install.sh` makes exists and has the right target, with no links left to removed skills;
- every Skill has a `SKILL.md` with a `name` and a `description`;
- both Manifests are valid, and every skill they list exists;
- the `SKILL.md` of each Synced Skill matches its hash in the Manifest (other files, and Vendored Skills, are not compared);
- the typecheck hook is executable and `config/claude/settings.json` is a JSON object with settings in it.

The Manifest and JSON checks need `jq`. Without it they are skipped with a warning. In a linked Worktree the link checks are skipped with a warning, because the links lead to the main checkout.

### Change what Claude must ask about
Edit `permissions.ask` in `config/claude/settings.json`, and add the command to a table in `tests/permissions.test.sh`, which also explains the shorthands in the rules.

The rules only match the text of a command, so they have limits:
- **They miss unusual forms**, such as `sh -c '...'`, a full path to the program, a package script whose name does not start with `deploy`, or `pnpm deploy:prod` without `run`.
- **They sometimes ask for nothing**, because the wildcards cannot tell every safe command from a dangerous one. Examples are `vercel ls rollback-demo` and `git -C ../app commit -m "Never push --force to main"`. `test_known_needless_questions` lists the known kinds.

### Run the tests
```bash
./tests/run.sh                         # all tests
./tests/run.sh tests/install.test.sh   # one file
```
The tests use throwaway `HOME` folders, so your real configuration is safe. They run in parallel, on half of the cores; `TEST_JOBS=1` runs them one at a time. They need `git`, `jq` and `python3`. CI runs them, plus ShellCheck, on every pull request and on `main`.
