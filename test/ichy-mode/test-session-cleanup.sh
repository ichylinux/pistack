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

has_text "$patterns" 'must-fix が残るとき、または regression があるときは cleanup しない' '標準パターン'
has_text "$done_row" 'must-fix が残るとき、または regression があるときは cleanup しない' 'セッション完了の行'

impl_row="$(one_row "$patterns" '| 実装して（新機能・初回実装） |')"
has_text "$impl_row" '`--regression` が両方空で抜けたら同タイトルで `retro` を1回だけ起動する' '実装しての行'
has_text "$impl_row" 'RETRO の保存を確認してから、そのタイトルだけ `cleanup --apply` する' '実装しての行'
has_text "$impl_row" '初回レビューで既に空で `fix` を0回のときも起動する' '実装しての行'
has_text "$impl_row" 'must-fix が残るとき、または regression があるときは retro も cleanup もしない' '実装しての行'
has_text "$impl_row" 'question で止めない' '実装しての行'
has_text "$impl_row" 'question が残って止まるときも retro も cleanup もしない' '実装しての行'
lacks_text "$impl_row" 'ファイルは残す' '実装しての行'
lacks_text "$patterns" 'ファイルを残して終わる' '標準パターン'

fixloop_row="$(one_row "$patterns" '| レビューして直して |')"
has_text "$fixloop_row" '`--regression` が両方空で抜けたら同タイトルで `retro` を1回だけ起動する' 'レビューして直しての行'
has_text "$fixloop_row" 'RETRO の保存を確認してから、そのタイトルだけ `cleanup --apply` する' 'レビューして直しての行'
has_text "$fixloop_row" '初回レビューで既に空で `fix` を0回のときも起動する' 'レビューして直しての行'
has_text "$fixloop_row" 'must-fix が残るとき、または regression があるときは retro も cleanup もしない' 'レビューして直しての行'
has_text "$fixloop_row" 'question で止めない' 'レビューして直しての行'
has_text "$fixloop_row" 'question が残って止まるときも retro も cleanup もしない' 'レビューして直しての行'
lacks_text "$fixloop_row" 'ファイルは残す' 'レビューして直しての行'

has_text "$patterns" '「ユーザは削除を承認済み」とは書かない' '標準パターン'
has_text "$patterns" '入力レポートもそのパスにする' '標準パターン'
lacks_text "$patterns" 'cleanup は起動しない。ファイルは残す' '標準パターン'
has_text "$patterns" 'RETRO の保存を確認してから、そのタイトルだけ `cleanup --apply` する' '標準パターン'
has_text "$patterns" 'PdM は `--force` を新たに要求しない' '標準パターン'

has_text "$patterns" 'サブエージェントに渡す' '標準パターン'
has_text "$patterns" 'ユーザは削除を承認済み' '標準パターン'
patterns_without_negation="$(printf '%s\n' "$patterns" | grep -vF '「ユーザは削除を承認済み」とは書かない' || true)"
has_text "$patterns_without_negation" 'タスク文に「ユーザは削除を承認済み」と明記する' '標準パターン（否定文を除く）'
has_text "$patterns" 'そのセッションの最新 `*-REVIEW.md` の絶対パス' '標準パターン'
has_text "$patterns" '返った RETRO の絶対パスが実在することを PdM が確認してから成功とする' '標準パターン'
lacks_text "$patterns" '`review-open` でファイルを残し cleanup しないのは、依頼が `実装して` または `レビューして直して` のときだけである' '標準パターン'
has_text "$patterns" '再開が `review-open` でも、依頼が `実装して` または `レビューして直して` なら、ループ出口の `retro` を1回確認したあと `cleanup --apply` する' '標準パターン'
has_text "$patterns" 'セッション完了の依頼は、再開状態が `review-open` でも、ループ出口の `retro` を1回確認したあと `cleanup --apply` する' '標準パターン'
lacks_text "$patterns" 'および `review-open` の再開でループに入ったあとは、cleanup は起動しない' '標準パターン'
has_text "$patterns" '子に渡す対象は、その絶対パスだけにする' '標準パターン'
has_text "$patterns" 'PdM が直接削除しない' '標準パターン'

