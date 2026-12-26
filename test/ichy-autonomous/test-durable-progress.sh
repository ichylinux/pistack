#!/usr/bin/env bash
# ichy-durable の進捗表示のテスト。stdout のイベント行（既定）、端末での実行中・待機中の状態行、--no-progress、
# stdout が途中で消えたときの走り切り、端末の幅、端末での CPU 時間。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DURABLE="$ROOT/bin/ichy-durable"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
NEW_SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING \
  ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL \
  ICHY_PI ICHY_SETUP_CONFIG ICHY_CLAUDE_USAGE ICHY_DURABLE_RUN_ID \
  ICHY_DURABLE_ATTEMPT ICHY_USAGE_LIMIT_LOG ICHY_COMMIT_MODE ICHY_DURABLE_PROC \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true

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
  echo "test-durable-progress: FAIL: $*" >&2
  exit 1
}

export HOME="$tmpd/home"
export TMPDIR="$tmpd/tmp"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$TMPDIR"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main

# 偽 pi: 題名は prompt の「」の中。FAKE_SLEEP 秒待ってからセッションを消して終わる。
FAKE_PI="$tmpd/fake-pi.sh"
cat >"$FAKE_PI" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
title="${5#*「}"
title="${title%%」*}"
sleep "${FAKE_SLEEP:-0}"
rm -f .pistack/sessions/*-"$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')"-*
exit 0
EOF
chmod +x "$FAKE_PI"

# 偽 pi（題名を全角で書く場合）: 題名が frontmatter に一致するセッションを消して終わる
FAKE_PI_T="$tmpd/fake-pi-title.sh"
cat >"$FAKE_PI_T" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
title="${5#*「}"
title="${title%%」*}"
sleep "${FAKE_SLEEP:-0}"
grep -lxF -- "title: \"$title\"" .pistack/sessions/*.md 2>/dev/null | while IFS= read -r f; do rm -f "$f"; done || true
exit 0
EOF
chmod +x "$FAKE_PI_T"

# 偽 pi: 題名が Alpha の1回目だけ、利用上限ではない理由で落ちる（PI_FIRST が無いときに落ちて印を付ける）
CRASH_ONCE_PI="$tmpd/crash-once-pi.sh"
cat >"$CRASH_ONCE_PI" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ ! -e "$PI_FIRST" ]]; then
  : >"$PI_FIRST"
  exit 1
fi
rm -f .pistack/sessions/*-alpha-*
exit 0
EOF
chmod +x "$CRASH_ONCE_PI"

# 偽 pi: 変更を残して、終わらずに正常終了する（PdM が止まった扱いになり、park される）
PARK_PI="$tmpd/park-pi.sh"
cat >"$PARK_PI" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'changed\n' >file
exit 0
EOF
chmod +x "$PARK_PI"

# STALL 偽 pi: セッションを消さずに終わる（PdM が止まった扱いになる）
STALL_PI="$tmpd/stall-pi.sh"
printf '#!/usr/bin/env bash\nexit 0\n' >"$STALL_PI"
chmod +x "$STALL_PI"

# 仮想時計用の date / sleep スタブ（待機の試験だけ PATH の先頭に置く）。小数の sleep は本物に任せる
FAKE_BIN="$tmpd/fake-bin"
mkdir -p "$FAKE_BIN"
export FAKE_CLOCK_FILE="$tmpd/clock"
cat >"$FAKE_BIN/date" <<'EOF'
#!/usr/bin/env bash
read -r now <"$FAKE_CLOCK_FILE"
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
sec="$1"
if [[ "$sec" == *.* ]]; then
  exec /bin/sleep "$sec"
fi
read -r now <"$FAKE_CLOCK_FILE"
printf '%s\n' $(( now + sec )) >"$FAKE_CLOCK_FILE"
exit 0
EOF
chmod +x "$FAKE_BIN/date" "$FAKE_BIN/sleep"
python3 -c 'import time; print(int(time.time()))' >"$FAKE_CLOCK_FILE"

# 端末を作って ichy-durable を走らせる。窓の桁数を cols にし、close_first 1 なら最初の出力のあと master を閉じる。
# 結果は "rc=<終了コード> cpu=<秒>" を標準出力に出し、端末の出力は out_path に残す
PTY_RUN="$tmpd/pty-run.py"
cat >"$PTY_RUN" <<'PY'
import fcntl
import os
import pty
import struct
import subprocess
import sys
import termios

out_path, cols, close_first, cwd = sys.argv[1], int(sys.argv[2]), sys.argv[3] == "1", sys.argv[4]
cmd = sys.argv[5:]
master, slave = pty.openpty()
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, cols, 0, 0))
p = subprocess.Popen(cmd, cwd=cwd, stdin=slave, stdout=slave, stderr=subprocess.DEVNULL)
os.close(slave)
buf = b""
while True:
    try:
        chunk = os.read(master, 4096)
    except OSError:
        break
    if not chunk:
        break
    buf += chunk
    if close_first:
        break
if close_first:
    os.close(master)
_, status, usage = os.wait4(p.pid, 0)
with open(out_path, "wb") as fh:
    fh.write(buf)
rc = os.WEXITSTATUS(status) if os.WIFEXITED(status) else -1
print("rc=%d cpu=%.3f" % (rc, usage.ru_utime + usage.ru_stime))
PY

make_queue() { # <dir> <title...> ; キューを作って queue の ID を標準出力に出す
  local d="$1" ask slug out qpath
  local -a args=()
  shift
  mkdir -p "$d"
  local t
  for t in "$@"; do
    ask="$(cd "$d" && ASK_DIR='' bash "$NEW_ASK" "$t")"
    sed -i.bak 's/^status: in-progress$/status: ready/' "$ask" && rm -f "$ask.bak"
    slug="$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "$ask")"
    args+=(--slug "$slug")
  done
  out="$(cd "$d" && bash "$RQ" create "${args[@]}")"
  qpath="$(sed -n 's/^queue=//p' <<<"$out")"
  basename "$(dirname "$qpath")"
}

run_plain() { # <dir> <qid> <pi> <out> <err> [追加の引数...] ; 終了コードを標準出力に出す
  local dir="$1" qid="$2" pi="$3" out="$4" err="$5" ec=0
  shift 5
  (cd "$dir" && ICHY_PI="$pi" "$DURABLE" --mode payg --queue "$qid" "$@" >"$out" 2>"$err" </dev/null) || ec=$?
  printf '%s\n' "$ec"
}

# --- 1. 既定: stdout に1イベント1行。端末ではないので制御文字は出ない。runner.log と summary は従来どおり ---
proj1="$tmpd/p1"
qid1="$(make_queue "$proj1" Alpha Beta)"
ec="$(run_plain "$proj1" "$qid1" "$FAKE_PI" "$tmpd/o1" "$tmpd/e1")"
[[ "$ec" == 0 ]] || fail "case 1: exit $ec: $(cat "$tmpd/e1")"
ev="$tmpd/o1"
DUR_RE='([0-9]+h[0-9]{2}m|[0-9]+m[0-9]{2}s|[0-9]+s)'
grep -qE "^\[[0-9]{2}:[0-9]{2}:[0-9]{2} \+$DUR_RE\] queue .*: タスク 2 件（完了 0 件）、モード payg$" "$ev" || fail "case 1: no start line: $(cat "$ev")"
if grep -vqE "^\[[0-9]{2}:[0-9]{2}:[0-9]{2} \+$DUR_RE\] " "$ev"; then
  fail "case 1: a progress line lacks the elapsed suffix: $(cat "$ev")"
fi
grep -qE '\] \[01/02\] 開始: Alpha（試行 1）$' "$ev" || fail "case 1: no start event for Alpha: $(cat "$ev")"
grep -qE '\] \[01/02\] 完了: Alpha$' "$ev" || fail "case 1: no done event for Alpha: $(cat "$ev")"
grep -qE '\] \[02/02\] 完了: Beta$' "$ev" || fail "case 1: no done event for Beta: $(cat "$ev")"
grep -qE "^\[[0-9]{2}:[0-9]{2}:[0-9]{2} \+$DUR_RE\] 終了: 0 all tasks finished$" "$ev" || fail "case 1: no end event: $(cat "$ev")"
grep -qE "^elapsed: $DUR_RE$" "$proj1/.pistack/tmp/runs/$qid1/summary.txt" || fail "case 1: summary lacks elapsed"
if grep -q $'\r' "$ev" || grep -q $'\033' "$ev"; then
  fail "case 1: non-terminal stdout has control characters"
fi
grep -q '^result: 0 ' "$proj1/.pistack/tmp/runs/$qid1/summary.txt" || fail "case 1: summary result is not 0"
[[ "$(grep -c $'\tdone\t' "$proj1/.pistack/tmp/runs/$qid1/runner.log")" == 2 ]] || fail "case 1: runner.log lacks done events"

# --- 2. --no-progress: stdout は空。runner.log と summary は残る ---
proj2="$tmpd/p2"
qid2="$(make_queue "$proj2" Alpha)"
ec="$(run_plain "$proj2" "$qid2" "$FAKE_PI" "$tmpd/o2" "$tmpd/e2" --no-progress)"
[[ "$ec" == 0 ]] || fail "case 2: exit $ec: $(cat "$tmpd/e2")"
[[ ! -s "$tmpd/o2" ]] || fail "case 2: stdout must stay empty: $(cat "$tmpd/o2")"
grep -qF "summary: $proj2/.pistack/tmp/runs/$qid2/summary.txt" "$tmpd/e2" || fail "case 2: stderr lacks the summary path"
[[ "$(grep -c $'\tdone\t' "$proj2/.pistack/tmp/runs/$qid2/runner.log")" == 1 ]] || fail "case 2: runner.log lacks done event"
grep -qE "^elapsed: $DUR_RE$" "$proj2/.pistack/tmp/runs/$qid2/summary.txt" || fail "case 2: summary lacks elapsed"

# --- 3. 止まったタスク: 「止まった」のイベントと exit 1 の終わり ---
proj3="$tmpd/p3"
qid3="$(make_queue "$proj3" Alpha)"
ec="$(run_plain "$proj3" "$qid3" "$STALL_PI" "$tmpd/o3" "$tmpd/e3")"
[[ "$ec" == 1 ]] || fail "case 3: expected exit 1, got $ec: $(cat "$tmpd/e3")"
grep -qE '\] \[01/01\] 止まった: Alpha$' "$tmpd/o3" || fail "case 3: no stop event: $(cat "$tmpd/o3")"
grep -qE '\] 終了: 1 stopped$' "$tmpd/o3" || fail "case 3: no end event: $(cat "$tmpd/o3")"

# --- 4. 端末（pty）: 実行中の状態行が書き換えられ、完了の前に消される。--no-progress では出ない ---
PTY_CHECK="$tmpd/pty-check.py"
cat >"$PTY_CHECK" <<'PY'
import os, pty, re, subprocess, sys

durable, cwd, qid, pi, mode, out_path = sys.argv[1:7]
extra = sys.argv[7:]
master, slave = pty.openpty()
try:
    env = dict(os.environ, ICHY_PI=pi, FAKE_SLEEP="1")
    p = subprocess.Popen([durable, "--mode", "payg", "--queue", qid] + extra,
                         cwd=cwd, env=env, stdin=slave, stdout=slave, stderr=subprocess.DEVNULL)
    os.close(slave)
    slave = None
    buf = b""
    while True:
        try:
            chunk = os.read(master, 4096)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
    rc = p.wait()
finally:
    if slave is not None:
        os.close(slave)
    os.close(master)

with open(out_path, "wb") as fh:
    fh.write(buf)
if rc != 0:
    sys.exit("exit %d" % rc)
if mode == "progress":
    assert "実行中 [01/02] Alpha".encode() in buf, "no status line while Alpha runs"
    assert b"\x1b[K" in buf, "the status line is not redrawn in place"
    done_re = "\r\x1b\\[K\\[\\d{2}:\\d{2}:\\d{2} \\+[0-9]+[hms][0-9]*[ms]?\\] \\[01/02\\] 完了: Alpha"
    assert re.search(done_re.encode("utf-8"), buf), "the status line is not cleared before the done event"
    assert "[02/02] 完了: Beta".encode() in buf, "no done event for Beta"
    assert "終了: 0 all tasks finished".encode() in buf, "no end event"
else:
    assert b"\x1b[K" not in buf, "--no-progress must not redraw the status line"
    assert "実行中".encode() not in buf, "--no-progress must not show the status line"
    assert len(buf) == 0, "--no-progress must print nothing to the terminal"
PY

proj4="$tmpd/p4"
qid4="$(make_queue "$proj4" Alpha Beta)"
python3 "$PTY_CHECK" "$DURABLE" "$proj4" "$qid4" "$FAKE_PI" progress "$tmpd/pty4.out" ||
  fail "case 4: terminal progress: $(cat "$tmpd/pty4.out" 2>/dev/null || true)"

proj5="$tmpd/p5"
qid5="$(make_queue "$proj5" Alpha)"
python3 "$PTY_CHECK" "$DURABLE" "$proj5" "$qid5" "$FAKE_PI" quiet "$tmpd/pty5.out" --no-progress ||
  fail "case 5: --no-progress on a terminal: $(cat "$tmpd/pty5.out" 2>/dev/null || true)"
grep -q '^result: 0 ' "$proj5/.pistack/tmp/runs/$qid5/summary.txt" || fail "case 5: summary result is not 0"

# --- 6. stdout の読み手が先に消えても（| head -n1）、ランナーは止まらず全タスクを終える（R-001） ---
proj6="$tmpd/p6"
qid6="$(make_queue "$proj6" Alpha Beta)"
(cd "$proj6" && ICHY_PI="$FAKE_PI" "$DURABLE" --mode payg --queue "$qid6" 2>"$tmpd/e6" </dev/null | head -n1 >"$tmpd/o6") ||
  fail "case 6: the runner stopped when stdout closed: $(cat "$tmpd/e6")"
grep -q '^result: 0 ' "$proj6/.pistack/tmp/runs/$qid6/summary.txt" || fail "case 6: summary result is not 0"
[[ "$(grep -c $'\tdone\t' "$proj6/.pistack/tmp/runs/$qid6/runner.log")" == 2 ]] || fail "case 6: not all tasks are done"

# --- 7. 端末の master を途中で閉じても、ランナーは止まらず全タスクを終える（R-001） ---
proj7="$tmpd/p7"
qid7="$(make_queue "$proj7" Alpha Beta)"
res7="$(ICHY_PI="$FAKE_PI" python3 "$PTY_RUN" "$tmpd/pty7.out" 80 1 "$proj7" "$DURABLE" --mode payg --queue "$qid7")"
[[ "$res7" == "rc=0 "* ]] || fail "case 7: the runner stopped when the terminal closed: $res7"
grep -q '^result: 0 ' "$proj7/.pistack/tmp/runs/$qid7/summary.txt" || fail "case 7: summary result is not 0"
[[ "$(grep -c $'\tdone\t' "$proj7/.pistack/tmp/runs/$qid7/runner.log")" == 2 ]] || fail "case 7: not all tasks are done"

# --- 8. 端末の幅が狭いとき、全角の長い題名でも状態行は幅未満に収まる（R-002） ---
proj8="$tmpd/p8"
long_title="全角の長い題名を端末の幅で切るテストの題名です"
qid8="$(make_queue "$proj8" "$long_title")"
res8="$(ICHY_PI="$FAKE_PI_T" FAKE_SLEEP=1 python3 "$PTY_RUN" "$tmpd/pty8.out" 60 0 "$proj8" "$DURABLE" --mode payg --queue "$qid8")"
[[ "$res8" == "rc=0 "* ]] || fail "case 8: terminal run: $res8"
python3 - "$tmpd/pty8.out" <<'PY' || fail "case 8: the status line does not fit in 60 columns"
import sys
import unicodedata

def width(s):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)

text = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
pieces = [p.replace("\x1b[K", "").split("\n")[0] for p in text.split("\r")]
status = [p for p in pieces if "| 経過" in p and "実行中" in p]
if not status:
    sys.exit("no status line")
if not any("全角の長い題名" in p for p in status):
    sys.exit("the title is not shown in the status line")
for p in status:
    if width(p) >= 60:
        sys.exit("status line is %d columns: %s" % (width(p), p))
PY

# --- 9. 端末での CPU 時間は、--no-progress と同じくらい（R-003）。待つのに python を起動し続けない ---
cpu_run() { # <flags> ; 4秒の実行の CPU 時間を標準出力に出す
  local proj qid res
  proj="$tmpd/cpu-$RANDOM"
  qid="$(make_queue "$proj" Alpha)"
  res="$(ICHY_PI="$FAKE_PI" FAKE_SLEEP=4 python3 "$PTY_RUN" "$tmpd/cpu.out" 80 0 "$proj" "$DURABLE" --mode payg --queue "$qid" $1)"
  [[ "$res" == "rc=0 "* ]] || fail "case 9: $res"
  printf '%s\n' "${res##*cpu=}"
}
cpu_on="$(cpu_run "")"
cpu_off="$(cpu_run "--no-progress")"
python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) - float(sys.argv[2]) < 0.3 else 1)' "$cpu_on" "$cpu_off" ||
  fail "case 9: terminal run used $cpu_on s of CPU, --no-progress $cpu_off s"

# --- 10. 1回目が落ちると30秒待ってから2回目を走らせる（仮想時計）。待機の行と、状態行の「待機中」とその消去（R-005） ---
proj10="$tmpd/p10"
qid10="$(make_queue "$proj10" Alpha)"
(cd "$proj10" && PATH="$FAKE_BIN:$PATH" PI_FIRST="$tmpd/first10" ICHY_PI="$CRASH_ONCE_PI" \
  "$DURABLE" --mode payg --queue "$qid10" >"$tmpd/o10" 2>"$tmpd/e10" </dev/null) ||
  fail "case 10: $(cat "$tmpd/e10")"
grep -qE '\] \[01/01\] 待機: Alpha（crash exit=1）、[0-9]{2}:[0-9]{2} に再開$' "$tmpd/o10" || fail "case 10: no wait event: $(cat "$tmpd/o10")"
grep -qE '\] \[01/01\] (開始|再開): Alpha（試行 2）$' "$tmpd/o10" || fail "case 10: no event for the second attempt: $(cat "$tmpd/o10")"
grep -qE '^\[[0-9]{2}:[0-9]{2}:[0-9]{2} \+30s\] \[01/01\] (開始|再開): Alpha（試行 2）$' "$tmpd/o10" || fail "case 10: the second attempt lacks +30s: $(cat "$tmpd/o10")"
grep -qE '^\[[0-9]{2}:[0-9]{2}:[0-9]{2} \+30s\] 終了: 0 all tasks finished$' "$tmpd/o10" || fail "case 10: the end line lacks +30s: $(cat "$tmpd/o10")"
grep -q '^result: 0 ' "$proj10/.pistack/tmp/runs/$qid10/summary.txt" || fail "case 10: summary result is not 0"
grep -q '^elapsed: 30s$' "$proj10/.pistack/tmp/runs/$qid10/summary.txt" || fail "case 10: summary elapsed is not 30s"

# --- 11. 同じ待機を端末で: 状態行「待機中」が出て、2回目の前に消される（R-005） ---
proj11="$tmpd/p11"
qid11="$(make_queue "$proj11" Alpha)"
res11="$(PATH="$FAKE_BIN:$PATH" PI_FIRST="$tmpd/first11" ICHY_PI="$CRASH_ONCE_PI" \
  python3 "$PTY_RUN" "$tmpd/pty11.out" 80 0 "$proj11" "$DURABLE" --mode payg --queue "$qid11")"
[[ "$res11" == "rc=0 "* ]] || fail "case 11: terminal run: $res11"
python3 - "$tmpd/pty11.out" <<'PY' || fail "case 11: the waiting status line is wrong: $(cat "$tmpd/pty11.out")"
import re
import sys

text = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
if not re.search(r"待機中 \[01/01\] Alpha（\d\d:\d\d 再開）", text):
    sys.exit("no waiting status line")
if not re.search(r"待機中 \[01/01\] Alpha[^\r\n]*\r\x1b\[K\[\d\d:\d\d:\d\d \+[0-9]+[hms][0-9]*[ms]?\] \[01/01\] (開始|再開): Alpha（試行 2）", text):
    sys.exit("the waiting line is not cleared before the second attempt")
PY

# --- 12. 退避して次へ進んだときと、後のフェーズを保留にしたときの行（R-005） ---
proj12="$tmpd/p12"
mkdir -p "$proj12/.pistack/adr" "$proj12/.pistack/sessions"
(
  cd "$proj12"
  git init -q
  printf 'one\ntwo\nthree\n' >file
  printf 'adr 1\n' >.pistack/adr/0001.md
  printf '/.pistack/tmp/\n' >.gitignore
  git add .
  git add -f .pistack
  git commit -qm init
)
set_phase() { # <ASK> <n/総数> <題名...>
  local ask="$1" phase="$2"
  shift 2
  {
    awk '/^## 前提/ { print; exit } { print }' "$ask"
    printf '\n- フェーズ: %s\n' "$phase"
    printf '  - %s\n' "$@"
    printf '\n'
    awk '/^## 質問と回答/ { f = 1 } f' "$ask"
  } >"$ask.new"
  mv "$ask.new" "$ask"
}
qid12="$(make_queue "$proj12" "フェーズ1 土台" "フェーズ2 上物")"
set_phase "$(ls "$proj12"/.pistack/sessions/*フェーズ1-土台-*)" 1/2 "フェーズ1 土台" "フェーズ2 上物"
set_phase "$(ls "$proj12"/.pistack/sessions/*フェーズ2-上物-*)" 2/2 "フェーズ1 土台" "フェーズ2 上物"
ec12=0
(cd "$proj12" && ICHY_PI="$PARK_PI" "$DURABLE" --mode payg --queue "$qid12" --on-question park \
  >"$tmpd/o12" 2>"$tmpd/e12" </dev/null) || ec12=$?
[[ "$ec12" == 8 ]] || fail "case 12: exit $ec12, expected 8: $(cat "$tmpd/e12")"
grep -qE '\] \[01/02\] 止まったので退避して次へ: フェーズ1 土台$' "$tmpd/o12" || fail "case 12: no park event: $(cat "$tmpd/o12")"
grep -qE '\] \[02/02\] 待機: フェーズ2 上物（フェーズ .+ の完了を待つ）$' "$tmpd/o12" || fail "case 12: no hold event: $(cat "$tmpd/o12")"
grep -qE '\] 終了: 8 parked tasks remain$' "$tmpd/o12" || fail "case 12: no end event: $(cat "$tmpd/o12")"

# --- 13. LC_ALL=C の端末で、全角の長い題名を切っても、ランナーは止まらず完了する（R-001） ---
proj13="$tmpd/p13"
qid13="$(make_queue "$proj13" "$long_title")"
res13="$(LC_ALL=C LANG=C ICHY_PI="$FAKE_PI_T" FAKE_SLEEP=1 python3 "$PTY_RUN" "$tmpd/pty13.out" 60 0 "$proj13" "$DURABLE" --mode payg --queue "$qid13")"
[[ "$res13" == "rc=0 "* ]] || fail "case 13: the runner stopped under LC_ALL=C: $res13 $(cat "$tmpd/pty13.out")"
grep -q '^result: 0 ' "$proj13/.pistack/tmp/runs/$qid13/summary.txt" || fail "case 13: summary result is not 0"
[[ "$(grep -c $'\tdone\t' "$proj13/.pistack/tmp/runs/$qid13/runner.log")" == 1 ]] || fail "case 13: the task is not done"
grep -q '実行中' "$tmpd/pty13.out" || fail "case 13: no status line under LC_ALL=C"

# --- 14. ヘルプと冒頭コメントに --no-progress がある ---
help_out="$("$DURABLE" --help)"
[[ "$help_out" == *"--no-progress"* ]] || fail "--help lacks --no-progress"
grep -qE '^#.*--no-progress' "$DURABLE" || fail "the header lacks --no-progress"

echo "test-durable-progress: OK"
