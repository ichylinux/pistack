#!/usr/bin/env bash
# new-spec-file.sh の契約テスト。命名・保存先・共有連番・改版メタデータを検証する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-new-spec-file: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg"
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" != *"$needle"* ]] || fail "$msg"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

date_str="$(date +%Y-%m-%d)"

mkdir -p "$tmpd/proj1"
out="$(cd "$tmpd/proj1" && bash "$NS" "My Feature")"
expected="$tmpd/proj1/.pistack/sessions/$date_str-my-feature-001-SPEC.md"
[[ "$out" == "$expected" ]] || fail "stdout should be the absolute path (got $out)"
[[ -f "$expected" ]] || fail "spec file not created"
[[ ! -d "$tmpd/proj1/docs" ]] || fail "docs/ must not be created"
[[ ! -d "$tmpd/proj1/specs" ]] || fail "specs/ must not be created"
[[ ! -e "$tmpd/proj1/tmp" ]] || fail "writer must not create tmp/"
[[ -d "$tmpd/proj1/.pistack/tmp/locks" ]] || fail "writer should create .pistack/tmp/locks"
[[ "$(stat -c '%a' "$tmpd/proj1/.pistack/tmp")" == "700" ]] || fail ".pistack/tmp mode 700"
[[ "$(stat -c '%a' "$tmpd/proj1/.pistack/tmp/locks")" == "700" ]] || fail ".pistack/tmp/locks mode 700"
[[ ! -e "$tmpd/proj1/.pistack/claims" ]] || fail "default numbering must not create .pistack/claims"
[[ ! -e "/tmp/pistack/${expected##*/}" ]] || fail "writer must not write /tmp/pistack"
body="$(cat "$expected")"
assert_contains "$body" 'title: "My Feature"' "frontmatter title"
assert_contains "$body" "number: 001" "frontmatter number is 3-digit"
assert_contains "$body" "status: draft" "frontmatter status"
assert_contains "$body" "kind: feature" "default kind feature"
assert_not_contains "$body" "### 不具合の再現と回帰" "feature spec has no regression section"
assert_contains "$body" "supersedes: []" "first spec supersedes nothing"
assert_contains "$body" "# SPEC: My Feature" "heading"
assert_contains "$body" "FR-001" "functional requirement placeholder"
assert_contains "$body" "NFR-001" "non-functional requirement placeholder"
assert_contains "$body" "AC-001" "acceptance criteria placeholder"
assert_contains "$body" "Q-001 [blocking]" "open-question example"
assert_contains "$body" "## 8. 未解決の質問" "open questions section"
assert_contains "$body" "## 9. 実装メモ" "implementation notes section"
assert_contains "$body" "| $date_str | 001 | 初版 |" "first changelog row"

# --- same slug: SPEC and REVIEW share the sequence -------------------------
out2="$(cd "$tmpd/proj1" && bash "$NS" "My Feature")"
expected2="$tmpd/proj1/.pistack/sessions/$date_str-my-feature-002-SPEC.md"
[[ "$out2" == "$expected2" ]] || fail "second spec should be 002 (got $out2)"
body2="$(cat "$expected2")"
assert_contains "$body2" "number: 002" "revision number"
assert_contains "$body2" "supersedes: [\"$date_str-my-feature-001-SPEC.md\"]" "revision supersedes 001"
assert_contains "$body2" "| $date_str | 002 | 改版（$date_str-my-feature-001-SPEC.md を置換） |" "revision changelog row"
assert_contains "$(cat "$expected")" "status: superseded" "old spec is superseded"

# --- --no-touch-old leaves the previous SPEC status alone -----------------
out3="$(cd "$tmpd/proj1" && bash "$NS" "My Feature" --no-touch-old)"
expected3="$tmpd/proj1/.pistack/sessions/$date_str-my-feature-003-SPEC.md"
[[ "$out3" == "$expected3" ]] || fail "third spec should be 003 (got $out3)"
assert_contains "$(cat "$expected3")" "supersedes: [\"$date_str-my-feature-002-SPEC.md\"]" "chain to 002"
assert_contains "$(cat "$expected2")" "status: draft" "--no-touch-old keeps 002 draft"

