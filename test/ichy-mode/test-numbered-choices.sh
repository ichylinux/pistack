#!/usr/bin/env bash
# PdM がユーザに選択肢付きで聞く場面は、番号付き箇条書きで出し、番号で答えられること。
# 依頼が無いときの一覧は、状態（no open session / resume / choose / busy）と未コミットの変更で出し分ける。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-numbered-choices: FAIL: $*" >&2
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
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

lacks_text() {
  if grep -qF -- "$2" <<<"$1"; then
    fail "$3 still has: $2"
  fi
}

# 番号付きの項目の形（例: 4. `レビューして`）を禁止する。説明文の言及は対象にしない。
lacks_item() {
  if grep -qE -- "$2" <<<"$1"; then
    fail "$3 still has a numbered item matching: $2"
  fi
}

row() { # <section text> <row key prefix>
  printf '%s\n' "$1" | grep -F -- "| $2" | head -1
}

skill="skills/ichy-mode/SKILL.md"
body="$(cat "$skill")"
choices="$(section "$skill" '## 選択肢の提示')"
steps="$(section "$skill" '## 手順')"
pick_sec="$(section "$skill" '## 未完了セッション')"
gate="$(section "$skill" '## セッショントーク')"
avoid="$(section "$skill" '## やらないこと')"

[[ -n "$choices" ]] || fail "missing ## 選択肢の提示"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$pick_sec" ]] || fail "missing ## 未完了セッション"
[[ -n "$gate" ]] || fail "missing ## セッショントーク"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"

# --- 選択肢の提示：表示と回答の契約 ---
has_text "$choices" '番号付き箇条書き' '選択肢の提示'
has_text "$choices" 'ハーネス固有の対話部品（ダイアログなど）は使わない。' '選択肢の提示'
has_text "$choices" '番号は `1.` から振り' '選択肢の提示'
has_text "$choices" '番号で答えられること、自由記述も受け付けること' '選択肢の提示'
has_text "$choices" '回答は番号を基本にする。' '選択肢の提示'
has_text "$choices" '番号以外は自由記述として受け' '選択肢の提示'
has_text "$choices" '一覧に無い番号' '選択肢の提示'
has_text "$choices" '推測で選ばない。' '選択肢の提示'
has_text "$choices" '選択肢に既定を付けない。' '選択肢の提示'
has_text "$choices" '依頼が無いときの一覧で選べるのは1件だけ。' '複数選択'
has_text "$choices" 'は指示エラーとし、どれも始めない。' '複数選択'
has_text "$choices" '複数のタスクは端末で `ichy-durable` で進めることを伝え' '複数選択'
has_text "$choices" '番号を1つずつに分けて `resolve` に渡さない。' '複数選択'
has_text "$choices" '選んだ選択肢の名前を記録する' '選択肢の提示'

# 対象の場面（依頼が無いとき、choose、セッショントーク）を明示する
has_text "$choices" '依頼が無いとき（「手順」の1）' '選択肢の提示 scope'
has_text "$choices" '`choose`（「未完了セッション」）' '選択肢の提示 scope'
has_text "$choices" 'セッショントークの質問（「セッショントーク」の5）' '選択肢の提示 scope'
has_text "$choices" '報告の `次` で選ばせる判断（「報告フォーマット」）' '選択肢の提示 scope'

# 報告の `次` で選ばせる判断も番号付きにする
has_text "$body" '`次` で選択肢付きの判断を求めるときは、「選択肢の提示」の番号付き箇条書きにする。' '報告フォーマット 次'
has_text "$body" '番号の無い箇条書きで選択肢を並べない。' '報告フォーマット 次'

# 候補が2つ以上あるときは散文で並べない（`〜なら A、〜なら B` を禁じる）
has_text "$choices" '候補が2つ以上あるときは番号付き一覧だけ。' '選択肢の提示 散文禁止'
has_text "$choices" '散文で並べない。' '選択肢の提示 散文禁止'
has_text "$choices" '候補が1つだけなら、番号を振らず1行で書いてよい。' '選択肢の提示 単一候補'
has_text "$body" '`次` の行に候補の依頼を散文で並べない。' '報告フォーマット 次 散文禁止'
has_text "$body" '候補が2つ以上あるときは、`次` の行は何を決めるかだけにし、候補の依頼は下の番号付きの一覧にだけ書く。' '報告フォーマット 次 散文禁止'
has_text "$body" 'この行に候補を書かず、何を決めるかだけを1行で書いて、下に番号付きの一覧を置く。' '報告フォーマット 次のテンプレート'
has_text "$avoid" '「選択肢の提示」に反すること' 'やらないこと 散文禁止'

