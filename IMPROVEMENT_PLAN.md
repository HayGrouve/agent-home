# Improvement plan (2026-12-26)

Audit of `agent-home` at `8a744b0`.

## Status (2026-12-28)

Items A to F are done, and so are findings 16, 17, 18, 20, 23 and 24, within the limits named below. Still open: 19 (update process for Vendored Skills), 21 (needs input) and 22 (low value). The findings and evidence below describe the repo as it was on 2026-12-26.

- **5, 6.** The typecheck hook checks the references of every project, not only of a `"files": []` root. It names a project without `tsc` once per session, and it does not block when it cannot count its attempts.
- **16.** The ask rules cover the forms of production deploys and force pushes listed in `tests/permissions.test.sh`: other flag orders, `--target production`, `vc`, the npm, pnpm, Bun and Yarn runners, and `git -C`. They match text only, so unusual forms such as `sh -c '...'` still pass, and a few safe commands ask without need; the README names both. The test follows the documented matching rules and does not run Claude Code.
- **17.** `code-review` is no longer hidden from Claude.
- **18.** `unslop` starts only when the user asks for it.
- **23.** All 27 folders are identical, file by file, to mattpocock/skills at commit `49dd158` (2026-10-09, 46 commits after `v1.3.1`). They stayed identical on its `main` up to `5beb35b` (2026-10-19), so a sync from `main` ran on one of those two commits. The Manifest records the first, and the sync script now records the commit itself.

**What this is.** Bash, markdown and JSON that configure Claude Code, Antigravity and T3 Code on one WSL2 machine. The users are the owner and their agents. The main flows are `install.sh`, `doctor.sh`, `init-project.sh`, `sync-mattpocock.sh` and the typecheck hook. There is no web UI, server, database or package build, so Lighthouse, bundle size, responsive checks and SEO do not apply. CLI output and failure messages stand in for UX.

**Deploy.** `~/.claude`, `~/.gemini` and `~/.agents` link into the main checkout, so production is `main` pulled on the owner's machine, plus `install.sh` when a skill or link was added. **Rollback:** `git revert -m 1 <merge>` on `main`, pull, re-run `install.sh`.

## Baseline

| Check | Result |
|---|---|
| CI | none |
| Automated tests | 0 |
| ShellCheck 0.12.0 | 3 findings (exit 1) |
| Fresh install, then doctor | exit 0 / 0 |
| Second install | 0 links changed |
| Time: install / doctor | 0.6 s / 0.2 s |
| Secrets in tracked files or history (pattern search, not gitleaks) | none found |
| Open issues, TODOs in own code | 0 |
| Synced Skills matching the Manifest (`SKILL.md` hash) | 27 of 27 |
| Vendored Skills matching the Manifest (folder hash) | 13 of 15 |

## Findings

Reproduced in throwaway `HOME` folders unless a line says otherwise. Impact and effort are 1-5.

