#!/usr/bin/env bash
# The Temporal CLI that is inside the cluster's Temporal pod (abox feat/temporal-demo, Makefile:
# `kubectl -n temporal exec deploy/temporal -- temporal workflow ...`). Read-only commands only.
#
# Usage: source scripts/env.sh && bash lab5/src/temporal.sh COMMAND [WORKFLOW_ID]
#   list            the workflows of namespace "default", newest first (table)
#   list-json       the same as JSON
#   describe ID     one workflow: type, task queue, status, start and close time, pending work
#   events ID       the history as one line per event: id, time, type, name of what it started
#   history ID      the full history as JSON. It holds prompts and tool results: pipe it through
#                   scripts/redact.sh before it is saved
#   status ID       the workflow's own answer to the query "status" (state, hypothesis, report, steps)
# Exit: the exit code of the CLI.
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
t() { kubectl -n temporal exec deploy/temporal -- temporal "$@"; }
cmd="${1:-}"; id="${2:-}"
need_id() { [ -n "$id" ] || { echo "a workflow id is needed" >&2; exit 2; }; }
case "$cmd" in
  list)      t workflow list --limit 100 ;;
  list-json) t workflow list --limit 100 -o json ;;
  describe)  need_id; t workflow describe -w "$id" ;;
  history)   need_id; t workflow show -w "$id" -o json ;;
  status)    need_id; t workflow query -w "$id" --name status ;;
  events)    need_id
    t workflow show -w "$id" -o json | jq -r '
      .events[] | [ (.eventId|tostring), .eventTime, .eventType,
        ( .workflowExecutionStartedEventAttributes.workflowType.name
          // .activityTaskScheduledEventAttributes.activityType.name
          // .startChildWorkflowExecutionInitiatedEventAttributes.workflowType.name
          // .timerStartedEventAttributes.startToFireTimeout
          // .workflowExecutionSignaledEventAttributes.signalName
          // .markerRecordedEventAttributes.markerName
          // "" ) ] | @tsv' ;;
  *) sed -n '5,13p' "$0"; exit 2 ;;
esac
