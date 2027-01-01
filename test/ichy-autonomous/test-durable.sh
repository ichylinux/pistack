#!/usr/bin/env bash
# ichy-durable の引数・queue 選択・対話分岐・前提・ループ・再開・wait/payg 設定・排他ロックのテスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# ichy-durable は pwd -P で解決したパスを --skill に渡すので、期待値も物理パスにする（symlink 経由の実行でも一致させる）
ROOT_P="$(cd -P "$ROOT" && pwd -P)"
DURABLE="$ROOT/bin/ichy-durable"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
NEW_SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
CLAIM_SH="$ROOT/skills/ichy-cleanup/scripts/claim.sh"

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING \
  ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL \
  ICHY_PI ICHY_SETUP_CONFIG ICHY_CLAUDE_USAGE ICHY_DURABLE_RUN_ID \
  ICHY_DURABLE_ATTEMPT ICHY_USAGE_LIMIT_LOG ICHY_COMMIT_MODE || true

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
  echo "test-durable: FAIL: $*" >&2
  exit 1
}

export HOME="$tmpd/home"
export TMPDIR="$tmpd/tmp"
mkdir -p "$HOME" "$TMPDIR"

# 仮想時計用の高速 sleep / date
FAKE_BIN="$tmpd/fake-bin"
mkdir -p "$FAKE_BIN"
export FAKE_CLOCK_FILE="$tmpd/clock"
printf '%s\n' "1798080000" >"$FAKE_CLOCK_FILE"

cat >"$FAKE_BIN/date" <<'EOF'
#!/usr/bin/env bash
now="$(cat "$FAKE_CLOCK_FILE")"
if [[ "${1:-}" == "+%s" ]]; then
  printf '%s\n' "$now"
  exit 0
fi
python3 - "$now" "${1:-}" <<'PY'
import sys, time
ts = int(sys.argv[1])
fmt = sys.argv[2]
lt = time.localtime(ts)
if fmt.startswith("+"):
    print(time.strftime(fmt[1:], lt))
else:
    print(time.strftime("%a %b %d %H:%M:%S %Z %Y", lt))
PY
EOF

cat >"$FAKE_BIN/sleep" <<'EOF'
#!/usr/bin/env bash
now="$(cat "$FAKE_CLOCK_FILE")"
printf '%s\n' $(( now + $1 )) >"$FAKE_CLOCK_FILE"
exit 0
EOF
chmod +x "$FAKE_BIN/date" "$FAKE_BIN/sleep"

NO_CALL_LOG="$tmpd/never-called.log"
NEVER_PI="$tmpd/never-pi.sh"
cat >"$NEVER_PI" <<EOF
#!/usr/bin/env bash
printf 'called\n' >>"$NO_CALL_LOG"
exit 99
EOF
chmod +x "$NEVER_PI"

# --- AC-001: 不正引数・不正値・形の違う ID・無い ID はそれぞれ exit 2 で pi を起動しない ---
proj_arg="$tmpd/proj-arg"
mkdir -p "$proj_arg"
for bad_case in \
  "--mode x" \
  "--deadline 25:00" \
  "--deadline 12:60" \
  "--max-resumes a" \
  "--max-resumes -1" \
  "--unknown-flag" \
  "positional" \
  "--queue not-a-valid-id" \
  "--queue 20261224-010203-999"; do
  set +e
  # shellcheck disable=SC2086
  (cd "$proj_arg" && ICHY_PI="$NEVER_PI" "$DURABLE" $bad_case >/dev/null 2>&1)
  ec=$?
  set -e
  [[ "$ec" -eq 2 ]] || fail "AC-001: expected exit 2 for '$bad_case', got $ec"
done
[[ ! -e "$NO_CALL_LOG" ]] || fail "AC-001: pi should never be launched on argument errors"

for bad_case in \
  "--on-question x" \
  "--on-question=" \
  "--on-question" \
  "--payg-after 25:00" \
  "--payg-after=" \
  "--payg-after" \
  "--mode payg --payg-after 04:00"; do
  set +e
  # shellcheck disable=SC2086
  (cd "$proj_arg" && ICHY_PI="$NEVER_PI" "$DURABLE" $bad_case >/dev/null 2>"$tmpd/bad.err")
  ec=$?
  set -e
  [[ "$ec" -eq 2 ]] || fail "expected exit 2 for '$bad_case', got $ec"
  grep -qE -- '--(on-question|payg-after)' "$tmpd/bad.err" || fail "'$bad_case': $(cat "$tmpd/bad.err")"
done
[[ ! -e "$NO_CALL_LOG" ]] || fail "pi should never be launched on argument errors"

# ヘルプとヘッダー
help_out="$("$DURABLE" --help)"
[[ "$help_out" == *"--on-question stop|park"* && "$help_out" == *"--payg-after HH:MM"* ]] || fail "--help lacks an option"
grep -qE '^#   8 +all other tasks finished' "$DURABLE" || fail "the header lacks exit 8"

# --- AC-004: ICHY_MODE_SUBAGENT=1 は exit 4、pi 不在は exit 3 ---
set +e
(cd "$proj_arg" && ICHY_MODE_SUBAGENT=1 ICHY_PI="$NEVER_PI" "$DURABLE" >/dev/null 2>&1)
ec=$?
set -e
[[ "$ec" -eq 4 ]] || fail "AC-004: expected exit 4 when ICHY_MODE_SUBAGENT=1, got $ec"
[[ ! -e "$NO_CALL_LOG" ]] || fail "AC-004: pi must not run when nested"

set +e
(cd "$proj_arg" && ICHY_PI="$tmpd/does-not-exist-pi" "$DURABLE" >/dev/null 2>&1)
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "AC-004: expected exit 3 when pi is missing, got $ec"

# --- AC-003: 非端末 + queue なし → exit 2、端末判定関数の単体テスト、pty での対話→ループ遷移と取りやめ ---
set +e
(cd "$proj_arg" && ICHY_PI="$NEVER_PI" "$DURABLE" </dev/null >/dev/null 2>&1)
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "AC-003: expected exit 2 on non-TTY with no queue, got $ec"
[[ ! -e "$NO_CALL_LOG" ]] || fail "AC-003: pi must not run on non-TTY without queue"

# 単体テスト: is_interactive_tty を source して直接検証
if (ICHY_DURABLE_SOURCE_ONLY=1 source "$DURABLE" && is_interactive_tty </dev/null >/dev/null); then
  fail "AC-003 unit: is_interactive_tty returned 0 for /dev/null"
fi
python3 - "$DURABLE" <<'PY' || fail "AC-003 unit: PTY check for is_interactive_tty failed"
import os, pty, subprocess, sys

durable = sys.argv[1]
master, slave = pty.openpty()
try:
    cmd = 'ICHY_DURABLE_SOURCE_ONLY=1 source "$1" && is_interactive_tty'
    r_both = subprocess.run(["bash", "-c", cmd, "_", durable], stdin=slave, stdout=slave, stderr=subprocess.PIPE)
    assert r_both.returncode == 0, f"expected 0 when both stdin/stdout are tty, got {r_both.returncode}"
    with open(os.devnull, "rb") as dn_in:
        r_in_null = subprocess.run(["bash", "-c", cmd, "_", durable], stdin=dn_in, stdout=slave, stderr=subprocess.PIPE)
    assert r_in_null.returncode != 0, "expected non-zero when stdin is /dev/null"
    with open(os.devnull, "wb") as dn_out:
        r_out_null = subprocess.run(["bash", "-c", cmd, "_", durable], stdin=slave, stdout=dn_out, stderr=subprocess.PIPE)
    assert r_out_null.returncode != 0, "expected non-zero when stdout is /dev/null"
