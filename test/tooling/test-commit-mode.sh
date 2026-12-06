#!/usr/bin/env bash
# commit-mode.sh prints pr for a Cloud Agent and none for a local dev environment.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/scripts/commit-mode.sh"

fail() {
  echo "test-commit-mode: FAIL: $*" >&2
  exit 1
}

run_mode() { # <env assignments...>
  env -i PATH="$PATH" HOME="$HOME" "$@" bash "$S"
}

assert_mode() { # <expected> <label> <env...>
  local expected="$1" label="$2"
  shift 2
  local got status
  set +e
  got="$(run_mode "$@" 2>"$tmp/err")"
  status=$?
  set -e
  [[ "$status" -eq 0 ]] || fail "$label exited $status"
  [[ "$got" == "$expected" ]] || fail "$label: expected $expected, got $got"
  [[ ! -s "$tmp/err" ]] || fail "$label wrote stderr: $(cat "$tmp/err")"
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

[[ -x "$S" ]] || fail "not executable: $S"

assert_mode none "plain environment"
assert_mode none "pi" PI_CODING_AGENT=1
assert_mode none "claude" CLAUDECODE=1
assert_mode none "local cursor terminal" TERM_PROGRAM=Cursor
assert_mode none "cursor agent without a cloud conversation id" CURSOR_AGENT=1
assert_mode none "cloud conversation id without CURSOR_AGENT" CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode none "local conversation id" CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=local-session
assert_mode pr "cloud agent" CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode pr "claude code on the web" CLAUDECODE=1 CLAUDE_CODE_REMOTE=true
assert_mode none "claude code remote not true" CLAUDECODE=1 CLAUDE_CODE_REMOTE=false

assert_mode pr "override pr" ICHY_COMMIT_MODE=pr CURSOR_AGENT=1
assert_mode none "override none" ICHY_COMMIT_MODE=none CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode none "override none on the web" ICHY_COMMIT_MODE=none CLAUDE_CODE_REMOTE=true

set +e
env -i PATH="$PATH" HOME="$HOME" ICHY_COMMIT_MODE=maybe bash "$S" >"$tmp/out" 2>"$tmp/err"
status=$?
set -e
[[ "$status" -eq 2 ]] || fail "unknown override should exit 2, got $status"
grep -qF 'unknown ICHY_COMMIT_MODE' "$tmp/err" || fail "unknown override should name the value"
[[ ! -s "$tmp/out" ]] || fail "unknown override should not print a mode"

retro="$ROOT/skills/ichy-retrospective/SKILL.md"
grep -qF 'scripts/commit-mode.sh' "$retro" || fail "retrospective skill should run commit-mode.sh"
grep -qF 'コミット・プッシュはしない（依頼があったときだけ）' "$retro" &&
  fail "retrospective skill still forbids every unsolicited commit"
mode_skill="$ROOT/skills/ichy-mode/SKILL.md"
exec_skill="$ROOT/skills/ichy-execute/SKILL.md"
grep -qF 'scripts/commit-mode.sh' "$mode_skill" || fail "ichy-mode should follow commit-mode.sh"
grep -qF 'scripts/commit-mode.sh' "$exec_skill" || fail "ichy-execute should follow commit-mode.sh"
grep -qF 'CURSOR_CONVERSATION_ID' "$ROOT/shared/hosts.md" ||
  fail "hosts doc should name the cloud agent signal"
grep -qF 'CLAUDE_CODE_REMOTE' "$ROOT/shared/hosts.md" ||
  fail "hosts doc should name the Claude Code web signal"

echo "test-commit-mode: OK"
