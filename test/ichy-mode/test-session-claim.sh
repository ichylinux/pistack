#!/usr/bin/env bash
# 取得、steal、heartbeat、シグナル解放、文書と gitignore。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLAIM_SH="$ROOT/skills/ichy-cleanup/scripts/claim.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
# 実行者のセッションの env を引き継がない。要るものだけをケースごとに渡す
unset CURSOR_SESSION_ID PI_SESSION_ID CLAUDE_CODE_SESSION_ID AI_AGENT PI_CODING_AGENT || true
unset CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_SESSION_ATTENDED CLAUDE_PROJECT_DIR ICHY_MODE_SUBAGENT || true
tmpd="$(mktemp -d)"
SLEEP_PIDS=""

cleanup_tmp() {
  local p
  for p in $SLEEP_PIDS; do
    kill "$p" 2>/dev/null || true
  done
  for p in $SLEEP_PIDS; do
    wait "$p" 2>/dev/null || true
  done
  rm -rf "$tmpd"
}
trap cleanup_tmp EXIT

fail() {
  echo "test-session-claim: FAIL: $*" >&2
  exit 1
}

need() {
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

HOST="$(bash -c "source '$CLAIM_SH'; claim_self_host")"
[[ -n "$HOST" ]] || fail "hostname is empty"

start_sleep() {
  sleep 120 >/dev/null 2>&1 &
  SLEEP_PIDS="$SLEEP_PIDS $!"
  LAST_SLEEP=$!
}

write_claim() { # <root> <slug> <host> <owner> <pid> <hb> <child>
  mkdir -p "$1/.pistack/claims"
  {
    printf 'host=%s\n' "$3"
    printf 'owner=%s\n' "$4"
    printf 'pid=%s\n' "$5"
    printf 'started_at=%s\n' "$6"
    printf 'heartbeat_at=%s\n' "$6"
    printf 'child_running=%s\n' "$7"
  } >"$1/.pistack/claims/$2.claim"
}

field() { # <file> <key>
  sed -n "s/^$2=//p" "$1"
}

# --- AC-010: 文書と gitignore ---
need "$ROOT/skills/ichy-mode/SKILL.md" 'claim は取得しない。'
need "$ROOT/skills/ichy-mode/SKILL.md" '--steal'
need "$ROOT/skills/ichy-mode/SKILL.md" 'ICHY_SESSION_STEAL'
need "$ROOT/skills/ichy-mode/SKILL.md" '1800'
need "$ROOT/skills/ichy-mode/SKILL.md" 'ICHY_CLAIM_TTL_SECONDS'
need "$ROOT/skills/ichy-mode/SKILL.md" 'child_running'
need "$ROOT/skills/ichy-mode/SKILL.md" '.pistack/claims/'
need "$ROOT/skills/ichy-mode/SKILL.md" 'host:owner'
need "$ROOT/skills/ichy-review/SKILL.md" 'このコマンドは claim を取得しない。'
need "$ROOT/skills/ichy-review/SKILL.md" '--steal'
need "$ROOT/skills/ichy-review/SKILL.md" 'ICHY_SESSION_STEAL'
need "$ROOT/skills/ichy-review/SKILL.md" '1800'
need "$ROOT/skills/ichy-review/SKILL.md" 'ICHY_CLAIM_TTL_SECONDS'
need "$ROOT/skills/ichy-review/SKILL.md" 'child_running'
need "$ROOT/skills/ichy-review/SKILL.md" 'このスキルは claim を取得しない。'
need "$ROOT/skills/ichy-cleanup/SKILL.md" 'SKIP [busy]'
need "$ROOT/skills/ichy-cleanup/SKILL.md" '--steal'
need "$ROOT/skills/ichy-cleanup/SKILL.md" 'ICHY_SESSION_STEAL'
need "$ROOT/skills/ichy-cleanup/SKILL.md" '1800'
need "$ROOT/skills/ichy-cleanup/SKILL.md" 'ICHY_CLAIM_TTL_SECONDS'
need "$ROOT/skills/ichy-cleanup/SKILL.md" 'host:owner'
need "$ROOT/docs/layout.md" 'claims/'
if grep -qF -- 'git 管理外' "$ROOT/README.md"; then
  fail "README must not use the forbidden phrase"
fi
if git -C "$ROOT" check-ignore -q -- .pistack/claims/example.claim; then
  fail ".pistack/claims/example.claim must not be ignored"
fi
git -C "$ROOT" check-ignore -q -- .pistack/tmp/locks/example.lock ||
  fail ".pistack/tmp/locks/example.lock should be ignored"
if git -C "$ROOT" check-ignore -q -- .pistack; then
  fail ".pistack must not be ignored"
fi
if git -C "$ROOT" check-ignore -q -- .pistack/sessions/example.md; then
  fail ".pistack/sessions must not be ignored"
fi

# --- AC-011: pid、mode、title の slug ---
d="$tmpd/fresh"
mkdir -p "$d"
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID=pi-1 \
    bash "$SC" acquire --slug alpha >"$d/path" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
[[ "$(cat "$d/code")" == "0" ]] || fail "acquire exit $(cat "$d/code") $(cat "$d/err")"
claim="$d/.pistack/claims/alpha.claim"
[[ -f "$claim" ]] || fail "acquire did not write a claim"
[[ "$(cat "$d/path")" == "$claim" || "$(cat "$d/path")" == "$(cd "$d/.pistack/claims" && pwd)/alpha.claim" ]] ||
  fail "acquire should print the claim path (got $(cat "$d/path"))"
[[ "$(field "$claim" owner)" == "cur-1" ]] || fail "owner should be CURSOR_SESSION_ID"
[[ "$(field "$claim" child_running)" == "0" ]] || fail "new claim should not be marked running"
[[ "$(field "$claim" host)" == "$HOST" ]] || fail "host mismatch"
[[ "$(stat -c '%a' "$d/.pistack")" == "700" ]] || fail ".pistack mode"
[[ "$(stat -c '%a' "$d/.pistack/claims")" == "700" ]] || fail "claims mode"
[[ "$(stat -c '%a' "$d/.pistack/tmp")" == "700" ]] || fail "tmp mode"
[[ "$(stat -c '%a' "$d/.pistack/tmp/locks")" == "700" ]] || fail "tmp/locks mode"
[[ "$(stat -c '%a' "$claim")" == "600" ]] || fail "claim mode"
[[ -z "$(find "$d/.pistack/claims" -mindepth 1 ! -name '*.claim' -print)" ]] ||
  fail "claims/ must contain only *.claim"
[[ -z "$(find "$d/.pistack/tmp/locks" -mindepth 1 -print)" ]] ||
  fail "tmp/locks/ must have no leftover locks or temp files"
pidv="$(field "$claim" pid)"
if [[ -n "$pidv" ]]; then
  kill -0 "$pidv" 2>/dev/null || fail "recorded pid is dead"
  if [[ -r "/proc/$pidv/comm" ]]; then
    comm="$(cat "/proc/$pidv/comm")"
  else
    comm="$(ps -p "$pidv" -o comm= 2>/dev/null || true)"
    comm="${comm##*/}"
    comm="${comm#-}"
  fi
  case "$comm" in
    bash|sh|dash|ash|ksh|zsh|busybox) fail "recorded pid is a shell ($comm)" ;;
  esac
