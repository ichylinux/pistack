#!/usr/bin/env bash
# ichy-durable のシグナル処理（実行中・待機中の INT/TERM）と setsid 子孫プロセスの掃除テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DURABLE="$ROOT/bin/ichy-durable"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING \
  ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL \
  ICHY_PI ICHY_SETUP_CONFIG ICHY_CLAUDE_USAGE ICHY_DURABLE_RUN_ID \
  ICHY_DURABLE_ATTEMPT ICHY_USAGE_LIMIT_LOG ICHY_COMMIT_MODE ICHY_DURABLE_PROC || true

tmpd="$(mktemp -d)"
BG_PIDS=()

cleanup() {
  local p
  for p in "${BG_PIDS[@]:-}"; do
    [[ -n "$p" ]] || continue
    kill -KILL "$p" 2>/dev/null || true
  done
  rm -rf "$tmpd"
}
trap cleanup EXIT

fail() {
  echo "test-durable-signal: FAIL: $*" >&2
  exit 1
}

export HOME="$tmpd/home"
export TMPDIR="$tmpd/tmp"
mkdir -p "$HOME" "$TMPDIR"

make_ready_project() { # <dir> <title>
  local d="$1" title="$2" ask slug out qpath qid
  mkdir -p "$d"
  ask="$(cd "$d" && ASK_DIR='' bash "$NEW_ASK" "$title")"
  sed -i.bak 's/^status: in-progress$/status: ready/' "$ask" && rm -f "$ask.bak"
  slug="$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "$ask")"
  out="$(cd "$d" && bash "$RQ" create --slug "$slug")"
  qpath="$(sed -n 's/^queue=//p' <<<"$out")"
  qid="$(basename "$(dirname "$qpath")")"
  printf '%s\t%s\n' "$qid" "$ask"
}

queue_first_status() { # <queue_file>
  sed -n '2p' "$1" | cut -f1
}

# --- 1. 実行中の SIGTERM で偽 pi が終わり、ロックが消え、行が pending になり、exit 143 ---
proj1="$tmpd/proj-exec-term"
IFS=$'\t' read -r qid1 _ask1 <<<"$(make_ready_project "$proj1" "実行中シグナルテスト")"
pi_started="$tmpd/pi1.started"
pi_exited="$tmpd/pi1.exited"
fake_pi1="$tmpd/fake-pi-1.sh"
cat >"$fake_pi1" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$\$" >"$pi_started"
trap 'printf "term\n" >"$pi_exited"; exit 143' TERM INT
sleep 60 &
sp=\$!
wait "\$sp"
EOF
chmod +x "$fake_pi1"

(
  cd "$proj1"
  exec env ICHY_PI="$fake_pi1" "$DURABLE" --mode payg --queue "$qid1" >"$tmpd/r1.out" 2>"$tmpd/r1.err"
) &
runner1=$!
BG_PIDS+=("$runner1")

i=0
while [[ ! -s "$pi_started" ]] && (( i < 100 )); do
  python3 -c 'import time; time.sleep(0.05)'
  i=$((i + 1))
done
[[ -s "$pi_started" ]] || fail "fake pi did not start in exec-TERM test: $(cat "$tmpd/r1.err" 2>/dev/null || true)"
pi1_pid="$(cat "$pi_started")"

