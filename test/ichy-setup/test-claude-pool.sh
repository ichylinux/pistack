#!/usr/bin/env bash
# ichy-models.sh の claude_pool / cursor_pool の契約テスト（SPEC 002 の AC-001 〜 AC-009）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-claude-pool: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg (missing: $needle)"
}

assert_eq() { # <expected> <actual> <msg>
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

# run_status <expected> <msg> -- <command...>: runs the command, checks its exit code.
# stdout goes to $tmpd/out, stderr to $tmpd/err.
run_status() {
  local expected="$1" msg="$2" ec
  shift 2
  if [[ "${1:-}" == "--" ]]; then shift; fi
  set +e
  "$@" >"$tmpd/out" 2>"$tmpd/err"
  ec=$?
  set -e
  assert_status "$expected" "$ec" "$msg"
}

cfg="$tmpd/pool.conf"

# AC-001: claude_pool is stored in [claude] and read back as a list.
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude \
  bash "$S" set implementer --claude-pool 'claude-a, claude-b' >/dev/null ||
  fail "set --claude-pool on the claude host"
assert_eq "claude-a,claude-b" "$(ICHY_SETUP_CONFIG="$cfg" bash "$S" get implementer claude_pool)" \
  "get claude_pool returns the stored list without spaces"
assert_contains "$(sed -n '/^\[claude\]/,$p' "$cfg")" "implementer_claude_pool=claude-a,claude-b" \
  "claude_pool lives in the claude section"
for role in reviewer techlead staff; do
  ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude \
    bash "$S" set "$role" --claude-pool "claude-$role-a,claude-$role-b" >/dev/null ||
    fail "claude_pool is accepted for $role"
  assert_eq "claude-$role-a,claude-$role-b" \
    "$(ICHY_SETUP_CONFIG="$cfg" bash "$S" get "$role" claude_pool)" "claude_pool roundtrip for $role"
done

# AC-002: invalid slug lists are refused and leave the file alone; empty deletes.
before="$(cksum <"$cfg")"
for bad in 'a,,b' 'a,inherit' 'a b' ',a' '-x'; do
  set +e
  ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude \
    bash "$S" set implementer --claude-pool "$bad" >/dev/null 2>&1
  ec=$?
  set -e
  assert_status 2 "$ec" "invalid claude pool is refused: $bad"
done
assert_eq "$before" "$(cksum <"$cfg")" "refused claude pools do not change the file"
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set reviewer --claude-pool '' >/dev/null
run_status 1 "an empty --claude-pool deletes the list" -- \
  env ICHY_SETUP_CONFIG="$cfg" bash "$S" get reviewer claude_pool
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set reviewer --claude-pool 'claude-r-a,claude-r-b' >/dev/null

# AC-003: with a pool, the single model fields read its first slug; without one, the stored value.
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set staff --claude-pool '' >/dev/null
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set staff --claude-model claude-single >/dev/null
assert_eq "claude-single" "$(ICHY_SETUP_CONFIG="$cfg" bash "$S" get staff claude_model)" \
  "claude_model reads the single value when the role has no pool"
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set staff --claude-pool 'claude-p1, claude-p2' >/dev/null
assert_eq "claude-p1" "$(ICHY_SETUP_CONFIG="$cfg" bash "$S" get staff claude_model)" \
  "claude_model reads the pool primary when the role has a pool"
assert_eq "claude-p1,claude-p2" "$(ICHY_SETUP_CONFIG="$cfg" bash "$S" get staff claude_pool)" \
  "the pool list itself is printed in full"
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set staff --claude-pool '' >/dev/null
assert_eq "claude-single" "$(ICHY_SETUP_CONFIG="$cfg" bash "$S" get staff claude_model)" \
  "removing the pool returns claude_model to the single value"

cur="$tmpd/cursor.conf"
ICHY_SETUP_CONFIG="$cur" ICHY_SETUP_HOST=cursor bash "$S" set implementer --cursor-pool 'slug-x, slug-y' >/dev/null
assert_eq "slug-x" "$(ICHY_SETUP_CONFIG="$cur" bash "$S" get implementer cursor_model)" \
  "cursor_model reads the cursor_pool primary"
assert_eq "slug-x,slug-y" "$(ICHY_SETUP_CONFIG="$cur" bash "$S" get implementer cursor_pool)" \
  "get cursor_pool prints the list"

# AC-004: pi provider / model still come from the pool's first entry (an @ is
# part of the model id; a pool has no thinking). No pi: the stored pool is used.
pi="$tmpd/pi.conf"
ICHY_SETUP_CONFIG="$pi" ICHY_SETUP_HOST=pi bash "$S" set implementer --pool 'alpha/m@high,beta/n' >/dev/null
assert_eq "alpha" "$(ICHY_PI="$tmpd/nope-pi" ICHY_SETUP_CONFIG="$pi" bash "$S" get implementer provider)" "pi provider is the pool primary"
assert_eq "m@high" "$(ICHY_PI="$tmpd/nope-pi" ICHY_SETUP_CONFIG="$pi" bash "$S" get implementer model)" "pi model is the pool primary"
run_status 1 "a pool gives no pi thinking" -- \
  env ICHY_PI="$tmpd/nope-pi" ICHY_SETUP_CONFIG="$pi" bash "$S" get implementer thinking

# AC-005: pdm never has a pool.
pdm="$tmpd/pdm.conf"
for flag in '--pool alpha/m' '--cursor-pool x' '--claude-pool x'; do
  # shellcheck disable=SC2086
  run_status 2 "pdm refuses $flag" -- env ICHY_SETUP_CONFIG="$pdm" ICHY_SETUP_HOST=claude \
    bash "$S" set pdm $flag
done
assert_eq "" "$(cat "$pdm" 2>/dev/null || true)" "refused pdm pools do not create the file"

# AC-006: launch with no --host uses the detected host (Claude Code), not pi.
lc="$tmpd/launch.conf"
ICHY_SETUP_CONFIG="$lc" ICHY_SETUP_HOST=claude bash "$S" set implementer --claude-pool 'claude-l1, claude-l2' >/dev/null
out="$(env -i PATH="$PATH" HOME="$tmpd" CLAUDECODE=1 ICHY_SETUP_CONFIG="$lc" bash "$S" launch implementer)"
assert_eq "claude-model: claude-l1" "$out" "launch on Claude Code prints the claude primary"
out="$(env -i PATH="$PATH" HOME="$tmpd" CLAUDECODE=1 ICHY_SETUP_CONFIG="$lc" bash "$S" launch reviewer)"
assert_eq "claude-model: inherit" "$out" "launch on Claude Code with nothing stored prints inherit"
case "$out" in
  pi*) fail "launch on Claude Code must not print a pi command" ;;
