#!/usr/bin/env bash
# fetch-origin.sh が .pistack/claims/ の変更を未コミットから外し、退避・復元して先端へ合わせる契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/skills/ichy-mode/scripts/fetch-origin.sh"
CLAIM="$ROOT/skills/ichy-cleanup/scripts/claim.sh"

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t
export GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t
export GIT_COMMITTER_EMAIL=t@example.com
unset ICHY_MODE_SUBAGENT ICHY_COMMIT_MODE PI_SESSION_ID CURSOR_SESSION_ID ICHY_CLAIM_LOCK_TIMEOUT || true

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-fetch-origin-claims: FAIL: $*" >&2
  exit 1
}

ident() {
  git -C "$1" config user.email t@example.com
  git -C "$1" config user.name t
}

HOST="$(bash -c "source '$CLAIM'; claim_self_host")"

new_pair() { # <name>
  ORIGIN="$tmpd/$1/origin"
  WORK="$tmpd/$1/work"
  git init -q -b main "$ORIGIN"
  ident "$ORIGIN"
  printf 'base\n' >"$ORIGIN/file.txt"
  mkdir -p "$ORIGIN/.pistack/claims"
  printf 'tmp/\n' >"$ORIGIN/.pistack/.gitignore"
  printf 'a-base\n' >"$ORIGIN/.pistack/claims/a.claim"
  printf 'b-base\n' >"$ORIGIN/.pistack/claims/b.claim"
  printf 'd-base\n' >"$ORIGIN/.pistack/claims/d.claim"
  git -C "$ORIGIN" add file.txt .pistack
  git -C "$ORIGIN" commit -qm base
  git clone -q "$ORIGIN" "$WORK"
  ident "$WORK"
}

run_fetch() { # <work> <mode> [env assignments...]
  local work="$1" mode="$2"
  shift 2
  : >"$tmpd/out"
  : >"$tmpd/err"
  if (cd "$work" && env -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE="$mode" "$@" bash "$SCRIPT" >"$tmpd/out" 2>"$tmpd/err"); then
    run_status=0
  else
    run_status=$?
  fi
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

assert_file() {
  printf '%s\n' "$2" >"$tmpd/expect.txt"
  if ! cmp -s "$1" "$tmpd/expect.txt"; then
    fail "$3 (got [$(cat "$1")])"
  fi
}

has_err() {
  grep -qF -- "$2" "$tmpd/err" || fail "$1: stderr lacks '$2': $(cat "$tmpd/err")"
}

sha() {
  git -C "$1" rev-parse "$2"
}

assert_claim_absent() {
  [[ ! -e "$1/.pistack/claims/$2" ]] || fail "$3: $2 should be absent"
}

assert_claim_content() {
  assert_file "$1/.pistack/claims/$2" "$3" "$4"
}

# --- AC-030: 先端が進み claims/ に5種の変更があっても、3モードで先端に合う ---------

for mode in none resolved pr; do
  label="ac030/$mode"
  new_pair "ac030-$mode"
  printf 'remote\n' >"$ORIGIN/file.txt"
  git -C "$ORIGIN" commit -qam remote
  printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
  rm -f "$WORK/.pistack/claims/b.claim"
  printf 'c-local\n' >"$WORK/.pistack/claims/c.claim"
  printf 'd-local\n' >"$WORK/.pistack/claims/d.claim"
  git -C "$WORK" add .pistack/claims/d.claim
  printf 'f-local\n' >"$WORK/.pistack/claims/f.claim"
  git -C "$WORK" add .pistack/claims/f.claim
  run_fetch "$WORK" "$mode"
  assert_eq "$run_status" "0" "$label: exit"
  assert_file "$tmpd/out" "fetch-origin: fast-forward" "$label: stdout"
  [[ ! -s "$tmpd/err" ]] || fail "$label: stderr should be empty: $(cat "$tmpd/err")"
  assert_claim_content "$WORK" a.claim "a-local" "$label"
  assert_claim_absent "$WORK" b.claim "$label"
  assert_claim_content "$WORK" c.claim "c-local" "$label"
  assert_claim_content "$WORK" d.claim "d-local" "$label"
  assert_claim_content "$WORK" f.claim "f-local" "$label"
  assert_file "$WORK/file.txt" "remote" "$label: file not aligned"
done

# --- AC-031: 先端も変えた claim で手元を残す（3経路、変更・削除・追加） ----------

origin_changes_claims() {
  printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
  printf 'b-origin\n' >"$ORIGIN/.pistack/claims/b.claim"
  printf 'c-origin\n' >"$ORIGIN/.pistack/claims/c.claim"
  git -C "$ORIGIN" add .pistack/claims
  git -C "$ORIGIN" commit -qm origin-claims
}

local_changes_claims() {
  printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
  rm -f "$WORK/.pistack/claims/b.claim"
  printf 'c-local\n' >"$WORK/.pistack/claims/c.claim"
}

for route in ff checkout merge; do
  label="ac031/$route"
  new_pair "ac031-$route"
  case "$route" in
    checkout | merge)
      git -C "$WORK" switch -q -c feature
      printf 'feat\n' >"$WORK/feat.txt"
      git -C "$WORK" add feat.txt
      git -C "$WORK" commit -qm feat
      ;;
  esac
  local_changes_claims
  origin_changes_claims
  mode=none
  expected="fetch-origin: fast-forward"
  if [[ "$route" == "checkout" ]]; then
    expected="fetch-origin: checkout"
  elif [[ "$route" == "merge" ]]; then
    mode=pr
    expected="fetch-origin: merge"
  fi
  run_fetch "$WORK" "$mode"
  assert_eq "$run_status" "0" "$label: exit"
  assert_file "$tmpd/out" "$expected" "$label: stdout"
  has_err "$label" "fetch-origin: kept local .pistack/claims/a.claim (origin changed it)"
  has_err "$label" "fetch-origin: kept local .pistack/claims/b.claim (origin changed it)"
  has_err "$label" "fetch-origin: kept local .pistack/claims/c.claim (origin changed it)"
  assert_claim_content "$WORK" a.claim "a-local" "$label"
  assert_claim_absent "$WORK" b.claim "$label"
  assert_claim_content "$WORK" c.claim "c-local" "$label"
  tip="$(git -C "$ORIGIN" rev-parse main)"
  git -C "$WORK" merge-base --is-ancestor "$tip" HEAD || fail "$label: origin tip is not in HEAD"
