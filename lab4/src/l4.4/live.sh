#!/usr/bin/env bash
# One timed run of a scheduled cluster report (lab 4, L4.4), printed step by step with the command,
# the UTC time and the exit code of each step.
#
# Usage: source scripts/env.sh && bash lab4/src/l4.4/live.sh CASE
#   chat     asks in alwayson's chat (lab2/src/chat.sh): "cluster report in 5 min".
#            Model calls: the chat's turns and at most 3 of the spot.
#   http     asks through POST /api/durable/report (schedule.sh); no chat model call.
#   restart  as http, and restarts the leader with "kubectl rollout restart" during the wait.
# Env: WAIT        seconds to wait, for http and restart (default 300). chat asks for 5 minutes.
#      RESTART_AT  seconds after the request at which the leader is restarted (default 60)
#      QUESTION    the chat message (default "cluster report in 5 min")
# Exit: 0 when Temporal's history shows the delivery within 30 seconds of the wait, counted from
#       the request; 1 otherwise.
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
case="${1:-}"
case "$case" in chat|http|restart) ;; *) sed -n '5,14p' "$0"; exit 2 ;; esac
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
wait_s="${WAIT:-300}"; [ "$case" = chat ] && wait_s=300
restart_at="${RESTART_AT:-60}"
question="${QUESTION:-cluster report in 5 min}"
lead=90; [ $(( wait_s / 2 )) -lt "$lead" ] && lead=$(( wait_s / 2 ))   # as ReportWorkflow does

step() { echo "\$ $*"; echo "# $(date -u +%FT%TZ)"; "$@" 2>&1; local rc=$?; echo "# exit: $rc"; echo; return "$rc"; }
since() { echo $(( $(date +%s) - t0 )); }
until_s() { local left=$(( $1 - $(since) )); if [ "$left" -gt 0 ]; then echo "# waiting ${left}s, until ${1}s after the request"; echo; sleep "$left"; fi; }
pods() { kubectl -n alwayson get pods -o custom-columns=NAME:.metadata.name,READY:.status.containerStatuses[0].ready,STARTED:.status.startTime,IMAGE:.spec.containers[0].image; }
newest_report() {
  bash "$root/lab5/src/temporal.sh" list-json \
    | jq -r '[.[] | select(.type.name == "ReportWorkflow")] | sort_by(.startTime) | last | .execution.workflowId // empty'
}

echo "================ L4.4 live run: $case, wait ${wait_s}s ($(date -u +%FT%TZ)) ================"
step pods
before="$(newest_report)"
sent="$(date -u +%FT%T.%3NZ)"; t0=$(date +%s)
echo "# request sent (this machine's clock): $sent"
if [ "$case" = chat ]; then
  step bash "$root/lab2/src/chat.sh" "$question" || { echo "RESULT: the chat request failed"; exit 1; }
else
  step bash "$here/schedule.sh" "$wait_s" || { echo "RESULT: the request failed"; exit 1; }
fi
sleep 2
id="$(newest_report)"
if [ -z "$id" ] || [ "$id" = "$before" ]; then
  echo "RESULT: no new ReportWorkflow in Temporal after the request (newest before: ${before:-none}, now: ${id:-none})"
  exit 1
fi
echo "# the report's workflow id: $id"; echo
step bash "$here/snapshot.sh" "$id" "just scheduled, $(since)s after the request"

if [ "$case" = restart ]; then
  until_s "$restart_at"
  step pods
  step kubectl -n alwayson rollout restart deploy/alwayson
  step kubectl -n alwayson rollout status deploy/alwayson --timeout=180s
  step pods
  step bash "$here/snapshot.sh" "$id" "after the leader restart, $(since)s after the request"
fi

if [ $(( wait_s - lead + 30 )) -gt "$(since)" ] && [ "$lead" -ge 60 ]; then
  until_s $(( wait_s - lead + 30 ))
  step bash "$here/snapshot.sh" "$id" "the spot should be at work, $(since)s after the request"
fi
until_s $(( wait_s + 20 ))
step bash "$here/snapshot.sh" "$id" "after the report was due, $(since)s after the request"

times="$(bash "$root/lab5/src/checked.sh" bash "$here/report-times.sh" "$id" 2>&1)"
line="$(grep 'delivery (first Deliver completed)' <<<"$times")"
at="$(sed -n 's/.*completed): *\([^ ]*\) .*/\1/p' <<<"$line")"
after="$(sed -n 's/.*(\([0-9.]*\) s after the request).*/\1/p' <<<"$line")"
echo "# request sent (this machine's clock):       $sent"
echo "$line"
if [ -z "$after" ]; then echo "RESULT: no delivery in the history of $id"; exit 1; fi
if [ -n "$at" ]; then
  echo "# from the sent time to the delivery: $(awk -v a="$(date -u -d "$at" +%s.%N)" -v b="$(date -u -d "$sent" +%s.%N)" 'BEGIN { printf "%.2f", a - b }') s (two clocks: this machine and the Temporal server)"
fi
if awk -v a="$after" -v w="$wait_s" 'BEGIN { d = a - w; if (d < 0) d = -d; exit !(d <= 30) }'; then
  echo "RESULT: $id was delivered ${after}s after the request; asked for ${wait_s}s; within 30 s"
  exit 0
fi
echo "RESULT: $id was delivered ${after}s after the request; asked for ${wait_s}s; NOT within 30 s"
exit 1
