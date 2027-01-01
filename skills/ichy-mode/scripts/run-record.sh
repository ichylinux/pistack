#!/usr/bin/env bash
# Record ichy-mode subagent runs in the `runs` table of stats.db, and print stats.
#
#   run-record.sh start --step <step> --client <pi|cursor|claude>
#                       [--title <title> | --slug <slug>]
#                       [--provider <p>] [--model <m>] [--effort <e>] [--cwd <dir>]
#   run-record.sh finish --id <id> --outcome <ok|fail|usage-limit|interrupted|timeout|canceled>
#                        [--exit <n>] [--cwd <dir>]
#   run-record.sh stats [--save] [--cwd <dir>]
#
# start prints the run id (32 hex digits) and writes one row. finish sets
# ended_at, outcome, exit_code; for a review run it also copies the newest
# REVIEW of the slug when that REVIEW was written after the run started.
# stats prints Markdown tables (the definitions are in SKILL.md). With --save it
# writes them to <project>/.pistack/tmp/stats/<YYYY-MM-DD>.md instead (replacing
# the file of the same day) and prints only its absolute path. With no records,
# --save writes no file and prints the message to stderr.
# The database is <project>/.pistack/tmp/db/stats.db (see db-lib.sh).
# A legacy `runs` table in locks.db is migrated to stats.db before use.
# start does nothing when ICHY_RUN_RECORD=0 or <project>/.pistack is missing.
# finish does nothing when ICHY_RUN_RECORD=0. stats ignores ICHY_RUN_RECORD.
# Exit: 0 ok, 1 runtime error or unknown run id, 2 usage error,
# 3 sqlite3 missing or too old.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_DIR="$SCRIPT_DIR/../.."

source "$SKILLS_DIR/ichy-cleanup/scripts/claim.sh"
DB_TAG=run-record
PROJECT_DIR=""
MAIN_TOP=""
PROJECT_REL=""
DB_DIR=""
DB_PATH=""
STATS_DB_PATH=""
SQLITE_VERSION=""
SQL_ERR_FILE=""
SQL_OUT=""
SQL_ERR=""
SQL_RC=0
source "$SCRIPT_DIR/db-lib.sh"

CALLER_UMASK="$(umask)"
umask 077

MODE=""
STEP=""
CLIENT=""
TITLE=""
SLUG=""
PROVIDER=""
MODEL=""
EFFORT=""
ID=""
OUTCOME=""
EXIT_ARG=""
CWD_ARG=""
SAVE=0
SAVE_TMP=""
ROLE=""
SEEN=" "
REVIEW_SETS=""
NO_RUNS_MSG="記録がありません"

usage() {
  printf 'usage: run-record.sh start --step <step> --client <pi|cursor|claude> [--title <title> | --slug <slug>] [--provider <p>] [--model <m>] [--effort <e>] [--cwd <dir>]\n' >&2
  printf '       run-record.sh finish --id <id> --outcome <ok|fail|usage-limit|interrupted|timeout|canceled> [--exit <n>] [--cwd <dir>]\n' >&2
  printf '       run-record.sh stats [--save] [--cwd <dir>]\n' >&2
}

cleanup_files() {
  if [[ -n "$SQL_ERR_FILE" ]]; then
    rm -f "$SQL_ERR_FILE" 2>/dev/null || true
    SQL_ERR_FILE=""
  fi
  if [[ -n "$SAVE_TMP" ]]; then
    rm -f "$SAVE_TMP" 2>/dev/null || true
    SAVE_TMP=""
  fi
}
trap cleanup_files EXIT

# Text fields never carry a newline, tab, or `|` into the table.
field() { printf '%s' "$1" | tr '\r\n\t|' '____'; }

valid_step() {
  case "$1" in
    spec | execute | review | fix | retro | cleanup | arena-frame | arena-candidate | arena-judge | arena-graft) return 0 ;;
  esac
  return 1
}

role_of() {
  case "$1" in
    spec | retro | arena-frame) ROLE=techlead ;;
    execute | fix | arena-candidate | arena-graft) ROLE=implementer ;;
    review | arena-judge) ROLE=reviewer ;;
    cleanup) ROLE=staff ;;
  esac
}

