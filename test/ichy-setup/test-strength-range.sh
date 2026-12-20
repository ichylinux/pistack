#!/usr/bin/env bash
# ichy-models.sh の強さの幅（strength_min / strength_max）と range の契約テスト。
# 層: integration（一時の models.conf に対してスクリプトを実行する）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export TMPDIR="$tmpd"
# 実行環境の PdM モデルの env を外し、ホストは pi に固定する。
unset PI_PROVIDER PI_MODEL ANTHROPIC_MODEL ICHY_MODE_SUBAGENT CURSOR_SESSION_ID PI_SESSION_ID ICHY_MODE_PDM_BASELINE_FILE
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

# --- AC-002: role defaults ---------------------------------------------------
assert_eq same "$(bash "$S" get reviewer strength_min)" "reviewer default min"
assert_eq stronger "$(bash "$S" get reviewer strength_max)" "reviewer default max"
assert_eq same "$(bash "$S" get techlead strength_min)" "techlead default min"
assert_eq stronger "$(bash "$S" get techlead strength_max)" "techlead default max"
assert_eq weaker "$(bash "$S" get implementer strength_min)" "implementer default min"
assert_eq same "$(bash "$S" get implementer strength_max)" "implementer default max"
assert_eq weaker "$(bash "$S" get staff strength_min)" "staff default min"
assert_eq same "$(bash "$S" get staff strength_max)" "staff default max"
expect_status 2 "pdm is not a role on get" get pdm strength_min

# --- AC-001: set writes the role fields in the default section ---------------
bash "$S" set implementer --strength-min same --strength-max stronger >"$tmpd/set.out"
assert_contains "$(cat "$tmpd/set.out")" "strength=same..stronger" "set reports the range"
body="$(sed -n '/^\[pi\]/,/^\[cursor\]/p' "$ICHY_SETUP_CONFIG")"
assert_contains "$body" "implementer_strength_min=same" "min is stored in [pi]"
assert_contains "$body" "implementer_strength_max=stronger" "max is stored in [pi]"
assert_eq same "$(bash "$S" get implementer strength_min)" "get prints the stored min"
assert_eq stronger "$(bash "$S" get implementer strength_max)" "get prints the stored max"
# どのホストからでも書ける（3ホスト共通の値）
ICHY_SETUP_HOST=claude bash "$S" set staff --strength-max weaker >/dev/null
assert_eq weaker "$(ICHY_SETUP_HOST=cursor bash "$S" get staff strength_max)" "the range is shared by every host"
bash "$S" set staff --strength-max "" >/dev/null

# --- AC-003: refused values leave the file unchanged -------------------------
before="$(cat "$ICHY_SETUP_CONFIG")"
expect_status 2 "min above max is refused" set reviewer --strength-min stronger --strength-max weaker
expect_status 2 "an unknown label is refused" set reviewer --strength-min huge
expect_status 2 "inherit is not a strength label" set reviewer --strength-min inherit
expect_status 2 "pdm is not a role on set" set pdm --strength-min same
expect_status 2 "a max below the default min is refused" set reviewer --strength-max weaker
assert_eq "$before" "$(cat "$ICHY_SETUP_CONFIG")" "refused sets do not touch the file"
# 空文字で既定に戻る
bash "$S" set implementer --strength-min "" --strength-max "" >/dev/null
assert_eq weaker "$(bash "$S" get implementer strength_min)" "an empty min restores the default"
assert_eq same "$(bash "$S" get implementer strength_max)" "an empty max restores the default"
if grep -q '^implementer_strength_' "$ICHY_SETUP_CONFIG"; then
  fail "an empty value deletes the key"
fi

# --- AC-004: the baseline snapshot ------------------------------------------
: >"$ICHY_SETUP_CONFIG"
assert_eq none "$(range_field reviewer baseline)" "no snapshot means no baseline"
assert_eq no "$(range_field reviewer apply)" "no baseline does not apply the range"
printf 'pdm_provider=cp\npdm_model=cm\n' >"$ICHY_SETUP_CONFIG"
assert_eq none "$(range_field reviewer baseline)" "models.conf pdm is not used"
assert_eq no "$(range_field reviewer apply)" "config pdm does not apply the range"
: >"$ICHY_SETUP_CONFIG"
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
unset ICHY_PDM_BASELINE_REPO ICHY_MODE_PDM_BASELINE_FILE
export ICHY_SETUP_HOST=pi

# --- AC-005: range / unset / validate / show ---------------------------------
expect_status 2 "range refuses pdm" range pdm
out="$(bash "$S" range implementer)"
assert_contains "$out" $'min=weaker\nmax=same\norigin=default' "range prints the default range"
bash "$S" set implementer --strength-max stronger >/dev/null
assert_eq stored "$(range_field implementer origin)" "a stored bound makes origin stored"
bash "$S" unset implementer >/dev/null
assert_eq same "$(bash "$S" get implementer strength_max)" "unset restores the default range"
assert_eq default "$(range_field implementer origin)" "unset clears the stored bounds"
bash "$S" validate >/dev/null || fail "a default range validates"
printf '[pi]\nreviewer_strength_min=huge\n' >"$tmpd/bad.conf"
ICHY_SETUP_CONFIG="$tmpd/bad.conf" bash "$S" validate >/dev/null 2>&1 && fail "validate refuses an unknown label"
printf '[pi]\nstaff_strength_min=stronger\nstaff_strength_max=weaker\n' >"$tmpd/inv.conf"
ICHY_SETUP_CONFIG="$tmpd/inv.conf" bash "$S" validate >/dev/null 2>&1 && fail "validate refuses min above max"
set +e
ICHY_SETUP_CONFIG="$tmpd/inv.conf" bash "$S" range staff >/dev/null 2>&1
ec=$?
set -e
assert_eq 2 "$ec" "range refuses a stored min above max"
printf '[pi]\nreviewer_provider=x\nreviewer_model=y\n' >"$tmpd/inh.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/inh.conf" bash "$S" set reviewer --inherit --strength-min stronger >/dev/null 2>&1
ec=$?
set -e
assert_eq 2 "$ec" "--inherit with --strength-min is refused"
assert_eq "$(printf '[pi]\nreviewer_provider=x\nreviewer_model=y')" "$(cat "$tmpd/inh.conf")" "a refused --inherit leaves the conf unchanged"
export ICHY_MODE_PDM_BASELINE_FILE="$snap_env"
show="$(bash "$S" show)"
assert_contains "$show" "strength（PdM のモデルを基準にした強さの幅" "show has the strength section"
assert_contains "$show" "reviewer     same..stronger (default)" "show prints the reviewer default"
assert_contains "$show" "基準: pp/mm high (snapshot)" "show prints the baseline with effort"
unset ICHY_MODE_PDM_BASELINE_FILE

echo "test-strength-range: OK"
