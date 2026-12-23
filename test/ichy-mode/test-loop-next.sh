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

# 解決 → retro。question → stop-question。regression → stop-regression
report 2026-12-02-foo-004-REVIEW.md "R-001 high fixed"
[[ "$(next_of --request session-complete --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=retro ]] ||
  fail "an empty first review goes to retro"
report 2026-12-02-foo-004-REVIEW.md "R-001 medium question"
[[ "$(next_of --request implement --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=stop-question ]] ||
  fail "a question stops"
report 2026-12-02-foo-004-REVIEW.md "R-001 high open" "R-002 medium regression"
[[ "$(next_of --request implement --start "$S/2026-12-02-foo-004-REVIEW.md" --latest "$S/2026-12-02-foo-004-REVIEW.md")" == next=stop-regression ]] ||
  fail "a regression stops before must-fix"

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