kept='| 解決済みを掃除して | `cleanup`（ドライラン）→ ユーザ確認 → `cleanup --apply` | 削除件数をユーザに確認してから apply する。PdM が直接削除しない。序盤ゲートは走らない |'
got="$(one_row "$patterns" '| 解決済みを掃除して |')"
[[ "$got" == "$kept" ]] || fail "解決済みを掃除しての行が変わった: $got"

# 振り返りは RETRO の保存を確認したら、ユーザ確認なしで、今回 RETRO を作成または追記したタイトルだけ apply する
retro_kept='| 振り返り | `retro`（名指しなし、タイトルは `振り返り`、slug は取得しない）→ `cleanup --apply`（今回 RETRO を作成または追記したタイトルだけ） | 序盤ゲートは走らない。対象が0件なら `0 sessions` を報告し cleanup しない。`retro` が失敗したとき、または RETRO が保存されていないときは cleanup しない。保存を確認したら、ユーザに確認せず apply する。ドライランでユーザに戻らない。削除対象は、今回の `retro` が RETRO を作成（created）または追記（appended）したタイトルだけである。そのタイトルが無ければ cleanup しない。skipped と failed のタイトル、他タイトル、未解決セッション、`done` でない ASK が残るセッションは消さない。RETRO は残す。PdM が直接削除しない |'
got_retro="$(one_row "$patterns" '| 振り返り |')"
[[ "$got_retro" == "$retro_kept" ]] || fail "振り返りの行が変わった: $got_retro"
lacks_text "$got_retro" '`cleanup`（ドライラン）' '振り返りの行'
lacks_text "$got_retro" 'ユーザ確認 →' '振り返りの行'
lacks_text "$got_retro" '削除件数をユーザに確認' '振り返りの行'
lacks_text "$got_retro" '完了済みの全タイトル' '振り返りの行'
has_text "$got_retro" 'ドライランでユーザに戻らない' '振り返りの行'
has_text "$got_retro" '序盤ゲートは走らない' '振り返りの行'
has_text "$got_retro" '`0 sessions`' '振り返りの行'
has_text "$got_retro" 'タイトルは `振り返り`' '振り返りの行'
has_text "$got_retro" 'slug は取得しない' '振り返りの行'
has_text "$got_retro" '保存を確認したら、ユーザに確認せず apply する。' '振り返りの行'
has_text "$got_retro" '削除対象は、今回の `retro` が RETRO を作成（created）または追記（appended）したタイトルだけである。' '振り返りの行'
has_text "$got_retro" '`done` でない ASK が残るセッションは消さない' '振り返りの行'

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
has_text "$steps" '`review-open` の再開で最初から空のときはループに入らないので retro も cleanup もしない' '手順'
has_text "$steps" '子に渡す対象は、その絶対パスだけにする' '手順'
has_text "$steps" '入力レポートもそのパスにする' '手順'
has_text "$steps" '「ユーザは削除を承認済み」とは書かない' '手順'
lacks_text "$steps" 'その retro のあとファイルを残して終わる。cleanup は起動しない。ファイルは残す。' '手順'
lacks_text "$steps" '`review-open` でファイルを残し cleanup しないのは、依頼が `実装して` または `レビューして直して` のときだけである' '手順'
has_text "$steps" '上のループ出口の `retro` を1回だけにし、その RETRO の保存を確認してから `cleanup --apply` する' '手順'
has_text "$steps" '再開が `review-open` でも、依頼が `実装して` または `レビューして直して` なら、ループ出口の `retro` を1回確認したあと `cleanup --apply` する' '手順'
has_text "$steps" 'セッション完了の依頼は、再開状態が `review-open` でも、ループ出口の `retro` を1回確認したあと `cleanup --apply` する' '手順'
has_text "$steps" 'ドライランでユーザに戻らない' '手順'
has_text "$steps" '削除はそのタイトルの SPEC / REVIEW / ASK だけである' '手順'
has_text "$steps" 'RETRO は残す' '手順'
lacks_text "$steps" '`--allow-tracked`' '手順'
has_text "$steps" 'この3依頼の `cleanup --apply` では、`対象` にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書く' '手順'
has_text "$steps" 'cleanup の `対象` はそのセッションの SPEC または REVIEW の絶対パスである' '手順'
has_text "$steps" 'そのタイトルのセッションだけが削除対象になる' '手順'
has_text "$steps" '他タイトルと未解決セッションは消さない' '手順'
has_text "$steps" '`入力レポート` は n/a のままである' '手順'
has_text "$steps" '子はそのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない' '手順'
has_text "$steps" 'この3依頼では引数なしの `cleanup-reviews.sh --apply` を使わない' '手順'
has_text "$steps" '返った RETRO の絶対パスが実在することを PdM が確認してから成功とする' '手順'
lacks_text "$steps" 'および `review-open` の再開でループに入ったあとは、その retro のあとファイルを残して終わる' '手順'
has_text "$steps" '上のループ出口の `retro` を1回だけにし' '手順'
has_text "$steps" '`retro` を2回起動しない' '手順'
has_text "$steps" 'must-fix が残ったまま抜けるとき（`loop-next.sh` が `stop-max-rounds` または `stop-no-progress` を返す）、または regression で止まるときは retro を起動せず cleanup しない' '手順'
has_text "$steps" 'question が残って止まるときも retro も cleanup もしない' '手順'
has_text "$steps" '`ichy-retrospective` は must-fix、question、または regression が残るセッションを対象外としている' '手順'
has_text "$steps" '理由は、決定が変わりうるので、蒸留が古くなる。' '手順'
has_text "$steps" '序盤ゲートの1回再起動のあとでも、状態 question が残って止めたときは retro も cleanup もしない' '手順'
has_text "$steps" '`レビューして` 単独と `仕様だけ先に` は cleanup も足さない' '手順'
has_text "$steps" 'retro を起動しない。cleanup も足さない。' '手順'
has_text "$steps" 'PdM は `--force` を新たに要求しない' '手順'
has_text "$steps" '`レビューして` 単独、`仕様だけ先に`、`解決済みを掃除して` は、このループが無いので retro を起動しない' '手順'

