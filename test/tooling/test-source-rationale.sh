#!/usr/bin/env bash
# 実装・修正・レビューの各 SKILL.md が、ソースに pistack セッション ID を残さない契約を持つこと
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-source-rationale: FAIL: $*" >&2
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

for skill in skills/ichy-execute/SKILL.md skills/ichy-fix/SKILL.md; do
  has "$skill" 'ソースに、pistack のセッションの中でしか辿れない根拠を書かない。'
done

has skills/ichy-execute/SKILL.md '不変条件を書くときは、その ID を付けない。ASK と SPEC には ID を書いてよい。'

has skills/ichy-fix/SKILL.md '不変条件を書くときは、その ID を付けない。対応ログと、依頼されたコミットメッセージには、今までどおり ID を書く。'
has skills/ichy-fix/SKILL.md 'メッセージに `R-###` を含める'

has skills/ichy-review/SKILL.md '対象ソースのコメント、識別子、リテラルに pistack の `Q-###` や `R-###` があるときは指摘する。修正案は ID を外す。ソースへ ID を書き写さない。'
has skills/ichy-review/SKILL.md '### R-001'

for skill in skills/ichy-execute/SKILL.md skills/ichy-fix/SKILL.md skills/ichy-review/SKILL.md; do
  lacks "$skill" '出荷日'
  lacks "$skill" '見え方'
done

echo "test-source-rationale: OK"
