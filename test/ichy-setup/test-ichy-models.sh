#!/usr/bin/env bash
# ichy-models.sh の契約テスト。ホストごとのモデル一覧1本の v1 書式の読み書き・検証と、
# v0（旧形式）を一覧として読まず移行もせず、読み取り・検証の失敗で設定を失わないことを確認する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
mkdir -p "$tmpd/bin"

# 外側の設定先の上書きを1つも持ち込まない。ICHY_SETUP_CONFIG_DIR は XDG_CONFIG_HOME と
# HOME より優先されるので、残すと利用者の models.conf を読み、書き込みのテストが書き換える。
# 隔離は、最後に外側の設定先を渡して自分を再実行して確かめる。
unset ICHY_SETUP_CONFIG ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME
# Cloud VMs may mount /cursor/stores/user; do not pull/push into temp XDG configs.
export ICHY_CLOUD_MODELS_PULL=0 ICHY_CLOUD_MODELS_PUSH=0
export HOME="$tmpd/home-default"
# 既定ホストは pi に固定する。検出は実行環境（Claude Code / Cursor）に依存するので、
# 検出の確認は env -i で行う。
export ICHY_SETUP_HOST=pi
# 実 pi の一覧を読まない（一覧のフィルタは偽の pi で確かめる）
export ICHY_PI="$tmpd/nope-pi"

fail() {
  echo "test-ichy-models: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg (missing: $needle)"
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" != *"$needle"* ]] || fail "$msg (unexpected: $needle)"
}

