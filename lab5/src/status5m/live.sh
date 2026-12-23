#!/usr/bin/env bash
# One live run of "status in 5 minutes" (lab 5, L5.2), printed as evidence: every step with its UTC
# time and exit code. It starts a worker, sends the request, optionally stops and starts the worker
# during the wait, waits for the result and prints the delivered file and the history.
#
# Usage: source scripts/env.sh && bash lab5/src/status5m/live.sh CASE
#   plain        the worker runs all the time
#   restart      the worker is stopped STOP_AT seconds after the request (default 120) and a new
#                one is started at START_AT (default 180): it is down in the wait, up when due
#   down-at-due  the worker is stopped at STOP_AT (default 60) and started at START_AT (default
#                the wait plus 90): it is down when the timer fires
# Env: STATUS5M_BIN      the binary (default .work/bin/status5m)
#      STATUS5M_ADDRESS  Temporal frontend (default 127.0.0.1:17233; start pf.sh first)
#      STATUS5M_AS       user the worker impersonates (default system:serviceaccount:lab5:status5m;
#                        "-" means none: the kubeconfig's own rights)
#      STATUS5M_OUT      where statuses are written (default .work/logs/l5.2-out)
#      WAIT              the wait (default 5m; a Go duration), STOP_AT, START_AT in seconds
# It stops only the worker processes it started itself, by their pid. A worker that is still
# running at the end is stopped too.
# Exit: 0 when the status was delivered; 1 otherwise.
set -uo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
case "${1:-}" in plain|restart|down-at-due) kind="$1" ;; *) sed -n '2,21p' "$0"; exit 2 ;; esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
bin="${STATUS5M_BIN:-$root/.work/bin/status5m}"
addr="${STATUS5M_ADDRESS:-127.0.0.1:17233}"
as="${STATUS5M_AS:-system:serviceaccount:lab5:status5m}"
out="${STATUS5M_OUT:-$root/.work/logs/l5.2-out}"
wait="${WAIT:-5m}"
checked="${STATUS5M_CHECKED:-$root/lab5/src/checked.sh}"
[ -x "$bin" ] || { echo "no binary at $bin: build it first" >&2; exit 1; }
(exec 3<>/dev/tcp/"${addr%:*}"/"${addr##*:}") 2>/dev/null || { echo "nothing listens on $addr: start pf.sh first" >&2; exit 1; }
# The wait in whole seconds, for the default stop and start times.
wait_s="$(python3 -I -c 'import re,sys
m=re.fullmatch(r"(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?", sys.argv[1])
print(sum(int(v or 0)*k for v,k in zip(m.groups(),(3600,60,1))) if m and any(m.groups()) else "")' "$wait")"
[ -n "$wait_s" ] || { echo "WAIT=$wait: want a duration like 5m or 90s" >&2; exit 2; }
case "$kind" in
  restart)     stop_at="${STOP_AT:-120}"; start_at="${START_AT:-180}" ;;
  down-at-due) stop_at="${STOP_AT:-60}";  start_at="${START_AT:-$((wait_s + 90))}" ;;
  plain)       stop_at=""; start_at="" ;;
esac
mkdir -p "$out"
id="status5m-$kind-$(date -u +%Y%m%d-%H%M%S)"
wlog="$out/$id.worker.log"
now() { date -u +%FT%TZ; }
step() { echo; echo "\$ $*"; echo "# $(now)"; }
wargs=(worker -address "$addr" -out "$out")
[ "$as" = "-" ] || wargs+=(-as "$as")
worker_pid=""
start_worker() {
  step "$bin ${wargs[*]} >> $wlog 2>&1 &"
  "$bin" "${wargs[@]}" >> "$wlog" 2>&1 &
  worker_pid=$!
  sleep 2
  if kill -0 "$worker_pid" 2>/dev/null; then echo "worker pid $worker_pid is running"; else echo "worker pid $worker_pid did not stay up"; worker_pid=""; fi
}
stop_worker() {
  [ -n "$worker_pid" ] || return 0
  step "kill $worker_pid   (the worker this script started)"
  kill "$worker_pid" 2>/dev/null; wait "$worker_pid" 2>/dev/null
  echo "# exit of the worker: $?"
  worker_pid=""
}
trap 'stop_worker >/dev/null 2>&1' EXIT

echo "================ status5m live run: $kind, wait $wait, workflow $id ($(now)) ================"
start_worker
[ -n "$worker_pid" ] || { tail -n 20 "$wlog"; exit 1; }

step "$bin start -address $addr -wait $wait -id $id -note 'L5.2 $kind'"
t0=$(date +%s)
"$bin" start -address "$addr" -wait "$wait" -id "$id" -note "L5.2 $kind"; rc=$?
echo "# exit: $rc"
[ "$rc" = 0 ] || exit 1
at() { local s=$(( t0 + $1 - $(date +%s) )); [ "$s" -le 0 ] || sleep "$s"; }

at 5
step "$bin state -address $addr -id $id"
"$bin" state -address "$addr" -id "$id"; echo "# exit: $?"

if [ -n "$stop_at" ]; then
  at "$stop_at"
  stop_worker
  if [ "$start_at" -gt "$wait_s" ]; then
    # The worker is down when the status is due: show that nothing was delivered at that time.
    at $(( wait_s + 20 ))
    step "ls $out/$id.txt   (20 s after the status was due, no worker running)"
    ls "$out/$id.txt" 2>&1; echo "# exit: $?"
    step "bash lab5/src/checked.sh $bin events -address $addr -id $id   (the timer has fired on the server; nothing ran after it)"
    bash "$checked" "$bin" events -address "$addr" -id "$id"; echo "# exit: $?"
  fi
  at "$start_at"
  start_worker
fi

step "$bin result -address $addr -id $id   (waits for the run to end)"
timeout $(( wait_s + 600 )) "$bin" result -address "$addr" -id "$id"; rc=$?
echo "# exit: $rc"

step "cat $out/$id.txt   (the delivered status)"
cat "$out/$id.txt" 2>&1; delivered=$?
echo "# exit: $delivered"

step "bash lab5/src/checked.sh $bin events -address $addr -id $id"
bash "$checked" "$bin" events -address "$addr" -id "$id"; echo "# exit: $?"

step "$bin replay -address $addr -id $id   (the recorded history replayed on the workflow code)"
"$bin" replay -address "$addr" -id "$id" 2>&1 | grep -v -E '^[0-9/: ]+(INFO|DEBUG) '; echo "# exit: ${PIPESTATUS[0]}"

step "cat $wlog | grep -E 'worker (started|stopped)'"
grep -E 'worker (started|stopped)' "$wlog"; echo "# exit: $?"
stop_worker
[ "$rc" = 0 ] && [ "$delivered" = 0 ]
