#!/usr/bin/env bash
# 取得、steal、heartbeat、シグナル解放、文書と gitignore。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLAIM_SH="$ROOT/skills/ichy-cleanup/scripts/claim.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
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
need "$ROOT/skills/ichy-mode/SKILL.md" 'このコマンドは claim を取得しない。'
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
need "$ROOT/README.md" 'claims/'
if grep -qF -- 'git 管理外' "$ROOT/README.md"; then
  fail "README must not use the forbidden phrase"
fi
if git -C "$ROOT" check-ignore -q -- .pistack/claims/example.claim; then
  :
else
  fail "a file under .pistack/claims/ should be ignored"
fi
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
[[ "$(stat -c '%a' "$claim")" == "600" ]] || fail "claim mode"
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
d="$tmpd/beat"
mkdir -p "$d"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" acquire --slug alpha >/dev/null
)
claim="$d/.pistack/claims/alpha.claim"
sleep 1
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" heartbeat --slug alpha --child-running 1
)
[[ "$(field "$claim" child_running)" == "1" ]] || fail "heartbeat should mark the child running"
hb1="$(field "$claim" heartbeat_at)"
st="$(field "$claim" started_at)"
[[ "$hb1" -gt "$st" || "$hb1" -eq "$st" ]] || fail "heartbeat moved backwards"
sleep 1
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

run_signal() { # <root> <signal>
  local root="$1" sig="$2"
  # timeout starts the script in the foreground of its own process group, so
  # SIGINT is not ignored the way a shell background job ignores it.
  set +e
  (
    cd "$root" || exit 1
    timeout -s "$sig" 1 env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
      bash "$SC" run --slug alpha -- sleep 30
  )
  set -e
  [[ ! -e "$root/.pistack/claims/alpha.claim" ]] || fail "claim remained after $sig"
}

d="$tmpd/okrun"
mkdir -p "$d"
(
  cd "$d"
  env CURSOR_SESSION_ID=runner PI_SESSION_ID="" \
    bash "$SC" run --slug alpha -- true
)
[[ ! -e "$d/.pistack/claims/alpha.claim" ]] || fail "run left the claim after a successful command"

d="$tmpd/term"
mkdir -p "$d"
run_signal "$d" TERM

d="$tmpd/int"
mkdir -p "$d"
run_signal "$d" INT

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
  mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims/.acquire-mix.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/claims"
  printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/.pistack/claims/.acquire-mix.lock/meta"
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
  [[ ! -e "$d/.pistack/claims/.acquire-mix.lock" ]] || fail "round $round left the acquire lock"
  [[ ! -e "$d/.pistack/claims/.acquire-mix.lock.steal" ]] || fail "round $round left the steal guard"
  round=$((round + 1))
done
[[ "$round" -eq 3 ]] || fail "acquire mix should run 3 rounds (got $round)"

# 生きているプロセスの取得ロックは時間切れ。claim は作られない。
d="$tmpd/lockheld"
mkdir -p "$d/.pistack/claims/.acquire-live.lock"
chmod 700 "$d/.pistack" "$d/.pistack/claims" 2>/dev/null || true
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/claims/.acquire-live.lock/meta"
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
elapsed=$((end - begin))
[[ "$elapsed" -ge 1 && "$elapsed" -le 3 ]] || fail "live acquire lock waited ${elapsed}s"

# 待ちは 50ms。sleep 0.05 が失敗したプロセスは 1 秒で、期限のあとに sleep しない。
run_poll_case() {
  local d="$1" timeout="$2" force="$3" inherit="${4:-}" lock rc begin end
  mkdir -p "$d/.pistack/claims/.acquire-poll.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/claims"
  printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/claims/.acquire-poll.lock/meta"
  lock="$d/.pistack/claims/.acquire-poll.lock"
  begin="$(date +%s)"
  set +e
  (
    set -euo pipefail
    unset CLAIM_MUTEX_POLL || true
    if [[ -n "$inherit" ]]; then
      export CLAIM_MUTEX_POLL="$inherit"
    fi
    FORCE_LONG="$force"
    n05=0
    n1=0
    sleep() {
      if [[ "${1-}" == "0.05" ]]; then
        if [[ "${FORCE_LONG:-}" == "1" ]]; then
          return 1
        fi
        command sleep 0.05 || return $?
        n05=$((n05 + 1))
        return 0
      fi
      if [[ "${1-}" == "1" ]]; then
        n1=$((n1 + 1))
        command sleep 1
        return $?
      fi
      command sleep "$@"
    }
    source "$CLAIM_SH"
    if claim_mutex_acquire "$lock" "$timeout" "claim: lock timed out"; then
      printf '0\n' >"$d/code"
    else
      printf '%s\n' "$?" >"$d/code"
    fi
    printf '%s\n' "$n05" >"$d/n05"
    printf '%s\n' "$n1" >"$d/n1"
  ) >"$d/out" 2>"$d/err"
  rc=$?
  set -e
  end="$(date +%s)"
  printf '%s\n' "$rc" >"$d/ec"
  printf '%s\n' "$((end - begin))" >"$d/wall"
  [[ "$rc" -eq 0 ]] || fail "poll subshell exited $rc ($(cat "$d/err"))"
  [[ -f "$d/code" && -f "$d/n05" && -f "$d/n1" ]] || fail "poll case wrote no counts ($(cat "$d/err"))"
}