assert_eq() { # <expected> <actual> <msg>
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

expect_status() { # <expected> <msg> -- <args...>
  local expected="$1" msg="$2" ec
  shift 2
  set +e
  bash "$S" "$@" >"$tmpd/last.out" 2>"$tmpd/last.err"
  ec=$?
  set -e
  assert_status "$expected" "$ec" "$msg"
}

section_of() { # <file> <exact line>; prints the section that holds the line
  awk -v want="$2" '
    /^\[pi\]/ { s = "pi" }
    /^\[cursor\]/ { s = "cursor" }
    /^\[claude\]/ { s = "claude" }
    $0 == want { print s }
  ' "$1"
}

# --- config path resolution ------------------------------------------------
out="$(XDG_CONFIG_HOME="$tmpd/xdg" bash "$S" path)"
assert_eq "$tmpd/xdg/pistack/models.conf" "$out" "path uses XDG_CONFIG_HOME"
out="$(HOME="$tmpd/home" bash "$S" path)"
assert_eq "$tmpd/home/.config/pistack/models.conf" "$out" "path defaults to ~/.config"
out="$(ICHY_SETUP_CONFIG_DIR="$tmpd/cdir" XDG_CONFIG_HOME="$tmpd/xdg" bash "$S" path)"
assert_eq "$tmpd/cdir/models.conf" "$out" "ICHY_SETUP_CONFIG_DIR wins over XDG_CONFIG_HOME"

export ICHY_SETUP_CONFIG="$tmpd/models.conf"
assert_eq "$tmpd/models.conf" "$(bash "$S" path)" "path honors ICHY_SETUP_CONFIG"

# --- host detection -------------------------------------------------------
out="$(env -i PATH="$PATH" HOME="$HOME" CLAUDECODE=1 bash "$S" host)"
assert_eq "claude" "$out" "CLAUDECODE detects the claude host"
out="$(env -i PATH="$PATH" HOME="$HOME" CLAUDECODE=1 TERM_PROGRAM=cursor bash "$S" host)"
assert_eq "claude" "$out" "CLAUDECODE wins over the Cursor env"
out="$(env -i PATH="$PATH" HOME="$HOME" TERM_PROGRAM=Cursor bash "$S" host)"
assert_eq "cursor" "$out" "TERM_PROGRAM=Cursor detects cursor"
out="$(env -i PATH="$PATH" HOME="$HOME" bash "$S" host)"
assert_eq "pi" "$out" "no host env falls back to pi"
expect_status 2 "an unknown host is refused" host --host nope

# --- missing config: show / get / list behave, nothing is created ----------
out="$(bash "$S" show)"
assert_contains "$out" "status: missing" "show reports a missing config"
assert_contains "$out" "サブエージェントは PdM のモデルを継承する" "show says an empty list inherits the PdM"
expect_status 1 "get pool is unset" get pool
expect_status 1 "list is unset" list
[[ ! -e "$tmpd/models.conf" ]] || fail "read commands do not create the config"

# --- AC-001 / AC-003: set writes one v1 list per host -----------------------
bash "$S" set --pool 'alpha/a-1, cursor/claude-opus-5.5@300k , beta/b-1' >/dev/null
assert_eq '# ichy-setup: model list per host (managed by ichy-models.sh).' "$(sed -n 1p "$tmpd/models.conf")" \
  "set writes the header first"
assert_eq 'version=1' "$(sed -n 2p "$tmpd/models.conf")" "set writes version=1 before the sections"
assert_eq "alpha/a-1,cursor/claude-opus-5.5@300k,beta/b-1" "$(bash "$S" get pool)" \
  "pool roundtrip trims spaces and keeps @ in the model id"
assert_eq "pi" "$(section_of "$tmpd/models.conf" 'pool=alpha/a-1,cursor/claude-opus-5.5@300k,beta/b-1')" \
  "pool lives in the pi section"
bash "$S" set --cursor-pool 'gpt-5-high, composer-2' >/dev/null
bash "$S" set --claude-pool 'claude-opus-5, claude-sonnet-5' >/dev/null
assert_eq "cursor" "$(section_of "$tmpd/models.conf" 'cursor_pool=gpt-5-high,composer-2')" "cursor_pool lives in [cursor]"
assert_eq "claude" "$(section_of "$tmpd/models.conf" 'claude_pool=claude-opus-5,claude-sonnet-5')" "claude_pool lives in [claude]"
assert_eq "gpt-5-high,composer-2" "$(bash "$S" get cursor_pool)" "get cursor_pool"
assert_eq "claude-opus-5,claude-sonnet-5" "$(bash "$S" get claude_pool)" "get claude_pool"
# list follows the selected host
assert_eq "alpha/a-1,cursor/claude-opus-5.5@300k,beta/b-1" "$(bash "$S" list)" "list on pi prints pool"
assert_eq "gpt-5-high,composer-2" "$(bash "$S" list --host cursor)" "list on cursor prints cursor_pool"
assert_eq "claude-opus-5,claude-sonnet-5" "$(ICHY_SETUP_HOST=claude bash "$S" list)" "list on claude prints claude_pool"
# duplicates are dropped, the first stays
bash "$S" set --pool 'alpha/a-1, beta/b-1, alpha/a-1' >/dev/null
assert_eq "alpha/a-1,beta/b-1" "$(bash "$S" get pool)" "set drops exact duplicates"
# the same model id from two providers is two entries
bash "$S" set --pool 'alpha/opus, beta/opus' >/dev/null
assert_eq "alpha/opus,beta/opus" "$(bash "$S" get pool)" "one model id from two providers stays twice"
# ~ ids from pi --list-models are storable
bash "$S" set --pool 'openrouter/~z-ai/glm-flash-latest' >/dev/null
assert_eq 'openrouter/~z-ai/glm-flash-latest' "$(bash "$S" get pool)" "a ~ entry round-trips"
# invalid lists are refused and leave the file unchanged
before="$(cksum <"$tmpd/models.conf")"
for bad in 'm1' 'alpha/m1,' ',alpha/m1' 'alpha/m1,,beta/m2' 'inherit' '/m1' 'alpha/' 'alpha/m 1' '-x/y'; do
  expect_status 2 "invalid pool is refused: $bad" set --pool "$bad"
done
for bad in 'inherit' 'a,,b' 'a b' '-x'; do
  expect_status 2 "invalid slug list is refused: $bad" set --cursor-pool "$bad"
  expect_status 2 "invalid claude list is refused: $bad" set --claude-pool "$bad"
done
assert_eq "$before" "$(cksum <"$tmpd/models.conf")" "refused lists do not change the file"
# roles and retired flags are refused
for args in "set implementer --pool a/b" "set --provider p" "set --model m" "set --thinking high" \
  "set --effort high" "set --cursor-model s" "set --claude-model s" "set --fallback a/b" \
  "set --strength-min same" "set --strength-max same" "set --inherit" "set" \
  "get implementer pool" "get implementer model" "get model" "get fallback" "get strength_min" \
  "unset reviewer" "launch implementer"; do
  # shellcheck disable=SC2086
  expect_status 2 "refused: $args" $args
done
assert_eq "$before" "$(cksum <"$tmpd/models.conf")" "refused commands do not change the file"
# empty values delete the key
bash "$S" set --claude-pool "" >/dev/null
expect_status 1 "an empty claude list deletes the key" get claude_pool
assert_not_contains "$(cat "$tmpd/models.conf")" "claude_pool=" "the claude_pool key is gone"
# unset clears only the selected host's list
bash "$S" unset --host cursor >/dev/null
expect_status 1 "unset on cursor clears cursor_pool" get cursor_pool
assert_eq 'openrouter/~z-ai/glm-flash-latest' "$(bash "$S" get pool)" "unset on cursor keeps pool"

# comments, version=1 and unknown keys survive a v1 write
printf '# note\nversion=1\n[pi]\n# keep\nother=1\npool=a/b\n[cursor]\ncursor_pool=s1\n' >"$tmpd/keep.conf"
ICHY_SETUP_CONFIG="$tmpd/keep.conf" bash "$S" set --pool 'c/d' >/dev/null
assert_contains "$(cat "$tmpd/keep.conf")" "# note" "a write keeps comments"
assert_contains "$(cat "$tmpd/keep.conf")" "version=1" "a write keeps version=1"
assert_contains "$(cat "$tmpd/keep.conf")" "other=1" "a write keeps unrelated keys"
assert_contains "$(cat "$tmpd/keep.conf")" "# keep" "a write keeps section comments"
assert_eq "c/d" "$(ICHY_SETUP_CONFIG="$tmpd/keep.conf" bash "$S" get pool)" "the new pool wins"
assert_eq "s1" "$(ICHY_SETUP_CONFIG="$tmpd/keep.conf" bash "$S" get cursor_pool)" "the other list stays"

# headerless keys land in the section that owns them (v1)
printf 'version=1\npool=a/b\ncursor_pool=s1\nclaude_pool=c1\n' >"$tmpd/flat.conf"
assert_eq "a/b" "$(ICHY_SETUP_CONFIG="$tmpd/flat.conf" bash "$S" get pool)" "a headerless pool is [pi]"
assert_eq "s1" "$(ICHY_SETUP_CONFIG="$tmpd/flat.conf" bash "$S" get cursor_pool)" "a headerless cursor_pool is [cursor]"
assert_eq "c1" "$(ICHY_SETUP_CONFIG="$tmpd/flat.conf" bash "$S" get claude_pool)" "a headerless claude_pool is [claude]"

# --- validate ---------------------------------------------------------------
printf 'version=1\n[pi]\npool=a/b\n[cursor]\ncursor_pool=s1,s2\n' >"$tmpd/ok.conf"
assert_contains "$(ICHY_SETUP_CONFIG="$tmpd/ok.conf" bash "$S" validate)" "ok:" "validate accepts valid lists"
printf 'version=1\n[pi]\npool=$(id)\n' >"$tmpd/bad.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad.conf" bash "$S" validate >/dev/null 2>"$tmpd/bad.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects a hand-edited invalid pool"
assert_contains "$(cat "$tmpd/bad.err")" "invalid pool" "validate names the field"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad.conf" bash "$S" get pool >"$tmpd/bad.out" 2>/dev/null
ec=$?
set -e
assert_status 2 "$ec" "get refuses an invalid stored pool"
assert_not_contains "$(cat "$tmpd/bad.out")" '$(id)' "get does not print the invalid value"

# --- AC-003: get pool drops entries pi does not list ----------------------
cat >"$tmpd/bin/pi-list" <<'FAKE'
#!/usr/bin/env bash
[[ -n "${PI_LIST_CALLS:-}" ]] && printf 'x\n' >>"$PI_LIST_CALLS"
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context max-out thinking images\n'
  printf 'cursor claude-opus-5.5@300k 300K 64K yes yes\n'
  printf 'beta beta-model 1M 1K yes no\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/bin/pi-list"
cat >"$tmpd/bin/pi-fail" <<'FAKE'
#!/usr/bin/env bash
exit 1
FAKE
chmod +x "$tmpd/bin/pi-fail"
cat >"$tmpd/bin/pi-header" <<'FAKE'
#!/usr/bin/env bash
printf 'provider model context max-out thinking images\n'
FAKE
chmod +x "$tmpd/bin/pi-header"
pf="$tmpd/filter.conf"
printf 'version=1\n[pi]\npool=alpha/gone,cursor/claude-opus-5.5@300k,beta/beta-model\n' >"$pf"
: >"$tmpd/calls"
assert_eq "cursor/claude-opus-5.5@300k,beta/beta-model" \
  "$(PI_LIST_CALLS="$tmpd/calls" ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get pool)" \
  "get pool drops unlisted entries and keeps the order"
assert_eq "1" "$(wc -l <"$tmpd/calls" | tr -d ' ')" "get pool reads the model list once"
assert_eq "cursor/claude-opus-5.5@300k,beta/beta-model" \
  "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" list)" "list drops unlisted entries too"
