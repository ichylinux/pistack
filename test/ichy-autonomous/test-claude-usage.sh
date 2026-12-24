#!/usr/bin/env bash
# claude-usage.sh の JSON 解釈、時刻変換、異常系、トークン非漏洩の単体テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
U="$ROOT/skills/ichy-autonomous/scripts/claude-usage.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING || true

fail() {
  echo "test-claude-usage: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() {
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

# --- valid JSON with fractional seconds and timezone offsets ---------------
cat >"$tmpd/valid.json" <<'JSON'
{
  "five_hour": {
    "utilization": 42.5,
    "resets_at": "2026-12-23T17:40:00.987654+00:00"
  },
  "seven_day": {
    "utilization": 100,
    "resets_at": "2026-12-29T09:00:00+09:00"
  }
}
JSON

out="$(bash "$U" --from "$tmpd/valid.json")"
expected=$'five_hour_utilization=42.5\nfive_hour_resets_at=1798047600\nseven_day_utilization=100\nseven_day_resets_at=1798502400'
assert_eq "$expected" "$out" "valid JSON 4-line output and epoch conversion"

# --- resets_at is null or Z suffix -----------------------------------------
cat >"$tmpd/null-reset.json" <<'JSON'
{
  "five_hour": {
    "utilization": 0,
    "resets_at": null
  },
  "seven_day": {
    "utilization": 12,
    "resets_at": "2026-12-23T17:40:00Z"
  }
}
JSON

out2="$(bash "$U" --from "$tmpd/null-reset.json")"
expected2=$'five_hour_utilization=0\nfive_hour_resets_at=\nseven_day_utilization=12\nseven_day_resets_at=1798047600'
assert_eq "$expected2" "$out2" "null resets_at becomes empty"

# --- malformed JSON, missing keys, bad types -> exit 3, empty stdout -------
printf '{not json\n' >"$tmpd/broken.json"
printf '{"five_hour":{"utilization":10}}\n' >"$tmpd/missing-7d.json"
printf '{"five_hour":{"resets_at":null},"seven_day":{"utilization":1}}\n' >"$tmpd/missing-util.json"
printf '{"five_hour":{"utilization":true,"resets_at":null},"seven_day":{"utilization":1,"resets_at":null}}\n' >"$tmpd/bool-util.json"
printf '{"five_hour":{"utilization":10,"resets_at":"1:50am"},"seven_day":{"utilization":1,"resets_at":null}}\n' >"$tmpd/bad-ts.json"

for bad in \
  "$tmpd/no-such.json" \
  "$tmpd/broken.json" \
  "$tmpd/missing-7d.json" \
  "$tmpd/missing-util.json" \
  "$tmpd/bool-util.json" \
  "$tmpd/bad-ts.json"
do
  set +e
  bout="$(bash "$U" --from "$bad" 2>"$tmpd/bad.err")"
  bec=$?
  set -e
  assert_status 3 "$bec" "bad input $bad exits 3"
  assert_eq "" "$bout" "bad input $bad leaves stdout empty"
done

# --- usage error -> exit 2, empty stdout -----------------------------------
set +e
uout="$(bash "$U" --unknown 2>"$tmpd/u.err")"
uec=$?
set -e
assert_status 2 "$uec" "unknown flag exits 2"
assert_eq "" "$uout" "unknown flag stdout empty"

# --- missing credentials & token non-leakage on every failure --------------
FAKE_TOKEN="sk-ant-oat01-SECRET-FAKE-TOKEN-99887766"

# 1. Missing ~/.claude/.credentials.json
mkdir -p "$tmpd/home-empty"
set +e
hout="$(HOME="$tmpd/home-empty" bash "$U" 2>"$tmpd/h1.err")"
hec=$?
set -e
assert_status 3 "$hec" "missing credentials exits 3"
assert_eq "" "$hout" "missing credentials stdout empty"

# 2. Broken JSON containing token in ~/.claude/.credentials.json
mkdir -p "$tmpd/home-broken/.claude"
printf '{"claudeAiOauth":{"accessToken":"%s"' "$FAKE_TOKEN" >"$tmpd/home-broken/.claude/.credentials.json"
set +e
hout="$(HOME="$tmpd/home-broken" bash "$U" 2>"$tmpd/h2.err")"
hec=$?
set -e
assert_status 3 "$hec" "broken credentials JSON exits 3"
assert_eq "" "$hout" "broken credentials stdout empty"
if grep -qF -- "$FAKE_TOKEN" "$tmpd/h2.err"; then
  fail "token leaked in broken credentials stderr"
fi

# 3. Valid credentials with header-invalid token (newline) or failing network
mkdir -p "$tmpd/home-nl/.claude"
printf '{"claudeAiOauth":{"accessToken":"%s\\nextra"}}\n' "$FAKE_TOKEN" >"$tmpd/home-nl/.claude/.credentials.json"
set +e
hout="$(HOME="$tmpd/home-nl" bash "$U" 2>"$tmpd/h3.err")"
hec=$?
set -e
assert_status 3 "$hec" "newline token exits 3"
assert_eq "" "$hout" "newline token stdout empty"
if grep -qF -- "$FAKE_TOKEN" "$tmpd/h3.err"; then
  fail "token leaked in invalid token stderr"
fi

# 4. Network failure via unreachable proxy never touches real API and never leaks token
mkdir -p "$tmpd/home-net/.claude"
printf '{"claudeAiOauth":{"accessToken":"%s"}}\n' "$FAKE_TOKEN" >"$tmpd/home-net/.claude/.credentials.json"
set +e
hout="$(
  HOME="$tmpd/home-net" \
    https_proxy="http://127.0.0.1:1" HTTPS_PROXY="http://127.0.0.1:1" \
    bash "$U" 2>"$tmpd/h4.err"
)"
hec=$?
set -e
assert_status 3 "$hec" "unreachable proxy exits 3"
assert_eq "" "$hout" "unreachable proxy stdout empty"
if grep -qF -- "$FAKE_TOKEN" "$tmpd/h4.err"; then
  fail "token leaked in network failure stderr"
fi

# 5. Missing python3 exits 3
nopy="$tmpd/nopy"
mkdir -p "$nopy"
for cmd in awk bash env; do
  cmd_path="$(command -v "$cmd")"
  ln -s "$cmd_path" "$nopy/$cmd"
done
set +e
pout="$(PATH="$nopy" bash "$U" --from "$tmpd/valid.json" 2>"$tmpd/nopy.err")"
pec=$?
set -e
assert_status 3 "$pec" "missing python3 exits 3"
assert_eq "" "$pout" "missing python3 stdout empty"

echo "test-claude-usage: OK"
