#!/usr/bin/env bash
# テストリソースのロック（取得、待機、失効、解放、heartbeat、DB の置き場所、文書と設定）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RL="$ROOT/skills/ichy-mode/scripts/resource-lock.sh"
CLAIM_SH="$ROOT/skills/ichy-cleanup/scripts/claim.sh"
BASH_BIN="$(command -v bash)"
SQLITE3_BIN="$(command -v sqlite3)"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

unset ICHY_TEST_LOCK_TIMEOUT ICHY_CLAIM_TTL_SECONDS ICHY_MODE_SUBAGENT || true
unset CURSOR_SESSION_ID PI_SESSION_ID GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true

export HOME="$tmpd/home"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main

fail() {
  echo "test-resource-lock: FAIL: $*" >&2
  exit 1
}

if ! command -v sqlite3 >/dev/null 2>&1; then
  fail "sqlite3 is required"
fi

HOST="$(bash -c "source '$CLAIM_SH'; claim_self_host")"
[[ -n "$HOST" ]] || fail "hostname is empty"

dbq() { # <db> <sql>
  sqlite3 -init /dev/null -batch -noheader -list "$1" "$2"
}

row_count() { # <db>
  dbq "$1" "SELECT count(*) FROM locks;"
}

WORK=""
CODE=0
OUT=""
ERR=""