# One-decimal ratio as a percentage, or `-` when the denominator is 0.
pct() { awk -v a="$1" -v b="$2" 'BEGIN { if (b + 0 == 0) print "-"; else printf "%.1f%%", a * 100 / b }'; }
# One-decimal average, or `-` when the count is 0.
avg1() { awk -v a="$1" -v b="$2" 'BEGIN { if (b + 0 == 0) print "-"; else printf "%.1f", a / b }'; }
# Rounded integer, or `-` when the count is 0.
avg0() { awk -v a="$1" -v b="$2" 'BEGIN { if (b + 0 == 0) print "-"; else printf "%d", a / b + 0.5 }'; }

# Turn `a|b|c` lines on stdin into Markdown table rows.
md_rows() { awk -F'|' 'NF { line = "|"; for (i = 1; i <= NF; i++) line = line " " $i " |"; print line }'; }

parse_args() {
  local name value
  case "$MODE" in
    start) ALLOWED=" step client title slug provider model effort cwd " ;;
    finish) ALLOWED=" id outcome exit cwd " ;;
    stats) ALLOWED=" save cwd " ;;
    *) usage; exit 2 ;;
  esac
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        name=save
        value=""
        ;;
      --step | --client | --title | --slug | --provider | --model | --effort | --id | --outcome | --exit | --cwd)
        [[ $# -ge 2 ]] || { usage; exit 2; }
        name="${1#--}"
        value="$2"
        ;;
      *)
        usage
        exit 2
        ;;
    esac
    if [[ "$ALLOWED" != *" $name "* || "$SEEN" == *" $name "* ]]; then
      usage
      exit 2
    fi
    SEEN="$SEEN$name "
    case "$name" in
      step) STEP="$value" ;;
      client) CLIENT="$value" ;;
      title) TITLE="$value" ;;
      slug) SLUG="$value" ;;
      provider) PROVIDER="$value" ;;
      model) MODEL="$value" ;;
      effort) EFFORT="$value" ;;
      id) ID="$value" ;;
      outcome) OUTCOME="$value" ;;
      exit) EXIT_ARG="$value" ;;
      cwd) CWD_ARG="$value" ;;
      save)
        SAVE=1
        shift
        continue
        ;;
    esac
    shift 2
  done
}

validate_args() {
  case "$MODE" in
    start)
      valid_step "$STEP" || { printf 'run-record: bad step\n' >&2; exit 2; }
      case "$CLIENT" in pi | cursor | claude) ;; *) printf 'run-record: bad client\n' >&2; exit 2 ;; esac
      if [[ -n "$TITLE" && -n "$SLUG" ]]; then usage; exit 2; fi
      role_of "$STEP"
      if [[ -n "$TITLE" ]]; then
        SLUG="$(claim_slug_from_title "$TITLE")"
      fi
      SLUG="$(field "$SLUG")"
      PROVIDER="$(field "$PROVIDER")"
      MODEL="$(field "$MODEL")"
      EFFORT="$(field "$EFFORT")"
      if [[ -z "$MODEL" || "$MODEL" == "inherit" ]]; then MODEL=""; fi
      ;;
    finish)
      [[ "$ID" =~ ^[0-9a-f]{32}$ ]] || { printf 'run-record: bad id\n' >&2; exit 2; }
      case "$OUTCOME" in
        ok | fail | usage-limit | interrupted | timeout | canceled) ;;
        *) printf 'run-record: bad outcome\n' >&2; exit 2 ;;
      esac
      if [[ -n "$EXIT_ARG" && ! "$EXIT_ARG" =~ ^[0-9]{1,5}$ ]]; then
        printf 'run-record: bad exit code\n' >&2
        exit 2
      fi
      ;;
  esac
}

