#!/usr/bin/env bash
# 同じ slug の採番ロック。並列でも NNN は重ならず、タイムアウトではファイルを作らない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
NR="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
NA="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
CLAIM="$ROOT/skills/ichy-cleanup/scripts/claim.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-number-lock: FAIL: $*" >&2
  exit 1
}

# テスト全体の壁時計。待ちが間欠的に伸びる回帰を失敗にする。
SECONDS=0
MAX_SECONDS=15

HOST="$(bash -c "source '$CLAIM'; claim_self_host")"
[[ -n "$HOST" ]] || fail "hostname is empty"

nums_of() { # <dir> <slug>
  local dir="$1" slug="$2" f base n out=""
  local ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  for f in "$dir"/*-"$slug"-*-SPEC.md "$dir"/*-"$slug"-*-REVIEW.md "$dir"/*-"$slug"-*-ASK.md; do
    base="${f##*/}"
    [[ "$base" =~ -([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || fail "bad name $base"
    n="${BASH_REMATCH[1]}"
    out="${out}${n}"$'\n'
  done
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  printf '%s' "$out" | sed '/^$/d' | sort -n | tr '\n' ' '
}

# 使われていない大きい pid を返す。子を起こして殺す方式は wait が子の終了まで
# 戻らないことがあり、終了直後の pid は再利用されて生きていると誤認される。
dead_pid() {
  local p=2147483647
  while kill -0 "$p" 2>/dev/null; do
    p=$((p - 1))
  done
  printf '%s\n' "$p"
}

# --- 8 並列の SPEC ---
d="$tmpd/par"
mkdir -p "$d/.pistack/sessions"
chmod 700 "$d/.pistack" "$d/.pistack/sessions"
i=0
pids=""
while ((i < 8)); do
  (
    set +e
    cd "$d"
    bash "$NS" Par >"$tmpd/o.$i" 2>"$tmpd/e.$i"
    echo $? >"$tmpd/c.$i"
  ) &
  pids="$pids $!"
  i=$((i + 1))
done
for p in $pids; do
  wait "$p" || true
done
i=0
while ((i < 8)); do
  [[ "$(cat "$tmpd/c.$i")" == "0" ]] || fail "parallel spec $i failed: $(cat "$tmpd/e.$i")"
  i=$((i + 1))
done
got="$(nums_of "$d/.pistack/sessions" par)"
[[ "$got" == "001 002 003 004 005 006 007 008 " ]] || fail "parallel numbers (got $got)"

# --- SPEC / REVIEW / ASK を同時に 1 つずつ ---
d="$tmpd/mix"
mkdir -p "$d/.pistack/sessions"
chmod 700 "$d/.pistack" "$d/.pistack/sessions"
(
  set +e
  cd "$d"
  bash "$NS" Mix >"$tmpd/mix-s.out" 2>"$tmpd/mix-s.err"
  echo $? >"$tmpd/mix-s.code"
) &
sp=$!
(
  set +e
  cd "$d"
  bash "$NR" Mix >"$tmpd/mix-r.out" 2>"$tmpd/mix-r.err"
  echo $? >"$tmpd/mix-r.code"
) &
rp=$!
(
  set +e
  cd "$d"
  bash "$NA" Mix >"$tmpd/mix-a.out" 2>"$tmpd/mix-a.err"
  echo $? >"$tmpd/mix-a.code"
) &
ap=$!
wait "$sp" || true
wait "$rp" || true
wait "$ap" || true
[[ "$(cat "$tmpd/mix-s.code")" == "0" ]] || fail "mix spec: $(cat "$tmpd/mix-s.err")"
[[ "$(cat "$tmpd/mix-r.code")" == "0" ]] || fail "mix review: $(cat "$tmpd/mix-r.err")"
[[ "$(cat "$tmpd/mix-a.code")" == "0" ]] || fail "mix ask: $(cat "$tmpd/mix-a.err")"
got="$(nums_of "$d/.pistack/sessions" mix)"
[[ "$got" == "001 002 003 " ]] || fail "mixed numbers (got $got)"

# --- 生きているロックはタイムアウト。ファイルは作らない ---
d="$tmpd/held"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims/num-held.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/claims"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/claims/num-held.lock/meta"
set +e
(
  cd "$d"
  env ICHY_NUMBER_LOCK_TIMEOUT=1 bash "$NS" Held >"$tmpd/held.out" 2>"$tmpd/held.err"
  echo $? >"$tmpd/held.code"
)
set -e
[[ "$(cat "$tmpd/held.code")" != "0" ]] || fail "a live lock should time out"
grep -q 'lock timed out' "$tmpd/held.err" || fail "timeout stderr (got $(cat "$tmpd/held.err"))"
[[ -z "$(find "$d/.pistack/sessions" -name '*.md' -print)" ]] || fail "timeout created a session file"

# --- 同じホストで死んだロックは奪う ---
d="$tmpd/stale"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims/num-stale.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/claims"
dead="$(dead_pid)"
printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/.pistack/claims/num-stale.lock/meta"
out="$(cd "$d" && bash "$NS" Stale)"
[[ -f "$out" ]] || fail "stale lock should still create a spec"
[[ ! -d "$d/.pistack/claims/num-stale.lock" ]] || fail "numbering should release its lock"

# --- 別ホストの死んだロックは奪わない ---
d="$tmpd/other"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims/num-other.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/claims"
dead="$(dead_pid)"
printf 'pid=%s\nhost=%s\n' "$dead" "other-host" >"$d/.pistack/claims/num-other.lock/meta"
set +e
(
  cd "$d"
  env ICHY_NUMBER_LOCK_TIMEOUT=1 bash "$NS" Other >"$tmpd/other.out" 2>"$tmpd/other.err"
  echo $? >"$tmpd/other.code"
)
set -e
[[ "$(cat "$tmpd/other.code")" != "0" ]] || fail "a foreign lock should time out"
grep -q 'lock timed out' "$tmpd/other.err" || fail "foreign lock stderr (got $(cat "$tmpd/other.err"))"
[[ -z "$(find "$d/.pistack/sessions" -name '*.md' -print)" ]] || fail "foreign lock created a session file"
[[ -d "$d/.pistack/claims/num-other.lock" ]] || fail "foreign lock should remain"

# 不正な待ち時間は既定の 10 秒に落ち、ファイルは作られる。
for bad in 0 abc; do
  d="$tmpd/badtimeout-$bad"
  mkdir -p "$d/.pistack/sessions"
  chmod 700 "$d/.pistack" "$d/.pistack/sessions"
  set +e
  (
    cd "$d"
    env ICHY_NUMBER_LOCK_TIMEOUT="$bad" bash "$NS" "Bad $bad" >"$d/out" 2>"$d/err"
    echo $? >"$d/code"
  )
  set -e
  [[ "$(cat "$d/code")" == "0" ]] || fail "timeout $bad should still create a file ($(cat "$d/err"))"
  [[ -f "$(cat "$d/out")" ]] || fail "timeout $bad did not print a spec path"
  grep -q 'using 10' "$d/err" || fail "timeout $bad should warn ($(cat "$d/err"))"
done

# 死んだ採番ロックを 8 プロセスが同時に奪っても NNN は一意。3 回反復し、
# 毎回 新しいディレクトリと死んだ meta を作る。奪取の作業用ディレクトリ（.steal）も残さない。
dead="$(dead_pid)"
round=0
while ((round < 3)); do
  d="$tmpd/stalepar-$round"
  mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims/num-race.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/claims"
  printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/.pistack/claims/num-race.lock/meta"
  i=0
  pids=""
  while ((i < 8)); do
    (
      set +e
      cd "$d"
      env ICHY_NUMBER_LOCK_TIMEOUT=30 bash "$NS" Race >"$tmpd/race.$round.$i" 2>"$tmpd/racee.$round.$i"
      echo $? >"$tmpd/racec.$round.$i"
    ) &
    pids="$pids $!"
    i=$((i + 1))
  done
  for p in $pids; do
    wait "$p" || true
  done
  i=0
  while ((i < 8)); do
    [[ "$(cat "$tmpd/racec.$round.$i")" == "0" ]] || fail "stale parallel round $round proc $i failed: $(cat "$tmpd/racee.$round.$i")"
    i=$((i + 1))
  done
  got="$(nums_of "$d/.pistack/sessions" race)"
  [[ "$got" == "001 002 003 004 005 006 007 008 " ]] || fail "stale parallel round $round numbers (got $got)"
  [[ ! -e "$d/.pistack/claims/num-race.lock" ]] || fail "stale parallel round $round left the numbering lock"
  [[ ! -e "$d/.pistack/claims/num-race.lock.steal" ]] || fail "stale parallel round $round left the steal guard"
  round=$((round + 1))
done
[[ "$round" -eq 3 ]] || fail "stale parallel should run 3 rounds (got $round)"

# 41 文字の日本語タイトルは、採番と claim で同じ 40 文字の slug になる。
d="$tmpd/ja"
mkdir -p "$d/.pistack/sessions"
chmod 700 "$d/.pistack" "$d/.pistack/sessions"
title=""
i=0
while [[ "$i" -lt 41 ]]; do
  title="${title}あ"
  i=$((i + 1))
done
expect="${title%あ}"
set +e
(
  cd "$d"
  env CURSOR_SESSION_ID=ja PI_SESSION_ID="" \
    bash "$SC" acquire --title "$title" >"$d/claim.path" 2>"$d/claim.err"
  echo $? >"$d/claim.code"
)
set -e
[[ "$(cat "$d/claim.code")" == "0" ]] || fail "acquire title failed ($(cat "$d/claim.err"))"
spec_out="$(cd "$d" && bash "$NS" "$title")"
cpath="$(cat "$d/claim.path")"
cslug="${cpath##*/}"
cslug="${cslug%.claim}"
sbase="${spec_out##*/}"
sbase="${sbase#[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-}"
sbase="${sbase%-[0-9][0-9][0-9]-SPEC.md}"
[[ "$cslug" == "$expect" ]] || fail "claim slug is not 40 characters ($cslug)"
[[ "$sbase" == "$expect" ]] || fail "spec slug is not 40 characters ($sbase)"
grep -q "slug: \"${expect}\"" "$spec_out" || fail "spec frontmatter slug differs"

# meta の無いロックを stale と判定した直後に持ち主が meta を書いても、奪取側は
# その meta を消さない（CI で numbering lock lost が出た競合の再現）。
d="$tmpd/latemeta"
mkdir -p "$d/claims/num-late.lock"
set +e
(
  set -e
  source "$CLAIM"
  host="$(claim_self_host)"
  lock="$d/claims/num-late.lock"
  claim_mutex_stale() { # 判定は stale、その直後に生きた持ち主の meta が現れる
    printf 'pid=%s\nhost=%s\n' "$$" "$host" >"$1/meta"
    return 0
  }
  claim_mutex_steal "$lock"
  [[ -f "$lock/meta" ]]
)
code=$?
set -e
[[ "$code" -eq 0 ]] || fail "steal deleted an owner's meta written after the stale check"

# mkdir 後に meta を書けなかった取得者は、他の持ち主の meta が入ったロックを消さない。
d="$tmpd/foreignmeta"
mkdir -p "$d/claims/num-fm.lock"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/claims/num-fm.lock/meta"
bash -c "source '$CLAIM'; claim_mutex_clear_empty '$d/claims/num-fm.lock'"
[[ -f "$d/claims/num-fm.lock/meta" ]] || fail "clear_empty removed another owner's meta"
mkdir -p "$d/claims/num-empty.lock"
bash -c "source '$CLAIM'; claim_mutex_clear_empty '$d/claims/num-empty.lock'"
[[ ! -e "$d/claims/num-empty.lock" ]] || fail "clear_empty left an empty lock"

(( SECONDS < MAX_SECONDS )) || fail "test took ${SECONDS}s (limit ${MAX_SECONDS}s)"

echo "test-number-lock: OK"
