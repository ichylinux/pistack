#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LS="$ROOT/skills/ichy-cleanup/scripts/list-open-sessions.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-list-open-sessions: FAIL: $*" >&2
  exit 1
}

init_repo() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.email "open-session@example.com"
  git -C "$1" config user.name "open-session"
}

commit_pistack() {
  git -C "$1" add -- .pistack
  git -C "$1" -c commit.gpgsign=false commit -q -m "session"
  [[ -z "$(git -C "$1" status --short)" ]] || fail "worktree not clean: $1"
}

abs_file() {
  local root
  root="$(cd "$1" && pwd)"
  printf '%s/.pistack/sessions/%s' "$root" "$2"
}

OUT_FILE="$tmpd/out"
ERR_FILE="$tmpd/err"
CODE=0
run_at() {
  local cwd="$1"
  shift
  set +e
  (cd "$cwd" && "$LS" "$@" >"$OUT_FILE" 2>"$ERR_FILE")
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

write_review() {
  local file="$1" status="$2" spec id rest state
  {
    echo '---'
    echo 'title: "t"'
    echo "status: $status"
    echo '---'
    echo
    echo '## 指摘事項'
    echo
    shift 2
    if [[ $# -eq 0 ]]; then
      echo 'なし'
    fi
    for spec in "$@"; do
      id="${spec%%:*}"
      rest="${spec#*:}"
      state="${rest#*:}"
      echo "### $id [high] 指摘"
      echo "- 観点: correctness"
      echo "- 場所: a.go:1"
      echo "- 問題: p"
      echo "- 状態: $state"
      echo
    done
  } >"$file"
}

write_spec() {
  {
    echo '---'
    echo 'title: "t"'
    echo "status: $2"
    echo '---'
    echo
    echo '## 実装メモ'
    echo
    echo '- src/app.go'
  } >"$1"
}

parent="$tmpd/missing"
mkdir -p "$parent"
run_at "$parent"
assert_clean_ok "missing .pistack exits 0"
assert_exact "no open session" "missing .pistack stdout"
[[ ! -e "$parent/.pistack" ]] || fail "missing .pistack must not be created"

run_at "$parent" "$parent/no-such-dir"
assert_clean_ok "explicit missing dir exits 0"
assert_exact "no open session" "explicit missing dir stdout"
[[ ! -e "$parent/no-such-dir" ]] || fail "explicit missing dir must not be created"

touch "$parent/not-a-dir"
run_at "$parent" "$parent/not-a-dir"
[[ "$CODE" -eq 1 ]] || fail "a file argument should fail (exit $CODE)"
[[ ! -s "$OUT_FILE" ]] || fail "a file argument should not print a session"

d="$tmpd/open-committed"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-alpha-001-REVIEW.md" open "R-001:high:open"
mkdir -p "$d/.pistack/sessions/nested"
write_review "$d/.pistack/sessions/nested/2026-01-01-hid-001-REVIEW.md" open "R-001:high:open"
commit_pistack "$d"
git -C "$d" ls-files --error-unmatch -- .pistack/sessions/2026-01-01-alpha-001-REVIEW.md >/dev/null
run_at "$d"
assert_clean_ok "committed open review"
assert_exact "$(printf 'review-open\talpha\t%s\n' "$(abs_file "$d" "2026-01-01-alpha-001-REVIEW.md")")" \
  "committed unresolved REVIEW is review-open"
[[ -z "$(git -C "$d" status --short)" ]] || fail "listing must not dirty the worktree"

base_out="$(cat "$OUT_FILE")"
for arg in .pistack .pistack/ ./.pistack; do
  run_at "$d" "$arg"
  assert_clean_ok "alias $arg"
  assert_exact "$base_out" "alias $arg matches the default"
done

d="$tmpd/resolved-committed"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-done-001-REVIEW.md" ok
commit_pistack "$d"
git -C "$d" ls-files --error-unmatch -- .pistack/sessions/2026-01-01-done-001-REVIEW.md >/dev/null
run_at "$d"
assert_clean_ok "committed resolved review"
assert_exact "no open session" "committed resolved REVIEW is not listed"
[[ -f "$d/.pistack/sessions/2026-01-01-done-001-REVIEW.md" ]] || fail "resolved file must stay"

d="$tmpd/open-empty"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-empty-001-REVIEW.md" open
commit_pistack "$d"
run_at "$d"
assert_clean_ok "open with zero findings"
assert_exact "no open session" "open REVIEW with zero findings is complete"

d="$tmpd/spec-only"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_spec "$d/.pistack/sessions/2026-02-02-beta-001-SPEC.md" draft
commit_pistack "$d"
run_at "$d"
assert_clean_ok "spec only"
assert_exact "$(printf 'spec-pending\tbeta\t%s\n' "$(abs_file "$d" "2026-02-02-beta-001-SPEC.md")")" \
  "committed non-superseded SPEC-only is spec-pending"

d="$tmpd/newer-spec"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-gamma-001-REVIEW.md" fixed "R-001:high:fixed"
write_spec "$d/.pistack/sessions/2026-01-02-gamma-002-SPEC.md" ready
commit_pistack "$d"
run_at "$d"
assert_clean_ok "newer spec"
assert_exact "$(printf 'spec-pending\tgamma\t%s\n' "$(abs_file "$d" "2026-01-02-gamma-002-SPEC.md")")" \
  "newer non-superseded SPEC after a resolved REVIEW is spec-pending on that SPEC"

d="$tmpd/spec-wins"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-03-01-delta-001-REVIEW.md" open "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-01-01-delta-002-SPEC.md" implementing
commit_pistack "$d"
run_at "$d"
assert_clean_ok "spec wins"
assert_exact "$(printf 'spec-pending\tdelta\t%s\n' "$(abs_file "$d" "2026-01-01-delta-002-SPEC.md")")" \
  "non-superseded SPEC wins over an older unresolved REVIEW"

d="$tmpd/superseded-spec-open-review"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-epsilon-001-REVIEW.md" partial "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-04-01-epsilon-002-SPEC.md" superseded
commit_pistack "$d"
run_at "$d"
assert_clean_ok "superseded spec falls through"
assert_exact "$(printf 'review-open\tepsilon\t%s\n' "$(abs_file "$d" "2026-01-01-epsilon-001-REVIEW.md")")" \
  "a superseded newest SPEC does not hide an unresolved REVIEW"

d="$tmpd/newest-unresolved"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-zeta-001-REVIEW.md" open "R-001:high:open"
write_review "$d/.pistack/sessions/2026-01-01-zeta-002-REVIEW.md" ok
commit_pistack "$d"
run_at "$d"
assert_clean_ok "newest unresolved"
assert_exact "$(printf 'review-open\tzeta\t%s\n' "$(abs_file "$d" "2026-01-01-zeta-001-REVIEW.md")")" \
  "resume file is the newest unresolved REVIEW"

d="$tmpd/all-superseded"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_spec "$d/.pistack/sessions/2026-01-01-eta-001-SPEC.md" superseded
write_spec "$d/.pistack/sessions/2026-01-02-eta-002-SPEC.md" superseded
commit_pistack "$d"
run_at "$d"
assert_clean_ok "all superseded"
assert_exact "no open session" "all-superseded SPEC-only session is complete"

d="$tmpd/newest-superseded-spec"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_spec "$d/.pistack/sessions/2026-01-01-theta-001-SPEC.md" draft
write_spec "$d/.pistack/sessions/2026-01-02-theta-002-SPEC.md" superseded
commit_pistack "$d"
run_at "$d"
assert_clean_ok "newest superseded spec-only"
assert_exact "no open session" "SPEC-only session whose newest file is superseded is complete"

d="$tmpd/order"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-06-01-early-002-REVIEW.md" open "R-001:high:open"
write_review "$d/.pistack/sessions/2026-01-01-later-010-REVIEW.md" open "R-002:high:open"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "nnn order"
assert_exact "$(printf 'review-open\tlater\t%s\nreview-open\tearly\t%s\n' \
  "$(abs_file "$d" "2026-01-01-later-010-REVIEW.md")" \
  "$(abs_file "$d" "2026-06-01-early-002-REVIEW.md")")" \
  "higher NNN is newer across slugs even when its date is older"

d="$tmpd/date-order"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-15-jan-004-REVIEW.md" open "R-001:high:open"
write_review "$d/.pistack/sessions/2026-03-01-mar-004-REVIEW.md" open "R-001:high:open"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "date order"
assert_exact "$(printf 'review-open\tmar\t%s\nreview-open\tjan\t%s\n' \
  "$(abs_file "$d" "2026-03-01-mar-004-REVIEW.md")" \
  "$(abs_file "$d" "2026-01-15-jan-004-REVIEW.md")")" \
  "same NNN uses the later date first"

d="$tmpd/sort-by-newest"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/2026-01-01-late-001-REVIEW.md" open "R-001:high:open"
write_spec "$d/.pistack/sessions/2026-01-01-late-009-SPEC.md" superseded
write_review "$d/.pistack/sessions/2026-01-01-mid-004-REVIEW.md" open "R-001:high:open"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "sort by session newest"
assert_exact "$(printf 'review-open\tlate\t%s\nreview-open\tmid\t%s\n' \
  "$(abs_file "$d" "2026-01-01-late-001-REVIEW.md")" \
  "$(abs_file "$d" "2026-01-01-mid-004-REVIEW.md")")" \
  "session order follows the newest file, resume file stays the unresolved REVIEW"

d="$tmpd/ignore"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: in-progress'
  echo '---'
} >"$d/.pistack/sessions/2026-01-01-askme-001-ASK.md"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: open'
  echo '---'
  echo '### R-001 [high] 古い'
  echo '- 状態: open'
} >"$d/.pistack/sessions/2026-01-01-REVIEW-legacy-001.md"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "ask and legacy"
assert_exact "no open session" "ASK and legacy REVIEW names are not sessions"

d="$tmpd/fence"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: ok'
  echo '---'
  echo '```'
  echo 'still open'
} >"$d/.pistack/sessions/2026-01-01-fence-001-REVIEW.md"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "unclosed fence"
assert_exact "$(printf 'review-open\tfence\t%s\n' "$(abs_file "$d" "2026-01-01-fence-001-REVIEW.md")")" \
  "unclosed fence keeps the REVIEW open"

