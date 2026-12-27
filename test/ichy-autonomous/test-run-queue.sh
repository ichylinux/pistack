#!/usr/bin/env bash
# run-queue.sh の create と state（6状態）の単体テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
NEW_SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
NEW_REV="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING ICHY_DURABLE_RUN_ID || true

fail() {
  echo "test-run-queue: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() {
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

# --- state: all 6 fixtures -------------------------------------------------
# 1. open session row in list-open-sessions.sh (ready SPEC)
w1="$tmpd/w1"
mkdir -p "$w1"
spec1="$(cd "$w1" && bash "$NEW_SPEC" "Alpha Task")"
sed -i 's/^status: draft$/status: ready/' "$spec1"
st1="$(cd "$w1" && bash "$RQ" state --slug alpha-task)"
assert_eq $'resume\t'"$spec1" "$st1" "state 1: open session returns resume"

# 2. non-superseded SPEC when list-open-sessions has no row (resolved REVIEW + implemented SPEC)
w2="$tmpd/w2"
mkdir -p "$w2"
spec2="$(cd "$w2" && bash "$NEW_SPEC" "Beta Task")"
sed -i 's/^status: draft$/status: implemented/' "$spec2"
rev2="$(cd "$w2" && bash "$NEW_REV" "Beta Task")"
bash "$ROOT/skills/ichy-review/scripts/finish-review.sh" "$rev2" >/dev/null
st2="$(cd "$w2" && bash "$RQ" state --slug beta-task)"
assert_eq $'resume\t'"$spec2" "$st2" "state 2: resolved review + implemented spec returns resume on SPEC"

# 3. REVIEW exists without non-superseded SPEC -> stuck
w3="$tmpd/w3"
mkdir -p "$w3"
rev3="$(cd "$w3" && bash "$NEW_REV" "Gamma Task")"
bash "$ROOT/skills/ichy-review/scripts/finish-review.sh" "$rev3" >/dev/null
st3="$(cd "$w3" && bash "$RQ" state --slug gamma-task)"
assert_eq $'stuck\t'"$rev3" "$st3" "state 3: resolved review without spec returns stuck"

# 4. ready or done ASK -> start
w4="$tmpd/w4"
mkdir -p "$w4"
ask4="$(cd "$w4" && bash "$NEW_ASK" "Delta Task")"
sed -i 's/^status: in-progress$/status: ready/' "$ask4"
st4="$(cd "$w4" && bash "$RQ" state --slug delta-task)"
assert_eq $'start\t'"$ask4" "$st4" "state 4a: ready ASK returns start"
sed -i 's/^status: ready$/status: done/' "$ask4"
st4b="$(cd "$w4" && bash "$RQ" state --slug delta-task)"
assert_eq $'start\t'"$ask4" "$st4b" "state 4b: done ASK returns start"

# 5. in-progress ASK -> ask-open
w5="$tmpd/w5"
mkdir -p "$w5"
ask5="$(cd "$w5" && bash "$NEW_ASK" "Eps Task")"
st5="$(cd "$w5" && bash "$RQ" state --slug eps-task)"
assert_eq $'ask-open\t'"$ask5" "$st5" "state 5: in-progress ASK returns ask-open"

# 6. nothing left -> done
w6="$tmpd/w6"
mkdir -p "$w6"
st6="$(cd "$w6" && bash "$RQ" state --slug nothing-here)"
assert_eq "done" "$st6" "state 6: empty directory returns done"

# --- create: valid queue, order, permissions, next= ------------------------
wc="$tmpd/wc"
mkdir -p "$wc"
c_ask1="$(cd "$wc" && bash "$NEW_ASK" "タスク1")"
sed -i 's/^status: in-progress$/status: ready/' "$c_ask1"
c_spec2="$(cd "$wc" && bash "$NEW_SPEC" "Task Two")"
sed -i 's/^status: draft$/status: implementing/' "$c_spec2"

cout="$(cd "$wc" && bash "$RQ" create --slug タスク1 --slug task-two)"
qpath="$(sed -n 's/^queue=//p' <<<"$cout")"
nhint="$(sed -n 's/^next=//p' <<<"$cout")"
[[ -f "$qpath" ]] || fail "queue file was not created: $qpath"
[[ "$qpath" == "$wc/.pistack/tmp/runs/"*"/queue" ]] || fail "queue path must be under .pistack/tmp/runs: $qpath"
[[ ! -e "$wc/.pistack/runs" ]] || fail "legacy .pistack/runs must not be created"
assert_eq "700" "$(stat -c '%a' "$wc/.pistack/tmp")" ".pistack/tmp mode 700"
assert_eq "700" "$(stat -c '%a' "$wc/.pistack/tmp/runs")" ".pistack/tmp/runs mode 700"
run_id="$(basename "$(dirname "$qpath")")"
assert_eq "ichy-durable --queue $run_id" "$nhint" "next= without ICHY_DURABLE_RUN_ID"

expected_q=$'version=1\npending\t0\tタスク1\tタスク1\npending\t0\ttask-two\tTask Two'
assert_eq "$expected_q" "$(cat "$qpath")" "queue contents and order"
assert_eq "700" "$(stat -c '%a' "$(dirname "$qpath")")" "run dir mode 700"
assert_eq "600" "$(stat -c '%a' "$qpath")" "queue file mode 600"

# --- create: ICHY_DURABLE_RUN_ID overrides ID and next= --------------------
cout_env="$(cd "$wc" && ICHY_DURABLE_RUN_ID="20261224-010203-4242" bash "$RQ" create --slug task-two --slug タスク1)"
qpath_env="$(sed -n 's/^queue=//p' <<<"$cout_env")"
nhint_env="$(sed -n 's/^next=//p' <<<"$cout_env")"
[[ "$qpath_env" == *"/.pistack/tmp/runs/20261224-010203-4242/queue" ]] ||
  fail "ICHY_DURABLE_RUN_ID not used in path: $qpath_env"
assert_eq "このセッションを終了すると無人ループが始まる" "$nhint_env" "next= with ICHY_DURABLE_RUN_ID"

# Duplicate run ID exits 1 without overwriting
before_q="$(cat "$qpath_env")"
set +e
(cd "$wc" && ICHY_DURABLE_RUN_ID="20261224-010203-4242" bash "$RQ" create --slug タスク1 >/dev/null 2>&1)
ec=$?
set -e
assert_status 1 "$ec" "existing run ID exits 1"
assert_eq "$before_q" "$(cat "$qpath_env")" "existing queue untouched"

# --- create: error cases exit 1 and create no runs/<id> --------------------
wf="$tmpd/wf"
mkdir -p "$wf"
ip_ask="$(cd "$wf" && bash "$NEW_ASK" "Open Ask")"
ok_ask="$(cd "$wf" && bash "$NEW_ASK" "Ready Ask")"
sed -i 's/^status: in-progress$/status: ready/' "$ok_ask"

# 1. in-progress ASK
set +e
(cd "$wf" && bash "$RQ" create --slug open-ask >/dev/null 2>&1)
ec=$?
set -e
assert_status 1 "$ec" "in-progress ASK exits 1"
[[ ! -d "$wf/.pistack/tmp/runs" && ! -d "$wf/.pistack/runs" ]] || fail "in-progress failure created runs dir"

# 2. nonexistent slug
set +e
(cd "$wf" && bash "$RQ" create --slug ready-ask --slug missing-slug >/dev/null 2>&1)
ec=$?
set -e
assert_status 1 "$ec" "missing slug exits 1"
[[ ! -d "$wf/.pistack/tmp/runs" && ! -d "$wf/.pistack/runs" ]] || fail "missing slug failure created runs dir"

# 3. duplicate slug
set +e
(cd "$wf" && bash "$RQ" create --slug ready-ask --slug ready-ask >/dev/null 2>&1)
ec=$?
set -e
assert_status 1 "$ec" "duplicate slug exits 1"
[[ ! -d "$wf/.pistack/tmp/runs" && ! -d "$wf/.pistack/runs" ]] || fail "duplicate slug failure created runs dir"

# 4. open session + also an in-progress ASK for the same slug -> rejected
both_spec="$(cd "$wf" && bash "$NEW_SPEC" "Open Ask")"
sed -i 's/^status: draft$/status: ready/' "$both_spec"
set +e
(cd "$wf" && bash "$RQ" create --slug open-ask >/dev/null 2>&1)
ec=$?
set -e
assert_status 1 "$ec" "open session with in-progress ASK still exits 1"
[[ ! -d "$wf/.pistack/tmp/runs" && ! -d "$wf/.pistack/runs" ]] || fail "mixed in-progress ASK failure created runs dir"

# --- phases: slugs of the phases before a slug, from its ASK -----------------
wp="$tmpd/wp"
mkdir -p "$wp"
phase_ask() { # <title> <status> ; the "## 前提" section comes from stdin
  local ask
  ask="$(cd "$wp" && bash "$NEW_ASK" "$1")"
  python3 -c '
import io, sys
path, status = sys.argv[1:3]
section = sys.stdin.buffer.read().decode("utf-8")
text = io.open(path, encoding="utf-8").read()
head, rest = text.split("## 前提\n", 1)
rest = rest[rest.index("## 質問と回答"):]
text = (head + "## 前提\n\n" + section + "\n" + rest).replace("status: in-progress", "status: " + status, 1)
io.open(path, "w", encoding="utf-8").write(text)
' "$ask" "$2"
}
check_phases() { # <slug> <expected> <label>
  local out ec
  set +e
  out="$(cd "$wp" && bash "$RQ" phases --slug "$1")"
  ec=$?
  set -e
  assert_status 0 "$ec" "phases: $3"
  assert_eq "$2" "$out" "phases: $3"
}

phase_ask "フェーズ3 仕上げ" done <<'EOF'
- フェーズ: 3/3
- フェーズ一覧（実施順）:
  2. フェーズ2 API / 接続
  1. フェーズ01 土台
  3. フェーズ3 仕上げ
- 範囲外（フェーズ1）: 土台の作り直し
- 前のフェーズへの依存: フェーズ2（API）
EOF
check_phases "フェーズ3-仕上げ" $'フェーズ01-土台\nフェーズ2-api-接続' "3/3 lists phase 1 and 2 in order"

phase_ask "フェーズ1 土台だけ" ready <<'EOF'
- フェーズ: 1/2
  - フェーズ1 土台だけ
  - フェーズ2 残り
EOF
check_phases "フェーズ1-土台だけ" "" "1/2 has no phase before it"

phase_ask "フェーズ3 欠けた一覧" in-progress <<'EOF'
- フェーズ: 3/3
* フェーズ2 中間
* フェーズ3 欠けた一覧
EOF
check_phases "フェーズ3-欠けた一覧" $'フェーズ2-中間\n?' "a phase that is not listed gives ?"

phase_ask "フェーズの行が無い" ready <<'EOF'
- 既知の事実:
  1. フェーズ1 ほかの話
EOF
check_phases "フェーズの行が無い" "" "no phase line"
check_phases "no-such-ask" "" "no ASK"
set +e
(cd "$wp" && bash "$RQ" phases >/dev/null 2>&1)
ec=$?
set -e
assert_status 2 "$ec" "phases without --slug"

echo "test-run-queue: OK"
