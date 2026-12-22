#!/usr/bin/env bash
# Appends one command and its output to a work log, in the format the evidence files use:
#   $ command / # UTC time / output / # exit: N
# The output goes through scripts/redact.sh before it is written.
# Usage: bash lab4/src/cap.sh LOGFILE 'command with | pipes'
set -uo pipefail
if [ "$#" -ne 2 ]; then sed -n '2,5p' "$0"; exit 2; fi
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
mkdir -p "$(dirname "$1")"
{ echo "\$ $2"; echo "# $(date -u +%FT%TZ)"; bash -c "$2" 2>&1; echo "# exit: $?"; echo; } \
  | bash "$root/scripts/redact.sh" >> "$1"
tail -n 40 "$1"
