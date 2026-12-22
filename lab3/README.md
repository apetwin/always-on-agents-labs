# Lab 3: remote memory for an always-on agent (x-ray in multi-tenant mode)

The evidence links in the criteria tables point to captures made by the tester, in separate runs
from mine. Where this report quotes what I saw in my own runs, it says "in my run". The logs of my
L3.4 runs are copied in [11-implementor-runs.txt](evidence/11-implementor-runs.txt), without command or exit lines.

The cluster, alwayson and x-ray are the ones from [lab 2](../lab2/README.md). Lab 3 did not
redeploy or change them.

## L3.1: the environment

### What the task asked

> Розгонутися на github codespace або на своїй інфраструктурі - приклад коду
> https://github.com/den-vasyliev/abox/tree/kagent-1.0

In English: set up the environment in a GitHub Codespace or on your own infrastructure, with the
`kagent-1.0` branch of abox as the example.

### What was done

I used the cluster that already ran for L2.1:

- A GitHub Codespace with 4 CPUs and 16 GB of memory.
- `den-vasyliev/abox`, branch `kagent-1.0`, commit `b29cb3beda905af1594107a5eadd5c197cf3ea29`,
  started with `make run`. The clone has one untracked path, `bootstrap/abox-config`, which I take
  to be left by `make run`.
- Flux follows the published artifact, not the branch head:
  `oci://ghcr.io/den-vasyliev/abox/releases-kagent-1.0`, revision
  `1.0.1@sha256:a9a8f9de27f03243115eaa09dc03ab1a7d1c37b2e0243aa23db5a3fd5c12cea4`. The two differ.
  For example, `releases/substrate.yaml` at the branch head has a localhost registry setting and
  an `alwayson` atespace that the 1.0.1 artifact does not have. This comes from comparing
  `.work/abox/releases/substrate.yaml` with the downloaded 1.0.1 artifact; no evidence file shows
  it.
- The `ego` chart version is overridden to `0.9.3` on my local cluster, because the pinned `0.8.3`
  was not in the registry.

