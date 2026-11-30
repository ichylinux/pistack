#!/usr/bin/env bash
# new-review-file.sh の保存先・採番の回帰テスト（tmp/pistack 名前空間）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-new-review-file: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3"
}

today="$(date +%Y-%m-%d)"

# --- AC-001: tmp/ があれば tmp/pistack/ に作り、tmp/ 直下には書かない ---
d="$tmpd/ns-create"
mkdir -p "$d/tmp"
out="$(cd "$d" && "$NF" "Sample Title")"
[[ "$out" == "$d/tmp/pistack/$today-REVIEW-sample-title-001.md" ]] ||
  fail "path should be tmp/pistack/<date>-REVIEW-sample-title-001.md (got $out)"
[[ -f "$out" ]] || fail "report file should exist"
assert_contains "$(cat "$out")" 'title: "Sample Title"' "frontmatter keeps the title"
assert_contains "$(cat "$out")" 'number: 001' "frontmatter records the sequence"
[[ -d "$d/tmp/pistack" ]] || fail "namespace dir should be created"
shopt -s nullglob
legacy=("$d/tmp"/*-REVIEW-*.md)
shopt -u nullglob
((${#legacy[@]} == 0)) || fail "tmp/ must not receive reports directly"

# --- AC-002: 採番は保存先の pistack/ だけで数える（旧 tmp/ のレポートは数えない） ---
d="$tmpd/ns-seq"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/$today-REVIEW-seq-title-004.md"
: >"$d/tmp/pistack/$today-REVIEW-seq-title-002.md"
out="$(cd "$d" && "$NF" "seq title")"
[[ "$out" == "$d/tmp/pistack/$today-REVIEW-seq-title-003.md" ]] ||
  fail "sequence should count only tmp/pistack/ (legacy 004 ignored; got $out)"
[[ -f "$out" ]] || fail "report should be written into the namespace"

# 同名タイトルの連続実行でも加番される
out2="$(cd "$d" && "$NF" "seq title")"
[[ "$out2" == "$d/tmp/pistack/$today-REVIEW-seq-title-004.md" ]] ||
  fail "second run should be 004 (got $out2)"

# 旧 tmp/ だけにレポートがあるときは 001 から
mkdir -p "$d/tmp"
: >"$d/tmp/$today-REVIEW-legacy-only-007.md"
out="$(cd "$d" && "$NF" "legacy only")"
[[ "$out" == "$d/tmp/pistack/$today-REVIEW-legacy-only-001.md" ]] ||
  fail "legacy-only numbering must start at 001 (got $out)"

# --- AC-003: tmp/ が無ければ NEW_REVIEW_TMP_DIR/pistack/ ---
d="$tmpd/no-tmp"
mkdir -p "$d"
fb="$tmpd/fallback-host"
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" "fallback title")"
[[ "$out" == "$fb/pistack/$today-REVIEW-fallback-title-001.md" ]] ||
  fail "fallback should be <NEW_REVIEW_TMP_DIR>/pistack (got $out)"
[[ -f "$out" ]] || fail "fallback report should exist"
out2="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" "fallback title")"
[[ "$out2" == "$fb/pistack/$today-REVIEW-fallback-title-002.md" ]] ||
  fail "fallback numbering should continue inside pistack/ (got $out2)"
[[ ! -e "$d/tmp" ]] || fail "must not create tmp/ when it did not exist"

# --- 引数なしは usage エラー ---
set +e
(cd "$tmpd" && "$NF" >/dev/null 2>&1)
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing title should exit 1"

echo "test-new-review-file: OK"