rl_env() { # <dir> [VAR=value...] -- <args...>
  local d="$1" rc
  shift
  local envs=()
  while [[ $# -gt 0 && "$1" != "--" ]]; do
    envs+=("$1")
    shift
  done
  [[ $# -gt 0 && "$1" == "--" ]] && shift
  CODE=0
  (
    cd "$d" && env ${envs[@]+"${envs[@]}"} "$BASH_BIN" "$RL" "$@" >"$WORK/.out" 2>"$WORK/.err"
  ) || CODE=$?
  OUT="$(cat "$WORK/.out")"
  ERR="$(cat "$WORK/.err")"
  return 0
}

rl() { # <dir> <args...>
  local d="$1"
  shift
  rl_env "$d" -- "$@"
}

new_project() { # <name>; sets LAST_PROJECT and WORK
  LAST_PROJECT="$tmpd/$1"
  mkdir -p "$LAST_PROJECT"
  WORK="$LAST_PROJECT"
}

token_ok() {
  [[ "$1" =~ ^[0-9a-f]{32}$ ]]
}

# --- AC-001: sqlite3 の有無と版 ---
d="$tmpd/ac001-none"
mkdir -p "$d"
nb="$tmpd/bin-none"
mkdir -p "$nb"
CODE=0
( cd "$d" && PATH="$nb" "$BASH_BIN" "$RL" check >"$d/out" 2>"$d/err" ) || CODE=$?
[[ "$CODE" -eq 3 ]] || fail "check without sqlite3 exited $CODE"
[[ ! -s "$d/out" ]] || fail "check without sqlite3 wrote stdout"
[[ "$(cat "$d/err")" == *sqlite3* ]] || fail "check without sqlite3 stderr: $(cat "$d/err")"
CODE=0
( cd "$d" && PATH="$nb" "$BASH_BIN" "$RL" acquire --resource db >"$d/out2" 2>"$d/err2" ) || CODE=$?
[[ "$CODE" -eq 3 ]] || fail "acquire without sqlite3 exited $CODE"
[[ ! -s "$d/out2" ]] || fail "acquire without sqlite3 wrote stdout"
[[ "$(cat "$d/err2")" == *sqlite3* ]] || fail "acquire without sqlite3 stderr"
[[ ! -e "$d/.pistack/tmp/db" ]] || fail "acquire without sqlite3 created .pistack/tmp/db"

stub_bin() { # <version>
  local b="$tmpd/bin-$1"
  mkdir -p "$b"
  cat >"$b/sqlite3" <<EOF
#!/bin/sh
echo "$1 2018-12-01 00:00:00 stub"
EOF
  chmod +x "$b/sqlite3"
  printf '%s\n' "$b"
}
b325="$(stub_bin 3.25.3)"
d="$tmpd/ac001-old"
mkdir -p "$d"
CODE=0
( cd "$d" && PATH="$b325" "$BASH_BIN" "$RL" check >"$d/out" 2>"$d/err" ) || CODE=$?
[[ "$CODE" -eq 3 ]] || fail "check with 3.25.3 exited $CODE"
[[ ! -s "$d/out" ]] || fail "check with 3.25.3 wrote stdout"
[[ "$(cat "$d/err")" == *sqlite3* ]] || fail "check with 3.25.3 stderr"
CODE=0
( cd "$d" && PATH="$b325" "$BASH_BIN" "$RL" acquire --resource db >"$d/out2" 2>"$d/err2" ) || CODE=$?
[[ "$CODE" -eq 3 ]] || fail "acquire with 3.25.3 exited $CODE"
[[ ! -e "$d/.pistack/tmp/db" ]] || fail "acquire with 3.25.3 created .pistack/tmp/db"
for v in 3.26.0 3.100.0; do
  b="$(stub_bin "$v")"
  CODE=0
  ( cd "$d" && PATH="$b" "$BASH_BIN" "$RL" check >"$d/out-$v" 2>"$d/err-$v" ) || CODE=$?
  [[ "$CODE" -eq 0 ]] || fail "check with $v exited $CODE: $(cat "$d/err-$v")"
  [[ "$(cat "$d/out-$v")" == "$v" ]] || fail "check with $v printed $(cat "$d/out-$v")"
done

# --- AC-002, AC-019: 通常の取得、引用符を含む owner、~/.sqliterc ---
new_project ac002; d="$LAST_PROJECT"
h="$d/home"
mkdir -p "$h"
printf '.headers on\n.mode column\n' >"$h/.sqliterc"
rl_env "$d" HOME="$h" PI_SESSION_ID="a'b" CURSOR_SESSION_ID= -- acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-002 acquire exited $CODE: $ERR"
token_ok "$OUT" || fail "AC-002 token: $OUT"
[[ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" == "1" ]] || fail "AC-002 stdout must be one line"
db="$d/.pistack/tmp/db/locks.db"
[[ -f "$db" ]] || fail "AC-002 DB not created"
[[ ! -e "$d/.pistack/tmp/db/stats.db" ]] || fail "AC-002 locks must not create stats.db"
[[ "$(dbq "$db" "SELECT count(*) FROM sqlite_master WHERE name='runs';")" == "0" ]] || fail "AC-002 locks must not create runs table"
[[ "$(dbq "$db" "SELECT count(*) FROM locks;")" == "1" ]] || fail "AC-002 row count"
row="$(dbq "$db" "SELECT host,resource,token,owner,pid,started_at,heartbeat_at FROM locks;")"
IFS='|' read -r f_host f_res f_tok f_owner f_pid f_start f_hb <<<"$row"
[[ "$f_host" == "$HOST" ]] || fail "AC-002 host: $f_host"
[[ "$f_res" == "db" ]] || fail "AC-002 resource: $f_res"
[[ "$f_tok" == "$OUT" ]] || fail "AC-002 token row"
[[ "$f_owner" == "a'b" ]] || fail "AC-019 owner: $f_owner"
[[ "$f_pid" == "$$" ]] || fail "AC-002 pid: $f_pid"
[[ "$f_start" =~ ^[0-9]+$ && "$f_hb" =~ ^[0-9]+$ ]] || fail "AC-002 timestamps"
rl "$d" release --token "$OUT"
[[ "$CODE" -eq 0 ]] || fail "AC-002 release exited $CODE"

# --- AC-006: 不正な上限は警告して既定に戻す ---
new_project ac006; d="$LAST_PROJECT"
for bad in 0 abc; do
  rl_env "$d" ICHY_TEST_LOCK_TIMEOUT="$bad" -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-006 timeout=$bad exited $CODE: $ERR"
  token_ok "$OUT" || fail "AC-006 timeout=$bad token: $OUT"
  [[ "$(wc -l <"$WORK/.err" | tr -d ' ')" == "1" ]] || fail "AC-006 timeout=$bad should warn once: $ERR"
  rl "$d" release --token "$OUT"
  [[ "$CODE" -eq 0 ]] || fail "AC-006 release exited $CODE"
done

# --- AC-007: 異なる名前は同時に取れる ---
new_project ac007; d="$LAST_PROJECT"
rl "$d" acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-007 db exited $CODE: $ERR"
tok_db="$OUT"
rl "$d" acquire --resource cache --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-007 cache exited $CODE: $ERR"
tok_cache="$OUT"
[[ "$(row_count "$d/.pistack/tmp/db/locks.db")" == "2" ]] || fail "AC-007 should have 2 rows"
rl "$d" release --token "$tok_db"
[[ "$CODE" -eq 0 ]] || fail "AC-007 release db exited $CODE"
rl "$d" release --token "$tok_cache"
[[ "$CODE" -eq 0 ]] || fail "AC-007 release cache exited $CODE"

# --- AC-010: 死んだ持ち主の行は待たずに置き換える（名前付きと全体） ---
new_project ac010; d="$LAST_PROJECT"
for kind in resource project; do
  sleep 30 >/dev/null 2>&1 &
  spid=$!
  if [[ "$kind" == "resource" ]]; then
    rl "$d" acquire --resource db --pid "$spid"
  else
    rl "$d" acquire --project --pid "$spid"
  fi
  [[ "$CODE" -eq 0 ]] || fail "AC-010 $kind acquire exited $CODE: $ERR"
  old="$OUT"
  kill "$spid" 2>/dev/null || true
  wait "$spid" 2>/dev/null || true
  if [[ "$kind" == "resource" ]]; then
    rl_env "$d" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource db --pid "$$"
  else
    rl_env "$d" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --project --pid "$$"
  fi
  [[ "$CODE" -eq 0 ]] || fail "AC-010 $kind stale acquire exited $CODE: $ERR"
  [[ "$OUT" != "$old" ]] || fail "AC-010 $kind should get a new token"
  [[ "$(row_count "$d/.pistack/tmp/db/locks.db")" == "1" ]] || fail "AC-010 $kind old row left"
  rl "$d" release --token "$OUT"
  [[ "$CODE" -eq 0 ]] || fail "AC-010 $kind release exited $CODE"
done

# --- AC-013: 別ホストの行は競合せず、消えない ---
new_project ac013; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
rl "$d" acquire --resource init --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-013 init acquire exited $CODE: $ERR"
rl "$d" release --token "$OUT"
other_tok_db="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
other_tok_all="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
dbq "$db" "INSERT INTO locks (host, resource, token, owner, pid, started_at, heartbeat_at) VALUES ('other-host','db','$other_tok_db','other','99999999',1,1);"
dbq "$db" "INSERT INTO locks (host, resource, token, owner, pid, started_at, heartbeat_at) VALUES ('other-host','*','$other_tok_all','other','99999999',1,1);"
rl "$d" acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-013 named over other host exited $CODE: $ERR"
rl "$d" release --token "$OUT"
rl "$d" acquire --project --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-013 project over other host exited $CODE: $ERR"
rl "$d" release --token "$OUT"
[[ "$(row_count "$db")" == "2" ]] || fail "AC-013 other host rows changed"
[[ "$(dbq "$db" "SELECT count(*) FROM locks WHERE host='other-host';")" == "2" ]] || fail "AC-013 other host rows missing"

# --- AC-014, AC-015: release と heartbeat ---
new_project ac014; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
rl "$d" acquire --resource db --pid "$$"
tok1="$OUT"
rl "$d" acquire --resource cache --pid "$$"
tok2="$OUT"
rl "$d" release --token "$tok1"
[[ "$CODE" -eq 0 ]] || fail "AC-014 release token1 exited $CODE"
[[ "$(row_count "$db")" == "1" ]] || fail "AC-014 release should remove only its row"
[[ "$(dbq "$db" "SELECT token FROM locks;")" == "$tok2" ]] || fail "AC-014 wrong row left"
rl "$d" release --token "$tok1"
[[ "$CODE" -eq 0 && "$ERR" == *"not held"* ]] || fail "AC-014 second release: code=$CODE err=$ERR"
sleep 30 >/dev/null 2>&1 &
spid=$!
rl "$d" acquire --resource alias --pid "$spid"
old="$OUT"
kill "$spid" 2>/dev/null || true
wait "$spid" 2>/dev/null || true
rl "$d" acquire --resource alias --pid "$$"
new="$OUT"
[[ "$CODE" -eq 0 && "$new" != "$old" ]] || fail "AC-014 reacquire after stale exited $CODE: $ERR"
rl "$d" release --token "$old"
[[ "$CODE" -eq 0 && "$ERR" == *"not held"* ]] || fail "AC-014 old token release: code=$CODE err=$ERR"
[[ "$(row_count "$db")" == "2" ]] || fail "AC-014 old token removed another row"
[[ "$(dbq "$db" "SELECT count(*) FROM locks WHERE token='$new';")" == "1" ]] || fail "AC-014 new row missing"
rl "$d" release --token "$new"
rl "$d" release --token "$tok2"

# AC-015: heartbeat は heartbeat_at だけを更新する
rl "$d" acquire --resource hb --pid "$$"
tok="$OUT"
[[ "$CODE" -eq 0 ]] || fail "AC-015 acquire exited $CODE: $ERR"
dbq "$db" "UPDATE locks SET started_at=111, owner='keep', pid='', resource='hb' WHERE token='$tok';"
rl "$d" heartbeat --token "$tok"
[[ "$CODE" -eq 0 ]] || fail "AC-015 heartbeat exited $CODE: $ERR"
row="$(dbq "$db" "SELECT resource,owner,pid,started_at,heartbeat_at FROM locks WHERE token='$tok';")"
IFS='|' read -r f_res f_owner f_pid f_start f_hb <<<"$row"
[[ "$f_res" == "hb" && "$f_owner" == "keep" && "$f_pid" == "" && "$f_start" == "111" ]] ||
  fail "AC-015 heartbeat changed other fields: $row"
[[ "$f_hb" -gt 1 ]] || fail "AC-015 heartbeat_at not updated: $f_hb"
rl "$d" heartbeat --token "cccccccccccccccccccccccccccccccc"
[[ "$CODE" -eq 1 ]] || fail "AC-015 missing token heartbeat exited $CODE"
[[ -n "$ERR" ]] || fail "AC-015 missing token heartbeat wrote no stderr"

# --- AC-016: linked worktree、サブディレクトリ、git の外 ---
repo="$tmpd/ac016-main"
mkdir -p "$repo/proj/sub"
(
  cd "$repo"
  git init -q
  printf 'base\n' >proj/sub/file
  git add .
  git commit -qm init
)
wt1="$tmpd/ac016-wt1"
wt2="$tmpd/ac016-wt2"
(
  cd "$repo"
  git worktree add -q -b b1 "$wt1"
  git worktree add -q -b b2 "$wt2"
)
WORK="$tmpd/ac016"
mkdir -p "$WORK"
rl "$wt1" acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-016 worktree acquire exited $CODE: $ERR"
tok_db="$OUT"
[[ -f "$repo/.pistack/tmp/db/locks.db" ]] || fail "AC-016 DB not in main worktree"
[[ ! -e "$wt1/.pistack/tmp/db/locks.db" ]] || fail "AC-016 DB created in linked worktree"
rl "$wt1/proj/sub" acquire --resource subdb --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-016 subdir worktree acquire exited $CODE: $ERR"
tok_sub="$OUT"
[[ -f "$repo/proj/sub/.pistack/tmp/db/locks.db" ]] || fail "AC-016 subdir DB not in main worktree"
wt_pids=()
blocked_check() { # <name> <dir> <resource>
  local name="$1" dir="$2" res="$3"
  (
    rc=0
    ( cd "$dir" && env ICHY_TEST_LOCK_TIMEOUT=1 "$BASH_BIN" "$RL" acquire --resource "$res" --pid "$$" \
      >"$WORK/$name.o" 2>"$WORK/$name.e" ) || rc=$?
    echo "$rc" >"$WORK/$name.c"
  ) &
  wt_pids+=("$!")
}
blocked_check main-db "$repo" db
blocked_check wt2-db "$wt2" db
blocked_check main-sub "$repo/proj/sub" subdb
for pid in "${wt_pids[@]}"; do wait "$pid" || true; done
for name in main-db wt2-db main-sub; do
  [[ "$(cat "$WORK/$name.c")" -eq 124 ]] ||
    fail "AC-016 $name should be blocked, got $(cat "$WORK/$name.c"): $(cat "$WORK/$name.e")"
done
rl "$wt1" release --token "$tok_db"
[[ "$CODE" -eq 0 ]] || fail "AC-016 release exited $CODE"
rl "$wt1/proj/sub" release --token "$tok_sub"
[[ "$CODE" -eq 0 ]] || fail "AC-016 subdir release exited $CODE"

# 主作業ツリーに無いサブディレクトリ
mkdir -p "$wt1/newpkg" "$wt2/newpkg"
saved_umask="$(umask)"
umask 022
rl "$wt1/newpkg" acquire --resource newdb --pid "$$"
umask "$saved_umask"
[[ "$CODE" -eq 0 ]] || fail "AC-016 new subdir acquire exited $CODE: $ERR"
tok_new="$OUT"
[[ -f "$repo/newpkg/.pistack/tmp/db/locks.db" ]] || fail "AC-016 new subdir DB not in main worktree"
[[ ! -e "$wt1/newpkg/.pistack" ]] || fail "AC-016 new subdir DB created in linked worktree"
[[ "$(stat -c '%a' "$repo/newpkg")" == "755" ]] || fail "AC-016 new subdir ignores the caller's umask"
[[ "$(stat -c '%a' "$repo/newpkg/.pistack/tmp/db")" == "700" ]] || fail "AC-016 new subdir db dir mode"
[[ "$(stat -c '%a' "$repo/newpkg/.pistack/tmp/db/locks.db")" == "600" ]] || fail "AC-016 new subdir locks.db mode"
rl_env "$wt2/newpkg" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource newdb --pid "$$"
[[ "$CODE" -eq 124 ]] || fail "AC-016 new subdir second worktree should be blocked, got $CODE: $ERR"
rl "$wt1/newpkg" release --token "$tok_new"
[[ "$CODE" -eq 0 ]] || fail "AC-016 new subdir release exited $CODE"
rl_env "$wt2/newpkg" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource newdb --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-016 new subdir after release exited $CODE: $ERR"
rl "$wt2/newpkg" release --token "$OUT"
[[ "$CODE" -eq 0 ]] || fail "AC-016 new subdir second release exited $CODE"

# 複数の階層を作るときも、呼び出し元の umask に従う
mkdir -p "$wt1/deep/inner"
umask 027
rl "$wt1/deep/inner" acquire --resource db --pid "$$"
umask "$saved_umask"
[[ "$CODE" -eq 0 ]] || fail "AC-016 nested new subdir acquire exited $CODE: $ERR"
[[ "$(stat -c '%a' "$repo/deep")" == "750" ]] || fail "AC-016 nested parent mode"
[[ "$(stat -c '%a' "$repo/deep/inner")" == "750" ]] || fail "AC-016 nested child mode"
rl "$wt1/deep/inner" release --token "$OUT"
[[ "$CODE" -eq 0 ]] || fail "AC-016 nested new subdir release exited $CODE"

mkdir -p "$tmpd/link-target" "$wt1/linkpkg" "$wt1/filepkg"
ln -s "$tmpd/link-target" "$repo/linkpkg"
printf 'x\n' >"$repo/filepkg"
rl "$wt1/linkpkg" acquire --resource db --pid "$$"
[[ "$CODE" -eq 1 ]] || fail "AC-016 symlink subdir exited $CODE"
[[ ! -e "$tmpd/link-target/.pistack" ]] || fail "AC-016 wrote through symlink subdir"
rl "$wt1/filepkg" acquire --resource db --pid "$$"
[[ "$CODE" -eq 1 ]] || fail "AC-016 file subdir exited $CODE"
[[ "$(cat "$repo/filepkg")" == "x" ]] || fail "AC-016 changed non-dir subdir"

d="$tmpd/ac016-outside"
mkdir -p "$d"
WORK="$d"
rl "$d" acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-016 outside git acquire exited $CODE: $ERR"
[[ -f "$d/.pistack/tmp/db/locks.db" ]] || fail "AC-016 outside git DB not in cwd"
rl "$d" release --token "$OUT"

# --- AC-018: 引数誤りは exit 2 で DB を作らない ---
new_project ac018; d="$LAST_PROJECT"
long_name="$(printf 'a%.0s' $(seq 1 65))"
sleep 0.01 >/dev/null 2>&1 &
dead_pid=$!
wait "$dead_pid" 2>/dev/null || true
if kill -0 "$dead_pid" 2>/dev/null; then
  dead_pid=99999999
fi
expect_bad_args() {
  local spec_text="$*"
  CODE=0
  (
    cd "$d" && env CURSOR_SESSION_ID= PI_SESSION_ID= "$BASH_BIN" "$RL" "$@" >"$d/out" 2>"$d/err"
  ) || CODE=$?
  [[ "$CODE" -eq 2 ]] || fail "AC-018 [$spec_text] exited $CODE: $(cat "$d/err")"
  [[ ! -e "$d/.pistack/tmp/db" ]] || fail "AC-018 [$spec_text] created .pistack/tmp/db"
}
expect_bad_args
expect_bad_args bogus
expect_bad_args check extra
expect_bad_args acquire
expect_bad_args acquire --resource db --project
expect_bad_args acquire --resource db --bogus
expect_bad_args acquire --resource ""
expect_bad_args acquire --resource "*"
expect_bad_args acquire --resource "a b"
expect_bad_args acquire --resource "a'b"
expect_bad_args acquire --resource "$long_name"
expect_bad_args acquire --resource db --pid 0
expect_bad_args acquire --resource db --pid -1
expect_bad_args acquire --resource db --pid abc
expect_bad_args acquire --resource db --pid "$dead_pid"
expect_bad_args release
expect_bad_args release --token abc
expect_bad_args release --token CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC
expect_bad_args release --token ccccccccccccccccccccccccccccccc
expect_bad_args heartbeat --token cccccccccccccccccccccccccccccccc extra

# --- AC-020: 権限、symlink、壊れた DB ---
new_project ac020-perm; d="$LAST_PROJECT"
rl "$d" acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 ]] || fail "AC-020 acquire exited $CODE: $ERR"
[[ "$(stat -c '%a' "$d/.pistack/tmp")" == "700" ]] || fail "AC-020 tmp dir mode"
[[ "$(stat -c '%a' "$d/.pistack/tmp/db")" == "700" ]] || fail "AC-020 db dir mode"
[[ "$(stat -c '%a' "$d/.pistack/tmp/db/locks.db")" == "600" ]] || fail "AC-020 locks.db mode"
[[ ! -e "$d/.pistack/db" ]] || fail "AC-020 legacy .pistack/db must not be created"
rl "$d" release --token "$OUT"

for which in pistol tmp db locks; do
  new_project "ac020-$which"; d="$LAST_PROJECT"
  target="$tmpd/target-$which"
  mkdir -p "$target"
  if [[ "$which" == "pistol" ]]; then
    ln -s "$target" "$d/.pistack"
    before="$(readlink "$d/.pistack")"
    rl "$d" acquire --resource db --pid "$$"
    [[ "$CODE" -eq 1 ]] || fail "AC-020 .pistack symlink exited $CODE"
    [[ -L "$d/.pistack" && "$(readlink "$d/.pistack")" == "$before" ]] || fail "AC-020 .pistack link changed"
    [[ ! -e "$target/tmp" && ! -e "$target/db" ]] || fail "AC-020 wrote through .pistack symlink"
  elif [[ "$which" == "tmp" ]]; then
    mkdir -p "$d/.pistack"
    ln -s "$target" "$d/.pistack/tmp"
    before="$(readlink "$d/.pistack/tmp")"
    rl "$d" acquire --resource db --pid "$$"
    [[ "$CODE" -eq 1 ]] || fail "AC-020 .pistack/tmp symlink exited $CODE"
    [[ -L "$d/.pistack/tmp" && "$(readlink "$d/.pistack/tmp")" == "$before" ]] || fail "AC-020 .pistack/tmp link changed"
    [[ ! -e "$target/db" ]] || fail "AC-020 wrote through .pistack/tmp symlink"
    rl "$d" heartbeat --token 0123456789abcdef0123456789abcdef
    [[ "$CODE" -eq 1 ]] || fail "AC-020 .pistack/tmp symlink heartbeat exited $CODE"
    rl "$d" release --token 0123456789abcdef0123456789abcdef
    [[ "$CODE" -eq 1 ]] || fail "AC-020 .pistack/tmp symlink release exited $CODE"
  elif [[ "$which" == "db" ]]; then
    mkdir -p "$d/.pistack/tmp"
    ln -s "$target" "$d/.pistack/tmp/db"
    before="$(readlink "$d/.pistack/tmp/db")"
    rl "$d" acquire --resource db --pid "$$"
    [[ "$CODE" -eq 1 ]] || fail "AC-020 db symlink exited $CODE"
    [[ -L "$d/.pistack/tmp/db" && "$(readlink "$d/.pistack/tmp/db")" == "$before" ]] || fail "AC-020 db link changed"
    [[ ! -e "$target/locks.db" ]] || fail "AC-020 wrote through db symlink"
    rl "$d" heartbeat --token 0123456789abcdef0123456789abcdef
    [[ "$CODE" -eq 1 ]] || fail "AC-020 db symlink heartbeat exited $CODE"
    rl "$d" release --token 0123456789abcdef0123456789abcdef
    [[ "$CODE" -eq 1 ]] || fail "AC-020 db symlink release exited $CODE"
  else
    mkdir -p "$d/.pistack/tmp/db"
    printf 'target\n' >"$target/file"
    ln -s "$target/file" "$d/.pistack/tmp/db/locks.db"
    before="$(readlink "$d/.pistack/tmp/db/locks.db")"
    rl "$d" acquire --resource db --pid "$$"
    [[ "$CODE" -eq 1 ]] || fail "AC-020 locks.db symlink exited $CODE"
    [[ -L "$d/.pistack/tmp/db/locks.db" && "$(readlink "$d/.pistack/tmp/db/locks.db")" == "$before" ]] ||
      fail "AC-020 locks.db link changed"
    [[ "$(cat "$target/file")" == "target" ]] || fail "AC-020 wrote through locks.db symlink"
  fi
done

new_project ac020-stats-link; d="$LAST_PROJECT"
mkdir -p "$d/.pistack/tmp/db" "$tmpd/target-stats"
ln -s "$tmpd/target-stats/file" "$d/.pistack/tmp/db/stats.db"
rl "$d" acquire --resource db --pid "$$"
[[ "$CODE" -eq 1 ]] || fail "AC-020 stats.db symlink exited $CODE"
[[ -L "$d/.pistack/tmp/db/stats.db" ]] || fail "AC-020 stats.db link changed"

new_project ac020-broken; d="$LAST_PROJECT"
mkdir -p "$d/.pistack/tmp/db"
printf 'not a sqlite database\n' >"$d/.pistack/tmp/db/locks.db"
before_sum="$(cksum <"$d/.pistack/tmp/db/locks.db")"
# 待たずに終わることを見る。並列実行の負荷で起動だけに数秒かかることがあるので、
# 待ち時間の上限（30 秒）を長くとり、その半分より早く終われば待っていないとみなす。
start=$SECONDS
rl_env "$d" ICHY_TEST_LOCK_TIMEOUT=30 -- acquire --resource db --pid "$$"
elapsed=$((SECONDS - start))
[[ "$CODE" -eq 1 ]] || fail "AC-020 broken DB exited $CODE: $ERR"
[[ "$elapsed" -lt 15 ]] || fail "AC-020 broken DB waited ${elapsed}s"
[[ "$(cksum <"$d/.pistack/tmp/db/locks.db")" == "$before_sum" ]] || fail "AC-020 broken DB was changed"

# パスに busy を含むプロジェクトで、開けないエラーを競合と誤認せずに exit 1
new_project ac020-busy-error; d="$LAST_PROJECT"
b="$tmpd/bin-busy-err"
mkdir -p "$b"
cat >"$b/sqlite3" <<'EOS'
#!/bin/sh
if [ "$1" = "--version" ]; then
  exec "@SQLITE3@" "$@"
fi
cat >/dev/null
db=""
for a in "$@"; do db="$a"; done
case "$db" in
  :memory:)
    printf '0123456789abcdef0123456789abcdef\n'
    exit 0
    ;;
esac
printf 'Error: unable to open database file: %s\n' "$db" >&2
exit 1
EOS
sed -i "s|@SQLITE3@|$SQLITE3_BIN|g" "$b/sqlite3"
chmod +x "$b/sqlite3"
start=$SECONDS
rl_env "$d" ICHY_TEST_LOCK_TIMEOUT=30 PATH="$b:$PATH" -- acquire --resource db --pid "$$"
elapsed=$((SECONDS - start))
[[ "$CODE" -eq 1 ]] || fail "AC-020 busy path open error exited $CODE: $ERR"
[[ "$elapsed" -lt 15 ]] || fail "AC-020 busy path open error waited ${elapsed}s"
[[ "$ERR" == *"unable to open database file"* ]] || fail "AC-020 busy path open error stderr: $ERR"

# --- AC-021: SKILL.md の手順と実行例 ---
extract_block() { # <file>
  awk '
    /^\*\*テストリソースのロック\*\*$/ { on = 1 }
    on && /^(5\. \*\*|## )/ { exit }
    on { print }
  ' "$1" | awk '
    { lines[NR] = $0 }
    END {
      last = NR
      while (last > 0 && lines[last] == "") last--
      for (i = 1; i <= last; i++) print lines[i]
    }
  '
}
b_exec="$(extract_block "$ROOT/skills/ichy-execute/SKILL.md")"
b_fix="$(extract_block "$ROOT/skills/ichy-fix/SKILL.md")"
b_review="$(extract_block "$ROOT/skills/ichy-review/SKILL.md")"
[[ -n "$b_exec" ]] || fail "AC-021 execute block missing"
[[ "$b_exec" == "$b_fix" ]] || fail "AC-021 execute and fix blocks differ"
[[ "$b_exec" == "$b_review" ]] || fail "AC-021 execute and review blocks differ"
for needle in 'resource-lock.sh acquire' '--pid "$$"' 'release --token' '--project' 'ICHY_TEST_LOCK_TIMEOUT' 'exit 124' 'exit 3'; do
  [[ "$b_exec" == *"$needle"* ]] || fail "AC-021 block should mention: $needle"
done
for needle in 'resource-lock.sh' '.pistack/tmp/db/locks.db'; do
  grep -qF -- "$needle" "$ROOT/skills/ichy-mode/SKILL.md" || fail "AC-021 mode SKILL should mention $needle"
done

# 例のコマンドをそのまま実行する
new_project ac021; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
mode_dir="$ROOT/skills/ichy-mode"
example="$(printf '%s\n' "$b_exec" | awk '
  /^```bash$/ { inb = 1; next }
  inb && /^```$/ { exit }
  inb { print }
')"
[[ -n "$example" ]] || fail "AC-021 example block missing"
run_example() { # <command> <expected exit>
  local cmd="$1" want="$2" ec=0
  local script="$WORK/example.sh"
  printf '%s\n' "$example" |
    sed -e "s#<ichy-mode-dir>#$mode_dir#g" -e "s#<名前>#db#g" -e "s#<テストコマンド>#$cmd#g" >"$script"
  ( cd "$d" && env CURSOR_SESSION_ID= PI_SESSION_ID= bash "$script" >"$WORK/.out" 2>"$WORK/.err" ) || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "AC-021 example [$cmd] exited $ec, want $want: $(cat "$WORK/.err")"
  [[ "$(row_count "$db")" == "0" ]] || fail "AC-021 example [$cmd] left a row"
}
run_example "true" 0
run_example "sh -c 'exit 7'" 7

# --- AC-023: gitignore、README、verify-bash32 ---
git -c safe.directory="$ROOT" -C "$ROOT" check-ignore -q -- .pistack/tmp/db/locks.db || fail "AC-023 .pistack/tmp/db/locks.db should be ignored"
if git -c safe.directory="$ROOT" -C "$ROOT" check-ignore -q -- .pistack/.gitignore; then
  fail "AC-023 .pistack/.gitignore must not be ignored"
fi
if grep -qF -- '.pistack' "$ROOT/.gitignore"; then
  fail "AC-023 root .gitignore must not mention .pistack"
fi
for f in docs/layout.md docs/layout.en.md; do
  grep -qF -- 'tmp/db/' "$ROOT/$f" || fail "AC-023 $f lacks tmp/db/"
done
for f in README.md README.en.md; do
  grep -qF -- 'sqlite3 3.26.0' "$ROOT/$f" || fail "AC-023 $f lacks sqlite3 3.26.0"
done
grep -qF -- 'sqlite' "$ROOT/scripts/verify-bash32.sh" || fail "AC-023 verify-bash32 lacks sqlite"

# --- 待ちの上限に達するケースは同時に走らせる ---

case_ac003() {
  WORK="$tmpd/ac003"
  local p="$WORK/proj" i pid rc ok=0 timeout=0
  mkdir -p "$p" "$WORK"
  local pids=()
  i=0
  while [[ "$i" -lt 8 ]]; do
    i=$((i + 1))
    (
      rc=0
      ( cd "$p" && env ICHY_TEST_LOCK_TIMEOUT=1 "$BASH_BIN" "$RL" acquire --resource db --pid "$$" \
        >"$WORK/o$i" 2>"$WORK/e$i" ) || rc=$?
      echo "$rc" >"$WORK/c$i"
    ) &
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do wait "$pid" || true; done
  i=0
  while [[ "$i" -lt 8 ]]; do
    i=$((i + 1))
    rc="$(cat "$WORK/c$i")"
    if [[ "$rc" -eq 0 ]]; then
      ok=$((ok + 1))
      token_ok "$(cat "$WORK/o$i")" || fail "AC-003 winner token"
    elif [[ "$rc" -eq 124 ]]; then
      timeout=$((timeout + 1))
    else
      fail "AC-003 unexpected exit $rc: $(cat "$WORK/e$i")"
    fi
  done
  [[ "$ok" -eq 1 && "$timeout" -eq 7 ]] || fail "AC-003 ok=$ok timeout=$timeout"
  [[ "$(row_count "$p/.pistack/tmp/db/locks.db")" == "1" ]] || fail "AC-003 row count"
}

case_ac004() {
  WORK="$tmpd/ac004"
  local p="$WORK/proj" start elapsed pid rc=0 tok seen i how
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-004 holder exited $CODE"
  tok="$OUT"
  (
    cd "$p" && exec env ICHY_TEST_LOCK_TIMEOUT=5 "$BASH_BIN" "$RL" acquire --resource db --pid "$$" \
      >"$WORK/o" 2>"$WORK/e"
  ) &
  pid=$!
  seen=0
  i=0
  how=0
  while [[ "$i" -lt 100 ]]; do
    how=0
    has_sleep_child "$pid" || how=$?
    if [[ "$how" -eq 0 ]]; then
      seen=1
      break
    fi
    if [[ "$how" -eq 2 ]]; then
      sleep 0.2
      seen=1
      break
    fi
    kill -0 "$pid" 2>/dev/null || fail "AC-004 waiter exited before release"
    sleep 0.05
    i=$((i + 1))
  done
  [[ "$seen" -eq 1 ]] || fail "AC-004 waiter did not start waiting"
  start=$SECONDS
  rl "$p" release --token "$tok"
  [[ "$CODE" -eq 0 ]] || fail "AC-004 release exited $CODE"
  rc=0
  wait "$pid" || rc=$?
  elapsed=$((SECONDS - start))
  [[ "$rc" -eq 0 ]] || fail "AC-004 waiter exited $rc: $(cat "$WORK/e")"
  token_ok "$(cat "$WORK/o")" || fail "AC-004 waiter token"
  [[ "$elapsed" -le 5 ]] || fail "AC-004 took ${elapsed}s"
}

case_ac005() {
  WORK="$tmpd/ac005"
  local p="$WORK/proj" start elapsed
  mkdir -p "$p" "$WORK"
  rl_env "$p" PI_SESSION_ID=owner-5 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-005 holder exited $CODE: $ERR"
  local owner_tok="$OUT"
  start=$SECONDS
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 CURSOR_SESSION_ID= PI_SESSION_ID=waiter5 -- acquire --resource db --pid "$$"
  elapsed=$((SECONDS - start))
  [[ "$CODE" -eq 124 ]] || fail "AC-005 waiter exited $CODE: $ERR"
  [[ -z "$OUT" ]] || fail "AC-005 timeout wrote stdout: $OUT"
  [[ "$elapsed" -ge 1 ]] || fail "AC-005 timeout ended after ${elapsed}s"
  [[ "$ERR" == *"db"* && "$ERR" == *"$HOST/pi:owner-5"* && "$ERR" == *"$$"* ]] ||
    fail "AC-005 timeout stderr: $ERR"
  [[ "$(row_count "$p/.pistack/tmp/db/locks.db")" == "1" ]] || fail "AC-005 row count"
  [[ "$(dbq "$p/.pistack/tmp/db/locks.db" "SELECT token FROM locks;")" == "$owner_tok" ]] ||
    fail "AC-005 owner row changed"
}

case_ac008_named_in_project() {
  WORK="$tmpd/ac008-np"
  local p="$WORK/proj" tok
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --project --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 np holder exited $CODE: $ERR"
  tok="$OUT"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 124 ]] || fail "AC-008 named under project exited $CODE: $ERR"
  rl "$p" release --token "$tok"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 np release exited $CODE"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 named after project release exited $CODE: $ERR"
  rl "$p" release --token "$OUT"
}

case_ac008_project_in_named() {
  WORK="$tmpd/ac008-pn"
  local p="$WORK/proj" tok
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 pn holder exited $CODE: $ERR"
  tok="$OUT"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --project --pid "$$"
  [[ "$CODE" -eq 124 ]] || fail "AC-008 project under named exited $CODE: $ERR"
  rl "$p" release --token "$tok"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 pn release exited $CODE"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --project --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 project after named release exited $CODE: $ERR"
  rl "$p" release --token "$OUT"
}

case_ac008_project_in_project() {
  WORK="$tmpd/ac008-pp"
  local p="$WORK/proj" tok
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --project --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 pp holder exited $CODE: $ERR"
  tok="$OUT"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --project --pid "$$"
  [[ "$CODE" -eq 124 ]] || fail "AC-008 project under project exited $CODE: $ERR"
  rl "$p" release --token "$tok"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 pp release exited $CODE"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --project --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-008 project after project release exited $CODE: $ERR"
  rl "$p" release --token "$OUT"
}

case_ac009() {
  WORK="$tmpd/ac009"
  local p="$WORK/proj"
  mkdir -p "$p" "$WORK"
  rl_env "$p" PI_SESSION_ID=same-owner -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-009 first acquire exited $CODE: $ERR"
  rl_env "$p" PI_SESSION_ID=same-owner ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 124 ]] || fail "AC-009 second acquire exited $CODE: $ERR"
}

