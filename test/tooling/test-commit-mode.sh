#!/usr/bin/env bash
# commit-mode.sh prints pr for a Cloud Agent and resolved for a local dev environment;
# none only when ICHY_COMMIT_MODE says so.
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

assert_mode resolved "plain environment"
assert_mode resolved "pi" PI_CODING_AGENT=1
assert_mode resolved "claude" CLAUDECODE=1
assert_mode resolved "local cursor terminal" TERM_PROGRAM=Cursor
assert_mode resolved "cursor agent without a cloud conversation id" CURSOR_AGENT=1
assert_mode resolved "cloud conversation id without CURSOR_AGENT" CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode resolved "local conversation id" CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=local-session
assert_mode pr "cloud agent" CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode pr "claude code on the web" CLAUDECODE=1 CLAUDE_CODE_REMOTE=true
assert_mode resolved "claude code remote not true" CLAUDECODE=1 CLAUDE_CODE_REMOTE=false

assert_mode pr "override pr" ICHY_COMMIT_MODE=pr CURSOR_AGENT=1
assert_mode none "override none" ICHY_COMMIT_MODE=none CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode none "override none on the web" ICHY_COMMIT_MODE=none CLAUDE_CODE_REMOTE=true
assert_mode none "override none locally" ICHY_COMMIT_MODE=none PI_CODING_AGENT=1
assert_mode resolved "override resolved" ICHY_COMMIT_MODE=resolved PI_CODING_AGENT=1
assert_mode resolved "override resolved on a cloud agent" ICHY_COMMIT_MODE=resolved CURSOR_AGENT=1 CURSOR_CONVERSATION_ID=bc-11111111-2222-3333-4444-555555555555
assert_mode resolved "override resolved on the web" ICHY_COMMIT_MODE=resolved CLAUDE_CODE_REMOTE=true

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
grep -qF '| それ以外（pi、手元の Cursor、手元の Claude Code） | `resolved` |' "$ROOT/shared/hosts.md" ||
  fail "hosts doc should make resolved the local default"
grep -qF '`none`: PdM とサブエージェントはコミットもプッシュもしない。依頼があったときだけ行う。`ICHY_COMMIT_MODE=none` を明示したときだけこの値になる。例外は `ichy-adr` で、commit-mode にかかわらず実行の最後に自身の変更だけを1コミットする（プッシュしない）。' "$ROOT/shared/hosts.md" ||
  fail "hosts doc should keep none only for an explicit override"
grep -qF '`ichy-mode` 自身は、`resolved` のときのセッション完了の1コミットだけを行い、それ以外はコミットしない。' "$ROOT/shared/hosts.md" ||
  fail "hosts doc should limit ichy-mode to the session completion commit"
grep -qF '`none` と `resolved` のときはコミットもプッシュもしない' "$exec_skill" ||
  fail "ichy-execute should not commit under resolved"
grep -qF '`none` と `resolved` のときはコミットもプッシュもしない' "$retro" ||
  fail "retrospective skill should not commit under resolved"
grep -qF '## セッション完了のコミット' "$mode_skill" ||
  fail "ichy-mode should define the session completion commit"

echo "test-commit-mode: OK"
