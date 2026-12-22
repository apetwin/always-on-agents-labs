#!/usr/bin/env bash
# Runs the sample Task of the AX documentation (lab4/src/simple-task.yaml) through its life cycle
# on the abox cluster and prints what the cluster side shows after each step:
#   created -> running (a command runs inside) -> idle -> suspended -> resumed -> deleted
# After each step it prints: the task list, `ax describe task` (state and conditions), the
# Substrate actor, the actor's lifecycle events, the workers, the lines ax-server logged about
# the task, and the Kubernetes Events since the start.
#
# Usage: source scripts/env.sh && bash lab4/src/sandbox-lifecycle.sh
# Env: IDLE_WAIT  seconds to leave the task alone in the "idle" step (default 120)
# Exit: 0 when every step command succeeded; 1 otherwise.
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
export PATH="$HOME/.ax/bin:$HOME/.local/bin:$PATH"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
manifest="$root/lab4/src/simple-task.yaml"
task=simple-task
ctx=kind-abox
idle="${IDLE_WAIT:-120}"
fail=0
[ "$(kubectl config current-context)" = "$ctx" ] || { echo "current context is not $ctx"; exit 1; }
start="$(date -u +%FT%TZ)"

# run LIMIT_SECONDS COMMAND...: prints the command, the UTC time, the output and the exit code.
run() {
  local limit="$1"; shift
  echo "\$ $*"; echo "# $(date -u +%FT%TZ)"
  timeout "$limit" "$@" 2>&1; local rc=$?
  echo "# exit: $rc"; echo
  return $rc
}
# must: like run, and a failure marks the whole script as failed.
must() { run "$@" || fail=1; }
state() {
  echo "================ after step: $1 ($(date -u +%FT%TZ)) ================"
  run 60 ax --context "$ctx" get tasks
  run 60 ax --context "$ctx" describe task "$task"
  run 60 kubectl ate get actor "$task" -a default -o yaml
  run 30 kubectl ate logs actor "$task" -a default --source lifecycle
  run 60 kubectl ate get worker
  run 60 bash -c "kubectl -n ax-system logs deploy/ax-server --since-time=$start | grep -F '$task' | tail -n 40"
  run 60 bash -c "kubectl get events -A --sort-by=.lastTimestamp -o custom-columns=LAST:.lastTimestamp,NS:.metadata.namespace,TYPE:.type,REASON:.reason,OBJECT:.involvedObject.name,MESSAGE:.message | awk -v s='$start' 'NR==1 || (\$1 ~ /^20[0-9][0-9]-/ && \$1 >= s)' | tail -n 25"
}

if ax --context "$ctx" get tasks 2>/dev/null | awk '{print $1}' | grep -qx "$task"; then
  echo "task $task already exists; delete it first: ax --context $ctx delete task $task"; exit 1
fi

echo "#### step 1: created"
must 120 ax --context "$ctx" apply -f "$manifest"
state created

echo "#### step 2: running, and a command runs inside the sandbox"
must 420 ax --context "$ctx" resume task "$task"
must 120 ax --context "$ctx" ssh "$task" -- sh -c 'echo "inside the sandbox: $(hostname)"; uname -a; ls -la /workspace; date -u +%FT%TZ > /workspace/marker.txt; cat /workspace/marker.txt'
run 30 kubectl ate logs actor "$task" -a default --source containers
state running

echo "#### step 3: idle (the task's own command has exited; nothing touches the task for ${idle}s)"
sleep "$idle"
state idle

echo "#### step 4: suspended"
must 420 ax --context "$ctx" suspend task "$task"
state suspended

echo "#### step 5: resumed (the file written in step 2 must still be there)"
must 420 ax --context "$ctx" resume task "$task"
must 120 ax --context "$ctx" ssh "$task" -- sh -c 'cat /workspace/marker.txt; ls -la /workspace'
state resumed

echo "#### step 6: deleted"
must 420 ax --context "$ctx" delete task "$task"
run 60 ax --context "$ctx" get tasks
run 60 ax --context "$ctx" describe task "$task"
run 60 kubectl ate get actor -A
run 60 kubectl ate get worker
run 60 bash -c "kubectl -n ax-system logs deploy/ax-server --since-time=$start | grep -F '$task' | tail -n 60"
echo "#### finished: $(date -u +%FT%TZ), failed step commands: $fail"
exit "$fail"