fi

d="$tmpd/title"
mkdir -p "$d"
spec="$(cd "$d" && bash "$NS" 'Foo Bar')"
base="${spec##*/}"
[[ "$base" == *-foo-bar-001-SPEC.md ]] || fail "spec slug (got $base)"
(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID="" \
    bash "$SC" acquire --title 'Foo Bar' >"$d/path"
)
[[ -f "$d/.pistack/claims/foo-bar.claim" ]] || fail "title should use the same slug as new-spec-file"

# --- AC-006: held は busy。steal と環境変数だけが置き換える ---
d="$tmpd/held"
mkdir -p "$d/.pistack/sessions"
cat >"$d/.pistack/sessions/2026-05-01-alpha-001-SPEC.md" <<'EOF'
---
title: "t"
status: draft
---
EOF
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" alpha "$HOST" other-owner "$live" "$now" 0
cp "$d/.pistack/claims/alpha.claim" "$d/before"
marker="$d/ran"
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID="" ICHY_SESSION_STEAL="" \
    bash "$SC" acquire --slug alpha >"$d/out" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
[[ "$(cat "$d/code")" != "0" ]] || fail "acquire of a held claim should fail"
[[ "$(cat "$d/out")" == busy* ]] || fail "acquire failure should print busy (got $(cat "$d/out"))"
cmp -s "$d/before" "$d/.pistack/claims/alpha.claim" || fail "failed acquire changed the claim"
[[ "$(cat "$d/out")" == *"spec-pending"* ]] || fail "busy line should include the open state"
[[ "$(cat "$d/out")" == *"other-owner"* ]] || fail "busy line should include the owner"

set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID="" ICHY_SESSION_STEAL="" \
    bash "$SC" run --slug alpha -- touch "$marker" >"$d/run.out" 2>"$d/run.err"
  echo $? >"$d/run.code"
)
set -e
[[ "$(cat "$d/run.code")" != "0" ]] || fail "run of a held claim should fail"
[[ ! -e "$marker" ]] || fail "run executed the command while the claim was held"
cmp -s "$d/before" "$d/.pistack/claims/alpha.claim" || fail "failed run changed the claim"

(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID="" ICHY_SESSION_STEAL="" \
    bash "$SC" acquire --slug alpha --steal >"$d/steal.path"
)
[[ "$(field "$d/.pistack/claims/alpha.claim" owner)" == "cur-1" ]] || fail "--steal should replace the owner"

write_claim "$d" alpha "$HOST" other-owner "$live" "$now" 0
(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID="" ICHY_SESSION_STEAL=1 \
    bash "$SC" acquire --slug alpha >"$d/env.path"
)
[[ "$(field "$d/.pistack/claims/alpha.claim" owner)" == "cur-1" ]] || fail "ICHY_SESSION_STEAL=1 should replace the owner"

# --- AC-007: heartbeat、release、終了とシグナル ---
# 時計の秒が <epoch 秒> を過ぎるまで待つ。固定の1秒より短く済み、秒が進んだことも確かになる。
wait_past() { # <epoch 秒>
  while [[ "$(date +%s)" -le "$1" ]]; do
    sleep 0.05
  done
}
d="$tmpd/beat"
mkdir -p "$d"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" acquire --slug alpha >/dev/null
)
claim="$d/.pistack/claims/alpha.claim"
wait_past "$(field "$claim" heartbeat_at)"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" heartbeat --slug alpha --child-running 1
)
[[ "$(field "$claim" child_running)" == "1" ]] || fail "heartbeat should mark the child running"
hb1="$(field "$claim" heartbeat_at)"
st="$(field "$claim" started_at)"
[[ "$hb1" -gt "$st" || "$hb1" -eq "$st" ]] || fail "heartbeat moved backwards"
wait_past "$hb1"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" heartbeat --slug alpha --child-running 0
)
[[ "$(field "$claim" child_running)" == "0" ]] || fail "heartbeat should clear the child"
hb2="$(field "$claim" heartbeat_at)"
[[ "$hb2" -ge "$hb1" ]] || fail "second heartbeat is older"
[[ "$hb2" -gt "$hb1" ]] || fail "second heartbeat did not move"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" release --slug alpha
)
[[ ! -e "$claim" ]] || fail "release left the claim"

