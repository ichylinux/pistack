#!/usr/bin/env bash
# loop-next.sh が周の数と「- 前回:」行で次の手順を決めること。
# 番号を振り直した REVIEW でも、ID の文字列ではなく「- 前回:」で同じ指摘を照合する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LN="$ROOT/skills/ichy-mode/scripts/loop-next.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
REVIEW_SKILL="$ROOT/skills/ichy-review/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-loop-next: FAIL: $*" >&2
  exit 1
}

S="$tmpd/s"
mkdir -p "$S"

# report <name> <blocks...> ; block = "<id> <sev> <state> [<prev-id>]"
report() {
  local f="$S/$1" b id sev st was
  shift
  printf -- '---\ntitle: "t"\nstatus: open\n---\n\n## 指摘事項\n\n' >"$f"
  for b in "$@"; do
    was=""
    read -r id sev st was <<<"$b"
    printf '### %s [%s] title %s\n- 場所: a.sh:1\n- 問題: x\n' "$id" "$sev" "$id" >>"$f"
    [[ -z "$was" ]] || printf -- '- 前回: %s\n' "$was" >>"$f"
    printf -- '- 状態: %s\n\n' "$st" >>"$f"
  done
  printf '## 対応ログ\n' >>"$f"
}

next_of() { bash "$LN" "$@" | cut -f1; }

# 1周目: must-fix が残る → fix
report 2026-12-01-foo-001-REVIEW.md "R-001 high open" "R-002 high open"
out="$(bash "$LN" --request implement --start "$S/2026-12-01-foo-001-REVIEW.md" --latest "$S/2026-12-01-foo-001-REVIEW.md")"
[[ "$out" == next=fix$'\t'round=1$'\t'* ]] || fail "round 1 with must-fix ($out)"

# fix で 001 の2件は fixed。再レビューは別の欠陥 C を R-001 として出す（前回: なし）→ 数が減ったので fix
report 2026-12-01-foo-001-REVIEW.md "R-001 high fixed" "R-002 high fixed"
report 2026-12-01-foo-002-REVIEW.md "R-001 high open"
out="$(next_of --request implement --start "$S/2026-12-01-foo-001-REVIEW.md" --latest "$S/2026-12-01-foo-002-REVIEW.md")"
[[ "$out" == next=fix ]] || fail "a new defect that reuses R-001 is not the same finding ($out)"

# 同じ欠陥 A が R-003 に番号を変えて残る（前回: R-001）→ stop-no-progress
report 2026-12-01-foo-002-REVIEW.md "R-003 high open R-001"
out="$(bash "$LN" --request review-fix --start "$S/2026-12-01-foo-001-REVIEW.md" --latest "$S/2026-12-01-foo-002-REVIEW.md")"
[[ "$out" == next=stop-no-progress$'\t'round=2$'\t'* ]] || fail "a renumbered carried finding stops ($out)"
[[ "$out" == *"R-003<-R-001"* ]] || fail "the reason names the carried pair ($out)"

# 指摘の ID がパイプの容量（64 KiB）を超えても、先頭の一致を見落とさない
many() { # <name> <count> <state> [<prev-id of R-001>]
  awk -v n="$2" -v st="$3" -v was="${4:-}" 'BEGIN {
    printf "---\ntitle: \"t\"\nstatus: open\n---\n\n## 指摘事項\n\n"
    for (i = 1; i <= n; i++) {
      printf "### R-%03d [high] t\n- 場所: a.sh:1\n- 問題: x\n", i
      if (i == 1 && was != "") printf "- 前回: %s\n", was
      printf "- 状態: %s\n\n", st
    }
    printf "## 対応ログ\n"
  }' >"$S/$1"
}
many 2026-12-01-many-001-REVIEW.md 30001 fixed
many 2026-12-01-many-002-REVIEW.md 30000 open R-001
out="$(bash "$LN" --request implement --start "$S/2026-12-01-many-001-REVIEW.md" --latest "$S/2026-12-01-many-002-REVIEW.md")"
[[ "$out" == next=stop-no-progress$'\t'*"R-001<-R-001"* ]] || fail "a carried finding in a long list stops ($out)"

# must-fix の数が減らない → stop-no-progress
report 2026-12-01-foo-002-REVIEW.md "R-001 high open" "R-002 medium open"
out="$(next_of --request implement --start "$S/2026-12-01-foo-001-REVIEW.md" --latest "$S/2026-12-01-foo-002-REVIEW.md")"
[[ "$out" == next=stop-no-progress ]] || fail "must-fix that did not shrink stops ($out)"

