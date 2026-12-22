# Source this file, do not execute it:  source scripts/env.sh && kubectl get nodes
#
# Pins KUBECONFIG to .work/kubeconfig, a file that holds only the local kind cluster "abox".
# Refuses to continue if the current context is anything other than a kind cluster.

_lab_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_ROOT="$_lab_root"
mkdir -p "$LAB_ROOT/.work/logs"
export KUBECONFIG="$LAB_ROOT/.work/kubeconfig"

# After abox's `make run` the cluster exists but this file may not: write it from kind.
if [ ! -s "$KUBECONFIG" ] && command -v kind >/dev/null 2>&1; then
  if kind get clusters 2>/dev/null | grep -qx "abox"; then
    (umask 077 && kind get kubeconfig --name abox > "$KUBECONFIG" 2>/dev/null) || rm -f "$KUBECONFIG"
  fi
fi

if [ -s "$KUBECONFIG" ] && command -v kubectl >/dev/null 2>&1; then
  _lab_ctx="$(kubectl config current-context 2>/dev/null || true)"
  case "$_lab_ctx" in
    ""|kind-*) ;;
    *)
      echo "env.sh: refusing context '$_lab_ctx': only kind-* is allowed" >&2
      unset _lab_root _lab_ctx
      return 1 2>/dev/null || exit 1
      ;;
  esac
fi
unset _lab_root _lab_ctx
