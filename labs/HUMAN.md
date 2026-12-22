# Needs Andriy

Only the lead writes this file. Entries here do not stop the factory unless they say so.

## L2.1 — confirm the scope of the GitHub token
- needed: a look at the settings of `GITHUB_PERSONAL_ACCESS_TOKEN` on GitHub: it should be fine-grained and read-only
- why: rule 6 in `CLAUDE.md` requires it, and no agent can check a token's scope. The GitHub MCP server runs with `--read-only` either way, so nothing is blocked
- then: nothing to run if it is right; otherwise replace the token, restart the Codespace shell and run `/factory`
