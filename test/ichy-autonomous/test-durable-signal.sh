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
  [[ "$ec" -eq 143 ]] || fail "$label: expected exit 143, got $ec"
  (( t1 - t0 < 10 )) || fail "$label: SIGTERM took $((t1 - t0))s"
  [[ "$(queue_first_status "$proj2/.pistack/tmp/runs/$qid2/queue")" == "pending" ]] || fail "$label: row is not pending"
}

for (( trial = 1; trial <= 20; trial++ )); do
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

echo "test-durable-signal: OK"
