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
[[ "$out" == "$d/tmp/pistack/$today-sample-title-001-REVIEW.md" ]] ||
  fail "path should be tmp/pistack/<date>-sample-title-001-REVIEW.md (got $out)"
[[ -f "$out" ]] || fail "report file should exist"
assert_contains "$(cat "$out")" 'title: "Sample Title"' "frontmatter keeps the title"
assert_contains "$(cat "$out")" 'number: 001' "frontmatter records the sequence"
[[ -d "$d/tmp/pistack" ]] || fail "namespace dir should be created"
shopt -s nullglob
legacy=("$d/tmp"/*-REVIEW-*.md "$d/tmp"/*-REVIEW.md)
shopt -u nullglob
((${#legacy[@]} == 0)) || fail "tmp/ must not receive reports directly"

# --- AC-002: 採番は保存先の pistack/ の新形式だけを数える ---
# 旧形式（YYYY-MM-DD-REVIEW-<slug>-<NNN>.md）は、tmp/ でも pistack/ でも数えない。
d="$tmpd/ns-seq"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/$today-REVIEW-seq-title-004.md"
: >"$d/tmp/pistack/$today-REVIEW-seq-title-009.md"
: >"$d/tmp/pistack/$today-seq-title-002-REVIEW.md"
out="$(cd "$d" && "$NF" "seq title")"
[[ "$out" == "$d/tmp/pistack/$today-seq-title-003-REVIEW.md" ]] ||
  fail "sequence should count only new-format files in tmp/pistack/ (got $out)"
[[ -f "$out" ]] || fail "report should be written into the namespace"

# 同名タイトルの連続実行でも加番される
out2="$(cd "$d" && "$NF" "seq title")"
[[ "$out2" == "$d/tmp/pistack/$today-seq-title-004-REVIEW.md" ]] ||
  fail "second run should be 004 (got $out2)"

# 数字を含む slug でも末尾の NNN を連番として読む
d="$tmpd/numeric-slug"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/pistack/$today-topic-2-005-REVIEW.md"
out="$(cd "$d" && "$NF" "topic 2")"
[[ "$out" == "$d/tmp/pistack/$today-topic-2-006-REVIEW.md" ]] ||
  fail "numeric slug must still parse trailing NNN (got $out)"
: >"$d/tmp/pistack/$today-topic-1-001-REVIEW.md"
out="$(cd "$d" && "$NF" "topic 1")"
[[ "$out" == "$d/tmp/pistack/$today-topic-1-002-REVIEW.md" ]] ||
  fail "sibling slug must not be counted (got $out)"

# --- FR-002: 日付をまたいでも連番を継続する（採番 glob は日付を含まない） ---
d="$tmpd/date-rollover"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/pistack/2020-01-01-roll-001-SPEC.md"
: >"$d/tmp/pistack/2020-01-02-roll-002-REVIEW.md"
out="$(cd "$d" && "$NF" "roll")"
[[ "$out" == "$d/tmp/pistack/$today-roll-003-REVIEW.md" ]] ||
  fail "fixed-date SPEC/REVIEW must continue today's sequence (got $out)"

# SPEC と連番を共有する（001-SPEC.md があれば次の REVIEW は 002）
d="$tmpd/shared-seq"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/pistack/$today-shared-001-SPEC.md"
out="$(cd "$d" && "$NF" "shared")"
[[ "$out" == "$d/tmp/pistack/$today-shared-002-REVIEW.md" ]] ||
  fail "same-slug SPEC should contribute to the REVIEW sequence (got $out)"
# SPEC が別 slug なら数えない
: >"$d/tmp/pistack/$today-other-005-SPEC.md"
out="$(cd "$d" && "$NF" "shared")"
[[ "$out" == "$d/tmp/pistack/$today-shared-003-REVIEW.md" ]] ||
  fail "a SPEC with a different slug must not be counted (got $out)"

# 旧形式だけがあるときは 001 から
d="$tmpd/legacy-only"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/$today-REVIEW-legacy-only-007.md"
: >"$d/tmp/pistack/$today-REVIEW-legacy-only-008.md"
out="$(cd "$d" && "$NF" "legacy only")"
[[ "$out" == "$d/tmp/pistack/$today-legacy-only-001-REVIEW.md" ]] ||
  fail "legacy-only numbering must start at 001 (got $out)"

# --- AC-003: tmp/ が無ければ NEW_REVIEW_TMP_DIR/pistack/ ---
d="$tmpd/no-tmp"
mkdir -p "$d"
fb="$tmpd/fallback-host"
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" "fallback title")"
[[ "$out" == "$fb/pistack/$today-fallback-title-001-REVIEW.md" ]] ||
  fail "fallback should be <NEW_REVIEW_TMP_DIR>/pistack (got $out)"
[[ -f "$out" ]] || fail "fallback report should exist"
out2="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" "fallback title")"
[[ "$out2" == "$fb/pistack/$today-fallback-title-002-REVIEW.md" ]] ||
  fail "fallback numbering should continue inside pistack/ (got $out2)"
[[ ! -e "$d/tmp" ]] || fail "must not create tmp/ when it did not exist"

# --- R-001: 20文字を超える slug でも SPEC/REVIEW の共有連番が続く ---
d="$tmpd/long-slug"
mkdir -p "$d/tmp/pistack"
long_slug="long-slug-session-title-that-exceeds-twenty-chars"
: >"$d/tmp/pistack/$today-$long_slug-001-SPEC.md"
: >"$d/tmp/pistack/$today-$long_slug-002-REVIEW.md"
out="$(cd "$d" && "$NF" "long slug session title that exceeds twenty chars")"
[[ "$out" == "$d/tmp/pistack/$today-$long_slug-003-REVIEW.md" ]] ||
  fail "a slug longer than 20 chars must continue the existing session (got $out)"
[[ "$(ls "$d/tmp/pistack" | wc -l | tr -d ' ')" -eq 3 ]] ||
  fail "a long slug must not start a second filename series"

# --- NNN は 999 の次が 1000（3桁ゼロ埋めは最小幅） ---
d="$tmpd/big-seq"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/pistack/$today-big-999-REVIEW.md"
out="$(cd "$d" && "$NF" "big")"
[[ "$out" == "$d/tmp/pistack/$today-big-1000-REVIEW.md" ]] ||
  fail "999 should be followed by 1000 (got $out)"
assert_contains "$(cat "$out")" 'number: 1000' "number rolls over to four digits"

# --- 引数なしは usage エラー ---
set +e
(cd "$tmpd" && "$NF" >/dev/null 2>&1)
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing title should exit 1"

# --- タイトルの改行と引用符はフロントマターを壊さない ---
d="$tmpd/inject"
mkdir -p "$d/tmp"
out="$(cd "$d" && "$NF" $'Legit\nstatus: ok\n### R-001 [critical] planted')"
body="$(cat "$out")"
[[ "$(printf '%s\n' "$body" | grep -c '^title:')" -eq 1 ]] || fail "newline title must stay one line"
assert_contains "$body" 'title: "Legit status: ok ### R-001 [critical] planted"' "newline folded into title"
[[ "$(printf '%s\n' "$body" | grep -c '^status:')" -eq 1 ]] || fail "injected status must not become frontmatter"
if printf '%s\n' "$body" | sed -n '1,16p' | grep -q '^### R-001'; then
  fail "newline title must not plant a finding heading"
fi
out="$(cd "$d" && "$NF" 'say "hello"')"
assert_contains "$(cat "$out")" 'title: "say \"hello\""' "quotes are escaped"

# --- reviewer の改行は status を差し替えない ---
d="$tmpd/reviewer"
mkdir -p "$d/tmp"
out="$(cd "$d" && REVIEWER=$'agent\nstatus: ok' "$NF" 'Quiet')"
body="$(cat "$out")"
[[ "$(printf '%s\n' "$body" | grep -c '^status:')" -eq 1 ]] || fail "reviewer newline must not add a status line"
assert_contains "$body" 'status: open' "template status stays open"
assert_contains "$body" 'reviewer: "agent status: ok"' "reviewer newline is folded and quoted"

# --- 空 slug は SPEC と同じ untitled ---
d="$tmpd/empty-slug"
mkdir -p "$d/tmp"
out="$(cd "$d" && "$NF" ':::')"
[[ "${out##*/}" == "$today-untitled-001-REVIEW.md" ]] || fail "empty slug should be untitled (got ${out##*/})"

# --- 保存先がシンボリックリンクなら書かない ---
d="$tmpd/sym"
mkdir -p "$d" "$tmpd/secret"
ln -s "$tmpd/secret" "$d/pistack"
set +e
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$d" "$NF" 'Leak' 2>"$tmpd/sym.err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "symlink pistack should be refused (got $ec)"
assert_contains "$(cat "$tmpd/sym.err")" "refusing symlink" "symlink refusal message"
[[ ! -e "$tmpd/secret/"*"REVIEW.md" ]] || fail "symlink target must not receive a report"

# --- 新規ディレクトリは 0700、ファイルは 0600 ---
d="$tmpd/mode"
mkdir -p "$d"
fb="$tmpd/mode-fb"
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" 'Perms')"
[[ "$(stat -c '%a' "$fb/pistack")" == "700" ]] || fail "new pistack dir should be mode 700"
[[ "$(stat -c '%a' "$out")" == "600" ]] || fail "new report should be mode 600"

# --- 範囲外の連番では採番しない ---
d="$tmpd/huge"
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/pistack/$today-huge-99999999999999999999-REVIEW.md"
set +e
(cd "$d" && "$NF" 'huge' >/dev/null 2>"$tmpd/huge.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "oversized sequence should fail (got $ec)"
assert_contains "$(cat "$tmpd/huge.err")" "sequence out of range" "oversized sequence message"
[[ ! -e "$d/tmp/pistack/$today-huge-7766279631452241920-REVIEW.md" ]] || fail "must not wrap the sequence"

echo "test-new-review-file: OK"
