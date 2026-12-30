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
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE TMUX STY || true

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
# bash 自身のエラーは「<スクリプトのパス>: 」で始まる（続く行番号と文言はロケールで変わる）
if grep -qF "$DURABLE: " "$tmpd/e1"; then
  fail "case 1: stderr has a shell error: $(cat "$tmpd/e1")"
fi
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
if grep -q '工程:' "$ev"; then
  fail "case 1: stage lines appeared without any state files: $(cat "$ev")"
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
import re
import sys
import unicodedata

def width(s):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)

text = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
pieces = [re.sub(r"\x1b\]0;[^\x07]*\x07|\x1b\[2[23]t", "", p)
          .replace("\x1b[K", "").split("\n")[0] for p in text.split("\r")]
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

# --- 15. 状態ファイル（PdM の baseline とサブエージェントの title state）から工程とモデルを出す ---
STAGE_PI="$tmpd/stage-pi.sh"
cat >"$STAGE_PI" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
title="${5#*「}"
title="${title%%」*}"
log_lines() {
  local f
  f="$(ls .pistack/tmp/runs/*/runner.log 2>/dev/null | head -n1 || true)"
  if [[ -n "$f" && -f "$f" ]]; then
    awk 'END { print NR }' "$f"
  else
    printf '0\n'
  fi
}
wait_stage() { # <from line> <stage> ; bounded wait for a new stage event in runner.log
  local from="$1" stage="$2" deadline=$(( SECONDS + 10 )) f line
  while (( SECONDS < deadline )); do
    f="$(ls .pistack/tmp/runs/*/runner.log 2>/dev/null | head -n1 || true)"
    if [[ -n "$f" && -f "$f" ]]; then
      line="$(awk -v from="$from" -v st="$stage" 'BEGIN { FS = "\t" } NR > from && $2 == "stage" { n = split($3, a, " "); for (i = 1; i <= n; i++) if (a[i] == "stage=" st) { print NR; exit } }' "$f")"
      if [[ -n "$line" ]]; then
        LAST_STAGE_LINE="$line"
        return 0
      fi
    fi
    sleep 0.05
  done
  LAST_STAGE_LINE="$from"
  return 0
}
wait_summary_stage() { # <stage> <model> ; bounded wait for the running summary line
  local stage="$1" model="$2" deadline=$(( SECONDS + 10 )) f needle
  needle="  stage: $stage${model:+ $model}"
  while (( SECONDS < deadline )); do
    for f in .pistack/tmp/runs/*/summary.txt; do
      [[ -f "$f" ]] || continue
      if grep -qF -- "$needle" "$f"; then
        return 0
      fi
    done
    sleep 0.05
  done
  return 0
}
stage_name_of() {
  case "$1" in
    ichy-execute) printf 'execute' ;;
    ichy-review) printf 'review' ;;
    ichy-fix) printf 'fix' ;;
    ichy-retrospective) printf 'retro' ;;
    ichy-cleanup) printf 'cleanup' ;;
    *) printf '%s' "$1" ;;
  esac
}
if [[ -n "${STAGE_ENV_LOG:-}" ]]; then
  printf '%s\t%s\n' "${ICHY_MODE_TITLE_STATE:-}" "${ICHY_MODE_PDM_BASELINE_FILE:-}" >>"$STAGE_ENV_LOG"
fi
# 状態ファイルは別名で書いてから mv する。直接書くと、runner が書きかけを読んでモデルの無い工程を記録し、
# モデル付きの状態行が出ないまま次の工程へ進むことがある。
state_tmp="${ICHY_MODE_PDM_BASELINE_FILE}.tmp"
if [[ "${STAGE_WRITE_BASELINE:-1}" == "1" ]]; then
  printf 'baseline=%s\neffort=%s\n' "${STAGE_BASELINE:-anthropic/pdm-1}" "${STAGE_EFFORT-high}" >"$state_tmp"
  mv -f "$state_tmp" "$ICHY_MODE_PDM_BASELINE_FILE"
fi
wait_stage 0 PdM
from_line="$LAST_STAGE_LINE"
if [[ -n "${STAGE_SKILL:-}" ]]; then
  tpath="${ICHY_MODE_TITLE_STATE}"
  if [[ "${STAGE_TITLE_SUFFIX:-0}" == "1" ]]; then tpath="${tpath}-run1"; fi
  expires="${STAGE_EXPIRES:-$(( $(date +%s) + 3600 ))}"
  printf '%s\n%s\n%s\n' "$STAGE_SKILL" "${STAGE_LABEL:-}" "$expires" >"$state_tmp"
  mv -f "$state_tmp" "$tpath"
  now="$(date +%s)"
  if [[ "$expires" =~ ^[0-9]+$ ]] && (( expires <= now )); then
    # Expired on purpose: keep the file long enough for at least one poll, then remove it.
    sleep "${STAGE_STAGE_SLEEP:-0.5}"
  else
    stage_name="$(stage_name_of "$STAGE_SKILL")"
    wait_stage "$from_line" "$stage_name"
    from_line="$LAST_STAGE_LINE"
    if [[ -n "${STAGE_SUMMARY_SNAPSHOT:-}" ]]; then
      wait_summary_stage "$stage_name" "${STAGE_LABEL:-}"
      cp .pistack/tmp/runs/*/summary.txt "$STAGE_SUMMARY_SNAPSHOT"
    fi
  fi
  if [[ "${STAGE_KEEP_TITLE:-0}" != "1" ]]; then rm -f "$tpath"; fi
  wait_stage "$from_line" PdM
  sleep "${STAGE_AFTER_SLEEP:-0.25}"
fi
if [[ "${STAGE_TITLE_BY_FRONTMATTER:-0}" == "1" ]]; then
  grep -lxF -- "title: \"$title\"" .pistack/sessions/*.md 2>/dev/null | while IFS= read -r f; do rm -f "$f"; done || true
else
  rm -f .pistack/sessions/*-"$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')"-*
fi
exit 0
EOF
chmod +x "$STAGE_PI"

proj15="$tmpd/p15"
qid15="$(make_queue "$proj15" Alpha)"
proj15p="$(cd -P "$proj15" && pwd -P)"
envlog15="$tmpd/env15"
snap15="$tmpd/summary15.during"
(
  cd "$proj15"
  STAGE_ENV_LOG="$envlog15" STAGE_SUMMARY_SNAPSHOT="$snap15" STAGE_TITLE_SUFFIX=1 \
    STAGE_SKILL=ichy-execute STAGE_LABEL="anthropic/exec-1 high" \
    ICHY_PI="$STAGE_PI" "$DURABLE" --mode payg --queue "$qid15" >"$tmpd/o15" 2>"$tmpd/e15" </dev/null
) || fail "case 15: exit $?: $(cat "$tmpd/e15")"
grep -qE '\] \[01/01\] 工程: Alpha PdM anthropic/pdm-1 high$' "$tmpd/o15" || fail "case 15: no PdM event: $(cat "$tmpd/o15")"
grep -qE '\] \[01/01\] 工程: Alpha execute anthropic/exec-1 high$' "$tmpd/o15" || fail "case 15: no execute event: $(cat "$tmpd/o15")"
[[ "$(grep -cF '工程: Alpha PdM anthropic/pdm-1 high' "$tmpd/o15")" == 2 ]] || fail "case 15: PdM event count is not 2: $(cat "$tmpd/o15")"
[[ "$(grep -cF '工程: Alpha execute anthropic/exec-1 high' "$tmpd/o15")" == 1 ]] || fail "case 15: execute event count is not 1: $(cat "$tmpd/o15")"
line_pdm1="$(grep -nF '工程: Alpha PdM anthropic/pdm-1 high' "$tmpd/o15" | head -n1 | cut -d: -f1)"
line_ex="$(grep -nF '工程: Alpha execute anthropic/exec-1 high' "$tmpd/o15" | head -n1 | cut -d: -f1)"
line_pdm2="$(grep -nF '工程: Alpha PdM anthropic/pdm-1 high' "$tmpd/o15" | tail -n1 | cut -d: -f1)"
(( line_pdm1 < line_ex && line_ex < line_pdm2 )) || fail "case 15: stage events are out of order: $(cat "$tmpd/o15")"
log15="$proj15/.pistack/tmp/runs/$qid15/runner.log"
grep -qF $'\tstage\tslug=alpha attempt='"$qid15"'-01-1 stage=PdM model=anthropic/pdm-1 high' "$log15" || fail "case 15: runner.log lacks PdM stage: $(cat "$log15")"
grep -qF $'\tstage\tslug=alpha attempt='"$qid15"'-01-1 stage=execute model=anthropic/exec-1 high' "$log15" || fail "case 15: runner.log lacks execute stage: $(cat "$log15")"
sum15="$proj15/.pistack/tmp/runs/$qid15/summary.txt"
grep -qF '  stage: PdM anthropic/pdm-1 high' "$sum15" || fail "case 15: summary lacks PdM stage: $(cat "$sum15")"
grep -qF '  stage: execute anthropic/exec-1 high' "$sum15" || fail "case 15: summary lacks execute stage: $(cat "$sum15")"
[[ "$(grep -cF '  stage: PdM anthropic/pdm-1 high' "$sum15")" == 2 ]] || fail "case 15: summary PdM stage count is not 2: $(cat "$sum15")"
grep -qF '  stage: execute anthropic/exec-1 high' "$snap15" || fail "case 15: running summary lacks execute stage: $(cat "$snap15")"
IFS=$'\t' read -r tpath15 bpath15 <"$envlog15" || fail "case 15: env log is empty"
[[ "$tpath15" == "$proj15p/.pistack/tmp/runs/$qid15/stages/$qid15-01-1/title" ]] || fail "case 15: ICHY_MODE_TITLE_STATE=$tpath15"
[[ "$bpath15" == "$proj15p/.pistack/tmp/runs/$qid15/stages/$qid15-01-1/pdm-baseline" ]] || fail "case 15: ICHY_MODE_PDM_BASELINE_FILE=$bpath15"
[[ "$(stat -c '%a' "$(dirname "$tpath15")")" == 700 ]] || fail "case 15: stages dir mode is not 700"

# --- 16. --no-progress でも runner.log と summary に工程とモデルの履歴が残る ---
proj16="$tmpd/p16"
qid16="$(make_queue "$proj16" Alpha)"
(
  cd "$proj16"
  STAGE_SKILL=ichy-execute STAGE_LABEL="anthropic/exec-1 high" \
    ICHY_PI="$STAGE_PI" "$DURABLE" --mode payg --queue "$qid16" --no-progress >"$tmpd/o16" 2>"$tmpd/e16" </dev/null
) || fail "case 16: exit $?: $(cat "$tmpd/e16")"
[[ ! -s "$tmpd/o16" ]] || fail "case 16: stdout must stay empty: $(cat "$tmpd/o16")"
grep -qF $'\tstage\tslug=alpha attempt='"$qid16"'-01-1 stage=execute model=anthropic/exec-1 high' "$proj16/.pistack/tmp/runs/$qid16/runner.log" || fail "case 16: runner.log lacks stage"
grep -qF '  stage: execute anthropic/exec-1 high' "$proj16/.pistack/tmp/runs/$qid16/summary.txt" || fail "case 16: summary lacks stage"

# --- 17. inherit、baseline=none、期限切れの状態ファイル ---
proj17="$tmpd/p17"
qid17="$(make_queue "$proj17" Alpha)"
(
  cd "$proj17"
  STAGE_BASELINE=none STAGE_EFFORT="" STAGE_SKILL=ichy-review STAGE_LABEL=inherit \
    ICHY_PI="$STAGE_PI" "$DURABLE" --mode payg --queue "$qid17" >"$tmpd/o17" 2>"$tmpd/e17" </dev/null
) || fail "case 17: exit $?: $(cat "$tmpd/e17")"
grep -qE '\] \[01/01\] 工程: Alpha PdM$' "$tmpd/o17" || fail "case 17: no PdM-only event: $(cat "$tmpd/o17")"
grep -qE '\] \[01/01\] 工程: Alpha review inherit$' "$tmpd/o17" || fail "case 17: no inherit event: $(cat "$tmpd/o17")"
grep -qF '  stage: PdM' "$proj17/.pistack/tmp/runs/$qid17/summary.txt" || fail "case 17: summary lacks PdM-only stage"
grep -qF '  stage: review inherit' "$proj17/.pistack/tmp/runs/$qid17/summary.txt" || fail "case 17: summary lacks inherit stage"

proj17b="$tmpd/p17b"
qid17b="$(make_queue "$proj17b" Alpha)"
(
  cd "$proj17b"
  STAGE_SKILL=ichy-review STAGE_LABEL=inherit STAGE_EXPIRES=1 \
    ICHY_PI="$STAGE_PI" "$DURABLE" --mode payg --queue "$qid17b" >"$tmpd/o17b" 2>"$tmpd/e17b" </dev/null
) || fail "case 17b: exit $?: $(cat "$tmpd/e17b")"
if grep -qF '工程: Alpha review inherit' "$tmpd/o17b"; then
  fail "case 17b: expired title state was used: $(cat "$tmpd/o17b")"
fi
if grep -qF $'\tstage\t'"slug=alpha" "$proj17b/.pistack/tmp/runs/$qid17b/runner.log" && grep -qF 'stage=review' "$proj17b/.pistack/tmp/runs/$qid17b/runner.log"; then
  fail "case 17b: runner.log used the expired title state"
fi

# --- 18. 制御文字を落とす。幅60桁の端末でモデル付きの状態行が幅未満に収まる ---
proj18="$tmpd/p18"
qid18="$(make_queue "$proj18" Alpha)"
(
  cd "$proj18"
  STAGE_SKILL=ichy-execute STAGE_LABEL=$'anthropic/c\033[31mtrl high' \
    ICHY_PI="$STAGE_PI" "$DURABLE" --mode payg --queue "$qid18" >"$tmpd/o18" 2>"$tmpd/e18" </dev/null
) || fail "case 18: exit $?: $(cat "$tmpd/e18")"
grep -qF '工程: Alpha execute anthropic/c[31mtrl high' "$tmpd/o18" || fail "case 18: control character was not stripped: $(cat "$tmpd/o18")"
if grep -q $'\033' "$tmpd/o18" || grep -q $'\033' "$proj18/.pistack/tmp/runs/$qid18/summary.txt" || grep -q $'\033' "$proj18/.pistack/tmp/runs/$qid18/runner.log"; then
  fail "case 18: a control character is left in the output"
fi

proj18b="$tmpd/p18b"
qid18b="$(make_queue "$proj18b" "$long_title")"
res18b="$(STAGE_TITLE_BY_FRONTMATTER=1 STAGE_SKILL=ichy-execute STAGE_LABEL="anthropic/exec-1 high" \
  ICHY_PI="$STAGE_PI" python3 "$PTY_RUN" "$tmpd/pty18b.out" 60 0 "$proj18b" "$DURABLE" --mode payg --queue "$qid18b")"
[[ "$res18b" == "rc=0 "* ]] || fail "case 18b: terminal run: $res18b"
python3 - "$tmpd/pty18b.out" <<'PY' || fail "case 18b: the status line with the model does not fit in 60 columns"
import re
import sys
import unicodedata

def width(s):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)

text = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
pieces = [re.sub(r"\x1b\]0;[^\x07]*\x07|\x1b\[2[23]t", "", p)
          .replace("\x1b[K", "").split("\n")[0] for p in text.split("\r")]
status = [p for p in pieces if "| 経過" in p and "実行中" in p]
if not status:
    sys.exit("no status line")
if not any("全角の" in p for p in status):
    sys.exit("the title prefix is not shown in the status line")
for p in status:
    if width(p) >= 60:
        sys.exit("status line is %d columns: %s" % (width(p), p))
PY

# --- 19. 端末の状態行が PdM → execute → PdM とモデル付きで切り替わる ---
proj19="$tmpd/p19"
qid19="$(make_queue "$proj19" Alpha)"
res19="$(STAGE_SKILL=ichy-execute STAGE_LABEL="anthropic/exec-1 high" STAGE_AFTER_SLEEP=0.7 \
  ICHY_PI="$STAGE_PI" python3 "$PTY_RUN" "$tmpd/pty19.out" 100 0 "$proj19" "$DURABLE" --mode payg --queue "$qid19")"
[[ "$res19" == "rc=0 "* ]] || fail "case 19: terminal run: $res19"
python3 - "$tmpd/pty19.out" <<'PY' || fail "case 19: the status line does not show PdM / execute / PdM with models"
import re
import sys

text = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
seq = []
for m in re.findall(r"実行中 \[01/01\] Alpha[^\r\n]*", text):
    if "PdM anthropic/pdm-1 high" in m:
        label = "PdM"
    elif "execute anthropic/exec-1 high" in m:
        label = "execute"
    else:
        continue
    if not seq or seq[-1] != label:
        seq.append(label)
if seq[:3] != ["PdM", "execute", "PdM"]:
    sys.exit("unexpected status sequence: %r" % (seq,))
PY

# --- 20. 経過 10m00s / 10h00m でも状態行が端末の幅未満に収まる（R-003） ---
width_check="$tmpd/status-width-check.sh"
cat >"$width_check" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "$1"
cols="$2"
seconds="$3"
PROGRESS_STATUS_PREFIX="実行中 [01/01] "
PROGRESS_STATUS_TITLE="全角の長い題名を端末の幅で切るテストの題名です"
PROGRESS_STATUS_SUFFIX="（試行 1） execute anthropic/claude-sonnet-4 high"
PROGRESS_STATUS_COLS="$cols"
progress_build_status_text
fmt_duration "$seconds"
line="$PROGRESS_STATUS_TEXT | 経過 $DUR_TEXT"
python3 - "$line" "$cols" <<'PY'
import sys
import unicodedata

def width(s):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)

w = width(sys.argv[1])
if w >= int(sys.argv[2]):
    sys.exit("status line is %d columns for cols=%s: %s" % (w, sys.argv[2], sys.argv[1]))
PY
EOF
chmod +x "$width_check"
for sec in 600 36000; do
  for cols in 60 80; do
    ICHY_DURABLE_SOURCE_ONLY=1 bash "$width_check" "$DURABLE" "$cols" "$sec" ||
      fail "case 20: status line must stay under $cols columns at ${sec}s"
  done
done

# --- 21. PdM の baseline の制御文字を落とす（R-004） ---
proj21="$tmpd/p21"
qid21="$(make_queue "$proj21" Alpha)"
(
  cd "$proj21"
  STAGE_BASELINE=$'anthropic/p\033[31m\t1\r' STAGE_EFFORT=$'hi\tgh\r' \
    ICHY_PI="$STAGE_PI" "$DURABLE" --mode payg --queue "$qid21" >"$tmpd/o21" 2>"$tmpd/e21" </dev/null
) || fail "case 21: exit $?: $(cat "$tmpd/e21")"
grep -qF '工程: Alpha PdM anthropic/p[31m1 high' "$tmpd/o21" || fail "case 21: baseline control characters were not stripped: $(cat "$tmpd/o21")"
if grep -q $'\033' "$tmpd/o21" || grep -q $'\r' "$tmpd/o21" || grep -q $'\t' "$tmpd/o21"; then
  fail "case 21: a control character is left in the stdout"
fi
grep -qF '  stage: PdM anthropic/p[31m1 high' "$proj21/.pistack/tmp/runs/$qid21/summary.txt" || fail "case 21: summary lacks the sanitized baseline"
python3 - "$proj21/.pistack/tmp/runs/$qid21/runner.log" <<'PY'
import sys
for line in open(sys.argv[1], encoding="utf-8"):
    if line.rstrip("\n").count("\t") != 2:
        sys.exit("runner.log line has extra tabs: %r" % line)
    if "\x1b" in line or "\r" in line:
        sys.exit("runner.log keeps a control character: %r" % line)
    if "\tstage\tslug=alpha attempt=" in line and "anthropic/p[31m1 high" not in line:
        sys.exit("runner.log lacks the sanitized baseline: %r" % line)
PY
if grep -qiE '^en_US\.utf-?8$' <<<"$(locale -a 2>/dev/null)"; then
  san_out="$(LC_ALL=en_US.UTF-8 ICHY_DURABLE_SOURCE_ONLY=1 bash -c 'source "$1"; stage_sanitize "$(printf "a\tb\rc\nd\033e\177f")"; printf "%s" "$REPLY"' _ "$DURABLE")"
  [[ "$san_out" == abcdef ]] || fail "case 21: control characters were not stripped under en_US.UTF-8: $(printf '%q' "$san_out")"
fi

# --- 22. dispatch.sh spec が書いた状態ファイルから工程 spec を出す（R-001） ---
DISPATCH="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
DISPATCH_CHILD="$tmpd/dispatch-spec-child.sh"
cat >"$DISPATCH_CHILD" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for _ in $(seq 1 200); do
  for f in .pistack/tmp/runs/*/runner.log; do
    [[ -f "$f" ]] || continue
    if awk 'BEGIN { FS = "\t" } $2 == "stage" { n = split($3, a, " "); for (i = 1; i <= n; i++) if (a[i] == "stage=spec") found = 1 } END { exit !found }' "$f"; then
      exit 0
    fi
  done
  sleep 0.05
done
exit 0
EOF
chmod +x "$DISPATCH_CHILD"
DISPATCH_PI="$tmpd/dispatch-spec-pi.sh"
cat >"$DISPATCH_PI" <<EOF
#!/usr/bin/env bash
set -euo pipefail
title="\${5#*「}"
title="\${title%%」*}"
ICHY_PI="$DISPATCH_CHILD" ICHY_MODE_PROVIDER=anthropic ICHY_MODE_MODEL=spec-1 \\
  bash "$DISPATCH" spec --task "write spec" --title "\$title" --cwd "\$PWD" --timeout 30 >/dev/null 2>&1 || true
rm -f .pistack/sessions/*-"\$(printf '%s' "\$title" | tr '[:upper:]' '[:lower:]')"-*
exit 0
EOF
chmod +x "$DISPATCH_PI"
proj22="$tmpd/p22"
qid22="$(make_queue "$proj22" Alpha)"
(
  cd "$proj22"
  ICHY_PI="$DISPATCH_PI" "$DURABLE" --mode payg --queue "$qid22" >"$tmpd/o22" 2>"$tmpd/e22" </dev/null
) || fail "case 22: exit $?: $(cat "$tmpd/e22")"
grep -qE '\] \[01/01\] 工程: Alpha spec anthropic/spec-1$' "$tmpd/o22" || fail "case 22: dispatch.sh spec was not shown as spec: $(cat "$tmpd/o22")"
grep -qF '  stage: spec anthropic/spec-1' "$proj22/.pistack/tmp/runs/$qid22/summary.txt" || fail "case 22: summary lacks the spec stage"
grep -qF $'\tstage\tslug=alpha attempt='"$qid22"'-01-1 stage=spec model=anthropic/spec-1' "$proj22/.pistack/tmp/runs/$qid22/runner.log" || fail "case 22: runner.log lacks the spec stage"


# --- 23. 端末タイトル: 実行中・工程変化・待機中・終了で元に戻す・死んだ記録の復旧・制御文字・tmux 包み ---
TITLE_CHECK="$tmpd/title-check.py"
cat >"$TITLE_CHECK" <<'PY'
import fcntl
import os
import pty
import re
import select
import signal
import stat
import struct
import subprocess
import sys
import termios
import time

scenario = sys.argv[1]
out_path = sys.argv[2]
durable, cwd, qid, pi = sys.argv[3:7]
extra_args = sys.argv[7:]
PUSH, POP = "\x1b[22t", "\x1b[23t"

def stats_term(path):
    st = os.stat(path)
    return st.st_dev, st.st_ino

def parse_titles(text):
    title = "shell"
    stack = []
    ops = []
    for m in re.finditer(r"\x1b\]0;([^\x07]*)\x07|\x1b\[2([23])t", text):
        if m.group(1) is not None:
            title = m.group(1)
            ops.append(("title", title))
        else:
            op = "PUSH" if m.group(2) == "2" else "POP"
            ops.append((op,))
            if op == "PUSH":
                stack.append(title)
            elif stack:
                title = stack.pop()
    return title, stack, ops

def wrapped_tmux_payloads(raw):
    out = b""
    i = 0
    while i < len(raw):
        start = raw.find(b"\x1bPtmux;", i)
        if start == -1:
            break
        end = raw.find(b"\x1b\\", start + 7)
        if end == -1:
            break
        out += raw[start + 7:end].replace(b"\x1b\x1b", b"\x1b")
        i = end + 2
    return out

def wrapped_dcs_payloads(raw):
    out = b""
    i = 0
    while i < len(raw):
        start = raw.find(b"\x1bP", i)
        if start == -1:
            break
        if raw.startswith(b"\x1bPtmux;", start):
            end = raw.find(b"\x1b\\", start + 7)
            if end == -1:
                break
            out += raw[start + 7:end].replace(b"\x1b\x1b", b"\x1b")
            i = end + 2
            continue
        end = raw.find(b"\x1b\\", start + 2)
        if end == -1:
            break
        out += raw[start + 2:end]
        i = end + 2
    return out

def strip_dcs(raw):
    out = b""
    i = 0
    while i < len(raw):
        start = raw.find(b"\x1bP", i)
        if start == -1:
            out += raw[i:]
            break
        end = raw.find(b"\x1b\\", start + 2)
        if end == -1:
            out += raw[i:]
            break
        out += raw[i:start]
        i = end + 2
    return out

class Term:
    def __init__(self):
        self.master, self.slave = pty.openpty()
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 100, 0, 0))
        self.dev, self.ino = stats_term(os.ttyname(self.slave))
        self.proc = None
        self.raw = b""

    def spawn(self, env, cmd):
        self.proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdin=self.slave,
                                     stdout=self.slave, stderr=subprocess.DEVNULL)
        os.close(self.slave)
        self.slave = None

    def read_more(self, timeout=0.1):
        if select.select([self.master], [], [], timeout)[0]:
            try:
                chunk = os.read(self.master, 4096)
            except OSError:
                return False
            if not chunk:
                return False
            self.raw += chunk
        return True

    def run_until_exit(self, env, cmd, deadline=30):
        self.spawn(env, cmd)
        limit = time.time() + deadline
        while time.time() < limit:
            self.read_more(0.1)
            if self.proc.poll() is not None:
                while self.read_more(0.05):
                    pass
                break
        rc = self.proc.wait(timeout=5)
        os.close(self.master)
        with open(out_path, "wb") as fh:
            fh.write(self.raw)
        return rc

    def close(self):
        if self.proc is not None and self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait()
        for fd in (self.master, self.slave):
            if fd is not None:
                try:
                    os.close(fd)
                except OSError:
                    pass

def base_env():
    env = {k: v for k, v in os.environ.items() if k not in ("TMUX", "STY")}
    env["ICHY_PI"] = pi
    return env

def records():
    tmp = os.environ.get("TMPDIR", "/tmp")
    return [f for f in os.listdir(tmp) if f.startswith("pistack-title-stack-")]

cmd = [durable, "--mode", "payg", "--queue", qid]
if scenario not in ("signal", "signal_take", "signal_remove"):
    cmd += extra_args

if scenario == "basic":
    t = Term()
    rc = t.run_until_exit(base_env(), cmd)
    if rc != 0:
        sys.exit("basic: rc=%d" % rc)
    text = t.raw.decode("utf-8", "replace")
    if text.count(PUSH) != 1 or text.count(POP) != 1:
        sys.exit("basic: push=%d pop=%d" % (text.count(PUSH), text.count(POP)))
    title, stack, ops = parse_titles(text)
    if (title, stack) != ("shell", []):
        sys.exit("basic: final title/stack=%r/%r" % (title, stack))
    titles = [o[1] for o in ops if o[0] == "title"]
    if not any(re.search(r"^実行中 \[01/01\] Alpha · execute anthropic/exec-1 high \| 経過 [0-9]+[hms]", x) for x in titles):
        sys.exit("basic: no running title with stage/model: %r" % titles)
    if not any(re.search(r"^実行中 \[01/01\] Alpha · PdM anthropic/pdm-1 high \| 経過", x) for x in titles):
        sys.exit("basic: no running title with PdM stage: %r" % titles)
    if records():
        sys.exit("basic: stack record left: %r" % records())
    kinds = [o[0] for o in ops]
    if kinds.index("PUSH") > next(i for i, k in enumerate(kinds) if k == "title"):
        sys.exit("basic: title before push: %r" % kinds[:5])
    if kinds[-1] != "POP":
        sys.exit("basic: pop is not the last title operation: %r" % kinds[-5:])
    t.close()

elif scenario == "wait":
    t = Term()
    rc = t.run_until_exit(base_env(), cmd)
    if rc != 0:
        sys.exit("wait: rc=%d" % rc)
    text = t.raw.decode("utf-8", "replace")
    if not re.search(r"待機中 \[01/01\] Alpha · \d\d:\d\d 再開 \| 経過", text):
        sys.exit("wait: no waiting title")
    title, stack, ops = parse_titles(text)
    if (title, stack) != ("shell", []):
        sys.exit("wait: final title/stack=%r/%r" % (title, stack))
    t.close()

elif scenario == "signal":
    sig = signal.SIGINT if extra_args[0] == "INT" else signal.SIGTERM
    want = 130 if sig == signal.SIGINT else 143
    t = Term()
    t.spawn(base_env(), cmd)
    deadline = time.time() + 20
    while time.time() < deadline and "実行中 [01/01] Alpha" not in t.raw.decode("utf-8", "replace"):
        t.read_more(0.1)
    if "実行中 [01/01] Alpha" not in t.raw.decode("utf-8", "replace"):
        sys.exit("signal: no running title before signal")
    t.proc.send_signal(sig)
    deadline = time.time() + 20
    while time.time() < deadline and t.proc.poll() is None:
        t.read_more(0.1)
    while t.read_more(0.05):
        pass
    rc = t.proc.wait(timeout=5)
    with open(out_path, "wb") as fh:
        fh.write(t.raw)
    if rc != want:
        sys.exit("signal %s: rc=%d want=%d" % (extra_args[0], rc, want))
    title, stack, ops = parse_titles(t.raw.decode("utf-8", "replace"))
    if (title, stack) != ("shell", []):
        sys.exit("signal %s: final title/stack=%r/%r" % (extra_args[0], title, stack))
    if sum(1 for o in ops if o == ("POP",)) != 1:
        sys.exit("signal %s: pop count is not 1: %r" % (extra_args[0], ops))
    if records():
        sys.exit("signal %s: stack record left: %r" % (extra_args[0], records()))
    t.close()

elif scenario == "dead":
    t = Term()
    tmp = os.environ.get("TMPDIR", "/tmp")
    dead_proc = subprocess.Popen(["true"])
    dead_proc.wait()
    dead_file = os.path.join(tmp, "pistack-title-stack-%d-%d-%d" % (t.dev, t.ino, dead_proc.pid))
    with open(dead_file, "w") as fh:
        fh.write("1\n")
    live = subprocess.Popen(["sleep", "60"])
    live_file = os.path.join(tmp, "pistack-title-stack-%d-%d-%d" % (t.dev, t.ino, live.pid))
    link = os.path.join(tmp, "pistack-title-stack-%d-%d-%d" % (t.dev, t.ino, dead_proc.pid + 1000000))
    try:
        with open(live_file, "w") as fh:
            fh.write("\n")
        target = os.path.join(tmp, "stack-target")
        with open(target, "w") as fh:
            fh.write("1")
        os.symlink(target, link)
        rc = t.run_until_exit(base_env(), cmd)
        if rc != 0:
            sys.exit("dead: rc=%d" % rc)
        text = t.raw.decode("utf-8", "replace")
        title_ops = [o[0] for o in parse_titles(text)[2] if o[0] in ("PUSH", "POP")]
        if title_ops[:2] != ["POP", "PUSH"]:
            sys.exit("dead: dead record was not popped before push: %r" % title_ops)
        if os.path.exists(dead_file):
            sys.exit("dead: dead record left")
        if not os.path.exists(live_file):
            sys.exit("dead: live record was removed")
        if not os.path.islink(link) or open(target).read() != "1":
            sys.exit("dead: symlink or target changed")
        title, stack, _ = parse_titles(text)
        if (title, stack) != ("shell", []):
            sys.exit("dead: final title/stack=%r/%r" % (title, stack))
        if sorted(records()) != sorted([os.path.basename(live_file), os.path.basename(link)]):
            sys.exit("dead: unexpected records left: %r" % records())
    finally:
        live.kill()
        live.wait()
        for path in (live_file, link):
            try:
                os.unlink(path)
            except OSError:
                pass
    t.close()

elif scenario in ("tmux", "screen"):
    t = Term()
    env = base_env()
    name = scenario
    if scenario == "tmux":
        env["TMUX"] = "test-tmux"
    else:
        env["STY"] = "test-screen"
    rc = t.run_until_exit(env, cmd)
    if rc != 0:
        sys.exit("%s: rc=%d" % (name, rc))
    raw = t.raw
    if scenario == "tmux":
        if b"\x1bPtmux;" not in raw:
            sys.exit("tmux: no tmux passthrough")
        if b"\x1b\x1b]0;" not in raw:
            sys.exit("tmux: title OSC was not wrapped")
        payloads = wrapped_tmux_payloads(raw)
    else:
        if b"\x1bP\x1b]0;" not in raw:
            sys.exit("screen: title OSC was not wrapped in DCS")
        payloads = wrapped_dcs_payloads(raw)
    raw_only = strip_dcs(raw)
    for seq in (b"\x1b]0;", PUSH.encode(), POP.encode()):
        nraw = raw_only.count(seq)
        nwrap = payloads.count(seq)
        if nraw == 0 or nraw != nwrap:
            sys.exit("%s: raw/wrapped count differs for %r: raw=%d wrapped=%d" % (name, seq, nraw, nwrap))
    for label, data in (("raw", raw_only), ("wrapped", payloads)):
        title, stack, ops = parse_titles(data.decode("utf-8", "replace"))
        if (title, stack) != ("shell", []):
            sys.exit("%s %s: final title/stack=%r/%r" % (name, label, title, stack))
        titles = [o[1] for o in ops if o[0] == "title"]
        good = [x for x in titles if "実行中 [01/01] Alpha" in x]
        if not good:
            sys.exit("%s %s: no running title: %r" % (name, label, titles))
        if not any("anthropic/c[31mtrl high" in x for x in good):
            sys.exit("%s %s: sanitized model is missing: %r" % (name, label, good))
        if any("\x1b" in x for x in titles):
            sys.exit("%s %s: control character is left in the title: %r" % (name, label, titles))
    t.close()

elif scenario in ("signal_take", "signal_remove"):
    t = Term()
    env = base_env()
    marker = env.get("PY_MARKER", "")
    if not marker:
        sys.exit("%s: no PY_MARKER" % scenario)
    t.spawn(env, cmd)
    deadline = time.time() + 20
    while time.time() < deadline and not os.path.exists(marker):
        t.read_more(0.1)
        if t.proc.poll() is not None:
            break
    if not os.path.exists(marker):
        sys.exit("%s: the delayed python3 was never reached" % scenario)
    t.proc.send_signal(signal.SIGTERM)
    deadline = time.time() + 20
    while time.time() < deadline and t.proc.poll() is None:
        t.read_more(0.1)
    while t.read_more(0.05):
        pass
    rc = t.proc.wait(timeout=5)
    with open(out_path, "wb") as fh:
        fh.write(t.raw)
    if rc != 143:
        sys.exit("%s: rc=%d want=143" % (scenario, rc))
    title, stack, ops = parse_titles(t.raw.decode("utf-8", "replace"))
    pushes = sum(1 for o in ops if o == ("PUSH",))
    pops = sum(1 for o in ops if o == ("POP",))
    if pushes != pops or pushes != 1:
        sys.exit("%s: push=%d pop=%d want equal and 1" % (scenario, pushes, pops))
    if (title, stack) != ("shell", []):
        sys.exit("%s: final title/stack=%r/%r" % (scenario, title, stack))
    if not ops or ops[-1] != ("POP",):
        sys.exit("%s: the last title operation is not POP: %r" % (scenario, ops[-5:]))
    tmp = os.environ.get("TMPDIR", "/tmp")
    leftover = [f for f in records() if not os.path.islink(os.path.join(tmp, f))]
    if leftover:
        sys.exit("%s: stack record left: %r" % (scenario, leftover))
    t.close()

else:
    sys.exit("unknown scenario: %s" % scenario)
PY

# 23a. 実行中・工程変化・元に戻す
proj23="$tmpd/p23"
qid23="$(make_queue "$proj23" Alpha)"
(
  cd "$proj23"
  STAGE_SKILL=ichy-execute STAGE_LABEL="anthropic/exec-1 high" STAGE_AFTER_SLEEP=0.3 \
    python3 "$TITLE_CHECK" basic "$tmpd/title23.out" "$DURABLE" "$proj23" "$qid23" "$STAGE_PI" ||
    fail "case 23: title basic: $(cat "$tmpd/title23.out" 2>/dev/null || true)"
) || fail "case 23: exit $?"

# 23b. 待機中のタイトル
proj23b="$tmpd/p23b"
qid23b="$(make_queue "$proj23b" Alpha)"
PATH="$FAKE_BIN:$PATH" PI_FIRST="$tmpd/first23b" \
  python3 "$TITLE_CHECK" wait "$tmpd/title23b.out" "$DURABLE" "$proj23b" "$qid23b" "$CRASH_ONCE_PI" ||
  fail "case 23b: title wait: $(cat "$tmpd/title23b.out" 2>/dev/null || true)"

# 23c. SIGINT / SIGTERM で元のタイトルに戻す
for sig in INT TERM; do
  proj23c="$tmpd/p23c-$sig"
  qid23c="$(make_queue "$proj23c" Alpha)"
  FAKE_SLEEP=5 python3 "$TITLE_CHECK" signal "$tmpd/title23c-$sig.out" \
    "$DURABLE" "$proj23c" "$qid23c" "$FAKE_PI" "$sig" ||
    fail "case 23c $sig: title signal: $(cat "$tmpd/title23c-$sig.out" 2>/dev/null || true)"
done

# 23d. 死んだ記録の復旧と、生きている記録・symlink の保持
proj23d="$tmpd/p23d"
qid23d="$(make_queue "$proj23d" Alpha)"
FAKE_SLEEP=0.2 python3 "$TITLE_CHECK" dead "$tmpd/title23d.out" \
  "$DURABLE" "$proj23d" "$qid23d" "$FAKE_PI" ||
  fail "case 23d: title dead record: $(cat "$tmpd/title23d.out" 2>/dev/null || true)"

# 23e. 制御文字を落とし、TMUX ではパススルーで包む
proj23e="$tmpd/p23e"
qid23e="$(make_queue "$proj23e" Alpha)"
(
  cd "$proj23e"
  STAGE_SKILL=ichy-execute STAGE_LABEL=$'anthropic/c\033[31mtrl high' STAGE_AFTER_SLEEP=0.2 \
    python3 "$TITLE_CHECK" tmux "$tmpd/title23e.out" "$DURABLE" "$proj23e" "$qid23e" "$STAGE_PI" ||
    fail "case 23e: title tmux: $(cat "$tmpd/title23e.out" 2>/dev/null || true)"
) || fail "case 23e: exit $?"

# 23f. STY（screen）でも生と DCS 包みの両方を書く
proj23f="$tmpd/p23f"
qid23f="$(make_queue "$proj23f" Alpha)"
(
  cd "$proj23f"
  STAGE_SKILL=ichy-execute STAGE_LABEL=$'anthropic/c\033[31mtrl high' STAGE_AFTER_SLEEP=0.2 \
    python3 "$TITLE_CHECK" screen "$tmpd/title23f.out" "$DURABLE" "$proj23f" "$qid23f" "$STAGE_PI" ||
    fail "case 23f: title screen: $(cat "$tmpd/title23f.out" 2>/dev/null || true)"
) || fail "case 23f: exit $?"

# 23g / 23h 用: タイトル処理の python3 だけを遅らせるスタブ
PYWRAP="$tmpd/pywrap"
REAL_PYTHON3="$(command -v python3)"
mkdir -p "$PYWRAP"
cat >"$PYWRAP/python3" <<EOF
#!/usr/bin/env bash
set -euo pipefail
real="$REAL_PYTHON3"
if [[ "\${1:-}" == "-" ]]; then
  script="\$(mktemp "\${TMPDIR:-/tmp}/pywrap-script.XXXXXX")"
  cat >"\$script"
  mode=""
  if grep -qF 'print("dead=%d" % dead)' "\$script"; then
    mode=take
  elif grep -qF 'os.unlink(path)' "\$script" && grep -qF 'st.st_uid != os.getuid()' "\$script"; then
    mode=remove
  fi
  if [[ "\$mode" == take && -n "\${PY_DELAY_TAKE:-}" ]]; then
    : >"\${PY_MARKER:?}"
    sleep "\$PY_DELAY_TAKE"
  elif [[ "\$mode" == remove && -n "\${PY_DELAY_REMOVE:-}" && ! -e "\${PY_MARKER:?}" ]]; then
    : >"\${PY_MARKER:?}"
    sleep "\$PY_DELAY_REMOVE"
  fi
  shift
  exec "\$real" "\$script" "\$@"
fi
exec "\$real" "\$@"
EOF
chmod +x "$PYWRAP/python3"

# 23g. 最初に積む途中（記録の作成中）に TERM が届いても、push と pop が同数で記録が残らない（R-003）
proj23g="$tmpd/p23g"
qid23g="$(make_queue "$proj23g" Alpha)"
PATH="$PYWRAP:$PATH" PY_DELAY_TAKE=1 PY_MARKER="$tmpd/marker23g" FAKE_SLEEP=5 \
  python3 "$TITLE_CHECK" signal_take "$tmpd/title23g.out" \
  "$DURABLE" "$proj23g" "$qid23g" "$FAKE_PI" ||
  fail "case 23g: signal while activating the title: $(cat "$tmpd/title23g.out" 2>/dev/null || true)"

# 23h. 戻す途中（記録の削除中）に TERM が届いても、pop は1回で記録が残らず、最後の操作は 23t（R-002）
proj23h="$tmpd/p23h"
qid23h="$(make_queue "$proj23h" Alpha)"
PATH="$PYWRAP:$PATH" PY_DELAY_REMOVE=1 PY_MARKER="$tmpd/marker23h" FAKE_SLEEP=0.2 \
  python3 "$TITLE_CHECK" signal_remove "$tmpd/title23h.out" \
  "$DURABLE" "$proj23h" "$qid23h" "$FAKE_PI" ||
  fail "case 23h: signal while resetting the title: $(cat "$tmpd/title23h.out" 2>/dev/null || true)"

# --- 24. docs にタイトルの説明がある ---
grep -qF 'CSI 22t' docs/durable.md || fail "docs/durable.md lacks the title stack description"
grep -qF 'CSI 22t' docs/durable.en.md || fail "docs/durable.en.md lacks the title stack description"
grep -qF -- '--no-progress' docs/durable.md || fail "docs/durable.md lacks --no-progress title behavior"
grep -qF -- '--no-progress' docs/durable.en.md || fail "docs/durable.en.md lacks --no-progress title behavior"

echo "test-durable-progress: OK"
