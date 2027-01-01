# Claim files and mkdir locks for one worktree.
# Sourced by pick-resume, cleanup, numbering, fetch-origin, and session-claim.
# A claim lives at <parent of sessions>/claims/<slug>.claim.
# When sessions is <cwd>/.pistack/sessions, that is <cwd>/.pistack/claims/<slug>.claim,
# and locks and claim staging files live under <cwd>/.pistack/tmp/locks/.
# Callers source only this file. It brings in the host name (claim-host-lib.sh),
# the slug (slug-lib.sh), and the mkdir locks (claim-mutex-lib.sh).

source "${BASH_SOURCE[0]%/*}/claim-host-lib.sh"
source "${BASH_SOURCE[0]%/*}/slug-lib.sh"
source "${BASH_SOURCE[0]%/*}/claim-mutex-lib.sh"

# Empty here: a value from the environment is not trusted.
CLAIM_HARNESS=""

# Prints pi, cursor, or claude in the order of detect_host in ichy-models.sh.
# Prints an empty line when nothing tells the harness: it is only shown, so it
# is not guessed.
claim_self_harness() {
  local harness=""
  if [[ -n "${ICHY_SETUP_HOST:-}" ]]; then
    harness="$ICHY_SETUP_HOST"
  elif [[ -n "${PI_CODING_AGENT:-}${PI_SESSION_ID:-}${PI_MODEL:-}" ]]; then
    harness=pi
  elif [[ -n "${CLAUDECODE:-}" ]]; then
    harness=claude
  elif [[ "${TERM_PROGRAM:-}" == [Cc]ursor* ||
    -n "${CURSOR_TRACE_ID:-}${CURSOR_AGENT:-}${CURSOR_SESSION_ID:-}" ]]; then
    harness=cursor
  fi
  claim_known_harness "$harness"
}

claim_known_harness() { # <value>; prints it, or an empty line when unknown
  case "$1" in
    pi | cursor | claude) printf '%s\n' "$1" ;;
    *) printf '\n' ;;
  esac
}

# Prints the holder of the loaded claim for people. Output read by scripts uses
# $CLAIM_HOST:$CLAIM_OWNER instead.
claim_holder() {
  printf '%s%s:%s\n' "$CLAIM_HOST" "${CLAIM_HARNESS:+/$CLAIM_HARNESS}" "$CLAIM_OWNER"
}

claim_self_owner() {
  if [[ -n "${CURSOR_SESSION_ID:-}" ]]; then
    printf '%s\n' "$CURSOR_SESSION_ID"
  elif [[ -n "${PI_SESSION_ID:-}" ]]; then
    printf '%s\n' "$PI_SESSION_ID"
  else
    printf '\n'
  fi
}

claim_proc_comm() {
  local pid="$1" c=""
  if [[ -r "/proc/$pid/comm" ]]; then
    IFS= read -r c <"/proc/$pid/comm" || true
    printf '%s\n' "$c"
    return 0
  fi
  if command -v ps >/dev/null 2>&1; then
    c="$(ps -p "$pid" -o comm= 2>/dev/null || true)"
    c="${c##*/}"
    c="${c#-}"
    set -- $c
    c="${1:-}"
    printf '%s\n' "$c"
    return 0
  fi
  return 1
}

claim_proc_ppid() {
  local pid="$1" stat rest ppid=""
  if [[ -r "/proc/$pid/stat" ]]; then
    stat="$(cat "/proc/$pid/stat" 2>/dev/null || true)"
    rest="${stat##*) }"
    set -- $rest
    ppid="${2:-}"
    [[ "$ppid" =~ ^[0-9]+$ ]] || return 1
    printf '%s\n' "$ppid"
    return 0
  fi
  if command -v ps >/dev/null 2>&1; then
    ppid="$(ps -p "$pid" -o ppid= 2>/dev/null | tr -d '[:space:]' || true)"
    [[ "$ppid" =~ ^[0-9]+$ ]] || return 1
    printf '%s\n' "$ppid"
    return 0
  fi
  return 1
}

claim_agent_pid() {
  if [[ "${CLAIM_AGENT_PID_DONE:-0}" -eq 1 ]]; then
    printf '%s\n' "${CLAIM_AGENT_PID_CACHED:-}"
    return 0
  fi
  local pid ppid comm
  pid="$$"
  CLAIM_AGENT_PID_CACHED=""
  CLAIM_AGENT_PID_DONE=1
  while [[ "$pid" =~ ^[0-9]+$ ]] && [[ "$pid" -gt 1 ]]; do
    if ! comm="$(claim_proc_comm "$pid")"; then
      break
    fi
    case "$comm" in
      bash|sh|dash|ash|ksh|zsh|busybox)
        if ! ppid="$(claim_proc_ppid "$pid")"; then
          break
        fi
        if [[ "$ppid" == "$pid" ]]; then
          break
        fi
        pid="$ppid"
        ;;
      "")
        break
        ;;
      *)
        if [[ "$pid" == "$$" ]]; then
          break
        fi
        CLAIM_AGENT_PID_CACHED="$pid"
        break
        ;;
    esac
  done
  printf '%s\n' "$CLAIM_AGENT_PID_CACHED"
}

