#!/usr/bin/env bash
# ichy-models.sh の契約テスト。ハーネスごとのモデル一覧1本の v2 書式（git config 形式）の読み書き・検証と、
# v0（旧形式）を一覧として読まず移行もせず、読み取り・検証の失敗で設定を失わないことを確認する。
# v1 が未対応バージョンとして扱われることと convert が廃止されていることは test-convert.sh で確かめる。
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
# 既定ハーネスは pi に固定する。検出は実行環境（Claude Code / Cursor）に依存するので、
# 検出の確認は env -i で行う。
export ICHY_SETUP_HOST=pi
# 実 pi の一覧を読まない（一覧のフィルタは偽の pi で確かめる）
export ICHY_PI="$tmpd/nope-pi"
# ZDR は models.conf の zdr だけできめる。外側の ZDR 環境変数と実 ~/.pi/agent/settings.json は
# 判定に使われない。環境変数は外し、settings.json の場所は空のディレクトリに向ける。
unset CMD_ZDR COMMANDCODE_ZDR
export PI_CODING_AGENT_DIR="$tmpd/no-agent-dir"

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

models_in() { # <file> <section>; the stored list as git reads it, comma-separated
  git config -f "$1" --get-all "$2.model" | paste -sd, -
}

no_leftover() { # <dir> <msg>
  local left
  left="$(find "$1" -maxdepth 1 -name '.models.conf.*' | head -n 1)"
  [[ -z "$left" ]] || fail "$2: $left"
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
assert_contains "$(cat "$tmpd/last.err")" "unknown harness: nope" "the refusal says harness"

# --- missing config: show / get / list behave, nothing is created ----------
out="$(bash "$S" show)"
assert_contains "$out" "status: missing" "show reports a missing config"
assert_contains "$out" "サブエージェントは PdM のモデルを継承する" "show says an empty list inherits the PdM"
expect_status 1 "get pool is unset" get pool
expect_status 1 "list is unset" list
[[ ! -e "$tmpd/models.conf" ]] || fail "read commands do not create the config"

# --- set writes a new v2 file, byte for byte ---------------------------------
new="$tmpd/new-v2.conf"
ICHY_SETUP_CONFIG="$new" bash "$S" set --pool 'a/b, c/d:tee' --claude-pool opus >/dev/null
printf '%s\n' '# ichy-setup: model list per harness and prompt language (managed by ichy-models.sh).' \
  '[pistack]' $'\tversion = 2' '[pi]' $'\tmodel = a/b' $'\tmodel = c/d:tee' '[claude]' $'\tmodel = opus' >"$tmpd/new-v2.want"
cmp "$new" "$tmpd/new-v2.want" || fail "set writes the v2 file"
assert_eq $'a/b\nc/d:tee' "$(git config -f "$new" --get-all pi.model)" "git reads the pi list"
assert_eq "a/b,c/d:tee" "$(ICHY_SETUP_CONFIG="$new" bash "$S" get pool 2>&1)" "get pool on v2 prints no notice"
assert_eq "opus" "$(ICHY_SETUP_CONFIG="$new" bash "$S" list --host claude 2>&1)" "list on claude on v2 prints no notice"
set +e
ICHY_SETUP_CONFIG="$new" bash "$S" get cursor_pool >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 1 "$ec" "an unset list in v2 exits 1"
assert_eq "" "$(cat "$tmpd/last.out" "$tmpd/last.err")" "an unset list in v2 prints nothing"

# --- set writes one list per host ---------------------------------------------
bash "$S" set --pool 'alpha/a-1, cursor/claude-opus-5.5@300k , beta/b-1' >/dev/null
assert_eq '# ichy-setup: model list per harness and prompt language (managed by ichy-models.sh).' "$(sed -n 1p "$tmpd/models.conf")" \
  "set writes the header first"
assert_eq 2 "$(git config -f "$tmpd/models.conf" pistack.version)" "set writes version 2"
assert_eq "alpha/a-1,beta/b-1,cursor/claude-opus-5.5@300k" "$(bash "$S" get pool)" \
  "pool roundtrip trims spaces, keeps @ in the model id, and is sorted"
assert_eq "alpha/a-1,beta/b-1,cursor/claude-opus-5.5@300k" "$(models_in "$tmpd/models.conf" pi)" "pool is pi.model"
bash "$S" set --cursor-pool 'gpt-5-high, composer-2' >/dev/null
bash "$S" set --claude-pool 'claude-opus-5, claude-sonnet-5' >/dev/null
assert_eq "composer-2,gpt-5-high" "$(models_in "$tmpd/models.conf" cursor)" "cursor_pool is cursor.model"
assert_eq "claude-opus-5,claude-sonnet-5" "$(models_in "$tmpd/models.conf" claude)" "claude_pool is claude.model"
assert_eq "composer-2,gpt-5-high" "$(bash "$S" get cursor_pool)" "get cursor_pool"
assert_eq "claude-opus-5,claude-sonnet-5" "$(bash "$S" get claude_pool)" "get claude_pool"
# list follows the selected host
assert_eq "alpha/a-1,beta/b-1,cursor/claude-opus-5.5@300k" "$(bash "$S" list)" "list on pi prints pool"
assert_eq "composer-2,gpt-5-high" "$(bash "$S" list --host cursor)" "list on cursor prints cursor_pool"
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
assert_eq "" "$(models_in "$tmpd/models.conf" claude)" "the claude list is gone"
bash "$S" set --claude-pool "" >/dev/null || fail "deleting an unset list succeeds"
# unset clears only the selected host's list
bash "$S" unset --host cursor >/dev/null
expect_status 1 "unset on cursor clears cursor_pool" get cursor_pool
assert_eq 'openrouter/~z-ai/glm-flash-latest' "$(bash "$S" get pool)" "unset on cursor keeps pool"

# a write changes only the model lines of the lists it is given: comments, blank
# lines (also at the end), unknown keys, sections and subsections stay in order
keep="$tmpd/keep.conf"
printf '%s\n' '# top' '' '[pistack]' $'\tversion = 2' '; semi' '[pi]' $'\t# keep pi' $'\tmodel = a/b ; gone with its line' \
  $'\tother = 1' $'\tmodel = a/c' '' '[pi "sub"]' $'\tmodel = sub/one' '[extra]' $'\tkey = v' '[cursor]' $'\t# keep cursor' \
  $'\tmodel = s1' $'\tmodel = s2' '[claude]' $'\tmodel = c1' '# end' '' '' >"$keep"
other_lines() { grep -vE '^[[:space:]]*model = ' "$1"; }
others="$(other_lines "$keep" && printf .)"
ICHY_SETUP_CONFIG="$keep" bash "$S" set --pool 'n/1,n/2' >/dev/null
assert_eq "$others" "$(other_lines "$keep" && printf .)" "set keeps every other line in order"
assert_eq "n/1,n/2" "$(ICHY_SETUP_CONFIG="$keep" bash "$S" get pool)" "the new pool replaces the old one"
assert_eq "s1,s2" "$(ICHY_SETUP_CONFIG="$keep" bash "$S" get cursor_pool)" "the cursor list stays"
assert_eq "c1" "$(ICHY_SETUP_CONFIG="$keep" bash "$S" get claude_pool)" "the claude list stays"
assert_eq "sub/one" "$(git config -f "$keep" --get-all pi.sub.model)" "a subsection is not the pi list"
ICHY_SETUP_CONFIG="$keep" bash "$S" unset --host cursor >/dev/null
for line in '# top' '; semi' $'\t# keep pi' $'\tother = 1' $'\t# keep cursor' '# end' $'\tkey = v'; do
  grep -qxF -- "$line" "$keep" || fail "unset keeps the line: $line"
done
assert_eq "n/1,n/2" "$(ICHY_SETUP_CONFIG="$keep" bash "$S" get pool)" "unset on cursor keeps the pi list"
assert_eq "c1" "$(ICHY_SETUP_CONFIG="$keep" bash "$S" get claude_pool)" "unset on cursor keeps the claude list"
for n in 1 2; do
  ICHY_SETUP_CONFIG="$keep" bash "$S" set --claude-pool "" >/dev/null || fail "deleting the claude list, run $n"
  assert_eq "n/1,n/2" "$(ICHY_SETUP_CONFIG="$keep" bash "$S" get pool)" "deleting the claude list keeps the pi list ($n)"
done
expect_v2_unset() { # <file> <field>
  local ec=0
  ICHY_SETUP_CONFIG="$1" bash "$S" get "$2" >/dev/null 2>&1 || ec=$?
  assert_status 1 "$ec" "$2 is unset"
}
expect_v2_unset "$keep" claude_pool
expect_v2_unset "$keep" cursor_pool
# the list may sit in several sections: the new order holds
printf '[pistack]\nversion = 2\n[pi]\nmodel = o/1\n[cursor]\nmodel = s\n[pi]\n# two\nother = 1\n' >"$tmpd/split.conf"
ICHY_SETUP_CONFIG="$tmpd/split.conf" bash "$S" set --pool n/1,n/2,n/3 >/dev/null
assert_eq "n/1,n/2,n/3" "$(ICHY_SETUP_CONFIG="$tmpd/split.conf" bash "$S" get pool)" "set keeps the order across split sections"

# --- hand-written v2: git syntax, file order -----------------------------------
hand="$tmpd/hand.conf"
printf '%s\r\n' '[PiStack] Version = 2' '[PI]' '  MODEL = "a/b"' $'\tmodel = c/d ; note' '[cursor]' 'model = s1' \
  '[pi]' 'model = e/f # note' '[pi] model = g/h' >"$hand"
printf '[pi]\nmodel=i/j:tee' >>"$hand"
assert_eq "a/b,c/d,e/f,g/h,i/j:tee" "$(ICHY_SETUP_CONFIG="$hand" bash "$S" get pool 2>&1)" "get reads a hand-written v2"
assert_eq "s1" "$(ICHY_SETUP_CONFIG="$hand" bash "$S" get cursor_pool)" "get reads the other section"
printf '\357\273\277[pistack]\nversion = 2\n[pi]\nmodel = a/b\n' >"$tmpd/bom.conf"
assert_eq "a/b" "$(ICHY_SETUP_CONFIG="$tmpd/bom.conf" bash "$S" get pool 2>&1)" "a BOM does not hide the format"
# repeated entries written by hand are read as they are
printf '[pistack]\nversion = 2\n[pi]\nmodel = a/b\nmodel = a/b\n' >"$tmpd/dup.conf"
assert_eq "a/b,a/b" "$(ICHY_SETUP_CONFIG="$tmpd/dup.conf" bash "$S" get pool)" "reading drops no duplicate"

# --- invalid v2 entries ----------------------------------------------------------
bad="$tmpd/bad-v2.conf"
while IFS= read -r entry; do
  printf '[pistack]\nversion = 2\n[pi]\nmodel = ok/one\n%s\n' "$entry" >"$bad"
  for args in "get pool" "list"; do
    set +e
    # shellcheck disable=SC2086
    ICHY_SETUP_CONFIG="$bad" bash "$S" $args >"$tmpd/last.out" 2>"$tmpd/last.err"
    ec=$?
    set -e
    assert_status 2 "$ec" "$args refuses: $entry"
    assert_eq "" "$(cat "$tmpd/last.out")" "$args prints nothing for: $entry"
    assert_contains "$(cat "$tmpd/last.err")" "invalid pool" "$args names the field for: $entry"
  done
  set +e
  ICHY_SETUP_CONFIG="$bad" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
  ec=$?
  set -e
  assert_status 2 "$ec" "validate refuses: $entry"
  assert_eq "" "$(cat "$tmpd/last.out")" "validate prints no ok for: $entry"
  assert_eq 1 "$(grep -c '^invalid pool:' "$tmpd/last.err")" "validate reports one entry for: $entry"
done <<'ENTRIES'
model = a/b,c/d
model =
model
model = "a/b\nc/d"
model = "a/b c/d"
model = inherit
model = $(id)
ENTRIES
printf '[pistack]\nversion = 2\n[pi]\nmodel =\nmodel = ok/one\nmodel = a/b,c/d\n' >"$bad"
set +e
ICHY_SETUP_CONFIG="$bad" bash "$S" validate >/dev/null 2>"$tmpd/last.err"
set -e
assert_eq $'invalid pool: \ninvalid pool: a/b,c/d' "$(cat "$tmpd/last.err")" "validate reports every invalid entry"
out="$(ICHY_SETUP_CONFIG="$bad" bash "$S" show)"
assert_contains "$out" $'  1. \n  2. ok/one\n  3. a/b,c/d\n' "show prints one line per stored value"
ICHY_SETUP_CONFIG="$bad" bash "$S" set --pool ok/two >/dev/null || fail "set replaces an invalid list"
assert_eq "ok/two" "$(ICHY_SETUP_CONFIG="$bad" bash "$S" get pool)" "the replaced list is valid"

# --- a syntax error is not an unset list ------------------------------------------
for head in '[pistack]\nversion = 2\n' ''; do
  syn="$tmpd/syntax.conf"
  # shellcheck disable=SC2059
  printf "$head"'[pi]\nmodel = a/b\n[cursor\n' >"$syn"
  sum_syn="$(cksum <"$syn")"
  for args in "show" "list" "get pool" "get cursor_pool" "validate" "set --claude-pool opus" "unset"; do
    set +e
    # shellcheck disable=SC2086
    ICHY_SETUP_CONFIG="$syn" bash "$S" $args >"$tmpd/last.out" 2>"$tmpd/last.err"
    ec=$?
    set -e
    assert_status 2 "$ec" "a syntax error fails $args"
    assert_eq "" "$(cat "$tmpd/last.out")" "$args prints nothing for a syntax error"
    assert_contains "$(cat "$tmpd/last.err")" "cannot parse $syn: " "$args names the syntax error"
    case "$args" in
      set* | unset) assert_contains "$(cat "$tmpd/last.err")" "; nothing was written" "$args says nothing was written" ;;
    esac
    assert_eq "$sum_syn" "$(cksum <"$syn")" "$args leaves a file with a syntax error"
  done
