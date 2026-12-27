#!/usr/bin/env bash
# セッショントークのあと、最初に自律走行に入る直前（サブエージェントの起動か、自分でやるステップ）に出す一文の契約テスト。
# スキルに書くのは意味と出す条件だけである。文言は固定しない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-leave-seat: FAIL: $*" >&2
  exit 1
}

section() {
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^```/ { fence = !fence }
    f && !fence && /^## / { exit }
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

require_count() {
  local text="$1" needle="$2" want="$3" where="$4" n
  n="$(printf '%s\n' "$text" | grep -cF -- "$needle" || true)"
  n="${n//[[:space:]]/}"
  [[ "$n" == "$want" ]] || fail "$where should have [$needle] x${want}, got ${n}"
}

expect_drop_fails() {
  local label="$1" text="$2" needle="$3" rc bad
  bad="${text/"$needle"/}"
  [[ "$bad" != "$text" ]] || fail "fixture needle absent: $needle"
  set +e
  (
    has_text "$bad" "$needle" "$label"
  ) >/dev/null 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label fixture without [$needle] should exit 1 (got ${rc})"
}

expect_count_drop_fails() {
  local text="$1" needle="$2" want="$3" where="$4" rc bad
  bad="${text/"$needle"/}"
  [[ "$bad" != "$text" ]] || fail "fixture needle absent: $needle"
  set +e
  (
    require_count "$bad" "$needle" "$want" "$where"
  ) >/dev/null 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$where fixture drop [$needle] should exit 1 (got ${rc})"
}

labeled_items() {
  printf '%s\n' "$1" | sed -n 's/^- \([^:]*\):.*/\1/p'
}

expect_report_items() {
  local got want
  got="$(labeled_items "$1")"
  want="$(printf '%s\n' 依頼 結果 コミット 実行 モデル レポート 残 他 範囲外 次)"
  [[ "$got" == "$want" ]] || fail "報告フォーマット items differ
got:
${got}
want:
${want}"
}

text_fence() {
  awk '
    $0 == "```text" { f=1; next }
    f && $0 == "```" { exit }
    f { print }
  '
}

expect_report_template() {
  local block bullets n prefixes want_prefixes next_line want_next
  block="$(printf '%s\n' "$1" | text_fence)"
  [[ -n "$block" ]] || fail "報告フォーマット has no text fence"
  bullets="$(printf '%s\n' "$block" | grep '^- ' || true)"
  n="$(printf '%s\n' "$bullets" | grep -c . || true)"
  n="${n//[[:space:]]/}"
  [[ "$n" == "10" ]] || fail "報告テンプレートの行数が10ではない (got ${n})
${bullets}"
  prefixes="$(printf '%s\n' "$bullets" | sed -n 's/^\(- [^:]*:\).*/\1/p')"
  want_prefixes="$(printf '%s\n' '- 依頼:' '- 結果:' '- コミット:' '- 実行:' '- モデル:' '- レポート:' '- 残:' '- 他:' '- 範囲外:' '- 次:')"
  [[ "$prefixes" == "$want_prefixes" ]] || fail "報告テンプレートの接頭辞が違う
got:
${prefixes}
want:
${want_prefixes}"
  next_line="$(printf '%s\n' "$bullets" | grep '^- 次:' || true)"
  want_next='- 次: <実装して、仕様だけ先に、レビューして直して、指摘に対応して、はなし。セッショントークを打ち切ったとき、または同じサブエージェントが2回止まったときだけ、その内容。候補が2つ以上あるときは、この行に候補を書かず、何を決めるかだけを1行で書いて、下に番号付きの一覧を置く。無ければなし>'
  [[ "$next_line" == "$want_next" ]] || fail "報告テンプレートの - 次: 行が全文一致しない
got:
${next_line}"
}

insert_before_fence_close() {
  local line="$1"
  awk -v extra="$line" '
    $0 == "```text" { seen=1 }
    seen && $0 == "```" { print extra; seen=0 }
    { print }
  '
}

