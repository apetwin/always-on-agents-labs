# Lab 2: an always-on agent in my own environment

Part 1 (the agent runs in my environment) is described below. Part 2 (Kubernetes and GitHub MCP
and the image version task) is still to come.

## Part 1: the agent runs in my environment

### What the task asked

> Налаштувати власне середовище і побудувати агента за допомогою промптів, скілів
> (https://github.com/triageagent-dev/alwayson/blob/main/skills/build-always-on-agent/SKILL.md)
> або запустити з готового репо https://github.com/triageagent-dev/alwayson

In English: set up your own environment and either build the agent with prompts and skills, or
start it from the ready repository.

### Route taken: the ready repository

I started alwayson from the ready repository, `triageagent-dev/alwayson` at commit
`62aaf8a03bf51bdeebd91e55744934779d35d4ca`. I built it from source, unmodified, with abox's
image recipe (`make alwayson-image`)
([02b-image-provenance.txt](evidence/02b-image-provenance.txt)).

Why this route:

- The task allows it.
- The build skill recreates the agent from prompts in 15 numbered sections. That does not fit the
  time I have before the course deadline, with other labs still open.

I run it inside the cluster, not as a local binary. The image bundles both stdio MCP servers at
pinned versions, the pod uses a read-only ServiceAccount, and the chat is reachable through a
port-forward. The ServiceAccount's permissions are checked in
[04d-negative-readonly-and-api.txt](evidence/04d-negative-readonly-and-api.txt). In that file one
API block is a false start by the tester (it reused a leftover port-forward and ended with exit 1);
the correct run is appended below it.

### What was done

**Environment.** The cluster is the local kind cluster from `den-vasyliev/abox`, branch
`kagent-1.0`, commit `b29cb3beda905af1594107a5eadd5c197cf3ea29`, started with `make run`. Flux in
that cluster does not follow the branch head. It follows the published artifact
`ghcr.io/den-vasyliev/abox/releases-kagent-1.0:1.0.1`.

As shipped, the environment did not come up fully (see "What did not work"). I overrode the `ego`
chart version to `0.9.3` through the Flux ResourceSet `flux-system/releases`
([src/ego-chart-version.json](src/ego-chart-version.json)). This is an override on my local
cluster, not a change to abox. After it, all HelmReleases were Ready, the `ego` pod was Running
and the `releases` Kustomization was Ready. It was still Ready about five minutes after the override
([01-abox-health.txt](evidence/01-abox-health.txt)).

**x-ray memory.** x-ray runs in token mode, so alwayson needs a tenant and an agent token. I
created both with two admin MCP calls (`tenant_create` and `agent_create`) for tenant and agent
`alwayson`
([04e-tenant-and-agent-create.txt](evidence/04e-tenant-and-agent-create.txt), a copy of the work
logs with no command or exit lines). The tokens are stored outside git in `.work/secrets/` and are never printed. A call to
the tenant endpoint without a token returned HTTP 401
([04b-negative-xray-no-token.txt](evidence/04b-negative-xray-no-token.txt)).

**Deployment.** abox's own Deployment is applied through an overlay in
[src/alwayson](src/alwayson). The overlay changes two things:

- The argument list ([deployment-args.yaml](src/alwayson/deployment-args.yaml)). It adds the
  `--model-limit` caps, which abox's arguments do not have. It names the GitHub server `github`
  instead of `gh`. It passes the x-ray token as an explicit header, taken from a Kubernetes
  Secret. It sets `--log-level=debug`.
- The image tag. abox's image has no CA certificates, so
  [Dockerfile.ca](src/alwayson/Dockerfile.ca) adds the bundle as one extra layer.

**Result.** The start log showed the MCP servers `xray`, `k8s` and `github` connected, the event
pipeline with `xrayConnected: true`, and `event cache synced, watching events.k8s.io/v1`. One chat
question ("Which pods in this cluster are not Ready or have restarted?") was answered after a
`k8s_pods_list` tool call. The pods and restart counts in the answer matched `kubectl get pods -A`
([03b-chat-vs-kubectl.txt](evidence/03b-chat-vs-kubectl.txt)).
The model was `gemini-3-flash-preview`, the default chat model of this alwayson version. alwayson
watches events, but it has not analysed any into an issue: the Warning events that existed at start
were dropped as noise (see "What did not work").

### How to reproduce

I ran this in a GitHub Codespace. Plan for about 4 CPUs and 16 GB of memory. You need Docker,
`git`, `make`, `kubectl`, `curl`, `jq` and `openssl` (abox's `scripts/seed.sh` checks for
`kubectl`, `jq`, `openssl` and `curl`).

Run from the repository root. You also need two environment variables that you supply:
`GEMINI_API_KEY`, and `GITHUB_PERSONAL_ACCESS_TOKEN`, for which you should use a fine-grained
read-only token. This repository only shows that the GitHub MCP server is started with
`--read-only`; the permissions of the token itself were not checked.

`sudo` is needed if `kind` is not installed; passwordless `sudo` is needed for the egress fix,
which is otherwise skipped with a warning.

The helper scripts `src/xray-mcp.sh` and `src/chat.sh` refuse to run when their local port is
already in use, so a token is not sent to another process
([04f-port-guard.txt](evidence/04f-port-guard.txt)).

These are the steps that worked, but the block was not re-run as a whole from a clean machine. In
my run the `ego` override was applied after the first image build, not right after `make run`.

```bash
# Clones and pinned commits
git clone --depth 1 -b kagent-1.0 https://github.com/den-vasyliev/abox .work/abox
git clone --depth 1 -b main https://github.com/triageagent-dev/alwayson .work/alwayson
git -C .work/abox rev-parse HEAD       # b29cb3beda905af1594107a5eadd5c197cf3ea29
git -C .work/alwayson rev-parse HEAD   # 62aaf8a03bf51bdeebd91e55744934779d35d4ca
# If a branch has moved: git -C .work/<repo> fetch --depth 1 origin <commit>, then checkout it.

# Cluster. make run adds the kind-abox entry to ~/.kube/config itself.
env -u KUBECONFIG make -C .work/abox run
source scripts/env.sh && kubectl get nodes

# ego override. Index 2 is the "releases" Kustomization; check it first.
source scripts/env.sh && kubectl -n flux-system get resourceset releases -o json \
  | jq -r '.spec.resources | to_entries[] | "\(.key) \(.value.kind) \(.value.metadata.name)"'
source scripts/env.sh && kubectl -n flux-system patch resourceset releases --type=json \
  --patch-file lab2/src/ego-chart-version.json
source scripts/env.sh && kubectl -n flux-system wait kustomization/releases \
  --for=condition=Ready --timeout=9m && kubectl get helmrelease -A

# Health commands from the abox README
source scripts/env.sh && kubectl get gateway,httproute -A
source scripts/env.sh && kubectl get pods -n ate-system
source scripts/env.sh && kubectl get workerpools,harnesses -n kagent
source scripts/env.sh && kubectl get pods -n ego
source scripts/env.sh && kubectl get pods -n xray
source scripts/env.sh && kubectl get svc -n agentgateway-system

# x-ray tenant, agent and tokens
source scripts/env.sh && kubectl -n xray rollout status deploy/xray --timeout=5m
source scripts/env.sh && bash lab2/src/save-admin-token.sh
source scripts/env.sh && bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/xray-admin.token \
  tools/call '{"name":"tenant_create","arguments":{"tenant":"alwayson","name":"alwayson agent memory"}}'
source scripts/env.sh && bash lab2/src/xray-mcp.sh --save-token .work/secrets/mcp-xray.token \
  /mcp/admin .work/secrets/xray-admin.token \
  tools/call '{"name":"agent_create","arguments":{"agent":"alwayson","tenants":"alwayson"}}'
source scripts/env.sh && source lab2/src/load-tokens.sh && make -C .work/abox seed

# Image and deployment (do not use "make alwayson": it applies arguments without caps)
source scripts/env.sh && make -C .work/abox alwayson-image ALWAYSON_SRC=../alwayson
docker build -t alwayson-incluster:dev-ca - < lab2/src/alwayson/Dockerfile.ca
source scripts/env.sh && kind load docker-image alwayson-incluster:dev-ca --name abox
source scripts/env.sh && kubectl apply -k lab2/src/alwayson \
  && kubectl -n alwayson rollout status deploy/alwayson --timeout=3m

# Start log and chat
source scripts/env.sh && kubectl -n alwayson logs deploy/alwayson \
  | grep -E 'connected to cluster|mcp server connect|event pipeline|watching events.k8s.io/v1|web UI enabled|mcp server listening' \
  | bash scripts/redact.sh
source scripts/env.sh && bash lab2/src/chat.sh \
  "Which pods in this cluster are not Ready or have restarted? Check with a tool and name the namespace and pod." \
  | bash scripts/redact.sh
```

### Criteria

| # | Criterion | Evidence |
|---|---|---|
| 1 | The environment is up: the health commands from the abox README succeed | [01-abox-health.txt](evidence/01-abox-health.txt). This holds with my local `ego` override. abox as shipped does not meet it ([01b-ego-before-override.txt](evidence/01b-ego-before-override.txt), [04c-ego-chart-tags.txt](evidence/04c-ego-chart-tags.txt)) |
| 2 | alwayson is built from source or started from the ready repo, and its start log shows it watching cluster events and connected to x-ray memory | [02-alwayson-start-log.txt](evidence/02-alwayson-start-log.txt), [02b-image-provenance.txt](evidence/02b-image-provenance.txt), [02c-events-dropped-as-noise.txt](evidence/02c-events-dropped-as-noise.txt) (limitation: no event analysed into an issue), [04e-tenant-and-agent-create.txt](evidence/04e-tenant-and-agent-create.txt) (a copy of the work logs with no command or exit lines). In 02 one block about live events is a false start by the tester (it printed nothing); the correct run is appended below it |
| 3 | The UI or API answers: one chat question about the cluster gets an answer that uses a tool | [03-chat-cluster-question.txt](evidence/03-chat-cluster-question.txt), [03b-chat-vs-kubectl.txt](evidence/03b-chat-vs-kubectl.txt), [03c-chat-log-and-usage.txt](evidence/03c-chat-log-and-usage.txt), [03d-chat-first-attempt-tls.txt](evidence/03d-chat-first-attempt-tls.txt) (the failed first attempt) |
| 4 | The report states which route was taken and why | [Route taken](#route-taken-the-ready-repository), supported by [04-route-and-args.txt](evidence/04-route-and-args.txt) |

### What did not work

**No event has been analysed into an issue.** alwayson receives the cluster's Warning events, but
every analyzer result in the pod log was `service not found, dropping as noise` (47 of 47, counted
at 21:31 UTC on 2026-12-22). All 47 fall in the first seconds after start (21:23:14 to 21:23:20
UTC), so they are the backlog of Warning events that already existed. No Warning has been analysed
since, so "47 of 47" does not describe continuous operation. The cause is that the new x-ray tenant
holds no `trial-triage-services` service map, which `--xray-map` points to. What was seen:

- `get_graph_stats` reported only `mem.alwayson`, also when asked for `trial-triage-services` by
  name. It held one node, a usage note, at that time.
- A `search_graph` call that asked for map `trial-triage-services` was routed to `mem.alwayson`.
- `FindService` (`internal/xray/client.go`) asks x-ray for `kind=service` nodes. The tenant holds
  none, so all 154 searches returned 0 hits, `FindService` returned nothing, and the analyzer
  dropped the event (`internal/analyzer/analyzer.go`).

The output is in [02c-events-dropped-as-noise.txt](evidence/02c-events-dropped-as-noise.txt).
Loading a `trial-triage-services` map was not tried, and it may not be enough: the dropped events
concern platform pods such as `kube-scheduler` and `atenet-router`, which that map may not contain
either. Issues, severity decisions and the service graph were not exercised.

**The pinned `ego` chart is not in the registry.** abox pins
`ghcr.io/triageagent-dev/charts/ego:0.8.3` (`releases/ego.yaml`, also in the published artifact).
The HelmRelease stayed not Ready with this error
([01b-ego-before-override.txt](evidence/01b-ego-before-override.txt)):

```
HelmChart 'flux-system/ego-ego' is not ready: chart pull error: failed to download chart for
remote reference: failed to get 'oci://ghcr.io/triageagent-dev/charts/ego:0.8.3': failed to
perform "FetchReference" on source: ghcr.io/triageagent-dev/charts/ego:0.8.3: not found
```

On 2026-12-22 the registry listed versions from `0.9.3` to `0.10.14` and no `0.8.x`
([04c-ego-chart-tags.txt](evidence/04c-ego-chart-tags.txt)). Before the fix,
[01-abox-health.txt](evidence/01-abox-health.txt) shows `HealthCheckFailed` on the `releases` Kustomization from 21:11
to 21:21 UTC, and the `ego` pod there is far younger than its HelmRelease. The override to `0.9.3`
(the lowest listed version) is described above. I only checked that ego starts, not that its
functions work.

**The image from abox's recipe cannot verify TLS.** `alwayson/image/Dockerfile` in abox ends on
`busybox:1.37-musl`, which has no CA bundle. The first chat question failed with this error
([03d-chat-first-attempt-tls.txt](evidence/03d-chat-first-attempt-tls.txt); this capture has no exit line):

```
model error: ... tls: failed to verify certificate: x509: certificate signed by unknown authority
```

The extra layer in `Dockerfile.ca` fixed it. The bundle is copied from the
`github-mcp-server:v2.3.0` image that abox's recipe already uses.

**Prompts are missing from the new x-ray tenant.** alwayson logs that
`prompt:chat-system-prompt` and `prompt:reflection-system-prompt` are not in x-ray memory. Chat
uses its built-in prompt ([03c-chat-log-and-usage.txt](evidence/03c-chat-log-and-usage.txt)). I saw `reflection pass failed`
once ([02-alwayson-start-log.txt](evidence/02-alwayson-start-log.txt)). I did not add the prompts.

**Other observations.** `agentgateway`, `kube-controller-manager` and `kube-scheduler` restarted
twice each in the first minutes and were then Running
([03b-chat-vs-kubectl.txt](evidence/03b-chat-vs-kubectl.txt)).

### What was not attempted

- The skill or prompt route.
- The kagent agents: I did not set `OPENAI_API_KEY`.
- The web UI in a browser and voice. The chat was tested through the API.
- A GitHub tool call. The server connected and listed its tools, but the question did not need it.
- Running alwayson as an Agent Substrate actor (`make alwayson-actor`).

## Part 2: Kubernetes and GitHub MCP, and the image version task

Still to come.
