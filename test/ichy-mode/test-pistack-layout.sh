#!/usr/bin/env bash
# fetch-origin.sh（クラウド）と pistack-layout.sh（手元）による .pistack/.gitignore の作成・1コミットと、
# 旧 .pistack/{runs,db} の .pistack/tmp/ への移動。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/skills/ichy-mode/scripts/fetch-origin.sh"
LAYOUT="$ROOT/skills/ichy-mode/scripts/pistack-layout.sh"
DURABLE="$ROOT/bin/ichy-durable"
RL="$ROOT/skills/ichy-mode/scripts/resource-lock.sh"
CLAIM="$ROOT/skills/ichy-cleanup/scripts/claim.sh"

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t
export GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t
export GIT_COMMITTER_EMAIL=t@example.com
unset ICHY_MODE_SUBAGENT ICHY_COMMIT_MODE PI_SESSION_ID CURSOR_SESSION_ID || true

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-pistack-layout: FAIL: $*" >&2
  exit 1
}

ident() {
  git -C "$1" config user.email t@example.com
  git -C "$1" config user.name t
}

run_fetch() { # <work> <commit-mode> [env assignments...]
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

run_layout() { # <work> [env assignments...]
  local work="$1"
  shift
  : >"$tmpd/out"
  : >"$tmpd/err"
  if (cd "$work" && env -u PI_SESSION_ID -u CURSOR_SESSION_ID "$@" bash "$LAYOUT" >"$tmpd/out" 2>"$tmpd/err"); then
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

branch_of() {
  git -C "$1" symbolic-ref --quiet --short HEAD || printf 'DETACHED'
}

# origin と work を作る。既定の base は file.txt のみ（.pistack/.gitignore を含まない）。
new_pair() { # <name>
  ORIGIN="$tmpd/$1/origin"
  WORK="$tmpd/$1/work"
  git init -q -b main "$ORIGIN"
  ident "$ORIGIN"
  printf 'base\n' >"$ORIGIN/file.txt"
  git -C "$ORIGIN" add file.txt
  git -C "$ORIGIN" commit -qm base
  git clone -q "$ORIGIN" "$WORK"
  ident "$WORK"
}

advance() { # <name>
  printf '%s\n' "$1" >"$ORIGIN/file.txt"
  git -C "$ORIGIN" add file.txt
  git -C "$ORIGIN" commit -qm "$1"
}

seed_session_marker() { # <work> <tmpdir> <session-id>
  local root key
  root="$(cd "$1" && pwd -P)"
  key="$(printf '%s/%s' "$root" "$3" | tr '/:' '_')"
  mkdir -p "$2"
  printf '%s\n' "$3" >"$2/pistack-origin-sync-$key"
}

check_gitignore_commit() { # <label> <old-head>
  local label="$1" old="$2" parent files
  parent="$(sha "$WORK" HEAD^)"
  [[ "$(sha "$WORK" HEAD)" != "$old" ]] || fail "$label: HEAD did not advance"
  assert_eq "$(git -C "$WORK" log -1 --format=%s)" "chore(pistack): .pistack/.gitignore を追加" "$label: commit subject"
  files="$(git -C "$WORK" show --name-only --format= HEAD)"
  assert_eq "$files" ".pistack/.gitignore" "$label: commit touches only .pistack/.gitignore"
  assert_file "$WORK/.pistack/.gitignore" "tmp/" "$label: .pistack/.gitignore content"
  git -C "$WORK" check-ignore -q -- .pistack/tmp/x || fail "$label: .pistack/tmp/x should be ignored"
  if git -C "$WORK" check-ignore -q -- .pistack/claims/x.claim; then
    fail "$label: .pistack/claims/x.claim must not be ignored"
  fi
  [[ -n "$parent" ]] || fail "$label: missing parent"
}

# --- AC-010, AC-011, AC-012: 作成、コミット、無視、3モードと成功経路、2回目 ---------

for route in already cached ff; do
  mode=pr
  label="$mode/$route"
  new_pair "a-$mode-$route"
  marker_tmp="$tmpd/markers-$mode-$route"
  extra=()
  expected_stdout="fetch-origin: already-aligned"
  case "$route" in
    already) ;;
    cached)
      seed_session_marker "$WORK" "$marker_tmp" "sid-$mode-$route"
      extra=(TMPDIR="$marker_tmp" CURSOR_SESSION_ID="sid-$mode-$route")
      expected_stdout="fetch-origin: session-cached"
      ;;
    ff)
      advance ff
      expected_stdout="fetch-origin: fast-forward"
      ;;
  esac
  old="$(sha "$WORK" HEAD)"
  origin_before="$(sha "$ORIGIN" main)"
  run_fetch "$WORK" "$mode" ${extra[@]+"${extra[@]}"}
  assert_eq "$run_status" "0" "$label: exit"
  assert_file "$tmpd/out" "$expected_stdout" "$label: stdout"
  has_err "$label" "fetch-origin: committed .pistack/.gitignore"
  check_gitignore_commit "$label" "$old"
  assert_eq "$(sha "$ORIGIN" main)" "$origin_before" "$label: origin must not move"
  # 2回目は HEAD を動かさず、stderr も空
  head_after="$(sha "$WORK" HEAD)"
  run_fetch "$WORK" "$mode" ${extra[@]+"${extra[@]}"}
  assert_eq "$run_status" "0" "$label second: exit"
  assert_eq "$(sha "$WORK" HEAD)" "$head_after" "$label second: HEAD moved"
  [[ ! -s "$tmpd/err" ]] || fail "$label second: stderr should be empty: $(cat "$tmpd/err")"
  [[ "$(wc -l <"$tmpd/out" | tr -d ' ')" == "1" ]] || fail "$label second: stdout must be one line"
