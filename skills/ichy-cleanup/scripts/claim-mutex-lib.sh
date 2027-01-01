# Directory creation and mkdir locks. Sourced, not executed. Bash 3.2.
# Needs claim-host-lib.sh, sourced before. Only claim.sh sources the two files:
# sourcing the host library again clears the host name already decided.

claim_require_ttl() {
  local raw="${ICHY_CLAIM_TTL_SECONDS:-1800}"
  if [[ "$raw" =~ ^[0-9]{1,15}$ ]]; then
    CLAIM_TTL=$((10#$raw))
    return 0
  fi
  CLAIM_TTL=1800
  if [[ "${CLAIM_TTL_WARNED:-0}" -eq 0 ]]; then
    CLAIM_TTL_WARNED=1
    printf 'claim: bad ICHY_CLAIM_TTL_SECONDS, using 1800\n' >&2
  fi
  return 0
}

claim_ensure_dir() {
  local claims="$1" prefix="$2" parent created=0
  parent="${claims%/*}"
  if [[ -L "$parent" ]]; then
    printf '%s: refusing symlink: %s\n' "$prefix" "$parent" >&2
    return 1
  fi
  if [[ ! -d "$parent" ]]; then
    if ! mkdir "$parent" 2>/dev/null; then
      if [[ ! -d "$parent" || -L "$parent" ]]; then
        printf '%s: cannot create %s\n' "$prefix" "$parent" >&2
        return 1
      fi
    else
      chmod 700 "$parent" || return 1
    fi
  fi
  if [[ -L "$claims" ]]; then
    printf '%s: refusing symlink: %s\n' "$prefix" "$claims" >&2
    return 1
  fi
  if [[ ! -d "$claims" ]]; then
    if ! mkdir "$claims" 2>/dev/null; then
      if [[ ! -d "$claims" || -L "$claims" ]]; then
        printf '%s: cannot create %s\n' "$prefix" "$claims" >&2
        return 1
      fi
    else
      created=1
    fi
  fi
  if [[ -L "$claims" || ! -d "$claims" ]]; then
    printf '%s: refusing symlink: %s\n' "$prefix" "$claims" >&2
    return 1
  fi
  if [[ "$created" -eq 1 ]]; then
    chmod 700 "$claims" || return 1
  fi
  return 0
}

claim_ensure_tmp_dir() {
  local ns="${1%/}" name="$2" prefix="$3"
  claim_ensure_dir "$ns/tmp" "$prefix" || return 1
  claim_ensure_dir "$ns/tmp/$name" "$prefix" || return 1
  return 0
}

claim_lock_timeout() {
  local raw="$1" fallback="$2" n
  if [[ -z "$raw" ]]; then
    raw="$fallback"
  fi
  if [[ "$raw" =~ ^[0-9]{1,15}$ ]]; then
    n=$((10#$raw))
    if [[ "$n" -ge 1 ]]; then
      printf '%s\n' "$n"
      return 0
    fi
  fi
  if [[ ! "$fallback" =~ ^[0-9]{1,15}$ ]]; then
    return 1
  fi
  n=$((10#$fallback))
  if [[ "$n" -lt 1 ]]; then
    return 1
  fi
  printf 'claim: bad lock timeout, using %s\n' "$n" >&2
  printf '%s\n' "$n"
  return 0
}

claim_dir_age() {
  local p="$1" m="" now
  now="$(date +%s)"
  if ! m="$(stat -c %Y "$p" 2>/dev/null)"; then
    if ! m="$(stat -f %m "$p" 2>/dev/null)"; then
      return 1
    fi
  fi
  [[ "$m" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n' $((now - 10#$m))
}

claim_mutex_read() {
  local lockdir="$1" line
  MUTEX_PID=""
  MUTEX_HOST=""
  [[ -f "$lockdir/meta" && ! -L "$lockdir/meta" ]] || return 1
  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    line="${line%$'\r'}"
    case "$line" in
      pid=*) MUTEX_PID="${line#pid=}" ;;
      host=*) MUTEX_HOST="${line#host=}" ;;
    esac
  done <"$lockdir/meta"
  return 0
}

claim_mutex_basename_ok() {
  local base="${1##*/}"
  case "$base" in
    num-*.lock|.acquire-*.lock) return 0 ;;
    *) return 1 ;;
  esac
}

claim_mutex_remove() {
  local lockdir="$1" ng=0
  claim_mutex_basename_ok "$lockdir" || return 1
  [[ -d "$lockdir" && ! -L "$lockdir" ]] || return 1
  shopt -q nullglob && ng=1
  shopt -s nullglob
  rm -f "$lockdir/meta" "$lockdir"/.meta.*
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  rmdir "$lockdir" 2>/dev/null || return 1
  return 0
}

claim_mutex_stale() {
  local lockdir="$1" age=""
  [[ -d "$lockdir" && ! -L "$lockdir" ]] || return 1
  if ! claim_mutex_read "$lockdir"; then
    age="$(claim_dir_age "$lockdir" 2>/dev/null || true)"
    [[ "$age" =~ ^[0-9]+$ ]] || return 1
    [[ "$age" -ge 2 ]] || return 1
    return 0
  fi
  claim_host_relation "$MUTEX_HOST"
  [[ "$CLAIM_RELATION" == self || "$CLAIM_RELATION" == old ]] || return 1
  [[ "$MUTEX_PID" =~ ^[1-9][0-9]*$ ]] || return 1
  if kill -0 "$MUTEX_PID" 2>/dev/null; then
    return 1
  fi
  if [[ "$CLAIM_RELATION" == old ]]; then
    # Another host may use the old name now, so the lock must also be old.
    claim_require_ttl
    age="$(claim_dir_age "$lockdir" 2>/dev/null || true)"
    [[ "$age" =~ ^[0-9]+$ && "$age" -ge "$CLAIM_TTL" ]] || return 1
  fi
  return 0
}

claim_mutex_create_meta() {
  local lockdir="$1" host="$2"
  # Publish pid before any slower work. Exclusive create so a stealer cannot
  # replace a meta this process just installed.
  ( set -C; printf 'pid=%s\nhost=%s\n' "$$" "$host" >"$lockdir/meta" ) 2>/dev/null
}

# A lock directory is removed only by a process that holds its guard
# (<lockdir>.steal, taken with mkdir). Meta is never moved aside, so a live
# owner's pid is never absent while it holds the lock.
claim_mutex_clear() {
  local lockdir="$1" ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  rm -f "$lockdir/meta" "$lockdir"/.meta.*
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  rmdir "$lockdir" 2>/dev/null || true
}

# Removes a lock directory only while it has no meta. A meta written after the
# check makes rmdir fail, so a new owner's pid is never deleted.
claim_mutex_clear_empty() {
  local lockdir="$1" ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  rm -f "$lockdir"/.meta.*
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  rmdir "$lockdir" 2>/dev/null || true
}

# The poll slice is decided once per process, never taken from the environment.
CLAIM_MUTEX_POLL=""
# 50ms slices slept since claim_mutex_acquire began.
CLAIM_MUTEX_SLICES=0

# Wall clock in milliseconds, or nothing when no clock finer than a second is
# available. EPOCHREALTIME (bash 5) needs no fork; GNU date prints %N; BSD date
# leaves "N" in the output and gets nothing. Before bash 5, EPOCHREALTIME is an
# ordinary variable that may come from the environment as a constant, so it is
# read only from bash 5 on.
claim_now_ms() {
  local v=""
  if (( BASH_VERSINFO[0] >= 5 )); then
    v="${EPOCHREALTIME:-}"
  fi
  v="${v//[!0-9]/}"
  if [[ ${#v} -ge 16 ]]; then
    printf '%s\n' "${v:0:${#v}-3}"
    return 0
  fi
  v="$(date +%s%N 2>/dev/null || true)"
  if [[ "$v" =~ ^[0-9]{19,}$ ]]; then
    printf '%s\n' "${v:0:${#v}-6}"
    return 0
  fi
  return 1
}

# One poll slice. Prefer 50ms. sleep 0.05 is not portable, so a failed probe
# uses sleep 1 for the rest of this process. The 50ms slice gives up once
# timeout seconds of wall clock have passed since start_ms, or once the slices
# slept add up to timeout seconds, so a clock that does not move still ends the
# wait. Without a millisecond clock (start_ms empty), whole seconds from
# date +%s can make now - start >= timeout true up to 1s early, so the 50ms
# slice gives up at
# now - start >= timeout + 1 or once the slices slept add up to timeout
# seconds. Both are reached no earlier than timeout seconds of wall clock; the
# slice count only overruns by the time spent between slices. The 1s slice
# keeps now - start >= timeout: each sleep 1 crosses a second, and no sleep
# starts once the deadline is reached.
claim_mutex_wait() {
  local start="$1" timeout="$2" start_ms="${3:-}" now now_ms
  if [[ "$CLAIM_MUTEX_POLL" != "0.05" && "$CLAIM_MUTEX_POLL" != "1" ]]; then
    if sleep 0.05 >/dev/null 2>&1; then
      CLAIM_MUTEX_POLL=0.05
      CLAIM_MUTEX_SLICES=$((CLAIM_MUTEX_SLICES + 1))
      return 0
    fi
    CLAIM_MUTEX_POLL=1
  fi
  if [[ "$CLAIM_MUTEX_POLL" == "0.05" ]]; then
    if [[ -n "$start_ms" ]] && now_ms="$(claim_now_ms)"; then
      if (( now_ms - start_ms >= timeout * 1000 || CLAIM_MUTEX_SLICES * 50 >= timeout * 1000 )); then
        return 1
      fi
    else
      now="$(date +%s)"
      if (( now - start >= timeout + 1 || CLAIM_MUTEX_SLICES * 50 >= timeout * 1000 )); then
        return 1
      fi
    fi
    sleep 0.05
    CLAIM_MUTEX_SLICES=$((CLAIM_MUTEX_SLICES + 1))
    return 0
  fi
  now="$(date +%s)"
  if (( now - start >= timeout )); then
    return 1
  fi
  sleep 1
  return 0
}

# Caller holds the guard. Re-checks staleness under the guard, then clears.
claim_mutex_steal() {
  local lockdir="$1" guard="$1.steal" age="" dead_pid dead_host
  if ! mkdir "$guard" 2>/dev/null; then
    # A guard older than 10 seconds has no live holder; its holder died mid-steal.
    age="$(claim_dir_age "$guard" 2>/dev/null || true)"
    if [[ "$age" =~ ^[0-9]+$ && "$age" -ge 10 ]]; then
      rmdir "$guard" 2>/dev/null || true
    fi
    return 1
  fi
  # The owner can release, and another process can take the lock, between
  # reading the pid and kill -0. So the meta is read again after the pid is
  # known to be dead, and deleted only when it still names that pid: a dead
  # owner cannot release it, and exclusive create prevents a replacement.
  # Checking in the other order would leave a gap before the delete. An empty
  # pid means that the meta disappeared during the check. A lock
  # without meta may be an owner between mkdir and its meta write (whole-second
  # ages can call 1s "2s"), so it is only rmdir'ed and survives a late meta.
  if claim_mutex_read "$lockdir"; then
    if claim_mutex_stale "$lockdir"; then
      dead_pid="$MUTEX_PID"
      dead_host="$MUTEX_HOST"
      if [[ -n "$dead_pid" ]] && claim_mutex_read "$lockdir" &&
        [[ "$MUTEX_PID" == "$dead_pid" && "$MUTEX_HOST" == "$dead_host" ]]; then
        claim_mutex_clear "$lockdir"
      fi
    fi
  elif claim_mutex_stale "$lockdir"; then
    claim_mutex_clear_empty "$lockdir"
  fi
  rmdir "$guard" 2>/dev/null || true
  return 0
}

claim_mutex_acquire() {
  local lockdir="$1" timeout="$2" message="$3"
  local start start_ms
  # Resolve the host before mkdir. Only a directory without meta for two
  # seconds counts as stale, so a slow step between mkdir and meta is avoided.
  claim_resolve_host || return 1
  start="$(date +%s)"
  start_ms="$(claim_now_ms || true)"
  CLAIM_MUTEX_SLICES=0
  while true; do
    if mkdir "$lockdir" 2>/dev/null; then
      if claim_mutex_create_meta "$lockdir" "$CLAIM_HOST_NAME"; then
        CLAIM_MUTEX="$lockdir"
        return 0
      fi
      # No pid was published. The directory may already be gone or belong to
      # another owner whose meta is in it, so only an empty one is removed.
      claim_mutex_clear_empty "$lockdir"
    elif claim_mutex_stale "$lockdir"; then
      if claim_mutex_steal "$lockdir"; then
        continue
      fi
    fi
    if ! claim_mutex_wait "$start" "$timeout" "$start_ms"; then
      printf '%s\n' "$message" >&2
      return 1
    fi
  done
}

claim_mutex_release() {
  local lockdir="${CLAIM_MUTEX:-}"
  CLAIM_MUTEX=""
  if [[ -z "$lockdir" || ! -d "$lockdir" || -L "$lockdir" ]]; then
    return 0
  fi
  claim_mutex_basename_ok "$lockdir" || return 0
  if ! claim_mutex_read "$lockdir"; then
    return 0
  fi
  [[ "$MUTEX_PID" == "$$" ]] || return 0
  claim_mutex_clear "$lockdir"
  return 0
}
