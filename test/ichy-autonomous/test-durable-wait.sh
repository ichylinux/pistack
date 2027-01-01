#!/usr/bin/env bash
# ichy-durable の利用上限待機・7日枠停止・usage API 失敗時フォールバック・deadline のテスト（仮想時計）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DURABLE="$ROOT/bin/ichy-durable"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
NEW_SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING \
  ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL \
  ICHY_PI ICHY_SETUP_CONFIG ICHY_CLAUDE_USAGE ICHY_DURABLE_RUN_ID \
  ICHY_DURABLE_ATTEMPT ICHY_USAGE_LIMIT_LOG ICHY_COMMIT_MODE || true

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-durable-wait: FAIL: $*" >&2
  exit 1
}

export TZ="Asia/Tokyo"
export HOME="$tmpd/home"
export TMPDIR="$tmpd/tmp"
mkdir -p "$HOME" "$TMPDIR"

# 仮想時計用の date / sleep スタブを PATH 先頭に置く
FAKE_BIN="$tmpd/fake-bin"
mkdir -p "$FAKE_BIN"
export FAKE_CLOCK_FILE="$tmpd/clock"
export FAKE_SLEEP_LOG="$tmpd/sleep.log"
export FAKE_SUSPEND_JUMP="0"
export FAKE_SUSPEND_DONE="$tmpd/suspend.done"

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
printf '%s\n' "$sec" >>"$FAKE_SLEEP_LOG"
read -r now <"$FAKE_CLOCK_FILE"
jump="${FAKE_SUSPEND_JUMP:-0}"
if (( jump > 0 )) && [[ ! -f "$FAKE_SUSPEND_DONE" ]]; then
  : >"$FAKE_SUSPEND_DONE"
  printf '%s\n' $(( now + jump )) >"$FAKE_CLOCK_FILE"
else
  next=$(( now + sec ))
  # 長い待機の途中を飛ばす。$FAKE_STOPS の時刻だけは飛び越えず、5秒前から普通に刻む
  for stop in ${FAKE_STOPS:-}; do
    if (( stop > now )); then
      (( stop - 5 <= next )) || next=$(( stop - 5 ))
      break
    fi
  done
  printf '%s\n' "$next" >"$FAKE_CLOCK_FILE"
fi
exit 0
EOF
chmod +x "$FAKE_BIN/date" "$FAKE_BIN/sleep"

# wait モードで通るサブスク models.conf と --list-models 対応の pi ラッパを用意
SUB_MODELS_CONF="$tmpd/sub-models.conf"
LIST_MODELS_PI="$tmpd/list-pi.sh"
cat >"$LIST_MODELS_PI" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  cat <<'LIST'
provider  model  context  max-out  thinking  images
claude-code  claude-opus-4-6  200k  32k  yes  yes
cursor  composer-2  200k  32k  yes  yes
LIST
  exit 0
fi
exec "$REAL_FAKE_PI" "$@"
EOF
chmod +x "$LIST_MODELS_PI"
ICHY_PI="$LIST_MODELS_PI" ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" \
  bash "$MODELS_SH" set --pool "claude-code/claude-opus-4-6,cursor/composer-2" >/dev/null

# 2026-12-24 23:00:00 Asia/Tokyo の固定 epoch を算出
BASE_EPOCH="$(python3 -c 'import time; print(int(time.mktime((2026, 12, 24, 23, 0, 0, -1, -1, -1))))')"

reset_clock() { # [epoch]
  printf '%s\n' "${1:-$BASE_EPOCH}" >"$FAKE_CLOCK_FILE"
  : >"$FAKE_SLEEP_LOG"
  rm -f "$FAKE_SUSPEND_DONE"
  export FAKE_SUSPEND_JUMP="0"
}

make_project_queue() { # <dir> <title1> [title2]
  local d="$1" t1="$2" t2="${3:-}" ask1 slug1 ask2 slug2 out qpath qid
  mkdir -p "$d"
  ask1="$(cd "$d" && PATH="$FAKE_BIN:$PATH" ASK_DIR='' bash "$NEW_ASK" "$t1")"
  sed -i.bak 's/^status: in-progress$/status: ready/' "$ask1" && rm -f "$ask1.bak"
  slug1="$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "$ask1")"
  if [[ -n "$t2" ]]; then
    ask2="$(cd "$d" && PATH="$FAKE_BIN:$PATH" ASK_DIR='' bash "$NEW_ASK" "$t2")"
    sed -i.bak 's/^status: in-progress$/status: ready/' "$ask2" && rm -f "$ask2.bak"
    slug2="$(awk '/^slug:[[:space:]]*/ { sub(/^slug:[[:space:]]*/, ""); gsub(/"/, ""); print; exit }' "$ask2")"
    out="$(cd "$d" && PATH="$FAKE_BIN:$PATH" bash "$RQ" create --slug "$slug1" --slug "$slug2")"
  else
    out="$(cd "$d" && PATH="$FAKE_BIN:$PATH" bash "$RQ" create --slug "$slug1")"
  fi
  qpath="$(sed -n 's/^queue=//p' <<<"$out")"
  qid="$(basename "$(dirname "$qpath")")"
  printf '%s\t%s\t%s\n' "$qid" "$ask1" "${ask2:-}"
}

