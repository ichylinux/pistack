#!/usr/bin/env bash
# quota-fallback.sh の終端判定と候補選出。実 pi と実 quota は使わない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
Q="$ROOT/skills/ichy-mode/scripts/quota-fallback.sh"
D="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-quota-fallback: FAIL: $*" >&2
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

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() {
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

command -v python3 >/dev/null 2>&1 || fail "python3 is required"

# --- AC-001 / AC-002: terminal patterns live in one file ------------------
patterns=(
  'GoUsageLimitError'
  'FreeUsageLimitError'
  'Monthly usage limit reached'
  'available balance'
  'insufficient_quota'
  'out of budget'
  'quota exceeded'
  'billing'
  'subscription_sharing_usage_limit_exceeded'
  'subscription_sharing_workplace_individual_usage_limit_exceeded'
  'code 1308'
)
body="$(cat "$Q")"
dispatch_body="$(cat "$D")"
for pat in "${patterns[@]}"; do
  assert_contains "$body" "$pat" "pattern lives in quota-fallback.sh: $pat"
  assert_not_contains "$dispatch_body" "$pat" "dispatch.sh does not own the pattern: $pat"
  printf 'x %s y\n' "$pat" >"$tmpd/hit.txt"
  set +e
  bash "$Q" match --file "$tmpd/hit.txt" >/dev/null
  ec=$?
  set -e
  assert_status 0 "$ec" "match accepts $pat"
done

printf 'gousagelimiterror\n' >"$tmpd/miss.txt"
for miss in 'gousagelimiterror' '429' 'too many requests' 'rate limit' 'unknown model' 'code: 1308' '1308'; do
  printf '%s\n' "$miss" >"$tmpd/miss.txt"
  set +e
  bash "$Q" match --file "$tmpd/miss.txt" >/dev/null
  ec=$?
  set -e
  assert_status 1 "$ec" "match rejects $miss"
done
printf 'GoUsageLimitError\n' | bash "$Q" match >/dev/null || fail "match reads stdin"

assert_contains "$body" "exceed your account's rate limit" "subscription rate pattern in quota-fallback.sh"
example_stderr=$'Incomplete Claude Code upstream response (status 429, upstream said: This request would exceed your account'\''s rate limit. Please try again later.)'
printf '%s\n' "$example_stderr" >"$tmpd/sub-rate.txt"
set +e
kind="$(bash "$Q" match --file "$tmpd/sub-rate.txt" --failed-provider claude-code --emit-kind)"
ec=$?
set -e
assert_status 0 "$ec" "subscription rate stderr matches with claude-code"
assert_eq "subscription_rate" "$kind" "emit-kind is subscription_rate"
set +e
bash "$Q" match --file "$tmpd/sub-rate.txt" --failed-provider prov-a --emit-kind >/dev/null
ec=$?
set -e
assert_status 1 "$ec" "subscription rate stderr does not match payg failed provider"

# --- Claude Code window rate-limit patterns (subscription_rate only) -------
for sub_pat in \
  "Claude Code API error: You've hit your 5-hour limit · resets 1:50am (Asia/Tokyo)" \
  "Claude Code API error: You've hit your session limit · resets 3pm" \
  "Claude Code API error: You've hit your weekly limit · resets Dec 29"
do
  printf '%s\n' "$sub_pat" >"$tmpd/cc-sub.txt"
  set +e
  kind="$(bash "$Q" match --file "$tmpd/cc-sub.txt" --failed-provider claude-code --emit-kind)"
  ec=$?
  set -e
  assert_status 0 "$ec" "window limit matches claude-code: $sub_pat"
  assert_eq "subscription_rate" "$kind" "window limit emits subscription_rate: $sub_pat"

  set +e
  bash "$Q" match --file "$tmpd/cc-sub.txt" --failed-provider prov-a --emit-kind >/dev/null
  ec=$?
  set -e
  assert_status 1 "$ec" "window limit rejected for payg provider: $sub_pat"

  set +e
  bash "$Q" match --file "$tmpd/cc-sub.txt" --emit-kind >/dev/null
  ec=$?
  set -e
  assert_status 1 "$ec" "window limit rejected without --failed-provider: $sub_pat"
