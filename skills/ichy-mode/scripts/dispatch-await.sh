#!/usr/bin/env bash
# Wait until every `dispatch.sh --async` run in the given directories has ended.
#
#   dispatch-await.sh <out_dir> [<out_dir> ...]
#
# Prints `<out_dir> status=<n>` for each directory, in argument order, once each
# has a <out_dir>/status file (the child's exit status). A non-zero status is
# printed as is; this script still exits 0.
#
# Env: ICHY_AWAIT_TIMEOUT (seconds, default 1800). ICHY_AWAIT_INTERVAL (seconds
# between checks, default 1).
#
# Exit: 0 all finished / 2 usage / 124 timed out (the pending directories are
# listed on stderr).
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: dispatch-await.sh <out_dir> [<out_dir> ...]" >&2
  exit 2
fi

timeout_s="${ICHY_AWAIT_TIMEOUT:-1800}"
interval="${ICHY_AWAIT_INTERVAL:-1}"
case "$timeout_s" in
  '' | *[!0-9]*) echo "dispatch-await: ICHY_AWAIT_TIMEOUT must be a non-negative integer" >&2; exit 2 ;;
esac

dirs=("$@")
for d in "${dirs[@]}"; do
  [[ -d "$d" ]] || { echo "dispatch-await: not a directory: $d" >&2; exit 2; }
done

deadline=$(( $(date +%s) + timeout_s ))
while :; do
  pending=()
  for d in "${dirs[@]}"; do
    [[ -f "$d/status" ]] || pending+=("$d")
  done
  [[ ${#pending[@]} -eq 0 ]] && break
  if (( $(date +%s) >= deadline )); then
    for d in "${pending[@]}"; do
      printf 'dispatch-await: still running: %s\n' "$d" >&2
    done
    exit 124
  fi
  sleep "$interval"
done

for d in "${dirs[@]}"; do
  printf '%s status=%s\n' "$d" "$(cat "$d/status")"
done
