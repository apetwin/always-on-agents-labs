"""Generates lab4/src/l4.4/flux-overrides.json from lab5/src/flux-overrides.json.

The lab 5 file patches the Flux ResourceSet flux-system/releases so that HelmRelease
alwayson/alwayson runs on Gemini (see lab5/src/gen/make-overrides.py). This one keeps all of that
and adds, for L4.4:
  - the leader's image: IMAGE, a local image loaded into the kind nodes (the spots' Task template
    keeps the published image by digest);
  - quiet background loops, so that the model is called only for what the lab asks:
      --reflection=false                     the in-pod reflection loop (alwayson docs/flags.md)
      durable.reflectionInterval: "0"        chart value -> --spot-reflection-interval=0
      durable.reasoningInterval: "0"         chart value -> --reasoning-interval=0
      durable.rsi.mode: "off"                chart value -> --rsi-mode=off

Usage: python3 -I lab4/src/l4.4/gen/make-overrides.py LAB5_OVERRIDES IMAGE OUT
"""
import json, sys

src, image, out = sys.argv[1], sys.argv[2], sys.argv[3]
ops = json.load(open(src))
assert len(ops) == 1 and ops[0]["path"] == "/spec/resources/2/spec/patches", "unexpected lab 5 overrides"
entry = ops[0]["value"][0]
assert entry["target"] == {"kind": "HelmRelease", "name": "alwayson", "namespace": "alwayson"}
patch = entry["patch"]

old_values = '{"avatar": {"id": ""}, "task": {"enabled": false}, "durable": {"model": "gemini-3.8-flash"}}'
assert patch.count(old_values) == 1, "the values line of the lab 5 overrides changed"
new_values = json.dumps({
    "avatar": {"id": ""}, "task": {"enabled": False},
    "durable": {"model": "gemini-3.8-flash", "reflectionInterval": "0", "reasoningInterval": "0", "rsi": {"mode": "off"}},
})
patch = patch.replace(old_values, new_values)

# The Deployment patch: after the last --model-limit argument, add the image and --reflection=false.
anchor = (
    "              - op: add\n"
    "                path: /spec/template/spec/containers/0/args/-\n"
    "                value: --model-limit=gemini-3.8-flash=rpm:10,rpd:500\n"
)
assert patch.count(anchor) == 1, "the Deployment patch of the lab 5 overrides changed"
extra = (
    "              - op: add\n"
    "                path: /spec/template/spec/containers/0/args/-\n"
    "                value: --reflection=false\n"
    "              - op: replace\n"
    "                path: /spec/template/spec/containers/0/image\n"
    "                value: %s\n" % image
)
patch = patch.replace(anchor, anchor + extra)
entry["patch"] = patch
open(out, "w").write(json.dumps(ops, indent=1) + "\n")
print("wrote", out, "leader image:", image)
