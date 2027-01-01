#!/usr/bin/env bash
# サブスク優先の選択が、arena の --pick、利用上限の代替列（quota-fallback.sh select）、
# ichy-mode / ハーネス差分の文書に入っていることを確かめる。実モデルと利用者の auth.json は使わない。
set -euo pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
ARENA="$ROOT/skills/ichy-mode/scripts/arena.sh"
Q="$ROOT/skills/ichy-mode/scripts/quota-fallback.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-pool-billing: FAIL: $*" >&2
  exit 1
}

has() { # <file> <fixed string> <msg>
  grep -qF -- "$2" "$1" || fail "$3 (missing in ${1#"$ROOT"/}: $2)"
}

export HOME="$tmpd/home"
export PI_CODING_AGENT_DIR="$tmpd/agent-none"
mkdir -p "$HOME"
export TMPDIR="$tmpd/tmp"
mkdir -p "$TMPDIR"
unset ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING ICHY_MODE_TITLE_STATE
unset PI_MODEL PI_PROVIDER PI_REASONING_LEVEL PI_SESSION_ID ICHY_MODE_SUBAGENT

# ---------------------------------------------------------------------------
# arena --pick（AC-005 / AC-006）
# ---------------------------------------------------------------------------
cat >"$tmpd/pi" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context\n'
  printf '%s\n' 'openrouter impl-a 1M' 'github-copilot impl-b 1M' 'openrouter impl-c 1M' \
    'cursor impl-d 1M' 'github-copilot impl-e 1M' 'anthropic rev-other 1M'
  exit 0
fi
exit 0
STUB
chmod +x "$tmpd/pi"

arena_env() {
  ICHY_SETUP_CONFIG="$tmpd/arena.conf" ICHY_SETUP_HOST=pi ICHY_PI="$tmpd/pi" PI_PROVIDER=openrouter "$@"
}

ICHY_SETUP_CONFIG="$tmpd/arena.conf" bash "$MODELS_SH" set --pool \
  'openrouter/impl-a,github-copilot/impl-b,openrouter/impl-c,cursor/impl-d,gone/impl-x,github-copilot/impl-e,anthropic/rev-other' >/dev/null

# AC-007: --pick is required; without it candidates exits 1, prints nothing, and names --pick
set +e
arena_env bash "$ARENA" candidates >"$tmpd/np.out" 2>"$tmpd/np.err"
np_ec=$?
set -e
[[ "$np_ec" -eq 1 ]] || fail "candidates without --pick exits 1 (got $np_ec)"
[[ ! -s "$tmpd/np.out" ]] || fail "candidates without --pick prints nothing"
grep -qF -- '--pick' "$tmpd/np.err" || fail "candidates without --pick names --pick"

got="$(arena_env bash "$ARENA" candidates --pick 'github-copilot/impl-b, cursor/impl-d,openrouter/impl-a')"
want="$(printf '%s\n%s\n%s' 'github-copilot/impl-b' 'cursor/impl-d' 'openrouter/impl-a')"
[[ "$got" == "$want" ]] || fail "candidates --pick keeps the given order: $got"

bad_pick() { # <pick> <msg>
  set +e
  arena_env bash "$ARENA" candidates --pick "$1" >"$tmpd/a.out" 2>"$tmpd/a.err"
  local ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "$2 exits 1 (got $ec)"
  [[ ! -s "$tmpd/a.out" ]] || fail "$2 prints no candidate"
}
bad_pick 'openrouter/impl-a,github-copilot/impl-b,nowhere/zzz' "a pick outside the pool"
bad_pick 'openrouter/impl-a,github-copilot/impl-b,gone/impl-x' "a pick of an unlisted entry"
bad_pick 'openrouter/impl-a,openrouter/impl-a,github-copilot/impl-b' "a repeated pick"
bad_pick 'openrouter/impl-a' "one pick (fewer than two in the implementer range)"
bad_pick '' "an empty pick (no entry in the implementer range)"
bad_pick 'openrouter/impl-a,github-copilot/impl-b,cursor/impl-d,github-copilot/impl-e' "four picks"
bad_pick 'openrouter/impl-a,,cursor/impl-d' "an empty pick"

# 範囲内が2件なら、6件の一覧からでも2件だけを候補にする（幅の外で埋めない）
got="$(arena_env bash "$ARENA" candidates --pick 'github-copilot/impl-b,cursor/impl-d')"
[[ "$got" == "$(printf '%s\n%s' 'github-copilot/impl-b' 'cursor/impl-d')" ]] || fail "two picks from a list of six stay two: $got"