# run_signal <root> <signal> <exit status> <path prefix> <command>...
# run を動かし、終了コードを確かめ、claim と取得ロックが残らないことを確かめる。
# シグナルは <command> か、<path prefix> に置いた代役が、決まった時点で run に送る。
# timeout は起動する側が SIGINT を無視していても既定に戻す。60 秒は止まらない場合の保険である。
# set -m は run を専用のプロセスグループで動かす。timeout がグループを作らない環境（busybox）でも、
# グループ全体へのシグナルがこのテスト自身に届かない。
run_signal() {
  local root="$1" sig="$2" want="$3" prefix="$4" rc
  shift 4
  mkdir -p "$root"
  set +e
  (
    cd "$root" || exit 1
    set -m
    SIG="$sig" PATH="$prefix$PATH" timeout 60 env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
      bash "$SC" run --slug alpha -- "$@" &
    wait "$!"
  )
  rc=$?
  set -e
  [[ "$rc" -eq "$want" ]] || fail "$root: run should exit $want after $sig (got $rc)"
  [[ ! -e "$root/.pistack/claims/alpha.claim" ]] || fail "$root: claim remained after $sig"
  [[ ! -e "$root/.pistack/tmp/locks/.acquire-alpha.lock" ]] || fail "$root: acquire lock remained after $sig"
}

# claim を置いた直後（取得ロックを持ったまま）にシグナルを送る mv の代役。
sig_mv="$tmpd/sig-mv"
mkdir -p "$sig_mv"
cat >"$sig_mv/mv" <<EOF
#!/bin/sh
"$(command -v mv)" "\$@"
rc=\$?
case "\$*" in
  *.claim) printf '%s\n' "\$PPID" >run-pid; kill -s "\$SIG" "\$PPID" ;;
esac
exit "\$rc"
EOF
# 後始末で claim を消すときに、シグナルを送る rm の代役。
# rm の親は run のサブシェルなので、宛先は mv の代役かコマンドが run-pid に控えた run の pid にする。
# SIG_TO=0 では、rm 自身も含むプロセスグループ全体に送る。
sig_rm="$tmpd/sig-rm"
mkdir -p "$sig_rm"
cat >"$sig_rm/rm" <<EOF
#!/bin/sh
case "\$*" in
  *.claim) : >rm-signaled; kill -s "\$SIG" "\${SIG_TO:-\$(cat run-pid)}" ;;
esac
exec "$(command -v rm)" "\$@"
EOF
chmod +x "$sig_mv/mv" "$sig_rm/rm"
# EXIT trap に入った直後に、自分へシグナルを送る session-claim.sh のコピー。
exit_sc="$tmpd/sig-exit/skills/ichy-mode/scripts/session-claim.sh"
mkdir -p "${exit_sc%/*}"
ln -s "$ROOT/skills/ichy-cleanup" "$tmpd/sig-exit/skills/ichy-cleanup"
awk '
  { print }
  prev == "run_on_exit() {" && $0 == "  local ec=$?" { print "  : >exit-signaled; kill -s \"$SIG\" \"$$\"" }
  { prev = $0 }
' "$SC" >"$exit_sc"
# 後始末のサブシェルがシグナルを無視する前に、グループ全体へシグナルを1回だけ送る session-claim.sh のコピー。
release_sc="$tmpd/sig-release/skills/ichy-mode/scripts/session-claim.sh"
mkdir -p "${release_sc%/*}"
ln -s "$ROOT/skills/ichy-cleanup" "$tmpd/sig-release/skills/ichy-cleanup"
awk '
  { print }
  $0 == "run_release() {" { print "  [[ -e release-signaled ]] || { : >release-signaled; kill -s \"$SIG\" 0; }" }
' "$SC" >"$release_sc"

d="$tmpd/okrun"
mkdir -p "$d"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" run --slug alpha -- true
)
[[ ! -e "$d/.pistack/claims/alpha.claim" ]] || fail "run left the claim after a successful command"

for pair in TERM:143 INT:130; do
  sig="${pair%:*}"
  want="${pair#*:}"
  # コマンドの実行中。sleep 1 は、run が子の pid を控えるまで待つためで、合否には関わらない。
  run_signal "$tmpd/sig-run-$sig" "$sig" "$want" "" \
    sh -c ': >started; sleep 1; kill -s "$SIG" "$PPID"; exec sleep 30'
  [[ -e "$tmpd/sig-run-$sig/started" ]] || fail "$sig: the command did not start"
  # 取得の途中。コマンドは始まらない。
  run_signal "$tmpd/sig-acquire-$sig" "$sig" "$want" "$sig_mv:" sh -c ': >started'
  [[ ! -e "$tmpd/sig-acquire-$sig/started" ]] || fail "$sig: the command ran after a signal during acquire"
  # 後始末の途中で2回目が届く。
  run_signal "$tmpd/sig-twice-$sig" "$sig" "$want" "$sig_rm:$sig_mv:" sh -c ': >started'
  [[ -e "$tmpd/sig-twice-$sig/rm-signaled" ]] || fail "$sig: the second signal was not sent"
  # 2回目がプロセスグループ全体に届く。後始末で起動するコマンドも止まらない。
  SIG_TO=0 run_signal "$tmpd/sig-group-$sig" "$sig" "$want" "$sig_rm:$sig_mv:" sh -c ': >started'
  [[ -e "$tmpd/sig-group-$sig/rm-signaled" ]] || fail "$sig: the group signal was not sent"
  # コマンドが終わったあと、EXIT trap に入った直後。
  SC="$exit_sc" run_signal "$tmpd/sig-exit-$sig" "$sig" "$want" "" sh -c ': >started'
  [[ -e "$tmpd/sig-exit-$sig/started" ]] || fail "$sig: the command did not run before the exit signal"
  [[ -e "$tmpd/sig-exit-$sig/exit-signaled" ]] || fail "$sig: the signal at exit was not sent"
  # コマンドが終わり、claim を消している途中で、初めてのシグナルが run だけ、またはグループ全体に届く。
  run_signal "$tmpd/sig-first-$sig" "$sig" "$want" "$sig_rm:" sh -c 'echo "$PPID" >run-pid'
  [[ -e "$tmpd/sig-first-$sig/rm-signaled" ]] || fail "$sig: the first signal during release was not sent"
  SIG_TO=0 run_signal "$tmpd/sig-first-group-$sig" "$sig" "$want" "$sig_rm:" sh -c ': >started'
  [[ -e "$tmpd/sig-first-group-$sig/rm-signaled" ]] || fail "$sig: the first group signal during release was not sent"
  # 後始末のサブシェルが、シグナルを無視する前に止まる。
  SC="$release_sc" run_signal "$tmpd/sig-release-$sig" "$sig" "$want" "" sh -c ': >started'
  [[ -e "$tmpd/sig-release-$sig/release-signaled" ]] || fail "$sig: the signal before release was not sent"