# --- 1. PdM stderr の 5時間上限一致 + resets_at が2時間後 → resets_at + 60 秒以降に再開、すべて5秒刻み以下 ---
reset_clock "$BASE_EPOCH"
proj1="$tmpd/p1"
IFS=$'\t' read -r qid1 ask1 _ <<<"$(make_project_queue "$proj1" "5時間枠待機テスト")"
reset_2h=$(( BASE_EPOCH + 7200 ))
usage_stub1="$tmpd/usage1.sh"
cat >"$usage_stub1" <<EOF
#!/usr/bin/env bash
printf 'five_hour_utilization=100\nfive_hour_resets_at=%s\nseven_day_utilization=42\nseven_day_resets_at=%s\n' "$reset_2h" "$((BASE_EPOCH + 300000))"
EOF
chmod +x "$usage_stub1"
# 待つきっかけだけを見るケース用。5分後にリセットする
reset_5m=$(( BASE_EPOCH + 300 ))
usage_short="$tmpd/usage-short.sh"
sed "s/$reset_2h/$reset_5m/" "$usage_stub1" >"$usage_short"
chmod +x "$usage_short"

calls1="$tmpd/calls1"
attempt2_ts1="$tmpd/attempt2_ts1"
fake_pi1="$tmpd/pi1.sh"
cat >"$fake_pi1" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls1" ]] && n="\$(cat "$calls1")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls1"
if [[ "\$n" == "1" ]]; then
  echo "Claude Code API error: You've hit your 5-hour limit · resets 1:50am (Asia/Tokyo)" >&2
  exit 1
fi
cat "$FAKE_CLOCK_FILE" >"$attempt2_ts1"
rm -f "$ask1"
exit 0
EOF
chmod +x "$fake_pi1"

(
  cd "$proj1"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi1" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_stub1" \
    "$DURABLE" --mode wait --queue "$qid1" >"$tmpd/o1" 2>"$tmpd/e1"
) || fail "case 1 failed: $(cat "$tmpd/e1")"

got_ts1="$(cat "$attempt2_ts1")"
(( got_ts1 >= reset_2h + 60 )) || fail "expected resume at >= $((reset_2h + 60)), got $got_ts1"
(( got_ts1 == reset_2h + 60 )) || fail "expected exact wake at $((reset_2h + 60)), got $got_ts1"
[[ -s "$FAKE_SLEEP_LOG" ]] || fail "sleep was not called in case 1"
while IFS= read -r s_arg; do
  (( s_arg <= 5 )) || fail "sleep chunk exceeded 5s: $s_arg"
done <"$FAKE_SLEEP_LOG"

# --- 1b. resets_at が過去のときは、分からないときと同じく 900 秒待つ。サスペンド復帰でも余分に待たない ---
reset_clock "$BASE_EPOCH"
proj1b="$tmpd/p1b"
IFS=$'\t' read -r qid1b ask1b _ <<<"$(make_project_queue "$proj1b" "過去リセット時刻テスト")"
usage_past="$tmpd/usage-past.sh"
cat >"$usage_past" <<EOF
#!/usr/bin/env bash
printf 'five_hour_utilization=100\nfive_hour_resets_at=%s\nseven_day_utilization=10\nseven_day_resets_at=%s\n' "$((BASE_EPOCH - 120))" "$((BASE_EPOCH + 300000))"
EOF
chmod +x "$usage_past"
calls1b="$tmpd/calls1b"
fake_pi1b="$tmpd/pi1b.sh"
cat >"$fake_pi1b" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls1b" ]] && n="\$(cat "$calls1b")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls1b"
if [[ "\$n" == "1" ]]; then
  echo "Claude Code error: You've hit your 5-hour limit" >&2
  exit 1
fi
cat "$FAKE_CLOCK_FILE" >"$tmpd/attempt2_ts1b"
rm -f "$ask1b"
exit 0
EOF
chmod +x "$fake_pi1b"
(
  cd "$proj1b"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi1b" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_past" \
    "$DURABLE" --mode wait --queue "$qid1b" >/dev/null 2>&1
) || fail "past resets_at run failed"
[[ "$(cat "$tmpd/attempt2_ts1b")" == "$((BASE_EPOCH + 900))" ]] ||
  fail "past resets_at: expected a wait of 900s, got $(cat "$tmpd/attempt2_ts1b")"

# サスペンド復帰: 7260秒待つ予定でも、1回目の sleep で壁時計が +10000 秒進めば sleep は1回だけ
reset_clock "$BASE_EPOCH"
export FAKE_SUSPEND_JUMP="10000"
proj1c="$tmpd/p1c"
IFS=$'\t' read -r qid1c ask1c _ <<<"$(make_project_queue "$proj1c" "サスペンド復帰テスト")"
calls1c="$tmpd/calls1c"
fake_pi1c="$tmpd/pi1c.sh"
cat >"$fake_pi1c" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls1c" ]] && n="\$(cat "$calls1c")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls1c"
if [[ "\$n" == "1" ]]; then
  echo "Claude Code error: You've hit your 5-hour limit" >&2
  exit 1
