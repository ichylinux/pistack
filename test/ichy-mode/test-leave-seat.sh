#!/usr/bin/env bash
# 序盤ゲートのあと、最初の子の直前に出す一文の契約テスト。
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

skill="skills/ichy-mode/SKILL.md"
seat="$(section "$skill" '## 席を外せる一言')"
steps="$(section "$skill" '## 手順')"
report="$(section "$skill" '## 報告フォーマット')"
[[ -n "$seat" ]] || fail "missing ## 席を外せる一言"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$report" ]] || fail "missing ## 報告フォーマット"

has_text "$seat" '最初の子を起動する直前に、PdM はユーザへ一文を出す。' '席を外せる一言'
has_text "$seat" '出すのはその1回だけである。' '席を外せる一言'
has_text "$seat" '意味は、これから先は対話が無く、席を外してよい、である。' '席を外せる一言'
has_text "$seat" '文言は固定しない。PdM がその場で1文にする。' '席を外せる一言'
has_text "$seat" '最終の12行報告とは別である。' '席を外せる一言'
has_text "$seat" '12行の報告にこの一文を足さない。' '席を外せる一言'

has_text "$seat" '出す依頼は、ゲートのあと子を起動する全部である。' '席を外せる一言'
has_text "$seat" '`実装して`、`レビューして直して`、`指摘に対応して`、`仕様だけ先に`、セッション完了まで進めて SPEC / REVIEW / ASK を消す依頼である。' '席を外せる一言'

has_text "$seat" '質問一覧が空で ASK ファイルを作らないときも出す。' '席を外せる一言'
has_text "$seat" 'そのときの `判断:` は `なし` である。' '席を外せる一言'
has_text "$seat" '同じタイトルの ASK が既に `status: done` で、序盤ゲートをやり直さない再開でも出す。' '席を外せる一言'

has_text "$seat" '`レビューして` 単独では出さない。' '席を外せる一言'
has_text "$seat" '`解決済みを掃除して` では出さない。' '席を外せる一言'
has_text "$seat" '序盤ゲートの打ち切り（`abandoned`）では出さない。' '席を外せる一言'
has_text "$seat" '`choose` で子を起動しないときも出さない。' '席を外せる一言'
has_text "$seat" '子の再起動では出さない。' '席を外せる一言'
has_text "$seat" '`review` / `fix` / `retro` / `cleanup` の各子の直前には重ねて出さない。' '席を外せる一言'

has_text "$steps" '最初の子を起動する直前に、下の「席を外せる一言」を1回だけユーザへ出す。' '手順'
has_text "$steps" '出す条件と出さない経路はその節に従う。' '手順'

lacks_text "$report" '席を外して' '報告フォーマット'
lacks_text "$(cat "$skill")" 'ここから先は対話がありません。席を外して大丈夫です。' 'SKILL.md'
lacks_text "$(cat "$skill")" 'ASK は終わりました。このあとはこちらの判断で進めます。席を外して大丈夫です。' 'SKILL.md'

echo "test-leave-seat: OK"
