# Numbering lock for new-spec-file.sh, new-review-file.sh, and new-ask-file.sh.
# When the parent of the sessions directory is named .pistack, the lock
# directory is <parent>/tmp/locks/num-<slug>.lock; otherwise <parent>/claims/
# num-<slug>.lock. Its pid is this numbering process, so a dead script does not
# keep the lock.

source "${BASH_SOURCE[0]%/*}/claim.sh"

number_lock_acquire() {
  local sessions="$1" slug="$2" tool="$3"
  local parent lock_dir lock timeout raw
  claim_resolve_host || return 1
  parent="$(dirname "$sessions")"
  parent="${parent%/}"
  if [[ -L "$parent" ]]; then
    printf '%s: refusing symlink: %s\n' "$tool" "$parent" >&2
    return 1
  fi
  if [[ "${parent##*/}" == ".pistack" ]]; then
    claim_ensure_tmp_dir "$parent" "locks" "$tool" || return 1
    lock_dir="$parent/tmp/locks"
  else
    lock_dir="$parent/claims"
    claim_ensure_dir "$lock_dir" "$tool" || return 1
  fi
  lock="$lock_dir/num-${slug}.lock"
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
  local lockdir="${NUMBER_LOCK_PATH:-}"
  [[ -n "$lockdir" && -d "$lockdir" && ! -L "$lockdir" ]] || return 1
  claim_mutex_read "$lockdir" || return 1
  claim_resolve_host || return 1
  [[ "$MUTEX_PID" == "$$" && "$MUTEX_HOST" == "$CLAIM_HOST_NAME" ]] || return 1
  return 0
}