assert_contains "$(cat "$pf")" "pool=alpha/gone,cursor/claude-opus-5.5@300k,beta/beta-model" "reading does not rewrite the stored list"
assert_eq "alpha/gone,cursor/claude-opus-5.5@300k,beta/beta-model" \
  "$(ICHY_PI="$tmpd/bin/pi-fail" ICHY_SETUP_CONFIG="$pf" bash "$S" get pool)" "a failing list keeps the stored pool"
assert_eq "alpha/gone,cursor/claude-opus-5.5@300k,beta/beta-model" \
  "$(ICHY_SETUP_CONFIG="$pf" bash "$S" get pool)" "without pi the stored pool is used as is"
set +e
ICHY_PI="$tmpd/bin/pi-header" ICHY_SETUP_CONFIG="$pf" bash "$S" get pool >/dev/null 2>&1
ec=$?
set -e
assert_status 1 "$ec" "a pool with no listed entry reads as unset"

# --check looks up every pool entry
ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$tmpd/check.conf" bash "$S" set --pool 'beta/beta-model' --check >/dev/null ||
  fail "--check accepts a listed entry"
set +e
ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$tmpd/check.conf" bash "$S" set --pool 'beta/beta-model,alpha/gone' --check >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "--check refuses an unlisted entry"
assert_eq "beta/beta-model" "$(ICHY_SETUP_CONFIG="$tmpd/check.conf" bash "$S" get pool)" "a refused --check writes nothing"
set +e
ICHY_SETUP_CONFIG="$tmpd/check.conf" bash "$S" set --pool 'beta/beta-model' --check >/dev/null 2>&1
ec=$?
set -e
assert_status 3 "$ec" "--check without pi exits 3"

# --- AC-004: range is fixed per role ----------------------------------------
# range reads no stored value: a retired strength key changes nothing, and
# range leaves the file as it is.
printf 'version=1\n[pi]\nreviewer_strength_min=weaker\npool=a/b\n' >"$tmpd/range-only.conf"
sum_range="$(cksum <"$tmpd/range-only.conf")"
out="$(ICHY_SETUP_CONFIG="$tmpd/range-only.conf" bash "$S" range reviewer 2>/dev/null)"
assert_contains "$out" "min=same" "range ignores the retired strength key"
assert_not_contains "$out" "origin=" "range alone has no origin line"
assert_eq "$sum_range" "$(cksum <"$tmpd/range-only.conf")" "range leaves the retired key in the file"
for role in reviewer techlead; do
  out="$(bash "$S" range "$role")"
  assert_contains "$out" "min=same" "$role min is same"
  assert_contains "$out" "max=stronger" "$role max is stronger"
done
for role in implementer staff; do
  out="$(bash "$S" range "$role")"
  assert_contains "$out" "min=weaker" "$role min is weaker"
  assert_contains "$out" "max=same" "$role max is same"
done
assert_not_contains "$(bash "$S" range reviewer)" "origin=" "range has no origin line"
expect_status 2 "range pdm is refused" range pdm
expect_status 2 "range needs a role" range

# --- AC-002: v0 is ignored; no migration and no old-line preservation --------
# A v0 file has no version=1 before the sections. Reads never rewrite it,
# warn once, and return no list. validate reports v0 and exits 2. set replaces
# the whole file with a fresh v1 holding only the requested list; unset leaves
# it alone. Old split files are ignored completely.
ro="$tmpd/readonly"
mkdir -p "$ro/bin"
cat >"$ro/bin/mv" <<STUB
#!/usr/bin/env bash
: >"$ro/mv-called"
exec $(command -v mv) "\$@"
STUB
chmod +x "$ro/bin/mv"
printf '# old\n[pi]\nimplementer_pool=r/one\nimplementer_pool=r/two\npdm_model=first\npdm_model=last\nreviewer_provider=r\nreviewer_model=two\npool=p/old\n[cursor]\nreviewer_cursor_model=old-slug\npool=should/not-join\n[claude]\nstaff_claude_pool=old-c\n' >"$ro/role.conf"
sum_ro="$(cksum <"$ro/role.conf")"
touch -d '2001-01-01' "$ro/role.conf"
for args in "path" "show" "list" "get pool" "get cursor_pool" "get claude_pool" "validate" \
  "list --host cursor" "list --host claude"; do
  # shellcheck disable=SC2086
  PATH="$ro/bin:$PATH" ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" $args >/dev/null 2>&1 || true
