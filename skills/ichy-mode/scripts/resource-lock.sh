#!/usr/bin/env bash
# SQLite-backed locks for test resources shared by runs on this host.
#
#   resource-lock.sh check
#   resource-lock.sh acquire (--resource <name> | --project) [--pid <pid>]
#   resource-lock.sh heartbeat --token <token>
#   resource-lock.sh release --token <token>
#
# Locks live in <project>/.pistack/tmp/db/locks.db, where <project> is the main
# worktree directory in a linked worktree and the current directory otherwise.
# The host of a row is the host name of claim.sh. Rows of the current name, the
# OS name, and the old names of this host all conflict. It is read from
# models.conf again at every attempt; when it cannot be decided, nothing is
# locked and the exit is 1.
# A row with a live pid is held. A dead pid under the current name or the OS name
# has expired. Without a pid, or with a dead pid under an old name, the heartbeat
# and ICHY_CLAIM_TTL_SECONDS decide. Rows of another host do not conflict.
# A legacy `runs` table in locks.db is migrated to stats.db on acquire.
# Exit: 0 ok, 1 runtime error, 2 usage error, 3 sqlite3 missing or too old,
# 124 wait limit reached.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/claim.sh"
DB_TAG=resource-lock
source "${BASH_SOURCE[0]%/*}/db-lib.sh"

CALLER_UMASK="$(umask)"
umask 077

MODE=""
RESOURCE=""
TARGET=""
TOKEN=""
PID_ARG=""
HAS_PID=0
PROJECT_DIR=""
MAIN_TOP=""
PROJECT_REL=""
DB_DIR=""
DB_PATH=""
STATS_DB_PATH=""
HOST=""
OS_HOST=""
HOSTS_SQL=""
HARNESS=""
OWNER=""
PID=""
SQLITE_VERSION=""
SQL_ERR_FILE=""
SQL_OUT=""
SQL_ERR=""
SQL_RC=0
TTL_READY=0
BLOCKERS=()

usage() {
  printf 'usage: resource-lock.sh check\n' >&2
  printf '       resource-lock.sh acquire (--resource <name> | --project) [--pid <pid>]\n' >&2
  printf '       resource-lock.sh heartbeat --token <token>\n' >&2
  printf '       resource-lock.sh release --token <token>\n' >&2
}

cleanup_files() {
  if [[ -n "$SQL_ERR_FILE" ]]; then
    rm -f "$SQL_ERR_FILE" 2>/dev/null || true
    SQL_ERR_FILE=""
  fi
}

sanitize_field() {
  printf '%s' "$1" | tr '\r\n|' '___'
}

prepare_acquire_dirs() {
  if [[ -n "$PROJECT_REL" ]]; then
    ensure_main_project_dir || return 1
  fi
  claim_ensure_tmp_dir "$PROJECT_DIR/.pistack" "db" "resource-lock" || return 1
  if [[ -L "$DB_PATH" ]]; then
    printf 'resource-lock: refusing symlink: %s\n' "$DB_PATH" >&2
    return 1
  fi
  if [[ -e "$DB_PATH" && ! -f "$DB_PATH" ]]; then
    printf 'resource-lock: not a regular file: %s\n' "$DB_PATH" >&2
    return 1
  fi
  if [[ -L "$STATS_DB_PATH" ]]; then
    printf 'resource-lock: refusing symlink: %s\n' "$STATS_DB_PATH" >&2
    return 1
  fi
  if [[ -e "$STATS_DB_PATH" && ! -f "$STATS_DB_PATH" ]]; then
    printf 'resource-lock: not a regular file: %s\n' "$STATS_DB_PATH" >&2
    return 1
  fi
  return 0
}

generate_token() {
  local tok
  run_sql ":memory:" 5000 "SELECT lower(hex(randomblob(16)));" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  tok="${SQL_OUT%%$'\n'*}"
  tok="${tok%$'\r'}"
  if [[ ! "$tok" =~ ^[0-9a-f]{32}$ ]]; then
    printf 'resource-lock: could not create a token\n' >&2
    return 1
  fi
  TOKEN="$tok"
  return 0
}