done
no_leftover "$tmpd" "a syntax error leaves no temporary file"

# --- a git config file with a missing, repeated or unknown version is refused -------
ver="$tmpd/version.conf"
while IFS='|' read -r head shown; do
  # shellcheck disable=SC2059
  printf "$head"'[pi]\n\tmodel = a/b\n' >"$ver"
  sum_ver="$(cksum <"$ver")"
  set +e
  ICHY_SETUP_CONFIG="$ver" bash "$S" get pool >"$tmpd/last.out" 2>"$tmpd/last.err"
  ec=$?
  set -e
  assert_status 1 "$ec" "version $shown gives no list"
  assert_eq "" "$(cat "$tmpd/last.out")" "version $shown prints no list"
  assert_contains "$(cat "$tmpd/last.err")" "unsupported format version $shown; it is not read" "version $shown warns"
  assert_contains "$(cat "$tmpd/last.err")" "set version = 2 under [pistack], or move the file aside" \
    "version $shown says how to recover"
  for args in "set --claude-pool opus" "unset" "validate"; do
    set +e
    # shellcheck disable=SC2086
    ICHY_SETUP_CONFIG="$ver" bash "$S" $args >"$tmpd/last.out" 2>"$tmpd/last.err"
    ec=$?
    set -e
    assert_status 2 "$ec" "version $shown fails $args"
    assert_contains "$(cat "$tmpd/last.err")" "unsupported format version $shown" "$args names version $shown"
    assert_eq "$sum_ver" "$(cksum <"$ver")" "$args leaves version $shown as it is"
  done
done <<'VERSIONS'
[pistack]\n|missing
[pistack]\nversion = 0\n|0
[pistack]\nversion = 1\n|1
[pistack]\nversion = 3\n|3
[pistack]\nversion = 2\nversion = 2\n|invalid
|missing
VERSIONS

# --- the git settings around the call do not matter ----------------------------------
iso="$tmpd/iso"
mkdir -p "$iso/repo/.git" "$iso/plain" "$iso/home" "$iso/none"
printf '[broken\n' >"$iso/repo/.git/config"
printf 'ref: refs/heads/main\n' >"$iso/repo/.git/HEAD"
mkdir -p "$iso/repo/.git/objects" "$iso/repo/.git/refs"
printf '[broken\n' >"$iso/home/.gitconfig"
printf '[pi]\n\tmodel = included/one\n' >"$iso/inc.conf"
printf '[include]\n\tpath = %s\n[pistack]\n\tversion = 2\n[pi]\n\tmodel = a/b\n' "$iso/inc.conf" >"$iso/base.conf"
cp "$iso/base.conf" "$iso/want.conf"
(cd "$iso/plain" && ICHY_SETUP_CONFIG="$iso/want.conf" bash "$S" set --cursor-pool s1,s2 >/dev/null)
iso_check() { # <dir> <env assignment...>
  local dir="$1" got
  shift
  cp "$iso/base.conf" "$iso/m.conf"
  got="$(cd "$dir" && env "$@" ICHY_SETUP_CONFIG="$iso/m.conf" bash "$S" get pool 2>&1)" || fail "get works in $dir with $*: $got"
  assert_eq "a/b" "$got" "get is isolated in $dir with $*"
  (cd "$dir" && env "$@" ICHY_SETUP_CONFIG="$iso/m.conf" bash "$S" set --cursor-pool s1,s2 >/dev/null 2>&1) ||
    fail "set works in $dir with $*"
  cmp "$iso/m.conf" "$iso/want.conf" || fail "set is isolated in $dir with $*"
}
iso_check "$iso/plain" X=1
iso_check "$iso/repo" X=1
iso_check "$iso/plain" HOME="$iso/home"
iso_check "$iso/plain" GIT_DIR=/nonexistent
iso_check "$iso/plain" GIT_CONFIG_COUNT=abc
iso_check "$iso/plain" GIT_CONFIG_PARAMETERS=junk
iso_check "$iso/plain" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=pi.model GIT_CONFIG_VALUE_0=env/one

