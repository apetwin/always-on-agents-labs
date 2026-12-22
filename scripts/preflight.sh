#!/usr/bin/env bash
# Checks the machine before the factory starts. Prints names and yes/no only, never a secret value.
# Exit 0: ready. Exit 1: something required is missing (listed under MISSING).

set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2

missing=()
warn=()

say() { printf '%-34s %s\n' "$1" "$2"; }

echo "== tools"
for tool in git docker make curl go; do
  if command -v "$tool" >/dev/null 2>&1; then say "$tool" "ok"; else say "$tool" "MISSING"; missing+=("tool:$tool"); fi
done
for tool in kubectl kind tofu helm gh gitleaks temporal; do
  if command -v "$tool" >/dev/null 2>&1; then say "$tool" "ok"; else say "$tool" "not installed (abox or the factory installs it if needed)"; fi
done

echo "== docker"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  say "docker daemon" "ok"
else
  say "docker daemon" "NOT REACHABLE"; missing+=("docker daemon")
fi

echo "== resources (abox needs about 4 CPUs and 16 GB)"
cpus="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 0)"
if [ -r /proc/meminfo ]; then
  mem_gb="$(awk '/MemTotal/ {printf "%d", $2/1024/1024 + 0.5}' /proc/meminfo)"
elif command -v sysctl >/dev/null 2>&1; then
  mem_gb="$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1024 / 1024 / 1024 ))"
else
  mem_gb=0
fi
disk_gb="$(df -Pk . | awk 'NR==2 {printf "%d", $4/1024/1024}')"
say "cpus" "$cpus"; [ "$cpus" -ge 4 ] || warn+=("fewer than 4 CPUs")
say "memory GB" "$mem_gb"; [ "$mem_gb" -ge 15 ] || warn+=("less than 16 GB of memory")
say "free disk GB" "$disk_gb"; [ "$disk_gb" -ge 25 ] || warn+=("less than 25 GB of free disk")
say "codespace" "${CODESPACES:-no}"

echo "== keys (set or not; values are never shown)"
for name in GEMINI_API_KEY GITHUB_PERSONAL_ACCESS_TOKEN; do
  if [ -n "${!name:-}" ]; then say "$name" "set"; else say "$name" "NOT SET"; missing+=("env:$name"); fi
done
for name in OPENAI_API_KEY ANTHROPIC_API_KEY; do
  if [ -n "${!name:-}" ]; then say "$name" "set"; else say "$name" "not set (optional)"; fi
done

echo "== kubernetes"
if [ -e "$HOME/.kube/config" ]; then
  others="$(grep -c -E '^- context:' "$HOME/.kube/config" 2>/dev/null || echo 0)"
  say "~/.kube/config" "exists, $others context(s)"
  if [ "$others" -gt 0 ] && [ "${CODESPACES:-}" != "true" ]; then
    warn+=("~/.kube/config already has contexts: this machine can reach other clusters; a Codespace is safer")
  fi
else
  say "~/.kube/config" "absent"
fi
for dir in "$HOME/.aws" "$HOME/.config/gcloud" "$HOME/.azure"; do
  if [ -d "$dir" ]; then warn+=("cloud credentials directory present: \$HOME${dir#"$HOME"}"); fi
done

echo "== git"
say "branch" "$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?')"
if git ls-remote --exit-code origin >/dev/null 2>&1; then say "origin reachable" "yes"; else say "origin reachable" "NO"; warn+=("cannot reach origin: commits will stay local"); fi

echo
if [ "${#warn[@]}" -gt 0 ]; then
  echo "WARNINGS:"; for item in "${warn[@]}"; do echo "  - $item"; done
fi
if [ "${#missing[@]}" -gt 0 ]; then
  echo "MISSING:"; for item in "${missing[@]}"; do echo "  - $item"; done
  exit 1
fi
echo "preflight: ready"
