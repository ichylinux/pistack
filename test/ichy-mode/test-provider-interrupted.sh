#!/usr/bin/env bash
# 接続の中断と一時的なレート制限の判定（quota-fallback.sh interrupted）と、
# 他のプロバイダだけからの選出（select --other-provider）。実 pi は使わない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
Q="$ROOT/skills/ichy-mode/scripts/quota-fallback.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-provider-interrupted: FAIL: $*" >&2
  exit 1
}

# --- interrupted: the kind of the final error ------------------------------
expect_kind() { # <kind or none> <text>
  local out ec=0
  printf '%s\n' "$2" >"$tmpd/err.txt"
  out="$(bash "$Q" interrupted --file "$tmpd/err.txt")" || ec=$?
  if [[ "$1" == "none" ]]; then
    [[ "$ec" -eq 1 && -z "$out" ]] || fail "not an interruption: $2 (ec=$ec out=$out)"
  else
    [[ "$ec" -eq 0 && "$out" == "$1" ]] || fail "expected $1: $2 (ec=$ec out=$out)"
  fi
}

run_msg='Cursor SDK run interrupted. Cursor may already have received the prompt or performed work. Check the run before resending.'
sync_warn='16:28:00.522 WARN  Failed to sync managed skills from source meta={error: ConnectError: [internal] Stream closed with error code NGHTTP2_INTERNAL_ERROR}'
while IFS= read -r line; do
  expect_kind connection "$line"
done <<EOF
$run_msg
Stream closed with error code NGHTTP2_INTERNAL_ERROR
Network error: Cursor SDK request failed during network or service I/O. Check your connection.
Network connection lost.
Connection error.
terminated
terminated: read ECONNRESET
connect ETIMEDOUT 192.0.2.1:443
TypeError: fetch failed
socket hang up
The connection to the provider was reset
OpenAI Responses stream ended before a terminal response event
Request timed out.
Claude Code stream timed out
The operation timed out.
Connection timeout
Connect Timeout Error (attempted address: api.example.com:443, timeout: 10000ms)
Request timeout
Headers Timeout Error
HeadersTimeoutError: Headers Timeout Error
Body Timeout Error
request to https://api.example.com/v1/messages failed, reason:
EOF
while IFS= read -r line; do
  expect_kind rate_limit "$line"
done <<'EOF'
429
429: {"error":{"message":"slow down"}}
429 status code (no body)
upstream response (status 429, try later)
{"error":{"code":429}}
Too Many Requests
Rate limit exceeded
ThrottlingException: slow down
EOF
while IFS= read -r line; do
  expect_kind none "$line"
done <<'EOF'
unknown model
400 invalid request: max_tokens 429 is too low
request req_4290 failed
400 invalid request: timeout must be positive
invalid request timeout: -1
unknown option: --timeout
Cancelled: prompt interrupted.
Cancelled: Cursor SDK run was cancelled.
Operation aborted
This operation was aborted
503 overloaded
Response was truncated: the model reached its output token limit.
Extension error (/x/ext.ts): fetch failed
Warning: network error while checking for updates
EOF
# The SDK logs a failed background sync while the run goes on: only the final error counts.
expect_kind none "$sync_warn"
expect_kind none "$sync_warn"$'\n''unknown model'
expect_kind none "$sync_warn"$'\n''Cancelled: prompt interrupted.'
expect_kind connection "$sync_warn"$'\n'"$run_msg"
expect_kind connection $'\033[31mConnection error.\033[39m'
expect_kind none "fetch failed"$'\n'"$(for i in $(seq 20); do echo "line $i"; done)"
printf '%s\n' "$run_msg" | bash "$Q" interrupted >/dev/null || fail "interrupted reads stdin"
ec=0
bash "$Q" match --file <(printf '%s\n' "$run_msg") >/dev/null || ec=$?
[[ "$ec" -eq 1 ]] || fail "match does not call an interruption a usage limit"
ec=0
bash "$Q" interrupted --no-such >/dev/null 2>&1 || ec=$?
[[ "$ec" -eq 2 ]] || fail "an unknown option exits 2"

