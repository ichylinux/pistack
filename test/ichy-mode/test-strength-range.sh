#!/usr/bin/env bash
# PdM 基準の強さの幅の適用: strength-range.sh（プール選出・arena 候補）、
# quota-fallback.sh select --strength（利用上限の代替列）、文書の規則。
# 層: integration（一時の models.conf と偽の pi・価格ファイル）と unit（文書）。
# 実モデルと利用者の auth.json は使わない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SR="$ROOT/skills/ichy-mode/scripts/strength-range.sh"
Q="$ROOT/skills/ichy-mode/scripts/quota-fallback.sh"
ARENA="$ROOT/skills/ichy-mode/scripts/arena.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
SETUP="$ROOT/skills/ichy-setup/SKILL.md"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export TMPDIR="$tmpd"

unset PI_PROVIDER PI_MODEL ANTHROPIC_MODEL PI_SESSION_ID ICHY_MODE_SUBAGENT CURSOR_SESSION_ID ICHY_MODE_PDM_BASELINE_FILE
export ICHY_SETUP_HOST=pi
export ICHY_SETUP_CONFIG="$tmpd/models.conf"
snap_pdm="$tmpd/snap-pdm"
printf 'baseline=pdm\neffort=\n' >"$snap_pdm"
export ICHY_MODE_PDM_BASELINE_FILE="$snap_pdm"
: >"$ICHY_SETUP_CONFIG"