| # | Finding | Evidence | Impact | Effort | Risk | Mark |
|---|---|---|---|---|---|---|
| 1 | `install.sh` moves every skill **out of the repo** when `~/.claude/skills` (or `~/.agents/skills`) is a symlink to `skills/`, and leaves self-looping links. It exits 0. | `scripts/install.sh:35` moves `$dst`, which resolves into the repo; 46 skills moved, 282 changed paths in `git status` | 5 | 2 | med | DONE |
| 2 | Running `install.sh` from a linked Worktree repoints all global config at it. Removing the Worktree breaks every Harness. `sync-mattpocock.sh` triggers this too. | `scripts/install.sh:9`; 98 doctor failures after `git worktree remove` | 5 | 2 | low | DONE |
| 3 | `sync-mattpocock.sh` silently overwrites a Custom or Vendored Skill if upstream publishes the same name. | `scripts/sync-mattpocock.sh:53-55`; `skills/audit` lost 3 files, exit 0 | 4 | 2 | low | DONE |
| 4 | The sync deletes before it validates. A missing upstream folder leaves skills half deleted and the Manifest stale. An empty upstream list deletes all 27 Synced Skills, exit 0. | same lines, and `:69-74` | 4 | 2 | low | DONE |
| 5 | The typecheck hook forgets a failing project after one attempt, so a turn can end with type errors although it says "attempt 1/3". | `hooks/typecheck.sh:32` deletes the list before checking; second stop exits 0 with the error still there | 4 | 2 | med | DONE |
| 6 | The hook checks nothing in projects whose `tsconfig.json` has `"files": []` and `references` (the Vite layout). | `hooks/typecheck.sh:37`; exit 0 with a real TS2322 | 4 | 3 | med | DONE |
| 7 | A `tsc` timeout is reported as "TypeScript errors" with an empty list. Three slow projects exceed the 300 s hook limit. | `hooks/typecheck.sh:37-40` | 3 | 1 | low | DONE |
| 8 | `doctor.sh` says "All checks passed" with missing frontmatter, a tampered Synced Skill, invalid Manifest JSON and a dangling skill link. | `scripts/doctor.sh:50-83`; exit 0 | 4 | 2 | low | DONE |
| 9 | `doctor.sh` prints `[PASS] Checked 46 shared skills` right after a skill `[FAIL]`. | `scripts/doctor.sh:68` | 2 | 1 | low | DONE |
| 10 | `install.sh` removes a user's own symlink with no backup and no mention of its old target. | `scripts/install.sh:31`; `AGENTS.md` rule 4 | 3 | 1 | low | DONE |
| 11 | No tests and no CI, although `rules/global.md` relies on green CI before self-merging. | no `.github/`, no `tests/` | 4 | 2 | low | DONE |
| 12 | `init-project.sh --force` overwrites `AGENTS.md` with no backup. | `scripts/init-project.sh:35` | 3 | 1 | low | DONE |
| 13 | `init-project.sh` replaces `<Project Name>`, which no template contains. `--help` prints `mkdir`'s help. | `scripts/init-project.sh:35`, `templates/` | 2 | 1 | low | DONE |
| 14 | No way to preview an install. Stow (`-n`) and chezmoi (`diff`) both have one. | `scripts/install.sh` | 2 | 2 | low | DONE |
| 15 | README does not document syncing. `browser-qa` points to a skill from the disabled Vercel plugin. The `install.sh` header describes the wrong backup location. | `README.md`, `skills/browser-qa/SKILL.md:27`, `scripts/install.sh:5` | 2 | 1 | low | DONE |
| 16 | Production deploys can skip the confirmation: `vercel --yes --prod`, `vercel deploy --target production`, `pnpm convex deploy` and `git -C x push --force` match an `allow` rule and no `ask` rule. | `config/claude/settings.json`; worked out from the documented matching rules, not run in Claude Code | 5 | 2 | med | DONE |
| 17 | `implement` and `implement-spec` tell the agent to call `code-review`, which `skillOverrides` hides from Claude. Whether the call is refused is untested. | `config/claude/settings.json:123`, `skills/implement/SKILL.md:15` | 3 | 1 | low | DONE |
| 18 | `unslop` asks to be applied to every user-facing text, and its steps clone and run an unpinned third-party repo. | `skills/unslop/SKILL.md` | 3 | 1 | med | DONE |
| 19 | Vendored Skills have no update script or written process. `web-design-guidelines` and `design-taste-frontend` differ from the Manifest, so an update would drop local edits. | `manifests/agents-skill-lock.json` | 3 | 3 | med | DEFER: decision |
| 20 | `main` cannot be protected: GitHub answers that private repos need a paid plan. | API 403 | 3 | 1 | low | DONE: repo is public, a ruleset protects `main` |
| 21 | `rabota-ot-vkashti` and `cb500x-gear-checklist` are on GitHub but not in `WORKSPACE.md`. Their local folders are unknown here. | repo list | 2 | 1 | low | DEFER: needs input |
| 22 | No uninstall command (Stow has `-D`). | `scripts/` | 1 | 2 | med | DEFER: low value |
| 23 | The Synced Skills are labelled 1.3.1 but differ from that release in 12 of 27 folders. | compared with tag `v1.3.1` of mattpocock/skills | 2 | 1 | low | DONE |
| 24 | In a linked Worktree `doctor.sh` fails on every link, so it cannot check a change before the merge. | `scripts/doctor.sh`; about 100 failures | 2 | 1 | low | DONE |

## SHIP items, in order

A goes first because the others add tests to it. B to E touch separate files and run in parallel. F goes last.

### A. Test runner and CI (11)
- `tests/run.sh` runs every `tests/*.test.sh`, needs only bash, git, jq and python3, uses throwaway `HOME` folders, and exits non-zero if any test fails.
- It covers today's good behaviour: fresh install then doctor passes, a second install changes nothing, a real file is backed up.
- GitHub Actions runs ShellCheck and the tests on pull requests and on `main`, with read-only permissions.
- ShellCheck is clean.

### B. Safe `install.sh` (1, 2, 10, 14)
- With `~/.claude/skills` or `~/.agents/skills` linked into the repo, install leaves the repo untouched, turns the folder into a real one with per-skill links, and doctor passes.
- From a linked Worktree it exits non-zero before changing anything and names the main checkout.
- A foreign symlink is moved to the backup folder and logged.
- `--dry-run` prints what would change and changes nothing. Unknown arguments exit non-zero with usage.
- A second run still changes nothing.

### C. Safe `sync-mattpocock.sh` (3, 4)
- A name clash with a Skill that is not a Synced Skill, a missing folder or `SKILL.md`, a path outside the checkout, a duplicate name, or an empty list each abort with a clear message and leave the repo byte-for-byte unchanged.
- A normal sync, including removal of a skill upstream dropped, gives the same result as before (finding 23 changed the Manifest format later).
- In a linked Worktree it syncs the files, skips install, and says what to run later.

### D. Honest `doctor.sh` (8, 9)
- It fails on missing `name` or `description` frontmatter, invalid Manifest JSON, a Synced Skill that differs from its hash, a Manifest entry with no folder, and a dangling link into this repo.
- The skills summary says PASS only when every skill passed.
- It warns, without failing, when `jq` is missing.
- A healthy install still exits 0 in under a second.

### E. Reliable typecheck hook (5, 6, 7)
- A failing project stays on the list until it passes or three attempts are used up. The last give-up is visible to the user.
- Referenced projects are checked too, whatever files `tsconfig.json` lists itself.
- A timeout is reported as a timeout and does not block. All checks together stay inside the 300 s limit.
- Clean projects still exit 0 silently. A project without `tsc` is named once.

### F. `init-project.sh` and docs (12, 13, 15)
- `--force` backs up what it replaces. The project name reaches `AGENTS.md`, also with `&` in it. `--help` works. Unknown options fail and create nothing.
- README covers syncing, `--dry-run` and tests. `AGENTS.md` asks for the tests. `browser-qa` points only to something available.

**Out of scope for A to F:** `config/claude/settings.json`, `rules/global.md`, `audits/`, `manifests/`, and Synced or Vendored Skills.
