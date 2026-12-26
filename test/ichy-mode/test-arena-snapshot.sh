#!/usr/bin/env bash
# arena.sh snapshot / verify-main が主作業ツリーの改変を検出すること。
# 未追跡ファイルの新規作成、既に変更済みのファイルへの追記、既存の未追跡ファイルの書き換え。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ARENA="$ROOT/skills/ichy-mode/scripts/arena.sh"
HOSTS="$ROOT/shared/hosts.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
export ICHY_SETUP_HOST=pi

fail() {
  echo "test-arena-snapshot: FAIL: $*" >&2
  exit 1
}

repo="$tmpd/repo"
mkdir -p "$repo"
(
  cd "$repo"
  git init -q
  git config user.email t@example.com
  git config user.name t
  printf 'a\n' >a.txt
  git add a.txt
  git commit -qm init
)
# 主作業ツリーには、もともと変更済みのファイルと未追跡ファイルがある
printf 'a-dirty\n' >>"$repo/a.txt"
printf 'u\n' >"$repo/u.txt"

run="$tmpd/run"
mkdir -p "$run"
printf '%s\n' "$repo" >"$run/repo"

verify() {
  set +e
  out="$(bash "$ARENA" verify-main --run "$run" 2>&1)"
  ec=$?
  set -e
}

# snapshot 前の verify-main は失敗
verify
[[ "$ec" -eq 1 && "$out" == *"no snapshot"* ]] || fail "verify-main without a snapshot fails ($ec $out)"

[[ "$(bash "$ARENA" snapshot --run "$run")" == "main=recorded" ]] || fail "snapshot prints main=recorded"
[[ -f "$run/main.snapshot" ]] || fail "snapshot writes main.snapshot"
verify
[[ "$ec" -eq 0 && "$out" == "main=unchanged" ]] || fail "no change is unchanged ($ec $out)"

# 候補が未追跡ファイルを新しく作る（git diff HEAD には出ない）
printf 'new\n' >"$repo/new.txt"
verify
[[ "$ec" -eq 1 && "$out" == *"main=changed"* && "$out" == *"changed=porcelain"* ]] || fail "a new untracked file is detected ($ec $out)"
rm -f "$repo/new.txt"
verify
[[ "$ec" -eq 0 ]] || fail "removing it restores the state ($out)"

# 候補が既に変更済みのファイルに追記する（porcelain は同じ M のまま）
printf 'more\n' >>"$repo/a.txt"
verify
[[ "$ec" -eq 1 && "$out" == *"changed=diff"* && "$out" != *"changed=porcelain"* ]] || fail "an append to a modified file is detected by the diff hash ($ec $out)"
bash "$ARENA" snapshot --run "$run" >/dev/null

# 候補が既存の未追跡ファイルを書き換える（porcelain も diff も同じ）
printf 'u2\n' >>"$repo/u.txt"
verify
[[ "$ec" -eq 1 && "$out" == $'main=changed\nchanged=untracked' ]] || fail "a rewritten untracked file is detected ($ec $out)"

bash "$ARENA" snapshot --run "$run" >/dev/null

# .pistack/ の未追跡ファイル（claim の heartbeat、利用上限の状態ファイル）の作成や書き換えは改変ではない
mkdir -p "$repo/.pistack/claims" "$repo/.pistack/tmp/state"
printf 'heartbeat_at=1\nchild_running=1\n' >"$repo/.pistack/claims/foo.claim"
bash "$ARENA" snapshot --run "$run" >/dev/null
printf 'heartbeat_at=2\nchild_running=0\n' >"$repo/.pistack/claims/foo.claim"
printf 'failed X\n' >"$repo/.pistack/tmp/state/fallback-foo-fix-1.state"
verify
[[ "$ec" -eq 0 && "$out" == "main=unchanged" ]] || fail "changes under .pistack/ are not a change of the main tree ($ec $out)"

# .pistack/ の外の未追跡ファイルは、従来どおり改変として検出する
printf 'x\n' >"$repo/outside.txt"
verify
[[ "$ec" -eq 1 && "$out" == *"main=changed"* ]] || fail "an untracked file outside .pistack/ is still detected ($ec $out)"
rm -f "$repo/outside.txt"

grep -qF 'arena.sh snapshot --run <dir>' "$HOSTS" || fail "HOSTS.md C4 must call arena.sh snapshot"
grep -qF 'arena.sh verify-main --run <dir>' "$HOSTS" || fail "HOSTS.md C5 must call arena.sh verify-main"

echo "test-arena-snapshot: OK"