done
[[ ! -e "$ro/mv-called" ]] || fail "a read command replaced a v0 config"
assert_eq "$sum_ro" "$(cksum <"$ro/role.conf")" "reads leave a v0 file as it is"
assert_eq "2001-01-01" "$(date -r "$ro/role.conf" +%F)" "reads do not touch a v0 file"
# path prints the path only and reads no config, so it prints no warning
ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" path >/dev/null 2>"$ro/p.err"
assert_eq "0" "$(wc -c <"$ro/p.err" | tr -d ' ')" "path prints no warning"
# list/get return no list and print the v0 warning once
for args in "list" "get pool" "get cursor_pool" "get claude_pool"; do
  set +e
  # shellcheck disable=SC2086
  ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" $args >"$ro/c.out" 2>"$ro/c.err"
  ec=$?
  set -e
  assert_status 1 "$ec" "v0 gives no list: $args"
  assert_eq "" "$(cat "$ro/c.out")" "v0 prints no list value: $args"
  assert_contains "$(cat "$ro/c.err")" "old format v0; it is not read (rebuild the list with ichy-setup)" "v0 read warns: $args"
  assert_eq "1" "$(grep -c 'old format v0' "$ro/c.err" | tr -d ' ')" "v0 warning is printed once: $args"
  assert_not_contains "$(cat "$ro/c.err")" "migrate" "the v0 warning names no migrate: $args"
done
ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" show >"$ro/s.out" 2>"$ro/s.err"
assert_contains "$(cat "$ro/s.out")" "status: unsupported format v0" "show marks v0 unsupported"
assert_not_contains "$(cat "$ro/s.out")" "p/old" "show does not print a v0 pool"
assert_not_contains "$(cat "$ro/s.out")" "old-slug" "show does not use old keys"
assert_contains "$(cat "$ro/s.err")" "old format v0" "show warns about v0"
assert_eq "1" "$(grep -c 'old format v0' "$ro/s.err" | tr -d ' ')" "show prints the v0 warning once"
# range reads no config: no warning, a fixed range, and the file stays as it is
set +e
ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" range reviewer >"$ro/r.out" 2>"$ro/r.err"
ec=$?
set -e
assert_status 0 "$ec" "range exits 0 with a v0 file"
assert_contains "$(cat "$ro/r.out")" "min=same" "range prints the fixed min"
assert_contains "$(cat "$ro/r.out")" "max=stronger" "range prints the fixed max"
assert_eq "0" "$(wc -c <"$ro/r.err" | tr -d ' ')" "range prints nothing on stderr"
assert_eq "$sum_ro" "$(cksum <"$ro/role.conf")" "range leaves a v0 file as it is"
# validate reports v0 and fails
set +e
ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" validate >"$ro/v.out" 2>"$ro/v.err"
ec=$?
set -e
assert_status 2 "$ec" "validate fails on v0"
assert_contains "$(cat "$ro/v.err")" "unsupported format v0 (not read; rebuild the list with ichy-setup): $ro/role.conf" \
  "validate names v0 and the path"
assert_not_contains "$(cat "$ro/v.err")" "implementer_pool" "validate does not inventory v0 keys"
assert_not_contains "$(cat "$ro/v.out")" "ok:" "validate does not say ok for v0"
# set replaces v0 with a fresh v1 holding only the requested list
cp "$ro/role.conf" "$ro/set.conf"
ICHY_SETUP_CONFIG="$ro/set.conf" bash "$S" set --pool p/new >"$ro/set.out" 2>"$ro/set.err"
assert_eq 'version=1' "$(sed -n 2p "$ro/set.conf")" "set on v0 writes version=1"
assert_contains "$(cat "$ro/set.conf")" "pool=p/new" "set on v0 writes the requested list"
for gone in implementer_pool pdm_model reviewer_provider reviewer_model 'pool=p/old' 'should/not-join' staff_claude_pool; do
  assert_not_contains "$(cat "$ro/set.conf")" "$gone" "set on v0 discards old content: $gone"
done
assert_contains "$(cat "$ro/set.err")" "old format v0" "set on v0 warns"
assert_eq "p/new" "$(ICHY_SETUP_CONFIG="$ro/set.conf" bash "$S" get pool)" "set on v0 produces a readable v1"
# unset leaves a v0 file untouched
cp "$ro/role.conf" "$ro/unset.conf"
out="$(ICHY_SETUP_CONFIG="$ro/unset.conf" bash "$S" unset 2>"$ro/unset.err")"
assert_eq "no settings: $ro/unset.conf" "$out" "unset on v0 reports no settings"
assert_eq "$sum_ro" "$(cksum <"$ro/unset.conf")" "unset leaves a v0 file byte for byte"
assert_contains "$(cat "$ro/unset.err")" "old format v0" "unset on v0 warns"
# an unsupported/future version: reads warn and see no list, validate fails, writes refuse
printf 'version=2\n[pi]\npool=future/list\n' >"$ro/future.conf"
sum_future="$(cksum <"$ro/future.conf")"
set +e
ICHY_SETUP_CONFIG="$ro/future.conf" bash "$S" get pool >"$ro/f.out" 2>"$ro/f.err"
ec=$?
set -e
assert_status 1 "$ec" "an unsupported version gives no list"
assert_contains "$(cat "$ro/f.err")" "unsupported format version 2; it is not read (rebuild the list with ichy-setup)" \
  "an unsupported version warns"