# --- existing 001-SPEC.md: next SPEC is 002 -------------------------------
d="$tmpd/proj2"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/$date_str-existing-001-SPEC.md"
out4="$(cd "$d" && bash "$NS" "Existing")"
[[ "$out4" == "$d/.pistack/sessions/$date_str-existing-002-SPEC.md" ]] ||
  fail "existing 001-SPEC should make the next SPEC 002 (got $out4)"
assert_contains "$(cat "$out4")" "number: 002" "number continues after 001-SPEC"
assert_contains "$(cat "$d/.pistack/sessions/$date_str-existing-001-SPEC.md")" "status: superseded" "old SPEC superseded"

# --- existing 001-SPEC.md + 002-REVIEW.md: next SPEC is 003 --------------
d="$tmpd/proj3"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/$date_str-mixed-001-SPEC.md"
printf 'status: open\n' >"$d/.pistack/sessions/$date_str-mixed-002-REVIEW.md"
out5="$(cd "$d" && bash "$NS" "Mixed")"
[[ "$out5" == "$d/.pistack/sessions/$date_str-mixed-003-SPEC.md" ]] ||
  fail "SPEC+REVIEW should make the next SPEC 003 (got $out5)"
assert_contains "$(cat "$out5")" "number: 003" "shared sequence counts REVIEWs"
assert_contains "$(cat "$out5")" "supersedes: [\"$date_str-mixed-001-SPEC.md\"]" "supersedes the latest SPEC only"
assert_contains "$(cat "$d/.pistack/sessions/$date_str-mixed-001-SPEC.md")" "status: superseded" "old SPEC superseded"
assert_contains "$(cat "$d/.pistack/sessions/$date_str-mixed-002-REVIEW.md")" "status: open" "REVIEW status must not change"

# --- a different slug does not share the sequence ------------------------
d="$tmpd/proj4"
mkdir -p "$d/.pistack/sessions"
printf 'status: draft\n' >"$d/.pistack/sessions/$date_str-other-001-SPEC.md"
out6="$(cd "$d" && bash "$NS" "Another")"
[[ "$out6" == "$d/.pistack/sessions/$date_str-another-001-SPEC.md" ]] ||
  fail "sibling slug must restart at 001 (got $out6)"

# --- FR-002: 日付をまたいでも連番を継続する（採番 glob は日付を含まない） ---
d="$tmpd/date-rollover"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/2020-01-01-roll-001-SPEC.md"
printf 'status: open\n' >"$d/.pistack/sessions/2020-01-02-roll-002-REVIEW.md"
out_roll="$(cd "$d" && bash "$NS" "roll")"
[[ "$out_roll" == "$d/.pistack/sessions/$date_str-roll-003-SPEC.md" ]] ||
  fail "fixed-date SPEC/REVIEW must continue today's sequence (got $out_roll)"
assert_contains "$(cat "$out_roll")" "number: 003" "date rollover keeps the shared sequence"
assert_contains "$(cat "$out_roll")" "supersedes: [\"2020-01-01-roll-001-SPEC.md\"]" "date rollover supersedes the dated SPEC"
assert_contains "$(cat "$d/.pistack/sessions/2020-01-01-roll-001-SPEC.md")" "status: superseded" "dated SPEC is superseded"
assert_contains "$(cat "$d/.pistack/sessions/2020-01-02-roll-002-REVIEW.md")" "status: open" "dated REVIEW status is untouched"

# --- 数字・日本語 slug でも末尾 NNN を連番として読む --------------------
d="$tmpd/slug-kinds"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/2020-05-05-回帰テスト-2-003-SPEC.md"
out_num="$(cd "$d" && bash "$NS" "回帰テスト 2")"
[[ "$out_num" == "$d/.pistack/sessions/$date_str-回帰テスト-2-004-SPEC.md" ]] ||
  fail "numeric/japanese slug must parse the trailing NNN (got $out_num)"