done

# 手元（none / resolved）は PdM が pistack-layout.sh を呼ぶ。origin は取得しない。
for mode in none resolved; do
  label="$mode/layout"
  new_pair "a-$mode-layout"
  advance "local-$mode-remote"
  old="$(sha "$WORK" HEAD)"
  origin_before="$(sha "$ORIGIN" main)"
  run_layout "$WORK" ICHY_COMMIT_MODE="$mode"
  assert_eq "$run_status" "0" "$label: exit"
  [[ ! -s "$tmpd/out" ]] || fail "$label: stdout should be empty: $(cat "$tmpd/out")"
  has_err "$label" "pistack-layout: committed .pistack/.gitignore"
  check_gitignore_commit "$label" "$old"
  assert_eq "$(sha "$ORIGIN" main)" "$origin_before" "$label: origin must not move"
  head_after="$(sha "$WORK" HEAD)"
  run_layout "$WORK" ICHY_COMMIT_MODE="$mode"
  assert_eq "$run_status" "0" "$label second: exit"
  assert_eq "$(sha "$WORK" HEAD)" "$head_after" "$label second: HEAD moved"
  [[ ! -s "$tmpd/err" ]] || fail "$label second: stderr should be empty: $(cat "$tmpd/err")"
  [[ ! -s "$tmpd/out" ]] || fail "$label second: stdout should be empty"
done

# merge 経路（pr で分岐したブランチへ取り込む）
new_pair a-pr-merge
git -C "$WORK" switch -q -c feature
printf 'feat\n' >"$WORK/feat.txt"
git -C "$WORK" add feat.txt
git -C "$WORK" commit -qm feat
advance merge-remote
old="$(sha "$WORK" HEAD)"
origin_before="$(sha "$ORIGIN" main)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "pr/merge: exit"
assert_file "$tmpd/out" "fetch-origin: merge" "pr/merge: stdout"
has_err "pr/merge" "fetch-origin: committed .pistack/.gitignore"
check_gitignore_commit "pr/merge" "$old"
[[ "$(git -C "$WORK" cat-file -p HEAD^ | grep -c '^parent ')" == "2" ]] ||
  fail "pr/merge: HEAD^ should be a merge commit"
assert_eq "$(sha "$ORIGIN" main)" "$origin_before" "pr/merge: origin must not move"

# --- AC-013: 既存の .pistack/.gitignore は書き換えない -------------------------

new_pair existing-content
mkdir -p "$WORK/.pistack"
printf 'custom/\n' >"$WORK/.pistack/.gitignore"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "existing content: exit"
assert_file "$tmpd/out" "fetch-origin: already-aligned" "existing content: stdout"
[[ ! -s "$tmpd/err" ]] || fail "existing content: stderr: $(cat "$tmpd/err")"
assert_file "$WORK/.pistack/.gitignore" "custom/" "existing content: changed"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "existing content: HEAD moved"

new_pair existing-empty
mkdir -p "$WORK/.pistack"
: >"$WORK/.pistack/.gitignore"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "existing empty: exit"
[[ ! -s "$tmpd/err" ]] || fail "existing empty: stderr: $(cat "$tmpd/err")"
[[ -f "$WORK/.pistack/.gitignore" && ! -s "$WORK/.pistack/.gitignore" ]] || fail "existing empty: file changed"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "existing empty: HEAD moved"

