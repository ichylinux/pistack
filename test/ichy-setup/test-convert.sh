#!/usr/bin/env bash
# ichy-models.sh の v1 の読み取りと、v1 から v2 への変換（convert）の契約テスト。
# 層: unit（一時の設定ファイル）と integration（一時のストアと cloud-models-conf.sh の同期）。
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

fail() {
  echo "test-convert: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg (missing: $needle)"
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
base_path="$PATH"
export PATH="$tmpd/bin:$PATH"

notice="ichy-models: $cfg has old format v1; its lists are read, but set and unset need format v2 (run: ichy-models.sh convert)"

# --- v1 is read, never written -------------------------------------------------
printf '%s\n' '# note' 'version=1' '[pi]' 'pool=a/b , c/d:tee' '[cursor]' 'cursor_pool=s1, s2 ,s3' \
  '[claude]' '# keep' 'claude_pool= opus , sonnet' >"$cfg"
sum="$(cksum <"$cfg")"
while IFS='|' read -r args want; do
  # shellcheck disable=SC2086
  run 0 $args
  assert_eq "$want" "$(cat "$tmpd/out")" "v1: $args prints the list"
  assert_eq "$notice" "$(cat "$tmpd/err")" "v1: $args names convert once"
done <<'READS'
list|a/b,c/d:tee
list --host cursor|s1,s2,s3
list --host claude|opus,sonnet
get pool|a/b,c/d:tee
get cursor_pool|s1,s2,s3
get claude_pool|opus,sonnet
READS
run 0 show
assert_eq "$notice" "$(cat "$tmpd/err")" "v1: show names convert once"
assert_contains "$(cat "$tmpd/out")" $'\nstatus: found (old format v1; run: ichy-models.sh convert)\n' "v1: show marks the format"
assert_contains "$(cat "$tmpd/out")" "2. " "v1: show prints the entries"
run 2 validate
assert_eq "old format v1 (run: ichy-models.sh convert): $cfg" "$(cat "$tmpd/err")" "v1: validate names convert"
assert_eq "" "$(cat "$tmpd/out")" "v1: validate prints no ok"
run 0 range reviewer
run 0 path
assert_eq "$sum" "$(cksum <"$cfg")" "v1: reads leave the file"
[[ ! -e "$tmpd/mv-called" ]] || fail "v1: a read command replaced the file"

for args in "set --cursor-pool x" "unset" "unset --host cursor"; do
  # shellcheck disable=SC2086
  run 2 $args
  assert_eq "ichy-models: $cfg has old format v1; convert it first (run: ichy-models.sh convert); nothing was written" \
    "$(cat "$tmpd/err")" "v1: $args is refused"
  assert_eq "" "$(cat "$tmpd/out")" "v1: $args prints no success"
  assert_eq "$sum" "$(cksum <"$cfg")" "v1: $args leaves the file"
  no_leftover "v1: $args"
done
[[ ! -e "$tmpd/mv-called" ]] || fail "v1: a refused write replaced the file"

# headerless keys belong to the section that owns them, and an invalid list is reported
printf 'version=1\npool=a/b\ncursor_pool=s1\nclaude_pool=c1\n' >"$cfg"
for pair in pool=a/b cursor_pool=s1 claude_pool=c1; do
  run 0 get "${pair%%=*}"
  assert_eq "${pair#*=}" "$(cat "$tmpd/out")" "v1: a headerless ${pair%%=*} is read"
done
printf 'version=1\n[pi]\npool=$(id)\n' >"$cfg"
run 2 get pool
assert_eq "" "$(cat "$tmpd/out")" "v1: get prints no invalid list"
run 2 validate
assert_eq "invalid pool: \$(id)"$'\n'"old format v1 (run: ichy-models.sh convert): $cfg" "$(cat "$tmpd/err")" \
  "v1: validate reports the list and the format"

# --- convert keeps every entry, in order ----------------------------------------
list="cursor/composer-2-5:fast,openrouter/~z-ai/glm-latest:tee,cursor/gemini-4@300k,openrouter/deepseek/deepseek-v4.1"
n=5
while [[ $n -le 39 ]]; do
  list="$list,prov-$((n % 7))/model-$((40 - n))"
  n=$((n + 1))
done
printf '# mine\nversion=1\n[pi]\npool=%s\n[cursor]\ncursor_pool=s2, s1\n[claude]\nclaude_pool=opus,sonnet,haiku\n' "$list" >"$cfg"
# convert sorts each list (LC_ALL=C), keeps duplicates; compare with the sorted before.
sorted() { tr ',' '\n' | LC_ALL=C sort | paste -sd, -; }
before=""
for field in pool cursor_pool claude_pool; do
  run 0 get "$field"
  before="$before$(sorted <"$tmpd/out")|"
done
rm -f "$tmpd/mv-called"
run 0 convert
assert_eq "converted: $cfg (v1 -> v2)"$'\n'"models: pool=39 cursor_pool=2 claude_pool=3" "$(cat "$tmpd/out")" "convert reports the counts"
assert_eq "" "$(cat "$tmpd/err")" "convert prints no warning"
after=""
for field in pool cursor_pool claude_pool; do
  run 0 get "$field"
  after="$after$(cat "$tmpd/out")|"
  assert_eq "" "$(cat "$tmpd/err")" "v2: get $field prints no notice"
done
assert_eq "$before" "$after" "the lists are the same entries before and after, sorted"
assert_eq "$(printf '%s' "$list" | sorted)" "$(git config -f "$cfg" --get-all pi.model | paste -sd, -)" "git reads the converted list, sorted"
run 0 validate
assert_contains "$(cat "$tmpd/out")" "ok:" "the converted file is valid"
no_leftover "convert"
# a second run writes nothing, and --host changes nothing
rm -f "$tmpd/mv-called"
sum="$(cksum <"$cfg")"
run 0 convert --host claude
assert_eq "already v2: $cfg" "$(cat "$tmpd/out")" "convert on v2 says so"
assert_eq "$sum" "$(cksum <"$cfg")" "convert on v2 leaves the file"
[[ ! -e "$tmpd/mv-called" ]] || fail "convert on v2 replaced the file"

# --- every kind of line -----------------------------------------------------------
cat >"$cfg" <<'V1'
# top
pool=x/overridden

  ; semi
pool=h/one, h/two:tee
version=1
an odd line \
[pi]
	# in pi
implementer_pool=r/1
pdm_model=m
other=1
cursor_pool=wrong-section
[custom]
[cursor]  
cursor_pool=old
cursor_pool=s1 , s2,s1
[claude]
claude_pool=c1
claude_pool=
[pi]
version=1

# end

V1
cat >"$tmpd/want" <<'V2'
# top
# v1: pool=x/overridden

  ; semi
[pi]
	model = h/one
	model = h/two:tee
[pistack]
	version = 2
# v1: an odd line \
[pi]
	# in pi
# v1: implementer_pool=r/1
# v1: pdm_model=m
# v1: other=1
# v1: cursor_pool=wrong-section
# v1: [custom]
[cursor]  
# v1: cursor_pool=old
	model = s1
	model = s1
	model = s2
[claude]
# v1: claude_pool=c1
[pi]
# v1: version=1

# end

V2
run 0 convert
cmp "$cfg" "$tmpd/want" || fail "convert maps every kind of line"
assert_contains "$(cat "$tmpd/out")" "models: pool=2 cursor_pool=3 claude_pool=0" "convert counts what v1 read"
run 0 get cursor_pool
assert_eq "s1,s1,s2" "$(cat "$tmpd/out")" "convert keeps a repeated entry, sorted"
run 1 get claude_pool
run 0 validate

# a v1 file without a list
printf 'version=1\n[pi]\n' >"$cfg"
run 0 convert
assert_contains "$(cat "$tmpd/out")" "models: pool=0 cursor_pool=0 claude_pool=0" "convert accepts a v1 without lists"
run 1 list
run 0 validate
assert_contains "$(cat "$tmpd/out")" "ok:" "a converted v1 without lists is valid"

# a missing file is not created
cfg="$tmpd/none.conf"
run 0 convert
assert_eq "no config: $cfg" "$(cat "$tmpd/out")" "convert reports a missing config"
[[ ! -e "$cfg" ]] || fail "convert creates no config"
cfg="$tmpd/models.conf"

# --- what convert refuses ------------------------------------------------------------
refused() { # <needle in stderr> <label>
  local before
  before="$(cksum <"$cfg")"
  rm -f "$tmpd/mv-called"
  run 2 convert
  assert_contains "$(cat "$tmpd/err")" "$1" "convert refuses $2"
  assert_contains "$(cat "$tmpd/err")" "; nothing was written" "convert writes nothing for $2"
  assert_eq "" "$(cat "$tmpd/out")" "convert prints no success for $2"
  [[ ! -e "$tmpd/mv-called" ]] || fail "convert replaced the file for $2"
  assert_eq "$before" "$(cksum <"$cfg")" "convert leaves the file for $2"
  no_leftover "convert on $2"
}
printf '[pi]\npool=a/b\n' >"$cfg"
refused "$cfg has old format v0; it is not converted (rebuild the list with ichy-setup); nothing was written" "v0"
printf 'version=3\n[pi]\npool=a/b\n' >"$cfg"
refused "unsupported format version 3 in $cfg; nothing was written" "an unsupported version"
printf 'version=1\nversion=1\n[pi]\npool=a/b\n' >"$cfg"
refused "unsupported format version invalid in $cfg" "a repeated version"
printf 'version=1\n[pi]\npool=a/b\n[cursor]\ncursor_pool=s1,,s2\n' >"$cfg"
refused "invalid cursor_pool: s1,,s2; nothing was written" "an invalid list"
printf 'version=1\n[pi]\npool=a/b\n' >"$cfg"
sum="$(cksum <"$cfg")"
run 2 convert extra
run 2 convert --check
assert_eq "$sum" "$(cksum <"$cfg")" "convert takes no arguments"

# a read error in the middle of the file is not the end of it
cat >"$tmpd/bin/cat" <<STUB
#!/usr/bin/env bash
target=""
for a in "\$@"; do target="\$a"; done
if [[ -n "\${FAIL_READ_FILE:-}" && "\$target" == "\$FAIL_READ_FILE" ]]; then
  printf 'version=1\n[pi]\npool=a/b\n'
  exit 1
fi
exec "$(command -v cat)" "\$@"
STUB
chmod +x "$tmpd/bin/cat"
printf 'version=1\n[pi]\npool=a/b\n[claude]\nclaude_pool=opus\n' >"$cfg"
export FAIL_READ_FILE="$cfg"
refused "cannot read $cfg" "a read error in the middle"
unset FAIL_READ_FILE
if [[ "$(id -u)" -ne 0 ]]; then
  sum="$(cksum <"$cfg")"
  chmod 000 "$cfg"
  run 2 convert
  chmod 600 "$cfg"
  assert_contains "$(cat "$tmpd/err")" "cannot read $cfg; nothing was written" "convert refuses an unreadable file"
  assert_eq "$sum" "$(cksum <"$cfg")" "convert leaves an unreadable file"
fi
cfg="$tmpd/dir.conf"
mkdir "$cfg"
run 2 convert
assert_contains "$(cat "$tmpd/err")" "$cfg is not a regular file; nothing was written" "convert refuses a directory"
[[ -z "$(ls -A "$cfg")" ]] || fail "convert writes nothing into a directory"
cfg="$tmpd/models.conf"

# --- a failure on the way leaves the v1 file --------------------------------------------
sum="$(cksum <"$cfg")"
export FAIL_MV=1
run 2 convert
unset FAIL_MV
assert_contains "$(cat "$tmpd/err")" "nothing was written" "a failed replacement is reported"
assert_eq "" "$(cat "$tmpd/out")" "a failed replacement prints no success"
assert_eq "$sum" "$(cksum <"$cfg")" "a failed replacement leaves the file"
no_leftover "a failed replacement"
# the file read back misses one entry
cat >"$tmpd/bin/git" <<STUB
#!/usr/bin/env bash
if [[ -n "\${DROP_ENTRY:-}" ]]; then
  "$(command -v git)" "\$@" | tr '\n\000' '\001\n' | grep -v "\$DROP_ENTRY" | tr '\001\n' '\n\000'
  exit 0
fi
exec "$(command -v git)" "\$@"
STUB
chmod +x "$tmpd/bin/git"
export DROP_ENTRY=opus
refused "the converted claude_pool differs" "a file that reads back differently"
unset DROP_ENTRY
rm -f "$tmpd/bin/git"

# --- a symlinked v1: the link becomes a file, the target stays ------------------------------
printf 'version=1\n[pi]\npool=a/b\n' >"$tmpd/target.conf"
sum="$(cksum <"$tmpd/target.conf")"
cfg="$tmpd/link.conf"
ln -s target.conf "$cfg"
run 0 convert
[[ -f "$cfg" && ! -L "$cfg" ]] || fail "convert replaces the link with a file"
run 0 get pool
assert_eq "a/b" "$(cat "$tmpd/out")" "the converted link holds the list"
assert_eq "$sum" "$(cksum <"$tmpd/target.conf")" "convert leaves the link target"

# --- Cursor Cloud: the store gets the converted file -------------------------------------------
export PATH="$base_path"
store="$tmpd/store/pistack/models.conf"
mkdir -p "$(dirname "$store")"
printf 'version=1\n[pi]\npool=a/b,c/d\n' >"$store"
cloud() { # <args...>
  env ICHY_CLOUD_MODELS_PULL=1 ICHY_CLOUD_MODELS_PUSH=1 ICHY_CLOUD_MODELS_STORE="$store" \
    XDG_CONFIG_HOME="$tmpd/xdg" bash "$S" "$@"
}
cloud convert >"$tmpd/out" 2>"$tmpd/err" || fail "convert with a store: $(cat "$tmpd/err")"
assert_contains "$(cat "$tmpd/out")" "models: pool=2 cursor_pool=0 claude_pool=0" "convert reads the store first"
assert_eq "a/b,c/d" "$(git config -f "$store" --get-all pi.model | paste -sd, -)" "the store holds v2"
cloud get pool >"$tmpd/out" 2>"$tmpd/err"
assert_eq "a/b,c/d" "$(cat "$tmpd/out")" "get after convert reads v2 from the store"
assert_eq 1 "$(wc -l <"$tmpd/out" | tr -d ' ')" "get after convert prints the list only"
[[ "$(cat "$tmpd/out")" != *cloud-models-conf:* ]] || fail "get after convert stdout has no pull notice"
assert_contains "$(cat "$tmpd/err")" "cloud-models-conf: pull " "get after convert notices pull on stderr"
sum="$(cksum <"$store")"
cloud convert >"$tmpd/out" 2>/dev/null
assert_contains "$(cat "$tmpd/out")" "already v2:" "a second convert finds v2"
case "$(cat "$tmpd/out")" in
  *": push "*) fail "a second convert pushes nothing" ;;
esac
assert_eq "$sum" "$(cksum <"$store")" "a second convert leaves the store"

# an unsupported version is moved aside: the local file too, or set still refuses it
local_conf="$tmpd/xdg/pistack/models.conf"
printf '[pi]\n\tmodel = a/b\n' >"$store"
ec=0
cloud get pool >"$tmpd/out" 2>"$tmpd/err" || ec=$?
assert_eq 1 "$ec" "a store without [pistack] gives no list"
mv "$store" "$store.bak"
ec=0
cloud set --pool e/f >"$tmpd/out" 2>"$tmpd/err" || ec=$?
assert_eq 2 "$ec" "moving only the store aside leaves the local file"
mv "$local_conf" "$local_conf.bak"
cloud set --pool e/f >"$tmpd/out" 2>"$tmpd/err" || fail "set after moving both files aside: $(cat "$tmpd/err")"
assert_eq "e/f" "$(git config -f "$store" --get-all pi.model)" "the new list reaches the store"

echo "test-convert: OK"
