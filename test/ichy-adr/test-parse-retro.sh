#!/usr/bin/env bash
# list-retros.sh と parse-retro.sh の契約テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIST="$ROOT/skills/ichy-adr/scripts/list-retros.sh"
PARSE="$ROOT/skills/ichy-adr/scripts/parse-retro.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-parse-retro: FAIL: $*" >&2
  exit 1
}

[[ -x "$LIST" ]] || fail "list-retros.sh is not executable"
[[ -x "$PARSE" ]] || fail "parse-retro.sh is not executable"

# 無いディレクトリは作らず、空で成功する
missing="$tmp/missing-retros"
out="$(bash "$LIST" --dir "$missing")"
[[ -z "$out" ]] || fail "missing dir should print nothing"
[[ ! -e "$missing" ]] || fail "missing dir was created"

proj="$tmp/proj"
mkdir -p "$proj/.pistack/retrospecives"
retro_dir="$proj/.pistack/retrospecives"
printf 'a\n' >"$retro_dir/2026-12-03-alpha-RETRO.md"
printf 'b\n' >"$retro_dir/2026-12-04-beta-RETRO.md"
printf 'note\n' >"$retro_dir/notes-RETRO.md"
mkdir "$retro_dir/2026-02-02-dir-RETRO.md"

out="$(bash "$LIST" --dir "$retro_dir")"
expected="$(
  printf '%s\n' \
    "$retro_dir/2026-12-03-alpha-RETRO.md" \
    "$retro_dir/2026-12-04-beta-RETRO.md"
)"
[[ "$out" == "$expected" ]] || fail "list should be the two dated files only: [$out]"

default_out="$(cd "$proj" && bash "$LIST")"
[[ "$default_out" == "$expected" ]] || fail "default dir should match --dir"

link_dir="$tmp/linked-retros"
ln -s "$retro_dir" "$link_dir"
set +e
bash "$LIST" --dir "$link_dir" >/dev/null 2>"$tmp/link-dir.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink dir should exit 1"
grep -q 'refusing symlink:' "$tmp/link-dir.err" || fail "symlink dir message"

ln -s "$retro_dir/2026-12-03-alpha-RETRO.md" "$retro_dir/2026-12-05-alias-RETRO.md"
set +e
bash "$LIST" --dir "$retro_dir" >/dev/null 2>"$tmp/link-file.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "matching symlink file should exit 1"
rm "$retro_dir/2026-12-05-alias-RETRO.md"

cat >"$tmp/one.md" <<'EOF'
---
title: "sample"
---

# RETRO: sample

## 対象セッション

- slug: sample

## 決定と理由

<!-- 決定ごとに1ブロック。 -->

### D-001 残す決定

- 背景: 背景一つ
- 決定: 決定一つ
- 理由: 理由一つ
- 影響: 影響一つ

### D-002 次の決定

- 理由: 理由が先
- 影響: 影響二つ
- 背景: 背景二つ
- 決定: 決定二つ: コロンを含む

## 学び・教訓

### D-009 無視する

- 背景: ここは読まない
- 決定: ここは読まない
- 理由: ここは読まない
- 影響: ここは読まない
EOF

parsed="$(bash "$PARSE" "$tmp/one.md")"
printf '%s\n' "$parsed" | grep -qF 'id: D-001' || fail "missing D-001"
printf '%s\n' "$parsed" | grep -qF 'title: 残す決定' || fail "missing title"
printf '%s\n' "$parsed" | grep -qF '背景: 背景一つ' || fail "missing 背景"
printf '%s\n' "$parsed" | grep -qF '決定: 決定一つ' || fail "missing 決定"
printf '%s\n' "$parsed" | grep -qF '理由: 理由一つ' || fail "missing 理由"
printf '%s\n' "$parsed" | grep -qF '影響: 影響一つ' || fail "missing 影響"
printf '%s\n' "$parsed" | grep -qF 'id: D-002' || fail "missing D-002"
printf '%s\n' "$parsed" | grep -qF '決定: 決定二つ: コロンを含む' || fail "value colon was stripped"
printf '%s\n' "$parsed" | grep -qF '背景: 背景二つ' || fail "reordered field was dropped"
if printf '%s\n' "$parsed" | grep -qF 'D-009'; then
  fail "decision outside the section was parsed"
fi
if printf '%s\n' "$parsed" | grep -qF 'ここは読まない'; then
  fail "learn section was parsed"
fi

cat >"$tmp/empty-section.md" <<'EOF'
## 決定と理由

<!-- none -->
EOF
empty="$(bash "$PARSE" "$tmp/empty-section.md")"
[[ -z "$empty" ]] || fail "empty decision section should print nothing"

cat >"$tmp/no-section.md" <<'EOF'
## 学び・教訓

- 背景: ない
EOF
set +e
bash "$PARSE" "$tmp/no-section.md" >/dev/null 2>"$tmp/no-section.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "missing section should exit 1"
grep -q 'no decision section' "$tmp/no-section.err" || fail "missing section message"

cat >"$tmp/dup.md" <<'EOF'
## 決定と理由

### D-001 一つ

- 背景: a
- 決定: b
- 理由: c
- 影響: d

### D-001 二つ

- 背景: a
- 決定: b
- 理由: c
- 影響: d
EOF
set +e
bash "$PARSE" "$tmp/dup.md" >/dev/null 2>"$tmp/dup.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "duplicate id should exit 1"
grep -q 'duplicate decision:' "$tmp/dup.err" || fail "duplicate message"

ln -s "$tmp/one.md" "$tmp/one-link.md"
set +e
bash "$PARSE" "$tmp/one-link.md" >/dev/null 2>"$tmp/parse-link.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink RETRO should exit 1"
grep -q 'refusing symlink:' "$tmp/parse-link.err" || fail "symlink RETRO message"

cat >"$tmp/multi.md" <<'EOF'
## 決定と理由

### D-001 折り返し

- 背景: 一行目
続きの行
- 決定: 決定
- 理由: 理由
- 影響: 影響
EOF
set +e
bash "$PARSE" "$tmp/multi.md" >/dev/null 2>"$tmp/multi.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "multiline field should exit 1"
grep -q 'multiline field' "$tmp/multi.err" || fail "multiline field message"

mkdir -p "$tmp/retro-real"
cp "$tmp/one.md" "$tmp/retro-real/one.md"
ln -s "$tmp/retro-real" "$tmp/retro-link"
set +e
bash "$PARSE" "$tmp/retro-link/one.md" >/dev/null 2>"$tmp/parse-parent.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "parent symlink RETRO should exit 1"
grep -q 'refusing symlink:' "$tmp/parse-parent.err" || fail "parent symlink RETRO message"

mkdir -p "$tmp/retro-real-dir"
printf 'a\n' >"$tmp/retro-real-dir/2026-12-03-alpha-RETRO.md"
ln -s "$tmp/retro-real-dir" "$tmp/retro-dir-link"
set +e
bash "$LIST" --dir "$tmp/retro-dir-link/" >/dev/null 2>"$tmp/list-slash.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink dir with a slash should exit 1"
grep -q 'refusing symlink:' "$tmp/list-slash.err" || fail "symlink dir slash message"

echo "test-parse-retro: OK"
