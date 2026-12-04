#!/usr/bin/env bash
# new-ask-file.sh の契約テスト。命名・保存先・SPEC/REVIEW との共有連番を検証する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NA="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
NR="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-new-ask-file: FAIL: $*" >&2
  exit 1
}

skill_q_elements() {
  local marker='`Q-###` ブロックを追記する:' hits line rest
  hits="$(grep -cF -- "$marker" "$ROOT/skills/ichy-ask/SKILL.md" || true)"
  [[ "$hits" -eq 1 ]] || fail "SKILL.md should have exactly one Q-block element list, got $hits"
  line="$(grep -F -- "$marker" "$ROOT/skills/ichy-ask/SKILL.md")"
  rest="${line#*"$marker"}"
  rest="$(printf '%s\n' "$rest" | sed 's/。.*//' | sed -e 's/`//g' -e 's/ \/ /\n/g')"
  printf '%s\n' "$rest" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' | sort -u
}

assert_contains() { # <haystack> <needle> <msg>
  [[ "$1" == *"$2"* ]] || fail "$3"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail "$3"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

today="$(date +%Y-%m-%d)"

d="$tmpd/ns-create"
mkdir -p "$d"
out="$(cd "$d" && bash "$NA" "My Ask Topic")"
expected="$d/.pistack/sessions/$today-my-ask-topic-001-ASK.md"
[[ "$out" == "$expected" ]] || fail "path should be <cwd>/.pistack/<date>-my-ask-topic-001-ASK.md (got $out)"
[[ -f "$expected" ]] || fail "ASK file should exist"
[[ -d "$d/.pistack" ]] || fail "namespace dir should be created"
[[ ! -e "$d/tmp" ]] || fail "writer must not create tmp/"
[[ ! -e "/tmp/pistack/${out##*/}" ]] || fail "writer must not write /tmp/pistack"
body="$(cat "$expected")"
assert_contains "$body" 'title: "My Ask Topic"' "frontmatter title"
assert_contains "$body" 'slug: "my-ask-topic"' "frontmatter slug"
assert_contains "$body" 'number: 001' "frontmatter number is 3-digit"
assert_contains "$body" "date: $today" "frontmatter date"
assert_contains "$body" 'interviewer: "' "frontmatter interviewer"
assert_contains "$body" 'status: in-progress' "frontmatter status"
assert_contains "$body" "# ASK: My Ask Topic" "heading"
assert_contains "$body" "## 目的" "purpose section"
assert_contains "$body" "## 前提" "premises section"
assert_contains "$body" "## 質問と回答" "Q&A section"
assert_contains "$body" "### Q-001" "first question block"
assert_contains "$body" "確度: 未回答" "question starts unanswered"
outside="$(printf '%s\n' "$body" | sed '/^<!--$/,/^-->$/d')"
expected_q="$(skill_q_elements)"
[[ -n "$expected_q" ]] || fail "SKILL.md Q-block element list is empty"
qblock="$(printf '%s\n' "$outside" | awk '/^### Q-001$/{f=1; next} f && /^## /{exit} f')"
[[ -n "$qblock" ]] || fail "Q-001 block should exist outside the HTML comment"
while IFS= read -r element; do
  [[ -n "$element" ]] || continue
  count=0
  while IFS= read -r qline; do
    if [[ "$qline" == "- ${element}:"* ]]; then
      count=$((count + 1))
    fi
  done <<<"$qblock"
  [[ "$count" -eq 1 ]] ||
    fail "$element should appear once in the Q-001 block (got $count)"
done <<<"$expected_q"
actual_q="$(
  printf '%s\n' "$qblock" |
    sed -n 's/^- \([^:]*\):.*/\1/p' |
    sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' |
    sort -u
)"
if [[ "$actual_q" != "$expected_q" ]]; then
  printf 'SKILL.md:\n%s\nQ-001:\n%s\n' "$expected_q" "$actual_q" >&2
  fail "Q-001 elements differ from SKILL.md"