# 4周目（REVIEW が4つ）でも must-fix → stop-max-rounds
report 2026-12-01-foo-001-REVIEW.md "R-001 high fixed" "R-002 high fixed" "R-003 high fixed" "R-004 high fixed"
report 2026-12-01-foo-002-REVIEW.md "R-001 high fixed" "R-002 high fixed" "R-003 high fixed"
report 2026-12-02-foo-003-REVIEW.md "R-001 high fixed" "R-002 high fixed"
report 2026-12-02-foo-004-REVIEW.md "R-001 high open"
out="$(bash "$LN" --request implement --start "$S/2026-12-01-foo-001-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")"
[[ "$out" == next=stop-max-rounds$'\t'round=4$'\t'* ]] || fail "round 4 stops ($out)"
# 3周目は fix してよい
out="$(bash "$LN" --request implement --start "$S/2026-12-01-foo-001-REVIEW.md" --latest "$S/2026-12-02-foo-003-REVIEW.md" --prev "$S/2026-12-01-foo-002-REVIEW.md")"
[[ "$out" == next=retro$'\t'round=3$'\t'* ]] || fail "round 3 resolved goes to retro ($out)"

# 解決 → retro。question → stop-question。regression → 再 fix が未使用なら refix-regression
report 2026-12-02-foo-004-REVIEW.md "R-001 high fixed"
[[ "$(next_of --request session-complete --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=retro ]] ||
  fail "an empty first review goes to retro"
report 2026-12-02-foo-004-REVIEW.md "R-001 medium question"
[[ "$(next_of --request implement --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=stop-question ]] ||
  fail "a question stops"
report 2026-12-02-foo-004-REVIEW.md "R-001 high open" "R-002 medium regression"
[[ "$(next_of --request implement --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=refix-regression ]] ||
  fail "a regression with the re-fix unused comes before must-fix"
report 2026-12-02-foo-004-REVIEW.md "R-001 high question" "R-002 medium regression"
[[ "$(next_of --request implement --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=refix-regression ]] ||
  fail "a regression comes before a question"
[[ "$(next_of --request fix-once --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=stop-not-in-loop ]] ||
  fail "fix-once never runs the re-fix"

# review-open の再開で最初から must-fix が空 → ループに入らない
report 2026-12-02-foo-004-REVIEW.md "R-001 high fixed" "R-002 low open"
[[ "$(next_of --request resume --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=stop-not-in-loop ]] ||
  fail "a resume with no must-fix does not enter the loop"
# 再開でループに入ったあと解決 → retro
[[ "$(next_of --request resume --start "$S/2026-12-02-foo-003-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=retro ]] ||
  fail "a resume that entered the loop goes to retro"
# 指摘に対応して は周回しない
[[ "$(next_of --request fix-once --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=stop-not-in-loop ]] ||
  fail "fix-once does not loop"

# 別 slug の REVIEW は数えない
report 2026-12-02-foo-bar-003-REVIEW.md "R-001 high open"
out="$(bash "$LN" --request implement --start "$S/2026-12-02-foo-003-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")"
[[ "$out" == *$'\t'round=2$'\t'* ]] || fail "another slug is not counted ($out)"

# 回帰の再 fix（fix-record.sh refix）は1回だけで、周に数えない
FR="$ROOT/skills/ichy-mode/scripts/fix-record.sh"
rx() { printf '%s/2026-12-03-rx-%s-REVIEW.md' "$S" "$1"; }
rxr() { local n="$1"; shift; report "2026-12-03-rx-$n-REVIEW.md" "$@"; }
rxr 001 "R-001 high fixed"
rxr 002 "R-001 high regression"
bash "$FR" refix --report "$(rx 002)" --model p/strong
# サブエージェントが落ちて回帰が残ったまま再開しても、使用済みと分かる
out="$(next_of --request resume --start "$(rx 002)" --latest "$(rx 002)")"
[[ "$out" == next=stop-regression ]] || fail "a re-fix that crashed is used ($out)"
# 再 fix が regression を fixed にする
sed -i 's/^- 状態: regression/- 状態: fixed/' "$(rx 002)"
# 新しい must-fix が同じ数だけ出ても、再 fix のせいで止めない。周は 1 → 2 のまま
rxr 003 "R-001 high open"
out="$(bash "$LN" --request implement --start "$(rx 001)" --latest "$(rx 003)")"
[[ "$out" == next=fix$'\t'round=2$'\t'* ]] || fail "the re-fix is not a round and has no count to shrink from ($out)"
# 同じ指摘が残るときは止める
rxr 003 "R-002 high open R-001"
out="$(next_of --request implement --start "$(rx 001)" --latest "$(rx 003)")"
[[ "$out" == next=stop-no-progress ]] || fail "a carried finding stops after the re-fix ($out)"
# 2回目の回帰では再 fix しない。再開では --start が再 fix より後でも使用済み
rxr 003 "R-001 high regression"
for st in 001 002 003; do
  out="$(next_of --request resume --start "$(rx "$st")" --latest "$(rx 003)")"
  [[ "$out" == next=stop-regression ]] || fail "a second regression stops (start $st: $out)"
done
# 再開でなければ、同じループの中の記録だけが使用済み
for st in 001 002; do
  out="$(next_of --request implement --start "$(rx "$st")" --latest "$(rx 003)")"
  [[ "$out" == next=stop-regression ]] || fail "the re-fix is once per loop (start $st: $out)"
done
out="$(next_of --request implement --start "$(rx 003)" --latest "$(rx 003)")"
[[ "$out" == next=refix-regression ]] || fail "a new loop has its own re-fix ($out)"
# 再開ファイルから再 fix してすぐ解決したら、ループに入ったので retro
rxr 003 "R-001 high fixed"
out="$(next_of --request resume --start "$(rx 002)" --latest "$(rx 003)")"
[[ "$out" == next=retro ]] || fail "a resume that ran the re-fix goes to retro ($out)"
# 再 fix を挟んでも fix は3回まで。REVIEW が4つ目（3周目）は fix、5つ目（4周目）で止まる
rxr 003 "R-001 high fixed" "R-002 high fixed" "R-003 high fixed"
rxr 004 "R-001 high open" "R-002 high open"
out="$(bash "$LN" --request implement --start "$(rx 001)" --latest "$(rx 004)")"
[[ "$out" == next=fix$'\t'round=3$'\t'* ]] || fail "the re-fix takes nothing from the 3 fixes ($out)"
sed -i 's/^- 状態: open/- 状態: fixed/' "$(rx 004)"
rxr 005 "R-001 high open"
out="$(bash "$LN" --request implement --start "$(rx 001)" --latest "$(rx 005)")"
[[ "$out" == next=stop-max-rounds$'\t'round=4$'\t'* ]] || fail "the 3 fixes still end the loop ($out)"
# 再 fix の次の周からは、件数をまた比べる
rxr 003 "R-001 high fixed"
rxr 004 "R-001 high open"
out="$(next_of --request implement --start "$(rx 001)" --latest "$(rx 004)")"
[[ "$out" == next=stop-no-progress ]] || fail "later rounds compare the counts again ($out)"

# 再 fix の途中で落ち、再開して同じ REVIEW に通常の fix をしたら、周に数えて件数も比べる
ry() { printf '%s/2026-12-04-ry-%s-REVIEW.md' "$S" "$1"; }
ryr() { local n="$1"; shift; report "2026-12-04-ry-$n-REVIEW.md" "$@"; }
ryr 002 "R-001 high regression" "R-002 high open" "R-003 high open" "R-004 high open" "R-005 high open"
sed -i '/^### R-001 /a - 分類: 回帰（fix 由来）' "$(ry 002)"
bash "$FR" refix --report "$(ry 002)" --model p/strong
bash "$FR" fix --report "$(ry 002)" --model -
sed -i 's/^- 状態: .*/- 状態: fixed/' "$(ry 002)"
# 通常の fix が減らしたのは4件のうち0件。再 fix が直した回帰は減った数に入れない
ryr 003 "R-001 high open" "R-002 high open" "R-003 high open" "R-004 high open"
out="$(bash "$LN" --request resume --start "$(ry 002)" --latest "$(ry 003)")"
[[ "$out" == next=stop-no-progress$'\t'round=2$'\t'*"4 -> 4" ]] || fail "a normal fix after the re-fix has to shrink must-fix ($out)"
ryr 003 "R-001 high open" "R-002 high open" "R-003 high open"
out="$(bash "$LN" --request resume --start "$(ry 002)" --latest "$(ry 003)")"
[[ "$out" == next=fix$'\t'round=2$'\t'* ]] || fail "a normal fix after the re-fix is a round ($out)"
ryr 004 "R-001 high open" "R-002 high open"
out="$(bash "$LN" --request resume --start "$(ry 002)" --latest "$(ry 004)")"
[[ "$out" == next=fix$'\t'round=3$'\t'* ]] || fail "the third normal fix is allowed ($out)"
ryr 005 "R-001 high open"
out="$(bash "$LN" --request resume --start "$(ry 002)" --latest "$(ry 005)")"
[[ "$out" == next=stop-max-rounds$'\t'round=4$'\t'* ]] || fail "no fourth normal fix after a crashed re-fix ($out)"

# 書きかけの再レビューを書き上げてから再開しても（--request resume）、前に使った再 fix は使用済み
NR="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
RS="$ROOT/skills/ichy-cleanup/scripts/review-state.sh"
FINISH="$ROOT/skills/ichy-review/scripts/finish-review.sh"
w="$tmpd/w"
mkdir -p "$w/.pistack/sessions"
prev="$w/.pistack/sessions/2026-12-05-rz-001-REVIEW.md"
printf -- '---\nstatus: open\n---\n\n### R-001 [high] t\n- 状態: regression\n' >"$prev"
bash "$FR" refix --report "$prev" --model p/strong
stub="$(cd "$w" && bash "$NR" rz --supersede-previous 2>/dev/null)"
[[ "$(bash "$RS" "$stub")" == state=unfinished$'\t'* ]] || fail "the interrupted re-review is unfinished"
cp "$stub" "$tmpd/stub.md"
awk '{ print } /^なし$/ { print "\n### R-001 [high] t\n- 状態: regression" }' "$tmpd/stub.md" >"$stub"
out="$(next_of --request resume --start "$stub" --latest "$stub")"
[[ "$out" == next=stop-unfinished ]] || fail "findings do not make an unfinished re-review finished ($out)"
bash "$FINISH" "$stub" >/dev/null
out="$(next_of --request resume --start "$stub" --latest "$stub")"
[[ "$out" == next=stop-regression ]] || fail "a resumed re-review does not get a second re-fix ($out)"
if bash "$FR" refix --report "$stub" --model p/strong 2>/dev/null; then
  fail "fix-record refuses a second re-fix without --start"
fi
# 指摘なしで書き上げたら stop-not-in-loop。SKILL.md はこれを next=retro と読み替える
cp "$tmpd/stub.md" "$stub"
bash "$FINISH" "$stub" >/dev/null
out="$(next_of --request resume --start "$stub" --latest "$stub")"
[[ "$out" == next=stop-not-in-loop ]] || fail "a finished resumed review without findings ($out)"

# 書きかけの再開の規則（SKILL.md）
part() { # <file> <start text> <end text>
  awk -v a="$2" -v b="$3" 'index($0, a) == 1 { f = 1 } f && index($0, b) == 1 { exit } f' "$1"
}
resume_rule="$(part "$MODE" '`resume` が `review-open` のときは、先に' 'それ以外の `review-open` では')"
for needle in '`state=unfinished`' '`bash <skill-dir>/scripts/loop-next.sh --request resume` に再開ファイルを `--start` として渡し' \
  '`next=stop-not-in-loop` は、このレビューが今終わったので `next=retro` と読み替える' \
  'フェーズの ASK が無くても、`retro` の前に「フェーズへの分割」の「仕様のレビューの続き」で最新 SPEC の `status` を見る' \
  '`implemented` でない SPEC を残したまま `retro` にも `cleanup` にも進まない' \
  '`レビューして` と `仕様だけ先に` はレビューだけで止まる' \
  '既にある指摘は消さず、番号も振り直さず、対象の全体をレビューして続きを書く' \
  '指摘が既に書かれていても同じで、`--must-fix` や `--regression` の行は見ない' \
  'どれも無ければ `review` を起動せず' '再開ファイル自身は `対象` にしない'; do
  grep -qF -- "$needle" <<<"$resume_rule" || fail "the unfinished resume rule misses: $needle"
done
grep -qF '例外は、書きかけの REVIEW から再開したとき' "$MODE" || fail "the SPEC status rule must cover an unfinished resume"
grep -qF '作った直後、レビューを始める前に、フロントマターの `target` と `scope` を' "$REVIEW_SKILL" ||
  fail "ichy-review must record the target before reviewing"
grep -qF 'どれも無ければレビューせず、ファイルも書き換えずに、対象が分からないことを返して終わる' "$REVIEW_SKILL" ||
  fail "ichy-review must stop when an unfinished report has no target"
grep -qF 'bash <skill-dir>/scripts/finish-review.sh <report>' "$REVIEW_SKILL" ||
  fail "ichy-review must record that the report is finished"
grep -qF '既にある指摘のブロックは消さず、番号も振り直さない' "$REVIEW_SKILL" ||
  fail "ichy-review must keep the findings of an unfinished report"

set +e
bash "$LN" --request nope --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md" >/dev/null 2>&1
ec1=$?
bash "$LN" --request implement --start "$S/2026-12-02-foo-bar-003-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md" >/dev/null 2>&1
ec2=$?
bash "$LN" --request implement --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/missing-REVIEW.md" >/dev/null 2>&1
ec3=$?
set -e
[[ "$ec1" -eq 2 ]] || fail "a bad request exits 2 (got $ec1)"
[[ "$ec2" -eq 2 ]] || fail "a start of another slug exits 2 (got $ec2)"
[[ "$ec3" -eq 1 ]] || fail "a missing file exits 1 (got $ec3)"

grep -qF 'loop-next.sh' "$MODE" || fail "ichy-mode SKILL.md must name loop-next.sh"
grep -qF -- '- 前回:' "$REVIEW_SKILL" || fail "ichy-review SKILL.md must ask for the 前回 line"
grep -qF 'ID が減らないとき、または同じ ID が残るとき' "$MODE" &&
  fail "ichy-mode SKILL.md must not compare IDs across reports by hand"

echo "test-loop-next: OK"
