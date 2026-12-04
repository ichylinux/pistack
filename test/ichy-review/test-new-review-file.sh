#!/usr/bin/env bash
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

d="$tmpd/ns-create"
mkdir -p "$d"
out="$(cd "$d" && "$NF" "Sample Title")"
[[ "$out" == "$d/.pistack/sessions/$today-sample-title-001-REVIEW.md" ]] ||
  fail "path should be <cwd>/.pistack/<date>-sample-title-001-REVIEW.md (got $out)"
[[ -f "$out" ]] || fail "report file should exist"
assert_contains "$(cat "$out")" 'title: "Sample Title"' "frontmatter keeps the title"
assert_contains "$(cat "$out")" 'number: 001' "frontmatter records the sequence"
[[ -d "$d/.pistack" ]] || fail "namespace dir should be created"
[[ ! -e "$d/tmp" ]] || fail "writer must not create tmp/"
[[ ! -e "/tmp/pistack/${out##*/}" ]] || fail "writer must not write /tmp/pistack"

d="$tmpd/ns-seq"
mkdir -p "$d/tmp" "$d/.pistack/sessions"
: >"$d/tmp/$today-REVIEW-seq-title-004.md"
: >"$d/.pistack/sessions/$today-REVIEW-seq-title-009.md"
: >"$d/.pistack/sessions/$today-seq-title-002-REVIEW.md"
out="$(cd "$d" && "$NF" "seq title")"
[[ "$out" == "$d/.pistack/sessions/$today-seq-title-003-REVIEW.md" ]] ||
  fail "sequence should count only new-format files in pistack/ (got $out)"
[[ -f "$out" ]] || fail "report should be written into the namespace"

# 同名タイトルの連続実行でも加番される
out2="$(cd "$d" && "$NF" "seq title")"
[[ "$out2" == "$d/.pistack/sessions/$today-seq-title-004-REVIEW.md" ]] ||
  fail "second run should be 004 (got $out2)"

# 数字を含む slug でも末尾の NNN を連番として読む
d="$tmpd/numeric-slug"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/$today-topic-2-005-REVIEW.md"
out="$(cd "$d" && "$NF" "topic 2")"
[[ "$out" == "$d/.pistack/sessions/$today-topic-2-006-REVIEW.md" ]] ||
  fail "numeric slug must still parse trailing NNN (got $out)"
: >"$d/.pistack/sessions/$today-topic-1-001-REVIEW.md"
out="$(cd "$d" && "$NF" "topic 1")"
[[ "$out" == "$d/.pistack/sessions/$today-topic-1-002-REVIEW.md" ]] ||
  fail "sibling slug must not be counted (got $out)"

# --- FR-002: 日付をまたいでも連番を継続する（採番 glob は日付を含まない） ---
d="$tmpd/date-rollover"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/2020-01-01-roll-001-SPEC.md"
: >"$d/.pistack/sessions/2020-01-02-roll-002-REVIEW.md"
out="$(cd "$d" && "$NF" "roll")"
[[ "$out" == "$d/.pistack/sessions/$today-roll-003-REVIEW.md" ]] ||
  fail "fixed-date SPEC/REVIEW must continue today's sequence (got $out)"

# SPEC と連番を共有する（001-SPEC.md があれば次の REVIEW は 002）
d="$tmpd/shared-seq"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/$today-shared-001-SPEC.md"
out="$(cd "$d" && "$NF" "shared")"
[[ "$out" == "$d/.pistack/sessions/$today-shared-002-REVIEW.md" ]] ||
  fail "same-slug SPEC should contribute to the REVIEW sequence (got $out)"
# SPEC が別 slug なら数えない
: >"$d/.pistack/sessions/$today-other-005-SPEC.md"
out="$(cd "$d" && "$NF" "shared")"
[[ "$out" == "$d/.pistack/sessions/$today-shared-003-REVIEW.md" ]] ||
  fail "a SPEC with a different slug must not be counted (got $out)"

# 旧形式だけがあるときは 001 から
d="$tmpd/legacy-only"
mkdir -p "$d/tmp" "$d/.pistack/sessions"
: >"$d/tmp/$today-REVIEW-legacy-only-007.md"
: >"$d/.pistack/sessions/$today-REVIEW-legacy-only-008.md"
out="$(cd "$d" && "$NF" "legacy only")"
[[ "$out" == "$d/.pistack/sessions/$today-legacy-only-001-REVIEW.md" ]] ||
  fail "legacy-only numbering must start at 001 (got $out)"

d="$tmpd/stale-env"
mkdir -p "$d"
fb="$tmpd/review-elsewhere"
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" "stale env")"
[[ "$out" == "$d/.pistack/sessions/$today-stale-env-001-REVIEW.md" ]] ||
  fail "NEW_REVIEW_TMP_DIR must not change the path (got $out)"