check_exception_scope() {
  # 例外は最初のサブエージェントより後のサブエージェントだけである。出す依頼の最初のサブエージェントを例外に含めない。
  has_text "$1" 'この判定より優先する明示の例外である。' '席を外せる一言'
  has_text "$1" '最初のサブエージェントより後に起動する `review` / `fix` / `retro` / `cleanup` のサブエージェントの直前には重ねて出さない。' '席を外せる一言'
  lacks_text "$1" '`review` / `fix` / `retro` / `cleanup` の各サブエージェントの直前' '席を外せる一言'
  has_text "$1" '`レビューして直して` の最初のステップ（`review`）と、`指摘に対応して` の最初のステップ（`fix`）の直前には、サブエージェントに渡すときも自分でやるときも出す。' '席を外せる一言'
}

expect_scope_mutation_fails() {
  local label="$1" mutated="$2" rc
  [[ "$mutated" != "$seat" ]] || fail "fixture unchanged: $label"
  set +e
  (
    check_exception_scope "$mutated"
  ) >/dev/null 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label should exit 1 (got ${rc})"
}

skill="skills/ichy-mode/SKILL.md"
seat="$(section "$skill" '## 席を外せる一言')"
steps="$(section "$skill" '## 手順')"
report="$(section "$skill" '## 報告フォーマット')"
gate="$(section "$skill" '## セッショントーク')"
sessions="$(section "$skill" '## 未完了セッション')"
[[ -n "$seat" ]] || fail "missing ## 席を外せる一言"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$report" ]] || fail "missing ## 報告フォーマット"
[[ -n "$gate" ]] || fail "missing ## セッショントーク"
[[ -n "$sessions" ]] || fail "missing ## 未完了セッション"

has_text "$seat" '判定は、そのセッションで最初に自律走行に入る直前の1回かどうかである。' '席を外せる一言'
check_exception_scope "$seat"
has_text "$seat" 'そのセッションで最初に自律走行に入る直前に、PdM はユーザへ一文を出す。' '席を外せる一言'
has_text "$seat" '出すのはその1回だけである。' '席を外せる一言'
# 一文が出る時点でタイトルの記号が ▶ になるよう、合図を先に実行する。
signal_first='一文より先に、開始の合図（手順の3）を実行する。最初のステップをサブエージェントに渡すときも、自分でやるときも同じである。'
signal_done='合図の呼び出しが終わってから一文を出す。合図を呼び出すメッセージに一文を書かない'
has_text "$seat" "$signal_first" '席を外せる一言'
has_text "$seat" "$signal_done" '席を外せる一言'
has_text "$seat" '自分でやるステップが先なら、この合図がそのステップの開始の合図を兼ねる。一文は合図のあと、作業の前に出す。' '席を外せる一言'
lacks_text "$seat" 'その開始の合図の直前に出す。' '席を外せる一言'
has_text "$steps" '前にも、最初のステップをサブエージェントに渡すかどうかにかかわらず実行する。' '手順'
has_text "$(section "$skill" '## やらないこと')" '開始の合図より先に出すこと。' 'やらないこと'
has_text "$seat" 'そのあとの最初のサブエージェントの直前には重ねて出さない。2つ目以降の自分でやるステップでも出さない。' '席を外せる一言'
has_text "$seat" 'ASK が無い resume、題名の無い `続き`、`choose` の選択後の resume でも、そのセッションで最初に自律走行に入る直前なら出す。' '席を外せる一言'
lacks_text "$seat" 'ASK が無い resume、題名の無い `続き`、`choose` の選択後の resume でも出す。' '席を外せる一言'
has_text "$seat" '意味は、これから先は対話が無く、席を外してよい、である。' '席を外せる一言'
has_text "$seat" '文言は固定しない。PdM がその場で1文にする。' '席を外せる一言'
has_text "$seat" '最終の12行報告とは別である。' '席を外せる一言'
has_text "$seat" '12行の報告にこの一文を足さない。' '席を外せる一言'

