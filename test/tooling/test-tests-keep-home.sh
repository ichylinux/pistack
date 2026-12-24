#!/usr/bin/env bash
# scripts/link.sh を呼ぶテストが、ユーザのホーム配下に何も書かないことを確かめる。
# 各テストを空の HOME（tmp）で、link.sh の出力先の env を外して動かし、HOME が空のままかを見る。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SELF="$(basename "$0")"

fail() {
  echo "test-tests-keep-home: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# link.sh の出力先を決める env。どれも外し、既定値（$HOME 配下）に落ちる状態で動かす
LINK_ENV=()
while IFS= read -r name; do
  LINK_ENV+=("$name")
done < <(grep -oE '\$\{[A-Z_]+:-\$HOME' "$ROOT/scripts/link.sh" | sed -e 's/^..//' -e 's/:-.*//' | sort -u)
[[ "${#LINK_ENV[@]}" -gt 0 ]] || fail "no link target variables found in link.sh"

# run_with_empty_home <script> <home> : 空の HOME で動かす。HOME に作られたものを stdout に並べる
run_with_empty_home() {
  local script="$1" home="$2"
  mkdir -p "$home"
  local unset_args=()
  local name
  for name in "${LINK_ENV[@]}"; do unset_args+=(-u "$name"); done
  env "${unset_args[@]}" HOME="$home" bash "$script" >"$home.out" 2>&1 || {
    cat "$home.out" >&2
    fail "$(basename "$script") failed under an empty HOME"
  }
  find "$home" -mindepth 1 | sort
}

# 検査器自体が、既定値のまま link.sh を呼ぶテストを捕まえられること
fixture="$tmp/fixture/test-bad.sh"
mkdir -p "$(dirname "$fixture")"
cat >"$fixture" <<EOF
#!/usr/bin/env bash
set -euo pipefail
"$ROOT/scripts/link.sh" >/dev/null
"$ROOT/scripts/link.sh" --unlink >/dev/null
EOF
written="$(run_with_empty_home "$fixture" "$tmp/home-fixture")"
[[ -n "$written" ]] || fail "checker did not detect a test that links into HOME"

checked=0
while IFS= read -r script; do
  [[ -z "$script" ]] && continue
  [[ "$(basename "$script")" == "$SELF" ]] && continue
  grep -qF 'scripts/link.sh"' "$script" || continue
  home="$tmp/home-$checked"
  written="$(run_with_empty_home "$script" "$home")"
  [[ -z "$written" ]] || fail "${script#"$ROOT"/} wrote under HOME: $(printf '%s' "$written" | sed "s#$home#~#g" | tr '\n' ' ')"
  checked=$((checked + 1))
done < <(find "$ROOT/test" -mindepth 2 -maxdepth 2 -type f -name 'test-*.sh' | sort)

[[ "$checked" -ge 3 ]] || fail "expected at least 3 tests that call link.sh, found $checked"

echo "test-tests-keep-home: OK ($checked tests)"
