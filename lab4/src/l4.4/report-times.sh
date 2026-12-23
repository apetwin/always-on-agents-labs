#!/usr/bin/env bash
# The times of one scheduled cluster report (lab 4, L4.4), read from the history that Temporal
# keeps: the request, the timers, the spot (actor) steps and the delivery. One line per event that
# matters, then the request time, the delivery time and the seconds between them. No payload is
# printed. Run it through lab5/src/checked.sh when the output is saved:
#   source scripts/env.sh && bash lab5/src/checked.sh bash lab4/src/l4.4/report-times.sh ID
# Exit: 0 when the history holds a completed Deliver activity; 1 otherwise.
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
id="${1:?usage: report-times.sh WORKFLOW_ID}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
temporal="${TEMPORAL_SH:-$root/lab5/src/temporal.sh}"
out="$(bash "$temporal" history "$id" | jq -r '
  def secs: (.[0:19] + "Z" | fromdateiso8601) + ((capture("\\.(?<f>[0-9]+)Z$").f // "0") | "0." + . | tonumber);
  def short: sub("^EVENT_TYPE_"; "");
  (.events | map(select(.eventType | endswith("ACTIVITY_TASK_SCHEDULED"))
     | {key: (.eventId | tostring), value: .activityTaskScheduledEventAttributes.activityType.name}) | from_entries) as $act
  | [ .events[]
      | (.eventType | short) as $t
      | if   $t == "WORKFLOW_EXECUTION_STARTED" then [.eventTime, $t, .workflowExecutionStartedEventAttributes.workflowType.name]
        elif $t == "TIMER_STARTED"   then [.eventTime, $t, (.timerStartedEventAttributes.startToFireTimeout | tostring)]
        elif $t == "TIMER_FIRED"     then [.eventTime, $t, ""]
        elif $t == "ACTIVITY_TASK_SCHEDULED" then [.eventTime, $t, .activityTaskScheduledEventAttributes.activityType.name]
        elif $t == "ACTIVITY_TASK_COMPLETED" then [.eventTime, $t, $act[.activityTaskCompletedEventAttributes.scheduledEventId | tostring]]
        elif $t == "ACTIVITY_TASK_FAILED"    then [.eventTime, $t, $act[.activityTaskFailedEventAttributes.scheduledEventId | tostring]]
        elif $t == "ACTIVITY_TASK_TIMED_OUT" then [.eventTime, $t, $act[.activityTaskTimedOutEventAttributes.scheduledEventId | tostring]]
        elif $t == "START_CHILD_WORKFLOW_EXECUTION_INITIATED" then [.eventTime, $t, .startChildWorkflowExecutionInitiatedEventAttributes.workflowId]
        elif ($t | startswith("CHILD_WORKFLOW_EXECUTION_")) then [.eventTime, $t, ""]
        elif ($t | startswith("WORKFLOW_EXECUTION_")) and $t != "WORKFLOW_EXECUTION_SIGNALED" then [.eventTime, $t, ""]
        else empty end ] as $rows
  | ($rows[] | @tsv),
    ( ($rows | map(select(.[1] == "WORKFLOW_EXECUTION_STARTED")) | .[0][0]) as $asked
    | ($rows | map(select(.[1] == "ACTIVITY_TASK_COMPLETED" and .[2] == "Deliver")) | .[0][0]) as $delivered
    | ($rows | map(select(.[1] == "ACTIVITY_TASK_COMPLETED" and .[2] == "Spawn")) | .[0][0]) as $spawned
    | "# request (WORKFLOW_EXECUTION_STARTED):   \($asked)",
      (if $spawned then "# spot made and resumed (Spawn completed): \($spawned)  (\((($spawned | secs) - ($asked | secs)) * 100 | round / 100) s after the request)" else "# spot made and resumed (Spawn completed): not in the history" end),
      (if $delivered then "# delivery (first Deliver completed):      \($delivered)  (\((($delivered | secs) - ($asked | secs)) * 100 | round / 100) s after the request)" else "# delivery (first Deliver completed):      not in the history" end) )
')"
printf '%s\n' "$out"
grep -q 'delivery (first Deliver completed): .*after the request' <<<"$out"