new_pair existing-broken-link
mkdir -p "$WORK/.pistack"
ln -s missing-target "$WORK/.pistack/.gitignore"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "broken link: exit"
[[ ! -s "$tmpd/err" ]] || fail "broken link: stderr: $(cat "$tmpd/err")"
[[ -L "$WORK/.pistack/.gitignore" ]] || fail "broken link: symlink was replaced"
assert_eq "$(readlink "$WORK/.pistack/.gitignore")" "missing-target" "broken link: target changed"
[[ ! -e "$WORK/.pistack/missing-target" ]] || fail "broken link: target was created"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "broken link: HEAD moved"

# --- AC-014: 先端にある .pistack/.gitignore を使う -----------------------------

new_pair tip-gitignore
mkdir -p "$ORIGIN/.pistack"
printf 'tmp/\n# custom\n' >"$ORIGIN/.pistack/.gitignore"
git -C "$ORIGIN" add .pistack/.gitignore
git -C "$ORIGIN" commit -qm add-gitignore
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "tip gitignore: exit"
assert_file "$tmpd/out" "fetch-origin: fast-forward" "tip gitignore: stdout"
[[ ! -s "$tmpd/err" ]] || fail "tip gitignore: stderr: $(cat "$tmpd/err")"
assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "tip gitignore: extra commit created"
assert_file "$WORK/.pistack/.gitignore" $'tmp/\n# custom' "tip gitignore: content"

# --- AC-015: 無視されていてもファイルは作り、Git は動かさない -------------------

for pat in '.pistack/' '/.pistack/' '.pistack/*'; do
  for tracked in 0 1; do
    label="ignored $pat tracked=$tracked"
    suffix="$(printf '%s' "$pat" | tr -c 'a-z' '_')"
    ORIGIN="$tmpd/ign-$tracked-$suffix/origin"
    WORK="$tmpd/ign-$tracked-$suffix/work"
    git init -q -b main "$ORIGIN"
    ident "$ORIGIN"
    printf 'base\n' >"$ORIGIN/file.txt"
    printf '%s\n' "$pat" >"$ORIGIN/.gitignore"
    if [[ "$tracked" == "1" ]]; then
      mkdir -p "$ORIGIN/.pistack/sessions"
      printf 'tracked\n' >"$ORIGIN/.pistack/sessions/x.md"
      git -C "$ORIGIN" add -f .pistack/sessions/x.md
    fi
    git -C "$ORIGIN" add file.txt .gitignore
    git -C "$ORIGIN" commit -qm base
    git clone -q "$ORIGIN" "$WORK"
    ident "$WORK"
    head_before="$(sha "$WORK" HEAD)"
    index_before="$(git -C "$WORK" ls-files -s)"
    run_fetch "$WORK" pr
    assert_eq "$run_status" "0" "$label: exit"
    assert_file "$tmpd/out" "fetch-origin: already-aligned" "$label: stdout"
    [[ ! -s "$tmpd/err" ]] || fail "$label: stderr: $(cat "$tmpd/err")"
    assert_file "$WORK/.pistack/.gitignore" "tmp/" "$label: content"
    assert_eq "$(sha "$WORK" HEAD)" "$head_before" "$label: HEAD moved"
    assert_eq "$(git -C "$WORK" ls-files -s)" "$index_before" "$label: index changed"
  done
done

# --- AC-016: 既存のステージ・未ステージ・未追跡を保ち、gitignore だけをコミット ---

new_pair other-changes
printf 'a1\n' >"$ORIGIN/a.txt"
printf 'b1\n' >"$ORIGIN/b.txt"
git -C "$ORIGIN" add a.txt b.txt
git -C "$ORIGIN" commit -qm files
git -C "$WORK" pull -q --ff-only
printf 'a2\n' >>"$WORK/a.txt"
git -C "$WORK" add a.txt
printf 'b2\n' >>"$WORK/b.txt"
printf 'c\n' >"$WORK/c.txt"
status_before="$(git -C "$WORK" status --porcelain=v1)"
head_before="$(sha "$WORK" HEAD)"
staged_a="$(sha "$WORK" :a.txt)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "other changes: exit"
assert_eq "$(git -C "$WORK" show --name-only --format= HEAD)" ".pistack/.gitignore" "other changes: commit files"
assert_eq "$(sha "$WORK" HEAD^)" "$head_before" "other changes: parent"
assert_eq "$(git -C "$WORK" status --porcelain=v1 | grep -v '^?? \.pistack/' || true)" "$status_before" "other changes: status changed"
assert_eq "$(sha "$WORK" :a.txt)" "$staged_a" "other changes: staged content changed"
[[ "$(cat "$WORK/c.txt")" == "c" ]] || fail "other changes: untracked content changed"

# --- AC-017: detached HEAD とコミット失敗 ------------------------------------