# --- select --other-provider ------------------------------------------------
# prov-a (the failed one) has no price at all; prov-c is far, prov-b has none.
cat >"$tmpd/store.json" <<'JSON'
{
  "prov-b": {"models": [{"id": "b1", "thinkingLevelMap": {"medium": "medium"}}]},
  "prov-c": {"models": [{"id": "c1", "cost": {"output": 100}}]},
  "claude-code": {"models": [{"id": "s1", "cost": {"output": 100}}]}
}
JSON
printf '{"models": []}\n' >"$tmpd/cursor.json"
printf '{}\n' >"$tmpd/auth.json"
printf '%s\n' 'provider model' 'prov-a a1' 'prov-a a2' 'prov-b b1' 'prov-c c1' 'claude-code s1' >"$tmpd/list.txt"
state="$tmpd/state/x.state"
pool() { ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool "$1" >/dev/null; }
sel() { # <failed provider/model or empty> <parent provider/model or empty> [extra...]
  local failed="$1" parent="$2"
  shift 2
  sec=0
  ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer --effort high \
      --failed-provider "${failed%%/*}" --failed-model "${failed#*/}" \
      --resolved-provider "${parent%%/*}" --resolved-model "${parent#*/}" \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" --auth "$tmpd/auth.json" "$@" \
      >"$tmpd/out" 2>"$tmpd/err" || sec=$?
}
picked() { # <expected stdout> <message>
  [[ "$sec" -eq 0 && "$(cat "$tmpd/out")" == "$1" ]] ||
    fail "$2 (ec=$sec out=$(cat "$tmpd/out") err=$(cat "$tmpd/err"))"
}
stopped() { # <message>
  [[ "$sec" -eq 4 && ! -s "$tmpd/out" ]] || fail "$1 (ec=$sec out=$(cat "$tmpd/out"))"
}

pool 'prov-a/a2,prov-b/b1,prov-c/c1'
sel prov-a/a1 prov-p/p1
picked inherit "without the option a missing price still ends in inherit"
sel prov-a/a1 prov-p/p1 --other-provider
picked $'provider=prov-c\nmodel=c1\nthinking=high' "a priced other provider comes before one without a price (AC-016), effort rounded"
pool 'prov-a/a2,prov-b/b1,claude-code/s1'
sel prov-a/a1 prov-p/p1 --other-provider
picked $'provider=claude-code\nmodel=s1\nthinking=high' "subscription first applies"

# The strength tiers apply; a blocked entry in range does not hold the range.
base="$tmpd/baseline"
export ICHY_MODE_PDM_BASELINE_FILE="$base"
printf 'baseline=prov-p/p1\nbaseline_effort=high\n' >"$base"
range="$(bash "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" range implementer)"
[[ "$range" == *"apply=yes"* && "$range" == *"min=weaker"* && "$range" == *"max=same"* ]] ||
  fail "the fixture baseline must give implementer weaker..same ($range)"
pool 'prov-a/a2,prov-b/b1,prov-c/c1'
sel prov-a/a1 prov-p/p1 --other-provider --strength prov-a/a2=same --strength prov-b/b1=stronger --strength prov-c/c1=weaker
picked $'provider=prov-c\nmodel=c1\nthinking=high' "the entry in range is chosen first"
sel prov-a/a1 prov-a/a1 --other-provider --strength prov-a/a2=same --strength prov-b/b1=stronger --strength prov-c/c1=stronger
picked $'provider=prov-c\nmodel=c1\nthinking=high' "out of range: the priced entry comes first when nothing else is left"
unset ICHY_MODE_PDM_BASELINE_FILE

# inherit: only a known parent on another provider.
pool 'prov-a/a2'
sel prov-a/a1 prov-p/p1 --other-provider
picked inherit "a parent on another provider is used"
sel prov-a/a1 prov-a/a9 --other-provider
stopped "a parent on the failed provider stops"
sel prov-a/a1 "" --other-provider
stopped "an unknown parent stops"
sel "" "" --other-provider
stopped "an unknown failed provider stops"
sel "" prov-a/a1 --other-provider
stopped "an inherit launch counts as the parent's provider"