assert_contains "$(cat "$out_num")" "number: 004" "numeric/japanese slug number"
mkdir -p "$tmpd/proj-slug-ja"
out_ja="$(cd "$tmpd/proj-slug-ja" && bash "$NS" "日本語 タイトル")"
[[ "${out_ja##*/}" == "$date_str-日本語-タイトル-001-SPEC.md" ]] ||
  fail "japanese slug generation (got ${out_ja##*/})"

# --- --dir overrides the default and resolves relative paths --------------
mkdir -p "$tmpd/proj5"
out7="$(cd "$tmpd/proj5" && bash "$NS" "With Dir" --dir rel)"
[[ "$out7" == "$tmpd/proj5/rel/$date_str-with-dir-001-SPEC.md" ]] ||
  fail "--dir should win and resolve relative (got $out7)"
[[ -f "$out7" ]] || fail "--dir file not created"
[[ -d "$tmpd/proj5/claims" && ! -e "$tmpd/proj5/tmp" ]] || fail "--dir rel should use parent claims/ without tmp/"
out7_docs="$(cd "$tmpd/proj5" && bash "$NS" "Docs Dir" --dir docs/specs)"
[[ -f "$out7_docs" && -d "$tmpd/proj5/docs/claims" && ! -e "$tmpd/proj5/docs/tmp" ]] ||
  fail "--dir docs/specs should use docs/claims and not create docs/tmp"

# --- --dir と SPEC_DIR の同時指定では --dir が勝つ -----------------------
out_pri="$(cd "$tmpd/proj5" && SPEC_DIR="$tmpd/envdir-priority" bash "$NS" "Pri Both" --dir cli)"
[[ "$out_pri" == "$tmpd/proj5/cli/$date_str-pri-both-001-SPEC.md" ]] ||
  fail "--dir should win over SPEC_DIR (got $out_pri)"
[[ ! -e "$tmpd/envdir-priority" ]] || fail "SPEC_DIR must not be created when --dir wins"

# --- --dir 先に同 slug の 001-SPEC.md があれば 002 -----------------------
d="$tmpd/dir-existing"
mkdir -p "$d/cli"
printf 'status: implemented\n' >"$d/cli/$date_str-dir-existing-001-SPEC.md"
out_dir_seq="$(cd "$d" && bash "$NS" "Dir Existing" --dir cli)"
[[ "$out_dir_seq" == "$d/cli/$date_str-dir-existing-002-SPEC.md" ]] ||
  fail "--dir target 001-SPEC should make the next SPEC 002 (got $out_dir_seq)"
assert_contains "$(cat "$d/cli/$date_str-dir-existing-001-SPEC.md")" "status: superseded" "old SPEC inside --dir is superseded"

# --- SPEC_DIR overrides the default ---------------------------------------
mkdir -p "$tmpd/proj6"
out8="$(cd "$tmpd/proj6" && SPEC_DIR="$tmpd/envdir" bash "$NS" "Env Dir")"
[[ "$out8" == "$tmpd/envdir/$date_str-env-dir-001-SPEC.md" ]] ||
  fail "SPEC_DIR should win (got $out8)"

# empty SPEC_DIR falls back to the default location
mkdir -p "$tmpd/proj6b"
out8b="$(cd "$tmpd/proj6b" && SPEC_DIR="" bash "$NS" "Empty Env")"
[[ "$out8b" == "$tmpd/proj6b/.pistack/sessions/$date_str-empty-env-001-SPEC.md" ]] ||
  fail "empty SPEC_DIR should use <cwd>/.pistack/sessions (got $out8b)"
[[ ! -e "$tmpd/proj6b/tmp" ]] || fail "empty SPEC_DIR must not create tmp/"
[[ ! -e "/tmp/pistack/${out8b##*/}" ]] || fail "empty SPEC_DIR must not write /tmp/pistack"