# 2件のプールは2件を選ぶ
ICHY_SETUP_CONFIG="$tmpd/two.conf" bash "$MODELS_SH" set --pool 'openrouter/impl-a,github-copilot/impl-b' >/dev/null
got="$(ICHY_SETUP_CONFIG="$tmpd/two.conf" ICHY_SETUP_HOST=pi ICHY_PI="$tmpd/pi" bash "$ARENA" candidates --pick 'github-copilot/impl-b,openrouter/impl-a')"
[[ "$got" == "$(printf '%s\n%s' 'github-copilot/impl-b' 'openrouter/impl-a')" ]] || fail "a pool of two takes two picks: $got"

repo="$tmpd/repo"
mkdir -p "$repo"
git -C "$repo" init -q
git -C "$repo" config user.email test@example.invalid
git -C "$repo" config user.name test
echo base >"$repo/base.txt"
git -C "$repo" add base.txt
git -C "$repo" commit -q -m init

set +e
arena_env bash "$ARENA" prepare --cwd "$repo" --pick 'openrouter/impl-a,nowhere/zzz,cursor/impl-d' --judge 'anthropic/rev-other' >"$tmpd/p.out" 2>"$tmpd/p.err"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "prepare with a bad --pick exits 1 (got $ec)"
[[ -z "$(git -C "$repo" branch --list 'arena/*')" ]] || fail "prepare with a bad --pick creates no branch"
[[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq 1 ]] || fail "prepare with a bad --pick creates no worktree"
[[ -z "$(find "$TMPDIR" -maxdepth 1 -name 'ichy-arena.*' 2>/dev/null)" ]] || fail "prepare with a bad --pick creates no run dir"

prep="$(arena_env bash "$ARENA" prepare --cwd "$repo" --pick 'cursor/impl-d,github-copilot/impl-e,openrouter/impl-a' --judge 'anthropic/rev-other')"
run="$(printf '%s\n' "$prep" | sed -n 's/^run=//p')"
[[ -d "$run" ]] || fail "prepare --pick makes a run dir"
[[ "$(cut -d'|' -f2 "$run/candidates.tsv" | tr '\n' ' ')" == "cursor/impl-d github-copilot/impl-e openrouter/impl-a " ]] \
  || fail "prepare --pick writes the picks in order: $(cat "$run/candidates.tsv")"
[[ "$(cut -d'|' -f3,4 "$run/candidates.tsv" | sed -n 1p)" == "cursor|impl-d" ]] || fail "prepare --pick splits provider and model"
ICHY_SETUP_CONFIG="$tmpd/arena.conf" ICHY_SETUP_HOST=pi bash "$ARENA" finish --run "$run" --arena "$tmpd/arena.md" >/dev/null 2>&1 || true
git -C "$repo" worktree prune

# cursor の slug プールでも --pick は列の中の slug を受け付ける
ICHY_SETUP_CONFIG="$tmpd/cursor.conf" bash "$MODELS_SH" set --cursor-pool \
  'claude-sonnet-4,gpt-5,gemini-2.5-pro,grok-4,gpt-5-mini' >/dev/null
got="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor.conf" bash "$ARENA" candidates --pick 'grok-4,gpt-5,claude-sonnet-4')"
[[ "$got" == "$(printf '%s\n%s\n%s' grok-4 gpt-5 claude-sonnet-4)" ]] || fail "cursor --pick keeps the given slugs: $got"

