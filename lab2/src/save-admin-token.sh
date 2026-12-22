#!/usr/bin/env bash
# Saves x-ray's first admin token from the pod log to .work/secrets/xray-admin.token (mode 600)
# without showing it. x-ray prints the token once, on its first start (README of abox, branch
# kagent-1.0, "Tokens and the model key"). An already saved token is never overwritten.
#
# Usage: source scripts/env.sh && bash lab2/src/save-admin-token.sh
#        LOG_FILE=path bash lab2/src/save-admin-token.sh   (read a saved log instead of the pod)
# Exit: 0 token saved or already there; 1 the log does not hold the token line.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
dir="$root/.work/secrets"; out="$dir/xray-admin.token"
# /workspaces carries default ACLs that override umask, so set the modes explicitly.
mkdir -p "$dir"; chmod 700 "$dir"
if [ -s "$out" ]; then echo "admin token already saved ($(wc -c < "$out") bytes, value not shown)"; exit 0; fi
install -m 600 /dev/null "$out.new"
pick() { awk '/X-Ray: no working admin/{f=1; next} f && $1 ~ /^xat_/ {print $1; exit}'; }
if [ -n "${LOG_FILE:-}" ]; then
  pick < "$LOG_FILE" > "$out.new"
else
  : "${KUBECONFIG:?source scripts/env.sh first}"
  kubectl -n xray logs deploy/xray -c xray 2>/dev/null | pick > "$out.new" || true
  if [ ! -s "$out.new" ]; then
    kubectl -n xray logs deploy/xray -c xray --previous 2>/dev/null | pick > "$out.new" || true
  fi
fi
if [ -s "$out.new" ]; then
  mv -f "$out.new" "$out"; chmod 600 "$out"
  echo "admin token saved ($(wc -c < "$out") bytes, value not shown)"
else
  rm -f "$out.new"
  echo "no admin token line in the x-ray log"; exit 1
fi
