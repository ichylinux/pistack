#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PICK="$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-pick-resume-session: FAIL: $*" >&2
  exit 1
}

init_repo() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.email "pick-resume@example.com"
  git -C "$1" config user.name "pick-resume"
}

commit_all() {
  git -C "$1" add -- .
  git -C "$1" -c commit.gpgsign=false commit -q -m "session"
  [[ -z "$(git -C "$1" status --short)" ]] || fail "worktree not clean: $1"
}

abs_file() {
  local root
  root="$(cd "$1" && pwd)"
  printf '%s/.pistack/sessions/%s' "$root" "$2"
}

abs_repo() {
  local root
  root="$(cd "$1" && pwd)"
  printf '%s/%s' "$root" "$2"
}

OUT_FILE="$tmpd/out"
ERR_FILE="$tmpd/err"
CODE=0
run_at() {
  local cwd="$1"
  shift
  set +e
  (cd "$cwd" && "$PICK" "$@" >"$OUT_FILE" 2>"$ERR_FILE")
  CODE=$?
  set -e
}

assert_exact() {
  printf '%s\n' "$1" >"$tmpd/expect"
  if ! cmp -s "$tmpd/expect" "$OUT_FILE"; then
    printf 'expected:\n' >&2
    cat -A "$tmpd/expect" >&2
    printf 'got:\n' >&2
    cat -A "$OUT_FILE" >&2
    fail "$2"
  fi
}

assert_clean_ok() {
  [[ "$CODE" -eq 0 ]] || fail "$1 (exit $CODE)"
  [[ ! -s "$ERR_FILE" ]] || fail "$1 (stderr: $(cat "$ERR_FILE"))"
}

