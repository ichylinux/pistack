#!/usr/bin/env bash
# README.en.md（英語版）と README.md（日本語版）の言語切替行、フェンス数、mermaid の遷移行、相対リンクの実在を検査する。
# 見出し構成の一致は検査しない（SPEC 001 の決定）。スキル一覧の一致は scripts/verify.sh が担当する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ja="$ROOT/README.md"
en="${README_EN_UNDER_TEST:-$ROOT/README.en.md}"

fail() {
  echo "test-readme-en: FAIL: $*" >&2
  exit 1
}

# AC-001
[[ -f "$en" ]] || fail "README.en.md not found in repository root"

# AC-002
[[ "$(head -n 1 "$ja")" == '日本語 | [English](README.en.md)' ]] \
  || fail "README.md line 1 must be the language switch line"

# AC-003
[[ "$(head -n 1 "$en")" == '[日本語](README.md) | English' ]] \
  || fail "README.en.md line 1 must be the language switch line"

# AC-008: コードフェンス数（``` 行）の一致
fence_ja="$(grep -c '^```' "$ja" || true)"
fence_en="$(grep -c '^```' "$en" || true)"
[[ "$fence_ja" -eq "$fence_en" ]] || fail "code fence count differs: ja=$fence_ja en=$fence_en"

# AC-008: mermaid フェンス数の一致と、mermaid の遷移行（--> を含む行）の一致
mermaid_count() {
  grep -c '^```mermaid$' "$1" || true
}
[[ "$(mermaid_count "$ja")" -eq "$(mermaid_count "$en")" ]] \
  || fail "mermaid fence count differs"

transitions() {
  awk '
    /^```mermaid$/ { inb = 1; next }
    inb && /^```$/ { inb = 0; next }
    inb && /-->/ { line = $0; gsub(/^[ \t]+|[ \t]+$/, "", line); print line }
  ' "$1"
}
tr_ja="$(transitions "$ja")"
tr_en="$(transitions "$en")"
[[ -n "$tr_ja" ]] || fail "no mermaid transitions found in README.md"
[[ "$tr_ja" == "$tr_en" ]] || {
  diff <(printf '%s\n' "$tr_ja") <(printf '%s\n' "$tr_en") >&2 || true
  fail "mermaid transition lines differ"
}

# gate の状態ラベルは英訳しても幅上限に収まる短い表示名にする
gate_label_ok() {
  local lines
  lines="$(awk '
    /^```mermaid$/ { inb = 1; next }
    inb && /^```$/ { inb = 0; next }
    inb { line = $0; gsub(/^[ \t]+|[ \t]+$/, "", line); print line }
  ' "$1")"
  grep -qxF --text 'state "Session talk (PdM)" as gate' <<<"$lines"
}
gate_label_ok "$en" || fail "README.en.md gate state label is not Session talk (PdM)"
if [[ -z "${README_EN_UNDER_TEST:-}" ]]; then
  gate_work="$(mktemp -d)"
  trap 'rm -rf "$gate_work"' EXIT
  sed 's/state "Session talk (PdM)" as gate/state "Session talk (PdM writes the ASK)" as gate/' "$ROOT/README.en.md" >"$gate_work/old.md"
  README_EN_UNDER_TEST="$gate_work/old.md" bash "$0" >"$gate_work/out" 2>"$gate_work/err" && \
    fail "old gate state label was accepted"
  trap - EXIT
  rm -rf "$gate_work"
fi

# AC-009: README.en.md の相対リンクが全て実在する
# （コードフェンス外の ](target)。アンカー・http(s)・mailto・絶対パスは除く）
targets="$(
  awk '/^[[:space:]]*(```|~~~)/ { fence = !fence; next } !fence' "$en" |
    grep -oE '\]\([^)]+\)' |
    sed -e 's/^](//' -e 's/)$//' -e 's/[[:space:]].*$//' |
    sort -u
)"
checked=0
while IFS= read -r target; do
  [[ -z "$target" ]] && continue
  case "$target" in
    \#* | http://* | https://* | mailto:* | /* ) continue ;;
  esac
  checked=$((checked + 1))
  [[ -e "$ROOT/$target" ]] || fail "README.en.md relative link not found: $target"
done <<<"$targets"
[[ "$checked" -gt 0 ]] || fail "README.en.md has no relative links to check"

echo "test-readme-en: all passed"