set +e
ICHY_SETUP_CONFIG="$ro/future.conf" bash "$S" validate >"$ro/fv.out" 2>"$ro/fv.err"
ec=$?
set -e
assert_status 2 "$ec" "validate fails on an unsupported version"
assert_contains "$(cat "$ro/fv.err")" "unsupported format version 2" "validate names the unsupported version"
assert_not_contains "$(cat "$ro/fv.out")" "ok:" "validate does not say ok for an unsupported version"
set +e
ICHY_SETUP_CONFIG="$ro/future.conf" bash "$S" set --pool p/new >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "set refuses an unsupported version"
set +e
ICHY_SETUP_CONFIG="$ro/future.conf" bash "$S" unset >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "unset refuses an unsupported version"
assert_eq "$sum_future" "$(cksum <"$ro/future.conf")" "an unsupported version is not changed by writes"
# a v1 file with old keys ignores them (does not read them as a list)
printf 'version=1\n[pi]\nimplementer_fallback=old/a\npdm_model=old\npool=p/kept\n' >"$ro/v1old.conf"
assert_eq "p/kept" "$(ICHY_SETUP_CONFIG="$ro/v1old.conf" bash "$S" get pool 2>/dev/null)" "v1 reads only the list key"
# a v1 file without old keys prints no format warning
ICHY_SETUP_CONFIG="$tmpd/ok-noroles.conf" bash "$S" set --pool a/b >/dev/null
ICHY_SETUP_CONFIG="$tmpd/ok-noroles.conf" bash "$S" get pool >/dev/null 2>"$ro/n.err"
assert_eq "" "$(cat "$ro/n.err")" "a v1 file prints no format warning"
# migrate stays retired and changes nothing
set +e
ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" migrate >"$ro/mig.out" 2>"$ro/mig.err"
ec=$?
set -e
assert_status 2 "$ec" "migrate is retired (exit 2)"
assert_contains "$(cat "$ro/mig.err")" "migrate is retired" "migrate says it is retired"
assert_contains "$(cat "$ro/mig.err")" "rebuild the list with ichy-setup" "migrate points to ichy-setup"
assert_eq "" "$(cat "$ro/mig.out")" "migrate prints nothing on stdout"
assert_eq "$sum_ro" "$(cksum <"$ro/role.conf")" "migrate leaves the v0 file byte for byte"
# old split files are ignored completely: no read, write, delete, warning or report
mig="$tmpd/mig"
mkdir -p "$mig/pistack" "$mig/bin"
printf 'reviewer_provider=mp\nreviewer_model=mm\npool=split/pi\n' >"$mig/pistack/models-pi.conf"
printf 'reviewer_cursor_model=mig-slug\ncursor_pool=split-slug\n' >"$mig/pistack/models-cursor.conf"
printf 'version=1\n[pi]\npool=keep/me\n' >"$mig/pistack/models.conf"
cat >"$mig/bin/mv" <<STUB
#!/usr/bin/env bash
: >"$mig/mv-called"
exec $(command -v mv) "\$@"
STUB
cat >"$mig/bin/rm" <<STUB
#!/usr/bin/env bash
for a in "\$@"; do
  case "\$a" in */models-pi.conf | */models-cursor.conf) : >"$mig/rm-split" ;; esac
done
exec $(command -v rm) "\$@"
STUB
chmod +x "$mig/bin/mv" "$mig/bin/rm"
mig_env() { # <args...>
  PATH="$mig/bin:$PATH" env -u ICHY_SETUP_CONFIG -u ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME="$mig" bash "$S" "$@"
}
sum_split="$(cd "$mig/pistack" && cat models-pi.conf models-cursor.conf | cksum)"
set +e
mig_env list --host cursor >"$mig/out" 2>"$mig/err"
ec=$?
set -e
assert_status 1 "$ec" "a split cursor file adds no cursor list"
assert_eq "0" "$(wc -c <"$mig/err" | tr -d ' ')" "split files produce no warning"
assert_eq "keep/me" "$(mig_env get pool 2>/dev/null)" "a read uses models.conf only"
mig_env set --pool new/choice --cursor-pool new-slug >/dev/null 2>"$mig/set.err"
[[ ! -e "$mig/rm-split" ]] || fail "set deletes no split file"
[[ -e "$mig/pistack/models-pi.conf" && -e "$mig/pistack/models-cursor.conf" ]] || fail "set keeps the split files"
assert_eq "$sum_split" "$(cd "$mig/pistack" && cat models-pi.conf models-cursor.conf | cksum)" \
  "set leaves the split files byte for byte"
assert_eq "new/choice" "$(mig_env get pool 2>/dev/null)" "set next to split files writes the requested list"
mig_env validate >"$mig/v.out" 2>"$mig/v.err"
assert_contains "$(cat "$mig/v.out")" "ok:" "validate ignores split files beside a valid v1 config"
assert_not_contains "$(cat "$mig/v.err")" "models-pi.conf" "validate does not report split files"
assert_eq "$sum_split" "$(cd "$mig/pistack" && cat models-pi.conf models-cursor.conf | cksum)" \
  "validate leaves the split files byte for byte"

# a config path that is not a regular file: set refuses before writing
dc="$tmpd/dirconf"
mkdir -p "$dc/as-dir.conf"
set +e
ICHY_SETUP_CONFIG="$dc/as-dir.conf" bash "$S" set --pool new/choice >"$dc/out" 2>"$dc/err"
ec=$?
set -e
assert_status 2 "$ec" "set to a directory exits 2"
assert_not_contains "$(cat "$dc/out")" "updated:" "set to a directory reports no update"
[[ -z "$(ls -A "$dc/as-dir.conf")" ]] || fail "set to a directory writes nothing into it"
leftover="$(find "$dc" -name '.models.conf.*' | head -n 1)"
[[ -z "$leftover" ]] || fail "a refused write leaves no temporary file: $leftover"

