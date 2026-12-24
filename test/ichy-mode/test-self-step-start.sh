#!/usr/bin/env bash
# self-step-start.sh（自分でやるステップの開始の合図）は、副作用も出力も無く成功する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/skills/ichy-mode/scripts/self-step-start.sh"

fail() {
  echo "test-self-step-start: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/cwd" "$tmp/home" "$tmp/tmp"
unset ICHY_MODE_SUBAGENT || true

run() { # <args...> : 終了コードを status に、出力を out に入れる
  status=0
  out="$(cd "$tmp/cwd" && HOME="$tmp/home" TMPDIR="$tmp/tmp" bash "$SCRIPT" "$@" 2>&1)" || status=$?
}

[[ -x "$SCRIPT" ]] || fail "the script must be executable"
for _ in 1 2; do
  run
  [[ "$status" -eq 0 && -z "$out" ]] || fail "expected a silent exit 0, got $status: $out"
done

run extra
[[ "$status" -eq 2 ]] || fail "an argument should exit 2 (got $status)"

export ICHY_MODE_SUBAGENT=1
run
[[ "$status" -eq 3 && "$out" == *"refusing nested"* ]] || fail "a subagent should be refused with exit 3 (got $status: $out)"

[[ -z "$(find "$tmp/cwd" "$tmp/home" "$tmp/tmp" -mindepth 1)" ]] || fail "the script left files"

echo "test-self-step-start: OK"
