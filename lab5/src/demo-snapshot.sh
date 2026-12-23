#!/usr/bin/env bash
# Prints what the cluster shows about the demo (abox feat/temporal-demo, alwayson/demo/demo-web.yaml)
# at this moment: the demo workload, its Application, the events of namespace default, alwayson's
# issues, the Temporal workflows and the AX Tasks (spots). Changes nothing.
# Kubernetes Events expire after an hour, so run it soon after each step of the demo.
#
# Usage: source scripts/env.sh && bash lab5/src/demo-snapshot.sh "label of the moment"
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
export PATH="$HOME/.ax/bin:$HOME/.local/bin:$PATH"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run() { echo "\$ $*"; echo "# $(date -u +%FT%TZ)"; timeout 90 "$@" 2>&1; echo "# exit: $?"; echo; }
echo "================ snapshot: ${1:-unnamed} ($(date -u +%FT%TZ)) ================"
run kubectl -n default get deploy,rs,pods -l app=demo-web -o wide
run bash -c "kubectl -n default get deploy demo-web -o json | jq -c '{image: .spec.template.spec.containers[0].image, status: (.status | {replicas, readyReplicas, unavailableReplicas}), conditions: [.status.conditions[]? | {type, status, reason}]}'"
run bash -c "kubectl -n default get applications.app.k8s.io demo-web -o json | jq -c '.status'"
run bash -c "kubectl -n default get events --sort-by=.lastTimestamp -o custom-columns=LAST:.lastTimestamp,TYPE:.type,REASON:.reason,OBJECT:.involvedObject.name,MESSAGE:.message | tail -n 25"
run bash -c "kubectl -n alwayson exec deploy/alwayson -c alwayson -- wget -q -Y off -O - -T 20 http://127.0.0.1:8090/api/issues | head -c 6000"
run bash "$here/temporal.sh" list
run ax --context kind-abox get tasks