done

printf '%s\n' "Claude Code API error: You've hit your fast limit" >"$tmpd/cc-fast.txt"
set +e
bash "$Q" match --file "$tmpd/cc-fast.txt" --failed-provider claude-code --emit-kind >/dev/null
ec=$?
set -e
assert_status 1 "$ec" "fast limit is not a terminal/subscription rate pattern"

# --- --emit-window: which window the text names -----------------------------
check_window() { # <expected exit> <expected stdout> <text> <label>
  local out ec
  printf '%s\n' "$3" >"$tmpd/window.txt"
  set +e
  out="$(bash "$Q" match --emit-window --failed-provider claude-code --file "$tmpd/window.txt")"
  ec=$?
  set -e
  assert_status "$1" "$ec" "emit-window: $4"
  assert_eq "$2" "$out" "emit-window: $4"
  set +e
  out="$(bash "$Q" match --emit-window --failed-provider claude-code <"$tmpd/window.txt")"
  ec=$?
  set -e
  assert_status "$1" "$ec" "emit-window from stdin: $4"
  assert_eq "$2" "$out" "emit-window from stdin: $4"
}
check_window 0 seven_day "Claude Code API error: You've hit your weekly limit · resets Dec 29" "weekly limit"
check_window 0 unknown "Claude Code API error: You've hit your 5-hour limit" "5-hour limit"
check_window 0 unknown "GoUsageLimitError" "terminal pattern"
check_window 1 "" "too many requests" "no match"
set +e
out="$(bash "$Q" match --emit-window --emit-kind --failed-provider claude-code --file "$tmpd/window.txt" 2>/dev/null)"
ec=$?
set -e
assert_status 2 "$ec" "emit-window with emit-kind"
assert_eq "" "$out" "emit-window with emit-kind prints nothing"

# --- fixtures: ids and prices are test doubles, not a catalog -------------
cat >"$tmpd/store.json" <<'JSON'
{
  "prov-a": {
    "models": [
      {"id": "model-a", "cost": {"input": 1, "output": 10, "cacheRead": 0, "cacheWrite": 0}, "thinkingLevelMap": {"low": "low", "medium": "medium", "high": "high"}},
      {"id": "cfg-model", "cost": {"input": 1, "output": 10, "cacheRead": 0, "cacheWrite": 0}, "thinkingLevelMap": {"low": "low", "medium": "medium", "high": "high"}},
      {"id": "model-a@256k", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a@500k", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a-fast", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a@1m", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a@300k", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a:fast", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a:slow", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a:free", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-a@1m:fast", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "other:free", "cost": {"output": 12}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-close", "cost": {"output": 14}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-far", "cost": {"output": 15}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-zero", "cost": {"output": 0}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-nocost", "thinkingLevelMap": {"high": "high"}},
      {"id": "model-under", "cost": {"output": 6}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-half", "cost": {"output": 5}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-tie", "cost": {"output": 10}, "thinkingLevelMap": {"low": "low", "high": "high"}},
      {"id": "model-nomap", "cost": {"output": 10}},
      {"id": "model-off", "cost": {"output": 10}, "thinkingLevelMap": {"off": null, "low": "low", "high": "high"}},
      {"id": "model-missing", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "deep/seek", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}
    ]
  },
  "prov-b": {
    "models": [
      {"id": "model-a", "cost": {"output": 10}, "thinkingLevelMap": {"medium": "medium"}}
    ]
  },
  "cursor": {
    "models": [
      {"id": "model-c", "cost": {"output": 10}, "thinkingLevelMap": {"max": "max"}},
      {"id": "model-d", "cost": {"output": 10}, "thinkingLevelMap": {"low": "low"}}
    ]
  },
  "claude-code": {
    "models": [
      {"id": "model-a", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "model-alt", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}
    ]
  }
}
JSON
cat >"$tmpd/cursor.json" <<'JSON'
{
  "models": [
    {
      "id": "model-c",
      "parameters": [
        {
          "id": "reasoning_effort",
          "values": [
            {"value": "low", "displayName": "Low"},
            {"value": "high", "displayName": "High"}
          ]
        }
      ]
    }
  ]
}
JSON
cat >"$tmpd/list.txt" <<'LIST'
provider model
prov-a model-a
prov-a model-a@256k
prov-a model-a@500k
prov-a model-a-fast
prov-a model-a@1m
prov-a model-a@300k
prov-a model-a:fast
prov-a model-a:slow
prov-a model-a:free
prov-a model-a@1m:fast
prov-a other:free
prov-a model-close
prov-a model-far
prov-a model-zero
prov-a model-nocost
prov-a model-under
prov-a model-half
prov-a model-tie
prov-a model-nomap
prov-a model-off
prov-b model-a
cursor model-c
cursor model-d
prov-a deep/seek
claude-code model-a
claude-code model-alt
LIST