done

# --- AC-032: 手元で変えていない claim は先端の内容になり、消えれば消える ---------

new_pair ac032
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
rm -f "$ORIGIN/.pistack/claims/b.claim"
printf 'c-origin\n' >"$ORIGIN/.pistack/claims/c.claim"
git -C "$ORIGIN" add .pistack/claims
git -C "$ORIGIN" commit -qm origin-claims
run_fetch "$WORK" none
assert_eq "$run_status" "0" "ac032: exit"
assert_file "$tmpd/out" "fetch-origin: fast-forward" "ac032: stdout"
[[ ! -s "$tmpd/err" ]] || fail "ac032: stderr should be empty: $(cat "$tmpd/err")"
assert_claim_content "$WORK" a.claim "a-origin" "ac032"
assert_claim_absent "$WORK" b.claim "ac032"
assert_claim_content "$WORK" c.claim "c-origin" "ac032"

# --- AC-033: claim 以外の変更やステージ済みの変更があれば従来どおり止める ---------

new_pair ac033-outside
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" commit -qam origin-a
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
printf 'local\n' >>"$WORK/file.txt"
status_before="$(git -C "$WORK" status --porcelain=v1)"
index_before="$(git -C "$WORK" ls-files -s)"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" none
assert_eq "$run_status" "1" "ac033/outside: exit"
assert_file "$tmpd/err" "fetch-origin: uncommitted changes" "ac033/outside: stderr"
assert_eq "$(git -C "$WORK" status --porcelain=v1)" "$status_before" "ac033/outside: worktree changed"
assert_eq "$(git -C "$WORK" ls-files -s)" "$index_before" "ac033/outside: index changed"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ac033/outside: HEAD moved"
assert_claim_content "$WORK" a.claim "a-local" "ac033/outside"

