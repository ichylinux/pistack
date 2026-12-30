#!/usr/bin/env bash
# ichy-models.sh menu build / resolve / values / resolve-value の契約。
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
assert_eq "$(wc -l <"$menu_file" | tr -d ' ')" "5" "menu build line count"
grep -q '^host=pi$' <<<"$out" || fail "menu build host line"
grep -q $'^1\tpool\t' <<<"$out" || fail "menu build pool row"
grep -q $'^4\tadr\t' <<<"$out" || fail "menu build adr row"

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

echo "test-setup-menu: OK"