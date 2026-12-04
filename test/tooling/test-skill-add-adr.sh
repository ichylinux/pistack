#!/usr/bin/env bash
# スキル追加の手順が README から消え、docs/adr の決定に残っていることを固定する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-skill-add-adr: FAIL: $*" >&2
  exit 1
}

has() {
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

adr="docs/adr/skill-add.md"
readme="README.md"
index="docs/adr/README.md"

[[ -f "$adr" ]] || fail "missing $adr"
has "$adr" 'genre: "スキルの追加"'
has "$adr" 'slug: "skill-add"'
has "$adr" '## ADR-001 スキルを追加する手順は README に置かず、この決定に残す'
[[ "$(grep -c '^## ADR-' "$adr")" -eq 1 ]] || fail "expected one ADR"
if grep -qF -- '- source:' "$adr"; then
  fail "$adr must not record a source"
fi

for phrase in \
  'skills/<skill-name>/SKILL.md' \
  'frontmatter に `name` と `description`' \
  'いつ使うか' \
  'skills/<skill-name>/scripts/' \
  'test/<skill-name>/test-*.sh' \
  'test/tooling/' \
  'skills/tooling' \
  '各ディレクトリ直下の `test-*.sh` のみ' \
  'symlink（ファイル・ディレクトリとも）' \
  'verify.sh` が FAIL する' \
  './scripts/link.sh' \
  '/reload' \
  '/skill:<skill-name>' \
  '/<skill-name>' \
  '/skill-<skill-name>' \
  'この README のスキル一覧に追記' \
  './scripts/verify.sh' \
  '--links' \
  'verify-links'
do
  has "$adr" "$phrase"
done

if grep -qF -- '## スキルを追加する' "$readme"; then
  fail "README still has the skill-add section"
fi
if grep -qF -- 'skill-add' "$readme"; then
  fail "README points at the ADR"
fi

gap="$(awk '
  /^## セッションの流れ$/ { f = 1; next }
  f && /^```mermaid$/ { inb = 1; next }
  inb && /^```$/ { inb = 0; seen = 1; next }
  seen && /^## ライセンス$/ { found = 1; exit }
  seen { print }
  END { if (!found) exit 2 }
' "$readme")" || fail "license does not follow the session-flow diagram"
if printf '%s\n' "$gap" | grep -q '[^[:space:]]'; then
  fail "text remains between the session-flow diagram and the license"
fi

has "$index" '](skill-add.md#'

echo "test-skill-add-adr: OK"
