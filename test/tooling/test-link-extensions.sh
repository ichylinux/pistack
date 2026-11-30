#!/usr/bin/env bash
# link.sh が skills に加えて extensions/*.ts を ${PI_EXTENSIONS_DIR} へリンクすることの回帰テスト
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-link-extensions: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PI_SKILLS_DIR="$tmp/skills"
export PI_EXTENSIONS_DIR="$tmp/extensions"

ext_src="$ROOT/extensions/pistack-title.ts"
ext_link="$PI_EXTENSIONS_DIR/pistack-title.ts"
[[ -f "$ext_src" ]] || fail "missing $ext_src"

# dry-run は何も作らない
"$ROOT/scripts/link.sh" --dry-run >/dev/null
[[ -e "$PI_EXTENSIONS_DIR" ]] && fail "dry-run created $PI_EXTENSIONS_DIR"

# link: スキルと同じく 1 ファイル 1 拡張でリンクする
"$ROOT/scripts/link.sh" >/dev/null
[[ -L "$ext_link" ]] || fail "$ext_link is not a symlink"
[[ "$(readlink "$ext_link")" == "$ext_src" ]] || fail "unexpected target: $(readlink "$ext_link")"
[[ -L "$PI_SKILLS_DIR/ichy-review" ]] || fail "skills are no longer linked"

# unlink: 拡張のリンクも外す
"$ROOT/scripts/link.sh" --unlink >/dev/null
[[ -e "$ext_link" || -L "$ext_link" ]] && fail "unlink left $ext_link"
[[ -e "$PI_SKILLS_DIR/ichy-review" || -L "$PI_SKILLS_DIR/ichy-review" ]] && fail "unlink left skills"

# リンク先が実ファイルならスキップして exit 1
printf 'not a symlink\n' >"$ext_link"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $ext_link exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $ext_link" || fail "missing skip message: $out"
rm -f "$ext_link"

# README に拡張の置き場所とターゲットが書かれている
grep -qF 'extensions/' "$ROOT/README.md" || fail "README should mention extensions/"
grep -qF 'PI_EXTENSIONS_DIR' "$ROOT/README.md" || fail "README should mention PI_EXTENSIONS_DIR"

echo "test-link-extensions: OK"