delete_own_token() { # <token>
  local tok="$1" q
  [[ -n "$tok" && -n "$DB_PATH" ]] || return 0
  [[ -e "$DB_PATH" || -L "$DB_PATH" ]] || return 0
  [[ -L "$DB_PATH" || ! -f "$DB_PATH" ]] && return 0
  q="$(sql_lit "$tok")"
  run_sql "$DB_PATH" 1000 "DELETE FROM locks WHERE token=$q;" || true
  return 0
}

on_acquire_signal() { # <exit-status>
  trap '' INT TERM
  delete_own_token "$TOKEN" || true
  exit "$1"
}

ensure_ttl() {
  if [[ "$TTL_READY" -eq 0 ]]; then
    claim_require_ttl
    TTL_READY=1
  fi
}

# Sets HOST, OS_HOST, and HOSTS_SQL (the names whose rows conflict).
load_hosts() {
  local old
  claim_refresh_host || return 1
  HOST="$(sanitize_field "$CLAIM_HOST_NAME")"
  OS_HOST="$(sanitize_field "$CLAIM_OS_HOST")"
  if [[ -z "$HOST" ]]; then
    printf 'resource-lock: host is empty\n' >&2
    return 1
  fi
  HOSTS_SQL="$(sql_lit "$HOST")"
  [[ -z "$OS_HOST" ]] || HOSTS_SQL="$HOSTS_SQL, $(sql_lit "$OS_HOST")"
  while IFS= read -r old; do
    [[ -z "$old" ]] || HOSTS_SQL="$HOSTS_SQL, $(sql_lit "$old")"
  done <<<"$CLAIM_OLD_HOSTS"
  return 0
}

# Adds the `harness` column to a `locks` table created without it. Does nothing
# when there is no table. A busy database is left to the next attempt.
ensure_locks_harness() {
  [[ -f "$DB_PATH" ]] || return 0
  run_sql "$DB_PATH" 5000 "SELECT count(*) > 0 AND sum(name = 'harness') = 0 FROM pragma_table_info('locks');" || return 1
  if [[ "$SQL_RC" -eq 0 ]]; then
    [[ "${SQL_OUT%%[$'\r\n']*}" == "1" ]] || return 0
    run_sql "$DB_PATH" 5000 "BEGIN IMMEDIATE; ALTER TABLE locks ADD COLUMN harness TEXT; COMMIT;" || return 1
  fi
  # Another process may have added the column first.
  if [[ "$SQL_RC" -eq 0 || "$SQL_ERR" == *"duplicate column name: harness"* ]] || is_busy_err "$SQL_ERR"; then
    return 0
  fi
  printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
  return 1
}

# An older version may create the table without the column at any time.
is_no_harness_err() {
  case "$1" in
    *"no such column: harness"* | *"has no column named harness"*) return 0 ;;
  esac
  return 1
}

