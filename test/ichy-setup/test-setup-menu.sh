#!/usr/bin/env bash
# ichy-models.sh menu build / resolve / values / resolve-value と、モデル一覧の2段（models / entries / resolve-list）の契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

unset ICHY_SETUP_CONFIG ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME
export ICHY_CLOUD_MODELS_PULL=0 ICHY_CLOUD_MODELS_PUSH=0
export HOME="$tmpd/home"
export ICHY_SETUP_HOST=pi
export ICHY_SETUP_CONFIG="$tmpd/models.conf"

fail() {
  echo "test-setup-menu: FAIL: $*" >&2
  exit 1
}

assert_eq() { [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"; }

menu_file="$tmpd/menu.txt"
val_file="$tmpd/values.txt"

out="$(bash "$S" menu build --save "$menu_file")"
assert_eq "$(wc -l <"$menu_file" | tr -d ' ')" "6" "menu build line count"
grep -q '^host=pi$' <<<"$out" || fail "menu build host line"
grep -q $'^1\tpool\t' <<<"$out" || fail "menu build pool row"
grep -q $'^4\tadr\t' <<<"$out" || fail "menu build adr row"
grep -q $'^5\tmachine_name\t' <<<"$out" || fail "menu build machine_name row"

out="$(bash "$S" menu resolve --answer 2 --from "$menu_file")"
assert_eq "item=language	label=プロンプトの言語" "$out" "menu resolve language"

out="$(bash "$S" --host cursor menu build)"
grep -q '^host=cursor$' <<<"$out" || fail "cursor host"
grep -q $'^1\tcursor_pool\t' <<<"$out" || fail "cursor pool item"

set +e
bash "$S" menu resolve --answer '1, 2' --from "$menu_file" >/dev/null
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "multiple numbers exit 1 (got $ec)"

git init -q "$tmpd/repo"
cat >"$tmpd/models.conf" <<'EOF'
[pistack]
	version = 2
	language = en
	max_effort = low
EOF

out="$(bash "$S" menu values language --save "$val_file")"
grep -q '^kind=language$' <<<"$out" || fail "values language kind"
grep -q $'^\*2\ten\t' <<<"$out" || fail "values language marks effective en"

out="$(bash "$S" menu resolve-value --answer 3 --from "$val_file")"
assert_eq "reset=yes" "$out" "language reset"

out="$(bash "$S" menu values max_effort --save "$val_file")"
grep -q $'^\*4\tlow\t' <<<"$out" || fail "values max_effort marks low"

out="$(bash "$S" menu resolve-value --answer 4 --from "$val_file")"
assert_eq "value=low" "$out" "max_effort value"

rm -f "$tmpd/models.conf"
out="$(bash "$S" menu values language)"
star_lines="$(printf '%s\n' "$out" | grep -c '^\*' || true)"
[[ "$star_lines" -eq 1 ]] || fail "unset language: one * row (got $star_lines)"
grep -q $'^\*1\tja\t' <<<"$out" || fail "unset language: * on ja only"

out="$(bash "$S" menu values max_effort)"
star_lines="$(printf '%s\n' "$out" | grep -c '^\*' || true)"
[[ "$star_lines" -eq 1 ]] || fail "unset max_effort: one * row (got $star_lines)"
grep -q $'^\*6\thigh\t' <<<"$out" || fail "unset max_effort: * on high only"

mkdir -p "$tmpd/not-a-file"
export ICHY_SETUP_CONFIG="$tmpd/not-a-file"
set +e
bash "$S" menu values language >/dev/null 2>&1
ec=$?
bash "$S" menu values max_effort >/dev/null 2>&1
ec_me=$?
set -e
[[ "$ec" -eq 2 ]] || fail "config is directory: menu values language exit 2 (got $ec)"
[[ "$ec_me" -eq 2 ]] || fail "config is directory: menu values max_effort exit 2 (got $ec_me)"

export ICHY_SETUP_CONFIG="$tmpd/unreadable.conf"
printf '[pistack]\n' >"$ICHY_SETUP_CONFIG"
chmod 000 "$ICHY_SETUP_CONFIG"
set +e
bash "$S" menu values language >/dev/null 2>&1
ec=$?
bash "$S" menu values max_effort >/dev/null 2>&1
ec_me=$?
set -e
chmod 644 "$ICHY_SETUP_CONFIG"
[[ "$ec" -eq 2 ]] || fail "unreadable config: menu values language exit 2 (got $ec)"
[[ "$ec_me" -eq 2 ]] || fail "unreadable config: menu values max_effort exit 2 (got $ec_me)"

cat >"$tmpd/bad-language.conf" <<'EOF'
[pistack]
	version = 2
	language = fr
EOF
export ICHY_SETUP_CONFIG="$tmpd/bad-language.conf"
set +e
bash "$S" menu values language >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "invalid language: menu values language exit 2 (got $ec)"

cat >"$tmpd/bad-max-effort.conf" <<'EOF'
[pistack]
	version = 2
	max_effort = bogus
EOF
export ICHY_SETUP_CONFIG="$tmpd/bad-max-effort.conf"
set +e
bash "$S" menu values max_effort >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "invalid max_effort: menu values max_effort exit 2 (got $ec)"

export ICHY_SETUP_CONFIG="$tmpd/models.conf"
set +e
bash "$S" menu resolve --answer 0 --from "$menu_file" >/dev/null 2>&1
ec=$?
bash "$S" menu resolve --answer 99 --from "$menu_file" >/dev/null 2>&1
ec2=$?
bash "$S" menu resolve --answer '   ' --from "$menu_file" >/dev/null 2>&1
ec3=$?
set -e
[[ "$ec" -eq 1 && "$ec2" -eq 1 && "$ec3" -eq 1 ]] || fail "menu resolve bad answers exit 1 ($ec $ec2 $ec3)"

bash "$S" menu values language --save "$val_file" >/dev/null
set +e
bash "$S" menu resolve-value --answer 0 --from "$val_file" >/dev/null 2>&1
ec=$?
bash "$S" menu resolve-value --answer 99 --from "$val_file" >/dev/null 2>&1
ec2=$?
bash "$S" menu resolve-value --answer '   ' --from "$val_file" >/dev/null 2>&1
ec3=$?
set -e
[[ "$ec" -eq 1 && "$ec2" -eq 1 && "$ec3" -eq 1 ]] || fail "menu resolve-value bad answers exit 1 ($ec $ec2 $ec3)"

# 解決できない答えは stdout と終了コードの両方を返す
for sub in resolve resolve-value; do
  from="$menu_file"
  [[ "$sub" == resolve ]] || from="$val_file"
  for pair in '1,2=multiple' 'abc=reprompt' '0=reprompt' '99=reprompt'; do
    a="${pair%=*}"
    ec=0
    out="$(bash "$S" menu "$sub" --answer "$a" --from "$from")" || ec=$?
    [[ "$ec" -eq 1 ]] || fail "menu $sub '$a': exit 1 (got $ec)"
    assert_eq "${pair#*=}" "$out" "menu $sub '$a' stdout"
  done
done

readonly_dir="$tmpd/readonly-dir"
mkdir "$readonly_dir"
chmod 444 "$readonly_dir"
set +e
bash "$S" menu build --save "$readonly_dir/save.txt" >/dev/null 2>&1
ec=$?
bash "$S" menu values language --save "$readonly_dir/vals.txt" >/dev/null 2>&1
ec2=$?
set -e
chmod 755 "$readonly_dir"
[[ "$ec" -eq 3 && "$ec2" -eq 3 ]] || fail "menu --save unwritable exit 3 (build=$ec values=$ec2)"
[[ ! -f "$readonly_dir/save.txt" && ! -f "$readonly_dir/vals.txt" ]] || fail "menu should not write on save failure"

# --- モデル一覧の2段選択: models / entries / resolve-list -------------------------
cat >"$tmpd/pi" <<'FAKE'
#!/usr/bin/env bash
[[ "${1:-}" == "--list-models" ]] || exit 1
printf 'provider model context\n'
printf 'claude-code claude-opus-4-7 1\n'
printf 'cursor claude-opus-4-7 1\n'
printf 'cursor claude-opus-4.7@300k:slow 1\n'
printf 'openrouter x-ai/grok-4.5 1\n'
printf 'cursor composer-2.5:slow 1\n'
printf 'commandcode claude-fable-5 1\n'
FAKE
cat >"$tmpd/agent" <<'FAKE'
#!/usr/bin/env bash
printf 'Available models\n\ngrok-4.7-high - Grok\ngrok-4.7-high-fast - Fast\ncursor-grok-4.6-high - Grok\nclaude-opus-5-5-high - Opus\n'
FAKE
printf '#!/usr/bin/env bash\nexit 1\n' >"$tmpd/broken"
printf '#!/usr/bin/env bash\nprintf "provider model context\\n"\n' >"$tmpd/none"
chmod +x "$tmpd/pi" "$tmpd/agent" "$tmpd/broken" "$tmpd/none"
export ICHY_PI="$tmpd/pi" ICHY_CURSOR_AGENT="$tmpd/agent" ICHY_CLAUDE="$tmpd/agent"
export ICHY_SETUP_CONFIG="$tmpd/pool.conf"
s1="$tmpd/stage1.txt"
s2="$tmpd/stage2.txt"

run() { # <expected status> <msg> <args...>; stdout goes to $out
  local want="$1" msg="$2"
  shift 2
  ec=0
  out="$(bash "$S" "$@" 2>"$tmpd/err")" || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "$msg: exit $want (got $ec: $(cat "$tmpd/err"))"
}

# 未設定: * は 一覧なし の行だけ。ZDR 非対応の commandcode モデルは候補に出ない
run 0 "models without a list" menu models --save "$s1"
assert_eq $'kind=models\n 1\tcomposer\tcursor\n 2\tgrok\topenrouter\n 3\topus\tclaude-code,cursor\n*4\t-\t一覧なし' "$out" "menu models without a list"
assert_eq "$out" "$(cat "$s1")" "menu models saves what it prints"

# 設定あり: 該当する全行に *。CLI に無い要素も、モデル名が一致すれば付く
cat >"$ICHY_SETUP_CONFIG" <<'EOF'
[pistack]
	version = 2
[pi]
	model = cursor/claude-opus-4-7
	model = openrouter/x-ai/grok-9
[cursor]
	model = cursor-grok-4.6-high
[claude]
	model = claude-opus-5-5-high
EOF
cp "$ICHY_SETUP_CONFIG" "$tmpd/pool.before"
run 0 "models with a list" menu models --save "$s1"
assert_eq $'kind=models\n 1\tcomposer\tcursor\n*2\tgrok\topenrouter\n*3\topus\tclaude-code,cursor\n 4\t-\t一覧なし' "$out" "menu models marks every current name"

# 第2段: 全候補と注記。別の provider の同じモデル ID には * を付けない
run 0 "entries" menu entries --name opus --save "$s2"
assert_eq $'kind=entries\n 1\tclaude-code/claude-opus-4-7\t[opus-4-7]\n*2\tcursor/claude-opus-4-7\t[opus-4-7]\n 3\tcursor/claude-opus-4.7@300k:slow\t[opus-4-7, 300k, slow]' "$out" "menu entries"
assert_eq "$out" "$(cat "$s2")" "menu entries saves what it prints"

# slug のホスト
run 0 "cursor models" menu models --host cursor
assert_eq $'kind=models\n*1\tgrok\n 2\topus\n 3\t-\t一覧なし' "$out" "cursor menu models"
run 0 "cursor entries" menu entries --name grok --host cursor
assert_eq $'kind=entries\n*1\tcursor-grok-4.6-high\t[grok-4-6, high]\n 2\tgrok-4.7-high\t[grok-4-7, high]\n 3\tgrok-4.7-high-fast\t[grok-4-7, fast, high]' "$out" "cursor menu entries"
run 0 "claude models" menu models --host claude
assert_eq $'kind=models\n 1\tgrok\n*2\topus\n 3\t-\t一覧なし' "$out" "claude menu models"
cmp -s "$ICHY_SETUP_CONFIG" "$tmpd/pool.before" || fail "the menu lists must not change the config"

# 解決は保存した一覧だけを読む（設定も CLI も壊れていてよい）
export ICHY_SETUP_CONFIG="$tmpd/not-a-file" ICHY_PI="$tmpd/broken"
run 0 "several names" menu resolve-list --answer ' 3, 1,3 ' --from "$s1"
assert_eq $'name=opus\nname=composer\nname=opus' "$out" "names keep the answer order and repeats"
for a in '2 3' '2、3' '2，3' '2・3' '2と3' '2. 3.' '02,03' $'2\xe3\x80\x803'; do
  run 0 "separator in '$a'" menu resolve-list --answer "$a" --from "$s1"
  assert_eq $'name=grok\nname=opus' "$out" "separator in '$a'"
done
run 0 "one number" menu resolve-list --answer 2 --from "$s1"
assert_eq "name=grok" "$out" "one number"
run 0 "no list" menu resolve-list --answer 4 --from "$s1"
assert_eq "none=yes" "$out" "the last row is no list"
run 0 "several entries" menu resolve-list --answer '3, 1, 3' --from "$s2"
assert_eq $'entry=cursor/claude-opus-4.7@300k:slow\nentry=claude-code/claude-opus-4-7' "$out" "entries drop exact repeats"
for a in 0 5 '1, 5' '1, 4' '4, 4' '1-3' '1〜3' '1,,2' '1,' opus '1 opus' '   ' 18446744073709551617; do
  run 1 "answer '$a'" menu resolve-list --answer "$a" --from "$s1"
  assert_eq "reprompt" "$out" "answer '$a'"
done
# 10件以上でも番号と行がずれない
{
  echo 'kind=models'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do printf ' %s\tm%s\n' "$i" "$i"; done
  printf '*13\t-\t一覧なし\n'
} >"$tmpd/long.txt"
run 0 "two digits" menu resolve-list --answer '12, 1, 11, 2' --from "$tmpd/long.txt"
assert_eq $'name=m12\nname=m1\nname=m11\nname=m2' "$out" "two-digit numbers"

for args in "--answer 1" "--from $s1" "--answer 1 --from $tmpd/absent" "--answer 1 --from $menu_file" "--answer 1 --from $val_file"; do
  # shellcheck disable=SC2086
  run 2 "resolve-list $args" menu resolve-list $args
  assert_eq "" "$out" "resolve-list $args prints nothing"
done

# 候補が出せない: exit 3。何も出さず、保存しない
export ICHY_SETUP_CONFIG="$tmpd/pool.conf"
for bin in broken none absent-cli; do
  export ICHY_PI="$tmpd/$bin"
  run 3 "models with $bin" menu models --save "$tmpd/unsaved"
  assert_eq "" "$out" "models with $bin prints nothing"
  run 3 "entries with $bin" menu entries --name opus --save "$tmpd/unsaved"
  assert_eq "" "$out" "entries with $bin prints nothing"
done
export ICHY_PI="$tmpd/pi"
run 3 "unknown name" menu entries --name nope --save "$tmpd/unsaved"
assert_eq "" "$out" "an unknown name prints nothing"

# 設定、引数、保存先の誤り: exit 2（exit 3 は候補が出せないときだけ）
run 2 "entries without a name" menu entries
printf '[pistack\n' >"$tmpd/syntax.conf"
printf '[pistack]\n\tversion = 2\n[pi]\n\tmodel = no-provider\n' >"$tmpd/bad-entry.conf"
for conf in not-a-file syntax.conf bad-entry.conf; do
  export ICHY_SETUP_CONFIG="$tmpd/$conf"
  run 2 "models with $conf" menu models --save "$tmpd/unsaved"
  assert_eq "" "$out" "models with $conf prints nothing"
  run 2 "entries with $conf" menu entries --name opus --save "$tmpd/unsaved"
  assert_eq "" "$out" "entries with $conf prints nothing"
done
export ICHY_SETUP_CONFIG="$tmpd/pool.conf"
run 2 "models save failure" menu models --save "$tmpd/no-dir/x"
assert_eq "" "$out" "models save failure prints nothing"
run 2 "entries save failure" menu entries --name opus --save "$tmpd/no-dir/x"
assert_eq "" "$out" "entries save failure prints nothing"
[[ ! -e "$tmpd/unsaved" ]] || fail "a failed list must not be saved"

echo "test-setup-menu: OK"