esac

# AC-007: show lists the pools under the claude and cursor sections.
out="$(ICHY_SETUP_CONFIG="$lc" ICHY_SETUP_HOST=claude bash "$S" show)"
assert_contains "$out" "claude pool（" "show has a claude pool section"
assert_contains "$out" "implementer  claude-l1,claude-l2" "show prints the claude pool row"
out="$(ICHY_SETUP_CONFIG="$cur" ICHY_SETUP_HOST=cursor bash "$S" show)"
assert_contains "$out" "cursor pool（" "show has a cursor pool section"
assert_contains "$out" "implementer  slug-x,slug-y" "show prints the cursor pool row"

# AC-008: validate names a bad claude_pool and a bad cursor_pool.
bad="$tmpd/bad.conf"
printf '[claude]\nimplementer_claude_pool=bad,,x\n' >"$bad"
run_status 2 "validate rejects a hand-written bad claude_pool" -- env ICHY_SETUP_CONFIG="$bad" bash "$S" validate
assert_contains "$(cat "$tmpd/err")" "invalid implementer_claude_pool: bad,,x" "validate names the bad claude_pool"
printf '[cursor]\nreviewer_cursor_pool=ok,,no\n' >"$bad"
run_status 2 "validate rejects a hand-written bad cursor_pool" -- env ICHY_SETUP_CONFIG="$bad" bash "$S" validate
assert_contains "$(cat "$tmpd/err")" "invalid reviewer_cursor_pool: ok,,no" "validate names the bad cursor_pool"

# AC-009: unset clears both slug pools.
ICHY_SETUP_CONFIG="$cur" ICHY_SETUP_HOST=cursor bash "$S" set techlead --cursor-pool 'slug-t' >/dev/null
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set techlead --claude-pool 'claude-t' >/dev/null
ICHY_SETUP_CONFIG="$cfg" bash "$S" unset techlead >/dev/null
run_status 1 "unset clears claude_pool" -- env ICHY_SETUP_CONFIG="$cfg" bash "$S" get techlead claude_pool
ICHY_SETUP_CONFIG="$cfg" bash "$S" unset techlead >/dev/null
assert_not_contains_file() {
  case "$(cat "$1")" in
    *"techlead_claude_pool"* | *"techlead_cursor_pool"*) fail "unset left a pool key in $1" ;;
  esac
}
assert_not_contains_file "$cfg"
ICHY_SETUP_CONFIG="$cur" bash "$S" unset techlead >/dev/null
run_status 1 "unset clears cursor_pool" -- env ICHY_SETUP_CONFIG="$cur" bash "$S" get techlead cursor_pool