attempt_acquire() {
  local target_sql host_sql harness_sql=NULL select_sql row_host res tok own pid hb harness line
  local held stale has_held=0 now sql i count hb_lit
  local stale_tokens=() stale_hbs=() stale_res=() stale_hosts=()
  BLOCKERS=()
  load_hosts || return 2
  [[ -z "$HARNESS" ]] || harness_sql="$(sql_lit "$HARNESS")"
  target_sql="$(sql_lit "$RESOURCE")"
  host_sql="$(sql_lit "$HOST")"

  if [[ -e "$DB_PATH" ]]; then
    select_sql="SELECT host, resource, token, owner, pid, heartbeat_at, harness FROM locks WHERE host IN ($HOSTS_SQL) AND (resource=$target_sql OR resource='*' OR $target_sql='*');"
    run_sql "$DB_PATH" 200 "$select_sql" || return 2
    if [[ "$SQL_RC" -ne 0 ]]; then
      if [[ "$SQL_ERR" == *"no such table"* ]]; then
        :
      elif is_no_harness_err "$SQL_ERR"; then
        ensure_locks_harness || return 2
        return 1
      elif is_busy_err "$SQL_ERR"; then
        return 1
      else
        printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
        return 2
      fi
    else
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        IFS='|' read -r row_host res tok own pid hb harness <<<"$line"
        held=0
        stale=0
        # Another host may use an old name now, so there a dead pid proves
        # nothing and the heartbeat decides.
        if [[ "$pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null; then
          held=1
        elif [[ "$pid" =~ ^[1-9][0-9]*$ && ( "$row_host" == "$HOST" || "$row_host" == "$OS_HOST" ) ]]; then
          stale=1
        else
          ensure_ttl
          CLAIM_HEARTBEAT="$hb"
          CLAIM_CHILD=0
          claim_apply_heartbeat
          if [[ "$CLAIM_STATE" == "stale" ]]; then
            stale=1
          else
            held=1
          fi
        fi
        if [[ "$held" -eq 1 ]]; then
          has_held=1
          CLAIM_HOST="$row_host"
          CLAIM_HARNESS="$(claim_known_harness "$harness")"
          CLAIM_OWNER="$own"
          BLOCKERS+=("$res $(claim_holder) ${pid}")
        elif [[ "$stale" -eq 1 ]]; then
          stale_hosts+=("$row_host")
          stale_res+=("$res")
          stale_tokens+=("$tok")
          stale_hbs+=("$hb")
        fi
      done <<<"$SQL_OUT"
    fi
  fi

  if [[ "$has_held" -eq 1 ]]; then
    return 1
  fi

  now="$(date +%s)"
  sql="BEGIN IMMEDIATE;"
  sql="$sql CREATE TABLE IF NOT EXISTS locks (host TEXT NOT NULL, resource TEXT NOT NULL, token TEXT NOT NULL UNIQUE, owner TEXT NOT NULL, pid TEXT NOT NULL, started_at INTEGER NOT NULL, heartbeat_at INTEGER NOT NULL, harness TEXT, PRIMARY KEY (host, resource));"
  i=0
  while [[ "$i" -lt "${#stale_tokens[@]}" ]]; do
    if [[ "${stale_hbs[$i]}" =~ ^[0-9]{1,15}$ ]]; then
      hb_lit="${stale_hbs[$i]}"
    else
      hb_lit="$(sql_lit "${stale_hbs[$i]}")"
    fi
    sql="$sql DELETE FROM locks WHERE host=$(sql_lit "${stale_hosts[$i]}") AND resource=$(sql_lit "${stale_res[$i]}") AND token=$(sql_lit "${stale_tokens[$i]}") AND heartbeat_at=$hb_lit;"
    i=$((i + 1))
  done
  sql="$sql INSERT INTO locks (host, resource, token, owner, pid, started_at, heartbeat_at, harness) SELECT $host_sql, $target_sql, $(sql_lit "$TOKEN"), $(sql_lit "$OWNER"), $(sql_lit "$PID"), $now, $now, $harness_sql WHERE NOT EXISTS (SELECT 1 FROM locks WHERE host IN ($HOSTS_SQL) AND (resource=$target_sql OR resource='*' OR $target_sql='*'));"
  sql="$sql SELECT count(*) FROM locks WHERE token=$(sql_lit "$TOKEN");"
  sql="$sql COMMIT;"
  run_sql "$DB_PATH" 200 "$sql" || return 2
  if [[ "$SQL_RC" -ne 0 ]]; then
    if is_no_harness_err "$SQL_ERR"; then
      ensure_locks_harness || return 2
      return 1
    fi
    if is_busy_err "$SQL_ERR"; then
      return 1
    fi
    printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
    return 2
  fi
  count="${SQL_OUT##*$'\n'}"
  count="${count%$'\r'}"
  if [[ "$count" == "1" ]]; then
    return 0
  fi
  return 1
}

report_timeout() {
  local start="$1" now elapsed b detail=""
  now="$(date +%s)"
  elapsed=$((now - start))
  if [[ "$elapsed" -lt 0 ]]; then
    elapsed=0
  fi
  for b in ${BLOCKERS[@]+"${BLOCKERS[@]}"}; do
    if [[ -n "$detail" ]]; then
      detail="$detail, "
    fi
    detail="$detail$b"
  done
  if [[ -z "$detail" ]]; then
    detail="unknown"
  fi
  printf 'resource-lock: timed out after %ss waiting for %s; held by %s\n' "$elapsed" "$TARGET" "$detail" >&2
}

do_acquire() {
  local timeout start start_ms rc gave_up i b
  timeout="$(claim_lock_timeout "${ICHY_TEST_LOCK_TIMEOUT:-}" 300)" || {
    printf 'resource-lock: bad timeout\n' >&2
    return 1
  }
  HARNESS="$(claim_self_harness)"
  OWNER="$(sanitize_field "$(claim_self_owner)")"
  if [[ "$HAS_PID" -eq 1 ]]; then
    PID="$PID_ARG"
  else
    PID="$(sanitize_field "$(claim_agent_pid)")"
  fi

  trap 'on_acquire_signal 130' INT
  trap 'on_acquire_signal 143' TERM
  generate_token || return 1

  start="$(date +%s)"
  start_ms="$(claim_now_ms || true)"
  CLAIM_MUTEX_SLICES=0
  while true; do
    rc=0
    attempt_acquire || rc=$?
    if [[ "$rc" -eq 0 ]]; then
      printf '%s\n' "$TOKEN"
      trap - INT TERM
      return 0
    elif [[ "$rc" -eq 2 ]]; then
      return 1
    fi
    gave_up=0
    i=0
    while [[ "$i" -lt 4 ]]; do
      if ! claim_mutex_wait "$start" "$timeout" "$start_ms"; then
        gave_up=1
        break
      fi
      i=$((i + 1))
      if [[ "$CLAIM_MUTEX_POLL" == "1" ]]; then
        break
      fi
    done
    if [[ "$gave_up" -eq 1 ]]; then
      rc=0
      attempt_acquire || rc=$?
      if [[ "$rc" -eq 0 ]]; then
        printf '%s\n' "$TOKEN"
        trap - INT TERM
        return 0
      elif [[ "$rc" -eq 2 ]]; then
        return 1
      fi
      report_timeout "$start"
      return 124
    fi
  done
}

do_heartbeat() {
  local now token_sql sql changes
  if [[ -z "$DB_PATH" || ! -e "$DB_PATH" ]]; then
    printf 'resource-lock: not held\n' >&2
    return 1
  fi
  now="$(date +%s)"
  token_sql="$(sql_lit "$TOKEN")"
  sql="UPDATE locks SET heartbeat_at=$now WHERE token=$token_sql; SELECT changes();"
  run_sql "$DB_PATH" 5000 "$sql" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    if [[ "$SQL_ERR" == *"no such table"* ]]; then
      printf 'resource-lock: not held\n' >&2
      return 1
    fi
    printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  changes="${SQL_OUT##*$'\n'}"
  changes="${changes%$'\r'}"
  if [[ "$changes" != "1" ]]; then
    printf 'resource-lock: not held\n' >&2
    return 1
  fi
  return 0
}

do_release() {
  local token_sql sql changes
  if [[ -z "$DB_PATH" || ! -e "$DB_PATH" ]]; then
    printf 'resource-lock: not held\n' >&2
    return 0
  fi
  token_sql="$(sql_lit "$TOKEN")"
  sql="DELETE FROM locks WHERE token=$token_sql; SELECT changes();"
  run_sql "$DB_PATH" 5000 "$sql" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    if [[ "$SQL_ERR" == *"no such table"* ]]; then
      printf 'resource-lock: not held\n' >&2
      return 0
    fi
    printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  changes="${SQL_OUT##*$'\n'}"
  changes="${changes%$'\r'}"
  if [[ "$changes" != "1" ]]; then
    printf 'resource-lock: not held\n' >&2
  fi
  return 0
}

trap cleanup_files EXIT

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi
MODE="$1"
shift
case "$MODE" in
  check | acquire | heartbeat | release) ;;
  *)
    usage
    exit 2
    ;;