do_start() {
  local id now sql host
  if [[ -n "$PROJECT_REL" ]]; then
    ensure_main_project_dir || return 1
  fi
  claim_ensure_tmp_dir "$PROJECT_DIR/.pistack" "db" "$DB_TAG" || return 1
  check_existing_db || return 1
  migrate_runs || return 1
  run_sql ":memory:" 5000 "SELECT lower(hex(randomblob(16)));" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  id="${SQL_OUT%%$'\n'*}"
  id="${id%$'\r'}"
  if [[ ! "$id" =~ ^[0-9a-f]{32}$ ]]; then
    printf '%s: could not create an id\n' "$DB_TAG" >&2
    return 1
  fi
  ensure_runs_host || return 1
  # An unusable models.conf does not stop a record: the OS name is used.
  claim_resolve_host || true
  host="$(field "$(claim_self_host)")"
  now="$(date +%s)"
  sql="BEGIN IMMEDIATE; CREATE TABLE IF NOT EXISTS runs $RUNS_TABLE_BODY"
  sql="$sql INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, host) VALUES ($(sql_lit "$id"), $(sql_lit "$CLIENT"), $(sql_lit "$STEP"), $(sql_lit "$ROLE"), $(sql_lit "$SLUG"), $(sql_lit "$PROVIDER"), $(sql_lit "$MODEL"), $(sql_lit "$EFFORT"), $now, $(sql_lit "$host"));"
  sql="$sql COMMIT;"
  run_sql "$STATS_DB_PATH" 5000 "$sql" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  printf '%s\n' "$id"
}

# Sets REVIEW_SETS (extra SET clauses) from the newest REVIEW of <slug> when it
# was written at or after <started>. Any failure leaves REVIEW_SETS empty.
review_sets() { # <slug> <started>
  local slug="$1" started="$2" dir path age now line summary
  local f1 f2 f3 f4 state must q reg c h m
  REVIEW_SETS=""
  dir="$CWD_ARG/.pistack/sessions"
  path="$(bash "$SKILLS_DIR/ichy-cleanup/scripts/latest-session-file.sh" --slug "$slug" --kind REVIEW "$dir" 2>/dev/null)" || return 0
  [[ -n "$path" && -f "$path" ]] || return 0
  age="$(claim_dir_age "$path" 2>/dev/null)" || return 0
  now="$(date +%s)"
  (( now - age >= started )) || return 0
  line="$(bash "$SKILLS_DIR/ichy-cleanup/scripts/review-state.sh" "$path" 2>/dev/null)" || return 0
  IFS=$'\t' read -r f1 f2 f3 f4 <<<"$line" || true
  state="${f1#state=}"
  must="${f2#must_fix=}"
  q="${f3#question=}"
  reg="${f4#regression=}"
  summary="$(bash "$SKILLS_DIR/ichy-fix/scripts/list-findings.sh" "$path" --summary 2>/dev/null)" || return 0
  c="$(printf '%s\n' "$summary" | tr '\t' '\n' | sed -n 's/^critical=//p')"
  h="$(printf '%s\n' "$summary" | tr '\t' '\n' | sed -n 's/^high=//p')"
  m="$(printf '%s\n' "$summary" | tr '\t' '\n' | sed -n 's/^medium=//p')"
  [[ "$state" =~ ^[a-z-]+$ && "$must" =~ ^[0-9]+$ && "$q" =~ ^[0-9]+$ && "$reg" =~ ^[0-9]+$ ]] || return 0
  [[ "$c" =~ ^[0-9]+$ && "$h" =~ ^[0-9]+$ && "$m" =~ ^[0-9]+$ ]] || return 0
  REVIEW_SETS=", review_state=$(sql_lit "$state"), must_fix=$((10#$must)), question=$((10#$q)), regression=$((10#$reg)), critical=$((10#$c)), high=$((10#$h)), medium=$((10#$m))"
}

