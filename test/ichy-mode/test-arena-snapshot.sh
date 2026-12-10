#!/usr/bin/env bash
# arena.sh snapshot / verify-main: 候補が主作業ツリーを書き換えていないかの判定。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
A="$ROOT/skills/ichy-mode/scripts/arena.sh"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

fail() {
  echo "test-arena-snapshot: FAIL: $*" >&2
  exit 1
}

repo="$tmpd/repo"
mkdir -p "$repo/.pistack/claims"
git -C "$repo" init -q
printf 'base\n' >"$repo/a.txt"
git -C "$repo" add a.txt
git -C "$repo" -c user.email=t@example.com -c user.name=t commit -qm base
# 主作業ツリーには、arena の前から未コミットの変更がある。
printf 'wip\n' >>"$repo/a.txt"
printf 'claim\n' >"$repo/.pistack/claims/s.claim"

run="$tmpd/run"
mkdir -p "$run"
printf '%s' "$repo" >"$run/repo"

verify() {
  set +e
  bash "$A" verify-main --run "$run" >"$tmpd/out" 2>"$tmpd/err"
  rc=$?
  set -e
}

set +e
bash "$A" verify-main --run "$run" >/dev/null 2>&1
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "verify-main without a snapshot should fail"

bash "$A" snapshot --run "$run" >/dev/null
[[ -s "$run/main.snapshot" ]] || fail "snapshot file missing"

verify
[[ "$rc" -eq 0 && "$(cat "$tmpd/out")" == "main=unchanged" ]] || fail "unchanged tree: rc=$rc out=$(cat "$tmpd/out")"

# heartbeat による claim の書き換えは候補の書き込みではない。
printf 'claim2\n' >"$repo/.pistack/claims/s.claim"
verify
[[ "$rc" -eq 0 ]] || fail "a claim heartbeat should not count as a change"

# 候補が未追跡ファイルを作った（git diff HEAD のハッシュは変わらない）。
printf 'x\n' >"$repo/new.txt"
verify
[[ "$rc" -eq 1 ]] || fail "a new untracked file should be detected"
grep -qx 'main=changed' "$tmpd/out" || fail "changed line"
grep -qx 'changed=porcelain' "$tmpd/out" || fail "porcelain should differ"
rm -f "$repo/new.txt"
verify
[[ "$rc" -eq 0 ]] || fail "back to the snapshot"

# 既に変更済みのファイルへの追記（porcelain は同じ）。
printf 'more\n' >>"$repo/a.txt"
verify
[[ "$rc" -eq 1 ]] || fail "a write to an already modified file should be detected"
grep -qx 'changed=diff' "$tmpd/out" || fail "diff should differ"
if grep -qx 'changed=porcelain' "$tmpd/out"; then
  fail "porcelain should be the same for an already modified file"
fi

grep -qF 'arena.sh snapshot --run <dir>' "$HOSTS" || fail "hosts.md C4 should take the snapshot with arena.sh"
grep -qF 'arena.sh verify-main --run <dir>' "$HOSTS" || fail "hosts.md C5 should compare with arena.sh"
grep -qF 'PdM は控えを手で取らない。' "$HOSTS" || fail "hosts.md should not leave the snapshot to the PdM"

echo "test-arena-snapshot: OK"
