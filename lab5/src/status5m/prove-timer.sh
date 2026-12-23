#!/usr/bin/env bash
# Shows that the tests need the durable timer: runs them on the code as it is (must pass), then on
# a copy in which the one call that starts the timer, workflow.Sleep, is replaced by a no-op (must
# fail). The copy is made in a temporary directory; this directory is not changed.
# Usage: bash prove-timer.sh          (Go caches: set GOCACHE, GOMODCACHE, GOTMPDIR as you like)
# Exit: 0 when the tests pass with the timer and fail without it; 1 otherwise.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
call='workflow.Sleep(ctx, res.TimerFor)'

echo "== 1. with the timer: go test -count=1 ./..."
(cd "$here" && go test -count=1 ./...); with=$?
echo "exit: $with"

cp -r "$here"/. "$tmp"/
[ "$(grep -cF "$call" "$tmp/workflow.go")" = 1 ] || { echo "the timer call was not found exactly once in workflow.go"; exit 1; }
sed -i "s/workflow\.Sleep(ctx, res\.TimerFor)/error(nil)/" "$tmp/workflow.go"
echo
echo "== 2. the change made in the copy:"
diff "$here/workflow.go" "$tmp/workflow.go"
echo
echo "== 3. without the timer: go test -count=1 ./..."
(cd "$tmp" && go test -count=1 ./... 2>&1 | grep -E '^(--- |FAIL|ok|panic)|Error:|Messages:|collected before' | head -40; exit "${PIPESTATUS[0]}"); without=$?
echo "exit: $without"
echo
if [ "$with" = 0 ] && [ "$without" != 0 ]; then
  echo "RESULT: the tests pass with the timer and fail without it"
  exit 0
fi
echo "RESULT: not shown (with=$with, without=$without)"
exit 1