# a relative config name with = is a file name, never an awk assignment
eqd="$tmpd/eqname"
mkdir -p "$eqd"
printf 'version=1\n[pi]\n# note\nother=1\npool=keep/me\n[cursor]\ncursor_pool=slug-a\n' >"$eqd/config=test"
sum_eq="$(cksum <"$eqd/config=test")"
for args in "path" "show" "list" "get pool" "validate"; do
  # shellcheck disable=SC2086
  (cd "$eqd" && ICHY_SETUP_CONFIG="config=test" bash "$S" $args >/dev/null 2>&1 </dev/null) || true
done
assert_eq "$sum_eq" "$(cksum <"$eqd/config=test")" "reads leave a config named with = as it is"
assert_eq "keep/me" "$(cd "$eqd" && ICHY_SETUP_CONFIG="config=test" bash "$S" list 2>/dev/null </dev/null)" \
  "list reads a config named with ="
(cd "$eqd" && ICHY_SETUP_CONFIG="config=test" bash "$S" set --claude-pool opus >/dev/null 2>&1 </dev/null)
assert_eq "keep/me" "$(cd "$eqd" && ICHY_SETUP_CONFIG="config=test" bash "$S" list 2>/dev/null </dev/null)" \
  "set on a config named with = keeps the pi list"
assert_eq "slug-a" "$(cd "$eqd" && ICHY_SETUP_CONFIG="config=test" bash "$S" list --host cursor 2>/dev/null </dev/null)" \
  "set on a config named with = keeps the cursor list"
assert_contains "$(cat "$eqd/config=test")" "other=1" "set on a config named with = keeps unrelated lines"

# --- AC-009: read failures never lose or falsely validate the config -------
# validate accepts a missing config and reports no config
out="$(ICHY_SETUP_CONFIG="$tmpd/no-such.conf" bash "$S" validate)"
assert_eq "no config: $tmpd/no-such.conf" "$out" "validate accepts a missing config"
# a config that cannot be read is never replaced and never validated
if [[ "$(id -u)" -ne 0 ]]; then
  ur="$tmpd/unreadable"
  mkdir -p "$ur"
  printf 'version=1\n[pi]\npool=keep/me\n' >"$ur/m.conf"
  sum_ur="$(cksum <"$ur/m.conf")"
  chmod 000 "$ur/m.conf"
  set +e
  ICHY_SETUP_CONFIG="$ur/m.conf" bash "$S" set --pool new/choice >"$ur/out" 2>"$ur/err" </dev/null
  ec=$?
  set -e
  assert_status 2 "$ec" "set on an unreadable config exits 2"
  assert_contains "$(cat "$ur/err")" "nothing was written" "set on an unreadable config says nothing was written"
  assert_not_contains "$(cat "$ur/out")" "updated:" "set on an unreadable config reports no update"
  set +e
  ICHY_SETUP_CONFIG="$ur/m.conf" bash "$S" unset >"$ur/u.out" 2>"$ur/u.err" </dev/null
  ec=$?
  set -e
  assert_status 2 "$ec" "unset on an unreadable config exits 2"
  assert_contains "$(cat "$ur/u.err")" "nothing was written" "unset on an unreadable config says nothing was written"
  assert_not_contains "$(cat "$ur/u.out")" "cleared" "unset on an unreadable config reports no clear"
  for args in "show" "list" "get pool"; do
    set +e
    # shellcheck disable=SC2086
    ICHY_SETUP_CONFIG="$ur/m.conf" bash "$S" $args >"$ur/o.out" 2>"$ur/o.err" </dev/null
    ec=$?
    set -e
    assert_status 2 "$ec" "an unreadable config fails $args"
    assert_eq "" "$(cat "$ur/o.out")" "$args prints nothing for an unreadable config"
  done
  set +e
  ICHY_SETUP_CONFIG="$ur/m.conf" bash "$S" validate >"$ur/v.out" 2>"$ur/v.err" </dev/null
  ec=$?
  set -e
  assert_status 2 "$ec" "validate on an unreadable config exits 2"
  assert_contains "$(cat "$ur/v.err")" "$ur/m.conf" "validate names the unreadable path"
  assert_not_contains "$(cat "$ur/v.out")" "ok:" "validate does not say ok for an unreadable config"
  leftover="$(find "$ur" -maxdepth 1 -name '.models.conf.*' | head -n 1)"
  [[ -z "$leftover" ]] || fail "a refused write leaves no temporary file: $leftover"
  chmod 600 "$ur/m.conf"
  assert_eq "$sum_ur" "$(cksum <"$ur/m.conf")" "unreadable checks leave the config byte for byte"
  out="$(ICHY_SETUP_CONFIG="$ur/m.conf" bash "$S" validate 2>/dev/null </dev/null || true)"
  assert_contains "$out" "ok:" "validate after chmod accepts the config"
fi

# R-001: a read error in the middle of the file (after an empty line or a
# non-empty line) is not EOF. A stub cat prints a prefix and fails; set/unset
# must not call mv, must leave the file byte for byte, leave no temp file and
# print no success line. validate and read commands must exit 2.
rf="$tmpd/readfail"
mkdir -p "$rf/bin"
real_cat="$(command -v cat)"
real_mv="$(command -v mv)"
cat >"$rf/bin/cat" <<STUB
#!/usr/bin/env bash
target=""
for a in "\$@"; do target="\$a"; done
if [[ -n "\${FAIL_READ_FILE:-}" && "\$target" == "\$FAIL_READ_FILE" ]]; then
  "$real_cat" "\${FAIL_READ_PREFIX:-/dev/null}"
  exit 1
