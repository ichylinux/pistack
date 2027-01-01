#!/usr/bin/env bash
# ichy-models.sh の machine_name: set / get / show / validate / unset / menu と、旧名の記録。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

unset ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME || true
export ICHY_CLOUD_MODELS_PULL=0 ICHY_CLOUD_MODELS_PUSH=0 HOME="$tmpd/home" ICHY_SETUP_HOST=claude
export ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-pi"
conf="$ICHY_SETUP_CONFIG"
mkdir -p "$HOME" "$tmpd/bin"
printf '#!/bin/sh\necho os-host\n' >"$tmpd/bin/hostname"
chmod +x "$tmpd/bin/hostname"
export PATH="$tmpd/bin:$PATH"

fail() {
  echo "test-machine-name: FAIL: $*" >&2
  exit 1
}
eq() { [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"; }
run() { # <args...>; sets OUT ERR CODE
  CODE=0
  OUT="$(bash "$S" "$@" 2>"$tmpd/err")" || CODE=$?
  ERR="$(cat "$tmpd/err")"
}
stored() { git config -f "$conf" --get-all "pistack.$1" | paste -sd, - || true; }
WARN='change it only while no pistack session is running on this host'

base() {
  printf '# top\n[pistack]\n\tversion = 2\n\tlanguage = en # lang\n\tmax_effort = low\n\tzdr = off\n[pi]\n\tmodel = a/b\n[claude]\n\tmodel = m\n# end\n' >"$conf"
}

# --- AC-001 ---
for form in two one; do
  base
  if [[ "$form" == two ]]; then run set --machine-name dev-pc; else run set --machine-name=dev-pc; fi
  eq 0 "$CODE" "AC-001 set ($form): $ERR"
  eq "updated: pool=a/b cursor_pool=- claude_pool=m" "$OUT" "AC-001 updated line"
  eq "ichy-models: machine name changed: os-host -> dev-pc; $WARN" "$ERR" "AC-001 notice"
  run get machine_name
  eq "0 dev-pc" "$CODE $OUT" "AC-001 get"
  eq dev-pc "$(git config -f <(sed '/max_effort/d' "$conf") --get pistack.machine-name)" "AC-001 stored"
  for pair in 'language en' 'max_effort low' 'zdr off' 'claude_pool m'; do
    eq "${pair#* }" "$(bash "$S" get "${pair%% *}")" "AC-001 keeps ${pair%% *}"
  done
  for line in '# top' '# end' $'\tlanguage = en # lang'; do
    grep -qxF -- "$line" "$conf" || fail "AC-001 lost the line: $line"
  done
done

# --- AC-002 ---
base
before="$(cksum <"$conf")"
n63="$(printf 'a%.0s' $(seq 63))"
for bad in a/b a:b 'a|b' 'a b' -a .a _a ホスト $'a\nb' $'a\n' "${n63}a" 'a#b' 'a"b'; do
  run set --machine-name="$bad"
  eq 2 "$CODE" "AC-002 [$bad]"
  eq "$before" "$(cksum <"$conf")" "AC-002 [$bad] writes nothing"
done
for good in a 9 "$n63" A.b_c-D; do
  base
  run set --machine-name "$good"
  eq 0 "$CODE" "AC-002 [$good]: $ERR"
  eq "$good" "$(bash "$S" get machine_name)" "AC-002 get [$good]"
done

# --- AC-003（max_effort の無いファイルで、git の値をそのまま見る） ---
fresh() { printf '[pistack]\n\tversion = 2\n' >"$conf"; }
fresh
bash "$S" set --machine-name X >/dev/null 2>&1
eq "" "$(stored old-machine-name)" "AC-003 no old name from unset"
bash "$S" set --machine-name Y >/dev/null 2>&1
run set --machine-name Z
eq "ichy-models: machine name changed: Y -> Z; $WARN" "$ERR" "AC-003 notice"
eq "Z X,Y" "$(stored machine-name) $(stored old-machine-name)" "AC-003 X Y Z"
before="$(cat "$conf")"
run set --machine-name Z
eq "0 " "$CODE $ERR" "AC-003 the same value has no notice"
eq "$before" "$(cat "$conf")" "AC-003 the same value keeps the file"
bash "$S" set --machine-name X >/dev/null 2>&1
eq "X Y,Z" "$(stored machine-name) $(stored old-machine-name)" "AC-003 back to X"
run set --machine-name ""
eq "ichy-models: machine name changed: X -> os-host; $WARN" "$ERR" "AC-003 delete notice"
eq " Y,Z,X" "$(stored machine-name) $(stored old-machine-name)" "AC-003 delete"
# 変更前が重複か不正なら、有効な値だけを旧名に移す
printf '[pistack]\n\tversion = 2\n\tmachine-name = A\n\tmachine-name = b/c\n\tmachine-name = D\n\told-machine-name = e:f\n\told-machine-name = G\n' >"$conf"
run set --machine-name H
eq "0 H G,A,D" "$CODE $(stored machine-name) $(stored old-machine-name)" "AC-003 repairs invalid values"
# 設定が無いときは作る。一覧と一緒にも書ける
rm -f "$conf"
run set --machine-name N --claude-pool m
eq "0 N m" "$CODE $(stored machine-name) $(bash "$S" get claude_pool)" "AC-003 a new file"

# --- AC-004 ---
bash "$S" set --machine-name P >/dev/null 2>&1
run unset
eq "0 P N" "$CODE $(stored machine-name) $(stored old-machine-name)" "AC-004 unset keeps the names"
rm -f "$conf"
run get machine_name
eq "0 os-host" "$CODE $OUT" "AC-004 missing file"
fresh
run get machine_name
eq "0 os-host" "$CODE $OUT" "AC-004 unset"
for bad in 'machine-name = a/b' 'machine-name' $'machine-name = a\n\tmachine-name = b' 'machine-name = "a"'; do
  printf '[pistack]\n\tversion = 2\n\t%s\n' "$bad" >"$conf"
  run get machine_name
  eq "2 " "$CODE $OUT" "AC-004 get [$bad]"
  [[ "$ERR" == *"$conf"* ]] || fail "AC-004 stderr names the file: $ERR"
  run validate
  eq 2 "$CODE" "AC-006 validate [$bad]"
  [[ "$ERR" == *'invalid machine_name: '* ]] || fail "AC-006 [$bad]: $ERR"
done

# --- AC-005 ---
show_rows() { bash "$S" show | sed -n '5,7p'; }
base
eq $'zdr: off\nmachine_name: os-host (default; unset)\nstatus: found' "$(show_rows)" "AC-005 unset"
bash "$S" set --machine-name X >/dev/null 2>&1
eq $'zdr: off\nmachine_name: X (shown as X/claude)\nstatus: found' "$(show_rows)" "AC-005 set"
bash "$S" set --machine-name Y >/dev/null 2>&1
bash "$S" set --machine-name dev-pc >/dev/null 2>&1
eq $'zdr: off\nmachine_name: dev-pc (shown as dev-pc/claude)\nold machine names: X, Y' "$(show_rows)" "AC-005 old names"
printf '[pistack]\n\tversion = 2\n\tmachine-name = a/b\n' >"$conf"
eq 'machine_name: a/b (invalid)' "$(bash "$S" show | sed -n 6p)" "AC-005 invalid"

# --- AC-006 ---
fresh
bash "$S" set --machine-name X >/dev/null 2>&1
bash "$S" set --machine-name Y >/dev/null 2>&1
run validate
eq "0 ok: $conf" "$CODE $OUT" "AC-006 valid: $ERR"
printf '[pistack]\n\tversion = 2\n\told-machine-name = a b\n' >"$conf"
run validate
eq "2 invalid old machine_name: a b" "$CODE $ERR" "AC-006 old name"
printf '[pistack]\n\tversion = 2\n\tother = ja\\\nmachine-name = x\n' >"$conf"
run validate
eq 2 "$CODE" "AC-006 a continued line"
[[ "$ERR" == *'invalid machine_name: '* ]] || fail "AC-006 a continued line: $ERR"
before="$(cat "$conf")"
run set --machine-name y
eq 2 "$CODE" "set refuses a file whose lines hide machine-name"
eq "$before" "$(cat "$conf")" "set keeps that file"

# --- AC-007 ---
fresh
out="$(bash "$S" menu build --save "$tmpd/menu")"
eq $'host=claude\n1\tclaude_pool\tモデル一覧（このハーネス）\n2\tlanguage\tプロンプトの言語\n3\tmax_effort\tエフォート上限\n4\tadr\tADR の翻訳設定\n5\tmachine_name\tホスト名（claim とロックの判定に使う）' "$out" "AC-007 build"
eq $'item=machine_name\tlabel=ホスト名（claim とロックの判定に使う）' "$(bash "$S" menu resolve --answer 5 --from "$tmpd/menu")" "AC-007 resolve"

echo "test-machine-name: OK"
