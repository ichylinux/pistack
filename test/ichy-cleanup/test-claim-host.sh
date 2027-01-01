#!/usr/bin/env bash
# claim.sh のホスト名: models.conf の読み取り、記録の host との関係、claim と採番ロックの判定。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLAIM="$ROOT/skills/ichy-cleanup/scripts/claim.sh"
MODELS="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
RL="$ROOT/skills/ichy-mode/scripts/resource-lock.sh"
RR="$ROOT/skills/ichy-mode/scripts/run-record.sh"
PICK="$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh"
SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
tmpd="$(mktemp -d)"
SLEEP_PID=""
cleanup() {
  if [[ -n "$SLEEP_PID" ]]; then
    kill "$SLEEP_PID" 2>/dev/null || true
    wait "$SLEEP_PID" 2>/dev/null || true
  fi
  chmod -R u+rwx "$tmpd" 2>/dev/null || true
  rm -rf "$tmpd"
}
trap cleanup EXIT

fail() {
  echo "test-claim-host: FAIL: $*" >&2
  exit 1
}

unset CURSOR_SESSION_ID PI_SESSION_ID PI_CODING_AGENT PI_MODEL CLAUDECODE TERM_PROGRAM CURSOR_TRACE_ID \
  CURSOR_AGENT ICHY_SETUP_HOST ICHY_CLAIM_TTL_SECONDS ICHY_SETUP_CONFIG_DIR XDG_CONFIG_HOME \
  CLAUDE_CODE_SESSION_ID ICHY_SESSION_STEAL ICHY_RUN_RECORD SPEC_DIR || true
export HOME="$tmpd/home" ICHY_NUMBER_LOCK_TIMEOUT=1 ICHY_CLAIM_LOCK_TIMEOUT=1 ICHY_TEST_LOCK_TIMEOUT=1
export ICHY_SETUP_CONFIG="$tmpd/models.conf"
mkdir -p "$HOME" "$tmpd/bin"

# OS 名と、外部コマンドの回数を固定する
REAL_CAT="$(command -v cat)"
export CALLS="$tmpd/calls"
: >"$CALLS"
printf '#!/bin/sh\necho hostname >>"$CALLS"\necho os-host\n' >"$tmpd/bin/hostname"
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" != "$ICHY_SETUP_CONFIG" ] || echo config >>"$CALLS"; done\nexec %s "$@"\n' "$REAL_CAT" >"$tmpd/bin/cat"
printf '#!/bin/sh\necho sync >>"$CALLS"\n' >"$tmpd/bin/sync-stub"
chmod +x "$tmpd/bin/"*
export PATH="$tmpd/bin:$PATH" ICHY_CLOUD_MODELS_SYNC="$tmpd/bin/sync-stub"

