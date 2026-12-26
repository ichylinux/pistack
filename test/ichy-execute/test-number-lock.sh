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

# 待ちが延びる回帰は、実時間ではなく、ロックが sleep に渡した秒数で見つける。実時間は
# マシンの負荷でも延びる。PATH の先頭の sleep が、呼んだプロセス、秒数、そのときの
# ロックの持ち主を1行ずつ記録する。held は生きている他のプロセス、self は呼んだ
# プロセス自身、free は持ち主がいないか死んでいることを表す。
REAL_SLEEP="$(command -v sleep)"
WAIT_BIN="$tmpd/bin"
mkdir -p "$WAIT_BIN"
cat >"$WAIT_BIN/sleep" <<'EOF'
#!/bin/sh
pid=""
if [ -f "$WAIT_LOCK/meta" ]; then
  while IFS= read -r line; do
    case "$line" in pid=*) pid="${line#pid=}" ;; esac
  done <"$WAIT_LOCK/meta"
fi 2>/dev/null
if [ -z "$pid" ]; then
  state=free
elif [ "$pid" = "$PPID" ]; then
  state=self
elif kill -0 "$pid" 2>/dev/null; then
  state=held
else
  state=free
fi
"$REAL_SLEEP" "$@" || exit
printf '%s %s %s\n' "$PPID" "$1" "$state" >>"$WAIT_LOG"
# WAIT_RELEASE_AT 回目の待ちの終わりに、持ち主の代わりにロックを解放する。
if [ -n "${WAIT_RELEASE_AT:-}" ] && [ $(wc -l <"$WAIT_LOG") -eq "$WAIT_RELEASE_AT" ]; then
  rm -f "$WAIT_LOCK/meta"
  rmdir "$WAIT_LOCK"
fi
EOF
chmod 700 "$WAIT_BIN/sleep"

# 1回の待ちの上限。sleep 0.05 を受け付けないホストでは claim.sh は1秒ずつ待つ。
# 1秒の待ちは、期限の1秒が過ぎていれば始めないので、時間切れのケースは0回でも正しい。
POLL_MS=50
TIMEOUT_MIN_MS=1
if ! sleep 0.05 2>/dev/null; then
  POLL_MS=1000
  TIMEOUT_MIN_MS=0
fi
# 並列のとき、持ち主のいないロックを1プロセスが待ってよい合計。正しいロックでも、待ちの
# 始まりが解放の直後に何度か当たるので、待ち20回分とする。50ms の待ちでは1秒になり、
# meta の無いロックの残り（2秒）と、奪取の作業用ディレクトリの残り（10秒）を見つける。
# 1秒の待ちでは20秒になり、この2つは見つけられない。
MAX_FREE_MS=$((POLL_MS * 20))
# 並列のケースの時間切れ。負荷で採番が遅れても切れない長さにする。延びの検出には使わない。
PARALLEL_TIMEOUT=120

# 記録用の sleep を使ってコマンドを実行する。
with_waits() { # <log> <lock dir> <command...>
  local log="$1" lock="$2"
  shift 2
  env PATH="$WAIT_BIN:$PATH" REAL_SLEEP="$REAL_SLEEP" WAIT_LOG="$log" WAIT_LOCK="$lock" "$@"
}

# 記録した待ちを確かめる。どのケースでも、1回の待ちは POLL_MS 以下で、ロックを持った
# プロセスは待たない。min と max は1プロセスの待ちの合計（ミリ秒）で、state が free
# なら持ち主のいないロックを待った分だけを数える。
check_waits() { # <label> <log> <all|free> <min ms> <max ms>
  local label="$1" log="$2" msg
  [[ -f "$log" ]] || : >"$log"
  msg="$(awk -v poll="$POLL_MS" -v state="$3" -v min="$4" -v max="$5" '
    {
      ms = int($2 * 1000 + 0.5)
      if (ms > poll) { print "one wait took " ms "ms (limit " poll "ms)"; bad = 1; exit }
      if ($3 == "self") { print "a process waited while it held the lock"; bad = 1; exit }
      if (state == "all" || $3 == state) {
        sum[$1] += ms
        if (sum[$1] > top) top = sum[$1]
      }
    }
    END {
      if (bad) exit
      if (top + 0 < min) print "waited " top + 0 "ms (at least " min "ms)"
      if (top + 0 > max) print "waited " top + 0 "ms (limit " max "ms)"
    }
  ' "$log")"
  [[ -z "$msg" ]] || fail "$label: $msg"
}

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
    with_waits "$tmpd/par.waits" "$d/.pistack/tmp/locks/num-par.lock" \
      env ICHY_NUMBER_LOCK_TIMEOUT="$PARALLEL_TIMEOUT" bash "$NS" Par >"$tmpd/o.$i" 2>"$tmpd/e.$i"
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
check_waits "parallel spec" "$tmpd/par.waits" free 0 "$MAX_FREE_MS"

