#!/usr/bin/env bash
# run-record.sh（start / finish / stats）と dispatch.sh からの記録を確かめる。
# 記録は一時プロジェクトの stats.db にだけ書く。実 pi は使わない（ICHY_PI の偽物）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RR="$ROOT/skills/ichy-mode/scripts/run-record.sh"
D="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
tmpd="$(mktemp -d)"
BG_PID=""
cleanup() {
  if [[ -n "$BG_PID" ]]; then kill "$BG_PID" 2>/dev/null || true; fi
  rm -rf "$tmpd"
}
trap cleanup EXIT

unset ICHY_MODE_SUBAGENT ICHY_DISPATCH_SNAPSHOT ICHY_DISPATCH_SCRIPT_DIR ICHY_DISPATCH_SNAPSHOT_PATH ICHY_USAGE_LIMIT_LOG || true
unset ICHY_RUN_STEP ICHY_RUN_SLUG ICHY_MODE_RUN_ID ICHY_MODE_TITLE_STATE || true
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true
export HOME="$tmpd/home"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
export ICHY_RUN_RECORD=1

fail() {
  echo "test-run-record: FAIL: $*" >&2
  exit 1
}

dbq() { sqlite3 -init /dev/null -batch -noheader -list "$1" "$2"; }

new_project() { # <dir>: a git repo with .pistack
  mkdir -p "$1"
  (cd "$1" && git init -q . && git commit -q --allow-empty -m init && mkdir -p .pistack)
}

db_of() { printf '%s/.pistack/tmp/db/stats.db' "$1"; }
locks_db_of() { printf '%s/.pistack/tmp/db/locks.db' "$1"; }
RUNS_TABLE_BODY="(id TEXT PRIMARY KEY, client TEXT NOT NULL, step TEXT NOT NULL, role TEXT NOT NULL, slug TEXT, provider TEXT, model TEXT, effort TEXT, started_at INTEGER NOT NULL, ended_at INTEGER, outcome TEXT, exit_code INTEGER, review_state TEXT, critical INTEGER, high INTEGER, medium INTEGER, must_fix INTEGER, question INTEGER, regression INTEGER);"

count_runs() { dbq "$(db_of "$1")" "SELECT count(*) FROM runs;"; }

# AC-001: start は 32 桁の ID を出し、行を作る
P1="$tmpd/p1"
new_project "$P1"
ID="$(cd "$P1" && bash "$RR" start --step execute --client cursor --title "A B" --model m1 --effort high)" \
  || fail "start should succeed"
[[ "$ID" =~ ^[0-9a-f]{32}$ ]] || fail "start should print a 32-digit id: $ID"
row="$(dbq "$(db_of "$P1")" "SELECT slug, role, client, model, effort, outcome IS NULL, started_at > 0 FROM runs WHERE id='$ID';")"
[[ "$row" == "a-b|implementer|cursor|m1|high|1|1" ]] || fail "start row: $row"
[[ "$(dbq "$(db_of "$P1")" "SELECT count(*) FROM sqlite_master WHERE name='locks';")" == "0" ]] \
  || fail "start should not create a locks table in stats.db"
[[ ! -e "$(locks_db_of "$P1")" ]] || fail "start must not create locks.db"
[[ "$(stat -c '%a' "$(db_of "$P1")")" == "600" ]] || fail "start should create stats.db with mode 600"

# AC-002: finish は ended_at / outcome / exit_code を更新する。知らない ID は exit 1、不正な値は exit 2
(cd "$P1" && bash "$RR" finish --id "$ID" --outcome ok --exit 0) || fail "finish should succeed"
row="$(dbq "$(db_of "$P1")" "SELECT outcome, exit_code, ended_at >= started_at FROM runs WHERE id='$ID';")"
[[ "$row" == "ok|0|1" ]] || fail "finish row: $row"
set +e
(cd "$P1" && bash "$RR" finish --id 00000000000000000000000000000000 --outcome ok >/dev/null 2>&1)
rc=$?
(cd "$P1" && bash "$RR" finish --id "$ID" --outcome bogus >/dev/null 2>&1)
rc2=$?
(cd "$P1" && bash "$RR" start --step nope --client pi >/dev/null 2>&1)
rc3=$?
set -e
[[ "$rc" -eq 1 ]] || fail "unknown id should exit 1 (got $rc)"
[[ "$rc2" -eq 2 ]] || fail "bad outcome should exit 2 (got $rc2)"
[[ "$rc3" -eq 2 ]] || fail "bad step should exit 2 (got $rc3)"

# AC-003: 新しい REVIEW（high 1、medium 1、open）で review の行が must-fix になる。古い REVIEW では NULL
P3="$tmpd/p3"
new_project "$P3"
mkdir -p "$P3/.pistack/sessions"
RID="$(cd "$P3" && bash "$RR" start --step review --client pi --slug x)"
cat >"$P3/.pistack/sessions/2026-12-29-x-001-REVIEW.md" <<'REV'
---
title: "x"
slug: "x"
number: 001
date: 2026-12-29
owner: "agent"
status: open
written: yes
---

### R-001 [high] a
- 状態: open

### R-002 [medium] b
- 状態: open
REV
(cd "$P3" && bash "$RR" finish --id "$RID" --outcome ok --exit 0)
row="$(dbq "$(db_of "$P3")" "SELECT review_state, must_fix, question, regression, critical, high, medium FROM runs WHERE id='$RID';")"
[[ "$row" == "must-fix|2|0|0|0|1|1" ]] || fail "review row: $row"

P3b="$tmpd/p3b"
new_project "$P3b"
mkdir -p "$P3b/.pistack/sessions"
cp "$P3/.pistack/sessions/2026-12-29-x-001-REVIEW.md" "$P3b/.pistack/sessions/2026-12-29-x-001-REVIEW.md"
touch -d '2000-01-01' "$P3b/.pistack/sessions/2026-12-29-x-001-REVIEW.md"
RID2="$(cd "$P3b" && bash "$RR" start --step review --client pi --slug x)"
(cd "$P3b" && bash "$RR" finish --id "$RID2" --outcome ok --exit 0)
row="$(dbq "$(db_of "$P3b")" "SELECT review_state IS NULL, must_fix IS NULL FROM runs WHERE id='$RID2';")"
[[ "$row" == "1|1" ]] || fail "an old REVIEW must leave the review columns NULL: $row"