done

d="$tmpd/failrun"
mkdir -p "$d"
set +e
(
  set +e
  cd "$d" || exit 1
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" run --slug a -- false
  echo $? >"$d/code"
)
set -e
[[ "$(cat "$d/code")" == "1" ]] || fail "run of a failing command should return its status (got $(cat "$d/code"))"
[[ ! -e "$d/.pistack/claims/a.claim" ]] || fail "run left the claim after a failing command"

# 取得に失敗しても、前からある自分の claim は消さない。.claim への mv だけを失敗させる。
fail_mv="$tmpd/fail-mv"
mkdir -p "$fail_mv"
cat >"$fail_mv/mv" <<EOF
#!/bin/sh
case "\$*" in
  *.claim) : >mv-failed; exit 1 ;;
esac
exec "$(command -v mv)" "\$@"
EOF
chmod +x "$fail_mv/mv"
d="$tmpd/ownfail"
mkdir -p "$d"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" acquire --slug alpha >/dev/null
)
claim="$d/.pistack/claims/alpha.claim"
cp "$claim" "$d/before"
set +e
(
  set +e
  cd "$d" || exit 1
  PATH="$fail_mv:$PATH" env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" run --slug alpha -- touch started
  echo $? >"$d/code"
)
set -e
[[ -e "$d/mv-failed" ]] || fail "the claim write did not fail"
[[ "$(cat "$d/code")" != "0" ]] || fail "run should fail when it cannot write the claim"
[[ ! -e "$d/started" ]] || fail "run executed the command without a claim"
cmp -s "$d/before" "$claim" || fail "failed run changed its own earlier claim"