mkdir -p "$tmpd/proj7"
fb="$tmpd/fallback-host"
out9="$(cd "$tmpd/proj7" && NEW_REVIEW_TMP_DIR="$fb" bash "$NS" "Fallback Title")"
[[ "$out9" == "$tmpd/proj7/.pistack/sessions/$date_str-fallback-title-001-SPEC.md" ]] ||
  fail "NEW_REVIEW_TMP_DIR must not change the path (got $out9)"
[[ -f "$out9" ]] || fail "stale-env spec should exist"
[[ ! -e "$fb" ]] || fail "NEW_REVIEW_TMP_DIR must not be created"
[[ ! -e "$tmpd/proj7/tmp" ]] || fail "stale env must not create tmp/"
[[ ! -e "/tmp/pistack/${out9##*/}" ]] || fail "stale env must not write /tmp/pistack"

# --- title escaping: quotes keep one YAML line ----------------------------
mkdir -p "$tmpd/proj8"
out10="$(cd "$tmpd/proj8" && bash "$NS" 'A "quoted" title')"
body10="$(cat "$out10")"
assert_contains "$body10" 'title: "A \"quoted\" title"' "quotes are escaped"
[[ "$(printf '%s\n' "$body10" | grep -c '^title:')" -eq 1 ]] || fail "title must stay one line"

# --- title escaping: newlines/tabs are folded ----------------------------
mkdir -p "$tmpd/proj9"
out11="$(cd "$tmpd/proj9" && bash "$NS" $'T\nstatus: implemented')"
body11="$(cat "$out11")"
assert_contains "$body11" 'title: "T status: implemented"' "newline folded into title"
assert_contains "$body11" "status: draft" "real frontmatter status survives"
assert_not_contains "$body11" $'\nstatus: implemented' "newline cannot inject a status line"
[[ "$(printf '%s\n' "$body11" | grep -c '^title:')" -eq 1 ]] || fail "newline title must stay one line"

# --- slug sanitization -----------------------------------------------------
mkdir -p "$tmpd/proj10"
out12="$(cd "$tmpd/proj10" && bash "$NS" "A / B: C?")"
[[ "${out12##*/}" == "$date_str-a-b-c-001-SPEC.md" ]] || fail "slug sanitization (got ${out12##*/})"

# --- slug は最大40文字（超過分は切り捨て） ---
mkdir -p "$tmpd/slug-cap"
long_title="$(printf '%*s' 70 '' | tr ' ' x)"
out_cap="$(cd "$tmpd/slug-cap" && bash "$NS" "$long_title")"
[[ "${out_cap##*/}" == "$date_str-${long_title:0:40}-001-SPEC.md" ]] ||
  fail "slug should be truncated to 40 chars (got ${out_cap##*/})"

