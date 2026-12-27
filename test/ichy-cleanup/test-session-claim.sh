#!/usr/bin/env bash
# claim の生存判定、pick-resume の busy、cleanup の SKIP をスクリプト経由で見る。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PICK="$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh"
CLEAN="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
CLAIM="$ROOT/skills/ichy-cleanup/scripts/claim.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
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

HOST="$(bash -c "source '$CLAIM'; claim_self_host")"
[[ -n "$HOST" ]] || fail "hostname is empty"

start_sleep() {
  sleep 120 >/dev/null 2>&1 &
  SLEEP_PIDS="$SLEEP_PIDS $!"
  LAST_SLEEP=$!
}

dead_pid() {
  local p
  sleep 30 >/dev/null 2>&1 &
  p=$!
  kill "$p" 2>/dev/null || true
  wait "$p" 2>/dev/null || true
  if kill -0 "$p" 2>/dev/null; then
    fail "pid $p is still alive"
  fi
  printf '%s\n' "$p"
}

write_spec() { # <root> <date> <slug>
  mkdir -p "$1/.pistack/sessions"
  cat >"$1/.pistack/sessions/$2-$3-001-SPEC.md" <<'EOF'
---
title: "t"
status: draft
---
EOF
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

abs_spec() { # <root> <date> <slug>
  local d
  d="$(cd "$1/.pistack/sessions" && pwd)"
  printf '%s/%s-%s-001-SPEC.md\n' "$d" "$2" "$3"
}

run_pick() { # <root> <cursor-id> <ttl>
  local root="$1" sid="$2" ttl="$3"
  set +e
  (
    cd "$root"
    env CURSOR_SESSION_ID="$sid" PI_SESSION_ID="" ICHY_CLAIM_TTL_SECONDS="$ttl" \
      bash "$PICK" >"$root/out" 2>"$root/err"
    echo $? >"$root/code"
  )
  set -e
}

assert_code() {
  local root="$1" want="$2" msg="$3" got
  got="$(cat "$root/code")"
  [[ "$got" == "$want" ]] || fail "$msg (exit $got, stderr $(cat "$root/err"))"
}

assert_out() {
  local root="$1" expect="$2" msg="$3"
  printf '%s\n' "$expect" >"$root/expect"
  if ! cmp -s "$root/expect" "$root/out"; then
    printf 'expected:\n' >&2
    cat -A "$root/expect" >&2
    printf 'got:\n' >&2
    cat -A "$root/out" >&2
    fail "$msg"
  fi
  [[ ! -s "$root/err" ]] || fail "$msg (stderr: $(cat "$root/err"))"
}

# --- AC-001: 生きている他プロセスは busy。pick は claims を作らない ---
d="$tmpd/nocreate"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
before=""
if [[ -e "$d/.pistack/claims" ]]; then
  fail "fixture must not start with claims"
fi
run_pick "$d" picker 1800
assert_code "$d" 0 "open spec without a claim"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'resume\tspec-pending\tonly\t%s' "$path")" "single open spec is resume"
[[ ! -e "$d/.pistack/claims" ]] || fail "pick must not create claims"

d="$tmpd/live"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" only "$HOST" other-owner "$live" "$now" 0
run_pick "$d" picker 1800
assert_code "$d" 0 "live other owner"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tonly\t%s\t%s:other-owner' "$path" "$HOST")" "live pid is busy"

# --- AC-002: 死んだ pid は child_running=1 でも resume ---
d="$tmpd/dead"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
dead="$(dead_pid)"
now="$(date +%s)"
write_claim "$d" only "$HOST" other-owner "$dead" "$now" 1
run_pick "$d" picker 1800
assert_code "$d" 0 "dead pid"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'resume\tspec-pending\tonly\t%s' "$path")" "dead pid is stale even while marked running"

