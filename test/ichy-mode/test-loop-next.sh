#!/usr/bin/env bash
# loop-next.sh（ループの次の手順）と、ichy-mode がそれを判定の正本にする契約。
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

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

has() {
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

# review <path> <status> <block>...  block = "R-001|high|open|<前回 or ->"
review() {
  local path="$1" st="$2" b id sev state prev
  shift 2
  mkdir -p "$(dirname "$path")"
  {
    printf -- '---\ntitle: "loop"\nstatus: %s\n---\n\n## 指摘事項\n\n' "$st"
    printf '<!--\n### R-001 [high] 雛形\n- 前回: R-001\n- 状態: open\n-->\n\n'
    for b in "$@"; do
      IFS='|' read -r id sev state prev <<<"$b"
      printf '### %s [%s] title %s\n- 場所: a:1\n- 問題: p\n' "$id" "$sev" "$id"
      [[ "$prev" == "-" ]] || printf -- '- 前回: %s\n' "$prev"
      printf -- '- 状態: %s\n\n' "$state"
    done
    printf '## 対応ログ\n'
  } >"$path"
}

field() { # <line> <key>
  printf '%s\n' "$1" | tr '\t' '\n' | sed -n "s/^$2=//p"
}

run() { # <dir> <args...>
  local d="$1"
  shift
  (cd "$d" && bash "$LN" "$@")
}

# --- 初回レビューで must-fix -> fix、空 -> retro ----------------------------------

w="$tmpd/first"
s="$w/.pistack/sessions"
review "$s/2026-01-01-lp-002-REVIEW.md" open 'R-001|high|open|-'
out="$(run "$w" --request implement --slug lp)"
assert_eq "$(field "$out" next)" fix "first round with must-fix"
assert_eq "$(field "$out" round)" 1 "first round number"
assert_eq "$(field "$out" latest)" "$(cd "$s" && pwd -P)/2026-01-01-lp-002-REVIEW.md" "latest path"
review "$s/2026-01-01-lp-002-REVIEW.md" ok
assert_eq "$(field "$(run "$w" --request review-fix --slug lp)" next)" retro "empty first review -> retro"

# 再開で最初から空ならループに入らない
assert_eq "$(field "$(run "$w" --request resume --slug lp --start "$s/2026-01-01-lp-002-REVIEW.md")" next)" \
  stop-not-in-loop "resume with nothing to fix"
# 指摘に対応しては周回しない
review "$s/2026-01-01-lp-002-REVIEW.md" open 'R-001|high|open|-'
assert_eq "$(field "$(run "$w" --request fix-once --slug lp)" next)" stop-not-in-loop "fix-once"

# --- 番号を振り直した2つの REVIEW: 前回 行で照合する ---------------------------------

w="$tmpd/renumber"
s="$w/.pistack/sessions"
review "$s/2026-01-01-rn-001-REVIEW.md" superseded 'R-001|high|fixed|-' 'R-002|high|fixed|-'
# 1周目の A(R-001) と B(R-002) は直り、別の欠陥 C / D が R-001 / R-002 で出た。
review "$s/2026-01-01-rn-002-REVIEW.md" open 'R-001|high|open|なし' 'R-002|medium|open|なし'
out="$(run "$w" --request review-fix --slug rn)"
assert_eq "$(field "$out" next)" fix "same ID strings but new defects -> fix"
assert_eq "$(field "$out" round)" 2 "second round"
# 同じ欠陥 A が R-003 に番号を変えて残った。
review "$s/2026-01-01-rn-002-REVIEW.md" open 'R-001|high|open|なし' 'R-003|high|open|R-001'
out="$(run "$w" --request review-fix --slug rn)"
assert_eq "$(field "$out" next)" stop-no-progress "renumbered carry-over -> stop"
[[ "$(field "$out" reason)" == *"R-003<-R-001"* ]] || fail "reason should name the pair: $out"
# 前回 行が無い must-fix は なし 扱いで、警告を出す。
review "$s/2026-01-01-rn-002-REVIEW.md" open 'R-001|high|open|-'
err="$(run "$w" --request review-fix --slug rn 2>&1 >/dev/null)"
[[ "$err" == *"R-001 has no 前回 line"* ]] || fail "missing 前回 should warn: $err"
assert_eq "$(field "$(run "$w" --request review-fix --slug rn 2>/dev/null)" next)" fix "missing 前回 is なし"
# 前の周の low を指しても打ち切らない。
review "$s/2026-01-01-rn-001-REVIEW.md" superseded 'R-001|low|fixed|-'
review "$s/2026-01-01-rn-002-REVIEW.md" open 'R-001|high|open|R-001'
assert_eq "$(field "$(run "$w" --request review-fix --slug rn)" next)" fix "carry from low does not stop"

# --- 4周目は stop-max-rounds ----------------------------------------------------

w="$tmpd/max"
s="$w/.pistack/sessions"
review "$s/2026-01-01-mx-001-REVIEW.md" superseded 'R-001|high|fixed|-'
review "$s/2026-01-01-mx-002-REVIEW.md" superseded 'R-001|high|fixed|なし'
review "$s/2026-01-01-mx-003-REVIEW.md" superseded 'R-001|high|fixed|なし'
review "$s/2026-01-01-mx-004-REVIEW.md" open 'R-001|high|open|なし'
out="$(run "$w" --request implement --slug mx)"
assert_eq "$(field "$out" next)" stop-max-rounds "fourth round"
assert_eq "$(field "$out" round)" 4 "round count"
# 再開の --start が新しければ、そこから数える。
out="$(run "$w" --request resume --slug mx --start "$s/2026-01-01-mx-003-REVIEW.md")"
assert_eq "$(field "$out" next)" fix "resume counts from --start"
assert_eq "$(field "$out" round)" 2 "round from --start"

# --- regression / question / unclosed -------------------------------------------

w="$tmpd/stops"
s="$w/.pistack/sessions"
review "$s/2026-01-01-st-001-REVIEW.md" partial 'R-001|high|open|-' 'R-002|medium|regression|-'
assert_eq "$(field "$(run "$w" --request implement --slug st)" next)" stop-regression "regression first"
review "$s/2026-01-01-st-001-REVIEW.md" partial 'R-001|medium|question|-'
assert_eq "$(field "$(run "$w" --request implement --slug st)" next)" stop-question "question blocks the exit"
review "$s/2026-01-01-st-001-REVIEW.md" fixed 'R-001|high|fixed|-'
printf '```\n' >>"$s/2026-01-01-st-001-REVIEW.md"
assert_eq "$(field "$(run "$w" --request implement --slug st)" next)" stop-unclosed "unclosed fence"

# --- 引数 -------------------------------------------------------------------------

set +e
bash "$LN" --slug x >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 2 "missing --request"
set +e
run "$tmpd/stops" --request implement --slug nope >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 1 "no REVIEW for the slug"

# --- 手順の文言: 判定の正本はスクリプト ----------------------------------------------

has "$MODE" 'loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once> --slug <slug>'
has "$MODE" 'PdM は周を数えず、前の周の ID を覚えない。'
has "$MODE" 'review-state.sh <最新 REVIEW>` が `state=resolved` を出すことである。'
has "$MODE" 'question が1件でも残れば `state=question` で、ループ出口にしない。'
has "$MODE" '`- 前回: R-###`'
has "$MODE" 'latest-session-file.sh --slug <slug>'
has "$REVIEW_SKILL" '`- 前回: なし`'
has "$REVIEW_SKILL" 'new-review-file.sh --supersede-previous'
has "$ROOT/skills/ichy-review/scripts/new-review-file.sh" '- 前回:'
has "$ROOT/docs/adr/ichy-mode.md" '`- 前回: R-###`'
if grep -qF 'ID が減らない' "$MODE"; then
  fail "ichy-mode should not compare ID strings"
fi
if grep -qF '周の数え方と ID の比較は新しく定義しない' "$ROOT/docs/adr/ichy-mode.md"; then
  fail "ADR-002 should record the comparison key"
fi

echo "test-loop-next: OK"
