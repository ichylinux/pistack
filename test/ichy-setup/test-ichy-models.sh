#!/usr/bin/env bash
# ichy-models.sh の契約テスト。設定ファイルの読み書き・検証・ロール解決を確認する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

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

get_value() { # <role> <field>
  bash "$S" get "$1" "$2"
}

# --- config path resolution ------------------------------------------------
out="$(unset ICHY_SETUP_CONFIG; XDG_CONFIG_HOME="$tmpd/xdg" bash "$S" path)"
assert_eq "$tmpd/xdg/pistack/models.conf" "$out" "path uses XDG_CONFIG_HOME"

out="$(unset ICHY_SETUP_CONFIG XDG_CONFIG_HOME; HOME="$tmpd/home" bash "$S" path)"
assert_eq "$tmpd/home/.config/pistack/models.conf" "$out" "path defaults to ~/.config"

export ICHY_SETUP_CONFIG="$tmpd/models.conf"
assert_eq "$tmpd/models.conf" "$(bash "$S" path)" "path honors ICHY_SETUP_CONFIG"

# --- missing config: show/get behave, nothing is created -------------------
out="$(bash "$S" show)"
assert_contains "$out" "status: missing" "show reports a missing config"
assert_contains "$out" "pdm" "show lists pdm"
assert_contains "$out" "implementer" "show lists implementer"
assert_contains "$out" "reviewer" "show lists reviewer"
assert_contains "$out" "PdM: 設定なし" "show explains the pdm fallback"
[[ ! -e "$tmpd/models.conf" ]] || fail "show must not create the config"

expect_status 1 "get on a missing config exits 1" get reviewer model
[[ ! -s "$tmpd/last.err" ]] || fail "get must not be noisy when unset"

# --- set/get roundtrip -----------------------------------------------------
bash "$S" set reviewer --provider cmd --model deepseek/x --thinking high >/dev/null
assert_eq "cmd" "$(get_value reviewer provider)" "provider roundtrip"
assert_eq "deepseek/x" "$(get_value reviewer model)" "model roundtrip"
assert_eq "high" "$(get_value reviewer thinking)" "thinking roundtrip"
assert_eq "high" "$(get_value reviewer effort)" "effort is an alias for thinking"
body="$(cat "$tmpd/models.conf")"
assert_contains "$body" "reviewer_provider=cmd" "config stores provider"
assert_contains "$body" "reviewer_model=deepseek/x" "config stores model"
assert_contains "$body" "reviewer_thinking=high" "config stores thinking"
assert_not_contains "$body" "reviewer_effort=" "config does not store effort"

# --- model-only role is valid; launch omits provider ----------------------
bash "$S" set pdm --model "anthropic/claude-sonnet-5" --effort low >/dev/null
expect_status 1 "model-only role has no provider" get pdm provider
assert_eq "pi --model anthropic/claude-sonnet-5 --thinking low" "$(bash "$S" launch pdm)" "launch line for model-only role"

# --- --field=value form and clearing a single field -----------------------
bash "$S" set implementer --provider=impl --model=impl-model --thinking=medium >/dev/null
assert_eq "impl-model" "$(get_value implementer model)" "equals form sets the model"
bash "$S" set implementer --thinking "" >/dev/null
expect_status 1 "empty thinking clears the field" get implementer thinking
assert_eq "impl-model" "$(get_value implementer model)" "clearing thinking keeps the model"

# --- show reflects the config --------------------------------------------
out="$(bash "$S" show)"
assert_contains "$out" "status: found" "show reports an existing config"
assert_contains "$out" "deepseek/x" "show lists the reviewer model"
assert_contains "$out" "anthropic/claude-sonnet-5" "show lists the pdm model"
assert_contains "$out" "PdM 起動コマンド: pi --model anthropic/claude-sonnet-5 --thinking low" "show prints the pdm launch command"

# --- comments and other roles survive a write ----------------------------
printf '# hand-written comment\n' >>"$tmpd/models.conf"
bash "$S" set reviewer --thinking xhigh >/dev/null
assert_contains "$(cat "$tmpd/models.conf")" "# hand-written comment" "comments survive a write"
assert_eq "impl" "$(get_value implementer provider)" "other roles survive a write"

# --- unset removes exactly one role -------------------------------------
bash "$S" unset implementer >/dev/null
expect_status 1 "unset clears provider" get implementer provider
expect_status 1 "unset clears model" get implementer model
assert_eq "xhigh" "$(get_value reviewer thinking)" "unset keeps other roles"
assert_contains "$(cat "$tmpd/models.conf")" "reviewer_provider=cmd" "unset keeps unrelated keys"