[[ -f "$out" ]] || fail "stale-env report should exist"
[[ ! -e "$fb" ]] || fail "NEW_REVIEW_TMP_DIR must not be created"
[[ ! -e "$d/tmp" ]] || fail "stale env must not create tmp/"
[[ ! -e "/tmp/pistack/${out##*/}" ]] || fail "stale env must not write /tmp/pistack"
out2="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" "$NF" "stale env")"
[[ "$out2" == "$d/.pistack/sessions/$today-stale-env-002-REVIEW.md" ]] ||
  fail "second run stays in pistack (got $out2)"

# --- R-001: 20文字を超える slug でも SPEC/REVIEW の共有連番が続く ---
d="$tmpd/long-slug"
mkdir -p "$d/.pistack/sessions"
long_slug="long-slug-session-title-over-twenty"
: >"$d/.pistack/sessions/$today-$long_slug-001-SPEC.md"
: >"$d/.pistack/sessions/$today-$long_slug-002-REVIEW.md"
out="$(cd "$d" && "$NF" "long slug session title over twenty")"
[[ "$out" == "$d/.pistack/sessions/$today-$long_slug-003-REVIEW.md" ]] ||
  fail "a slug longer than 20 chars must continue the existing session (got $out)"
[[ "$(ls "$d/.pistack/sessions" | wc -l | tr -d ' ')" -eq 3 ]] ||
  fail "a long slug must not start a second filename series"

# --- slug は最大40文字（超過分は切り捨て） ---
d="$tmpd/slug-cap"
mkdir -p "$d"
long_title="$(printf '%*s' 70 '' | tr ' ' x)"
out="$(cd "$d" && "$NF" "$long_title")"
[[ "${out##*/}" == "$today-${long_title:0:40}-001-REVIEW.md" ]] ||
  fail "slug should be truncated to 40 chars (got ${out##*/})"