# --- AC-003: 別ホストと空 pid の TTL、境界 ---
ttl=100
try_equal() {
  local root="$1" slug="$2" host="$3" pidv="$4" child="$5" i=0 now hb
  while ((i < 5)); do
    now="$(date +%s)"
    hb=$((now - ttl))
    write_claim "$root" "$slug" "$host" other-owner "$pidv" "$hb" "$child"
    run_pick "$root" picker "$ttl"
    if [[ "$(cat "$root/out")" == busy* ]]; then
      return 0
    fi
    i=$((i + 1))
  done
  printf 'last out:\n' >&2
  cat -A "$root/out" >&2
  fail "age equal to TTL should stay busy ($slug)"
}

d="$tmpd/remote-fresh"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only remote other-owner 1 "$now" 0
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tonly\t%s\tremote:other-owner' "$path")" "fresh remote claim is busy"

d="$tmpd/remote-old"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only remote other-owner 1 "$((now - ttl - 5))" 0
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'resume\tspec-pending\tonly\t%s' "$path")" "expired remote claim with child stopped is resume"

d="$tmpd/remote-child"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only remote other-owner 1 "$((now - ttl - 5))" 1
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tonly\t%s\tremote:other-owner' "$path")" "expired remote claim stays busy while a child runs"

d="$tmpd/empty-fresh"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only "$HOST" other-owner "" "$now" 0
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tonly\t%s\t%s:other-owner' "$path" "$HOST")" "empty pid uses a fresh heartbeat"

d="$tmpd/empty-old"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only "$HOST" other-owner "" "$((now - ttl - 5))" 0
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'resume\tspec-pending\tonly\t%s' "$path")" "empty pid past TTL with child stopped is resume"

d="$tmpd/empty-child"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only "$HOST" other-owner "" "$((now - ttl - 5))" 1
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tonly\t%s\t%s:other-owner' "$path" "$HOST")" "empty pid past TTL stays busy while a child runs"

d="$tmpd/boundary-eq"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
try_equal "$d" only remote 1 0

d="$tmpd/boundary-over"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only remote other-owner 1 "$((now - ttl - 5))" 0
run_pick "$d" picker "$ttl"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'resume\tspec-pending\tonly\t%s' "$path")" "well past TTL is resume"

# --- AC-004: 自分のセッション ID。CURSOR が PI より先 ---
d="$tmpd/own"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
dead="$(dead_pid)"
now="$(date +%s)"
write_claim "$d" only "$HOST" self-1 "$dead" "$now" 1
run_pick "$d" self-1 1800
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'resume\tspec-pending\tonly\t%s' "$path")" "own session id is not busy"

d="$tmpd/cursor-wins"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" only "$HOST" pi-1 "$live" "$now" 0
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=cur-1 PI_SESSION_ID=pi-1 ICHY_CLAIM_TTL_SECONDS=1800 \
    bash "$PICK" >"$d/out" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
assert_code "$d" 0 "cursor id wins over pi id"
path="$(abs_spec "$d" 2026-05-01 only)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tonly\t%s\t%s:pi-1' "$path" "$HOST")" "pi owner is not self when CURSOR_SESSION_ID is set"

# --- AC-005: 全件 busy、一部、未完了ゼロ ---
d="$tmpd/allbusy"
mkdir -p "$d"
write_spec "$d" 2026-01-01 oldslug
write_spec "$d" 2026-03-01 newslug
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" oldslug "$HOST" other-owner "$live" "$now" 0
write_claim "$d" newslug remote bob 1 "$now" 0
run_pick "$d" picker 1800
newp="$(abs_spec "$d" 2026-03-01 newslug)"
oldp="$(abs_spec "$d" 2026-01-01 oldslug)"
assert_out "$d" "$(printf 'busy\nbusy\tspec-pending\tnewslug\t%s\tremote:bob\nbusy\tspec-pending\toldslug\t%s\t%s:other-owner' "$newp" "$oldp" "$HOST")" "all held sessions are busy in newest-first order"

