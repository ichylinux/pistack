#!/usr/bin/env bash
# 複雑な要件はテックリードが SPEC を書き、実装者がその SPEC から実装する、という契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-spec-delegation: FAIL: $*" >&2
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

mode="skills/ichy-mode/SKILL.md"
execute="skills/ichy-execute/SKILL.md"
hosts="shared/hosts.md"

rule="$(section "$mode" '## 仕様の委譲')"
[[ -n "$rule" ]] || fail "SKILL.md lacks ## 仕様の委譲"
# 判断するのは PdM で、ユーザに聞かない。迷ったら従来の execute 1回にする
has_text "$rule" 'PdM が、セッショントークのあと、最初のサブエージェントを起動する前に1回だけ行う。ユーザに確認しない。' '仕様の委譲'
has_text "$rule" '判断が付かないときは複雑としない。' '仕様の委譲'
has_text "$rule" '複雑でないときは、`execute` が1回で SPEC と実装の両方を行う。' '仕様の委譲'
# 書く側と受け取る側の範囲
has_text "$rule" 'ロールは `techlead`、ワーカーは `ichy-execute`' '仕様の委譲'
has_text "$rule" '`今回の範囲: 仕様のみ`' '仕様の委譲'
has_text "$rule" '`今回の範囲: 実装のみ`' '仕様の委譲'
has_text "$rule" '`status` が `ready` であることを確かめる。' '仕様の委譲'
has_text "$rule" '実装者は新しい SPEC を作らず、要件と受け入れ基準を書き換えない。' '仕様の委譲'

# 計画と標準パターンから辿れる
has_text "$(section "$mode" '## 手順')" '仕様を `spec` に渡すかを決める（「仕様の委譲」）' '手順'
has_text "$(section "$mode" '## 標準パターン')" '`spec` → `execute`（実装のみ）' '標準パターン'
has_text "$(section "$mode" '## モデルとハーネス')" '`spec` → `techlead`' 'モデルとハーネス'

# ワーカーは 実装のみ で Phase 1 と新しい SPEC を作らない
has_text "$(section "$execute" '## 入力')" '`今回の範囲: 実装のみ` なら、`仕様書:` の SPEC（`status: ready`）を `implementing` にして Phase 2 から始める。Phase 1 はせず、新しい SPEC も作らない。' 'ichy-execute 入力'

# 立場の呼び方: Phase 1 はテックリード、Phase 2 は実装者。PdM は親の ichy-mode だけを指す
has_text "$(cat "$execute")" 'Phase 1 はテックリード、Phase 2 は実装者の仕事である。既定では、実装者がテックリードを兼ね、' 'ichy-execute'
[[ -n "$(section "$execute" '## Phase 1 — 要件化と SPEC 作成（テックリード）')" ]] || fail "ichy-execute Phase 1 should name テックリード"
[[ -n "$(section "$execute" '## Phase 2 — 初回実装（実装者）')" ]] || fail "ichy-execute Phase 2 should name 実装者"
if grep -nF 'エンジニア' "$execute"; then
  fail "ichy-execute should say 実装者, not エンジニア"
fi
if grep -nE 'PdM([^（]|（[^i]|$)' "$execute"; then
  fail "ichy-execute should use PdM only as PdM（ichy-mode）"
fi

has_text "$(cat "$hosts")" '| `spec` | `techlead` | `ichy-execute`' 'hosts.md'

# 題名指定の再開: 正本は仕様の委譲で、手順とセッショントークはそこを指す
has_text "$rule" '- 題名指定の再開: `実装して` とセッション完了では、' '仕様の委譲'
has_text "$rule" '`bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind SPEC`' '仕様の委譲'
has_text "$rule" '`bash <ichy-ask-dir>/scripts/find-ask.sh --title "<レビュータイトル>" --status done,ready`' '仕様の委譲'
has_text "$rule" '`spec` は起動せず、新しい SPEC も作らない。' '仕様の委譲'
# 途中で落ちて implementing で残った SPEC も、ready と同じく再開する
has_text "$rule" '返った SPEC の `status` が `ready` か `implementing` で' '仕様の委譲'
has_text "$rule" '`ready` でも `implementing` でもないときは、この項目を使わない' '仕様の委譲'
has_text "$(section "$mode" '## 手順')" '題名の slug に `ready` か `implementing` の SPEC が残る' '手順'
has_text "$(section "$mode" '## 手順')" '「仕様の委譲」の「題名指定の再開」' '手順'
has_text "$(section "$mode" '## セッショントーク')" '「題名指定の再開」' 'セッショントーク'

echo "test-spec-delegation: OK"