fi
rm -f "$ask1c"
exit 0
EOF
chmod +x "$fake_pi1c"
(
  cd "$proj1c"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi1c" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_stub1" \
    "$DURABLE" --mode wait --queue "$qid1c" >/dev/null 2>&1
) || fail "suspend jump run failed"
[[ "$(wc -l <"$FAKE_SLEEP_LOG" | tr -d ' ')" == "1" ]] ||
  fail "expected 1 sleep call on suspend jump, got $(wc -l <"$FAKE_SLEEP_LOG")"

# --- 2. 偽 pi が exit 0 でも usage-limit.log に claude-code の行があれば同じように待つ。cursor のみなら待たず exit 1 ---
reset_clock "$BASE_EPOCH"
proj2="$tmpd/p2"
IFS=$'\t' read -r qid2 ask2 _ <<<"$(make_project_queue "$proj2" "ログ証拠待機テスト")"
calls2="$tmpd/calls2"
attempt2_ts2="$tmpd/attempt2_ts2"
fake_pi2="$tmpd/pi2.sh"
cat >"$fake_pi2" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls2" ]] && n="\$(cat "$calls2")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls2"
if [[ "\$n" == "1" ]]; then
  spec="\$(ASK_DIR='' SPEC_DIR='' bash "$NEW_SPEC" "ログ証拠待機テスト")"
  sed -i.bak 's/^status: draft$/status: implementing/' "\$spec" && rm -f "\$spec.bak"
  sed -i.bak 's/^status: ready$/status: done/' "$ask2" && rm -f "$ask2.bak"
  printf '%s\texecute\tclaude-code\tsubscription_rate\n' "$BASE_EPOCH" >>"\$ICHY_USAGE_LIMIT_LOG"
  exit 0