finally:
    os.close(slave)
    os.close(master)
PY

# 端末につないだ stdin/stdout で ichy-durable --mode payg を動かし、終了コードを確かめる
run_in_pty() { # <expected-exit> <cwd> <pi> <stderr-file> [args...]
  python3 - "$DURABLE" "$@" <<'PY'
import os, pty, subprocess, sys
durable, expected, cwd, pi_bin, err_path = sys.argv[1:6]
master, slave = pty.openpty()
try:
    env = dict(os.environ, ICHY_PI=pi_bin)
    with open(err_path, "wb") as ef:
        r = subprocess.run([durable, "--mode", "payg"] + sys.argv[6:], cwd=cwd, env=env, stdin=slave, stdout=slave, stderr=ef)
    assert r.returncode == int(expected), f"expected exit {expected}, got {r.returncode}"
finally:
    os.close(slave)
    os.close(master)
PY
}

# 統合テスト(pty): 対話の偽 pi が queue を作らなければ exit 0
proj_tty_cancel="$tmpd/proj-tty-cancel"
mkdir -p "$proj_tty_cancel"
tty_cancel_log="$tmpd/tty-cancel.log"
tty_cancel_pi="$tmpd/tty-cancel-pi.sh"
cat >"$tty_cancel_pi" <<EOF
#!/usr/bin/env bash
printf 'arg=%s run_id=%s args=%s\n' "\${@: -1}" "\${ICHY_DURABLE_RUN_ID:-}" "\$*" >>"$tty_cancel_log"
exit 0
EOF
chmod +x "$tty_cancel_pi"

run_in_pty 0 "$proj_tty_cancel" "$tty_cancel_pi" "$tmpd/tty-cancel.err" || fail "AC-003: interactive cancel failed"
grep -qF 'arg=/skill:ichy-autonomous' "$tty_cancel_log" || fail "AC-003: interactive pi did not receive /skill:ichy-autonomous"
grep -qF "args=--skill $ROOT_P/skills/ichy-autonomous /skill:ichy-autonomous" "$tty_cancel_log" ||
  fail "AC-004: interactive pi was not started with --skill <repo>/skills/ichy-autonomous"
grep -qF 'queue が作られなかった' "$tmpd/tty-cancel.err" || fail "AC-003: missing no-queue message"

# 統合テスト(pty): 対話の偽 pi が queue を作れば同じプロセスでループに入って完走し exit 0
proj_tty_run="$tmpd/proj-tty-run"
mkdir -p "$proj_tty_run"
tty_run_log="$tmpd/tty-run.log"
tty_run_pi="$tmpd/tty-run-pi.sh"
cat >"$tty_run_pi" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [[ "\${@: -1}" == "/skill:ichy-autonomous" ]]; then
  printf 'interactive:%s\n' "\${ICHY_DURABLE_RUN_ID}" >>"$tty_run_log"
  ask="\$(ASK_DIR='' bash "$NEW_ASK" "対話から作ったタスク")"
  sed -i.bak 's/^status: in-progress$/status: ready/' "\$ask" && rm -f "\$ask.bak"
  slug="\$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "\$ask")"
  bash "$RQ" create --slug "\$slug" >/dev/null
  exit 0
