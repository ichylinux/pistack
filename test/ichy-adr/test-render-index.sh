#!/usr/bin/env bash
# render-index.sh が ADR 列を見出しアンカーへのリンクにする契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
INDEX="$ROOT/skills/ichy-adr/scripts/render-index.sh"
SKILL="$ROOT/skills/ichy-adr/SKILL.md"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-render-index: FAIL: $*" >&2
  exit 1
}

docs="$tmp/docs"
mkdir "$docs"
printf 'seed\n' >"$docs/README.md"

cat >"$docs/alpha.md" <<'EOF'
## ADR-001 first heading
EOF

cat >"$docs/ja.md" <<'EOF'
## ADR-002 件数通知（legacy report(s) ignored）は残す
EOF

cat >"$docs/punct.md" <<'EOF'
## ADR-001 Hello!
## ADR-002 node:fs と .pistack/x
## ADR-003 ファイル。名前（そのまま）
## ADR-004 a  b
## ADR-006 a-b_c
EOF
printf '%s\n' '## ADR-005 a　b' >>"$docs/punct.md"

cat >"$docs/dup.md" <<'EOF'
# ADR-001 Hello
## ADR-001 Hello
EOF

mkdir "$docs/store"
cat >"$docs/store/hot.md" <<'EOF'
# Store
## ADR-001 hot one
EOF

printf '%s\n' '## ADR-001 h' >"$docs/a(b)#c.md"
printf '%s\n' '## ADR-001 h' >"$docs/a|b.md"
printf '%s\n' '## ADR-001 h' >"$docs/a%b.md"
printf '%s\n' '## ADR-001 h' >"$docs/a?b.md"
printf '%s\n' '## ADR-001 h' >"$docs/a b.md"

cat >"$docs/fm.md" <<'EOF'
---
genre: edge
# comment
# ADR-001 plain
---
## ADR-001 plain
EOF

cat >"$docs/indent.md" <<'EOF'
 ## ADR-001 one
  ## ADR-002 two
   ## ADR-003 three
EOF

bash "$INDEX" --docs "$docs" >/dev/null

readme="$docs/README.md"
grep -qxF '| ジャンル | ADR | 見出し | 状態 | 所在 |' "$readme" || fail "header"
grep -qF '[ADR-001](alpha.md#adr-001-first-heading)' "$readme" || fail "flat link"
grep -qF '| alpha.md |' "$readme" || fail "flat location"

awk -F'|' '
  $0 ~ /\[ADR-002\]\(ja\.md#adr-002-件数通知（legacy-reports-ignored）は残す\)/ {
    gsub(/^[ \t]+|[ \t]+$/, "", $6)
    if ($6 != "ja.md") bad = 1
    if (index($6, "](") > 0) bad = 1
    found = 1
  }
  END { exit((found && !bad) ? 0 : 1) }
' "$readme" || fail "japanese anchor or location"

grep -qF '[ADR-001](punct.md#adr-001-hello)' "$readme" || fail "bang"
grep -qF '[ADR-002](punct.md#adr-002-nodefs-と-pistackx)' "$readme" || fail "ascii punct"
grep -qF '[ADR-003](punct.md#adr-003-ファイル。名前（そのまま）)' "$readme" || fail "fullwidth punct"
grep -qF '[ADR-004](punct.md#adr-004-a--b)' "$readme" || fail "double space"
grep -qF '[ADR-005](punct.md#adr-005-a-b)' "$readme" || fail "ideographic space"
grep -qF '[ADR-006](punct.md#adr-006-a-b_c)' "$readme" || fail "hyphen and underscore"
grep -qF '[ADR-001](dup.md#adr-001-hello-1)' "$readme" || fail "duplicate slug"
grep -qF '[ADR-001](store/hot.md#adr-001-hot-one)' "$readme" || fail "split link"
grep -qF '| store/hot.md |' "$readme" || fail "split location"
grep -qF '[ADR-001](a%28b%29%23c.md#adr-001-h)' "$readme" || fail "encoded parens and hash"
grep -qF '| a(b)#c.md |' "$readme" || fail "raw parens location"
grep -qF '[ADR-001](a%7Cb.md#adr-001-h)' "$readme" || fail "encoded pipe"
grep -qF '| a\|b.md |' "$readme" || fail "raw pipe location"
grep -qF '[ADR-001](a%25b.md#adr-001-h)' "$readme" || fail "encoded percent"
grep -qF '| a%b.md |' "$readme" || fail "raw percent location"
grep -qF '[ADR-001](a%3Fb.md#adr-001-h)' "$readme" || fail "encoded question"
grep -qF '| a?b.md |' "$readme" || fail "raw question location"
grep -qF '[ADR-001](a%20b.md#adr-001-h)' "$readme" || fail "encoded space"
grep -qF '| a b.md |' "$readme" || fail "raw space location"
grep -qF '[ADR-001](fm.md#adr-001-plain)' "$readme" || fail "front matter comment consumed slug"
if grep -qF 'fm.md#adr-001-plain-1' "$readme"; then
  fail "front matter comment shifted anchor"
fi
grep -qF '[ADR-001](indent.md#adr-001-one)' "$readme" || fail "one-space indented adr"
grep -qF '[ADR-002](indent.md#adr-002-two)' "$readme" || fail "two-space indented adr"
grep -qF '[ADR-003](indent.md#adr-003-three)' "$readme" || fail "three-space indented adr"

work="$tmp/canon"
mkdir "$work"
cp -a "$ROOT/.pistack/adr/." "$work/"
bash "$INDEX" --docs "$work" >/dev/null
diff -u "$ROOT/.pistack/adr/README.md" "$work/README.md" || fail "repo index drifted"
grep -qF '見出しアンカーへの Markdown リンク' "$SKILL" || fail "skill does not mention the heading-anchor link"
grep -qF '所在列は相対パスのまま' "$SKILL" || fail "skill does not keep the location column as a path"

echo "test-render-index: OK"