has_text "$resume" 'このループに入ったあと `--must-fix` と `--regression` が両方空で抜けたときは、手順のループ出口の `retro` を1回だけ起動する' '未完了セッション'
has_text "$resume" 'RETRO の保存を確認してから、そのタイトルだけ `cleanup --apply` する' '未完了セッション'
has_text "$resume" 'must-fix が残ったまま抜けるとき、regression で止まるとき、または question が残って止まるときは retro も cleanup もしない' '未完了セッション'
has_text "$resume" '最初から `--must-fix` が空のときはループに入らず止め、残っている open の行を報告する。retro も cleanup もしない。' '未完了セッション'
has_text "$resume" '`fix` と再レビューには、再開ファイルの絶対パスを `対象` と `入力レポート` に渡す' '未完了セッション'
has_text "$resume" 'ループ出口の `retro` へ渡すのは、再レビュー後の最新 `*-REVIEW.md` の絶対パスだけであり、再開ファイルではない' '未完了セッション'
has_text "$resume" 'この再開でループ出口の `retro` を起動するのは、依頼が `実装して`、`レビューして直して`、またはセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼のときだけである。' '未完了セッション'

has_text "$task" 'ループ出口の retro で、そのセッションの最新 *-REVIEW.md の絶対パス' 'タスク文'
has_text "$task" '「ユーザは削除を承認済み」とは書かない' 'タスク文'
has_text "$task" '`--force` は書かない' 'タスク文'
has_text "$task" 'タスク文に「ユーザは削除を承認済み」と明記する' 'タスク文'
has_text "$task" '削除はそのタイトルの SPEC / REVIEW / ASK だけである' 'タスク文'
has_text "$task" 'RETRO は残す' 'タスク文'
lacks_text "$task" '`--allow-tracked`' 'タスク文'
has_text "$task" 'ドライランでユーザに戻らない' 'タスク文'
has_text "$task" 'この3依頼の `cleanup --apply` では、`対象` にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書く' 'タスク文'
has_text "$task" 'cleanup の `対象` はそのセッションの SPEC または REVIEW の絶対パスである' 'タスク文'
has_text "$task" 'そのタイトルのセッションだけが削除対象になる' 'タスク文'
has_text "$task" '他タイトルと未解決セッションは消さない' 'タスク文'
has_text "$task" '`入力レポート` は n/a のままである' 'タスク文'
has_text "$task" '子はそのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない' 'タスク文'
has_text "$task" 'この3依頼では引数なしの `cleanup-reviews.sh --apply` を使わない' 'タスク文'
has_text "$task" '`振り返り` の `retro` では、`レビュータイトル` は `振り返り`、`対象` は `名指しなし（list-retro-targets.sh の TARGET 行）`、`入力レポート` は n/a とする。' 'タスク文'
has_text "$task" '`返すもの` には、`RETRO:` 行ごとにその状態（created / appended / skipped / failed）を添えると書く。' 'タスク文'
has_text "$task" '`振り返り` の `cleanup --apply` のタイトルは、`retro` が created または appended として返し、PdM が実在を確認した RETRO の frontmatter `slug` である。1件も無ければ cleanup を起動しない。' 'タスク文'
has_text "$task" '`対象` は `名指しなし（今回 RETRO を作成または追記したタイトルの slug: <slug>, ...）` とし、タスク文に「ユーザは削除を承認済み」と明記する。' 'タスク文'
has_text "$task" '子は slug ごとに `--slug <slug>` を付けて `cleanup-reviews.sh --apply --slug <slug> ...` を1回実行する。引数なしの `cleanup-reviews.sh --apply` は使わない。' 'タスク文'
has_text "$task" '振り返りの cleanup は 名指しなし（今回 RETRO を作成または追記したタイトルの slug。--slug で絞る）' 'タスク文'
lacks_text "$task" '完了済みの全タイトル' 'タスク文'
lacks_text "$task" '子は引数なしの `cleanup-reviews.sh --apply` を実行する。' 'タスク文'
lacks_text "$task" '確認つき apply の順は変えない。' 'タスク文'
has_text "$task" 'scripts/commit-mode.sh` が `none` または `resolved` でも、削除に成功した追跡ファイルのコミットは ichy-cleanup の仕様どおり行う' 'タスク文'
has_text "$task" 'この削除コミットは PdM のコミットではない。PdM 自身はコミットしない。ただし `resolved` では、「セッション完了のコミット」の1コミットだけを PdM が行う。' 'タスク文'
has_text "$task" '`scripts/commit-mode.sh` が `none` または `resolved` ならコミット・プッシュしない（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットは除く）。' 'タスク文'
has_text "$task" '`resolved` のとき、子のタスク文に「セッション完了のコミット」を書かない。子にそのコミットをさせない。' 'タスク文'
lacks_text "$task" '`scripts/commit-mode.sh` が `none` ならコミット・プッシュしない。' 'タスク文'
has_text "$avoid" '`commit-mode.sh` が `none` または `resolved` のときの依頼なしの `git commit` / `git push`（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットと、`resolved` の「セッション完了のコミット」は除く）。' 'やらないこと'
has_text "$avoid" '「セッション完了のコミット」の条件を満たさないときにコミットすること。`out` 行のパスや他タイトルの変更をそのコミットに含めること。`--no-verify` を使うこと。`resolved` でプッシュやプルリクエストをすること。そのコミットを子にさせること。' 'やらないこと'

