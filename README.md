# Always-on agents: labs

Labs for the Fwdays Academy course "Always-on agents".

I will finish these labs for sure, as soon as possible.

Виконаю до 24.12 включно

## Required for the certificate

- [ ] Lab 2
- [ ] Lab 4
- [ ] Lab 5

## How the labs get done

The labs are built by a small agent factory in Claude Code: an adviser plans, an implementor
builds, a tester captures evidence, a reviewer gates each commit. The rules are in
[CLAUDE.md](CLAUDE.md), the tasks and acceptance criteria in [labs/SPEC.md](labs/SPEC.md), the
agents in [.claude/agents](.claude/agents).

```bash
export GEMINI_API_KEY=...                  # never committed
export GITHUB_PERSONAL_ACCESS_TOKEN=...    # fine-grained, read-only
claude --permission-mode auto
# then type:  /factory
```
