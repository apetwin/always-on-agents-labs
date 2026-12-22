#!/usr/bin/env bash
# Ask the chat API (POST /api/chat) of alwayson running as the AX Task "alwayson".
# The Task has no Service: its port 8090 is open only inside the sandbox. So the request is made
# from inside the sandbox with `ax ssh` (the Task needs spec.debug: true) and busybox wget, and
# the reply stream (Server-Sent Events: tool, text, done or error) is printed.
#
# Usage: source scripts/env.sh && bash lab4/src/task-chat.sh "question"
# Env: AX_BIN (default ~/.ax/bin/ax), AX_TASK (default alwayson), AX_CONTEXT (default kind-abox)
# Exit: 0 when the stream ended with "done"; 1 otherwise.
set -euo pipefail
if [ "$#" -ne 1 ]; then sed -n '2,9p' "$0"; exit 2; fi
: "${KUBECONFIG:?source scripts/env.sh first}"
ax="${AX_BIN:-$HOME/.ax/bin/ax}"; task="${AX_TASK:-alwayson}"; ctx="${AX_CONTEXT:-kind-abox}"
body="$(jq -cn --arg q "$1" '{messages:[{role:"user",text:$q}]}')"
out="$(mktemp)"; trap 'rm -f "$out"' EXIT
echo "request: $body"
echo "sent: $(date -u +%FT%TZ)"
"$ax" --context "$ctx" ssh "$task" -- wget -q -Y off -O - -T 300 \
  --header 'Content-Type: application/json' --post-data "$body" \
  http://127.0.0.1:8090/api/chat </dev/null | tee "$out" || true
echo
echo "received: $(date -u +%FT%TZ)"
echo "tools called: $(sed -n 's/^data: //p' "$out" | jq -r 'select(.type=="tool") | .tool' 2>/dev/null | paste -sd, -)"
grep -q '^event: done' "$out"