new_pair ac033-staged
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" commit -qam origin-a
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
printf 'staged\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
status_before="$(git -C "$WORK" status --porcelain=v1)"
index_before="$(git -C "$WORK" ls-files -s)"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" resolved
assert_eq "$run_status" "1" "ac033/staged: exit"
assert_file "$tmpd/err" "fetch-origin: uncommitted changes" "ac033/staged: stderr"
assert_eq "$(git -C "$WORK" status --porcelain=v1)" "$status_before" "ac033/staged: worktree changed"
assert_eq "$(git -C "$WORK" ls-files -s)" "$index_before" "ac033/staged: index changed"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ac033/staged: HEAD moved"
assert_claim_content "$WORK" a.claim "a-local" "ac033/staged"

# --- AC-034: checkout failed / merge conflict / TERM でも claims を戻す ------------

new_pair ac034-checkout-failed
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
mkdir -p "$ORIGIN/.pistack/sessions"
printf 'upstream\n' >"$ORIGIN/.pistack/sessions/new.md"
git -C "$ORIGIN" add .pistack
git -C "$ORIGIN" commit -qm origin
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
mkdir -p "$WORK/.pistack/sessions"
printf 'local-session\n' >"$WORK/.pistack/sessions/new.md"
run_fetch "$WORK" none
assert_eq "$run_status" "1" "ac034/checkout failed: exit"
assert_file "$tmpd/err" "fetch-origin: checkout failed" "ac034/checkout failed: stderr"
assert_claim_content "$WORK" a.claim "a-local" "ac034/checkout failed"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ac034/checkout failed: HEAD moved"
assert_eq "$(sha "$WORK" main)" "$main_before" "ac034/checkout failed: main moved"
assert_eq "$(git -C "$WORK" symbolic-ref --quiet --short HEAD || true)" "feature" "ac034/checkout failed: branch changed"
assert_file "$WORK/.pistack/sessions/new.md" "local-session" "ac034/checkout failed: session changed"

new_pair ac034-merge-conflict
git -C "$WORK" switch -q -c feature
printf 'feature\n' >"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm feature-edit
feature="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
printf 'origin\n' >"$ORIGIN/file.txt"
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" add file.txt .pistack/claims/a.claim
git -C "$ORIGIN" commit -qm origin-edit
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
run_fetch "$WORK" pr
assert_eq "$run_status" "1" "ac034/merge conflict: exit"
assert_file "$tmpd/err" "fetch-origin: merge conflict" "ac034/merge conflict: stderr"
assert_claim_content "$WORK" a.claim "a-local" "ac034/merge conflict"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ac034/merge conflict: HEAD moved"
assert_eq "$(sha "$WORK" main)" "$main_before" "ac034/merge conflict: main moved"
assert_file "$WORK/file.txt" "feature" "ac034/merge conflict: worktree file changed"

new_pair ac034-term
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" commit -qam origin-a
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
wrap="$tmpd/git-wrap-term"
mkdir -p "$wrap"
real_git="$(command -v git)"
cat >"$wrap/git" <<'WRAP'
#!/usr/bin/env bash
if [[ "${FAKE_GIT_KILL:-0}" == "1" && " $* " == *" merge "* && " $* " != *" merge-base "* ]]; then
  : >"$FAKE_GIT_MARKER"
  kill -TERM "$PPID"
  sleep 0.2
  exit 143
fi
exec "$REAL_GIT" "$@"
WRAP
chmod +x "$wrap/git"
marker="$tmpd/term-marker"
run_fetch "$WORK" pr PATH="$wrap:$PATH" REAL_GIT="$real_git" FAKE_GIT_KILL=1 FAKE_GIT_MARKER="$marker"
[[ -f "$marker" ]] || fail "ac034/term: fake git did not intercept merge"
[[ "$run_status" -eq 143 ]] || fail "ac034/term: expected exit 143, got $run_status (stderr: $(cat "$tmpd/err"))"
assert_claim_content "$WORK" a.claim "a-local" "ac034/term"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ac034/term: HEAD moved"
assert_eq "$(sha "$WORK" main)" "$main_before" "ac034/term: main moved"

# --- AC-035: claim の取得ロックが取れなければ claim is busy で止まる --------------

