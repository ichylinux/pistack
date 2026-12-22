#!/usr/bin/env bash
# ichy-models.sh candidates の契約テスト。モデル名のまとめ、実モデル ID、一覧 CLI の無いホスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export ICHY_SETUP_HOST=pi
export ICHY_SETUP_CONFIG="$tmpd/models.conf"

fail() {
  echo "test-candidates: FAIL: $*" >&2
  exit 1
}

assert_eq() { # <expected> <actual> <msg>
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

cat >"$tmpd/pi" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'INVOKED\n' >>"${ICHY_CANDIDATES_MARKER:-/dev/null}"
  printf 'provider model context max-out thinking images\n'
  printf 'claude-code claude-opus-4-7 1 1 yes no\n'
  printf 'commandcode claude-opus-4-8 1 1 yes no\n'
  printf 'cursor claude-opus-4-7 1 1 yes no\n'
  printf 'commandcode claude-sonnet-5 1 1 yes no\n'
  printf 'openrouter x-ai/grok-4.5 1 1 yes no\n'
  printf 'cursor grok-4.5:fast 1 1 yes no\n'
  printf 'commandcode deepseek/deepseek-v4-flash 1 1 yes no\n'
  printf 'cursor moonshotai/Kimi-K2.5 1 1 yes no\n'
  printf 'commandcode qwen3.8-pro 1 1 yes no\n'
  printf 'cursor o3-mini 1 1 yes no\n'
  exit 0
fi
printf 'INVOKED\n' >>"${ICHY_CANDIDATES_MARKER:-/dev/null}"
exit 1
FAKE
chmod +x "$tmpd/pi"

# AC-001: model names, providers on the same line, header dropped
names="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --host pi)"
expected=$'deepseek\tcommandcode\ngrok\tcursor,openrouter\nkimi\tcursor\no3\tcursor\nopus\tclaude-code,commandcode,cursor\nqwen\tcommandcode\nsonnet\tcommandcode'
assert_eq "$expected" "$names" "candidates groups model names and providers"
[[ "$names" != *$'\nmodel\t'* && "$names" != model$'\t'* ]] || fail "header model column leaked"

# AC-002: one provider's real model ids
ids="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --provider commandcode --host pi)"
expected=$'claude-opus-4-8\nclaude-sonnet-5\ndeepseek/deepseek-v4-flash\nqwen3.8-pro'
assert_eq "$expected" "$ids" "provider filter lists real model ids"

# AC-003: one model name, and the intersection with a provider
pairs="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --name Opus --host pi)"
expected=$'claude-code\tclaude-opus-4-7\ncommandcode\tclaude-opus-4-8\ncursor\tclaude-opus-4-7'
assert_eq "$expected" "$pairs" "name filter lists real candidates"
one="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --name opus --provider commandcode --host pi)"
assert_eq $'commandcode\tclaude-opus-4-8' "$one" "name and provider intersect"
missing="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --name nope --host pi)"
assert_eq "" "$missing" "unknown name prints nothing"
absent="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --provider no-such --host pi)"
assert_eq "" "$absent" "unknown provider prints nothing"

# NFR-002 branches: leading ~, @ cut, claude-<digits>, exactly three letters, short rows
cat >"$tmpd/pi2" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context\n'
  printf 'a ~Foo/claude-3-5-sonnet@x 1\n'
  printf 'b gpt4-turbo 1\n'
  printf 'c llama3.1.2-70b:free 1\n'
  printf 'd ab12 1\n'
  printf 'e claude-sonnet-4-5@high 1\n'
  printf 'g ~opus-4 1\n'
  printf 'f\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/pi2"
expected=$'ab12\td\nclaude\ta\ngpt\tb\nllama\tc\nopus\tg\nsonnet\te'
norm="$(ICHY_PI="$tmpd/pi2" bash "$S" candidates --host pi)"
assert_eq "$expected" "$norm" "normalization branches"
loc=en_US.UTF-8
grep -qix 'ja_JP.utf-\?8' <<<"$(locale -a 2>/dev/null)" && loc=ja_JP.UTF-8
normloc="$(LC_ALL="$loc" ICHY_PI="$tmpd/pi2" bash "$S" candidates --host pi)"
assert_eq "$expected" "$normloc" "output is locale independent"
eq="$(ICHY_PI="$tmpd/pi" bash "$S" candidates --name=opus --provider=commandcode --host pi)"
assert_eq $'commandcode\tclaude-opus-4-8' "$eq" "--opt=value forms match the spaced forms"

# AC-007: --annotate は家族と種類を3列目に出す。候補は減らさない
cat >"$tmpd/pi3" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context\n'
  printf 'cursor composer 1\n'
  printf 'cursor composer-2.5:slow 1\n'
  printf 'cursor composer-2-5:fast 1\n'
  printf 'cursor claude-opus-4.7@300k:slow 1\n'
  printf 'commandcode claude-opus-4-7 1\n'
  printf 'openrouter x-ai/grok-4.5 1\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/pi3"
ann="$(ICHY_PI="$tmpd/pi3" bash "$S" candidates --name composer --annotate --host pi)"
expected=$'cursor\tcomposer\tcomposer\ncursor\tcomposer-2-5:fast\tcomposer-2-5, fast\ncursor\tcomposer-2.5:slow\tcomposer-2-5, slow'
assert_eq "$expected" "$ann" "--annotate adds the family and its tags"
plain="$(ICHY_PI="$tmpd/pi3" bash "$S" candidates --name composer --host pi)"
expected=$'cursor\tcomposer\ncursor\tcomposer-2-5:fast\ncursor\tcomposer-2.5:slow'
assert_eq "$expected" "$plain" "--annotate is optional and changes no candidate"
op="$(ICHY_PI="$tmpd/pi3" bash "$S" candidates --name opus --annotate --host pi)"
expected=$'commandcode\tclaude-opus-4-7\topus-4-7\ncursor\tclaude-opus-4.7@300k:slow\topus-4-7, 300k, slow'
assert_eq "$expected" "$op" "--annotate folds dots, claude-, @ctx and :speed"
gk="$(ICHY_PI="$tmpd/pi3" bash "$S" candidates --name grok --annotate --host pi)"
assert_eq $'openrouter\tx-ai/grok-4.5\tgrok-4-5' "$gk" "--annotate keeps the last path segment only"
set +e
ICHY_PI="$tmpd/pi3" bash "$S" candidates --annotate --host pi >"$tmpd/out" 2>"$tmpd/err"
ec=$?
set -e
assert_status 2 "$ec" "--annotate without --name exits 2"
grep -qF -- '--annotate needs --name' "$tmpd/err" || fail "--annotate without --name should say why"

# AC-004: cursor and claude have no list CLI and do not run pi
for host in cursor claude; do
  marker="$tmpd/mark-$host"
  : >"$marker"
  set +e
  ICHY_CANDIDATES_MARKER="$marker" ICHY_PI="$tmpd/pi" bash "$S" candidates --host "$host" >"$tmpd/out" 2>"$tmpd/err"
  ec=$?
  set -e
  assert_status 3 "$ec" "$host exits 3"
  assert_eq "" "$(cat "$tmpd/out")" "$host stdout is empty"
  grep -qF 'no model list CLI' "$tmpd/err" || fail "$host stderr should say there is no model list CLI"
  assert_eq "" "$(cat "$marker")" "$host must not invoke pi"
done

# AC-005: missing pi, and a failing list command, invent no ids
set +e
ICHY_PI="$tmpd/no-such-pi" bash "$S" candidates --host pi >"$tmpd/out" 2>"$tmpd/err"
ec=$?
set -e
assert_status 3 "$ec" "missing pi exits 3"
grep -qF 'pi not found' "$tmpd/err" || fail "missing pi should say pi not found"
assert_eq "" "$(cat "$tmpd/out")" "missing pi prints no ids"

cat >"$tmpd/failpi" <<'FAKE'
#!/usr/bin/env bash
printf 'secret-model-id\n'
exit 1
FAKE
chmod +x "$tmpd/failpi"
set +e
ICHY_PI="$tmpd/failpi" bash "$S" candidates --host pi >"$tmpd/out" 2>"$tmpd/err"
ec=$?
set -e
assert_status 3 "$ec" "failed pi --list-models exits 3"
assert_eq "" "$(cat "$tmpd/out")" "a failed list prints no model ids"
grep -qF 'secret-model-id' "$tmpd/out" && fail "failed list leaked an id"

# AC-006: no config file, bad arguments exit 2
[[ ! -e "$tmpd/models.conf" ]] || fail "candidates must not create the config"
set +e
bash "$S" candidates --nope --host pi >"$tmpd/out" 2>"$tmpd/err"
ec=$?
set -e
assert_status 2 "$ec" "unknown argument exits 2"
[[ ! -e "$tmpd/models.conf" ]] || fail "a rejected candidates call must not create the config"

echo "test-candidates: OK"
