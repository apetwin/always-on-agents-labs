# Lab 5: the Temporal demo

Built with the agent factory described in the [root README](../README.md): "I" is the agent that built the item, "the tester" is a second agent that captured the evidence in separate runs or copied it from the builder's captures.

## L5.1: reproduce the demo

### What the task asked

> 1. Спробувати відтворити демо 2. MAX: Реалізувати будь-який Temporal workflow або "status in 5
> minute" 3. Обрати workflow(s) що більше підходить під ваші завдання (дуже цінний досвід)

Demo: <https://github.com/den-vasyliev/abox/tree/feat/temporal-demo>

In English: try to reproduce the demo; optionally implement a Temporal workflow or "status in 5
minutes"; choose the workflows that fit your own tasks. This section is part 1.

### What was done

**The demo ran on Gemini, not on Claude.** The branch sets `durable.model: claude-haiku-5-5`,
reached through Anthropic Workload Identity Federation. The chart passes that value as
`--agent-model` (`alwayson/chart/templates/deployment.yaml:61`), which is the model of the durable
agents: the sub-agents ("spots") and the leader's ADK agent (alwayson `8ee46f37`,
`cmd/alwayson/main.go:133-135`, `internal/durable/options.go:90`). The leader pod's own reflection
pass does not use it: it always calls the Gemini client on `--reflection-model`, `gemini-3.8-flash`
by default (`cmd/alwayson/main.go:557` and `main.go:572`, `internal/config/config.go:120`), so by the source it would
run on Gemini in the branch as shipped too. The Anthropic ids were not available for this run, so my override changed
`durable.model`, and with it the model of the durable agents, to `gemini-3.8-flash`.

**Cluster.** `den-vasyliev/abox`, branch `feat/temporal-demo`, commit
`a5ec87a4d08512b10465d8631edeca0257d24a8b`, started with `make run` in a GitHub Codespace. Flux
follows the artifact `oci://ghcr.io/den-vasyliev/abox/releases-temporal-demo`, revision
`1.10.5@sha256:feb2ab0242dca37b1b7f3f13616f4bcd756e14f7d6827b6bb016bf372ef0d0af`. The alwayson chart
is `0.14.5` with image
`ghcr.io/triageagent-dev/alwayson@sha256:22f536ff1cda47714b0e214278a2f3b513123c21a6e5866e9ac33c2741f7985f`
(built from alwayson commit `8ee46f37`: the binary's own build stamp says so, with
`vcs.modified=false`, [12](evidence/12-claim-checks.txt)). The cluster of lab 4 was destroyed first. The run kept
Docker's data on `/`: I unset `CODESPACES` and `CODESPACE_NAME`, so that abox's
`scripts/docker-tmp.sh` did not restart Docker.

**The override.** No upstream file was changed, so there is no patch file. The change is
configuration in [src/](src):

- [src/flux-overrides.json](src/flux-overrides.json) patches the Flux ResourceSet
  `flux-system/releases`. For the HelmRelease `alwayson` it sets `durable.model:
  gemini-3.8-flash`, `avatar.id: ""` (no Runway video call) and `task.enabled: false` (the chart's
  hook Job would overwrite the Gateway below). A post-renderer gives the leader pod
  `GEMINI_API_KEY` from the Secret `alwayson-gemini`, makes the reference to the missing ConfigMap
  `alwayson-anthropic` optional, adds two `--model-limit` flags, and replaces the spot Task
  template ([src/spot-task-template.yaml](src/spot-task-template.yaml)).
- [src/agent-gateway.yaml](src/agent-gateway.yaml) is the spots' AX Gateway with one added rule,
  which puts the Gemini key on calls to `generativelanguage.googleapis.com`. A spot holds only a
  placeholder.
- [src/gen/make-overrides.py](src/gen/make-overrides.py) generates these three files.

The patch was applied while `make run` was still running, before alwayson was first installed.
**So the failure of the branch as shipped, without the Anthropic ids, was not observed live.** It is
inferred from the sources: `values.yaml` asks for Claude, `deployment.yaml` requires the ConfigMap
`alwayson-anthropic`, and `seed.sh` creates it only when an `ids.env` file exists.