# --- 依頼が無いとき：手順1 ---
has_text "$steps" 'どちらも無いときは、起動せず作業も始めない。' '手順1'
has_text "$steps" '起動せず作業も始めない。' '手順1'
has_text "$steps" '起動時の処理のあと' '手順1'
has_text "$steps" '番号が選んだ依頼、または番号以外の自由記述を' '手順1'
has_text "$steps" 'ユーザが書いたので自動再開しない。' '手順1'
has_text "$steps" '番号が選んだ依頼、または番号以外の自由記述を以降の依頼とする。' '手順1 free text'
has_text "$choices" 'どの選択肢にも当たらない答えは、この自由記述で返す。' '選択肢の提示 free text'
lacks_text "$choices" 'として使える。' '選択肢の提示 free text'
has_text "$avoid" '一覧に出していない依頼を PdM が選ぶこと' 'やらないこと'

# --- 状態ごとの一覧（出し分け） ---
table="$choices"
resume_row="$(row "$table" '`resume`')"
choose_row="$(row "$table" '`choose`')"
busy_row="$(row "$table" '`busy`')"
noopen_row="$(row "$table" '`no open session`')"

[[ -n "$resume_row" ]] || fail "missing resume row in 選択肢の提示 table"
[[ -n "$choose_row" ]] || fail "missing choose row"
[[ -n "$busy_row" ]] || fail "missing busy row"
[[ -n "$noopen_row" ]] || fail "missing no-open-session row"

# resume は未完了セッションを全件並べ、再開する1件を先頭に置く。定型の選択肢は出さない
# 未コミットがあっても resume の一覧に レビューして は出さない
has_text "$resume_row" '未完了を全件、行ごとに1番号。' 'resume row'
has_text "$resume_row" '`dirty` または `clean`、絶対パス（`choose` と同じ形）' 'resume row'
has_text "$resume_row" '先頭は `pick-resume-session.sh` が返す再開する1件。続く行は `list-open-sessions.sh` の順。' 'resume row'
has_text "$resume_row" '定型の選択肢は出さない。' 'resume row'
for fixed in '`続き`' '`実装して`' '`仕様だけ先に`'; do
  lacks_text "$resume_row" "$fixed" 'resume row'
done
lacks_text "$choices" '`implement`' 'kind の語彙'
lacks_text "$choices" '`spec-only`' 'kind の語彙'
has_text "$choices" '（kind は `ask` / `resume` / `session` / `handoff` / `other-request` / `wait` / `retro` / `adr` / `cleanup`）' 'kind の語彙'
has_text "$choices" '`list-retros.sh` を引数なしで実行した' 'list-retros.sh の呼び出し'
has_text "$choices" 'セッション行を選んだときの依頼は、題名の無い `続き`。' 'resume の答え'
has_text "$choices" '番号以外の自由記述は、`resume` では依頼（slug やパスに一致しても行を選ばない）。' 'resume の自由記述'
has_text "$steps" '`resume` のセッション行は、題名の無い `続き` とする（「選択肢の提示」）。' '手順1 resume'
lacks_item "$resume_row" '[0-9]\. `レビューして' 'resume row'
# 一覧の部分（最初の「。」まで）に レビューして が出てこないこと
lacks_text "${resume_row%%。*}" 'レビューして' 'resume row list'

# choose は行ごとに番号。続き は番号付きの項目として出さない
has_text "$choose_row" '行ごとに1番号' 'choose row'
has_text "$choose_row" '`dirty` または `clean`' 'choose row'
lacks_item "$choose_row" '[0-9]\. `続き`' 'choose row'

# busy は保持中セッションの引き継ぎ行と、サブエージェントを起動しない定型
has_text "$busy_row" '引き継ぐ' 'busy row handoff'
has_text "$busy_row" 'acquire --slug <slug> --steal' 'busy row steal'
has_text "$busy_row" '`別の依頼を書く`' 'busy row'
has_text "$busy_row" '何も起動しない' 'busy row wait'

# no open session は定型の選択肢を出さない（未コミットの変更の有無にかかわらず）
for fixed in '`レビューして`' '`レビューして直して`' '`実装して`' '`仕様だけ先に`' '`解決済みを掃除して`'; do
  lacks_text "$noopen_row" "$fixed" 'no-open-session row'
