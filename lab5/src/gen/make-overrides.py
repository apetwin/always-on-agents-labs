"""Generates the lab 5 overrides for abox feat/temporal-demo (chart alwayson 0.14.5):

  flux-overrides.json   JSON patch for the Flux ResourceSet flux-system/releases. It sets the patch
                        list of resource 2 (the Kustomization "releases", bootstrap/flux.tf) to one
                        entry for HelmRelease alwayson/alwayson.
  agent-gateway.yaml    the AX Gateway "alwayson-agent" the spots bind.

Why: the chart runs the leader's and the spots' ADK agent on claude-haiku-5-5 through Anthropic
Workload Identity Federation, which this lab does not have. `durable.model` is the chart's own
value for that model (flag --agent-model, "default: --reflection-model", a Gemini model). With a
gemini-* name the ADK agent builds its model from the environment variable GEMINI_API_KEY, so:
  - the leader pod gets GEMINI_API_KEY from the Secret alwayson-gemini (the chart mounts it only
    as a file), and its reference to the ConfigMap alwayson-anthropic becomes optional (that
    ConfigMap exists only when the Anthropic ids exist);
  - a spot gets the placeholder GEMINI_API_KEY=replaced-by-egress, and its Gateway gets the rule
    that puts the real key on calls to generativelanguage.googleapis.com.
  Both are what chart alwayson 0.9.0, the last one with Gemini spots, shipped.
Also: the video call (Runway) is off, the chart's hook Job is off (task.enabled=false; here it
only writes the two Gateways, and it would overwrite agent-gateway.yaml on every upgrade), and
the leader and the spots get --model-limit caps.

Usage: python3 -I gen/make-overrides.py CHART_DIR OUT_DIR
  CHART_DIR  the unpacked chart: helm pull oci://ghcr.io/triageagent-dev/charts/alwayson
             --version 0.14.5 --untar
Needs helm on PATH.
"""
import json, subprocess, sys

chart, out = sys.argv[1], sys.argv[2]
MODEL = "gemini-3.8-flash"  # the binary's default for --reflection-model, which --agent-model falls back to
LIMITS = ["--model-limit=default=rpm:10,rpd:200", "--model-limit=gemini-3.8-flash=rpm:10,rpd:500"]
VALUES = {"avatar": {"id": ""}, "task": {"enabled": False}, "durable": {"model": MODEL}}

def template(show, sets):
    cmd = ["helm", "template", "alwayson", chart, "-n", "alwayson", "-s", show]
    for s in sets:
        cmd += ["--set", s]
    return subprocess.check_output(cmd, text=True)

def indent(text, n):
    pad = " " * n
    return "".join(pad + line if line.strip() else line for line in text.splitlines(True))

# 1. The spot's task template, as the chart renders it with the Gemini model, plus two changes.
rendered = template("templates/agent.yaml", ["durable.model=" + MODEL])
lines = rendered.splitlines()
start = next(i for i, l in enumerate(lines) if l.strip() == "task.yaml: |") + 1
body = [l[4:] if l.startswith("    ") else l for l in lines[start:]]
while body and not body[-1].strip():
    body.pop()
task = []
for l in body:
    if l.strip() == "env:":
        ind = l[: len(l) - len(l.lstrip())]
        task += [ind + "- " + a for a in LIMITS]  # the last arguments of `commands`
        task.append(l)
        task.append(ind + "- {name: GEMINI_API_KEY, value: replaced-by-egress}")
        continue
    task.append(l)
task_yaml = "\n".join(task) + "\n"
assert "--agent-model=" + MODEL in task_yaml and "GEMINI_API_KEY" in task_yaml and "__KUBE_TOKEN__" in task_yaml

# 2. The post-renderer patches.
deployment_patch = (
    "- op: replace\n"
    "  path: /spec/template/spec/containers/0/envFrom/0\n"
    "  value:\n"
    "    configMapRef:\n"
    "      name: alwayson-anthropic\n"
    "      optional: true\n"
    "- op: add\n"
    "  path: /spec/template/spec/containers/0/env/-\n"
    "  value:\n"
    "    name: GEMINI_API_KEY\n"
    "    valueFrom:\n"
    "      secretKeyRef:\n"
    "        name: alwayson-gemini\n"
    "        key: GEMINI_API_KEY\n"
    + "".join("- op: add\n  path: /spec/template/spec/containers/0/args/-\n  value: %s\n" % a for a in LIMITS)
)
configmap_patch = "- op: replace\n  path: /data/task.yaml\n  value: |\n" + indent(task_yaml, 4)

helmrelease_patch = (
    "- op: replace\n"
    "  path: /spec/values\n"
    "  value:\n"
    + indent(json.dumps(VALUES), 4) + "\n"
    "- op: add\n"
    "  path: /spec/postRenderers\n"
    "  value:\n"
    "    - kustomize:\n"
    "        patches:\n"
    "          - target:\n"
    "              kind: Deployment\n"
    "              name: alwayson\n"
    "            patch: |\n"
    + indent(deployment_patch, 14)
    + "          - target:\n"
    "              kind: ConfigMap\n"
    "              name: alwayson-agent-task\n"
    "            patch: |\n"
    + indent(configmap_patch, 14)
)
ops = [{"op": "add", "path": "/spec/resources/2/spec/patches", "value": [
    {"target": {"kind": "HelmRelease", "name": "alwayson", "namespace": "alwayson"}, "patch": helmrelease_patch}]}]
open(out + "/flux-overrides.json", "w").write(json.dumps(ops, indent=1) + "\n")

# 3. The spots' Gateway: the chart's own text (templates/task.yaml), plus the Gemini rule.
hook = template("templates/task.yaml", ["durable.model=" + MODEL])
hl = hook.splitlines()
a = next(i for i, l in enumerate(hl) if "cat > /tmp/agent-gateway.yaml <<Y" in l) + 1
b = next(i for i in range(a, len(hl)) if hl[i].strip() == "Y")
pad = len(hl[a]) - len(hl[a].lstrip())
gw = [l[pad:] for l in hl[a:b]]
i = next(i for i, l in enumerate(gw) if "hostnames: [api.anthropic.com]" in l) - 1
rule = [
    "  - https:",
    "      hostnames: [generativelanguage.googleapis.com]",
    "      effects:",
    "        replaceHeaders:",
    '        - {header: x-goog-api-key, credentialUri: "ate-secret://k8s.io/default/ax-system/alwayson-gemini/GEMINI_API_KEY"}',
]
assert gw[i].strip() == "- https:"
rule_pad = len(gw[i]) - len(gw[i].lstrip())
assert rule_pad == 2, "the chart's Gateway indentation changed"
gw = gw[:i] + rule + gw[i:]
header = (
    "# Lab 5: the AX Gateway the spots (AX Tasks made by the alwayson leader) bind.\n"
    "# It is the Gateway of chart alwayson 0.14.5 (templates/task.yaml), with one rule added: the\n"
    "# egress gateway puts the Gemini key on calls to generativelanguage.googleapis.com, as chart\n"
    "# 0.9.0 did. It holds no secret, only references to Secrets in ax-system that `make seed` made.\n"
    "#   ax --context kind-abox apply -f lab5/src/agent-gateway.yaml\n"
)
open(out + "/agent-gateway.yaml", "w").write(header + "\n".join(gw) + "\n")
open(out + "/spot-task-template.yaml", "w").write(task_yaml)
