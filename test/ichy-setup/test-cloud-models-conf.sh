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
printf '[pistack]\n\tversion = 2\n[cursor]\n\tmodel = from-store\n' >"$store"

bash "$S" pull >"$tmpd/pull.out" 2>"$tmpd/pull.err"
assert_eq "" "$(cat "$tmpd/pull.out")" "pull success prints nothing on stdout"
assert_contains "$(cat "$tmpd/pull.err")" "cloud-models-conf: pull $store -> $runtime" "pull success notices on stderr"
assert_eq from-store "$(git config -f "$runtime" --get cursor.model)" "pull copies store to runtime"

printf '[pistack]\n\tversion = 2\n[cursor]\n\tmodel = from-runtime\n' >"$runtime"
bash "$S" push >"$tmpd/push.out" 2>"$tmpd/push.err"
assert_contains "$(cat "$tmpd/push.out")" "cloud-models-conf: push $runtime -> $store" "push success notices on stdout"
assert_eq from-runtime "$(git config -f "$store" --get cursor.model)" "push copies runtime to store"

# A copy is swapped in with one rename: no temporary file is left, and a failed
# copy leaves the destination as it was.
cmp -s "$store" "$runtime" || fail "push leaves both files the same"
no_temp() {
  [[ -z "$(find "$(dirname "$store")" "$(dirname "$runtime")" -name '.models.conf.*')" ]] || fail "temporary file left ($1)"
}
no_temp "pull and push"
mkdir -p "$tmpd/bin"
printf '#!/bin/sh\nfor last; do :; done\nprintf partial >"$last"\nexit 1\n' >"$tmpd/bin/cp"
chmod +x "$tmpd/bin/cp"
for cmd in pull push; do
  printf 'store\n' >"$store"
  printf 'runtime\n' >"$runtime"
  rc=0
  PATH="$tmpd/bin:$PATH" bash "$S" "$cmd" >/dev/null 2>&1 || rc=$?
  [[ "$rc" -ne 0 ]] || fail "$cmd should fail when cp fails"
  assert_eq "store runtime" "$(cat "$store") $(cat "$runtime")" "a failed $cmd keeps both files"
  no_temp "failed $cmd"
done

out="$(bash "$S" paths)"
assert_contains "$out" "store=$store" "paths prints store"
assert_contains "$out" "runtime=$runtime" "paths prints runtime"

bash "$S" active
export ICHY_CLOUD_MODELS_STORE="$tmpd/missing/models.conf"
if bash "$S" active 2>/dev/null; then
  fail "active should fail when store dir is missing"
fi
bash "$S" pull >"$tmpd/skip.out" 2>"$tmpd/skip.err"
assert_eq "" "$(cat "$tmpd/skip.out")" "pull skip prints nothing on stdout"
assert_contains "$(cat "$tmpd/skip.err")" "cloud-models-conf: pull skipped (no store file:" "pull skip notices on stderr"

# list / get stdout is the model list only, even when pull copies from the store.
models="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
cloud_home="$tmpd/cloud-home"
cloud_store="$tmpd/cloud-store/pistack/models.conf"
cloud_runtime="$cloud_home/.config/pistack/models.conf"
mkdir -p "$(dirname "$cloud_store")" "$cloud_home"
printf '%s\n' '[pistack]' $'\tversion = 2' '[pi]' $'\tmodel = store/pi' '[cursor]' $'\tmodel = from-store' \
  >"$cloud_store"
unset ICHY_SETUP_CONFIG ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME
export HOME="$cloud_home"
export ICHY_CLOUD_MODELS_STORE="$cloud_store"
export ICHY_CLOUD_MODELS_PULL=1
export ICHY_SETUP_HOST=cursor
export ICHY_PI="$tmpd/nope-pi"

bash "$models" list >"$tmpd/list.out" 2>"$tmpd/list.err"
assert_eq from-store "$(cat "$tmpd/list.out")" "list stdout is the cursor list only"
assert_eq 1 "$(wc -l <"$tmpd/list.out" | tr -d ' ')" "list stdout is one line"
[[ "$(cat "$tmpd/list.out")" != *cloud-models-conf:* ]] || fail "list stdout has no pull notice"
cmp "$cloud_store" "$cloud_runtime" || fail "list still pulls the store into runtime"

bash "$models" get cursor_pool >"$tmpd/get.out" 2>"$tmpd/get.err"
assert_eq from-store "$(cat "$tmpd/get.out")" "get cursor_pool stdout is the list only"
assert_eq 1 "$(wc -l <"$tmpd/get.out" | tr -d ' ')" "get cursor_pool stdout is one line"
[[ "$(cat "$tmpd/get.out")" != *cloud-models-conf:* ]] || fail "get cursor_pool stdout has no pull notice"

bash "$models" get pool >"$tmpd/get-pool.out" 2>"$tmpd/get-pool.err"
assert_eq store/pi "$(cat "$tmpd/get-pool.out")" "get pool stdout is the list only"
assert_eq 1 "$(wc -l <"$tmpd/get-pool.out" | tr -d ' ')" "get pool stdout is one line"
[[ "$(cat "$tmpd/get-pool.out")" != *cloud-models-conf:* ]] || fail "get pool stdout has no pull notice"

# candidates reads pistack.zdr, so it pulls before reading: a store with zdr off
# and no runtime file keeps the ZDR-unsupported commandcode models.
rm -f "$cloud_runtime"
printf '%s\n' '[pistack]' $'\tversion = 2' $'\tzdr = off' '[pi]' $'\tmodel = store/pi' >"$cloud_store"
fake_pi="$tmpd/fake-pi"
printf '%s\n' '#!/usr/bin/env bash' \
  "printf 'provider model context\\ncommandcode claude-fable-5 1\\ncommandcode claude-sonnet-5 1\\n'" \
  'exit 0' >"$fake_pi"
chmod +x "$fake_pi"
ICHY_PI="$fake_pi" bash "$models" candidates --provider commandcode --host pi >"$tmpd/cand.out" 2>"$tmpd/cand.err"
assert_eq $'claude-fable-5\nclaude-sonnet-5' "$(cat "$tmpd/cand.out")" "candidates pulls the store before reading zdr"
[[ "$(cat "$tmpd/cand.out")" != *cloud-models-conf:* ]] || fail "candidates stdout has no pull notice"
[[ -f "$cloud_runtime" ]] || fail "candidates pulled the store into the runtime file"

# menu models and menu entries mark the stored list, so they pull first too
printf '%s\n' '[pistack]' $'\tversion = 2' '[pi]' $'\tmodel = commandcode/claude-sonnet-5' >"$cloud_store"
rm -f "$cloud_runtime"
ICHY_PI="$fake_pi" bash "$models" menu models --host pi >"$tmpd/models.out" 2>"$tmpd/models.err"
assert_eq $'kind=models\n*1\tsonnet\tcommandcode\n 2\t-\t一覧なし' "$(cat "$tmpd/models.out")" "menu models pulls the store first"
rm -f "$cloud_runtime"
ICHY_PI="$fake_pi" bash "$models" menu entries --name sonnet --host pi >"$tmpd/entries.out" 2>"$tmpd/entries.err"
assert_eq $'kind=entries\n*1\tcommandcode/claude-sonnet-5\t[sonnet-5]' "$(cat "$tmpd/entries.out")" "menu entries pulls the store first"

printf 'cloud-models-conf tests: OK\n'