# --- without git: exit 3, never an unset list -------------------------------------------
nogit="$tmpd/nogit"
mkdir -p "$nogit/bin"
for tool in bash env cat dirname mktemp mkdir mv rm tr sed awk grep sort paste; do
  ln -s "$(command -v "$tool")" "$nogit/bin/$tool"
done
printf '[pistack]\n\tversion = 2\n[pi]\n\tmodel = a/b\n' >"$nogit/v2.conf"
printf 'version=1\n[pi]\npool=a/b\n' >"$nogit/v1.conf"
sum_v2="$(cksum <"$nogit/v2.conf")"
sum_v1="$(cksum <"$nogit/v1.conf")"
nogit_status() { # <expected> <config> <args...>
  local expected="$1" conf="$2" ec=0
  shift 2
  PATH="$nogit/bin" ICHY_SETUP_CONFIG="$nogit/$conf" bash "$S" "$@" >"$nogit/out" 2>"$nogit/err" || ec=$?
  assert_status "$expected" "$ec" "without git: $conf $*"
}
for args in "v2.conf get pool" "v2.conf list" "v2.conf show" "v2.conf validate" "v2.conf unset" \
  "v2.conf set --pool n/1" "dir/none.conf set --pool n/1"; do
  # shellcheck disable=SC2086
  nogit_status 3 $args
  assert_eq "" "$(cat "$nogit/out")" "without git nothing is printed: $args"
  assert_eq "ichy-models: git not found" "$(cat "$nogit/err")" "without git the reason is named: $args"
done
[[ ! -e "$nogit/dir" ]] || fail "without git set creates nothing"
# v1 is unsupported before git is needed, so it sees no list and refuses writes with exit 2
nogit_status 1 v1.conf get pool
assert_eq "" "$(cat "$nogit/out")" "a v1 list prints nothing"
assert_contains "$(cat "$nogit/err")" "unsupported format version 1; it is not read" "a v1 list warns as unsupported"
nogit_status 2 v1.conf set --pool n/1
assert_contains "$(cat "$nogit/err")" "unsupported format version 1 in" "a v1 write refuses the unsupported version"
nogit_status 2 v1.conf convert
assert_contains "$(cat "$nogit/err")" "convert is retired" "convert is retired without git"
nogit_status 0 v2.conf path
nogit_status 0 v2.conf range reviewer
assert_eq "$sum_v2$sum_v1" "$(cksum <"$nogit/v2.conf")$(cksum <"$nogit/v1.conf")" "without git no file changes"
no_leftover "$nogit" "without git no temporary file stays"

# --- a write that git fails leaves the config as it was -----------------------------------
gf="$tmpd/gitfail"
mkdir -p "$gf/bin"
cat >"$gf/bin/git" <<STUB
#!/usr/bin/env bash
for a in "\$@"; do
  case "\$a" in
    --add | --unset-all)
      for f in "$gf"/.models.conf.*; do : >"\$f.lock"; done
      exit 4
      ;;
  esac
done
exec "$(command -v git)" "\$@"
STUB
chmod +x "$gf/bin/git"
printf '[pistack]\n\tversion = 2\n[pi]\n\tmodel = a/b\n' >"$gf/m.conf"
sum_gf="$(cksum <"$gf/m.conf")"
for args in "set --cursor-pool s1 --pool n/1,n/2" "unset"; do
  set +e
  # shellcheck disable=SC2086
  PATH="$gf/bin:$PATH" ICHY_SETUP_CONFIG="$gf/m.conf" bash "$S" $args >"$gf/out" 2>"$gf/err"
  ec=$?
  set -e
  assert_status 2 "$ec" "a failed git write fails $args"
  assert_contains "$(cat "$gf/err")" "nothing was written" "a failed git write is reported: $args"
  assert_eq "" "$(cat "$gf/out")" "a failed git write prints no success: $args"
  assert_eq "$sum_gf" "$(cksum <"$gf/m.conf")" "a failed git write changes nothing: $args"
  no_leftover "$gf" "a failed git write leaves no temporary or lock file"
done

# --- a symlinked config: reads follow it, a write replaces the link --------------------------
sl="$tmpd/symlink"
mkdir -p "$sl"
printf '[pistack]\n\tversion = 2\n[pi]\n\tmodel = a/b\n' >"$sl/target.conf"
sum_sl="$(cksum <"$sl/target.conf")"
ln -s target.conf "$sl/m.conf"
assert_eq "a/b" "$(ICHY_SETUP_CONFIG="$sl/m.conf" bash "$S" get pool)" "get follows the link"
[[ -L "$sl/m.conf" ]] || fail "get keeps the link"
ICHY_SETUP_CONFIG="$sl/m.conf" bash "$S" set --pool n/1 >/dev/null
[[ -f "$sl/m.conf" && ! -L "$sl/m.conf" ]] || fail "set replaces the link with a file"
assert_eq "n/1" "$(ICHY_SETUP_CONFIG="$sl/m.conf" bash "$S" get pool)" "set writes the list through a link"
assert_eq "$sum_sl" "$(cksum <"$sl/target.conf")" "set leaves the link target"

# --- validate ---------------------------------------------------------------
ICHY_SETUP_CONFIG="$tmpd/ok.conf" bash "$S" set --pool a/b --cursor-pool s1,s2 >/dev/null
assert_contains "$(ICHY_SETUP_CONFIG="$tmpd/ok.conf" bash "$S" validate)" "ok:" "validate accepts valid lists"
printf '[pistack]\nversion = 2\n[pi]\nmodel = $(id)\n' >"$tmpd/bad.conf"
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
ICHY_SETUP_CONFIG="$pf" bash "$S" set --pool alpha/gone,cursor/claude-opus-5.5@300k,beta/beta-model >/dev/null
: >"$tmpd/calls"
assert_eq "beta/beta-model,cursor/claude-opus-5.5@300k" \
  "$(PI_LIST_CALLS="$tmpd/calls" ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get pool)" \
  "get pool drops unlisted entries and keeps the order"
assert_eq "1" "$(wc -l <"$tmpd/calls" | tr -d ' ')" "get pool reads the model list once"
assert_eq "beta/beta-model,cursor/claude-opus-5.5@300k" \
  "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" list)" "list drops unlisted entries too"
assert_eq "alpha/gone,beta/beta-model,cursor/claude-opus-5.5@300k" "$(models_in "$pf" pi)" "reading does not rewrite the stored list"
assert_eq "alpha/gone,beta/beta-model,cursor/claude-opus-5.5@300k" \
  "$(ICHY_PI="$tmpd/bin/pi-fail" ICHY_SETUP_CONFIG="$pf" bash "$S" get pool)" "a failing list keeps the stored pool"
assert_eq "alpha/gone,beta/beta-model,cursor/claude-opus-5.5@300k" \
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
printf '[pistack]\nversion = 2\n[pi]\nreviewer_strength_min=weaker\npool=a/b\n' >"$tmpd/range-only.conf"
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
# A v0 file has no [pistack] version=2 and no git config key of v2. Reads never rewrite it,
# warn once, and return no list. validate reports v0 and exits 2. set replaces
# the whole file with a fresh v2 holding only the requested list; unset leaves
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
# set replaces v0 with a fresh v2 holding only the requested list
cp "$ro/role.conf" "$ro/set.conf"
ICHY_SETUP_CONFIG="$ro/set.conf" bash "$S" set --pool p/new >"$ro/set.out" 2>"$ro/set.err"
printf '%s\n' '# ichy-setup: model list per harness and prompt language (managed by ichy-models.sh).' \
  '[pistack]' $'\tversion = 2' '[pi]' $'\tmodel = p/new' >"$ro/set.want"
