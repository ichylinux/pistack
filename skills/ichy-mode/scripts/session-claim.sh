#!/usr/bin/env bash
# Acquire, refresh, and release a session claim for the current worktree.
#
#   session-claim.sh acquire (--slug <slug> | --title <title>) [--steal]
#   session-claim.sh heartbeat (--slug <slug> | --title <title>) --child-running 0|1
#   session-claim.sh release (--slug <slug> | --title <title>)
#   session-claim.sh run (--slug <slug> | --title <title>) [--steal] -- <command> [args]
#
# Claims are <cwd>/.pistack/claims/<slug>.claim. acquire prints that path.
# A held claim prints busy lines and exits non-zero unless --steal or
# ICHY_SESSION_STEAL=1. run releases on exit, INT, and TERM, also while it is
# still acquiring.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/claim.sh"

usage() {
  cat >&2 <<'EOF'
usage: session-claim.sh acquire (--slug <slug> | --title <title>) [--steal]
       session-claim.sh heartbeat (--slug <slug> | --title <title>) --child-running 0|1
       session-claim.sh release (--slug <slug> | --title <title>)
       session-claim.sh run (--slug <slug> | --title <title>) [--steal] -- <command> [args]
EOF
}

MODE=""
SLUG=""
TITLE=""
STEAL=0
CHILD=""
HAS_CHILD=0
CLAIM_PATH=""
CLAIM_ACQUIRED=0
RUN_CHILD=""
RUN_SIGNAL_STATUS=""
CLAIMS=""
LOCKS=""

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi
MODE="$1"
shift
case "$MODE" in
  acquire|heartbeat|release|run) ;;
  -h|--help) usage; exit 0 ;;
  *)
    usage
    exit 2
    ;;
esac

while [[ $# -gt 0 ]]; do
  case "$1" in
    --slug)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      SLUG="$2"
      shift 2
      ;;
    --title)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      TITLE="$2"
      shift 2
      ;;
    --steal)
      STEAL=1
      shift
      ;;
    --child-running)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      CHILD="$2"
      HAS_CHILD=1
      shift 2
      ;;
    --)
      shift
      break
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

if [[ -n "$SLUG" && -n "$TITLE" ]]; then
  usage
  exit 2
fi
if [[ -z "$SLUG" && -z "$TITLE" ]]; then
  usage
  exit 2
fi
if [[ -n "$TITLE" ]]; then
  SLUG="$(claim_slug_from_title "$TITLE")"
fi
claim_slug_ok "$SLUG" || { printf 'session-claim: bad slug\n' >&2; exit 2; }

