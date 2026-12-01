#!/usr/bin/env bash
# 序盤ゲートのあと、子が question で止まらないことの契約テスト
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-clarify-gate: FAIL: $*" >&2
  exit 1
}

has() { # <file> <needle>
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

lacks() { # <file> <needle>
  if grep -qF -- "$2" "$1"; then
    fail "$1 still has the old wording: $2"
  fi
}

has skills/ichy-mode/SKILL.md '## 序盤ゲート'
has skills/ichy-mode/SKILL.md '判断:'
has skills/ichy-mode/SKILL.md '前提:'
has skills/ichy-mode/SKILL.md '現状維持'
has skills/ichy-mode/SKILL.md 'question で止めない'
has skills/ichy-mode/SKILL.md '序盤ゲートはサブエージェントにしない'
has skills/ichy-mode/SKILL.md '序盤ゲートは PdM がインラインで実行する'
has skills/ichy-mode/SKILL.md '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。'
has skills/ichy-mode/SKILL.md '画面に出す文言、互換を壊すかどうか、セキュリティ上の選び方'
lacks skills/ichy-mode/SKILL.md '序盤ゲートを通った'
lacks skills/ichy-mode/SKILL.md 'レビューの指摘を info にするか question にするか'

has skills/ichy-execute/SKILL.md '判断があるときは status: blocked にしない'
has skills/ichy-execute/SKILL.md '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。'
has skills/ichy-execute/SKILL.md '現状維持'
lacks skills/ichy-execute/SKILL.md '序盤ゲートを通った'

has skills/ichy-review/SKILL.md '判断があるときは状態: question を書かない'
has skills/ichy-review/SKILL.md '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。'
has skills/ichy-review/SKILL.md '現状維持'
lacks skills/ichy-review/SKILL.md '序盤ゲートを通った'

has skills/ichy-fix/SKILL.md '判断があるときは状態: question にしない'
has skills/ichy-fix/SKILL.md '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。'
has skills/ichy-fix/SKILL.md '現状維持'
has skills/ichy-fix/SKILL.md 'コードを直したときだけ `fixed` にする'
lacks skills/ichy-fix/SKILL.md '序盤ゲートを通った'

has skills/ichy-ask/SKILL.md '序盤ゲートは PdM がインラインで実行する'

has agents/ichy-execute.md '判断があるときは質問で止めない'
has agents/ichy-review.md '判断があるときは質問で止めない'
has agents/ichy-fix.md '判断があるときは質問で止めない'
lacks agents/ichy-cleanup.md '判断があるときは質問で止めない'

lacks skills/ichy-mode/SKILL.md '対象が曖昧なら1問だけ確認する'
lacks skills/ichy-mode/SKILL.md '判断待ち（`question`）は要約してユーザに返す。PdM が勝手に決めない。'
lacks skills/ichy-mode/SKILL.md 'blocking な仕様質問が残れば実装せずユーザへ'
lacks skills/ichy-mode/SKILL.md '`question` はユーザへ'
lacks skills/ichy-mode/SKILL.md '質問を最大3件に絞ってユーザに返す'

lacks skills/ichy-fix/SKILL.md 'info は原則 `question`（判断は依頼者に返す）'

mode_section="$(awk '
  /^### ichy-mode$/ { f=1; next }
  /^### / && f { exit }
  f { print }
' README.md)"
[[ -n "$mode_section" ]] || fail "README.md should have a ### ichy-mode section"
printf '%s\n' "$mode_section" | grep -qF '序盤ゲート' \
  || fail "README.md ichy-mode section should mention: 序盤ゲート"

echo "test-clarify-gate: OK"
