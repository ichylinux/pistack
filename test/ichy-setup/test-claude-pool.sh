#!/usr/bin/env bash
# ichy-models.sh の slug 一覧（[cursor] cursor_pool / [claude] claude_pool）の契約テスト。
# 一覧はホストごとに1本で、ロールのキーは持たない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export ICHY_PI="$tmpd/nope-pi"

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

run_status() { # <expected> <msg> -- <command...>
  local expected="$1" msg="$2" ec
  shift 2
  if [[ "${1:-}" == "--" ]]; then shift; fi
  set +e
  "$@" >"$tmpd/out" 2>"$tmpd/err"
  ec=$?
  set -e
  [[ "$ec" -eq "$expected" ]] || fail "$msg (expected $expected, got $ec)"
}

cfg="$tmpd/pool.conf"
# The slug list flags are written on any host (the field names its section).
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=pi bash "$S" set --claude-pool 'claude-a, claude-b' >/dev/null ||
  fail "set --claude-pool on the pi host"
ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set --cursor-pool 'slug-x, slug-y' >/dev/null ||
  fail "set --cursor-pool on the claude host"
assert_contains "$(sed -n '/^\[claude\]/,$p' "$cfg")" "claude_pool=claude-a,claude-b" "claude_pool lives in [claude]"
assert_contains "$(sed -n '/^\[cursor\]/,/^\[claude\]/p' "$cfg")" "cursor_pool=slug-x,slug-y" "cursor_pool lives in [cursor]"

# On Claude Code / Cursor, list prints the host's slug list (the source the PdM picks from).
out="$(env -i PATH="$PATH" HOME="$tmpd" CLAUDECODE=1 ICHY_SETUP_CONFIG="$cfg" bash "$S" list)"
assert_eq "claude-a,claude-b" "$out" "list on Claude Code prints claude_pool"
out="$(env -i PATH="$PATH" HOME="$tmpd" TERM_PROGRAM=Cursor ICHY_SETUP_CONFIG="$cfg" bash "$S" list)"
assert_eq "slug-x,slug-y" "$out" "list on Cursor prints cursor_pool"
run_status 1 "list on pi with no pool is unset" -- env ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=pi bash "$S" list

# Invalid slug lists are refused and leave the file alone.
before="$(cksum <"$cfg")"
for bad in 'a,,b' 'a,inherit' 'a b' ',a' '-x'; do
  run_status 2 "invalid claude list is refused: $bad" -- \
    env ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set --claude-pool "$bad"
done
assert_eq "$before" "$(cksum <"$cfg")" "refused lists do not change the file"

# Retired per-role slug keys are refused. Old ones are not read, not converted, and stay in the file.
run_status 2 "set <role> --claude-pool is refused" -- \
  env ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set implementer --claude-pool x
run_status 2 "set --claude-model is refused" -- \
  env ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST=claude bash "$S" set --claude-model x
old="$tmpd/old.conf"
printf '[claude]\nimplementer_claude_pool=c1,c2\nreviewer_claude_model=c3\nstaff_claude_model=c1\n[cursor]\nreviewer_cursor_model=k1\n' >"$old"
run_status 1 "old claude keys are not read as a list" -- \
  env ICHY_SETUP_CONFIG="$old" bash "$S" get claude_pool
assert_contains "$(cat "$tmpd/err")" "old format v0" "the old format warns"
run_status 1 "old cursor keys are not read as a list" -- \
  env ICHY_SETUP_CONFIG="$old" bash "$S" get cursor_pool
sum_old="$(cksum <"$old")"
run_status 2 "migrate is retired" -- env ICHY_SETUP_CONFIG="$old" bash "$S" migrate
assert_eq "$sum_old" "$(cksum <"$old")" "the old claude keys stay as they are"

# validate names a bad hand-written slug list.
bad="$tmpd/bad.conf"
printf 'version=1\n[claude]\nclaude_pool=bad,,x\n' >"$bad"
run_status 2 "validate rejects a bad claude_pool" -- env ICHY_SETUP_CONFIG="$bad" bash "$S" validate
assert_contains "$(cat "$tmpd/err")" "invalid claude_pool" "validate names claude_pool"
printf 'version=1\n[cursor]\ncursor_pool=inherit\n' >"$bad"
run_status 2 "validate rejects inherit in cursor_pool" -- env ICHY_SETUP_CONFIG="$bad" bash "$S" validate
assert_contains "$(cat "$tmpd/err")" "invalid cursor_pool" "validate names cursor_pool"

echo "test-claude-pool: OK"
