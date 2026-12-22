#!/usr/bin/env bash
# Ask alwayson's chat API (POST /api/chat) and print the reply stream as it arrives:
# Server-Sent Events of type tool (a tool call with its arguments), text, done or error.
#
# Usage: chat.sh "question"              one user message
#        chat.sh --messages FILE.json    a full body {"messages":[{"role":"user","text":"..."},...]}
#
# Env: ALWAYSON_URL  base URL of alwayson. If unset, the script port-forwards svc/alwayson
#                    (namespace alwayson) to 127.0.0.1:18090 for the duration of the call; that
#                    needs KUBECONFIG (source scripts/env.sh first).
# Exit: 0 when the stream ended with "done"; 1 on "error" or when no "done" arrived.
set -euo pipefail

if [ "$#" -lt 1 ]; then sed -n '2,11p' "$0"; exit 2; fi
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
mkdir -p "$root/.work"
tmp="$(mktemp -d "$root/.work/tmp.XXXXXX")"
pf=""
cleanup() { if [ -n "$pf" ]; then kill "$pf" 2>/dev/null || true; fi; rm -rf "$tmp"; }
trap cleanup EXIT

if [ "$1" = "--messages" ]; then
  jq -c . "$2" > "$tmp/req.json"
else
  jq -cn --arg q "$1" '{messages:[{role:"user",text:$q}]}' > "$tmp/req.json"
fi

base="${ALWAYSON_URL:-}"
if [ -z "$base" ]; then
  : "${KUBECONFIG:?source scripts/env.sh first}"
  # Never talk to a listener this script did not start: it would receive the request.
  port_open() { (exec 3<>/dev/tcp/127.0.0.1/18090) 2>/dev/null; }
  if port_open; then
    echo "127.0.0.1:18090 is already in use; stop that process first. Nothing was sent." >&2
    exit 1
  fi
  kubectl -n alwayson port-forward svc/alwayson 18090:8090 >"$tmp/pf.log" 2>&1 &
  pf=$!
  for _ in $(seq 1 75); do
    if port_open || ! kill -0 "$pf" 2>/dev/null; then break; fi
    sleep 0.2
  done
  if ! kill -0 "$pf" 2>/dev/null || ! port_open; then
    echo "port-forward to 127.0.0.1:18090 failed. Nothing was sent." >&2
    head -c 300 "$tmp/pf.log" >&2
    exit 1
  fi
  base="http://127.0.0.1:18090"
fi

echo "request: $(cat "$tmp/req.json")"
echo "sent: $(date -u +%FT%TZ)"
curl -sS -N --max-time 300 -H 'Content-Type: application/json' --data @"$tmp/req.json" \
  "$base/api/chat" | tee "$tmp/stream"
echo
echo "received: $(date -u +%FT%TZ)"
echo "tools called: $(sed -n 's/^data: //p' "$tmp/stream" | jq -r 'select(.type=="tool") | .tool' | paste -sd, -)"
grep -q '^event: done' "$tmp/stream"
