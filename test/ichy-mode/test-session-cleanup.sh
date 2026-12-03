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
steps="$(section skills/ichy-mode/SKILL.md '## 手順')"
resume="$(section skills/ichy-mode/SKILL.md '## 未完了セッション')"
task="$(section skills/ichy-mode/SKILL.md '## サブエージェントへのタスク文（テンプレート）')"
[[ -n "$patterns" ]] || fail "missing ## 標準パターン"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"
[[ -n "$gate" ]] || fail "missing ## 序盤ゲート"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$resume" ]] || fail "missing ## 未完了セッション"
[[ -n "$task" ]] || fail "missing ## サブエージェントへのタスク文（テンプレート）"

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
has_text "$done_row" 'ループ出口の `retro` を1回だけ' 'セッション完了の行'
has_text "$done_row" '`retro` を2回起動しない' 'セッション完了の行'
has_text "$done_row" '`retro` → `cleanup --apply`' 'セッション完了の行'
has_text "$done_row" 'そのセッションの最新 `*-REVIEW.md` の絶対パスだけを `retro` に渡す' 'セッション完了の行'
has_text "$done_row" '入力レポートもそのパスである' 'セッション完了の行'
has_text "$done_row" '削除はそのタイトルのセッションだけである' 'セッション完了の行'
lacks_text "$done_row" 'そのタイトルのセッションだけを `retro` に渡し' 'セッション完了の行'

has_text "$patterns" 'must-fix が残るときは cleanup しない' '標準パターン'
has_text "$done_row" 'must-fix が残るときは cleanup しない' 'セッション完了の行'

impl_row="$(one_row "$patterns" '| 実装して（新機能・初回実装） |')"
has_text "$impl_row" 'が空で抜けたら同タイトルで `retro` を1回だけ起動する' '実装しての行'
has_text "$impl_row" 'ファイルは残す' '実装しての行'
has_text "$impl_row" '初回レビューで既に空で `fix` を0回のときも起動する' '実装しての行'
has_text "$impl_row" 'must-fix が残ったまま抜けるときは retro を起動しない' '実装しての行'
has_text "$impl_row" 'question で止めない' '実装しての行'
has_text "$impl_row" 'question が残って止まるときも retro を起動しない' '実装しての行'
lacks_text "$impl_row" 'cleanup' '実装しての行'
has_text "$patterns" 'ファイルを残して終わる' '標準パターン'

fixloop_row="$(one_row "$patterns" '| レビューして直して |')"
has_text "$fixloop_row" 'が空で抜けたら同タイトルで `retro` を1回だけ起動する' 'レビューして直しての行'
has_text "$fixloop_row" 'ファイルは残す' 'レビューして直しての行'
has_text "$fixloop_row" '初回レビューで既に空で `fix` を0回のときも起動する' 'レビューして直しての行'
has_text "$fixloop_row" 'must-fix が残るときは retro を起動しない' 'レビューして直しての行'
has_text "$fixloop_row" 'question が残って止まるときも retro を起動しない' 'レビューして直しての行'

has_text "$patterns" '「ユーザは削除を承認済み」とは書かない' '標準パターン'
has_text "$patterns" '入力レポートもそのパスにする' '標準パターン'
has_text "$patterns" 'cleanup は起動しない。ファイルは残す' '標準パターン'
has_text "$patterns" 'PdM は `--force` を新たに要求しない' '標準パターン'

has_text "$patterns" 'サブエージェントに渡す' '標準パターン'
has_text "$patterns" 'ユーザは削除を承認済み' '標準パターン'
patterns_without_negation="$(printf '%s\n' "$patterns" | grep -vF '「ユーザは削除を承認済み」とは書かない' || true)"
has_text "$patterns_without_negation" 'タスク文に「ユーザは削除を承認済み」と明記する' '標準パターン（否定文を除く）'
has_text "$patterns" 'そのセッションの最新 `*-REVIEW.md` の絶対パス' '標準パターン'
has_text "$patterns" '返った RETRO の絶対パスが実在することを PdM が確認してから成功とする' '標準パターン'
has_text "$patterns" '`review-open` でファイルを残し cleanup しないのは、依頼が `実装して` または `レビューして直して` のときだけである' '標準パターン'
has_text "$patterns" 'セッション完了の依頼は、再開状態が `review-open` でも、ループ出口の `retro` を1回確認したあと `cleanup --apply` する' '標準パターン'
lacks_text "$patterns" 'および `review-open` の再開でループに入ったあとは、cleanup は起動しない' '標準パターン'
has_text "$patterns" '子に渡す対象は、その絶対パスだけにする' '標準パターン'
has_text "$patterns" 'PdM が直接削除しない' '標準パターン'

kept='| 解決済みを掃除して | `cleanup`（ドライラン）→ ユーザ確認 → `cleanup --apply` | 削除件数をユーザに確認してから apply する。PdM が直接削除しない。序盤ゲートは走らない |'
got="$(one_row "$patterns" '| 解決済みを掃除して |')"
[[ "$got" == "$kept" ]] || fail "解決済みを掃除しての行が変わった: $got"

review_only='| レビューして | `review` | 終了する。残件と重要度を返す。序盤ゲートは走らない |'
got_review="$(one_row "$patterns" '| レビューして |')"
[[ "$got_review" == "$review_only" ]] || fail "レビューしての行が変わった: $got_review"
lacks_text "$got_review" 'retro' 'レビューしての行'