new_pair ac035
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" commit -qam origin-a
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
mkdir -p "$WORK/.pistack/tmp/locks/.acquire-a.lock"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$WORK/.pistack/tmp/locks/.acquire-a.lock/meta"
status_before="$(git -C "$WORK" status --porcelain=v1)"
index_before="$(git -C "$WORK" ls-files -s)"
head_before="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
run_fetch "$WORK" none ICHY_CLAIM_LOCK_TIMEOUT=1
assert_eq "$run_status" "1" "ac035: exit"
assert_file "$tmpd/err" "fetch-origin: claim is busy" "ac035: stderr"
assert_eq "$(git -C "$WORK" status --porcelain=v1)" "$status_before" "ac035: worktree changed"
assert_eq "$(git -C "$WORK" ls-files -s)" "$index_before" "ac035: index changed"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ac035: HEAD moved"
assert_eq "$(sha "$WORK" main)" "$main_before" "ac035: main moved"
assert_claim_content "$WORK" a.claim "a-local" "ac035"
[[ -d "$WORK/.pistack/tmp/locks/.acquire-a.lock" ]] || fail "ac035: live lock was removed"

# --- AC-036: 先端が HEAD の祖先なら claims の作業ツリーと index に触れない ---------

new_pair ac036
printf 'ahead\n' >"$WORK/ahead.txt"
git -C "$WORK" add ahead.txt
git -C "$WORK" commit -qm ahead
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
status_before="$(git -C "$WORK" status --porcelain=v1)"
index_before="$(git -C "$WORK" ls-files -s)"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" none
assert_eq "$run_status" "0" "ac036: exit"
assert_file "$tmpd/out" "fetch-origin: already-aligned" "ac036: stdout"
[[ ! -s "$tmpd/err" ]] || fail "ac036: stderr should be empty: $(cat "$tmpd/err")"
assert_eq "$(git -C "$WORK" status --porcelain=v1)" "$status_before" "ac036: worktree/index changed"
assert_eq "$(git -C "$WORK" ls-files -s)" "$index_before" "ac036: index changed"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ac036: HEAD moved"
assert_claim_content "$WORK" a.claim "a-local" "ac036"

# --- index から外して残した claim は1回だけ退避して手元を残す ----------------

new_pair untracked-in-index
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" commit -qam origin-a
git -C "$WORK" rm -q --cached .pistack/claims/a.claim
printf 'LOCAL\n' >"$WORK/.pistack/claims/a.claim"
run_fetch "$WORK" none
assert_eq "$run_status" "0" "untracked-in-index: exit"
assert_file "$tmpd/out" "fetch-origin: fast-forward" "untracked-in-index: stdout"
assert_claim_content "$WORK" a.claim "LOCAL" "untracked-in-index"
kept_count="$(grep -cF 'fetch-origin: kept local .pistack/claims/a.claim (origin changed it)' "$tmpd/err" || true)"
assert_eq "$kept_count" "1" "untracked-in-index: kept local lines"

# --- 退避の mv の間に TERM を受けても手元の claim が残る ---------------------

new_pair term-during-backup
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" commit -qam origin-a
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
wrap="$tmpd/mv-wrap-term"
mkdir -p "$wrap"
real_mv="$(command -v mv)"
cat >"$wrap/mv" <<'WRAP'
#!/usr/bin/env bash
if [[ "${FAKE_MV_KILL:-0}" == "1" && "$*" == *pistack-claims* && "$*" == *a.claim* && ! -e "$FAKE_MV_MARKER" ]]; then
  : >"$FAKE_MV_MARKER"
  "$REAL_MV" "$@"
  rc=$?
  kill -TERM "$PPID"
  sleep 0.2
  exit "$rc"
fi
exec "$REAL_MV" "$@"
WRAP
chmod +x "$wrap/mv"
marker="$tmpd/mv-term-marker"
run_fetch "$WORK" none PATH="$wrap:$PATH" REAL_MV="$real_mv" FAKE_MV_KILL=1 FAKE_MV_MARKER="$marker"
[[ -f "$marker" ]] || fail "term-during-backup: fake mv did not intercept claim backup"
[[ "$run_status" -eq 143 ]] || fail "term-during-backup: expected exit 143, got $run_status (stderr: $(cat "$tmpd/err"))"
assert_claim_content "$WORK" a.claim "a-local" "term-during-backup"

# --- update-ref のあと switch の間の TERM で main を戻す -----------------