# AC-010: linked worktree は主作業ツリーの DB を使う
P10="$tmpd/p10"
new_project "$P10"
(cd "$P10" && git worktree add -q "$tmpd/wt10" -b wt10)
WID="$(cd "$tmpd/wt10" && bash "$RR" start --step spec --client cursor --slug s)"
[[ "$(dbq "$(db_of "$P10")" "SELECT count(*) FROM runs WHERE id='$WID';")" == "1" ]] \
  || fail "a linked worktree should write to the main project DB"
[[ ! -e "$tmpd/wt10/.pistack/tmp/db/stats.db" ]] || fail "a linked worktree must not get its own DB"
[[ ! -e "$tmpd/wt10/.pistack/tmp/db/locks.db" ]] || fail "a linked worktree must not get a locks DB"

# AC-010: DB が無いとき stats は記録なしを出し、何も作らない
P10b="$tmpd/p10b"
new_project "$P10b"
out="$(cd "$P10b" && bash "$RR" stats)"
[[ "$out" == "記録がありません" ]] || fail "stats without a DB: $out"
[[ ! -e "$P10b/.pistack/tmp" ]] || fail "stats must not create .pistack/tmp"

# AC-009: 固定した行で stats の値を確かめる
P9="$tmpd/p9"
new_project "$P9"
(cd "$P9" && bash "$RR" start --step spec --client pi --slug z >/dev/null)
DB9="$(db_of "$P9")"
dbq "$DB9" "DELETE FROM runs;
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome, review_state, must_fix, critical, high, medium) VALUES
('11111111111111111111111111111111','pi','execute','implementer','a','p','m1','high',1000,1060,'ok',NULL,NULL,NULL,NULL,NULL),
('22222222222222222222222222222222','pi','execute','implementer','','','','',2000,NULL,NULL,NULL,NULL,NULL,NULL,NULL),
('33333333333333333333333333333333','pi','review','reviewer','a','','','',1100,1200,'ok','must-fix',2,0,1,1),
('44444444444444444444444444444444','pi','review','reviewer','a','','','',1300,1400,'ok','resolved',0,0,0,0);" \
  || fail "fixture insert failed"
out="$(cd "$P9" && bash "$RR" stats)" || fail "stats should succeed"
grep -qF '| サブエージェント起動数 | 4 |' <<<"$out" || fail "stats: runs count: $out"
grep -qF '| セッション数 | 1 |' <<<"$out" || fail "stats: sessions: $out"
grep -qF '| 解決済みセッション数 | 1 |' <<<"$out" || fail "stats: resolved: $out"
grep -qF '| 完了率 | 100.0% |' <<<"$out" || fail "stats: completion rate: $out"
grep -qF '| 1セッションあたりの平均合計分（サブエージェント実行時間） | 4.3 |' <<<"$out" || fail "stats: avg minutes: $out"
grep -qF '| execute | inherit | - | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | - | - |' <<<"$out" || fail "stats: unfinished row: $out"
grep -qF '| execute | p/m1 | high | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 60 | 60 |' <<<"$out" || fail "stats: execute row: $out"
grep -qF '| 初回 | 1 | 1 | 100.0% | 2.0 |' <<<"$out" || fail "stats: first review: $out"
grep -qF '| 全体 | 2 | 1 | 50.0% | 1.0 |' <<<"$out" || fail "stats: all reviews: $out"
grep -qF '| 2 | 1 |' <<<"$out" || fail "stats: review count: $out"
grep -qF '| p/m1 | 1 | 0 | 0.0% | 2.0 |' <<<"$out" || fail "stats: implementer model: $out"

# AC-011: 20 件を並行に記録しても失われない
P11="$tmpd/p11"
new_project "$P11"
for i in $(seq 1 20); do
  (cd "$P11" && bash "$RR" start --step execute --client pi --slug "p$i" >/dev/null) &
done
wait
[[ "$(count_runs "$P11")" == "20" ]] || fail "20 parallel starts should make 20 rows: $(count_runs "$P11")"

# dispatch.sh の記録（偽の pi）
mkdir -p "$tmpd/bin"
cat >"$tmpd/bin/pi" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "${ICHY_RUN_RECORD:-unset}" >"$STUB_ENV"
printf '%s\n' "${ICHY_RUN_STEP:-unset}" >>"$STUB_ENV"
case "${STUB_MODE:-ok}" in
  ok) echo "child-ok"; exit 0 ;;
  fail) echo "child-fail" >&2; exit 1 ;;
  sleep) sleep 30; exit 0 ;;
  usage) echo "quota exceeded" >&2; exit 1 ;;
  interrupted) echo 'Cursor SDK run interrupted. Cursor may already have received the prompt or performed work. Check the run before resending.' >&2; exit 1 ;;
esac
FAKE
chmod +x "$tmpd/bin/pi"
export ICHY_PI="$tmpd/bin/pi"
export STUB_ENV="$tmpd/child-env"
export ICHY_MODE_MODEL=m1 ICHY_MODE_PROVIDER=p1 ICHY_MODE_THINKING=high

PD="$tmpd/pd"
new_project "$PD"
DBD="$(db_of "$PD")"

# AC-004: 終了 0 は ok、非 0 は fail。pi の子の環境は ICHY_RUN_RECORD=0
out="$(cd "$PD" && bash "$D" execute --cwd "$PD" --title "A B" --task hi 2>"$tmpd/e1")" || fail "dispatch ok should exit 0"
[[ "$out" == "child-ok" ]] || fail "dispatch stdout changed: $out"
row="$(dbq "$DBD" "SELECT client, step, role, slug, provider, model, effort, outcome FROM runs ORDER BY rowid DESC LIMIT 1;")"
[[ "$row" == "pi|execute|implementer|a-b|p1|m1|high|ok" ]] || fail "dispatch ok row: $row"
[[ "$(sed -n 1p "$STUB_ENV")" == "0" ]] || fail "the child must run with ICHY_RUN_RECORD=0"
set +e
(cd "$PD" && STUB_MODE=fail bash "$D" review --cwd "$PD" --title "R x" --task hi >/dev/null 2>&1)
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "dispatch fail should keep exit 1 (got $rc)"
[[ "$(dbq "$DBD" "SELECT outcome FROM runs ORDER BY rowid DESC LIMIT 1;")" == "fail" ]] || fail "non-zero exit should be fail"

