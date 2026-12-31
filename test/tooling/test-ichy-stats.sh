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

# --save: 表を <プロジェクト>/.pistack/tmp/stats/<今日>.md に保存し、パスだけを出す
grep -qF -- '--save' <<<"$("$S" --help)" || fail "--help should mention --save"

# 日付が変わる瞬間に当たっても落ちないよう、実行の前後の日付のどちらかと比べる
save_ok() { # <expected project dir> <args...>: sets SAVED
  local proj="$1" d1 d2
  shift
  d1="$(date +%Y-%m-%d)"
  SAVED="$("$S" --save "$@" 2>"$tmp/err")" || fail "--save should succeed: $(cat "$tmp/err")"
  d2="$(date +%Y-%m-%d)"
  [[ "$SAVED" == "$proj/.pistack/tmp/stats/$d1.md" || "$SAVED" == "$proj/.pistack/tmp/stats/$d2.md" ]] \
    || fail "--save should print only the saved path: $SAVED"
  [[ ! -s "$tmp/err" ]] || fail "--save should print nothing to stderr: $(cat "$tmp/err")"
}
P="$(cd "$P" && pwd -P)"
save_ok "$P" --cwd "$P"
"$S" --cwd "$P" >"$tmp/plain"
cmp -s "$tmp/plain" "$SAVED" || fail "the saved file differs from the plain output"
[[ "$(stat -c '%a' "$SAVED")" == "600" ]] || fail "the saved file should have mode 600"

# 同じ日の再実行は上書きし、ほかのファイルを残さない
printf 'old\n' >"$SAVED"
(cd "$P" && bash "$RR" start --step review --client pi --slug s1 >/dev/null)
save_ok "$P" --cwd "$P"
"$S" --cwd "$P" >"$tmp/plain2"
cmp -s "$tmp/plain" "$tmp/plain2" && fail "the second report should differ from the first"
cmp -s "$tmp/plain2" "$SAVED" || fail "a rerun on the same day should overwrite the file"
[[ "$(ls -A "$P/.pistack/tmp/stats")" == "$(basename "$SAVED")" ]] || fail "--save must leave no other file"

# linked worktree からは主作業ツリーに保存する
(cd "$P" && git worktree add -q "$tmp/wt" -b wt)
save_ok "$P" --cwd "$tmp/wt"
[[ ! -e "$tmp/wt/.pistack" ]] || fail "--save must not write into the linked worktree"

# 記録が無いとき（DB なし、空の表）は何も作らず、標準エラーに出して exit 0
no_records() { # <dir>
  local got
  got="$("$S" --save --cwd "$1" 2>"$tmp/err")" || fail "--save without records should exit 0"
  [[ -z "$got" ]] || fail "--save without records should print nothing to stdout: $got"
  [[ "$(cat "$tmp/err")" == "記録がありません" ]] || fail "--save without records stderr: $(cat "$tmp/err")"
}
no_records "$PE"
[[ ! -e "$PE/.pistack/tmp" ]] || fail "--save without records must not create .pistack/tmp"
PZ="$tmp/zero"
new_project "$PZ"
(cd "$PZ" && bash "$RR" start --step spec --client pi >/dev/null)
sqlite3 -init /dev/null -batch "$PZ/.pistack/tmp/db/stats.db" "DELETE FROM runs;"
no_records "$PZ"
[[ ! -e "$PZ/.pistack/tmp/stats" ]] || fail "--save with an empty table must not create tmp/stats"

# --save は stats だけが1回受け付ける
usage_error() { # <args...>
  local rc=0
  (cd "$P" && bash "$RR" "$@" >/dev/null 2>&1) || rc=$?
  [[ "$rc" -eq 2 ]] || fail "should exit 2 (got $rc): $*"
}
usage_error stats --save --save
usage_error start --step spec --client pi --save
usage_error finish --id "$ID" --outcome ok --save

# 保存できないときは exit 1、標準出力は空で、書きかけを残さない
save_fails() { # <label>
  local rc=0 got
  got="$("$S" --save --cwd "$P" 2>"$tmp/err")" || rc=$?
  [[ "$rc" -eq 1 ]] || fail "$1: should exit 1 (got $rc)"
  [[ -z "$got" ]] || fail "$1: stdout should be empty: $got"
  [[ -s "$tmp/err" ]] || fail "$1: stderr should explain the failure"
}
# 今日と明日の両方に置き、日付が変わっても同じ条件にする
# （busybox の date は `-d tomorrow` を解釈できないので、明日は sqlite3 で求める）
SD="$P/.pistack/tmp/stats"
today="$(date +%Y-%m-%d)"
days="$today $(sqlite3 -init /dev/null -batch :memory: "SELECT date('$today', '+1 day');")"
rm -rf "$SD"
mkdir "$SD"
printf 'keep\n' >"$tmp/victim"
for d in $days; do ln -s "$tmp/victim" "$SD/$d.md"; done
save_fails "symlink file"
[[ "$(cat "$tmp/victim")" == "keep" ]] || fail "the symlink target was written"
[[ -z "$(find "$SD" -name '.stats.*')" ]] || fail "symlink file: temp file left"
rm -rf "$SD"
for d in $days; do mkdir -p "$SD/$d.md"; done
save_fails "directory target"
[[ -z "$(find "$SD" -type f)" ]] || fail "directory target: a file was written"
rm -rf "$SD"
mkdir "$tmp/elsewhere"
ln -s "$tmp/elsewhere" "$SD"
save_fails "symlink directory"
[[ -z "$(ls -A "$tmp/elsewhere")" ]] || fail "the symlinked directory was written"
rm -f "$SD"

# 集計の途中のクエリが失敗したときも、前のファイルを変えない
mkdir "$SD"
for d in $days; do printf 'keep\n' >"$SD/$d.md"; done
mkdir "$tmp/badsql"
printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v sqlite3)" >"$tmp/badsql/sqlite3"
cat >>"$tmp/badsql/sqlite3" <<'FAKE'
if [[ "${1:-}" == "--version" ]]; then exec "$REAL" "$@"; fi
input="$(cat)"
if [[ "$input" == *"ORDER BY step, mdl"* ]]; then printf 'database is locked\n' >&2; exit 1; fi
printf '%s\n' "$input" | "$REAL" "$@"
FAKE
chmod +x "$tmp/badsql/sqlite3"
(PATH="$tmp/badsql:$PATH"; save_fails "failing query")
for d in $days; do
  [[ "$(cat "$SD/$d.md")" == "keep" ]] || fail "a failing query must not change the saved file"
done
[[ -z "$(find "$SD" -name '.stats.*')" ]] || fail "failing query: temp file left"

# 文書に --save と保存先がある
for f in README.md README.en.md docs/layout.md docs/layout.en.md; do
  grep -qF -- '--save' "$ROOT/$f" || fail "$f should mention --save"
  grep -qF 'tmp/stats/' "$ROOT/$f" || fail "$f should mention tmp/stats/"
done

echo "test-ichy-stats: OK"