fail() {
  echo "test-strength-range: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

has() { # <file> <fixed string> <msg>
  grep -qF -- "$2" "$1" || fail "$3 (missing in ${1#"$ROOT"/}: $2)"
}

run_sr() { # <args...>; sets sec, out, err
  set +e
  PI_PROVIDER=base PI_MODEL=pdm bash "$SR" filter "$@" >"$tmpd/sr.out" 2>"$tmpd/sr.err"
  sec=$?
  set -e
  out="$(cat "$tmpd/sr.out")"
  err="$(cat "$tmpd/sr.err")"
}

nl() { printf '%s\n' "$@" | sed -e '$!b' -e 's/\n$//'; }

# --- AC-006: filter ---------------------------------------------------------
# reviewer の既定は same..stronger
run_sr --role reviewer --entries 'a/weak,b/eq,c/strong,d/unknown' \
  --label a/weak=weaker --label b/eq=same --label c/strong=stronger
assert_eq 0 "$sec" "filter exits 0"
assert_eq "$(nl b/eq c/strong d/unknown)" "$out" "in-range and unlabelled entries stay, in list order"
assert_eq "strength-range: mode=in-range" "$err" "filter reports in-range"

# implementer の既定は weaker..same
run_sr --role implementer --entries 'c/strong,a/weak,b/eq' \
  --label a/weak=weaker --label b/eq=same --label c/strong=stronger
assert_eq "$(nl a/weak b/eq)" "$out" "implementer keeps weaker..same"

# 範囲内が無いときは基準点に最も近い要素へフォールバックする
run_sr --role reviewer --entries 'a/weak1,a/weak2' --label a/weak1=weaker --label a/weak2=weaker
assert_eq "$(nl a/weak1 a/weak2)" "$out" "nearest keeps the closest entries in list order"
assert_eq "strength-range: mode=nearest" "$err" "filter reports nearest"
ICHY_SETUP_CONFIG="$tmpd/same-only.conf" bash "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" \
  set techlead --strength-min stronger --strength-max stronger >/dev/null
set +e
ICHY_SETUP_CONFIG="$tmpd/same-only.conf" PI_MODEL=pdm bash "$SR" filter --role techlead \
  --entries 'a/weak,b/eq' --label a/weak=weaker --label b/eq=same >"$tmpd/sr.out" 2>/dev/null
sec=$?
set -e
assert_eq 0 "$sec" "nearest exits 0"
assert_eq "b/eq" "$(cat "$tmpd/sr.out")" "same is nearer than weaker to the baseline"

# 基準が無ければ（apply=no）列をそのまま出す
mkdir -p "$tmpd/no-baseline-repo"
set +e
ICHY_PDM_BASELINE_REPO="$tmpd/no-baseline-repo" ICHY_MODE_PDM_BASELINE_FILE= bash "$SR" filter --role reviewer --entries 'a/weak,b/eq' --label a/weak=weaker >"$tmpd/sr.out" 2>"$tmpd/sr.err"
sec=$?
set -e
assert_eq 0 "$sec" "apply=no exits 0"
assert_eq "$(nl a/weak b/eq)" "$(cat "$tmpd/sr.out")" "apply=no keeps the list"
assert_eq "strength-range: mode=off" "$(cat "$tmpd/sr.err")" "apply=no reports off"

# 除外した要素は出さない
run_sr --role reviewer --entries 'b/eq,c/strong' --label b/eq=same --exclude b/eq
assert_eq "c/strong" "$out" "an excluded entry is dropped"

# --- AC-007: --count for arena candidates -----------------------------------
run_sr --role implementer --count 3 --entries 'p/s1,p/w1,p/e1,p/s2,p/w2' \
  --label p/s1=stronger --label p/w1=weaker --label p/e1=same --label p/s2=stronger --label p/w2=weaker
assert_eq "$(nl p/w1 p/e1 p/w2)" "$out" "count takes the in-range entries first"
run_sr --role reviewer --count 3 --entries 'p/w1,p/w2,p/e1,p/x' \
  --label p/w1=weaker --label p/w2=weaker --label p/e1=same --label p/x=weaker
assert_eq "$(nl p/e1 p/w1 p/w2)" "$out" "count fills up with the nearest entries"
run_sr --role reviewer --count 3 --entries 'p/a,p/b' --label p/a=weaker
assert_eq "$(nl p/b p/a)" "$out" "count prints min(n, entries)"

cat >"$tmpd/pi" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model\n'
  printf '%s\n' 'p s1' 'p w1' 'p e1' 'p s2' 'p w2'
  exit 0
fi
exit 0
STUB
chmod +x "$tmpd/pi"
printf '[pi]\nimplementer_pool=p/s1,p/w1,p/e1,p/s2,p/w2\n' >"$tmpd/arena.conf"
pick="$(ICHY_SETUP_CONFIG="$tmpd/arena.conf" ICHY_PI="$tmpd/pi" PI_MODEL=pdm bash "$SR" filter \
  --role implementer --count 3 --entries 'p/s1,p/w1,p/e1,p/s2,p/w2' \
  --label p/s1=stronger --label p/s2=stronger 2>/dev/null | paste -sd, -)"
assert_eq "p/w1,p/e1,p/w2" "$pick" "the arena pick skips the stronger entries"
got="$(ICHY_SETUP_CONFIG="$tmpd/arena.conf" ICHY_PI="$tmpd/pi" bash "$ARENA" candidates --pick "$pick")"
assert_eq "$(nl p/w1 p/e1 p/w2)" "$got" "arena accepts the filtered pick"

# --- AC-008: usage errors ----------------------------------------------------
run_sr --role reviewer --entries 'a/x' --label b/y=same
assert_eq 2 "$sec" "a label for an entry not in the list"
run_sr --role reviewer --entries 'a/x' --label a/x=huge
assert_eq 2 "$sec" "an unknown label"
run_sr --role reviewer --entries 'a/x' --label a/x=same --label a/x=weaker
assert_eq 2 "$sec" "a repeated label"
run_sr --role reviewer --entries 'a/x' --count 0
assert_eq 2 "$sec" "a zero count"
run_sr --role pdm --entries 'a/x'
assert_eq 2 "$sec" "pdm has no range"
run_sr --role reviewer --entries 'a/x,,b/y'
assert_eq 2 "$sec" "an empty entry"
run_sr --role reviewer --entries 'a/x' --exclude a/x
assert_eq 1 "$sec" "no entry left exits 1"

# --- AC-009: quota-fallback.sh select --strength ----------------------------
command -v python3 >/dev/null 2>&1 || fail "python3 is required"
cat >"$tmpd/store.json" <<'JSON'
{
  "pay-a": {"models": [
    {"id": "failed", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}},
    {"id": "eq", "cost": {"output": 11}, "thinkingLevelMap": {"high": "high"}},
    {"id": "weak", "cost": {"output": 9}, "thinkingLevelMap": {"high": "high"}}
  ]},
  "sub-b": {"models": [
    {"id": "strong", "cost": {"output": 12}, "thinkingLevelMap": {"high": "high"}},
    {"id": "eq2", "cost": {"output": 10}, "thinkingLevelMap": {"high": "high"}}
  ]}
}
JSON
printf '{}\n' >"$tmpd/cursor.json"
printf 'provider model\npay-a failed\npay-a eq\npay-a weak\nsub-b strong\nsub-b eq2\n' >"$tmpd/list.txt"
printf '{"sub-b": {"type": "oauth"}, "pay-a": {"type": "api_key"}}\n' >"$tmpd/auth.json"