cmp "$ro/set.conf" "$ro/set.want" || fail "set on v0 writes a v2 file with only the requested list"
for gone in implementer_pool pdm_model reviewer_provider reviewer_model 'pool=p/old' 'should/not-join' staff_claude_pool; do
  assert_not_contains "$(cat "$ro/set.conf")" "$gone" "set on v0 discards old content: $gone"
done
assert_contains "$(cat "$ro/set.err")" "old format v0" "set on v0 warns"
assert_eq "p/new" "$(ICHY_SETUP_CONFIG="$ro/set.conf" bash "$S" get pool)" "set on v0 produces a readable v2"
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
fix_hint="set version = 2 under [pistack], or move the file aside and rebuild the list with ichy-setup"
assert_contains "$(cat "$ro/f.err")" "unsupported format version 2; it is not read ($fix_hint)" \
  "an unsupported version warns how to recover"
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
# the same fix is named for a file that lost [pistack]
printf '[pi]\n\tmodel = a/b\n' >"$ro/nover.conf"
for args in "get pool" "show" "validate" "set --pool a/b" "unset"; do
  set +e
  # shellcheck disable=SC2086
  ICHY_SETUP_CONFIG="$ro/nover.conf" bash "$S" $args >"$ro/n.out" 2>"$ro/n.err"
  set -e
  assert_contains "$(cat "$ro/n.err")" "$fix_hint" "$args says how to recover"
  if [[ "$args" == show ]]; then
    assert_contains "$(cat "$ro/n.out")" "status: unsupported format version missing ($fix_hint)" "show says how to recover"
  fi
done
# a v2 file prints no format warning
ICHY_SETUP_CONFIG="$tmpd/ok-noroles.conf" bash "$S" set --pool a/b >/dev/null
ICHY_SETUP_CONFIG="$tmpd/ok-noroles.conf" bash "$S" get pool >/dev/null 2>"$ro/n.err"
assert_eq "" "$(cat "$ro/n.err")" "a v2 file prints no format warning"
# migrate stays retired and changes nothing
set +e
ICHY_SETUP_CONFIG="$ro/role.conf" bash "$S" migrate >"$ro/mig.out" 2>"$ro/mig.err"
ec=$?
set -e
assert_status 2 "$ec" "migrate is retired (exit 2)"
assert_contains "$(cat "$ro/mig.err")" "migrate is retired" "migrate says it is retired"
assert_contains "$(cat "$ro/mig.err")" "rebuild the list with ichy-setup" "migrate points to ichy-setup"
assert_not_contains "$(cat "$ro/mig.err")" "ichy-models.sh convert" "migrate gives no convert guidance"
assert_eq "" "$(cat "$ro/mig.out")" "migrate prints nothing on stdout"
assert_eq "$sum_ro" "$(cksum <"$ro/role.conf")" "migrate leaves the v0 file byte for byte"
# old split files are ignored completely: no read, write, delete, warning or report
mig="$tmpd/mig"
mkdir -p "$mig/pistack" "$mig/bin"
printf 'reviewer_provider=mp\nreviewer_model=mm\npool=split/pi\n' >"$mig/pistack/models-pi.conf"
printf 'reviewer_cursor_model=mig-slug\ncursor_pool=split-slug\n' >"$mig/pistack/models-cursor.conf"
printf '[pistack]\nversion = 2\n[pi]\nmodel = keep/me\n' >"$mig/pistack/models.conf"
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
assert_contains "$(cat "$mig/v.out")" "ok:" "validate ignores split files beside a valid v2 config"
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
printf '[pistack]\nversion = 2\n[pi]\n# note\nother=1\nmodel = keep/me\n[cursor]\nmodel = slug-a\n' >"$eqd/config=test"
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
ur="$tmpd/unreadable"
mkdir -p "$ur"
printf '[pistack]\nversion = 2\n[pi]\nmodel = keep/me\n' >"$ur/m.conf"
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

# A read error in the middle of the file (after an empty line or a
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
    printf '[pistack]\nversion = 2\n[pi]\n\nmodel = keep/me\nmodel = keep/too\n' >"$cfg"
    printf '[pistack]\nversion = 2\n[pi]\n\nmodel = keep/me\n' >"$prefix"
  else
    printf '[pistack]\nversion = 2\n[pi]\nmodel = keep/me\nmodel = keep/too\n' >"$cfg"
    printf '[pistack]\nversion = 2\n[pi]\nmodel = keep/me\n' >"$prefix"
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

# --- show -----------------------------------------------------------------
ICHY_SETUP_CONFIG="$tmpd/show.conf" bash "$S" set --pool a/b,c/d --cursor-pool s1 >/dev/null
out="$(ICHY_SETUP_CONFIG="$tmpd/show.conf" bash "$S" show)"
assert_contains "$out" $'\nstatus: found\n' "show reports a v2 config"
assert_contains "$out" "harness: pi (detected; override with --host or ICHY_SETUP_HOST)" "show names the harness first"
assert_contains "$out" "[pi] pool（このハーネスで使う一覧）" "show marks the pi list as used on pi"
assert_contains "$out" "  1. a/b" "show numbers the entries"
assert_contains "$out" "  2. c/d" "show keeps the order"
assert_contains "$out" "[cursor] cursor_pool（このハーネスでは使わない）" "show marks other hosts unused"
assert_contains "$out" "reviewer     same..stronger" "show prints the fixed range"
assert_not_contains "$out" "fallback" "show has no fallback"
out="$(ICHY_SETUP_CONFIG="$tmpd/show.conf" ICHY_SETUP_HOST=claude bash "$S" show)"
assert_contains "$out" "[claude] claude_pool（このハーネスで使う一覧）" "claude show marks the claude list as used"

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
ICHY_SETUP_CONFIG="$at/m.conf" bash "$S" set --pool old/a --cursor-pool old-b --claude-pool old-c >/dev/null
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
assert_contains "$(cat "$at/new.conf")" "# ichy-setup: model list per harness and prompt language" "a first set writes the header"
assert_eq 2 "$(git config -f "$at/new.conf" pistack.version)" "a first set writes version 2"
assert_eq "new/choice" "$(ICHY_SETUP_CONFIG="$at/new.conf" bash "$S" get pool)" "a first set writes the list"

# --- no lock files: writes take no lock, and an old leftover lock is ignored ---
lk="$tmpd/nolock"
mkdir -p "$lk"
printf '[pistack]\nversion = 2\n[pi]\nother=ok\nmodel = keep/me\n' >"$lk/m.conf"
mkdir "$lk/m.conf.lock.d"
ICHY_SETUP_CONFIG="$lk/m.conf" bash "$S" set --pool new/selected >/dev/null 2>&1 ||
  fail "a leftover lock directory does not block set"
assert_eq "new/selected" "$(ICHY_SETUP_CONFIG="$lk/m.conf" bash "$S" get pool 2>/dev/null)" "set writes the list next to a leftover lock"
assert_contains "$(cat "$lk/m.conf")" "other=ok" "set keeps unrelated lines next to a leftover lock"
assert_contains "$(cat "$lk/m.conf")" "version = 2" "set keeps the version next to a leftover lock"
[[ ! -e "$lk/m.conf.lock" ]] || fail "set creates no lock file"
rmdir "$lk/m.conf.lock.d"
ICHY_SETUP_CONFIG="$lk/m.conf" bash "$S" set --pool last/one >/dev/null 2>&1
[[ ! -e "$lk/m.conf.lock.d" && ! -e "$lk/m.conf.lock" ]] || fail "set creates no lock"

# --- stored order: set sorts the lists it writes (LC_ALL=C), reads keep the file order ---
# AC-001: duplicates dropped, sorted by bytes (~ after letters, B before z)
sorted_conf="$tmpd/sorted.conf"
ICHY_SETUP_CONFIG="$sorted_conf" bash "$S" set --pool 'b/x, a/z, a/B, a/z, ~v/m' >/dev/null
assert_eq "a/B,a/z,b/x,~v/m" "$(models_in "$sorted_conf" pi)" "AC-001: set writes the pool sorted"
assert_eq "a/B,a/z,b/x,~v/m" "$(git config -f "$sorted_conf" --get-all pi.model | paste -sd, -)" "AC-001: git reads the sorted pool"
# AC-002: cursor and claude lists are sorted too
ICHY_SETUP_CONFIG="$sorted_conf" bash "$S" set --cursor-pool 'gpt-5-high, composer-2' --claude-pool 'sonnet,opus' >/dev/null
assert_eq "composer-2,gpt-5-high" "$(models_in "$sorted_conf" cursor)" "AC-002: cursor_pool sorted"
assert_eq "opus,sonnet" "$(models_in "$sorted_conf" claude)" "AC-002: claude_pool sorted"
# AC-003: a list that is not set keeps its order; the file keeps comments and other lines
hand_conf="$tmpd/hand.conf"
printf '%s\n' '# mine' '[pistack]' $'\tversion = 2' '[pi]' $'\tmodel = b/x' $'\tmodel = a/y' '# end' >"$hand_conf"
ICHY_SETUP_CONFIG="$hand_conf" bash "$S" set --cursor-pool s2,s1 >/dev/null
assert_eq "b/x,a/y" "$(models_in "$hand_conf" pi)" "AC-003: pi.model keeps the hand-written order"
assert_eq "s1,s2" "$(models_in "$hand_conf" cursor)" "AC-003: cursor.model is sorted"
assert_contains "$(cat "$hand_conf")" "# mine" "AC-003: the comment before stays"
assert_contains "$(cat "$hand_conf")" "# end" "AC-003: the comment after stays"
# AC-004: reads do not reorder a hand-written list
assert_eq "b/x,a/y" "$(ICHY_SETUP_CONFIG="$hand_conf" bash "$S" get pool)" "AC-004: get pool keeps the file order"
assert_eq "b/x,a/y" "$(ICHY_SETUP_CONFIG="$hand_conf" bash "$S" list)" "AC-004: list keeps the file order"

