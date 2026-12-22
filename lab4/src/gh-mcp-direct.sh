#!/usr/bin/env bash
# One tools/call to the github-mcp-server binary inside the alwayson pod, over stdio and without
# the model. It shows whether that server can reach api.github.com from the pod: it is the same
# binary, with the same environment and the same file system, as the server alwayson starts
# (--mcp-server=gh=cmd:github-mcp-server stdio --read-only). Nothing is written anywhere.
#
# Usage: source scripts/env.sh && bash lab4/src/gh-mcp-direct.sh
# Prints one JSON line: {"isError":true|false,"first":"<start of the tool result>"}.
# Exit: 0 the call returned a result without isError; 1 otherwise.
set -euo pipefail
: "${KUBECONFIG:?source scripts/env.sh first}"
init='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"lab-stdio","version":"0"}}}'
inited='{"jsonrpc":"2.0","method":"notifications/initialized"}'
call='{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_file_contents","arguments":{"owner":"triageagent-dev","repo":"alwayson","path":"README.md"}}}'
# The server answers on stdout and exits when stdin closes; 25 s is the time allowed for the call.
out="$({ printf '%s\n' "$init" "$inited" "$call"; sleep 25; } \
  | kubectl -n alwayson exec -i deploy/alwayson -c alwayson -- github-mcp-server stdio --read-only 2>/dev/null \
  | jq -c 'select(.id==2) | {isError: (.result.isError // (has("error"))), first: ((.result.content[0] // .error // "") | tostring | .[0:400])}' || true)"
if [ -z "$out" ]; then echo '{"isError":true,"first":"no answer to the tools/call within 25 s"}'; exit 1; fi
echo "$out"
[ "$(echo "$out" | jq -r .isError)" = "false" ]