fi
exec "$real_cat" "\$@"
STUB
cat >"$rf/bin/mv" <<STUB
#!/usr/bin/env bash
: >"\$MV_CALLED"
exec "$real_mv" "\$@"
STUB
chmod +x "$rf/bin/cat" "$rf/bin/mv"
for shape in blank nonblank; do
  cfg="$rf/$shape.conf"
  prefix="$rf/$shape.prefix"
  if [[ "$shape" == blank ]]; then
    printf 'version=1\n[pi]\n\npool=keep/me\nimplementer_pool=old/model\n' >"$cfg"
    printf 'version=1\n[pi]\n\npool=keep/me\n' >"$prefix"
  else
    printf 'version=1\n[pi]\npool=keep/me\nimplementer_pool=old/model\n' >"$cfg"
    printf 'version=1\n[pi]\npool=keep/me\n' >"$prefix"
  fi
  sum_cfg="$(cksum <"$cfg")"
  for action in set unset; do
    rm -f "$rf/mv-called"
    set +e
    if [[ "$action" == set ]]; then
      PATH="$rf/bin:$PATH" FAIL_READ_FILE="$cfg" FAIL_READ_PREFIX="$prefix" MV_CALLED="$rf/mv-called" \
        ICHY_SETUP_CONFIG="$cfg" bash "$S" set --claude-pool opus >"$rf/o.out" 2>"$rf/o.err" </dev/null
    else
      PATH="$rf/bin:$PATH" FAIL_READ_FILE="$cfg" FAIL_READ_PREFIX="$prefix" MV_CALLED="$rf/mv-called" \
        ICHY_SETUP_CONFIG="$cfg" bash "$S" unset >"$rf/o.out" 2>"$rf/o.err" </dev/null
    fi
    ec=$?
    set -e
    assert_status 2 "$ec" "a mid-read error fails $action ($shape)"
    assert_contains "$(cat "$rf/o.err")" "nothing was written" "$action reports nothing was written ($shape)"
    assert_not_contains "$(cat "$rf/o.out")" "updated:" "$action prints no update ($shape)"
    assert_not_contains "$(cat "$rf/o.out")" "cleared" "$action prints no clear ($shape)"
    [[ ! -e "$rf/mv-called" ]] || fail "$action called mv after a mid-read error ($shape)"
    assert_eq "$sum_cfg" "$(cksum <"$cfg")" "$action leaves the config unchanged ($shape)"
    leftover="$(find "$rf" -maxdepth 1 -name '.models.conf.*' | head -n 1)"
    [[ -z "$leftover" ]] || fail "$action leaves no temporary file ($shape): $leftover"
  done
  set +e
  PATH="$rf/bin:$PATH" FAIL_READ_FILE="$cfg" FAIL_READ_PREFIX="$prefix" \
    ICHY_SETUP_CONFIG="$cfg" bash "$S" validate >"$rf/v.out" 2>"$rf/v.err" </dev/null
  ec=$?
  set -e
  assert_status 2 "$ec" "validate fails on a mid-read error ($shape)"
  assert_contains "$(cat "$rf/v.err")" "$cfg" "validate names the path on a mid-read error ($shape)"
  assert_not_contains "$(cat "$rf/v.out")" "ok:" "validate prints no ok on a mid-read error ($shape)"
  assert_eq "$sum_cfg" "$(cksum <"$cfg")" "validate leaves the config unchanged ($shape)"
  for args in "show" "list" "get pool"; do
    set +e
    # shellcheck disable=SC2086
    PATH="$rf/bin:$PATH" FAIL_READ_FILE="$cfg" FAIL_READ_PREFIX="$prefix" \
      ICHY_SETUP_CONFIG="$cfg" bash "$S" $args >"$rf/r.out" 2>"$rf/r.err" </dev/null
    ec=$?
    set -e
    assert_status 2 "$ec" "a mid-read error fails $args ($shape)"
    assert_eq "" "$(cat "$rf/r.out")" "$args prints nothing on a mid-read error ($shape)"
  done
done

# trimmed entries around commas
printf 'version=1\n[cursor]\ncursor_pool=claude-haiku, claude-sonnet ,gpt-5\n[claude]\nclaude_pool= opus , sonnet\n[pi]\npool=a/b , c/d\n' >"$tmpd/spaced.conf"
assert_eq "claude-haiku,claude-sonnet,gpt-5" "$(ICHY_SETUP_CONFIG="$tmpd/spaced.conf" bash "$S" get cursor_pool)" "get trims a spaced cursor list"
assert_eq "claude-haiku,claude-sonnet,gpt-5" "$(ICHY_SETUP_CONFIG="$tmpd/spaced.conf" bash "$S" list --host cursor)" "list trims a spaced cursor list"
assert_eq "opus,sonnet" "$(ICHY_SETUP_CONFIG="$tmpd/spaced.conf" bash "$S" get claude_pool)" "get trims a spaced claude list"
assert_eq "a/b,c/d" "$(ICHY_SETUP_CONFIG="$tmpd/spaced.conf" bash "$S" get pool)" "get trims a spaced pool without pi"

# --- show -----------------------------------------------------------------
printf 'version=1\n[pi]\npool=a/b,c/d\n[cursor]\ncursor_pool=s1\n' >"$tmpd/show.conf"
out="$(ICHY_SETUP_CONFIG="$tmpd/show.conf" bash "$S" show)"
assert_contains "$out" "[pi] pool（このホストで使う一覧）" "show marks the pi list as used on pi"
assert_contains "$out" "  1. a/b" "show numbers the entries"
assert_contains "$out" "  2. c/d" "show keeps the order"
assert_contains "$out" "[cursor] cursor_pool（このホストでは使わない）" "show marks other hosts unused"
assert_contains "$out" "reviewer     same..stronger" "show prints the fixed range"
assert_not_contains "$out" "fallback" "show has no fallback"
out="$(ICHY_SETUP_CONFIG="$tmpd/show.conf" ICHY_SETUP_HOST=claude bash "$S" show)"
assert_contains "$out" "[claude] claude_pool（このホストで使う一覧）" "claude show marks the claude list as used"

