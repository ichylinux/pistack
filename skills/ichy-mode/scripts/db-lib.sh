#!/usr/bin/env bash
# Shared SQLite helpers for the scripts that keep state in
# <project>/.pistack/tmp/db/locks.db (locks table, resource-lock.sh) and
# <project>/.pistack/tmp/db/stats.db (runs table, run-record.sh).
#
# Sourced, not run. The caller sources claim.sh and sets, before calling:
#   DB_TAG          message prefix, e.g. resource-lock
#   CALLER_UMASK    the umask before the caller's `umask 077`
#   PROJECT_DIR, MAIN_TOP, PROJECT_REL, DB_DIR, DB_PATH, STATS_DB_PATH
#   (see resolve_project, set_db_paths)
# The functions return non-zero on failure and print a `<DB_TAG>: ...` line.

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

check_sqlite() {
  local out ver major minor patch
  if ! command -v sqlite3 >/dev/null 2>&1; then
    printf "${DB_TAG}: sqlite3 not found\n" >&2
    return 3
  fi
  if ! out="$(sqlite3 --version 2>/dev/null)"; then
    printf "${DB_TAG}: cannot read sqlite3 version\n" >&2
    return 3
  fi
  out="${out%%$'\n'*}"
  out="${out%%$'\r'*}"
  ver="${out%% *}"
  if [[ ! "$ver" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
    printf "${DB_TAG}: cannot read sqlite3 version\n" >&2
    return 3
  fi
  major=$((10#${BASH_REMATCH[1]}))
  minor=$((10#${BASH_REMATCH[2]}))
  patch=$((10#${BASH_REMATCH[3]}))
  if (( major < 3 || (major == 3 && minor < 26) )); then
    printf "${DB_TAG}: sqlite3 3.26.0 or newer is required (found %s)\n" "$ver" >&2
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
    printf "${DB_TAG}: cannot find the main worktree\n" >&2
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
  STATS_DB_PATH="$DB_DIR/stats.db"
}

RUNS_TABLE_BODY="(id TEXT PRIMARY KEY, client TEXT NOT NULL, step TEXT NOT NULL, role TEXT NOT NULL, slug TEXT, provider TEXT, model TEXT, effort TEXT, started_at INTEGER NOT NULL, ended_at INTEGER, outcome TEXT, exit_code INTEGER, review_state TEXT, critical INTEGER, high INTEGER, medium INTEGER, must_fix INTEGER, question INTEGER, regression INTEGER, host TEXT);"
# The columns every version of the table has. A legacy table has no `host`, so
# migrated rows keep it NULL.
RUNS_COLUMNS="id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome, exit_code, review_state, critical, high, medium, must_fix, question, regression"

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
      printf "${DB_TAG}: refusing symlink: %s\n" "$cur" >&2
      return 1
    fi
    if [[ -e "$cur" ]]; then
      if [[ ! -d "$cur" ]]; then
        printf "${DB_TAG}: not a directory: %s\n" "$cur" >&2
        return 1
      fi
    elif ! (umask "$CALLER_UMASK" && mkdir "$cur" 2>/dev/null); then
      if [[ -L "$cur" || ! -d "$cur" ]]; then
        printf "${DB_TAG}: cannot create %s\n" "$cur" >&2
        return 1
      fi
    fi
  done
  return 0
}

check_existing_db() {
  local ns="$PROJECT_DIR/.pistack" tmp_dir="$PROJECT_DIR/.pistack/tmp"
  if [[ -L "$ns" || ( -e "$ns" && ! -d "$ns" ) ]]; then
    printf "${DB_TAG}: refusing path: %s\n" "$ns" >&2
    return 1
  fi
  if [[ -L "$tmp_dir" || ( -e "$tmp_dir" && ! -d "$tmp_dir" ) ]]; then
    printf "${DB_TAG}: refusing path: %s\n" "$tmp_dir" >&2
    return 1
  fi
  if [[ -L "$DB_DIR" || ( -e "$DB_DIR" && ! -d "$DB_DIR" ) ]]; then
    printf "${DB_TAG}: refusing path: %s\n" "$DB_DIR" >&2
    return 1
  fi
  local path
  for path in "$DB_PATH" "$STATS_DB_PATH"; do
    if [[ -L "$path" ]]; then
      printf "${DB_TAG}: refusing symlink: %s\n" "$path" >&2
      return 1
    fi
    if [[ -e "$path" && ! -f "$path" ]]; then
      printf "${DB_TAG}: not a regular file: %s\n" "$path" >&2
      return 1
    fi
  done
  return 0
}

run_sql() { # <db> <timeout-ms> <sql>
  local db="$1" tmo="$2" sql="$3"
  if [[ -z "$SQL_ERR_FILE" ]]; then
    SQL_ERR_FILE="$(mktemp "${TMPDIR:-/tmp}/${DB_TAG}.XXXXXX")" || {
      printf "${DB_TAG}: cannot create a temporary file\n" >&2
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


# Add the `host` column to a `runs` table in stats.db that was created without
# it. Existing rows keep NULL. Does nothing when the table does not exist yet.
ensure_runs_host() {
  run_sql "$STATS_DB_PATH" 5000 "SELECT count(*) > 0 AND sum(name = 'host') = 0 FROM pragma_table_info('runs');" || return 1
  if [[ "$SQL_RC" -eq 0 ]]; then
    [[ "${SQL_OUT%%[$'\r\n']*}" == "1" ]] || return 0
    run_sql "$STATS_DB_PATH" 5000 "BEGIN IMMEDIATE; ALTER TABLE runs ADD COLUMN host TEXT; COMMIT;" || return 1
    # Another process may have added the column first.
    if [[ "$SQL_RC" -eq 0 || "$SQL_ERR" == *"duplicate column name: host"* ]]; then
      return 0
    fi
  fi
  printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
  return 1
}

# Move the legacy `runs` table from locks.db into stats.db, then drop it from
# locks.db. Safe to run repeatedly and when locks.db or its `runs` table is
# absent. Existing rows in stats.db win on duplicate ids.
migrate_runs() {
  local has stats_q sql
  [[ -n "$DB_PATH" && -n "$STATS_DB_PATH" ]] || return 0
  [[ -f "$DB_PATH" ]] || return 0
  run_sql "$DB_PATH" 5000 "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='runs';" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  has="${SQL_OUT%%$'\n'*}"
  has="${has%$'\r'}"
  [[ "$has" == "1" ]] || return 0
  stats_q="$(sql_lit "$STATS_DB_PATH")"
  sql="BEGIN IMMEDIATE;"
  sql="$sql CREATE TABLE IF NOT EXISTS stats.runs $RUNS_TABLE_BODY"
  sql="$sql INSERT OR IGNORE INTO stats.runs ($RUNS_COLUMNS) SELECT $RUNS_COLUMNS FROM main.runs;"
  sql="$sql DROP TABLE main.runs;"
  sql="$sql COMMIT;"
  run_sql "$DB_PATH" 5000 "ATTACH DATABASE $stats_q AS stats; $sql" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    # Another process may have finished the same migration first.
    if [[ "$SQL_ERR" == *"no such table: main.runs"* ]]; then
      run_sql "$DB_PATH" 5000 "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='runs';" || return 1
      if [[ "$SQL_RC" -eq 0 && "${SQL_OUT%%$'\n'*}" == "0" ]]; then
        return 0
      fi
    fi
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  return 0
}
