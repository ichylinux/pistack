#!/usr/bin/env bash
# fetch-origin.sh と、ichy-mode が起動直後にそれを実行する契約。
# origin はローカルパスだけを使う。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/skills/ichy-mode/scripts/fetch-origin.sh"
cd "$ROOT"

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t
export GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t
export GIT_COMMITTER_EMAIL=t@example.com
unset ICHY_MODE_SUBAGENT || true
# 既定の経路は commit-mode none で固定する。pr と resolved の経路は個別に ICHY_COMMIT_MODE を渡す。
export ICHY_COMMIT_MODE=none

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-fetch-origin: FAIL: $*" >&2
  exit 1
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

has() {
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

lacks() {
  if grep -qF -- "$2" "$1"; then
    fail "$1 should not mention: $2"
  fi
}

ident() {
  git -C "$1" config user.email t@example.com
  git -C "$1" config user.name t
}

# $1 name. Sets ORIGIN and WORK. Both are on main at the same commit.
pair() {
  ORIGIN="$tmpd/$1/origin"
  WORK="$tmpd/$1/work"
  git init -q -b main "$ORIGIN"
  ident "$ORIGIN"
  mkdir -p "$ORIGIN/.pistack"
  printf 'tmp/\n' >"$ORIGIN/.pistack/.gitignore"
  printf 'base\n' >"$ORIGIN/file.txt"
  git -C "$ORIGIN" add file.txt .pistack/.gitignore
  git -C "$ORIGIN" commit -qm base
  git clone -q "$ORIGIN" "$WORK"
  ident "$WORK"
}

# Advance origin's main. The clone does not see it until fetch.
advance() {
  printf '%s\n' "$2" >"$ORIGIN/file.txt"
  git -C "$ORIGIN" add file.txt
  git -C "$ORIGIN" commit -qm "$1"
}

run_at() {
  local dir="$1"
  shift
  : >"$tmpd/stdout.txt"
  : >"$tmpd/stderr.txt"
  if (cd "$dir" && env -u PI_SESSION_ID -u CURSOR_SESSION_ID bash "$SCRIPT" "$@" >"$tmpd/stdout.txt" 2>"$tmpd/stderr.txt"); then
    run_status=0
  else
    run_status=$?
  fi
}

run_at_with_env() {
  local dir="$1"
  shift
  : >"$tmpd/stdout.txt"
  : >"$tmpd/stderr.txt"
  if (cd "$dir" && env "$@" bash "$SCRIPT" >"$tmpd/stdout.txt" 2>"$tmpd/stderr.txt"); then
    run_status=0
  else
    run_status=$?
  fi
}

sha() {
  git -C "$1" rev-parse "$2"
}

branch_of() {
  git -C "$1" symbolic-ref --quiet --short HEAD || printf 'DETACHED'
}

# --- 手順の文言 -------------------------------------------------------------

has skills/ichy-mode/SKILL.md '## origin の取得'
has skills/ichy-mode/SKILL.md '起動直後に行う。再開でも新規でも `fetch-origin.sh` は毎回実行する。未完了セッションの判定、セッショントーク、サブエージェントの起動より前である。'
has skills/ichy-mode/SKILL.md 'fetch-origin.sh'
has skills/ichy-mode/SKILL.md 'git fetch origin'
has shared/hosts.md 'CURSOR_SESSION_ID'
has shared/hosts.md 'PI_SESSION_ID'
has skills/ichy-mode/SKILL.md 'session-cached'
has skills/ichy-mode/SKILL.md 'origin/HEAD'
has skills/ichy-mode/SKILL.md '`refs/remotes/origin/HEAD` が無いときは、`git remote set-head origin -a` で設定してから判定を続ける。'
has skills/ichy-mode/SKILL.md '設定できないときは `origin/HEAD is missing` で止め、作業ツリーは動かさない。'
has skills/ichy-mode/SKILL.md '未コミットにはステージ済みと未追跡を含む。'
has skills/ichy-mode/SKILL.md '現在ブランチが別の名前でも、先端と同じコミットなら動かさない。'
has skills/ichy-mode/SKILL.md '別ブランチのコミットは消さない。そのブランチに残す。'
has skills/ichy-mode/SKILL.md '分岐して fast-forward できない現在ブランチは動かさない。'
has skills/ichy-mode/SKILL.md 'サブエージェントは起動しない。'
has skills/ichy-mode/SKILL.md '作業ツリーは動かさない。'
has skills/ichy-mode/SKILL.md 'origin が無い'
has skills/ichy-mode/SKILL.md 'git リポジトリでない'
has skills/ichy-mode/SKILL.md 'fetch が失敗した'
has skills/ichy-mode/SKILL.md 'ワーカーは取得しない。'
has skills/ichy-mode/SKILL.md 'ホスト差分にはしない。'
lacks skills/ichy-mode/SKILL.md 'Q-001'
lacks skills/ichy-mode/SKILL.md 'Q-002'
lacks skills/ichy-mode/SKILL.md 'Q-003'

stop_needles=(
  '先端が HEAD の祖先でなく、先端が追跡されていない無視ファイルと同じパスを持つときは止める。'
  'ignored file would be overwritten'
  '衝突しない無視ファイルは止めない。'
  '未追跡の `.pistack` とその配下だけは未コミットにしない。'
  '現在ブランチが既定ブランチで、そのコミットが先端の祖先であり、未追跡の `.pistack` またはその配下が先端の同じパスを持つときは、作業ツリーも ref も動かさず `untracked file would be overwritten` で止める。'
  'rebase / merge / cherry-pick の途中は、先端が HEAD の祖先でも先に止める。'
  'checkout blocked'
  '他 worktree が既定ブランチを checkout しているときの停止は、先端が HEAD の祖先でない移動経路だけで判定する。'
  '祖先での成功はその停止を見ない。'
  'detached で先端が祖先でないときは止める。'
  'detached HEAD'
  '先端が祖先であるときは `already-aligned` のまま。'
  '先端が HEAD の祖先であるとき（一致を含む）は、rebase / merge / cherry-pick の途中を除き、未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし、作業ツリーも index もローカルブランチの ref も動かさない。'
  'stdout は `already-aligned` である。'
  '先端が HEAD の祖先でないときに未コミットがあるときは止める。'
)
for needle in "${stop_needles[@]}"; do
  has skills/ichy-mode/SKILL.md "$needle"
done

lacks skills/ichy-mode/SKILL.md 'detached で先端と一致しないときは止める。'
lacks skills/ichy-mode/SKILL.md '一致するときは `already-aligned` のまま。'
lacks skills/ichy-mode/SKILL.md '先端と一致しているときは、未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし、作業ツリーも index も動かさない。'
lacks skills/ichy-mode/SKILL.md '先端と一致していても止める。'
lacks skills/ichy-mode/SKILL.md 'ローカル ref も動かさない。'
lacks skills/ichy-mode/SKILL.md '先端と一致しないときに未コミットがあるときは止める。'

count="$(grep -oF -- 'rebase / merge / cherry-pick の途中は' skills/ichy-mode/SKILL.md | wc -l)"
assert_eq "$count" 1 "skills/ichy-mode/SKILL.md should mention the sequencer stop once"

lacks skills/ichy-mode/HOSTS.md 'fetch-origin'
lacks skills/ichy-mode/scripts/dispatch.sh 'fetch-origin'
lacks "$SCRIPT" 'Q-001'

# --- 引数 -------------------------------------------------------------------

mkdir -p "$tmpd/empty"
run_at "$tmpd/empty" 
assert_eq "$run_status" 1 "not a repo"
assert_file "$tmpd/stderr.txt" "fetch-origin: not a git repository" "not a repo stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "not a repo should not write stdout"

run_at "$tmpd/empty" --bogus
assert_eq "$run_status" 2 "bad arg"
assert_file "$tmpd/stderr.txt" "fetch-origin: usage" "bad arg stderr"

run_at "$tmpd/empty" -h extra
assert_eq "$run_status" 2 "help with extra"

run_at "$tmpd/empty" -h
assert_eq "$run_status" 0 "help"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "help should not write stderr"
grep -qF 'fetch-origin.sh' "$tmpd/stdout.txt" || fail "help should show the command"

run_at "$tmpd/empty" --help
assert_eq "$run_status" 0 "long help"
grep -qF 'fetch-origin.sh' "$tmpd/stdout.txt" || fail "long help should show the command"

git init -q --bare "$tmpd/bare"
run_at "$tmpd/bare"
assert_eq "$run_status" 1 "bare"
assert_file "$tmpd/stderr.txt" "fetch-origin: not a git repository" "bare stderr"

# --- origin が無い ----------------------------------------------------------

git init -q -b main "$tmpd/no-origin"
ident "$tmpd/no-origin"
printf 'z\n' >"$tmpd/no-origin/file.txt"
git -C "$tmpd/no-origin" add file.txt
git -C "$tmpd/no-origin" commit -qm z
before="$(sha "$tmpd/no-origin" HEAD)"
run_at "$tmpd/no-origin"
assert_eq "$run_status" 1 "no origin"
assert_file "$tmpd/stderr.txt" "fetch-origin: origin is missing" "no origin stderr"
assert_eq "$(sha "$tmpd/no-origin" HEAD)" "$before" "no origin moved HEAD"
assert_eq "$(branch_of "$tmpd/no-origin")" "main" "no origin moved branch"

# --- すでに先端。別ブランチと detached は動かさない --------------------------

pair aligned
before="$(sha "$WORK" HEAD)"
touch -d '2020-01-01 00:00:00' "$WORK/file.txt"
mtime="$(stat -c %Y "$WORK/file.txt")"
run_at "$WORK"
assert_eq "$run_status" 0 "already aligned"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "already aligned stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "already aligned wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$before" "already aligned moved HEAD"
assert_eq "$(branch_of "$WORK")" "main" "already aligned moved branch"
assert_eq "$(stat -c %Y "$WORK/file.txt")" "$mtime" "already aligned touched the file"

git -C "$WORK" switch -q -c feature
run_at "$WORK"
assert_eq "$run_status" 0 "same commit other branch"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "same commit stdout"
assert_eq "$(branch_of "$WORK")" "feature" "same commit should stay on feature"
assert_eq "$(sha "$WORK" HEAD)" "$before" "same commit moved HEAD"

git -C "$WORK" switch -q --detach
run_at "$WORK"
assert_eq "$run_status" 0 "detached at tip"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "detached stdout"
assert_eq "$(branch_of "$WORK")" "DETACHED" "detached should stay detached"
assert_eq "$(sha "$WORK" HEAD)" "$before" "detached moved HEAD"

# 先端にはいるが、ローカル main は遅れている。作業ツリーも main も動かさない。
pair ahead-of-local-main
base="$(sha "$WORK" main)"
advance later 'later'
git -C "$WORK" fetch -q origin
git -C "$WORK" switch -q --detach origin/main
tip="$(sha "$WORK" HEAD)"
[[ "$tip" != "$base" ]] || fail "setup: tip should move"
run_at "$WORK"
assert_eq "$run_status" 0 "detached at tip while main is behind"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "behind main stdout"
assert_eq "$(branch_of "$WORK")" "DETACHED" "behind main should stay detached"
assert_eq "$(sha "$WORK" HEAD)" "$tip" "behind main moved HEAD"
assert_eq "$(sha "$WORK" main)" "$base" "behind main was fast-forwarded"

# --- 無視ファイルは未コミットにしない ----------------------------------------

pair ignored
printf 'ignored.txt\n' >>"$WORK/.git/info/exclude"
printf 'secret\n' >"$WORK/ignored.txt"
before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 0 "ignored file"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ignored stdout"
assert_eq "$(sha "$WORK" HEAD)" "$before" "ignored moved HEAD"
[[ "$(cat "$WORK/ignored.txt")" == "secret" ]] || fail "ignored file was removed"

# --- 遅れている main は fast-forward。別ブランチは残す ------------------------

pair behind
git -C "$WORK" branch side
side="$(sha "$WORK" side)"
advance second 'from-origin'
run_at "$WORK"
assert_eq "$run_status" 0 "fast-forward"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "fast-forward stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "fast-forward wrote stderr"
assert_eq "$(branch_of "$WORK")" "main" "fast-forward left main"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "fast-forward did not reach origin"
assert_eq "$(sha "$WORK" side)" "$side" "fast-forward moved the other branch"
cmp -s "$WORK/file.txt" "$ORIGIN/file.txt" || fail "fast-forward did not update the file"
ff_head="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 0 "second run"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "second run stdout"
assert_eq "$(sha "$WORK" HEAD)" "$ff_head" "second run moved HEAD"
assert_eq "$(sha "$WORK" side)" "$side" "second run moved the other branch"

# --- fetch できない ---------------------------------------------------------

pair broken
advance unseen 'unseen'
stale="$(sha "$WORK" refs/remotes/origin/main)"
head_before="$(sha "$WORK" HEAD)"
git -C "$WORK" remote set-url origin "$tmpd/does-not-exist"
run_at "$WORK"
assert_eq "$run_status" 1 "fetch failed"
assert_file "$tmpd/stderr.txt" "fetch-origin: fetch failed" "fetch failed stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "fetch failed moved HEAD"
assert_eq "$(sha "$WORK" refs/remotes/origin/main)" "$stale" "fetch failed updated origin/main"
[[ "$stale" != "$(sha "$ORIGIN" HEAD)" ]] || fail "setup: origin should be ahead of the stale remote ref"

# --- 未コミット。先端が先行するときだけ止める --------------------------------

pair dirty-unstaged
advance unstaged-remote 'remote-only'
printf 'local\n' >>"$WORK/file.txt"
body="$(cat "$WORK/file.txt")"
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "unstaged"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "unstaged stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "unstaged moved HEAD"
assert_eq "$(cat "$WORK/file.txt")" "$body" "unstaged reverted the file"
assert_eq "$(branch_of "$WORK")" "main" "unstaged moved branch"

pair dirty-staged
advance staged-remote 'remote-only'
printf 'staged\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
head_before="$(sha "$WORK" HEAD)"
index_before="$(sha "$WORK" :file.txt)"
run_at "$WORK"
assert_eq "$run_status" 1 "staged"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "staged stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "staged moved HEAD"
assert_eq "$(sha "$WORK" :file.txt)" "$index_before" "staged changed the index"
assert_eq "$(sha "$WORK" refs/remotes/origin/main)" "$(sha "$ORIGIN" HEAD)" "staged should still fetch"

pair dirty-untracked
advance untracked-remote 'remote-untracked'
printf 'new\n' >"$WORK/extra.txt"
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "untracked"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "untracked stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "untracked moved HEAD"
[[ "$(cat "$WORK/extra.txt")" == "new" ]] || fail "untracked file was removed"
assert_eq "$(branch_of "$WORK")" "main" "untracked moved branch"

# --- 先端と一致し、未ステージと未追跡とステージ済みがあっても成功 ------------

pair aligned-dirty
printf 'other\n' >"$ORIGIN/other.txt"
git -C "$ORIGIN" add other.txt
git -C "$ORIGIN" commit -qm other
git -C "$WORK" fetch -q origin
git -C "$WORK" merge -q --ff-only origin/main
printf 'staged\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
printf 'unstaged\n' >>"$WORK/other.txt"
printf 'extra\n' >"$WORK/extra.txt"
head_before="$(sha "$WORK" HEAD)"
branch_before="$(branch_of "$WORK")"
index_file="$(sha "$WORK" :file.txt)"
index_other="$(sha "$WORK" :other.txt)"
body_file="$(cat "$WORK/file.txt")"
body_other="$(cat "$WORK/other.txt")"
body_extra="$(cat "$WORK/extra.txt")"
assert_eq "$head_before" "$(sha "$ORIGIN" HEAD)" "setup: aligned dirty should start at the tip"
porcelain="$(git -C "$WORK" -c color.ui=false status --porcelain=v1)"
grep -qx 'M  file.txt' <<<"$porcelain" || fail "setup: file.txt should be staged"
grep -qx ' M other.txt' <<<"$porcelain" || fail "setup: other.txt should be unstaged"
grep -qx '?? extra.txt' <<<"$porcelain" || fail "setup: extra.txt should be untracked"
run_at "$WORK"
assert_eq "$run_status" 0 "aligned dirty"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "aligned dirty stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "aligned dirty wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "aligned dirty moved HEAD"
assert_eq "$(branch_of "$WORK")" "$branch_before" "aligned dirty moved branch"
assert_eq "$(cat "$WORK/file.txt")" "$body_file" "aligned dirty changed file.txt"
assert_eq "$(cat "$WORK/other.txt")" "$body_other" "aligned dirty changed other.txt"
assert_eq "$(cat "$WORK/extra.txt")" "$body_extra" "aligned dirty changed extra.txt"
assert_eq "$(sha "$WORK" :file.txt)" "$index_file" "aligned dirty changed the staged index"
assert_eq "$(sha "$WORK" :other.txt)" "$index_other" "aligned dirty changed the unstaged index"

# 別ブランチ名のまま先端と一致していても、dirty なら動かさない。
pair aligned-dirty-feature
printf 'other\n' >"$ORIGIN/other.txt"
git -C "$ORIGIN" add other.txt
git -C "$ORIGIN" commit -qm other
git -C "$WORK" fetch -q origin
git -C "$WORK" switch -q -c feature origin/main
printf 'staged\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
printf 'unstaged\n' >>"$WORK/other.txt"
printf 'extra\n' >"$WORK/extra.txt"
head_before="$(sha "$WORK" HEAD)"
index_file="$(sha "$WORK" :file.txt)"
index_other="$(sha "$WORK" :other.txt)"
body_file="$(cat "$WORK/file.txt")"
body_other="$(cat "$WORK/other.txt")"
body_extra="$(cat "$WORK/extra.txt")"
assert_eq "$head_before" "$(sha "$ORIGIN" HEAD)" "setup: feature aligned dirty should start at the tip"
assert_eq "$(branch_of "$WORK")" "feature" "setup: feature aligned dirty should be on feature"
run_at "$WORK"
assert_eq "$run_status" 0 "feature aligned dirty"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "feature aligned dirty stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "feature aligned dirty wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "feature aligned dirty moved HEAD"
assert_eq "$(branch_of "$WORK")" "feature" "feature aligned dirty moved branch"
assert_eq "$(cat "$WORK/file.txt")" "$body_file" "feature aligned dirty changed file.txt"
assert_eq "$(cat "$WORK/other.txt")" "$body_other" "feature aligned dirty changed other.txt"
assert_eq "$(cat "$WORK/extra.txt")" "$body_extra" "feature aligned dirty changed extra.txt"
assert_eq "$(sha "$WORK" :file.txt)" "$index_file" "feature aligned dirty changed the staged index"
assert_eq "$(sha "$WORK" :other.txt)" "$index_other" "feature aligned dirty changed the unstaged index"

# detached でも先端と一致していれば、dirty でも動かさない。
pair aligned-dirty-detached
git -C "$WORK" switch -q --detach
printf 'local\n' >>"$WORK/file.txt"
head_before="$(sha "$WORK" HEAD)"
index_before="$(sha "$WORK" :file.txt)"
body="$(cat "$WORK/file.txt")"
assert_eq "$head_before" "$(sha "$ORIGIN" HEAD)" "setup: detached aligned dirty should start at the tip"
run_at "$WORK"
assert_eq "$run_status" 0 "detached aligned dirty"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "detached aligned dirty stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "detached aligned dirty wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "detached aligned dirty moved HEAD"
assert_eq "$(branch_of "$WORK")" "DETACHED" "detached aligned dirty left detached"
assert_eq "$(cat "$WORK/file.txt")" "$body" "detached aligned dirty changed file.txt"
assert_eq "$(sha "$WORK" :file.txt)" "$index_before" "detached aligned dirty changed the index"

# --- 既定ブランチが先行なら成功。分岐は止める --------------------------------

pair ahead
printf 'local-only\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm local-only
head_before="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
run_at "$WORK"
assert_eq "$run_status" 0 "ahead"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ahead stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "ahead wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ahead moved HEAD"
assert_eq "$(sha "$WORK" main)" "$main_before" "ahead moved main"
assert_eq "$(branch_of "$WORK")" "main" "ahead moved branch"
grep -q 'local-only' "$WORK/file.txt" || fail "ahead dropped the local line"

pair ahead-dirty
printf 'local-only\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm local-only
printf 'staged\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
printf 'unstaged\n' >>"$WORK/file.txt"
printf 'extra\n' >"$WORK/extra.txt"
head_before="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
index_before="$(sha "$WORK" :file.txt)"
body="$(cat "$WORK/file.txt")"
run_at "$WORK"
assert_eq "$run_status" 0 "ahead dirty"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ahead dirty stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "ahead dirty wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ahead dirty moved HEAD"
assert_eq "$(sha "$WORK" main)" "$main_before" "ahead dirty moved main"
assert_eq "$(branch_of "$WORK")" "main" "ahead dirty moved branch"
assert_eq "$(cat "$WORK/file.txt")" "$body" "ahead dirty changed file.txt"
assert_eq "$(cat "$WORK/extra.txt")" "extra" "ahead dirty changed extra.txt"
assert_eq "$(sha "$WORK" :file.txt)" "$index_before" "ahead dirty changed the index"

pair diverged
printf 'LOCAL\n' >"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm local-side
head_before="$(sha "$WORK" HEAD)"
advance remote-side 'REMOTE'
run_at "$WORK"
assert_eq "$run_status" 1 "diverged"
assert_file "$tmpd/stderr.txt" "fetch-origin: cannot fast-forward" "diverged stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "diverged moved HEAD"
assert_eq "$(branch_of "$WORK")" "main" "diverged moved branch"
grep -q 'LOCAL' "$WORK/file.txt" || fail "diverged replaced the work tree"
assert_eq "$(sha "$WORK" refs/remotes/origin/main)" "$(sha "$ORIGIN" HEAD)" "diverged should still fetch"

# --- 別名ブランチが先行なら、既定ブランチへ動かさない ------------------------

pair ahead-other
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
main_before="$(sha "$WORK" main)"
body="$(cat "$WORK/feat.txt")"
run_at "$WORK"
assert_eq "$run_status" 0 "ahead other branch"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ahead other branch stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "ahead other branch wrote stderr"
assert_eq "$(branch_of "$WORK")" "feature" "ahead other branch should stay on feature"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ahead other branch moved HEAD"
assert_eq "$(sha "$WORK" feature)" "$feature" "ahead other branch moved feature"
assert_eq "$(sha "$WORK" main)" "$main_before" "ahead other branch moved main"
assert_eq "$(cat "$WORK/feat.txt")" "$body" "ahead other branch changed feat.txt"
git -C "$WORK" cat-file -e "$feature:feat.txt" || fail "feature commit lost feat.txt"

# --- 別ブランチから、origin が新しいときは fast-forward できる ---------------

pair other-ff
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
advance ff-remote 'ff-remote'
run_at "$WORK"
assert_eq "$run_status" 0 "checkout ff main"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "ff main stdout"
assert_eq "$(branch_of "$WORK")" "main" "ff main should land on main"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "ff main missed the tip"
assert_eq "$(sha "$WORK" main)" "$(sha "$ORIGIN" HEAD)" "ff main did not fast-forward main"
assert_eq "$(sha "$WORK" feature)" "$feature" "ff main moved feature"

# --- 別ブランチから、ローカル既定は fast-forward できない --------------------

pair other-diverged
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
git -C "$WORK" switch -q main
printf 'LOCALMAIN\n' >"$WORK/local.txt"
git -C "$WORK" add local.txt
git -C "$WORK" commit -qm local-main
main_sha="$(sha "$WORK" main)"
advance remote-main 'REMOTEMAIN'
git -C "$WORK" switch -q feature
run_at "$WORK"
assert_eq "$run_status" 0 "detach diverged main"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "diverged main stdout"
assert_eq "$(branch_of "$WORK")" "DETACHED" "diverged main should detach"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "diverged main missed the tip"
assert_eq "$(sha "$WORK" main)" "$main_sha" "diverged main moved main"
assert_eq "$(sha "$WORK" feature)" "$feature" "diverged main moved feature"
git -C "$WORK" cat-file -e "$main_sha:local.txt" || fail "local main commit was dropped"

pair other-ahead
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
git -C "$WORK" switch -q main
printf 'ONLYLOCAL\n' >>"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm ahead-main
main_sha="$(sha "$WORK" main)"
git -C "$WORK" switch -q feature
printf 'unstaged\n' >>"$WORK/feat.txt"
body="$(cat "$WORK/feat.txt")"
run_at "$WORK"
assert_eq "$run_status" 0 "stay ahead of local main"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ahead local main stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "ahead local main wrote stderr"
assert_eq "$(branch_of "$WORK")" "feature" "ahead local main should stay on feature"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ahead local main moved HEAD"
assert_eq "$(sha "$WORK" main)" "$main_sha" "ahead local main moved main"
assert_eq "$(sha "$WORK" feature)" "$feature" "ahead local main moved feature"
assert_eq "$(cat "$WORK/feat.txt")" "$body" "ahead local main changed feat.txt"
[[ "$main_sha" != "$(sha "$WORK" HEAD)" ]] || fail "setup: feature HEAD should not be the ahead main"

pair ahead-wt
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
main_before="$(sha "$WORK" main)"
other="$tmpd/ahead-wt/other"
git -C "$WORK" worktree add -q "$other" main
head_other="$(sha "$other" HEAD)"
body="$(cat "$WORK/feat.txt")"
run_at "$WORK"
assert_eq "$run_status" 0 "ahead while other worktree holds main"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ahead worktree stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "ahead worktree wrote stderr"
assert_eq "$(branch_of "$WORK")" "feature" "ahead worktree should stay on feature"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ahead worktree moved HEAD"
assert_eq "$(sha "$WORK" feature)" "$feature" "ahead worktree moved feature"
assert_eq "$(sha "$WORK" main)" "$main_before" "ahead worktree moved main"
assert_eq "$(sha "$other" HEAD)" "$head_other" "ahead worktree moved the other HEAD"
assert_eq "$(branch_of "$other")" "main" "ahead worktree left the other worktree"
assert_eq "$(cat "$WORK/feat.txt")" "$body" "ahead worktree changed feat.txt"

# --- ローカルの既定ブランチが無い --------------------------------------------

pair no-local-main
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
git -C "$WORK" branch -D main >/dev/null
advance created 'created-main'
run_at "$WORK"
assert_eq "$run_status" 0 "create main"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "create main stdout"
assert_eq "$(branch_of "$WORK")" "main" "create main should land on main"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "create main missed the tip"
assert_eq "$(sha "$WORK" feature)" "$feature" "create main moved feature"

# --- ワーカーは取得しない ----------------------------------------------------

pair nested
advance nested-commit 'nested'
stale="$(sha "$WORK" refs/remotes/origin/main)"
head_before="$(sha "$WORK" HEAD)"
[[ "$stale" != "$(sha "$ORIGIN" HEAD)" ]] || fail "setup: nested origin should be ahead"
ICHY_MODE_SUBAGENT=1 run_at "$WORK"
assert_eq "$run_status" 1 "nested"
assert_file "$tmpd/stderr.txt" "fetch-origin: refusing nested fetch" "nested stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "nested moved HEAD"
assert_eq "$(sha "$WORK" refs/remotes/origin/main)" "$stale" "nested fetched"

# --- origin/HEAD が無い: set-head -a で設定して続ける ---------------------

# $1 name. Sets ORIGIN (bare), SEED and WORK. WORK has no origin/HEAD.
# git 2.48 以降の fetch は既定で origin/HEAD を作る。欠落を見るため消して、再取得でも作らない。
bare_pair_nohead() {
  ORIGIN="$tmpd/$1/origin.git"
  SEED="$tmpd/$1/seed"
  WORK="$tmpd/$1/work"
  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$SEED"
  ident "$SEED"
  mkdir -p "$SEED/.pistack"
  printf 'tmp/\n' >"$SEED/.pistack/.gitignore"
  printf 'base\n' >"$SEED/file.txt"
  git -C "$SEED" add file.txt .pistack/.gitignore
  git -C "$SEED" commit -qm base
  git -C "$SEED" remote add origin "$ORIGIN"
  git -C "$SEED" push -q origin main
  git clone -q "$ORIGIN" "$WORK"
  ident "$WORK"
  git -C "$WORK" config remote.origin.followRemoteHEAD never
  git -C "$WORK" symbolic-ref -d refs/remotes/origin/HEAD >/dev/null 2>&1 || true
  git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD >/dev/null 2>&1 \
    && fail "setup: origin/HEAD should be missing" || true
}

seed_advance() {
  printf '%s\n' "$1" >"$SEED/file.txt"
  git -C "$SEED" commit -qam "$1"
  git -C "$SEED" push -q origin main
}

bare_pair_nohead nohead
seed_advance nohead-B
run_at "$WORK"
assert_eq "$run_status" 0 "missing origin/HEAD recovers"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "missing origin/HEAD recover stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "missing origin/HEAD recover wrote stderr"
assert_eq "$(git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD)" "refs/remotes/origin/main" \
  "missing origin/HEAD should be set to origin/main"
assert_eq "$(sha "$WORK" HEAD)" "$(git -C "$ORIGIN" rev-parse main)" "missing origin/HEAD recover missed the tip"

# 既に揃っているときも、欠落していれば設定して already-aligned。
bare_pair_nohead nohead-aligned
run_at "$WORK"
assert_eq "$run_status" 0 "missing origin/HEAD aligned"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "missing origin/HEAD aligned stdout"
assert_eq "$(git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD)" "refs/remotes/origin/main" \
  "missing origin/HEAD aligned should be set"

# origin の HEAD が無いブランチを指すと set-head -a は既定ブランチを決められない。従来どおり止める。
bare_pair_nohead nohead-unknown
git -C "$ORIGIN" symbolic-ref HEAD refs/heads/gone
seed_advance nohead-unknown-B
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "unresolvable origin/HEAD"
assert_file "$tmpd/stderr.txt" "fetch-origin: origin/HEAD is missing" "unresolvable origin/HEAD stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "unresolvable origin/HEAD wrote stdout"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "unresolvable origin/HEAD moved HEAD"
assert_eq "$(branch_of "$WORK")" "main" "unresolvable origin/HEAD moved branch"
git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD >/dev/null 2>&1 \
  && fail "unresolvable origin/HEAD created origin/HEAD" || true

# 既にある origin/HEAD は書き換えない。
bare_pair_nohead head-kept
git -C "$SEED" push -q origin main:other
git -C "$WORK" fetch -q origin
git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/other
run_at "$WORK"
assert_eq "$run_status" 0 "existing origin/HEAD"
assert_eq "$(git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD)" "refs/remotes/origin/other" \
  "existing origin/HEAD should not be reset"

# fetch を省略した経路でも、欠落していれば設定する。
sess_head_tmp="$(mktemp -d)"
bare_pair_nohead nohead-sess
git -C "$WORK" remote set-head origin -a >/dev/null
run_at_with_env "$WORK" TMPDIR="$sess_head_tmp" CURSOR_SESSION_ID=test-session-nohead
assert_eq "$run_status" 0 "nohead session first run"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "nohead session first run stdout"
git -C "$WORK" symbolic-ref -d refs/remotes/origin/HEAD
run_at_with_env "$WORK" TMPDIR="$sess_head_tmp" CURSOR_SESSION_ID=test-session-nohead
assert_eq "$run_status" 0 "nohead session cached recovers"
assert_file "$tmpd/stdout.txt" "fetch-origin: session-cached" "nohead session cached stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "nohead session cached wrote stderr"
assert_eq "$(git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD)" "refs/remotes/origin/main" \
  "nohead session cached should set origin/HEAD"

# 到達できない origin では設定できない。従来どおり止め、作業ツリーは動かさない。
git -C "$WORK" symbolic-ref -d refs/remotes/origin/HEAD
git -C "$WORK" remote set-url origin "$tmpd/nohead-sess/unreachable.git"
head_before="$(sha "$WORK" HEAD)"
run_at_with_env "$WORK" TMPDIR="$sess_head_tmp" CURSOR_SESSION_ID=test-session-nohead
assert_eq "$run_status" 1 "unreachable origin/HEAD"
assert_file "$tmpd/stderr.txt" "fetch-origin: origin/HEAD is missing" "unreachable origin/HEAD stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "unreachable origin/HEAD wrote stdout"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "unreachable origin/HEAD moved HEAD"
git -C "$WORK" symbolic-ref refs/remotes/origin/HEAD >/dev/null 2>&1 \
  && fail "unreachable origin/HEAD created origin/HEAD" || true
rm -rf "$sess_head_tmp"

# --- コミットの無い既定ブランチ ----------------------------------------------

git init -q -b main "$tmpd/unborn/origin"
ident "$tmpd/unborn/origin"
mkdir -p "$tmpd/unborn/origin/.pistack"
printf 'tmp/\n' >"$tmpd/unborn/origin/.pistack/.gitignore"
printf 'born\n' >"$tmpd/unborn/origin/file.txt"
git -C "$tmpd/unborn/origin" add file.txt .pistack/.gitignore
git -C "$tmpd/unborn/origin" commit -qm born
git init -q -b main "$tmpd/unborn/work"
git -C "$tmpd/unborn/work" remote add origin "$tmpd/unborn/origin"
git -C "$tmpd/unborn/work" fetch -q origin
git -C "$tmpd/unborn/work" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
run_at "$tmpd/unborn/work"
assert_eq "$run_status" 0 "unborn"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "unborn stdout"
assert_eq "$(branch_of "$tmpd/unborn/work")" "main" "unborn should stay on main"
assert_eq "$(sha "$tmpd/unborn/work" HEAD)" "$(sha "$tmpd/unborn/origin" HEAD)" "unborn missed the tip"

# --- 衝突する無視ファイルは上書きしない。衝突しなければ fast-forward する ----

pair ign-ff
printf 'secret.txt\n' >>"$WORK/.git/info/exclude"
printf 'LOCALSECRET\n' >"$WORK/secret.txt"
touch -d '2020-01-01 00:00:00' "$WORK/secret.txt"
secret_mtime="$(stat -c %Y "$WORK/secret.txt")"
printf 'secret\n' >"$ORIGIN/secret.txt"
git -C "$ORIGIN" add secret.txt
git -C "$ORIGIN" commit -qm add-secret
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "ignored overwrite ff"
assert_file "$tmpd/stderr.txt" "fetch-origin: ignored file would be overwritten" "ignored overwrite ff stderr"
assert_eq "$(cat "$WORK/secret.txt")" "LOCALSECRET" "ignored overwrite ff replaced the file"
assert_eq "$(stat -c %Y "$WORK/secret.txt")" "$secret_mtime" "ignored overwrite ff touched the file"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ignored overwrite ff moved HEAD"
assert_eq "$(sha "$WORK" main)" "$head_before" "ignored overwrite ff moved main"
assert_eq "$(branch_of "$WORK")" "main" "ignored overwrite ff moved branch"

pair ign-co
printf 'secret.txt\n' >>"$WORK/.git/info/exclude"
printf 'LOCALSECRET\n' >"$WORK/secret.txt"
touch -d '2020-01-01 00:00:00' "$WORK/secret.txt"
secret_mtime="$(stat -c %Y "$WORK/secret.txt")"
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
main_before="$(sha "$WORK" main)"
printf 'secret\n' >"$ORIGIN/secret.txt"
git -C "$ORIGIN" add secret.txt
git -C "$ORIGIN" commit -qm add-secret
run_at "$WORK"
assert_eq "$run_status" 1 "ignored overwrite checkout"
assert_file "$tmpd/stderr.txt" "fetch-origin: ignored file would be overwritten" "ignored overwrite checkout stderr"
assert_eq "$(cat "$WORK/secret.txt")" "LOCALSECRET" "ignored overwrite checkout replaced the file"
assert_eq "$(stat -c %Y "$WORK/secret.txt")" "$secret_mtime" "ignored overwrite checkout touched the file"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "ignored overwrite checkout moved HEAD"
assert_eq "$(sha "$WORK" feature)" "$feature" "ignored overwrite checkout moved feature"
assert_eq "$(sha "$WORK" main)" "$main_before" "ignored overwrite checkout moved main"
assert_eq "$(branch_of "$WORK")" "feature" "ignored overwrite checkout left feature"

pair ign-keep
printf 'keep.txt\n' >>"$WORK/.git/info/exclude"
printf 'keep\n' >"$WORK/keep.txt"
mkdir -p "$WORK/nested"
printf 'nested/local.txt\n' >>"$WORK/.git/info/exclude"
printf 'local\n' >"$WORK/nested/local.txt"
mkdir -p "$ORIGIN/nested"
printf 'tracked\n' >"$ORIGIN/nested/tracked.txt"
git -C "$ORIGIN" add nested/tracked.txt
git -C "$ORIGIN" commit -qm track-nested
git -C "$WORK" fetch -q origin
git -C "$WORK" merge -q --ff-only origin/main
printf 'still\n' >"$ORIGIN/file.txt"
git -C "$ORIGIN" add file.txt
git -C "$ORIGIN" commit -qm still
run_at "$WORK"
assert_eq "$run_status" 0 "ignored keep ff"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "ignored keep ff stdout"
assert_eq "$(cat "$WORK/keep.txt")" "keep" "ignored keep ff removed keep.txt"
assert_eq "$(cat "$WORK/nested/local.txt")" "local" "ignored keep ff removed the nested file"
cmp -s "$WORK/file.txt" "$ORIGIN/file.txt" || fail "ignored keep ff did not update the tracked file"

pair ign-dir
mkdir -p "$WORK/nested"
printf 'inside\n' >"$WORK/nested/a.txt"
touch -d '2020-01-01 00:00:00' "$WORK/nested/a.txt"
nested_mtime="$(stat -c %Y "$WORK/nested/a.txt")"
printf 'nested\n' >>"$WORK/.git/info/exclude"
printf 'blob\n' >"$ORIGIN/nested"
git -C "$ORIGIN" add nested
git -C "$ORIGIN" commit -qm blob-nested
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "ignored dir overwrite"
assert_file "$tmpd/stderr.txt" "fetch-origin: ignored file would be overwritten" "ignored dir stderr"
assert_eq "$(cat "$WORK/nested/a.txt")" "inside" "ignored dir replaced the file"
assert_eq "$(stat -c %Y "$WORK/nested/a.txt")" "$nested_mtime" "ignored dir touched the file"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ignored dir moved HEAD"
[[ -d "$WORK/nested" ]] || fail "ignored dir removed the directory"

pair ahead-ign
printf 'secret\n' >"$ORIGIN/secret.txt"
git -C "$ORIGIN" add secret.txt
git -C "$ORIGIN" commit -qm add-secret
git -C "$WORK" fetch -q origin
git -C "$WORK" merge -q --ff-only origin/main
printf 'secret.txt\n' >>"$WORK/.git/info/exclude"
git -C "$WORK" rm --cached -q secret.txt
git -C "$WORK" commit -qm drop-secret
printf 'LOCALSECRET\n' >"$WORK/secret.txt"
touch -d '2020-01-01 00:00:00' "$WORK/secret.txt"
secret_mtime="$(stat -c %Y "$WORK/secret.txt")"
head_before="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
run_at "$WORK"
assert_eq "$run_status" 0 "ahead ignored"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "ahead ignored stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "ahead ignored wrote stderr"
assert_eq "$(cat "$WORK/secret.txt")" "LOCALSECRET" "ahead ignored replaced the file"
assert_eq "$(stat -c %Y "$WORK/secret.txt")" "$secret_mtime" "ahead ignored touched the file"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "ahead ignored moved HEAD"
assert_eq "$(sha "$WORK" main)" "$main_before" "ahead ignored moved main"
assert_eq "$(branch_of "$WORK")" "main" "ahead ignored moved branch"

# --- 未追跡の .pistack だけでは止まらない。外とステージ済みは止まる ----------

pair pistack-ff
mkdir -p "$WORK/.pistack/sessions"
printf 'session\n' >"$WORK/.pistack/sessions/x-ASK.md"
advance pistack-remote 'from-origin'
run_at "$WORK"
assert_eq "$run_status" 0 "pistack untracked ff"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "pistack untracked ff stdout"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "session" "pistack untracked ff removed the session"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "pistack untracked ff missed the tip"
assert_eq "$(branch_of "$WORK")" "main" "pistack untracked ff left main"

pair pistack-al
mkdir -p "$WORK/.pistack/sessions"
printf 'session\n' >"$WORK/.pistack/sessions/x-ASK.md"
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 0 "pistack untracked aligned"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "pistack untracked aligned stdout"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "session" "pistack untracked aligned removed the session"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "pistack untracked aligned moved HEAD"

pair pistack-staged
advance pistack-staged-remote 'remote'
mkdir -p "$WORK/.pistack/sessions"
printf 'session\n' >"$WORK/.pistack/sessions/x-ASK.md"
git -C "$WORK" add .pistack/sessions/x-ASK.md
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "pistack staged"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "pistack staged stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "pistack staged moved HEAD"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "session" "pistack staged removed the session"
git -C "$WORK" diff --cached --quiet && fail "pistack staged cleared the index"

pair pistack-and-edit
advance pistack-edit-remote 'remote'
mkdir -p "$WORK/.pistack/sessions"
printf 'session\n' >"$WORK/.pistack/sessions/x-ASK.md"
printf 'local\n' >>"$WORK/file.txt"
body="$(cat "$WORK/file.txt")"
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "pistack plus edit"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "pistack plus edit stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "pistack plus edit moved HEAD"
assert_eq "$(cat "$WORK/file.txt")" "$body" "pistack plus edit reverted the file"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "session" "pistack plus edit removed the session"

# 追跡した ASK の未ステージの変更は、resolved のときだけ未コミットに数えない。
tracked_ask() {
  pair "$1"
  mkdir -p "$ORIGIN/.pistack/sessions"
  printf 'memo\n' >"$ORIGIN/.pistack/sessions/x-ASK.md"
  printf 'review\n' >"$ORIGIN/.pistack/sessions/x-REVIEW.md"
  git -C "$ORIGIN" add .pistack
  git -C "$ORIGIN" commit -qm memo
  git -C "$WORK" pull -q --ff-only
  printf 'edited\n' >"$WORK/.pistack/sessions/x-ASK.md"
  head_before="$(sha "$WORK" HEAD)"
}
run_resolved() {
  run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE=resolved
}
stays_dirty() {
  assert_eq "$run_status" 1 "$1"
  assert_file "$tmpd/stderr.txt" "fetch-origin: $2" "$1 stderr"
  assert_eq "$(sha "$WORK" HEAD)" "$head_before" "$1 moved HEAD"
  assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "edited" "$1 reverted the ASK"
}

tracked_ask ask-edited
advance ask-edited-remote 'remote'
run_resolved
assert_eq "$run_status" 0 "tracked ask"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "tracked ask stdout"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "tracked ask missed the tip"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "edited" "tracked ask reverted the ASK"

tracked_ask ask-conflict
printf 'theirs\n' >"$ORIGIN/.pistack/sessions/x-ASK.md"
git -C "$ORIGIN" commit -qam theirs
run_resolved
stays_dirty "tracked ask changed at the tip" "checkout failed"

# 既定ブランチ以外から切り替える経路でも、上書きせず ref も動かさない。
tracked_ask ask-conflict-branch
git -C "$WORK" switch -q -c topic
main_before="$(sha "$WORK" refs/heads/main)"
printf 'theirs\n' >"$ORIGIN/.pistack/sessions/x-ASK.md"
git -C "$ORIGIN" commit -qam theirs
run_resolved
stays_dirty "tracked ask on a branch" "checkout failed"
assert_eq "$(branch_of "$WORK")" "topic" "tracked ask on a branch left the branch"
assert_eq "$(sha "$WORK" refs/heads/main)" "$main_before" "tracked ask on a branch moved main"

for m in none pr; do
  tracked_ask "ask-$m"
  advance "ask-$m-remote" 'remote'
  run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE="$m"
  stays_dirty "tracked ask in $m" "uncommitted changes"
done

tracked_ask ask-staged
git -C "$WORK" add .pistack
advance ask-staged-remote 'remote'
run_resolved
stays_dirty "staged tracked ask" "uncommitted changes"

tracked_ask ask-review
printf 'more\n' >>"$WORK/.pistack/sessions/x-REVIEW.md"
advance ask-review-remote 'remote'
run_resolved
stays_dirty "tracked review" "uncommitted changes"

# 追跡した .pistack の削除（ D）は、先端が進んでいると uncommitted changes で止まる。
pair pistack-deleted
mkdir -p "$WORK/.pistack/sessions"
printf 'session\n' >"$WORK/.pistack/sessions/x.md"
git -C "$WORK" add .pistack/sessions/x.md
git -C "$WORK" commit -qm track-session
rm -f "$WORK/.pistack/sessions/x.md"
porcelain="$(git -C "$WORK" -c color.ui=false status --porcelain=v1 -- .pistack/sessions/x.md)"
assert_eq "$porcelain" " D .pistack/sessions/x.md" "pistack deleted setup"
advance pistack-deleted-remote 'remote'
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "pistack deleted"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "pistack deleted stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "pistack deleted moved HEAD"
[[ ! -e "$WORK/.pistack/sessions/x.md" ]] || fail "pistack deleted restored the file"

# 既定ブランチが遅れ、未追跡の .pistack が先端の同じパスと衝突する。
pair pistack-ff-clash
mkdir -p "$ORIGIN/.pistack/sessions"
printf 'upstream\n' >"$ORIGIN/.pistack/sessions/x-ASK.md"
git -C "$ORIGIN" add .pistack/sessions/x-ASK.md
git -C "$ORIGIN" commit -qm track-session
head_before="$(sha "$WORK" HEAD)"
mkdir -p "$WORK/.pistack/sessions"
printf 'local-session\n' >"$WORK/.pistack/sessions/x-ASK.md"
run_at "$WORK"
assert_eq "$run_status" 1 "pistack ff clash"
assert_file "$tmpd/stderr.txt" "fetch-origin: untracked file would be overwritten" "pistack ff clash stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "pistack ff clash moved HEAD"
assert_eq "$(branch_of "$WORK")" "main" "pistack ff clash left main"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "local-session" "pistack ff clash replaced the session"
if git -C "$WORK" ls-files --error-unmatch -- .pistack/sessions/x-ASK.md >/dev/null 2>&1; then
  fail "pistack ff clash tracked the session"
fi

# 未追跡のセッションファイルが先端の同じパスと衝突するときは、ref を戻す。
pair pistack-clash
mkdir -p "$ORIGIN/.pistack/sessions"
printf 'upstream\n' >"$ORIGIN/.pistack/sessions/x-ASK.md"
git -C "$ORIGIN" add .pistack/sessions/x-ASK.md
git -C "$ORIGIN" commit -qm track-session
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
main_before="$(sha "$WORK" main)"
mkdir -p "$WORK/.pistack/sessions"
printf 'local-session\n' >"$WORK/.pistack/sessions/x-ASK.md"
run_at "$WORK"
assert_eq "$run_status" 1 "pistack clash"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout failed" "pistack clash stderr"
assert_eq "$(sha "$WORK" main)" "$main_before" "pistack clash left main fast-forwarded"
assert_eq "$(sha "$WORK" feature)" "$feature" "pistack clash moved feature"
assert_eq "$(sha "$WORK" HEAD)" "$feature" "pistack clash moved HEAD"
assert_eq "$(branch_of "$WORK")" "feature" "pistack clash left feature"
assert_eq "$(cat "$WORK/.pistack/sessions/x-ASK.md")" "local-session" "pistack clash replaced the session"

# 作業ツリーが動いたあとに post-checkout が失敗しても、既定ブランチは先端のまま。
pair hook-ff
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
feature="$(sha "$WORK" feature)"
main_before="$(sha "$WORK" main)"
advance hook-remote 'from-origin'
tip="$(sha "$ORIGIN" HEAD)"
[[ "$main_before" != "$tip" ]] || fail "setup: main should be behind the tip"
cat >"$WORK/.git/hooks/post-checkout" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod +x "$WORK/.git/hooks/post-checkout"
run_at "$WORK"
assert_eq "$run_status" 0 "post-checkout failure still checks out"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "post-checkout stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "post-checkout wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$tip" "post-checkout missed the tip"
assert_eq "$(sha "$WORK" main)" "$tip" "post-checkout left main behind"
assert_eq "$(sha "$WORK" feature)" "$feature" "post-checkout moved feature"
assert_eq "$(branch_of "$WORK")" "main" "post-checkout stayed off main"
cmp -s "$WORK/file.txt" "$ORIGIN/file.txt" || fail "post-checkout did not update the tracked file"
porcelain="$(git -C "$WORK" -c color.ui=false status --porcelain=v1 -- file.txt)"
[[ -z "$porcelain" ]] || fail "post-checkout left a staged change (got [$porcelain])"

# --- 他 worktree と rebase の途中では ref を動かさない -----------------------

pair wt-held
git -C "$WORK" branch feature
other="$tmpd/wt-held/other"
git -C "$WORK" worktree add -q "$other" feature
advance wt-remote 'from-origin'
main_before="$(sha "$WORK" main)"
head_main="$(sha "$WORK" HEAD)"
head_other="$(sha "$other" HEAD)"
file_main="$(cat "$WORK/file.txt")"
file_other="$(cat "$other/file.txt")"
run_at "$other"
assert_eq "$run_status" 1 "other worktree holds main"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout blocked" "other worktree stderr"
assert_eq "$(sha "$WORK" main)" "$main_before" "other worktree moved main"
assert_eq "$(sha "$WORK" HEAD)" "$head_main" "other worktree moved the main worktree HEAD"
assert_eq "$(sha "$other" HEAD)" "$head_other" "other worktree moved the feature HEAD"
assert_eq "$(branch_of "$WORK")" "main" "other worktree left the main worktree"
assert_eq "$(branch_of "$other")" "feature" "other worktree left the feature worktree"
assert_eq "$(cat "$WORK/file.txt")" "$file_main" "other worktree changed the main file"
assert_eq "$(cat "$other/file.txt")" "$file_other" "other worktree changed the feature file"

pair rebase-stop
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm c1
advance rebase-remote 'rebased'
git -C "$WORK" fetch -q origin
seq_edit="$tmpd/seq-edit.sh"
cat >"$seq_edit" <<'EOF'
#!/bin/sh
printf '\nbreak\n' >>"$1"
EOF
chmod +x "$seq_edit"
if GIT_SEQUENCE_EDITOR="$seq_edit" git -C "$WORK" rebase -i origin/main; then
  :
fi
rebase_dir="$(git -C "$WORK" rev-parse --path-format=absolute --git-path rebase-merge)"
[[ -d "$rebase_dir" ]] || fail "setup: rebase did not stop"
[[ -z "$(git -C "$WORK" status --porcelain=v1)" ]] || fail "setup: rebase porcelain should be empty"
main_before="$(sha "$WORK" main)"
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "rebase stopped"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout blocked" "rebase stopped stderr"
assert_eq "$(sha "$WORK" main)" "$main_before" "rebase stopped moved main"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "rebase stopped moved HEAD"
assert_eq "$(branch_of "$WORK")" "DETACHED" "rebase stopped left detached"
[[ -d "$rebase_dir" ]] || fail "rebase stopped cleared the rebase"

# rebase の途中で dirty なら、uncommitted changes ではなく checkout blocked。
printf 'local\n' >>"$WORK/feat.txt"
body="$(cat "$WORK/feat.txt")"
head_before="$(sha "$WORK" HEAD)"
feature_before="$(sha "$WORK" feature)"
run_at "$WORK"
assert_eq "$run_status" 1 "rebase stopped and dirty"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout blocked" "rebase stopped and dirty stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "rebase stopped and dirty moved HEAD"
assert_eq "$(sha "$WORK" feature)" "$feature_before" "rebase stopped and dirty moved feature"
assert_eq "$(cat "$WORK/feat.txt")" "$body" "rebase stopped and dirty changed the file"
[[ -d "$rebase_dir" ]] || fail "rebase stopped and dirty cleared the rebase"

# 先端と一致したまま merge が進行しているなら、already-aligned ではなく止める。
pair merge-stop
# feature には空コミットだけを置く。main の作業ツリーは先端のまま動かない。
git -C "$WORK" switch -q -c feature
git -C "$WORK" commit --allow-empty -qm c1
git -C "$WORK" switch -q main
git -C "$WORK" fetch -q origin
if ! git -C "$WORK" merge --no-ff --no-commit feature >/dev/null 2>&1; then
  fail "setup: merge did not stop"
fi
merge_head="$(git -C "$WORK" rev-parse --path-format=absolute --git-path MERGE_HEAD)"
[[ -f "$merge_head" ]] || fail "setup: merge did not write MERGE_HEAD"
assert_eq "$(sha "$WORK" HEAD)" "$(git -C "$WORK" rev-parse origin/HEAD)" \
  "setup: merge should stop at the tip"
[[ -z "$(git -C "$WORK" status --porcelain=v1)" ]] || fail "setup: merge porcelain should be empty"
main_before="$(sha "$WORK" main)"
head_before="$(sha "$WORK" HEAD)"
file_before="$(cat "$WORK/file.txt")"
run_at "$WORK"
assert_eq "$run_status" 1 "merge stopped at the tip"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout blocked" "merge stopped at the tip stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "merge stopped at the tip should not write stdout"
assert_eq "$(sha "$WORK" main)" "$main_before" "merge stopped at the tip moved main"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "merge stopped at the tip moved HEAD"
assert_eq "$(branch_of "$WORK")" "main" "merge stopped at the tip left main"
assert_eq "$(cat "$WORK/file.txt")" "$file_before" "merge stopped at the tip changed the file"
[[ -f "$merge_head" ]] || fail "merge stopped at the tip cleared the merge"

# 先端と一致したまま cherry-pick が停止しているなら、already-aligned ではなく止める。
pair cherry-stop
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm c1
advance cherry-remote 'mainline'
git -C "$WORK" switch -q main
git -C "$WORK" fetch -q origin
git -C "$WORK" merge -q --ff-only origin/main
if git -C "$WORK" cherry-pick feature >/dev/null 2>&1; then
  fail "setup: cherry-pick did not stop"
fi
cherry_head="$(git -C "$WORK" rev-parse --path-format=absolute --git-path CHERRY_PICK_HEAD)"
[[ -f "$cherry_head" ]] || fail "setup: cherry-pick did not write CHERRY_PICK_HEAD"
assert_eq "$(sha "$WORK" HEAD)" "$(git -C "$WORK" rev-parse origin/HEAD)" \
  "setup: cherry-pick should stop at the tip"
main_before="$(sha "$WORK" main)"
head_before="$(sha "$WORK" HEAD)"
file_before="$(cat "$WORK/file.txt")"
run_at "$WORK"
assert_eq "$run_status" 1 "cherry-pick stopped at the tip"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout blocked" "cherry-pick stopped at the tip stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "cherry-pick stopped at the tip should not write stdout"
assert_eq "$(sha "$WORK" main)" "$main_before" "cherry-pick stopped at the tip moved main"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "cherry-pick stopped at the tip moved HEAD"
assert_eq "$(branch_of "$WORK")" "main" "cherry-pick stopped at the tip left main"
assert_eq "$(cat "$WORK/file.txt")" "$file_before" "cherry-pick stopped at the tip changed the file"
[[ -f "$cherry_head" ]] || fail "cherry-pick stopped at the tip cleared the cherry-pick"

# rebase --apply の衝突停止でも、先端と一致したままなら already-aligned ではなく止める。
pair rebase-apply-stop
# feature の file.txt と origin 側の file.txt を衝突させ、apply バックエンドで止める。
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/file.txt"
git -C "$WORK" add file.txt
git -C "$WORK" commit -qm c1
advance rebase-apply-remote 'rebased'
git -C "$WORK" fetch -q origin
if git -C "$WORK" rebase --apply origin/main >/dev/null 2>&1; then
  fail "setup: rebase --apply did not stop"
fi
rebase_apply_dir="$(git -C "$WORK" rev-parse --path-format=absolute --git-path rebase-apply)"
[[ -d "$rebase_apply_dir" ]] || fail "setup: rebase --apply did not stop"
assert_eq "$(sha "$WORK" HEAD)" "$(git -C "$WORK" rev-parse origin/HEAD)" \
  "setup: rebase --apply should stop at the tip"
grep -qx 'UU file.txt' <<<"$(git -C "$WORK" status --porcelain=v1)" \
  || fail "setup: rebase --apply should leave a conflicted file.txt"
branch_before="$(branch_of "$WORK")"
head_before="$(sha "$WORK" HEAD)"
body_before="$(cat "$WORK/file.txt")"
run_at "$WORK"
assert_eq "$run_status" 1 "rebase --apply stopped at the tip"
assert_file "$tmpd/stderr.txt" "fetch-origin: checkout blocked" "rebase --apply stopped at the tip stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "rebase --apply stopped at the tip should not write stdout"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "rebase --apply stopped at the tip moved HEAD"
assert_eq "$(branch_of "$WORK")" "$branch_before" "rebase --apply stopped at the tip moved branch"
assert_eq "$(cat "$WORK/file.txt")" "$body_before" "rebase --apply stopped at the tip changed the file"
[[ -d "$rebase_apply_dir" ]] || fail "rebase --apply stopped at the tip cleared the rebase"

# --- ブランチに属さない detached。祖先なら成功、そうでなければ止める ----------

pair det-unique
base="$(sha "$WORK" HEAD)"
git -C "$WORK" commit --allow-empty -qm only
only="$(sha "$WORK" HEAD)"
git -C "$WORK" switch -q --detach "$only"
git -C "$WORK" branch -f main "$base"
printf 'local\n' >>"$WORK/file.txt"
body="$(cat "$WORK/file.txt")"
run_at "$WORK"
assert_eq "$run_status" 0 "detached unique"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "detached unique stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "detached unique wrote stderr"
assert_eq "$(sha "$WORK" HEAD)" "$only" "detached unique moved HEAD"
assert_eq "$(branch_of "$WORK")" "DETACHED" "detached unique left detached"
assert_eq "$(sha "$WORK" main)" "$base" "detached unique moved main"
assert_eq "$(cat "$WORK/file.txt")" "$body" "detached unique changed file.txt"
git -C "$WORK" cat-file -t "$only" >/dev/null || fail "detached unique dropped the object"

pair det-behind
base="$(sha "$WORK" HEAD)"
advance later 'later'
git -C "$WORK" switch -q --detach "$base"
head_before="$(sha "$WORK" HEAD)"
main_before="$(sha "$WORK" main)"
run_at "$WORK"
assert_eq "$run_status" 1 "detached behind"
assert_file "$tmpd/stderr.txt" "fetch-origin: detached HEAD" "detached behind stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "detached behind should not write stdout"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "detached behind moved HEAD"
assert_eq "$(branch_of "$WORK")" "DETACHED" "detached behind left detached"
assert_eq "$(sha "$WORK" main)" "$main_before" "detached behind moved main"
assert_eq "$(sha "$WORK" refs/remotes/origin/main)" "$(sha "$ORIGIN" HEAD)" "detached behind should still fetch"

# 先端が detached HEAD の子孫で、そのコミットがどのローカルブランチにも無いときは止める。
pair det-orphan
base="$(sha "$WORK" HEAD)"
git -C "$ORIGIN" commit --allow-empty -qm only
only="$(sha "$ORIGIN" HEAD)"
advance later 'later'
git -C "$WORK" fetch -q origin
git -C "$WORK" switch -q --detach "$only"
git -C "$WORK" branch -f main "$base"
# branch --contains は detached HEAD の行も出す。ローカルブランチは refs/heads だけ見る。
[[ -z "$(git -C "$WORK" for-each-ref --contains "$only" --format='%(refname)' refs/heads)" ]] \
  || fail "setup: a local branch contains the detached commit"
git -C "$WORK" merge-base --is-ancestor "$only" "$(sha "$ORIGIN" HEAD)" \
  || fail "setup: tip should descend from the detached commit"
if git -C "$WORK" merge-base --is-ancestor "$(sha "$ORIGIN" HEAD)" "$only"; then
  fail "setup: tip should not be an ancestor of HEAD"
fi
heads_before="$(git -C "$WORK" for-each-ref --format='%(refname) %(objectname)' refs/heads)"
head_before="$(sha "$WORK" HEAD)"
run_at "$WORK"
assert_eq "$run_status" 1 "detached orphan"
assert_file "$tmpd/stderr.txt" "fetch-origin: detached HEAD" "detached orphan stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "detached orphan should not write stdout"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "detached orphan moved HEAD"
assert_eq "$(branch_of "$WORK")" "DETACHED" "detached orphan left detached"
assert_eq "$(git -C "$WORK" for-each-ref --format='%(refname) %(objectname)' refs/heads)" "$heads_before" \
  "detached orphan moved a local ref"
[[ -z "$(git -C "$WORK" for-each-ref --contains "$only" --format='%(refname)' refs/heads)" ]] \
  || fail "detached orphan put the commit on a branch"
git -C "$WORK" cat-file -t "$only" >/dev/null || fail "detached orphan dropped the object"
assert_eq "$(sha "$WORK" refs/remotes/origin/main)" "$(sha "$ORIGIN" HEAD)" "detached orphan should still fetch"

# --- 別ブランチから、ローカル既定がすでに先端なら checkout する --------------

pair other-def-at-tip
base="$(sha "$WORK" HEAD)"
git -C "$WORK" switch -q -c feature
feature="$(sha "$WORK" feature)"
[[ "$feature" == "$base" ]] || fail "setup: feature should start at the base"
advance def-at-tip 'def-at-tip'
git -C "$WORK" switch -q main
git -C "$WORK" fetch -q origin
git -C "$WORK" merge -q --ff-only origin/main
tip="$(sha "$ORIGIN" HEAD)"
[[ "$(sha "$WORK" main)" == "$tip" ]] || fail "setup: main should already be the tip"
git -C "$WORK" switch -q feature
run_at "$WORK"
assert_eq "$run_status" 0 "checkout when local main is already the tip"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "def at tip stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "def at tip wrote stderr"
assert_eq "$(branch_of "$WORK")" "main" "def at tip should land on main"
assert_eq "$(sha "$WORK" HEAD)" "$tip" "def at tip missed the tip"
assert_eq "$(sha "$WORK" main)" "$tip" "def at tip moved main off the tip"
assert_eq "$(sha "$WORK" feature)" "$feature" "def at tip moved feature"
git -C "$WORK" cat-file -e "$feature" || fail "def at tip dropped the original commit"

# 親にセッション ID があっても、run_at は外すので already-aligned のまま。
# 同じ作業ツリーの 2 回目も session-cached にしない。
pair aligned-env
export CURSOR_SESSION_ID=agent-cursor
export PI_SESSION_ID=agent-pi
run_at "$WORK"
assert_eq "$run_status" 0 "aligned with session ids in the parent"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "aligned with session ids stdout"
run_at "$WORK"
assert_eq "$run_status" 0 "second aligned with session ids in the parent"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "second aligned with session ids stdout"
unset CURSOR_SESSION_ID || true
unset PI_SESSION_ID || true

# --- エージェントセッション: 2 回目は fetch しない -------------------------

sess_tmp="$(mktemp -d)"
pair sess-cache
advance sess-remote-1 'sess-remote-1'
run_at_with_env "$WORK" TMPDIR="$sess_tmp" CURSOR_SESSION_ID=test-session-cache
assert_eq "$run_status" 0 "session first run"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "session first run stdout"
ff1="$(sha "$WORK" HEAD)"
advance sess-remote-2 'sess-remote-2'
run_at_with_env "$WORK" TMPDIR="$sess_tmp" CURSOR_SESSION_ID=test-session-cache
assert_eq "$run_status" 0 "session second run"
assert_file "$tmpd/stdout.txt" "fetch-origin: session-cached" "session second run stdout"
assert_eq "$(sha "$WORK" HEAD)" "$ff1" "session second run should not advance without fetch"
[[ "$(sha "$ORIGIN" HEAD)" != "$ff1" ]] || fail "setup: origin should be ahead after sess-remote-2"
run_at_with_env "$WORK" TMPDIR="$sess_tmp" CURSOR_SESSION_ID=test-session-other
assert_eq "$run_status" 0 "other session refetches"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "other session stdout"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "other session should catch up"
rm -rf "$sess_tmp"

# --- commit-mode が pr: 作業ブランチに留まり、先端を取り込む -------------------

has skills/ichy-mode/SKILL.md '`scripts/commit-mode.sh` が `pr` のとき（クラウド環境）は、前の2文の checkout をしない。'
has skills/ichy-mode/SKILL.md '作業ブランチに留まり、先端をそのブランチへ取り込む。'
has skills/ichy-mode/SKILL.md '衝突したら取り込みを取り消し、`merge conflict` で止める。'
has .pistack/adr/origin-sync.md 'クラウド環境では作業ブランチに留まり、既定ブランチを取り込む'

run_pr() {
  run_at_with_env "$1" -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE=pr
}

# 分岐した作業ブランチには、マージコミットで取り込む。
pair pr-merge
git -C "$WORK" switch -q -c work
printf 'w\n' >"$WORK/w.txt"
git -C "$WORK" add w.txt
git -C "$WORK" commit -qm w
work_before="$(sha "$WORK" work)"
main_before="$(sha "$WORK" main)"
advance pr-remote 'pr-remote'
run_pr "$WORK"
assert_eq "$run_status" 0 "pr merge"
assert_file "$tmpd/stdout.txt" "fetch-origin: merge" "pr merge stdout"
[[ ! -s "$tmpd/stderr.txt" ]] || fail "pr merge wrote stderr"
assert_eq "$(branch_of "$WORK")" "work" "pr merge should stay on work"
assert_eq "$(sha "$WORK" main)" "$main_before" "pr merge moved main"
git -C "$WORK" merge-base --is-ancestor "$work_before" HEAD || fail "pr merge lost work commit"
git -C "$WORK" merge-base --is-ancestor "$(sha "$ORIGIN" HEAD)" HEAD || fail "pr merge did not take in tip"
assert_eq "$(cat "$WORK/file.txt")" "pr-remote" "pr merge file.txt"
assert_eq "$(git -C "$WORK" status --porcelain)" "" "pr merge left changes"

# 作業ブランチが先端の祖先なら fast-forward する。
pair pr-ff
git -C "$WORK" switch -q -c work
main_before="$(sha "$WORK" main)"
advance pr-ff-remote 'pr-ff-remote'
run_pr "$WORK"
assert_eq "$run_status" 0 "pr ff"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "pr ff stdout"
assert_eq "$(branch_of "$WORK")" "work" "pr ff should stay on work"
assert_eq "$(sha "$WORK" work)" "$(sha "$ORIGIN" HEAD)" "pr ff should move work to tip"
assert_eq "$(sha "$WORK" main)" "$main_before" "pr ff moved main"

# 衝突したら取り込みを取り消し、何も動かさない。
pair pr-conflict
git -C "$WORK" switch -q -c work
printf 'mine\n' >"$WORK/file.txt"
git -C "$WORK" commit -qam mine
work_before="$(sha "$WORK" work)"
main_before="$(sha "$WORK" main)"
advance pr-conflict-remote 'theirs'
run_pr "$WORK"
assert_eq "$run_status" 1 "pr conflict"
assert_file "$tmpd/stderr.txt" "fetch-origin: merge conflict" "pr conflict stderr"
[[ ! -s "$tmpd/stdout.txt" ]] || fail "pr conflict wrote stdout"
assert_eq "$(branch_of "$WORK")" "work" "pr conflict should stay on work"
assert_eq "$(sha "$WORK" HEAD)" "$work_before" "pr conflict moved HEAD"
assert_eq "$(sha "$WORK" main)" "$main_before" "pr conflict moved main"
assert_eq "$(git -C "$WORK" status --porcelain)" "" "pr conflict left changes"
[[ ! -f "$WORK/.git/MERGE_HEAD" ]] || fail "pr conflict left MERGE_HEAD"
assert_eq "$(cat "$WORK/file.txt")" "mine" "pr conflict changed file.txt"

# 未コミットがあれば従来どおり止める。
pair pr-dirty
git -C "$WORK" switch -q -c work
printf 'w\n' >"$WORK/w.txt"
git -C "$WORK" add w.txt
git -C "$WORK" commit -qm w
work_before="$(sha "$WORK" work)"
printf 'dirty\n' >>"$WORK/w.txt"
advance pr-dirty-remote 'pr-dirty-remote'
run_pr "$WORK"
assert_eq "$run_status" 1 "pr dirty"
assert_file "$tmpd/stderr.txt" "fetch-origin: uncommitted changes" "pr dirty stderr"
assert_eq "$(sha "$WORK" HEAD)" "$work_before" "pr dirty moved HEAD"

# 先端が祖先なら従来どおり already-aligned。
pair pr-ahead
git -C "$WORK" switch -q -c work
printf 'w\n' >"$WORK/w.txt"
git -C "$WORK" add w.txt
git -C "$WORK" commit -qm w
work_before="$(sha "$WORK" work)"
run_pr "$WORK"
assert_eq "$run_status" 0 "pr ahead"
assert_file "$tmpd/stdout.txt" "fetch-origin: already-aligned" "pr ahead stdout"
assert_eq "$(sha "$WORK" HEAD)" "$work_before" "pr ahead moved HEAD"

# 既定ブランチ上では従来どおり fast-forward。
pair pr-main
advance pr-main-remote 'pr-main-remote'
run_pr "$WORK"
assert_eq "$run_status" 0 "pr main"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "pr main stdout"
assert_eq "$(branch_of "$WORK")" "main" "pr main should stay on main"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "pr main should reach tip"

# commit-mode が判定できないときは止め、何も動かさない。
pair pr-bad-mode
git -C "$WORK" switch -q -c work
head_before="$(sha "$WORK" HEAD)"
advance pr-bad-remote 'pr-bad-remote'
run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE=bogus
assert_eq "$run_status" 1 "bad commit-mode"
assert_file "$tmpd/stderr.txt" "fetch-origin: commit-mode failed" "bad commit-mode stderr"
assert_eq "$(branch_of "$WORK")" "work" "bad commit-mode switched branch"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "bad commit-mode moved HEAD"

# ICHY_COMMIT_MODE が無くても、commit-mode.sh が pr を返す環境では作業ブランチに留まる。
pair pr-remote-env
git -C "$WORK" switch -q -c work
advance pr-env-remote 'pr-env-remote'
run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID -u ICHY_COMMIT_MODE -u CURSOR_AGENT CLAUDE_CODE_REMOTE=true
assert_eq "$run_status" 0 "remote env"
assert_file "$tmpd/stdout.txt" "fetch-origin: fast-forward" "remote env stdout"
assert_eq "$(branch_of "$WORK")" "work" "remote env should stay on work"

# none では従来どおり既定ブランチへ checkout する（pr の経路と対になる）。
pair none-checkout
git -C "$WORK" switch -q -c work
advance none-remote 'none-remote'
run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE=none CLAUDE_CODE_REMOTE=true
assert_eq "$run_status" 0 "none checkout"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "none checkout stdout"
assert_eq "$(branch_of "$WORK")" "main" "none checkout should switch to main"

# resolved は none と同じ経路で、既定ブランチへ checkout する。
has skills/ichy-mode/SKILL.md '`none` と `resolved` は前の2文のとおり checkout する。'
pair resolved-checkout
git -C "$WORK" switch -q -c work
advance resolved-remote 'resolved-remote'
run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_COMMIT_MODE=resolved
assert_eq "$run_status" 0 "resolved checkout"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "resolved checkout stdout"
assert_eq "$(branch_of "$WORK")" "main" "resolved checkout should switch to main"

# ICHY_COMMIT_MODE もクラウドの信号も無い手元の既定（resolved）でも、止めずに checkout する。
pair local-default-checkout
git -C "$WORK" switch -q -c work
advance local-default-remote 'local-default-remote'
run_at_with_env "$WORK" -u PI_SESSION_ID -u CURSOR_SESSION_ID -u ICHY_COMMIT_MODE -u CURSOR_AGENT -u CLAUDE_CODE_REMOTE
assert_eq "$run_status" 0 "local default checkout"
assert_file "$tmpd/stdout.txt" "fetch-origin: checkout" "local default checkout stdout"
assert_eq "$(branch_of "$WORK")" "main" "local default checkout should switch to main"

echo "test-fetch-origin: OK"