# --- set replaces the file once: several lists land together or not at all --
# A stub mv fails on its call number FAIL_AT and passes the others on.
at="$tmpd/atomic"
mkdir -p "$at/bin"
cat >"$at/bin/mv" <<STUB
#!/usr/bin/env bash
n=\$(( \$(cat "$at/count" 2>/dev/null || echo 0) + 1 ))
printf '%s\n' "\$n" >"$at/count"
[[ "\$n" -ne "\${FAIL_AT:-0}" ]] || exit 1
exec $(command -v mv) "\$@"
STUB
chmod +x "$at/bin/mv"
printf 'version=1\n[pi]\npool=old/a\n[cursor]\ncursor_pool=old-b\n[claude]\nclaude_pool=old-c\n' >"$at/m.conf"
# the second mv fails: a set of two lists makes only one, so both land
rm -f "$at/count"
FAIL_AT=2 PATH="$at/bin:$PATH" ICHY_SETUP_CONFIG="$at/m.conf" bash "$S" set --pool new/a --cursor-pool new-b >/dev/null 2>&1 ||
  fail "a set of two lists needs one replacement"
assert_eq "new/a" "$(ICHY_SETUP_CONFIG="$at/m.conf" bash "$S" get pool)" "the pi list lands with the others"
assert_eq "new-b" "$(ICHY_SETUP_CONFIG="$at/m.conf" bash "$S" get cursor_pool)" "the cursor list lands with the others"
assert_eq "1" "$(cat "$at/count")" "set replaces the file once"
# the only mv fails: nothing lands, and set says so
sum_at="$(cksum <"$at/m.conf")"
rm -f "$at/count"
set +e
FAIL_AT=1 PATH="$at/bin:$PATH" ICHY_SETUP_CONFIG="$at/m.conf" bash "$S" set --pool next/a --cursor-pool next-b --claude-pool next-c >"$at/out" 2>"$at/err"
ec=$?
set -e
[[ "$ec" -ne 0 ]] || fail "a failed replacement fails set"
assert_eq "$sum_at" "$(cksum <"$at/m.conf")" "a failed replacement keeps every old list"
assert_contains "$(cat "$at/err")" "nothing was written" "set reports that nothing was written"
assert_not_contains "$(cat "$at/out")" "updated:" "set does not report an update"
leftover="$(find "$at" -maxdepth 1 -name '.models.conf.*' | head -n 1)"
[[ -z "$leftover" ]] || fail "a failed set leaves no temporary file: $leftover"
# the first set of a missing config: the only mv fails, the config stays absent
rm -f "$at/count"
set +e
FAIL_AT=1 PATH="$at/bin:$PATH" ICHY_SETUP_CONFIG="$at/new.conf" bash "$S" set --pool new/choice >"$at/out" 2>"$at/err"
ec=$?
set -e
assert_status 2 "$ec" "a failed first set exits 2"
[[ ! -e "$at/new.conf" ]] || fail "a failed first set leaves no config"
assert_contains "$(cat "$at/err")" "nothing was written" "a failed first set reports that nothing was written"
assert_not_contains "$(cat "$at/out")" "updated:" "a failed first set does not report an update"
assert_contains "$(ICHY_SETUP_CONFIG="$at/new.conf" bash "$S" show)" "status: missing" "show still reports a missing config"
leftover="$(find "$at" -maxdepth 1 -name '.models.conf.*' | head -n 1)"
[[ -z "$leftover" ]] || fail "a failed first set leaves no temporary file: $leftover"
ICHY_SETUP_CONFIG="$at/new.conf" bash "$S" set --pool new/choice >/dev/null
assert_contains "$(cat "$at/new.conf")" "# ichy-setup: model list per host" "a first set writes the header"
assert_eq 'version=1' "$(sed -n 2p "$at/new.conf")" "a first set writes version=1"
assert_eq "new/choice" "$(ICHY_SETUP_CONFIG="$at/new.conf" bash "$S" get pool)" "a first set writes the list"

# --- no lock files: writes take no lock, and an old leftover lock is ignored ---
lk="$tmpd/nolock"
mkdir -p "$lk"
printf 'version=1\n[pi]\nother=ok\npool=keep/me\n' >"$lk/m.conf"
mkdir "$lk/m.conf.lock.d"
ICHY_SETUP_CONFIG="$lk/m.conf" bash "$S" set --pool new/selected >/dev/null 2>&1 ||
  fail "a leftover lock directory does not block set"
assert_eq "new/selected" "$(ICHY_SETUP_CONFIG="$lk/m.conf" bash "$S" get pool 2>/dev/null)" "set writes the list next to a leftover lock"
assert_contains "$(cat "$lk/m.conf")" "other=ok" "set keeps unrelated lines next to a leftover lock"
assert_contains "$(cat "$lk/m.conf")" "version=1" "set keeps version=1 next to a leftover lock"
[[ ! -e "$lk/m.conf.lock" ]] || fail "set creates no lock file"
rmdir "$lk/m.conf.lock.d"
ICHY_SETUP_CONFIG="$lk/m.conf" bash "$S" set --pool last/one >/dev/null 2>&1
[[ ! -e "$lk/m.conf.lock.d" && ! -e "$lk/m.conf.lock" ]] || fail "set creates no lock"

# --- isolation: an outer config dir is never read or rewritten ---------------
# The test runs itself once more with ICHY_SETUP_CONFIG_DIR pointing at a dir
# that holds old role keys; that file must stay byte for byte the same.
if [[ -z "${ICHY_MODELS_TEST_INNER:-}" ]]; then
  outer="$tmpd/outer"
  mkdir -p "$outer"
  printf '[pi]\nimplementer_pool=p/good\n' >"$outer/models.conf"
  sum_outer="$(cksum <"$outer/models.conf")"
  ICHY_MODELS_TEST_INNER=1 ICHY_SETUP_CONFIG_DIR="$outer" bash "$0" >"$tmpd/inner.out" 2>&1 ||
    fail "the test fails under an outer ICHY_SETUP_CONFIG_DIR: $(tail -n 3 "$tmpd/inner.out")"
  assert_eq "$sum_outer" "$(cksum <"$outer/models.conf")" "an outer config dir is left unchanged"
fi

echo "test-ichy-models: OK"
