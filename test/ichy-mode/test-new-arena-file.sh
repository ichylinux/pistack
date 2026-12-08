#!/usr/bin/env bash
# new-arena-file.sh の採番（SPEC / REVIEW / ASK / ARENA で共有）の回帰テスト。
set -euo pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NEW_ARENA="$ROOT/skills/ichy-mode/scripts/new-arena-file.sh"
NEW_REVIEW="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
NEW_SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-new-arena-file: FAIL: $*" >&2
  exit 1
}

work="$tmpd/work"
mkdir -p "$work/.pistack/sessions"
cd "$work"
sessions="$work/.pistack/sessions"
spec="$sessions/2026-12-08-arena-test-001-SPEC.md"
review="$sessions/2026-12-08-arena-test-002-REVIEW.md"
printf -- "---\nstatus: draft\n---\n# spec\n" >"$spec"
echo "# review" >"$review"

# AC-009: 001-SPEC と 002-REVIEW の後の ARENA は 003
arena="$(bash "$NEW_ARENA" --session "$review")"
[[ "$arena" == "$sessions/2026-12-08-arena-test-003-ARENA.md" ]] || fail "expected 003-ARENA, got $arena"
[[ -f "$arena" ]] || fail "ARENA file not created"
grep -q '^## Frame（ルーブリック）$' "$arena" || fail "ARENA template missing Frame section"
grep -q '^## 候補差分$' "$arena" || fail "ARENA template missing candidate diff section"

# 2つ目の ARENA は 004
arena2="$(bash "$NEW_ARENA" --session "$spec")"
[[ "$arena2" == "$sessions/2026-12-08-arena-test-004-ARENA.md" ]] || fail "second ARENA should be 004, got $arena2"

# 他の作成スクリプトも ARENA の番号を飛び越える
review_new="$(bash "$NEW_REVIEW" "arena test")"
[[ "$(basename "$review_new")" == "2026-12-08-arena-test-005-REVIEW.md" ]] || fail "REVIEW should skip ARENA numbers: $review_new"
ask_new="$(bash "$NEW_ASK" "arena test")"
[[ "$(basename "$ask_new")" == "2026-12-08-arena-test-006-ASK.md" ]] || fail "ASK should skip ARENA numbers: $ask_new"
spec_new="$(bash "$NEW_SPEC" "arena test")"
[[ "$(basename "$spec_new")" == "2026-12-08-arena-test-007-SPEC.md" ]] || fail "SPEC should skip ARENA numbers: $spec_new"

# 別 slug は独立に 001
other="$sessions/2026-12-08-other-001-REVIEW.md"
echo "# other" >"$other"
arena_other="$(bash "$NEW_ARENA" --session "$other")"
[[ "$(basename "$arena_other")" == "2026-12-08-other-002-ARENA.md" ]] || fail "other slug: $arena_other"

# 不正な引数
set +e
bash "$NEW_ARENA" --session "$sessions/not-a-session.md" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "non-session name should exit 1 (got $ec)"

echo "test-new-arena-file: OK"