fi
assert_contains "$body" "## わかったこと" "findings section"
assert_contains "$body" "## 未解決・追加で聞きたいこと" "open questions section"
assert_contains "$body" "## 次のアクション" "next actions section"

# 同じタイトルを続けて作ると加番され、前のファイルは書き換えない
out2="$(cd "$d" && bash "$NA" "My Ask Topic")"
[[ "$out2" == "$d/.pistack/sessions/$today-my-ask-topic-002-ASK.md" ]] ||
  fail "second ASK should be 002 (got $out2)"
assert_contains "$(cat "$expected")" "status: in-progress" "previous ASK is untouched"

# --- AC-002: SPEC / REVIEW / ASK は連番を共有する ---
d="$tmpd/shared-seq"
mkdir -p "$d/.pistack/sessions"
printf 'status: implemented\n' >"$d/.pistack/sessions/$today-shared-001-SPEC.md"
printf 'status: open\n' >"$d/.pistack/sessions/$today-shared-002-REVIEW.md"
out="$(cd "$d" && bash "$NA" "shared")"
[[ "$out" == "$d/.pistack/sessions/$today-shared-003-ASK.md" ]] ||
  fail "SPEC+REVIEW should make the next ASK 003 (got $out)"
assert_contains "$(cat "$out")" "number: 003" "ASK continues the shared sequence"
[[ "$(cat "$d/.pistack/sessions/$today-shared-001-SPEC.md")" == "status: implemented" ]] ||
  fail "existing SPEC must stay status: implemented"
[[ "$(cat "$d/.pistack/sessions/$today-shared-002-REVIEW.md")" == "status: open" ]] ||
  fail "existing REVIEW must stay status: open"

# ASK も SPEC / REVIEW の採番に数えられる
out_spec="$(cd "$d" && bash "$NS" "shared")"
[[ "$out_spec" == "$d/.pistack/sessions/$today-shared-004-SPEC.md" ]] ||
  fail "an ASK file should advance the SPEC sequence (got $out_spec)"
out_review="$(cd "$d" && bash "$NR" "shared")"
[[ "$out_review" == "$d/.pistack/sessions/$today-shared-005-REVIEW.md" ]] ||
  fail "an ASK file should advance the REVIEW sequence (got $out_review)"

# 別 slug は数えない
d="$tmpd/slug-scope"
mkdir -p "$d/.pistack/sessions"
printf 'status: done\n' >"$d/.pistack/sessions/$today-other-009-ASK.md"
out="$(cd "$d" && bash "$NA" "Target")"
[[ "$out" == "$d/.pistack/sessions/$today-target-001-ASK.md" ]] ||
  fail "sibling slug must restart at 001 (got $out)"

# 日付をまたいでも同 slug の連番を継続する
d="$tmpd/date-rollover"
mkdir -p "$d/.pistack/sessions"
printf 'status: done\n' >"$d/.pistack/sessions/2020-01-01-roll-001-ASK.md"
out="$(cd "$d" && bash "$NA" "roll")"
[[ "$out" == "$d/.pistack/sessions/$today-roll-002-ASK.md" ]] ||
  fail "date rollover should continue the sequence (got $out)"

mkdir -p "$tmpd/prio"
out="$(cd "$tmpd/prio" && ASK_DIR="$tmpd/env-ask" bash "$NA" "Prio" --dir cli)"
[[ "$out" == "$tmpd/prio/cli/$today-prio-001-ASK.md" ]] ||
  fail "--dir should win over ASK_DIR (got $out)"
[[ ! -e "$tmpd/env-ask" ]] || fail "ASK_DIR must not be created when --dir wins"

out="$(cd "$tmpd/prio" && ASK_DIR="$tmpd/env-ask" bash "$NA" "Env Ask")"
[[ "$out" == "$tmpd/env-ask/$today-env-ask-001-ASK.md" ]] ||
  fail "ASK_DIR should win over pistack (got $out)"

out="$(cd "$tmpd/prio" && ASK_DIR="" bash "$NA" "Empty Env")"
[[ "$out" == "$tmpd/prio/.pistack/sessions/$today-empty-env-001-ASK.md" ]] ||
  fail "empty ASK_DIR should use <cwd>/.pistack/sessions (got $out)"