# AC-004: タイムアウトは timeout
set +e
(cd "$PD" && STUB_MODE=sleep bash "$D" execute --cwd "$PD" --timeout 1 --task hi >/dev/null 2>&1)
rc=$?
set -e
[[ "$rc" -eq 124 ]] || fail "timeout should exit 124 (got $rc)"
[[ "$(dbq "$DBD" "SELECT outcome FROM runs ORDER BY rowid DESC LIMIT 1;")" == "timeout" ]] || fail "timeout outcome"

# AC-004: TERM は canceled
export STUB_MODE=sleep
rm -f "$STUB_ENV"
(cd "$PD" && exec bash "$D" execute --cwd "$PD" --timeout 30 --task hi >/dev/null 2>&1) &
BG_PID=$!
# Wait until the child runs; dispatch installs its INT/TERM handler right after it starts the child.
for _ in $(seq 1 100); do
  [[ -s "$STUB_ENV" ]] && break
  sleep 0.1
done
sleep 1
kill -TERM "$BG_PID" 2>/dev/null || true
wait "$BG_PID" 2>/dev/null || true
BG_PID=""
export STUB_MODE=ok
[[ "$(dbq "$DBD" "SELECT outcome FROM runs ORDER BY rowid DESC LIMIT 1;")" == "canceled" ]] || fail "TERM should record canceled"

# AC-004: 利用上限は usage-limit（exit 5）、接続の中断は interrupted（exit 6）
ICHY_SETUP_CONFIG="$tmpd/quota-rr.conf" bash "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" set --pool 'prov-a/model-b' >/dev/null
set +e
(cd "$PD" && STUB_MODE=usage ICHY_SETUP_CONFIG="$tmpd/quota-rr.conf" bash "$D" execute --cwd "$PD" --task hi >/dev/null 2>&1)
rc=$?
(cd "$PD" && STUB_MODE=interrupted ICHY_SETUP_CONFIG="$tmpd/quota-rr.conf" bash "$D" execute --cwd "$PD" --task hi >/dev/null 2>&1)
rc2=$?
set -e
[[ "$rc" -eq 5 ]] || fail "usage limit should exit 5 (got $rc)"
[[ "$rc2" -eq 6 ]] || fail "interrupted should exit 6 (got $rc2)"
[[ "$(dbq "$DBD" "SELECT outcome FROM runs ORDER BY rowid DESC LIMIT 2;" | tr '\n' ' ')" == "interrupted usage-limit " ]] || fail "usage-limit / interrupted outcomes"

# AC-005: --async は1回の起動で1行。--dry-run と pi 不在は行を作らない
before="$(count_runs "$PD")"
outdir="$tmpd/async1"
out="$(cd "$PD" && bash "$D" execute --cwd "$PD" --async --out-dir "$outdir" --task hi)"
for _ in $(seq 1 100); do [[ -f "$outdir/status" ]] && break; sleep 0.1; done
[[ -f "$outdir/status" ]] || fail "async run did not finish"
[[ "$(count_runs "$PD")" == "$((before + 1))" ]] || fail "--async should write exactly one row"
(cd "$PD" && bash "$D" execute --cwd "$PD" --dry-run --task hi >/dev/null)
[[ "$(count_runs "$PD")" == "$((before + 1))" ]] || fail "--dry-run must not write a row"
set +e
(cd "$PD" && ICHY_PI="$tmpd/none/pi" bash "$D" execute --cwd "$PD" --task hi >/dev/null 2>&1)
rc=$?
set -e
[[ "$rc" -eq 3 ]] || fail "missing pi should exit 3 (got $rc)"
[[ "$(count_runs "$PD")" == "$((before + 1))" ]] || fail "missing pi must not write a row"

# AC-006: DB が壊れていても stdout と終了コードは同じで、警告が1行出る
PB="$tmpd/pb"
new_project "$PB"
mkdir -p "$PB/.pistack/tmp/db"
printf 'not a sqlite database\n' >"$PB/.pistack/tmp/db/locks.db"
out="$(cd "$PB" && bash "$D" execute --cwd "$PB" --task hi 2>"$tmpd/eb")" || fail "a broken DB must not change the exit status"
[[ "$out" == "child-ok" ]] || fail "a broken DB must not change stdout: $out"
[[ "$(grep -c 'dispatch: warning: cannot record run' "$tmpd/eb")" == "1" ]] || fail "one warning line expected: $(cat "$tmpd/eb")"

# AC-007: .pistack が無いときと ICHY_RUN_RECORD=0 のときは、何も作らず行も増えない
PN="$tmpd/pn"
mkdir -p "$PN"
(cd "$PN" && bash "$D" execute --cwd "$PN" --task hi >/dev/null 2>&1) || fail "dispatch without .pistack should still run"
[[ ! -e "$PN/.pistack" ]] || fail "dispatch must not create .pistack"
before="$(count_runs "$PD")"
(cd "$PD" && ICHY_RUN_RECORD=0 bash "$D" execute --cwd "$PD" --task hi >/dev/null 2>&1)
[[ "$(count_runs "$PD")" == "$before" ]] || fail "ICHY_RUN_RECORD=0 must not add a row"

