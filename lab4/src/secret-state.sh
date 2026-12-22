#!/usr/bin/env bash
# Says, for each key alwayson uses, whether its Secret holds a real value or the placeholder
# "unset" that abox's scripts/seed.sh writes when the variable was not set. Prints names only;
# a value is compared inside the shell and never printed.
# Usage: source scripts/env.sh && bash lab4/src/secret-state.sh
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
for item in \
  alwayson/alwayson-xray/MCP_XRAY_TOKEN \
  ax-system/alwayson-ate-xray/MCP_XRAY_TOKEN \
  alwayson/alwayson-gemini/GEMINI_API_KEY \
  ax-system/alwayson-gemini/GEMINI_API_KEY \
  alwayson/alwayson-github/GITHUB_PERSONAL_ACCESS_TOKEN \
  ax-system/alwayson-github/GITHUB_PERSONAL_ACCESS_TOKEN; do
  IFS=/ read -r ns name key <<<"$item"
  if ! kubectl -n "$ns" get secret "$name" >/dev/null 2>&1; then echo "$item: Secret not found"; continue; fi
  value="$(kubectl -n "$ns" get secret "$name" -o jsonpath="{.data.$key}" | base64 -d 2>/dev/null)"
  if [ -z "$value" ]; then echo "$item: empty"
  elif [ "$value" = "unset" ]; then echo "$item: placeholder (unset)"
  else echo "$item: set (value not shown)"; fi
done
unset value