esac

if [[ "$MODE" == "check" ]]; then
  if [[ $# -ne 0 ]]; then
    usage
    exit 2
  fi
elif [[ "$MODE" == "acquire" ]]; then
  RESOURCE_FLAG=0
  PROJECT_FLAG=0
  HAS_PID=0
  PID_ARG=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --resource)
        [[ $# -ge 2 ]] || { usage; exit 2; }
        [[ "$RESOURCE_FLAG" -eq 0 ]] || { usage; exit 2; }
        RESOURCE="$2"
        RESOURCE_FLAG=1
        shift 2
        ;;
      --project)
        [[ "$PROJECT_FLAG" -eq 0 ]] || { usage; exit 2; }
        PROJECT_FLAG=1
        shift
        ;;
      --pid)
        [[ $# -ge 2 ]] || { usage; exit 2; }
        [[ "$HAS_PID" -eq 0 ]] || { usage; exit 2; }
        PID_ARG="$2"
        HAS_PID=1
        shift 2
        ;;
      *)
        usage
        exit 2
        ;;
    esac
  done
  if [[ "$RESOURCE_FLAG" -eq 1 && "$PROJECT_FLAG" -eq 1 ]] ||
    [[ "$RESOURCE_FLAG" -eq 0 && "$PROJECT_FLAG" -eq 0 ]]; then
    usage
    exit 2
  fi
  if [[ "$RESOURCE_FLAG" -eq 1 ]]; then
    if [[ ! "$RESOURCE" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]]; then
      printf 'resource-lock: bad resource name\n' >&2
      exit 2
    fi
    TARGET="$RESOURCE"
  else
    RESOURCE="*"
    TARGET="*"
  fi
  if [[ "$HAS_PID" -eq 1 ]]; then
    if [[ ! "$PID_ARG" =~ ^[1-9][0-9]*$ ]]; then
      printf 'resource-lock: bad pid\n' >&2
      exit 2
    fi
    if ! kill -0 "$PID_ARG" 2>/dev/null; then
      printf 'resource-lock: pid is not running\n' >&2
      exit 2
    fi
  fi
else
  TOKEN_FLAG=0
  TOKEN=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --token)
        [[ $# -ge 2 ]] || { usage; exit 2; }
        [[ "$TOKEN_FLAG" -eq 0 ]] || { usage; exit 2; }
        TOKEN="$2"
        TOKEN_FLAG=1
        shift 2
        ;;
      *)
        usage
        exit 2
        ;;
    esac
  done
  if [[ "$TOKEN_FLAG" -eq 0 || ! "$TOKEN" =~ ^[0-9a-f]{32}$ ]]; then
    printf 'resource-lock: bad token\n' >&2
    exit 2
  fi
fi

check_sqlite || exit $?

if [[ "$MODE" == "check" ]]; then
  printf '%s\n' "$SQLITE_VERSION"
  exit 0
fi

resolve_project || exit 1
set_db_paths

if [[ "$MODE" == "acquire" ]]; then
  # Checked before anything is created.
  load_hosts || exit 1
  prepare_acquire_dirs || exit 1
  migrate_runs || exit 1
  ensure_locks_harness || exit 1
  rc=0
  do_acquire || rc=$?
  exit "$rc"
fi

check_existing_db || exit 1
if [[ ! -e "$DB_PATH" ]]; then
  if [[ "$MODE" == "release" ]]; then
    printf 'resource-lock: not held\n' >&2
    exit 0
  fi
  printf 'resource-lock: not held\n' >&2
  exit 1
fi
if [[ "$MODE" == "release" ]]; then
  rc=0
  do_release || rc=$?
  exit "$rc"
fi
rc=0
do_heartbeat || rc=$?
exit "$rc"
