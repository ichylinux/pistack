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
# Exit: 0 ok, 1 runtime error, 2 usage error, 3 sqlite3 missing or too old,
# 124 wait limit reached.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/claim.sh"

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
HOST=""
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

one_line() {
  local s="$1"
  s="${s//$'\n'/ }"
  s="${s//$'\r'/ }"
  printf '%s' "$s"
}

sql_lit() {
  local q="'" s="$1"
  s="${s//$q/$q$q}"
  printf "'%s'" "$s"
}

sanitize_field() {
  printf '%s' "$1" | tr '\r\n|' '___'
}

check_sqlite() {
  local out ver major minor patch
  if ! command -v sqlite3 >/dev/null 2>&1; then
    printf 'resource-lock: sqlite3 not found\n' >&2
    return 3
  fi
  if ! out="$(sqlite3 --version 2>/dev/null)"; then
    printf 'resource-lock: cannot read sqlite3 version\n' >&2
    return 3
  fi
  out="${out%%$'\n'*}"
  out="${out%%$'\r'*}"
  ver="${out%% *}"
  if [[ ! "$ver" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
    printf 'resource-lock: cannot read sqlite3 version\n' >&2
    return 3
  fi
  major=$((10#${BASH_REMATCH[1]}))
  minor=$((10#${BASH_REMATCH[2]}))
  patch=$((10#${BASH_REMATCH[3]}))
  if (( major < 3 || (major == 3 && minor < 26) )); then
    printf 'resource-lock: sqlite3 3.26.0 or newer is required (found %s)\n' "$ver" >&2
    return 3
  fi
  SQLITE_VERSION="$ver"
  return 0
}

first_worktree() {
  local out line first="" bare=0
  out="$(git worktree list --porcelain 2>/dev/null)" || return 1
  while IFS= read -r line; do
    case "$line" in
      worktree\ *)
        if [[ -z "$first" ]]; then
          first="${line#worktree }"
        else
          break
        fi
        ;;
      bare)
        if [[ -n "$first" ]]; then
          bare=1
          break
        fi
        ;;
      "")
        if [[ -n "$first" ]]; then
          break
        fi
        ;;
    esac
  done <<<"$out"
  if [[ -z "$first" || "$bare" -eq 1 ]]; then
    return 1
  fi
  printf '%s\n' "$first"
}

resolve_project() {
  local gd="" gc="" top="" prefix=""
  if ! command -v git >/dev/null 2>&1; then
    PROJECT_DIR="$(pwd -P)"
    return 0
  fi
  if ! gd="$(git rev-parse --path-format=absolute --git-dir 2>/dev/null)" || [[ -z "$gd" ]]; then
    PROJECT_DIR="$(pwd -P)"
    return 0
  fi
  if ! gc="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || [[ -z "$gc" ]]; then
    PROJECT_DIR="$(pwd -P)"
    return 0
  fi
  gd="${gd%/}"
  gc="${gc%/}"
  if [[ "$gd" == "$gc" ]]; then
    PROJECT_DIR="$(pwd -P)"
    return 0
  fi
  if ! top="$(first_worktree)"; then
    printf 'resource-lock: cannot find the main worktree\n' >&2
    return 1
  fi
  prefix="$(git rev-parse --show-prefix 2>/dev/null || true)"
  prefix="${prefix%/}"
  MAIN_TOP="${top%/}"
  PROJECT_REL="$prefix"
  if [[ -n "$prefix" ]]; then
    PROJECT_DIR="${top%/}/$prefix"
  else
    PROJECT_DIR="${top%/}"
  fi
  return 0
}

set_db_paths() {
  DB_DIR="$PROJECT_DIR/.pistack/tmp/db"
  DB_PATH="$DB_DIR/locks.db"
}

# These become ordinary source directories, so they get the caller's umask.
ensure_main_project_dir() {
  local cur="$MAIN_TOP" rest="$PROJECT_REL" part
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    if [[ "$rest" == */* ]]; then
      rest="${rest#*/}"
    else
      rest=""
    fi
    cur="${cur%/}/$part"
    if [[ -L "$cur" ]]; then
      printf 'resource-lock: refusing symlink: %s\n' "$cur" >&2
      return 1
    fi
    if [[ -e "$cur" ]]; then
      if [[ ! -d "$cur" ]]; then
        printf 'resource-lock: not a directory: %s\n' "$cur" >&2
        return 1
      fi
    elif ! (umask "$CALLER_UMASK" && mkdir "$cur" 2>/dev/null); then
      if [[ -L "$cur" || ! -d "$cur" ]]; then
        printf 'resource-lock: cannot create %s\n' "$cur" >&2
        return 1
      fi
    fi
  done
  return 0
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
  return 0
}

check_existing_db() {
  local ns="$PROJECT_DIR/.pistack" tmp_dir="$PROJECT_DIR/.pistack/tmp"
  if [[ -L "$ns" || ( -e "$ns" && ! -d "$ns" ) ]]; then
    printf 'resource-lock: refusing path: %s\n' "$ns" >&2
    return 1
  fi
  if [[ -L "$tmp_dir" || ( -e "$tmp_dir" && ! -d "$tmp_dir" ) ]]; then
    printf 'resource-lock: refusing path: %s\n' "$tmp_dir" >&2
    return 1
  fi
  if [[ -L "$DB_DIR" || ( -e "$DB_DIR" && ! -d "$DB_DIR" ) ]]; then
    printf 'resource-lock: refusing path: %s\n' "$DB_DIR" >&2
    return 1
  fi
  if [[ -L "$DB_PATH" ]]; then
    printf 'resource-lock: refusing symlink: %s\n' "$DB_PATH" >&2
    return 1
  fi
  if [[ -e "$DB_PATH" && ! -f "$DB_PATH" ]]; then
    printf 'resource-lock: not a regular file: %s\n' "$DB_PATH" >&2
    return 1
  fi
  return 0
}

run_sql() { # <db> <timeout-ms> <sql>
  local db="$1" tmo="$2" sql="$3"
  if [[ -z "$SQL_ERR_FILE" ]]; then
    SQL_ERR_FILE="$(mktemp "${TMPDIR:-/tmp}/resource-lock.XXXXXX")" || {
      printf 'resource-lock: cannot create a temporary file\n' >&2
      return 1
    }
  fi
  : >"$SQL_ERR_FILE"
  SQL_RC=0
  SQL_OUT="$(printf '.timeout %s\n%s\n' "$tmo" "$sql" | sqlite3 -init /dev/null -batch -bail -noheader -list "$db" 2>"$SQL_ERR_FILE")" || SQL_RC=$?
  SQL_ERR="$(cat "$SQL_ERR_FILE")"
  return 0
}

is_busy_err() {
  case "$1" in
    *"database is locked"* | *"database table is locked"* | *"database schema is locked"*) return 0 ;;
  esac
  return 1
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

attempt_acquire() {
  local target_sql host_sql select_sql res tok own pid hb line
  local held stale has_held=0 now sql i count hb_lit
  local stale_tokens=() stale_hbs=() stale_res=()
  BLOCKERS=()
  target_sql="$(sql_lit "$RESOURCE")"
  host_sql="$(sql_lit "$HOST")"

  if [[ -e "$DB_PATH" ]]; then
    select_sql="SELECT resource, token, owner, pid, heartbeat_at FROM locks WHERE host=$host_sql AND (resource=$target_sql OR resource='*' OR $target_sql='*');"
    run_sql "$DB_PATH" 200 "$select_sql" || return 2
    if [[ "$SQL_RC" -ne 0 ]]; then
      if [[ "$SQL_ERR" == *"no such table"* ]]; then
        :
      elif is_busy_err "$SQL_ERR"; then
        return 1
      else
        printf 'resource-lock: sqlite3 failed: %s\n' "$(one_line "$SQL_ERR")" >&2
        return 2
      fi
    else
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        IFS='|' read -r res tok own pid hb <<<"$line"
        held=0
        stale=0
        if [[ "$pid" =~ ^[1-9][0-9]*$ ]]; then
          if kill -0 "$pid" 2>/dev/null; then
            held=1
          else
            stale=1
          fi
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
          BLOCKERS+=("$res ${HOST}:${own} ${pid}")
        elif [[ "$stale" -eq 1 ]]; then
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
  sql="$sql CREATE TABLE IF NOT EXISTS locks (host TEXT NOT NULL, resource TEXT NOT NULL, token TEXT NOT NULL UNIQUE, owner TEXT NOT NULL, pid TEXT NOT NULL, started_at INTEGER NOT NULL, heartbeat_at INTEGER NOT NULL, PRIMARY KEY (host, resource));"
  i=0
  while [[ "$i" -lt "${#stale_tokens[@]}" ]]; do
    if [[ "${stale_hbs[$i]}" =~ ^[0-9]{1,15}$ ]]; then
      hb_lit="${stale_hbs[$i]}"
    else
      hb_lit="$(sql_lit "${stale_hbs[$i]}")"
    fi
    sql="$sql DELETE FROM locks WHERE host=$host_sql AND resource=$(sql_lit "${stale_res[$i]}") AND token=$(sql_lit "${stale_tokens[$i]}") AND heartbeat_at=$hb_lit;"
    i=$((i + 1))
  done
  sql="$sql INSERT INTO locks (host, resource, token, owner, pid, started_at, heartbeat_at) SELECT $host_sql, $target_sql, $(sql_lit "$TOKEN"), $(sql_lit "$OWNER"), $(sql_lit "$PID"), $now, $now WHERE NOT EXISTS (SELECT 1 FROM locks WHERE host=$host_sql AND (resource=$target_sql OR resource='*' OR $target_sql='*'));"
  sql="$sql SELECT count(*) FROM locks WHERE token=$(sql_lit "$TOKEN");"
  sql="$sql COMMIT;"
  run_sql "$DB_PATH" 200 "$sql" || return 2
  if [[ "$SQL_RC" -ne 0 ]]; then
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
  HOST="$(sanitize_field "$(claim_self_host)")"
  if [[ -z "$HOST" ]]; then
    printf 'resource-lock: host is empty\n' >&2
    return 1
  fi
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
  prepare_acquire_dirs || exit 1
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
