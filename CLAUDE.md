# always-on-agents-labs

Labs for the Fwdays Academy course "Always-on agents". Owner: Andriy (GitHub `apetwin`).
Deadline: 24 December 2026 inclusive. Submission is a clickable link to this repository per lab.

Labs 4 and 5 are marked "завдання на сертифікат" on the course platform. The lecturer also named
lab 2 as required, so labs 2, 4 and 5 are treated as required. Labs 1 and 3 and every "MAX" item
come after the required work.

## Where things are

| Path | What it is |
|---|---|
| `labs/SPEC.md` | The lab tasks and their acceptance criteria. The source of truth for "done". |
| `labs/STATUS.md` | Progress board. Only the lead (main session) writes it. |
| `labs/HUMAN.md` | Things only Andriy can do or decide. Only the lead writes it. |
| `lab1/` … `lab5/` | Per lab: `README.md` (the report), `evidence/`, `patches/`, `src/`. |
| `.work/` | Clones of upstream repos, the kubeconfig, scratch files. Not committed. |
| `scripts/` | `env.sh`, `preflight.sh`, `redact.sh`, `scan-secrets.sh`. |
| `.claude/agents/` | `adviser`, `implementor`, `tester`, `reviewer`. |
| `.claude/skills/factory/` | The `/factory` command that runs the whole loop. |

## Models

| Role | Model | Effort |
|---|---|---|
| Lead (main session) | `opus` | high |
| `adviser`, `reviewer` | `fable` | high |
| `implementor` | `sonnet` | medium |
| `tester` | `opus` | high |

If `fable` is not available on the account, set `model: opus` and `effort: xhigh` in
`.claude/agents/adviser.md` and `.claude/agents/reviewer.md`.

## Rules that hold for every agent and every step

1. **One cluster only.** The only Kubernetes cluster is the local kind cluster that abox creates
   (context `kind-abox`). Every shell command that touches Kubernetes starts with
   `source scripts/env.sh &&`, which pins `KUBECONFIG` to `.work/kubeconfig`, a file that holds
   only that cluster. abox's `make run` adds the `kind-abox` entry to `~/.kube/config` by itself
   (`scripts/setup.sh` sets that path); that is the only permitted touch of that file. Never read
   it, never switch context in it, never run `kubectl` or `helm` against it. Never run `aws`,
   `gcloud`, `az`, `terraform` or `terragrunt`. abox uses OpenTofu (`tofu`), and only through its
   own `make` targets.
2. **Secrets come from environment variables.** Never print a secret value: no `echo $KEY`, no
   `env`, no `printenv`, no `set -x` around commands that use keys, no `kubectl get secret -o yaml`
   or `-o json` into a log. Check presence with `[ -n "${KEY:-}" ]` only. Never write a secret to a
   tracked file. Pipe anything saved as evidence through `bash scripts/redact.sh`.
3. **Upstream repos are read-only.** `triageagent-dev/*`, `den-vasyliev/abox`, `google/ax`,
   `agentexecutor/studio` and `agent-substrate/*` are cloned into `.work/`. Never push to them and
   never open issues or pull requests there. In abox never run `make push` (it tags and pushes a
   release) or `make alwayson-publish` (it pushes an image and a chart to the upstream registry),
   even where the abox README tells a contributor to. A change to upstream code is saved with
   `git format-patch` into `labN/patches/`, with the base commit hash written in the lab report.
4. **Git.** Commit only to `main` of this repository. No force push, no history rewrite. Run
   `bash scripts/scan-secrets.sh` before every commit; a finding blocks the commit.
5. **Evidence is real.** Evidence is captured command output with the command, the UTC time and the
   exit code. It is never typed by hand or edited, except by `scripts/redact.sh`. A criterion
   without an evidence file is not done. If something was not run or failed, the report says so in
   plain words.
6. **The agent under test stays read-only.** MCP servers given to alwayson are read-only
   (`github-mcp-server --read-only`, a read-only `kubernetes-mcp-server` config). The GitHub token
   is a fine-grained read-only token. Keep alwayson's `--model-limit` flags.
7. **No paid or external resources.** No cloud accounts, no GKE codelab resources, no Runway
   avatar, no new sign-ups. Reading documentation is fine.
8. **Stop instead of guessing.** When a secret is missing, when a step would break a rule above, or
   after three failed rounds on one item, the lead writes the question to `labs/HUMAN.md` and moves
   to the next item.

## Report style

Lab reports are written in English, in plain sentences. Each report has: what the task asked,
what was done, how to reproduce it (commands), a criteria table with a link to the evidence file
for each row, what did not work, and what was not attempted. Change the language here if the
mentor needs Ukrainian: `Report language: English`.