# AC-007: ICHY_RUN_STEP / ICHY_RUN_SLUG を使い、子の環境からは外す
(cd "$PD" && ICHY_RUN_STEP=arena-frame ICHY_RUN_SLUG=arena-x bash "$D" retro --cwd "$PD" --title "Ret" --task hi >/dev/null 2>&1) || fail "retro dispatch should run"
row="$(dbq "$DBD" "SELECT step, role, slug FROM runs ORDER BY rowid DESC LIMIT 1;")"
[[ "$row" == "arena-frame|techlead|arena-x" ]] || fail "ICHY_RUN_STEP / ICHY_RUN_SLUG: $row"
[[ "$(sed -n 2p "$STUB_ENV")" == "unset" ]] || fail "the child must not see ICHY_RUN_STEP"

# AC-008: arena.sh の frame / fanout / judge / graft は ARENA の slug で記録する
PA="$tmpd/pa"
new_project "$PA"
mkdir -p "$PA/.pistack/sessions"
cat >"$PA/.pistack/sessions/2026-12-29-arena-test-001-SPEC.md" <<'SPEC'
---
title: "arena test"
slug: "arena-test"
number: 001
status: ready
---

# SPEC
SPEC
cat >"$PA/.pistack/sessions/2026-12-29-arena-test-002-REVIEW.md" <<'REV'
---
title: "arena test"
slug: "arena-test"
number: 002
status: open
written: yes
---

### R-001 [high] a
- 状態: open
REV
ARENA_CONF="$tmpd/arena.conf"
cat >"$tmpd/pi-list" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then printf 'provider model context\n'; printf '%s\n' 'openai impl-a 1M' 'anthropic impl-b@300k 300K' 'google impl-c 1M' 'openai rev-same 1M' 'anthropic rev-other@1m 1M'; exit 0; fi
echo ok
STUB
chmod +x "$tmpd/pi-list"
export ICHY_PI="$tmpd/pi-list"
AR="$ROOT/skills/ichy-mode/scripts/arena.sh"
NA="$ROOT/skills/ichy-mode/scripts/new-arena-file.sh"
SPEC_A="$PA/.pistack/sessions/2026-12-29-arena-test-001-SPEC.md"
REVIEW_A="$PA/.pistack/sessions/2026-12-29-arena-test-002-REVIEW.md"
ICHY_SETUP_HOST=pi ICHY_SETUP_CONFIG="$ARENA_CONF" bash "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" set --pool \
  'openai/impl-a,gone/impl-x,anthropic/impl-b@300k,google/impl-c,xai/impl-d,openai/rev-same,anthropic/rev-other@1m' >/dev/null
ARENA_FILE="$(cd "$PA" && bash "$NA" --session "$REVIEW_A")" || fail "new-arena-file should succeed"
prep="$(cd "$PA" && ICHY_SETUP_HOST=pi ICHY_SETUP_CONFIG="$ARENA_CONF" PI_PROVIDER=openai bash "$AR" prepare --cwd "$PA" --pick 'openai/impl-a,anthropic/impl-b@300k,google/impl-c' --judge 'anthropic/rev-other@1m')" || fail "arena prepare should succeed"
runA="$(printf '%s\n' "$prep" | sed -n 's/^run=//p')"
[[ -d "$runA" ]] || fail "arena prepare should print a run dir"
export ICHY_SETUP_HOST=pi ICHY_SETUP_CONFIG="$ARENA_CONF" PI_PROVIDER=openai
(cd "$PA" && bash "$AR" frame --run "$runA" --arena "$ARENA_FILE" --title "arena test" >/dev/null 2>&1) || true
(cd "$PA" && bash "$AR" fanout --run "$runA" --arena "$ARENA_FILE" --spec "$SPEC_A" >/dev/null 2>&1) || true
# judge と graft は、変更のある候補を collect したあとにだけ動く
for n in 1 2 3; do printf '%s\n' "$n" >"$runA/wt/$n/cand.txt"; done
(cd "$PA" && bash "$AR" collect --run "$runA" >/dev/null 2>&1) || fail "arena collect should succeed"
(cd "$PA" && bash "$AR" judge --run "$runA" --arena "$ARENA_FILE" --title "arena test" >/dev/null 2>&1) || true
(cd "$PA" && bash "$AR" graft --run "$runA" --arena "$ARENA_FILE" --spec "$SPEC_A" --title "arena test" >/dev/null 2>&1) || true
unset ICHY_SETUP_HOST ICHY_SETUP_CONFIG PI_PROVIDER
# The fanout children are detached; wait until the three candidate rows exist.
for _ in $(seq 1 100); do
  [[ "$(dbq "$(db_of "$PA")" "SELECT count(*) FROM runs WHERE step='arena-candidate';")" -ge 3 ]] && break
  sleep 0.1
done
steps="$(dbq "$(db_of "$PA")" "SELECT step || '|' || COALESCE(slug, '') FROM runs ORDER BY rowid;")"
for want in 'arena-frame|arena-test' 'arena-judge|arena-test' 'arena-graft|arena-test'; do
  grep -qxF "$want" <<<"$steps" || fail "arena should record $want: $steps"
done
[[ "$(grep -cxF 'arena-candidate|arena-test' <<<"$steps")" -eq 3 ]] || fail "three arena-candidate rows expected: $steps"

# R-001: .pistack が無ければ、古い sqlite3 でも start は無出力の exit 0
mkdir -p "$tmpd/oldsql"
printf '#!/usr/bin/env bash\nif [[ "${1:-}" == "--version" ]]; then echo "3.20.0 2017-08-01"; exit 0; fi\nexit 1\n' >"$tmpd/oldsql/sqlite3"
chmod +x "$tmpd/oldsql/sqlite3"
PN2="$tmpd/pn2"
mkdir -p "$PN2" && (cd "$PN2" && git init -q .)
out="$(cd "$PN2" && PATH="$tmpd/oldsql:$PATH" bash "$RR" start --step execute --client pi 2>"$tmpd/en2")" || fail "start without .pistack should exit 0 even with an old sqlite3: $(cat "$tmpd/en2")"
[[ -z "$out" && ! -s "$tmpd/en2" ]] || fail "start without .pistack should print nothing: out=$out err=$(cat "$tmpd/en2")"

