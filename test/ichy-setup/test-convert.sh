#!/usr/bin/env bash
# ichy-models.sh の v1 形式（未対応バージョン扱い）と、廃止した convert / migrate の契約テスト。
# 層: unit（一時の設定ファイル）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

# 外側の設定先と同期を持ち込まない（test-ichy-models.sh と同じ）。
unset ICHY_SETUP_CONFIG ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME ICHY_CLOUD_MODELS_STORE ICHY_CLOUD_MODELS_SYNC
export ICHY_CLOUD_MODELS_PULL=0 ICHY_CLOUD_MODELS_PUSH=0
export HOME="$tmpd/home"
export ICHY_SETUP_HOST=pi
export ICHY_PI="$tmpd/nope-pi"
unset CMD_ZDR COMMANDCODE_ZDR
export PI_CODING_AGENT_DIR="$tmpd/no-agent-dir"

fail() {
  echo "test-convert: FAIL: $*" >&2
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

# Run the script on $cfg. The output goes to $tmpd/out and $tmpd/err.
cfg="$tmpd/models.conf"
run() { # <expected status> <args...>
  local expected="$1" ec=0
  shift
  ICHY_SETUP_CONFIG="$cfg" bash "$S" "$@" >"$tmpd/out" 2>"$tmpd/err" </dev/null || ec=$?
  [[ "$ec" -eq "$expected" ]] || fail "$* (expected exit $expected, got $ec: $(cat "$tmpd/err"))"
}

no_leftover() { # <msg>
  local left
  left="$(find "$(dirname "$cfg")" -maxdepth 1 -name '.models.conf.*' | head -n 1)"
  [[ -z "$left" ]] || fail "$1 leaves no temporary file: $left"
}

# mv を呼んだら印を残す。FAIL_MV=1 なら失敗する。
mkdir -p "$tmpd/bin"
cat >"$tmpd/bin/mv" <<STUB
#!/usr/bin/env bash
: >"$tmpd/mv-called"
[[ -z "\${FAIL_MV:-}" ]] || exit 1
exec "$(command -v mv)" "\$@"
STUB
chmod +x "$tmpd/bin/mv"
export PATH="$tmpd/bin:$PATH"

fix_hint="set version = 2 under [pistack], or move the file aside and rebuild the list with ichy-setup"
notice="ichy-models: $cfg has unsupported format version 1; it is not read ($fix_hint)"

# --- v1 is unsupported like an unknown version: reads see no list ------------
printf '%s\n' '# note' 'version=1' '[pi]' 'pool=a/b , c/d:tee' '[cursor]' 'cursor_pool=s1, s2 ,s3' \
  '[claude]' '# keep' 'claude_pool= opus , sonnet' >"$cfg"
sum="$(cksum <"$cfg")"
while IFS= read -r args; do
  # shellcheck disable=SC2086
  run 1 $args
  assert_eq "" "$(cat "$tmpd/out")" "v1: $args prints no list"
  assert_eq "$notice" "$(cat "$tmpd/err")" "v1: $args warns once as an unsupported version"
done <<'READS'
list
list --host cursor
list --host claude
get pool
get cursor_pool
get claude_pool
READS
run 0 show
assert_eq "$notice" "$(cat "$tmpd/err")" "v1: show warns once as an unsupported version"
assert_contains "$(cat "$tmpd/out")" $'\nstatus: unsupported format version 1 ('"$fix_hint"$')\n' "v1: show marks the unsupported version"
assert_contains "$(cat "$tmpd/out")" "  -（未設定。" "v1: show prints no entries"
assert_not_contains "$(cat "$tmpd/out")" "a/b" "v1: show hides the old pool"
run 2 validate
assert_eq "" "$(cat "$tmpd/out")" "v1: validate prints no ok"
assert_eq "unsupported format version 1 (not read; $fix_hint): $cfg" "$(cat "$tmpd/err")" \
  "v1: validate reports the unsupported version and the path"
run 0 range reviewer
run 0 path
assert_eq "$sum" "$(cksum <"$cfg")" "v1: reads leave the file"
[[ ! -e "$tmpd/mv-called" ]] || fail "v1: a read command replaced the file"

for args in "set --pool x/y" "set --cursor-pool x" "unset" "unset --host cursor"; do
  # shellcheck disable=SC2086
  run 2 $args
  assert_eq "$notice"$'\n'"ichy-models: unsupported format version 1 in $cfg; nothing was written" \
    "$(cat "$tmpd/err")" "v1: $args is refused"
  assert_eq "" "$(cat "$tmpd/out")" "v1: $args prints no success"
  assert_eq "$sum" "$(cksum <"$cfg")" "v1: $args leaves the file"
  no_leftover "v1: $args"
done
[[ ! -e "$tmpd/mv-called" ]] || fail "v1: a refused write replaced the file"

# no old v1 parsing: a headerless key and an invalid-looking value are not read
printf 'version=1\npool=$(id)\ncursor_pool=s1\n' >"$cfg"
sum="$(cksum <"$cfg")"
run 1 get pool
assert_eq "" "$(cat "$tmpd/out")" "v1: get prints no old headerless value"
assert_eq "$notice" "$(cat "$tmpd/err")" "v1: the old headerless list is not read"
run 2 validate
assert_eq "unsupported format version 1 (not read; $fix_hint): $cfg" "$(cat "$tmpd/err")" \
  "v1: validate reports no invalid list from the old format"
assert_eq "$sum" "$(cksum <"$cfg")" "v1: the invalid-looking old file is left as it is"

# no list in a v1 file is still an unsupported version, not a silent unset
printf 'version=1\n[pi]\n' >"$cfg"
run 1 list
assert_eq "$notice" "$(cat "$tmpd/err")" "v1 without a list still warns"
# a repeated version=1 is invalid and still unsupported
printf 'version=1\nversion=1\n[pi]\npool=a/b\n' >"$cfg"
run 1 get pool
assert_contains "$(cat "$tmpd/err")" "has unsupported format version invalid; it is not read ($fix_hint)" \
  "a repeated v1 version is unsupported"

# --- convert is retired: exit 2, reads and writes nothing --------------------
retired="convert is retired"
check_convert_untouched() { # <label> <args...>
  local before="" label="$1"
  shift
  [[ -f "$cfg" ]] && before="$(cksum <"$cfg")"
  rm -f "$tmpd/mv-called"
  run 2 "$@"
  assert_eq "" "$(cat "$tmpd/out")" "convert prints no success ($label)"
  assert_contains "$(cat "$tmpd/err")" "$retired" "convert says it is retired ($label)"
  assert_not_contains "$(cat "$tmpd/err")" "v1 -> v2" "convert gives no conversion result ($label)"
  assert_not_contains "$(cat "$tmpd/err")" "already v2" "convert handles no v2 file ($label)"
  assert_not_contains "$(cat "$tmpd/err")" "no config" "convert handles no missing config ($label)"
  [[ ! -e "$tmpd/mv-called" ]] || fail "convert called mv ($label)"
  if [[ -e "$cfg" && ! -d "$cfg" ]]; then
    assert_eq "$before" "$(cksum <"$cfg")" "convert leaves the file ($label)"
  fi
  no_leftover "convert ($label)"
}

printf 'version=1\n[pi]\npool=a/b\n' >"$cfg"
check_convert_untouched v1 convert
check_convert_untouched "v1 with args" convert --host claude
check_convert_untouched "v1 with extra arg" convert extra

printf '[pistack]\n\tversion = 2\n[pi]\n\tmodel = a/b\n' >"$cfg"
check_convert_untouched v2 convert

printf '[pi]\npool=a/b\n' >"$cfg"
check_convert_untouched v0 convert

cfg="$tmpd/none.conf"
rm -f "$cfg"
check_convert_untouched missing convert
[[ ! -e "$cfg" ]] || fail "convert creates no config"

cfg="$tmpd/dir.conf"
mkdir "$cfg"
check_convert_untouched directory convert
[[ -z "$(ls -A "$cfg")" ]] || fail "convert writes nothing into a directory"
cfg="$tmpd/models.conf"

# --- migrate stays retired and gives no v1 convert guidance ------------------
printf 'version=1\n[pi]\npool=a/b\n' >"$cfg"
sum="$(cksum <"$cfg")"
run 2 migrate
assert_eq "" "$(cat "$tmpd/out")" "migrate prints nothing on stdout"
assert_contains "$(cat "$tmpd/err")" "migrate is retired" "migrate says it is retired"
assert_contains "$(cat "$tmpd/err")" "rebuild the list with ichy-setup" "migrate points to ichy-setup"
assert_not_contains "$(cat "$tmpd/err")" "ichy-models.sh convert" "migrate gives no convert guidance"
assert_not_contains "$(cat "$tmpd/err")" "v1 -> v2" "migrate gives no conversion guidance"
assert_eq "$sum" "$(cksum <"$cfg")" "migrate leaves the file byte for byte"
no_leftover "migrate"

echo "test-convert: OK"
