# Workspace Map

Overview of sibling repositories under `~/projects` on WSL2/Linux. `~/projects` itself is **not** a Git repository—each folder inside it is an independent Git repository (under GitHub user `HayGrouve`).

- **`~/projects/agent-home`** — The Home Repo (global rules, skills, hooks, agent docs, settings, and project scaffolding).
- **`~/projects/secrets/`** — Local-only non-git folder for sensitive machine files, one subfolder per project (named after its folder here), plus `convex-backups/`. Loose private files of a project go here, not in a new folder beside the repos. **Never commit, copy into any repo, or print its contents.**
- **`~/projects/<repo>.worktrees/`** (and tool-managed worktrees such as `<repo>/.claude/worktrees/`) — Temporary linked Worktrees for parallel branches or subagents.

---

## The `онова за` Ecosystem

Personal projects published under the **`онова за`** hub (`onovaza.com`).

- **Canonical vocabulary**: [onova-za/GLOSSARY.md](../onova-za/GLOSSARY.md) owns the ecosystem terms (`Проект`, `Рафт`, `Акаунт`, `Вход`, `Изход`, `Изтрий данните`). Do not redefine them here.
- **Canonical published list**: `onova-za/src/content/registry.ts` is the source of truth for which projects appear on `onovaza.com`.
- **Bulgarian copy voice**: Unless a repo's own `GLOSSARY.md` specifies otherwise, Bulgarian UI copy uses informal **"ти"** and concrete everyday nouns.

---

## Project Directory Map (`~/projects`)

> Folder names locally sometimes reflect an app's original working name while the GitHub repo reflects its `онова за` slug. Keep this table updated when adding or retiring repos.

### `онова за` Hub & Published Projects

Projects published in `onova-za/src/content/registry.ts` (regardless of whether their GitHub slug begins with `onova-za-`), plus the hub itself.

| Local Folder | GitHub Repo (`HayGrouve/*`) | Purpose |
|---|---|---|
| `onova-za` | `onova-za` | Project hub & library (`onovaza.com`) |
| `onova-za-smetkata` | `onova-za-smetkata` | Bill splitting (*онова за сметката*) |
| `onova-za-klientite` | `onova-za-klientite` | Phone-first client/job/money tracker for small service businesses (*онова за клиентите*) |
| `dial-in` | `onova-za-kafeto` | Specialty coffee grind-size & brew journal (*онова за кафето*) |
| `imot-browser` | `onova-za-imotite` | imot.bg listing importer & filterable browser (*онова за имотите*) |
| `chef` | `onova-za-kuhnyata` | Kitchen & recipe app (*онова за кухнята*) |
| `camping` | `camping` | Camping checklist (*списък за къмпинг*) |
| `dictum` | `dictum` | Desktop dictation app (*Dictum*) |

### Standalone & Experimental Repos

Client and private projects are listed in `~/projects/agent-home-private/CLIENTS.md`.

| Local Folder | GitHub Repo (`HayGrouve/*`) | Purpose |
|---|---|---|
| `portfolio` | `portfolio` | Earlier portfolio site |
| `ilindenche` | `ilindenche` *(public)* | Website of kindergarten No. 52 „Илинденче“, Sofia (`ilindenche.net`) |
| `soundcap` | *(no GitHub repo yet, local only)* | Windows tray app that levels loud audio and ducks other apps under voice (Rust) |
| *(not cloned)* | `rabota-ot-vkashti` | Daily search for remote work that needs no special skills |
| *(not cloned)* | `cb500x-gear-checklist` | In-shop motorcycle gear checklist: safety standards and features by tier |

### Infrastructure

| Local Folder | GitHub Repo | Purpose |
|---|---|---|
| `agent-home` | `HayGrouve/agent-home` *(public)* | Global AI agent configs, rules, skills, hooks, docs, templates, and this map |
| `agent-home-private` | `HayGrouve/agent-home-private` *(private)* | Audit checklists and the client project map |