# --- validation errors ---------------------------------------------------
expect_status 2 "unknown role" set nope --model x
expect_status 2 "unknown get field" get reviewer nope
expect_status 2 "unknown unset role" unset nope
expect_status 2 "set without values" set reviewer
assert_contains "$(cat "$tmpd/last.err")" "nothing to set" "set without values message"

expect_status 2 "provider without model" set implementer --provider only-provider
assert_contains "$(cat "$tmpd/last.err")" "provider requires model" "provider/model pairing message"

expect_status 2 "invalid thinking level" set reviewer --thinking loud
assert_contains "$(cat "$tmpd/last.err")" "invalid effort" "thinking message"

for bad in 'has space' 'semi;colon' '$(id)' '`id`' 'quote"x' "single'x" '--offline' 'pipe|x' 'amp&x'; do
  expect_status 2 "unsafe value rejected: $bad" set reviewer --model "$bad"
done
assert_eq "deepseek/x" "$(get_value reviewer model)" "rejected values do not change the config"

# hand-edited invalid values are rejected on read (dispatch then falls back)
printf 'reviewer_model=--offline\n' >>"$tmpd/poison.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/poison.conf" bash "$S" get reviewer model >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "get rejects an invalid stored value"

# --- validate ------------------------------------------------------------
assert_eq "ok: $tmpd/models.conf" "$(bash "$S" validate)" "validate accepts a good config"

printf 'reviewer_thinking=loud\n' >"$tmpd/bad.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad.conf" bash "$S" validate >/dev/null 2>"$tmpd/val.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects a bad level"
assert_contains "$(cat "$tmpd/val.err")" "invalid reviewer_thinking" "validate explains the bad level"

printf 'reviewer_provider=only\n' >"$tmpd/bad2.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad2.conf" bash "$S" validate >/dev/null 2>"$tmpd/val2.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects provider without model"
assert_contains "$(cat "$tmpd/val2.err")" "provider without model" "validate explains the pairing"

set +e
ICHY_SETUP_CONFIG="$tmpd/missing.conf" bash "$S" validate >"$tmpd/val3.out" 2>&1
ec=$?
set -e
assert_status 0 "$ec" "validate on a missing config is fine"
assert_contains "$(cat "$tmpd/val3.out")" "no config:" "validate reports a missing config"

# --- --check against a fake pi -------------------------------------------
mkdir -p "$tmpd/bin"
cat >"$tmpd/bin/pi" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context max-out thinking images\n'
  printf 'alpha alpha-model 1M 1K yes no\n'
  printf 'beta beta-model 1M 1K yes no\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/bin/pi"

ICHY_PI="$tmpd/bin/pi" bash "$S" set implementer --provider alpha --model alpha-model --check >/dev/null ||
  fail "--check should accept a listed model"
assert_eq "alpha-model" "$(get_value implementer model)" "--check writes the verified model"

set +e
ICHY_PI="$tmpd/bin/pi" bash "$S" set implementer --provider alpha --model no-such --check >/dev/null 2>"$tmpd/chk.err"
ec=$?
set -e
assert_status 2 "$ec" "--check rejects an unknown model"
assert_contains "$(cat "$tmpd/chk.err")" "model not found" "--check explains the miss"

set +e
ICHY_PI="$tmpd/nope-pi" bash "$S" set implementer --provider alpha --model alpha-model --check >/dev/null 2>"$tmpd/chk2.err"
ec=$?
set -e
assert_status 3 "$ec" "--check without pi exits 3"
assert_contains "$(cat "$tmpd/chk2.err")" "pi not found" "--check explains the missing pi"

ICHY_PI="$tmpd/bin/pi" bash "$S" set pdm --model beta-model --check >/dev/null ||
  fail "--check without provider accepts any listed provider"
assert_eq "beta-model" "$(get_value pdm model)" "--check works for a model-only role"

# --- launch と show は壊れた保存値をコマンド行にしない ---
printf 'pdm_model=$(id)\n' >"$tmpd/poison-launch.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/poison-launch.conf" bash "$S" launch pdm >"$tmpd/launch.out" 2>"$tmpd/launch.err"
ec=$?
set -e
assert_status 2 "$ec" "launch rejects an invalid stored model"
assert_not_contains "$(cat "$tmpd/launch.out")" 'pi --model $(id)' "launch does not print a shell command"
assert_contains "$(cat "$tmpd/launch.err")" "invalid" "launch explains the bad value"
set +e
ICHY_SETUP_CONFIG="$tmpd/poison-launch.conf" bash "$S" show >"$tmpd/show.out" 2>"$tmpd/show.err"
ec=$?
set -e
assert_status 0 "$ec" "show still prints the table for an invalid value"
assert_not_contains "$(cat "$tmpd/show.out")" 'pi --model $(id)' "show does not print a shell command"
assert_contains "$(cat "$tmpd/show.out")" 'skipped' "show says the launch command was skipped"

echo "test-ichy-models: OK"