case_ac011_alive() {
  WORK="$tmpd/ac011-alive"
  local p="$WORK/proj" db
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-011 alive holder exited $CODE: $ERR"
  db="$p/.pistack/tmp/db/locks.db"
  dbq "$db" "UPDATE locks SET heartbeat_at=1;"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 124 ]] || fail "AC-011 alive pid with old heartbeat exited $CODE: $ERR"
}

case_ac011_empty_pid() {
  WORK="$tmpd/ac011-empty"
  local p="$WORK/proj" db now
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-011 empty holder exited $CODE: $ERR"
  db="$p/.pistack/tmp/db/locks.db"
  now="$(date +%s)"
  dbq "$db" "UPDATE locks SET pid='', heartbeat_at=$now;"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=1 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 124 ]] || fail "AC-011 fresh empty-pid row exited $CODE: $ERR"
  dbq "$db" "UPDATE locks SET pid='', heartbeat_at=1;"
  rl_env "$p" ICHY_TEST_LOCK_TIMEOUT=5 -- acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-011 stale empty-pid row exited $CODE: $ERR"
  [[ "$(row_count "$db")" == "1" ]] || fail "AC-011 stale empty-pid row count"
}

case_ac012() {
  WORK="$tmpd/ac012"
  local p="$WORK/proj" i pid rc ok=0 timeout=0
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-012 init exited $CODE: $ERR"
  local db="$p/.pistack/tmp/db/locks.db"
  dbq "$db" "UPDATE locks SET pid='99999999', heartbeat_at=1;"
  local pids=()
  i=0
  while [[ "$i" -lt 8 ]]; do
    i=$((i + 1))
    (
      rc=0
      ( cd "$p" && env ICHY_TEST_LOCK_TIMEOUT=1 "$BASH_BIN" "$RL" acquire --resource db --pid "$$" \
        >"$WORK/o$i" 2>"$WORK/e$i" ) || rc=$?
      echo "$rc" >"$WORK/c$i"
    ) &
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do wait "$pid" || true; done
  i=0
  while [[ "$i" -lt 8 ]]; do
    i=$((i + 1))
    rc="$(cat "$WORK/c$i")"
    if [[ "$rc" -eq 0 ]]; then
      ok=$((ok + 1))
      token_ok "$(cat "$WORK/o$i")" || fail "AC-012 winner token"
    elif [[ "$rc" -eq 124 ]]; then
      timeout=$((timeout + 1))
    else
      fail "AC-012 unexpected exit $rc: $(cat "$WORK/e$i")"
    fi
  done
  [[ "$ok" -eq 1 && "$timeout" -eq 7 ]] || fail "AC-012 ok=$ok timeout=$timeout"
  [[ "$(row_count "$db")" == "1" ]] || fail "AC-012 row count"
}

