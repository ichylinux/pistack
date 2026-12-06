# Numbering lock for new-spec-file.sh, new-review-file.sh, and new-ask-file.sh.
# The lock directory is <parent of the sessions directory>/claims/num-<slug>.lock.
# Its pid is this numbering process, so a dead script does not keep the lock.

source "${BASH_SOURCE[0]%/*}/claim.sh"

number_lock_acquire() {
  local sessions="$1" slug="$2" tool="$3"
  local parent claims lock timeout raw
  parent="$(dirname "$sessions")"
  if [[ -L "$parent" ]]; then
    printf '%s: refusing symlink: %s\n' "$tool" "$parent" >&2
    return 1
  fi
  claims="$parent/claims"
  claim_ensure_dir "$claims" "$tool" || return 1
  lock="$claims/num-${slug}.lock"
  raw="$(claim_lock_timeout "${ICHY_NUMBER_LOCK_TIMEOUT:-}" 10)" || {
    printf '%s: bad numbering lock timeout\n' "$tool" >&2
    return 1
  }
  timeout="$raw"
  claim_mutex_acquire "$lock" "$timeout" "$tool: numbering lock timed out" || return 1
  NUMBER_LOCK_PATH="$lock"
  return 0
}

number_lock_release() {
  claim_mutex_release || true
  NUMBER_LOCK_PATH=""
  return 0
}

number_lock_on_exit() {
  local ec=$?
  trap - EXIT
  number_lock_release || true
  exit "$ec"
}

number_lock_hold() {
  number_lock_acquire "$@" || return 1
  trap 'number_lock_on_exit' EXIT
  return 0
}

number_lock_confirm() {
  local lockdir="${NUMBER_LOCK_PATH:-}" host
  [[ -n "$lockdir" && -d "$lockdir" && ! -L "$lockdir" ]] || return 1
  claim_mutex_read "$lockdir" || return 1
  host="$(claim_self_host)"
  [[ "$MUTEX_PID" == "$$" && "$MUTEX_HOST" == "$host" ]] || return 1
  return 0
}
