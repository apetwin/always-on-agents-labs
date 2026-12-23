#!/usr/bin/env bash
# Checks lab1/README.md against the web: every link answers 200, and every phrase the note puts in
# quotation marks is on the page it is attributed to.
# Usage: bash lab1/src/check.sh [README]        (default: lab1/README.md next to this folder)
# Exit: 0 when every link is 200 and every phrase was found; 1 otherwise.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readme="${1:-$here/../README.md}"
ua='Mozilla/5.0 (lab link check)'
bad=0
echo "== first line"
head -n 1 "$readme"
echo "== links: HTTP status after redirects"
while read -r u; do
  code="$(curl -s -o /dev/null -L --max-time 30 -A "$ua" -w '%{http_code}' "$u")"
  echo "$code $u"
  [ "$code" = 200 ] || bad=$((bad + 1))
done < <(grep -o 'https://[^>) ]*' "$readme" | sort -u)
echo "== quoted phrases: times found in the page text (must be 1 or more)"
phrase() {
  local n
  n="$(curl -s -L --max-time 30 -A "$ua" "$1" | tr '\n' ' ' \
    | sed "s/<[^>]*>//g; s/&nbsp;/ /g; s/&#x27;/'/g; s/&quot;/\"/g; s/  */ /g" | grep -c -F "$2")"
  echo "$n  [$2]  $1"
  [ "$n" -ge 1 ] || bad=$((bad + 1))
  grep -q -F "$2" <(tr '\n' ' ' < "$readme" | sed 's/  */ /g') || { echo "   not in the README any more: [$2]"; bad=$((bad + 1)); }
}
phrase https://raw.githubusercontent.com/agent-substrate/substrate/main/README.md 'zero-trust runtime for sandboxed agents'
phrase https://raw.githubusercontent.com/agent-substrate/substrate/main/README.md 'snapshots idle actors out of memory and restores them when a request arrives'
phrase https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents 'general-purpose agent harness'
phrase https://www.anthropic.com/engineering/building-effective-agents 'where LLMs and tools are orchestrated through predefined code paths'
phrase https://docs.temporal.io/workflows 'has to make the same decisions when given the same history'
echo "== words: $(wc -w < "$readme")"
echo "RESULT: $bad problem(s)"
[ "$bad" -eq 0 ]