# The candidates are the [pi] model list; inherit is the implicit last entry.
write_fb() {
  ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool "$1" >/dev/null
}

run_select() {
  set +e
  ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select \
      --role implementer \
      --models-store "$tmpd/store.json" \
      --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" \
      "$@" >"$tmpd/sel.out" 2>"$tmpd/sel.err"
  sec=$?
  set -e
}

# --- AC-006: unset list, implicit inherit ---------------------------------
ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool "" >/dev/null
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 1 "$sec" "an unset list exits 1"
assert_contains "$(cat "$tmpd/sel.err")" "unset" "an unset list says unset"

# old role fallback keys are never read: they are not the candidates
printf '[pi]\nimplementer_fallback=prov-a/model-close,inherit\n' >"$tmpd/models.conf"
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 1 "$sec" "an old fallback key alone is an unset list"
# a v0 file (no version) is not read as a candidate list, even if it has pool=
printf '[pi]\npool=prov-a/model-close\n' >"$tmpd/models.conf"
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 1 "$sec" "a v0 pool is not read as a list"

write_fb 'prov-a/model-far'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "inherit with a different resolution exits 0"
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "the implicit inherit is adopted"

# the failed model itself is in the list: it is skipped, not rerun
write_fb 'prov-a/model-a,prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "the failed entry is skipped"
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "the next list entry is adopted"

# --- AC-007: skip rules and adoption --------------------------------------
write_fb 'prov-a/model-missing,prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "a listed close model is adopted"
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "missing list entry is skipped and effort stays high"

write_fb 'prov-a/model-a@256k,prov-a/model-a@500k,prov-a/model-a-fast,prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "variants are skipped"
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "same-base variants are not adopted"

write_fb 'prov-b/model-a'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort medium
assert_status 0 "$sec" "another provider with the same base id can be adopted"
assert_eq $'provider=prov-b\nmodel=model-a\nthinking=medium' "$(cat "$tmpd/sel.out")" \
  "cross-provider base id is not a shared-quota variant"

write_fb 'prov-a/model-half,prov-a/model-under'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "price boundary selects the closer model"
assert_eq $'provider=prov-a\nmodel=model-under\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "relative difference of 0.5 is skipped and 0.4 is adopted"

write_fb 'prov-a/deep/seek'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "a model id may contain a slash"
assert_eq $'provider=prov-a\nmodel=deep/seek\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "only the first slash separates provider and model"

write_fb 'prov-a/model-zero,prov-a/model-nocost,prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "a candidate with output 0 or no cost is skipped"

# --- subscription rate limit: list order skips the failed provider --------
write_fb 'claude-code/model-alt,prov-a/model-close'
run_select --failed-provider claude-code --failed-model model-a \
  --resolved-provider prov-b --resolved-model model-a --effort high
assert_eq $'provider=claude-code\nmodel=model-alt\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "list order may pick another model on the same provider"
run_select --failed-provider claude-code --failed-model model-a \
  --resolved-provider prov-b --resolved-model model-a --effort high \
  --subscription-rate-limit
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "subscription-rate-limit skips the failed provider in list order"

# --- AC-008: undecidable failed price, all skipped, exclude ---------------
write_fb 'prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-zero \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "failed output 0 falls through to inherit"
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "failed output 0 does not adopt a close model"

run_select --failed-provider prov-a --failed-model model-nocost \
  --resolved-provider other --resolved-model other-model --effort high
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "a missing failed cost falls through to inherit"