do_finish() {
  local row step slug started now exit_sql sql
  check_existing_db || return 1
  migrate_runs || return 1
  if [[ ! -f "$STATS_DB_PATH" ]]; then
    printf '%s: no such run: %s\n' "$DB_TAG" "$ID" >&2
    return 1
  fi
  run_sql "$STATS_DB_PATH" 5000 "SELECT step, slug, started_at FROM runs WHERE id=$(sql_lit "$ID");" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    if [[ "$SQL_ERR" == *"no such table"* ]]; then
      printf '%s: no such run: %s\n' "$DB_TAG" "$ID" >&2
      return 1
    fi
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  row="${SQL_OUT%%$'\n'*}"
  if [[ -z "$row" ]]; then
    printf '%s: no such run: %s\n' "$DB_TAG" "$ID" >&2
    return 1
  fi
  IFS='|' read -r step slug started <<<"$row" || true
  now="$(date +%s)"
  REVIEW_SETS=""
  if [[ "$step" == "review" && -n "$slug" && "$started" =~ ^[0-9]+$ ]]; then
    review_sets "$slug" "$started"
  fi
  exit_sql="NULL"
  if [[ -n "$EXIT_ARG" ]]; then
    exit_sql="$((10#$EXIT_ARG))"
  fi
  sql="BEGIN IMMEDIATE; UPDATE runs SET ended_at=$now, outcome=$(sql_lit "$OUTCOME"), exit_code=$exit_sql$REVIEW_SETS WHERE id=$(sql_lit "$ID"); COMMIT;"
  run_sql "$STATS_DB_PATH" 5000 "$sql" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
}

# Common prefix for the stats queries. Model = provider/model; an empty model
# is `inherit`. A session is a non-empty slug with a spec/execute/review/fix run.
# A review is a review run whose review_state is one of the four decided states.
STATS_WITH="WITH r AS (SELECT rowid AS rid, step, slug, provider, model, effort, started_at, ended_at, outcome, review_state, must_fix, COALESCE(NULLIF(model, ''), 'inherit') AS m0 FROM runs),
rm AS (SELECT r.*, CASE WHEN COALESCE(provider, '') = '' THEN m0 ELSE provider || '/' || m0 END AS mdl FROM r),
s AS (SELECT DISTINCT slug FROM runs WHERE COALESCE(slug, '') <> '' AND step IN ('spec', 'execute', 'review', 'fix')),
rv AS (SELECT slug, review_state, must_fix, started_at, rid, row_number() OVER (PARTITION BY slug ORDER BY started_at, rid) AS seq, count(*) OVER (PARTITION BY slug) AS total FROM r WHERE step = 'review' AND review_state IN ('resolved', 'must-fix', 'question', 'regression') AND slug IN (SELECT slug FROM s)),
lastrv AS (SELECT slug, review_state AS st FROM rv WHERE seq = total),
cnt AS (SELECT slug, max(seq) AS n FROM rv GROUP BY slug)"

# A stats query. A sqlite3 failure is an error; the caller then prints nothing.
stats_sql() { # <sql>
  run_sql "$STATS_DB_PATH" 5000 "$1" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  return 0
}