case "$MODE" in
  heartbeat)
    [[ "$HAS_CHILD" -eq 1 ]] || { usage; exit 2; }
    [[ "$CHILD" == "0" || "$CHILD" == "1" ]] || { usage; exit 2; }
    [[ "$STEAL" -eq 0 ]] || { usage; exit 2; }
    [[ $# -eq 0 ]] || { usage; exit 2; }
    ;;
  acquire|release)
    [[ "$HAS_CHILD" -eq 0 ]] || { usage; exit 2; }
    [[ $# -eq 0 ]] || { usage; exit 2; }
    ;;
  run)
    [[ "$HAS_CHILD" -eq 0 ]] || { usage; exit 2; }
    [[ $# -ge 1 ]] || { usage; exit 2; }
    ;;
esac

if [[ "$MODE" == "acquire" || "$MODE" == "run" ]]; then
  if [[ "${ICHY_SESSION_STEAL:-}" == "1" ]]; then
    STEAL=1
  fi
fi

prepare_claims() {
  local ns="$PWD/.pistack"
  if [[ -L "$ns" ]]; then
    printf 'session-claim: refusing symlink: %s\n' "$ns" >&2
    return 1
  fi
  if [[ ! -d "$ns" ]]; then
    if ! mkdir "$ns" 2>/dev/null; then
      if [[ ! -d "$ns" || -L "$ns" ]]; then
        printf 'session-claim: cannot create %s\n' "$ns" >&2
        return 1
      fi
    else
      chmod 700 "$ns" || return 1
    fi
  fi
  claim_ensure_dir "$ns/claims" "session-claim" || return 1
  claim_ensure_tmp_dir "$ns" "locks" "session-claim" || return 1
  CLAIMS="$(cd "$ns/claims" && pwd)"
  LOCKS="$(cd "$ns/tmp/locks" && pwd)"
  CLAIM_PATH="$CLAIMS/$SLUG.claim"
  return 0
}

lock_timeout() {
  local raw
  raw="$(claim_lock_timeout "${ICHY_CLAIM_LOCK_TIMEOUT:-}" 10)" || {
    printf 'session-claim: bad lock timeout\n' >&2
    return 1
  }
  printf '%s\n' "$raw"
}

print_busy() {
  local list out line st sl pa state path
  state="-"
  path="-"
  list="${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/list-open-sessions.sh"
  if out="$("$list" 2>/dev/null)"; then
    if [[ "$out" != "no open session" ]]; then
      while IFS= read -r line || [[ -n "${line:-}" ]]; do
        [[ -n "$line" ]] || continue
        IFS=$'\t' read -r st sl pa <<<"$line"
        if [[ "$sl" == "$SLUG" ]]; then
          state="$st"
          path="$pa"
          break
        fi
      done <<<"$out"
    fi
  fi
  printf 'busy\n'
  printf 'busy\t%s\t%s\t%s\t%s:%s\n' "$state" "$SLUG" "$path" "$CLAIM_HOST" "$CLAIM_OWNER"
}

write_new_claim() {
  local now host owner agent
  now="$(date +%s)"
  host="$(claim_self_host)"
  owner="$(claim_self_owner)"
  agent="$(claim_agent_pid)"
  if [[ -L "$CLAIM_PATH" || -e "$CLAIM_PATH" ]]; then
    rm -f -- "$CLAIM_PATH"
  fi
  # Set before the write, so a signal right after it still releases the claim.
  CLAIM_ACQUIRED=1
  claim_write "$CLAIM_PATH" "$host" "$owner" "$agent" "$now" "$now" "0"
}

refresh_own_claim() {
  local now host owner agent started
  now="$(date +%s)"
  host="$(claim_self_host)"
  owner="$(claim_self_owner)"
  agent="$(claim_agent_pid)"
  [[ -n "$host" ]] || host="$CLAIM_HOST"
  [[ -n "$owner" ]] || owner="$CLAIM_OWNER"
  [[ -n "$agent" ]] || agent="$CLAIM_PID"
  started="$CLAIM_STARTED"
  [[ "$started" =~ ^[0-9]+$ ]] || started="$now"
  CLAIM_ACQUIRED=1
  claim_write "$CLAIM_PATH" "$host" "$owner" "$agent" "$started" "$now" "0"
}

with_lock() {
  local timeout lock
  timeout="$(lock_timeout)" || return 1
  lock="$LOCKS/.acquire-${SLUG}.lock"
  claim_mutex_acquire "$lock" "$timeout" "session-claim: lock timed out" || return 1
  return 0
}

do_acquire_locked() {
  if [[ -e "$CLAIM_PATH" || -L "$CLAIM_PATH" ]]; then
    claim_classify "$CLAIM_PATH"
    case "$CLAIM_STATE" in
      held)
        if [[ "$STEAL" -eq 1 ]]; then
          write_new_claim
          return $?
        fi
        print_busy
        return 1
        ;;
      own)
        if [[ "$STEAL" -eq 1 ]]; then
          write_new_claim
          return $?
        fi
        refresh_own_claim
        return $?
        ;;
      *)
        write_new_claim
        return $?
        ;;
    esac
  fi
  write_new_claim
}

do_acquire() {
  local rc
  prepare_claims || return 1
  with_lock || return 1
  set +e
  do_acquire_locked
  rc=$?
  set -e
  [[ "$rc" -eq 0 ]] || CLAIM_ACQUIRED=0
  claim_mutex_release || true
  return "$rc"
}

do_heartbeat() {
  local rc now agent started host owner
  prepare_claims || return 1
  with_lock || return 1
  set +e
  if [[ ! -f "$CLAIM_PATH" || -L "$CLAIM_PATH" ]]; then
    printf 'session-claim: no claim for %s\n' "$SLUG" >&2
    rc=1
  else
    claim_classify "$CLAIM_PATH"
    if [[ "$CLAIM_STATE" != "own" ]]; then
      printf 'session-claim: not owner of %s\n' "$SLUG" >&2
      rc=1
    else
      now="$(date +%s)"
      agent="$(claim_agent_pid)"
      [[ -n "$agent" ]] || agent="$CLAIM_PID"
      host="$(claim_self_host)"
      [[ -n "$host" ]] || host="$CLAIM_HOST"
      owner="$(claim_self_owner)"
      [[ -n "$owner" ]] || owner="$CLAIM_OWNER"
      started="$CLAIM_STARTED"
      [[ "$started" =~ ^[0-9]+$ ]] || started="$now"
      if claim_write "$CLAIM_PATH" "$host" "$owner" "$agent" "$started" "$now" "$CHILD"; then
        rc=0
      else
        rc=1
      fi
    fi
  fi
  set -e
  claim_mutex_release || true
  return "$rc"
}

do_release() {
  local rc
  prepare_claims || return 1
  with_lock || return 1
  set +e
  if [[ ! -e "$CLAIM_PATH" && ! -L "$CLAIM_PATH" ]]; then
    rc=0
  elif [[ -L "$CLAIM_PATH" || ! -f "$CLAIM_PATH" ]]; then
    printf 'session-claim: not owner of %s\n' "$SLUG" >&2
    rc=1
  else
    claim_classify "$CLAIM_PATH"
    if [[ "$CLAIM_STATE" == "own" ]]; then
      rm -f -- "$CLAIM_PATH"
      rc=0
    else
      printf 'session-claim: not owner of %s\n' "$SLUG" >&2
      rc=1
    fi
  fi
  set -e
  claim_mutex_release || true
  return "$rc"
}

# Removes the acquire lock and the claim of this run.
run_release() {
  # A signal must not cut the release short. Commands started from here on
  # ignore it too.
  trap '' INT TERM
  # The signal may have landed while this process held the acquire lock. Only a
  # lock whose meta names this pid is removed.
  if [[ -n "$LOCKS" ]]; then
    CLAIM_MUTEX="$LOCKS/.acquire-${SLUG}.lock"
    claim_mutex_release || true
  fi
  if [[ "${CLAIM_ACQUIRED:-0}" -eq 1 ]]; then
    CLAIM_ACQUIRED=0
    do_release || true
  fi
  return 0
}

run_cleanup() {
  if [[ -n "${RUN_CHILD:-}" ]]; then
    kill "$RUN_CHILD" 2>/dev/null || true
    wait "$RUN_CHILD" 2>/dev/null || true
    RUN_CHILD=""
  fi
  # The subshell ignores signals while this shell still records them for the
  # exit status. A signal to the whole process group can kill the subshell
  # before it ignores them; then the release runs again here.
  ( run_release ) || run_release
  return 0
}

run_on_exit() {
  local ec=$?
  trap - EXIT
  run_cleanup || true
  exit "${RUN_SIGNAL_STATUS:-$ec}"
}

# Ends the run. The EXIT trap runs only once, so a signal handler that exits
# while it is active would skip the release. From here on a signal only records
# its exit status and ends the wait for the command.
run_finish() { # <exit status>
  trap 'RUN_SIGNAL_STATUS=130' INT
  trap 'RUN_SIGNAL_STATUS=143' TERM
  exit "$1"
}

case "$MODE" in
  acquire)
    do_acquire || exit 1
    printf '%s\n' "$CLAIM_PATH"
    ;;
  heartbeat)
    do_heartbeat || exit 1
    ;;
  release)
    do_release || exit 1
    ;;
  run)
    # Set before acquiring: a signal in between would leave the claim behind.
    trap 'run_on_exit' EXIT
    trap 'run_finish 130' INT
    trap 'run_finish 143' TERM
    do_acquire || run_finish 1
    set +e
    "$@" &
    RUN_CHILD=$!
    wait "$RUN_CHILD"
    rc=$?
    RUN_CHILD=""
    set -e
    run_finish "$rc"
    ;;
esac
