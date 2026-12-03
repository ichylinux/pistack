#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-session-cleanup: FAIL: $*" >&2
  exit 1
}

section() {
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() {
  printf '%s\n' "$1" | grep -qF -- "$2" || fail "$3 should mention: $2"
}

lacks_text() {
  if printf '%s\n' "$1" | grep -qF -- "$2"; then
    fail "$3 still has: $2"
  fi
}

one_row() {
  local rows
  rows="$(printf '%s\n' "$1" | grep -F -- "$2" || true)"
  [[ -n "$rows" ]] || fail "missing row: $2"
  [[ "$(printf '%s\n' "$rows" | wc -l | tr -d ' ')" -eq 1 ]] || fail "row is not unique: $2"
  printf '%s\n' "$rows"
}

patterns="$(section skills/ichy-mode/SKILL.md '## 標準パターン')"
avoid="$(section skills/ichy-mode/SKILL.md '## やらないこと')"
gate="$(section skills/ichy-mode/SKILL.md '## 序盤ゲート')"
readme="$(awk '
  /^### ichy-mode$/ { f=1; next }
  /^### / && f { exit }
  f { print }
' README.md)"
[[ -n "$patterns" ]] || fail "missing ## 標準パターン"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"
[[ -n "$gate" ]] || fail "missing ## 序盤ゲート"
[[ -n "$readme" ]] || fail "README.md should have a ### ichy-mode section"

has_text "$patterns" '実装完了を依頼されたときだけ' '標準パターン'
has_text "$patterns" '同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言うことである' '標準パターン'
has_text "$patterns" 'list-findings.sh --must-fix' '標準パターン'
has_text "$patterns" 'そのタイトルのセッションだけ' '標準パターン'
has_text "$patterns" '件数は再確認しない' '標準パターン'
done_row="$(one_row "$patterns" '| セッション完了まで進め、蒸留して SPEC / REVIEW / ASK を消す |')"
has_text "$done_row" 'cleanup --apply' 'セッション完了の行'
has_text "$done_row" '実装完了を依頼されたときだけ' 'セッション完了の行'
has_text "$done_row" 'list-findings.sh --must-fix' 'セッション完了の行'
has_text "$done_row" 'そのタイトルのセッションだけ' 'セッション完了の行'
has_text "$done_row" '件数は再確認しない' 'セッション完了の行'
has_text "$done_row" '`retro`' 'セッション完了の行'
has_text "$done_row" 'RETRO の保存を確認' 'セッション完了の行'
has_text "$done_row" '最大3周' 'セッション完了の行'

has_text "$patterns" 'must-fix が残るときは cleanup しない' '標準パターン'
has_text "$done_row" 'must-fix が残るときは cleanup しない' 'セッション完了の行'

impl_row="$(one_row "$patterns" '| 実装して（新機能・初回実装） |')"
has_text "$impl_row" '実装後は `--must-fix` が空なら終了する' '実装しての行'
has_text "$impl_row" 'ファイルは残す' '実装しての行'
lacks_text "$impl_row" 'cleanup' '実装しての行'
has_text "$patterns" 'ファイルを残して終わる' '標準パターン'

has_text "$patterns" 'サブエージェントに渡す' '標準パターン'
has_text "$patterns" 'ユーザは削除を承認済み' '標準パターン'
has_text "$patterns" 'そのセッションの最新 `*-REVIEW.md` の絶対パス' '標準パターン'
has_text "$patterns" '子に渡す対象は、その絶対パスだけにする' '標準パターン'
has_text "$patterns" 'PdM が直接削除しない' '標準パターン'

kept='| 解決済みを掃除して | `cleanup`（ドライラン）→ ユーザ確認 → `cleanup --apply` | 削除件数をユーザに確認してから apply する。PdM が直接削除しない。序盤ゲートは走らない |'
got="$(one_row "$patterns" '| 解決済みを掃除して |')"
[[ "$got" == "$kept" ]] || fail "解決済みを掃除しての行が変わった: $got"

has_text "$patterns" '未解決のセッション、他タイトルは消さない' '標準パターン'
has_text "$patterns" '`retro` が失敗したとき、または RETRO が保存されていないときは cleanup しない' '標準パターン'

has_text "$avoid" 'ユーザ確認なしの `cleanup --apply` は、同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言い、最新 REVIEW の `--must-fix` が空で RETRO が保存されているときだけ、そのタイトルのセッションに限り、サブエージェントに渡す。' 'やらないこと'
has_text "$avoid" 'PdM が直接削除しない' 'やらないこと'
has_text "$avoid" '依頼なしの `git commit` / `git push`' 'やらないこと'
lacks_text "$avoid" 'ユーザ確認なしの `cleanup --apply`、依頼なしの `git commit` / `git push`。' 'やらないこと'

for needle in \
  '実装完了を依頼されたときだけ' \
  '同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言うことである' \
  'list-findings.sh --must-fix' \
  'そのタイトルのセッションだけ' \
  '件数は再確認しない' \
  'must-fix が残るときは cleanup しない' \
  'ファイルを残して終わる' \
  'ユーザは削除を承認済み' \
  'そのセッションの最新 `*-REVIEW.md` の絶対パス' \
  '子に渡す対象は、その絶対パスだけにする' \
  'PdM が直接削除しない' \
  '未解決のセッション、他タイトルは消さない' \
  'サブエージェントに渡す' \
  '`retro`' \
  'RETRO の保存を確認' \
  'SPEC / REVIEW / ASK の削除' \
  '序盤ゲート' \
  '解決済みを掃除して' \
  'ドライランのあと' \
  '削除件数をユーザに確認'
do
  has_text "$readme" "$needle" 'README ### ichy-mode'
done
lacks_text "$readme" '`cleanup --apply` はドライラン結果をユーザに確認してからサブエージェントに渡す' 'README ### ichy-mode'

has_text "$gate" '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。' '序盤ゲート'
lacks_text "$gate" '実装完了を依頼されたときだけ' '序盤ゲート'
lacks_text "$gate" 'セッション完了まで進めることと' '序盤ゲート'
lacks_text "$(cat skills/ichy-cleanup/scripts/cleanup-reviews.sh)" '実装完了を依頼されたときだけ' 'cleanup-reviews.sh'
lacks_text "$(cat skills/ichy-mode/scripts/dispatch.sh)" '実装完了を依頼されたときだけ' 'dispatch.sh'

echo "test-session-cleanup: OK"