has_text "$seat" '出す依頼の例は、セッショントークのあと自律走行に入る依頼である。' '席を外せる一言'
has_text "$seat" '`実装して`、`レビューして直して`、`指摘に対応して`、`仕様だけ先に`、セッション完了まで進めて SPEC / REVIEW / ASK を消す依頼である。' '席を外せる一言'
lacks_text "$seat" '出す依頼は、セッショントークのあとサブエージェントを起動する全部である。' '席を外せる一言'
lacks_text "$seat" 'セッショントークが終わり、最初のサブエージェントを起動する直前に、PdM はユーザへ一文を出す。' '席を外せる一言'

has_text "$seat" '質問一覧が空で ASK ファイルを作らないときも出す。' '席を外せる一言'
has_text "$seat" 'そのときの `判断:` は `なし` である。' '席を外せる一言'
has_text "$seat" '同じタイトルの ASK が既に `status: done` または `status: ready` で、セッショントークをやり直さない再開でも、そのセッションで最初に自律走行に入る直前なら出す。' '席を外せる一言'
lacks_text "$seat" '同じタイトルの ASK が既に `status: done` で、セッショントークをやり直さない再開でも出す。' '席を外せる一言'

has_text "$seat" '例外では、この一文も、一文のための開始の合図も出さない。最初のステップをサブエージェントに渡すなら合図は実行せず、自分でやるなら、そのステップの開始の合図だけを実行する。' '席を外せる一言'
has_text "$seat" '`レビューして` 単独では出さない。' '席を外せる一言'
lacks_text "$seat" '`レビューして` 単独では出す。' '席を外せる一言'
lacks_text "$seat" '`レビューして` 単独でも出す。' '席を外せる一言'
has_text "$seat" '`解決済みを掃除して` では出さない。' '席を外せる一言'
has_text "$seat" '`振り返り` では出さない。' '席を外せる一言'
has_text "$seat" 'セッショントークの打ち切り（`abandoned`）では出さない。' '席を外せる一言'
has_text "$seat" '`choose` の停止そのものでは出さない。' '席を外せる一言'
lacks_text "$seat" '`choose` でサブエージェントを起動しないときも出さない。' '席を外せる一言'
has_text "$seat" 'サブエージェントを起動せず、自分でやるステップも始めずに止まる（`review-open` で最初から `--must-fix` が空のときなど）では出さない。' '席を外せる一言'
has_text "$seat" 'サブエージェントの再起動では出さない。' '席を外せる一言'

# 手順は、最初に自律走行に入る直前に席節を1回指す行だけを持つ（条件の正本は席節）。
has_text "$steps" 'そのセッションで最初に自律走行に入る直前（サブエージェントの起動、または自分でやるステップの作業の開始）の一文は、下の「席を外せる一言」に従う。' '手順'
require_count "$steps" '席を外せる一言' 1 '手順'
lacks_text "$steps" '自分でやったステップのあとでも出す。' '手順'
lacks_text "$steps" '自分でやるときは出さない。' '手順'

has_text "$sessions" 'ASK が無い resume と、題名の無い `続き` でも、最初に自律走行に入る直前の一文は「席を外せる一言」に従う。' '未完了セッション'
has_text "$sessions" 'この停止そのものでは席を外せる一言も出さない。' '未完了セッション'
has_text "$sessions" 'その続きで最初に自律走行に入る直前の一文は「席を外せる一言」に従う。' '未完了セッション'
has_text "$sessions" 'この再開でも、最初に自律走行に入る直前の一文は「席を外せる一言」に従う。' '未完了セッション'

require_count "$gate" 'この段では出さない' 2 'セッショントーク'
require_count "$gate" '一文は手順で最初に自律走行に入る直前の1回に出す。' 2 'セッショントーク'
lacks_text "$gate" '最初のサブエージェントを起動する直前の1回に出す' 'セッショントーク'
has_text "$gate" '席を外せる一言も出さない。未回答の項目を報告する。' 'セッショントーク'
has_text "$gate" 'この再起動では「席を外せる一言」を出さない。' 'セッショントーク'