new_pair detached-head
git -C "$WORK" switch -q --detach
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "detached: exit"
assert_file "$tmpd/out" "fetch-origin: already-aligned" "detached: stdout"
assert_file "$tmpd/err" "fetch-origin: .pistack/.gitignore was not committed: detached HEAD" "detached: stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "detached: HEAD moved"
assert_file "$WORK/.pistack/.gitignore" "tmp/" "detached: content"
[[ -z "$(git -C "$WORK" diff --cached --name-only)" ]] || fail "detached: file should not stay staged"

new_pair hook-failure
printf '#!/bin/sh\nexit 1\n' >"$WORK/.git/hooks/pre-commit"
chmod +x "$WORK/.git/hooks/pre-commit"
head_before="$(sha "$WORK" HEAD)"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "hook failure: exit"
assert_file "$tmpd/out" "fetch-origin: already-aligned" "hook failure: stdout"
assert_file "$tmpd/err" "fetch-origin: .pistack/.gitignore was not committed: commit failed" "hook failure: stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "hook failure: HEAD moved"
assert_file "$WORK/.pistack/.gitignore" "tmp/" "hook failure: content"
[[ -z "$(git -C "$WORK" diff --cached --name-only)" ]] || fail "hook failure: file should not stay staged"
[[ -z "$(git -C "$WORK" ls-files -- .pistack/.gitignore)" ]] || fail "hook failure: file should not be in the index"

# --- コミット中の TERM / INT: ステージもロックも残さず、次の起動を止めない ---------

# 本物のコミットを実行し、終わってから呼び出し元へ FAKE_GIT_SIGNAL を送る。
wrap="$tmpd/git-wrap-commit-signal"
mkdir -p "$wrap"
real_git="$(command -v git)"
cat >"$wrap/git" <<'WRAP'
#!/usr/bin/env bash
if [[ " $* " == *" commit "* && ! -e "$FAKE_GIT_MARKER" ]]; then
  : >"$FAKE_GIT_MARKER"
  rc=0
  "$REAL_GIT" "$@" || rc=$?
  kill -"$FAKE_GIT_SIGNAL" "$PPID"
  sleep 0.2
  exit "$rc"
fi
exec "$REAL_GIT" "$@"
WRAP
chmod +x "$wrap/git"

# claim と index のロック、claim の退避が残っていない。
check_no_locks() { # <label>
  local left
  left="$(find "$WORK/.git" "$WORK/.pistack" \( -name '*.lock' -o -name '*.lock.steal' -o -name 'save.*' \) -print)"
  assert_eq "$left" "" "$1: locks left"
}

for sig_case in TERM:143 INT:130; do
  sig="${sig_case%%:*}"
  want="${sig_case#*:}"

  # claims は、手元の claim を退避してロックを取る fast-forward の経路。
  for route in already ff claims; do
    label="$sig in commit/$route"
    new_pair "$sig-in-commit-$route"
    # フックの親は git commit。グループにシグナルが届いたときと同じく、コミットの途中で終わらせる。
    printf '#!/bin/sh\nkill -%s "$PPID"\nsleep 1\nexit 1\n' "$sig" >"$WORK/.git/hooks/pre-commit"
    chmod +x "$WORK/.git/hooks/pre-commit"
    expected_status="?? .pistack/.gitignore"
    case "$route" in
      already) ;;
      ff) advance "before-$sig" ;;
      claims)
        mkdir -p "$ORIGIN/.pistack/claims" "$WORK/.pistack/claims"
        printf 'remote\n' >"$ORIGIN/.pistack/claims/x.claim"
        git -C "$ORIGIN" add .pistack/claims/x.claim
        advance "before-$sig"
        printf 'local\n' >"$WORK/.pistack/claims/x.claim"
        expected_status=" M .pistack/claims/x.claim"$'\n'"$expected_status"
        ;;
    esac
    head_expected="$(sha "$ORIGIN" HEAD)"
    marker="$tmpd/commit-$sig-marker-$route"
    run_fetch "$WORK" pr PATH="$wrap:$PATH" REAL_GIT="$real_git" FAKE_GIT_MARKER="$marker" FAKE_GIT_SIGNAL="$sig"
    [[ -f "$marker" ]] || fail "$label: fake git did not intercept commit"
    assert_eq "$run_status" "$want" "$label: exit"
    assert_eq "$(sha "$WORK" HEAD)" "$head_expected" "$label: HEAD"
    assert_eq "$(git -C "$WORK" status --porcelain=v1 --untracked-files=all)" "$expected_status" "$label: status"
    assert_file "$WORK/.pistack/.gitignore" "tmp/" "$label: content"
    [[ "$route" != "claims" ]] || assert_file "$WORK/.pistack/claims/x.claim" "local" "$label: claim"
    check_no_locks "$label"
    advance "after-$sig"
    run_fetch "$WORK" pr
    assert_eq "$run_status" "0" "$label next: exit ($(cat "$tmpd/err"))"
    assert_file "$tmpd/out" "fetch-origin: fast-forward" "$label next: stdout"
    assert_eq "$(sha "$WORK" HEAD)" "$(sha "$ORIGIN" HEAD)" "$label next: HEAD"
  done

  # コミットが済んでから届いたシグナルでは、コミットを戻さない。
  label="$sig after commit"
  new_pair "$sig-after-commit"
  old="$(sha "$WORK" HEAD)"
  marker="$tmpd/commit-$sig-marker-after"
  run_fetch "$WORK" pr PATH="$wrap:$PATH" REAL_GIT="$real_git" FAKE_GIT_MARKER="$marker" FAKE_GIT_SIGNAL="$sig"
  [[ -f "$marker" ]] || fail "$label: fake git did not intercept commit"
  assert_eq "$run_status" "$want" "$label: exit"
  check_gitignore_commit "$label" "$old"
  assert_eq "$(git -C "$WORK" status --porcelain=v1)" "" "$label: status"
  check_no_locks "$label"