conf() { # <line>...; the lines of [pistack]
  { printf '[pistack]\n\tversion = 2\n'; [[ $# -eq 0 ]] || printf '\t%s\n' "$@"; } >"$ICHY_SETUP_CONFIG"
}
self_host() { bash -euc 'source "$1"; claim_self_host' _ "$CLAIM" 2>/dev/null; }
field() { sed -n "s/^$2=//p" "$1"; }

sleep 300 >/dev/null 2>&1 &
SLEEP_PID=$!
sh -c 'exit 0' &
DEAD_PID=$!
wait "$DEAD_PID"

# --- AC-008: 書式 ---
expect_name() { # <want: a name, or - for invalid> <label>; the config is on stdin
  local rc=0 got
  cat >"$tmpd/parse.conf"
  got="$(bash -euc 'source "$1"; claim_parse_machine_name "$(cat "$2")" && printf "%s\n" "$CLAIM_PARSED_NAME"' _ "$CLAIM" "$tmpd/parse.conf")" || rc=$?
  if [[ "$1" == - ]]; then
    [[ "$rc" -ne 0 ]] || fail "parse $2 should be invalid (got [$got])"
  else
    [[ "$rc" -eq 0 && "$got" == "$1" ]] || fail "parse $2: want [$1], got [$got] rc=$rc"
  fi
}
printf '[pistack]\n\tmachine-name = dev-pc # note\n' | expect_name dev-pc "hash comment"
printf '[pistack] ; top\n# machine-name = no\n;machine-name = no\nmachine-name=dev-pc;note\n' | expect_name dev-pc "semicolon comment"
printf '[pistack]\r\n\tmachine-name = dev-pc\r\n' | expect_name dev-pc "CRLF"
printf '\357\273\277[pistack]\n\tmachine-name = dev-pc\n' | expect_name dev-pc "BOM"
printf '[PiStack]\n\tMachine-NAME = Dev-PC' | expect_name Dev-PC "case, no last newline"
printf '[pistack] machine-name = x\n' | expect_name x "one line"
printf '[pi]\n\tmachine-name = no\n[pistack "sub"]\n\tmachine-name = no\n[pistack]\n\tversion = 2\n' | expect_name "" "other sections"
printf '[pistack]\n\tversion = 2\n[pi]\n\tmodel = a/b\n[pistack]\n\tmachine-name = x\n' | expect_name x "a repeated section"
printf '[pistack]\n\tmachine-name = "dev-pc"\n' | expect_name - "quotes"
printf '[pistack]\n\tmachine-name\n' | expect_name - "no value"
printf '[pistack]\n\tmachine-name =\n' | expect_name - "empty value"
printf '[pistack]\n\tmachine-name = a\n\tmachine-name = b\n' | expect_name - "two values"
printf '[pistack]\n\tmachine-name = a\n\told-machine-name = b/c\n' | expect_name - "invalid old name"

# --- AC-009: git が無く、ほかの行が壊れていても、設定名で取得する ---
mkdir -p "$tmpd/nogit"
for c in bash sh env cat date mkdir rm mv chmod mktemp dirname stat sleep uname tr sed hostname ps rmdir sort awk grep ls basename; do
  p="$(PATH="$tmpd/bin:$PATH" command -v "$c")" || continue
  ln -sf "$p" "$tmpd/nogit/$c"
done
mkdir -p "$tmpd/p9"
printf '[pistack]\n\tmachine-name = dev-pc\n\t= broken\n[pi\n' >"$ICHY_SETUP_CONFIG"
(cd "$tmpd/p9" && PATH="$tmpd/nogit" bash "$SC" acquire --slug s >/dev/null) || fail "AC-009 acquire"
[[ "$(field "$tmpd/p9/.pistack/claims/s.claim" host)" == dev-pc ]] || fail "AC-009 host"

# --- AC-010: 4つの記録が同じ名前になる ---
records() { # <dir> <want>; the environment decides the config
  local d="$1" want="$2" tok lock
  mkdir -p "$d/.pistack/claims"
  (cd "$d" && bash "$SC" acquire --slug s >/dev/null) || fail "AC-010 acquire ($want)"
  [[ "$(field "$d/.pistack/claims/s.claim" host)" == "$want" ]] || fail "AC-010 claim host ($want)"
  lock="$(bash -euc 'source "$1"; claim_mutex_acquire "$2/num-x.lock" 1 timeout; cat "$2/num-x.lock/meta"; claim_mutex_release' _ "$CLAIM" "$d")"
  [[ "$(sed -n 's/^host=//p' <<<"$lock")" == "$want" ]] || fail "AC-010 lock meta ($want): $lock"
  tok="$(cd "$d" && bash "$RL" acquire --resource r --pid "$$")" || fail "AC-010 resource lock ($want)"
  [[ -n "$tok" && "$(sqlite3 "$d/.pistack/tmp/db/locks.db" 'SELECT host FROM locks;')" == "$want" ]] || fail "AC-010 locks.host ($want)"
  (cd "$d" && bash "$RR" start --step spec --client claude >/dev/null) || fail "AC-010 run-record ($want)"
  [[ "$(sqlite3 "$d/.pistack/tmp/db/stats.db" 'SELECT host FROM runs;')" == "$want" ]] || fail "AC-010 runs.host ($want)"
}
conf 'machine-name = dev-pc'
CLAUDECODE=1 records "$tmpd/p10a" dev-pc
( unset ICHY_SETUP_CONFIG HOME; records "$tmpd/p10b" os-host ) || exit 1
# 環境変数の値は信じない
[[ "$(CLAIM_HOST_STATE=ok CLAIM_HOST_NAME=evil self_host)" == dev-pc ]] || fail "AC-010 cache variables from the environment"

# --- AC-011, AC-012: claim の判定 ---
NOW="$(date +%s)"
classify() { # <host> <pid> <heartbeat> <child>; prints the state
  printf 'host=%s\nowner=other\npid=%s\nstarted_at=1\nheartbeat_at=%s\nchild_running=%s\n' "$1" "$2" "$3" "$4" >"$tmpd/c.claim"
  bash -euc 'source "$1"; claim_classify "$2"; printf "%s\n" "$CLAIM_STATE"' _ "$CLAIM" "$tmpd/c.claim" 2>/dev/null
}
expect_state() { # <want> <label> <classify args...>
  local want="$1" label="$2" got
  shift 2
  got="$(classify "$@")"
  [[ "$got" == "$want" ]] || fail "$label: want $want, got $got"
}
conf 'machine-name = X' 'old-machine-name = O1' 'old-machine-name = O2'
for h in X os-host; do
  expect_state held "AC-011 $h live" "$h" "$SLEEP_PID" 1 0
  expect_state stale "AC-011 $h dead" "$h" "$DEAD_PID" "$NOW" 1
done
for h in O1 O2; do
  expect_state held "AC-012 $h live, old heartbeat" "$h" "$SLEEP_PID" 1 0
  expect_state held "AC-012 $h dead, fresh heartbeat" "$h" "$DEAD_PID" "$NOW" 0
  expect_state stale "AC-012 $h dead, old heartbeat" "$h" "$DEAD_PID" 1 0
  expect_state held "AC-012 $h dead, child running" "$h" "$DEAD_PID" 1 1
done
expect_state stale "another host: a live pid does not count" other "$SLEEP_PID" 1 0
expect_state held "another host: a dead pid does not count" other "$DEAD_PID" "$NOW" 0

# 自分のエージェント pid なら旧名でも own。claim.sh の pid の決め方だけを差し替える
mkdir -p "$tmpd/p12/.pistack/claims"
own() { # <session-claim args...>
  (cd "$tmpd/p12" && bash "$tmpd/fake/skills/ichy-mode/scripts/session-claim.sh" "$@")
}
mkdir -p "$tmpd/fake/skills/ichy-mode/scripts" "$tmpd/fake/skills/ichy-cleanup/scripts"
cp "$SC" "$tmpd/fake/skills/ichy-mode/scripts/"
cp "$ROOT/skills/ichy-cleanup/scripts/"*.sh "$tmpd/fake/skills/ichy-cleanup/scripts/"
{ cat "$CLAIM"; printf '\nclaim_agent_pid() { printf "%%s\\n" "%s"; }\n' "$SLEEP_PID"; } >"$tmpd/fake/skills/ichy-cleanup/scripts/claim.sh"
conf 'machine-name = X'
CLAUDECODE=1 own acquire --slug s >/dev/null || fail "AC-012 acquire"
[[ "$(field "$tmpd/p12/.pistack/claims/s.claim" harness)" == claude ]] || fail "the claim records the harness"
bash "$MODELS" set --machine-name Y >/dev/null 2>&1
own heartbeat --slug s --child-running 0 || fail "AC-012 heartbeat under the old name"
[[ "$(field "$tmpd/p12/.pistack/claims/s.claim" host)" == Y ]] || fail "AC-012 heartbeat writes the new name"
[[ "$(field "$tmpd/p12/.pistack/claims/s.claim" harness)" == claude ]] || fail "an unknown harness keeps the recorded one"
bash "$MODELS" set --machine-name Z >/dev/null 2>&1
own release --slug s || fail "AC-012 release under the old name"
[[ ! -e "$tmpd/p12/.pistack/claims/s.claim" ]] || fail "AC-012 release leaves the claim"

# --- AC-013: 採番ロック ---
conf 'machine-name = X' 'old-machine-name = O1'
number() { # <host> <pid> <old|new>; exit status of new-spec-file.sh over that lock
  local d="$tmpd/p13" lock rc=0
  rm -rf "$d"
  lock="$d/.pistack/tmp/locks/num-t.lock"
  mkdir -p "$d/.pistack/sessions" "$lock"
  printf 'pid=%s\nhost=%s\n' "$2" "$1" >"$lock/meta"
  [[ "$3" == new ]] || touch -t 202001010000 "$lock"
  (cd "$d" && bash "$SPEC" t >/dev/null 2>&1) || rc=$?
  printf '%s\n' "$rc"
}
[[ "$(number X "$DEAD_PID" new)" == 0 ]] || fail "AC-013 own name, dead"
[[ "$(number os-host "$DEAD_PID" new)" == 0 ]] || fail "AC-013 OS name, dead"
[[ "$(number X "$SLEEP_PID" old)" != 0 ]] || fail "AC-013 own name, live"
[[ "$(number O1 "$SLEEP_PID" old)" != 0 ]] || fail "AC-013 old name, live"
[[ "$(number O1 "$DEAD_PID" new)" != 0 ]] || fail "AC-013 old name, dead, young lock"
[[ "$(number O1 "$DEAD_PID" old)" == 0 ]] || fail "AC-013 old name, dead, old lock"
[[ "$(number other "$DEAD_PID" old)" != 0 ]] || fail "AC-013 another host"

# --- AC-017: 設定が使えないとき ---
mk_open() { # <dir> <slug>...
  local d="$1" s
  shift
  mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims"
  for s in "$@"; do
    printf -- '---\ntitle: "%s"\nslug: "%s"\nnumber: 001\ndate: 2026-12-01\nstatus: ready\n---\n' "$s" "$s" \
      >"$d/.pistack/sessions/2026-12-01-$s-001-SPEC.md"
  done
}
for kind in unreadable directory invalid invalid-old; do
  rm -rf "$ICHY_SETUP_CONFIG"
  case "$kind" in
    unreadable) conf 'machine-name = X'; chmod 000 "$ICHY_SETUP_CONFIG" ;;
    directory) mkdir "$ICHY_SETUP_CONFIG" ;;
    invalid) conf 'machine-name = a/b' ;;
    invalid-old) conf 'machine-name = a' 'old-machine-name = b:c' ;;
  esac
  d="$tmpd/p17-$kind"
  mkdir -p "$d"
  for c in "$SC acquire --slug s" "$SC run --slug s -- true" "$SPEC t" "$RL acquire --resource r"; do
    rc=0
    (cd "$d" && bash $c >"$tmpd/out" 2>"$tmpd/err") || rc=$?
    [[ "$rc" -ne 0 ]] || fail "AC-017 $kind: ${c##*/} should fail"
    [[ "$(grep -cF -- "$ICHY_SETUP_CONFIG" "$tmpd/err")" == 1 ]] || fail "AC-017 $kind: ${c##*/} stderr: $(cat "$tmpd/err")"
  done
  [[ -z "$(find "$d" -type f)" && -z "$(find "$d" -name '*.lock')" ]] || fail "AC-017 $kind wrote: $(find "$d")"
  mk_open "$d" s1 s2 s3
  for s in s1 s2 s3; do
    printf 'host=elsewhere\nowner=o\npid=%s\nstarted_at=1\nheartbeat_at=1\nchild_running=0\n' "$SLEEP_PID" >"$d/.pistack/claims/$s.claim"
  done
  out="$(cd "$d" && bash "$PICK" 2>"$tmpd/err")" || fail "AC-017 $kind: pick-resume exit"
  [[ "${out%%$'\n'*}" == busy && "$(grep -c $'^busy\t' <<<"$out")" == 3 ]] || fail "AC-017 $kind: pick-resume: $out"
  [[ "$(wc -l <"$tmpd/err" | tr -d ' ')" == 1 ]] || fail "AC-017 $kind: one warning: $(cat "$tmpd/err")"
  (cd "$d" && bash "$RR" start --step spec --client pi >/dev/null 2>&1) || fail "AC-017 $kind: run-record"
  [[ "$(sqlite3 "$d/.pistack/tmp/db/stats.db" 'SELECT host FROM runs;')" == os-host ]] || fail "AC-017 $kind: runs.host"