claim_reset_fields() {
  CLAIM_HOST=""
  CLAIM_OWNER=""
  CLAIM_PID=""
  CLAIM_STARTED=""
  CLAIM_HEARTBEAT=""
  CLAIM_CHILD=""
  CLAIM_HARNESS=""
}

claim_load() {
  local file="$1" line
  claim_reset_fields
  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    line="${line%$'\r'}"
    case "$line" in
      host=*) CLAIM_HOST="${line#host=}" ;;
      owner=*) CLAIM_OWNER="${line#owner=}" ;;
      pid=*) CLAIM_PID="${line#pid=}" ;;
      started_at=*) CLAIM_STARTED="${line#started_at=}" ;;
      heartbeat_at=*) CLAIM_HEARTBEAT="${line#heartbeat_at=}" ;;
      child_running=*) CLAIM_CHILD="${line#child_running=}" ;;
      harness=*) CLAIM_HARNESS="${line#harness=}" ;;
    esac
  done <"$file"
  case "$CLAIM_HARNESS" in
    pi | cursor | claude) ;;
    *) CLAIM_HARNESS="" ;;
  esac
}

claim_is_ours() {
  local self agent
  self="$(claim_self_owner)"
  if [[ -n "$self" && "$CLAIM_OWNER" == "$self" ]]; then
    return 0
  fi
  agent="$(claim_agent_pid)"
  [[ -n "$agent" && "$CLAIM_PID" == "$agent" ]] || return 1
  # An old name counts here, or a run could not release its claim after the
  # host was renamed.
  claim_host_relation "$CLAIM_HOST"
  [[ "$CLAIM_RELATION" == self || "$CLAIM_RELATION" == old ]]
}

claim_apply_heartbeat() {
  local now age
  now="$(date +%s)"
  if [[ ! "$CLAIM_HEARTBEAT" =~ ^[0-9]{1,15}$ ]]; then
    CLAIM_STATE="stale"
    return 0
  fi
  if (( now < 10#$CLAIM_HEARTBEAT )); then
    CLAIM_STATE="held"
    return 0
  fi
  age=$((now - 10#$CLAIM_HEARTBEAT))
  if (( age > CLAIM_TTL )); then
    if [[ "$CLAIM_CHILD" == "1" ]]; then
      CLAIM_STATE="held"
    else
      CLAIM_STATE="stale"
    fi
  else
    CLAIM_STATE="held"
  fi
  return 0
}

# Sets CLAIM_STATE to absent, own, held, or stale.
# own: the session ID equals a non-empty owner, or the pid is ours under the
# current or an old name of this host.
# On this host, a live pid is held and a dead pid is stale, whatever
# child_running is. On another host, or without a pid, the claim is held within
# the TTL (ICHY_CLAIM_TTL_SECONDS, default 1800 seconds) of heartbeat_at; after
# that it is stale when child_running is 0 and held when it is 1.
# Under an old name of this host, a live pid is held; a dead pid proves nothing,
# so the heartbeat decides.
claim_classify() {
  local file="$1"
  claim_require_ttl
  claim_reset_fields
  CLAIM_STATE="absent"
  if [[ ! -e "$file" ]]; then
    return 0
  fi
  if [[ -L "$file" || ! -f "$file" || ! -r "$file" ]]; then
    CLAIM_HOST='?'
    CLAIM_OWNER='?'
    CLAIM_STATE="held"
    return 0
  fi
  claim_load "$file"
  if claim_is_ours; then
    CLAIM_STATE="own"
    return 0
  fi
  claim_host_relation "$CLAIM_HOST"
  if [[ "$CLAIM_RELATION" != other && "$CLAIM_PID" =~ ^[1-9][0-9]*$ ]]; then
    if kill -0 "$CLAIM_PID" 2>/dev/null; then
      CLAIM_STATE="held"
      return 0
    fi
    # Another host may use the old name now, so there a dead pid proves nothing.
    if [[ "$CLAIM_RELATION" == self ]]; then
      CLAIM_STATE="stale"
      return 0
    fi
  fi
  claim_apply_heartbeat
  return 0
}

claim_file_for_sessions() {
  local sessions="$1" slug="$2" parent
  parent="${sessions%/}"
  parent="${parent%/*}"
  printf '%s/claims/%s.claim\n' "$parent" "$slug"
}

claim_write() {
  local path="$1" host="$2" owner="$3" pid="$4" started="$5" hb="$6" child="$7" harness="${8:-}"
  local dir ns tmp
  case "$host$owner$pid$started$hb$child$harness" in
    *$'\n'*|*$'\r'*) return 1 ;;
  esac
  dir="$(dirname "$path")"
  ns="$(dirname "$dir")"
  claim_ensure_tmp_dir "$ns" "locks" "claim" || return 1
  tmp="$(mktemp "$ns/tmp/locks/.claim.XXXXXX")" || return 1
  {
    printf 'host=%s\n' "$host"
    printf 'owner=%s\n' "$owner"
    printf 'pid=%s\n' "$pid"
    printf 'started_at=%s\n' "$started"
    printf 'heartbeat_at=%s\n' "$hb"
    printf 'child_running=%s\n' "$child"
    printf 'harness=%s\n' "$harness"
  } >"$tmp" || { rm -f "$tmp"; return 1; }
  chmod 600 "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$path" || { rm -f "$tmp"; return 1; }
  return 0
}
