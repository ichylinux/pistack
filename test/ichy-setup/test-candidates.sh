#!/usr/bin/env bash
# ichy-models.sh candidates の契約テスト。モデル名のまとめ、実モデル ID、slug のホスト、一覧が出せないとき。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export ICHY_SETUP_HOST=pi
export ICHY_SETUP_CONFIG="$tmpd/models.conf"
# ZDR は models.conf の zdr だけできめる。環境変数は外し、settings.json の場所は空のディレクトリに向ける。
unset CMD_ZDR COMMANDCODE_ZDR
export PI_CODING_AGENT_DIR="$tmpd/no-agent-dir"
export ICHY_CLOUD_MODELS_PULL=0 ICHY_CLOUD_MODELS_PUSH=0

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

# AC-008: an unset zdr (on) drops known unsupported commandcode models from every candidates mode
cat >"$tmpd/pi4" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context\n'
  printf 'commandcode typesafe/jev 1\n'
  printf 'commandcode typesafe/jev-1.14.0 1\n'
  printf 'commandcode claude-fable-5 1\n'
  printf 'commandcode claude-fable-5-1 1\n'
  printf 'commandcode claude-fable-5-2 1\n'
  printf 'commandcode claude-sonnet-5 1\n'
  printf 'openrouter claude-fable-5 1\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/pi4"
zdr_on_conf="$tmpd/zdr-on.conf"
printf '[pistack]\nversion = 2\n[pi]\nmodel = commandcode/claude-fable-5\n' >"$zdr_on_conf"
zdr_off_conf="$tmpd/zdr-off.conf"
printf '[pistack]\nversion = 2\nzdr = off\n[pi]\nmodel = commandcode/claude-fable-5\n' >"$zdr_off_conf"
zdr_names="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_on_conf" bash "$S" candidates --host pi)"
assert_eq $'fable\tcommandcode,openrouter\nsonnet\tcommandcode' "$zdr_names"   "unset zdr drops unsupported commandcode names and keeps other providers"
zdr_ids="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_on_conf" bash "$S" candidates --provider commandcode --host pi)"
assert_eq $'claude-fable-5-2\nclaude-sonnet-5' "$zdr_ids"   "unset zdr --provider drops unsupported commandcode ids but keeps claude-fable-5-2"
zdr_pairs="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_on_conf" bash "$S" candidates --name fable --host pi)"
assert_eq $'commandcode\tclaude-fable-5-2\nopenrouter\tclaude-fable-5' "$zdr_pairs"   "unset zdr --name keeps other providers of the same name"
zdr_ann="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_on_conf" bash "$S" candidates --name fable --annotate --host pi)"
assert_eq $'commandcode\tclaude-fable-5-2\tfable-5-2\nopenrouter\tclaude-fable-5\tfable-5' "$zdr_ann"   "unset zdr --annotate drops unsupported commandcode rows"
zdr_jev="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_on_conf" bash "$S" candidates --name jev --host pi)"
assert_eq "" "$zdr_jev" "unset zdr --name drops a model offered only by unsupported commandcode ids"
zdr_missing="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$tmpd/zdr-missing.conf" bash "$S" candidates --provider commandcode --host pi)"
assert_eq $'claude-fable-5-2\nclaude-sonnet-5' "$zdr_missing"   "a missing config drops unsupported commandcode ids"
# zdr off keeps every commandcode model, whatever the environment and the settings file say
off_jevs="$(ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_off_conf" bash "$S" candidates --provider commandcode --host pi)"
expected_jevs=$'claude-fable-5\nclaude-fable-5-1\nclaude-fable-5-2\nclaude-sonnet-5\ntypesafe/jev\ntypesafe/jev-1.14.0'
assert_eq "$expected_jevs" "$off_jevs" "zdr off keeps every commandcode model"
mkdir -p "$tmpd/zdr-settings"
printf '{"commandcode":{"enableZDR":true}}' >"$tmpd/zdr-settings/settings.json"
off_names="$(CMD_ZDR=1 PI_CODING_AGENT_DIR="$tmpd/zdr-settings" ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_off_conf" bash "$S" candidates --host pi)"
assert_eq $'fable\tcommandcode,openrouter\njev\tcommandcode\nsonnet\tcommandcode' "$off_names"   "zdr off ignores the env and the settings file"
on_names="$(PI_CODING_AGENT_DIR="$tmpd/zdr-settings" ICHY_PI="$tmpd/pi4" ICHY_SETUP_CONFIG="$zdr_on_conf" bash "$S" candidates --host pi)"
assert_eq $'fable\tcommandcode,openrouter\nsonnet\tcommandcode' "$on_names"   "an unset zdr does not read the settings file"

