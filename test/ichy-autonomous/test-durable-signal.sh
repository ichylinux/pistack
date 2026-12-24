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
[[ "$(queue_first_status "$proj1/.pistack/runs/$qid1/queue")" == "running" ]] || fail "expected running before SIGTERM"
[[ -d "$proj1/.pistack/runs/.acquire-runner.lock" ]] || fail "expected runner lock while active"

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
[[ ! -e "$proj1/.pistack/runs/.acquire-runner.lock" ]] || fail "runner lock remained after SIGTERM"
[[ "$(queue_first_status "$proj1/.pistack/runs/$qid1/queue")" == "pending" ]] ||
  fail "queue row did not return to pending after SIGTERM: $(cat "$proj1/.pistack/runs/$qid1/queue")"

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

rlog2="$proj2/.pistack/runs/$qid2/runner.log"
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
[[ ! -e "$proj2/.pistack/runs/.acquire-runner.lock" ]] || fail "runner lock remained after wait SIGTERM"
[[ "$(queue_first_status "$proj2/.pistack/runs/$qid2/queue")" == "pending" ]] ||
  fail "queue row did not return to pending after wait SIGTERM"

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

echo "test-durable-signal: OK"