has_sleep_child() { # <pid>; 0 yes, 1 no, 2 cannot inspect
  local p="$1" kids="" c comm=""
  [[ -r "/proc/$p/task/$p/children" ]] || return 2
  IFS= read -r kids <"/proc/$p/task/$p/children" || true
  for c in $kids; do
    [[ -r "/proc/$c/comm" ]] || continue
    comm=""
    IFS= read -r comm <"/proc/$c/comm" || true
    [[ "$comm" == "sleep" ]] && return 0
  done
  return 1
}

case_signal() { # <signal> <expected exit>
  local sig="$1" want="$2"
  WORK="$tmpd/ac017-$sig"
  local p="$WORK/proj" owner tok pid rc found=0 how i=0
  mkdir -p "$p" "$WORK"
  rl "$p" acquire --resource db --pid "$$"
  [[ "$CODE" -eq 0 ]] || fail "AC-017 $sig holder exited $CODE: $ERR"
  owner="$OUT"
  set -m
  (
    cd "$p" && exec "$BASH_BIN" "$RL" acquire --resource db --pid "$$" >"$WORK/o" 2>"$WORK/e"
  ) &
  pid=$!
  set +m
  while [[ "$i" -lt 200 ]]; do
    how=0
    has_sleep_child "$pid" || how=$?
    if [[ "$how" -eq 0 ]]; then
      found=1
      break
    fi
    if [[ "$how" -eq 2 ]]; then
      sleep 0.3
      found=1
      break
    fi
    kill -0 "$pid" 2>/dev/null || fail "AC-017 $sig waiter exited early: $(cat "$WORK/e")"
    sleep 0.05
    i=$((i + 1))
  done
  [[ "$found" -eq 1 ]] || fail "AC-017 $sig waiter did not start waiting"
  if [[ "$sig" == "TERM" ]]; then
    kill -TERM "$pid"
  else
    kill -INT "$pid"
  fi
  rc=0
  wait "$pid" || rc=$?
  [[ "$rc" -eq "$want" ]] || fail "AC-017 $sig exited $rc, want $want: $(cat "$WORK/e")"
  [[ -z "$(cat "$WORK/o")" ]] || fail "AC-017 $sig waiter wrote stdout"
  [[ "$(row_count "$p/.pistack/tmp/db/locks.db")" == "1" ]] || fail "AC-017 $sig row count"
  [[ "$(dbq "$p/.pistack/tmp/db/locks.db" "SELECT token FROM locks;")" == "$owner" ]] ||
    fail "AC-017 $sig owner row changed"
  rl "$p" release --token "$owner"
  [[ "$CODE" -eq 0 ]] || fail "AC-017 $sig release exited $CODE"
}

