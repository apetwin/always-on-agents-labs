#!/usr/bin/env bash
# Prints what the cluster holds about one scheduled cluster report (lab 4, L4.4): its state and text
# as the leader's API gives them, the leader's log lines about it, its times from Temporal's
# history, and the trace of its spot (the AX Task and Substrate actor "ao-report-..."). Changes
# nothing. Each block has the command, the UTC time and the exit code.
# Usage: source scripts/env.sh && bash lab4/src/l4.4/snapshot.sh WORKFLOW_ID "label of the moment"
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
id="${1:?usage: snapshot.sh WORKFLOW_ID [LABEL]}"
export PATH="$HOME/.ax/bin:$HOME/.local/bin:$PATH"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
run() { echo "\$ $*"; echo "# $(date -u +%FT%TZ)"; timeout 120 "$@" 2>&1; echo "# exit: $?"; echo; }
echo "================ report $id: ${2:-unnamed} ($(date -u +%FT%TZ)) ================"
run bash -c "kubectl -n alwayson get pods -o custom-columns=NAME:.metadata.name,READY:.status.containerStatuses[0].ready,STARTED:.status.startTime,IMAGE:.spec.containers[0].image,RESTARTS:.status.containerStatuses[0].restartCount"
run bash -o pipefail -c "kubectl -n alwayson exec --pod-running-timeout=20s deploy/alwayson -c alwayson -- wget -q -Y off -O - -T 30 http://127.0.0.1:8090/api/durable/rca/$id | jq ."
run bash -c "kubectl -n alwayson logs --pod-running-timeout=20s deploy/alwayson --since=30m | grep -E 'cluster report delivered|leader started' | cut -c1-2500"
run bash "$root/lab5/src/checked.sh" bash "$here/report-times.sh" "$id"
run bash "$root/lab5/src/checked.sh" bash "$root/lab5/src/temporal.sh" describe "$id"
# The spot of this report: the name is in the state above (Agent) and in the history (Spawn).
spot="$(kubectl -n alwayson exec --pod-running-timeout=20s deploy/alwayson -c alwayson -- wget -q -Y off -O - -T 30 "http://127.0.0.1:8090/api/durable/rca/$id" 2>/dev/null | jq -r '.Agent // empty')"
echo "# spot of this report: ${spot:-not known yet}"
echo
run bash -c "ax --context kind-abox get tasks | grep -E 'NAME|ao-report-'"
run bash -c "kubectl ate get actor -a default 2>/dev/null | grep -E 'NAME|ao-report-'"
if [ -n "$spot" ]; then
  run bash -c "kubectl -n ax-system logs deploy/ax-server --since=30m | grep -F '$spot' | cut -c1-400"
  run bash -c "kubectl -n ate-system logs -l app=ate-api-server -c ate-api-server --tail=-1 --since=30m | grep -F 'Actor state changed' | grep -F '$spot' | jq -c '{time, actor: .[\"ate.actor.name\"], operation: .[\"ate.actor.operation.name\"], state: .[\"ate.actor.state\"]}'"
fi