# --- 40文字ちょうどはそのまま。41文字目以降は落ち、先頭は残る。C ロケールの日本語は分断しない ---
d="$tmpd/slug-bound"
mkdir -p "$d"
exact40="head-$(printf 'b%.0s' {1..35})"
[[ "$(printf '%s' "$exact40" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "exact40 fixture should be 40 bytes"
out="$(cd "$d" && LC_ALL=C LANG=C "$NF" "$exact40")"
[[ "${out##*/}" == "$today-${exact40}-001-REVIEW.md" ]] ||
  fail "40-char slug should be kept whole (got ${out##*/})"

pad39="$(printf 'b%.0s' {1..34})"
title41="head-${pad39}zqrest"
expect40="head-${pad39}z"
[[ "$(printf '%s' "$expect40" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "expect40 fixture should be 40 bytes"
out="$(cd "$d" && LC_ALL=C LANG=C "$NF" "$title41")"
[[ "${out##*/}" == "$today-${expect40}-001-REVIEW.md" ]] ||
  fail "41st char onward should be dropped and the head kept (got ${out##*/})"

ja_pad="$(printf 'あ%.0s' {1..34})"
ja_title="head-${ja_pad}いか"
ja_expect="head-${ja_pad}い"
out="$(cd "$d" && LC_ALL=C LANG=C "$NF" "$ja_title")"
[[ "${out##*/}" == "$today-${ja_expect}-001-REVIEW.md" ]] ||
  fail "C locale should keep the first 40 characters of a multibyte title (got ${out##*/})"
ja_slug="${out##*/}"
ja_slug="${ja_slug#"$today-"}"
ja_slug="${ja_slug%-001-REVIEW.md}"
printf '%s' "$ja_slug" | iconv -f UTF-8 -t UTF-8 >/dev/null ||
  fail "multibyte slug should be valid UTF-8"
ja_bytes="$(printf '%s' "$ja_slug" | LC_ALL=C wc -c | tr -d ' ')"
[[ "$ja_bytes" -eq 110 ]] ||
  fail "multibyte slug should be 40 characters (110 bytes), got $ja_bytes"

# --- UTF-8 ロケールでも符号点40文字で切る。引用符とバックスラッシュを含む境界は失敗しない ---
utf8_locale=""
if LC_ALL=C.UTF-8 bash -c 's=あ; [[ ${#s} -eq 1 ]]' 2>/dev/null; then
  utf8_locale=C.UTF-8
elif LC_ALL=C.utf8 bash -c 's=あ; [[ ${#s} -eq 1 ]]' 2>/dev/null; then
  utf8_locale=C.utf8
fi
if [[ -n "$utf8_locale" ]]; then
  d="$tmpd/slug-utf8"
  mkdir -p "$d"
  out="$(cd "$d" && LC_ALL="$utf8_locale" LANG="$utf8_locale" "$NF" "$ja_title")"
  [[ "${out##*/}" == "$today-${ja_expect}-001-REVIEW.md" ]] ||
    fail "UTF-8 locale should keep the first 40 characters (got ${out##*/})"
  utf8_slug="${out##*/}"
  utf8_slug="${utf8_slug#"$today-"}"
  utf8_slug="${utf8_slug%-001-REVIEW.md}"
  printf '%s' "$utf8_slug" | iconv -f UTF-8 -t UTF-8 >/dev/null ||
    fail "UTF-8 locale slug should be valid UTF-8"
  utf8_bytes="$(printf '%s' "$utf8_slug" | LC_ALL=C wc -c | tr -d ' ')"
  [[ "$utf8_bytes" -eq 110 ]] ||
    fail "UTF-8 locale slug should be 40 characters (110 bytes), got $utf8_bytes"
else
  echo "test-new-review-file: skip UTF-8 locale slug case" >&2
fi

d="$tmpd/slug-quote"
mkdir -p "$d"
qpad="$(printf 'b%.0s' {1..38})"
qtitle="${qpad}\\'zrest"
qexpect="${qpad}-'"
[[ "$(printf '%s' "$qexpect" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "quote boundary fixture should be 40 bytes"
out="$(cd "$d" && "$NF" "$qtitle")"
[[ "${out##*/}" == "$today-${qexpect}-001-REVIEW.md" ]] ||
  fail "quote and backslash title should truncate at 40 characters (got ${out##*/})"

# --- NNN は 999 の次が 1000（3桁ゼロ埋めは最小幅） ---
d="$tmpd/big-seq"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/$today-big-999-REVIEW.md"
out="$(cd "$d" && "$NF" "big")"
[[ "$out" == "$d/.pistack/sessions/$today-big-1000-REVIEW.md" ]] ||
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
mkdir -p "$d"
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
mkdir -p "$d"
out="$(cd "$d" && REVIEWER=$'agent\nstatus: ok' "$NF" 'Quiet')"
body="$(cat "$out")"
[[ "$(printf '%s\n' "$body" | grep -c '^status:')" -eq 1 ]] || fail "reviewer newline must not add a status line"
assert_contains "$body" 'status: open' "template status stays open"
assert_contains "$body" 'reviewer: "agent status: ok"' "reviewer newline is folded and quoted"

# --- 空 slug は SPEC と同じ untitled ---
d="$tmpd/empty-slug"
mkdir -p "$d"
out="$(cd "$d" && "$NF" ':::')"
[[ "${out##*/}" == "$today-untitled-001-REVIEW.md" ]] || fail "empty slug should be untitled (got ${out##*/})"

# --- 保存先がシンボリックリンクなら書かない ---
d="$tmpd/sym"
mkdir -p "$d" "$tmpd/secret"
ln -s "$tmpd/secret" "$d/.pistack"
set +e
out="$(cd "$d" && "$NF" 'Leak' 2>"$tmpd/sym.err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "symlink pistack should be refused (got $ec)"
assert_contains "$(cat "$tmpd/sym.err")" "refusing symlink" "symlink refusal message"
[[ ! -e "$tmpd/secret/"*"REVIEW.md" ]] || fail "symlink target must not receive a report"

# --- 新規ディレクトリは 0700、ファイルは 0600 ---
d="$tmpd/mode"
mkdir -p "$d"
out="$(cd "$d" && "$NF" 'Perms')"
[[ "$out" == "$d/.pistack/sessions/$today-perms-001-REVIEW.md" ]] || fail "perms report path (got $out)"
[[ "$(stat -c '%a' "$d/.pistack")" == "700" ]] || fail "new pistack dir should be mode 700"
[[ "$(stat -c '%a' "$d/.pistack/sessions")" == "700" ]] || fail "new sessions dir should be mode 700"
[[ "$(stat -c '%a' "$out")" == "600" ]] || fail "new report should be mode 600"

d="$tmpd/git-track"
mkdir -p "$d"
git -C "$d" init -q
out="$(cd "$d" && "$NF" "git track")"
rel="${out#"$d/"}"
[[ "$rel" == .pistack/sessions/$today-git-track-001-REVIEW.md ]] || fail "git-track path (got $out)"
status="$(git -C "$d" status --short --untracked-files=all -- "$rel")"
[[ "$status" == "?? $rel" ]] || fail "report should be untracked (got $status)"
if git -C "$d" check-ignore -q -- "$rel"; then
  fail "report must not be ignored"
fi
[[ ! -e "$d/.gitignore" ]] || fail "writer must not write a gitignore"
[[ ! -e "$d/tmp" ]] || fail "writer must not create tmp/"
[[ ! -e "/tmp/pistack/${out##*/}" ]] || fail "writer must not write /tmp/pistack"

# --- 範囲外の連番では採番しない ---
d="$tmpd/huge"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/$today-huge-99999999999999999999-REVIEW.md"
set +e
(cd "$d" && "$NF" 'huge' >/dev/null 2>"$tmpd/huge.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "oversized sequence should fail (got $ec)"
assert_contains "$(cat "$tmpd/huge.err")" "sequence out of range" "oversized sequence message"
[[ ! -e "$d/.pistack/sessions/$today-huge-7766279631452241920-REVIEW.md" ]] || fail "must not wrap the sequence"

echo "test-new-review-file: OK"