fi
printf 'loop:%s\n' "\$*" >>"$tty_run_log"
rm -f "$proj_tty_run"/.pistack/sessions/*-ASK.md
exit 0
EOF
chmod +x "$tty_run_pi"

run_in_pty 0 "$proj_tty_run" "$tty_run_pi" "$tmpd/tty-run.err" || fail "AC-003: interactive -> loop failed: $(cat "$tmpd/tty-run.err" 2>/dev/null || true)"
grep -q '^interactive:' "$tty_run_log" || fail "AC-003: interactive step missing"
grep -q '^loop:' "$tty_run_log" || fail "AC-003: loop step did not follow interactive queue creation"

# 統合テスト(pty): 対話中に deadline を過ぎた場合、翌日に延びず無人の pi を起動せずに pending のまま exit 6 で止まる
proj_tty_dl="$tmpd/proj-tty-deadline"
mkdir -p "$proj_tty_dl"
tty_dl_log="$tmpd/tty-dl.log"
tty_dl_qpath="$tmpd/tty-dl.qpath"
dl_start_epoch="$(TZ=Asia/Tokyo python3 -c 'import time; print(int(time.mktime((2026, 12, 24, 22, 50, 0, -1, -1, -1))))')"
dl_after_epoch="$(TZ=Asia/Tokyo python3 -c 'import time; print(int(time.mktime((2026, 12, 24, 23, 10, 0, -1, -1, -1))))')"
printf '%s\n' "$dl_start_epoch" >"$FAKE_CLOCK_FILE"

tty_dl_pi="$tmpd/tty-dl-pi.sh"
cat >"$tty_dl_pi" <<EOF
#!/usr/bin/env bash
set -euo pipefail
if [[ "\${@: -1}" == "/skill:ichy-autonomous" ]]; then
  printf 'interactive:%s\n' "\${ICHY_DURABLE_RUN_ID}" >>"$tty_dl_log"
  ask="\$(ASK_DIR='' bash "$NEW_ASK" "対話中デッドライン超過タスク")"
  sed -i.bak 's/^status: in-progress$/status: ready/' "\$ask" && rm -f "\$ask.bak"
  slug="\$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "\$ask")"
  qout="\$(bash "$RQ" create --slug "\$slug")"
  sed -n 's/^queue=//p' <<<"\$qout" >"$tty_dl_qpath"
  printf '%s\n' "$dl_after_epoch" >"$FAKE_CLOCK_FILE"
  exit 0
fi
printf 'loop:%s\n' "\$*" >>"$tty_dl_log"
exit 99
EOF
chmod +x "$tty_dl_pi"

TZ=Asia/Tokyo PATH="$FAKE_BIN:$PATH" \
  run_in_pty 6 "$proj_tty_dl" "$tty_dl_pi" "$tmpd/tty-dl.err" --deadline 23:00 || fail "interactive deadline test failed: $(cat "$tmpd/tty-dl.err" 2>/dev/null || true)"
grep -q '^interactive:' "$tty_dl_log" || fail "interactive deadline: interactive step missing"
if grep -q '^loop:' "$tty_dl_log"; then
  fail "interactive deadline: unattended pi must not start after deadline passed"
fi
[[ -s "$tty_dl_qpath" ]] || fail "interactive deadline: queue path was not recorded"
[[ "$(sed -n '2p' "$(cat "$tty_dl_qpath")" | cut -f1)" == "pending" ]] ||
  fail "interactive deadline: task row should remain pending"
printf '%s\n' "1798080000" >"$FAKE_CLOCK_FILE"

# ヘルパ: プロジェクトに ready ASK と queue を作る
create_task_ask() { # <proj> <title>
  local proj="$1" title="$2" ask slug
  ask="$(cd "$proj" && PATH="$FAKE_BIN:$PATH" ASK_DIR='' bash "$NEW_ASK" "$title")"
  sed -i.bak 's/^status: in-progress$/status: ready/' "$ask" && rm -f "$ask.bak"
  slug="$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "$ask")"
  printf '%s\t%s\n' "$slug" "$ask"
}

# --- AC-002: 未完了 queue 1件は引数なしで再開、2件は両方の ID を stderr に出して exit 2、全 done は exit 0 ---
proj_q="$tmpd/proj-queues"
mkdir -p "$proj_q"
IFS=$'\t' read -r qslug1 qask1 <<<"$(create_task_ask "$proj_q" "キュー選択タスク1")"
IFS=$'\t' read -r qslug2 qask2 <<<"$(create_task_ask "$proj_q" "キュー選択タスク2")"
out_q1="$(cd "$proj_q" && ICHY_DURABLE_RUN_ID="20261224-010000-101" bash "$RQ" create --slug "$qslug1")"
out_q2="$(cd "$proj_q" && ICHY_DURABLE_RUN_ID="20261224-010001-102" bash "$RQ" create --slug "$qslug2")"
[[ -n "$out_q1" && -n "$out_q2" ]] || fail "AC-002 setup failed"

set +e
(cd "$proj_q" && ICHY_PI="$NEVER_PI" "$DURABLE" --mode payg >"$tmpd/q2.out" 2>"$tmpd/q2.err")
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "AC-002: expected exit 2 with 2 unfinished queues, got $ec"
grep -qF "20261224-010000-101" "$tmpd/q2.err" || fail "AC-002: stderr missing first queue id"
grep -qF "20261224-010001-102" "$tmpd/q2.err" || fail "AC-002: stderr missing second queue id"

# 2件目を done に書き換えると未完了は 1 件だけになり、引数なし（非端末）でもその 1 件を再開して完了する
printf 'version=1\ndone\t0\t%s\tキュー選択タスク2\n' "$qslug2" >"$proj_q/.pistack/tmp/runs/20261224-010001-102/queue"
rm -f "$qask2"

# すべて done の queue を --queue で指定したら何もせず exit 0（pi 未起動）
(cd "$proj_q" && ICHY_PI="$NEVER_PI" "$DURABLE" --mode payg --queue "20261224-010001-102" </dev/null >/dev/null 2>&1) ||
  fail "AC-002: all-done queue should exit 0"
[[ ! -e "$NO_CALL_LOG" ]] || fail "AC-002: all-done queue must not launch pi"

one_pi="$tmpd/one-pi.sh"
cat >"$one_pi" <<EOF
#!/usr/bin/env bash
rm -f "$qask1"
exit 0
EOF
chmod +x "$one_pi"
(cd "$proj_q" && ICHY_PI="$one_pi" "$DURABLE" --mode payg </dev/null >/dev/null 2>&1) ||
  fail "AC-002: single unfinished queue should auto-resume without --queue"
[[ "$(sed -n '2p' "$proj_q/.pistack/tmp/runs/20261224-010000-101/queue" | cut -f1)" == "done" ]] ||
  fail "AC-002: auto-resumed queue should be done"

# --- AC-005: 2タスクの queue で pi が別プロセスで2回、queue の順に起動し、両行 done、exit 0 ---
proj_two="$tmpd/proj-two"
mkdir -p "$proj_two"
IFS=$'\t' read -r slug_a ask_a <<<"$(create_task_ask "$proj_two" "順番テスト第一")"
IFS=$'\t' read -r slug_b ask_b <<<"$(create_task_ask "$proj_two" "順番テスト第二")"
q_two_out="$(cd "$proj_two" && ICHY_DURABLE_RUN_ID="20261224-020000-200" bash "$RQ" create --slug "$slug_b" --slug "$slug_a")"
[[ -n "$q_two_out" ]] || fail "AC-005 setup failed"

two_log="$tmpd/two-calls.log"
two_pi="$tmpd/two-pi.sh"
cat >"$two_pi" <<EOF
#!/usr/bin/env bash
set -euo pipefail
# 環境変数が適切に外され（呼び出し元の値は子に残らず、状態ファイルの2つは試行用に差し替わり）、ICHY_COMMIT_MODE は保たれていることを検証
[[ -z "\${ICHY_MODE_PROVIDER:-}" && -z "\${ICHY_MODE_MODEL:-}" && -z "\${ICHY_MODE_THINKING:-}" && -z "\${ICHY_DURABLE_RUN_ID:-}" ]] || {
  echo "leaked env" >&2
  exit 91
}
[[ "\${ICHY_MODE_PDM_BASELINE_FILE:-}" == "$proj_two/.pistack/tmp/runs/20261224-020000-200/stages/"*'/pdm-baseline' ]] || {
  echo "ICHY_MODE_PDM_BASELINE_FILE was not replaced: \${ICHY_MODE_PDM_BASELINE_FILE:-}" >&2
  exit 91
}
[[ "\${ICHY_MODE_TITLE_STATE:-}" == "$proj_two/.pistack/tmp/runs/20261224-020000-200/stages/"*'/title' ]] || {
  echo "ICHY_MODE_TITLE_STATE was not set: \${ICHY_MODE_TITLE_STATE:-}" >&2
  exit 91
}
[[ "\${ICHY_COMMIT_MODE:-}" == "resolved" ]] || {
  echo "ICHY_COMMIT_MODE was altered: \${ICHY_COMMIT_MODE:-}" >&2
  exit 92
}
prompt="\${5:-}"
printf '%s\t%s\n' "\$\$" "\$prompt" >>"$two_log"
if grep -qF "順番テスト第二" <<<"\$prompt"; then
  rm -f "$ask_b"
elif grep -qF "順番テスト第一" <<<"\$prompt"; then
  rm -f "$ask_a"
else
  exit 93
fi
exit 0
EOF
chmod +x "$two_pi"

(
  cd "$proj_two"
  ICHY_MODE_PROVIDER="leaked" ICHY_MODE_MODEL="leaked" ICHY_MODE_THINKING="high" \
    ICHY_MODE_PDM_BASELINE_FILE="/tmp/leaked" ICHY_DURABLE_RUN_ID="leaked" \
    ICHY_COMMIT_MODE="resolved" ICHY_PI="$two_pi" \
    "$DURABLE" --mode payg --queue "20261224-020000-200" >/dev/null 2>"$tmpd/two.err"
) || fail "AC-005 run failed: $(cat "$tmpd/two.err")"

[[ "$(wc -l <"$two_log" | tr -d ' ')" == "2" ]] || fail "AC-005: expected 2 pi invocations"
pid_first="$(sed -n '1p' "$two_log" | cut -f1)"
pid_second="$(sed -n '2p' "$two_log" | cut -f1)"
[[ "$pid_first" != "$pid_second" ]] || fail "AC-005: expected distinct pi processes"
grep -qF "順番テスト第二" <<<"$(sed -n '1p' "$two_log")" || fail "AC-005: first run should be first queue entry (slug_b)"
grep -qF "順番テスト第一" <<<"$(sed -n '2p' "$two_log")" || fail "AC-005: second run should be second queue entry (slug_a)"
[[ "$(sed -n '2p' "$proj_two/.pistack/tmp/runs/20261224-020000-200/queue" | cut -f1)" == "done" ]] || fail "AC-005: row 1 not done"
[[ "$(sed -n '3p' "$proj_two/.pistack/tmp/runs/20261224-020000-200/queue" | cut -f1)" == "done" ]] || fail "AC-005: row 2 not done"
[[ "$(stat -c '%a' "$proj_two/.pistack/tmp/runs/20261224-020000-200")" == "700" ]] || fail "AC-005: run dir mode != 700"
[[ "$(stat -c '%a' "$proj_two/.pistack/tmp/runs/20261224-020000-200/logs")" == "700" ]] || fail "AC-005: logs dir mode != 700"
[[ "$(stat -c '%a' "$proj_two/.pistack/tmp/runs/20261224-020000-200/runner.log")" == "600" ]] || fail "AC-005: runner.log mode != 600"

# --- AC-007: SPEC を残して exit 137 で死んだら、30秒後に「続き」+タイトル+SPEC絶対パスで再開（他セッション2件があってもぶれない） ---
proj_crash="$tmpd/proj-crash"
mkdir -p "$proj_crash"
# 無関係な未完了セッションを2件置いておく
for other_title in "別の未完了セッション甲" "別の未完了セッション乙"; do
  other_spec="$(cd "$proj_crash" && SPEC_DIR='' bash "$NEW_SPEC" "$other_title")"
  sed -i.bak 's/^status: draft$/status: implementing/' "$other_spec" && rm -f "$other_spec.bak"
done
IFS=$'\t' read -r c_slug c_ask <<<"$(create_task_ask "$proj_crash" "クラッシュ再開ターゲット")"
(cd "$proj_crash" && ICHY_DURABLE_RUN_ID="20261224-030000-300" bash "$RQ" create --slug "$c_slug" >/dev/null)

crash_calls="$tmpd/crash.calls"
crash_prompt2="$tmpd/crash.prompt2"
crash_spec_Holder="$tmpd/crash.spec"
t_start="$(cat "$FAKE_CLOCK_FILE")"
crash_pi="$tmpd/crash-pi.sh"
cat >"$crash_pi" <<EOF
#!/usr/bin/env bash
set -euo pipefail
n=0
[[ -f "$crash_calls" ]] && n="\$(cat "$crash_calls")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$crash_calls"
if [[ "\$n" == "1" ]]; then
  sp="\$(ASK_DIR='' SPEC_DIR='' bash "$NEW_SPEC" "クラッシュ再開ターゲット")"
  sed -i.bak 's/^status: draft$/status: implementing/' "\$sp" && rm -f "\$sp.bak"
  sed -i.bak 's/^status: ready$/status: done/' "$c_ask" && rm -f "$c_ask.bak"
  printf '%s\n' "\$sp" >"$crash_spec_Holder"
  exit 137
fi
printf '%s\n' "\${5:-}" >"$crash_prompt2"
rm -f "\$(cat "$crash_spec_Holder")" "$c_ask"
exit 0
EOF
chmod +x "$crash_pi"

(
  cd "$proj_crash"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$crash_pi" "$DURABLE" --mode payg --queue "20261224-030000-300" >/dev/null 2>"$tmpd/crash.err"
) || fail "AC-007 run failed: $(cat "$tmpd/crash.err")"

t_end="$(cat "$FAKE_CLOCK_FILE")"
(( t_end - t_start == 30 )) || fail "AC-007: expected 30s wait on crash, got $((t_end - t_start))s"
p2="$(cat "$crash_prompt2")"
expected_spec="$(cat "$crash_spec_Holder")"
grep -qF "続き" <<<"$p2" || fail "AC-007: second prompt lacks 続き: $p2"
grep -qF "クラッシュ再開ターゲット" <<<"$p2" || fail "AC-007: second prompt lacks title: $p2"
grep -qF "$expected_spec" <<<"$p2" || fail "AC-007: second prompt lacks SPEC abs path ($expected_spec): $p2"
if grep -qF "別の未完了セッション" <<<"$p2"; then
  fail "AC-007: prompt picked another open session: $p2"
fi

# --- AC-008: SPEC を残して exit 0 → stopped で次タスクに進まず exit 1、stderr に続け方とログパス。再起動で pending/0 に戻り完走 ---
proj_stop="$tmpd/proj-stop"
mkdir -p "$proj_stop"
IFS=$'\t' read -r s_slug1 s_ask1 <<<"$(create_task_ask "$proj_stop" "自発停止タスク1")"
IFS=$'\t' read -r s_slug2 s_ask2 <<<"$(create_task_ask "$proj_stop" "後続タスク2")"
(cd "$proj_stop" && ICHY_DURABLE_RUN_ID="20261224-040000-400" bash "$RQ" create --slug "$s_slug1" --slug "$s_slug2" >/dev/null)

stop_calls="$tmpd/stop.calls"
stop_pi1="$tmpd/stop-pi1.sh"
cat >"$stop_pi1" <<EOF
#!/usr/bin/env bash
set -euo pipefail
printf 'called\n' >>"$stop_calls"
sp="\$(ASK_DIR='' SPEC_DIR='' bash "$NEW_SPEC" "自発停止タスク1")"
sed -i.bak 's/^status: draft$/status: implementing/' "\$sp" && rm -f "\$sp.bak"
sed -i.bak 's/^status: ready$/status: done/' "$s_ask1" && rm -f "$s_ask1.bak"
exit 0
EOF
chmod +x "$stop_pi1"

set +e
(
  cd "$proj_stop"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$stop_pi1" "$DURABLE" --mode payg --queue "20261224-040000-400" >"$tmpd/stop.out" 2>"$tmpd/stop.err"
)
ec_stop=$?
set -e
[[ "$ec_stop" -eq 1 ]] || fail "AC-008: expected exit 1 when PdM exits 0 unfinished, got $ec_stop"
[[ "$(wc -l <"$stop_calls" | tr -d ' ')" == "1" ]] || fail "AC-008: second task must not start"
[[ "$(sed -n '2p' "$proj_stop/.pistack/tmp/runs/20261224-040000-400/queue" | cut -f1)" == "stopped" ]] || fail "AC-008: row 1 not stopped"
[[ "$(sed -n '3p' "$proj_stop/.pistack/tmp/runs/20261224-040000-400/queue" | cut -f1)" == "pending" ]] || fail "AC-008: row 2 not pending"
grep -qF "ichy-durable --queue 20261224-040000-400" "$tmpd/stop.err" || fail "AC-008: stderr missing resume command"
grep -qF "runner.log" "$tmpd/stop.err" || fail "AC-008: stderr missing log path"

# --on-question stop では、git のリポジトリでも変更を退避せず、作業ツリーに残して止まる
proj_keep="$tmpd/proj-keep"
mkdir -p "$proj_keep"
IFS=$'\t' read -r k_slug1 _ <<<"$(create_task_ask "$proj_keep" "変更を残すタスク1")"
IFS=$'\t' read -r k_slug2 _ <<<"$(create_task_ask "$proj_keep" "変更を残すタスク2")"
(
  cd "$proj_keep"
  git init -q
  git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
  ICHY_DURABLE_RUN_ID="20261224-041000-410" bash "$RQ" create --slug "$k_slug1" --slug "$k_slug2" >/dev/null
)
keep_pi="$tmpd/keep-pi.sh"
printf '#!/usr/bin/env bash\nprintf "changed\\n" >changed-file\n' >"$keep_pi"
chmod +x "$keep_pi"
set +e
(cd "$proj_keep" && ICHY_PI="$keep_pi" "$DURABLE" --mode payg --on-question stop --queue "20261224-041000-410" >/dev/null 2>"$tmpd/keep.err")
ec_keep=$?
set -e
[[ "$ec_keep" -eq 1 ]] || fail "--on-question stop: expected exit 1, got $ec_keep"
[[ "$(sed 1d "$proj_keep/.pistack/tmp/runs/20261224-041000-410/queue" | cut -f1 | tr '\n' ' ')" == "stopped pending " ]] ||
  fail "--on-question stop: $(cat "$proj_keep/.pistack/tmp/runs/20261224-041000-410/queue")"
[[ -z "$(git -C "$proj_keep" stash list)" && -e "$proj_keep/changed-file" ]] ||
  fail "--on-question stop: the change must stay in the work tree"
if grep -q 'park=' "$proj_keep/.pistack/tmp/runs/20261224-041000-410/runner.log"; then
  fail "--on-question stop: the stopped line must not mention park"
fi

# 行の状態は5つ。parked だけが残る queue も未完了として見つかり、pending・0 に戻ってから処理される
keep_queue="$proj_keep/.pistack/tmp/runs/20261224-041000-410/queue"
printf 'version=1\ndone\t0\tx\tx\nparked\t3\t%s\t変更を残すタスク1\ndone\t0\ty\ty\n' "$k_slug1" >"$keep_queue"
cat >"$keep_pi" <<EOF
#!/usr/bin/env bash
sed -n 3p "$keep_queue" | cut -f1,2 >"$tmpd/parked-row"
rm -f .pistack/sessions/*
EOF
(cd "$proj_keep" && ICHY_PI="$keep_pi" "$DURABLE" --mode payg </dev/null >/dev/null 2>"$tmpd/keep.err") ||
  fail "a queue with only a parked row must be found: $(cat "$tmpd/keep.err")"
[[ "$(cat "$tmpd/parked-row")" == $'running\t0' ]] || fail "parked row was not reset: $(cat "$tmpd/parked-row")"
[[ "$(cut -f1 "$keep_queue" | tr '\n' ' ')" == "version=1 done done done " ]] || fail "parked row was not finished"

for st in pending running stopped parked; do
  printf 'version=1\n%s\t0\tx\tx\n' "$st" >"$keep_queue"
  (ICHY_DURABLE_SOURCE_ONLY=1 source "$DURABLE" && validate_and_load_queue "$keep_queue" && queue_has_unfinished) ||
    fail "status $st must be readable and unfinished"
done
printf 'version=1\nheld\t0\tx\tx\n' >"$keep_queue"
set +e
(cd "$proj_keep" && ICHY_PI="$NEVER_PI" "$DURABLE" --mode payg --queue "20261224-041000-410" >/dev/null 2>&1)
ec_keep=$?
set -e
[[ "$ec_keep" -eq 2 && ! -e "$NO_CALL_LOG" ]] || fail "an unknown status must exit 2 without pi, got $ec_keep"

# 再起動時は stopped が pending・回数 0 に戻って同じ1つ目のタスクから再開できる（故意に回数 4 を書いておいても 0 に戻る）
printf 'version=1\nstopped\t4\t%s\t自発停止タスク1\npending\t2\t%s\t後続タスク2\n' "$s_slug1" "$s_slug2" \
  >"$proj_stop/.pistack/tmp/runs/20261224-040000-400/queue"
stop_pi2="$tmpd/stop-pi2.sh"
cat >"$stop_pi2" <<EOF
#!/usr/bin/env bash
set -euo pipefail
prompt="\${5:-}"
if grep -qF "自発停止タスク1" <<<"\$prompt"; then
  # 起動し直しで再開回数が 0 にリセットされていることを確認
  cnt="\$(sed -n '2p' "$proj_stop/.pistack/tmp/runs/20261224-040000-400/queue" | cut -f2)"
  [[ "\$cnt" == "0" ]] || exit 94
  rm -f "$proj_stop"/.pistack/sessions/*-SPEC.md "$s_ask1"
elif grep -qF "後続タスク2" <<<"\$prompt"; then
  rm -f "$s_ask2"
fi
exit 0
EOF
chmod +x "$stop_pi2"

(
  cd "$proj_stop"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$stop_pi2" "$DURABLE" --mode payg --queue "20261224-040000-400" >/dev/null 2>"$tmpd/stop2.err"
) || fail "AC-008 restart failed: $(cat "$tmpd/stop2.err")"
[[ "$(sed -n '2p' "$proj_stop/.pistack/tmp/runs/20261224-040000-400/queue" | cut -f1)" == "done" ]] || fail "AC-008: row 1 not done after restart"
[[ "$(sed -n '3p' "$proj_stop/.pistack/tmp/runs/20261224-040000-400/queue" | cut -f1)" == "done" ]] || fail "AC-008: row 2 not done after restart"

# --- セッションファイルを消して exit 1 になったときは完了とみなさず stopped + exit 1。再起動でタスク2から完走 ---
proj_unver="$tmpd/proj-unverified-done"
mkdir -p "$proj_unver"
IFS=$'\t' read -r uv_slug1 uv_ask1 <<<"$(create_task_ask "$proj_unver" "コミット前終了タスク1")"
IFS=$'\t' read -r uv_slug2 uv_ask2 <<<"$(create_task_ask "$proj_unver" "コミット前終了後続タスク2")"
(cd "$proj_unver" && ICHY_DURABLE_RUN_ID="20261224-045000-450" bash "$RQ" create --slug "$uv_slug1" --slug "$uv_slug2" >/dev/null)

uv_calls1="$tmpd/uv1.calls"
uv_pi1="$tmpd/uv-pi1.sh"
cat >"$uv_pi1" <<EOF
#!/usr/bin/env bash
set -euo pipefail
prompt="\${5:-}"
printf '%s\n' "\$prompt" >>"$uv_calls1"
rm -f "$uv_ask1"
echo "Claude Code API error: You've hit your 5-hour limit" >&2
exit 1
EOF
chmod +x "$uv_pi1"

set +e
(
  cd "$proj_unver"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$uv_pi1" "$DURABLE" --mode payg --queue "20261224-045000-450" >"$tmpd/uv1.out" 2>"$tmpd/uv1.err"
)
ec_uv1=$?
set -e
[[ "$ec_uv1" -eq 1 ]] || fail "unverified completion: expected exit 1, got $ec_uv1"
[[ "$(wc -l <"$uv_calls1" | tr -d ' ')" == "1" ]] || fail "unverified completion: task 2 must not start"
[[ "$(sed -n '2p' "$proj_unver/.pistack/tmp/runs/20261224-045000-450/queue" | cut -f1)" == "stopped" ]] ||
  fail "unverified completion: row 1 should be stopped"
[[ "$(sed -n '3p' "$proj_unver/.pistack/tmp/runs/20261224-045000-450/queue" | cut -f1)" == "pending" ]] ||
  fail "unverified completion: row 2 should remain pending"
grep -qF "セッションのファイルは消えたが、完了のコミットを確認できない" "$tmpd/uv1.err" ||
  fail "unverified completion: stderr missing unverified-commit message: $(cat "$tmpd/uv1.err")"
grep -qF "logs/01-1.out" "$tmpd/uv1.err" ||
  fail "unverified completion: stderr missing stdout log path: $(cat "$tmpd/uv1.err")"
grep -qF "logs/01-1.err" "$tmpd/uv1.err" ||
  fail "unverified completion: stderr missing stderr log path: $(cat "$tmpd/uv1.err")"

uv_calls2="$tmpd/uv2.calls"
uv_pi2="$tmpd/uv-pi2.sh"
cat >"$uv_pi2" <<EOF
#!/usr/bin/env bash
set -euo pipefail
prompt="\${5:-}"
printf '%s\n' "\$prompt" >>"$uv_calls2"
if grep -qF "コミット前終了タスク1" <<<"\$prompt"; then
  exit 95
fi
rm -f "$uv_ask2"
exit 0
EOF
chmod +x "$uv_pi2"

(
  cd "$proj_unver"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$uv_pi2" "$DURABLE" --mode payg --queue "20261224-045000-450" >/dev/null 2>"$tmpd/uv2.err"
) || fail "unverified completion restart failed: $(cat "$tmpd/uv2.err")"
[[ "$(wc -l <"$uv_calls2" | tr -d ' ')" == "1" ]] ||
  fail "unverified completion restart: expected 1 pi launch for task 2 only"
grep -qF "コミット前終了後続タスク2" "$uv_calls2" ||
  fail "unverified completion restart: did not run task 2"
[[ "$(sed -n '2p' "$proj_unver/.pistack/tmp/runs/20261224-045000-450/queue" | cut -f1)" == "done" ]] ||
  fail "unverified completion restart: row 1 should be done"
[[ "$(sed -n '3p' "$proj_unver/.pistack/tmp/runs/20261224-045000-450/queue" | cut -f1)" == "done" ]] ||
  fail "unverified completion restart: row 2 should be done"

# --- ランナーが試行の途中で止まり（行が running）、セッションファイルが無い queue は、pi を起動せず stopped + exit 1。再起動でタスク2から完走 ---
proj_intr="$tmpd/proj-interrupted-done"
mkdir -p "$proj_intr"
IFS=$'\t' read -r in_slug1 in_ask1 <<<"$(create_task_ask "$proj_intr" "中断後完了不明タスク1")"
IFS=$'\t' read -r in_slug2 in_ask2 <<<"$(create_task_ask "$proj_intr" "中断後続タスク2")"
(cd "$proj_intr" && ICHY_DURABLE_RUN_ID="20261224-047000-470" bash "$RQ" create --slug "$in_slug1" --slug "$in_slug2" >/dev/null)
in_queue="$proj_intr/.pistack/tmp/runs/20261224-047000-470/queue"
printf 'version=1\nrunning\t1\t%s\t中断後完了不明タスク1\npending\t0\t%s\t中断後続タスク2\n' "$in_slug1" "$in_slug2" >"$in_queue"
rm -f "$in_ask1"

in_calls="$tmpd/intr.calls"
in_pi="$tmpd/intr-pi.sh"
cat >"$in_pi" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\${5:-}" >>"$in_calls"
rm -f "$in_ask2"
exit 0
EOF
chmod +x "$in_pi"

set +e
(
  cd "$proj_intr"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$in_pi" "$DURABLE" --mode payg --queue "20261224-047000-470" >/dev/null 2>"$tmpd/intr1.err"
)
ec_in1=$?
set -e
[[ "$ec_in1" -eq 1 ]] || fail "interrupted completion: expected exit 1, got $ec_in1: $(cat "$tmpd/intr1.err")"
[[ ! -e "$in_calls" ]] || fail "interrupted completion: pi must not start: $(cat "$in_calls")"
[[ "$(sed -n '2p' "$in_queue" | cut -f1)" == "stopped" ]] || fail "interrupted completion: row 1 should be stopped"
[[ "$(sed -n '3p' "$in_queue" | cut -f1)" == "pending" ]] || fail "interrupted completion: row 2 should remain pending"
grep -qF "完了のコミットを確認できない" "$tmpd/intr1.err" ||
  fail "interrupted completion: stderr missing unverified-commit message: $(cat "$tmpd/intr1.err")"

(
  cd "$proj_intr"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$in_pi" "$DURABLE" --mode payg --queue "20261224-047000-470" >/dev/null 2>"$tmpd/intr2.err"
) || fail "interrupted completion restart failed: $(cat "$tmpd/intr2.err")"
[[ "$(wc -l <"$in_calls" | tr -d ' ')" == "1" ]] || fail "interrupted completion restart: expected 1 pi launch"
grep -qF "中断後続タスク2" "$in_calls" || fail "interrupted completion restart: did not run task 2"
[[ "$(sed -n '2p' "$in_queue" | cut -f1)" == "done" ]] || fail "interrupted completion restart: row 1 should be done"
[[ "$(sed -n '3p' "$in_queue" | cut -f1)" == "done" ]] || fail "interrupted completion restart: row 2 should be done"

# --- AC-009: 常に exit 1 の偽 pi と --max-resumes 2 で、pi の起動はちょうど3回、exit 1 ---
proj_max="$tmpd/proj-max"
mkdir -p "$proj_max"
IFS=$'\t' read -r m_slug _m_ask <<<"$(create_task_ask "$proj_max" "最大再開テスト")"
(cd "$proj_max" && ICHY_DURABLE_RUN_ID="20261224-050000-500" bash "$RQ" create --slug "$m_slug" >/dev/null)
max_calls="$tmpd/max.calls"
max_pi="$tmpd/max-pi.sh"
cat >"$max_pi" <<EOF
#!/usr/bin/env bash
printf '1\n' >>"$max_calls"
exit 1
EOF
chmod +x "$max_pi"

set +e
(
  cd "$proj_max"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$max_pi" "$DURABLE" --mode payg --max-resumes 2 --queue "20261224-050000-500" >/dev/null 2>"$tmpd/max.err"
)
ec_max=$?
set -e
[[ "$ec_max" -eq 1 ]] || fail "AC-009: expected exit 1, got $ec_max"
[[ "$(wc -l <"$max_calls" | tr -d ' ')" == "3" ]] ||
  fail "AC-009: expected exactly 3 pi launches (1 + 2 resumes), got $(wc -l <"$max_calls")"
[[ "$(sed -n '2p' "$proj_max/.pistack/tmp/runs/20261224-050000-500/queue" | cut -f1)" == "stopped" ]] ||
  fail "AC-009: row should be stopped"

# --- AC-014: wait モードの一時 models.conf（サブスクのみ・set がソート・元の models.conf は不変・0件なら exit 2） ---
mkdir -p "$HOME/.pi/agent"
cat >"$HOME/.pi/agent/auth.json" <<'JSON'
{
  "anthropic": { "type": "api_key", "key": "sk-test" }
}
JSON
chmod 600 "$HOME/.pi/agent/auth.json"

wait_pi="$tmpd/wait-pi.sh"
seen_cfg="$tmpd/seen-cfg-pool"
seen_cfg_path="$tmpd/seen-cfg-path"
proj_wait="$tmpd/proj-wait"
mkdir -p "$proj_wait"

cat >"$wait_pi" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--list-models" ]]; then
  cat <<'LIST'
provider  model  context  max-out  thinking  images
anthropic  claude-sonnet-4-5  200k  32k  yes  yes
cursor  composer-2  200k  32k  yes  yes
mysteryprov  m-1  200k  32k  yes  yes
claude-code  claude-opus-4-6  200k  32k  yes  yes
LIST
  exit 0
fi
printf '%s\n' "\${ICHY_SETUP_CONFIG:-}" >"$seen_cfg_path"
ICHY_PI="$wait_pi" ICHY_SETUP_CONFIG="\${ICHY_SETUP_CONFIG}" bash "$MODELS_SH" get pool >"$seen_cfg"
rm -f "\$(cat "$tmpd/wait-ask")"
exit 0
EOF
chmod +x "$wait_pi"

wait_pool="anthropic/claude-sonnet-4-5,cursor/composer-2,mysteryprov/m-1,claude-code/claude-opus-4-6"
orig_v2="$tmpd/user-models-v2.conf"
ICHY_PI="$wait_pi" ICHY_SETUP_CONFIG="$orig_v2" bash "$MODELS_SH" set --pool "$wait_pool" >/dev/null

for fmt in v2; do
  orig_conf="$orig_v2"; w_run="20261224-060000-600"
  cp "$orig_conf" "$tmpd/user-models.conf.before"
  rm -f "$seen_cfg" "$seen_cfg_path"
  IFS=$'\t' read -r w_slug w_ask <<<"$(create_task_ask "$proj_wait" "waitモード設定テスト $fmt")"
  printf '%s\n' "$w_ask" >"$tmpd/wait-ask"
  (cd "$proj_wait" && ICHY_DURABLE_RUN_ID="$w_run" bash "$RQ" create --slug "$w_slug" >/dev/null)
  (
    cd "$proj_wait"
    PATH="$FAKE_BIN:$PATH" ICHY_PI="$wait_pi" ICHY_SETUP_CONFIG="$orig_conf" \
      "$DURABLE" --mode wait --queue "$w_run" >/dev/null 2>"$tmpd/wait.err"
  ) || fail "AC-014 run failed ($fmt): $(cat "$tmpd/wait.err")"

  # The run models.conf is v2 and set sorts it (LC_ALL=C).
  [[ "$(cat "$seen_cfg")" == "claude-code/claude-opus-4-6,cursor/composer-2" ]] ||
    fail "AC-014: expected sorted subscription-only pool ($fmt), got '$(cat "$seen_cfg")'"
  run_conf="$proj_wait/.pistack/tmp/runs/$w_run/models.conf"
  [[ "$(cat "$seen_cfg_path")" == "$run_conf" ]] ||
    fail "AC-014: unexpected ICHY_SETUP_CONFIG path ($fmt): $(cat "$seen_cfg_path")"
  [[ "$(git config -f "$run_conf" pistack.version)" == 2 ]] || fail "AC-014: the run models.conf is not v2 ($fmt)"
  cmp -s "$orig_conf" "$tmpd/user-models.conf.before" ||
    fail "AC-014: user models.conf was modified ($fmt)"
  if grep -qi 'machine-name' "$run_conf"; then
    fail "the run models.conf must not invent a machine name ($fmt)"
  fi
done

# ホスト名と旧名を、実行用の models.conf に引き継ぐ
named_case() { # <label> <run id> <want name> <want old names> ; the config is $tmpd/named-<label>.conf
  local nc_slug nc_ask nc_conf="$tmpd/named-$1.conf" nc_run="$proj_wait/.pistack/tmp/runs/$2/models.conf"
  IFS=$'\t' read -r nc_slug nc_ask <<<"$(create_task_ask "$proj_wait" "ホスト名 $1")"
  printf '%s\n' "$nc_ask" >"$tmpd/wait-ask"
  (cd "$proj_wait" && ICHY_DURABLE_RUN_ID="$2" bash "$RQ" create --slug "$nc_slug" >/dev/null)
  (
    cd "$proj_wait"
    PATH="$FAKE_BIN:$PATH" ICHY_PI="$wait_pi" ICHY_SETUP_CONFIG="$nc_conf" \
      "$DURABLE" --mode wait --queue "$2" >/dev/null 2>"$tmpd/wait.err"
  ) || fail "machine name run failed ($1): $(cat "$tmpd/wait.err")"
  [[ "$(git config -f "$nc_run" --get-all pistack.machine-name | paste -sd, -)" == "$3" ]] || fail "machine-name ($1): $(cat "$nc_run")"
  [[ "$(git config -f "$nc_run" --get-all pistack.old-machine-name | paste -sd, -)" == "$4" ]] || fail "old-machine-name ($1): $(cat "$nc_run")"
  if grep -qF 'machine name changed' "$tmpd/wait.err"; then
    fail "the copy must not print the rename notice ($1)"
  fi
}
for n in set old; do cp "$orig_v2" "$tmpd/named-$n.conf"; done
for n in X Y dev-pc; do ICHY_SETUP_CONFIG="$tmpd/named-set.conf" bash "$MODELS_SH" set --machine-name "$n" >/dev/null 2>&1; done
for n in X ""; do ICHY_SETUP_CONFIG="$tmpd/named-old.conf" bash "$MODELS_SH" set --machine-name "$n" >/dev/null 2>&1; done
named_case set 20261224-060002-602 dev-pc X,Y
named_case old 20261224-060003-603 "" X

# サブスクが0件なら exit 2
payg_only_conf="$tmpd/payg-only.conf"
ICHY_PI="$wait_pi" ICHY_SETUP_CONFIG="$payg_only_conf" \
  bash "$MODELS_SH" set --pool "anthropic/claude-sonnet-4-5,mysteryprov/m-1" >/dev/null
IFS=$'\t' read -r w2_slug _w2_ask <<<"$(create_task_ask "$proj_wait" "サブスクゼロテスト")"
(cd "$proj_wait" && ICHY_DURABLE_RUN_ID="20261224-060001-601" bash "$RQ" create --slug "$w2_slug" >/dev/null)
set +e
(
  cd "$proj_wait"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$wait_pi" ICHY_SETUP_CONFIG="$payg_only_conf" \
    "$DURABLE" --mode wait --queue "20261224-060001-601" >/dev/null 2>"$tmpd/wait0.err"
)
ec_w0=$?
set -e
[[ "$ec_w0" -eq 2 ]] || fail "AC-014: expected exit 2 when 0 subscription models remain, got $ec_w0"
grep -qF -- "--mode payg" "$tmpd/wait0.err" || fail "AC-014: stderr should suggest --mode payg"

# --- AC-015: payg では ICHY_SETUP_CONFIG を差し替えない。上限ログがあっても待たず、PdM stderr が一致したときだけ待つ ---
proj_payg="$tmpd/proj-payg"
mkdir -p "$proj_payg"
IFS=$'\t' read -r pg_slug1 pg_ask1 <<<"$(create_task_ask "$proj_payg" "paygログ無視テスト")"
(cd "$proj_payg" && ICHY_DURABLE_RUN_ID="20261224-070000-700" bash "$RQ" create --slug "$pg_slug1" >/dev/null)

payg_cfg_seen="$tmpd/payg-cfg-seen"
payg_pi1="$tmpd/payg-pi1.sh"
cat >"$payg_pi1" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\${ICHY_SETUP_CONFIG:-}" >"$payg_cfg_seen"
printf '1798080000\texecute\tclaude-code\tsubscription_rate\n' >>"\$ICHY_USAGE_LIMIT_LOG"
exit 0
EOF
chmod +x "$payg_pi1"

t_before_pg="$(cat "$FAKE_CLOCK_FILE")"
set +e
(
  cd "$proj_payg"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$payg_pi1" ICHY_SETUP_CONFIG="$payg_only_conf" \
    "$DURABLE" --mode payg --queue "20261224-070000-700" >/dev/null 2>"$tmpd/payg1.err"
)
ec_pg1=$?
set -e
t_after_pg="$(cat "$FAKE_CLOCK_FILE")"
[[ "$ec_pg1" -eq 1 ]] || fail "AC-015: payg should not wait on child usage-limit log, got exit $ec_pg1"
(( t_after_pg == t_before_pg )) || fail "AC-015: payg slept on child usage-limit log"
[[ "$(cat "$payg_cfg_seen")" == "$payg_only_conf" ]] ||
  fail "AC-015: payg replaced ICHY_SETUP_CONFIG: $(cat "$payg_cfg_seen")"

# PdM の stderr が一致したときだけは payg でも待つ
IFS=$'\t' read -r pg_slug2 pg_ask2 <<<"$(create_task_ask "$proj_payg" "payg親stderr待機テスト")"
(cd "$proj_payg" && ICHY_DURABLE_RUN_ID="20261224-070001-701" bash "$RQ" create --slug "$pg_slug2" >/dev/null)
pg_usage="$tmpd/pg-usage.sh"
cat >"$pg_usage" <<EOF
#!/usr/bin/env bash
now="\$(cat "$FAKE_CLOCK_FILE")"
printf 'five_hour_utilization=100\nfive_hour_resets_at=%s\nseven_day_utilization=20\nseven_day_resets_at=%s\n' "\$((now + 600))" "\$((now + 100000))"
EOF
chmod +x "$pg_usage"
pg_calls2="$tmpd/pg-calls2"
payg_pi2="$tmpd/payg-pi2.sh"
cat >"$payg_pi2" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$pg_calls2" ]] && n="\$(cat "$pg_calls2")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$pg_calls2"
if [[ "\$n" == "1" ]]; then
  echo "Claude Code API error: You've hit your 5-hour limit" >&2
  exit 1
fi
rm -f "$pg_ask2"
exit 0
EOF
chmod +x "$payg_pi2"

t_pg2_start="$(cat "$FAKE_CLOCK_FILE")"
(
  cd "$proj_payg"
  PATH="$FAKE_BIN:$PATH" ICHY_PI="$payg_pi2" ICHY_SETUP_CONFIG="$payg_only_conf" \
    ICHY_CLAUDE_USAGE="$pg_usage" "$DURABLE" --mode payg --queue "20261224-070001-701" >/dev/null 2>"$tmpd/payg2.err"
) || fail "AC-015 PdM stderr wait failed: $(cat "$tmpd/payg2.err")"
t_pg2_end="$(cat "$FAKE_CLOCK_FILE")"
(( t_pg2_end - t_pg2_start == 660 )) ||
  fail "AC-015: expected 660s wait on PdM stderr limit in payg mode, got $((t_pg2_end - t_pg2_start))s"

# --- AC-017: 生きている pid のロックがあれば exit 7 で pi を起動しない。死んだ pid のロックなら動く ---
proj_lock="$tmpd/proj-lock"
mkdir -p "$proj_lock"
IFS=$'\t' read -r lk_slug lk_ask <<<"$(create_task_ask "$proj_lock" "排他ロックテスト")"
(cd "$proj_lock" && ICHY_DURABLE_RUN_ID="20261224-080000-800" bash "$RQ" create --slug "$lk_slug" >/dev/null)

python3 -c 'import time; time.sleep(120)' &
live_holder=$!
BG_PIDS+=("$live_holder")

lock_dir="$proj_lock/.pistack/tmp/runs/.acquire-runner.lock"
mkdir -p "$lock_dir"
my_host="$(bash -c "source '$CLAIM_SH'; claim_self_host")"
printf 'host=%s\npid=%s\nstarted_at=%s\n' "$my_host" "$live_holder" "$(date +%s)" >"$lock_dir/meta"

rm -f "$NO_CALL_LOG"
set +e
(
  cd "$proj_lock"
  ICHY_PI="$NEVER_PI" "$DURABLE" --mode payg --queue "20261224-080000-800" >/dev/null 2>"$tmpd/lock.err"
)
ec_lock=$?
set -e
[[ "$ec_lock" -eq 7 ]] || fail "AC-017: expected exit 7 when another live runner holds the lock, got $ec_lock"
[[ ! -e "$NO_CALL_LOG" ]] || fail "AC-017: pi must not run when locked"

# ホルダープロセスを殺して死んだ pid のロックにすると、奪って完走する
kill -KILL "$live_holder" 2>/dev/null || true
wait "$live_holder" 2>/dev/null || true

lk_pi="$tmpd/lk-pi.sh"
cat >"$lk_pi" <<EOF
#!/usr/bin/env bash
rm -f "$lk_ask"
exit 0
EOF
chmod +x "$lk_pi"

(
  cd "$proj_lock"
  ICHY_PI="$lk_pi" "$DURABLE" --mode payg --queue "20261224-080000-800" >/dev/null 2>"$tmpd/lock2.err"
) || fail "AC-017: dead-pid lock should be stolen and succeed: $(cat "$tmpd/lock2.err")"
[[ ! -e "$lock_dir" ]] || fail "AC-017: runner lock should be released on exit"
[[ ! -e "$proj_two/.pistack/runs" ]] || fail "AC-001: legacy .pistack/runs must not be created"
if grep -qF 'old .pistack/runs found' "$tmpd/lock2.err"; then
  fail "AC-007: notice must not appear when .pistack/runs does not exist"
fi

# --- 旧 .pistack/runs が残っているときの案内と、そのまま維持されること ---
proj_old="$tmpd/proj-old-runs"
mkdir -p "$proj_old/.pistack/runs/20261220-000000-001"
printf 'legacy-queue\n' >"$proj_old/.pistack/runs/20261220-000000-001/queue"
IFS=$'\t' read -r old_slug old_ask <<<"$(create_task_ask "$proj_old" "旧runs案内テスト")"
(cd "$proj_old" && ICHY_DURABLE_RUN_ID="20261224-090000-900" bash "$RQ" create --slug "$old_slug" >/dev/null)
old_pi="$tmpd/old-pi.sh"
cat >"$old_pi" <<EOF
#!/usr/bin/env bash
rm -f "$old_ask"
exit 0
EOF
chmod +x "$old_pi"
(
  cd "$proj_old"
  ICHY_PI="$old_pi" "$DURABLE" --mode payg --queue "20261224-090000-900" >/dev/null 2>"$tmpd/old.err"
) || fail "old .pistack/runs notice run failed: $(cat "$tmpd/old.err")"
grep -qxF 'ichy-durable: old .pistack/runs found; start ichy-mode once to move it to .pistack/tmp/runs' "$tmpd/old.err" ||
  fail "old .pistack/runs notice missing: $(cat "$tmpd/old.err")"
[[ "$(cat "$proj_old/.pistack/runs/20261220-000000-001/queue")" == "legacy-queue" ]] ||
  fail "old .pistack/runs contents must remain untouched by ichy-durable"

# .pistack/tmp がシンボリックリンクのときは拒否し、リンク先に書かない
proj_sym="$tmpd/proj-tmp-symlink"
sym_target="$tmpd/sym-target"
mkdir -p "$proj_sym/.pistack" "$sym_target"
ln -s "$sym_target" "$proj_sym/.pistack/tmp"
set +e
(
  cd "$proj_sym"
  ICHY_PI="$NEVER_PI" "$DURABLE" --mode payg --queue "20261224-090000-900" >/dev/null 2>"$tmpd/sym.err"
)
ec_sym=$?
set -e
[[ "$ec_sym" -eq 2 ]] || fail ".pistack/tmp symlink should exit 2, got $ec_sym"
[[ ! -e "$sym_target/runs" ]] || fail ".pistack/tmp symlink wrote through link"

echo "test-durable: OK"