**Investigation on request first.** Before the demo I started one investigation through the README's
API call, to see that a spot works on Gemini. It completed in under three minutes. Its report said
the Temporal pod was passing readiness checks but logged context deadline timeouts on its SQLite
database. I did not check that claim.

**The demo.** `make demo`, then `make demo-fix`. Times are UTC on 23 December 2026.

| Time | What happened |
|---|---|
| 00:18:30 | `make demo`. alwayson logs the Application `demo-web` as `Ready=False` |
| 00:18:32 | alwayson opens issue `iss-3` for `demo-web`; its decision model lowers it from critical to warning |
| 00:19:17 | A reflection pass in the leader pod starts |
| 00:19:26 | It posts a team message that names the image tag as not existing. It takes no action |
| 00:22:48 | A later reflection pass fails: `model cap reached` (tokens per minute) |
| 00:23:58 | The leader starts a reflection workflow, `reflection-1223-002358`, by itself |
| 00:25:38 | That workflow completes and names the invalid image tag on `demo-web` as the cause |
| 00:30:14 | A workflow list, taken more than ten minutes after `make demo`, shows no `rca-auto-` workflow. **I then started the investigation through the API.** `RCAWorkflow` `rca-auto-default-deployment-demo-web`, spot `ao-rca-ec476bc65a` |
| 00:31:05 | The report is ready. A `WatchWorkflow` starts with a 300 s timer |
| 00:32:10 | `make demo-fix` |
| 00:32:17 | The Application is `Ready=True`; alwayson closes `iss-3` |
| 00:36:05 | The watch's timer fires and a spot starts the check |
| 00:36:57 | The spot's answer is in; the watch says `resolved` |
| 00:36:58 | `RCAWorkflow` completes |

**The investigation did not start by itself.** The leader saw the problem and announced it, but
started no root-cause workflow for `demo-web`. In the alwayson source (`8ee46f37`) I found no path
that starts an investigation without the API, an MCP client or the chat, so I do not expect Claude
to change this. I did not test it ([10-rca-start-paths.txt](evidence/10-rca-start-paths.txt)). I
used the API call with `Object: "Deployment/demo-web"`, which gives the workflow the id
`rca-auto-default-deployment-demo-web` (`internal/durable/leader.go:551-554`).

**An upstream claim that did not reproduce:** the leader starting an investigation. alwayson
`README.md:24` at `8ee46f37` says that an RCA starts "on demand (HTTP, chat, voice, MCP), or the
leader's decision". `alwayson/chart/values.yaml:51` ("An investigation started by an issue") and
`internal/durable/leader.go:549-550` ("the leader's own escalation") also speak of one.

**What the leader did by itself.** At 00:23:58 the leader started a reflection workflow by itself.
At 00:25:38 it named the invalid image tag as the cause, before my API call. The team message at
00:19:26 had already said so ([05b-timeline-crosscheck.txt](evidence/05b-timeline-crosscheck.txt)).

**Root-cause result.** "Deployment demo-web fails to become ready because its pod is stuck in
ImagePullBackOff due to the non-existent image nginx:no-such-tag. Update the deployment
specification with a valid container image tag, such as nginx:latest or an intended release
version."

**How the recovery was noticed.** The issue closed without my help; the watch ran because my API
call asked for it. The Application controller's `Ready=True` made alwayson close the issue 7
seconds after `make demo-fix`. The watch workflow confirmed the recovery at its first check, and the
investigation completed. The watch answer says: "Deployment demo-web
has been updated to nginx:1.27 and is now fully available with its pod running and ready. (The
cluster agrees: Deployment/demo-web: 1 of 1 ready, 1 up to date)".

**Workflows.**

