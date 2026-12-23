# Lab 2: an always-on agent in my own environment

Built with the agent factory described in the [root README](../README.md): "I" is the agent that built the item, "the tester" is a second agent that captured the evidence in separate runs or copied it from the builder's captures.

Part 1 is about running the agent in my environment. Part 2 is about the Kubernetes and GitHub
MCP servers and the image version task. Part 2 rebuilds alwayson with a small patch, so the image
described in part 1 is not the one running now.

## Part 1: the agent runs in my environment

### What the task asked

> Налаштувати власне середовище і побудувати агента за допомогою промптів, скілів
> (https://github.com/triageagent-dev/alwayson/blob/main/skills/build-always-on-agent/SKILL.md)
> або запустити з готового репо https://github.com/triageagent-dev/alwayson

In English: set up your own environment and either build the agent with prompts and skills, or
start it from the ready repository.

### Route taken: the ready repository

I started alwayson from the ready repository, `triageagent-dev/alwayson` at commit
`62aaf8a03bf51bdeebd91e55744934779d35d4ca`. For part 1 I built it from source, unmodified, with abox's
image recipe (`make alwayson-image`)
([02b-image-provenance.txt](evidence/02b-image-provenance.txt)). Part 2 rebuilds it from the same
commit with one patch.

Why this route:

- The task allows it.
- The build skill recreates the agent from prompts in 15 numbered sections. That does not fit the
  time there is before the course deadline, with other labs still open.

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
[src/alwayson](src/alwayson). In part 1 the overlay changed two things:

- The argument list ([deployment-args.yaml](src/alwayson/deployment-args.yaml)). It adds the
  `--model-limit` caps, which abox's arguments do not have. It names the GitHub server `github`
  instead of `gh`. It passes the x-ray token as an explicit header, taken from a Kubernetes
  Secret. It sets `--log-level=debug`.
- The image tag. abox's image has no CA certificates, so
  [Dockerfile.ca](src/alwayson/Dockerfile.ca) adds the bundle as one extra layer.

Part 2 adds one argument, `--github-allow-owners`, to the same list.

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
`git`, `make`, `kubectl`, `curl`, `jq`, `openssl` and Go (for `go test`) (abox's `scripts/seed.sh`
checks for `kubectl`, `jq`, `openssl` and `curl`). `git am` needs a git name and e-mail configured.

Run from the repository root. You also need two environment variables that you supply:
`GEMINI_API_KEY`, and `GITHUB_PERSONAL_ACCESS_TOKEN`, for which you should use a fine-grained
read-only token. Andriy checked in the GitHub settings that the token used here is fine-grained, with
read-only access to public repositories; no evidence file shows this. This repository shows that the GitHub MCP
server is started with `--read-only`.

`sudo` is needed if `kind` is not installed; passwordless `sudo` is needed for the egress fix,
which is otherwise skipped with a warning.

The helper scripts `src/xray-mcp.sh` and `src/chat.sh` refuse to run when their local port is
already in use, so a token is not sent to another process
([04f-port-guard.txt](evidence/04f-port-guard.txt)). `chat.sh` was edited (port guard) after
`03-chat-cluster-question.txt` was captured, and its first normal run since then is in
[06b-chat-image-version-first-run.txt](evidence/06b-chat-image-version-first-run.txt).

The overlay now passes a flag that only the patched alwayson knows, so the block below applies the
patch from part 2 before the image build. Without it the binary exits on an unknown flag.

These are the steps that worked, but the block was not re-run as a whole from a clean machine. In
my run the `ego` override was applied after the first image build, not right after `make run`.

```bash
# Clones and pinned commits
git clone --depth 1 -b kagent-1.0 https://github.com/den-vasyliev/abox .work/abox
git clone --depth 1 -b main https://github.com/triageagent-dev/alwayson .work/alwayson
git -C .work/abox rev-parse HEAD       # b29cb3beda905af1594107a5eadd5c197cf3ea29
git -C .work/alwayson rev-parse HEAD   # 62aaf8a03bf51bdeebd91e55744934779d35d4ca
# If a branch has moved: git -C .work/<repo> fetch --depth 1 origin <commit>, then checkout it.

# Part 2 patch, on a local branch of the clone
git -C .work/alwayson checkout -b lab2
git -C .work/alwayson am "$PWD"/lab2/patches/0001-*.patch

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
  Part 2 makes GitHub calls.
- Running alwayson as an Agent Substrate actor (`make alwayson-actor`).

## Part 2: Kubernetes and GitHub MCP, and the image version task

### What the task asked

> Додати mcp k8s/gh та таки завершити igi-завдання з пошуком коректної версії образу substrate atecontroller.

In English: add the Kubernetes and GitHub MCP servers, and finish the task from lecture 2 of
finding the correct image version of the Substrate ate controller.

### What "add MCP" meant on this route

I did not install the servers separately. abox's alwayson image already bundles
`kubernetes-mcp-server` and `github-mcp-server` (v2.3.0), and alwayson starts them over stdio. The
configuration used is in `src/`:

- [deployment-args.yaml](src/alwayson/deployment-args.yaml) declares the two servers, under the
  names `k8s` and `github`, and starts the GitHub one with `--read-only`.
- [k8s-mcp.toml](src/mcp/k8s-mcp.toml) sets `read_only = true` for the Kubernetes server. It is a
  copy of the file abox builds into the image at `/etc/alwayson/k8s-mcp.toml`.

No secret is in these files. The pod also runs with a read-only ServiceAccount.

The start log lists each server's own tool names, such as `pods_list` or `list_releases`. alwayson
shows them to the model with the server name as a prefix (`k8s_<tool>`, `github_<tool>`,
`internal/mcp/server/gateway.go`), and those prefixed names appear in the chat transcript.

### The GitHub owner guard and the patch

alwayson refuses a GitHub tool call that names an owner outside a list. At commit `62aaf8a` that
list is hardcoded to `triageagent-dev` (`cmd/alwayson/main.go`), so calls about the Substrate
repositories would be refused (read from the source; the unpatched build was not run against them). The patch in
[patches/0001-Add-github-allow-owners-for-the-github-MCP-owner-gua.patch](patches/0001-Add-github-allow-owners-for-the-github-MCP-owner-gua.patch)
makes the list a flag, `--github-allow-owners`, with the same default. Base commit:
`62aaf8a03bf51bdeebd91e55744934779d35d4ca`. It adds the test `TestGitHubAllowOwnersFlag`; the
tests of `internal/config` and `internal/mcp/server` passed
([11-go-test.txt](evidence/11-go-test.txt)). Nothing was pushed upstream.

In my deployment the list is `triageagent-dev,kagent-dev,agent-substrate,den-vasyliev`.

I rebuilt `alwayson-incluster:dev` from the patched clone, put the CA layer from part 1 on top as
`alwayson-incluster:dev-ca`, loaded it into kind and restarted the Deployment.

### The question and the answer

I asked through [src/chat.sh](src/chat.sh). The model was `gemini-3-flash-preview`.

**First prompt: 1 answer in 3 runs.** The question, verbatim (it names no version, tag or
repository owner):

```
Find the correct container image version (tag) for the Agent Substrate ate controller (image name atecontroller) in this cluster. First use the Kubernetes tools to see which Substrate version is installed and which image the ate-controller workload runs. Then use the GitHub tools to check, in the Substrate repository's release for that installed version, which image tag that release publishes. Answer with the full image reference, and list each thing you looked at in the cluster and on GitHub, with the tool you used.
```

My one run of it got an answer
([06b-chat-image-version-first-run.txt](evidence/06b-chat-image-version-first-run.txt)). The tester
then ran the same prompt twice, and both runs ended with `no answer after 8 model turns`
([06-chat-image-version.txt](evidence/06-chat-image-version.txt); the cause analysis is in
[06c-why-no-answer.txt](evidence/06c-why-no-answer.txt)).

In the answered run the tool calls were, in order: `k8s_namespaces_list`, `k8s_resources_list` (Deployments),
`github_list_releases` (`kagent-dev/substrate`), `github_get_file_contents`
(`kagent-dev/substrate`, `docs/dev/releasing.md` at `refs/tags/v1.0.1`). The answer:

> The Substrate version installed in the cluster is **v1.0.1**, and the correct full container image reference for the `ate-controller` is **`ghcr.io/kagent-dev/substrate/atecontroller:v1.0.1`**.
>
> I performed the following checks to verify this:
>
> ### 1. Cluster Investigation
> *   **Namespaces:** Used `k8s_namespaces_list` to identify `ate-system` as the namespace for the Substrate components.
> *   **Workloads:** Used `k8s_resources_list` (Deployments) to find the `ate-controller` workload in the `ate-system` namespace. I observed that it and other related components (like `ate-api-server` and `ate-idp-server`) are running with the image tag `v1.0.1`, which identifies the installed Substrate version.
>
> ### 2. GitHub Investigation
> *   **Repository Releases:** Used `github_list_releases` for the `kagent-dev/substrate` repository. I located the release for **v1.0.1**, which confirms in its notes that images for the release are published to `ghcr.io/kagent-dev/substrate/<image>:v1.0.1`.
> *   **Release Documentation:** Used `github_get_file_contents` to read `docs/dev/releasing.md` at tag `v1.0.1`. The documentation confirms that a release publishes the `atecontroller` image (among others) with a tag matching the release's full version tag (e.g., `v1.0.1`).

Two limits of this answer. The agent took the installed version from the image tags of the running
Deployments; it did not read the Flux objects that pin the chart. The transcript shows the tool
calls and not their results, so it does not show by itself what the release notes and the document
say. [07-independent-check.txt](evidence/07-independent-check.txt) prints both: the v1.0.1 release
notes of `kagent-dev/substrate` name `ghcr.io/kagent-dev/substrate/<image>:v1.0.1`, and
`releasing.md` at that tag lists `atecontroller` among the release images.

**The changed prompt.** Both failed runs spent three or four turns searching GitHub and then read
`agent-substrate/substrate`, not the repository in the image path. `kagent-dev/substrate` is a
fork, and GitHub search leaves forks out unless `fork:true` is given. That the searching caused the
failures is my inference; it is not proven. The answered run did not search. The new prompt,
[src/image-version-prompt.txt](src/image-version-prompt.txt), therefore gives more guidance on the
method: take the owner and repository from the image path, open that repository directly, do not
search, and get the release by its tag. It still names no owner, version or expected tag.

```
Find the correct container image version (tag) for the Agent Substrate ate controller (image name atecontroller) in this cluster. Step 1: with the Kubernetes tools, find the ate-controller Deployment, the full image reference it runs, and which Substrate version is installed. Step 2: the registry path of that image names the GitHub owner and repository. Open that repository directly; do not search GitHub. With the GitHub tools, get the release for the installed version by its tag and check which image tag it publishes. Then answer with the full image reference, and list each thing you looked at in the cluster and on GitHub, with the tool you used.
```

**Result of the new prompt: 3 answers in 3 runs.** The tester ran it three times, and each run named `ghcr.io/kagent-dev/substrate/atecontroller:v1.0.1` and listed what it looked at in the cluster and on GitHub ([06d-chat-image-version-new-prompt.txt](evidence/06d-chat-image-version-new-prompt.txt)). The runs used about 70k, 188k and 71k tokens; the second took 7 of the 8 allowed model turns, so a run can still end without an answer. Some explanations were imprecise: runs 1 and 3 also credited the Deployment labels for the version, which carry none, and run 3 said the release notes name `atecontroller`, while they give only the pattern `<image>:v1.0.1`. The image tags and the release, which every run also named, do show the version.

Runs 1 and 3 took the installed version from the running image's own tag, and only run 2 read the
HelmRelease. That method confirms whatever tag is running, so by itself it would not catch a wrong
image. The independent check in [07-independent-check.txt](evidence/07-independent-check.txt) is what
ties the tag to the installed chart.

### Running image and the answer

State before the question:

```
ghcr.io/kagent-dev/substrate/atecontroller:v1.0.1
NAME                             READY   STATUS    RESTARTS   AGE   IP            NODE          NOMINATED NODE   READINESS GATES
ate-controller-88d8cf4b9-zxf8h   1/1     Running   0          36m   10.244.2.12   abox-worker   <none>           <none>
oci://ghcr.io/kagent-dev/substrate/helm/substrate tag=1.0.1
```

The running image is `ghcr.io/kagent-dev/substrate/atecontroller:v1.0.1`, the same reference the
agent answered in the first run and in all three runs of the new prompt
([08-running-image-vs-answer.txt](evidence/08-running-image-vs-answer.txt)). The pod is Running and
Ready. Nothing was broken, so I changed nothing in `ate-system`. The tag is checked without the agent in
[07-independent-check.txt](evidence/07-independent-check.txt): the installed chart 1.0.1 renders
this image, the v1.0.1 release notes give the pattern `<image>:v1.0.1`, and `releasing.md` at that
tag lists `atecontroller`. The tag exists in the registry, and the digest of the running pod matches
the digest of that tag.

### How to reproduce

Do the steps of part 1 (they include applying the patch), then:

```bash
# Tests of the patched packages
(cd .work/alwayson && go test ./internal/config/ ./internal/mcp/server/)

# Rebuild, CA layer, deploy. The tag does not change, so the restart is needed.
source scripts/env.sh && make -C .work/abox alwayson-image ALWAYSON_SRC=../alwayson
docker build -t alwayson-incluster:dev-ca - < lab2/src/alwayson/Dockerfile.ca
source scripts/env.sh && kind load docker-image alwayson-incluster:dev-ca --name abox
source scripts/env.sh && kubectl apply -k lab2/src/alwayson \
  && kubectl -n alwayson rollout restart deploy/alwayson \
  && kubectl -n alwayson rollout status deploy/alwayson --timeout=3m

# MCP servers in the start log
source scripts/env.sh && kubectl -n alwayson logs deploy/alwayson \
  | grep 'mcp server connect' | bash scripts/redact.sh

# State before the question
source scripts/env.sh && kubectl -n ate-system get deploy ate-controller \
  -o jsonpath='{.spec.template.spec.containers[*].image}{"\n"}'
source scripts/env.sh && kubectl -n ate-system get pods -l app=ate-controller -o wide
source scripts/env.sh && kubectl -n flux-system get ocirepository substrate \
  -o jsonpath='{.spec.url}{" tag="}{.spec.ref.tag}{"\n"}'

# The question. Read the warning below first.
source scripts/env.sh && source lab2/src/load-tokens.sh \
  && bash lab2/src/chat.sh "$(cat lab2/src/image-version-prompt.txt)" | bash scripts/redact.sh
```

Warning: a run of this question can end without an answer (8 model turns per request). With the new
prompt a run used about 70k to 188k tokens. alwayson's default caps are 1,000,000 tokens per hour,
200,000 per minute and 2,000,000 per day (the usage output in
[06d-chat-image-version-new-prompt.txt](evidence/06d-chat-image-version-new-prompt.txt)).
The overlay's own caps are on requests per minute and per day. When the hourly cap is reached,
alwayson refuses requests until the next full hour.

### Criteria

| # | Criterion | Evidence |
|---|---|---|
| 1 | Both MCP servers are attached read-only, and the start log lists their tools (`k8s_*`, `github_*`) | [05-mcp-servers-read-only.txt](evidence/05-mcp-servers-read-only.txt) (15 `k8s` and 27 `github` tools, no write verb in any name; the first name filter in it was wrong and the corrected one follows), [10-negative.txt](evidence/10-negative.txt) (a call for an owner outside the list is refused) |
| 2 | A chat transcript shows the agent asked for the correct image version of the Substrate ate controller; its answer names a version and says what it looked at in the cluster and on GitHub | [06d-chat-image-version-new-prompt.txt](evidence/06d-chat-image-version-new-prompt.txt) (three runs of the new prompt, the runs that pass; the first block in it ends with exit 1 because `grep -c` found no line naming an owner, registry or version, which is the wanted result), [06b-chat-image-version-first-run.txt](evidence/06b-chat-image-version-first-run.txt) (the first answer), [06-chat-image-version.txt](evidence/06-chat-image-version.txt) (the two failed runs), [06c-why-no-answer.txt](evidence/06c-why-no-answer.txt) (the cause analysis) |
| 3 | The answer is confirmed without the agent: the tag exists in the registry and matches what the Substrate release or chart for the installed version pins | [07-independent-check.txt](evidence/07-independent-check.txt), [10-negative.txt](evidence/10-negative.txt) (the tag without `v` is not in the registry) |
| 4 | The running image is compared with the agent's answer (nothing was broken) | [08-running-image-vs-answer.txt](evidence/08-running-image-vs-answer.txt) |
| 5 | The MCP config files used are in `src/` without secrets | [09-mcp-config-files.txt](evidence/09-mcp-config-files.txt), [deployment-args.yaml](src/alwayson/deployment-args.yaml), [k8s-mcp.toml](src/mcp/k8s-mcp.toml) |

[11-go-test.txt](evidence/11-go-test.txt) is about the patch, not a task criterion: the tests pass,
the patch applies to the base commit, its test fails without the change, and the unpatched binary
rejects the new flag. The exit 2 in it is `ls` confirming that the temporary worktree is gone.

### What did not work

**Two of three runs of the first prompt gave no answer.** alwayson stops a chat request after 8
model turns (`MaxTurns` in `internal/chat/chat.go`), and I found no flag that changes it. See
[06-chat-image-version.txt](evidence/06-chat-image-version.txt) and
[06c-why-no-answer.txt](evidence/06c-why-no-answer.txt).

**The hourly token cap was hit.** alwayson applies a cap of 1,000,000 tokens per hour by default.
One run of the first prompt used about 218k to 435k tokens. The cap was reached at 21:53 UTC, and a
request was refused until 22:00 UTC ([10-negative.txt](evidence/10-negative.txt)).

### What was not attempted

- Repairing an image: the running image matched the answer.
- Upgrading Substrate. [07-independent-check.txt](evidence/07-independent-check.txt) shows that
  v1.1.0 is the newest release. It is not the answer for this cluster: each chart selects its own
  release's images, and the installed chart is 1.0.1.
- Raising the turn limit or the token cap.
- Trying the agent against a cluster with a deliberately wrong image.
- Sending the patch upstream.
