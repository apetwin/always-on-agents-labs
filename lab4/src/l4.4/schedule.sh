#!/usr/bin/env bash
# Asks the alwayson leader for a cluster report after a wait, through its HTTP API (the same call
# the chat tool schedule_cluster_report makes; no model is used for the request). The API listens
# only inside the pod, so the request is made there with busybox wget.
# Usage: source scripts/env.sh && bash lab4/src/l4.4/schedule.sh [SECONDS]     (default 300)
# Prints the UTC time before and after the call and the answer: {"ID":"report-...","Due":"..."}.
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
seconds="${1:-300}"
case "$seconds" in ''|*[!0-9]*) echo "SECONDS must be a whole number" >&2; exit 2 ;; esac
body="{\"In\":$(( seconds * 1000000000 ))}"
echo "request: POST /api/durable/report $body"
echo "sent: $(date -u +%FT%TZ)"
kubectl -n alwayson exec deploy/alwayson -c alwayson -- wget -q -Y off -O - -T 30 \
  --header 'Content-Type: application/json' --post-data "$body" http://127.0.0.1:8090/api/durable/report
rc=$?
echo "received: $(date -u +%FT%TZ)"
exit "$rc"