bg_names=()
bg_pids=()
launch_bg() { # <name> <command...>
  local name="$1"
  shift
  bg_names+=("$name")
  ( "$@" ) &
  bg_pids+=("$!")
}

launch_bg ac003 case_ac003
launch_bg ac004 case_ac004
launch_bg ac005 case_ac005
launch_bg ac008-named-in-project case_ac008_named_in_project
launch_bg ac008-project-in-named case_ac008_project_in_named
launch_bg ac008-project-in-project case_ac008_project_in_project
launch_bg ac009 case_ac009
launch_bg ac011-alive case_ac011_alive
launch_bg ac011-empty case_ac011_empty_pid
launch_bg ac012 case_ac012

failed=""
i=0
while [[ "$i" -lt "${#bg_pids[@]}" ]]; do
  rc=0
  wait "${bg_pids[$i]}" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    failed="$failed ${bg_names[$i]}"
  fi
  i=$((i + 1))
done
[[ -z "$failed" ]] || fail "parallel cases failed:$failed"
case_signal TERM 143
case_signal INT 130

case_signal_after_insert() { # <signal> <expected exit>
  local sig="$1" want="$2"
  WORK="$tmpd/ac017-own-$sig"
  local p="$WORK/proj" wbin="$WORK/bin" marker="$WORK/marker" pid rc i=0
  mkdir -p "$p" "$wbin" "$WORK"
  cat >"$wbin/sqlite3" <<EOS
#!/bin/sh
if [ "\$1" = "--version" ]; then
  exec "$SQLITE3_BIN" "\$@"
fi
tmp="\$(mktemp "$WORK/sql.XXXXXX")" || exit 1
cat >"\$tmp"
if grep -q 'INSERT INTO locks' "\$tmp"; then
  "$SQLITE3_BIN" "\$@" <"\$tmp"
  rc=\$?
  rm -f "\$tmp"
  if [ "\$rc" -eq 0 ]; then
    : >"$marker"
    sleep 1
  fi
  exit "\$rc"
fi
"$SQLITE3_BIN" "\$@" <"\$tmp"
rc=\$?
rm -f "\$tmp"
exit "\$rc"
EOS
  chmod +x "$wbin/sqlite3"
  set -m
  (
    cd "$p" && exec env PATH="$wbin:$PATH" "$BASH_BIN" "$RL" acquire --resource db --pid "$$" \
      >"$WORK/o" 2>"$WORK/e"
  ) &
  pid=$!
  set +m
  while [[ "$i" -lt 200 ]]; do
    if [[ -e "$marker" ]]; then
      break
    fi
    kill -0 "$pid" 2>/dev/null || fail "AC-017 own-row $sig acquire exited early: $(cat "$WORK/e")"
    sleep 0.05
    i=$((i + 1))
  done
  [[ -e "$marker" ]] || fail "AC-017 own-row $sig marker not created"
  [[ "$(row_count "$p/.pistack/tmp/db/locks.db")" == "1" ]] || fail "AC-017 own-row $sig row missing after insert"
  if [[ "$sig" == "TERM" ]]; then
    kill -TERM "$pid"
  else
    kill -INT "$pid"
  fi
  rc=0
  wait "$pid" || rc=$?
  [[ "$rc" -eq "$want" ]] || fail "AC-017 own-row $sig exited $rc, want $want: $(cat "$WORK/e")"
  [[ -z "$(cat "$WORK/o")" ]] || fail "AC-017 own-row $sig wrote stdout"
  [[ "$(row_count "$p/.pistack/tmp/db/locks.db")" == "0" ]] || fail "AC-017 own-row $sig left a row"
}