# --- slug hosts (cursor / claude): fake list CLIs only --------------------------
cat >"$tmpd/agent" <<'FAKE'
#!/usr/bin/env bash
printf 'agent %s\n' "$*" >>"${SLUG_MARKER:-/dev/null}"
[[ "${1:-}" == "--list-models" ]] || exit 1
printf 'Available models\n\n'
printf 'grok-4.7-high - Grok\n'
printf 'grok-4.7-high-fast - Grok Fast\n'
printf 'cursor-grok-4.6-high - Grok\n'
printf 'claude-opus-5-5-high - Opus\n'
printf 'Tip: ignore\n'
FAKE
cat >"$tmpd/badpi" <<'FAKE'
#!/usr/bin/env bash
printf 'pi\n' >>"${SLUG_MARKER:-/dev/null}"
exit 1
FAKE
cat >"$tmpd/failagent" <<'FAKE'
#!/usr/bin/env bash
printf 'secret-slug - Secret\n'
exit 1
FAKE
cat >"$tmpd/emptyagent" <<'FAKE'
#!/usr/bin/env bash
printf 'Available models\n\ninherit - Parent\n-bad - Bad\nba$d - Bad\nTip: secret-slug\n'
FAKE
# surrounding spaces, Unicode spaces (NBSP, U+3000, U+2003), CR, duplicates
cat >"$tmpd/messyagent" <<'FAKE'
#!/usr/bin/env bash
printf '  gpt-5.5-xhigh - GPT\r\n'
printf '\302\240gpt-5.5-xhigh\302\240- GPT\n'
printf '\343\200\200composer-2.5-fast\342\200\203 - Composer\n'
printf 'auto\r\n'
FAKE
cat >"$tmpd/claude" <<'FAKE'
#!/usr/bin/env bash
printf 'claude %s\n' "$*" >>"${SLUG_MARKER:-/dev/null}"
[[ "${1:-}" == "--list-models" ]] || exit 1
printf 'claude-opus-5-5 - Opus\nclaude-sonnet-5 - Sonnet\n'
FAKE
cat >"$tmpd/oldclaude" <<'FAKE'
#!/usr/bin/env bash
echo "error: unknown option '--list-models'" >&2
printf 'secret-slug\n'
exit 1
FAKE
chmod +x "$tmpd/agent" "$tmpd/badpi" "$tmpd/failagent" "$tmpd/emptyagent" "$tmpd/messyagent" \
  "$tmpd/claude" "$tmpd/oldclaude"
marker="$tmpd/slug-marker"
export SLUG_MARKER="$marker"

slug_run() { # <agent> <claude> <candidates args...>; sets ec, $tmpd/out and $tmpd/err
  local a="$1" c="$2"
  shift 2
  : >"$marker"
  ec=0
  LC_ALL="${SLUG_LC:-C}" ICHY_CURSOR_AGENT="$tmpd/$a" ICHY_CLAUDE="$tmpd/$c" ICHY_PI="$tmpd/badpi" \
    bash "$S" candidates "$@" >"$tmpd/out" 2>"$tmpd/err" || ec=$?
}

# model names only: no provider column, no display name, no "cursor" name; pi is not run
slug_run agent claude --host cursor
assert_status 0 "$ec" "cursor lists model names"
assert_eq $'grok\nopus' "$(cat "$tmpd/out")" "cursor model names"
assert_eq "agent --list-models" "$(cat "$marker")" "cursor runs only its own list CLI"
cursor_zdr="$(ICHY_CURSOR_AGENT="$tmpd/agent" ICHY_CLAUDE="$tmpd/claude" ICHY_PI="$tmpd/badpi" bash "$S" candidates --host cursor)"
assert_eq $'grok\nopus' "$cursor_zdr" "ZDR does not change Cursor slug candidates"

# every real slug of one name, Fast included
slug_run agent claude --name Grok --host cursor
assert_status 0 "$ec" "cursor --name exits 0"
assert_eq $'cursor-grok-4.6-high\ngrok-4.7-high\ngrok-4.7-high-fast' "$(cat "$tmpd/out")" "cursor --name lists every slug"
slug_run agent claude --name grok --annotate --host cursor
expected=$'cursor-grok-4.6-high\tgrok-4-6, high\ngrok-4.7-high\tgrok-4-7, high\ngrok-4.7-high-fast\tgrok-4-7, fast, high'
assert_eq "$expected" "$(cat "$tmpd/out")" "cursor --annotate adds the family and its tags"
slug_run agent claude --name nope --host cursor
assert_status 0 "$ec" "unknown cursor name exits 0"
assert_eq "" "$(cat "$tmpd/out")" "unknown cursor name prints nothing"

