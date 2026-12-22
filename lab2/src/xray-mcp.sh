#!/usr/bin/env bash
# One MCP call to x-ray over Streamable HTTP. The bearer token is read from a file and is
# never printed and never placed on a command line.
#
# Usage: xray-mcp.sh [--save-token FILE] PATH TOKEN_FILE METHOD [PARAMS_JSON]
#   PATH         /mcp/admin  or  /mcp/t/<tenant>
#   TOKEN_FILE   file holding the bearer token, or "-" to send no Authorization header
#   METHOD       tools/list  or  tools/call
#   PARAMS_JSON  e.g. '{"name":"tenant_create","arguments":{"tenant":"alwayson"}}'
#   --save-token FILE   write the "token" field of the tool result to FILE (mode 600)
#
# Env: XRAY_URL  base URL of x-ray. If unset, the script port-forwards svc/xray (namespace
#                xray) to 127.0.0.1:18084 for the duration of the call; that needs KUBECONFIG
#                (source scripts/env.sh first).
# Exit: 0 when the call returned HTTP 200; 22 when x-ray refused it (the HTTP code is printed).
set -euo pipefail

save=""
if [ "${1:-}" = "--save-token" ]; then save="$2"; shift 2; fi
if [ "$#" -lt 3 ]; then sed -n '2,15p' "$0"; exit 2; fi
path="$1"; tokfile="$2"; method="$3"; params="${4:-}"
[ -n "$params" ] || params='{}'

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
mkdir -p "$root/.work"
tmp="$(mktemp -d "$root/.work/tmp.XXXXXX")"
pf=""
cleanup() { if [ -n "$pf" ]; then kill "$pf" 2>/dev/null || true; fi; rm -rf "$tmp"; }
trap cleanup EXIT

base="${XRAY_URL:-}"
if [ -z "$base" ]; then
  : "${KUBECONFIG:?source scripts/env.sh first}"
  # Never talk to a listener this script did not start: it would receive the request.
  port_open() { (exec 3<>/dev/tcp/127.0.0.1/18084) 2>/dev/null; }
  if port_open; then
    echo "127.0.0.1:18084 is already in use; stop that process first. Nothing was sent." >&2
    exit 1
  fi
  kubectl -n xray port-forward svc/xray 18084:80 >"$tmp/pf.log" 2>&1 &
  pf=$!
  for _ in $(seq 1 75); do
    if port_open || ! kill -0 "$pf" 2>/dev/null; then break; fi
    sleep 0.2
  done
  if ! kill -0 "$pf" 2>/dev/null || ! port_open; then
    echo "port-forward to 127.0.0.1:18084 failed. Nothing was sent." >&2
    head -c 300 "$tmp/pf.log" >&2
    exit 1
  fi
  base="http://127.0.0.1:18084"
fi

# The Authorization header goes to curl through a config on stdin (printf is a shell builtin).
auth() {
  if [ "$tokfile" != "-" ]; then
    printf 'header = "Authorization: Bearer %s"\n' "$(tr -d ' \r\n' < "$tokfile")"
  fi
}
# post BODY [SESSION_ID]: writes $tmp/body and $tmp/hdr, prints the HTTP status code.
post() {
  local sid=()
  if [ -n "${2:-}" ]; then sid=(-H "Mcp-Session-Id: $2"); fi
  auth | curl -sS -K - -o "$tmp/body" -D "$tmp/hdr" -w '%{http_code}' --max-time 60 \
    -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    ${sid[@]+"${sid[@]}"} --data "$1" "$base$path"
}
# The reply is plain JSON or one SSE "data:" line.
body() {
  if grep -q '^data: ' "$tmp/body"; then sed -n 's/^data: //p' "$tmp/body"; else cat "$tmp/body"; fi
}
mask() { sed -E 's/xat_[A-Za-z0-9_-]{8,}/xat_<redacted>/g'; }

code="$(post '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"lab-curl","version":"0"}}}')"
echo "POST $path initialize -> HTTP $code"
if [ "$code" != "200" ]; then head -c 300 "$tmp/body" | mask; echo; exit 22; fi
session="$(tr -d '\r' < "$tmp/hdr" | awk -F': ' 'tolower($1)=="mcp-session-id"{print $2}')"
post '{"jsonrpc":"2.0","method":"notifications/initialized"}' "$session" >/dev/null

req="$(jq -cn --arg m "$method" --argjson p "$params" '{jsonrpc:"2.0",id:2,method:$m,params:$p}')"
echo "request: $req"
code="$(post "$req" "$session")"
echo "POST $path $method -> HTTP $code"
if [ "$code" != "200" ]; then head -c 300 "$tmp/body" | mask; echo; exit 22; fi

if [ -n "$save" ]; then
  # /workspaces carries default ACLs that override umask, so set the modes explicitly.
  # An existing token file is replaced only when the result really holds a token.
  install -m 600 /dev/null "$tmp/token"
  body | jq -r '(.result.content[0].text // "") | (try fromjson catch {}) | if type == "object" then (.token // empty) else empty end' > "$tmp/token"
  if [ -s "$tmp/token" ]; then
    mkdir -p "$(dirname "$save")"; chmod 700 "$(dirname "$save")"
    mv -f "$tmp/token" "$save"; chmod 600 "$save"
    echo "token written to $save ($(wc -c < "$save") bytes, value not shown)"
  else
    echo "no token in the result; $save left as it was"
  fi
fi
# Tool results carry JSON as text: unpack it so it reads well, and blank any token field.
body | jq '(.result.content[]? | select(.type == "text") | .text) |= (. as $t | try (fromjson | if type == "object" and has("token") then .token = "<redacted>" else . end) catch $t)' | mask
