#!/usr/bin/env bash
# quota-fallback.sh select --state が、失敗したモデルとこれまで選んだ代替を自動で除外し、
# attempt を数えること。--state が無いときの出力は変えないこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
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
ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool 'prov-y/y1,prov-x/x1,prov-z/z1' >/dev/null
state="$tmpd/.pistack/tmp/state/fallback-demo-fix.state"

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

# 次の起動列（次の周の fix、別の依頼の同じステップ）: HOSTS.md の手順どおり最初に clear する。
# 前の列で成功した A は除外されず、X の失敗で A が再び選ばれ、attempt は 1 から数える。
state2="$tmpd/.pistack/tmp/state/fallback-demo-fix2.state"
sel prov-x/x1 --state "$state2"
[[ "$sec" -eq 0 && "$(cat "$tmpd/out")" == $'provider=prov-y\nmodel=y1\nthinking=high\nattempt=1' ]] || fail "round 1 picks A ($(cat "$tmpd/out"))"
out="$(bash "$Q" clear --state "$state2")"
[[ "$out" == "state=cleared" && ! -e "$state2" ]] || fail "clear removes the state file ($out)"
sel prov-x/x1 --state "$state2"
[[ "$sec" -eq 0 && "$(cat "$tmpd/out")" == $'provider=prov-y\nmodel=y1\nthinking=high\nattempt=1' ]] || fail "after clear the next sequence picks A again ($(cat "$tmpd/out"))"
# clear しないと、成功した A まで除外される（持ち越しの経路）
sel prov-x/x1 --state "$state2"
[[ "$(cat "$tmpd/out")" != *"model=y1"* ]] || fail "without clear the chosen A stays excluded"
# ファイルが無くても clear は exit 0。引数なし、シンボリックリンク、ディレクトリは exit 2
out="$(bash "$Q" clear --state "$tmpd/.pistack/tmp/state/none.state")"
[[ "$out" == "state=cleared" ]] || fail "clear without a file is state=cleared ($out)"
ln -s "$state2" "$tmpd/link.state"
mkdir -p "$tmpd/dir.state"
set +e
bash "$Q" clear >/dev/null 2>&1
ec1=$?
bash "$Q" clear --state "$tmpd/link.state" >/dev/null 2>&1
ec2=$?
bash "$Q" clear --state "$tmpd/dir.state" >/dev/null 2>&1
ec3=$?
set -e
[[ "$ec1" -eq 2 && "$ec2" -eq 2 && "$ec3" -eq 2 ]] || fail "clear usage errors exit 2 ($ec1 $ec2 $ec3)"
[[ -f "$state2" ]] || fail "clear does not follow a symlink"

grep -qF -- '--state "<cwd>/.pistack/tmp/state/fallback-<slug>-<ステップ>.state"' "$ROOT/shared/hosts.md" ||
  fail "HOSTS.md must pass --state under .pistack/tmp/state/ to select"
if grep -qF 'claims/fallback-' "$ROOT/shared/hosts.md"; then
  fail "HOSTS.md must not keep claims/fallback-"
fi
grep -qF 'quota-fallback.sh clear --state' "$ROOT/shared/hosts.md" || fail "HOSTS.md must clear the state file per launch sequence"
grep -qF 'ステップのサブエージェントを最初に起動する前に' "$ROOT/shared/hosts.md" || fail "HOSTS.md must clear before the first launch of a step"

# 親（inherit の解決先）が一覧にあり、最初の起動で落ちた → 別モデルを採る → それも落ちて具体候補が尽きる。
# 同じ state で、最後の inherit は既に失敗した親を再実行せず exit 4。
ICHY_SETUP_CONFIG="$tmpd/parent.conf" bash "$MODELS_SH" set --pool 'prov-x/x1,prov-y/y1' >/dev/null
pstate="$tmpd/.pistack/tmp/state/fallback-parent.state"
psel() { # <failed provider/model> [extra...]
  local failed="$1"
  shift
  set +e
  ICHY_SETUP_CONFIG="$tmpd/parent.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer \
      --failed-provider "${failed%%/*}" --failed-model "${failed#*/}" \
      --resolved-provider prov-x --resolved-model x1 --effort high \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" "$@" >"$tmpd/out" 2>"$tmpd/err"
  sec=$?
  set -e
}
psel prov-x/x1 --state "$pstate"
[[ "$sec" -eq 0 && "$(cat "$tmpd/out")" == $'provider=prov-y\nmodel=y1\nthinking=high\nattempt=1' ]] ||
  fail "the parent failed first, so the other entry is chosen ($(cat "$tmpd/out"))"
psel prov-y/y1 --state "$pstate"
[[ "$sec" -eq 4 ]] || fail "inherit does not rerun the parent that already failed (got $sec: $(cat "$tmpd/out"))"
[[ -z "$(cat "$tmpd/out")" ]] || fail "a stop prints no choice"
grep -qxF $'chosen\tinherit' "$pstate" && fail "a stop records no inherit"
# --exclude で同じ除外を渡しても同じ
psel prov-y/y1 --exclude prov-x/x1
[[ "$sec" -eq 4 ]] || fail "an excluded parent pair stops inherit (got $sec)"

echo "test-quota-fallback-state: OK"
