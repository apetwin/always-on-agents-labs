# Lab spec

Task texts are copied from the course platform as given. Acceptance criteria and hints were added
for the factory. A hint marked "check" was not verified when this file was written: confirm it in
the upstream repo before relying on it.

## Order of work

Work goes cluster by cluster, because one machine holds one abox cluster (4 CPUs, 16 GB) and
`make run` takes 10 to 15 minutes.

| Stage | abox branch | Items |
|---|---|---|
| A | `kagent-1.0` | L2.1, L2.2, L3.1, L3.2, L3.3, L3.4 |
| B | `feat/ax-studio` | L4.1, L4.2, L4.3 |
| C | `feat/temporal-demo` | L5.1 |
| D | whichever cluster is up | L5.2 (MAX), L4.4 (MAX) |
| E | no cluster | L1.1, L5.3, L3.5, submission |

Required for the certificate: every item of labs 2, 4 and 5 that is not marked MAX.
If it is after 12:00 on 24 December (Europe/Kyiv) and a required item is still open, drop every
other item and finish the required ones.

Upstream repos:

- abox: https://github.com/den-vasyliev/abox (branches above)
- alwayson: https://github.com/triageagent-dev/alwayson (`main`, `feat/temporal-demo`)
- build skill: https://github.com/triageagent-dev/alwayson/blob/main/skills/build-always-on-agent/SKILL.md
- x-ray: https://github.com/triageagent-dev/x-ray (the labs use v2.12.0)
- AX: https://github.com/google/ax, AX Studio: https://github.com/agentexecutor/studio

Environment variables the labs read (names only; values are never written anywhere):
`GEMINI_API_KEY`, `GITHUB_PERSONAL_ACCESS_TOKEN` (fine-grained, read-only), `OPENAI_API_KEY`
(optional, for the default kagent agents). `XRAY_ADMIN_TOKEN` and `MCP_XRAY_TOKEN` are produced
inside the lab: x-ray prints its admin token once in its first start log, and the agent token is
created in L3.2.

---

## Lab 1

> Завдання:
> • ознайомитися з додатковою літературою та посиланнями на інструменти
> • звернути увагу на три основні компоненти: runtime, harness, workflow
> • наступної лекції розглядаємо Kubernetes контролери та приклади опрацювання агентами event source

### L1.1 Reading note

Deliverable: `lab1/README.md`, one page.

Criteria:
1. Defines runtime, harness and workflow in plain words, one short paragraph each.
2. Maps each to the course projects used in labs 2 to 5 (which tool plays which role).
3. Lists the sources actually read, each with a working link (the tester checks HTTP status).
4. Starts with the line "Draft written by the lab factory from public sources; read and corrected
   by Andriy: no" so the owner can flip it to "yes" after reading.

Human part: Andriy reads it. Goes to `labs/HUMAN.md`.

---

## Lab 2