d="$tmpd/badlock"
mkdir -p "$d"
set +e
(
  set +e
  cd "$d" || exit 1
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" ICHY_CLAIM_LOCK_TIMEOUT=0 \
    bash "$SC" acquire --slug alpha >"$d/path" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
[[ "$(cat "$d/code")" == "0" ]] || fail "bad claim lock timeout should fall back (exit $(cat "$d/code") $(cat "$d/err"))"
[[ -f "$(cat "$d/path")" ]] || fail "bad claim lock timeout did not acquire"
grep -q 'using 10' "$d/err" || fail "bad claim lock timeout should warn ($(cat "$d/err"))"

# 取得ロックの奪取を 3 回反復する。死んだロックは奪われ、生きたロックは時間切れでファイルを作らない。
# 奪取の作業用ディレクトリ（.steal）と取得ロックは毎回残らない。
dead=2147483647
while kill -0 "$dead" 2>/dev/null; do
  dead=$((dead - 1))
done
round=0
while ((round < 3)); do
  d="$tmpd/lockmix-$round"
  mkdir -p "$d/.pistack/sessions" "$d/.pistack/tmp/locks/.acquire-mix.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
  printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/.pistack/tmp/locks/.acquire-mix.lock/meta"
  pids=""
  i=0
  while ((i < 8)); do
    (
      set +e
      cd "$d" || exit 1
      env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
        bash "$SC" acquire --slug mix >"$d/o.$i" 2>"$d/e.$i"
      echo $? >"$d/c.$i"
    ) &
    pids="$pids $!"
    i=$((i + 1))
  done
  for p in $pids; do
    wait "$p" || true
  done
  i=0
  while ((i < 8)); do
    [[ "$(cat "$d/c.$i")" == "0" ]] || fail "round $round acquire $i failed on a dead lock ($(cat "$d/e.$i"))"
    i=$((i + 1))
  done
  [[ ! -e "$d/.pistack/tmp/locks/.acquire-mix.lock" ]] || fail "round $round left the acquire lock"
  [[ ! -e "$d/.pistack/tmp/locks/.acquire-mix.lock.steal" ]] || fail "round $round left the steal guard"
  round=$((round + 1))
done
[[ "$round" -eq 3 ]] || fail "acquire mix should run 3 rounds (got $round)"

# 生きているプロセスの取得ロックは時間切れ。claim は作られない。
d="$tmpd/lockheld"
mkdir -p "$d/.pistack/tmp/locks/.acquire-live.lock"
chmod 700 "$d/.pistack" "$d/.pistack/tmp" "$d/.pistack/tmp/locks" 2>/dev/null || true
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/tmp/locks/.acquire-live.lock/meta"
begin="$(date +%s)"
set +e
(
  set +e
  cd "$d" || exit 1
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" ICHY_CLAIM_LOCK_TIMEOUT=1 \
    bash "$SC" acquire --slug live >"$d/out" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
end="$(date +%s)"
[[ "$(cat "$d/code")" != "0" ]] || fail "a live acquire lock should time out"
grep -q 'lock timed out' "$d/err" || fail "live acquire lock stderr ($(cat "$d/err"))"
[[ ! -e "$d/.pistack/claims/live.claim" ]] || fail "live acquire lock created a claim"
# 指定した 1 秒ではなく既定の 10 秒を待っていないこと。正確な期限は下の仮想の時計で確かめる。
elapsed=$((end - begin))
[[ "$elapsed" -ge 1 && "$elapsed" -lt 10 ]] || fail "live acquire lock waited ${elapsed}s"

# 待ちの回数と期限は仮想の時計で確かめる。時計は sleep だけが進めるので、負荷で遅れても
# 回数は変わらない。claim.sh が時刻を読む EPOCHREALTIME（bash 5 以上）と date を差し替える。
# clock=s は、ミリ秒の時計が無いホストの代わりである。
# run_poll_case <dir> <timeout> <start_frac_ms> <short: ok|fail> <clock: ms|s> [inherited poll]
run_poll_case() {
  local d="$1" timeout="$2" frac="$3" short="$4" clock="$5" inherit="${6:-}" lock rc
  mkdir -p "$d/.pistack/tmp/locks/.acquire-poll.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
  lock="$d/.pistack/tmp/locks/.acquire-poll.lock"
  printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$lock/meta"
  set +e
  (
    set -euo pipefail
    unset CLAIM_MUTEX_POLL || true
    if [[ -n "$inherit" ]]; then
      export CLAIM_MUTEX_POLL="$inherit"
    fi
    n05=0
    n1=0
    vms=$((1765000000000 + frac))
    unset EPOCHREALTIME
    set_clock() {
      EPOCHREALTIME=""
      [[ "$clock" == "s" ]] || EPOCHREALTIME="$((vms / 1000)).$(printf '%03d' $((vms % 1000)))000"
    }
    date() {
      case "${1-}" in
        +%s) printf '%s\n' "$((vms / 1000))" ;;
        +%s%N)
          if [[ "$clock" == "s" ]]; then
            printf '%sN\n' "$((vms / 1000))"
          else
            printf '%s000000\n' "$vms"
          fi
          ;;
        *) command date "$@" ;;
      esac
    }
    sleep() {
      case "${1-}" in
        0.05)
          [[ "$short" == "ok" ]] || return 1
          n05=$((n05 + 1))
          vms=$((vms + 50))
          ;;
        1)
          n1=$((n1 + 1))
          vms=$((vms + 1000))
          ;;
        *) echo "unexpected sleep: $*" >&2; exit 1 ;;
      esac
      (( n05 + n1 <= 1000 )) || { echo "the wait does not end" >&2; exit 1; }
      set_clock
    }
    set_clock
    begin="$vms"
    source "$CLAIM_SH"
    if claim_mutex_acquire "$lock" "$timeout" "claim: lock timed out"; then
      printf '0\n' >"$d/code"
    else
      printf '%s\n' "$?" >"$d/code"
    fi
    printf '%s\n' "$n05" >"$d/n05"
    printf '%s\n' "$n1" >"$d/n1"
    printf '%s\n' "$((vms - begin))" >"$d/ms"
  ) >"$d/out" 2>"$d/err"
  rc=$?
  set -e
  [[ "$rc" -eq 0 ]] || fail "$d: poll subshell exited $rc ($(cat "$d/err"))"
  [[ "$(cat "$d/code")" != "0" ]] || fail "$d: poll should time out"
  grep -q 'claim: lock timed out' "$d/err" || fail "$d: poll stderr ($(cat "$d/err"))"
}
expect_poll() { # <dir> <count of sleep 0.05> <count of sleep 1> <waited ms>
  local got
  got="$(cat "$1/n05") $(cat "$1/n1") $(cat "$1/ms")"
  [[ "$got" == "$2 $3 $4" ]] || fail "$1: expected sleeps and wait '$2 $3 $4', got '$got'"
}

# 50ms の待ちは、秒の端数がどこから始まっても、ちょうど timeout 秒で切れる。
for clock in ms s; do
  for frac in 0 50 950; do
    run_poll_case "$tmpd/poll-$clock-$frac" 1 "$frac" ok "$clock"
    expect_poll "$tmpd/poll-$clock-$frac" 20 0 1000
  done
done
# sleep 0.05 が失敗したプロセスは 1 秒で待ち、期限のあとに sleep しない。
run_poll_case "$tmpd/poll-long" 1 0 fail ms
expect_poll "$tmpd/poll-long" 0 1 1000
run_poll_case "$tmpd/poll-long-2" 2 0 fail s
expect_poll "$tmpd/poll-long-2" 0 2 2000
# 環境から渡された待ち方は使わない。sleep 0.05 が失敗するなら、0.05 が export されていても sleep 1 で待つ。
run_poll_case "$tmpd/poll-env" 1 0 fail ms 0.05
expect_poll "$tmpd/poll-env" 0 1 1000