done
rm -rf "$ICHY_SETUP_CONFIG"

# --- AC-019: ハーネスの検出 ---
harness_of() { env "$@" bash -euc 'source "$1"; claim_self_harness' _ "$CLAIM"; }
while IFS= read -r vars; do
  # shellcheck disable=SC2086
  want="$(env $vars bash "$MODELS" host)"
  # shellcheck disable=SC2086
  got="$(harness_of $vars)"
  [[ "$got" == "$want" ]] || fail "AC-019 [$vars]: want $want, got [$got]"
done <<'V'
ICHY_SETUP_HOST=pi CLAUDECODE=1
ICHY_SETUP_HOST=cursor CLAUDECODE=1
ICHY_SETUP_HOST=claude PI_MODEL=m
PI_CODING_AGENT=1 CLAUDECODE=1
PI_SESSION_ID=x
PI_MODEL=m CURSOR_AGENT=1
CLAUDECODE=1 CURSOR_TRACE_ID=x
CLAUDECODE=1 TERM_PROGRAM=Cursor
TERM_PROGRAM=Cursor
TERM_PROGRAM=cursor-nightly
CURSOR_TRACE_ID=x
CURSOR_AGENT=1
CURSOR_SESSION_ID=x
V
[[ -z "$(harness_of TERM_PROGRAM=xterm)" ]] || fail "AC-019 nothing detected"
[[ -z "$(harness_of ICHY_SETUP_HOST=vim CLAUDECODE=1)" ]] || fail "AC-019 unknown override"

