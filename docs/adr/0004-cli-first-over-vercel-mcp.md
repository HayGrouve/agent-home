# Prefer CLIs over the Vercel MCP server

We disable `vercel@claude-plugins-official` and explicitly deny mutating and high-noise Vercel MCP tools in `config/claude/settings.json`, using the `vercel`, `clerk`, `convex`, and `gh` CLIs instead. CLI calls carry zero persistent tool-schema context load, support `--json | jq` filtering, and align cleanly with our `permissions.ask` guardrails on production deploys.
