# Agent Home

The single source of truth for global AI coding agent configuration, shared skills, hooks, and workspace conventions on this machine.

## Language

### Configuration & Harnesses

**Home Repo**:
The version-controlled repository that holds global rules, skills, hooks, agent docs, and portable harness settings.
_Avoid_: dotfiles, config repo, global folder

**Harness**:
An AI coding agent client or runtime that consumes configuration from the Home Repo (such as Claude Code, Antigravity, or T3 Code).
_Avoid_: tool, agent tool, IDE, provider

**Global Rules**:
Always-loaded instructions shared identically across every Harness and every project.
_Avoid_: global prompt, system rules, base CLAUDE.md

**Project Rules**:
Per-repository instructions covering only conventions, architecture, and commands unique to that repository.
_Avoid_: repo prompt, local rules

**Agent Doc**:
A shared operational reference consulted on demand by skills (domain-doc consumption, issue tracker conventions, triage labels). A repository's own Agent Doc overrides the Home Repo default when present.
_Avoid_: meta-doc, agent guide, agent convention

**Runtime State**:
Harness-managed local data such as credentials, sessions, logs, telemetry, and harness-synced caches; never committed to the Home Repo.
_Avoid_: tool files, user state

### Skills

**Skill**:
An on-demand document loaded by a Harness when invoked—procedural steps, reference rules, or a router to other skills.
_Avoid_: prompt, runbook, command, plugin

**Custom Skill**:
A Skill authored and maintained directly in the Home Repo, never touched by upstream sync scripts.
_Avoid_: local skill, private skill

**Synced Skill**:
A Skill mirrored wholesale from an upstream skill suite and overwritten on each sync; changes belong upstream, never locally.
_Avoid_: vendored skill, copied skill

**Vendored Skill**:
A third-party Skill installed from an external repository and tracked in a Manifest for deliberate, per-skill updates.
_Avoid_: synced skill, external plugin

**Manifest**:
A lockfile recording the upstream source, version, and content hash of Synced Skills or Vendored Skills.
_Avoid_: skill lock, registry

### Workspace & Projects

**Workspace Map**:
The inventory of sibling repositories in the user's projects directory, kept separate from domain vocabulary.
_Avoid_: global glossary, repo list

**Project Glossary**:
A repository's own ubiquitous domain language, created lazily when domain terms crystallise.
_Avoid_: domain spec, terminology doc

**Checklist**:
A project's audit record in the private repo `agent-home-private`: its profile, its findings and whether each is open, done or skipped on purpose.
_Avoid_: report, backlog, audit log

**Worktree**:
A temporary linked checkout of a repository used to isolate a parallel branch or subagent run from the main working copy.
_Avoid_: clone, sibling checkout, scratch branch