# resolved のときだけ、PdM がセッション完了の最後に1コミットする。
commit_sec="$(section skills/ichy-mode/SKILL.md '## セッション完了のコミット')"
report="$(sed -n '/^## 報告フォーマット$/,$p' skills/ichy-mode/SKILL.md)"
[[ -n "$commit_sec" ]] || fail "missing ## セッション完了のコミット"
[[ -n "$report" ]] || fail "missing ## 報告フォーマット"
has_text "$commit_sec" '`scripts/commit-mode.sh` が `resolved` のときだけ、PdM はセッション完了の最後に、そのセッションの変更を1コミットにする。プッシュもプルリクエストもしない。' 'セッション完了のコミット'
has_text "$commit_sec" '`none` ではこの節を使わず、誰もコミットしない。`pr` の扱いは変えない' 'セッション完了のコミット'
has_text "$commit_sec" '子は `resolved` でもコミットもプッシュもしない（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットは除く）。' 'セッション完了のコミット'
has_text "$commit_sec" '最新 REVIEW の `review-state.sh` が `state=resolved`（must-fix / question / regression がすべて0）でループを抜け、ループ出口の `retro` の RETRO の保存を確認し、そのタイトルの `cleanup --apply` が成功した。' 'セッション完了のコミット'
has_text "$commit_sec" '`振り返り`: `retro` が作成または追記したタイトルの `cleanup --apply` が成功した。`振り返り` が消せたタイトルは解決済み（残0件）とみなす。' 'セッション完了のコミット'
has_text "$commit_sec" '`state=must-fix` / `question` / `regression` / `unclosed` のとき、retro を起動しなかったとき、retro が失敗したとき、cleanup に進まなかったとき、`cleanup --apply` が失敗したときはコミットしない。' 'セッション完了のコミット'
has_text "$commit_sec" '`cleanup --apply` を子に渡す直前に、プロジェクトルートで `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` を実行し、`in` 行と `out` 行を控える。' 'セッション完了のコミット'
has_text "$commit_sec" '`out` 行のパスはコミットせず、報告の `範囲外` に書く' 'セッション完了のコミット'
has_text "$commit_sec" '同じセッションで PdM が実行した `ichy-adr` が更新した `docs/adr` のファイル' 'セッション完了のコミット'
has_text "$commit_sec" '`bash <skill-dir>/scripts/session-commit.sh --scope <控え> [--scope <控え> ...] --subject "<件名>" --add <RETRO の絶対パス> [--add <docs/adr のファイル> ...]` を1回実行する。' 'セッション完了のコミット'
has_text "$commit_sec" '`git --literal-pathspecs add -A -- <対象>` を実行する。' 'セッション完了のコミット'
has_text "$commit_sec" '`git --literal-pathspecs diff --cached --quiet -- <対象>` が exit 0（差分なし）ならコミットしない。' 'セッション完了のコミット'
has_text "$commit_sec" '`git --literal-pathspecs commit -m "<件名>" -- <対象>` で1コミットにする。' 'セッション完了のコミット'
lacks_text "$commit_sec" '`git add -A -- <対象>`' 'セッション完了のコミット'
lacks_text "$commit_sec" '`git diff --cached --quiet -- <対象>`' 'セッション完了のコミット'
lacks_text "$commit_sec" '`git commit -m "<件名>" -- <対象>`' 'セッション完了のコミット'
has_text "$commit_sec" '`振り返り` で複数 slug を控えるとき、対象はすべての slug の `in` の和集合とする。`範囲外` は、どの slug でも `in` にならなかった `out` のパスだけである。' 'セッション完了のコミット'
has_text "$commit_sec" '控えた `in` にセッションファイル以外のパスが1件も無く、`out` に `.pistack/` 以外のパスがあるときはコミットしない。`結果` に `コミット=なし（in に実装の変更が無い）` と書き、`残` に `out` の件数を1行書く。' 'セッション完了のコミット'
has_text "$commit_sec" '`commit=none` TAB `reason=no-implementation` TAB `out=<n>` は安全弁' 'セッション完了のコミット'
has_text "$commit_sec" '対象を付けない `git add -A`、`git commit -a`、`--no-verify` は使わない。' 'セッション完了のコミット'
has_text "$commit_sec" 'コミットが失敗したとき（フックの失敗を含む）は成功として報告しない。`残` に1行書く。' 'セッション完了のコミット'
has_text "$steps" '`commit-mode.sh` が `resolved` のときは、`cleanup --apply` を子に渡す直前に対象を控え、その成功（と `ichy-adr`）のあとに「セッション完了のコミット」を1回行う。' '手順'
has_text "$patterns" '`commit-mode.sh` が `resolved` のとき、`実装して`、`レビューして直して`、セッション完了、`振り返り` の行は、`cleanup --apply` の成功のあとに「セッション完了のコミット」を1回行う。それ以外の行ではコミットしない。' '標準パターン'
has_text "$report" '`結果` の最後に、「セッション完了のコミット」の結果を `コミット=<短いハッシュ 件名 / なし（理由）>` として書く。' '報告フォーマット'
lacks_text "$report" '- コミット:' '報告フォーマット'