# ---------------------------------------------------------------------------
# quota-fallback.sh select のサブスク優先（AC-007 / AC-008）
# ---------------------------------------------------------------------------
cat >"$tmpd/store.json" <<'JSON'
{
  "pay-a": {
    "models": [
      {"id": "failed", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "close", "cost": {"output": 11}, "thinkingLevelMap": {"high": "high"}}
    ]
  },
  "sub-b": {
    "models": [
      {"id": "close2", "cost": {"output": 9}, "thinkingLevelMap": {"high": "high"}},
      {"id": "close3", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
      {"id": "far", "cost": {"output": 40}, "thinkingLevelMap": {"high": "high"}}
    ]
  },
  "pay-c": {
    "models": [
      {"id": "nocost"}
    ]
  }
}
JSON
printf '{}\n' >"$tmpd/cursor.json"
cat >"$tmpd/list.txt" <<'LIST'
provider model
pay-a failed
pay-a close
sub-b close2
sub-b close3
sub-b far
pay-c nocost
LIST
cat >"$tmpd/auth-sub.json" <<'JSON'
{"sub-b": {"type": "oauth"}, "pay-a": {"type": "api_key"}}
JSON
cat >"$tmpd/auth-key.json" <<'JSON'
{"sub-b": {"type": "api_key"}, "pay-a": {"type": "api_key"}}
JSON

# The candidates are the [pi] model list; inherit is the implicit last entry.
write_fb() {
  ICHY_SETUP_CONFIG="$tmpd/models.conf" bash "$MODELS_SH" set --pool "$1" >/dev/null
}

sel() { # <auth> [extra args...]
  local auth="$1"
  shift
  set +e
  ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer \
      --failed-provider pay-a --failed-model failed \
      --resolved-provider other --resolved-model other-model --effort high \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" --auth "$auth" "$@" >"$tmpd/sel.out" 2>"$tmpd/sel.err"
  sec=$?
  set -e
}

expect_sel() { # <want> <msg>
  [[ "$sec" -eq 0 ]] || fail "$2 (exit $sec: $(cat "$tmpd/sel.err"))"
  [[ "$(cat "$tmpd/sel.out")" == "$1" ]] || fail "$2 (got: $(cat "$tmpd/sel.out"))"
}

write_fb 'pay-a/close,sub-b/close2'
sel "$tmpd/auth-sub.json"
expect_sel $'provider=sub-b\nmodel=close2\nthinking=high' "a close subscription candidate comes before a close payg one"
sel "$tmpd/auth-key.json"
expect_sel $'provider=sub-b\nmodel=close2\nthinking=high' "without a subscription the cheaper output price decides (AC-012)"
sel "$tmpd/no-such-auth.json"
expect_sel $'provider=sub-b\nmodel=close2\nthinking=high' "no auth.json leaves unknown providers payg, and the price decides"
printf '{broken' >"$tmpd/auth-broken.json"
sel "$tmpd/auth-broken.json"
expect_sel $'provider=sub-b\nmodel=close2\nthinking=high' "an unreadable billing counts as payg, so the price decides"

write_fb 'pay-a/close,sub-b/far'
sel "$tmpd/auth-sub.json"
expect_sel $'provider=pay-a\nmodel=close\nthinking=high' "a subscription candidate too far in price is not preferred"

write_fb 'pay-a/close,sub-b/close2'
set +e
ICHY_SETUP_CONFIG="$tmpd/models.conf" ICHY_PI="$tmpd/no-such-pi" \
  bash "$Q" select --role implementer \
    --failed-provider pay-c --failed-model nocost \
    --resolved-provider other --resolved-model other-model --effort high \
    --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
    --list-models "$tmpd/list.txt" --auth "$tmpd/auth-sub.json" >"$tmpd/sel.out" 2>"$tmpd/sel.err"
sec=$?
set -e
expect_sel 'inherit' "an undecidable failed price still falls to inherit"

state="$tmpd/claims/fallback-x.state"
write_fb 'pay-a/close,sub-b/close2'
sel "$tmpd/auth-sub.json" --state "$state"
expect_sel $'provider=sub-b\nmodel=close2\nthinking=high\nattempt=1' "the subscription pick counts as an attempt"
grep -qxF $'chosen\tsub-b/close2' "$state" || fail "the subscription pick is recorded as chosen"
sel "$tmpd/auth-sub.json" --state "$state"
expect_sel $'provider=pay-a\nmodel=close\nthinking=high\nattempt=2' "after the subscription is used, the payg candidate follows"

write_fb 'sub-b/close2'
sel "$tmpd/auth-sub.json" --exclude sub-b/close2
expect_sel 'inherit' "an excluded subscription candidate is not taken"

# 失敗 provider がサブスクのとき、同じ provider の候補は先取りしない
write_fb 'pay-a/close,sub-b/close3'
sel "$tmpd/auth-sub.json" --failed-provider sub-b --failed-model close2
expect_sel $'provider=sub-b\nmodel=close3\nthinking=high' "a candidate from the failed subscription provider is not first; the price decides among the rest"

# ---------------------------------------------------------------------------
# select の選出順（AC-013〜AC-017）: 課金種別、正の単価、単価（数値）、provider/model の順。一覧の並びは使わない
# ---------------------------------------------------------------------------
printf '%s\n' 'provider model' 'fail-p f1' 'sub-x s12' 'sub-x s10' 'pay-p p9' 'pay-p p11' \
  'prov-y y1' 'prov-b b1' 'prov-c c1' 'claude-code s1' >"$tmpd/order-list.txt"
printf '{"fail-p": {"models": [{"id": "f1", "cost": {"output": 10}}]}, "sub-x": {"models": [{"id": "s12", "cost": {"output": 12}}, {"id": "s10", "cost": {"output": 10}}]}, "pay-p": {"models": [{"id": "p9", "cost": {"output": 9}}, {"id": "p11", "cost": {"output": 11}}]}}\n' >"$tmpd/order-13.json"
printf '{"fail-p": {"models": [{"id": "f1", "cost": {"output": 10}}]}, "prov-y": {"models": [{"id": "y1", "cost": {"output": 10}}]}, "prov-b": {"models": [{"id": "b1", "cost": {"output": 10}}]}}\n' >"$tmpd/order-14a.json"
printf '{"fail-p": {"models": [{"id": "f1", "cost": {"output": 10}}]}, "prov-y": {"models": [{"id": "y1", "cost": {"output": 10.5}}]}, "prov-b": {"models": [{"id": "b1", "cost": {"output": 9}}]}}\n' >"$tmpd/order-14b.json"
printf '{"fail-p": {"models": [{"id": "f1", "cost": {"output": 10}}]}, "prov-b": {"models": [{"id": "b1"}]}, "prov-c": {"models": [{"id": "c1", "cost": {"output": 100}}]}, "claude-code": {"models": [{"id": "s1", "cost": {"output": 100}}]}}\n' >"$tmpd/order-16.json"
printf '{"sub-x": {"type": "oauth"}, "pay-p": {"type": "api_key"}}\n' >"$tmpd/auth-order.json"
printf '{}\n' >"$tmpd/auth-none.json"

# order_sel <store> <pool> <auth> <failed prov/model> [extra args...]: sets osec, out in order.out
order_sel() {
  local store="$1" pool="$2" auth="$3" failed="$4"
  shift 4
  # Write the entries in the given order by hand: set would sort them and hide an order dependence.
  local item
  rm -f "$tmpd/order.conf"
  git config -f "$tmpd/order.conf" pistack.version 2
  while IFS= read -r item; do git config -f "$tmpd/order.conf" --add pi.model "$item"; done < <(tr ',' '\n' <<<"$pool")
  set +e
  ICHY_SETUP_CONFIG="$tmpd/order.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer --effort high \
      --failed-provider "${failed%%/*}" --failed-model "${failed#*/}" \
      --resolved-provider other --resolved-model other-model \
      --models-store "$store" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/order-list.txt" --auth "$auth" "$@" >"$tmpd/order.out" 2>"$tmpd/order.err"
  osec=$?
  set -e
}
# The same pick from the pool in either order (AC-015).
order_both() { # <store> <auth> <failed> <want> <msg> [extra args...]
  local store="$1" auth="$2" failed="$3" want="$4" msg="$5"
  shift 5
  order_sel "$store" 'prov-y/y1,prov-b/b1' "$auth" "$failed" "$@"
  [[ "$osec" -eq 0 && "$(cat "$tmpd/order.out")" == "$want" ]] || fail "$msg (exit $osec: $(cat "$tmpd/order.out"))"
  local first="$(cat "$tmpd/order.out")"
  order_sel "$store" 'prov-b/b1,prov-y/y1' "$auth" "$failed" "$@"
  [[ "$(cat "$tmpd/order.out")" == "$first" ]] || fail "$msg: the pool order must not change the pick"
}

order_sel "$tmpd/order-13.json" 'sub-x/s12,sub-x/s10,pay-p/p9' "$tmpd/auth-order.json" fail-p/f1
[[ "$osec" -eq 0 && "$(cat "$tmpd/order.out")" == $'provider=sub-x\nmodel=s10\nthinking=high' ]] ||
  fail "AC-013: the subscription at 10 beats the subscription at 12 and payg at 9 (got: $(cat "$tmpd/order.out"))"

order_both "$tmpd/order-14a.json" "$tmpd/auth-none.json" fail-p/f1 $'provider=prov-b\nmodel=b1\nthinking=high' \
  "AC-014: equal billing and price: provider/model decides"
order_both "$tmpd/order-14b.json" "$tmpd/auth-none.json" fail-p/f1 $'provider=prov-b\nmodel=b1\nthinking=high' \
  "AC-014: 9 beats 10.5 (numeric, not text)"

order_sel "$tmpd/order-16.json" 'prov-b/b1,prov-c/c1' "$tmpd/auth-none.json" fail-p/f1 --other-provider
[[ "$osec" -eq 0 && "$(cat "$tmpd/order.out")" == $'provider=prov-c\nmodel=c1\nthinking=high' ]] ||
  fail "AC-016: a priced candidate beats one without a price (got: $(cat "$tmpd/order.out"))"
order_sel "$tmpd/order-16.json" 'prov-b/b1' "$tmpd/auth-none.json" fail-p/f1 --other-provider
[[ "$osec" -eq 0 && "$(cat "$tmpd/order.out")" == $'provider=prov-b\nmodel=b1\nthinking=high' ]] ||
  fail "AC-016: a candidate without a price is still taken alone"
order_sel "$tmpd/order-16.json" 'prov-b/b1,prov-c/c1,claude-code/s1' "$tmpd/auth-none.json" fail-p/f1 --other-provider
[[ "$osec" -eq 0 && "$(cat "$tmpd/order.out")" == $'provider=claude-code\nmodel=s1\nthinking=high' ]] ||
  fail "AC-016: a subscription comes first under --other-provider (got: $(cat "$tmpd/order.out"))"

# AC-017: an in-range candidate (price 11) comes before an out-of-range one (price 9)
base17="$tmpd/base17"
printf 'baseline=prov-p/p1\nbaseline_effort=high\n' >"$base17"
export ICHY_MODE_PDM_BASELINE_FILE="$base17"
order_sel "$tmpd/order-13.json" 'pay-p/p9,pay-p/p11' "$tmpd/auth-none.json" fail-p/f1 \
  --strength pay-p/p11=same --strength pay-p/p9=stronger
unset ICHY_MODE_PDM_BASELINE_FILE
[[ "$osec" -eq 0 && "$(cat "$tmpd/order.out")" == $'provider=pay-p\nmodel=p11\nthinking=high' ]] ||
  fail "AC-017: the in-range entry is chosen before the cheaper out-of-range one (exit $osec: $(cat "$tmpd/order.out"))"

# ---------------------------------------------------------------------------
# 文書（AC-009）
# ---------------------------------------------------------------------------
for f in "$MODE" "$HOSTS"; do
  has "$f" 'model-billing.sh' "names model-billing.sh"
done
has "$MODE" '同程度ならサブスクを選ぶ' "states the subscription-first rule"
has "$HOSTS" '同程度の強さならサブスク' "states the subscription-first rule"
has "$MODE" 'サブスク内に合う要素が無いとき、または重い認定のときは payg も候補にしてよい' "ichy-mode allows payg when needed"
has "$MODE" '`model-billing.sh` が 0 以外なら課金種別を使わず従来どおり選ぶ' "ichy-mode falls back when billing fails"
has "$MODE" '順序表は作らない' "ichy-mode keeps strength to the parent"
has "$MODE" 'arena.sh prepare --cwd <cwd> --judge "<judge>" --pick' "ichy-mode passes --judge and --pick in arena step 2"
has "$HOSTS" '## 難易度で一覧から選ぶ' "hosts.md keeps the list section"
has "$HOSTS" '3ハーネス共通' "hosts.md states the rule for all three hosts"
has "$HOSTS" 'slug の一覧は、全要素が同じ課金種別とみなす' "hosts.md treats slug lists as one billing kind"
has "$HOSTS" '`--pick`' "hosts.md names arena --pick"
has "$HOSTS" '親と別 provider の制約が優先' "hosts.md keeps the judge rule"
has "$HOSTS" '代替でも、サブスクを先に採る' "hosts.md applies the rule to the usage-limit restart"
has "$HOSTS" '`type` が `oauth`' "hosts.md describes the auth.json rule"
has "$HOSTS" '`commandcode` は表に無い' "hosts.md keeps commandcode out of the known table"
if grep -qF 'pistack は auth.json や価格の有無から推定しない' "$HOSTS"; then
  fail "the old no-inference sentence remains in hosts.md"
fi

echo "test-pool-billing: OK"