done

# 手元の開発環境では pistack-layout.sh が旧データを移し、origin が無くても止めない。
new_pair local-layout
git -C "$WORK" remote remove origin
mkdir -p "$WORK/.pistack/runs/20261201-000000-1"
printf 'old\n' >"$WORK/.pistack/runs/20261201-000000-1/queue"
old="$(sha "$WORK" HEAD)"
run_layout "$WORK"
assert_eq "$run_status" "0" "local layout: exit"
[[ ! -s "$tmpd/out" ]] || fail "local layout: stdout should be empty"
has_err "local layout" "pistack-layout: moved .pistack/runs to .pistack/tmp/runs"
check_gitignore_commit "local layout" "$old"

# fetch-origin.sh を手元で直接実行しても、origin は取得せずレイアウトも行わない。
new_pair local-fetch-skip
mkdir -p "$WORK/.pistack/runs/20261201-000000-1"
printf 'old\n' >"$WORK/.pistack/runs/20261201-000000-1/queue"
old="$(sha "$WORK" HEAD)"
run_fetch "$WORK" resolved
assert_eq "$run_status" "0" "local fetch skip: exit"
assert_file "$tmpd/out" "fetch-origin: skipped" "local fetch skip: stdout"
[[ ! -s "$tmpd/err" ]] || fail "local fetch skip: stderr should be empty: $(cat "$tmpd/err")"
[[ ! -e "$WORK/.pistack/.gitignore" ]] || fail "local fetch skip: .pistack/.gitignore was created"
assert_file "$WORK/.pistack/runs/20261201-000000-1/queue" "old" "local fetch skip: old data moved"
assert_eq "$(sha "$WORK" HEAD)" "$old" "local fetch skip: HEAD moved"

# pistack-layout.sh 経由のコミット中の TERM / INT: ステージもロックも残さず、次の起動を止めない
for sig_case in TERM:143 INT:130; do
  sig="${sig_case%%:*}"
  want="${sig_case#*:}"
  label="$sig in layout commit"
  new_pair "$sig-in-layout-commit"
  printf '#!/bin/sh\nkill -%s "$PPID"\nsleep 1\nexit 1\n' "$sig" >"$WORK/.git/hooks/pre-commit"
  chmod +x "$WORK/.git/hooks/pre-commit"
  head_before="$(sha "$WORK" HEAD)"
  marker="$tmpd/commit-$sig-marker-layout"
  run_layout "$WORK" PATH="$wrap:$PATH" REAL_GIT="$real_git" FAKE_GIT_MARKER="$marker" FAKE_GIT_SIGNAL="$sig"
  [[ -f "$marker" ]] || fail "$label: fake git did not intercept commit"
  assert_eq "$run_status" "$want" "$label: exit"
  assert_eq "$(sha "$WORK" HEAD)" "$head_before" "$label: HEAD"
  assert_eq "$(git -C "$WORK" status --porcelain=v1 --untracked-files=all)" "?? .pistack/.gitignore" "$label: status"
  assert_file "$WORK/.pistack/.gitignore" "tmp/" "$label: content"
  [[ -z "$(git -C "$WORK" diff --cached --name-only)" ]] || fail "$label: file should not stay staged"
  check_no_locks "$label"
done

# サブエージェントからは実行しない。
new_pair layout-subagent
head_before="$(sha "$WORK" HEAD)"
run_layout "$WORK" ICHY_MODE_SUBAGENT=1
assert_eq "$run_status" "1" "layout subagent: exit"
assert_file "$tmpd/err" "pistack-layout: refusing nested layout" "layout subagent: stderr"
assert_eq "$(sha "$WORK" HEAD)" "$head_before" "layout subagent: HEAD moved"
[[ ! -e "$WORK/.pistack/.gitignore" ]] || fail "layout subagent: .pistack/.gitignore was created"