| Workflow id | Type | State at 00:46 |
|---|---|---|
| `alwayson-reflection-loop`, `alwayson-reasoning-loop` | `LoopWorkflow` | Running |
| `alwayson-rsi-loop` | `RSIWorkflow` | Running |
| `rca-req-776b1df20bbaa488`, spot `ao-rca-de14e3211c-1` | `RCAWorkflow`, `SpotWorkflow` | Completed (on request) |
| `rca-auto-default-deployment-demo-web`, spot `ao-rca-ec476bc65a-1` | `RCAWorkflow`, `SpotWorkflow` | Completed (the demo) |
| `watch-rca-auto-default-deployment-demo-web`, spot `ao-watch-86e8063eb5-1` | `WatchWorkflow`, `SpotWorkflow` | Completed |
| `reflection-1223-002358`, `reflection-1223-003538`, and their spots | `ReflectionWorkflow`, `SpotWorkflow` | Completed (started by the leader) |
| `reasoning-1223-004358`, spot `ao-reasoning-1ca52ddd99-1` | `ReasoningWorkflow`, `SpotWorkflow` | Completed at 00:45:44 (started by the leader) |

**Secrets in workflow histories.** A spot's Task is created from a template that holds a
ServiceAccount token, and Temporal payloads can be base64, which `scripts/redact.sh` cannot read.
[src/check-history.py](src/check-history.py) decodes the base64 payloads and searches every key and
value of the result as a string, including what a base64 run or a JSON text inside a string holds.
It prints pattern names, counts and event ids, never the matched text, and a payload that it cannot
decode counts as not clean. It found nothing in the histories of the demo's investigation, its watch
and its spot, so the investigation's history is saved with its payloads decoded.
[src/checked.sh](src/checked.sh) runs a command and prints its output only if the same check is
clean. The tester's synthetic test ([03d-checker-test.py](evidence/03d-checker-test.py)) found seven
misses in the version used during the run ([round 1](evidence/03d-checker-test-round1.txt)): a match
at the start of a line could be skipped. I fixed those and checked the histories again
([03e-history-check.txt](evidence/03e-history-check.txt)). The extended test
([round 2](evidence/03d-checker-test.txt)) still finds ten misses: a secret split by a line end
inside wrapped base64, and base64 right after an escaped line end in text output. I left these open:
scan-secrets found no secret in the evidence files. One history, `ao-reflection-bf9aff2960-1`, is
reported as a possible token: the match is 54 characters inside a 2,444-character base64
`thoughtSignature` from Gemini, not a separate token ([12](evidence/12-claim-checks.txt)), and that
history is not saved here. Neither this checker nor scan-secrets has a pattern for tokens without a
fixed prefix; abox makes the ego, Temporal and Matrix tokens as plain hex strings
(`scripts/seed.sh:166,269,292-294`). A review of the hex strings in these files found only hashes,
digests and ids.

**Model use.** About 64 model requests up to 00:39: 26 by the leader's reflection (854 thousand
tokens) and 4 by its decision model, as `/api/usage` reported, plus 34 model calls in the histories
of five spots ([07-model-usage.txt](evidence/07-model-usage.txt)). The reasoning spot that ran later
is not in that number. The leader's log shows no 429. The token cap per minute stopped one reflection pass;
I did not raise it.

**The background loops keep calling the model while the cluster is up.** The leader's counters stood
at the same 30 requests at 00:46, against a daily cap of 2 million tokens for `gemini-3.8-flash`,
but the loops start new passes whenever something changed. To stop them, scale the leader to zero;
Temporal and its histories stay up. I did this at 00:48:54, after the evidence had been read
([11-leader-paused.txt](evidence/11-leader-paused.txt)).

```bash
source scripts/env.sh
kubectl -n alwayson scale deploy/alwayson --replicas=0   # pause
kubectl -n alwayson scale deploy/alwayson --replicas=1   # resume
```

### How to reproduce

Run from the repository root. You need `GEMINI_API_KEY` and `GITHUB_PERSONAL_ACCESS_TOKEN` (a
fine-grained read-only token) in the environment, plus `docker`, `make`, `kind`, `kubectl`, `jq` and
`python3`. These steps worked in this order; the block was not re-run as a whole from a clean clone.