case_signal_after_insert TERM 143
case_signal_after_insert INT 130

# --- AC-001: WAL を使わず、付随ファイルを作らない ---
new_project ac018-journal
p="$WORK"
rl "$p" acquire --resource db
[[ "$CODE" -eq 0 ]] || fail "AC-001 acquire exited $CODE: $ERR"
mode="$(dbq "$p/.pistack/tmp/db/locks.db" "PRAGMA journal_mode;")"
[[ "$mode" == "delete" ]] || fail "AC-001 journal_mode=$mode"
[[ ! -e "$p/.pistack/tmp/db/locks.db-wal" ]] || fail "AC-001 created locks.db-wal"
[[ ! -e "$p/.pistack/tmp/db/locks.db-shm" ]] || fail "AC-001 created locks.db-shm"

# --- AC-002: sqlite3 呼び出しのロック待ち ---
new_project ac018-timeout
p="$WORK"
wbin="$WORK/bin"
log="$WORK/timeout.log"
mkdir -p "$wbin"
cat >"$wbin/sqlite3" <<EOS
#!/bin/sh
if [ "\$1" = "--version" ]; then
  exec "$SQLITE3_BIN" "\$@"
fi
tmp="\$(mktemp "$WORK/sql.XXXXXX")" || exit 1
cat >"\$tmp"
tmo="\$(head -n 1 "\$tmp" | awk '{print \$2}')"
printf '%s\n' "\$tmo" >> "$log"
"$SQLITE3_BIN" "\$@" <"\$tmp"
rc=\$?
rm -f "\$tmp"
exit "\$rc"
EOS
chmod +x "$wbin/sqlite3"
rl_env "$p" "PATH=$wbin:$PATH" -- acquire --resource db
[[ "$CODE" -eq 0 ]] || fail "AC-002 acquire exited $CODE: $ERR"
tok="$OUT"
token_ok "$tok" || fail "AC-002 acquire token: $tok"
{ read -r tmo_token; read -r tmo_acquire; } <"$log"
[[ "$tmo_token" == "5000" ]] || fail "AC-002 token generation timeout=$tmo_token"
[[ "$tmo_acquire" == "200" ]] || fail "AC-002 acquire timeout=$tmo_acquire"
: >"$log"
rl_env "$p" "PATH=$wbin:$PATH" -- heartbeat --token "$tok"
[[ "$CODE" -eq 0 ]] || fail "AC-002 heartbeat exited $CODE: $ERR"
[[ "$(cat "$log")" == "5000" ]] || fail "AC-002 heartbeat timeout=$(cat "$log")"
: >"$log"
rl_env "$p" "PATH=$wbin:$PATH" -- release --token "$tok"
[[ "$CODE" -eq 0 ]] || fail "AC-002 release exited $CODE: $ERR"
[[ "$(cat "$log")" == "5000" ]] || fail "AC-002 release timeout=$(cat "$log")"
: >"$log"
rl_env "$p" "PATH=$wbin:$PATH" -- acquire --resource db
[[ "$CODE" -eq 0 ]] || fail "AC-002 existing-db acquire exited $CODE: $ERR"
tok2="$OUT"
token_ok "$tok2" || fail "AC-002 existing-db acquire token: $tok2"
[[ "$(wc -l <"$log")" -eq 5 ]] || fail "AC-002 existing-db acquire log lines=$(wc -l <"$log")"
{ read -r tmo_migrate; read -r tmo_column; read -r tmo_token; read -r tmo_select; read -r tmo_insert; } <"$log"
[[ "$tmo_migrate" == "5000" ]] || fail "AC-002 existing-db migration check timeout=$tmo_migrate"
[[ "$tmo_column" == "5000" ]] || fail "AC-002 existing-db column check timeout=$tmo_column"
[[ "$tmo_token" == "5000" ]] || fail "AC-002 existing-db token generation timeout=$tmo_token"
[[ "$tmo_select" == "200" ]] || fail "AC-002 existing-db select timeout=$tmo_select"
[[ "$tmo_insert" == "200" ]] || fail "AC-002 existing-db insert timeout=$tmo_insert"
rl_env "$p" "PATH=$wbin:$PATH" -- release --token "$tok2"
[[ "$CODE" -eq 0 ]] || fail "AC-002 existing-db release exited $CODE: $ERR"