The bring-up, the override and the reasons are in [lab 2](../lab2/README.md#how-to-reproduce).

### How to reproduce

Bring the cluster up as in lab 2, then run from the repository root:

```bash
git -C .work/abox rev-parse --abbrev-ref HEAD
git -C .work/abox log -1 --format='%H %cI %s'
source scripts/env.sh && kubectl -n flux-system get ocirepository releases \
  -o jsonpath='{.spec.url}{"\n"}{.status.artifact.revision}{"\n"}'

# The health commands from the abox README
source scripts/env.sh && kubectl get gateway,httproute -A
source scripts/env.sh && kubectl get pods -n ate-system
source scripts/env.sh && kubectl get workerpools,harnesses -n kagent
source scripts/env.sh && kubectl get pods -n ego
source scripts/env.sh && kubectl get pods -n xray
source scripts/env.sh && kubectl get svc -n agentgateway-system
source scripts/env.sh && kubectl get helmrelease -A
```

### Criteria

| # | Criterion | Evidence (tester) |
|---|---|---|
| 1 | The same cluster as L2.1; the evidence shows the branch, the commit and the health commands | [01-environment.txt](evidence/01-environment.txt) |

### What did not work

Nothing new in this lab. The problems of the bring-up are listed in
[lab 2](../lab2/README.md#what-did-not-work).

### What was not attempted

A second bring-up from a clean machine, and a run on other infrastructure.

## L3.2: x-ray auth in multi-tenant mode

### What the task asked

> Налаштувати auth для xray в multi-tenancy режимі (це два mcp визова)

In English: set up auth for x-ray in multi-tenant mode (this is two MCP calls).

### What was done

**The endpoint.** x-ray runs in token mode. Its admin MCP endpoint is `/mcp/admin` and takes an
admin token as a bearer token. x-ray prints the first admin token once, in its first start log;
[save-admin-token.sh](../lab2/src/save-admin-token.sh) saves it without showing it. Each tenant has
its own endpoint, `/mcp/t/<tenant>`, and its memory is the map `mem.<tenant>`.

**The two calls.** `tenant_create` makes the tenant. `agent_create` makes an agent that is granted
that tenant and returns the agent's token once. I made tenant `alwayson` and agent `alwayson` this
way during lab 2
([04e-tenant-and-agent-create.txt](../lab2/evidence/04e-tenant-and-agent-create.txt)), because
x-ray in token mode answers nothing without a token and lab 2 needed memory:

```bash
bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/xray-admin.token \
  tools/call '{"name":"tenant_create","arguments":{"tenant":"alwayson","name":"alwayson agent memory"}}'
bash lab2/src/xray-mcp.sh --save-token .work/secrets/mcp-xray.token \
  /mcp/admin .work/secrets/xray-admin.token \
  tools/call '{"name":"agent_create","arguments":{"agent":"alwayson","tenants":"alwayson"}}'
```

The evidence for this lab repeats the two calls for a second tenant, which is also needed to test
that one tenant cannot read another.

**Isolation: the content is isolated, the map name is not.** The test stores a marker note in each
tenant and recalls both markers in both, and each tenant gets back only its own. The second tenant
still sees `mem.alwayson` in its tool descriptions, and `get_graph_stats` shows it that name with
its search and hit counts ([05-negative-cross-tenant.txt](evidence/05-negative-cross-tenant.txt)).

**Where the tokens live.** In `.work/secrets/` (directory mode 700, files mode 600), outside git.
The helper [xray-mcp.sh](../lab2/src/xray-mcp.sh) reads a token from its file, so the token is not
on a command line and is not printed. [load-tokens.sh](../lab2/src/load-tokens.sh) exports the
tokens so that `scripts/redact.sh` and `scripts/scan-secrets.sh` can find their literal values.

**Token lifetime.** `agent_create` was called without a `ttl`, so the server default applies, which
is 90 days (`docs/adr/069-multitenancy.md` in x-ray).

The second tenant and agent, `lab3-12222216`, were left in x-ray after the test; the agent's token
lifetime runs to 2027-03-22, and both exist only in this local cluster.

### How to reproduce

```bash
source scripts/env.sh && source lab2/src/load-tokens.sh

# The admin tools, the tenants and the agents
bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/xray-admin.token tools/list
bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/xray-admin.token \
  tools/call '{"name":"tenant_list","arguments":{}}'
bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/xray-admin.token \
  tools/call '{"name":"agent_list","arguments":{}}'

# The two calls, for a second tenant
T=lab3-$(date -u +%m%d%H%M)
bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/xray-admin.token tools/call \
  "$(jq -cn --arg t "$T" '{name:"tenant_create",arguments:{tenant:$t}}')"
bash lab2/src/xray-mcp.sh --save-token .work/secrets/mcp-xray-b.token \
  /mcp/admin .work/secrets/xray-admin.token tools/call \
  "$(jq -cn --arg t "$T" '{name:"agent_create",arguments:{agent:$t,tenants:$t}}')"

# No token ("-" sends no Authorization header). Expected: HTTP 401, exit 22.
bash lab2/src/xray-mcp.sh /mcp/admin - tools/list
bash lab2/src/xray-mcp.sh /mcp/t/alwayson - tools/list

# The token of one tenant on the other, and a tenant token on the admin endpoint.
# Expected: HTTP 401, exit 22.
bash lab2/src/xray-mcp.sh /mcp/t/alwayson .work/secrets/mcp-xray-b.token tools/list
bash lab2/src/xray-mcp.sh "/mcp/t/$T" .work/secrets/mcp-xray.token tools/list
bash lab2/src/xray-mcp.sh /mcp/admin .work/secrets/mcp-xray.token tools/list
```

The cross-tenant test also stores a marker note in each tenant and recalls both markers in both,
each tenant with its own token.

### Criteria

| # | Criterion | Evidence (tester) |
|---|---|---|
| 1 | `tools/list` on the admin endpoint is saved | [02-admin-tools-list.txt](evidence/02-admin-tools-list.txt) |
| 2 | The two calls are saved with the token redacted, and the new tenant and agent are visible afterwards | [03-tenant-and-agent-create.txt](evidence/03-tenant-and-agent-create.txt) |
| 3 | Negative: a request without a token is rejected | [04-negative-no-token.txt](evidence/04-negative-no-token.txt) |
| 4 | Negative: the token of one tenant cannot read the memory of another tenant | [05-negative-cross-tenant.txt](evidence/05-negative-cross-tenant.txt) |

### What did not work

Nothing failed: my tool list call, and the tester's calls in 02 to 05, returned what was expected.

### What was not attempted

The other admin tools (`agent_grant`, `agent_revoke_grant`, `agent_rotate`, `agent_set_ttl`,
`agent_delete`, `tenant_delete`, `tenant_set_flush_dir`), token expiry, and TLS. The local gateway
is plain HTTP.

## L3.3: alwayson on the remote memory

### What the task asked

> Налаштувати свого будь якого або always-on агента на віддалену памʼять (два параметра в агенті)

In English: point your own agent, or alwayson, at the remote memory (two parameters in the agent).

### What was done

alwayson has run with the two parameters since lab 2, so I changed nothing. They are in
[deployment-args.yaml](../lab2/src/alwayson/deployment-args.yaml):

```
--mcp-server=xray=http://xray.xray.svc.cluster.local/mcp/t/alwayson
--mcp-header=xray:Authorization=Bearer $(MCP_XRAY_TOKEN)
```

The first names the tenant endpoint from L3.2. The second passes the agent token. `MCP_XRAY_TOKEN`
is a variable name: the kubelet fills it from the Secret `alwayson-xray`, which `make seed` in abox
writes from the variable of the same name. The process arguments inside the pod therefore hold the
expanded token, so I do not list processes there.

alwayson runs on tenant `alwayson`, not on the second tenant created in
[03-tenant-and-agent-create.txt](evidence/03-tenant-and-agent-create.txt).

The Deployment also has `--xray-map=trial-triage-services`. It contains the word "xray" but is not
a memory parameter: it names the service catalogue map, and it comes from abox's own Deployment.

### How to reproduce

```bash
source scripts/env.sh && source lab2/src/load-tokens.sh

# The two parameters (plus --xray-map, explained above) and the Secrets the pod reads
source scripts/env.sh && kubectl -n alwayson get deploy alwayson -o json \
  | jq -r '.spec.template.spec.containers[0] | (.args[] | select(test("xray"))), (.envFrom[].secretRef.name)'

# The start log line with the x-ray tools
source scripts/env.sh && kubectl -n alwayson logs deploy/alwayson \
  | grep 'mcp server connected' | grep '"server":"xray"' | bash scripts/redact.sh
```

The round trip is two chat questions. Each `chat.sh` call is a new conversation, so the second
answer cannot come from the chat history. Wait 60 seconds between them.

```bash
source scripts/env.sh && bash lab2/src/chat.sh \
  "Save a memory note with the title lab3-roundtrip and a ttl of 24h: 'lab3 round trip marker: kingfisher-$(date -u +%H%M%S)'. Tell me the qn the tool returned." \
  | bash scripts/redact.sh
sleep 60
source scripts/env.sh && bash lab2/src/chat.sh \
  "Recall the memory note about the lab3 round trip marker and quote its text." \
  | bash scripts/redact.sh
```

### Criteria

| # | Criterion | Evidence (tester) |
|---|---|---|
| 1 | alwayson is started with exactly the two memory parameters pointing at tenant `alwayson` from L3.2 ([04e-tenant-and-agent-create.txt](../lab2/evidence/04e-tenant-and-agent-create.txt)), shown with the token as a variable name | [06-memory-parameters.txt](evidence/06-memory-parameters.txt), and the two lines above |
| 2 | The start log lists the x-ray tools, and one `remember` followed by one `recall` round-trips | [07-remember-recall-roundtrip.txt](evidence/07-remember-recall-roundtrip.txt) |

### What did not work

In my run alwayson logged that the chat system prompt is not in x-ray memory and used its built-in
prompt, as in lab 2. The reflection prompt is missing too, so one reflection pass failed, as in
lab 2. I saw no `memory lookup failed` line.

### What was not attempted

Pointing a second agent at the memory.

## L3.4: memory management cases

### What the task asked

> Спробувати різні кейси управління памʼяттю, наприклад, запамʼятати/проанлізувати/забути

In English: try different cases of memory management, for example remember, analyse and forget.

### What was done

The notes of the three cases are in tenant `alwayson`, have titles starting with `lab3-` and a ttl
of 24h, so the ones I did not forget expire by themselves. The isolation test in L3.2 used two more
notes with a ttl of 1h, one in each tenant. I did not touch alwayson's own notes.

The prompts below went through [chat.sh](../lab2/src/chat.sh), about a minute apart, with the
model `gemini-3-flash-preview`.

**Remember.**

```
Save a memory note with the title lab3-heron-db and a ttl of 24h: 'lab3: the staging database of project Heron runs on node pool blue.' Tell me the qn the tool returned.
```

In my run ([11-implementor-runs.txt](evidence/11-implementor-runs.txt)) the agent called `xray_remember` once and returned the qn. What was awkward: the qn is
long and repeats the file name twice, and it is the only handle for forgetting a free note. A
direct `recall` for "Heron staging database" returned the new note, and also alwayson's own token
usage note, which has nothing to do with the query. The tester's capture
([08-case-remember.txt](evidence/08-case-remember.txt)) stores `lab3-pool-blue` with the same
wording, because `lab3-heron-db` was already there from my run.

**Analyse.** In my run ([11-implementor-runs.txt](evidence/11-implementor-runs.txt)) two more notes were stored first, with direct `remember` calls. In the
tester's run the two Heron notes were left from my run, and the agent had just stored
`lab3-pool-blue` again. The calls in my run were:

```bash
source scripts/env.sh && source lab2/src/load-tokens.sh
bash lab2/src/xray-mcp.sh /mcp/t/alwayson .work/secrets/mcp-xray.token tools/call \
  '{"name":"remember","arguments":{"text":"lab3: node pool blue is closed for maintenance on 2027-01-15.","title":"lab3-pool-blue","attrs":"lab=lab3","ttl":"24h"}}'
bash lab2/src/xray-mcp.sh /mcp/t/alwayson .work/secrets/mcp-xray.token tools/call \
  '{"name":"remember","arguments":{"text":"lab3: the on-call engineer for project Heron in January 2027 is Oksana.","title":"lab3-heron-oncall","attrs":"lab=lab3","ttl":"24h"}}'
```

```
Using only your memory notes (search or recall them first): which project is affected by the maintenance on 2027-01-15, why, and who should be told? Name the notes you used.
```

In my run the agent made one call, `recall_memory` with the query `maintenance 2027-01-15`, and
answered that Heron is affected because its staging database runs on the closed pool, and that
Oksana should be told. It named all three notes. What was surprising: for this question the agent
used `recall_memory`, alwayson's own wrapper around x-ray's `recall`; in the round trip and the
forget case it used `xray_recall`. So there are two tool names for the same memory, and the model
picks either. One query about the maintenance was enough for notes
that do not mention it, most likely because the tenant holds only a few notes and `recall` returns
the nearest ones up to its limit. This does not show how retrieval behaves with a large memory.

**Forget.**

```
Find the memory note titled lab3-pool-blue, forget it, and tell me which tool calls you made and what they returned.
```

In my run ([11-implementor-runs.txt](evidence/11-implementor-runs.txt)) the agent called `xray_recall` and then `xray_forget` with the qn of `lab3-pool-blue`.
What was awkward: one sentence was enough to delete a note, with no confirmation step. The chat
stream shows the tool calls but not their results, so "successfully removed" (my run) is the
model's word; a direct `recall` has to confirm it:

```bash
source scripts/env.sh && source lab2/src/load-tokens.sh
bash lab2/src/xray-mcp.sh /mcp/t/alwayson .work/secrets/mcp-xray.token tools/call \
  '{"name":"recall","arguments":{"query":"node pool blue maintenance","limit":20}}'
```

In my run `lab3-pool-blue` was absent from that result. The result was not empty, because `recall`
still returned the other notes. So the test is that this one note is missing.

### Criteria

| # | Criterion | Evidence (tester) |
|---|---|---|
| 1 | Remember: a note is stored and `recall` returns it | [08-case-remember.txt](evidence/08-case-remember.txt) |
| 2 | Analyse: a question that needs more than one note is answered through search or recall, and the transcript shows the tool calls | [09-case-analyse.txt](evidence/09-case-analyse.txt) |
| 3 | Forget: the note is removed and `recall` no longer returns it | [10-case-forget.txt](evidence/10-case-forget.txt) |
| 4 | The report says in two or three sentences what was surprising or awkward in each case | The three cases above |

### What did not work

None of my three questions failed.

### What was not attempted

Updating a note, ttl expiry, memories saved by project and name (the second form of `remember`),
and a large memory.

## L3.5: comparison with my own memory tool

This item is optional. Only Andriy can write it, so it is left empty here.