# 本物の時計と sleep でも、秒の端数が 0.9 を過ぎてから待ち始めて timeout 秒より早く切れない。
# 負荷は待ちを延ばすだけなので、実時間では下限だけを見る。
now_ms() {
  local v
  v="$(date +%s%N 2>/dev/null || true)"
  if [[ "$v" =~ ^[0-9]{13,}$ ]]; then
    printf '%s\n' "${v:0:${#v}-6}"
    return 0
  fi
  perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000' 2>/dev/null
}
run_min_wait_case() { # <dir>
  local d="$1" t0 t1
  mkdir -p "$d/.pistack/tmp/locks/.acquire-min.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
  printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/tmp/locks/.acquire-min.lock/meta"
  if ! t0="$(now_ms)" || [[ ! "$t0" =~ ^[0-9]+$ ]]; then
    # ミリ秒の時計が無いホストでは測れない。同じ条件は上の clock=s で確かめている。
    return 0
  fi
  while (( t0 % 1000 < 900 )); do
    sleep 0.01 2>/dev/null || true
    t0="$(now_ms)"
  done
  if (
    source "$CLAIM_SH"
    claim_mutex_acquire "$d/.pistack/tmp/locks/.acquire-min.lock" 1 "claim: lock timed out"
  ) 2>"$d/err"; then
    fail "min wait should time out"
  fi
  t1="$(now_ms)"
  grep -q 'claim: lock timed out' "$d/err" || fail "min wait stderr ($(cat "$d/err"))"
  (( t1 - t0 >= 1000 )) || fail "min wait gave up after $((t1 - t0))ms"
}
run_min_wait_case "$tmpd/min-late"

# 時計が進まなくても待ちは切れる。環境から渡された EPOCHREALTIME は bash 5 未満では
# 普通の変数で、定数のまま読まれうる。frozen=1 は bash 5 でもその状態を作る
# （unset で特殊変数でなくし、定数を入れる）。sleep は回数だけを数えて待たない。
# timeout 1 は 50ms の 20 回分なので、時計が止まっていればちょうど 20 回で切れる。
run_frozen_clock_case() { # <dir> <frozen>
  local d="$1" frozen="$2" rc n
  mkdir -p "$d/.pistack/tmp/locks/.acquire-frozen.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
  printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/tmp/locks/.acquire-frozen.lock/meta"
  set +e
  env EPOCHREALTIME=1765000000.000000 FROZEN="$frozen" CLAIM_SH="$CLAIM_SH" \
    LOCK="$d/.pistack/tmp/locks/.acquire-frozen.lock" COUNT="$d/count" \
    bash -c '
      set -euo pipefail
      if [[ "$FROZEN" == "1" ]]; then
        unset EPOCHREALTIME
        EPOCHREALTIME=1765000000.000000
        date() {
          case "${1-}" in
            +%s) printf "1765000000\n" ;;
            +%s%N) printf "1765000000000000000\n" ;;
            *) command date "$@" ;;
          esac
        }
      fi
      n=0
      sleep() {
        n=$((n + 1))
        printf "%s\n" "$n" >"$COUNT"
        (( n <= 1000 )) || { echo "the wait does not end" >&2; exit 1; }
      }
      source "$CLAIM_SH"
      claim_mutex_acquire "$LOCK" 1 "claim: lock timed out"
    ' >"$d/out" 2>"$d/err"
  rc=$?
  set -e
  [[ "$rc" -ne 0 ]] || fail "frozen clock ($frozen) acquire should time out"
  grep -q 'claim: lock timed out' "$d/err" || fail "frozen clock ($frozen) stderr ($(cat "$d/err"))"
  n="$(cat "$d/count")"
  if [[ "$frozen" == "1" ]]; then
    [[ "$n" -eq 20 ]] || fail "frozen clock slept $n times"
  else
    # 本物の時計が先に期限へ届けば、20 回より少なく終わる。
    [[ "$n" -ge 1 && "$n" -le 20 ]] || fail "clock from the environment slept $n times"
  fi
}
run_frozen_clock_case "$tmpd/frozen-env" 0
run_frozen_clock_case "$tmpd/frozen-var" 1

# mktemp を差し替え、claim_write の一時ファイルが tmp/locks/ に作られ、操作後に残らないことを確かめる。
spy_mktemp="$tmpd/spy-mktemp"
mkdir -p "$spy_mktemp"
cat >"$spy_mktemp/mktemp" <<EOF
#!/bin/sh
out="\$("$(command -v mktemp)" "\$@")" || exit \$?
printf '%s\n' "\$out" >>"$tmpd/mktemp.log"
printf '%s\n' "\$out"
EOF
chmod +x "$spy_mktemp/mktemp"
d="$tmpd/mktemp-check"
mkdir -p "$d"
: >"$tmpd/mktemp.log"
(
  cd "$d"
  PATH="$spy_mktemp:$PATH" env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" acquire --slug alpha >/dev/null
  PATH="$spy_mktemp:$PATH" env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" heartbeat --slug alpha --child-running 1
  [[ -z "$(find "$d/.pistack/claims" -mindepth 1 ! -name '*.claim' -print)" ]] || exit 11
  [[ -z "$(find "$d/.pistack/tmp/locks" -mindepth 1 -print)" ]] || exit 12
  PATH="$spy_mktemp:$PATH" env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" release --slug alpha
  [[ -z "$(find "$d/.pistack/claims" -mindepth 1 -print)" ]] || exit 13
  [[ -z "$(find "$d/.pistack/tmp/locks" -mindepth 1 -print)" ]] || exit 14
) || fail "mktemp check subshell failed ($?)"
[[ -s "$tmpd/mktemp.log" ]] || fail "mktemp spy recorded nothing"
while IFS= read -r recorded; do
  [[ "$recorded" == *"/.pistack/tmp/locks/.claim."* ]] ||
    fail "claim_write temp file was not under .pistack/tmp/locks/: $recorded"
  [[ ! -e "$recorded" ]] || fail "claim_write temp file remained: $recorded"
