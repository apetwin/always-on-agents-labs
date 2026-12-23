Draft written by the lab factory from public sources; read and corrected by Andriy: yes (read on 23 December 2026, no corrections requested)

# Lab 1: runtime, harness, workflow

The task: read the additional literature and the tool links, and pay attention to three components:
runtime, harness and workflow. The course's own reading list was not available to the factory, so
this note rests on the public pages of the course's tools and a few public texts, listed at the end.

## The three components

**Runtime** is where the agent's process runs. It starts the process, isolates it, gives it CPU,
memory, network and credentials, and stops, suspends and wakes it. It knows nothing about prompts.
In the course the base is Kubernetes. On top of it Agent Substrate, by its README a "zero-trust
runtime for sandboxed agents", runs each agent as an actor in a gVisor sandbox and "snapshots idle
actors out of memory and restores them when a request arrives". AX turns a declared Task into such
an actor. In lab 4 there was no suspension on idle: in L4.3 a running Task was suspended only by
`ax suspend`; in L4.4 alwayson suspends its report spot itself.

**Harness** is the program around the model that makes an agent of it. It holds the loop: send the
prompt, read the answer, run the tool the model asked for, give the result back, stop at a limit.
It also holds the system prompt, the allowed tools, the memory and the budgets: the model proposes a
step, the harness carries it out or refuses. Anthropic calls its Agent SDK a "general-purpose agent
harness". In the course the harness is alwayson, with its tools over MCP and its memory in x-ray.

**Workflow** is the order of the steps over time: what runs first, what waits, what is retried, what
happens after a crash. Anthropic uses the word for systems "where LLMs and tools are orchestrated
through predefined code paths", as opposed to agents, which choose their own steps. Temporal makes
such a path durable: every finished step is recorded in a history, and after a restart the code runs
again against it, so it "has to make the same decisions when given the same history". Side effects
live in activities, outside the workflow code.

The words overlap in practice: kagent has a resource named Harness, which its schema describes as
"a reusable agent runtime and infrastructure policy" (`kubectl explain harness` in the lab cluster).
The split above is by question: where does it run, what drives the model, in which order do things
happen.

## Which course tool plays which role

| Lab | Runtime | Harness | Workflow |
|---|---|---|---|
| 2 | The kind cluster abox builds (`kagent-1.0`); alwayson is an ordinary pod | alwayson with Gemini, read-only Kubernetes and GitHub tools over MCP, `--model-limit` caps | alwayson's own code in the pod (event watch, analysis, reflection passes), no workflow engine; in the lab 2 run no event became an issue |
| 3 | The same | The same, with x-ray in multi-tenant mode as remote memory | Nothing new: memory calls are tool calls in the chat loop |
| 4 | Agent Substrate under AX (`feat/ax-studio`): a Task becomes an actor that is created, suspended, resumed, deleted | alwayson, as a pod and as an AX Task; AX Studio is a UI, not a harness | The AX and Substrate controllers: control loops over infrastructure, not agent steps; the L4.4 report is a Temporal workflow with a timer, on the lab 5 cluster |
| 5 | Agent Substrate under AX (`feat/temporal-demo`): every sub-agent ("spot") is an AX Task | alwayson as the leader; each spot is an ADK agent | Temporal (`feat/temporal-demo`): investigations and periodic passes as workflows with timers, signals and child workflows; the lab's "status in 5 minutes" is one more, with a timer and two activities and no model |

## Sources read

Read by the lab factory on 23 December 2026: as clones where a lab report names a commit, otherwise on
the web at `main`.

- alwayson, README and build skill: <https://github.com/triageagent-dev/alwayson>,
  <https://github.com/triageagent-dev/alwayson/blob/main/skills/build-always-on-agent/SKILL.md>
- abox, README of three branches: <https://github.com/den-vasyliev/abox/tree/kagent-1.0>,
  <https://github.com/den-vasyliev/abox/tree/feat/ax-studio>,
  <https://github.com/den-vasyliev/abox/tree/feat/temporal-demo>
- x-ray, README: <https://github.com/triageagent-dev/x-ray>
- AX, README and core concepts: <https://github.com/google/ax>,
  <https://github.com/google/ax/blob/main/docs/concepts.md>
- AX Studio, README: <https://github.com/agentexecutor/studio>
- Agent Substrate, README: <https://github.com/agent-substrate/substrate>
- Agent Substrate codelab (read only; it needs a billed cloud project, so it was not run):
  <https://codelabs.developers.google.com/codelabs/agent-substrate-nutshell>
- kagent documentation (an index page): <https://kagent.dev/docs/kagent>
- ADK, "Runtime": <https://adk.dev/runtime/>
- Model Context Protocol, introduction: <https://modelcontextprotocol.io/introduction>
- Temporal, "Workflows" and the design pattern list: <https://docs.temporal.io/workflows>,
  <https://docs.temporal.io/design-patterns/>
- Anthropic, "Building effective agents":
  <https://www.anthropic.com/engineering/building-effective-agents>
- Anthropic, "Effective harnesses for long-running agents":
  <https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents>
- Kubernetes, "Controllers": <https://kubernetes.io/docs/concepts/architecture/controller/>

Not read: the course's own list of additional literature, and the lecture recordings.
