#!/usr/bin/env bash
# ichy-review は対処すべき指摘（critical / high / medium）だけを、失敗シナリオ付きで書く。
# 旧レポートの low / info は読み取り側で従来どおり扱う（後方互換）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
SKILL="$ROOT/skills/ichy-review/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-review-severity: FAIL: $*" >&2
  exit 1
}
has() {
  grep -qF -- "$2" "$1" || fail "${1#"$ROOT"/} should contain: $2"
}
lacks() {
  if grep -qF -- "$2" "$1"; then
    fail "${1#"$ROOT"/} should not contain: $2"
  fi
}

# --- unit（doc）: 重要度表は3段だけ ---
has "$SKILL" '| critical |'
has "$SKILL" '| high |'
has "$SKILL" '| medium |'
lacks "$SKILL" '| low |'
lacks "$SKILL" '| info |'
has "$SKILL" '参考欄も作らない'

# --- unit（doc）: 失敗シナリオを示せるものだけを指摘にする ---
has "$SKILL" '指摘にするのは、具体的な失敗シナリオを示せるものだけである。'
has "$SKILL" '「こうした方が良い」だけのものは書かない。'
has "$SKILL" 'テストや実行で再現できていなくてもよい。'
has "$SKILL" 'セキュリティ・データ損失・並行性のように再現が難しいものも、道筋を示せれば指摘にする。'
has "$SKILL" '`- 失敗シナリオ:` は必須で、空にしない'

# --- unit（doc）: テストの指摘はすり抜けるシナリオがあるときだけ ---
lacks "$SKILL" '必ず1件以上'
has "$SKILL" 'バグがすり抜ける具体的なシナリオを示せるときだけ出す。'
has "$SKILL" 'テストが無いことだけでは指摘にしない。'

# --- unit（doc）: 他スキルは low / info を旧レポートとして書く ---
for skill in ichy-fix ichy-cleanup ichy-retrospective ichy-mode; do
  doc="$ROOT/skills/$skill/SKILL.md"
  # grep -q は一致で即終了し、pipefail 下で前段が SIGPIPE になりうるため -q を使わない
  grep -E 'low.*info|info.*low' "$doc" | grep -F '旧レポート' >/dev/null ||
    fail "skills/$skill/SKILL.md should describe low / info as old reports"
done

# --- integration: 雛形の severity とコメント ---
mkdir -p "$tmpd/gen"
tpl="$(cd "$tmpd/gen" && "$NF" "severity template")"
body="$(cat "$tpl")"
grep -qxF 'severity: { critical: 0, high: 0, medium: 0 }' <<<"$body" ||
  fail "template severity should list critical / high / medium only"
if grep -q '^severity:.*\(low\|info\)' <<<"$body"; then
  fail "template severity must not count low / info"
fi
[[ "$body" == *'重要度は critical / high / medium の3段だけ'* ]] ||
  fail "template comment should name the three severities"
[[ "$body" == *'- 失敗シナリオ:'* ]] || fail "template block should carry 失敗シナリオ"
[[ "$body" != *'critical / high / medium / low / info'* ]] ||
  fail "template comment must not list low / info"

# 雛形はコメント内の例だけなので、指摘0件（exit 3）
set +e
out="$("$LF" "$tpl" --open 2>/dev/null)"
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "fresh template should exit 3 (got $ec)"
[[ -z "$out" ]] || fail "fresh template --open should be empty"

# --- integration: 旧レポートの low / info は従来どおり読める ---
old="$tmpd/2026-01-01-legacy-001-REVIEW.md"
cat >"$old" <<'MD'
---
title: "legacy"
severity: { critical: 0, high: 0, medium: 1, low: 1, info: 1 }
status: open
---

## 指摘事項

### R-001 [medium] must fix
- 場所: a.sh:1
- 問題: x
- 状態: open

### R-002 [low] optional
- 場所: a.sh:2
- 問題: y
- 状態: open

### R-003 [info] note
- 場所: a.sh:3
- 問題: z
- 状態: open
MD
must="$("$LF" "$old" --must-fix)"
[[ "$must" == *R-001* ]] || fail "--must-fix should list the medium finding"
[[ "$must" != *R-002* && "$must" != *R-003* ]] || fail "--must-fix should skip legacy low / info"
open_rows="$("$LF" "$old" --open | wc -l | tr -d ' ')"
[[ "$open_rows" -eq 3 ]] || fail "--open should still list legacy low / info (got $open_rows rows)"

echo "test-review-severity: OK"