sel() { # <fallback> [extra args...]; sets qec, qout
  local fb="$1"
  shift
  printf '[pi]\nimplementer_fallback=%s\n' "$fb" >"$tmpd/fb.conf"
  set +e
  ICHY_SETUP_CONFIG="$tmpd/fb.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer \
      --failed-provider pay-a --failed-model failed \
      --resolved-provider other --resolved-model other-model --effort high \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" --auth "$tmpd/auth.json" "$@" >"$tmpd/q.out" 2>"$tmpd/q.err"
  qec=$?
  set -e
  qout="$(cat "$tmpd/q.out")"
}

# 基準あり: サブスクの先取りでも範囲外（implementer の stronger）は飛ばす
sel 'sub-b/strong,pay-a/eq'
assert_eq $'provider=sub-b\nmodel=strong\nthinking=high' "$qout" "without --strength the subscription is preferred as before"
export PI_PROVIDER=base PI_MODEL=pdm
sel 'sub-b/strong,pay-a/eq'
assert_eq $'provider=sub-b\nmodel=strong\nthinking=high' "$qout" "a baseline alone changes nothing without --strength"
sel 'sub-b/strong,pay-a/eq' --strength sub-b/strong=stronger --strength pay-a/eq=same
assert_eq 0 "$qec" "strength select exits 0"
assert_eq $'provider=pay-a\nmodel=eq\nthinking=high' "$qout" "an out-of-range subscription is skipped"
# 範囲内のサブスクは従来どおり先に採る
sel 'pay-a/eq,sub-b/eq2' --strength pay-a/eq=same --strength sub-b/eq2=same
assert_eq $'provider=sub-b\nmodel=eq2\nthinking=high' "$qout" "subscription first still holds in range"
# 範囲内が残らないときは基準点に最も近い候補
sel 'sub-b/strong,pay-a/weak,inherit' --strength sub-b/strong=stronger --strength pay-a/weak=weaker --strength inherit=stronger
assert_eq $'provider=pay-a\nmodel=weak\nthinking=high' "$qout" "the in-range candidate wins over the list order"
sel 'sub-b/strong' --strength sub-b/strong=stronger --strength inherit=stronger
assert_eq $'provider=sub-b\nmodel=strong\nthinking=high' "$qout" "with nothing in range, the nearest candidate is used"
# inherit が範囲外とラベルされたら暗黙の inherit で停止する
sel 'sub-b/strong,pay-a/weak' --strength sub-b/strong=stronger --strength pay-a/weak=weaker \
  --strength inherit=stronger --exclude pay-a/weak
assert_eq $'provider=sub-b\nmodel=strong\nthinking=high' "$qout" "exclusions are removed before the range"
# 範囲内の候補が一覧に無くて採れないときは、範囲外の最も近い候補（inherit）を採る
sel 'pay-a/gone' --strength pay-a/gone=same --strength inherit=stronger
assert_eq 0 "$qec" "an unusable in-range candidate falls back to the nearest out-of-range one"
assert_eq inherit "$qout" "the out-of-range inherit is the last resort"
sel 'sub-b/strong,pay-a/gone' --strength sub-b/strong=stronger --strength pay-a/gone=same --strength inherit=stronger
assert_eq $'provider=sub-b\nmodel=strong\nthinking=high' "$qout" "an unusable in-range candidate does not stop the launch"
# 残りが inherit だけなら、それが基準点に最も近い候補なので採る
sel 'pay-a/weak' --strength pay-a/weak=weaker --strength inherit=stronger --exclude pay-a/weak
assert_eq inherit "$qout" "inherit is the nearest candidate when it is the only one left"
sel 'pay-a/weak' --strength pay-a/weak=same
assert_eq $'provider=pay-a\nmodel=weak\nthinking=high' "$qout" "an in-range candidate is taken"
sel 'pay-a/eq' --strength nowhere/x=same
assert_eq 2 "$qec" "a label for an entry not in the list is a usage error"
# 失敗モデルの provider が価格ファイルに無く inherit が範囲外なら、価格を比べられない具体候補は採らず停止する
sel_missing() { # <fallback> [extra args...]; sets qec, qout
  local fb="$1"
  shift
  printf '[pi]\nimplementer_fallback=%s\n' "$fb" >"$tmpd/fb.conf"
  set +e
  ICHY_SETUP_CONFIG="$tmpd/fb.conf" ICHY_PI="$tmpd/no-such-pi" \
    bash "$Q" select --role implementer \
      --failed-provider pay-z --failed-model unknown \
      --resolved-provider other --resolved-model other-model --effort high \
      --models-store "$tmpd/store.json" --cursor-list "$tmpd/cursor.json" \
      --list-models "$tmpd/list.txt" --auth "$tmpd/auth.json" "$@" >"$tmpd/q.out" 2>"$tmpd/q.err"
  qec=$?
  set -e
  qout="$(cat "$tmpd/q.out")"
}
sel_missing 'pay-a/eq' --strength pay-a/eq=same --strength inherit=stronger
assert_eq 4 "$qec" "an undecidable failed price stops instead of taking a concrete candidate"
assert_eq "" "$qout" "no concrete candidate is printed when the failed price is unknown"
sel_missing 'pay-a/eq' --strength pay-a/eq=same --strength inherit=same
assert_eq 0 "$qec" "an in-range inherit is still taken when the failed price is unknown"
assert_eq inherit "$qout" "inherit when it is in range and prices are unknown"
# 基準が無ければ（apply=no）--strength があっても従来どおり
unset PI_PROVIDER PI_MODEL ICHY_MODE_PDM_BASELINE_FILE
sel 'sub-b/strong,pay-a/eq' --strength sub-b/strong=stronger --strength pay-a/eq=same
export ICHY_MODE_PDM_BASELINE_FILE="$snap_pdm"
assert_eq $'provider=sub-b\nmodel=strong\nthinking=high' "$qout" "apply=no keeps the old selection"

