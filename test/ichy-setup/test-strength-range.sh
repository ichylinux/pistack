#!/usr/bin/env bash
# ichy-models.sh の強さの幅（ロールごとに固定）と range の契約テスト。
# 層: integration（一時の models.conf に対してスクリプトを実行する）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export TMPDIR="$tmpd"
# 実行環境の PdM モデルの env を外し、ホストは pi に固定する。
unset PI_PROVIDER PI_MODEL ANTHROPIC_MODEL CLAUDE_CODE_EFFORT_LEVEL ICHY_MODE_SUBAGENT CURSOR_SESSION_ID PI_SESSION_ID ICHY_MODE_PDM_BASELINE_FILE
export ICHY_SETUP_HOST=pi
export ICHY_SETUP_CONFIG="$tmpd/models.conf"

fail() {
  echo "test-strength-range: FAIL: $*" >&2
  exit 1
}

assert_eq() { # <expected> <actual> <msg>
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3 (missing: $2)"
}

expect_status() { # <expected> <msg> -- <args...>
  local expected="$1" msg="$2" ec
  shift 2
  set +e
  bash "$S" "$@" >"$tmpd/last.out" 2>"$tmpd/last.err"
  ec=$?
  set -e
  [[ "$ec" -eq "$expected" ]] || fail "$msg (expected $expected, got $ec: $(cat "$tmpd/last.err"))"
}

range_field() { # <role> <field> [env...]
  local role="$1" field="$2"
  shift 2
  env "$@" bash "$S" range "$role" | sed -n "s/^$field=//p"
}

# --- 固定の幅: ロールごとの既定値だけ（models.conf には保存しない） ---------
assert_eq same "$(range_field reviewer min)" "reviewer min"
assert_eq stronger "$(range_field reviewer max)" "reviewer max"
assert_eq same "$(range_field techlead min)" "techlead min"
assert_eq stronger "$(range_field techlead max)" "techlead max"
assert_eq weaker "$(range_field implementer min)" "implementer min"
assert_eq same "$(range_field implementer max)" "implementer max"
assert_eq weaker "$(range_field staff min)" "staff min"
assert_eq same "$(range_field staff max)" "staff max"
# 旧キーは読まない（v0 は読まず、v2 の未知キーも幅に使わない）
printf '[pi]\nreviewer_strength_min=weaker\nimplementer_strength_max=stronger\n' >"$ICHY_SETUP_CONFIG"
assert_eq same "$(range_field reviewer min)" "a stored reviewer min is ignored"
assert_eq same "$(range_field implementer max)" "a stored implementer max is ignored"
bash "$S" path >/dev/null 2>&1
grep -q 'strength_' "$ICHY_SETUP_CONFIG" || fail "a read leaves the old strength keys in the file"
bash "$S" set --pool a/b >/dev/null 2>&1
[[ "$(git config -f "$ICHY_SETUP_CONFIG" pistack.version)" == 2 ]] || fail "set on v0 writes version 2"
if grep -q 'strength_' "$ICHY_SETUP_CONFIG"; then fail "set on v0 drops the old strength keys"; fi
assert_eq same "$(range_field reviewer min)" "a stored reviewer min is ignored after set"
printf '[pistack]\nversion = 2\n[pi]\nreviewer_strength_min=weaker\nimplementer_strength_max=stronger\n' >"$ICHY_SETUP_CONFIG"
assert_eq same "$(range_field reviewer min)" "a v2 unknown reviewer min is ignored"
assert_eq same "$(range_field implementer max)" "a v2 unknown implementer max is ignored"
printf '[pistack]\nversion = 2\n[pi]\nreviewer-strength-min = weaker\n' >"$ICHY_SETUP_CONFIG"
assert_eq same "$(range_field reviewer min)" "a v2 unknown reviewer min is ignored"
# 幅は書けない
expect_status 2 "--strength-min is retired" set --strength-min same
expect_status 2 "--strength-max is retired" set --strength-max same
expect_status 2 "get strength_min is retired" get reviewer strength_min

