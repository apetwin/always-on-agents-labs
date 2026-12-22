#!/usr/bin/env bash
# Filter: reads stdin, writes stdout with secret-looking values replaced by <redacted>.
# Usage:  some-command 2>&1 | bash scripts/redact.sh > labN/evidence/01-name.txt
#
# It also replaces the literal values of the known key variables when they are set,
# so a token that matches no pattern is still removed.

set -u

args=()
for name in GEMINI_API_KEY GITHUB_PERSONAL_ACCESS_TOKEN GITHUB_TOKEN GH_TOKEN OPENAI_API_KEY \
            ANTHROPIC_API_KEY XRAY_ADMIN_TOKEN MCP_XRAY_TOKEN RUNWAY_API_TOKEN; do
  value="${!name:-}"
  if [ "${#value}" -ge 8 ]; then
    escaped="$(printf '%s' "$value" | sed -e 's/[][\\.*^$/|]/\\&/g')"
    args+=(-e "s|${escaped}|<redacted:${name}>|g")
  fi
done

sed -E \
  "${args[@]}" \
  -e 's/(gh[pousr]_)[A-Za-z0-9]{20,}/\1<redacted>/g' \
  -e 's/(github_pat_)[A-Za-z0-9_]{20,}/\1<redacted>/g' \
  -e 's/(xat_)[A-Za-z0-9_-]{8,}/\1<redacted>/g' \
  -e 's/(sk-)[A-Za-z0-9_-]{20,}/\1<redacted>/g' \
  -e 's/(AIza)[A-Za-z0-9_-]{30,}/\1<redacted>/g' \
  -e 's/([Bb]earer[[:space:]]+)[A-Za-z0-9._~+\/=-]{12,}/\1<redacted>/g' \
  -e 's/(eyJ[A-Za-z0-9_-]{8,})\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/<redacted:jwt>/g' \
  -e 's/((client-key-data|client-certificate-data|certificate-authority-data|token|password|secret|api[_-]?key)"?[[:space:]]*[:=][[:space:]]*"?)[A-Za-z0-9+\/=._-]{16,}/\1<redacted>/g'