# --- commandcode ZDR (pistack.zdr in models.conf) ----------------------------
zdr_pi="$tmpd/bin/pi-zdr"
cat >"$zdr_pi" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context max-out thinking images\n'
  printf 'commandcode typesafe/jev 1 1 yes no\n'
  printf 'commandcode typesafe/jev-1.14.0 1 1 yes no\n'
  printf 'commandcode claude-fable-5 1 1 yes no\n'
  printf 'commandcode claude-fable-5-1 1 1 yes no\n'
  printf 'commandcode claude-fable-5-2 1 1 yes no\n'
  printf 'commandcode claude-sonnet-5 1 1 yes no\n'
  printf 'openrouter claude-fable-5 1 1 yes no\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$zdr_pi"
zconf="$tmpd/zdr.conf"
printf '[pistack]\nversion = 2\n[pi]\nmodel = openrouter/claude-fable-5\nmodel = commandcode/claude-fable-5\nmodel = commandcode/claude-fable-5-1\nmodel = commandcode/claude-fable-5-2\nmodel = commandcode/claude-sonnet-5\nmodel = commandcode/typesafe/jev\nmodel = commandcode/typesafe/jev-1.14.0\n' >"$zconf"
zsum="$(cksum <"$zconf")"
all_z='openrouter/claude-fable-5,commandcode/claude-fable-5,commandcode/claude-fable-5-1,commandcode/claude-fable-5-2,commandcode/claude-sonnet-5,commandcode/typesafe/jev,commandcode/typesafe/jev-1.14.0'
kept_z='openrouter/claude-fable-5,commandcode/claude-fable-5-2,commandcode/claude-sonnet-5'
zpool() { # <config> <pi> <extra env...>; get pool
  local conf="$1" pi="$2"
  shift 2
  env "$@" ICHY_PI="$pi" ICHY_SETUP_CONFIG="$conf" bash "$S" get pool
}
zsettings="$tmpd/zdr-agent"
mkdir -p "$zsettings"
printf '{"commandcode":{"enableZDR":true}}' >"$zsettings/settings.json"

# AC-001: an unset zdr key is on and drops only the known unsupported commandcode entries
assert_eq "on" "$(ICHY_SETUP_CONFIG="$zconf" bash "$S" get zdr)" "AC-001: unset zdr key: get zdr is on"
assert_eq "on" "$(ICHY_SETUP_CONFIG="$tmpd/zdr-missing.conf" bash "$S" get zdr)" "AC-001: missing config: get zdr is on"
assert_eq "$kept_z" "$(zpool "$zconf" "$zdr_pi")" "AC-001: unset zdr drops unsupported commandcode entries from get pool"
assert_eq "$kept_z" "$(ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zconf" bash "$S" list)" \
  "AC-001: unset zdr drops unsupported commandcode entries from list"
assert_eq "$kept_z" "$(zpool "$zconf" "$tmpd/no-such-pi")" "AC-001: unset zdr drops unsupported commandcode entries even without pi"
assert_eq "$zsum" "$(cksum <"$zconf")" "AC-001: ZDR reads do not rewrite the stored list"

# AC-002: the environment variables and the pi settings.json are not read
zoff="$tmpd/zdr-off.conf"
cp "$zconf" "$zoff"
ICHY_SETUP_CONFIG="$zoff" bash "$S" set --zdr off >/dev/null
for zenv in CMD_ZDR=1 COMMANDCODE_ZDR=1; do
  assert_eq "$all_z" "$(zpool "$zoff" "$zdr_pi" "$zenv")" "AC-002: zdr off keeps every entry even with $zenv"
done
assert_eq "$all_z" "$(zpool "$zoff" "$zdr_pi" CMD_ZDR=1 PI_CODING_AGENT_DIR="$zsettings")" \
  "AC-002: zdr off keeps every entry even with the env and a settings file enabling ZDR"
assert_eq "$all_z" "$(ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zoff" CMD_ZDR=1 PI_CODING_AGENT_DIR="$zsettings" bash "$S" list)" \
  "AC-002: zdr off keeps every entry in list"
zfalse="$tmpd/zdr-agent-false"
mkdir -p "$zfalse"
printf '{"commandcode":{"enableZDR":false}}' >"$zfalse/settings.json"
assert_eq "$kept_z" "$(zpool "$zconf" "$zdr_pi" PI_CODING_AGENT_DIR="$zfalse")" \
  "AC-002: an unset zdr drops entries even when the settings file disables ZDR"
assert_eq "off" "$(CMD_ZDR=1 PI_CODING_AGENT_DIR="$zsettings" ICHY_SETUP_CONFIG="$zoff" bash "$S" get zdr)" \
  "AC-002: get zdr prints the stored value whatever the environment says"

# AC-003: set --zdr off writes pistack.zdr and keeps the other keys
zkeep="$tmpd/zdr-keep.conf"
ICHY_SETUP_CONFIG="$zkeep" bash "$S" set --pool 'commandcode/claude-fable-5,commandcode/claude-sonnet-5' --cursor-pool s1 --claude-pool c1 --language en --max-effort low >/dev/null
ICHY_SETUP_CONFIG="$zkeep" bash "$S" set --zdr off >/dev/null
assert_eq "off" "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" get zdr)" "AC-003: set --zdr off then get zdr"
grep -q $'^[[:space:]]*zdr = off$' "$zkeep" || fail "AC-003: pistack.zdr is off"
assert_eq "commandcode/claude-fable-5,commandcode/claude-sonnet-5" "$(zpool "$zkeep" "$zdr_pi")" "AC-003: zdr off keeps unsupported entries in get pool"
assert_eq "s1" "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" get cursor_pool)" "AC-003: cursor_pool is kept"
assert_eq "c1" "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" get claude_pool)" "AC-003: claude_pool is kept"
assert_eq "en" "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" get language)" "AC-003: language is kept"
assert_eq "low" "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" get max_effort)" "AC-003: max_effort is kept"

# AC-004: set --zdr "" deletes the key, set --zdr on writes on, and --zdr combines with --pool
ICHY_SETUP_CONFIG="$zkeep" bash "$S" set --zdr "" >/dev/null
if grep -q $'^[[:space:]]*zdr = ' "$zkeep"; then fail "AC-004: empty --zdr deletes the key"; fi
assert_eq "on" "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" get zdr)" "AC-004: get zdr returns to on"
ICHY_SETUP_CONFIG="$zkeep" bash "$S" set --pool 'commandcode/claude-fable-5-2,commandcode/claude-sonnet-5' --zdr on >/dev/null
assert_eq "commandcode/claude-fable-5-2,commandcode/claude-sonnet-5" "$(zpool "$zkeep" "$zdr_pi")" "AC-004: set --zdr on drops unsupported entries again"
grep -q $'^[[:space:]]*zdr = on$' "$zkeep" || fail "AC-004: set --zdr on writes pistack.zdr = on"
grep -q $'^[[:space:]]*max_effort = low$' "$zkeep" || fail "AC-004: set --zdr keeps the max_effort line"
zboth="$tmpd/zdr-both.conf"
ICHY_SETUP_CONFIG="$zboth" bash "$S" set --zdr off --pool 'p/q' >/dev/null
assert_eq "off" "$(git config -f "$zboth" --get pistack.zdr)" "AC-004: set --zdr off with --pool writes zdr"
assert_eq "p/q" "$(git config -f "$zboth" --get pi.model)" "AC-004: set --zdr off with --pool writes the pool"
no_leftover "$tmpd" "AC-004: the combined set leaves no temporary file"