done
lacks_item "$noopen_row" '[0-9]\. `' 'no-open-session row'
has_text "$noopen_row" 'ASK の行が1件以上あるとき、その行を先頭に番号付きで出す。' 'no-open-session row'
has_text "$noopen_row" '振り返り対象が1件以上あるとき、ASK の次の番号に `振り返り`。' 'no-open-session row'
has_text "$noopen_row" '残っている RETRO が1件以上あるとき、末尾（`振り返り` があればその次）に `ADRにまとめる`。' 'no-open-session row'
has_text "$noopen_row" 'ASK も振り返り対象も残っている RETRO も消せる取りやめた ASK も0件なら、番号付き一覧を出さず、依頼を文章で書くよう1行だけ出して待つ' 'no-open-session row'
has_text "$choices" '一覧の出し分けには使わない。' '未コミット判定'

# 振り返りは対象が1件以上のときだけ、各一覧の末尾の次の番号
has_text "$choices" '振り返り対象は、`list-retro-targets.sh` を引数なしで実行した `TARGET` 行。' '振り返り対象'
has_text "$choices" '1件以上あるときだけ各一覧の末尾に `振り返り` を足す。' '振り返り対象'
has_text "$choices" '0件なら足さない。' '振り返り対象'
has_text "$choices" '他の番号は変えない。' '振り返り対象'
has_text "$resume_row" '振り返り対象が1件以上なら、セッション行の次に `振り返り`' 'resume row'
has_text "$busy_row" '末尾の次に `振り返り`' 'busy row'
has_text "$choose_row" '振り返り対象が1件以上なら、セッション行の次に `振り返り`' 'choose row'
has_text "$choices" '末尾の `振り返り`、`ADRにまとめる`、`解決済みを掃除して` はパスではなくその依頼。' 'choose 振り返り'
has_text "$choices" '自由記述が `振り返り` と完全一致するときは依頼を優先し、行の再選択にしない。' 'choose 振り返り'

# AC-004 [unit]: 残っている RETRO があるときだけ、全状態の一覧の末尾（振り返りの次）に ADRにまとめる を足す
has_text "$choices" '残っている RETRO は、`list-retros.sh` を引数なしで実行した出力行' '残っている RETRO'
has_text "$choices" '1行以上なら、全状態の一覧の末尾（`振り返り` があればその次、無ければその一覧の次）に `ADRにまとめる` を足す。' 'ADRにまとめる 追加条件'
has_text "$choices" '既存の番号と名前は変えない。' 'ADRにまとめる 既存維持'
has_text "$choices" '選んだとき（自由記述が `ADRにまとめる` のときも同じ）は、パス指定なし（残っている RETRO 全件）でインライン実行する（「ADR」）。' 'ADRにまとめる インライン実行'
has_text "$resume_row" '残っている RETRO が1件以上なら、末尾（`振り返り` があればその次）に `ADRにまとめる`' 'resume row ADR'
has_text "$choose_row" '残っている RETRO が1件以上なら、末尾（`振り返り` があればその次）に `ADRにまとめる`' 'choose row ADR'
has_text "$busy_row" '末尾（`振り返り` があればその次）に `ADRにまとめる`' 'busy row ADR'
has_text "$choices" '末尾の `振り返り`、`ADRにまとめる`、`解決済みを掃除して` はパスではなくその依頼。' 'choose ADRにまとめる 番号'
has_text "$choices" '自由記述が `ADRにまとめる` と完全一致するときも同じ。' 'choose ADRにまとめる 依頼'

has_text "$choices" '`.pistack/` を除いた `git status --short`' '未コミット判定'

# 出し分けの判定に使う状態は pick-resume-session.sh の出力だけ
has_text "$choices" 'stdout の1行目は `state=<no open session|resume|choose|busy>`。' '状態'

# 例（番号付き箇条書きの形）
has_text "$choices" '1. review-open foo dirty /abs/.pistack/sessions/2026-12-01-foo-002-REVIEW.md' '例'
has_text "$choices" '2. spec-pending bar clean /abs/.pistack/sessions/2026-12-02-bar-001-SPEC.md' '例'
# 例の番号付きの行に定型の 続き / 実装して / 仕様だけ先に は無い
lacks_item "$choices" '^[0-9]+\. `(続き|実装して|仕様だけ先に)`' '例'
has_text "$choices" '0件なら足さない。' '0件のときは足さない'

