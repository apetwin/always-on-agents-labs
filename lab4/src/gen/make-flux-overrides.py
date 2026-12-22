"""Generates flux-overrides.json: a JSON patch for the Flux ResourceSet flux-system/releases.

It replaces the patches list of resource 2 (the Kustomization "releases", bootstrap/flux.tf:99-113
of abox feat/ax-studio) with two entries:
  1. HelmRelease ego/ego: chart version 0.9.3 (0.8.3 is not in the registry) - same as lab2.
  2. HelmRelease alwayson/alwayson: the lab 4 fix for the pod instance.
Run: python3 -I gen/make-flux-overrides.py > flux-overrides.json
"""
import json

deployment_patch = """\
- op: add
  path: /spec/template/spec/containers/0/args/-
  value: --log-level=debug
- op: add
  path: /spec/template/spec/containers/0/args/-
  value: --model-limit=default=rpm:10,rpd:200
- op: add
  path: /spec/template/spec/containers/0/args/-
  value: --model-limit=gemini-3.8-flash=rpm:10,rpd:500
- op: add
  path: /spec/template/spec/containers/0/volumeMounts/-
  value:
    name: ca-bundle
    mountPath: /etc/ssl/certs
    readOnly: true
- op: add
  path: /spec/template/spec/volumes/-
  value:
    name: ca-bundle
    configMap:
      name: alwayson-ca
"""

def indent(text, n):
    pad = " " * n
    return "".join(pad + line if line.strip() else line for line in text.splitlines(True))

helmrelease_patch = (
    "- op: add\n"
    "  path: /spec/values\n"
    "  value:\n"
    "    task:\n"
    "      enabled: false\n"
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
)

ego_patch = '- op: replace\n  path: /spec/chart/spec/version\n  value: "0.9.3"\n'

ops = [{
    "op": "add",
    "path": "/spec/resources/2/spec/patches",
    "value": [
        {"target": {"kind": "HelmRelease", "name": "ego", "namespace": "ego"}, "patch": ego_patch},
        {"target": {"kind": "HelmRelease", "name": "alwayson", "namespace": "alwayson"}, "patch": helmrelease_patch},
    ],
}]
print(json.dumps(ops, indent=1))
