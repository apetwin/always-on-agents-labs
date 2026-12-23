# Always-on agents: labs

Labs for the Fwdays Academy course "Always-on agents".

I will finish these labs for sure, as soon as possible.

Виконаю до 24.12 включно

## Required for the certificate

- [x] [Lab 2](lab2): alwayson from source, and the Substrate image version found through MCP
- [x] [Lab 4](lab4): alwayson's access to its tools fixed, AX and AX Studio, a sample sandbox,
  "cluster report in 5 min"
- [x] [Lab 5](lab5): the Temporal demo, "status in 5 minutes" as a workflow; the table "which
  workflows fit my tasks" waits for Andriy's confirmation

## Other labs

- [x] [Lab 1](lab1): reading note on runtime, harness and workflow, not yet read by Andriy
- [x] [Lab 3](lab3): x-ray as alwayson's shared memory

The links for the course platform are in [SUBMIT.md](SUBMIT.md).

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