do_stats_body() {
  local n sql out ses_runs sess_secs first last
  local sessions resolved total
  check_existing_db || return 1
  migrate_runs || return 1
  if [[ ! -f "$STATS_DB_PATH" ]]; then
    printf '%s\n' "$NO_RUNS_MSG"
    return 0
  fi
  run_sql "$STATS_DB_PATH" 5000 "SELECT count(*) FROM runs;" || return 1
  if [[ "$SQL_RC" -ne 0 ]]; then
    if [[ "$SQL_ERR" == *"no such table"* ]]; then
      printf '%s\n' "$NO_RUNS_MSG"
      return 0
    fi
    printf '%s: sqlite3 failed: %s\n' "$DB_TAG" "$(one_line "$SQL_ERR")" >&2
    return 1
  fi
  n="${SQL_OUT%%$'\n'*}"
  if [[ "$n" == "0" || -z "$n" ]]; then
    printf '%s\n' "$NO_RUNS_MSG"
    return 0
  fi

  stats_sql "$STATS_WITH SELECT count(*), COALESCE(date(min(started_at), 'unixepoch', 'localtime'), '-'), COALESCE(date(max(started_at), 'unixepoch', 'localtime'), '-'), (SELECT count(*) FROM s), (SELECT count(*) FROM lastrv WHERE st = 'resolved'), (SELECT count(*) FROM r WHERE COALESCE(slug, '') IN (SELECT slug FROM s)), (SELECT COALESCE(sum(ended_at - started_at), 0) FROM r WHERE COALESCE(slug, '') IN (SELECT slug FROM s) AND ended_at IS NOT NULL) FROM r;" || return 1
  IFS='|' read -r total first last sessions resolved ses_runs sess_secs <<<"$SQL_OUT" || true

  printf '## 概要\n\n| 項目 | 値 |\n|---|---|\n'
  printf '| サブエージェント起動数 | %s |\n' "$total"
  printf '| 最初の記録 | %s |\n' "$first"
  printf '| 最後の記録 | %s |\n' "$last"
  printf '| セッション数 | %s |\n' "$sessions"
  printf '| 解決済みセッション数 | %s |\n' "$resolved"
  printf '| 完了率 | %s |\n' "$(pct "$resolved" "$sessions")"
  printf '| 1セッションあたりの平均起動数（spec/execute/review/fix） | %s |\n' "$(avg1 "$ses_runs" "$sessions")"
  printf '| 1セッションあたりの平均合計分（サブエージェント実行時間） | %s |\n' "$(avg1 "$sess_secs" "$((sessions * 60))")"

  printf '\n## ステップ・モデル別\n\n| step | モデル | effort | 起動数 | ok | fail | usage-limit | interrupted | timeout | canceled | 未終了 | 平均秒 | 合計秒 |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|\n'
  stats_sql "$STATS_WITH SELECT step, mdl, COALESCE(NULLIF(effort, ''), '-'), count(*), sum(COALESCE(outcome, '') = 'ok'), sum(COALESCE(outcome, '') = 'fail'), sum(COALESCE(outcome, '') = 'usage-limit'), sum(COALESCE(outcome, '') = 'interrupted'), sum(COALESCE(outcome, '') = 'timeout'), sum(COALESCE(outcome, '') = 'canceled'), sum(ended_at IS NULL), CASE WHEN sum(ended_at IS NOT NULL) = 0 THEN '-' ELSE CAST(round(avg(ended_at - started_at)) AS INTEGER) END, CASE WHEN sum(ended_at IS NOT NULL) = 0 THEN '-' ELSE sum(ended_at - started_at) END FROM rm GROUP BY step, mdl, COALESCE(NULLIF(effort, ''), '-') ORDER BY step, mdl, COALESCE(NULLIF(effort, ''), '-');" || return 1
  out="$(printf '%s\n' "$SQL_OUT" | md_rows)"
  [[ -z "$out" ]] || printf '%s\n' "$out"

  printf '\n## must-fix の発生率\n\n| 区分 | レビュー数 | must-fix あり | 率 | 平均 must-fix |\n|---|---|---|---|---|\n'
  stats_sql "$STATS_WITH SELECT '初回', count(*), COALESCE(sum(COALESCE(must_fix, 0) > 0), 0), COALESCE(sum(COALESCE(must_fix, 0)), 0) FROM rv WHERE seq = 1 UNION ALL SELECT '全体', count(*), COALESCE(sum(COALESCE(must_fix, 0) > 0), 0), COALESCE(sum(COALESCE(must_fix, 0)), 0) FROM rv;" || return 1
  out=""
  while IFS='|' read -r label rn has sumfix; do
    [[ -n "$label" ]] || continue
    out="$out$label|$rn|$has|$(pct "$has" "$rn")|$(avg1 "$sumfix" "$rn")"$'\n'
  done <<<"$SQL_OUT"
  [[ -z "$out" ]] || printf '%s' "$out" | md_rows

  printf '\n## 周回数\n\n| レビュー回数 | セッション数 |\n|---|---|\n'
  stats_sql "$STATS_WITH SELECT n, count(*) FROM cnt GROUP BY n ORDER BY n;" || return 1
  out="$(printf '%s\n' "$SQL_OUT" | md_rows)"
  [[ -z "$out" ]] || printf '%s\n' "$out"
  stats_sql "$STATS_WITH SELECT count(*), COALESCE(avg(n), 0) FROM cnt;" || return 1
  IFS='|' read -r sessions ses_runs <<<"$SQL_OUT" || true
  if [[ "$sessions" == "0" ]]; then
    printf '| 平均 | - |\n'
  else
    printf '| 平均 | %s |\n' "$(avg1 "$ses_runs" 1)"
  fi

  printf '\n## 実装モデル別\n\n| モデル | セッション数 | 初回 must-fix 0 | 率 | 平均レビュー回数 |\n|---|---|---|---|---|\n'
  stats_sql "$STATS_WITH, fr AS (SELECT slug, started_at AS first_at FROM rv WHERE seq = 1), ex AS (SELECT rm.slug, rm.mdl, row_number() OVER (PARTITION BY rm.slug ORDER BY rm.started_at DESC, rm.rid DESC) AS k FROM rm JOIN fr ON fr.slug = rm.slug WHERE rm.step = 'execute' AND rm.outcome = 'ok' AND rm.started_at < fr.first_at), ex1 AS (SELECT slug, mdl FROM ex WHERE k = 1) SELECT ex1.mdl, count(*), sum(CASE WHEN rv1.must_fix = 0 THEN 1 ELSE 0 END), COALESCE(avg(cnt.n), 0) FROM ex1 JOIN rv rv1 ON rv1.slug = ex1.slug AND rv1.seq = 1 JOIN cnt ON cnt.slug = ex1.slug GROUP BY ex1.mdl ORDER BY ex1.mdl;" || return 1
  out=""
  while IFS='|' read -r mdl ns zero avgrev; do
    [[ -n "$mdl" ]] || continue
    out="$out$mdl|$ns|$zero|$(pct "$zero" "$ns")|$(avg1 "$avgrev" 1)"$'\n'
  done <<<"$SQL_OUT"
  [[ -z "$out" ]] || printf '%s' "$out" | md_rows
  return 0
}

