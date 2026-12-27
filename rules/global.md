# Global agent instructions

## Default stack
Next.js or TanStack Start · shadcn/ui · Clerk · Convex · Vercel. Package manager: pnpm (unless the project's lockfile says otherwise). WSL2/Linux.

## Home repo & shared context
Your global configuration, skills, hooks, agent docs, and workspace map live in `~/projects/agent-home`:
- **Workspace map**: `~/projects/agent-home/WORKSPACE.md` — read when working across repos, adding a new project, or locating sibling repos in `~/projects`.
- **Per-repo domain glossary**: each project keeps its own `GLOSSARY.md` (and `AGENTS.md`) at its repo root, created lazily. Read those before exploring or naming domain concepts (see `~/projects/agent-home/docs/agents/domain.md`).
- **Agent docs (defaults)**: `~/projects/agent-home/docs/agents/` (`domain.md`, `issue-tracker.md`, `triage-labels.md`). A repo's own `docs/agents/<file>` overrides the global default when present.

## Use the CLIs — don't ask me to click in dashboards
- **Vercel**: `vercel` (link, env pull/add, logs, inspect, preview deploys). Production deploys (`--prod`, promote, rollback) need my confirmation.
- **Convex**: `npx convex dev --once` to push & typecheck, `npx convex run`, `npx convex logs`, `npx convex env`, `npx convex data`. `npx convex deploy` needs my confirmation.
- **Clerk**: `clerk` (`init -y`, `env pull`, `config pull/patch`, `api`, `users`, `impersonate`, `doctor`). `clerk deploy` needs my confirmation.
- **shadcn**: `npx shadcn@latest add <component>` — never hand-write components that exist in the registry.
- **TanStack**: `npx @tanstack/cli` (`search-docs ... --json`, `add`).
- **GitHub**: `gh` for PRs, issues, CI logs (`gh run view --log-failed`).
- Prefer `--json` output and pipe through `jq` when a CLI supports it.

## Workflow
1. Work on a branch, never commit directly to `main`.
2. After changes: typecheck/lint must pass (a Stop hook runs `tsc` automatically on edited TS projects).
3. **Verify UI changes in a real browser** with `agent-browser` (`agent-browser open <url>`, `snapshot -i`, `click @ref`, `screenshot`) before saying a task is done. First time in a session, run `agent-browser skills get core` for usage. For Clerk-protected pages, sign in with `clerk impersonate` or a Clerk test user.
4. Open a PR with `gh pr create`; check the Vercel preview URL and CI status. Once CI and the Vercel preview are green you may merge it yourself (`gh pr merge --merge`) without asking — branch protection on `main` refuses red PRs. Never use `--admin` to bypass checks.
   - Don't pass `--delete-branch`: repos auto-delete merged head branches, which keeps stacked PRs open and retargets them. If a PR is stacked on the branch you're merging, check it was retargeted afterwards.
   - Merging to `main` deploys to production (Vercel). Check the prod deploy after merging.
5. Report honestly: what was verified, what wasn't.
6. Git safety, so unattended work never needs an approval or loses work:
   - Sync a branch with `git switch <b> && git merge --ff-only origin/<b>` (or `git pull --ff-only`), never `git reset --hard`. If fast-forward fails, stop and look; don't discard.
   - Rewriting a pushed PR branch: `git push --force-with-lease`, never plain `--force`. Never force-push `main`.
   - Chain dependent steps with `&&`, not `;`, and don't pipe a step whose failure matters into `tail`/`head` (the pipe hides the exit code). A failed merge or deploy must stop everything after it.
   - **Worktree hygiene**: never create ad-hoc sibling worktrees in `~/projects/` (such as `../<repo>-*`). Prefer tool-managed worktrees (or `~/projects/<repo>.worktrees/<name>` if manual). When your work is merged or abandoned, remove any worktree you created (`git worktree remove <path>`) and delete its merged local branch (`git branch -d <branch>`).

## Secrets
Never print secrets or commit `.env*` files. Use `vercel env pull` / `clerk env pull` / `npx convex env` instead of copying keys by hand.
