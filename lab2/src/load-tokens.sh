# Source this file, do not execute it:  source lab2/src/load-tokens.sh
#
# The x-ray tokens made in the labs live in .work/secrets/ (directory 700, files 600, not in git):
#   xray-admin.token   the admin token x-ray printed once in its first start log
#   mcp-xray.token     the agent token for tenant "alwayson" (agent_create)
# This exports them as XRAY_ADMIN_TOKEN and MCP_XRAY_TOKEN, so scripts/redact.sh and
# scripts/scan-secrets.sh can remove and detect their literal values. It prints names only.
_lab_secrets="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/.work/secrets"
for _lab_pair in XRAY_ADMIN_TOKEN:xray-admin.token MCP_XRAY_TOKEN:mcp-xray.token; do
  _lab_name="${_lab_pair%%:*}"; _lab_file="$_lab_secrets/${_lab_pair#*:}"
  if [ -s "$_lab_file" ]; then
    export "$_lab_name=$(tr -d ' \r\n' < "$_lab_file")"
    echo "$_lab_name: set"
  else
    echo "$_lab_name: missing ($_lab_file)"
  fi
done
unset _lab_secrets _lab_pair _lab_name _lab_file
