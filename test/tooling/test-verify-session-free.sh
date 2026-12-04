#!/usr/bin/env bash
# セッション配下のファイルが無くても ./scripts/verify.sh が green になること。
#
# cleanup は解決済みセッション（.pistack/sessions の SPEC / REVIEW / ASK）を
# 削除する。テストがその中のファイルを読むと、cleanup のあとに verify が赤に
# なる。恒久的な契約は README / SKILL.md に置き、テストはセッションに依存しない。
# ここでは .pistack を含まない複製で verify を丸ごと実行して固定する。
# 内側の verify はこのテスト自身を走らせるので、環境変数で再帰を止める。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-verify-session-free: FAIL: $*" >&2
  exit 1
}

# 内側の verify からの再帰。このテストだけを飛ばす。
if [[ "${ICHY_VERIFY_SESSION_FREE:-0}" == "1" ]]; then
  exit 0
fi

copy="$tmpd/repo"
mkdir -p "$copy"
# .git と .pistack（セッションと RETRO）を持たない複製を作る。
# root で展開すると所有者を保持したディレクトリを git が拒否する
# （bash 3.2 のコンテナは root で、マウント元の uid が残る）。
(cd "$ROOT" && tar -cf - --exclude=.git --exclude=.pistack --exclude=tmp .) |
  (cd "$copy" && tar -xf - --no-same-owner)
chown "$(id -u):$(id -g)" "$copy"

git -C "$copy" init -q
[[ ! -e "$copy/.pistack" ]] || fail "the copy must not contain .pistack"
[[ -x "$copy/scripts/verify.sh" ]] || fail "the copy is missing scripts/verify.sh"
[[ -d "$copy/test" ]] || fail "the copy is missing test/"

set +e
out="$(cd "$copy" && env -u ICHY_MODE_SUBAGENT ICHY_VERIFY_SESSION_FREE=1 ./scripts/verify.sh 2>&1)"
ec=$?
set -e
if [[ "$ec" -ne 0 ]]; then
  printf '%s\n' "$out" >&2
  fail "verify must pass without .pistack/sessions (exit $ec)"
fi
[[ "$out" == *"verify: all checks passed"* ]] ||
  fail "verify should report all checks passed without .pistack/sessions"

echo "test-verify-session-free: OK"