# --- AC-010: documents -------------------------------------------------------
has "$HOSTS" '## PdM 基準の強さの幅' "hosts.md has the strength section"
has "$HOSTS" '`weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準' "hosts.md names the three labels"
has "$HOSTS" '`reviewer` と `techlead` は `same`〜`stronger`、`implementer` と `staff` は `weaker`〜`same`' "hosts.md has the defaults"
has "$HOSTS" 'pdm-baseline.sh capture' "hosts.md names the capture command"
has "$HOSTS" '`source=snapshot`' "hosts.md uses snapshot source"
has "$HOSTS" '`baseline=none` `source=none` `apply=no` で、幅を適用しない' "hosts.md does not apply without a baseline"
has "$HOSTS" '`models.conf` の pdm 値は参照しない' "hosts.md does not fall back to config pdm"
has "$MODE" 'pdm-baseline.sh capture' "ichy-mode documents baseline capture"
has "$HOSTS" 'ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>' "hosts.md documents the prefixed range call"
has "$HOSTS" 'ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter' "hosts.md documents the prefixed filter call"
has "$HOSTS" 'ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/quota-fallback.sh select' "hosts.md documents the prefixed fallback call"
has "$MODE" 'ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>' "ichy-mode documents the prefixed range call"
has "$MODE" 'ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter' "ichy-mode documents the prefixed filter call"
has "$HOSTS" '基準点に最も近い要素' "hosts.md falls back to the nearest entry"
has "$HOSTS" '- 子の起動時のプール選出:' "hosts.md applies the range to pool selection"
has "$HOSTS" '- arena 候補:' "hosts.md applies the range to arena candidates"
has "$HOSTS" '- 利用上限の代替列（pi）:' "hosts.md applies the range to the fallback list"
has "$HOSTS" '強さの順序表は持たない' "hosts.md keeps the comparison with the PdM"
has "$MODE" '`weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準' "ichy-mode names the labels"
has "$MODE" 'strength-range.sh filter --role <role>' "ichy-mode filters pool selection"
has "$MODE" 'strength-range.sh filter --role implementer --count 3' "ichy-mode filters arena candidates"
has "$MODE" '`select` に `--strength "<要素>=<ラベル>"` を要素ごとに付ける' "ichy-mode labels the fallback list"
has "$MODE" '範囲外でも選んで起動を続ける' "ichy-mode keeps launching with the nearest entry"
has "$SETUP" '`strength_min` / `strength_max` は、PdM のモデルを基準にした' "ichy-setup documents the fields"
has "$SETUP" '対話の手順（下の「手順」）では聞かない' "ichy-setup keeps the interview unchanged"
has "$SETUP" '| `range <role>` |' "ichy-setup lists the range command"
if grep -hF 'フロンティア' "$HOSTS" "$MODE" "$SETUP" | grep -vqF 'で区分けしない'; then
  fail "the documents do not split models into frontier and non-frontier"
fi
# スクリプトは強さの順序表やモデル名からの推定を持たない
if grep -qiE 'opus|sonnet|haiku|gpt-|gemini' "$SR"; then
  fail "strength-range.sh holds no model names"
fi

echo "test-strength-range: OK"
