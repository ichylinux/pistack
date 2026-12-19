#!/usr/bin/env bash
# ichy-mode 開始時の PdM 基準スナップショット（pdm-baseline.sh / ichy-models.sh）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PB="$ROOT/skills/ichy-mode/scripts/pdm-baseline.sh"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export TMPDIR="$tmpd"
unset CURSOR_SESSION_ID PI_SESSION_ID

fail() {
  echo "test-pdm-baseline: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

mkdir -p "$tmpd/repo"
export ICHY_SETUP_CONFIG="$tmpd/models.conf"
export ICHY_PDM_BASELINE_REPO="$tmpd/repo"
export ICHY_SETUP_HOST=pi
: >"$ICHY_SETUP_CONFIG"
unset ICHY_MODE_PDM_BASELINE ICHY_MODE_PDM_BASELINE_EFFORT PI_PROVIDER PI_MODEL PI_REASONING_LEVEL ICHY_MODE_SUBAGENT

out="$(PI_PROVIDER=a PI_MODEL=m PI_REASONING_LEVEL=medium bash "$PB" capture)"
assert_eq yes "$(printf '%s\n' "$out" | sed -n 's/^apply=//p')" "capture sets apply=yes"
assert_eq a/m "$(printf '%s\n' "$out" | sed -n 's/^baseline=//p')" "capture baseline"
assert_eq medium "$(printf '%s\n' "$out" | sed -n 's/^effort=//p')" "capture effort"
snap="$(printf '%s\n' "$out" | sed -n 's/^snapshot=//p')"
[[ -f "$snap" ]] || fail "capture writes snapshot file"
export ICHY_MODE_PDM_BASELINE_FILE="$snap"

show="$(bash "$PB" show)"
assert_eq a/m "$(printf '%s\n' "$show" | sed -n 's/^baseline=//p')" "show reads snapshot"
assert_eq yes "$(printf '%s\n' "$show" | sed -n 's/^apply=//p')" "show apply=yes"

range="$(bash "$S" range reviewer)"
assert_eq a/m "$(printf '%s\n' "$range" | sed -n 's/^baseline=//p')" "range uses snapshot"
assert_eq snapshot "$(printf '%s\n' "$range" | sed -n 's/^source=//p')" "range source snapshot"

PI_PROVIDER=x PI_MODEL=y
range2="$(bash "$S" range reviewer)"
assert_eq a/m "$(printf '%s\n' "$range2" | sed -n 's/^baseline=//p')" "live model change does not move baseline without recapture"
unset PI_PROVIDER PI_MODEL
recap="$(PI_PROVIDER=x PI_MODEL=y bash "$PB" capture)"
snap="$(printf '%s\n' "$recap" | sed -n 's/^snapshot=//p')"
export ICHY_MODE_PDM_BASELINE_FILE="$snap"
range3="$(bash "$S" range reviewer)"
assert_eq x/y "$(printf '%s\n' "$range3" | sed -n 's/^baseline=//p')" "recapture updates baseline"

# 別プロセス相当（export を持ち越さない）でも、呼び出しの前置だけで文書どおり読める。
range_prefix="$(env -u ICHY_MODE_PDM_BASELINE_FILE ICHY_MODE_PDM_BASELINE_FILE="$snap" bash "$S" range reviewer)"
assert_eq x/y "$(printf '%s\n' "$range_prefix" | sed -n 's/^baseline=//p')" "prefixed range reads the snapshot in a fresh environment"
assert_eq snapshot "$(printf '%s\n' "$range_prefix" | sed -n 's/^source=//p')" "prefixed range source snapshot"
assert_eq yes "$(printf '%s\n' "$range_prefix" | sed -n 's/^apply=//p')" "prefixed range applies the snapshot"
filtered="$(env -u ICHY_MODE_PDM_BASELINE_FILE ICHY_MODE_PDM_BASELINE_FILE="$snap" bash "$ROOT/skills/ichy-mode/scripts/strength-range.sh" \
  filter --role reviewer --entries 'a/x,b/y' --label a/x=same --label b/y=stronger)"
assert_eq $'a/x\nb/y' "$filtered" "prefixed filter applies the snapshot"

set +e
ICHY_MODE_SUBAGENT=1 bash "$PB" capture >/dev/null 2>&1
sec=$?
set -e
assert_eq 3 "$sec" "nested capture is refused"
set +e
ICHY_MODE_SUBAGENT=1 bash "$S" pdm-baseline capture >/dev/null 2>&1
sec=$?
set -e
assert_eq 3 "$sec" "nested capture through ichy-models is refused with exit 3"

# セッション ID 無しでは capture ごとに別ファイル。並行 run が上書きしない。
mkdir -p "$tmpd/repo-parallel"
export ICHY_PDM_BASELINE_REPO="$tmpd/repo-parallel"
unset ICHY_MODE_PDM_BASELINE_FILE
out_a="$(PI_PROVIDER=a PI_MODEL=one bash "$PB" capture)"
file_a="$(printf '%s\n' "$out_a" | sed -n 's/^snapshot=//p')"
out_b="$(PI_PROVIDER=b PI_MODEL=two bash "$PB" capture)"
file_b="$(printf '%s\n' "$out_b" | sed -n 's/^snapshot=//p')"
[[ "$file_a" != "$file_b" ]] || fail "parallel captures get distinct snapshot paths"
export ICHY_MODE_PDM_BASELINE_FILE="$file_a"
assert_eq a/one "$(bash "$S" range reviewer | sed -n 's/^baseline=//p')" "run A keeps its snapshot after run B capture"
export ICHY_MODE_PDM_BASELINE_FILE="$file_b"
assert_eq b/two "$(bash "$S" range reviewer | sed -n 's/^baseline=//p')" "run B reads its own snapshot"

# baseline=none のスナップショットがあるときは、古い env にフォールバックしない。
mkdir -p "$tmpd/repo-none"
unset ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL
out_none="$(ICHY_PDM_BASELINE_REPO="$tmpd/repo-none" bash "$PB" capture)"
snap_none="$(printf '%s\n' "$out_none" | sed -n 's/^snapshot=//p')"
none_range="$(ICHY_MODE_PDM_BASELINE_FILE="$snap_none" ICHY_MODE_PDM_BASELINE=old-model ICHY_MODE_PDM_BASELINE_EFFORT=high bash "$S" range reviewer)"
assert_eq none "$(printf '%s\n' "$none_range" | sed -n 's/^baseline=//p')" "none snapshot keeps baseline=none despite stale env"
assert_eq none "$(printf '%s\n' "$none_range" | sed -n 's/^source=//p')" "none snapshot keeps source=none despite stale env"
assert_eq no "$(printf '%s\n' "$none_range" | sed -n 's/^apply=//p')" "none snapshot does not apply despite stale env"
assert_eq "" "$(printf '%s\n' "$none_range" | sed -n 's/^baseline_effort=//p')" "none snapshot ignores stale effort env"
none_show="$(ICHY_MODE_PDM_BASELINE_FILE="$snap_none" ICHY_MODE_PDM_BASELINE=old-model ICHY_MODE_PDM_BASELINE_EFFORT=high bash "$PB" show)"
assert_eq none "$(printf '%s\n' "$none_show" | sed -n 's/^baseline=//p')" "show reports baseline=none for a none snapshot"
assert_eq "" "$(printf '%s\n' "$none_show" | sed -n 's/^effort=//p')" "show ignores stale effort env for a none snapshot"
assert_eq no "$(printf '%s\n' "$none_show" | sed -n 's/^apply=//p')" "show apply=no agrees with range"

echo "test-pdm-baseline: OK"