# --- AC-024: 読み取りの回数。同期もしない ---
d="$tmpd/p24"
mk_open "$d" s1 s2 s3
for s in s1 s2 s3; do
  printf 'host=X\nowner=o\npid=%s\nstarted_at=1\nheartbeat_at=1\nchild_running=0\n' "$DEAD_PID" >"$d/.pistack/claims/$s.claim"
done
count() { grep -cx "$1" "$CALLS" || true; }
conf 'machine-name = X'
: >"$CALLS"
(cd "$d" && bash "$PICK" >/dev/null)
[[ "$(count hostname)" == 1 && "$(count config)" == 1 ]] || fail "AC-024 set: $(sort "$CALLS" | uniq -c)"
rm -f "$ICHY_SETUP_CONFIG"
: >"$CALLS"
(cd "$d" && bash "$PICK" >/dev/null)
[[ "$(count hostname)" == 1 && "$(count config)" == 0 ]] || fail "AC-024 no config: $(sort "$CALLS" | uniq -c)"
# ICHY_SETUP_CONFIG を使うと ichy-models.sh は同期しないので、HOME の設定で確かめる
mkdir -p "$HOME/.config/pistack" "$tmpd/p24b"
printf '[pistack]\n\tversion = 2\n\tmachine-name = X\n' >"$HOME/.config/pistack/models.conf"
: >"$CALLS"
(
  unset ICHY_SETUP_CONFIG
  export ICHY_SETUP_CONFIG_DIR=
  cd "$tmpd/p24b"
  bash "$SC" acquire --slug s >/dev/null
  [[ "$(field .pistack/claims/s.claim host)" == X ]] || fail "AC-024 HOME config"
  bash "$SC" run --slug t -- true
  bash "$RL" release --token "$(bash "$RL" acquire --resource r --pid "$$")"
  bash "$RR" start --step spec --client pi >/dev/null
  cd "$d" && bash "$PICK" >/dev/null
) || exit 1
[[ "$(count sync)" == 0 ]] || fail "AC-024 the readers must not sync"

echo "test-claim-host: OK"
