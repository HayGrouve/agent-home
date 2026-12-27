# Antigravity Global Config

Antigravity automatically discovers global customizations from `~/.gemini/config/`:

- `~/.gemini/config/GEMINI.md` → symlinked to `rules/global.md`
- `~/.gemini/config/skills/` → symlinked to `skills/`

Per-project customizations are discovered from `AGENTS.md`, `GEMINI.md`, and `.agents/` inside each repository.

Machine-local Antigravity runtime state (e.g., `~/.t3/userdata/providers/antigravity/`) is intentionally not tracked here.