# AC-005: an invalid value is refused and writes nothing
zbad="$tmpd/zdr-bad.conf"
before_bad="$(cksum <"$zoff")"
set +e
ICHY_SETUP_CONFIG="$zoff" bash "$S" set --zdr maybe >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-005: set --zdr maybe exits 2"
assert_contains "$(cat "$tmpd/last.err")" "invalid zdr: maybe" "AC-005: set names the invalid zdr"
assert_contains "$(cat "$tmpd/last.err")" "nothing was written" "AC-005: set says nothing was written"
assert_eq "$before_bad" "$(cksum <"$zoff")" "AC-005: a refused set --zdr leaves the file unchanged"
set +e
ICHY_SETUP_CONFIG="$zbad" bash "$S" set --zdr maybe >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "AC-005: set --zdr maybe on a missing config exits 2"
[[ ! -e "$zbad" ]] || fail "AC-005: a refused set --zdr creates no config"
set +e
ICHY_SETUP_CONFIG="$zoff" bash "$S" set >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-005: set without a value to set exits 2"
assert_contains "$(cat "$tmpd/last.err")" "--zdr" "AC-005: the nothing-to-set message names --zdr"

# AC-006: show prints the stored zdr, the default, and an invalid value
assert_contains "$(ICHY_SETUP_CONFIG="$zoff" bash "$S" show)" "zdr: off" "AC-006: show prints zdr off"
assert_contains "$(ICHY_SETUP_CONFIG="$zkeep" bash "$S" show)" "zdr: on" "AC-006: show prints zdr on"
assert_contains "$(ICHY_SETUP_CONFIG="$zconf" bash "$S" show)" "zdr: on (default; unset)" "AC-006: show says an unset zdr is the default"
zinv="$tmpd/zdr-invalid.conf"
printf '[pistack]\nversion = 2\nzdr = maybe\n' >"$zinv"
sed -n '/^\[pi\]/,$p' "$zconf" >>"$zinv"
show_inv="$(ICHY_SETUP_CONFIG="$zinv" bash "$S" show)"
assert_contains "$show_inv" "zdr: maybe (invalid)" "AC-006: show reports an invalid zdr"

# AC-007: validate and get zdr report an invalid stored value
ICHY_SETUP_CONFIG="$zconf" bash "$S" validate >/dev/null || fail "AC-007: an unset zdr validates"
ICHY_SETUP_CONFIG="$zoff" bash "$S" validate >/dev/null || fail "AC-007: zdr off validates"
ICHY_SETUP_CONFIG="$zkeep" bash "$S" validate >/dev/null || fail "AC-007: zdr on validates"
set +e
ICHY_SETUP_CONFIG="$zinv" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-007: zdr maybe fails validate"
assert_contains "$(cat "$tmpd/last.err")" "invalid zdr: maybe" "AC-007: validate names the invalid zdr"
set +e
ICHY_SETUP_CONFIG="$zinv" bash "$S" get zdr >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-007: an invalid stored zdr fails get zdr"
assert_eq "" "$(cat "$tmpd/last.out")" "AC-007: an invalid stored zdr prints no value"
assert_contains "$(cat "$tmpd/last.err")" "maybe" "AC-007: get zdr names the invalid value"
assert_contains "$(cat "$tmpd/last.err")" "$zinv" "AC-007: get zdr names the path"
zdup="$tmpd/zdr-dup.conf"
printf '[pistack]\nversion = 2\nzdr = on\nzdr = maybe\n' >"$zdup"
set +e
ICHY_SETUP_CONFIG="$zdup" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-007: validate fails when a duplicate zdr value is invalid"
assert_contains "$(cat "$tmpd/last.err")" "invalid zdr: maybe" "AC-007: validate reports the invalid duplicate"
# An invalid stored zdr is not rewritten by reads and is treated as on for the exclusion.
assert_eq "$kept_z" "$(zpool "$zinv" "$zdr_pi")" "AC-007: an invalid stored zdr still drops unsupported entries"
assert_contains "$(ICHY_SETUP_CONFIG="$zinv" bash "$S" show)" "zdr: maybe (invalid)" "AC-007: show does not hide an invalid zdr"

# A zdr key without a value and an invalid value among duplicates are invalid:
# validate and show report them, and the exclusion stays on.
zempty="$tmpd/zdr-no-value.conf"
printf '[pistack]\nversion = 2\nzdr\n[pi]\nmodel = commandcode/claude-fable-5\nmodel = commandcode/claude-sonnet-5\n' >"$zempty"
set +e
ICHY_SETUP_CONFIG="$zempty" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "a zdr key without a value fails validate"
assert_contains "$(cat "$tmpd/last.err")" "invalid zdr:" "validate reports a zdr key without a value"
assert_contains "$(ICHY_SETUP_CONFIG="$zempty" bash "$S" show)" "(invalid)" "show reports a zdr key without a value as invalid"
assert_eq "commandcode/claude-sonnet-5" "$(zpool "$zempty" "$zdr_pi")" "a zdr key without a value still drops unsupported entries"
zdupoff="$tmpd/zdr-dup-off.conf"
printf '[pistack]\nversion = 2\nzdr = maybe\nzdr = off\n[pi]\nmodel = commandcode/claude-fable-5\nmodel = commandcode/claude-sonnet-5\n' >"$zdupoff"
set +e
ICHY_SETUP_CONFIG="$zdupoff" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "an invalid duplicate before zdr off fails validate"
assert_eq "commandcode/claude-sonnet-5" "$(zpool "$zdupoff" "$zdr_pi")" "an invalid duplicate before zdr off keeps the exclusion on in get pool"
assert_eq "commandcode/claude-sonnet-5" "$(ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zdupoff" bash "$S" list)" "an invalid duplicate before zdr off keeps the exclusion on in list"

# AC-010: every entry removed reads as unset (exit 1)
zonly="$tmpd/zdr-only.conf"
printf '[pistack]\nversion = 2\n[pi]\nmodel = commandcode/claude-fable-5\nmodel = commandcode/typesafe/jev\n' >"$zonly"
for args in "get pool" "list"; do
  set +e
  # shellcheck disable=SC2086
  ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zonly" bash "$S" $args >"$tmpd/last.out" 2>"$tmpd/last.err"
  ec=$?
  set -e
  assert_status 1 "$ec" "AC-010: ZDR removes every entry and $args is unset"
  assert_eq "" "$(cat "$tmpd/last.out")" "AC-010: all-removed $args prints nothing"
done
# AC-010: unset and set --pool leave zdr in place
ICHY_SETUP_CONFIG="$zboth" bash "$S" unset >/dev/null
assert_eq "off" "$(ICHY_SETUP_CONFIG="$zboth" bash "$S" get zdr)" "AC-010: unset leaves zdr in place"
ICHY_SETUP_CONFIG="$zboth" bash "$S" set --pool 'p/q' >/dev/null
assert_eq "off" "$(ICHY_SETUP_CONFIG="$zboth" bash "$S" get zdr)" "AC-010: set --pool leaves zdr in place"

# AC-006: show prints the stored entries even when ZDR is on
show_z="$(ICHY_SETUP_CONFIG="$zconf" bash "$S" show)"
assert_contains "$show_z" "  2. commandcode/claude-fable-5" "show keeps unsupported entries with ZDR on"
assert_contains "$show_z" "  7. commandcode/typesafe/jev-1.14.0" "show keeps every stored entry with ZDR on"

# AC-009: set --check refuses ZDR-unsupported entries when ZDR is on
zcheck="$tmpd/zdr-check.conf"
set +e
ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zcheck" bash "$S" set --pool 'commandcode/claude-fable-5,commandcode/claude-sonnet-5' --check >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-009: set --check refuses a ZDR-unsupported entry when zdr is unset"
assert_contains "$(cat "$tmpd/last.err")" "ZDR" "AC-009: set --check names ZDR"
assert_contains "$(cat "$tmpd/last.err")" "nothing was written" "AC-009: set --check says nothing was written"
[[ ! -e "$zcheck" ]] || fail "AC-009: a refused set --check creates no config"
ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zoff" bash "$S" set --pool 'commandcode/claude-fable-5,commandcode/claude-sonnet-5' --check >/dev/null ||
  fail "AC-009: set --check accepts the entries when zdr is off"
assert_eq "commandcode/claude-fable-5,commandcode/claude-sonnet-5" "$(zpool "$zoff" "$zdr_pi")" "AC-009: zdr off makes set --check write the entries"
zcheck2="$tmpd/zdr-check2.conf"
ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zcheck2" bash "$S" set --zdr off --pool 'commandcode/claude-fable-5' --check >/dev/null ||
  fail "AC-009: --zdr off in the same set lets --check accept the entry"
