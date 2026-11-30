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

# README の Q ブロック要素一覧。抽出規則は
# test/tooling/test-docs-tmp-pistack.sh の q_block_elements（README 側）と同じ。
# ヘルパファイルは置かない（verify.sh は test/<name>/test-*.sh 以外の .sh を拒否する）。
readme_q_elements() {
  local marker='`Q-###` ブロック:' hits line rest
  hits="$(grep -cF -- "$marker" "$ROOT/README.md" || true)"
  [[ "$hits" -eq 1 ]] || fail "README.md should have exactly one Q-block element list, got $hits"
  line="$(grep -F -- "$marker" "$ROOT/README.md")"
  rest="${line#*"$marker"}"
  rest="$(printf '%s\n' "$rest" | sed 's/）.*//' | sed 's/・/\n/g')"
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

# --- AC-001: tmp/ があれば tmp/pistack/ に ASK を作る ---
d="$tmpd/ns-create"
mkdir -p "$d/tmp"
out="$(cd "$d" && bash "$NA" "My Ask Topic")"
expected="$d/tmp/pistack/$today-my-ask-topic-001-ASK.md"
[[ "$out" == "$expected" ]] || fail "path should be tmp/pistack/<date>-my-ask-topic-001-ASK.md (got $out)"
[[ -f "$expected" ]] || fail "ASK file should exist"
[[ -d "$d/tmp/pistack" ]] || fail "namespace dir should be created"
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
expected_q="$(readme_q_elements)"
[[ -n "$expected_q" ]] || fail "README Q-block element list is empty"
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
  printf 'README:\n%s\nQ-001:\n%s\n' "$expected_q" "$actual_q" >&2
  fail "Q-001 elements differ from README"
fi
assert_contains "$body" "## わかったこと" "findings section"
assert_contains "$body" "## 未解決・追加で聞きたいこと" "open questions section"
assert_contains "$body" "## 次のアクション" "next actions section"

# 同じタイトルを続けて作ると加番され、前のファイルは書き換えない
out2="$(cd "$d" && bash "$NA" "My Ask Topic")"
[[ "$out2" == "$d/tmp/pistack/$today-my-ask-topic-002-ASK.md" ]] ||
  fail "second ASK should be 002 (got $out2)"
assert_contains "$(cat "$expected")" "status: in-progress" "previous ASK is untouched"

# --- AC-002: SPEC / REVIEW / ASK は連番を共有する ---
d="$tmpd/shared-seq"
mkdir -p "$d/tmp/pistack"
printf 'status: implemented\n' >"$d/tmp/pistack/$today-shared-001-SPEC.md"
printf 'status: open\n' >"$d/tmp/pistack/$today-shared-002-REVIEW.md"
out="$(cd "$d" && bash "$NA" "shared")"
[[ "$out" == "$d/tmp/pistack/$today-shared-003-ASK.md" ]] ||
  fail "SPEC+REVIEW should make the next ASK 003 (got $out)"
assert_contains "$(cat "$out")" "number: 003" "ASK continues the shared sequence"
[[ "$(cat "$d/tmp/pistack/$today-shared-001-SPEC.md")" == "status: implemented" ]] ||
  fail "existing SPEC must stay status: implemented"
[[ "$(cat "$d/tmp/pistack/$today-shared-002-REVIEW.md")" == "status: open" ]] ||
  fail "existing REVIEW must stay status: open"

# ASK も SPEC / REVIEW の採番に数えられる
out_spec="$(cd "$d" && bash "$NS" "shared")"
[[ "$out_spec" == "$d/tmp/pistack/$today-shared-004-SPEC.md" ]] ||
  fail "an ASK file should advance the SPEC sequence (got $out_spec)"
out_review="$(cd "$d" && bash "$NR" "shared")"
[[ "$out_review" == "$d/tmp/pistack/$today-shared-005-REVIEW.md" ]] ||
  fail "an ASK file should advance the REVIEW sequence (got $out_review)"

# 別 slug は数えない
d="$tmpd/slug-scope"
mkdir -p "$d/tmp/pistack"
printf 'status: done\n' >"$d/tmp/pistack/$today-other-009-ASK.md"
out="$(cd "$d" && bash "$NA" "Target")"
[[ "$out" == "$d/tmp/pistack/$today-target-001-ASK.md" ]] ||
  fail "sibling slug must restart at 001 (got $out)"

# 日付をまたいでも同 slug の連番を継続する
d="$tmpd/date-rollover"
mkdir -p "$d/tmp/pistack"
printf 'status: done\n' >"$d/tmp/pistack/2020-01-01-roll-001-ASK.md"
out="$(cd "$d" && bash "$NA" "roll")"
[[ "$out" == "$d/tmp/pistack/$today-roll-002-ASK.md" ]] ||
  fail "date rollover should continue the sequence (got $out)"

# --- AC-003: 保存先の優先順位（--dir > ASK_DIR > tmp/pistack > fallback） ---
mkdir -p "$tmpd/prio/tmp"
out="$(cd "$tmpd/prio" && ASK_DIR="$tmpd/env-ask" bash "$NA" "Prio" --dir cli)"
[[ "$out" == "$tmpd/prio/cli/$today-prio-001-ASK.md" ]] ||
  fail "--dir should win over ASK_DIR (got $out)"
[[ ! -e "$tmpd/env-ask" ]] || fail "ASK_DIR must not be created when --dir wins"

out="$(cd "$tmpd/prio" && ASK_DIR="$tmpd/env-ask" bash "$NA" "Env Ask")"
[[ "$out" == "$tmpd/env-ask/$today-env-ask-001-ASK.md" ]] ||
  fail "ASK_DIR should win over tmp/pistack (got $out)"

out="$(cd "$tmpd/prio" && ASK_DIR="" bash "$NA" "Empty Env")"
[[ "$out" == "$tmpd/prio/tmp/pistack/$today-empty-env-001-ASK.md" ]] ||
  fail "empty ASK_DIR should fall back to tmp/pistack (got $out)"

mkdir -p "$tmpd/no-tmp"
fb="$tmpd/fallback-host"
out="$(cd "$tmpd/no-tmp" && NEW_REVIEW_TMP_DIR="$fb" bash "$NA" "Fallback Title")"
[[ "$out" == "$fb/pistack/$today-fallback-title-001-ASK.md" ]] ||
  fail "fallback should be <NEW_REVIEW_TMP_DIR>/pistack (got $out)"
[[ ! -e "$tmpd/no-tmp/tmp" ]] || fail "must not create tmp/ when it did not exist"

# --- slug: 60文字上限・サニタイズ・空は untitled ---
mkdir -p "$tmpd/slug/tmp"
long_title="$(printf '%*s' 70 '' | tr ' ' x)"
out="$(cd "$tmpd/slug" && bash "$NA" "$long_title")"
[[ "${out##*/}" == "$today-${long_title:0:60}-001-ASK.md" ]] ||
  fail "slug should be truncated to 60 chars (got ${out##*/})"

out="$(cd "$tmpd/slug" && bash "$NA" "A / B: C?")"
[[ "${out##*/}" == "$today-a-b-c-001-ASK.md" ]] || fail "slug sanitization (got ${out##*/})"

out="$(cd "$tmpd/slug" && bash "$NA" ":::")"
[[ "${out##*/}" == "$today-untitled-001-ASK.md" ]] || fail "empty slug should be untitled (got ${out##*/})"

# --- NNN は 999 の次が 1000 ---
d="$tmpd/big-seq"
mkdir -p "$d/tmp/pistack"
printf 'status: done\n' >"$d/tmp/pistack/$today-big-999-ASK.md"
out="$(cd "$d" && bash "$NA" "big")"
[[ "$out" == "$d/tmp/pistack/$today-big-1000-ASK.md" ]] ||
  fail "999 should be followed by 1000 (got $out)"
assert_contains "$(cat "$out")" "number: 1000" "number rolls over to four digits"

# --- タイトルの改行・引用符はフロントマターを壊さない ---
d="$tmpd/inject"
mkdir -p "$d/tmp"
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
fb="$tmpd/perm-fb"
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$fb" bash "$NA" 'Perms')"
[[ "$(stat -c '%a' "$fb/pistack")" == "700" ]] || fail "new pistack dir should be mode 700"
[[ "$(stat -c '%a' "$out")" == "600" ]] || fail "new ASK should be mode 600"

# --- 保存先がシンボリックリンクなら書かない ---
d="$tmpd/sym"
mkdir -p "$d" "$tmpd/secret"
ln -s "$tmpd/secret" "$d/pistack"
set +e
out="$(cd "$d" && NEW_REVIEW_TMP_DIR="$d" bash "$NA" 'Leak' 2>"$tmpd/sym.err")"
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
mkdir -p "$d/tmp/pistack"
: >"$d/tmp/pistack/$today-huge-99999999999999999999-ASK.md"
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
assert_contains "$help_out" "<cwd>/tmp/pistack if <cwd>/tmp exists" "help shows the default location"
assert_contains "$help_out" "NEW_REVIEW_TMP_DIR/pistack" "help shows the fallback location"

echo "test-new-ask-file: OK"
