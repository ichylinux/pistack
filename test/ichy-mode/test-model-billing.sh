#!/usr/bin/env bash
# model-billing.sh の契約テスト。実際の auth.json は読まない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-mode/scripts/model-billing.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-model-billing: FAIL: $*" >&2
  exit 1
}

# 既定の auth.json の場所を一時ディレクトリへ向け、利用者の auth.json を読まない
export PI_CODING_AGENT_DIR="$tmpd/agent-none"
export HOME="$tmpd/home"
mkdir -p "$HOME"

run() {
  set +e
  bash "$S" "$@" >"$tmpd/out" 2>"$tmpd/err"
  ec=$?
  set -e
}

expect() { # <want stdout line> <msg> -- args...
  local want="$1" msg="$2"
  shift 3
  run "$@"
  [[ "$ec" -eq 0 ]] || fail "$msg (exit $ec: $(cat "$tmpd/err"))"
  printf '%s\n' "$want" >"$tmpd/want"
  cmp -s "$tmpd/want" "$tmpd/out" || fail "$msg (got: $(cat "$tmpd/out"))"
}

expect_fail() { # <exit> <msg> -- args...
  local want="$1" msg="$2"
  shift 3
  run "$@"
  [[ "$ec" -eq "$want" ]] || fail "$msg (expected exit $want, got $ec)"
  [[ ! -s "$tmpd/out" ]] || fail "$msg prints nothing on stdout (got: $(cat "$tmpd/out"))"
}

cat >"$tmpd/auth.json" <<'JSON'
{
  "github-copilot": {"type": "oauth", "refresh": "secret-refresh", "access": "secret-access"},
  "openrouter": {"type": "api_key", "key": "secret-key"},
  "cursor": {"type": "api_key", "key": "secret-key"},
  "commandcode": {"type": "api_key", "key": "secret-key"},
  "my-oauth": {"type": "oauth"},
  "my-key": {"type": "api_key"},
  "odd": "not-an-object"
}
JSON

# --- AC-001: oauth はサブスク、api_key は payg、commandcode は payg -------------
expect subscription "oauth provider is subscription" -- github-copilot --auth "$tmpd/auth.json"
expect payg "api_key provider is payg" -- openrouter --auth "$tmpd/auth.json"
expect payg "commandcode is payg" -- commandcode --auth "$tmpd/auth.json"
expect subscription "an unknown oauth provider is subscription" -- my-oauth --auth "$tmpd/auth.json"
expect payg "an unknown api_key provider is payg" -- my-key --auth "$tmpd/auth.json"
expect payg "a non-object entry is payg" -- odd --auth "$tmpd/auth.json"
expect subscription "--auth=<path> is accepted" -- --auth="$tmpd/auth.json" github-copilot
run github-copilot --auth "$tmpd/auth.json"
if grep -q secret "$tmpd/out" "$tmpd/err"; then
  fail "credentials must not be printed"
fi

# --- AC-002: 既知表は auth.json に関係なくサブスク -------------------------------
known="openai openai-codex github-copilot google-ai-ultra kimi-coding meta xai opencode-go zai zai-coding-cn qwen-token-plan qwen-token-plan-cn qwen-token-plan-individual qwen-token-plan-individual-cn xiaomi-token-plan-ams xiaomi-token-plan-sgp xiaomi-token-plan-cn claude-code cursor"
count=0
for p in $known; do
  count=$((count + 1))
  printf '{"%s": {"type": "api_key"}}\n' "$p" >"$tmpd/key-only.json"
  expect subscription "$p is a known subscription even with api_key" -- "$p" --auth "$tmpd/key-only.json"
  expect subscription "$p is a known subscription without auth.json" -- "$p" --auth "$tmpd/no-such.json"
  # 既知表は auth.json を読まないので、壊れた auth.json でも答える
  printf '{broken' >"$tmpd/broken.json"
  expect subscription "$p does not need auth.json" -- "$p" --auth "$tmpd/broken.json"
done
[[ "$count" -eq 19 ]] || fail "the known table in this test has 19 providers (got $count)"
# スクリプトの表と、このテストの表が一致する
script_known="$(sed -n 's/^KNOWN_SUBSCRIPTIONS="\(.*\)"$/\1/p' "$S" | tr ' ' '\n' | sort)"
test_known="$(printf '%s\n' $known | sort)"
[[ "$script_known" == "$test_known" ]] || fail "the script's known table differs from the test's"
if printf '%s\n' "$script_known" | grep -qxF commandcode; then
  fail "commandcode must not be in the known table"
fi
# 前方一致や部分一致で表に当たらない
expect payg "a prefix of a known provider is not known" -- openai-extra --auth "$tmpd/auth.json"
expect payg "opencode (pay-per-use Zen) is not opencode-go" -- opencode --auth "$tmpd/auth.json"

# --- AC-003: 表に無く auth.json に無い provider は payg、既定の場所 --------------
expect payg "a provider missing from auth.json is payg" -- nowhere --auth "$tmpd/auth.json"
expect payg "no auth.json is payg" -- my-oauth --auth "$tmpd/no-such.json"
expect payg "the default location with no auth.json is payg" -- my-oauth
mkdir -p "$tmpd/agent"
cp "$tmpd/auth.json" "$tmpd/agent/auth.json"
PI_CODING_AGENT_DIR="$tmpd/agent" expect subscription "PI_CODING_AGENT_DIR/auth.json is read" -- my-oauth
mkdir -p "$HOME/.pi/agent"
cp "$tmpd/auth.json" "$HOME/.pi/agent/auth.json"
(
  unset PI_CODING_AGENT_DIR
  expect subscription "\$HOME/.pi/agent/auth.json is the default" -- my-oauth
)
PI_CODING_AGENT_DIR="$tmpd/agent-none" expect payg "--auth wins over the default" -- my-oauth --auth "$tmpd/no-such.json"

# --- AC-004: 引数誤りは exit 2、壊れた auth.json は exit 3 -----------------------
expect_fail 2 "no provider exits 2" --
expect_fail 2 "two providers exit 2" -- openai cursor
expect_fail 2 "provider/model exits 2" -- openai/gpt-5
expect_fail 2 "an empty provider exits 2" -- ""
expect_fail 2 "an unknown option exits 2" -- openai --bogus
expect_fail 2 "--auth without a value exits 2" -- openai --auth
expect_fail 2 "a duplicate --auth exits 2" -- openai --auth a --auth b
expect_fail 2 "a provider with a space exits 2" -- "open ai"
printf '{broken' >"$tmpd/broken.json"
expect_fail 3 "broken auth.json exits 3" -- my-oauth --auth "$tmpd/broken.json"
printf '[1, 2]\n' >"$tmpd/array.json"
expect_fail 3 "a non-object auth.json exits 3" -- my-oauth --auth "$tmpd/array.json"
mkdir -p "$tmpd/authdir"
expect_fail 3 "a directory as auth.json exits 3" -- my-oauth --auth "$tmpd/authdir"

echo "test-model-billing: OK"