# R-002: stats は後半のクエリが失敗したら表を出さず exit 1
REAL_SQLITE="$(command -v sqlite3)"
mkdir -p "$tmpd/badsql"
printf '#!/usr/bin/env bash\nREAL=%q\n' "$REAL_SQLITE" >"$tmpd/badsql/sqlite3"
cat >>"$tmpd/badsql/sqlite3" <<'FAKE'
if [[ "${1:-}" == "--version" ]]; then exec "$REAL" "$@"; fi
input="$(cat)"
if [[ "$input" == *"ORDER BY step, mdl"* ]]; then printf 'database is locked\n' >&2; exit 1; fi
printf '%s\n' "$input" | "$REAL" "$@"
FAKE
chmod +x "$tmpd/badsql/sqlite3"
set +e
out="$(cd "$P9" && PATH="$tmpd/badsql:$PATH" bash "$RR" stats 2>"$tmpd/es")"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "stats with a failing query should exit 1 (got $rc)"
[[ -z "$out" ]] || fail "stats must print no partial table: $out"
grep -qF 'sqlite3 failed' "$tmpd/es" || fail "stats should report sqlite3 failed: $(cat "$tmpd/es")"

# R-001: stats は成功でも失敗でも run-record.* の一時ファイルを残さない
TMP_R001="$tmpd/tmp-r001"
mkdir -p "$TMP_R001"
(cd "$P9" && TMPDIR="$TMP_R001" bash "$RR" stats >/dev/null) || fail "stats should succeed for R-001 check"
set +e
(cd "$P9" && TMPDIR="$TMP_R001" PATH="$tmpd/badsql:$PATH" bash "$RR" stats >/dev/null 2>&1)
set -e
left="$(find "$TMP_R001" -maxdepth 1 -name 'run-record.*' | wc -l)"
[[ "$left" -eq 0 ]] || fail "stats must not leave run-record.* temp files (left=$left)"

# R-004: 相対の --cwd でも review の結果が記録される
P4="$tmpd/p4"
new_project "$P4"
mkdir -p "$P4/sub/.pistack/sessions"
RID4="$(cd "$P4" && bash "$RR" start --step review --client pi --slug rel --cwd sub)" || fail "start with a relative --cwd should succeed"
cat >"$P4/sub/.pistack/sessions/2026-12-29-rel-001-REVIEW.md" <<'REV'
---
title: "rel"
slug: "rel"
number: 001
status: open
written: yes
---

### R-001 [medium] a
- 状態: open
REV
(cd "$P4" && bash "$RR" finish --id "$RID4" --outcome ok --exit 0 --cwd sub) || fail "finish with a relative --cwd should succeed"
row="$(dbq "$(db_of "$P4/sub")" "SELECT review_state, must_fix FROM runs WHERE id='$RID4';")"
[[ "$row" == "must-fix|1" ]] || fail "a relative --cwd must still record the review: $row"

# R-005: AC-009 の追加。未解決のセッション、複数のモデル、分母0の `-`
PC="$tmpd/pc"
new_project "$PC"
(cd "$PC" && bash "$RR" start --step spec --client pi >/dev/null)
dbq "$(db_of "$PC")" "DELETE FROM runs;
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome, review_state, must_fix, critical, high, medium) VALUES
('55555555555555555555555555555555','pi','spec','techlead','b','','','',100,110,'ok',NULL,NULL,NULL,NULL,NULL),
('66666666666666666666666666666666','pi','review','reviewer','b','','','',200,210,'ok','must-fix',1,0,0,1),
('77777777777777777777777777777777','pi','review','reviewer','b','','','',300,310,'ok','resolved',0,0,0,0),
('88888888888888888888888888888888','pi','spec','techlead','c','','','',400,410,'ok',NULL,NULL,NULL,NULL,NULL),
('abababababababababababababababab','pi','execute','implementer','c','q','m2','',450,460,'ok',NULL,NULL,NULL,NULL,NULL),
('99999999999999999999999999999999','pi','review','reviewer','c','','','',500,510,'ok','must-fix',1,0,1,0);" || fail "fixture insert (sessions) failed"
out="$(cd "$PC" && bash "$RR" stats)" || fail "stats should succeed with two sessions"
grep -qF '| セッション数 | 2 |' <<<"$out" || fail "two sessions: $out"
grep -qF '| 完了率 | 50.0% |' <<<"$out" || fail "an unresolved last review must not count as resolved: $out"
grep -qF '| execute | q/m2 | - | 1 |' <<<"$out" || fail "second implementer model row: $out"
grep -qF '| q/m2 | 1 | 0 | 0.0% | 1.0 |' <<<"$out" || fail "second implementer model in must-fix table: $out"

PZ="$tmpd/pz"
new_project "$PZ"
(cd "$PZ" && bash "$RR" start --step spec --client pi >/dev/null)
out="$(cd "$PZ" && bash "$RR" stats)" || fail "stats with no session should succeed"
grep -qF '| 完了率 | - |' <<<"$out" || fail "a zero denominator should print -: $out"
grep -qF '| 1セッションあたりの平均起動数（spec/execute/review/fix） | - |' <<<"$out" || fail "zero sessions average should print -: $out"

# R-005: AC-011 の追加。行のある locks.db でロックを取って解放する
PL="$tmpd/pl"
new_project "$PL"
(cd "$PL" && bash "$RR" start --step spec --client pi >/dev/null)
lock="$(cd "$PL" && bash "$ROOT/skills/ichy-mode/scripts/resource-lock.sh" acquire --resource db-x --pid "$$")" || fail "lock acquire on a DB with runs should succeed"
(cd "$PL" && bash "$ROOT/skills/ichy-mode/scripts/resource-lock.sh" release --token "$lock") || fail "lock release on a DB with runs should succeed"