fi
cat "$FAKE_CLOCK_FILE" >"$attempt2_ts2"
rm -f "$proj2"/.pistack/sessions/*-SPEC.md "$ask2"
exit 0
EOF
chmod +x "$fake_pi2"

(
  cd "$proj2"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi2" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_short" \
    "$DURABLE" --mode wait --queue "$qid2" >"$tmpd/o2" 2>"$tmpd/e2"
) || fail "case 2 (claude-code usage log) failed: $(cat "$tmpd/e2")"
(( $(cat "$attempt2_ts2") == reset_5m + 60 )) || fail "case 2 did not resume at reset_5m + 60"

# cursor の行だけなら待たず stopped + exit 1（ただし usage API も <100 にする）
reset_clock "$BASE_EPOCH"
proj2b="$tmpd/p2b"
IFS=$'\t' read -r qid2b ask2b _ <<<"$(make_project_queue "$proj2b" "cursorログのみテスト")"
usage_low="$tmpd/usage-low.sh"
cat >"$usage_low" <<EOF
#!/usr/bin/env bash
printf 'five_hour_utilization=25\nfive_hour_resets_at=%s\nseven_day_utilization=10\nseven_day_resets_at=%s\n' "$reset_2h" "$((BASE_EPOCH + 300000))"
EOF
chmod +x "$usage_low"
fake_pi2b="$tmpd/pi2b.sh"
cat >"$fake_pi2b" <<EOF
#!/usr/bin/env bash
spec="\$(ASK_DIR='' SPEC_DIR='' bash "$NEW_SPEC" "cursorログのみテスト")"
sed -i.bak 's/^status: draft$/status: implementing/' "\$spec" && rm -f "\$spec.bak"
sed -i.bak 's/^status: ready$/status: done/' "$ask2b" && rm -f "$ask2b.bak"
printf '%s\texecute\tcursor\tsubscription_rate\n' "$BASE_EPOCH" >>"\$ICHY_USAGE_LIMIT_LOG"
exit 0
EOF
chmod +x "$fake_pi2b"
set +e
(
  cd "$proj2b"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi2b" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_low" \
    "$DURABLE" --mode wait --queue "$qid2b" >"$tmpd/o2b" 2>"$tmpd/e2b"
)
ec2b=$?
set -e
[[ "$ec2b" -eq 1 ]] || fail "cursor-only usage-limit log should stop with exit 1, got $ec2b"
[[ ! -s "$FAKE_SLEEP_LOG" ]] || fail "cursor-only usage-limit log must not sleep"
[[ "$(sed -n '2p' "$proj2b/.pistack/tmp/runs/$qid2b/queue" | cut -f1)" == "stopped" ]] || fail "expected stopped row"

# 2c. stderr にも usage-limit.log にも一致が無くても、wait モードで pool に claude-code/ があり usage API が 100 以上なら待機する
reset_clock "$BASE_EPOCH"
proj2c="$tmpd/p2c"
IFS=$'\t' read -r qid2c ask2c _ <<<"$(make_project_queue "$proj2c" "API単独証拠テスト")"
calls2c="$tmpd/calls2c"
attempt2_ts2c="$tmpd/attempt2_ts2c"
fake_pi2c="$tmpd/pi2c.sh"
cat >"$fake_pi2c" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls2c" ]] && n="\$(cat "$calls2c")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls2c"
if [[ "\$n" == "1" ]]; then
  exit 1
fi
cat "$FAKE_CLOCK_FILE" >"$attempt2_ts2c"
rm -f "$ask2c"
exit 0
EOF
chmod +x "$fake_pi2c"
(
  cd "$proj2c"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi2c" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_short" \
    "$DURABLE" --mode wait --queue "$qid2c" >/dev/null 2>"$tmpd/e2c"
) || fail "case 2c (API utilization>=100 evidence) failed: $(cat "$tmpd/e2c")"
(( $(cat "$attempt2_ts2c") == reset_5m + 60 )) || fail "case 2c did not resume at reset_5m + 60"

# --- 3. 7日枠が 100 なら sleep を呼ばず exit 5、行は pending、stderr にリセット時刻 ---
reset_clock "$BASE_EPOCH"
proj3="$tmpd/p3"
IFS=$'\t' read -r qid3 _ask3 _ <<<"$(make_project_queue "$proj3" "7日枠停止テスト")"
seven_reset=$(( BASE_EPOCH + 400000 ))
usage_7d="$tmpd/usage-7d.sh"
cat >"$usage_7d" <<EOF
#!/usr/bin/env bash
printf 'five_hour_utilization=60\nfive_hour_resets_at=%s\nseven_day_utilization=100\nseven_day_resets_at=%s\n' "$reset_2h" "$seven_reset"
EOF
chmod +x "$usage_7d"
fake_pi3="$tmpd/pi3.sh"
cat >"$fake_pi3" <<'EOF'
#!/usr/bin/env bash
echo "Claude Code API error: You've hit your weekly limit" >&2
exit 1
EOF
chmod +x "$fake_pi3"

set +e
(
  cd "$proj3"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi3" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_7d" \
    "$DURABLE" --mode wait --queue "$qid3" >"$tmpd/o3" 2>"$tmpd/e3"
)
ec3=$?
set -e
[[ "$ec3" -eq 5 ]] || fail "expected exit 5 on 7-day limit, got $ec3: $(cat "$tmpd/e3")"
[[ ! -s "$FAKE_SLEEP_LOG" ]] || fail "7-day limit must not call sleep"
[[ "$(sed -n '2p' "$proj3/.pistack/tmp/runs/$qid3/queue" | cut -f1)" == "pending" ]] || fail "expected pending row on exit 5"
grep -qF "$seven_reset" "$tmpd/e3" || fail "stderr missing 7-day reset time: $(cat "$tmpd/e3")"

# --- 4. usage API が失敗し、証拠があるときは 900秒待って再開。証拠が無ければ待たない ---
reset_clock "$BASE_EPOCH"
proj4="$tmpd/p4"
IFS=$'\t' read -r qid4 ask4 _ <<<"$(make_project_queue "$proj4" "API失敗フォールバック")"
usage_fail="$tmpd/usage-fail.sh"
cat >"$usage_fail" <<'EOF'
#!/usr/bin/env bash
exit 3
EOF
chmod +x "$usage_fail"
calls4="$tmpd/calls4"
attempt2_ts4="$tmpd/attempt2_ts4"
fake_pi4="$tmpd/pi4.sh"
cat >"$fake_pi4" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls4" ]] && n="\$(cat "$calls4")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls4"
if [[ "\$n" == "1" ]]; then
  echo "Claude Code API error: You've hit your session limit" >&2
  exit 1
fi
cat "$FAKE_CLOCK_FILE" >"$attempt2_ts4"
rm -f "$ask4"
exit 0
EOF
chmod +x "$fake_pi4"

(
  cd "$proj4"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi4" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_fail" \
    "$DURABLE" --mode wait --queue "$qid4" >"$tmpd/o4" 2>"$tmpd/e4"
) || fail "case 4 failed: $(cat "$tmpd/e4")"
[[ "$(cat "$attempt2_ts4")" == "$((BASE_EPOCH + 900))" ]] ||
  fail "expected 900s fallback wait (wake $((BASE_EPOCH + 900))), got $(cat "$attempt2_ts4")"

# 証拠が無ければ API が失敗しても 900秒待たない（exit 0 未完了 → sleep せず exit 1）
reset_clock "$BASE_EPOCH"
proj4b="$tmpd/p4b"
IFS=$'\t' read -r qid4b _ask4b _ <<<"$(make_project_queue "$proj4b" "API失敗かつ証拠なし")"
fake_pi4b="$tmpd/pi4b.sh"
cat >"$fake_pi4b" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$fake_pi4b"
set +e
(
  cd "$proj4b"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi4b" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_fail" \
    "$DURABLE" --mode wait --queue "$qid4b" >/dev/null 2>&1
)
ec4b=$?
set -e
[[ "$ec4b" -eq 1 ]] || fail "expected exit 1 without limit evidence, got $ec4b"
[[ ! -s "$FAKE_SLEEP_LOG" ]] || fail "must not wait 900s when there is no limit evidence"

# --- 5. deadline: 待機の終わりが deadline 以降なら sleep を呼ばず exit 6、過ぎたら次タスクを始めない、現在より前の HH:MM は翌日 ---
# 現在時刻は 23:00 (Asia/Tokyo)。--deadline 00:30 は翌日 00:30 (+5400秒)。
# 5時間枠待機終了が +7260秒 (> +5400秒) なので、sleep を呼ばず exit 6、行は pending。
reset_clock "$BASE_EPOCH"
proj5a="$tmpd/p5a"
IFS=$'\t' read -r qid5a _ask5a _ <<<"$(make_project_queue "$proj5a" "デッドライン超過待機")"
set +e
(
  cd "$proj5a"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi3" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_stub1" \
    "$DURABLE" --mode wait --deadline 00:30 --queue "$qid5a" >"$tmpd/o5a" 2>"$tmpd/e5a"
)
ec5a=$?
set -e
[[ "$ec5a" -eq 6 ]] || fail "expected exit 6 when wake_at passes deadline, got $ec5a: $(cat "$tmpd/e5a")"
[[ ! -s "$FAKE_SLEEP_LOG" ]] || fail "must not call sleep when wake_at >= deadline"
[[ "$(sed -n '2p' "$proj5a/.pistack/tmp/runs/$qid5a/queue" | cut -f1)" == "pending" ]] || fail "row must stay pending on exit 6"

# 現在 23:00 で --deadline 06:00（翌日 06:00 = +25200秒）。
# 1つ目のタスクでは +7260秒 (< +25200秒) の待機が通り（翌日として扱われている証明）、
# 1つ目の2回目実行中に時計が翌 06:10 (+25800秒) まで進むと、1つ目は打ち切られず done になり、2つ目を始めず exit 6！
reset_clock "$BASE_EPOCH"
proj5b="$tmpd/p5b"
IFS=$'\t' read -r qid5b ask5b1 ask5b2 <<<"$(make_project_queue "$proj5b" "翌日デッドライン1" "翌日デッドライン2")"
calls5b="$tmpd/calls5b"
fake_pi5b="$tmpd/pi5b.sh"
cat >"$fake_pi5b" <<EOF
#!/usr/bin/env bash
n=0
[[ -f "$calls5b" ]] && n="\$(cat "$calls5b")"
n=\$((n + 1))
printf '%s\n' "\$n" >"$calls5b"
if [[ "\$n" == "1" ]]; then
  echo "Claude Code API error: You've hit your 5-hour limit" >&2
  exit 1
fi
if [[ "\$n" == "2" ]]; then
  # 実行中に翌日 06:10 を過ぎるが、実行中の試行は打ち切られず完了する
  printf '%s\n' "$((BASE_EPOCH + 25800))" >"$FAKE_CLOCK_FILE"
  rm -f "$ask5b1"
  exit 0
fi
# 2つ目のタスクは起動されてはならない
rm -f "$ask5b2"
exit 99
EOF
chmod +x "$fake_pi5b"

set +e
(
  cd "$proj5b"
  PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi5b" ICHY_PI="$LIST_MODELS_PI" \
    ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$usage_stub1" \
    "$DURABLE" --mode wait --deadline 06:00 --queue "$qid5b" >"$tmpd/o5b" 2>"$tmpd/e5b"
)
ec5b=$?
set -e
[[ "$ec5b" -eq 6 ]] || fail "expected exit 6 before task 2 after passing next-day 06:00 deadline, got $ec5b: $(cat "$tmpd/e5b")"
[[ "$(cat "$calls5b")" == "2" ]] || fail "task 2 must not be started after deadline, calls=$(cat "$calls5b")"
[[ "$(sed -n '2p' "$proj5b/.pistack/tmp/runs/$qid5b/queue" | cut -f1)" == "done" ]] || fail "task 1 should be done"
[[ "$(sed -n '3p' "$proj5b/.pistack/tmp/runs/$qid5b/queue" | cut -f1)" == "pending" ]] || fail "task 2 should remain pending"

# --- 6. --payg-after と 7 日枠。偽 pi は、呼ばれるたびに時刻と ICHY_SETUP_CONFIG を記録して $PI6_HOOK を読む ---
export PI6_HOOK="$tmpd/hook6.bash" PI6_LOG="$tmpd/calls6"
fake_pi6="$tmpd/pi6.sh"
cat >"$fake_pi6" <<'EOF'
#!/usr/bin/env bash
printf '%s %s\n' "$(cat "$FAKE_CLOCK_FILE")" "${ICHY_SETUP_CONFIG##*/}" >>"$PI6_LOG"
n="$(wc -l <"$PI6_LOG" | tr -d ' ')"
limit() { # <window>
  echo "Claude Code API error: You've hit your $1 limit" >&2
  exit 1
}
finish() { # <題名>
  rm -f .pistack/sessions/*-"$1"-*
  exit 0
}
source "$PI6_HOOK"
EOF
chmod +x "$fake_pi6"

at() { # <日> <時> <分> ; 2026-12 の epoch
  python3 -c 'import sys, time; print(int(time.mktime((2026, 12) + tuple(map(int, sys.argv[1:4])) + (0, -1, -1, -1))))' "$@"
}
T0300="$(at 25 3 0)"
T0100="$(at 25 1 0)"
T0430="$(at 25 4 30)"
# 起きうる時刻を小さい順に並べる
export FAKE_STOPS="$((BASE_EPOCH + 30)) $((BASE_EPOCH + 900)) $T0100 $((T0100 + 60)) $T0300 $T0430 $((T0430 + 60))"

usage6() { # <5h 使用率> <5h reset> <7d 使用率> <7d reset> ; usage API のスタブを作る
  cat >"$tmpd/usage6.sh" <<EOF
#!/usr/bin/env bash
printf 'five_hour_utilization=%s\nfive_hour_resets_at=%s\nseven_day_utilization=%s\nseven_day_resets_at=%s\n' "$1" "$2" "$3" "$4"
EOF
  chmod +x "$tmpd/usage6.sh"
}

run6() { # <label> <expected exit> <題名> <題名2 か -> <args...> ; 偽 pi の処理は stdin から
  local second="$4" want="$2" ec=0
  label6="$1"
  cat >"$PI6_HOOK"
  [[ "$second" != "-" ]] || second=""
  reset_clock "$BASE_EPOCH"
  : >"$PI6_LOG"
  proj6="$(mktemp -d "$tmpd/p6.XXXXXX")"
  IFS=$'\t' read -r qid6 _ _ <<<"$(make_project_queue "$proj6" "$3" "$second")"
  shift 4
  (
    cd "$proj6"
    PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi6" ICHY_PI="$LIST_MODELS_PI" \
      ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="${USAGE6:-$tmpd/usage6.sh}" \
      "$DURABLE" --queue "$qid6" "$@" >"$tmpd/o6" 2>"$tmpd/e6"
  ) || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "$label6: exit $ec, expected $want: $(cat "$tmpd/e6")"
  rlog6="$proj6/.pistack/tmp/runs/$qid6/runner.log"
  row6="$(sed -n 2p "$proj6/.pistack/tmp/runs/$qid6/queue" | cut -f1,2 | tr '\t' ' ')"
}

expect6() { # <calls> ; 呼ばれた時刻と設定ファイル
  [[ "$(cat "$PI6_LOG")" == "$1" ]] || fail "$label6: pi ran at: $(cat "$PI6_LOG"), expected: $1"
}
switches6() { # runner.log と stderr に出た切り替えの回数
  printf '%s %s\n' "$(grep -c $'\tmode\tfrom=wait to=payg reason=payg-after at=' "$rlog6" || true)" \
    "$(grep -c 'を過ぎたので従量課金のモデルも使う' "$tmpd/e6" || true)"
}
conf6="$(basename "$SUB_MODELS_CONF")"

usage6 100 "$T0430" 40 "$((BASE_EPOCH + 300000))"
run6 "switch while waiting" 0 A - --payg-after 03:00 <<'EOF'
[[ "$n" != 1 ]] || limit 5-hour
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$T0300 $conf6"
[[ "$(switches6)" == "1 1" ]] || fail "$label6: switched $(switches6)"
grep -F "reason=limit until=payg-after until=$T0300" "$rlog6" >/dev/null || fail "$label6: wait line: $(cat "$rlog6")"

usage6 100 "$T0100" 40 "$((BASE_EPOCH + 300000))"
run6 "the reset comes first" 0 A - --payg-after 03:00 <<'EOF'
[[ "$n" != 1 ]] || limit 5-hour
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((T0100 + 60)) models.conf"
[[ "$(switches6)" == "0 0" ]] || fail "$label6: must not switch"

usage6 100 "$T0430" 40 "$((BASE_EPOCH + 300000))"
run6 "the time passes during an attempt" 0 A B --payg-after 03:00 <<EOF
if [[ "\$n" == 1 ]]; then
  printf '%s\n' "$((T0300 + 600))" >"\$FAKE_CLOCK_FILE"
  limit 5-hour
fi
[[ "\$n" == 2 ]] && finish a
finish b
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((T0300 + 600)) $conf6"$'\n'"$((T0300 + 600)) $conf6"
[[ ! -s "$FAKE_SLEEP_LOG" ]] || fail "$label6: must not sleep"
[[ "$(switches6)" == "1 1" ]] || fail "$label6: switched $(switches6)"

# wait で始めた試行の証拠は wait の規則で見る（サブエージェントの記録だけでも上限とみなす）
run6 "evidence follows the mode of the attempt" 0 A - --payg-after 03:00 <<EOF
if [[ "\$n" == 1 ]]; then
  printf '%s\n' "$((T0300 + 600))" >"\$FAKE_CLOCK_FILE"
  printf '1\texecute\tclaude-code\tsubscription_rate\n' >>"\$ICHY_USAGE_LIMIT_LOG"
  exit 0
fi
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((T0300 + 600)) $conf6"

USAGE6="$usage_fail" run6 "max resumes before the switch" 0 A - --max-resumes 1 --payg-after 03:00 <<'EOF'
(( n > 2 )) || limit 5-hour
sed -n 2p .pistack/tmp/runs/*/queue | cut -f1,2 >"$PI6_LOG.row"
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((BASE_EPOCH + 900)) models.conf"$'\n'"$T0300 $conf6"
[[ "$(cat "$PI6_LOG.row")" == $'running\t0' ]] || fail "$label6: resumes after the switch: $(cat "$PI6_LOG.row")"

USAGE6="$usage_fail" run6 "crashes do not wait for the switch" 1 A - --max-resumes 1 --payg-after 03:00 <<'EOF'
exit 1
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((BASE_EPOCH + 30)) models.conf"
[[ "$row6" == "stopped 1" ]] || fail "$label6: row is $row6"

usage6 100 "$T0430" 100 "$((BASE_EPOCH + 300000))"
run6 "7-day limit after the switch" 5 A - --payg-after 03:00 <<'EOF'
limit weekly
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$T0300 $conf6"
[[ "$row6" == "pending 0" ]] || fail "$label6: row is $row6"

run6 "7-day limit before the switch" 0 A - --payg-after 03:00 --deadline 07:00 <<'EOF'
[[ "$n" != 1 ]] || limit weekly
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$T0300 $conf6"

usage6 20 "" 100 "$T0100"
run6 "the 7-day reset comes first" 0 A - --payg-after 03:00 <<'EOF'
[[ "$n" != 1 ]] || limit weekly
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((T0100 + 60)) models.conf"
grep -F "reason=seven-day-limit until=" "$rlog6" >/dev/null || fail "$label6: wait line"

USAGE6="$usage_fail" run6 "weekly text without the API" 5 A - <<'EOF'
limit weekly
EOF
expect6 "$BASE_EPOCH models.conf"
[[ ! -s "$FAKE_SLEEP_LOG" ]] || fail "$label6: must not sleep"
[[ "$row6" == "pending 0" ]] || fail "$label6: row is $row6"
grep -F 'Claude 7-day usage limit reached; resets_at=unknown' "$tmpd/e6" >/dev/null || fail "$label6: $(cat "$tmpd/e6")"

# usage API が使えるときは、文言ではなく API の値で決める
usage6 100 "$T0100" 40 "$((BASE_EPOCH + 300000))"
run6 "weekly text with a 7-day value below 100" 0 A - <<'EOF'
[[ "$n" != 1 ]] || limit weekly
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((T0100 + 60)) models.conf"

# --- 利用上限のバックオフ。リセット時刻が分からなければ 900 秒から倍々で、最大 7200 秒 ---
backoff6() { # <秒...> ; pi が BASE_EPOCH から各秒後に起動されたか
  local sec want=""
  for sec in "$@"; do
    want+="${want:+$'\n'}$((BASE_EPOCH + sec)) models.conf"
  done
  expect6 "$want"
}
stops6() { # <秒...> ; 飛び越えない時刻
  local sec
  FAKE_STOPS=""
  for sec in "$@"; do
    FAKE_STOPS+="$((BASE_EPOCH + sec)) "
  done
}
old_stops6="$FAKE_STOPS"

stops6 900 2700 6300 13500 20700
USAGE6="$usage_fail" run6 "backoff up to the maximum" 1 A B <<'EOF'
limit 5-hour
EOF
backoff6 0 900 2700 6300 13500 20700
[[ "$row6" == "stopped 5" && "$(sed -n 3p "$proj6/.pistack/tmp/runs/$qid6/queue" | cut -f1)" == pending ]] ||
  fail "$label6: $(cat "$proj6/.pistack/tmp/runs/$qid6/queue")"
grep -F 'reason=max-resumes count=5 cause=limit' "$rlog6" >/dev/null || fail "$label6: $(cat "$rlog6")"

usage6 100 "$((BASE_EPOCH - 120))" 40 "$((BASE_EPOCH + 300000))"
run6 "backoff after a past reset" 0 A - <<'EOF'
(( n > 2 )) || limit 5-hour
finish a
EOF
backoff6 0 900 2700

# クラッシュをはさむと 900 秒に戻る
stops6 900 2700 2730 3630
USAGE6="$usage_fail" run6 "a crash resets the backoff" 0 A - <<'EOF'
case "$n" in
  1 | 2 | 4) limit 5-hour ;;
  3) exit 1 ;;