# Replaces the file of the same day in one step and prints its path.
save_stats() { # <report>
  local dir="$PROJECT_DIR/.pistack/tmp/stats" path
  claim_ensure_tmp_dir "$PROJECT_DIR/.pistack" "stats" "$DB_TAG" || return 1
  path="$dir/$(date +%Y-%m-%d).md"
  if [[ -L "$path" ]]; then
    printf '%s: refusing symlink: %s\n' "$DB_TAG" "$path" >&2
    return 1
  fi
  if [[ -e "$path" && ! -f "$path" ]]; then
    printf '%s: not a regular file: %s\n' "$DB_TAG" "$path" >&2
    return 1
  fi
  if ! SAVE_TMP="$(mktemp "$dir/.stats.XXXXXX")" ||
    ! printf '%s\n' "$1" >"$SAVE_TMP" ||
    ! mv -f "$SAVE_TMP" "$path"; then
    printf '%s: cannot write %s\n' "$DB_TAG" "$path" >&2
    return 1
  fi
  SAVE_TMP=""
  printf '%s\n' "$path"
}

# The report is built first, so a failed query prints nothing to stdout.
do_stats() {
  local out
  out="$(trap cleanup_files EXIT; do_stats_body)" || return 1
  if [[ "$SAVE" -eq 1 ]]; then
    if [[ "$out" == "$NO_RUNS_MSG" ]]; then
      printf '%s\n' "$out" >&2
      return 0
    fi
    save_stats "$out"
    return
  fi
  printf '%s\n' "$out"
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi
MODE="$1"
shift
parse_args "$@"
validate_args

if [[ -z "$CWD_ARG" ]]; then
  CWD_ARG="$PWD"
fi
if [[ ! -d "$CWD_ARG" ]]; then
  printf 'run-record: --cwd is not a directory: %s\n' "$CWD_ARG" >&2
  exit 2
fi
cd "$CWD_ARG"
CWD_ARG="$PWD"

if [[ "$MODE" != "stats" && "${ICHY_RUN_RECORD:-1}" == "0" ]]; then
  exit 0
fi

resolve_project || exit 1
set_db_paths

# start does nothing without <project>/.pistack, so it must not need sqlite3.
if [[ "$MODE" == "start" && ! -d "$PROJECT_DIR/.pistack" ]]; then
  exit 0
fi

check_sqlite || exit $?

if [[ "$MODE" == "start" ]]; then
  do_start || exit 1
  exit 0
fi
if [[ "$MODE" == "finish" ]]; then
  do_finish || exit 1
  exit 0
fi
do_stats || exit 1
exit 0