# 実行中は queue が running でロックが存在する
[[ "$(queue_first_status "$proj1/.pistack/tmp/runs/$qid1/queue")" == "running" ]] || fail "expected running before SIGTERM"
[[ -d "$proj1/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "expected runner lock while active"

kill -TERM "$runner1"
set +e
wait "$runner1"
ec1=$?
set -e

[[ "$ec1" -eq 143 ]] || fail "expected exit 143 on SIGTERM during pi execution, got $ec1 (err: $(cat "$tmpd/r1.err"))"
[[ -f "$pi_exited" ]] || fail "fake pi should receive TERM and exit cleanly"
if kill -0 "$pi1_pid" 2>/dev/null; then
  fail "fake pi pid $pi1_pid is still alive after runner SIGTERM"
fi
[[ ! -e "$proj1/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "runner lock remained after SIGTERM"
[[ "$(queue_first_status "$proj1/.pistack/tmp/runs/$qid1/queue")" == "pending" ]] ||
  fail "queue row did not return to pending after SIGTERM: $(cat "$proj1/.pistack/tmp/runs/$qid1/queue")"
if grep -q 'abnormal exit' "$tmpd/r1.err"; then
  fail "a normal stop was reported as an abnormal exit: $(cat "$tmpd/r1.err")"
fi

# --- 1a. 実行中の Ctrl-C（プロセスグループ全体への INT）は trap が処理し、待ちの子は INT を受けない ---
proj1a="$tmpd/proj-exec-int"
IFS=$'\t' read -r qid1a _ask1a <<<"$(make_ready_project "$proj1a" "実行中INTテスト")"
rm -f "$pi_started" "$pi_exited"
set -m
(
  cd "$proj1a"
  exec env ICHY_PI="$fake_pi1" "$DURABLE" --mode payg --queue "$qid1a" >"$tmpd/r1a.out" 2>"$tmpd/r1a.err"
) &
runner1a=$!
set +m
BG_PIDS+=("$runner1a")
i=0
while [[ ! -s "$pi_started" ]]; do
  i=$((i + 1))
  (( i < 1000 )) || fail "fake pi did not start in exec-INT test: $(cat "$tmpd/r1a.err")"
  /bin/sleep 0.02
done
BG_PIDS+=("$(cat "$pi_started")")
# 待ちに入ってから送る
/bin/sleep 0.5
kill -s INT -- "-$runner1a"
i=0
while kill -0 "$runner1a" 2>/dev/null; do
  i=$((i + 1))
  if (( i >= 1000 )); then
    kill -s KILL -- "-$runner1a" 2>/dev/null || true
    fail "the runner did not stop on INT during pi execution: $(cat "$tmpd/r1a.err")"
  fi
  /bin/sleep 0.02
done
set +e
wait "$runner1a"
ec1a=$?
set -e
[[ "$ec1a" -eq 130 ]] || fail "expected exit 130 on INT during pi execution, got $ec1a (err: $(cat "$tmpd/r1a.err"))"
if grep -qE 'KeyboardInterrupt|Traceback' "$tmpd/r1a.err"; then
  fail "the wait between polls got the INT: $(cat "$tmpd/r1a.err")"
fi
[[ ! -e "$proj1a/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "runner lock remained after INT"
[[ "$(queue_first_status "$proj1a/.pistack/tmp/runs/$qid1a/queue")" == "pending" ]] ||
  fail "queue row did not return to pending after INT: $(cat "$proj1a/.pistack/tmp/runs/$qid1a/queue")"

# --- 1b. 最初の TERM が効かなくても、送り直しで 10 秒未満に終わる ---
start_term_run() { # <dir> <title> <偽 pi> <偽 pi が pid を書くファイル> [<env の追加>...] ; run_pid / run_queue に入れる
  local dir="$1" title="$2" pi="$3" ready="$4" qid _ask j=0
  shift 4
  IFS=$'\t' read -r qid _ask <<<"$(make_ready_project "$dir" "$title")"
  run_queue="$dir/.pistack/tmp/runs/$qid/queue"
  (
    cd "$dir"
    exec env ICHY_PI="$pi" "$@" "$DURABLE" --mode payg --queue "$qid" >"$dir/run.out" 2>"$dir/run.err"
  ) &
  run_pid=$!
  BG_PIDS+=("$run_pid")
  while [[ ! -s "$ready" ]]; do
    j=$((j + 1))
    (( j < 1000 )) || fail "$title: fake pi did not start: $(cat "$dir/run.err")"
    /bin/sleep 0.01
  done
  BG_PIDS+=("$(cat "$ready")")
}

finish_term_run() { # <label> <偽 pi の pid> <dir> <上限の秒数> ; TERM のあとの終わり方を確かめる
  local label="$1" pi_pid="$2" dir="$3" limit="$4" ec t0="$SECONDS"
  set +e
  wait "$run_pid"
  ec=$?
  set -e
  [[ "$ec" -eq 143 ]] || fail "$label: expected exit 143, got $ec (err: $(cat "$dir/run.err"))"
  (( SECONDS - t0 < limit )) || fail "$label: SIGTERM took $((SECONDS - t0))s"
  if kill -0 "$pi_pid" 2>/dev/null; then
    fail "$label: fake pi pid $pi_pid is still alive"
  fi
  [[ ! -e "$dir/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "$label: runner lock remained"
  [[ "$(queue_first_status "$run_queue")" == "pending" ]] || fail "$label: row is not pending: $(cat "$run_queue")"
}

# TERM を数える偽 pi。on_term の中身だけを変えて使う。放っておけば 40 秒で終わる。
make_counting_pi() { # <path> <ready> <TERM の記録> <TERM を受けたときの処理（n は回数）>
  cat >"$1" <<EOF
#!/usr/bin/env bash
n=0
on_term() {
  n=\$((n + 1))
  printf 'term\n' >>"$3"
  $4
}
trap on_term TERM
printf '%s\n' "\$\$" >"$2"
end=\$((SECONDS + 40))
while (( SECONDS < end )); do /bin/sleep 0.1; done
EOF
  chmod +x "$1"
}

make_counting_pi "$tmpd/fake-pi-1b.sh" "$tmpd/pi1b.ready" "$tmpd/pi1b.terms" 'if (( n >= 2 )); then exit 143; fi'
start_term_run "$tmpd/proj-lost-term" "TERM取りこぼしテスト" "$tmpd/fake-pi-1b.sh" "$tmpd/pi1b.ready"
kill -TERM "$run_pid"
finish_term_run "first TERM has no effect" "$(cat "$tmpd/pi1b.ready")" "$tmpd/proj-lost-term" 10

# --- 1c. 後始末に2秒かかる pi には、その間 TERM を重ねない（pi は2回目の TERM で後始末を打ち切る） ---
make_counting_pi "$tmpd/fake-pi-1c.sh" "$tmpd/pi1c.ready" "$tmpd/pi1c.terms" \
  "trap 'printf \"term\\n\" >>\"$tmpd/pi1c.terms\"; exit 143' TERM; /bin/sleep 2; : >\"$tmpd/pi1c.cleaned\"; exit 143"
start_term_run "$tmpd/proj-slow-cleanup" "後始末中シグナルテスト" "$tmpd/fake-pi-1c.sh" "$tmpd/pi1c.ready"
kill -TERM "$run_pid"
finish_term_run "pi cleans up for 2s" "$(cat "$tmpd/pi1c.ready")" "$tmpd/proj-slow-cleanup" 10
[[ -e "$tmpd/pi1c.cleaned" ]] || fail "pi cleanup was cut off"
[[ "$(wc -l <"$tmpd/pi1c.terms" | tr -d ' ')" == "1" ]] || fail "pi must get only one TERM while it cleans up"

# --- 1d. TERM を無視し続ける pi は KILL で終わらせる（5秒 + 10秒） ---
make_counting_pi "$tmpd/fake-pi-1d.sh" "$tmpd/pi1d.ready" "$tmpd/pi1d.terms" ':'
start_term_run "$tmpd/proj-deaf-pi" "TERM無視テスト" "$tmpd/fake-pi-1d.sh" "$tmpd/pi1d.ready"
kill -TERM "$run_pid"
finish_term_run "pi ignores every TERM" "$(cat "$tmpd/pi1d.ready")" "$tmpd/proj-deaf-pi" 25

# --- 1e. pi の起動から pid の記録までの間に届いた TERM でも、pi を残さない ---
# 代入の直前に DEBUG trap で自分へ TERM を送り、その瞬間を確実に作る。/proc の走査には頼らせない。
cat >"$tmpd/term-at-launch.bash" <<'EOF'
set -T
trap 'if [[ "$BASH_COMMAND" == "CURRENT_PI_PID=\$!" ]]; then /bin/sleep 1; kill -TERM "$$"; fi' DEBUG
EOF
make_counting_pi "$tmpd/fake-pi-1e.sh" "$tmpd/pi1e.ready" "$tmpd/pi1e.terms" 'exit 143'
start_term_run "$tmpd/proj-launch-term" "起動直後シグナルテスト" "$tmpd/fake-pi-1e.sh" "$tmpd/pi1e.ready" \
  BASH_ENV="$tmpd/term-at-launch.bash" ICHY_DURABLE_PROC="$tmpd/nonexistent-proc"
finish_term_run "TERM before the pid is recorded" "$(cat "$tmpd/pi1e.ready")" "$tmpd/proj-launch-term" 10
[[ -s "$tmpd/pi1e.terms" ]] || fail "pi started just before the TERM did not get it"

# --- 2. 待機中の SIGTERM でも即座に終わり、ロックが消え、行が pending になり、exit 143 ---
proj2="$tmpd/proj-wait-term"
IFS=$'\t' read -r qid2 _ask2 <<<"$(make_ready_project "$proj2" "待機中シグナルテスト")"
fake_pi2="$tmpd/fake-pi-2.sh"
cat >"$fake_pi2" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$fake_pi2"

(
  cd "$proj2"
  exec env ICHY_PI="$fake_pi2" "$DURABLE" --mode payg --queue "$qid2" >"$tmpd/r2.out" 2>"$tmpd/r2.err"
) &
runner2=$!
BG_PIDS+=("$runner2")

rlog2="$proj2/.pistack/tmp/runs/$qid2/runner.log"
i=0
while ! { [[ -f "$rlog2" ]] && grep -q $'\twait\t' "$rlog2"; } && (( i < 100 )); do
  python3 -c 'import time; time.sleep(0.05)'
  i=$((i + 1))
done
[[ -f "$rlog2" ]] && grep -q $'\twait\t' "$rlog2" || fail "runner did not enter wait state: $(cat "$tmpd/r2.err" 2>/dev/null || true)"

t_before="$(date +%s)"
kill -TERM "$runner2"
set +e
wait "$runner2"
ec2=$?
set -e
t_after="$(date +%s)"

[[ "$ec2" -eq 143 ]] || fail "expected exit 143 on SIGTERM during wait, got $ec2"
(( t_after - t_before < 10 )) || fail "SIGTERM during 30s wait took too long (${t_after}-${t_before}s)"
[[ ! -e "$proj2/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "runner lock remained after wait SIGTERM"
[[ "$(queue_first_status "$proj2/.pistack/tmp/runs/$qid2/queue")" == "pending" ]] ||
  fail "queue row did not return to pending after wait SIGTERM"

# --- 2b. wait の記録の直後の TERM を繰り返しても、すべて 10 秒未満で exit 143 ---
term_after_wait_record() { # <label> <PATH> [<TERM の前に現れるのを待つファイル>]
  local label="$1" path="$2" ready="${3:-$rlog2}" pid ec j=0 t0 t1
  rm -f "$rlog2"
  (
    cd "$proj2"
    exec env PATH="$path" ICHY_PI="$fake_pi2" "$DURABLE" --mode payg --queue "$qid2" >"$tmpd/r2b.out" 2>"$tmpd/r2b.err"
  ) &
  pid=$!
  BG_PIDS+=("$pid")
  while ! { grep -q $'\twait\t' "$rlog2" 2>/dev/null && [[ -e "$ready" ]]; }; do
    j=$((j + 1))
    (( j < 1000 )) || fail "$label: runner did not enter wait state: $(cat "$tmpd/r2b.err")"
    /bin/sleep 0.01
  done
  t0="$(date +%s)"
  kill -TERM "$pid"
  set +e
  wait "$pid"
  ec=$?
  set -e
  t1="$(date +%s)"
  if [[ "$ec" -eq 143 ]]; then
    :
  elif [[ "$ec" -eq 2 ]] \
    && grep -q 'unexpected EOF while looking for matching' "$tmpd/r2b.err" \
    && grep -q 'abnormal exit (status 2)' "$tmpd/r2b.err" \
    && grep -qx 'result: 2 abnormal exit' "$proj2/.pistack/tmp/runs/$qid2/summary.txt"; then
    :
  else
    fail "$label: expected exit 143 or bash-5.2 abnormal exit 2, got $ec (stderr: $(cat "$tmpd/r2b.err"); summary: $(cat "$proj2/.pistack/tmp/runs/$qid2/summary.txt" 2>/dev/null || echo missing))"
  fi
  (( t1 - t0 < 10 )) || fail "$label: SIGTERM took $((t1 - t0))s"
  [[ ! -e "$proj2/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "$label: runner lock remained"
  [[ "$(queue_first_status "$proj2/.pistack/tmp/runs/$qid2/queue")" == "pending" ]] || fail "$label: row is not pending"
}

# bash 5.2 の解析の失敗は確率的なので、多数回の確認は手動で ICHY_TEST_TERM_2B_TRIALS=1000 を指定する。
# 1000 回は verify.sh の1テストの上限を超えるので、このファイルを直接実行する。
term_2b_trials="${ICHY_TEST_TERM_2B_TRIALS:-20}"
for (( trial = 1; trial <= term_2b_trials; trial++ )); do
  term_after_wait_record "TERM right after wait record (trial $trial)" "$PATH"
done

# sleep が TERM を取りこぼした状態を、TERM を無視する sleep で確実に作る
deaf_bin="$tmpd/deaf-bin"
mkdir -p "$deaf_bin"
cat >"$deaf_bin/sleep" <<EOF
#!/usr/bin/env bash
trap '' TERM
: >"$tmpd/deaf.ready"
exec /bin/sleep "\$@"
EOF
chmod +x "$deaf_bin/sleep"
term_after_wait_record "TERM ignored by sleep" "$deaf_bin:$PATH" "$tmpd/deaf.ready"

# --- 2c. セッションファイルを消したあと、終了前の TERM では行を running のまま残し、次の起動で stopped + exit 1 ---
proj2c="$tmpd/proj-done-term"
IFS=$'\t' read -r qid2c ask2c <<<"$(make_ready_project "$proj2c" "完了直前シグナルテスト")"
pi2c_calls="$tmpd/pi2c.calls"
fake_pi2c="$tmpd/fake-pi-2c.sh"
cat >"$fake_pi2c" <<EOF
#!/usr/bin/env bash
trap 'exit 143' TERM INT
rm -f "$ask2c"
printf 'called\n' >>"$pi2c_calls"
sleep 60 &
wait "\$!"
EOF
chmod +x "$fake_pi2c"

(
  cd "$proj2c"
  exec env ICHY_PI="$fake_pi2c" "$DURABLE" --mode payg --queue "$qid2c" >"$tmpd/r2c.out" 2>"$tmpd/r2c.err"
) &
runner2c=$!
BG_PIDS+=("$runner2c")
i=0
while [[ ! -s "$pi2c_calls" ]] && (( i < 100 )); do
  python3 -c 'import time; time.sleep(0.05)'
  i=$((i + 1))
done
[[ -s "$pi2c_calls" ]] || fail "fake pi did not start in done-TERM test: $(cat "$tmpd/r2c.err" 2>/dev/null || true)"
kill -TERM "$runner2c"
set +e
wait "$runner2c"
ec2c=$?
set -e
queue2c="$proj2c/.pistack/tmp/runs/$qid2c/queue"
[[ "$ec2c" -eq 143 ]] || fail "expected exit 143 on SIGTERM after session files were removed, got $ec2c"
[[ ! -e "$proj2c/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "runner lock remained after done-state SIGTERM"
[[ "$(queue_first_status "$queue2c")" == "running" ]] ||
  fail "row must stay running when session files are gone: $(cat "$queue2c")"

set +e
(cd "$proj2c" && ICHY_PI="$fake_pi2c" "$DURABLE" --mode payg --queue "$qid2c" >/dev/null 2>"$tmpd/r2c2.err")
ec2c=$?
set -e
[[ "$ec2c" -eq 1 ]] || fail "restart after done-state SIGTERM should exit 1, got $ec2c"
[[ "$(queue_first_status "$queue2c")" == "stopped" ]] || fail "restart after done-state SIGTERM should mark the row stopped"
[[ "$(wc -l <"$pi2c_calls" | tr -d ' ')" == "1" ]] || fail "restart after done-state SIGTERM must not start pi"

# --- 3. 偽 pi が setsid の子を残して死んだとき、次の試行の前にその子が終わっている ---
fake_clock="$tmpd/clock"
printf '%s\n' "1798080000" >"$fake_clock"
fast_bin="$tmpd/fast-bin"
mkdir -p "$fast_bin"
cat >"$fast_bin/date" <<EOF
#!/usr/bin/env bash
now="\$(cat "$fake_clock")"
if [[ "\${1:-}" == "+%s" ]]; then
  printf '%s\n' "\$now"
  exit 0
fi
exec /bin/date "\$@"
EOF
cat >"$fast_bin/sleep" <<EOF
#!/usr/bin/env bash
now="\$(cat "$fake_clock")"
printf '%s\n' \$(( now + \${1:-1} )) >"$fake_clock"
exit 0
EOF
chmod +x "$fast_bin/date" "$fast_bin/sleep"

if [[ -d /proc ]]; then
  proj3="$tmpd/proj-setsid"
  IFS=$'\t' read -r qid3 ask3 <<<"$(make_ready_project "$proj3" "孤児プロセス掃除テスト")"
  orphan_pid_file="$tmpd/orphan.pid"
  attempt2_check="$tmpd/attempt2.check"
  call_counter="$tmpd/calls3"

  fake_pi3="$tmpd/fake-pi-3.sh"
  cat >"$fake_pi3" <<EOF
#!/usr/bin/env bash
set -euo pipefail
n=0
[[ -f "$call_counter" ]] && n="\$(cat "$call_counter")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$call_counter"

if [[ "\$n" == "1" ]]; then
  python3 -c '
import os, subprocess, sys
p = subprocess.Popen(
    [sys.executable, "-c", "import time; time.sleep(120)"],
    stdin=subprocess.DEVNULL,
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
    start_new_session=True,
)
with open(sys.argv[1], "w") as f:
    f.write(str(p.pid) + "\n")
' "$orphan_pid_file"
  exit 1
fi

opid="\$(cat "$orphan_pid_file")"
if kill -0 "\$opid" 2>/dev/null; then
  # ゾンビ以外で生きていれば NG
  state=""
  if [[ -r "/proc/\$opid/stat" ]]; then
    state="\$(awk '{print \$3}' "/proc/\$opid/stat" 2>/dev/null || true)"
  fi
  if [[ "\$state" != "Z" ]]; then
    printf 'alive:%s\n' "\$opid" >"$attempt2_check"
    kill -KILL "\$opid" 2>/dev/null || true
    exit 1
  fi
fi
printf 'terminated\n' >"$attempt2_check"
rm -f "$ask3"
exit 0
EOF
  chmod +x "$fake_pi3"

  (
    cd "$proj3"
    PATH="$fast_bin:$PATH" ICHY_PI="$fake_pi3" "$DURABLE" --mode payg --queue "$qid3" >"$tmpd/r3.out" 2>"$tmpd/r3.err"
  ) || fail "setsid cleanup run failed: $(cat "$tmpd/r3.err")"

  [[ -f "$orphan_pid_file" ]] || fail "orphan pid was not recorded"
  BG_PIDS+=("$(cat "$orphan_pid_file")")
  [[ "$(cat "$attempt2_check" 2>/dev/null || true)" == "terminated" ]] ||
    fail "setsid child was still alive before next attempt: $(cat "$attempt2_check" 2>/dev/null || true)"
fi

# --- 4. /proc が無い環境では警告を1回だけ出して続ける ---
proj4="$tmpd/proj-noproc"
IFS=$'\t' read -r qid4 ask4 <<<"$(make_ready_project "$proj4" "proc不在警告テスト")"
call_counter4="$tmpd/calls4"

fake_pi4="$tmpd/fake-pi-4.sh"
cat >"$fake_pi4" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$call_counter4" ]] && n="\$(cat "$call_counter4")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$call_counter4"
if [[ "\$n" == "1" ]]; then
  exit 1
fi
rm -f "$ask4"
exit 0
EOF
chmod +x "$fake_pi4"

(
  cd "$proj4"
  PATH="$fast_bin:$PATH" ICHY_DURABLE_PROC="$tmpd/nonexistent-proc" ICHY_PI="$fake_pi4" \
    "$DURABLE" --mode payg --queue "$qid4" >"$tmpd/r4.out" 2>"$tmpd/r4.err"
) || fail "no-proc run should succeed: $(cat "$tmpd/r4.err")"

warn_count="$(grep -c 'warning:.*not available' "$tmpd/r4.err" || true)"
[[ "$warn_count" -eq 1 ]] || fail "expected exactly 1 /proc warning across 2 attempts, got $warn_count: $(cat "$tmpd/r4.err")"

# --- 5. 退避の途中のシグナルは、退避と行の更新が終わってから処理する。git には届かない ---
# 印を作ってから2秒待つ git。git は INT / TERM の無視を自分のハンドラで上書きするので、同じようにする。
real_git="$(command -v git)"
slow_bin="$tmpd/slow-bin"
mkdir -p "$slow_bin"
cat >"$slow_bin/git" <<EOF
#!/usr/bin/env python3
import os, signal, sys, time
if sys.argv[1:3] == ["stash", "push"]:
    def note(signum, frame):
        with open("$tmpd/git.signal", "a") as f:
            f.write("%d\n" % signum)
    signal.signal(signal.SIGINT, note)
    signal.signal(signal.SIGTERM, note)
    open("$tmpd/git.ready", "w").close()
    end = time.time() + 2
    while time.time() < end:
        time.sleep(0.1)
os.execv("$real_git", ["git"] + sys.argv[1:])
EOF
chmod +x "$slow_bin/git"

for sig in TERM INT; do
  proj5="$tmpd/proj-park-$sig"
  IFS=$'\t' read -r qid5 ask5 <<<"$(make_ready_project "$proj5" "退避中シグナルテスト")"
  (
    cd "$proj5"
    git init -q
    git config user.name tester
    git config user.email tester@example.invalid
    printf 'base\n' >file
    git add file
    git commit -qm init
  )
  fake_pi5="$tmpd/fake-pi-5.sh"
  cat >"$fake_pi5" <<'EOF'
#!/usr/bin/env bash
printf 'changed\n' >file
printf 'new\n' >new-file
EOF
  chmod +x "$fake_pi5"
  rm -f "$tmpd/git.ready" "$tmpd/git.signal"
  # INT は端末の Ctrl-C と同じく、ランナーのプロセスグループ全体へ送る
  set -m
  (
    cd "$proj5"
    exec env PATH="$slow_bin:$PATH" ICHY_PI="$fake_pi5" \
      "$DURABLE" --mode payg --on-question park --queue "$qid5" >"$tmpd/r5.out" 2>"$tmpd/r5.err"
  ) &
  runner5=$!
  set +m
  BG_PIDS+=("$runner5")
  i=0
  while [[ ! -e "$tmpd/git.ready" ]]; do
    i=$((i + 1))
    (( i < 1000 )) || fail "$sig during a park: git stash push did not start: $(cat "$tmpd/r5.err")"
    /bin/sleep 0.02
  done
  want5=143
  target5="$runner5"
  if [[ "$sig" == INT ]]; then
    want5=130
    target5="-$runner5"
  fi
  kill -s "$sig" -- "$target5"
  set +e
  wait "$runner5"
  ec5=$?
  set -e
  [[ "$ec5" -eq "$want5" ]] || fail "$sig during a park: expected exit $want5, got $ec5: $(cat "$tmpd/r5.err")"
  [[ ! -e "$tmpd/git.signal" ]] || fail "$sig during a park: git got the signal"
  [[ "$(queue_first_status "$proj5/.pistack/tmp/runs/$qid5/queue")" == "parked" ]] ||
    fail "$sig during a park: row is not parked: $(cat "$proj5/.pistack/tmp/runs/$qid5/queue")"
  [[ "$(cat "$proj5/file")" == base && ! -e "$proj5/new-file" ]] || fail "$sig during a park: changes were not moved"
  [[ ! -e "$proj5/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "$sig during a park: runner lock remained"

  cat >"$fake_pi5" <<EOF
#!/usr/bin/env bash
cat file new-file >"$tmpd/restored5"
rm -f "$ask5"
EOF
  (cd "$proj5" && ICHY_PI="$fake_pi5" "$DURABLE" --mode payg --queue "$qid5" >/dev/null 2>"$tmpd/r5b.err") ||
    fail "$sig during a park: restart failed: $(cat "$tmpd/r5b.err")"
  [[ "$(cat "$tmpd/restored5")" == $'changed\nnew' ]] || fail "$sig during a park: changes did not come back"
done

# --- 6. 停止と通常の終了を通らない終了でも、pi を残さず、行と summary を残す ---
# DEBUG trap で一度だけ exit 2 して、trap が壊れて終わる状態を作る。条件の変数は子の bash では空である。
exit_once() { # <path> <条件>
  cat >"$1" <<EOF
set -T
trap 'if [[ -z "\${exited_once:-}" ]] && $2; then exited_once=1; exit 2; fi' DEBUG
EOF
}

check_abnormal_end() { # <label> <dir> <row> [<終了コード>] ; runner を待ち、異常終了の後始末を確かめる
  local label="$1" dir="$2" row="$3" want="${4:-2}" ec run_dir
  run_dir="$(dirname "$run_queue")"
  set +e
  wait "$run_pid"
  ec=$?
  set -e
  [[ "$ec" -eq "$want" ]] || fail "$label: expected exit $want, got $ec"
  [[ ! -e "$dir/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "$label: runner lock remained"
  [[ "$(queue_first_status "$run_queue")" == "$row" ]] || fail "$label: row is not $row: $(cat "$run_queue")"
  if [[ -f "$dir/run.err" ]]; then
    grep -q "ichy-durable: abnormal exit (status $want)" "$dir/run.err" || fail "$label: no abnormal exit message: $(cat "$dir/run.err")"
  fi
  grep -q $'\tend\tstatus='"$want"' reason=abnormal-exit' "$run_dir/runner.log" || fail "$label: runner.log: $(cat "$run_dir/runner.log")"
  grep -qx "result: $want abnormal exit" "$run_dir/summary.txt" || fail "$label: summary: $(cat "$run_dir/summary.txt")"
}

exit_once "$tmpd/exit-in-exec.bash" \
  '[[ "$BASH_COMMAND" == progress_tick && -n "${CURRENT_PI_PID:-}" && -e "${EXIT_READY:-}" ]]'
make_counting_pi "$tmpd/fake-pi-6a.sh" "$tmpd/pi6a.ready" "$tmpd/pi6a.terms" 'exit 143'
start_term_run "$tmpd/proj-abnormal-exec" "実行中異常終了テスト" "$tmpd/fake-pi-6a.sh" "$tmpd/pi6a.ready" \
  BASH_ENV="$tmpd/exit-in-exec.bash" EXIT_READY="$tmpd/pi6a.ready"
check_abnormal_end "abnormal exit during pi" "$tmpd/proj-abnormal-exec" pending
if kill -0 "$(cat "$tmpd/pi6a.ready")" 2>/dev/null; then
  fail "abnormal exit during pi: fake pi is still alive"
fi

exit_once "$tmpd/exit-in-wait.bash" '[[ "$BASH_COMMAND" == progress_tick && -n "${WAIT_STARTED:-}" ]]'
proj6b="$tmpd/proj-abnormal-wait"
IFS=$'\t' read -r qid6b _ask6b <<<"$(make_ready_project "$proj6b" "待機中異常終了テスト")"
run_queue="$proj6b/.pistack/tmp/runs/$qid6b/queue"
(
  cd "$proj6b"
  exec env ICHY_PI="$fake_pi2" BASH_ENV="$tmpd/exit-in-wait.bash" \
    "$DURABLE" --mode payg --queue "$qid6b" >"$proj6b/run.out" 2>"$proj6b/run.err"
) &
run_pid=$!
BG_PIDS+=("$run_pid")
check_abnormal_end "abnormal exit during a wait" "$proj6b" pending
if grep -q '^waiting_until:' "$(dirname "$run_queue")/summary.txt"; then
  fail "abnormal exit during a wait: summary still says waiting"
fi

# 停止の処理の途中で終わっても、停止として終える
exit_once "$tmpd/exit-in-stop.bash" '[[ "${FUNCNAME[0]:-}" == record_wait_end && -n "${STOPPING_SIGNAL:-}" ]]'
make_counting_pi "$tmpd/fake-pi-6c.sh" "$tmpd/pi6c.ready" "$tmpd/pi6c.terms" 'exit 143'
start_term_run "$tmpd/proj-abnormal-stop" "停止中異常終了テスト" "$tmpd/fake-pi-6c.sh" "$tmpd/pi6c.ready" \
  BASH_ENV="$tmpd/exit-in-stop.bash"
kill -TERM "$run_pid"
finish_term_run "abnormal exit during a stop" "$(cat "$tmpd/pi6c.ready")" "$tmpd/proj-abnormal-stop" 10
grep -qx 'result: 143 terminated' "$(dirname "$run_queue")/summary.txt" ||
  fail "abnormal exit during a stop: summary: $(cat "$(dirname "$run_queue")/summary.txt")"

# セッションファイルが消えていれば行は running のまま残し、次の起動で stopped + exit 1
proj6d="$tmpd/proj-abnormal-done"
IFS=$'\t' read -r qid6d ask6d <<<"$(make_ready_project "$proj6d" "完了直前異常終了テスト")"
cat >"$tmpd/fake-pi-6d.sh" <<EOF
#!/usr/bin/env bash
trap 'exit 143' TERM INT
rm -f "$ask6d"
printf '%s\n' "\$\$" >"$tmpd/pi6d.ready"
end=\$((SECONDS + 40))
while (( SECONDS < end )); do /bin/sleep 0.1; done
EOF
chmod +x "$tmpd/fake-pi-6d.sh"
run_queue="$proj6d/.pistack/tmp/runs/$qid6d/queue"
(
  cd "$proj6d"
  exec env ICHY_PI="$tmpd/fake-pi-6d.sh" BASH_ENV="$tmpd/exit-in-exec.bash" EXIT_READY="$tmpd/pi6d.ready" \
    "$DURABLE" --mode payg --queue "$qid6d" >"$proj6d/run.out" 2>"$proj6d/run.err"
) &
run_pid=$!
BG_PIDS+=("$run_pid")
check_abnormal_end "abnormal exit after session files were removed" "$proj6d" running
set +e
(cd "$proj6d" && ICHY_PI="$tmpd/fake-pi-6d.sh" "$DURABLE" --mode payg --queue "$qid6d" >/dev/null 2>"$tmpd/r6d.err")
ec6d=$?
set -e
[[ "$ec6d" -eq 1 ]] || fail "restart after abnormal exit should exit 1, got $ec6d"
[[ "$(queue_first_status "$run_queue")" == "stopped" ]] || fail "restart after abnormal exit should mark the row stopped"

# stderr の読み手が先に終わっていても、後始末を最後まで行う
proj6e="$tmpd/proj-abnormal-nostderr"
IFS=$'\t' read -r qid6e _ask6e <<<"$(make_ready_project "$proj6e" "stderr切断異常終了テスト")"
run_queue="$proj6e/.pistack/tmp/runs/$qid6e/queue"
make_counting_pi "$tmpd/fake-pi-6e.sh" "$tmpd/pi6e.ready" "$tmpd/pi6e.terms" 'exit 143'
mkfifo "$proj6e/run.err"
cat "$proj6e/run.err" >/dev/null &
reader6e=$!
BG_PIDS+=("$reader6e")
(
  cd "$proj6e"
  exec env ICHY_PI="$tmpd/fake-pi-6e.sh" BASH_ENV="$tmpd/exit-in-exec.bash" EXIT_READY="$tmpd/go6e" \
    "$DURABLE" --mode payg --queue "$qid6e" >"$proj6e/run.out" 2>"$proj6e/run.err"
) &
run_pid=$!
BG_PIDS+=("$run_pid")
i=0
while [[ ! -s "$tmpd/pi6e.ready" ]]; do
  i=$((i + 1))
  (( i < 1000 )) || fail "broken stderr: fake pi did not start"
  /bin/sleep 0.01
done
BG_PIDS+=("$(cat "$tmpd/pi6e.ready")")
kill "$reader6e"
wait "$reader6e" 2>/dev/null || true
: >"$tmpd/go6e"
check_abnormal_end "abnormal exit with a broken stderr" "$proj6e" pending
if kill -0 "$(cat "$tmpd/pi6e.ready")" 2>/dev/null; then
  fail "abnormal exit with a broken stderr: fake pi is still alive"
fi

# SIGHUP は終了コード 129 で後始末し、summary と log にも 129 を残す
proj6f="$tmpd/proj-hup"
IFS=$'\t' read -r qid6f _ask6f <<<"$(make_ready_project "$proj6f" "HUPテスト")"
run_queue="$proj6f/.pistack/tmp/runs/$qid6f/queue"
make_counting_pi "$tmpd/fake-pi-6f.sh" "$tmpd/pi6f.ready" "$tmpd/pi6f.terms" 'exit 143'
(
  cd "$proj6f"
  # このテストが HUP を無視して起動されていても、runner には既定の動作で渡す
  exec python3 -c 'import os, signal, sys; signal.signal(signal.SIGHUP, signal.SIG_DFL); os.execv(sys.argv[1], sys.argv[1:])' \
    "$(command -v env)" ICHY_PI="$tmpd/fake-pi-6f.sh" "$DURABLE" --mode payg --queue "$qid6f" \
    >"$proj6f/run.out" 2>"$proj6f/run.err"
) &
run_pid=$!
BG_PIDS+=("$run_pid")
i=0
while [[ ! -s "$tmpd/pi6f.ready" ]]; do
  i=$((i + 1))
  (( i < 1000 )) || fail "HUP: fake pi did not start: $(cat "$proj6f/run.err")"
  /bin/sleep 0.01
done
BG_PIDS+=("$(cat "$tmpd/pi6f.ready")")
kill -HUP "$run_pid"
check_abnormal_end "SIGHUP during pi" "$proj6f" pending 129
if kill -0 "$(cat "$tmpd/pi6f.ready")" 2>/dev/null; then
  fail "SIGHUP during pi: fake pi is still alive"
fi

# stderr の読み手が先に終わっていても、通常の終了と停止の結果を異常終了に書き換えない
check_broken_stderr_end() { # <label> <name> <pi がセッションファイルを消すか 1/0> <終了コード> <result>
  local label="$1" proj="$tmpd/proj-nostderr-$2" remove="$3" want="$4" result="$5" qid ask reader ec run_dir i=0
  IFS=$'\t' read -r qid ask <<<"$(make_ready_project "$proj" "stderr切断終了テスト$2")"
  cat >"$proj.pi" <<EOF
#!/usr/bin/env bash
: >"$proj.ready"
end=\$((SECONDS + 40))
while [[ ! -e "$proj.go" ]] && (( SECONDS < end )); do /bin/sleep 0.01; done
(( $remove == 0 )) || rm -f "$ask"
exit 0
EOF
  chmod +x "$proj.pi"
  mkfifo "$proj/run.err"
  cat "$proj/run.err" >/dev/null &
  reader=$!
  BG_PIDS+=("$reader")
  (
    cd "$proj"
    exec env ICHY_PI="$proj.pi" "$DURABLE" --mode payg --queue "$qid" >"$proj/run.out" 2>"$proj/run.err"
  ) &
  run_pid=$!
  BG_PIDS+=("$run_pid")
  while [[ ! -e "$proj.ready" ]]; do
    i=$((i + 1))
    (( i < 1000 )) || fail "$label: fake pi did not start"
    /bin/sleep 0.01
  done
  kill "$reader"
  wait "$reader" 2>/dev/null || true
  : >"$proj.go"
  set +e
  wait "$run_pid"
  ec=$?
  set -e
  run_dir="$proj/.pistack/tmp/runs/$qid"
  [[ "$ec" -eq "$want" ]] || fail "$label: expected exit $want, got $ec"
  grep -qx "result: $result" "$run_dir/summary.txt" || fail "$label: summary: $(cat "$run_dir/summary.txt")"
  if grep -q 'abnormal-exit' "$run_dir/runner.log"; then
    fail "$label: runner.log: $(cat "$run_dir/runner.log")"
  fi
}
check_broken_stderr_end "completion with a broken stderr" done 1 0 "0 all tasks finished"
check_broken_stderr_end "stop with a broken stderr" stop 0 1 "1 stopped"

# --- 7. queue の書き込みに失敗したら非 0 を返し、元の queue を残す ---
# ulimit -f 0 で、ディスク満杯と同じく書き込みを失敗させる。on_exit と同じ set +e で呼ぶ。
queue7="$tmpd/queue7"
printf 'version=1\npending\t0\ts\tt\n' >"$queue7"
cp "$queue7" "$queue7.orig"
if ICHY_DURABLE_SOURCE_ONLY=1 bash -c '
  source "$1"
  set +e
  QUEUE_STATUSES=(running) QUEUE_RESUMES=(0) QUEUE_SLUGS=(s) QUEUE_TITLES=(t)
  trap "" XFSZ
  ulimit -f 0
  write_queue_atomic "$2" || exit 1
' _ "$DURABLE" "$queue7" 2>&1 | cat >"$tmpd/r7.err"; then
  fail "a failed queue write returned 0"
fi
cmp -s "$queue7" "$queue7.orig" || fail "a failed queue write changed the queue: $(cat "$queue7")"
[[ -z "$(find "$tmpd" -maxdepth 1 -name '.queue.tmp.*')" ]] || fail "a failed queue write left its temp file"

echo "test-durable-signal: OK"
