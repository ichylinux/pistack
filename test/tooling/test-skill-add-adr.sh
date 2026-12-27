#!/usr/bin/env bash
# スキル追加の手順が README から消え、.pistack/adr の決定に残っていることを固定する。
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

adr=".pistack/adr/skill-add.md"
readme="README.md"
index=".pistack/adr/README.md"

[[ -f "$adr" ]] || fail "missing $adr"
has "$adr" 'genre: "スキルの追加"'
has "$adr" 'slug: "skill-add"'
# ADR は増えるので総数は見ず、対象の見出しと番号がそれぞれ1件だけあることを見る。
for heading in \
  '## ADR-001 スキルを追加する手順は README に置かず、この決定に残す' \
  '## ADR-002 README の英語版を同期する規則は README に書かず、この決定に残す'
do
  [[ "$(grep -cxF -- "$heading" "$adr")" -eq 1 ]] || fail "$adr should have exactly one heading: $heading"
  id="${heading#"## "}"
  id="${id%% *}"
  [[ "$(grep -c "^## $id " "$adr")" -eq 1 ]] || fail "$adr should have exactly one $id"
done
adr001="$(awk 'BEGIN { p=0 } /^## ADR-001 / { p=1; print; next } /^## / { if (p) exit } p { print }' "$adr")"
[[ -n "$adr001" ]] || fail "missing ADR-001 section"
if grep -qF -- '- source:' <<<"$adr001"; then
  fail "ADR-001 must not record a source"
fi
en_readme="README.en.md"
sync_rule='README.md を変えるときは、同じ変更で README.en.md も更新する'
if grep -qF -- "$sync_rule" "$readme"; then
  fail "README still has the en sync rule"
fi
if grep -qF -- "$sync_rule" "$en_readme"; then
  fail "README.en still has the en sync rule"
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
  seen && /^## コマンド$/ { found = 1; exit }
  seen { print }
  END { if (!found) exit 2 }
' "$readme")" || fail "commands section does not follow the session-flow diagram"
if grep -q '[^[:space:]]' <<<"$gap"; then
  fail "text remains between the session-flow diagram and the commands section"
fi

has "$index" '](skill-add.md#'

echo "test-skill-add-adr: OK"