fence_n() { # <text> <1-based fence index>
  awk -v n="$2" '
    /^```/ {
      if (infence) { infence=0; next }
      infence=1; c++; next
    }
    infence && c==n { print }
  ' <<<"$1"
}

base_example="$(fence_n "$choices" 1)"
if grep -qF '振り返り' <<<"$base_example"; then
  fail "0件のときは足さない: 無条件の例に振り返りがある"
fi
# 例示の再掲は先頭の例と、依頼が無いときの定型1行だけ残す。
empty_example="$(fence_n "$choices" 2)"
empty_example="$(printf '%s\n' "$empty_example" | sed -e '/^$/d')"
[[ "$empty_example" == '依頼を文章で書いてください。' ]] || fail "no open session の例（0件）が違う: ${empty_example}"

# 一覧の振り返りと、サブエージェントを起動しない規則の例外は両方必要。片方だけなら fail。
exception='`振り返り` を選んだときはこの限りでない（起動し、セッショントークは始めず、claim は取らない）'
list_has_retro=1
for row_text in "$resume_row" "$choose_row" "$busy_row" "$noopen_row"; do
  if ! grep -qF '`振り返り`' <<<"$row_text"; then
    list_has_retro=0
  fi
done
rules_have_exception=1
if ! grep -qF -- "$exception" <<<"$steps"; then
  rules_have_exception=0
fi
# 例外の全文は手順1だけにあり、未完了セッションは手順1を指す。
pointer='`振り返り`、`ADRにまとめる`、`解決済みを掃除して` の例外は手順の1に従う'
if ! grep -qF -- "$pointer" <<<"$pick_sec"; then
  rules_have_exception=0
fi
if [[ "$list_has_retro" -eq 1 && "$rules_have_exception" -eq 0 ]]; then
  fail "手順の規則 busy でもサブエージェントを起動せず: 一覧に振り返りがあるのに例外が無い"
fi
if [[ "$list_has_retro" -eq 0 && "$rules_have_exception" -eq 1 ]]; then
  fail "手順の規則 busy でもサブエージェントを起動せず: 例外だけがあり各一覧の振り返りが欠けている"
fi
[[ "$list_has_retro" -eq 1 && "$rules_have_exception" -eq 1 ]] || fail "手順の規則 busy でもサブエージェントを起動せず: 一覧と例外が揃っていない"

require_same_line() { # <text> <rule fragment> <fail label> [<expected>]
  local line want="${4:-$exception}"
  line="$(printf '%s\n' "$1" | grep -F -- "$2" || true)"
  [[ -n "$line" ]] || fail "$3: 規則の行が無い"
  grep -qF -- "$want" <<<"$line" || fail "$3: 振り返りを選んだときの例外が同じ行に無い"
}
has_text "$steps" 'busy` でも起動せず' '手順の規則 busy でもサブエージェントを起動せず'
has_text "$steps" "$exception" '手順の規則 busy でもサブエージェントを起動せず'
require_same_line "$pick_sec" 'choose` は止まる' '未完了セッションの規則 choose は止まる' "$pointer"
require_same_line "$pick_sec" 'それ以外の `busy` 停止時は起動しない。セッショントークを始めない。未コミットには進まない。' '未完了セッションの規則 busy ではサブエージェントを起動しない' "$pointer"

# 手順1は振り返りと ADRにまとめる を受け、セッショントークを走らせない
has_text "$steps" '`振り返り` は一覧の番号でも、自由記述が `振り返り` でもその依頼。' '手順1'
has_text "$steps" '`ADRにまとめる` も同じ。' '手順1 ADRにまとめる'
has_text "$steps" '`レビューして` 単独、`cleanup`、`振り返り` ではセッショントークを走らせず、`判断:` を書かない。' '手順1'
has_text "$steps" '`ADRにまとめる` もセッショントークを走らせない（起動しない）。' '手順1 ADRにまとめる セッショントーク'
has_text "$steps" '`no open session` で ASK も振り返り対象も残っている RETRO も消せる取りやめた ASK も0件なら、番号付き一覧を出さず、依頼を文章で書くよう1行だけ出して待つ' '手順1 0件'

# AC-004 [unit]: 一覧の ADRにまとめる と、choose / busy / ADR 節のインライン実行契約が揃っていること
adr_sec="$(section "$skill" '## ADR')"
commit_sec="$(section "$skill" '## セッション完了のコミット')"
seat_sec="$(section "$skill" '## 席を外せる一言')"
adr_rule='`ADRにまとめる` を選んだときは、起動せず、セッショントークも始めず、claim も取らず、パス指定なし（残っている RETRO 全件）でインライン実行する（「ADR」）。'
adr_pointer='`振り返り`、`ADRにまとめる`、`解決済みを掃除して` の例外は手順の1に従う'
has_text "$steps" "$adr_rule" '手順の規則 ADRにまとめる'
require_same_line "$pick_sec" 'choose` は止まる' '未完了セッション choose ADRにまとめる' "$adr_pointer"
require_same_line "$pick_sec" 'それ以外の `busy` 停止時は起動しない。セッショントークを始めない。未コミットには進まない。' '未完了セッション busy ADRにまとめる' "$adr_pointer"
has_text "$pick_sec" '`振り返り`、`ADRにまとめる`、`解決済みを掃除して` では取得しない。' '未完了セッション claim ADRにまとめる'
has_text "$adr_sec" '一覧で `ADRにまとめる` が選ばれたとき（自由記述が `ADRにまとめる` のときも同じ）は、`ichy-adr` の SKILL.md に従い、パス指定なし（残っている RETRO 全件）でインライン実行する。サブエージェントには渡さない。' 'ADR 節 インライン実行'
has_text "$adr_sec" 'このスキルの役割には加えない。' 'ADR 節 役割不追加'
has_text "$adr_sec" '単独の `ADRにまとめる` では「セッション完了のコミット」は行わない。' 'ADR 節 コミットしない'
has_text "$commit_sec" '他の依頼（`レビューして`、`指摘に対応して`、`仕様だけ先に`、`解決済みを掃除して`、`ADRにまとめる`）でもこのコミットを行わない。' 'セッション完了のコミット ADRにまとめる'
has_text "$commit_sec" '`ADRにまとめる` でも `ichy-adr` 自身は自身の変更を1コミットする（「ADR」）。' 'セッション完了のコミット ADRにまとめる ichy-adr のコミット'
has_text "$seat_sec" '`ADRにまとめる` では出さない（サブエージェントを起動しない）。' '席を外せる一言 ADRにまとめる'

# 期待するスクリプトが存在する。新規追加の検出はここではない。
for script_name in dispatch.sh effort-slug.sh fetch-origin.sh pistack-layout.sh quota-fallback.sh session-claim.sh; do
  [[ -f "skills/ichy-mode/scripts/$script_name" ]] || fail "missing ichy-mode script: $script_name"
done

# --- choose：番号で選ぶ ---
has_text "$pick_sec" 'その行を「選択肢の提示」の番号付き箇条書きで出す。' '未完了セッション choose'
has_text "$pick_sec" 'ユーザの番号が、その番号の行のパスを選ぶ。' '未完了セッション choose'
lacks_text "$pick_sec" 'ユーザの答えが、そのパスを選ぶ。' '未完了セッション choose'

# --- セッショントーク：質問を番号付きで出し、回答を選択肢名で記録 ---
has_text "$gate" '質問に選択肢があるときは、「選択肢の提示」の番号付き箇条書きで出す。' 'セッショントーク'
has_text "$gate" '選択肢の無い質問は、番号を振らずに聞く。' 'セッショントーク'
has_text "$gate" '番号で答えられたときは、選んだ選択肢の名前を回答として書く。' 'セッショントーク'

# --- やらないこと ---
has_text "$avoid" '「選択肢の提示」に反すること' 'やらないこと'

# --- ハーネス差分にしない ---
lacks_text "$body" 'AskUserQuestion' 'SKILL.md'
lacks_text "$(cat shared/hosts.md)" 'AskUserQuestion' 'shared/hosts.md'
lacks_text "$(cat shared/hosts.md)" '選択肢の提示' 'shared/hosts.md'
lacks_text "$(cat shared/hosts.md)" '番号付き箇条書き' 'shared/hosts.md'

# --- タスクメモ（ASK の行）：先頭、全状態、番号のずれ、選んだときの動作 ---
has_text "$choices" 'タスクメモ（ASK の行）は、依頼が無いときの一覧の先頭に置く。' 'ASK 先頭'
has_text "$choices" '`in-progress` のものと、`ready`（ヒアリングを終え、実装を待つ ASK）で同じ slug の SPEC が無いもの。' 'ASK status'
lacks_text "$choices" '`status` が `in-progress` のものだけである。' 'ASK status'
has_text "$choices" '`done` と `abandoned` は出さない。' 'ASK status'
has_text "$choices" 'SPEC と REVIEW を持つセッションの ASK も含める。' 'ASK SPEC/REVIEW'
has_text "$choices" 'bash <ichy-cleanup-dir>/scripts/list-in-progress-asks.sh' 'ASK 列挙スクリプト'
has_text "$choices" '`タスクメモ「<タイトル>」（<日付>）`' 'ASK 行の形'
has_text "$choices" '`no open session`、`resume`、`choose`、`busy` のすべてで出す。' 'ASK 全状態'
has_text "$choices" '表の番号は ASK の行が0件のときの番号。' 'ASK 番号'
has_text "$choices" 'k 件あるとき、表の番号（`振り返り` を含む）はすべて k だけ後ろにずれる。' 'ASK 番号のずれ'
has_text "$choices" '依頼は `実装して`、題名はその ASK の `title`。' 'ASK 選んだときの依頼'
has_text "$choices" '同じ slug の `status: in-progress` の ASK の続きから進め' 'ASK セッショントークの続き'
has_text "$choices" 'ASK の行を選んだときは、どの状態でも、その slug を `session-claim.sh acquire --slug <slug>` で取得できたときだけセッショントークを始める（`ready` なら `execute` を起動する）。' 'ASK claim 全状態'
has_text "$choices" '`--steal` は付けない。' 'ASK busy 奪わない'
has_text "$choices" '`choose` で ASK の行を選んだときは、`choose` の停止の対象にしない。' 'ASK choose 例外'
has_text "$choices" '番号以外の自由記述は、セッション行の slug か絶対パスに一致するときだけその行を選ぶ。ASK の行は自由記述では選ばず、番号で選ぶ。' 'choose 自由記述と ASK の行'
has_text "$choices" '件数に上限は無く、全件出す。' 'ASK 上限'
has_text "$pick_sec" '`choose` と `busy` では取得しない。ASK の行を選んだときは、どの状態でもその slug を取得する' 'claim の ASK 例外'
has_text "$gate" 'ASK の行（タスクメモ）を選んだとき（「選択肢の提示」）は、一覧が空かどうかにかかわらず、その ASK に続きを書く。' 'セッショントーク ASK の行（一覧が空）'
has_text "$gate" '--status ready` か `--status done` を実行し（通常 `ready`）、exit 0 を確かめ、`判断:` にそのパスを渡して起動する' 'セッショントーク ASK の行（全問回答済み）'
has_text "$gate" '（ASK の行を選んだときは、この段を使わず、下の「ASK の行を選んだとき」に従う）' 'セッショントーク 手順4'
has_text "$pick_sec" 'ASK の行は、保持の有無にかかわらず一覧に出す。' 'ASK busy 一覧'
has_text "$pick_sec" 'この停止の対象ではなく「選択肢の提示」に従う。' 'ASK choose 停止'
has_text "$steps" 'ASK の行は一覧に出している依頼なので、選ばれた行は `実装して` とする。' 'ASK 手順1'
# --- 消せる取りやめた ASK があるときだけ、全状態の最後に 解決済みを掃除して を足す ---
has_text "$choices" '1件以上なら、一覧の最後（`ADRにまとめる` があればその次）に `解決済みを掃除して` を足す。' '解決済みを掃除して 追加条件'
has_text "$choices" '確認の前に `cleanup --apply` を起動しない。' '解決済みを掃除して 確認'
cleanup_pointer='`振り返り`、`ADRにまとめる`、`解決済みを掃除して` の例外は手順の1に従う'
has_text "$steps" '`解決済みを掃除して` を選んだときは、どの状態でもセッショントークを始めず claim も取らず、PdM がドライランし、確認のあと `cleanup --apply` を起動する。' '手順の規則 解決済みを掃除して'
require_same_line "$pick_sec" 'choose` は止まる' '未完了セッション choose 解決済みを掃除して' "$cleanup_pointer"
require_same_line "$pick_sec" 'それ以外の `busy` 停止時は起動しない。セッショントークを始めない。未コミットには進まない。' '未完了セッション busy 解決済みを掃除して' "$cleanup_pointer"
has_text "$pick_sec" '`振り返り`、`ADRにまとめる`、`解決済みを掃除して` では取得しない。' '未完了セッション claim 解決済みを掃除して'

echo "test-numbered-choices: OK"