short_ok=0
if sleep 0.05 >/dev/null 2>&1; then
  short_ok=1
fi
run_poll_case "$tmpd/poll-short" 1 0
d="$tmpd/poll-short"
[[ "$(cat "$d/code")" != "0" ]] || fail "short poll should time out"
grep -q 'claim: lock timed out' "$d/err" || fail "short poll stderr ($(cat "$d/err"))"
if [[ "$short_ok" -eq 1 ]]; then
  [[ "$(cat "$d/n1")" == "0" ]] || fail "short poll used sleep 1 ($(cat "$d/n1"))"
  [[ "$(cat "$d/n05")" -ge 6 ]] || fail "short poll slept too few times ($(cat "$d/n05"))"
else
  [[ "$(cat "$d/n05")" == "0" ]] || fail "long host counted a short sleep ($(cat "$d/n05"))"
  n1="$(cat "$d/n1")"
  [[ "$n1" -ge 1 && "$n1" -le 3 ]] || fail "long host sleep count $n1"
fi

run_poll_case "$tmpd/poll-long" 1 1
d="$tmpd/poll-long"
[[ "$(cat "$d/code")" != "0" ]] || fail "fallback poll should time out"
grep -q 'claim: lock timed out' "$d/err" || fail "fallback poll stderr ($(cat "$d/err"))"
[[ "$(cat "$d/n05")" == "0" ]] || fail "fallback counted a short sleep ($(cat "$d/n05"))"
n1="$(cat "$d/n1")"
[[ "$n1" -ge 1 && "$n1" -le 2 ]] || fail "fallback sleep count $n1"
wall="$(cat "$d/wall")"
[[ "$wall" -ge 1 && "$wall" -le 4 ]] || fail "fallback poll wall ${wall}s"

# 環境から渡された待ち方は使わない。sleep 0.05 が失敗するなら、0.05 が export されていても sleep 1 で待つ。
run_poll_case "$tmpd/poll-env" 1 1 0.05
d="$tmpd/poll-env"
[[ "$(cat "$d/code")" != "0" ]] || fail "inherited poll should time out"
[[ "$(cat "$d/n05")" == "0" ]] || fail "inherited poll counted a short sleep ($(cat "$d/n05"))"
n1="$(cat "$d/n1")"
[[ "$n1" -ge 1 && "$n1" -le 2 ]] || fail "inherited poll ignored the failed probe (sleep 1 count $n1)"