d="$tmpd/lows"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: open'
  echo '---'
  echo '### R-001 [low] 残件'
  echo '- 状態: open'
  echo '### R-002 [info] メモ'
  echo '- 状態: open'
} >"$d/.pistack/sessions/2026-01-01-lows-001-REVIEW.md"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: partial'
  echo '---'
  echo '### R-001 [low] 残件'
  echo '- 状態: open'
  echo '### R-002 [medium] 要修正'
  echo '- 状態: open'
} >"$d/.pistack/sessions/2026-01-01-med-001-REVIEW.md"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "low-only is finished"
assert_exact "$(printf 'review-open\tmed\t%s\n' "$(abs_file "$d" "2026-01-01-med-001-REVIEW.md")")" \
  "low and info do not keep a session open; medium does"

# a regression keeps the session open even at low severity (AC-011)
d="$tmpd/regr"
init_repo "$d"
mkdir -p "$d/.pistack/sessions"
{
  echo '---'
  echo 'title: "t"'
  echo 'status: partial'
  echo '---'
  echo '### R-001 [low] fix が壊した'
  echo '- 状態: regression'
} >"$d/.pistack/sessions/2026-01-01-regr-001-REVIEW.md"
commit_pistack "$d"
run_at "$d"
assert_clean_ok "regression-only session"
assert_exact "$(printf 'review-open\tregr\t%s\n' "$(abs_file "$d" "2026-01-01-regr-001-REVIEW.md")")" \
  "a low regression keeps the session open and resumes at that REVIEW"

echo "test-list-open-sessions: OK"