# --- 40文字ちょうどはそのまま。41文字目以降は落ち、先頭は残る。C ロケールの日本語は分断しない ---
mkdir -p "$tmpd/slug-bound"
exact40="head-$(printf 'b%.0s' {1..35})"
[[ "$(printf '%s' "$exact40" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "exact40 fixture should be 40 bytes"
out_exact="$(cd "$tmpd/slug-bound" && LC_ALL=C LANG=C bash "$NS" "$exact40")"
[[ "${out_exact##*/}" == "$date_str-${exact40}-001-SPEC.md" ]] ||
  fail "40-char slug should be kept whole (got ${out_exact##*/})"

pad39="$(printf 'b%.0s' {1..34})"
title41="head-${pad39}zqrest"
expect40="head-${pad39}z"
[[ "$(printf '%s' "$expect40" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "expect40 fixture should be 40 bytes"
out41="$(cd "$tmpd/slug-bound" && LC_ALL=C LANG=C bash "$NS" "$title41")"
[[ "${out41##*/}" == "$date_str-${expect40}-001-SPEC.md" ]] ||
  fail "41st char onward should be dropped and the head kept (got ${out41##*/})"

ja_pad="$(printf 'あ%.0s' {1..34})"
ja_title="head-${ja_pad}いか"
ja_expect="head-${ja_pad}い"
out_ja="$(cd "$tmpd/slug-bound" && LC_ALL=C LANG=C bash "$NS" "$ja_title")"
[[ "${out_ja##*/}" == "$date_str-${ja_expect}-001-SPEC.md" ]] ||
  fail "C locale should keep the first 40 characters of a multibyte title (got ${out_ja##*/})"
ja_slug="${out_ja##*/}"
ja_slug="${ja_slug#"$date_str-"}"
ja_slug="${ja_slug%-001-SPEC.md}"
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
  mkdir -p "$tmpd/slug-utf8"
  out_utf8="$(cd "$tmpd/slug-utf8" && LC_ALL="$utf8_locale" LANG="$utf8_locale" bash "$NS" "$ja_title")"
  [[ "${out_utf8##*/}" == "$date_str-${ja_expect}-001-SPEC.md" ]] ||
    fail "UTF-8 locale should keep the first 40 characters (got ${out_utf8##*/})"
  utf8_slug="${out_utf8##*/}"
  utf8_slug="${utf8_slug#"$date_str-"}"
  utf8_slug="${utf8_slug%-001-SPEC.md}"
  printf '%s' "$utf8_slug" | iconv -f UTF-8 -t UTF-8 >/dev/null ||
    fail "UTF-8 locale slug should be valid UTF-8"
  utf8_bytes="$(printf '%s' "$utf8_slug" | LC_ALL=C wc -c | tr -d ' ')"
  [[ "$utf8_bytes" -eq 110 ]] ||
    fail "UTF-8 locale slug should be 40 characters (110 bytes), got $utf8_bytes"
else
  echo "test-new-spec-file: skip UTF-8 locale slug case" >&2
fi

mkdir -p "$tmpd/slug-quote"
qpad="$(printf 'b%.0s' {1..38})"
qtitle="${qpad}\\'zrest"
qexpect="${qpad}-'"
[[ "$(printf '%s' "$qexpect" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "quote boundary fixture should be 40 bytes"
out_q="$(cd "$tmpd/slug-quote" && bash "$NS" "$qtitle")"
[[ "${out_q##*/}" == "$date_str-${qexpect}-001-SPEC.md" ]] ||
  fail "quote and backslash title should truncate at 40 characters (got ${out_q##*/})"

# --- R-001: 20文字を超える slug でも SPEC/REVIEW の共有連番が続く ---
d="$tmpd/long-slug"
mkdir -p "$d/.pistack/sessions"
long_slug="long-slug-session-title-over-twenty"
printf 'status: implemented\n' >"$d/.pistack/sessions/$date_str-$long_slug-001-SPEC.md"
printf 'status: open\n' >"$d/.pistack/sessions/$date_str-$long_slug-002-REVIEW.md"
out_long="$(cd "$d" && bash "$NS" "long slug session title over twenty")"
[[ "$out_long" == "$d/.pistack/sessions/$date_str-$long_slug-003-SPEC.md" ]] ||
  fail "a slug longer than 20 chars must continue the existing session (got $out_long)"
[[ "$(ls "$d/.pistack/sessions" | wc -l | tr -d ' ')" -eq 3 ]] ||
  fail "a long slug must not start a second filename series"
assert_contains "$(cat "$out_long")" "number: 003" "long slug number continues the shared sequence"
assert_contains "$(cat "$out_long")" "supersedes: [\"$date_str-$long_slug-001-SPEC.md\"]" "long slug supersedes the earlier SPEC"
assert_contains "$(cat "$d/.pistack/sessions/$date_str-$long_slug-001-SPEC.md")" "status: superseded" "long slug old SPEC is superseded"
assert_contains "$(cat "$d/.pistack/sessions/$date_str-$long_slug-002-REVIEW.md")" "status: open" "long slug REVIEW status is untouched"

# --- NNN は 999 の次が 1000（3桁ゼロ埋めは最小幅） ---
d="$tmpd/big-seq"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/$date_str-big-999-SPEC.md"
out_big="$(cd "$d" && bash "$NS" "big")"
[[ "$out_big" == "$d/.pistack/sessions/$date_str-big-1000-SPEC.md" ]] ||
  fail "999 should be followed by 1000 (got $out_big)"
assert_contains "$(cat "$out_big")" "number: 1000" "number rolls over to four digits"

# --- errors ----------------------------------------------------------------
set +e
(cd "$tmpd/proj1" && bash "$NS") >/dev/null 2>"$tmpd/e1"; ec=$?
set -e
assert_status 1 "$ec" "missing title"

set +e
(cd "$tmpd/proj1" && bash "$NS" $'\t') >/dev/null 2>"$tmpd/e2"; ec=$?
set -e
assert_status 1 "$ec" "tab-only title"

set +e
(cd "$tmpd/proj1" && bash "$NS" --bogus "X") >/dev/null 2>"$tmpd/e3"; ec=$?
set -e
assert_status 1 "$ec" "unknown option"

# 旧 SPEC に status 行が無いときは supersede せず失敗する（新 SPEC を残さない）
d="$tmpd/no-status-old"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/$date_str-no-status-001-SPEC.md"
set +e
(cd "$d" && bash "$NS" "No Status") >/dev/null 2>"$tmpd/e4"; ec=$?
set -e
assert_status 1 "$ec" "old SPEC without a status line"
assert_contains "$(cat "$tmpd/e4")" "old SPEC has no status line" "warns about the missing status line"
[[ ! -e "$d/.pistack/sessions/$date_str-no-status-002-SPEC.md" ]] ||
  fail "must not create a SPEC that claims an un-superseded old SPEC"

# --- help output is complete ----------------------------------------------
set +e
help_out="$(bash "$NS" --help 2>&1)"; ec=$?
set -e
assert_status 0 "$ec" "help exit"
assert_contains "$help_out" "3. <cwd>/.pistack/sessions" "help shows the default location"
assert_contains "$help_out" 'non-empty $SPEC_DIR' "help shows SPEC_DIR"
assert_not_contains "$help_out" "NEW_REVIEW_TMP_DIR" "help must not mention NEW_REVIEW_TMP_DIR"
assert_not_contains "$help_out" "tmp/pistack" "help must not mention tmp/pistack"
assert_contains "$help_out" "<YYYY-MM-DD>-<slug>-<NNN>-SPEC.md" "help shows the file name format"
assert_contains "$help_out" "shared by SPEC, REVIEW and ASK" "help shows the shared sequence"
assert_contains "$help_out" "Run it from the project root" "help shows cwd note"
assert_contains "$help_out" "--no-touch-old" "help shows revision flag"
assert_contains "$help_out" "--kind feature|bugfix" "help shows --kind"
assert_not_contains "$help_out" "docs/specs" "help must not mention docs/specs"

# --- --kind feature / bugfix / invalid -----------------------------------
mkdir -p "$tmpd/kind-feature"
out_kf="$(cd "$tmpd/kind-feature" && bash "$NS" "Kind Feature" --kind feature)"
body_kf="$(cat "$out_kf")"
assert_contains "$body_kf" "kind: feature" "--kind feature"
assert_not_contains "$body_kf" "### 不具合の再現と回帰" "--kind feature has no regression section"
for n in 1 2 3 4 5 6 7 8 9 10; do
  assert_contains "$body_kf" "## $n." "feature headings include ## $n."
done

mkdir -p "$tmpd/kind-bugfix"
out_kb="$(cd "$tmpd/kind-bugfix" && bash "$NS" "Kind Bugfix" --kind bugfix)"
body_kb="$(cat "$out_kb")"
assert_contains "$body_kb" "kind: bugfix" "--kind bugfix"
assert_contains "$body_kb" "### 不具合の再現と回帰" "bugfix regression section"
assert_contains "$body_kb" "再現テストが、修正前のコードで失敗し" "bugfix AC-001"
assert_contains "$body_kb" "回帰チェック: 変えない振る舞い" "bugfix AC-002"
assert_contains "$body_kb" "- 症状（実際の動作）:" "bugfix symptom"
assert_contains "$body_kb" "- 期待する動作と根拠:" "bugfix expected"
assert_contains "$body_kb" "- 原因:" "bugfix cause"
assert_contains "$body_kb" "- 再現手順: （環境、入力、操作）" "bugfix repro steps"
assert_contains "$body_kb" "- 再現の自動化:" "bugfix automation"
assert_contains "$body_kb" "- 再現テスト:" "bugfix repro test"
assert_contains "$body_kb" "- 修正前の結果:" "bugfix before"
assert_contains "$body_kb" "- 修正後の結果:" "bugfix after"
assert_contains "$body_kb" "- 回帰チェック:" "bugfix regression check"
assert_contains "$body_kb" "- 手動確認:" "bugfix manual"

sec7_kb="$(awk '/^## 7\. テスト計画$/,/^## 8\. / { if ($0 !~ /^## 8\./) print }' "$out_kb")"
[[ "$(grep -c '^kind:' "$out_kb")" -eq 1 ]] || fail "bugfix SPEC must have exactly one kind: line"
assert_contains "$sec7_kb" $'手動で確認する場合の操作と合格条件:\n\n### 不具合の再現と回帰' \
  "bugfix regression subsection follows blank line after manual line"
expected_bugfix_items=(
  "- 症状（実際の動作）:"
  "- 期待する動作と根拠:"
  "- 原因:"
  "- 再現手順: （環境、入力、操作）"
  "- 再現の自動化: （できる / できない。できないときは理由）"
  "- 再現テスト: （層、ファイル、ケース）"
  "- 修正前の結果: （コマンドと失敗の内容）"
  "- 修正後の結果: （コマンドと結果）"
  "- 回帰チェック: （範囲、コマンドと結果）"
  "- 手動確認: （再現を自動化できないときだけ。操作、合格条件、結果または未実施）"
)
prev=""
for item in "${expected_bugfix_items[@]}"; do
  if [[ -n "$prev" ]]; then
  assert_contains "$sec7_kb" "${prev}"$'\n'"${item}" "bugfix item order: ${item}"
  fi
  prev="$item"
done

mkdir -p "$tmpd/kind-default"
out_kd="$(cd "$tmpd/kind-default" && bash "$NS" "Kind Default")"
sec7_kd="$(awk '/^## 7\. テスト計画$/,/^## 8\. / { if ($0 !~ /^## 8\./) print }' "$out_kd")"
# $(...) は末尾の改行を落とすので、番兵 x を付けて空行の数を保つ
gap_kd="$(awk '/^- 手動で確認する場合の操作と合格条件:$/,/^## 8\. /' "$out_kd"; printf x)"
[[ "$gap_kd" == $'- 手動で確認する場合の操作と合格条件:\n\n## 8. 未解決の質問\nx' ]] ||
  fail "feature section 7 must end with manual line and exactly one blank line"
assert_not_contains "$sec7_kd" "### 不具合の再現と回帰" "default kind section 7 has no regression heading"

d="$tmpd/kind-invalid"
mkdir -p "$d/.pistack/sessions"
printf 'status: draft\n' >"$d/.pistack/sessions/$date_str-invalid-kind-001-SPEC.md"

assert_invalid_kind() { # <extra args...>
  set +e
  (cd "$d" && bash "$NS" "invalid kind" "$@") >/dev/null 2>"$tmpd/kind-err"
  local ec=$?
  set -e
  assert_status 1 "$ec" "invalid --kind ($*)"
  assert_contains "$(cat "$tmpd/kind-err")" "--kind must be feature or bugfix" "invalid --kind message"
  [[ ! -e "$d/.pistack/sessions/$date_str-invalid-kind-002-SPEC.md" ]] ||
    fail "invalid --kind must not create a new SPEC"
  assert_contains "$(cat "$d/.pistack/sessions/$date_str-invalid-kind-001-SPEC.md")" "status: draft" "old SPEC unchanged on invalid --kind"
}

assert_invalid_kind --kind other
assert_invalid_kind --kind
assert_invalid_kind --kind ""

# --- 本文の status 行はフロントマターの代わりにならない ---
d="$tmpd/body-status"
mkdir -p "$d/.pistack/sessions"
cat >"$d/.pistack/sessions/$date_str-body-status-001-SPEC.md" <<'EOF'
---
title: "old"
---

status: draft
EOF
set +e
(cd "$d" && bash "$NS" 'body status' >/dev/null 2>"$tmpd/e5")
ec=$?
set -e
assert_status 1 "$ec" "body status line is not frontmatter"
assert_contains "$(cat "$d/.pistack/sessions/$date_str-body-status-001-SPEC.md")" "status: draft" "body line is unchanged"
[[ ! -e "$d/.pistack/sessions/$date_str-body-status-002-SPEC.md" ]] || fail "must not create a SPEC when frontmatter has no status"

# --- slug は引用した YAML スカラー ---
mkdir -p "$tmpd/slugyaml"
out_slug="$(cd "$tmpd/slugyaml" && bash "$NS" '{injected}')"
assert_contains "$(cat "$out_slug")" 'slug: "{injected}"' "slug is a quoted scalar"

# --- 空 slug は REVIEW と同じ untitled ---
mkdir -p "$tmpd/empty-slug"
out_empty="$(cd "$tmpd/empty-slug" && bash "$NS" ':::')"
[[ "${out_empty##*/}" == "$date_str-untitled-001-SPEC.md" ]] ||
  fail "empty slug should be untitled (got ${out_empty##*/})"

# --- 旧 SPEC がシンボリックリンクなら実体を書き換えない ---
d="$tmpd/symlink-old"
mkdir -p "$d/.pistack/sessions" "$tmpd/outside"
printf 'status: draft\nkeep me\n' >"$tmpd/outside/real-spec.md"
ln -s "$tmpd/outside/real-spec.md" "$d/.pistack/sessions/$date_str-symlink-001-SPEC.md"
set +e
(cd "$d" && bash "$NS" 'symlink' >/dev/null 2>"$tmpd/e6")
ec=$?
set -e
assert_status 1 "$ec" "symlink SPEC is refused"
assert_contains "$(cat "$tmpd/outside/real-spec.md")" "status: draft" "symlink target is unchanged"
assert_contains "$(cat "$tmpd/outside/real-spec.md")" "keep me" "symlink target body is unchanged"
[[ ! -e "$d/.pistack/sessions/$date_str-symlink-002-SPEC.md" ]] || fail "must not create a SPEC for a symlink predecessor"

# --- 保存先がシンボリックリンクなら書かない ---
d="$tmpd/symdir"
mkdir -p "$d" "$tmpd/secret-spec"
ln -s "$tmpd/secret-spec" "$d/.pistack"
set +e
(cd "$d" && bash "$NS" 'Leak' >/dev/null 2>"$tmpd/e7")
ec=$?
set -e
assert_status 1 "$ec" "symlink spec dir is refused"
[[ ! -e "$tmpd/secret-spec/"*"SPEC.md" ]] || fail "symlink target must not receive a spec"

# --- 範囲外の連番では採番しない ---
d="$tmpd/huge-spec"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/$date_str-huge-99999999999999999999-SPEC.md"
set +e
(cd "$d" && bash "$NS" 'huge' >/dev/null 2>"$tmpd/e8")
ec=$?
set -e
assert_status 1 "$ec" "oversized sequence should fail"
assert_contains "$(cat "$tmpd/e8")" "sequence out of range" "oversized sequence message"

echo "test-new-spec-file: OK"