```bash
git clone -b feat/temporal-demo https://github.com/den-vasyliev/abox .work/abox-temporal
git -C .work/abox-temporal checkout a5ec87a4d08512b10465d8631edeca0257d24a8b

# Only if an earlier lab cluster exists (here: the one from lab 4).
env -u KUBECONFIG make -C .work/abox-ax down
rm -f .work/kubeconfig

# Bring up. Run this in one terminal and the next block in a second one, at once.
env -u KUBECONFIG -u MCP_XRAY_TOKEN -u XRAY_ADMIN_TOKEN -u CODESPACES -u CODESPACE_NAME \
  ALWAYSON_IDENTITY="$PWD/.work/secrets/alwayson-identity" make -C .work/abox-temporal run

# Second terminal: patch before Flux installs alwayson.
export PATH="$HOME/.ax/bin:$HOME/.local/bin:$PATH"
until (source scripts/env.sh && kubectl -n flux-system get resourceset releases >/dev/null 2>&1); do sleep 5; done
source scripts/env.sh
# Resource 2 must be "Kustomization releases".
kubectl -n flux-system get resourceset releases -o json \
  | jq -r '.spec.resources | to_entries[] | "\(.key) \(.value.kind) \(.value.metadata.name)"'
kubectl -n flux-system patch resourceset releases --type=json --patch-file lab5/src/flux-overrides.json
until kubectl -n ax-system get deploy ax-server >/dev/null 2>&1; do sleep 10; done
kubectl -n ax-system rollout status deploy/ax-server --timeout=20m
ax --context kind-abox apply -f lab5/src/agent-gateway.yaml

# After make run has ended. It starts a second cloud-provider-kind if one is already
# running; stop only the new one (its pid is in the make run output).
env -u CODESPACES -u CODESPACE_NAME make -C .work/abox-temporal studio
kubectl wait helmrelease --all -A --for=condition=Ready --timeout=20m
bash lab5/src/secret-state.sh

# One investigation on request.
api() { kubectl -n alwayson exec deploy/alwayson -c alwayson -- wget -q -Y off -O - -T 120 "$@"; }
api --header "Content-Type: application/json" \
  --post-data '{"Subject":"Check that the pods in namespace temporal are healthy","Namespace":"temporal"}' \
  http://127.0.0.1:8090/api/durable/rca
api http://127.0.0.1:8090/api/durable/rca/ID     # ID from the answer above

# The demo.
bash lab5/src/demo-snapshot.sh "before make demo"
make -C .work/abox-temporal demo
bash lab5/src/demo-snapshot.sh "after make demo"
bash lab5/src/temporal.sh list
# Only if no rca-auto- workflow has appeared after 10 minutes:
api --header "Content-Type: application/json" \
  --post-data '{"Subject":"Deployment demo-web in namespace default does not become ready","Namespace":"default","Object":"Deployment/demo-web","Watch":true}' \
  http://127.0.0.1:8090/api/durable/rca
ID=rca-auto-default-deployment-demo-web
bash lab5/src/checked.sh bash lab5/src/temporal.sh status $ID
bash lab5/src/checked.sh bash lab5/src/temporal.sh describe $ID
bash lab5/src/temporal.sh events $ID
make -C .work/abox-temporal demo-fix
bash lab5/src/demo-snapshot.sh "after make demo-fix"
# After 7 minutes:
bash lab5/src/checked.sh bash lab5/src/temporal.sh status watch-$ID
# Prints nothing and exits 3 if the check finds something.
bash lab5/src/temporal.sh history $ID | python3 -I lab5/src/check-history.py --decode | bash scripts/redact.sh
```

### Comparison with the demo's description

The lecturer's demo report was not found in the abox or alwayson repositories. The claims below come
from the branch's own files (`.work/abox-temporal` at `a5ec87a4`).