# --- AC-004: the baseline snapshot ------------------------------------------
printf '[pistack]\nversion = 2\n' >"$ICHY_SETUP_CONFIG"
assert_eq none "$(range_field reviewer baseline)" "no snapshot means no baseline"
assert_eq no "$(range_field reviewer apply)" "no baseline does not apply the range"
printf '[pistack]\nversion = 2\n[pi]\npdm_provider=cp\npdm_model=cm\n' >"$ICHY_SETUP_CONFIG"
assert_eq none "$(range_field reviewer baseline)" "models.conf pdm is not used"
assert_eq no "$(range_field reviewer apply)" "config pdm does not apply the range"
printf '[pistack]\nversion = 2\n' >"$ICHY_SETUP_CONFIG"
# env だけでは基準にならない（スナップショットが無いとき、show / range とも）
export ICHY_MODE_PDM_BASELINE=pp/mm
export ICHY_MODE_PDM_BASELINE_EFFORT=high
assert_eq none "$(range_field reviewer baseline)" "env baseline is ignored without a snapshot"
assert_eq none "$(range_field reviewer source)" "env baseline gives no snapshot source"
assert_eq no "$(range_field reviewer apply)" "env baseline does not apply the range"
assert_eq "" "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "env effort is ignored without a snapshot"
assert_contains "$(bash "$S" show)" "基準: なし" "show ignores the env baseline"
assert_eq "baseline=none"$'\n'"effort="$'\n'"apply=no" "$(bash "$S" pdm-baseline show)" "pdm-baseline show ignores the env baseline"
unset ICHY_MODE_PDM_BASELINE ICHY_MODE_PDM_BASELINE_EFFORT
snap_env="$tmpd/snap-env"
printf 'baseline=pp/mm\neffort=high\n' >"$snap_env"
export ICHY_MODE_PDM_BASELINE_FILE="$snap_env"
assert_eq "pp/mm" "$(range_field reviewer baseline)" "snapshot baseline"
assert_eq snapshot "$(range_field reviewer source)" "snapshot source"
assert_eq yes "$(range_field reviewer apply)" "a snapshot applies the range"
assert_eq high "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "snapshot effort"
assert_eq "pp/mm" "$(range_field reviewer baseline PI_PROVIDER=other PI_MODEL=other)" "snapshot beats live PI_MODEL"
unset ICHY_MODE_PDM_BASELINE_FILE
mkdir -p "$tmpd/repo"
export ICHY_PDM_BASELINE_REPO="$tmpd/repo"
export PI_PROVIDER=pp PI_MODEL=mm PI_REASONING_LEVEL=high
cap_out="$(bash "$S" pdm-baseline capture)"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_out" | sed -n 's/^snapshot=//p')"
unset PI_PROVIDER PI_MODEL PI_REASONING_LEVEL
assert_eq "pp/mm" "$(range_field reviewer baseline)" "capture file baseline"
assert_eq snapshot "$(range_field reviewer source)" "capture file source"
assert_eq high "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "capture file effort"
mkdir -p "$tmpd/repo-cursor"
ICHY_PDM_BASELINE_REPO="$tmpd/repo-cursor" ICHY_SETUP_HOST=cursor PI_MODEL=mm bash "$S" pdm-baseline capture >/dev/null
assert_eq none "$(ICHY_PDM_BASELINE_REPO=$tmpd/repo-cursor ICHY_MODE_PDM_BASELINE_FILE= range_field reviewer baseline ICHY_SETUP_HOST=cursor)" "cursor without slug has no baseline"
cap_cursor="$(ICHY_PDM_BASELINE_REPO="$tmpd/repo-cursor" ICHY_SETUP_HOST=cursor bash "$S" pdm-baseline capture --slug gpt-cfg)"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_cursor" | sed -n 's/^snapshot=//p')"
assert_eq "gpt-cfg" "$(ICHY_PDM_BASELINE_REPO=$tmpd/repo-cursor range_field reviewer baseline ICHY_SETUP_HOST=cursor)" "cursor capture with --slug"
cap_claude="$(ICHY_SETUP_HOST=claude ANTHROPIC_MODEL=claude-x bash "$S" pdm-baseline capture)"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_claude" | sed -n 's/^snapshot=//p')"
assert_eq "claude-x" "$(range_field reviewer baseline ICHY_SETUP_HOST=claude)" "claude capture"
assert_eq "" "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "claude capture without an effort input records none"
cap_claude="$(ICHY_SETUP_HOST=claude ANTHROPIC_MODEL=claude-sonnet-high bash "$S" pdm-baseline capture)"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_claude" | sed -n 's/^snapshot=//p')"
assert_eq "" "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "claude capture does not guess the effort from the model name"
cap_claude="$(ICHY_SETUP_HOST=claude ANTHROPIC_MODEL=claude-x CLAUDE_CODE_EFFORT_LEVEL=medium bash "$S" pdm-baseline capture)"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_claude" | sed -n 's/^snapshot=//p')"
assert_eq medium "$(CLAUDE_CODE_EFFORT_LEVEL=xhigh bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" \
  "claude capture keeps the start effort even when the live value changes"
cap_claude="$(ICHY_SETUP_HOST=claude ANTHROPIC_MODEL=claude-x CLAUDE_CODE_EFFORT_LEVEL=medium bash "$S" pdm-baseline capture --effort low)"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_claude" | sed -n 's/^snapshot=//p')"
assert_eq low "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "capture --effort wins over the env"
# モデルが取れなくても、明示した開始時の段は記録する（モデルは推測しない）
cap_noeff="$(ICHY_SETUP_HOST=claude env -u ANTHROPIC_MODEL bash "$S" pdm-baseline capture --effort medium)"
assert_contains "$cap_noeff" "baseline=none" "capture without a model records no baseline"
assert_contains "$cap_noeff" "apply=no" "capture without a model does not apply the range"
export ICHY_MODE_PDM_BASELINE_FILE="$(printf '%s\n' "$cap_noeff" | sed -n 's/^snapshot=//p')"
assert_eq none "$(ICHY_SETUP_HOST=claude range_field reviewer baseline)" "range baseline stays none"
assert_eq medium "$(bash "$S" range reviewer | sed -n 's/^baseline_effort=//p')" "range keeps the start effort without a model"
assert_eq no "$(range_field reviewer apply)" "range apply is no without a model"
expect_status 2 "capture refuses an unknown effort" pdm-baseline capture --effort huge
unset ICHY_PDM_BASELINE_REPO ICHY_MODE_PDM_BASELINE_FILE
export ICHY_SETUP_HOST=pi

# --- range / show ---------------------------------------------------------
expect_status 2 "range refuses pdm" range pdm
out="$(bash "$S" range implementer)"
assert_contains "$out" $'min=weaker\nmax=same\nbaseline=' "range prints the fixed range"
export ICHY_MODE_PDM_BASELINE_FILE="$snap_env"
show="$(bash "$S" show)"
assert_contains "$show" "strength（PdM のモデルを基準にしたサブエージェントの強さの幅" "show has the strength section"
assert_contains "$show" "reviewer     same..stronger" "show prints the reviewer range"
assert_contains "$show" "基準: pp/mm high (snapshot)" "show prints the baseline with effort"
unset ICHY_MODE_PDM_BASELINE_FILE

echo "test-strength-range: OK"