d="$tmpd/partial"
mkdir -p "$d"
write_spec "$d" 2026-01-01 heldslug
write_spec "$d" 2026-03-01 freeslug
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" heldslug "$HOST" other-owner "$live" "$now" 0
run_pick "$d" picker 1800
freep="$(abs_spec "$d" 2026-03-01 freeslug)"
assert_out "$d" "$(printf 'resume\tspec-pending\tfreeslug\t%s' "$freep")" "one free session remains a resume"
[[ "$(cat "$d/out")" != *heldslug* ]] || fail "held slug leaked into resume"

d="$tmpd/none"
mkdir -p "$d/.pistack/claims"
printf 'host=remote\nowner=bob\npid=1\nstarted_at=1\nheartbeat_at=1\nchild_running=0\n' >"$d/.pistack/claims/ghost.claim"
run_pick "$d" picker 1800
assert_out "$d" "no open session" "a claim without an open session is no open session"

# --- AC-009: cleanup は held を消し、claims も消さない ---
write_ok() { # <path>
  cat >"$1" <<'EOF'
---
title: "t"
status: ok
---

## 指摘事項

なし
EOF
}

write_retro() { # <root> <slug> <date>
  mkdir -p "$1/.pistack/retrospecives"
  cat >"$1/.pistack/retrospecives/$3-$2-RETRO.md" <<EOF
---
title: "t"
slug: "$2"
session_date: $3
date: $3
status: draft
---
EOF
}

d="$tmpd/clean"
mkdir -p "$d/.pistack/sessions"
write_ok "$d/.pistack/sessions/2026-04-01-held-001-REVIEW.md"
write_ok "$d/.pistack/sessions/2026-04-01-free-001-REVIEW.md"
write_retro "$d" held 2026-04-01
write_retro "$d" free 2026-04-01
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" held "$HOST" other-owner "$live" "$now" 0
printf 'keep\n' >"$d/.pistack/claims/keep.txt"
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=picker PI_SESSION_ID="" \
    bash "$CLEAN" >"$d/dry.out" 2>"$d/dry.err"
  echo $? >"$d/dry.code"
)
set -e
[[ "$(cat "$d/dry.code")" == "0" ]] || fail "cleanup dry-run exit $(cat "$d/dry.code") $(cat "$d/dry.err")"
dry="$(cat "$d/dry.out")"
[[ "$dry" == *"SKIP [busy]"* ]] || fail "dry-run should say SKIP [busy]"
[[ "$dry" == *"held-001-REVIEW.md"* ]] || fail "dry-run skip should name the held report"
[[ "$dry" == *"$HOST:other-owner"* ]] || fail "dry-run skip should name the owner"
[[ "$dry" == *"DELETE"* ]] || fail "dry-run should still delete the free session"
[[ -f "$d/.pistack/sessions/2026-04-01-held-001-REVIEW.md" ]] || fail "dry-run deleted the held report"
[[ -f "$d/.pistack/sessions/2026-04-01-free-001-REVIEW.md" ]] || fail "dry-run deleted the free report"

set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=picker PI_SESSION_ID="" \
    bash "$CLEAN" --apply >"$d/apply.out" 2>"$d/apply.err"
  echo $? >"$d/apply.code"
)
set -e
[[ "$(cat "$d/apply.code")" == "0" ]] || fail "cleanup apply exit $(cat "$d/apply.code") $(cat "$d/apply.err")"
apply="$(cat "$d/apply.out")"
[[ "$apply" == *"SKIP [busy]"* ]] || fail "apply should say SKIP [busy]"
[[ -f "$d/.pistack/sessions/2026-04-01-held-001-REVIEW.md" ]] || fail "apply deleted the held report"
[[ ! -e "$d/.pistack/sessions/2026-04-01-free-001-REVIEW.md" ]] || fail "apply left the free report"
[[ -f "$d/.pistack/claims/keep.txt" ]] || fail "apply deleted a file under claims"
[[ -f "$d/.pistack/claims/held.claim" ]] || fail "apply deleted the claim file"
[[ -d "$d/.pistack/claims" ]] || fail "apply removed claims"