run_select --failed-provider prov-a --failed-model model-zero \
  --resolved-provider prov-a --resolved-model model-zero --effort high
assert_status 4 "$sec" "undecidable price stops when inherit is the failed model"

write_fb 'prov-a/model-far'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "skipping every concrete candidate adopts inherit"
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "an out-of-range list becomes inherit"

run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider prov-a --resolved-model model-a --effort high
assert_status 4 "$sec" "all-skipped inherit stops when it is the failed model"

write_fb 'prov-a/model-close,prov-a/model-under'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high \
  --exclude prov-a/model-close
assert_status 0 "$sec" "exclude skips an already used candidate"
assert_eq $'provider=prov-a\nmodel=model-under\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "the next in-range candidate is adopted"

write_fb 'prov-a/model-far'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high \
  --exclude inherit
assert_status 4 "$sec" "an excluded terminal inherit stops"

# --- AC-009: effort rounding ----------------------------------------------
write_fb 'prov-a/model-tie'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort medium
assert_eq $'provider=prov-a\nmodel=model-tie\nthinking=low' "$(cat "$tmpd/sel.out")" \
  "a tie rounds to the earlier level"

write_fb 'prov-a/model-off'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort off
assert_eq $'provider=prov-a\nmodel=model-off\nthinking=low' "$(cat "$tmpd/sel.out")" \
  "a null level is unsupported and the nearer level is used"

write_fb 'prov-a/model-nomap'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_eq $'provider=prov-a\nmodel=model-nomap\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "a model without level information keeps the effort"

write_fb 'cursor/model-c'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort xhigh
assert_eq $'provider=cursor\nmodel=model-c\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "cursor effort comes from reasoning_effort values"

write_fb 'cursor/model-d'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_eq $'provider=cursor\nmodel=model-d\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "a cursor model absent from the cursor list keeps the effort"

# inherit always resolves to the parent (--resolved-*): models.conf has no role model.
# An empty failed pair is that same resolved launch.
run_role() {
  set +e
  ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role reviewer \
      --models-store "$tmpd/store.json" \
      --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" \
      "$@" >"$tmpd/sel.out" 2>"$tmpd/sel.err"
  sec=$?
  set -e
}

ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool 'prov-a/model-far' >/dev/null
run_role --failed-provider prov-a --failed-model model-a \
  --resolved-provider prov-a --resolved-model model-a
assert_status 4 "$sec" "a parent equal to the failed model stops inherit"
[[ ! -s "$tmpd/sel.out" ]] || fail "a same-model parent must not adopt inherit"

run_role --failed-provider prov-a --failed-model model-a \
  --resolved-provider parent-prov --resolved-model parent-model
assert_status 0 "$sec" "a different parent adopts inherit"
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "inherit resolves to the parent"

ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool 'prov-a/model-close' >/dev/null
run_role --failed-provider "" --failed-model "" \
  --resolved-provider prov-a --resolved-model cfg-model --effort high
assert_status 0 "$sec" "an empty failed pair still prices concrete candidates"
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "an empty failed pair adopts the close candidate"

ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool 'prov-a/model-far' >/dev/null
run_role --failed-provider "" --failed-model "" \
  --resolved-provider prov-a --resolved-model cfg-model
assert_status 4 "$sec" "an empty failed pair stops when inherit is that model"
[[ ! -s "$tmpd/sel.out" ]] || fail "an empty failed inherit must not print a candidate"

# --- catalog suffixes, and a provider the price file does not contain ------
write_fb 'prov-a/model-a@1m,prov-a/model-a@300k,prov-a/model-a:fast,prov-a/model-a:slow,prov-a/model-a:free,prov-a/model-a@1m:fast,prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "catalog suffixes of the failed model are skipped"
assert_eq $'provider=prov-a\nmodel=model-close\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "a different id is adopted after the suffixes"

write_fb 'prov-a/other:free'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high
assert_status 0 "$sec" "a different id with a catalog suffix can be adopted"
assert_eq $'provider=prov-a\nmodel=other:free\nthinking=high' "$(cat "$tmpd/sel.out")" \
  "the suffix rule is not a blanket skip"

