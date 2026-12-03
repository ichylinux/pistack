#!/usr/bin/env bash
# 指摘の数え方（総数・未対応数）が cleanup-reviews.sh と list-findings.sh で食い違わないことの契約テスト。
#
#   test/ichy-fix/fixtures/*.md を「報告書1件」として両方に読ませ、出力件数を突き合わせる。
#   どちらかの awk が未知の状態値・コメント・フェンスの扱いを変えたらここで落ちる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
FIXTURES="$ROOT/test/ichy-fix/fixtures"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-findings-contract: FAIL: $*" >&2
  exit 1
}

line_count() { # <text>
  local n
  n="$(printf '%s\n' "$1" | grep -c . || true)"
  printf '%s\n' "${n:-0}"
}

checked=0
for fixture in "$FIXTURES"/*.md; do
  [[ -f "$fixture" ]] || continue
  name="${fixture##*/}"
  [[ "$name" == *.md ]] || continue

  d="$tmpd/${name%.md}"
  mkdir -p "$d/.pistack/sessions"
  report="$d/.pistack/sessions/2025-01-01-contract-001-REVIEW.md"
  cp "$fixture" "$report"

  # SPEC は指摘レポートではない。同じセッションに open 指摘を持つ SPEC を置いても
  # REVIEW の件数（open/total）を変えないことを確かめる。
  cat >"$d/.pistack/sessions/2025-01-01-contract-002-SPEC.md" <<'EOF'
---
status: implemented
---
### R-001 [high] spec finding must not be counted

- 状態: open
EOF

  # cleanup 側: REVIEW の状況行 "open <未対応>/<総数>" から読む（SPEC 行には出ない）
  out="$(cd "$d" && "$CR")"
  line="$(printf '%s\n' "$out" | grep -m1 -E 'open [0-9]+/[0-9]+' || true)"
  [[ -n "$line" ]] || fail "$name: cleanup printed no counts"
  open_cr="$(printf '%s\n' "$line" | sed -n 's/.*open \([0-9]*\)\/\([0-9]*\).*/\1/p')"
  total_cr="$(printf '%s\n' "$line" | sed -n 's/.*open \([0-9]*\)\/\([0-9]*\).*/\2/p')"
  [[ -n "$open_cr" && -n "$total_cr" ]] || fail "$name: cannot parse cleanup counts"

  # SPEC 行には指摘件数（open n/m）を出さない
  spec_line="$(printf '%s\n' "$out" | grep '2025-01-01-contract-002-SPEC.md' || true)"
  [[ -n "$spec_line" ]] || fail "$name: cleanup printed no SPEC line"
  if printf '%s\n' "$spec_line" | grep -q 'open '; then
    fail "$name: SPEC line must not show findings counts: $spec_line"
  fi

  # list-findings 側: 指摘ブロックが0件なら exit 3（正常系）なので || true で受ける
  open_lf="$("$LF" "$report" --open 2>/dev/null || true)"
  total_lf="$("$LF" "$report" --all 2>/dev/null || true)"
  open_n="$(line_count "$open_lf")"
  total_n="$(line_count "$total_lf")"

  [[ "$open_cr" == "$open_n" ]] ||
    fail "$name: open count differs (cleanup=$open_cr list-findings=$open_n)"
  [[ "$total_cr" == "$total_n" ]] ||
    fail "$name: total count differs (cleanup=$total_cr list-findings=$total_n)"
  checked=$((checked + 1))
done

[[ "$checked" -gt 0 ]] || fail "no fixtures found under $FIXTURES"
echo "test-findings-contract: OK ($checked fixtures)"