expect_drop_fails '席を外せる一言' "$seat" 'ASK が無い resume、題名の無い `続き`、`choose` の選択後の resume でも、そのセッションで最初に自律走行に入る直前なら出す。'
expect_drop_fails '席を外せる一言' "$seat" 'この判定より優先する明示の例外である。'
expect_drop_fails '席を外せる一言' "$seat" "$signal_first"
expect_drop_fails '席を外せる一言' "$seat" "$signal_done"
expect_drop_fails '席を外せる一言' "$seat" '例外では、この一文も、一文のための開始の合図も出さない。最初のステップをサブエージェントに渡すなら合図は実行せず、自分でやるなら、そのステップの開始の合図だけを実行する。'
expect_drop_fails '席を外せる一言' "$seat" 'サブエージェントを起動せず、自分でやるステップも始めずに止まる（`review-open` で最初から `--must-fix` が空のときなど）では出さない。'
expect_drop_fails '席を外せる一言' "$seat" 'そのあとの最初のサブエージェントの直前には重ねて出さない。2つ目以降の自分でやるステップでも出さない。'
qualified='最初のサブエージェントより後に起動する `review` / `fix` / `retro` / `cleanup` のサブエージェントの直前'
expect_scope_mutation_fails '無限定の例外' "${seat/"$qualified"/'`review` / `fix` / `retro` / `cleanup` の各サブエージェントの直前'}"
expect_scope_mutation_fails '最初のサブエージェントに出す行の欠落' "${seat/'`レビューして直して` の最初のステップ（`review`）と、`指摘に対応して` の最初のステップ（`fix`）の直前には、サブエージェントに渡すときも自分でやるときも出す。'/}"
expect_count_drop_fails "$gate" 'この段では出さない' 2 'セッショントーク'
expect_drop_fails 'セッショントーク' "$gate" '席を外せる一言も出さない。未回答の項目を報告する。'
expect_drop_fails 'セッショントーク' "$gate" 'この再起動では「席を外せる一言」を出さない。'
expect_drop_fails '未完了セッション' "$sessions" 'この停止そのものでは席を外せる一言も出さない。'
expect_drop_fails '未完了セッション' "$sessions" 'この再開でも、最初に自律走行に入る直前の一文は「席を外せる一言」に従う。'

expect_report_items "$report"
noted="${report}"$'\n''席を外せる一言は報告に含めない。'
expect_report_items "$noted"
expect_report_template "$report"
expect_report_template "$noted"
set +e
(
  expect_report_items "${report}"$'\n''- 席を外して: よい'
) >/dev/null 2>&1
extra_rc=$?
set -e
[[ "$extra_rc" -eq 1 ]] || fail "報告フォーマット fixture with an extra item should exit 1 (got ${extra_rc})"

expect_template_mutation_fails() {
  local label="$1" mutated="$2" rc
  set +e
  (
    expect_report_template "$mutated"
  ) >/dev/null 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label should exit 1 (got ${rc})"
}

expect_template_mutation_fails 'コロン付きの11個目' "$(printf '%s\n' "$report" | insert_before_fence_close '- 席を外して: よい')"
expect_template_mutation_fails 'コロン無しの11個目' "$(printf '%s\n' "$report" | insert_before_fence_close '- 席を外して')"
expect_template_mutation_fails '- 次: の値に一文' "$(printf '%s\n' "$report" | sed 's/^\(- 次: .*\)>$/\1席を外してよい。>/')"

lacks_text "$(cat "$skill")" 'ここから先は対話がありません。席を外して大丈夫です。' 'SKILL.md'
lacks_text "$(cat "$skill")" 'ASK は終わりました。このあとはこちらの判断で進めます。席を外して大丈夫です。' 'SKILL.md'

echo "test-leave-seat: OK"