assert_eq "off" "$(git config -f "$zcheck2" --get pistack.zdr)" "AC-009: the same set writes zdr off"
assert_eq "commandcode/claude-fable-5" "$(git config -f "$zcheck2" --get pi.model)" "AC-009: the same set writes the pool"
zcheck3="$tmpd/zdr-check3.conf"
cp "$zoff" "$zcheck3"
before_check3="$(cksum <"$zcheck3")"
set +e
ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zcheck3" bash "$S" set --zdr on --pool 'commandcode/claude-fable-5' --check >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-009: --zdr on in the same set makes --check refuse the entry"
assert_eq "$before_check3" "$(cksum <"$zcheck3")" "AC-009: the refused set --zdr on --check writes nothing"
ICHY_PI="$zdr_pi" ICHY_SETUP_CONFIG="$zcheck2" bash "$S" set --pool 'commandcode/typesafe/jev' >/dev/null ||
  fail "AC-009: set without --check writes even when ZDR is on"
assert_eq "commandcode/typesafe/jev" "$(git config -f "$zcheck2" --get pi.model)" \
  "AC-009: set without --check stores a ZDR-unsupported entry when ZDR is on"

# AC-012: zdr is resolved without python3 and without the settings file
if grep -q 'enableZDR' "$S"; then fail "AC-012: the script still reads commandcode.enableZDR"; fi

# --- language (AC-001 .. AC-007) ---------------------------------------------
lang="$tmpd/lang.conf"
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get language)" "AC-001: missing config get language is ja"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --pool 'alpha/a-1,beta/b-1' --cursor-pool s1 --claude-pool c1 >/dev/null
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get language)" "AC-001: unset language key is ja"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language en >/dev/null
assert_eq "en" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get language)" "AC-002: set --language en then get language"
assert_eq "en" "$(git config -f "$lang" --get pistack.language)" "AC-002: pistack.language is en"
assert_eq "alpha/a-1,beta/b-1" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get pool)" "AC-002: pool is kept"
assert_eq "s1" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get cursor_pool)" "AC-002: cursor_pool is kept"
assert_eq "c1" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get claude_pool)" "AC-002: claude_pool is kept"
before_lang="$(cksum <"$lang")"
expect_status 2 "AC-003: set --language fr is refused" set --language fr
# expect_status uses the default ICHY_SETUP_CONFIG; rerun against the language file
set +e
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language fr >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-003: set --language fr exits 2"
assert_eq "$before_lang" "$(cksum <"$lang")" "AC-003: refused language leaves the file unchanged"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language "" >/dev/null
assert_eq "" "$(git config -f "$lang" --get pistack.language || true)" "AC-004: empty --language deletes the key"
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$lang" bash "$S" get language)" "AC-004: get language returns to ja"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language en >/dev/null
show_en="$(ICHY_SETUP_CONFIG="$lang" bash "$S" show)"
assert_contains "$show_en" "language: en" "AC-005: show prints language en"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language "" >/dev/null
show_ja="$(ICHY_SETUP_CONFIG="$lang" bash "$S" show)"
assert_contains "$show_ja" "language: ja" "AC-005: show prints ja when unset"
assert_contains "$show_ja" "default" "AC-005: show says the unset language is the default"
# AC-006: validate
ICHY_SETUP_CONFIG="$lang" bash "$S" validate >/dev/null || fail "AC-006: unset language validates"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language ja >/dev/null
ICHY_SETUP_CONFIG="$lang" bash "$S" validate >/dev/null || fail "AC-006: language ja validates"
ICHY_SETUP_CONFIG="$lang" bash "$S" set --language en >/dev/null
ICHY_SETUP_CONFIG="$lang" bash "$S" validate >/dev/null || fail "AC-006: language en validates"
git config -f "$lang" pistack.language fr
set +e
ICHY_SETUP_CONFIG="$lang" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-006: language fr fails validate"
assert_contains "$(cat "$tmpd/last.err")" "invalid language: fr" "AC-006: validate names the invalid language"
set +e
ICHY_SETUP_CONFIG="$lang" bash "$S" get language >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "invalid stored language fails get language"
assert_contains "$(cat "$tmpd/last.err")" "fr" "get language names the invalid value"
assert_contains "$(cat "$tmpd/last.err")" "$lang" "get language names the path"
show_bad="$(ICHY_SETUP_CONFIG="$lang" bash "$S" show)"
assert_contains "$show_bad" "language: fr" "show prints an invalid language"
assert_contains "$show_bad" "invalid" "show says the stored language is invalid"
# A language key without a value is invalid: validate, show and get language agree.
lnoval="$tmpd/lang-no-value.conf"
printf '[pistack]\nversion = 2\nlanguage\n' >"$lnoval"
set +e
ICHY_SETUP_CONFIG="$lnoval" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "a language key without a value fails validate"
assert_contains "$(cat "$tmpd/last.err")" "invalid language:" "validate reports a language key without a value"
assert_eq "" "$(cat "$tmpd/last.out")" "validate prints no ok for a language key without a value"
show_noval="$(ICHY_SETUP_CONFIG="$lnoval" bash "$S" show)"
assert_contains "$(grep '^language:' <<<"$show_noval")" "(invalid)" "show reports a language key without a value as invalid"
set +e
ICHY_SETUP_CONFIG="$lnoval" bash "$S" get language >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "a language key without a value fails get language"
assert_eq "" "$(cat "$tmpd/last.out")" "a language key without a value prints no language"
ldup="$tmpd/lang-no-value-dup.conf"
printf '[pistack]\nversion = 2\nlanguage\nlanguage = en\n' >"$ldup"
set +e
ICHY_SETUP_CONFIG="$ldup" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "a language key without a value before language en fails validate"
assert_contains "$(cat "$tmpd/last.err")" "invalid language:" "validate reports the valueless duplicate language"
# AC-007: syntax error does not fall back to ja
printf '[pistack]\n\tversion = 2\n\tlanguage = en\n[cursor\n' >"$tmpd/lang-syntax.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/lang-syntax.conf" bash "$S" get language >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-007: syntax error get language exits 2"
assert_eq "" "$(cat "$tmpd/last.out")" "AC-007: syntax error prints no language"
# v0 and unsupported versions read as ja
printf 'pool=a/b\n' >"$tmpd/lang-v0.conf"
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$tmpd/lang-v0.conf" bash "$S" get language 2>/dev/null)" "v0 get language is ja"
printf '[pistack]\n\tversion = 9\n\tlanguage = en\n' >"$tmpd/lang-v9.conf"
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$tmpd/lang-v9.conf" bash "$S" get language 2>/dev/null)" "unsupported version get language is ja"
# language and a list can be set together; --language alone is enough
lang2="$tmpd/lang2.conf"
ICHY_SETUP_CONFIG="$lang2" bash "$S" set --language ja --pool 'p/q' >/dev/null
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$lang2" bash "$S" get language)" "set --language with --pool writes language"
assert_eq "p/q" "$(ICHY_SETUP_CONFIG="$lang2" bash "$S" get pool)" "set --language with --pool writes the pool"
# unset does not clear language
ICHY_SETUP_CONFIG="$lang2" bash "$S" unset >/dev/null
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$lang2" bash "$S" get language)" "unset leaves language in place"
# duplicate pistack.language keys: set/unset normalize; validate reports every invalid value
dup="$tmpd/lang-dup.conf"
printf '%s\n' '[pistack]' $'\tversion = 2' $'\tlanguage = en' $'\tlanguage = ja' >"$dup"
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$dup" bash "$S" get language)" "duplicate language get uses the last value"
ICHY_SETUP_CONFIG="$dup" bash "$S" set --language en >/dev/null
assert_eq "en" "$(git config -f "$dup" --get-all pistack.language)" "set --language en collapses duplicate language keys"
assert_eq "en" "$(ICHY_SETUP_CONFIG="$dup" bash "$S" get language)" "set --language en after duplicates"
printf '%s\n' '[pistack]' $'\tversion = 2' $'\tlanguage = en' $'\tlanguage = ja' >"$dup"
ICHY_SETUP_CONFIG="$dup" bash "$S" set --language "" >/dev/null
assert_eq "" "$(git config -f "$dup" --get-all pistack.language || true)" "set --language empty deletes every duplicate language key"
assert_eq "ja" "$(ICHY_SETUP_CONFIG="$dup" bash "$S" get language)" "get language after deleting duplicates is ja"
printf '%s\n' '[pistack]' $'\tversion = 2' $'\tlanguage = fr' $'\tlanguage = en' >"$dup"
set +e
ICHY_SETUP_CONFIG="$dup" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "validate fails when any duplicate language value is invalid"
assert_contains "$(cat "$tmpd/last.err")" "invalid language: fr" "validate reports the invalid duplicate language value"
set +e
ICHY_SETUP_CONFIG="$dup" bash "$S" get language >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "get language fails when any duplicate language value is invalid"
assert_contains "$(cat "$tmpd/last.err")" "fr" "get language names the invalid duplicate value"
show_dup="$(ICHY_SETUP_CONFIG="$dup" bash "$S" show)"
assert_contains "$show_dup" "language: fr (invalid)" "show reports the invalid duplicate language value"
assert_not_contains "$show_dup" "language: en" "show does not hide the invalid duplicate language value"