# pistack-layout.sh の引数とリポジトリ外。
mkdir -p "$tmpd/empty"
run_layout "$tmpd/empty"
assert_eq "$run_status" "1" "layout not a repo"
assert_file "$tmpd/err" "pistack-layout: not a git repository" "layout not a repo stderr"
(cd "$WORK" && bash "$LAYOUT" --bogus >"$tmpd/out" 2>"$tmpd/err") && fail "layout bad arg accepted" || ec=$?
assert_eq "$ec" "2" "layout bad arg"
assert_file "$tmpd/err" "pistack-layout: usage" "layout bad arg stderr"
(cd "$WORK" && bash "$LAYOUT" -h >"$tmpd/out" 2>"$tmpd/err") || fail "layout help failed"
grep -qF 'pistack-layout.sh' "$tmpd/out" || fail "layout help should show the command"

# --- AC-018: 失敗して止まるときは作らず、旧データも移さない ---------------------

new_pair fetch-fail-layout
mkdir -p "$WORK/.pistack/runs/20261201-000000-1"
printf 'old\n' >"$WORK/.pistack/runs/20261201-000000-1/queue"
git -C "$WORK" remote set-url origin "$tmpd/does-not-exist"
run_fetch "$WORK" pr
assert_eq "$run_status" "1" "fetch failure: exit"
assert_file "$tmpd/err" "fetch-origin: fetch failed" "fetch failure: stderr"
[[ ! -e "$WORK/.pistack/.gitignore" ]] || fail "fetch failure: .pistack/.gitignore was created"
assert_file "$WORK/.pistack/runs/20261201-000000-1/queue" "old" "fetch failure: old data moved"
[[ ! -e "$WORK/.pistack/tmp" ]] || fail "fetch failure: tmp was created"

new_pair dirty-layout
advance remote
mkdir -p "$WORK/.pistack/runs/20261201-000000-1"
printf 'old\n' >"$WORK/.pistack/runs/20261201-000000-1/queue"
printf 'local\n' >>"$WORK/file.txt"
run_fetch "$WORK" pr
assert_eq "$run_status" "1" "dirty: exit"
assert_file "$tmpd/err" "fetch-origin: uncommitted changes" "dirty: stderr"
[[ ! -e "$WORK/.pistack/.gitignore" ]] || fail "dirty: .pistack/.gitignore was created"
assert_file "$WORK/.pistack/runs/20261201-000000-1/queue" "old" "dirty: old data moved"
[[ ! -e "$WORK/.pistack/tmp" ]] || fail "dirty: tmp was created"

# --- AC-020: 旧データを移し、移した queue と DB が使える ----------------------

new_pair migrate
# 旧 DB を resource-lock.sh で作ってから旧パスへ置く。
dbgen="$tmpd/dbgen"
mkdir -p "$dbgen"
(cd "$dbgen" && env -u PI_SESSION_ID -u CURSOR_SESSION_ID bash "$RL" acquire --resource db --pid "$$" >/dev/null)
mkdir -p "$WORK/.pistack/db" "$WORK/.pistack/runs/20261201-000000-1" "$WORK/.pistack/sessions"
cp "$dbgen/.pistack/tmp/db/locks.db" "$WORK/.pistack/db/locks.db"
printf 'version=1\npending\t0\told-task\tOld Task\n' >"$WORK/.pistack/runs/20261201-000000-1/queue"
printf 'hidden\n' >"$WORK/.pistack/runs/.hidden"
printf -- '---\ntitle: "Old Task"\nstatus: ready\n---\n' >"$WORK/.pistack/sessions/2026-12-01-old-task-001-ASK.md"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "migrate: exit"
assert_file "$tmpd/out" "fetch-origin: already-aligned" "migrate: stdout"
has_err "migrate" "fetch-origin: committed .pistack/.gitignore"
has_err "migrate" "fetch-origin: moved .pistack/runs to .pistack/tmp/runs"
has_err "migrate" "fetch-origin: moved .pistack/db to .pistack/tmp/db"
[[ ! -e "$WORK/.pistack/runs" ]] || fail "migrate: old runs remains"
[[ ! -e "$WORK/.pistack/db" ]] || fail "migrate: old db remains"
assert_file "$WORK/.pistack/tmp/runs/20261201-000000-1/queue" $'version=1\npending\t0\told-task\tOld Task' "migrate: queue content"
assert_file "$WORK/.pistack/tmp/runs/.hidden" "hidden" "migrate: hidden file content"
[[ -f "$WORK/.pistack/tmp/db/locks.db" ]] || fail "migrate: locks.db missing"
assert_eq "$(stat -c '%a' "$WORK/.pistack/tmp")" "700" "migrate: tmp mode"
assert_eq "$(stat -c '%a' "$WORK/.pistack/tmp/runs")" "700" "migrate: tmp/runs mode"
assert_eq "$(stat -c '%a' "$WORK/.pistack/tmp/db")" "700" "migrate: tmp/db mode"