# --- SPEC / REVIEW / ASK を同時に 1 つずつ ---
d="$tmpd/mix"
mkdir -p "$d/.pistack/sessions"
chmod 700 "$d/.pistack" "$d/.pistack/sessions"
(
  set +e
  cd "$d"
  with_waits "$tmpd/mix.waits" "$d/.pistack/tmp/locks/num-mix.lock" \
    env ICHY_NUMBER_LOCK_TIMEOUT="$PARALLEL_TIMEOUT" bash "$NS" Mix >"$tmpd/mix-s.out" 2>"$tmpd/mix-s.err"
  echo $? >"$tmpd/mix-s.code"
) &
sp=$!
(
  set +e
  cd "$d"
  with_waits "$tmpd/mix.waits" "$d/.pistack/tmp/locks/num-mix.lock" \
    env ICHY_NUMBER_LOCK_TIMEOUT="$PARALLEL_TIMEOUT" bash "$NR" Mix >"$tmpd/mix-r.out" 2>"$tmpd/mix-r.err"
  echo $? >"$tmpd/mix-r.code"
) &
rp=$!
(
  set +e
  cd "$d"
  with_waits "$tmpd/mix.waits" "$d/.pistack/tmp/locks/num-mix.lock" \
    env ICHY_NUMBER_LOCK_TIMEOUT="$PARALLEL_TIMEOUT" bash "$NA" Mix >"$tmpd/mix-a.out" 2>"$tmpd/mix-a.err"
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
check_waits "mixed" "$tmpd/mix.waits" free 0 "$MAX_FREE_MS"

# --- 生きているロックはタイムアウト。ファイルは作らない ---
d="$tmpd/held"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/tmp/locks/num-held.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/tmp/locks/num-held.lock/meta"
set +e
(
  cd "$d"
  with_waits "$tmpd/held.waits" "$d/.pistack/tmp/locks/num-held.lock" \
    env ICHY_NUMBER_LOCK_TIMEOUT=1 bash "$NS" Held >"$tmpd/held.out" 2>"$tmpd/held.err"
  echo $? >"$tmpd/held.code"
)
set -e
[[ "$(cat "$tmpd/held.code")" != "0" ]] || fail "a live lock should time out"
grep -q 'lock timed out' "$tmpd/held.err" || fail "timeout stderr (got $(cat "$tmpd/held.err"))"
[[ -z "$(find "$d/.pistack/sessions" -name '*.md' -print)" ]] || fail "timeout created a session file"
check_waits "live lock with timeout 1" "$tmpd/held.waits" all "$TIMEOUT_MIN_MS" 1000

# --- 解放されたロックは、次の1回を待たずに取る ---
d="$tmpd/freed"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/tmp/locks/num-freed.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/.pistack/tmp/locks/num-freed.lock/meta"
out="$(cd "$d" && with_waits "$tmpd/freed.waits" "$d/.pistack/tmp/locks/num-freed.lock" \
  env WAIT_RELEASE_AT=3 ICHY_NUMBER_LOCK_TIMEOUT="$PARALLEL_TIMEOUT" bash "$NS" Freed)"
[[ -f "$out" ]] || fail "a released lock should create a spec"
check_waits "released lock" "$tmpd/freed.waits" all $((POLL_MS * 3)) $((POLL_MS * 3))

# --- 同じホストで死んだロックは奪う ---
d="$tmpd/stale"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/tmp/locks/num-stale.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
dead="$(dead_pid)"
printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/.pistack/tmp/locks/num-stale.lock/meta"
out="$(cd "$d" && with_waits "$tmpd/stale.waits" "$d/.pistack/tmp/locks/num-stale.lock" bash "$NS" Stale)"
[[ -f "$out" ]] || fail "stale lock should still create a spec"
[[ ! -d "$d/.pistack/tmp/locks/num-stale.lock" ]] || fail "numbering should release its lock"
check_waits "stale lock" "$tmpd/stale.waits" all 0 0

# --- 別ホストの死んだロックは奪わない ---
d="$tmpd/other"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/tmp/locks/num-other.lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
dead="$(dead_pid)"
printf 'pid=%s\nhost=%s\n' "$dead" "other-host" >"$d/.pistack/tmp/locks/num-other.lock/meta"
set +e
(
  cd "$d"
  with_waits "$tmpd/other.waits" "$d/.pistack/tmp/locks/num-other.lock" \
    env ICHY_NUMBER_LOCK_TIMEOUT=1 bash "$NS" Other >"$tmpd/other.out" 2>"$tmpd/other.err"
  echo $? >"$tmpd/other.code"
)
set -e
[[ "$(cat "$tmpd/other.code")" != "0" ]] || fail "a foreign lock should time out"
grep -q 'lock timed out' "$tmpd/other.err" || fail "foreign lock stderr (got $(cat "$tmpd/other.err"))"
[[ -z "$(find "$d/.pistack/sessions" -name '*.md' -print)" ]] || fail "foreign lock created a session file"
[[ -d "$d/.pistack/tmp/locks/num-other.lock" ]] || fail "foreign lock should remain"
check_waits "foreign lock with timeout 1" "$tmpd/other.waits" all "$TIMEOUT_MIN_MS" 1000

# 不正な待ち時間は既定の 10 秒に落ち、ファイルは作られる。
for bad in 0 abc; do
  d="$tmpd/badtimeout-$bad"
  mkdir -p "$d/.pistack/sessions"
  chmod 700 "$d/.pistack" "$d/.pistack/sessions"
  set +e
  (
    cd "$d"
    with_waits "$d/waits" "$d/.pistack/tmp/locks/num-bad-$bad.lock" \
      env ICHY_NUMBER_LOCK_TIMEOUT="$bad" bash "$NS" "Bad $bad" >"$d/out" 2>"$d/err"
    echo $? >"$d/code"
  )
  set -e
  [[ "$(cat "$d/code")" == "0" ]] || fail "timeout $bad should still create a file ($(cat "$d/err"))"
  [[ -f "$(cat "$d/out")" ]] || fail "timeout $bad did not print a spec path"
  grep -q 'using 10' "$d/err" || fail "timeout $bad should warn ($(cat "$d/err"))"
  check_waits "uncontended lock with timeout $bad" "$d/waits" all 0 0
done

# 死んだ採番ロックを 8 プロセスが同時に奪っても NNN は一意。3 回反復し、
# 毎回 新しいディレクトリと死んだ meta を作る。奪取の作業用ディレクトリ（.steal）も残さない。
dead="$(dead_pid)"
round=0
while ((round < 3)); do
  d="$tmpd/stalepar-$round"
  mkdir -p "$d/.pistack/sessions" "$d/.pistack/tmp/locks/num-race.lock"
  chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
  printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/.pistack/tmp/locks/num-race.lock/meta"
  i=0
  pids=""
  while ((i < 8)); do
    (
      set +e
      cd "$d"
      with_waits "$tmpd/race.$round.waits" "$d/.pistack/tmp/locks/num-race.lock" \
        env ICHY_NUMBER_LOCK_TIMEOUT="$PARALLEL_TIMEOUT" bash "$NS" Race >"$tmpd/race.$round.$i" 2>"$tmpd/racee.$round.$i"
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
  [[ ! -e "$d/.pistack/tmp/locks/num-race.lock" ]] || fail "stale parallel round $round left the numbering lock"
  [[ ! -e "$d/.pistack/tmp/locks/num-race.lock.steal" ]] || fail "stale parallel round $round left the steal guard"
  check_waits "stale parallel round $round" "$tmpd/race.$round.waits" free 0 "$MAX_FREE_MS"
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

# 奪取の最初の読み取りのあとで meta が消え、判定の直後に新しい持ち主がロックを
# 取っても、その meta を消さない。書きかけで空の meta も同じである。
dead="$(dead_pid)"
for body in full empty; do
  d="$tmpd/vanished-$body"
  mkdir -p "$d/claims/num-van.lock"
  printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$d/claims/num-van.lock/meta"
  set +e
  (
    set -e
    source "$CLAIM"
    lock="$d/claims/num-van.lock"
    claim_mutex_stale() { # 判定のときには meta が無く、直後に新しい meta が現れる
      rm -f "$1/meta"
      claim_mutex_read "$1" || true
      if [[ "$body" == "full" ]]; then
        printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$1/meta"
      else
        : >"$1/meta"
      fi
      return 0
    }
    claim_mutex_steal "$lock"
    [[ -f "$lock/meta" ]]
  )
  code=$?
  set -e
  [[ "$code" -eq 0 ]] || fail "steal deleted a new owner's meta ($body) after the old meta vanished"
done

# 奪取側が pid を読んでから kill -0 するまでに、前の持ち主が解放して終わり、別の
# プロセスがロックを取る。奪取側は新しい持ち主の meta を消さず、同時に採番しない。
# 奪取側の kill を差し替え、guard の中の最初の kill -0 の直前に持ち主を入れ替える。
wait_file() { # <file>
  local n=0
  while [[ ! -e "$1" ]]; do
    n=$((n + 1))
    [[ "$n" -le 1200 ]] || return 1
    "$REAL_SLEEP" 0.05 2>/dev/null || "$REAL_SLEEP" 1
  done
}
d="$tmpd/swap"
lock="$d/.pistack/tmp/locks/num-swap.lock"
mkdir -p "$d/.pistack/sessions" "$lock"
chmod 700 "$d/.pistack" "$d/.pistack/sessions" "$d/.pistack/tmp" "$d/.pistack/tmp/locks"
printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$lock/meta"
export REAL_SLEEP
export -f wait_file
# 新しい持ち主。go を待ってロックを取り、end までロックを持つ。
bash -c '
  set -euo pipefail
  source "$1"
  wait_file "$2/go"
  number_lock_hold "$2/.pistack/sessions" swap new-owner
  cp "$NUMBER_LOCK_PATH/meta" "$2/owner.meta"
  : >"$2/ready"
  wait_file "$2/end"
  number_lock_confirm
' _ "$ROOT/skills/ichy-cleanup/scripts/number-lock.sh" "$d" 2>"$d/owner.err" &
owner=$!
set +e
(
  cd "$d"
  export SWAP_DIR="$d" SWAP_LOCK="$lock"
  kill() {
    if [[ "$1" == "-0" && -d "$SWAP_LOCK.steal" && ! -e "$SWAP_DIR/go" ]]; then
      rm -f "$SWAP_LOCK/meta"
      rmdir "$SWAP_LOCK"
      : >"$SWAP_DIR/go"
      wait_file "$SWAP_DIR/ready"
    fi
    builtin kill "$@"
  }
  export -f kill
  ICHY_NUMBER_LOCK_TIMEOUT=1 bash "$NS" Swap >"$d/out" 2>"$d/err"
)
code=$?
set -e
[[ -e "$d/ready" ]] || fail "the owner was not swapped during the steal ($(cat "$d/err" "$d/owner.err"))"
swap_meta=kept
cmp -s "$d/owner.meta" "$lock/meta" || swap_meta=lost
swap_files="$(find "$d/.pistack/sessions" -name '*.md' -print)"
: >"$d/end"
owner_code=0
wait "$owner" || owner_code=$?
[[ "$swap_meta" == "kept" ]] || fail "steal deleted the meta of the owner that took the lock during the check"
[[ "$code" -ne 0 && -z "$swap_files" ]] || fail "two processes numbered at once (exit $code, files $swap_files)"
grep -q 'lock timed out' "$d/err" || fail "swapped owner: stderr (got $(cat "$d/err"))"
[[ "$owner_code" -eq 0 ]] || fail "the new owner lost its lock ($(cat "$d/owner.err"))"
[[ ! -e "$lock" && ! -e "$lock.steal" ]] || fail "swapped owner left a lock"
(cd "$d" && bash "$NS" Swap >/dev/null)
got="$(nums_of "$d/.pistack/sessions" swap)"
[[ "$got" == "001 " ]] || fail "numbering after the swapped owner (got $got)"

# mkdir 後に meta を書けなかった取得者は、他の持ち主の meta が入ったロックを消さない。
d="$tmpd/foreignmeta"
mkdir -p "$d/claims/num-fm.lock"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/claims/num-fm.lock/meta"
bash -c "source '$CLAIM'; claim_mutex_clear_empty '$d/claims/num-fm.lock'"
[[ -f "$d/claims/num-fm.lock/meta" ]] || fail "clear_empty removed another owner's meta"
mkdir -p "$d/claims/num-empty.lock"
bash -c "source '$CLAIM'; claim_mutex_clear_empty '$d/claims/num-empty.lock'"
[[ ! -e "$d/claims/num-empty.lock" ]] || fail "clear_empty left an empty lock"

# --dir docs/specs のように親が .pistack でないときは <親>/claims/ を使い、<親>/tmp は作らない。
d="$tmpd/docsspecs"
mkdir -p "$d"
out_ds="$(cd "$d" && bash "$NS" "Docs Spec" --dir docs/specs)"
[[ -f "$out_ds" ]] || fail "--dir docs/specs did not create spec"
[[ -d "$d/docs/claims" ]] || fail "--dir docs/specs should create docs/claims"
[[ ! -e "$d/docs/tmp" ]] || fail "--dir docs/specs must not create docs/tmp"
[[ ! -e "$d/.pistack" ]] || fail "--dir docs/specs must not create .pistack"
mkdir -p "$d/docs/claims/num-docs-held.lock"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$d/docs/claims/num-docs-held.lock/meta"
set +e
(cd "$d" && ICHY_NUMBER_LOCK_TIMEOUT=1 bash "$NS" "Docs Held" --dir docs/specs >/dev/null 2>"$d/docs.err")
ec_ds=$?
set -e
[[ "$ec_ds" -ne 0 ]] || fail "--dir docs/specs live lock in docs/claims should time out"
grep -q 'lock timed out' "$d/docs.err" || fail "--dir docs/specs timeout stderr ($(cat "$d/docs.err"))"
[[ ! -e "$d/docs/tmp" ]] || fail "--dir docs/specs timeout must not create docs/tmp"

echo "test-number-lock: OK"