[[ ! -e "$tmpd/prio/tmp" ]] || fail "empty ASK_DIR must not create tmp/"
[[ ! -e "/tmp/pistack/${out##*/}" ]] || fail "empty ASK_DIR must not write /tmp/pistack"

mkdir -p "$tmpd/no-tmp"
fb="$tmpd/fallback-host"
out="$(cd "$tmpd/no-tmp" && NEW_REVIEW_TMP_DIR="$fb" bash "$NA" "Fallback Title")"
[[ "$out" == "$tmpd/no-tmp/.pistack/sessions/$today-fallback-title-001-ASK.md" ]] ||
  fail "NEW_REVIEW_TMP_DIR must not change the path (got $out)"
[[ -f "$out" ]] || fail "stale-env ASK should exist"
[[ ! -e "$fb" ]] || fail "NEW_REVIEW_TMP_DIR must not be created"
[[ ! -e "$tmpd/no-tmp/tmp" ]] || fail "stale env must not create tmp/"
[[ ! -e "/tmp/pistack/${out##*/}" ]] || fail "stale env must not write /tmp/pistack"

# --- slug: 40文字上限・サニタイズ・空は untitled ---
mkdir -p "$tmpd/slug"
long_title="$(printf '%*s' 70 '' | tr ' ' x)"
out="$(cd "$tmpd/slug" && bash "$NA" "$long_title")"
[[ "${out##*/}" == "$today-${long_title:0:40}-001-ASK.md" ]] ||
  fail "slug should be truncated to 40 chars (got ${out##*/})"

