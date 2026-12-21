#!/usr/bin/env bash
# adr-config.sh がプロジェクトの .pistack/config だけを読み書きする契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/adr-config.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-adr-config: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() {
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

run_status() {
  local expected="$1" msg="$2" ec
  shift 2
  set +e
  bash "$S" "$@" >"$tmp/last.out" 2>"$tmp/last.err"
  ec=$?
  set -e
  assert_status "$expected" "$ec" "$msg"
}

repo="$tmp/repo"
mkdir -p "$repo"
home="$tmp/home"
xdg="$tmp/xdg"
mkdir -p "$home" "$xdg"
export HOME="$home"
export XDG_CONFIG_HOME="$xdg"
export ICHY_SETUP_CONFIG="$tmp/models.conf"

bash "$S" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en >/dev/null
cfg="$repo/.pistack/config"
[[ -f "$cfg" ]] || fail "config was not created"
grep -qxF 'adr_canonical_lang=ja' "$cfg" || fail "missing canonical lang"
grep -qxF 'adr_translation_lang=en' "$cfg" || fail "missing translation lang"
grep -qxF 'adr_translation_dir=.pistack/adr/en' "$cfg" || fail "missing translation dir"
[[ "$(stat -c '%a' "$cfg")" == "644" ]] || fail "config mode"
[[ "$(stat -c '%a' "$repo/.pistack")" == "755" ]] || fail "new .pistack mode"
[[ ! -e "$tmp/models.conf" ]] || fail "set created models.conf"
[[ ! -e "$xdg/pistack/models.conf" ]] || fail "set created XDG models.conf"
[[ ! -e "$home/.config/pistack/models.conf" ]] || fail "set created HOME models.conf"

assert_eq "ja" "$(bash "$S" get canonical_lang --root "$repo")" "get canonical"
assert_eq "en" "$(bash "$S" get translation_lang --root "$repo")" "get translation lang"
assert_eq ".pistack/adr/en" "$(bash "$S" get translation_dir --root "$repo")" "get dir"
assert_eq "$(printf '%s\n' 'canonical_lang=ja' 'translation_lang=en' 'translation_dir=.pistack/adr/en')" \
  "$(bash "$S" show --root "$repo")" "show"

fresh="$tmp/fresh"
mkdir -p "$fresh"
fresh_abs="$(cd "$fresh" && pwd)"
assert_eq "$fresh_abs/.pistack/config" "$(bash "$S" path --root "$fresh")" "path"
[[ ! -e "$fresh/.pistack" ]] || fail "path created .pistack"
assert_eq "absent" "$(bash "$S" show --root "$fresh")" "show absent"
run_status 1 "get absent" get canonical_lang --root "$fresh"

kept="$(cat "$cfg")"
run_status 2 "absolute dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir /tmp/en
run_status 2 "dotdot dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir docs/../en
run_status 2 "canonical dir itself" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr
run_status 2 "trailing canonical dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/
run_status 2 "nested extra segment" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en/us
run_status 2 "ancestor dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir docs
run_status 2 "git dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .git/x
run_status 2 "pistack dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack
run_status 2 "old docs dir" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir docs/adr/en
run_status 2 "outside canonical" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir i18n/en
run_status 2 "same language" set --root "$repo" \
  --canonical-lang ja --translation-lang ja --translation-dir .pistack/adr/en
run_status 2 "empty lang" set --root "$repo" \
  --canonical-lang '' --translation-lang en --translation-dir .pistack/adr/en
run_status 2 "upper lang" set --root "$repo" \
  --canonical-lang EN --translation-lang en --translation-dir .pistack/adr/en
assert_eq "$kept" "$(cat "$cfg")" "invalid set changed the file"

badread="$tmp/badread"
mkdir -p "$badread/.pistack"
printf 'adr_canonical_lang=ja\nadr_translation_lang=en\nadr_translation_dir=docs\n' >"$badread/.pistack/config"
run_status 2 "ancestor dir on read" show --root "$badread"
printf 'adr_canonical_lang=ja\nadr_translation_lang=ja\nadr_translation_dir=.pistack/adr/en\n' >"$badread/.pistack/config"
run_status 2 "same language on read" show --root "$badread"

printf 'other=keep\n# note\n%s\n' "$kept" >"$cfg"
bash "$S" unset --root "$repo" >/dev/null
grep -qxF 'other=keep' "$cfg" || fail "unset dropped an unrelated key"
grep -qxF '# note' "$cfg" || fail "unset dropped a comment"
if grep -q '^adr_' "$cfg"; then
  fail "unset left an adr key"
fi

partial="$tmp/partial"
mkdir -p "$partial/.pistack"
printf 'adr_canonical_lang=ja\n' >"$partial/.pistack/config"
run_status 2 "partial config" show --root "$partial"

linkroot="$tmp/linkroot"
mkdir -p "$linkroot" "$tmp/real-ns"
ln -s "$tmp/real-ns" "$linkroot/.pistack"
run_status 1 "symlink namespace" set --root "$linkroot" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en
[[ ! -e "$tmp/real-ns/config" ]] || fail "set followed a namespace symlink"

cfgroot="$tmp/cfgroot"
mkdir -p "$cfgroot/.pistack"
printf 'keep=1\n' >"$tmp/real-cfg"
ln -s "$tmp/real-cfg" "$cfgroot/.pistack/config"
run_status 1 "symlink config" set --root "$cfgroot" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en
assert_eq "keep=1" "$(cat "$tmp/real-cfg")" "set followed a config symlink"

mode_root="$tmp/mode"
mkdir -p "$mode_root/.pistack"
chmod 700 "$mode_root/.pistack"
bash "$S" set --root "$mode_root" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en >/dev/null
[[ "$(stat -c '%a' "$mode_root/.pistack")" == "700" ]] || fail "set chmod an existing directory"

echo "test-adr-config: OK"