# 50ms の待ちの期限は実時間で timeout 秒以上、timeout + 0.5 秒未満。
# 秒の端数が 0.9 を過ぎてから待ち始めても早く切れず、端数 0.1 未満から待ち始めても
# 1 秒余計に待たない。fake=1 は sleep 0.05 が使えないホストの代わりで、
# 0.05 を本物の sleep に渡さず成功させる。このケースは short_ok に関係なく走る。
now_ms() {
  local v
  v="$(date +%s%N 2>/dev/null || true)"
  if [[ "$v" =~ ^[0-9]{13,}$ ]]; then
    printf '%s\n' "${v:0:${#v}-6}"
    return 0
  fi
  perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000' 2>/dev/null
}
# sleep 0.05 の代わり。ミリ秒時計で 50ms 経つまで回る。時計が無ければすぐ戻る。
fake_short_sleep() {
  local t e
  t="$(now_ms)" && [[ "$t" =~ ^[0-9]+$ ]] || return 0
  e=$((t + 50))
  while (( t < e )); do
    t="$(now_ms)"
  done
}
run_min_wait_case() { # <dir> <timeout> <frac_lo> <frac_hi> <fake>
  local d="$1" timeout="$2" lo="$3" hi="$4" fake="$5"
  mkdir -p "$d/.pistack/claims/.acquire-min.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/claims"
  printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/claims/.acquire-min.lock/meta"
  set +e
  (
    set -euo pipefail
    unset CLAIM_MUTEX_POLL || true
    FAKE_SHORT="$fake"
    n05=0
    sleep() {
      if [[ "${1-}" == "0.05" ]]; then
        n05=$((n05 + 1))
        if [[ "$FAKE_SHORT" == "1" ]]; then
          fake_short_sleep
          return 0
        fi
      fi
      command sleep "$@"
    }
    source "$CLAIM_SH"
    claim_self_host >/dev/null
    t0=""
    if t0="$(now_ms)" && [[ "$t0" =~ ^[0-9]+$ ]]; then
      while (( t0 % 1000 < lo || t0 % 1000 >= hi )); do
        command sleep 0.01 2>/dev/null || true
        t0="$(now_ms)"
      done
    else
      t0=""
    fi
    if claim_mutex_acquire "$d/.pistack/claims/.acquire-min.lock" "$timeout" "claim: lock timed out"; then
      printf '0\n' >"$d/code"
    else
      printf '%s\n' "$?" >"$d/code"
    fi
    t1=""
    [[ -z "$t0" ]] || t1="$(now_ms)"
    if [[ -n "$t0" ]]; then
      printf '%s\n' "$((t1 - t0))" >"$d/ms"
    fi
    printf '%s\n' "$n05" >"$d/n05"
  ) >"$d/out" 2>"$d/err"
  set -e
  [[ -f "$d/code" && -f "$d/n05" ]] || fail "min wait case wrote nothing ($(cat "$d/err"))"
  [[ "$(cat "$d/code")" != "0" ]] || fail "min wait timeout $timeout should time out"
  [[ "$(cat "$d/n05")" -ge 1 ]] || fail "min wait timeout $timeout did not use the 50ms slice"
  if [[ -f "$d/ms" ]]; then
    [[ "$(cat "$d/ms")" -ge $((timeout * 1000)) ]] ||
      fail "timeout $timeout gave up after $(cat "$d/ms")ms"
    [[ "$(cat "$d/ms")" -lt $((timeout * 1000 + 500)) ]] ||
      fail "timeout $timeout waited $(cat "$d/ms")ms"
  else
    [[ "$(cat "$d/n05")" -ge $((timeout * 20)) ]] ||
      fail "timeout $timeout gave up after $(cat "$d/n05") short sleeps"
  fi
}
run_min_wait_case "$tmpd/min-late" 1 900 1000 0
run_min_wait_case "$tmpd/min-early" 1 0 100 1

# 時計が進まなくても待ちは切れる。環境から渡された EPOCHREALTIME は bash 5 未満では
# 普通の変数で、定数のまま読まれうる。frozen=1 は bash 5 でもその状態を作る
# （unset で特殊変数でなくし、定数を入れる）。どちらも timeout 1 で数秒以内に失敗で戻る。
run_frozen_clock_case() { # <dir> <frozen>
  local d="$1" frozen="$2" begin end
  mkdir -p "$d/.pistack/claims/.acquire-frozen.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/claims"
  printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/claims/.acquire-frozen.lock/meta"
  begin="$(date +%s)"
  set +e
  env EPOCHREALTIME=1765000000.000000 FROZEN="$frozen" CLAIM_SH="$CLAIM_SH" \
    LOCK="$d/.pistack/claims/.acquire-frozen.lock" \
    bash -c '
      set -euo pipefail
      if [[ "$FROZEN" == "1" ]]; then
        unset EPOCHREALTIME
        EPOCHREALTIME=1765000000.000000
        date() {
          if [[ "${1-}" == "+%s%N" ]]; then
            printf "1765000000000000000\n"
            return 0
          fi
          command date "$@"
        }
      fi
      source "$CLAIM_SH"
      claim_mutex_acquire "$LOCK" 1 "claim: lock timed out"
    ' >"$d/out" 2>"$d/err" &
  local pid=$! waited=0
  while kill -0 "$pid" 2>/dev/null && (( waited < 100 )); do
    sleep 0.1 2>/dev/null || sleep 1
    waited=$((waited + 1))
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null
    set -e
    fail "frozen clock ($frozen) did not end the wait"
  fi
  wait "$pid"
  local rc=$?
  set -e
  end="$(date +%s)"
  [[ "$rc" -ne 0 ]] || fail "frozen clock ($frozen) acquire should time out"
  grep -q 'claim: lock timed out' "$d/err" || fail "frozen clock ($frozen) stderr ($(cat "$d/err"))"
  (( end - begin <= 4 )) || fail "frozen clock ($frozen) waited $((end - begin))s"
}
# 2 ケースは並べて走らせ、テスト全体の所要時間を延ばさない。
run_frozen_clock_case "$tmpd/frozen-env" 0 &
frozen_env_pid=$!
run_frozen_clock_case "$tmpd/frozen-var" 1 &
frozen_var_pid=$!
wait "$frozen_env_pid" || exit 1
wait "$frozen_var_pid" || exit 1

echo "test-session-claim: OK"
