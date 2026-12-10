#!/usr/bin/env bash
# quota-fallback.sh select --state: 起動列の累積をスクリプトが持つ。実 pi は使わない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
Q="$ROOT/skills/ichy-mode/scripts/quota-fallback.sh"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-quota-fallback-state: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

command -v python3 >/dev/null 2>&1 || fail "python3 is required"

cat >"$tmpd/store.json" <<'JSON'
{
  "prov-a": {"models": [{"id": "model-x", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}]},
  "prov-b": {"models": [{"id": "model-y", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}]},
  "prov-c": {"models": [{"id": "model-z", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}]}
}
JSON
printf '{"models": []}\n' >"$tmpd/cursor.json"
printf '%s\n' 'provider model' 'prov-a model-x' 'prov-b model-y' 'prov-c model-z' >"$tmpd/list.txt"
printf '[pi]\nimplementer_fallback=prov-b/model-y,prov-a/model-x,prov-c/model-z,inherit\n' >"$tmpd/models.conf"

state="$tmpd/claims/fallback-demo-fix.state"
select_once() { # <failed provider> <failed model>
  set +e
  ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer \
      --failed-provider "$1" --failed-model "$2" \
      --resolved-provider other --resolved-model other-model --effort high \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" --state "$state" >"$tmpd/out" 2>"$tmpd/err"
  sec=$?
  set -e
}

# 元の起動 X が落ちる -> Y
select_once prov-a model-x
assert_eq "$sec" 0 "first select"
assert_eq "$(cat "$tmpd/out")" $'provider=prov-b\nmodel=model-y\nthinking=high\nattempt=1' "first choice"
[[ -f "$state" ]] || fail "state file should be created with its directory"

# Y も落ちる。失敗した Y だけを渡しても、X は state から除外され Z になる。
select_once prov-b model-y
assert_eq "$sec" 0 "second select"
assert_eq "$(cat "$tmpd/out")" $'provider=prov-c\nmodel=model-z\nthinking=high\nattempt=2' "X is not chosen again"

# Z も落ちる -> inherit、その次は inherit も除外されて停止。
select_once prov-c model-z
assert_eq "$sec" 0 "third select"
assert_eq "$(cat "$tmpd/out")" $'inherit\nattempt=3' "inherit after every concrete candidate"
select_once other other-model
assert_eq "$sec" 4 "nothing remains"

# state なしでは従来どおり（X に戻る）。
set +e
ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
  bash "$Q" select --role implementer \
    --failed-provider prov-b --failed-model model-y \
    --resolved-provider other --resolved-model other-model --effort high \
    --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
    --list-models "$tmpd/list.txt" >"$tmpd/out" 2>"$tmpd/err"
sec=$?
set -e
assert_eq "$sec" 0 "no state"
assert_eq "$(cat "$tmpd/out")" $'provider=prov-a\nmodel=model-x\nthinking=high' "without --state nothing is remembered"

grep -qF -- '--state "<cwd>/.pistack/claims/fallback-<slug>-<step>.state"' "$HOSTS" || fail "hosts.md should pass --state"
if grep -qF 'スクリプトは回数を覚えない。' "$HOSTS"; then
  fail "hosts.md should not leave the accumulation to the PdM"
fi

echo "test-quota-fallback-state: OK"