esac
finish a
EOF
backoff6 0 900 2700 2730 3630

# 次のタスクは 900 秒から始める
stops6 900 2700 3600
USAGE6="$usage_fail" run6 "the next task starts over" 0 A B <<'EOF'
case "$n" in
  1 | 2 | 4) limit 5-hour ;;
  3) finish a ;;
esac
finish b
EOF
backoff6 0 900 2700 2700 3600

# リセット時刻まで待った回は段を進めず、時刻が過ぎてから 900 秒で始まる
stops6 3660 4560 6360
usage6 100 "$((BASE_EPOCH + 3600))" 40 "$((BASE_EPOCH + 300000))"
run6 "backoff after a known reset" 0 A - <<'EOF'
(( n > 3 )) || limit 5-hour
finish a
EOF
backoff6 0 3660 4560 6360

# 従量課金に切り替わると 900 秒に戻る。23:30 に切り替える
stops6 900 1800 2700
USAGE6="$usage_fail" run6 "the switch to payg resets the backoff" 0 A - --payg-after 23:30 <<'EOF'
(( n > 3 )) || limit 5-hour
finish a
EOF
expect6 "$BASE_EPOCH models.conf"$'\n'"$((BASE_EPOCH + 900)) models.conf"$'\n'"$((BASE_EPOCH + 1800)) $conf6"$'\n'"$((BASE_EPOCH + 2700)) $conf6"
FAKE_STOPS="$old_stops6"

