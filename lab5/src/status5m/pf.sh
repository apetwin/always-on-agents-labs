#!/usr/bin/env bash
# Keeps a port-forward from 127.0.0.1:PORT to the Temporal frontend of the lab cluster
# (svc/temporal in namespace temporal, port 7233) until this script is stopped. If kubectl's
# port-forward ends by itself, it is started again after a second; a Temporal client reconnects by
# itself. Stop it with `kill PID` of this script: it then stops its kubectl too.
# Usage: source scripts/env.sh && bash lab5/src/status5m/pf.sh [PORT]      (default 17233)
set -u
: "${KUBECONFIG:?source scripts/env.sh first}"
port="${1:-17233}"
if (exec 3<>/dev/tcp/127.0.0.1/"$port") 2>/dev/null; then
  echo "127.0.0.1:$port is already in use; nothing started" >&2
  exit 1
fi
child=""
trap '[ -n "$child" ] && kill "$child" 2>/dev/null; exit 0' TERM INT
echo "$(date -u +%FT%TZ) pf.sh pid=$$ port=$port"
while true; do
  kubectl -n temporal port-forward svc/temporal "$port:7233" &
  child=$!
  wait "$child"
  echo "$(date -u +%FT%TZ) port-forward ended (exit $?); starting it again"
  sleep 1
done
