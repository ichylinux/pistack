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

for skill in skills/ichy-execute/SKILL.md skills/ichy-fix/SKILL.md; do
  has "$skill" 'ソースに、pistack のセッションの中でしか辿れない根拠を書かない。'
done

has skills/ichy-execute/SKILL.md 'ASK と SPEC には ID を書いてよい。'
has skills/ichy-execute/SKILL.md 'Q-002'
has skills/ichy-execute/SKILL.md 'R-019'

has skills/ichy-fix/SKILL.md '対応ログと、依頼されたコミットメッセージには、今までどおり ID を書く。'
has skills/ichy-fix/SKILL.md 'メッセージに `R-###` を含める'
has skills/ichy-fix/SKILL.md 'Q-002'
has skills/ichy-fix/SKILL.md 'R-019'

has skills/ichy-review/SKILL.md '対象ソースのコメント、識別子、リテラルに pistack の `Q-###` や `R-###` があるときは指摘する。'
has skills/ichy-review/SKILL.md 'Q-002'
has skills/ichy-review/SKILL.md 'R-019'
has skills/ichy-review/SKILL.md '### R-001'

echo "test-source-rationale: OK"
