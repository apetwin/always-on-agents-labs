#!/usr/bin/env bash
# Runs a command and prints its output only if lab5/src/check-history.py finds nothing
# secret-looking in it (base64 payloads are decoded for the check). Otherwise it prints the counts
# only. The output is held in a shell variable, never in a file.
# Usage: bash lab5/src/checked.sh COMMAND [ARG...]
# Exit: the command's exit code, or 3 if the output was withheld.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$("$@" 2>&1)"; rc=$?
if report="$(printf '%s' "$out" | python3 -I "$here/check-history.py")"; then
  printf '%s\n' "$out"
  echo "(checked: no secret-looking text)"
  exit "$rc"
fi
echo "output withheld; counts only:"
printf '%s\n' "$report"
exit 3