# 親の claim（同一ホスト・生きた非シェル pid・別 owner）はサブエージェントの cleanup から held。
# 親が release したあと、サブエージェントの cleanup は削除する。
d="$tmpd/parent"
mkdir -p "$d/.pistack/sessions"
write_ok "$d/.pistack/sessions/2026-04-02-mine-001-REVIEW.md"
write_retro "$d" mine 2026-04-02
start_sleep
live="$LAST_SLEEP"
now="$(date +%s)"
write_claim "$d" mine "$HOST" parent-owner "$live" "$now" 0
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=child-owner PI_SESSION_ID="" \
    bash "$CLEAN" --apply >"$d/held.out" 2>"$d/held.err"
  echo $? >"$d/held.code"
)
set -e
[[ "$(cat "$d/held.code")" == "0" ]] || fail "child cleanup exit $(cat "$d/held.code") $(cat "$d/held.err")"
[[ "$(cat "$d/held.out")" == *"SKIP [busy]"* ]] || fail "parent claim should stay busy for the child"
[[ "$(cat "$d/held.out")" == *"$HOST:parent-owner"* ]] || fail "skip should name the parent owner"
[[ -f "$d/.pistack/sessions/2026-04-02-mine-001-REVIEW.md" ]] || fail "child cleanup deleted a held session"
(
  cd "$d"
  env CURSOR_SESSION_ID=parent-owner PI_SESSION_ID="" \
    bash "$SC" release --slug mine
)
[[ ! -e "$d/.pistack/claims/mine.claim" ]] || fail "parent release left the claim"
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=child-owner PI_SESSION_ID="" \
    bash "$CLEAN" --apply >"$d/free.out" 2>"$d/free.err"
  echo $? >"$d/free.code"
)
set -e
[[ "$(cat "$d/free.code")" == "0" ]] || fail "cleanup after release exit $(cat "$d/free.code") $(cat "$d/free.err")"
[[ "$(cat "$d/free.out")" != *"SKIP [busy]"* ]] || fail "released session was still busy"
[[ ! -e "$d/.pistack/sessions/2026-04-02-mine-001-REVIEW.md" ]] || fail "cleanup after release left the report"

# 不正な TTL は既定 1800 で判定する。新しい claim は busy、claim 無しは resume。
d="$tmpd/badttl"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=picker PI_SESSION_ID="" ICHY_CLAIM_TTL_SECONDS=abc \
    bash "$PICK" >"$d/out" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
[[ "$(cat "$d/code")" == "0" ]] || fail "bad ttl should not fail pick (exit $(cat "$d/code") $(cat "$d/err"))"
path="$(abs_spec "$d" 2026-05-01 only)"
printf 'resume\tspec-pending\tonly\t%s\n' "$path" >"$d/expect"
cmp -s "$d/expect" "$d/out" || fail "bad ttl without a claim should still resume ($(cat "$d/out"))"
grep -q 'using 1800' "$d/err" || fail "bad ttl should warn and name 1800 ($(cat "$d/err"))"

d="$tmpd/badttlheld"
mkdir -p "$d"
write_spec "$d" 2026-05-01 only
now="$(date +%s)"
write_claim "$d" only remote bob 1 "$now" 0
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=picker PI_SESSION_ID="" ICHY_CLAIM_TTL_SECONDS=abc \
    bash "$PICK" >"$d/out" 2>"$d/err"
  echo $? >"$d/code"
)
set -e
[[ "$(cat "$d/code")" == "0" ]] || fail "bad ttl held pick exit $(cat "$d/code")"
path="$(abs_spec "$d" 2026-05-01 only)"
printf 'busy\nbusy\tspec-pending\tonly\t%s\tremote:bob\n' "$path" >"$d/expect"
cmp -s "$d/expect" "$d/out" || fail "bad ttl should keep a fresh foreign claim busy ($(cat "$d/out"))"

echo "test-session-claim: OK"