done <"$tmpd/mktemp.log"

# --- 端末のタイトル用の slug ファイル ---
titles_case() { # <label> <expected file name or ""> <env...>
  local label="$1" want="$2" dir got
  shift 2
  TITLES_N=$((${TITLES_N:-0} + 1))
  dir="$tmpd/titles-$TITLES_N"
  mkdir -p "$dir"
  ( cd "$dir" && env "$@" bash "$SC" acquire --slug alpha >"$dir/out" 2>"$dir/err" ) ||
    fail "titles ($label): acquire failed: $(cat "$dir/err")"
  [[ "$(cat "$dir/out")" == "$(cd "$dir" && pwd)/.pistack/claims/alpha.claim" ]] || fail "titles ($label): stdout $(cat "$dir/out")"
  [[ ! -s "$dir/err" ]] || fail "titles ($label): stderr $(cat "$dir/err")"
  got=""
  [[ ! -d "$dir/.pistack/tmp/titles" ]] || got="$(ls -A "$dir/.pistack/tmp/titles")"
  [[ "$got" == "$want" ]] || fail "titles ($label): files '$got', expected '$want'"
  [[ -z "$want" || "$(cat "$dir/.pistack/tmp/titles/$want")" == "alpha" ]] || fail "titles ($label): content"
}
titles_case "claude only" claude-s1 CLAUDE_CODE_SESSION_ID=s1
titles_case "pi only" pi-p1 PI_SESSION_ID=p1
titles_case "cursor only" cursor-c1 CURSOR_SESSION_ID=c1
titles_case "slash and colon in the id" pi-a_b_c PI_SESSION_ID=a/b:c
titles_case "pi inside claude" pi-p1 CLAUDE_CODE_SESSION_ID=s1 PI_SESSION_ID=p1 AI_AGENT=pi
titles_case "claude inside pi" claude-s1 CLAUDE_CODE_SESSION_ID=s1 PI_SESSION_ID=p1 AI_AGENT=claude-code_2-1-358_agent
titles_case "two ids, no agent" "" CLAUDE_CODE_SESSION_ID=s1 PI_SESSION_ID=p1
titles_case "two ids, unknown agent" "" CLAUDE_CODE_SESSION_ID=s1 PI_SESSION_ID=p1 AI_AGENT=other
titles_case "agent without its own id" "" CLAUDE_CODE_SESSION_ID=s1 AI_AGENT=pi
titles_case "cursor and claude" "" CURSOR_SESSION_ID=c1 CLAUDE_CODE_SESSION_ID=s1 AI_AGENT=claude-code
titles_case "cursor and pi" "" CURSOR_SESSION_ID=c1 PI_SESSION_ID=p1
titles_case "no id" "" AI_AGENT=pi
titles_case "child of ichy-mode" "" PI_SESSION_ID=p1 ICHY_MODE_SUBAGENT=1
titles_case "headless claude" "" CLAUDE_CODE_SESSION_ID=s1 CLAUDE_CODE_ENTRYPOINT=sdk-cli
titles_case "attended claude under sdk" claude-s1 CLAUDE_CODE_SESSION_ID=s1 CLAUDE_CODE_ENTRYPOINT=sdk-cli CLAUDE_CODE_SESSION_ATTENDED=1
titles_case "control character in the id" "" PI_SESSION_ID=$'p\t1'

d="$tmpd/titles-flow"
mkdir -p "$d"
title_file="$d/.pistack/tmp/titles/pi-p1"
claim_as() { # <session id> <args...>
  local id="$1"
  shift
  ( cd "$d" && env PI_SESSION_ID="$id" bash "$SC" "$@" )
}
claim_as p1 acquire --slug alpha >/dev/null
[[ "$(stat -c '%a' "$title_file")" == "600" ]] || fail "title file mode"
[[ "$(stat -c '%a' "$d/.pistack/tmp/titles")" == "700" ]] || fail "titles mode"
claim_as p1 acquire --title "Login review" >/dev/null
[[ "$(cat "$title_file")" == "login-review" ]] || fail "a later acquire should replace the title slug"
claim_as p1 heartbeat --slug alpha --child-running 0
[[ "$(cat "$title_file")" == "alpha" ]] || fail "heartbeat should replace the title slug"
start_sleep
write_claim "$d" held "$HOST" other "$LAST_SLEEP" "$(date +%s)" 0
if claim_as p1 acquire --slug held >/dev/null 2>&1; then fail "a held claim should be busy"; fi
[[ "$(cat "$title_file")" == "alpha" ]] || fail "a busy acquire must not change the title slug"
if claim_as p1 heartbeat --slug held --child-running 0 2>/dev/null; then fail "heartbeat of another owner"; fi
[[ "$(cat "$title_file")" == "alpha" ]] || fail "a failed heartbeat must not change the title slug"
claim_as p1 release --slug alpha
[[ "$(cat "$title_file")" == "alpha" ]] || fail "release must keep the title slug"
[[ "$(claim_as p1 run --slug beta -- cat "$title_file")" == "beta" ]] ||
  fail "run should write the title slug before the command starts"
[[ "$(cat "$title_file")" == "beta" ]] || fail "run must keep the title slug"
[[ "$(ls -A "$d/.pistack/tmp/titles")" == "pi-p1" ]] || fail "titles/ must have no leftover temp file"

