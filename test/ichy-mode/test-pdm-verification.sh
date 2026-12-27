#!/usr/bin/env bash
# テストと検証の実行はそのステップの担当者（サブエージェントなら実装者）の仕事であり、
# PdM はサブエージェントの代わりに回さない、という契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-pdm-verification: FAIL: $*" >&2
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

skill="skills/ichy-mode/SKILL.md"
steps="$(section "$skill" '## 手順')"
avoid="$(section "$skill" '## やらないこと')"
report="$(section "$skill" '## 報告フォーマット')"

[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"
[[ -n "$report" ]] || fail "missing ## 報告フォーマット"

owner='テストと検証コマンドの実行は、そのステップの担当者（サブエージェントなら実装者）の仕事である。'
has_text "$steps" "$owner" '手順'
has_text "$steps" 'PdM はサブエージェントの代わりにテストスイートや `scripts/verify.sh` を実行しない。' '手順'
has_text "$steps" 'PdM が見るのは、サブエージェントの要約とレポートにある検証コマンドとその結果、レポートの実在までである。' '手順'
has_text "$steps" 'サブエージェントの検証が未実行または不足のときは、PdM が代わりに回さず、そのサブエージェントを再起動する。' '手順'
has_text "$steps" 'PdM が自分でそのステップを行ったときだけ、そのステップの完了条件として自分で検証する。' '手順'

has_text "$avoid" 'サブエージェントの代わりにテストスイートや検証コマンドを実行して、サブエージェントの完了を確かめること。' 'やらないこと'
has_text "$avoid" 'サブエージェントの検証が足りないときに PdM が代行すること。' 'やらないこと'

has_text "$report" 'テストと検証の結果は、そのステップのサブエージェントの要約から引く。PdM が実行したようには書かない。' '報告フォーマット'

# 崩したコピー: 担当者の文を PdM が実行してよいに置き換えると、同じ断言で exit 1 になる。
bad_steps="${steps/"$owner"/PdM がテストと検証コマンドを実行してよい。}"
grep -qF -- "$owner" <<<"$bad_steps" && fail "fixture should drop the owner sentence"
set +e
(
  has_text "$bad_steps" "$owner" '手順'
) >/dev/null 2>&1
fixture_rc=$?
set -e
[[ "$fixture_rc" -eq 1 ]] || fail "fixture without the owner sentence should exit 1 (got ${fixture_rc})"

echo "test-pdm-verification: OK"