> Завдання:
> 1. Налаштувати власне середовище і побудувати агента за допомогою промптів, скілів
>    (https://github.com/triageagent-dev/alwayson/blob/main/skills/build-always-on-agent/SKILL.md)
>    або запустити з готового репо https://github.com/triageagent-dev/alwayson
> 2. Додати mcp k8s/gh та таки завершити igi-завдання з пошуком коректної версії образу substrate
>    atecontroller.

Hints from the lecturer:

- x-ray release: https://github.com/triageagent-dev/x-ray/releases/tag/v2.12.0
- alwayson run line from the lecturer's build replay (flags may have changed; check `docs/flags.md`):

  ```
  ./bin/alwayson --gemini --mcp-listen :8090 \
    --mcp-server=xray=http://127.0.0.1:8084 --xray-map=trial-triage-services \
    --mcp-server='k8s=cmd:kubernetes-mcp-server --config mcp/k8s.toml' \
    --mcp-server='github=cmd:github-mcp-server stdio --read-only' \
    --model-limit 'gemini-3.8-flash=rpm:10,rpd:500' --log-level debug
  ```

- with a token-protected x-ray the two memory parameters look like
  `--mcp-server=xray=http://<host>/mcp/t/alwayson` and
  `--mcp-header "xray:Authorization=Bearer $MCP_XRAY_TOKEN"`.
- Simplest environment (check): the abox `kagent-1.0` cluster, which already has x-ray 2.12.0 and
  make targets for alwayson (`alwayson-image`, `alwayson`, `alwayson-actor`).

### L2.1 The agent runs in my environment

Criteria:
1. The environment is up: the health commands from the abox README succeed.
2. alwayson is built from source or started from the ready repo, and its start log shows it
   watching cluster events and connected to x-ray memory.
3. The UI or API answers: one chat question about the cluster gets an answer that uses a tool.
4. The report states which route was taken (skill, prompts, or ready repo) and why.

### L2.2 k8s and GitHub MCP, and the image-version task

"igi-завдання" is the unfinished task from lecture 2: the agent uses the Kubernetes and GitHub
MCP servers to find the correct image version for the Substrate ate controller.

Criteria:
1. Both MCP servers are attached read-only, and the start log lists their tools (`k8s_*`,
   `github_*`).
2. A chat transcript shows the agent asked for the correct image version of the Substrate ate
   controller. Its answer names a version and says what it looked at in the cluster and on GitHub.
3. The tester confirms the answer without the agent: the tag exists in the registry, and it
   matches what the Substrate release or chart for the installed version pins.
4. If the cluster had the wrong image, the report shows the state before, the change (made by the
   implementor, since the agent is read-only) and the pod Ready after. If nothing was broken, the
   report says so and compares the running image with the agent's answer.
5. The MCP config files used are in `lab2/src/` without secrets.

---

## Lab 3

> Завдання:
> 1. Розгонутися на github codespace або на своїй інфраструктурі - приклад коду
>    https://github.com/den-vasyliev/abox/tree/kagent-1.0
> 2. Налаштувати auth для xray в multi-tenancy режимі (це два mcp визова)
> 3. Налаштувати свого будь якого або always-on агента на віддалену памʼять (два параметра в агенті)
> 4. Спробувати різні кейси управління памʼяттю, наприклад, запамʼятати/проанлізувати/забути
> 5. Якщо вже використовуюєте свій інструмент роботи з памʼяттю, поділіться досвідом для порівняння.

### L3.1 Environment

Criteria: same cluster as L2.1; the evidence shows the branch, the commit and the health commands.

### L3.2 x-ray auth in multi-tenancy mode

Hint (check): the admin token is a bearer token on `/mcp/admin`; the two calls create a tenant and
an agent with its own token. Find the tool names with `tools/list`.

Criteria:
1. `tools/list` on the admin endpoint is saved.
2. The two calls are saved with the token redacted, and the new tenant and agent are visible
   afterwards.
3. Negative: a request without a token is rejected.
4. Negative: the token of one tenant cannot read the memory of another tenant.

### L3.3 An agent on remote memory

Criteria:
1. alwayson (or another agent) is started with exactly the two memory parameters pointing at the
   tenant from L3.2; the two parameters are shown in the report with the token as a variable name.
2. The start log lists the x-ray tools, and one `remember` followed by one `recall` round-trips.

### L3.4 Memory cases

Use only notes created in this lab. `forget` is destructive.

Criteria:
1. Remember: a note is stored and `recall` returns it.
2. Analyse: with several notes stored, a question whose answer needs more than one of them is
   answered through search or recall, and the transcript shows the tool calls.
3. Forget: the note is removed and `recall` no longer returns it.
4. The report says in two or three sentences what was surprising or awkward in each case.

### L3.5 Comparison with my own memory tool

Human part: only Andriy can write this. Goes to `labs/HUMAN.md`. Optional.

---

## Lab 4 (certificate)

> Завдання:
> 1. Розгорнутися в abox та пофіксити доступ always-on агента до xray та k8s/gh mcp
> 2. Ознайомитися з AX та AX- Studio (неофіційний UI для substrate) https://github.com/google/ax та
>    https://github.com/agentexecutor/studio#quick-start (вже встановлено)
>    https://github.com/den-vasyliev/abox/tree/feat/ax-studio
> 3. Запустити sample sandbox та ознайомитися з можливостями контролерів AX
>
> MAX: додати власну логіку до always-on агента по управлінню акторами та плануванню завдань
> ("cluster report in 5 min")
> Optional: ознайомитися https://codelabs.developers.google.com/codelabs/agent-substrate-nutshell

Hints from the branch README (read on 22 December; check again):

- `make run` installs everything; alwayson runs twice: Deployment `alwayson/alwayson`, and an AX
  Task `alwayson` that reaches x-ray through the egress gateway with tenant `alwayson-ate`.
- `XRAY_ADMIN_TOKEN=xat_... make alwayson-xray` creates both x-ray keys, once per cluster.
- `GEMINI_API_KEY` and `GITHUB_PERSONAL_ACCESS_TOKEN` are read by `make seed`; unset ones get a
  placeholder.
- Start Studio with `make studio` (http://127.0.0.1:8080), not with `ax-studio`.

### L4.1 abox up, and alwayson reaches x-ray and the k8s/GitHub MCP servers

Criteria:
1. The cluster is up on `feat/ax-studio`; branch, commit and health commands are saved.
2. The broken state is captured first: what alwayson could not reach and the error it logged.
3. The cause is named in the report in one or two sentences.
4. After the fix, the pod instance lists x-ray, k8s and GitHub tools, and one read call through
   each succeeds.
5. The same for the AX Task instance, or the report says exactly what still fails there and why.
6. The fix is reproducible from the report (commands, and a patch file if a file was changed).

### L4.2 AX and AX Studio

Criteria:
1. `ax` CLI version and the AX custom resources present in the cluster are saved.
2. Studio is running and shows the cluster and the `alwayson` task; the proof is the API or CLI
   response behind the page.
3. The report explains Task, Workspace and Model in the author's own words, with one real object
   from the cluster as the example for each.

### L4.3 Sample sandbox and the AX controllers

Criteria:
1. A sample sandbox from the AX documentation is created and a command runs inside it.
2. Its life cycle is shown from the cluster side: created, running, idle or suspended, resumed if
   AX supports it here, deleted. Status conditions and events are saved at each step.
3. The report lists what each AX controller did, based on those conditions and events.

### L4.4 MAX: "cluster report in 5 min"

Criteria:
1. A chat request such as "cluster report in 5 min" makes alwayson schedule a task and confirm it.
2. About five minutes later (within 30 seconds either way) a cluster report is delivered: nodes,
   pods that are not ready, open issues. Both timestamps are in the evidence.
3. The report explains which mechanism holds the schedule and what happens to it if the agent
   restarts during the wait; that restart case is tested.
4. Actor management: the report shows at least one actor operation the new logic performs (for
   example starting or resuming the actor that writes the report) and its trace in the cluster.
5. There is a unit test that fails without the change.
6. The change is a patch in `lab4/patches/` with the base commit.

Optional codelab: read only. It needs a billed GKE project, which rule 7 in `CLAUDE.md` excludes.

---

## Lab 5 (certificate)

> Завдання:
> 1. Спробувати відтворити демо
> 2. MAX: Реалізувати будь-який Temporal workflow або "status in 5 minute"
> 3. Обрати workflow(s) що більше підходить під ваші завдання (дуже цінний досвід)

Demo repo and spec: https://github.com/den-vasyliev/abox/tree/feat/temporal-demo
Temporal patterns: https://docs.temporal.io/design-patterns/

Hints from the branch (read on 15 December; check again): make targets `run`, `demo`, `demo-fix`,
`demo-down`, `ui`, `studio`, `rsi`; the demo deploys a web app with a broken image tag; the
spots need a real model key (`GEMINI_API_KEY=... make seed`). The README and the chart disagreed
about which model the spots use: read both before deciding which keys are needed.

### L5.1 Reproduce the demo

Criteria:
1. The cluster is up on `feat/temporal-demo`; branch, commit and health commands are saved.
2. `make demo` is run and the failure appears in the cluster.
3. The Temporal workflow list shows the demo workflows with their status, and the history of the
   root-cause workflow is saved.
4. The root-cause result the agents produced is saved as text.
5. `make demo-fix` is run and the system notices the recovery.
6. The report compares what happened with what the lecturer's demo report describes, including
   every step that did not reproduce.

If a key the demo needs is not available, do what runs without it, state the gap, and put the key
in `labs/HUMAN.md`.

### L5.2 MAX: "status in 5 minutes" as a Temporal workflow

Criteria:
1. A request starts a workflow that waits five minutes on a durable timer, then an activity
   collects the cluster status and delivers it.
2. Workflow code is deterministic; every side effect is an activity.
3. A test with Temporal's test environment (time skipping) passes and would fail without the timer.
4. Live run: request time and delivery time are about five minutes apart.
5. Durability: the worker is restarted during the wait, and the status still arrives on time.
6. The report names the Temporal design patterns used.
7. Code is in `lab5/src/` or a patch in `lab5/patches/` with the base commit.

### L5.3 Which workflows fit my tasks

Deliverable: a section in `lab5/README.md` with a short table: my task, the pattern, why.
The adviser drafts it from the Temporal pattern list. It is marked "DRAFT: to be edited by Andriy"
because the choice is his. Goes to `labs/HUMAN.md`.

---

## Submission

When the required items are approved:

1. `README.md` gets the lab check-boxes ticked and a link to each lab folder.
2. `SUBMIT.md` lists, per lab, the clickable link to paste into the platform:
   `https://github.com/apetwin/always-on-agents-labs/tree/main/labN`.
3. The reviewer makes one last pass over the whole repository for secrets and unsupported claims.

Pasting the links into the platform is Andriy's step.