# 書けなくても claim は取れ、stderr は1行だけ
titles_blocked() { # <label> <dir>
  ( cd "$2" && PI_SESSION_ID=p1 bash "$SC" acquire --slug alpha >"$2/out" 2>"$2/err" ) || fail "$1: acquire failed"
  [[ "$(cat "$2/out")" == "$(cd "$2" && pwd)/.pistack/claims/alpha.claim" ]] || fail "$1: stdout $(cat "$2/out")"
  [[ "$(wc -l <"$2/err")" -eq 1 ]] || fail "$1: stderr should be one line: $(cat "$2/err")"
}
for kind in symlink file target-dir; do
  d="$tmpd/titles-blocked-$kind"
  mkdir -p "$d/.pistack/tmp" "$d/elsewhere"
  case "$kind" in
    symlink) ln -s "$d/elsewhere" "$d/.pistack/tmp/titles" ;;
    file) : >"$d/.pistack/tmp/titles" ;;
    target-dir) mkdir -p "$d/.pistack/tmp/titles/pi-p1" ;;
  esac
  titles_blocked "titles $kind" "$d"
  [[ -z "$(ls -A "$d/elsewhere")" ]] || fail "titles $kind: wrote through the symlink"
done
[[ "$(ls -A "$d/.pistack/tmp/titles")" == "pi-p1" && -z "$(ls -A "$d/.pistack/tmp/titles/pi-p1")" ]] ||
  fail "a directory at the target must stay empty, without a temp file"
# 置き換え先が symlink なら、リンク先ではなくリンク自体を置き換える
d="$tmpd/titles-link"
mkdir -p "$d/.pistack/tmp/titles"
echo keep >"$d/victim"
ln -s "$d/victim" "$d/.pistack/tmp/titles/pi-p1"
( cd "$d" && PI_SESSION_ID=p1 bash "$SC" acquire --slug alpha >/dev/null ) || fail "acquire over a symlink"
[[ "$(cat "$d/victim")" == "keep" && ! -L "$d/.pistack/tmp/titles/pi-p1" ]] || fail "the symlink target was written"

# --- 保持者の表示: stderr にはハーネスを付け、stdout の busy 行は host:owner のまま ---
d="$tmpd/holder"
mkdir -p "$d"
start_sleep
busy_out() { # <want holder on stderr>
  local rc=0 out
  out="$(cd "$d" && PI_SESSION_ID=me bash "$SC" acquire --slug s 2>"$d/err")" || rc=$?
  [[ "$rc" -ne 0 ]] || fail "a held claim should be busy"
  [[ "$out" == $'busy\nbusy\t-\ts\t-\t'"$HOST:other" ]] || fail "busy stdout changed: $out"
  [[ "$(cat "$d/err")" == "session-claim: s is held by $1" ]] || fail "busy stderr: $(cat "$d/err")"
}
write_claim "$d" s "$HOST" other "$LAST_SLEEP" 1 0
busy_out "$HOST:other"
printf 'harness=claude\n' >>"$d/.pistack/claims/s.claim"
busy_out "$HOST/claude:other"
sed 's/^harness=.*/harness=vim/' "$d/.pistack/claims/s.claim" >"$d/c" && mv "$d/c" "$d/.pistack/claims/s.claim"
busy_out "$HOST:other"

# --- 同じホスト名なら、ハーネスが違っても保持中 ---
mconf="$tmpd/machine.conf"
MODELS="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
name_host() { ICHY_SETUP_CONFIG="$mconf" bash "$MODELS" set --machine-name "$1" >/dev/null 2>&1; }
name_host X
write_claim "$d" s X other "$LAST_SLEEP" 1 0
printf 'harness=pi\n' >>"$d/.pistack/claims/s.claim"
rc=0
( cd "$d" && CURSOR_SESSION_ID=me ICHY_SETUP_HOST=claude ICHY_SETUP_CONFIG="$mconf" bash "$SC" acquire --slug s >/dev/null 2>"$d/err" ) || rc=$?
[[ "$rc" -ne 0 ]] || fail "another harness on the same host must be busy"
grep -qxF 'session-claim: s is held by X/pi:other' "$d/err" || fail "holder of another harness: $(cat "$d/err")"

# --- run の途中で名前を変えても、設定を壊しても、終了時に claim を消す ---
# セッション ID を渡さず、エージェントの pid（ここでは動いている sleep）で自分の claim と分かるようにする。
fake="$tmpd/fake-agent"
mkdir -p "$fake/skills/ichy-mode/scripts" "$fake/skills/ichy-cleanup/scripts"
cp "$SC" "$fake/skills/ichy-mode/scripts/"
cp "$ROOT/skills/ichy-cleanup/scripts/"*.sh "$fake/skills/ichy-cleanup/scripts/"
{ cat "$CLAIM_SH"; printf '\nclaim_agent_pid() { printf "%%s\\n" "%s"; }\n' "$LAST_SLEEP"; } >"$fake/skills/ichy-cleanup/scripts/claim.sh"
for change in rename break; do
  d="$tmpd/run-$change"
  mkdir -p "$d"
  name_host X
  cat >"$d/step" <<EOF
#!/usr/bin/env bash
sed -n 's/^host=//p' .pistack/claims/s.claim >seen
if [[ "$change" == rename ]]; then
  bash "$MODELS" set --machine-name Y 2>/dev/null
else
  printf '[pistack]\n\tmachine-name = a/b\n' >"$mconf"
fi
EOF
  ( cd "$d" && env -u CURSOR_SESSION_ID -u PI_SESSION_ID ICHY_SETUP_CONFIG="$mconf" \
    bash "$fake/skills/ichy-mode/scripts/session-claim.sh" run --slug s -- bash "$d/step" >/dev/null 2>"$d/err" ) ||
    fail "run ($change): $(cat "$d/err")"
  [[ "$(cat "$d/seen")" == X ]] || fail "run ($change) should hold the claim as X"
  [[ ! -e "$d/.pistack/claims/s.claim" ]] || fail "run ($change) left the claim"
done

echo "test-session-claim: OK"
