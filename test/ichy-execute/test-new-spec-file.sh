#!/usr/bin/env bash
# new-spec-file.sh の契約テスト。命名・保存先・テンプレート・改版メタデータを検証する。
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

# --- default location: docs/specs is created -------------------------------
mkdir -p "$tmpd/proj1"
out="$(cd "$tmpd/proj1" && bash "$NS" "My Feature")"
expected="$tmpd/proj1/docs/specs/$date_str-my-feature.md"
[[ "$out" == "$expected" ]] || fail "stdout should be the absolute path (got $out)"
[[ -f "$expected" ]] || fail "spec file not created"
body="$(cat "$expected")"
assert_contains "$body" 'title: "My Feature"' "frontmatter title"
assert_contains "$body" "number: 1" "frontmatter number"
assert_contains "$body" "status: draft" "frontmatter status"
assert_contains "$body" "supersedes: []" "first spec supersedes nothing"
assert_contains "$body" "# SPEC: My Feature" "heading"
assert_contains "$body" "FR-001" "functional requirement placeholder"
assert_contains "$body" "NFR-001" "non-functional requirement placeholder"
assert_contains "$body" "AC-001" "acceptance criteria placeholder"
assert_contains "$body" "Q-001 [blocking]" "open-question example"
assert_contains "$body" "## 8. 未解決の質問" "open questions section"
assert_contains "$body" "## 9. 実装メモ" "implementation notes section"
assert_contains "$body" "| $date_str | 001 | 初版 |" "first changelog row"

# --- same title on the same day gets a revision suffix ----------------------
out2="$(cd "$tmpd/proj1" && bash "$NS" "My Feature")"
expected2="$tmpd/proj1/docs/specs/$date_str-my-feature-002.md"
[[ "$out2" == "$expected2" ]] || fail "second spec should be -002 (got $out2)"
body2="$(cat "$expected2")"
assert_contains "$body2" "number: 2" "revision number"
assert_contains "$body2" "supersedes: [\"$date_str-my-feature.md\"]" "revision supersedes 001"
assert_contains "$body2" "| $date_str | 002 | 改版（$date_str-my-feature.md を置換） |" "revision changelog row"
assert_contains "$(cat "$expected")" "status: superseded" "old spec is superseded"

# --- --no-touch-old leaves the previous file's status alone ---------------
out3="$(cd "$tmpd/proj1" && bash "$NS" "My Feature" --no-touch-old)"
expected3="$tmpd/proj1/docs/specs/$date_str-my-feature-003.md"
[[ "$out3" == "$expected3" ]] || fail "third spec should be -003 (got $out3)"
assert_contains "$(cat "$expected3")" "supersedes: [\"$date_str-my-feature-002.md\"]" "chain to 002"
assert_contains "$(cat "$expected2")" "status: draft" "--no-touch-old keeps 002 draft"

# --- existing specs/ wins over creating docs/specs -------------------------
mkdir -p "$tmpd/proj2/specs"
out4="$(cd "$tmpd/proj2" && bash "$NS" "Other")"
[[ "$out4" == "$tmpd/proj2/specs/$date_str-other.md" ]] ||
  fail "existing specs/ should be used (got $out4)"
[[ ! -d "$tmpd/proj2/docs" ]] || fail "docs/ should not be created when specs/ exists"

# --- --dir overrides the default and resolves relative paths --------------
mkdir -p "$tmpd/proj3"
out5="$(cd "$tmpd/proj3" && bash "$NS" "With Dir" --dir rel)"
[[ "$out5" == "$tmpd/proj3/rel/$date_str-with-dir.md" ]] ||
  fail "--dir should win and resolve relative (got $out5)"
[[ -f "$out5" ]] || fail "--dir file not created"

# --- SPEC_DIR overrides the default ---------------------------------------
mkdir -p "$tmpd/proj4"
out6="$(cd "$tmpd/proj4" && SPEC_DIR="$tmpd/envdir" bash "$NS" "Env Dir")"
[[ "$out6" == "$tmpd/envdir/$date_str-env-dir.md" ]] ||
  fail "SPEC_DIR should win (got $out6)"

# empty SPEC_DIR falls back to the default location
mkdir -p "$tmpd/proj4b"
out6b="$(cd "$tmpd/proj4b" && SPEC_DIR="" bash "$NS" "Empty Env")"
[[ "$out6b" == "$tmpd/proj4b/docs/specs/$date_str-empty-env.md" ]] ||
  fail "empty SPEC_DIR should fall back (got $out6b)"

# --- title escaping: quotes keep one YAML line ----------------------------
mkdir -p "$tmpd/proj5"
out7="$(cd "$tmpd/proj5" && bash "$NS" 'A "quoted" title')"
body7="$(cat "$out7")"
assert_contains "$body7" 'title: "A \"quoted\" title"' "quotes are escaped"
[[ "$(printf '%s\n' "$body7" | grep -c '^title:')" -eq 1 ]] || fail "title must stay one line"

# --- title escaping: newlines/tabs are folded ----------------------------
mkdir -p "$tmpd/proj6"
out8="$(cd "$tmpd/proj6" && bash "$NS" $'T\nstatus: implemented')"
body8="$(cat "$out8")"
assert_contains "$body8" 'title: "T status: implemented"' "newline folded into title"
assert_contains "$body8" "status: draft" "real frontmatter status survives"
assert_not_contains "$body8" $'\nstatus: implemented' "newline cannot inject a status line"
[[ "$(printf '%s\n' "$body8" | grep -c '^title:')" -eq 1 ]] || fail "newline title must stay one line"

# --- slug sanitization -----------------------------------------------------
mkdir -p "$tmpd/proj7"
out9="$(cd "$tmpd/proj7" && bash "$NS" "A / B: C?")"
[[ "${out9##*/}" == "$date_str-a-b-c.md" ]] || fail "slug sanitization (got ${out9##*/})"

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

# --- help output is complete ----------------------------------------------
set +e
help_out="$(bash "$NS" --help 2>&1)"; ec=$?
set -e
assert_status 0 "$ec" "help exit"
assert_contains "$help_out" "5. <cwd>/docs/specs (created)" "help shows last location"
assert_contains "$help_out" "Run it from the project root" "help shows cwd note"
assert_contains "$help_out" "--no-touch-old" "help shows revision flag"

echo "test-new-spec-file: OK"