respond_only='| 指摘に対応して（既存レポート） | 序盤ゲート → レポート特定 → `fix` | `fix` が返ったら終了する。周回しない。question で止めない |'
got_respond="$(one_row "$patterns" '| 指摘に対応して（既存レポート） |')"
[[ "$got_respond" == "$respond_only" ]] || fail "指摘に対応しての行が変わった: $got_respond"
lacks_text "$got_respond" 'retro' '指摘に対応しての行'

spec_only='| 仕様だけ先に | 序盤ゲート → `execute`（仕様のみ）→ `review` | 実装の `execute` は同じ ASK を `判断:` に渡す。序盤ゲートはやり直さない。SPEC のパスも引き継ぐ |'
got_spec="$(one_row "$patterns" '| 仕様だけ先に |')"
[[ "$got_spec" == "$spec_only" ]] || fail "仕様だけ先にの行が変わった: $got_spec"
lacks_text "$got_spec" 'retro' '仕様だけ先にの行'

has_text "$patterns" '未解決のセッション、他タイトルは消さない' '標準パターン'
has_text "$patterns" '`retro` が失敗したとき、または RETRO が保存されていないときは cleanup しない' '標準パターン'

has_text "$steps" '初回レビューで既に空で `fix` を0回のときも、ループの手順を終えるので起動する' '手順'
has_text "$steps" '`review-open` の再開で最初から空のときはループに入らないので起動しない' '手順'
has_text "$steps" '子に渡す対象は、その絶対パスだけにする' '手順'
has_text "$steps" '入力レポートもそのパスにする' '手順'
has_text "$steps" '「ユーザは削除を承認済み」とは書かない' '手順'
has_text "$steps" 'その retro のあとファイルを残して終わる。cleanup は起動しない。ファイルは残す。' '手順'
has_text "$steps" '`review-open` でファイルを残し cleanup しないのは、依頼が `実装して` または `レビューして直して` のときだけである' '手順'
has_text "$steps" 'セッション完了の依頼は、再開状態が `review-open` でも、ループ出口の `retro` を1回確認したあと `cleanup --apply` する' '手順'
has_text "$steps" '返った RETRO の絶対パスが実在することを PdM が確認してから成功とする' '手順'
lacks_text "$steps" 'および `review-open` の再開でループに入ったあとは、その retro のあとファイルを残して終わる' '手順'
has_text "$steps" '上のループ出口の `retro` を1回だけにし' '手順'
has_text "$steps" '`retro` を2回起動しない' '手順'
has_text "$steps" 'must-fix が残ったまま抜けるとき（最大3周、または前の周と ID が減らない）は retro を起動しない' '手順'
has_text "$steps" 'question が残って止まるときも retro を起動しない' '手順'
has_text "$steps" '`ichy-retrospective` は must-fix または question が open のセッションを対象外としている' '手順'
has_text "$steps" '理由は、決定が変わりうるので、蒸留が古くなる。' '手順'
has_text "$steps" '序盤ゲートの1回再起動のあとでも、状態 question が残って止めたときは retro を起動しない' '手順'
has_text "$steps" 'PdM は `--force` を新たに要求しない' '手順'
has_text "$steps" '`レビューして` 単独、`仕様だけ先に`、`解決済みを掃除して` は、このループが無いので retro を起動しない' '手順'

has_text "$resume" 'このループに入ったあと `--must-fix` が空で抜けたときは、手順のループ出口の `retro` を1回だけ起動する' '未完了セッション'
has_text "$resume" 'must-fix が残ったまま抜けるとき、または question が残って止まるときは retro を起動しない' '未完了セッション'
has_text "$resume" '最初から `--must-fix` が空のときはループに入らず止め、残っている open の行を報告する。retro は起動しない。' '未完了セッション'
has_text "$resume" '`fix` と再レビューには、再開ファイルの絶対パスを `対象` と `入力レポート` に渡す' '未完了セッション'
has_text "$resume" 'ループ出口の `retro` へ渡すのは、再レビュー後の最新 `*-REVIEW.md` の絶対パスだけであり、再開ファイルではない' '未完了セッション'
has_text "$resume" 'この再開でループ出口の `retro` を起動するのは、依頼が `実装して`、`レビューして直して`、またはセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼のときだけである。' '未完了セッション'

has_text "$task" 'ループ出口の retro で、そのセッションの最新 *-REVIEW.md の絶対パス' 'タスク文'
has_text "$task" '「ユーザは削除を承認済み」とは書かない' 'タスク文'
has_text "$task" '`--force` は書かない' 'タスク文'

has_text "$avoid" 'ユーザ確認なしの `cleanup --apply` は、同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言い、最新 REVIEW の `--must-fix` が空で RETRO が保存されているときだけ、そのタイトルのセッションに限り、サブエージェントに渡す。' 'やらないこと'
has_text "$avoid" 'PdM が直接削除しない' 'やらないこと'
has_text "$avoid" '依頼なしの `git commit` / `git push`' 'やらないこと'
lacks_text "$avoid" 'ユーザ確認なしの `cleanup --apply`、依頼なしの `git commit` / `git push`。' 'やらないこと'

has_text "$gate" '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。' '序盤ゲート'
lacks_text "$gate" '実装完了を依頼されたときだけ' '序盤ゲート'
lacks_text "$gate" 'セッション完了まで進めることと' '序盤ゲート'
lacks_text "$(cat skills/ichy-cleanup/scripts/cleanup-reviews.sh)" '実装完了を依頼されたときだけ' 'cleanup-reviews.sh'
lacks_text "$(cat skills/ichy-mode/scripts/dispatch.sh)" '実装完了を依頼されたときだけ' 'dispatch.sh'

echo "test-session-cleanup: OK"