# --- max_effort (AC-001 .. AC-009) -------------------------------------------
me="$tmpd/max-effort.conf"
assert_eq "high" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get max_effort)" "AC-001: missing config get max_effort is high"
ICHY_SETUP_CONFIG="$me" bash "$S" set --pool 'alpha/a-1,beta/b-1' --cursor-pool s1 --claude-pool c1 --language en >/dev/null
assert_eq "high" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get max_effort)" "AC-001: unset max_effort key is high"
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort medium >/dev/null
assert_eq "medium" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get max_effort)" "AC-002: set --max-effort medium then get max_effort"
grep -q $'^[[:space:]]*max_effort = medium$' "$me" || fail "AC-002: pistack.max_effort is medium"
assert_eq "alpha/a-1,beta/b-1" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get pool)" "AC-002: pool is kept"
assert_eq "s1" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get cursor_pool)" "AC-002: cursor_pool is kept"
assert_eq "c1" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get claude_pool)" "AC-002: claude_pool is kept"
assert_eq "en" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get language)" "AC-002: language is kept"
for level in off none minimal low medium high xhigh max; do
  ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort "$level" >/dev/null
  assert_eq "$level" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get max_effort)" "AC-003: set --max-effort $level roundtrips"
done
before_me="$(cksum <"$me")"
set +e
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort turbo >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-004: set --max-effort turbo exits 2"
assert_eq "$before_me" "$(cksum <"$me")" "AC-004: refused max_effort leaves the file unchanged"
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort medium >/dev/null
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort "" >/dev/null
grep -q 'max_effort' "$me" && fail "AC-005: empty --max-effort deletes the key"
assert_eq "high" "$(ICHY_SETUP_CONFIG="$me" bash "$S" get max_effort)" "AC-005: get max_effort returns to high"
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort medium >/dev/null
show_me="$(ICHY_SETUP_CONFIG="$me" bash "$S" show)"
assert_contains "$show_me" "max_effort: medium" "AC-006: show prints max_effort medium"
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort "" >/dev/null
show_me_unset="$(ICHY_SETUP_CONFIG="$me" bash "$S" show)"
assert_contains "$show_me_unset" "max_effort: high" "AC-006: show prints high when unset"
assert_contains "$show_me_unset" "default" "AC-006: show says the unset max_effort is the default"
ICHY_SETUP_CONFIG="$me" bash "$S" validate >/dev/null || fail "AC-007: unset max_effort validates"
ICHY_SETUP_CONFIG="$me" bash "$S" set --max-effort high >/dev/null
ICHY_SETUP_CONFIG="$me" bash "$S" validate >/dev/null || fail "AC-007: max_effort high validates"
printf '[pistack]\n\tversion = 2\n\tmax_effort = turbo\n\tlanguage = en\n[pi]\n\tmodel = alpha/a-1\n\tmodel = beta/b-1\n[cursor]\n\tmodel = s1\n[claude]\n\tmodel = c1\n' >"$me"
set +e
ICHY_SETUP_CONFIG="$me" bash "$S" validate >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-007: max_effort turbo fails validate"
assert_contains "$(cat "$tmpd/last.err")" "invalid max_effort: turbo" "AC-007: validate names the invalid max_effort"
set +e
ICHY_SETUP_CONFIG="$me" bash "$S" get max_effort >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-008: invalid stored max_effort fails get max_effort"
assert_contains "$(cat "$tmpd/last.err")" "turbo" "AC-008: get max_effort names the invalid value"
assert_contains "$(cat "$tmpd/last.err")" "$me" "AC-008: get max_effort names the path"
show_me_bad="$(ICHY_SETUP_CONFIG="$me" bash "$S" show)"
assert_contains "$show_me_bad" "max_effort: turbo" "AC-006: show prints an invalid max_effort"
assert_contains "$show_me_bad" "invalid" "AC-006: show says the stored max_effort is invalid"
printf '[pistack]\n\tversion = 2\n\tmax_effort = medium\n[cursor\n' >"$tmpd/me-syntax.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/me-syntax.conf" bash "$S" get max_effort >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "AC-008: syntax error get max_effort exits 2"
assert_eq "" "$(cat "$tmpd/last.out")" "AC-008: syntax error prints no max_effort"
printf 'pool=a/b\n' >"$tmpd/me-v0.conf"
assert_eq "high" "$(ICHY_SETUP_CONFIG="$tmpd/me-v0.conf" bash "$S" get max_effort 2>/dev/null)" "v0 get max_effort is high"
printf '[pistack]\n\tversion = 9\n\tmax_effort = medium\n' >"$tmpd/me-v9.conf"
assert_eq "high" "$(ICHY_SETUP_CONFIG="$tmpd/me-v9.conf" bash "$S" get max_effort 2>/dev/null)" "unsupported version get max_effort is high"
me2="$tmpd/max-effort2.conf"
ICHY_SETUP_CONFIG="$me2" bash "$S" set --max-effort medium --pool 'p/q' --language ja >/dev/null
assert_eq "medium" "$(ICHY_SETUP_CONFIG="$me2" bash "$S" get max_effort)" "set --max-effort with --pool writes max_effort"
assert_eq "p/q" "$(ICHY_SETUP_CONFIG="$me2" bash "$S" get pool)" "set --max-effort with --pool writes the pool"
ICHY_SETUP_CONFIG="$me2" bash "$S" unset >/dev/null
assert_eq "medium" "$(ICHY_SETUP_CONFIG="$me2" bash "$S" get max_effort)" "AC-009: unset leaves max_effort in place"
grep -q $'^[[:space:]]*max_effort = medium$' "$me2" || fail "AC-009: unset keeps the max_effort key"
dup_me="$tmpd/me-dup.conf"
printf '%s\n' '[pistack]' $'\tversion = 2' $'\tmax_effort = high' $'\tmax_effort = medium' >"$dup_me"
assert_eq "medium" "$(ICHY_SETUP_CONFIG="$dup_me" bash "$S" get max_effort)" "duplicate max_effort get uses the last value"
printf '%s\n' '[pistack]' $'\tversion = 2' $'\tmax_effort = turbo' $'\tmax_effort = high' >"$dup_me"
set +e
ICHY_SETUP_CONFIG="$dup_me" bash "$S" get max_effort >"$tmpd/last.out" 2>"$tmpd/last.err"
ec=$?
set -e
assert_status 2 "$ec" "get max_effort fails when any duplicate max_effort value is invalid"
assert_contains "$(cat "$tmpd/last.err")" "turbo" "get max_effort names the invalid duplicate value"

# --- max_effort follows git config comments and quoting ----------------------
check_max_effort_git_syntax() { # <name> <contents>
  local f="$tmpd/max-effort-git-$1.conf"
  printf '%s' "$2" >"$f"
  assert_eq "medium" "$(ICHY_SETUP_CONFIG="$f" bash "$S" get max_effort)" "max_effort with $1 get max_effort is medium"
  assert_eq "en" "$(ICHY_SETUP_CONFIG="$f" bash "$S" get language)" "max_effort with $1 get language is en"
  ICHY_SETUP_CONFIG="$f" bash "$S" validate >/dev/null || fail "max_effort with $1 validates"
  assert_contains "$(ICHY_SETUP_CONFIG="$f" bash "$S" show)" "max_effort: medium" "max_effort with $1 show prints medium"
}
check_max_effort_git_syntax inline $'[pistack]\n\tversion = 2\n\tmax_effort = medium # cost cap\n\tlanguage = en\n'
check_max_effort_git_syntax semicolon $'[pistack]\n\tversion = 2\n\tmax_effort = medium ; cost cap\n\tlanguage = en\n'
check_max_effort_git_syntax quoted $'[pistack]\n\tversion = 2\n\tmax_effort = "medium"\n\tlanguage = en\n'
check_max_effort_git_syntax section-comment $'[pistack] # comment\n\tversion = 2\n\tmax_effort = medium\n\tlanguage = en\n'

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
