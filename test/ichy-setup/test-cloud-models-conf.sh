#!/usr/bin/env bash
# cloud-models-conf.sh: pull/push between a user store and runtime config.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
S="$ROOT/scripts/cloud-models-conf.sh"

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "got [$1], want [$2] ($3)"
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "missing [$2] in [$1] ($3)"
}

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

store="$tmpd/store/pistack/models.conf"
runtime="$tmpd/runtime/models.conf"
export ICHY_CLOUD_MODELS_STORE="$store"
export ICHY_SETUP_CONFIG="$runtime"

mkdir -p "$(dirname "$store")"
printf 'version=1\n[cursor]\ncursor_pool=from-store\n' >"$store"

bash "$S" pull >/dev/null
assert_eq from-store "$(grep cursor_pool= "$runtime" | cut -d= -f2)" "pull copies store to runtime"

printf 'version=1\n[cursor]\ncursor_pool=from-runtime\n' >"$runtime"
bash "$S" push >/dev/null
assert_eq from-runtime "$(grep cursor_pool= "$store" | cut -d= -f2)" "push copies runtime to store"

out="$(bash "$S" paths)"
assert_contains "$out" "store=$store" "paths prints store"
assert_contains "$out" "runtime=$runtime" "paths prints runtime"

bash "$S" active
export ICHY_CLOUD_MODELS_STORE="$tmpd/missing/models.conf"
if bash "$S" active 2>/dev/null; then
  fail "active should fail when store dir is missing"
fi

printf 'cloud-models-conf tests: OK\n'