run_pick() {
  local root="$1" msg="$2"
  shift 2
  local before="" after
  if [[ -d "$root/.git" ]]; then
    before="$(git -C "$root" status --porcelain=v1)"
  fi
  if [[ $# -eq 0 ]]; then
    run_at "$root"
  else
    run_at "$root" "$@"
  fi
  if [[ -d "$root/.git" ]]; then
    after="$(git -C "$root" status --porcelain=v1)"
    [[ "$after" == "$before" ]] || fail "$msg (worktree changed)"
  fi
}

write_review() {
  local file="$1" status="$2" place="$3"
  shift 3
  {
    echo '---'
    echo 'title: "t"'
    echo "status: $status"
    echo '---'
    echo
    echo '## 指摘事項'
    echo
    if [[ $# -eq 0 ]]; then
      echo 'なし'
    fi
    local spec id rest state
    for spec in "$@"; do
      id="${spec%%:*}"
      rest="${spec#*:}"
      state="${rest#*:}"
      echo "### $id [high] 指摘"
      echo "- 観点: correctness"
      echo "- 場所: $place"
      echo "- 問題: p"
      echo "- 根拠: notes.txt:1"
      echo "- 状態: $state"
      echo
    done
  } >"$file"
}

write_spec() {
  local file="$1" status="$2" memo="${3:-src/app.go}"
  {
    echo '---'
    echo 'title: "t"'
    echo "status: $status"
    echo '---'
    echo
    echo '## 実装メモ'
    echo
    echo "$memo"
    echo
    echo '## 根拠'
    echo
    echo 'src/ignored.go'
  } >"$file"
}

choose_two() {
  local root="$1" mark_new="$2" mark_old="$3" new_name="$4" old_name="$5" new_state="$6" old_state="$7"
  printf 'choose\n%s\t%s\t%s\t%s\n%s\t%s\t%s\t%s' \
    "$new_state" later "$(abs_file "$root" "$new_name")" "$mark_new" \
    "$old_state" early "$(abs_file "$root" "$old_name")" "$mark_old"
}

setup_reviews() {
  local d="$1" place_new="$2" place_old="$3"
  init_repo "$d"
  mkdir -p "$d/.pistack/sessions"
  write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "$place_new" "R-001:high:open"
  write_review "$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md" open "$place_old" "R-001:high:open"
  commit_all "$d"
}

parent="$tmpd/missing"
mkdir -p "$parent"
run_pick "$parent" "missing .pistack"
assert_clean_ok "missing .pistack exits 0"
assert_exact "no open session" "missing .pistack stdout"
[[ ! -e "$parent/.pistack" ]] || fail "missing .pistack must not be created"

run_pick "$parent" "explicit missing dir" "$parent/no-such-dir"
assert_clean_ok "explicit missing dir exits 0"
assert_exact "no open session" "explicit missing dir stdout"
[[ ! -e "$parent/no-such-dir" ]] || fail "explicit missing dir must not be created"

touch "$parent/not-a-dir"
run_at "$parent" "$parent/not-a-dir"
[[ "$CODE" -eq 1 ]] || fail "a file argument should fail (exit $CODE)"
[[ ! -s "$OUT_FILE" ]] || fail "a file argument should not print a session"
[[ -f "$parent/not-a-dir" ]] || fail "a file argument must stay a file"

run_at "$parent" too many
[[ "$CODE" -eq 1 ]] || fail "two arguments should fail (exit $CODE)"
[[ ! -s "$OUT_FILE" ]] || fail "two arguments should not print a session"

d="$tmpd/one-open"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-alpha-001-REVIEW.md" open "a.go:1" "R-001:high:open"
commit_all "$d"
run_pick "$d" "one open review"
assert_clean_ok "one committed open review"
assert_exact "$(printf 'resume\treview-open\talpha\t%s' "$(abs_file "$d" "2026-01-01-alpha-001-REVIEW.md")")" \
  "one committed open REVIEW resumes"
run_at "$tmpd" "$d/.pistack/sessions"
[[ "$CODE" -eq 0 ]] || fail "dir argument (exit $CODE)"
[[ ! -s "$ERR_FILE" ]] || fail "dir argument stderr: $(cat "$ERR_FILE")"
assert_exact "$(printf 'resume\treview-open\talpha\t%s' "$(abs_file "$d" "2026-01-01-alpha-001-REVIEW.md")")" \
  "dir argument is passed through"
[[ -z "$(git -C "$d" status --short)" ]] || fail "dir argument dirtied the worktree"

d="$tmpd/resolved-only"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-done-001-REVIEW.md" ok "a.go:1"
commit_all "$d"
run_pick "$d" "resolved only"
assert_clean_ok "resolved review"
assert_exact "no open session" "a resolved REVIEW is not an open session"

d="$tmpd/resolved-dirty"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-done-001-REVIEW.md" ok "a.go:1"
write_review "$d/.pistack/sessions/2026-01-01-alpha-002-REVIEW.md" open "a.go:1" "R-001:high:open"
commit_all "$d"
echo changed >>"$d/.pistack/sessions/2026-01-01-done-001-REVIEW.md"
run_pick "$d" "dirty resolved beside one open"
assert_clean_ok "one open beside a dirty resolved review"
assert_exact "$(printf 'resume\treview-open\talpha\t%s' "$(abs_file "$d" "2026-01-01-alpha-002-REVIEW.md")")" \
  "one open session resumes while a resolved REVIEW is dirty"

d="$tmpd/two-clean"
setup_reviews "$d" "a.go:1" "a.go:1"
run_pick "$d" "two clean"
assert_clean_ok "two clean sessions"
assert_exact "$(choose_two "$d" clean clean \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "two clean sessions choose newest first"

d="$tmpd/older-unstaged"
setup_reviews "$d" "a.go:1" "a.go:1"
echo changed >>"$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md"
run_pick "$d" "older unstaged"
assert_clean_ok "older unstaged"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "unstaged older session file resumes the older session"

d="$tmpd/older-staged"
setup_reviews "$d" "a.go:1" "a.go:1"
echo changed >>"$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md"
git -C "$d" add -- .pistack/sessions/2026-06-01-early-002-REVIEW.md
run_pick "$d" "older staged"
assert_clean_ok "older staged"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "staged older session file resumes the older session"

d="$tmpd/both-dirty"
setup_reviews "$d" "a.go:1" "a.go:1"
echo changed >>"$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md"
echo changed >>"$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md"
run_pick "$d" "both session files"
assert_clean_ok "both session files modified"
assert_exact "$(choose_two "$d" dirty dirty \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "both modified session files choose both dirty"

d="$tmpd/place"
setup_reviews "$d" "other.go:1" "src/a.go:10"
mkdir -p "$d/src"
echo 'package p' >"$d/src/a.go"
git -C "$d" add -- src/a.go
git -C "$d" -c commit.gpgsign=false commit -q -m "src"
echo changed >>"$d/src/a.go"
run_pick "$d" "place citation"
assert_clean_ok "place citation"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "場所 src/a.go:10 resumes that session"

d="$tmpd/place-abs"
setup_reviews "$d" "other.go:1" "a.go:1"
mkdir -p "$d/src"
echo 'package p' >"$d/src/a.go"
git -C "$d" add -- src/a.go
git -C "$d" -c commit.gpgsign=false commit -q -m "src"
abs_a="$(abs_repo "$d" "src/a.go")"
write_review "$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md" open "${abs_a}:10" "R-001:high:open"
git -C "$d" add -- .pistack/sessions/2026-06-01-early-002-REVIEW.md
git -C "$d" -c commit.gpgsign=false commit -q -m "cite"
echo changed >>"$d/src/a.go"
run_pick "$d" "absolute place"
assert_clean_ok "absolute place"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "absolute 場所 under the toplevel resumes that session"

d="$tmpd/memo"
init_repo "$d"
mkdir -p "$d/.pistack/sessions" "$d/src"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "other.go:1" "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-06-01-early-002-SPEC.md" draft "src/b.go, src/c.go"
echo 'package p' >"$d/src/b.go"
echo 'package p' >"$d/src/ignored.go"
commit_all "$d"
echo changed >>"$d/src/b.go"
run_pick "$d" "memo citation"
assert_clean_ok "memo citation"
assert_exact "$(printf 'resume\tspec-pending\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-SPEC.md")")" \
  "実装メモ cites src/b.go and resumes that session"

d="$tmpd/memo-execute-format"
init_repo "$d"
mkdir -p "$d/.pistack/sessions" "$d/src"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "other.go:1" "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-06-01-early-002-SPEC.md" draft '- 変更ファイル: `src/b.go`、`src/c.go`（説明）。'
echo 'package p' >"$d/src/c.go"
commit_all "$d"
echo changed >>"$d/src/c.go"
run_pick "$d" "memo in the ichy-execute format"
assert_clean_ok "memo in the ichy-execute format"
assert_exact "$(printf 'resume\tspec-pending\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-SPEC.md")")" \
  "実装メモ with backquotes and 、 cites src/c.go and resumes that session"

d="$tmpd/log-prose"
init_repo "$d"
mkdir -p "$d/.pistack/sessions" "$d/src"
write_review "$d/.pistack/sessions/2026-01-01-sa-001-REVIEW.md" open "other.go:1" "R-001:high:open"
{
  echo '## 対応ログ'
  echo
  echo '- 2026-01-02 R-001: 説明文の「触ったファイル」も読み、`.pistack/` 以外の out を数える。'
  echo '  - 検証: `bash src/b.ts` — OK'
} >>"$d/.pistack/sessions/2026-01-01-sa-001-REVIEW.md"
write_review "$d/.pistack/sessions/2026-06-01-sb-002-REVIEW.md" open "src/b.ts:1" "R-001:high:open"
echo 'b' >"$d/src/b.ts"
commit_all "$d"
echo changed >>"$d/src/b.ts"
echo changed >>"$d/.pistack/sessions/2026-06-01-sb-002-REVIEW.md"
run_pick "$d" "対応ログ prose"
assert_clean_ok "対応ログ prose"
assert_exact "$(printf 'resume\treview-open\tsb\t%s' "$(abs_file "$d" "2026-06-01-sb-002-REVIEW.md")")" \
  "「触ったファイル」 in 対応ログ prose does not dirty that session"

d="$tmpd/memo-ignored"
init_repo "$d"
mkdir -p "$d/.pistack/sessions" "$d/src"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "other.go:1" "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-06-01-early-002-SPEC.md" draft "src/b.go"
echo 'package p' >"$d/src/b.go"
echo 'package p' >"$d/src/ignored.go"
commit_all "$d"
echo changed >>"$d/src/ignored.go"
run_pick "$d" "memo section end"
assert_clean_ok "path after 実装メモ"
assert_exact "$(printf 'choose\n%s\tclean\n%s\tclean' \
  "$(printf 'review-open\tlater\t%s' "$(abs_file "$d" "2026-01-01-later-010-REVIEW.md")")" \
  "$(printf 'spec-pending\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-SPEC.md")")")" \
  "a path under the next heading is not a citation"

d="$tmpd/memo-dir"
init_repo "$d"
mkdir -p "$d/.pistack/sessions" "$d/src/pkg" "$d/src/pkg2"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "other.go:1" "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-06-01-early-002-SPEC.md" draft "src/pkg/"
echo 'package p' >"$d/src/pkg/b.go"
echo 'package p' >"$d/src/pkg2/b.go"
commit_all "$d"
echo changed >>"$d/src/pkg/b.go"
run_pick "$d" "memo directory"
assert_clean_ok "memo directory"
assert_exact "$(printf 'resume\tspec-pending\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-SPEC.md")")" \
  "実装メモ directory token resumes that session"
echo changed >>"$d/src/pkg/b.go"
git -C "$d" checkout -- src/pkg/b.go
echo changed >>"$d/src/pkg2/b.go"
run_pick "$d" "memo directory boundary"
assert_clean_ok "memo directory boundary"
assert_exact "$(printf 'choose\n%s\tclean\n%s\tclean' \
  "$(printf 'review-open\tlater\t%s' "$(abs_file "$d" "2026-01-01-later-010-REVIEW.md")")" \
  "$(printf 'spec-pending\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-SPEC.md")")")" \
  "src/pkg/ does not match src/pkg2"

d="$tmpd/notes"
setup_reviews "$d" "a.go:1" "a.go:1"
echo 'note' >"$d/notes.txt"
git -C "$d" add -- notes.txt
git -C "$d" -c commit.gpgsign=false commit -q -m "notes"
echo changed >>"$d/notes.txt"
run_pick "$d" "uncited notes"
assert_clean_ok "uncited notes"
assert_exact "$(choose_two "$d" clean clean \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "modified notes.txt cited only by 根拠 stays clean"

d="$tmpd/both-cite"
setup_reviews "$d" "src/a.go:10" "src/a.go:10"
mkdir -p "$d/src"
echo 'package p' >"$d/src/a.go"
git -C "$d" add -- src/a.go
git -C "$d" -c commit.gpgsign=false commit -q -m "src"
echo changed >>"$d/src/a.go"
run_pick "$d" "shared citation"
assert_clean_ok "shared citation"
assert_exact "$(choose_two "$d" dirty dirty \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "one dirty path cited by both sessions chooses both dirty"

d="$tmpd/ask"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "a.go:1" "R-001:high:open"
write_review "$d/.pistack/sessions/2026-06-01-old-name-002-REVIEW.md" open "a.go:1" "R-001:high:open"
commit_all "$d"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: in-progress'
  echo '---'
} >"$d/.pistack/sessions/2026-06-01-old-name-003-ASK.md"
run_pick "$d" "dirty ask"
assert_clean_ok "dirty ASK"
assert_exact "$(printf 'resume\treview-open\told-name\t%s' "$(abs_file "$d" "2026-06-01-old-name-002-REVIEW.md")")" \
  "a dirty ASK file resumes that slug"

d="$tmpd/rename-old"
setup_reviews "$d" "other.go:1" "src/old.go:3"
mkdir -p "$d/src"
echo 'package p' >"$d/src/old.go"
git -C "$d" add -- src/old.go
git -C "$d" -c commit.gpgsign=false commit -q -m "src"
git -C "$d" mv -- src/old.go src/new.go
run_pick "$d" "rename old side"
assert_clean_ok "rename old side"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "a rename dirties the session that cites the old path"

d="$tmpd/rename-new"
setup_reviews "$d" "other.go:1" "src/new.go:3"
mkdir -p "$d/src"
echo 'package p' >"$d/src/old.go"
git -C "$d" add -- src/old.go
git -C "$d" -c commit.gpgsign=false commit -q -m "src"
git -C "$d" mv -- src/old.go src/new.go
run_pick "$d" "rename new side"
assert_clean_ok "rename new side"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "a rename dirties the session that cites the new path"

d="$tmpd/deleted-sibling"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_spec "$d/.pistack/sessions/2026-01-01-early-001-SPEC.md" superseded "src/app.go"
write_review "$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md" open "a.go:1" "R-001:high:open"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "a.go:1" "R-001:high:open"
commit_all "$d"
git -C "$d" rm -q -- .pistack/sessions/2026-01-01-early-001-SPEC.md
run_pick "$d" "deleted sibling"
assert_clean_ok "deleted sibling"
assert_exact "$(printf 'resume\treview-open\tearly\t%s' "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "a deleted session file of the older slug resumes that session"

d="$tmpd/nested"
setup_reviews "$d" "a.go:1" "a.go:1"
mkdir -p "$d/.pistack/sessions/nested"
write_review "$d/.pistack/sessions/nested/2026-06-01-early-009-REVIEW.md" open "a.go:1" "R-001:high:open"
run_pick "$d" "nested session name"
assert_clean_ok "nested session name"
assert_exact "$(choose_two "$d" clean clean \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "a nested file with the session name stays clean"

d="$tmpd/nogit"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "a.go:1" "R-001:high:open"
write_review "$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md" open "a.go:1" "R-001:high:open"
run_pick "$d" "not a git repo"
assert_clean_ok "two sessions outside a git repo"
assert_exact "$(choose_two "$d" clean clean \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "outside a git repo both sessions are clean"
[[ ! -e "$d/.git" ]] || fail "picker must not create a git dir"

# --- AC-042: claim だけの未コミット変更は dirty の判定を変えない -------------------

d="$tmpd/claim-only"
setup_reviews "$d" "a.go:1" "a.go:1"
mkdir -p "$d/.pistack/claims"
printf 'c\n' >"$d/.pistack/claims/later.claim"
git -C "$d" add -- .pistack/claims/later.claim
git -C "$d" -c commit.gpgsign=false commit -q -m "claim"
printf 'changed\n' >"$d/.pistack/claims/later.claim"
printf 'untracked\n' >"$d/.pistack/claims/early.claim"
run_pick "$d" "claim only"
assert_clean_ok "claim only"
assert_exact "$(choose_two "$d" clean clean \
  "2026-01-01-later-010-REVIEW.md" "2026-06-01-early-002-REVIEW.md" \
  review-open review-open)" \
  "claim-only changes do not mark either session dirty"

echo "test-pick-resume-session: OK"