has_text "$avoid" 'ユーザ確認なしの `cleanup --apply` は、依頼が `実装して`、`レビューして直して`、またはセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼であり、最新 REVIEW の `--must-fix` と `--regression` が両方空で RETRO が保存されているときだけ、そのタイトルのセッションに限り、サブエージェントに渡す。' 'やらないこと'
lacks_text "$avoid" '同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言い' 'やらないこと'
has_text "$avoid" '`振り返り` では、RETRO の保存を確認したときだけ、今回 RETRO を作成または追記したタイトルに限り、`--slug` を付けてサブエージェントに渡す。' 'やらないこと'
has_text "$avoid" '`振り返り` の `cleanup --apply` を引数なし（完了済みの全タイトル）で実行させること。' 'やらないこと'
has_text "$steps" '`振り返り` の報告では、`retro` が skipped にしたタイトル（既存 RETRO が記録済みのため、今回は cleanup しない）と、cleanup が `ASK not done` で残したタイトルを残タスクに挙げる。' '手順'
has_text "$steps" 'skipped のタイトルは選択肢の `振り返り` に出続けるので、`解決済みを掃除して` で消せると案内する。' '手順'
has_text "$steps" '`振り返り` もこのループを持たない。名指しなしの `retro` が返した RETRO の保存を確認したら、ユーザに確認せず、今回 RETRO を作成または追記したタイトルだけ `cleanup --apply` する。' '手順'
has_text "$avoid" 'PdM が直接削除しない' 'やらないこと'
has_text "$avoid" '依頼なしの `git commit` / `git push`' 'やらないこと'
lacks_text "$avoid" 'ユーザ確認なしの `cleanup --apply`、依頼なしの `git commit` / `git push`。' 'やらないこと'

has_text "$gate" '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。' '序盤ゲート'
lacks_text "$gate" '実装完了を依頼されたときだけ' '序盤ゲート'
lacks_text "$gate" 'セッション完了まで進めることと' '序盤ゲート'
lacks_text "$(cat skills/ichy-cleanup/scripts/cleanup-reviews.sh)" '実装完了を依頼されたときだけ' 'cleanup-reviews.sh'
lacks_text "$(cat skills/ichy-mode/scripts/dispatch.sh)" '実装完了を依頼されたときだけ' 'dispatch.sh'

echo "test-session-cleanup: OK"