# --- 40文字ちょうどはそのまま。41文字目以降は落ち、先頭は残る。C ロケールの日本語は分断しない ---
mkdir -p "$tmpd/slug-bound"
exact40="head-$(printf 'b%.0s' {1..35})"
[[ "$(printf '%s' "$exact40" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "exact40 fixture should be 40 bytes"
out="$(cd "$tmpd/slug-bound" && LC_ALL=C LANG=C bash "$NA" "$exact40")"
[[ "${out##*/}" == "$today-${exact40}-001-ASK.md" ]] ||
  fail "40-char slug should be kept whole (got ${out##*/})"

pad39="$(printf 'b%.0s' {1..34})"
title41="head-${pad39}zqrest"
expect40="head-${pad39}z"
[[ "$(printf '%s' "$expect40" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "expect40 fixture should be 40 bytes"
out="$(cd "$tmpd/slug-bound" && LC_ALL=C LANG=C bash "$NA" "$title41")"
[[ "${out##*/}" == "$today-${expect40}-001-ASK.md" ]] ||
  fail "41st char onward should be dropped and the head kept (got ${out##*/})"

ja_pad="$(printf 'あ%.0s' {1..34})"
ja_title="head-${ja_pad}いか"
ja_expect="head-${ja_pad}い"
out="$(cd "$tmpd/slug-bound" && LC_ALL=C LANG=C bash "$NA" "$ja_title")"
[[ "${out##*/}" == "$today-${ja_expect}-001-ASK.md" ]] ||
  fail "C locale should keep the first 40 characters of a multibyte title (got ${out##*/})"
ja_slug="${out##*/}"
ja_slug="${ja_slug#"$today-"}"
ja_slug="${ja_slug%-001-ASK.md}"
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
  out="$(cd "$tmpd/slug-utf8" && LC_ALL="$utf8_locale" LANG="$utf8_locale" bash "$NA" "$ja_title")"
  [[ "${out##*/}" == "$today-${ja_expect}-001-ASK.md" ]] ||
    fail "UTF-8 locale should keep the first 40 characters (got ${out##*/})"
  utf8_slug="${out##*/}"
  utf8_slug="${utf8_slug#"$today-"}"
  utf8_slug="${utf8_slug%-001-ASK.md}"
  printf '%s' "$utf8_slug" | iconv -f UTF-8 -t UTF-8 >/dev/null ||
    fail "UTF-8 locale slug should be valid UTF-8"
  utf8_bytes="$(printf '%s' "$utf8_slug" | LC_ALL=C wc -c | tr -d ' ')"
  [[ "$utf8_bytes" -eq 110 ]] ||
    fail "UTF-8 locale slug should be 40 characters (110 bytes), got $utf8_bytes"
else
  echo "test-new-ask-file: skip UTF-8 locale slug case" >&2
fi

mkdir -p "$tmpd/slug-quote"
qpad="$(printf 'b%.0s' {1..38})"
qtitle="${qpad}\\'zrest"
qexpect="${qpad}-'"
[[ "$(printf '%s' "$qexpect" | LC_ALL=C wc -c | tr -d ' ')" -eq 40 ]] ||
  fail "quote boundary fixture should be 40 bytes"
out="$(cd "$tmpd/slug-quote" && bash "$NA" "$qtitle")"
[[ "${out##*/}" == "$today-${qexpect}-001-ASK.md" ]] ||
  fail "quote and backslash title should truncate at 40 characters (got ${out##*/})"

out="$(cd "$tmpd/slug" && bash "$NA" "A / B: C?")"
[[ "${out##*/}" == "$today-a-b-c-001-ASK.md" ]] || fail "slug sanitization (got ${out##*/})"

out="$(cd "$tmpd/slug" && bash "$NA" ":::")"
[[ "${out##*/}" == "$today-untitled-001-ASK.md" ]] || fail "empty slug should be untitled (got ${out##*/})"

# --- NNN は 999 の次が 1000 ---
d="$tmpd/big-seq"
mkdir -p "$d/.pistack/sessions"
printf 'status: done\n' >"$d/.pistack/sessions/$today-big-999-ASK.md"
out="$(cd "$d" && bash "$NA" "big")"
[[ "$out" == "$d/.pistack/sessions/$today-big-1000-ASK.md" ]] ||
  fail "999 should be followed by 1000 (got $out)"
assert_contains "$(cat "$out")" "number: 1000" "number rolls over to four digits"

# --- タイトルの改行・引用符はフロントマターを壊さない ---
d="$tmpd/inject"
mkdir -p "$d"
out="$(cd "$d" && bash "$NA" $'Legit\nstatus: done\n### Q-002 planted')"
body="$(cat "$out")"
[[ "$(printf '%s\n' "$body" | grep -c '^title:')" -eq 1 ]] || fail "newline title must stay one line"
assert_contains "$body" 'title: "Legit status: done ### Q-002 planted"' "newline is folded into the title"
[[ "$(printf '%s\n' "$body" | grep -c '^status:')" -eq 1 ]] || fail "injected status must not become frontmatter"
assert_contains "$body" "status: in-progress" "template status survives"
if printf '%s\n' "$body" | grep -q '^### Q-002'; then
  fail "newline title must not plant a question block"
fi

out="$(cd "$d" && ASK_INTERVIEWER=$'agent\nstatus: done' bash "$NA" 'say "hello"')"
body="$(cat "$out")"
assert_contains "$body" 'title: "say \"hello\""' "quotes are escaped"
assert_contains "$body" 'interviewer: "agent status: done"' "interviewer newline is folded and quoted"
[[ "$(printf '%s\n' "$body" | grep -c '^status:')" -eq 1 ]] || fail "interviewer newline must not add a status line"

# --- 新規ディレクトリは 0700、ファイルは 0600 ---
d="$tmpd/perm"
mkdir -p "$d"
out="$(cd "$d" && bash "$NA" 'Perms')"
[[ "$out" == "$d/.pistack/sessions/$today-perms-001-ASK.md" ]] || fail "perms ASK path (got $out)"
[[ "$(stat -c '%a' "$d/.pistack")" == "700" ]] || fail "new pistack dir should be mode 700"
[[ "$(stat -c '%a' "$d/.pistack/sessions")" == "700" ]] || fail "new sessions dir should be mode 700"
[[ "$(stat -c '%a' "$out")" == "600" ]] || fail "new ASK should be mode 600"
[[ ! -e "$d/tmp" ]] || fail "perms writer must not create tmp/"

# --- 保存先がシンボリックリンクなら書かない ---
d="$tmpd/sym"
mkdir -p "$d" "$tmpd/secret"
ln -s "$tmpd/secret" "$d/.pistack"
set +e
out="$(cd "$d" && bash "$NA" 'Leak' 2>"$tmpd/sym.err")"
ec=$?
set -e
assert_status 1 "$ec" "symlink pistack should be refused"
assert_contains "$(cat "$tmpd/sym.err")" "refusing symlink" "symlink refusal message"
[[ ! -e "$tmpd/secret/"*"ASK.md" ]] || fail "symlink target must not receive an ASK"

# --- --dir がシンボリックリンクなら書かない ---
d="$tmpd/sym-dir"
mkdir -p "$d" "$tmpd/secret-dir"
ln -s "$tmpd/secret-dir" "$d/link"
set +e
out="$(cd "$d" && bash "$NA" 'Leak Dir' --dir link 2>"$tmpd/sym-dir.err")"
ec=$?
set -e
assert_status 1 "$ec" "--dir symlink should be refused"
assert_contains "$(cat "$tmpd/sym-dir.err")" "refusing symlink" "--dir symlink refusal message"
[[ ! -e "$tmpd/secret-dir/"*"ASK.md" ]] || fail "--dir symlink target must not receive an ASK"

# --- ASK_DIR がシンボリックリンクなら書かない ---
d="$tmpd/sym-env"
mkdir -p "$d" "$tmpd/secret-env"
ln -s "$tmpd/secret-env" "$d/envlink"
set +e
out="$(cd "$d" && ASK_DIR="$d/envlink" bash "$NA" 'Leak Env' 2>"$tmpd/sym-env.err")"
ec=$?
set -e
assert_status 1 "$ec" "ASK_DIR symlink should be refused"
assert_contains "$(cat "$tmpd/sym-env.err")" "refusing symlink" "ASK_DIR symlink refusal message"
[[ ! -e "$tmpd/secret-env/"*"ASK.md" ]] || fail "ASK_DIR symlink target must not receive an ASK"

# --- 範囲外の連番では採番しない ---
d="$tmpd/huge"
mkdir -p "$d/.pistack/sessions"
: >"$d/.pistack/sessions/$today-huge-99999999999999999999-ASK.md"
set +e
(cd "$d" && bash "$NA" 'huge' >/dev/null 2>"$tmpd/huge.err")
ec=$?
set -e
assert_status 1 "$ec" "oversized sequence should fail"
assert_contains "$(cat "$tmpd/huge.err")" "sequence out of range" "oversized sequence message"

# --- 引数エラー ---
set +e
(cd "$tmpd/ns-create" && bash "$NA") >/dev/null 2>"$tmpd/e1"; ec=$?
set -e
assert_status 1 "$ec" "missing title"

set +e
(cd "$tmpd/ns-create" && bash "$NA" $'\t') >/dev/null 2>"$tmpd/e2"; ec=$?
set -e
assert_status 1 "$ec" "tab-only title"

set +e
(cd "$tmpd/ns-create" && bash "$NA" --bogus "X") >/dev/null 2>"$tmpd/e3"; ec=$?
set -e
assert_status 1 "$ec" "unknown option"

# --- help ---
set +e
help_out="$(bash "$NA" --help 2>&1)"; ec=$?
set -e
assert_status 0 "$ec" "help exit"
assert_contains "$help_out" "<YYYY-MM-DD>-<slug>-<NNN>-ASK.md" "help shows the file name format"
assert_contains "$help_out" "shared by SPEC, REVIEW" "help shows the shared sequence"
assert_contains "$help_out" "3. <cwd>/.pistack/sessions" "help shows the default location"
assert_contains "$help_out" 'non-empty $ASK_DIR' "help shows ASK_DIR"
assert_not_contains "$help_out" "NEW_REVIEW_TMP_DIR" "help must not mention NEW_REVIEW_TMP_DIR"
assert_not_contains "$help_out" "tmp/pistack" "help must not mention tmp/pistack"

echo "test-new-ask-file: OK"