new_project ac018-delete
p="$WORK"
wbin="$WORK/bin"
log="$WORK/timeout.log"
marker="$WORK/marker"
mkdir -p "$wbin"
cat >"$wbin/sqlite3" <<EOS
#!/bin/sh
if [ "\$1" = "--version" ]; then
  exec "$SQLITE3_BIN" "\$@"
fi
tmp="\$(mktemp "$WORK/sql.XXXXXX")" || exit 1
cat >"\$tmp"
tmo="\$(head -n 1 "\$tmp" | awk '{print \$2}')"
printf '%s\n' "\$tmo" >> "$log"
if grep -q 'INSERT INTO locks' "\$tmp"; then
  "$SQLITE3_BIN" "\$@" <"\$tmp"
  rc=\$?
  rm -f "\$tmp"
  if [ "\$rc" -eq 0 ]; then
    : >"$marker"
    sleep 1
  fi
  exit "\$rc"
fi
"$SQLITE3_BIN" "\$@" <"\$tmp"
rc=\$?
rm -f "\$tmp"
exit "\$rc"
EOS
chmod +x "$wbin/sqlite3"
set -m
(
  cd "$p" && exec env PATH="$wbin:$PATH" "$BASH_BIN" "$RL" acquire --resource db --pid "$$" \
    >"$WORK/o" 2>"$WORK/e"
) &
pid=$!
set +m
i=0
while [[ "$i" -lt 200 ]]; do
  if [[ -e "$marker" ]]; then
    break
  fi
  kill -0 "$pid" 2>/dev/null || fail "AC-002 delete acquire exited early: $(cat "$WORK/e")"
  sleep 0.05
  i=$((i + 1))