# 引数の検査。23:00 の時点で、切り替えが deadline より前でなければ始めない
iso0400="$(python3 -c 'import sys, time; print(time.strftime("%Y-%m-%dT%H:%M:%S%z", time.localtime(int(sys.argv[1]))))' "$(at 25 4 0)")"
for args6 in "--payg-after 07:00 --deadline 04:00" "--payg-after 04:00 --deadline 04:00"; do
  # shellcheck disable=SC2086
  run6 "$args6" 2 A - $args6 </dev/null
  expect6 ""
  grep -F -- '--mode payg' "$tmpd/e6" >/dev/null || fail "$label6: stderr does not name --mode payg"
  grep -F "$iso0400" "$tmpd/e6" >/dev/null || fail "$label6: stderr has no time"
done
run6 "--payg-after=04:00 --deadline 07:00" 0 A - --payg-after=04:00 --deadline 07:00 <<<'finish a'
expect6 "$BASE_EPOCH models.conf"

# --- 7. payg-after の案内で SIGPIPE しても、終了コードと summary / log が 141 で一致する ---
# 進捗表示を使う経路と使わない経路では、PIPE の trap を張る場所が違う
for args7 in "" --no-progress; do
  usage6 100 "$T0430" 40 "$((BASE_EPOCH + 300000))"
  cat >"$PI6_HOOK" <<'EOF'