new_pair term-before-switch
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
printf 'remote\n' >"$ORIGIN/file.txt"
git -C "$ORIGIN" commit -qam origin
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
wrap="$tmpd/git-wrap-switch-term"
mkdir -p "$wrap"
real_git="$(command -v git)"
cat >"$wrap/git" <<'WRAP'
#!/usr/bin/env bash
if [[ "${FAKE_GIT_KILL:-0}" == "1" && " $* " == *" switch "* && " $* " == *" main"* && ! -e "$FAKE_GIT_MARKER" ]]; then
  : >"$FAKE_GIT_MARKER"
  kill -TERM "$PPID"
  sleep 0.2
  exit 143
fi
exec "$REAL_GIT" "$@"
WRAP
chmod +x "$wrap/git"
marker="$tmpd/switch-term-marker"
run_fetch "$WORK" none PATH="$wrap:$PATH" REAL_GIT="$real_git" FAKE_GIT_KILL=1 FAKE_GIT_MARKER="$marker"
[[ -f "$marker" ]] || fail "term-before-switch: fake git did not intercept switch"
[[ "$run_status" -eq 143 ]] || fail "term-before-switch: expected exit 143, got $run_status (stderr: $(cat "$tmpd/err"))"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "term-before-switch: HEAD moved"
assert_eq "$(sha "$WORK" main)" "$main_before" "term-before-switch: main moved"
assert_eq "$(git -C "$WORK" symbolic-ref --quiet --short HEAD || true)" "feature" "term-before-switch: branch changed"
assert_claim_content "$WORK" a.claim "a-local" "term-before-switch"

# --- 競合するマージの間の TERM で MERGE_HEAD と競合を残さない ------------

new_pair term-during-merge
git -C "$WORK" switch -q -c feature
printf 'feature\n' >"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm feature-edit
feature="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
printf 'origin\n' >"$ORIGIN/file.txt"
printf 'a-origin\n' >"$ORIGIN/.pistack/claims/a.claim"
git -C "$ORIGIN" add file.txt .pistack/claims/a.claim
git -C "$ORIGIN" commit -qm origin-edit
printf 'a-local\n' >"$WORK/.pistack/claims/a.claim"
wrap="$tmpd/git-wrap-merge-term"
mkdir -p "$wrap"
real_git="$(command -v git)"
cat >"$wrap/git" <<'WRAP'
#!/usr/bin/env bash
if [[ "${FAKE_GIT_KILL:-0}" == "1" && " $* " == *" merge "* && " $* " == *" --no-edit "* && ! -e "$FAKE_GIT_MARKER" ]]; then
  : >"$FAKE_GIT_MARKER"
  "$REAL_GIT" "$@"
  rc=$?
  kill -TERM "$PPID"
  sleep 0.2
  exit "$rc"
fi
exec "$REAL_GIT" "$@"
WRAP
chmod +x "$wrap/git"
marker="$tmpd/merge-term-marker"
run_fetch "$WORK" pr PATH="$wrap:$PATH" REAL_GIT="$real_git" FAKE_GIT_KILL=1 FAKE_GIT_MARKER="$marker"
[[ -f "$marker" ]] || fail "term-during-merge: fake git did not intercept merge"
[[ "$run_status" -eq 143 ]] || fail "term-during-merge: expected exit 143, got $run_status (stderr: $(cat "$tmpd/err"))"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "term-during-merge: HEAD moved"
assert_eq "$(sha "$WORK" main)" "$main_before" "term-during-merge: main moved"
merge_head="$(git -C "$WORK" rev-parse --path-format=absolute --git-path MERGE_HEAD)"
[[ ! -e "$merge_head" ]] || fail "term-during-merge: MERGE_HEAD remains"
if grep -qE '^(UU|AA|DD|AU|UA|DU|UD) ' <<<"$(git -C "$WORK" status --porcelain=v1)"; then
  fail "term-during-merge: conflict entries remain: $(git -C "$WORK" status --porcelain=v1)"
fi
assert_file "$WORK/file.txt" "feature" "term-during-merge: worktree file changed"
assert_claim_content "$WORK" a.claim "a-local" "term-during-merge"

echo "test-fetch-origin-claims: OK"