# 移した DB の生きた行は、resource-lock で競合として扱われる。
set +e
(cd "$WORK" && env -u PI_SESSION_ID -u CURSOR_SESSION_ID ICHY_TEST_LOCK_TIMEOUT=1 bash "$RL" acquire --resource db --pid "$$" >"$tmpd/out" 2>"$tmpd/err")
ec=$?
set -e
[[ "$ec" -eq 124 ]] || fail "migrate: migrated DB row should conflict (exit $ec: $(cat "$tmpd/err"))"

# 移した queue を ichy-durable で実行できる。
fake_pi="$tmpd/fake-pi.sh"
printf '#!/usr/bin/env bash\nrm -f %q\nexit 0\n' "$WORK/.pistack/sessions/2026-12-01-old-task-001-ASK.md" >"$fake_pi"
chmod +x "$fake_pi"
mkdir -p "$tmpd/home" "$tmpd/durable-tmp"
if ! (cd "$WORK" && env HOME="$tmpd/home" TMPDIR="$tmpd/durable-tmp" ICHY_PI="$fake_pi" bash "$DURABLE" --mode payg --queue 20261201-000000-1 >"$tmpd/dout" 2>"$tmpd/derr"); then
  fail "migrate: ichy-durable could not run the moved queue: $(cat "$tmpd/derr")"
fi
grep -q $'done\t' "$WORK/.pistack/tmp/runs/20261201-000000-1/queue" ||
  fail "migrate: moved queue task is not done: $(cat "$WORK/.pistack/tmp/runs/20261201-000000-1/queue")"

# --- AC-021: 同名がある項目は残し、ほかは移す -----------------------------------

new_pair name-exists-runs
mkdir -p "$WORK/.pistack/tmp/runs/20261201-000000-1" "$WORK/.pistack/runs/20261201-000000-1" "$WORK/.pistack/runs/other"
printf 'dest\n' >"$WORK/.pistack/tmp/runs/20261201-000000-1/queue"
printf 'old\n' >"$WORK/.pistack/runs/20261201-000000-1/queue"
printf 'other\n' >"$WORK/.pistack/runs/other/queue"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "name exists runs: exit"
has_err "name exists runs" "fetch-origin: .pistack/runs was not moved: name exists"
assert_file "$WORK/.pistack/tmp/runs/20261201-000000-1/queue" "dest" "name exists runs: destination changed"
assert_file "$WORK/.pistack/runs/20261201-000000-1/queue" "old" "name exists runs: old conflict changed"
assert_file "$WORK/.pistack/tmp/runs/other/queue" "other" "name exists runs: other item not moved"
[[ ! -e "$WORK/.pistack/runs/other" ]] || fail "name exists runs: moved item still in old dir"

new_pair name-exists-db
mkdir -p "$WORK/.pistack/tmp/db" "$WORK/.pistack/db"
printf 'dest\n' >"$WORK/.pistack/tmp/db/locks.db"
printf 'old\n' >"$WORK/.pistack/db/locks.db"
printf 'other\n' >"$WORK/.pistack/db/other"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "name exists db: exit"
has_err "name exists db" "fetch-origin: .pistack/db was not moved: name exists"
assert_file "$WORK/.pistack/tmp/db/locks.db" "dest" "name exists db: destination changed"
assert_file "$WORK/.pistack/db/locks.db" "old" "name exists db: old conflict changed"
assert_file "$WORK/.pistack/tmp/db/other" "other" "name exists db: other item not moved"

# --- AC-022: 使用中・追跡・symlink は移さず、死んだロックでは移す ----------------

HOST="$(bash -c "source '$CLAIM'; claim_self_host")"

new_pair in-use-runs
mkdir -p "$WORK/.pistack/runs/.acquire-runner.lock" "$WORK/.pistack/runs/r1" "$WORK/.pistack/db"
printf 'pid=%s\nhost=%s\n' "$$" "$HOST" >"$WORK/.pistack/runs/.acquire-runner.lock/meta"
printf 'q\n' >"$WORK/.pistack/runs/r1/queue"
printf 'db\n' >"$WORK/.pistack/db/locks.db"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "in use runs: exit"
has_err "in use runs" "fetch-origin: .pistack/runs was not moved: in use"
has_err "in use runs" "fetch-origin: moved .pistack/db to .pistack/tmp/db"
assert_file "$WORK/.pistack/runs/r1/queue" "q" "in use runs: old runs changed"
[[ -d "$WORK/.pistack/runs/.acquire-runner.lock" ]] || fail "in use runs: live lock was removed"
assert_file "$WORK/.pistack/tmp/db/locks.db" "db" "in use runs: db was not moved"