[[ "$n" != 1 ]] || limit 5-hour
finish a
EOF
  reset_clock "$BASE_EPOCH"
  : >"$PI6_LOG"
  proj7="$(mktemp -d "$tmpd/p7.XXXXXX")"
  IFS=$'\t' read -r qid7 _ _ <<<"$(make_project_queue "$proj7" "A")"
  mkfifo "$proj7/run.err"
  cat "$proj7/run.err" >/dev/null &
  reader7=$!
  (
    cd "$proj7"
    PATH="$FAKE_BIN:$PATH" REAL_FAKE_PI="$fake_pi6" ICHY_PI="$LIST_MODELS_PI" \
      ICHY_SETUP_CONFIG="$SUB_MODELS_CONF" ICHY_CLAUDE_USAGE="$tmpd/usage6.sh" \
      "$DURABLE" --queue "$qid7" --payg-after 03:00 ${args7:+"$args7"} >"$tmpd/o7" 2>"$proj7/run.err"
  ) &
  run7=$!
  j=0
  rlog7="$proj7/.pistack/tmp/runs/$qid7/runner.log"
  while ! grep -q $'\twait\t' "$rlog7" 2>/dev/null; do
    j=$((j + 1))
    (( j < 1000 )) || fail "SIGPIPE payg-after ${args7:-progress}: runner did not enter wait: $(cat "$proj7/run.err" 2>/dev/null || true)"
    /bin/sleep 0.01
  done
  kill "$reader7" 2>/dev/null || true
  wait "$reader7" 2>/dev/null || true
  set +e
  wait "$run7"
  ec7=$?
  set -e
  [[ "$ec7" -eq 141 ]] || fail "SIGPIPE payg-after ${args7:-progress}: expected exit 141, got $ec7: $(cat "$proj7/run.err" 2>/dev/null || true)"
  sum7="$proj7/.pistack/tmp/runs/$qid7/summary.txt"
  grep -qx 'result: 141 abnormal exit' "$sum7" || fail "SIGPIPE payg-after ${args7:-progress}: summary: $(cat "$sum7")"
  grep -q 'status=141 reason=abnormal-exit' "$rlog7" || fail "SIGPIPE payg-after ${args7:-progress}: runner.log: $(cat "$rlog7")"
  [[ "$(sed -n '2p' "$proj7/.pistack/tmp/runs/$qid7/queue" | cut -f1)" == "pending" ]] || fail "SIGPIPE payg-after ${args7:-progress}: queue row not pending"
  [[ ! -e "$proj7/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "SIGPIPE payg-after ${args7:-progress}: lock remained"
done

echo "test-durable-wait: OK"