# Real model ids may start with ~ (openrouter/~vendor/model).
pool 'prov-d/~vendor/m2,prov-b/b1'
sel prov-d/~vendor/m1 prov-p/p1 --other-provider --state "$state"
picked $'provider=prov-b\nmodel=b1\nthinking=medium\nattempt=1' "a failed model with ~ is accepted"
sel prov-b/b1 prov-p/p1 --other-provider --state "$state"
[[ "$sec" -eq 0 ]] || fail "a state with a ~ model is read (ec=$sec err=$(cat "$tmpd/err"))"
bash "$Q" clear --state "$state" >/dev/null
pool 'prov-d/~vendor/m1,prov-b/b1'
sel prov-a/a1 prov-p/p1 --other-provider
picked $'provider=prov-b\nmodel=b1\nthinking=medium' "an unlisted ~ entry does not hide the next one"
pool 'prov-a/~vendor/m2'
sel prov-a/~vendor/m1 prov-a/a9 --other-provider
stopped "only ~ entries of the failed provider: stop"

# One launch sequence never returns to a provider that failed in it.
pool 'prov-a/a2,prov-b/b1,prov-c/c1'
sel prov-a/a1 prov-a/a1 --other-provider --state "$state"
picked $'provider=prov-c\nmodel=c1\nthinking=high\nattempt=1' "first interruption"
grep -qxF $'blocked\tprov-a' "$state" || fail "the state records the blocked provider"
sel prov-c/c1 prov-a/a1 --other-provider --state "$state"
picked $'provider=prov-b\nmodel=b1\nthinking=medium\nattempt=2' "second interruption skips both providers"
sel prov-b/b1 prov-a/a1 --other-provider --state "$state"
stopped "nothing is left: stop, no restart on the same provider"
[[ "$(grep -c $'^blocked\tprov-a$' "$state")" -eq 1 ]] || fail "a blocked provider is recorded once"

# A usage limit after an interruption keeps the interrupted provider out.
bash "$Q" clear --state "$state" >/dev/null
sel prov-a/a1 prov-a/a9 --other-provider --state "$state"
sel prov-b/b1 prov-a/a9 --state "$state"
stopped "a later usage limit does not inherit the interrupted provider"
# An interruption after a usage limit leaves both failed providers out.
bash "$Q" clear --state "$state" >/dev/null
sel prov-a/a1 prov-p/p1 --state "$state"
picked $'inherit\nattempt=1' "the usage limit falls to the parent"
sel "" prov-p/p1 --other-provider --state "$state"
picked $'provider=prov-c\nmodel=c1\nthinking=high\nattempt=2' "prov-a stays out after its usage limit"

# --- documents ---------------------------------------------------------------
section() { awk '$0 == "## 接続の中断" { f = 1; next } f && /^## / { exit } f' "$1"; }
mode="$(section "$MODE")"
for needle in 'dispatch: provider interrupted' '--other-provider' '同じプロバイダでは起動し直さない' \
  '前のサブエージェントは、このステップの途中でプロバイダとの接続が切れて終了した' '続きから進める' \
  '最初からやり直さない' '変更を取り消さない' '新しく作らない' '`spec` / `execute` / `review` / `fix` / `retro` / `cleanup`'; do
  [[ "$mode" == *"$needle"* ]] || fail "SKILL.md interruption section misses: $needle"
done
hosts="$(section "$HOSTS")"
for needle in 'exit 6' 'dispatch: provider interrupted (connection)' 'dispatch: provider interrupted (rate_limit)' \
  '--other-provider' 'ICHY_USAGE_LIMIT_LOG' '価格で候補を外さない' '検出しない'; do
  [[ "$hosts" == *"$needle"* ]] || fail "hosts.md interruption section misses: $needle"
done

echo "test-provider-interrupted: OK"
