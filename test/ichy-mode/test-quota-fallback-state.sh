#!/usr/bin/env bash
# quota-fallback.sh select --state が、失敗したモデルとこれまで選んだ代替を自動で除外し、
# attempt を数えること。--state が無いときの出力は変えないこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
Q="$ROOT/skills/ichy-mode/scripts/quota-fallback.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-quota-fallback-state: FAIL: $*" >&2
  exit 1
}

cat >"$tmpd/store.json" <<'JSON'
{
  "prov-x": {"models": [{"id": "x1", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}]},
  "prov-y": {"models": [{"id": "y1", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}]},
  "prov-z": {"models": [{"id": "z1", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}]}
}
JSON
printf '{"models": []}\n' >"$tmpd/cursor.json"
printf '%s\n' 'provider model' 'prov-x x1' 'prov-y y1' 'prov-z z1' >"$tmpd/list.txt"
printf '[pi]\nimplementer_fallback=prov-y/y1,prov-x/x1,prov-z/z1,inherit\n' >"$tmpd/models.conf"
state="$tmpd/claims/fallback-demo-fix.state"

sel() { # <failed provider/model> [extra...]
  local failed="$1"
  shift
  set +e
  ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer \
      --failed-provider "${failed%%/*}" --failed-model "${failed#*/}" \
      --resolved-provider prov-p --resolved-model p1 --effort high \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" "$@" >"$tmpd/out" 2>"$tmpd/err"
  sec=$?
  set -e
}

# 元の起動 X=prov-x/x1 が落ちる → A=prov-y/y1
sel prov-x/x1 --state "$state"
[[ "$sec" -eq 0 ]] || fail "first select exits 0 ($(cat "$tmpd/err"))"
[[ "$(cat "$tmpd/out")" == $'provider=prov-y\nmodel=y1\nthinking=high\nattempt=1' ]] || fail "first select ($(cat "$tmpd/out"))"
[[ -f "$state" ]] || fail "the state file and its directory are created"

# A も落ちる。--exclude を渡さなくても X と A の両方が除外され、Z が選ばれる
sel prov-y/y1 --state "$state"
[[ "$sec" -eq 0 ]] || fail "second select exits 0"
[[ "$(cat "$tmpd/out")" == $'provider=prov-z\nmodel=z1\nthinking=high\nattempt=2' ]] || fail "second select skips X and A ($(cat "$tmpd/out"))"

# 状態が無ければ、同じ2回目は X に戻る（記憶に頼ると交互になる経路）
sel prov-y/y1
[[ "$(cat "$tmpd/out")" == $'provider=prov-x\nmodel=x1\nthinking=high' ]] || fail "without state X comes back and no attempt line ($(cat "$tmpd/out"))"

# Z も落ちる → inherit、その次は inherit も除外されて停止
sel prov-z/z1 --state "$state"
[[ "$sec" -eq 0 && "$(cat "$tmpd/out")" == $'inherit\nattempt=3' ]] || fail "third select is inherit ($(cat "$tmpd/out"))"
sel prov-p/p1 --state "$state"
[[ "$sec" -eq 4 ]] || fail "a fourth select stops with 4 (got $sec)"

grep -qxF $'failed\tprov-x/x1' "$state" || fail "state records the failed model"
grep -qxF $'chosen\tprov-y/y1' "$state" || fail "state records the chosen model"
grep -qxF $'chosen\tinherit' "$state" || fail "state records inherit"

# 壊れた状態ファイルは exit 2
printf 'bogus line\n' >"$tmpd/bad.state"
sel prov-x/x1 --state "$tmpd/bad.state"
[[ "$sec" -eq 2 ]] || fail "a broken state exits 2 (got $sec)"

grep -qF -- '--state' "$ROOT/shared/hosts.md" || fail "HOSTS.md must pass --state to select"

echo "test-quota-fallback-state: OK"