new_pair in-use-db
mkdir -p "$WORK/.pistack/db" "$WORK/.pistack/runs/r1"
printf 'journal\n' >"$WORK/.pistack/db/locks.db-journal"
printf 'db\n' >"$WORK/.pistack/db/locks.db"
printf 'q\n' >"$WORK/.pistack/runs/r1/queue"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "in use db: exit"
has_err "in use db" "fetch-origin: .pistack/db was not moved: in use"
has_err "in use db" "fetch-origin: moved .pistack/runs to .pistack/tmp/runs"
assert_file "$WORK/.pistack/db/locks.db-journal" "journal" "in use db: old db changed"
assert_file "$WORK/.pistack/tmp/runs/r1/queue" "q" "in use db: runs was not moved"

# 追跡ファイルを含む兄弟ディレクトリ
ORIGIN="$tmpd/tracked-old/origin"
WORK="$tmpd/tracked-old/work"
git init -q -b main "$ORIGIN"
ident "$ORIGIN"
printf 'base\n' >"$ORIGIN/file.txt"
mkdir -p "$ORIGIN/.pistack/runs"
printf 'tracked\n' >"$ORIGIN/.pistack/runs/tracked.txt"
git -C "$ORIGIN" add file.txt .pistack/runs/tracked.txt
git -C "$ORIGIN" commit -qm base
git clone -q "$ORIGIN" "$WORK"
ident "$WORK"
printf 'extra\n' >"$WORK/.pistack/runs/extra.txt"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "tracked files: exit"
has_err "tracked files" "fetch-origin: .pistack/runs was not moved: tracked files"
assert_file "$WORK/.pistack/runs/tracked.txt" "tracked" "tracked files: tracked file changed"
assert_file "$WORK/.pistack/runs/extra.txt" "extra" "tracked files: extra file changed"
[[ ! -e "$WORK/.pistack/tmp/runs" ]] || fail "tracked files: tmp/runs should not be created"

new_pair old-symlink
mkdir -p "$WORK/.pistack" "$tmpd/old-target"
printf 'target\n' >"$tmpd/old-target/file"
ln -s "$tmpd/old-target" "$WORK/.pistack/runs"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "old symlink: exit"
has_err "old symlink" "fetch-origin: .pistack/runs was not moved: not a directory"
[[ -L "$WORK/.pistack/runs" ]] || fail "old symlink: link was replaced"
assert_file "$tmpd/old-target/file" "target" "old symlink: target changed"
[[ ! -e "$WORK/.pistack/tmp/runs" ]] || fail "old symlink: tmp/runs should not be created"

new_pair old-dead-lock
( exit 0 ) &
dead=$!
wait "$dead" || true
mkdir -p "$WORK/.pistack/runs/.acquire-runner.lock" "$WORK/.pistack/runs/r1"
printf 'pid=%s\nhost=%s\n' "$dead" "$HOST" >"$WORK/.pistack/runs/.acquire-runner.lock/meta"
printf 'q\n' >"$WORK/.pistack/runs/r1/queue"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "dead lock: exit"
has_err "dead lock" "fetch-origin: moved .pistack/runs to .pistack/tmp/runs"
[[ ! -e "$WORK/.pistack/runs" ]] || fail "dead lock: old runs remains"
assert_file "$WORK/.pistack/tmp/runs/r1/queue" "q" "dead lock: queue not moved"
[[ ! -e "$WORK/.pistack/tmp/runs/.acquire-runner.lock" ]] || fail "dead lock: stale lock was moved"

new_pair tmp-symlink
mkdir -p "$WORK/.pistack/runs/r1" "$tmpd/tmp-target"
printf 'q\n' >"$WORK/.pistack/runs/r1/queue"
ln -s "$tmpd/tmp-target" "$WORK/.pistack/tmp"
run_fetch "$WORK" pr
assert_eq "$run_status" "0" "tmp symlink: exit"
has_err "tmp symlink" "fetch-origin: .pistack/runs was not moved: move failed"
assert_file "$WORK/.pistack/runs/r1/queue" "q" "tmp symlink: old data changed"
assert_eq "$(find "$tmpd/tmp-target" -mindepth 1 | wc -l | tr -d ' ')" "0" "tmp symlink: wrote through link"

echo "test-pistack-layout: OK"