# A stored single value and a pool on the same role. The pool primary wins
# while the pool exists, and the single value returns when the pool is cleared.
cs="$tmpd/cursor-single.conf"
ICHY_SETUP_CONFIG="$cs" ICHY_SETUP_HOST=cursor bash "$S" set implementer --cursor-model 'slug-single' >/dev/null
ICHY_SETUP_CONFIG="$cs" ICHY_SETUP_HOST=cursor bash "$S" set implementer --cursor-pool 'slug-x, slug-y' >/dev/null
assert_eq "slug-x" "$(ICHY_SETUP_CONFIG="$cs" bash "$S" get implementer cursor_model)" \
  "cursor pool primary wins over a stored cursor_model"
ICHY_SETUP_CONFIG="$cs" ICHY_SETUP_HOST=cursor bash "$S" set implementer --cursor-pool '' >/dev/null
assert_eq "slug-single" "$(ICHY_SETUP_CONFIG="$cs" bash "$S" get implementer cursor_model)" \
  "cursor_model returns to the single value once the pool is cleared"

# ichy-setup 手順5 の親継承。--inherit のあとプールを空にして、親を継承する。
# プールが残ったままだと先頭が読まれ続けるため、両方を確認する。
inh="$tmpd/inherit.conf"
ICHY_SETUP_CONFIG="$inh" ICHY_SETUP_HOST=claude bash "$S" set reviewer --claude-pool 'claude-i1, claude-i2' >/dev/null
ICHY_SETUP_CONFIG="$inh" ICHY_SETUP_HOST=claude bash "$S" set reviewer --inherit >/dev/null
assert_eq "claude-i1" "$(ICHY_SETUP_CONFIG="$inh" bash "$S" get reviewer claude_model)" \
  "--inherit alone leaves the pool primary in place (why ichy-setup clears the pool too)"
ICHY_SETUP_CONFIG="$inh" ICHY_SETUP_HOST=claude bash "$S" set reviewer --claude-pool '' >/dev/null
run_status 1 "claude inherit with the pool cleared resolves to the parent" -- \
  env ICHY_SETUP_CONFIG="$inh" bash "$S" get reviewer claude_model
run_status 1 "claude inherit leaves no pool behind" -- env ICHY_SETUP_CONFIG="$inh" bash "$S" get reviewer claude_pool
assert_contains "$(sed -n '/^\[claude\]/,$p' "$inh")" "reviewer_claude_model=inherit" \
  "the inherit intent is recorded in the claude section"
out="$(env -i PATH="$PATH" HOME="$tmpd" CLAUDECODE=1 ICHY_SETUP_CONFIG="$inh" bash "$S" launch reviewer)"
assert_eq "claude-model: inherit" "$out" "launch prints inherit after the pool is cleared"

pin="$tmpd/pi-inherit.conf"
ICHY_SETUP_CONFIG="$pin" ICHY_SETUP_HOST=pi bash "$S" set implementer --pool 'alpha/m@high,beta/n' >/dev/null
ICHY_SETUP_CONFIG="$pin" ICHY_SETUP_HOST=pi bash "$S" set implementer --inherit >/dev/null
ICHY_SETUP_CONFIG="$pin" ICHY_SETUP_HOST=pi bash "$S" set implementer --pool '' >/dev/null
run_status 1 "pi inherit with the pool cleared resolves provider to the parent" -- \
  env ICHY_SETUP_CONFIG="$pin" bash "$S" get implementer provider

# Launch on Cursor prints the cursor pool primary; --host picks the section.
out="$(ICHY_SETUP_CONFIG="$cur" ICHY_SETUP_HOST=cursor bash "$S" launch implementer)"
assert_eq "cursor-model: slug-x" "$out" "launch on the cursor host prints the cursor pool primary"
case "$out" in
  pi*) fail "launch on the cursor host must not print a pi command" ;;
esac
out="$(ICHY_SETUP_CONFIG="$cur" ICHY_SETUP_HOST=pi bash "$S" launch implementer --host cursor)"
assert_eq "cursor-model: slug-x" "$out" "launch --host cursor prints the cursor pool primary from a pi host"
out="$(ICHY_SETUP_CONFIG="$lc" ICHY_SETUP_HOST=pi bash "$S" launch implementer --host claude)"
assert_eq "claude-model: claude-l1" "$out" "launch --host claude prints the claude pool primary from a pi host"

echo "test-claude-pool: OK"