done
[[ -e "$marker" ]] || fail "AC-002 delete marker not created"
kill -TERM "$pid"
rc=0
wait "$pid" || rc=$?
[[ "$rc" -eq 143 ]] || fail "AC-002 delete TERM exited $rc: $(cat "$WORK/e")"
[[ "$(tail -n 1 "$log")" == "1000" ]] || fail "AC-002 token delete timeout=$(tail -n 1 "$log")"

# --- 設定したホスト名。名前を変えても、前の名前のロックは有効 ---
MCONF="$tmpd/machine.conf"
name_host() { ICHY_SETUP_CONFIG="$MCONF" bash "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" set --machine-name "$1" >/dev/null 2>&1; }
named() { # <dir> [VAR=value...] -- <args...>
  local d="$1"
  shift
  rl_env "$d" ICHY_SETUP_CONFIG="$MCONF" ICHY_TEST_LOCK_TIMEOUT=1 "$@"
}
for first in X os; do
  new_project "rename-$first"; d="$LAST_PROJECT"
  db="$d/.pistack/tmp/db/locks.db"
  rm -f "$MCONF"
  was="$HOST"
  if [[ "$first" == X ]]; then name_host X; was=X; fi
  named "$d" -- acquire --resource db --pid "$$"
  tok="$OUT"
  [[ "$(dbq "$db" "SELECT host FROM locks;")" == "$was" ]] || fail "rename ($first): host of the row"
  name_host Y
  for target in "--resource db" "--project"; do
    # shellcheck disable=SC2086
    named "$d" -- acquire $target --pid "$$"
    [[ "$CODE" -eq 124 && "$ERR" == *"held by db $was"* ]] || fail "rename ($first) $target: code=$CODE err=$ERR"
  done
  [[ "$(dbq "$db" "SELECT token FROM locks;")" == "$tok" ]] || fail "rename ($first): the row changed"
  named "$d" -- heartbeat --token "$tok"
  [[ "$CODE" -eq 0 ]] || fail "rename ($first): heartbeat exited $CODE"
  named "$d" -- release --token "$tok"
  [[ "$CODE" -eq 0 && "$(row_count "$db")" == 0 ]] || fail "rename ($first): release"
done

# 旧名の行: pid が死んでいても、heartbeat が TTL 内なら保持中、過ぎれば失効
new_project old-name; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
rm -f "$MCONF"; name_host X; name_host Y
named "$d" -- acquire --resource init --pid "$$"
named "$d" -- release --token "$OUT"
sh -c 'exit 0' &
dead=$!
wait "$dead"
dbq "$db" "INSERT INTO locks (host, resource, token, owner, pid, started_at, heartbeat_at) VALUES ('X','db','$other_tok_db','o','$dead',1,$(date +%s));"
named "$d" -- acquire --resource db --pid "$$"
[[ "$CODE" -eq 124 ]] || fail "old name, dead pid, fresh heartbeat: code=$CODE"
dbq "$db" "UPDATE locks SET heartbeat_at=1;"
named "$d" -- acquire --resource db --pid "$$"
[[ "$CODE" -eq 0 && "$(dbq "$db" "SELECT host FROM locks;")" == Y ]] || fail "old name, expired: code=$CODE err=$ERR"

# 待っているあいだに名前が変わっても、新しい名前の行を見る
new_project wait-rename; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
rm -f "$MCONF"; name_host X
named "$d" -- acquire --resource db --pid "$$"
tok="$OUT"
( cd "$d" && ICHY_SETUP_CONFIG="$MCONF" ICHY_TEST_LOCK_TIMEOUT=60 "$BASH_BIN" "$RL" acquire --resource db --pid "$$" >"$d/waited" 2>"$d/waited.err" ) &
waiter=$!
sleep 1
name_host Y
# 前の行を Y の行に1回で替える。旧名を見なくても、Y を見ていなければここで取得してしまう
dbq "$db" ".timeout 5000" "UPDATE locks SET host='Y';"
sleep 2
[[ ! -s "$d/waited" ]] || fail "the waiter ignored the row of the new name"
named "$d" -- release --token "$tok"
wait "$waiter" || fail "the waiter should acquire after the release: $(cat "$d/waited.err")"
[[ "$(dbq "$db" "SELECT host FROM locks;")" == Y ]] || fail "the waiter should write the new name"

# ハーネスは表示だけに使い、競合の判定には使わない
new_project harness; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
rm -f "$MCONF"; name_host dev-pc
named "$d" ICHY_SETUP_HOST=claude CURSOR_SESSION_ID=o1 -- acquire --resource db --pid "$$"
named "$d" ICHY_SETUP_HOST=pi -- acquire --resource db --pid "$$"
[[ "$CODE" -eq 124 && "$ERR" == *"held by db dev-pc/claude:o1 $$"* ]] || fail "another harness: code=$CODE err=$ERR"
dbq "$db" "UPDATE locks SET harness=NULL;"
named "$d" ICHY_SETUP_HOST=pi -- acquire --resource db --pid "$$"
[[ "$CODE" -eq 124 && "$ERR" == *"held by db dev-pc:o1 $$"* ]] || fail "no harness: code=$CODE err=$ERR"

# harness 列の無い locks.db: 行を残して列を1つだけ足す。並行しても失敗しない
new_project old-table; d="$LAST_PROJECT"
db="$d/.pistack/tmp/db/locks.db"
mkdir -p "$d/.pistack/tmp/db"
dbq "$db" "CREATE TABLE locks (host TEXT NOT NULL, resource TEXT NOT NULL, token TEXT NOT NULL UNIQUE, owner TEXT NOT NULL, pid TEXT NOT NULL, started_at INTEGER NOT NULL, heartbeat_at INTEGER NOT NULL, PRIMARY KEY (host, resource));
INSERT INTO locks VALUES ('$HOST','keep','$other_tok_db','o','$$',1,1);"
pids=()
for i in 1 2 3 4 5 6; do
  ( cd "$d" && "$BASH_BIN" "$RL" acquire --resource "r$i" --pid "$$" >/dev/null 2>"$d/par$i" ) &
  pids+=("$!")
done
for i in 1 2 3 4 5 6; do
  wait "${pids[$((i - 1))]}" || fail "parallel column add $i: $(cat "$d/par$i")"
done
[[ "$(row_count "$db")" == 7 ]] || fail "rows after the column was added: $(row_count "$db")"
[[ "$(dbq "$db" "SELECT token FROM locks WHERE resource='keep' AND harness IS NULL;")" == "$other_tok_db" ]] || fail "the old row changed"
[[ "$(dbq "$db" "SELECT count(*) FROM pragma_table_info('locks') WHERE name='harness';")" == 1 ]] || fail "one harness column"

echo "test-resource-lock: OK"
