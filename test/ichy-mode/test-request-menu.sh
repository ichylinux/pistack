#!/usr/bin/env bash
# request-menu.sh: 依頼なし一覧の番号付けと回答解決を決定的にする。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MENU="$ROOT/skills/ichy-mode/scripts/request-menu.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-request-menu: FAIL: $*" >&2
  exit 1
}

expect_eq() {
  local got="$1" want="$2" what="$3"
  if [[ "$got" != "$want" ]]; then
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got" >&2
    fail "$what"
  fi
}

init_repo() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.email "request-menu@example.com"
  git -C "$1" config user.name "request-menu"
}

write_ask() {
  local dir="$1" file="$2" date="$3" title="$4" status="$5" slug="$6"
  mkdir -p "$dir"
  {
    echo "---"
    echo "title: \"$title\""
    echo "slug: \"$slug\""
    echo "number: 001"
    echo "date: $date"
    echo "interviewer: \"agent\""
    echo "status: $status"
    echo "---"
    echo
    echo "# ASK: $title"
  } >"$dir/$file"
}

write_review_open() {
  local file="$1" slug="$2"
  {
    echo "---"
    echo "title: \"$slug\""
    echo "slug: \"$slug\""
    echo "number: 001"
    echo "date: 2026-12-10"
    echo "status: open"
    echo "---"
    echo
    echo "## 指摘事項"
    echo
    echo "### R-001 [high] x"
    echo "- 状態: open"
    echo "- 場所: README.md:1"
  } >"$file"
}

# --- no open session, empty -> free-text only (no implement / spec-only) ---
A="$tmpd/empty"
init_repo "$A"
mkdir -p "$A/.pistack/sessions"
out="$(cd "$A" && "$MENU" build)"
expect_eq "$out" "$(printf '%s\n%s\n' 'state=no open session' 'prompt=free-text')" \
  "empty no-open build"
print="$(cd "$A" && "$MENU" print)"
expect_eq "$print" "依頼を文章で書いてください。" "empty no-open print"
printf '%s\n' "$print" | grep -qF '実装して' && fail "empty no-open print still has implement label"
printf '%s\n' "$print" | grep -qF '仕様だけ先に' && fail "empty no-open print still has spec-only label"
printf '%s\n' "$out" | grep -qE 'implement|spec-only' && fail "empty no-open build still has implement/spec-only"

res="$(cd "$A" && "$MENU" resolve --answer "レビューして直して")"
[[ "$res" == kind=free-text$'\t'slug=$'\t'path=$'\t'request=レビューして直して ]] || \
  fail "empty no-open free-text resolve: $res"

# --- no open session + ASK only ---
B="$tmpd/ask-only"
init_repo "$B"
S="$B/.pistack/sessions"
write_ask "$S" "2026-12-09-task-memo-001-ASK.md" 2026-12-09 "メモ題" in-progress "task-memo"
out="$(cd "$B" && "$MENU" build)"
want="$(printf 'state=no open session\n1\task\tタスクメモ「メモ題」（2026-12-09）\ttask-memo\t%s\n' \
  "$S/2026-12-09-task-memo-001-ASK.md")"
expect_eq "$out" "$want" "ask-only no-open build"
printf '%s\n' "$out" | grep -qE $'\timplement\t|'$'\tspec-only\t' && \
  fail "ask-only no-open must not include implement/spec-only"
print="$(cd "$B" && "$MENU" print)"
want_print="$(printf '%s\n%s\n' \
  '依頼が指定されていません。番号で答えてください（自由記述も可）。' \
  '1. タスクメモ「メモ題」（2026-12-09）')"
expect_eq "$print" "$want_print" "ask-only print"
res="$(cd "$B" && "$MENU" resolve --answer "1")"
[[ "$res" == kind=ask$'\t'slug=task-memo$'\t'path="$S/2026-12-09-task-memo-001-ASK.md" ]] || \
  fail "ask-only resolve 1: $res"

set +e
res="$(cd "$B" && "$MENU" resolve --answer "9" 2>/dev/null)"
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "invalid number should exit 1"
expect_eq "$res" "reprompt" "invalid number reprompt"

# --- resume ---
C="$tmpd/resume"
init_repo "$C"
S="$C/.pistack/sessions"
mkdir -p "$S"
write_review_open "$S/2026-12-10-open-one-001-REVIEW.md" "open-one"
out="$(cd "$C" && "$MENU" build)"
printf '%s\n' "$out" | head -n1 | grep -qx 'state=resume' || fail "resume state: $out"
printf '%s\n' "$out" | grep -q $'\tresume\t' || fail "resume row missing"
printf '%s\n' "$out" | grep -q $'\timplement\t' || fail "resume implement missing"
printf '%s\n' "$out" | grep -qF '実装して' || fail "resume implement label missing"
printf '%s\n' "$out" | grep -q $'\tspec-only\t' || fail "resume spec-only missing"
printf '%s\n' "$out" | grep -qF '仕様だけ先に' || fail "resume spec-only label missing"
print="$(cd "$C" && "$MENU" print)"
printf '%s\n' "$print" | grep -qF '続き' || fail "resume print missing continue"
res="$(cd "$C" && "$MENU" resolve --answer "2")"
[[ "$res" == kind=implement$'\t'* ]] || fail "resume resolve 2 implement: $res"
res="$(cd "$C" && "$MENU" resolve --answer "3")"
[[ "$res" == kind=spec-only$'\t'* ]] || fail "resume resolve 3 spec-only: $res"

# --- choose ---
D="$tmpd/choose"
init_repo "$D"
S="$D/.pistack/sessions"
mkdir -p "$S"
write_review_open "$S/2026-12-10-alpha-001-REVIEW.md" "alpha"
write_review_open "$S/2026-12-10-beta-001-REVIEW.md" "beta"
git -C "$D" add -A
git -C "$D" -c commit.gpgsign=false commit -q -m "sessions"
out="$(cd "$D" && "$MENU" build)"
printf '%s\n' "$out" | head -n1 | grep -qx 'state=choose' || fail "choose state: $out"
count="$(printf '%s\n' "$out" | grep -c $'\tsession\t' || true)"
[[ "$count" -eq 2 ]] || fail "choose needs 2 sessions: $out"
res="$(cd "$D" && "$MENU" resolve --answer "alpha")"
[[ "$res" == kind=session$'\t'slug=alpha$'\t'* ]] || fail "choose resolve slug: $res"

# --- SKILL.md contracts ---
skill="$ROOT/skills/ichy-mode/SKILL.md"
grep -qF 'request-menu.sh' "$skill" || fail "SKILL.md must name request-menu.sh"
grep -qF 'request-menu.sh print' "$skill" || fail "SKILL.md must tell PdM to print via the script"
grep -qF 'request-menu.sh resolve' "$skill" || fail "SKILL.md must tell PdM to resolve via the script"
grep -qF '手で組み立てない' "$skill" || fail "SKILL.md must forbid hand-built menus"
row="$(awk -F'|' '/no open session/ && /定型の選択肢は出さない/ { print; exit }' "$skill")"
[[ -n "$row" ]] || fail "no open session row must still forbid fixed choices"

echo "test-request-menu: OK"
