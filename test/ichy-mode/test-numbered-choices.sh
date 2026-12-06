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
  printf '%s\n' "$1" | grep -qF -- "$2" || fail "$3 should mention: $2"
}

lacks_text() {
  if printf '%s\n' "$1" | grep -qF -- "$2"; then
    fail "$3 still has: $2"
  fi
}

# 番号付きの項目の形（例: 4. `レビューして`）を禁止する。説明文の言及は対象にしない。
lacks_item() {
  if printf '%s\n' "$1" | grep -qE -- "$2"; then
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
gate="$(section "$skill" '## 序盤ゲート')"
avoid="$(section "$skill" '## やらないこと')"

[[ -n "$choices" ]] || fail "missing ## 選択肢の提示"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$pick_sec" ]] || fail "missing ## 未完了セッション"
[[ -n "$gate" ]] || fail "missing ## 序盤ゲート"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"

# --- 選択肢の提示：表示と回答の契約 ---
has_text "$choices" '番号付き箇条書き' '選択肢の提示'
has_text "$choices" 'ホスト固有の対話部品（ダイアログなど）は使わない。' '選択肢の提示'
has_text "$choices" '番号は `1.` から振り' '選択肢の提示'
has_text "$choices" '番号で答えられること、自由記述も受け付けること' '選択肢の提示'
has_text "$choices" '回答は番号を基本にする。' '選択肢の提示'
has_text "$choices" '番号以外の答えは自由記述として受け' '選択肢の提示'
has_text "$choices" '一覧に無い番号' '選択肢の提示'
has_text "$choices" '推測で選ばない。' '選択肢の提示'
has_text "$choices" '選択肢に既定を付けない。' '選択肢の提示'
has_text "$choices" '選んだ選択肢の名前を記録する' '選択肢の提示'

# 対象の場面（依頼が無いとき、choose、序盤ゲート）を明示する
has_text "$choices" '依頼が無いとき（「手順」の1）' '選択肢の提示 scope'
has_text "$choices" '`choose`（「未完了セッション」）' '選択肢の提示 scope'
has_text "$choices" '序盤ゲートの質問（「序盤ゲート」の5）' '選択肢の提示 scope'

# --- 依頼が無いとき：手順1 ---
has_text "$steps" '引数も直前のユーザ発話も無いとき' '手順1'
has_text "$steps" '子を起動せず、作業も始めない。' '手順1'
has_text "$steps" 'origin の取得のあと' '手順1'
has_text "$steps" '番号の答えが選んだ依頼、または番号以外の自由記述の依頼を' '手順1'
has_text "$steps" '次の項目の未完了セッションの自動再開をしない。' '手順1'
has_text "$steps" '番号以外の自由記述の依頼を、以降のこの手順の依頼として扱う。' '手順1 free text'
has_text "$choices" 'どの選択肢にも当たらない答えは、この自由記述で返す。' '選択肢の提示 free text'
lacks_text "$choices" 'として使える。' '選択肢の提示 free text'
has_text "$avoid" '依頼が無いときに、一覧に出していない依頼を PdM が選ぶこと' 'やらないこと'

# --- 状態ごとの一覧（出し分け） ---
table="$choices"
resume_row="$(row "$table" '`resume`')"
choose_row="$(row "$table" '`choose`')"
busy_row="$(row "$table" '`busy`')"
dirty_row="$(row "$table" '`no open session` で未コミットの変更がある')"
clean_row="$(row "$table" '`no open session` で未コミットの変更が無い')"

[[ -n "$resume_row" ]] || fail "missing resume row in 選択肢の提示 table"
[[ -n "$choose_row" ]] || fail "missing choose row"
[[ -n "$busy_row" ]] || fail "missing busy row"
[[ -n "$dirty_row" ]] || fail "missing no-open-session (dirty) row"
[[ -n "$clean_row" ]] || fail "missing no-open-session (clean) row"

# resume は続きを先頭に出す。未コミットがあっても resume の一覧に レビューして は出さない
has_text "$resume_row" '1. `続き`' 'resume row'
has_text "$resume_row" '2. `実装して`' 'resume row'
has_text "$resume_row" '3. `仕様だけ先に`' 'resume row'
lacks_item "$resume_row" '[0-9]\. `レビューして' 'resume row'
# 一覧の部分（最初の「。」まで）に レビューして が出てこないこと
lacks_text "${resume_row%%。*}" 'レビューして' 'resume row list'

# choose は行ごとに番号。続き は番号付きの項目として出さない
has_text "$choose_row" '行ごとに1番号を振る' 'choose row'
has_text "$choose_row" '`dirty` または `clean`' 'choose row'
lacks_item "$choose_row" '[0-9]\. `続き`' 'choose row'

# busy は子を起動しない一覧
has_text "$busy_row" '1. `別の依頼を書く`' 'busy row'
has_text "$busy_row" 'この回答では何も起動しない' 'busy row'

# 未コミットの変更があるときだけ レビューして を出す
has_text "$dirty_row" '1. `レビューして`（未コミットの変更を対象）' 'dirty row'
has_text "$dirty_row" '2. `レビューして直して`' 'dirty row'
has_text "$dirty_row" '5. `解決済みを掃除して`' 'dirty row'

# 未コミットの変更が無いときは レビューして を一覧に入れない
has_text "$clean_row" '1. `実装して`' 'clean row'
has_text "$clean_row" '2. `仕様だけ先に`' 'clean row'
has_text "$clean_row" '3. `解決済みを掃除して`' 'clean row'
lacks_item "$clean_row" '[0-9]\. `レビューして' 'clean row'

# 振り返りは対象が1件以上のときだけ、各一覧の末尾の次の番号
has_text "$choices" '振り返り対象は、`ichy-retrospective` の `list-retro-targets.sh` を引数なしで実行した `TARGET` 行である。' '振り返り対象'
has_text "$choices" '1件以上あるときだけ、上の各一覧の末尾に `振り返り` を足す。' '振り返り対象'
has_text "$choices" '0件のときは足さない。' '振り返り対象'
has_text "$choices" '既存の番号は繰り上げない。' '振り返り対象'
has_text "$resume_row" '振り返り対象が1件以上あるとき 4. `振り返り`' 'resume row'
has_text "$busy_row" '振り返り対象が1件以上あるとき 3. `振り返り`' 'busy row'
has_text "$dirty_row" '振り返り対象が1件以上あるとき 6. `振り返り`' 'dirty row'
has_text "$clean_row" '振り返り対象が1件以上あるとき 4. `振り返り`' 'clean row'
has_text "$choose_row" '振り返り対象が1件以上あるとき、セッション行の次の番号に `振り返り`' 'choose row'
has_text "$choices" '末尾の `振り返り` の番号はパスではなく、その依頼である。' 'choose 振り返り'
has_text "$choices" '自由記述が `振り返り` と完全一致するときは依頼を優先する。' 'choose 振り返り'
has_text "$choices" '自由記述が `振り返り` のときは、行の再選択にせずその依頼として受ける。' 'choose 振り返り'

has_text "$choices" '`.pistack/` を除いた `git status --short`' '未コミット判定'

# 出し分けの判定に使う状態は pick-resume-session.sh の出力だけ
has_text "$choices" '状態は `no open session` / `resume` / `choose` / `busy` のどれか1つである。' '状態'

# 例（番号付き箇条書きの形）
has_text "$choices" '1. `続き`（依頼未指定時の番号付き選択肢）' '例'
has_text "$choices" '振り返り対象が1件以上あるとき、同じ例の末尾は次である。' '例'
has_text "$choices" '0件のときは足さない。' '0件のときは足さない'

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
if printf '%s\n' "$base_example" | grep -qF '振り返り'; then
  fail "0件のときは足さない: 無条件の例に振り返りがある"
fi
example_tail="$(fence_n "$choices" 2)"
example_tail="$(printf '%s\n' "$example_tail" | sed -e '/^$/d')"
[[ "$example_tail" == '4. `振り返り`' ]] || fail "例のコードブロック: ${example_tail}"

# 一覧の振り返りと、子を起動しない規則の例外は両方必要。片方だけなら fail。
exception='`振り返り` を選んだときはこの限りでない（子を起動し、序盤ゲートは始めず、claim は取得しない）'
list_has_retro=1
for row_text in "$resume_row" "$choose_row" "$busy_row" "$dirty_row" "$clean_row"; do
  if ! printf '%s\n' "$row_text" | grep -qF '`振り返り`'; then
    list_has_retro=0
  fi
done
rules_have_exception=1
if ! printf '%s\n' "$steps" | grep -qF -- "$exception"; then
  rules_have_exception=0
fi
if ! printf '%s\n' "$pick_sec" | grep -qF -- "$exception"; then
  rules_have_exception=0
fi
if [[ "$list_has_retro" -eq 1 && "$rules_have_exception" -eq 0 ]]; then
  fail "手順の規則 busy でも子を起動せず: 一覧に振り返りがあるのに例外が無い"
fi
if [[ "$list_has_retro" -eq 0 && "$rules_have_exception" -eq 1 ]]; then
  fail "手順の規則 busy でも子を起動せず: 例外だけがあり各一覧の振り返りが欠けている"
fi
[[ "$list_has_retro" -eq 1 && "$rules_have_exception" -eq 1 ]] || fail "手順の規則 busy でも子を起動せず: 一覧と例外が揃っていない"

require_same_line() { # <text> <rule fragment> <fail label>
  local line
  line="$(printf '%s\n' "$1" | grep -F -- "$2" || true)"
  [[ -n "$line" ]] || fail "$3: 規則の行が無い"
  printf '%s\n' "$line" | grep -qF -- "$exception" || fail "$3: 振り返りを選んだときの例外が同じ行に無い"
}
require_same_line "$steps" 'busy` でも子を起動せず' '手順の規則 busy でも子を起動せず'
require_same_line "$steps" 'choose` では起動しない' '手順の規則 choose では起動しない'
require_same_line "$steps" 'busy` と `choose` では子を起動しない' '手順の規則 busy と choose では子を起動しない'
require_same_line "$pick_sec" 'choose` は止まる' '未完了セッションの規則 choose は止まる'
require_same_line "$pick_sec" '子を起動しない。序盤ゲートを始めない。未コミットの変更には進まない。' '未完了セッションの規則 busy では子を起動しない'

# 手順1は振り返りを受け、序盤ゲートを走らせない
has_text "$steps" '`振り返り` は、一覧にあるときはその番号で受け、自由記述が `振り返り` のときもその依頼として受ける。' '手順1'
has_text "$steps" '`レビューして` 単独と `cleanup` と `振り返り` では序盤ゲートを走らせず、タスクに `判断:` の行を書かない。' '手順1'

# 期待するスクリプトが存在する。新規追加の検出はここではない。
for script_name in dispatch.sh effort-slug.sh fetch-origin.sh quota-fallback.sh session-claim.sh; do
  [[ -f "skills/ichy-mode/scripts/$script_name" ]] || fail "missing ichy-mode script: $script_name"
done

# --- choose：番号で選ぶ ---
has_text "$pick_sec" 'PdM はその行を「選択肢の提示」の番号付き箇条書きで出す。' '未完了セッション choose'
has_text "$pick_sec" 'ユーザの番号が、その番号の行のパスを選ぶ。' '未完了セッション choose'
lacks_text "$pick_sec" 'ユーザの答えが、そのパスを選ぶ。' '未完了セッション choose'

# --- 序盤ゲート：質問を番号付きで出し、回答を選択肢名で記録 ---
has_text "$gate" '質問に選択肢があるときは、「選択肢の提示」の番号付き箇条書きで出す。' '序盤ゲート'
has_text "$gate" '選択肢の無い質問は、番号を振らずに聞く。' '序盤ゲート'
has_text "$gate" '番号で答えられたときは、選んだ選択肢の名前を回答として書く。' '序盤ゲート'

# --- やらないこと ---
has_text "$avoid" '番号付き箇条書き以外の形' 'やらないこと'

# --- ホスト差分にしない ---
lacks_text "$body" 'AskUserQuestion' 'SKILL.md'
lacks_text "$(cat shared/hosts.md)" 'AskUserQuestion' 'shared/hosts.md'
lacks_text "$(cat shared/hosts.md)" '選択肢の提示' 'shared/hosts.md'
lacks_text "$(cat shared/hosts.md)" '番号付き箇条書き' 'shared/hosts.md'

echo "test-numbered-choices: OK"