cat >"$tmpd/catalog-store.json" <<'JSON'
{
  "claude-code": {"models": [{"id": "other", "cost": {"output": 10}}]},
  "github-copilot": {"models": [{"id": "other", "cost": {"output": 10}}]},
  "openrouter": {
    "models": [
      {"id": "model-close", "cost": {"output": 12}, "thinkingLevelMap": {"high": "high"}}
    ]
  }
}
JSON
cat >"$tmpd/catalog-list.txt" <<'LIST'
provider model
commandcode model-a
commandcode model-a:free
cursor model-a@1m
cursor model-a@300k
cursor model-a:fast
cursor model-a:slow
openrouter model-close
LIST
ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool 'commandcode/model-a:free,cursor/model-a@1m,cursor/model-a@300k,cursor/model-a:fast,cursor/model-a:slow,openrouter/model-close' >/dev/null
run_role --failed-provider commandcode --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high \
  --models-store "$tmpd/catalog-store.json" --list-models "$tmpd/catalog-list.txt"
assert_status 0 "$sec" "a provider missing from the price file falls through to inherit"
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "concrete candidates are not adopted without a failed price"
run_role --failed-provider commandcode --failed-model model-a \
  --resolved-provider commandcode --resolved-model model-a --effort high \
  --models-store "$tmpd/catalog-store.json" --list-models "$tmpd/catalog-list.txt"
assert_status 4 "$sec" "the same missing-price provider stops instead of repeating"
[[ ! -s "$tmpd/sel.out" ]] || fail "a repeated primary must not print a candidate"

# --- select exit 2 and 3 ----------------------------------------------------
set +e
ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$Q" select --role no-such \
  >"$tmpd/sel.out" 2>"$tmpd/sel.err"
sec=$?
set -e
assert_status 2 "$sec" "an unknown role exits 2"
assert_contains "$(cat "$tmpd/sel.err")" "unknown role" "an unknown role names the role"
assert_contains "$(cat "$tmpd/sel.err")" "staff" "an unknown role lists staff"
ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool 'prov-a/model-far' >/dev/null
set +e
ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
  bash "$Q" select --role staff \
    --failed-provider prov-a --failed-model model-a \
    --resolved-provider other --resolved-model other-model \
    --effort high \
    --models-store "$tmpd/store.json" \
    --cursor-list "$tmpd/cursor.json" \
    --list-models "$tmpd/list.txt" >"$tmpd/sel.out" 2>"$tmpd/sel.err"
sec=$?
set -e
assert_status 0 "$sec" "staff is an accepted role"
assert_eq "inherit" "$(cat "$tmpd/sel.out")" "staff adopts the implicit inherit"
assert_not_contains "$(cat "$tmpd/sel.err")" "unknown role" "staff is not an unknown role"
usage="$(bash "$Q" --help 2>&1)"
assert_contains "$usage" 'implementer|reviewer|techlead|staff' "usage lists staff"
assert_not_contains "$usage" 'pdm' "usage no longer lists pdm"
set +e
bash "$Q" select --role pdm --state "$tmpd/pdm.state" >"$tmpd/pdm.out" 2>"$tmpd/pdm.err"
pdm_ec=$?
set -e
assert_status 2 "$pdm_ec" "pdm is not a role"
assert_contains "$(cat "$tmpd/pdm.err")" "unknown role: pdm" "pdm is rejected as an unknown role"

write_fb 'prov-a/model-close'
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high \
  --list-models "$tmpd/missing-list.txt"
assert_status 3 "$sec" "a missing model list exits 3"
assert_contains "$(cat "$tmpd/sel.err")" "cannot read list-models" "a missing model list is reported"

printf '{' >"$tmpd/bad-store.json"
run_select --failed-provider prov-a --failed-model model-a \
  --resolved-provider other --resolved-model other-model --effort high \
  --models-store "$tmpd/bad-store.json"
assert_status 3 "$sec" "broken price JSON exits 3"
assert_contains "$(cat "$tmpd/sel.err")" "cannot read model facts" "broken price JSON is reported"