# spaces are trimmed and duplicates dropped, in any locale
for l in C "$loc"; do
  SLUG_LC="$l" slug_run messyagent claude --host cursor
  assert_eq $'auto\ncomposer\ngpt' "$(cat "$tmpd/out")" "spaces around slugs are removed ($l)"
  SLUG_LC="$l" slug_run messyagent claude --name gpt --annotate --host cursor
  assert_eq $'gpt-5.5-xhigh\tgpt-5-5, xhigh' "$(cat "$tmpd/out")" "duplicate slugs are one line ($l)"
done
slug_run messyagent claude --name composer --annotate --host cursor
assert_eq $'composer-2.5-fast\tcomposer-2-5, fast' "$(cat "$tmpd/out")" "fast without an effort word"
slug_run messyagent claude --name auto --annotate --host cursor
assert_eq $'auto\tauto' "$(cat "$tmpd/out")" "a slug without tags has only its family"

# usage errors
for host in cursor claude; do
  for args in '--provider anything' '--provider=' '--annotate' '--nope'; do
    # shellcheck disable=SC2086
    slug_run agent claude $args --host "$host"
    assert_status 2 "$ec" "$host candidates $args exits 2"
    assert_eq "" "$(cat "$tmpd/out")" "$host candidates $args prints nothing"
  done
done
[[ ! -e "$tmpd/models.conf" ]] || fail "slug candidates must not create the config"

# a missing, failing, or empty list prints no slug
for bad in no-such failagent emptyagent; do
  for args in '' '--name secret'; do
    # shellcheck disable=SC2086
    slug_run "$bad" claude $args --host cursor
    assert_status 3 "$ec" "cursor with $bad exits 3"
    assert_eq "" "$(cat "$tmpd/out")" "cursor with $bad prints nothing"
    [[ -s "$tmpd/err" ]] || fail "cursor with $bad should say why"
    ! grep -qF 'secret-slug' "$tmpd/err" || fail "cursor with $bad leaked a slug"
  done
done
for bad in no-such oldclaude emptyagent; do
  slug_run agent "$bad" --host claude
  assert_status 3 "$ec" "claude with $bad exits 3"
  assert_eq "" "$(cat "$tmpd/out")" "claude with $bad prints nothing"
  assert_eq "" "$(cat "$marker")" "claude with $bad runs neither pi nor agent"
done

slug_run agent claude --host claude
assert_status 0 "$ec" "claude lists model names"
assert_eq $'opus\nsonnet' "$(cat "$tmpd/out")" "claude model names"
assert_eq "claude --list-models" "$(cat "$marker")" "claude runs only its own list CLI"
claude_zdr="$(ICHY_CURSOR_AGENT="$tmpd/agent" ICHY_CLAUDE="$tmpd/claude" ICHY_PI="$tmpd/badpi" bash "$S" candidates --host claude)"
assert_eq $'opus\nsonnet' "$claude_zdr" "ZDR does not change Claude Code slug candidates"
slug_run agent claude --name opus --host claude
assert_eq "claude-opus-5-5" "$(cat "$tmpd/out")" "claude --name lists real slugs"

# without the overrides: agent on PATH, then cursor-agent; claude on PATH
mkdir "$tmpd/bin1" "$tmpd/bin2"
cp "$tmpd/agent" "$tmpd/bin1/agent"
cp "$tmpd/failagent" "$tmpd/bin1/cursor-agent"
cp "$tmpd/claude" "$tmpd/bin1/claude"
out="$(env -u ICHY_CURSOR_AGENT PATH="$tmpd/bin1:$PATH" bash "$S" candidates --host cursor)"
assert_eq $'grok\nopus' "$out" "agent on PATH comes first"
out="$(env -u ICHY_CLAUDE PATH="$tmpd/bin1:$PATH" bash "$S" candidates --host claude)"
assert_eq $'opus\nsonnet' "$out" "claude on PATH is used"
# a PATH with only the tools the script needs, so a real agent cannot be found
for tool in bash awk sort tr sed cat dirname; do
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$tool")" >"$tmpd/bin2/$tool"
  chmod +x "$tmpd/bin2/$tool"
done
bash_bin="$(command -v bash)"
sed "1s|.*|#!$bash_bin|" "$tmpd/messyagent" >"$tmpd/bin2/cursor-agent"
chmod +x "$tmpd/bin2/cursor-agent"
out="$(env -u ICHY_CURSOR_AGENT PATH="$tmpd/bin2" "$bash_bin" "$S" candidates --host cursor)"
assert_eq $'auto\ncomposer\ngpt' "$out" "cursor-agent is the fallback"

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
