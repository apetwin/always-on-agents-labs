#!/usr/bin/env bash
# Shows that the unit tests of the L4.4 change need the change (lab 4, L4.4, criterion 5).
#   1. the patched source: the tests of the scheduled report pass
#   2. the base commit plus only the new test file: the package does not build
#   3. the patched source with the two timer calls of ReportWorkflow replaced by a no-op:
#      the timing test fails
# The copies are made in a temporary directory; SRC is not changed.
# Usage: bash lab4/src/l4.4/prove-test.sh SRC      SRC: alwayson checkout with the patch applied
# Env: BASE (default 8ee46f37a5a1e73c726556356c1220f1c359fd73); Go caches as you set them
# Exit: 0 when 1 passes and 2 and 3 fail; 1 otherwise.
set -uo pipefail
src="$(cd "${1:?usage: prove-test.sh SRC}" && pwd)"
base="${BASE:-8ee46f37a5a1e73c726556356c1220f1c359fd73}"
tests='AReportComes|TheWaitComes|ALateSpot|AFailedSpot|TheReportTool|ClusterFacts|ToolSchemas'
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
short() { grep -E '^(--- |ok|FAIL|panic)|undefined|Error:|Messages:' | head -n 25; }

echo "== 1. patched source ($(git -C "$src" log -1 --format='%h %s')): go test ./internal/durable/ -run '$tests' -count=1 -v"
(cd "$src" && go test ./internal/durable/ -run "$tests" -count=1 -v 2>&1 | short; exit "${PIPESTATUS[0]}"); patched=$?
echo "exit: $patched"

echo
echo "== 2. base $base plus only internal/durable/report_test.go: go test ./internal/durable/ -count=1"
git clone -q "$src" "$tmp/base" && git -C "$tmp/base" checkout -q "$base" || { echo "cannot check out the base commit"; exit 1; }
cp "$src/internal/durable/report_test.go" "$tmp/base/internal/durable/"
(cd "$tmp/base" && go test ./internal/durable/ -count=1 2>&1 | short; exit "${PIPESTATUS[0]}"); onbase=$?
echo "exit: $onbase"

echo
echo "== 3. patched source without the timers: workflow.Sleep(ctx, d) -> error(nil) in internal/durable/report.go"
mkdir "$tmp/notimer" && (cd "$src" && git ls-files -co --exclude-standard | tar -cf - -T -) | tar -xf - -C "$tmp/notimer"
n="$(grep -cF 'workflow.Sleep(ctx, d)' "$tmp/notimer/internal/durable/report.go")"
[ "$n" = 2 ] || { echo "expected the timer call twice in report.go, found $n"; exit 1; }
sed -i 's/workflow\.Sleep(ctx, d)/error(nil)/' "$tmp/notimer/internal/durable/report.go"
diff "$src/internal/durable/report.go" "$tmp/notimer/internal/durable/report.go"
(cd "$tmp/notimer" && go test ./internal/durable/ -run 'AReportComes|TheWaitComes' -count=1 -v 2>&1 | short; exit "${PIPESTATUS[0]}"); notimer=$?
echo "exit: $notimer"

echo
if [ "$patched" = 0 ] && [ "$onbase" != 0 ] && [ "$notimer" != 0 ]; then
  echo "RESULT: the tests pass with the change, do not build on the base commit, and fail without the timers"
  exit 0
fi
echo "RESULT: not shown (patched=$patched base=$onbase notimer=$notimer)"
exit 1