# PATH の先頭にあるラッパー（スクリプト）は、次の実体を PATH から探す。PATH を nopy だけに
# すると実体を見つけられないので、スクリプトではない最初のものを使う。
real_command() { # <name>
  local path magic
  while IFS= read -r path; do
    magic=""
    LC_ALL=C IFS= read -r -n 2 magic <"$path" 2>/dev/null || true
    [[ "$magic" == '#!' ]] && continue
    printf '%s\n' "$path"
    return 0
  done < <(type -a -P "$1")
  return 1
}
wrapped="$tmpd/wrapped"
mkdir -p "$wrapped"
printf '#!/bin/sh\nexit 127\n' >"$wrapped/rm"
chmod +x "$wrapped/rm"
[[ "$(PATH="$wrapped:$PATH" real_command rm)" == "$(real_command rm)" ]] ||
  fail "a script wrapper on PATH must be skipped"

nopy="$tmpd/nopy"
mkdir -p "$nopy"
for cmd in bash mktemp sed rm awk dirname cat env git tr; do
  cmd_path="$(real_command "$cmd")" || fail "no real $cmd on PATH"
  ln -s "$cmd_path" "$nopy/$cmd"
done
set +e
PATH="$nopy" ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
  bash "$Q" select --role implementer \
    --failed-provider prov-a --failed-model model-a \
    --resolved-provider other --resolved-model other-model --effort high \
    --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
    --list-models "$tmpd/list.txt" >"$tmpd/sel.out" 2>"$tmpd/sel.err"
sec=$?
set -e
assert_status 3 "$sec" "a missing python3 exits 3"
assert_contains "$(cat "$tmpd/sel.err")" "python3 not found" "a missing python3 is reported"

# --- AC-011: PdM rules and host differences --------------------------------
section="$(awk '
  $0 == "## 利用上限" { f = 1; next }
  f && /^## / { exit }
  f { print }
' "$MODE")"
[[ -n "$section" ]] || fail "ichy-mode SKILL.md is missing the usage-limit section"
for needle in \
  '一覧が未設定なら何もしない' \
  '候補ごとに1回' \
  'セッショントークの「同じサブエージェントを1回だけ再起動」とは別' \
  '最大3周には数えない' \
  '席を外せる一言を出さない' \
  '実際に渡した値' \
  '残' \
  '未知のモデルは対象外' \
  'payg の一時的なレート制限' \
  'dispatch: subscription-rate-limit' \
  '明示の provider と model を付けない再起動' \
  'dispatch: usage limit' \
  'その行が無ければ、サブエージェントの失敗であり、再起動しない' \
  '0 以外を返したときは再起動しない' \
  '1、2、3 は失敗'
do
  assert_contains "$section" "$needle" "SKILL usage-limit section mentions: $needle"
done
assert_not_contains "$section" "dispatch.sh" "SKILL usage-limit section does not name dispatch.sh"

hosts="$(awk '
  $0 == "## 利用上限" { f = 1; next }
  f && /^## / { exit }
  f { print }
' "$HOSTS")"
[[ -n "$hosts" ]] || fail "shared/hosts.md is missing the usage-limit section"
for needle in \
  'exit 5' \
  'dispatch: usage limit' \
  'GoUsageLimitError' \
  'rate limit' \
  'too many requests' \
  '429' \
  'quota-fallback.sh' \
  'ロール別の代替列は無い' \
  'pi --list-models' \
  'models-store.json' \
  'cursor-sdk-model-list.json' \
  'reasoning_effort' \
  'thinkingLevelMap' \
  '0.5' \
  '@256k' \
  '@500k' \
  '@300k' \
  '@1m' \
  '-fast' \
  ':fast' \
  ':slow' \
  ':free' \
  'dispatch 自身の 2 / 3 / 4' \
  '0 以外は再起動しない' \
  '`1` / `2` / `3` は失敗' \
  '価格ファイルに無い provider' \
  'model = <provider>/<model>' \
  '末尾に暗黙の `inherit`' \
  'v1 では検出しない' \
  'auth.json' \
  'unknown model' \
  '明示の provider と model を付けない再起動' \
  '`cleanup` は `staff`' \
  'dispatch: subscription-rate-limit' \
  '--subscription-rate-limit'
do
  assert_contains "$hosts" "$needle" "hosts usage-limit section mentions: $needle"
done

echo "test-quota-fallback: OK"