# AC-003 / AC-004: 旧 locks.db の runs 表を stats.db へ移し、locks.db から runs 表を消す
PM="$tmpd/pm"
new_project "$PM"
mkdir -p "$PM/.pistack/tmp/db"
LDB100="11111111111111111111111111111111"
LDB200="22222222222222222222222222222222"
SDB100="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
SDB300="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
dbq "$(locks_db_of "$PM")" "CREATE TABLE locks (host TEXT NOT NULL, resource TEXT NOT NULL, token TEXT NOT NULL UNIQUE, owner TEXT NOT NULL, pid TEXT NOT NULL, started_at INTEGER NOT NULL, heartbeat_at INTEGER NOT NULL, PRIMARY KEY (host, resource));
CREATE TABLE runs (id TEXT PRIMARY KEY, client TEXT NOT NULL, step TEXT NOT NULL, role TEXT NOT NULL, slug TEXT, provider TEXT, model TEXT, effort TEXT, started_at INTEGER NOT NULL, ended_at INTEGER, outcome TEXT, exit_code INTEGER, review_state TEXT, critical INTEGER, high INTEGER, medium INTEGER, must_fix INTEGER, question INTEGER, regression INTEGER);
INSERT INTO locks (host, resource, token, owner, pid, started_at, heartbeat_at) VALUES ('h','keep','$LDB100','o','1',1,1);
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome) VALUES
('$LDB100','pi','spec','techlead','s-old','','','',100,110,'fail'),
('$LDB200','pi','execute','implementer','s-old','','','',120,130,'ok');"
dbq "$(db_of "$PM")" "CREATE TABLE runs $RUNS_TABLE_BODY
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome) VALUES
('$SDB100','pi','review','reviewer','s-old','','','',200,210,'ok'),
('$LDB100','pi','spec','techlead','s-old','','','',100,110,'ok');"
out="$(cd "$PM" && bash "$RR" stats)" || fail "stats on a legacy locks.db should succeed"
grep -qF '| サブエージェント起動数 | 3 |' <<<"$out" || fail "legacy migration should merge rows: $out"
[[ "$(dbq "$(db_of "$PM")" "SELECT outcome FROM runs WHERE id='$LDB100';")" == "ok" ]]   || fail "migration must keep the existing stats.db row"
[[ "$(dbq "$(db_of "$PM")" "SELECT outcome FROM runs WHERE id='$LDB200';")" == "ok" ]]   || fail "migration must copy the legacy row"
[[ "$(dbq "$(locks_db_of "$PM")" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='runs';")" == "0" ]]   || fail "migration must drop runs from locks.db"
[[ "$(dbq "$(locks_db_of "$PM")" "SELECT count(*) FROM locks WHERE token='$LDB100';")" == "1" ]]   || fail "migration must keep locks rows"
(cd "$PM" && bash "$RR" stats >/dev/null) || fail "rerunning stats after migration should succeed"
[[ "$(dbq "$(db_of "$PM")" "SELECT count(*) FROM runs;")" == "3" ]]   || fail "migration must be idempotent"

# 旧 locks.db からの移行は start でも起きる
PM2="$tmpd/pm2"
new_project "$PM2"
mkdir -p "$PM2/.pistack/tmp/db"
dbq "$(locks_db_of "$PM2")" "CREATE TABLE runs $RUNS_TABLE_BODY
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome) VALUES
('$LDB100','pi','spec','techlead','old','','','',100,110,'ok');"
NID="$(cd "$PM2" && bash "$RR" start --step execute --client pi --slug new)" || fail "start with a legacy locks.db should succeed"
[[ "$(dbq "$(db_of "$PM2")" "SELECT count(*) FROM runs;")" == "2" ]]   || fail "start should migrate legacy runs before inserting"
[[ "$(stat -c '%a' "$(db_of "$PM2")")" == "600" ]] || fail "migration should create stats.db with mode 600"
[[ "$(dbq "$(locks_db_of "$PM2")" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='runs';")" == "0" ]]   || fail "start should drop legacy runs table"
(cd "$PM2" && bash "$RR" finish --id "$NID" --outcome ok >/dev/null) || fail "finish after migration should succeed"

# 旧 locks.db からの移行は resource-lock の acquire でも起きる
PM3="$tmpd/pm3"
new_project "$PM3"
mkdir -p "$PM3/.pistack/tmp/db"
dbq "$(locks_db_of "$PM3")" "CREATE TABLE runs $RUNS_TABLE_BODY
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome) VALUES
('$LDB200','pi','execute','implementer','old','','','',120,130,'ok');"
tok="$(cd "$PM3" && bash "$ROOT/skills/ichy-mode/scripts/resource-lock.sh" acquire --resource db --pid "$$")"   || fail "resource-lock acquire with legacy runs should succeed"
(cd "$PM3" && bash "$ROOT/skills/ichy-mode/scripts/resource-lock.sh" release --token "$tok")   || fail "resource-lock release after migration should succeed"
[[ "$(dbq "$(db_of "$PM3")" "SELECT count(*) FROM runs WHERE id='$LDB200';")" == "1" ]]   || fail "resource-lock acquire should migrate legacy runs"
[[ "$(dbq "$(locks_db_of "$PM3")" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='runs';")" == "0" ]]   || fail "resource-lock acquire should drop legacy runs table"

# R-001: 旧 locks.db の並行移行（stats / start / resource-lock acquire）
PM5="$tmpd/pm5"
RL="$ROOT/skills/ichy-mode/scripts/resource-lock.sh"
new_project "$PM5"
mkdir -p "$PM5/.pistack/tmp/db"
legacy_sql="CREATE TABLE runs $RUNS_TABLE_BODY"
for i in 1 2 3 4 5; do
  legacy_sql="$legacy_sql
INSERT INTO runs (id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome) VALUES
('0000000000000000000000000000000$i','pi','spec','techlead','old','','','',$((i*10)),$((i*10+1)),'ok');"
done
dbq "$(locks_db_of "$PM5")" "$legacy_sql"
conc_pids=()
conc_names=()
for i in 1 2 3 4; do
  (
    cd "$PM5" && bash "$RR" stats >"$tmpd/conc-stats-$i.out" 2>"$tmpd/conc-stats-$i.err"
  ) &
  conc_pids+=("$!"); conc_names+=("stats-$i")
done
for i in 1 2 3 4; do
  (
    cd "$PM5" && bash "$RR" start --step execute --client pi --slug "new$i" >"$tmpd/conc-start-$i.out" 2>"$tmpd/conc-start-$i.err"
  ) &
  conc_pids+=("$!"); conc_names+=("start-$i")
done
for i in 1 2 3 4; do
  (
    cd "$PM5" && bash "$RL" acquire --resource "conc$i" --pid "$$" >"$tmpd/conc-lock-$i.out" 2>"$tmpd/conc-lock-$i.err"
  ) &
  conc_pids+=("$!"); conc_names+=("acquire-$i")
done
for idx in "${!conc_pids[@]}"; do
  rc=0
  wait "${conc_pids[$idx]}" || rc=$?
  [[ "$rc" -eq 0 ]] || fail "concurrent ${conc_names[$idx]} should exit 0 (got $rc): $(cat "$tmpd/conc-${conc_names[$idx]}.err" 2>/dev/null || true)"
done
[[ "$(dbq "$(db_of "$PM5")" "SELECT count(*) FROM runs;")" == "9" ]] || fail "concurrent migration should keep 5 legacy rows and add 4 starts"
[[ "$(dbq "$(locks_db_of "$PM5")" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='runs';")" == "0" ]] || fail "concurrent migration should drop legacy runs table"
for i in 1 2 3 4; do
  tok="$(cat "$tmpd/conc-lock-$i.out")"
  (cd "$PM5" && bash "$RL" release --token "$tok") || fail "release after concurrent acquire should succeed"
done

# host: start は claim と同じ取り方のホスト名を記録する
SELF_HOST="$(source "$ROOT/skills/ichy-cleanup/scripts/claim.sh" && claim_self_host)"
[[ -n "$SELF_HOST" ]] || fail "claim_self_host should print a host name"
[[ "$(dbq "$(db_of "$P1")" "SELECT host FROM runs WHERE id='$ID';")" == "$SELF_HOST" ]] || fail "start should record the host"

# host: 列の無い stats.db（この RUNS_TABLE_BODY は列が足される前の定義）
host_cols() { dbq "$(db_of "$1")" "SELECT count(*) FROM pragma_table_info('runs') WHERE name='host';"; }
OLD_COLS="id, client, step, role, slug, provider, model, effort, started_at, ended_at, outcome, exit_code, review_state, critical, high, medium, must_fix, question, regression"
OLD_ROW="INSERT INTO runs VALUES ('$SDB100','pi','review','reviewer','s','p','m','high',100,110,'ok',0,'must-fix',1,2,3,4,5,6);"
PH="$tmpd/ph"
new_project "$PH"
mkdir -p "$PH/.pistack/tmp/db"
dbq "$(db_of "$PH")" "CREATE TABLE runs $RUNS_TABLE_BODY $OLD_ROW
INSERT INTO runs (id, client, step, role, slug, started_at) VALUES ('$SDB300','pi','execute','implementer','s',120);"
old_row="$(dbq "$(db_of "$PH")" "SELECT $OLD_COLS FROM runs WHERE id='$SDB100';")"
out="$(cd "$PH" && bash "$RR" stats)" || fail "stats without the host column should succeed"
grep -qF '| サブエージェント起動数 | 2 |' <<<"$out" || fail "stats without the host column: $out"
(cd "$PH" && bash "$RR" finish --id "$SDB300" --outcome ok) || fail "finish without the host column should succeed"
[[ "$(host_cols "$PH")" == "0" ]] || fail "stats and finish should not change the table definition"
HID="$(cd "$PH" && bash "$RR" start --step spec --client pi --slug s)" || fail "start without the host column should succeed"
[[ "$(host_cols "$PH")" == "1" ]] || fail "start should add the host column"
[[ "$(dbq "$(db_of "$PH")" "SELECT $OLD_COLS FROM runs WHERE id='$SDB100';")" == "$old_row" ]] || fail "adding the column must keep the existing row"
[[ "$(dbq "$(db_of "$PH")" "SELECT count(*) FROM runs WHERE host IS NULL;")" == "2" ]] || fail "existing rows should have no host"
[[ "$(dbq "$(db_of "$PH")" "SELECT host FROM runs WHERE id='$HID';")" == "$SELF_HOST" ]] || fail "the new row should have the host"
(cd "$PH" && bash "$RR" start --step spec --client pi >/dev/null) || fail "a second start should succeed"
[[ "$(count_runs "$PH")" == "4" ]] || fail "rows after adding the column: $(count_runs "$PH")"

# host: 旧 locks.db からの移行は、stats.db が無い、列なし、列ありのどれでも行を失わない
for kind in none old new; do
  PH2="$tmpd/ph-$kind"
  new_project "$PH2"
  mkdir -p "$PH2/.pistack/tmp/db"
  want=1
  if [[ "$kind" == old ]]; then
    dbq "$(db_of "$PH2")" "CREATE TABLE runs $RUNS_TABLE_BODY INSERT INTO runs (id, client, step, role, started_at) VALUES ('$SDB300','pi','spec','techlead',1);"
    want=2
  elif [[ "$kind" == new ]]; then
    (cd "$PH2" && bash "$RR" start --step spec --client pi >/dev/null)
    want=2
  fi
  dbq "$(locks_db_of "$PH2")" "CREATE TABLE runs $RUNS_TABLE_BODY $OLD_ROW"
  (cd "$PH2" && bash "$RR" stats >/dev/null) || fail "migration ($kind) should succeed"
  [[ "$(count_runs "$PH2")" == "$want" ]] || fail "migration ($kind) rows: $(count_runs "$PH2")"
  (cd "$PH2" && bash "$RR" start --step spec --client pi >/dev/null) || fail "start after migration ($kind) should succeed"
  [[ "$(count_runs "$PH2")" == "$((want + 1))" ]] || fail "start after migration ($kind) rows: $(count_runs "$PH2")"
  [[ "$(dbq "$(db_of "$PH2")" "SELECT $OLD_COLS FROM runs WHERE id='$SDB100';")" == "$old_row" ]] || fail "migration ($kind) must keep the row"
  [[ "$(dbq "$(db_of "$PH2")" "SELECT host IS NULL FROM runs WHERE id='$SDB100';")" == "1" ]] || fail "migration ($kind) should leave host empty"
done

# host: 列の追加と旧 locks.db の移行が、並行する start / stats で同時に起きる
PH3="$tmpd/ph3"
new_project "$PH3"
mkdir -p "$PH3/.pistack/tmp/db"
dbq "$(db_of "$PH3")" "CREATE TABLE runs $RUNS_TABLE_BODY $OLD_ROW"
dbq "$(locks_db_of "$PH3")" "CREATE TABLE runs $RUNS_TABLE_BODY INSERT INTO runs (id, client, step, role, started_at) VALUES ('$SDB300','pi','spec','techlead',1);"
conc_pids=()
for i in $(seq 1 12); do
  (cd "$PH3" && bash "$RR" start --step execute --client pi --slug "h$i" >/dev/null 2>"$tmpd/host-start-$i.err") &
  conc_pids+=("$!")
done
for i in 1 2 3 4; do
  (cd "$PH3" && bash "$RR" stats >/dev/null 2>"$tmpd/host-stats-$i.err") &
  conc_pids+=("$!")
done
for pid in "${conc_pids[@]}"; do
  wait "$pid" || fail "concurrent column migration should exit 0: $(cat "$tmpd"/host-*.err)"
done
[[ "$(host_cols "$PH3")" == "1" ]] || fail "concurrent starts should add one host column"
[[ "$(count_runs "$PH3")" == "14" ]] || fail "concurrent column migration should keep every row: $(count_runs "$PH3")"
[[ "$(dbq "$(db_of "$PH3")" "SELECT count(*) FROM runs WHERE host='$SELF_HOST';")" == "12" ]] || fail "concurrent starts should record the host"

# runs 表の無い locks.db では stats.db を作らない
PM4="$tmpd/pm4"
new_project "$PM4"
mkdir -p "$PM4/.pistack/tmp/db"
dbq "$(locks_db_of "$PM4")" "CREATE TABLE locks (host TEXT NOT NULL, resource TEXT NOT NULL, token TEXT NOT NULL UNIQUE, owner TEXT NOT NULL, pid TEXT NOT NULL, started_at INTEGER NOT NULL, heartbeat_at INTEGER NOT NULL, PRIMARY KEY (host, resource));"
out="$(cd "$PM4" && bash "$RR" stats)" || fail "stats with only locks.db should succeed"
[[ "$out" == "記録がありません" ]] || fail "stats with only locks.db: $out"
[[ ! -e "$(db_of "$PM4")" ]] || fail "stats must not create stats.db without runs table"

# R-005: AC-006 の追加。古い sqlite3 でも dispatch の stdout と終了コードは同じで、警告は1行
PO="$tmpd/po"
new_project "$PO"
out="$(cd "$PO" && ICHY_PI="$tmpd/bin/pi" PATH="$tmpd/oldsql:$PATH" bash "$D" execute --cwd "$PO" --task hi 2>"$tmpd/eo")" || fail "an old sqlite3 must not change the dispatch exit status: $(cat "$tmpd/eo")"
[[ "$out" == "child-ok" ]] || fail "an old sqlite3 must not change dispatch stdout: $out"
[[ "$(grep -c 'dispatch: warning: cannot record run' "$tmpd/eo")" == "1" ]] || fail "one warning line expected for an old sqlite3: $(cat "$tmpd/eo")"

# R-003: SKILL.md の start の例に --client がある
grep -qE 'run-record.sh start .*--client' "$ROOT/skills/ichy-mode/SKILL.md" || fail "SKILL.md start example should include --client"

# AC-012: 文書に起動手順と統計の入口がある
SKILL_MD="$ROOT/skills/ichy-mode/SKILL.md"
for s in 'run-record.sh start' 'run-record.sh finish' 'run-record.sh stats' 'pi の PdM は呼ばない'; do
  grep -qF "$s" "$SKILL_MD" || fail "SKILL.md should mention: $s"
done
for f in README.md README.en.md; do
  grep -qF 'run-record.sh stats' "$ROOT/$f" || fail "$f should mention run-record.sh stats"
done
# R-002: AC-006 の対象8文書が locks.db と stats.db の分離を記述する
for f in README.md README.en.md skills/ichy-mode/SKILL.md skills/ichy-mode/SKILL.en.md shared/hosts.md shared/hosts.en.md docs/layout.md docs/layout.en.md; do
  grep -qF 'locks.db' "$ROOT/$f" || fail "$f should mention locks.db"
  grep -qF 'stats.db' "$ROOT/$f" || fail "$f should mention stats.db"
done

# R-001: HOSTS.md の finish の outcome 値と --exit を省く旨
HOSTS_MD="$ROOT/shared/hosts.md"
for v in ok fail usage-limit interrupted timeout canceled; do
  grep -qF "\`$v\`" "$HOSTS_MD" || fail "HOSTS.md should list outcome $v"
done
grep -qF '`--exit` を省く' "$HOSTS_MD" || fail "HOSTS.md should say --exit may be omitted"
grep -qF 'stats.db' "$HOSTS_MD" || fail "HOSTS.md should mention stats.db"

# host: 設定したホスト名を記録する。名前を変えても、前の行と表の列は変わらない
PN="$tmpd/pn"
new_project "$PN"
MCONF="$tmpd/machine.conf"
for n in X Y; do
  ICHY_SETUP_CONFIG="$MCONF" bash "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" set --machine-name "$n" >/dev/null 2>&1
  (cd "$PN" && ICHY_SETUP_CONFIG="$MCONF" bash "$RR" start --step spec --client claude >/dev/null) || fail "start with machine_name $n"
done
[[ "$(dbq "$(db_of "$PN")" "SELECT host || '/' || client FROM runs ORDER BY rowid;")" == $'X/claude\nY/claude' ]] || fail "runs should keep the name of each start"
[[ "$(dbq "$(db_of "$PN")" "SELECT group_concat(name, ', ') FROM pragma_table_info('runs');")" == "$OLD_COLS, host" ]] || fail "the runs columns should not change"

echo "test-run-record: OK"
