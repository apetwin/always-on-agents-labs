#!/usr/bin/env bash
# Scans the files git would commit (tracked + untracked, minus ignored) for secret-looking text.
# Exit 0: nothing found. Exit 1: findings (file:line, value never printed). Run before every commit.

set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2

patterns='gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xat_[A-Za-z0-9_-]{16,}|sk-[A-Za-z0-9_-]{24,}|AIza[A-Za-z0-9_-]{30,}|eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|client-key-data:[[:space:]]*[A-Za-z0-9+/=]{20,}|[Bb]earer[[:space:]]+[A-Za-z0-9._~+/=-]{20,}'

found=0
while IFS= read -r -d '' file; do
  [ -f "$file" ] || continue
  case "$file" in scripts/scan-secrets.sh|scripts/redact.sh) continue ;; esac
  hits="$(grep -I -n -E -e "$patterns" -- "$file" 2>/dev/null | cut -d: -f1 | tr '\n' ' ')"
  if [ -n "$hits" ]; then
    echo "SECRET-LIKE TEXT: $file lines: $hits"
    found=1
  fi
done < <(git ls-files -z --cached --others --exclude-standard)

# The literal values of the known key variables must not appear anywhere either.
for name in GEMINI_API_KEY GITHUB_PERSONAL_ACCESS_TOKEN GITHUB_TOKEN GH_TOKEN OPENAI_API_KEY \
            ANTHROPIC_API_KEY XRAY_ADMIN_TOKEN MCP_XRAY_TOKEN RUNWAY_API_TOKEN; do
  value="${!name:-}"
  [ "${#value}" -ge 8 ] || continue
  while IFS= read -r -d '' file; do
    [ -f "$file" ] || continue
    if grep -I -q -F -e "$value" -- "$file" 2>/dev/null; then
      echo "VALUE OF \$$name FOUND: $file"
      found=1
    fi
  done < <(git ls-files -z --cached --others --exclude-standard)
done

if command -v gitleaks >/dev/null 2>&1; then
  gitleaks detect --no-banner --redact --no-git --source . >/dev/null 2>&1 || {
    echo "gitleaks reported findings: run 'gitleaks detect --no-git --redact --source .'"
    found=1
  }
fi

if [ "$found" -eq 0 ]; then
  echo "scan-secrets: clean"
fi
exit "$found"
