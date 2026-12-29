#!/usr/bin/env bash
# bin/ichy-stats が run-record.sh stats をそのまま呼ぶこと（ヘルプ、--cwd、symlink 起動）を確かめる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"
S="$ROOT/bin/ichy-stats"
RR="$ROOT/skills/ichy-mode/scripts/run-record.sh"
tmp="$(mktemp -d)"
cleanup() { rm -rf "$tmp"; }
trap cleanup EXIT

unset ICHY_MODE_SUBAGENT ICHY_RUN_STEP ICHY_RUN_SLUG ICHY_MODE_RUN_ID ICHY_MODE_TITLE_STATE || true
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true
export HOME="$tmp/home"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
export ICHY_RUN_RECORD=1

fail() {
  echo "test-ichy-stats: FAIL: $*" >&2
  exit 1
}

new_project() { # <dir>
  mkdir -p "$1"
  (cd "$1" && git init -q . && git commit -q --allow-empty -m init && mkdir -p .pistack)
}

[[ -x "$S" ]] || fail "not executable: $S"

# --help は usage を出して exit 0
out="$("$S" --help)"
grep -qF 'Usage:' <<<"$out" || fail "--help should print Usage: $out"
grep -qF -- '--cwd <dir>' <<<"$out" || fail "--help should mention --cwd: $out"
"$S" -h >/dev/null || fail "-h should exit 0"

# 記録が無いプロジェクトでは「記録がありません」を出して exit 0
PE="$tmp/empty"
new_project "$PE"
out="$("$S" --cwd "$PE")"
[[ "$out" == "記録がありません" ]] || fail "empty project should say 記録がありません: $out"

# 記録のあるプロジェクトでは run-record.sh stats と同じ表を出す（カレントと --cwd と symlink 起動）
P="$tmp/proj"
new_project "$P"
ID="$(cd "$P" && bash "$RR" start --step execute --client pi --slug s1 --model m1 --effort high)"
(cd "$P" && bash "$RR" finish --id "$ID" --outcome ok --exit 0 >/dev/null)
want="$(cd "$P" && bash "$RR" stats)"
got="$(cd "$P" && "$S")"
[[ "$got" == "$want" ]] || fail "current directory output differs from run-record.sh stats"
got="$(cd "$tmp" && "$S" --cwd "$P")"
[[ "$got" == "$want" ]] || fail "--cwd output differs from run-record.sh stats"
mkdir -p "$tmp/bin"
ln -s "$S" "$tmp/bin/ichy-stats"
got="$("$tmp/bin/ichy-stats" --cwd "$P")"
[[ "$got" == "$want" ]] || fail "symlink invocation output differs from run-record.sh stats"

# 知らない引数は run-record.sh stats の usage エラー（exit 2）になる
set +e
"$S" --nope >"$tmp/out" 2>"$tmp/err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "unknown argument should exit 2 (got $rc)"
grep -qF 'run-record.sh stats' "$tmp/err" || fail "unknown argument should print usage: $(cat "$tmp/err")"

echo "test-ichy-stats: OK"