| | Claim, with its source | Result | Evidence |
|---|---|---|---|
| a | `make demo` creates a Deployment that cannot start and its Application (`alwayson/demo/demo-web.yaml:1-2`) | Reproduced | [02](evidence/02-demo-failure.txt) |
| b | The Application controller sets `Ready=False` at once (`demo-web.yaml:2-3`) | Reproduced, in the same second | [02](evidence/02-demo-failure.txt) |
| c | alwayson watches Warning events and keeps issues (`README.md:153`) | Reproduced: `iss-3` after 2 seconds. One save of the issue note to x-ray failed with `already exists` | [02](evidence/02-demo-failure.txt), [05](evidence/05-demo-fix-recovery.txt) |
| d | The leader decides and gives the job to a spot, an AX Task with its own workflow, kept suspended when done (`README.md:174-177`, `alwayson/chart/values.yaml:37`) | Partly. The leader gave reflection and reasoning passes to spots by itself, and finished spot Tasks were suspended. **It did not start an investigation of `demo-web`: I did, through the API.** So this did not reproduce: an RCA that starts by "the leader's decision" (alwayson `README.md:24` at `8ee46f37`; also `values.yaml:51`, `internal/durable/leader.go:549-550`). AX Studio's page was not checked; the Tasks were read with `ax` | [02](evidence/02-demo-failure.txt), [03](evidence/03-temporal-workflows.txt), [04b](evidence/04b-rca-on-request.txt), [05](evidence/05-demo-fix-recovery.txt), [05b](evidence/05b-timeline-crosscheck.txt), [10](evidence/10-rca-start-paths.txt) |
| e | Each investigation has a Matrix room; the team room has reflections and decisions (`README.md:181-183`) | Not reproduced as described: the histories show both investigations using one shared room, `Investigations`, and posting results to `alwayson team`. I did not open the rooms. Writing to a spot in a room was not tested (abox `README.md:183`) | [03c](evidence/03c-rca-history.txt), [05b](evidence/05b-timeline-crosscheck.txt) |
| f | The spot's report is the result of the RCA workflow and is saved to x-ray memory (alwayson `internal/durable/workflows.go:318`) | The result is reproduced. The `Remember` activity completed; I did not read the note back from x-ray | [04](evidence/04-rca-result.txt), [03b](evidence/03b-rca-history-events.txt) |
| g | A watch checks every 5 minutes for up to 30 (`values.yaml:52-53`) | Reproduced for the first check, which resolved it. The 30 minute limit was not reached | [05](evidence/05-demo-fix-recovery.txt) |
| h | `make demo-fix` gives a tag that exists, `Ready` returns, the issue closes by itself (`demo-web.yaml:5`); `Ready` needs 10 stable seconds (`releases/application.yaml:50-52`) | Reproduced, except that no 10 second delay was seen: `Ready=True` has the same second as the container start | [05](evidence/05-demo-fix-recovery.txt) |
| i | Traces with token counts go to ego, which scores them (`values.yaml:62-70`) | Not examined | none |
| j | Reflection, reasoning and self-correction loops run on Temporal (`Makefile:81-95`, `values.yaml:46-50`) | Partly: the three loops run, reflection passes completed, and a reasoning pass completed at 00:45:44. Its result was not examined. Self-correction passes were not examined | [03](evidence/03-temporal-workflows.txt), [05b](evidence/05b-timeline-crosscheck.txt) |
| k | The durable agents (spots and the leader's ADK agent) run on `claude-haiku-5-5` through Workload Identity Federation (`values.yaml:42-45`, `deployment.yaml:61`) | Not reproduced: the Anthropic ids were not available for this run | [01b](evidence/01b-model-gap.txt), [01c](evidence/01c-overrides.txt) |
| l | Video call with a Runway character (`releases/alwayson.yaml:37-40`) | Not attempted: paid external service | none |
| m | A spot that restarts continues from its last finished call (`README.md:177`) | Not tested | none |

### Criteria

| # | Criterion | Evidence |
|---|---|---|
| 1 | The cluster is up on `feat/temporal-demo`; branch, commit and health commands are saved | [01-cluster-branch-health.txt](evidence/01-cluster-branch-health.txt), [01b-model-gap.txt](evidence/01b-model-gap.txt), [01c-overrides.txt](evidence/01c-overrides.txt), [12-claim-checks.txt](evidence/12-claim-checks.txt) (image build commit, free disk) |
| 2 | `make demo` is run and the failure appears in the cluster | [02-demo-failure.txt](evidence/02-demo-failure.txt) |
| 3 | The workflow list shows the demo workflows with their status, and the history of the root-cause workflow is saved | [03-temporal-workflows.txt](evidence/03-temporal-workflows.txt), [03b-rca-history-events.txt](evidence/03b-rca-history-events.txt), [03c-rca-history.txt](evidence/03c-rca-history.txt); the checker's test [03d-checker-test.py](evidence/03d-checker-test.py), [round 1](evidence/03d-checker-test-round1.txt), [round 2](evidence/03d-checker-test.txt), and the histories checked again [03e-history-check.txt](evidence/03e-history-check.txt), [12-claim-checks.txt](evidence/12-claim-checks.txt) (the possible token) |
| 4 | The root-cause result the agents produced is saved as text | [04-rca-result.txt](evidence/04-rca-result.txt), [04b-rca-on-request.txt](evidence/04b-rca-on-request.txt) |
| 5 | `make demo-fix` is run and the system notices the recovery | [05-demo-fix-recovery.txt](evidence/05-demo-fix-recovery.txt), [05b-timeline-crosscheck.txt](evidence/05b-timeline-crosscheck.txt) |
| 6 | The report compares what happened with the demo's description, including every step that did not reproduce | [Comparison](#comparison-with-the-demos-description); negative checks in [06-negative.txt](evidence/06-negative.txt); [07-model-usage.txt](evidence/07-model-usage.txt), [09-secret-scan.txt](evidence/09-secret-scan.txt), [10-rca-start-paths.txt](evidence/10-rca-start-paths.txt), [12-claim-checks.txt](evidence/12-claim-checks.txt) |
| L5.3 | A table of my tasks, the pattern and why (proposed by the factory, confirmed by Andriy) | [L5.3](#l53-which-temporal-workflows-fit-my-tasks), [08-l5.3-draft-check.txt](evidence/08-l5.3-draft-check.txt) (check of the draft), [08b-l5.3-confirmed-check.txt](evidence/08b-l5.3-confirmed-check.txt) (check of the confirmed text) |

### What did not work and limits

- **Claude.** Not available, so the durable agents did not run on the branch's model.
- **No automatic investigation** (see above). One reflection pass in the ten minutes after
  `make demo` failed on alwayson's own token cap.
- **x-ray errors.** Saving one issue note failed with `already exists` (leader log,
  [05](evidence/05-demo-fix-recovery.txt)). The reasoning spot's call to `list_skills` failed because
  no `skills` map is registered ([12](evidence/12-claim-checks.txt)). Neither stopped the demo.
- **The override is outside GitOps.** The ResourceSet patch and the Gateway live only in my
  cluster.
- **Disk.** 5.7 GB was free on `/` with the cluster up ([12](evidence/12-claim-checks.txt)).

### What was not attempted

- `make demo-down`, `make rsi`, `make rsi-approve`, `make ui`, the web pages and the Matrix rooms.
- A second run of the demo.

## L5.2 MAX: "status in 5 minutes"

### What the task asked

> 2. MAX: Реалізувати будь-який Temporal workflow або "status in 5 minute"

In English: implement any Temporal workflow, or "status in 5 minutes".

### What was done

I wrote a small Go program, [src/status5m](src/status5m) (Temporal Go SDK 1.52.0, the cluster's
server is 1.32.3). It runs as a process on the host and reaches the cluster's Temporal through a
port-forward. No image was built, no model is called, and the alwayson leader stays paused.

The request is the command `status5m start`. `StatusWorkflow` takes the server's start time as the
request time and sleeps on a durable timer until five minutes after it. Then the activity
`CollectStatus` reads the nodes and the pods, and `DeliverStatus` delivers: it writes the file
`<out>/<workflow id>.txt`, and the status is also the workflow result. The delivery is a file and a
result, not a chat message.

**Times.** The request time is the server's `WorkflowExecutionStarted` event, and the delivery time
is the completed `DeliverStatus` activity. Both come from Temporal's history, read through
[src/checked.sh](src/checked.sh). [src/status5m/live.sh](src/status5m/live.sh) runs three live
cases: a plain run, a run in which the worker is stopped and started again during the wait, and a
run in which no worker is up when the timer fires. In the third case the timer still fires on the
server, and the status comes only when a worker is back within one hour after the due time; after
that Temporal ends the run and no status comes. The end of the run after that hour was not tested; the late delivery was ([24-live-down-at-due.txt](evidence/24-live-down-at-due.txt)). The `WorkflowTaskTimedOut` event in that
run is the server giving up on the stopped worker's own queue (sticky execution) before it offers
the task on the shared one.

In the tester's runs the status was delivered 5m0.13s
([plain](evidence/22-live-plain.txt)), 5m0.14s ([worker restarted](evidence/23-live-restart.txt)) and
6m30.45s ([no worker until 90 s after the due time](evidence/24-live-down-at-due.txt)) after the
request.

**Design patterns**, with the names of <https://docs.temporal.io/design-patterns/> where one exists:

- A durable timer in the workflow (`workflow.Sleep`). The catalogue's "Delayed Start" solves the
  same need with a start delay; I chose the timer so that the workflow answers the `state` query
  during the wait.
- Every side effect is in an activity, with "Activity Dependency Injection": the `Activities` struct
  holds the Kubernetes client, the output folder and the clock.
- "Fixed Count of Retries": 5 attempts.
- "Non-Retryable Errors": Forbidden and Unauthorized become `AccessDenied`.
- A query handler for the state, and an idempotent delivery (one file per workflow id, written with
  a rename). The catalogue has no entry for these two.

[27-pattern-names.txt](evidence/27-pattern-names.txt) checks that the four quoted names are in
Temporal's list and that the list has no entry for a query handler or an idempotent delivery.

Determinism of the workflow code is checked by `workflowcheck` and by replaying the recorded history
(`status5m replay`).

**Credentials.** The host worker uses the pinned kind kubeconfig and impersonates a new
ServiceAccount `lab5/status5m` that may only get and list nodes and pods
([src/status5m/rbac.yaml](src/status5m/rbac.yaml)). The API server applies that account's rights to
every call of the worker, which guards against mistakes in the code; the process still holds admin
credentials, so this is not a security boundary.

### How to reproduce

Run from the repository root, with the cluster of L5.1 up and Go installed.

```bash
(cd lab5/src/status5m && go vet ./... && go test -count=1 -v ./...)
bash lab5/src/status5m/prove-timer.sh
(cd lab5/src/status5m && go run go.temporal.io/sdk/contrib/tools/workflowcheck@v0.7.0 ./...)
mkdir -p .work/bin && (cd lab5/src/status5m && go build -o ../../../.work/bin/status5m ./cmd/status5m)

source scripts/env.sh
kubectl apply -f lab5/src/status5m/rbac.yaml
bash lab5/src/status5m/pf.sh 17233 &            # stop it afterwards with kill and its pid
bash lab5/src/status5m/live.sh plain            # about 6 minutes
bash lab5/src/status5m/live.sh restart          # about 6 minutes
bash lab5/src/status5m/live.sh down-at-due      # about 8 minutes
```

Run the three cases one after another: they share one task queue.

### Criteria

| # | Criterion | Evidence |
|---|---|---|
| 1 | A request starts a workflow that waits five minutes on a durable timer, then an activity collects the cluster status and delivers it | [22-live-plain.txt](evidence/22-live-plain.txt); a pod that cannot start shows up in the status: [26-extra-checks.txt](evidence/26-extra-checks.txt) |
| 2 | Workflow code is deterministic; every side effect is an activity | [20c-workflowcheck.txt](evidence/20c-workflowcheck.txt), [22-live-plain.txt](evidence/22-live-plain.txt) (replay), [src/status5m/workflow.go](src/status5m/workflow.go) |
| 3 | A time-skipping test passes and would fail without the timer | [20-unit-tests.txt](evidence/20-unit-tests.txt), [20b-timer-proof.txt](evidence/20b-timer-proof.txt) |
| 4 | Live run: request and delivery are about five minutes apart | [22-live-plain.txt](evidence/22-live-plain.txt), [25-history-crosscheck.txt](evidence/25-history-crosscheck.txt) |
| 5 | The worker is restarted during the wait, and the status still arrives on time | [23-live-restart.txt](evidence/23-live-restart.txt); [24-live-down-at-due.txt](evidence/24-live-down-at-due.txt) shows the limit: with no worker at the due time the status is late. It comes only if a worker is back within one hour after the due time; after that Temporal ends the run and no status comes. This was not tested |
| 6 | The report names the Temporal design patterns used | "Design patterns" above |
| 7 | Code is in `lab5/src/` | [src/status5m](src/status5m) |
| extra | The worker's account can only read nodes and pods | [21-rbac.txt](evidence/21-rbac.txt), [26-extra-checks.txt](evidence/26-extra-checks.txt) |

### What did not work and limits

- With no worker up at the due time the status is late by the outage. A worker has to run for the
  delivery to happen, and it has to be back within one hour after the due time (the workflow's
  execution timeout is the wait plus one hour); after that Temporal ends the run and no status comes.
  The end of the run after that hour was not tested; the late delivery was ([24-live-down-at-due.txt](evidence/24-live-down-at-due.txt)).
- The histories are in the database of a Temporal dev server (`temporal server start-dev`) on a
  volume in the lab cluster. They are lost with the cluster.
- The port-forward is kept up by a loop in [src/status5m/pf.sh](src/status5m/pf.sh). It recovered
  by itself in one test: the tester stopped its kubectl during a 25-second wait, and the status
  arrived on time ([26-extra-checks.txt](evidence/26-extra-checks.txt)).
- `start` with the id of a run that is still going joins that run, but prints a new `sent_at` and
  `due_about`; the ids of the three live cases are made from the time, so this did not happen.

### What was not attempted

- A request or a delivery through chat, and a worker running as a pod in the cluster.
- A restart of the Temporal server during the wait.
- A failed delivery that is retried and then succeeds. A refused read and a refused delivery (bad
  workflow id) were shown live by the tester ([26-extra-checks.txt](evidence/26-extra-checks.txt)).
- A hard kill of the worker: `live.sh` stops it with a normal `kill`, so it can end cleanly.

## L5.3 Which Temporal workflows fit my tasks

> The tasks are Andriy's own, named on 23 December 2026. The lab factory proposed the patterns from
> the Temporal design-pattern list (<https://docs.temporal.io/design-patterns/>; the page of each
> pattern named here was read on 23 December 2026), and Andriy confirmed the table without changes
> on the same day. In this section "my" means Andriy.

| My task | Pattern (name as on the Temporal page) | Why |
|---|---|---|
| Check again and again for failed builds and alerts | Polling External Services, with Event Accumulator | The state lives outside Temporal, so a source that cannot call back is checked at an interval. A burst of alerts about one cause is collected, de-duplicated and handled once. |
| Check costs again and again | Polling External Services, with Continue-As-New | One workflow left running for months would grow its history without limit, so it continues in a fresh run after each period. It reports only above a set limit. |
| Watch for certificates about to expire | Entity Workflow, with Updatable Timer | One long-lived workflow per certificate sleeps until some days before the expiry date. A renewal arrives as a signal and moves the timer. |
| Wait for a review or someone's reply, and then act on it | Approval (its variant with escalation), with Updatable Timer | The workflow waits for a signal with a deadline. The reply continues the work; a missed deadline sends a reminder or passes the request on, and starts a new wait; the deadline can be moved by another signal. |
| Daily check for new vulnerabilities that can affect my services | Child Workflows, with Downstream Rate Limiting | One child per service has its own history and failure, so the parent can go on with the rest when one fails. The vulnerability sources have request limits, and a dedicated task queue caps the rate. |
| Prepare hot vulnerability fixes, but never apply one without my approval | Approval | The workflow blocks until my decision arrives as a signal, with no apply step before it, and no decision in time counts as no. The agent's own credentials should also be unable to apply a fix, so that the rule does not rest on the workflow code alone. |

The daily start, and the regular start of the build and cost checks, could be a Temporal Schedule
(<https://docs.temporal.io/schedule>), which is a product feature and not an entry of the pattern
list. A Schedule starts a fresh run each time, so Continue-As-New is needed only where one workflow
is left running instead.

**Where to start (the factory's proposal):** the last two rows as one chain, from the daily check to
a prepared fix to my approval. Together they cover the regular work and the one step that must stay
with a person. Of this, the repository shows only the durable timer and the worker restart, in L5.2:
its live run with a restart during the wait still delivered five minutes after the request
([23-live-restart.txt](evidence/23-live-restart.txt)). Nothing here implements the vulnerability
check or the approval.
