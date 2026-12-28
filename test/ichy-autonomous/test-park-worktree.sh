#!/usr/bin/env bash
# park-worktree.sh の退避・復元と、できないときの理由・終了コード・作業ツリーの不変を一時リポジトリで確かめる単体テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PARK="${PARK_UNDER_TEST:-$ROOT/skills/ichy-autonomous/scripts/park-worktree.sh}"

unset ICHY_MODE_SUBAGENT GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-park-worktree: FAIL: $*" >&2
  exit 1
}

export HOME="$tmpd/home"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
git config --global protocol.file.allow always

KEY="20261224-230000-1/01"

run_park() { # <expected exit> <args...> ; sets out
  local want="$1" ec=0
  shift
  out="$(bash "$PARK" "$@" 2>"$tmpd/err")" || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "$label: $1 exited $ec, expected $want: $out $(cat "$tmpd/err")"
}

value() { # <key>
  sed -n "s/^$1=//p" <<<"$out"
}

save() { # <expected exit> ; uses the baseline taken by new_repo or baseline
  run_park "$1" save --key "$KEY" --slug "題名-slug" --base-head "$base_head" --base-ref "$base_ref"
}

baseline() {
  run_park 0 baseline
  base_head="$(value head)"
  base_ref="$(value ref)"
  base_clean="$(value clean)"
}

# 既定は pistack の .gitignore と同じ形（claims と runs を無視し、sessions は追跡する）
PISTACK_IGNORE=$'/.pistack/claims/\n/.pistack/runs/'
new_repo() { # <label> [.gitignore に足す行] [.git/info/exclude に足す行] ; makes a repository, enters it and takes the baseline
  label="$1"
  cd "$tmpd"
  repo="$(mktemp -d "$tmpd/repo.XXXXXX")"
  cd "$repo"
  git init -q
  printf 'one\ntwo\nthree\n' >file
  printf 'delete me\n' >gone
  printf '%s\n' '*.ignored' "${2-$PISTACK_IGNORE}" >.gitignore
  printf '%s\n' "${3:-}" >>.git/info/exclude
  mkdir -p .pistack/sessions .pistack/claims .pistack/runs/r
  printf 'committed session\n' >.pistack/sessions/tracked.md
  git add .
  git add -f .pistack/sessions
  git commit -qm init
  printf 'changed session\n' >.pistack/sessions/tracked.md
  printf 'new session\n' >.pistack/sessions/new.md
  printf 'claim\n' >.pistack/claims/a.claim
  printf 'queue\n' >.pistack/runs/r/queue
  baseline
  [[ "$base_clean" == 1 ]] || fail "$label: .pistack の3つのディレクトリは汚れに数えない"
}

sessions_intact() {
  [[ "$(cat .pistack/sessions/tracked.md)" == "changed session" &&
    "$(cat .pistack/sessions/new.md)" == "new session" &&
    "$(cat .pistack/claims/a.claim)" == "claim" &&
    "$(cat .pistack/runs/r/queue)" == "queue" ]] || fail "$label: session, claim or queue file was changed"
}

snapshot() { # 作業ツリー・index・stash・HEAD の内容を1つの文字列にする
  git status --porcelain=v1 --untracked-files=all
  git diff HEAD
  git diff --cached
  git ls-files -z --others --exclude-standard | xargs -0 cksum
  find .pistack/claims .pistack/runs -type f -exec cksum {} +
  git stash list --format=%H
  git rev-parse HEAD
}

expect_save_blocked() { # <reason> ; exit 1 で、何も変えない
  local before
  before="$(snapshot)"
  save 1
  [[ "$out" == "blocked=$1" ]] || fail "$label: expected blocked=$1, got $out"
  [[ "$(snapshot)" == "$before" ]] || fail "$label: something changed"
}

make_changes() {
  printf 'one\nTWO\nthree\n' >file
  rm gone
  printf 'staged\n' >staged
  git add staged
  mkdir -p dir
  printf 'untracked\n' >dir/untracked
  printf 'keep\n' >x.ignored
}

changes_are_back() {
  [[ "$(cat file)" == $'one\nTWO\nthree' && ! -e gone && "$(cat staged)" == staged &&
    "$(cat dir/untracked)" == untracked && "$(cat x.ignored)" == keep ]] || fail "$label: changes are not back"
}

stash_count() {
  git stash list | wc -l | tr -d ' '
}

# --- 退避して戻す。利用者の entry には触れない ---
new_repo "save and restore"
printf 'user work\n' >file
git stash push -q -m "ichy-durable-parked: mine" -- file
user_sha="$(git rev-parse 'stash@{0}')"
make_changes
save 0
sha="$(value stash)"
[[ "$(git log -1 --format=%s "$sha")" == *"ichy-durable-parked:$KEY 題名-slug" ]] || fail "$label: stash message"
baseline
[[ "$base_clean" == 1 && ! -e staged && ! -e dir && -e gone && -e x.ignored ]] || fail "$label: work tree is not clean"
sessions_intact
git stash push -q --include-untracked -m "another entry" -- .pistack/sessions/new.md
run_park 0 find --key "$KEY"
[[ "$out" == "$sha"$'\t1' ]] || fail "$label: find printed $out"
git stash pop -q
run_park 0 restore --key "$KEY"
[[ "$out" == "restored=$sha" ]] || fail "$label: restore printed $out"
changes_are_back
sessions_intact
[[ "$(git stash list --format=%H)" == "$user_sha" ]] || fail "$label: only the user's entry must remain"
run_park 0 find --key "$KEY"
[[ -z "$out" ]] || fail "$label: find after restore printed $out"
run_park 0 restore --key "$KEY"
[[ "$out" == "restored=none" ]] || fail "$label: restore without an entry printed $out"

# --- .pistack の下が無視されていても、いなくても、退避して戻せる ---
park_and_restore() { # 変更を作って退避し、綺麗なことを確かめて、戻す
  make_changes
  save 0
  [[ "$(value stash)" =~ ^[0-9a-f]{40}$ ]] || fail "$label: save printed $out"
  baseline
  [[ "$base_clean" == 1 && ! -e staged && ! -e dir && -e gone && -e x.ignored ]] || fail "$label: work tree is not clean"
  sessions_intact
  run_park 0 restore --key "$KEY"
  [[ "$out" == restored=* && "$(stash_count)" == 0 ]] || fail "$label: restore printed $out"
  changes_are_back
  sessions_intact
}
new_repo "nothing in .pistack is ignored" ""
park_and_restore
for pattern in .pistack .pistack/ '/.pistack/*' .pistack/runs/ .pistack/sessions/ "$PISTACK_IGNORE"; do
  for place in .gitignore .git/info/exclude; do
    for tracked in 1 0; do
      name="$pattern is ignored in $place (tracked session file: $tracked)"
      if [[ "$place" == .gitignore ]]; then new_repo "$name" "$pattern"; else new_repo "$name" "" "$pattern"; fi
      if [[ "$tracked" == 0 ]]; then
        git rm -rq --cached .pistack
        git commit -qm "no session files"
        baseline
      fi
      park_and_restore
    done
  done
done

# <cwd> の上の階層が無視されている。sessions が symlink である
new_repo "the directory above .pistack is ignored" "/sub/"
mkdir -p sub/.pistack/sessions sub/.pistack/runs
printf 'S\n' >sub/.pistack/sessions/s.md
make_changes
cd sub
save 0
[[ "$(value stash)" =~ ^[0-9a-f]{40}$ && "$(cat .pistack/sessions/s.md)" == S ]] || fail "$label: $out"
run_park 0 restore --key "$KEY"
cd ..
changes_are_back

new_repo "sessions is a symlink"
git rm -rq --cached .pistack
git commit -qm "no session files"
mv .pistack/sessions "$tmpd/linked-sessions"
ln -s "$tmpd/linked-sessions" .pistack/sessions
baseline
[[ "$base_clean" == 1 ]] || fail "$label: the link must not count as a change"
park_and_restore

# --- 変更が無ければ stash を作らない。同じキーの entry が残っていても成功する ---
new_repo "nothing to save"
save 0
[[ "$out" == "stash=none" && "$(stash_count)" == 0 ]] || fail "$label: $out"
make_changes
save 0
save 0
[[ "$out" == "stash=none" && "$(stash_count)" == 1 ]] || fail "$label with an entry: $out"
make_changes
label="an entry with the same key exists"
expect_save_blocked stash-failed

# --- <cwd> が下位のディレクトリで、名前に pathspec の特殊文字があり、git の表示の設定が違う ---
new_repo "subdirectory and user config"
git config log.date iso
git config status.showUntrackedFiles no
sub='sub/a [1]*'
mkdir -p "$sub/.pistack/sessions" "$sub/.pistack/runs/x" "$sub/.pistack/adr" 'sub/a 1x/.pistack/sessions'
printf 'S\n' >"$sub/.pistack/sessions/s.md"
printf 'Q\n' >"$sub/.pistack/runs/x/queue"
rm -r .pistack
git checkout -q -- .pistack
cd "$sub"
baseline
[[ "$base_clean" == 1 ]] || fail "$label: baseline must be clean"
printf 'X\n' >'../a 1x/.pistack/sessions/other.md'
printf 'ADR\n' >.pistack/adr/a.md
printf 'root\n' >../../root-untracked
baseline
[[ "$base_clean" == 0 ]] || fail "$label: status.showUntrackedFiles=no hid an untracked file"
printf 'changed\n' >../../file
save 0
[[ ! -e .pistack/adr/a.md && ! -e ../../root-untracked && ! -e '../a 1x/.pistack/sessions/other.md' ]] ||
  fail "$label: changes outside the three directories must be moved"
[[ "$(cat .pistack/sessions/s.md .pistack/runs/x/queue)" == $'S\nQ' ]] || fail "$label: session files moved"
run_park 0 find --key "$KEY"
[[ "$out" == *$'\t0' ]] || fail "$label: find printed $out"

# 復元の競合。.pistack の中に追跡ファイルが1つも無くても、セッションファイルと queue は消えない
printf 'head side\n' >../../file
git commit -qam "conflicting"
label="conflict with an untracked .pistack"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(stash_count)" == 1 ]] || fail "$label: $out"
baseline
[[ "$base_clean" == 1 && "$(cat ../../file)" == "head side" && ! -e .pistack/adr ]] || fail "$label: not undone"
[[ "$(cat .pistack/sessions/s.md .pistack/runs/x/queue)" == $'S\nQ' ]] || fail "$label: session files were removed"

# --- 退避できない理由。どれも何も変えない ---
new_repo "head-moved"
printf 'x\n' >file
git commit -qam work
make_changes
expect_save_blocked head-moved

# --- 起動時の .pistack/.gitignore の自動コミット1つ分は、head-moved にしない ---
commit_gitignore() { # [内容]
  printf '%s\n' "${1-tmp/}" >.pistack/.gitignore
  git add .pistack/.gitignore
  git commit -qm "chore(pistack): .pistack/.gitignore を追加"
}

new_repo "gitignore commit"
commit_gitignore
make_changes
save 0
[[ "$(value stash)" != "" && "$(stash_count)" == 1 ]] || fail "$label: $out"

new_repo "gitignore commit in a subdirectory"
mkdir -p 'sub dir/.pistack'
cd 'sub dir'
baseline
commit_gitignore
printf 'x\n' >../file
save 0
[[ "$(stash_count)" == 1 ]] || fail "$label: $out"

new_repo "work commit under the gitignore commit"
printf 'x\n' >file
git commit -qam work
commit_gitignore
make_changes
expect_save_blocked head-moved

new_repo "work commit over the gitignore commit"
commit_gitignore
printf 'x\n' >file
git commit -qam work
make_changes
expect_save_blocked head-moved

new_repo "gitignore commit with another file"
printf 'x\n' >file
git add file
commit_gitignore
make_changes
expect_save_blocked head-moved

new_repo "gitignore commit with other content"
commit_gitignore 'sessions/'
make_changes
expect_save_blocked head-moved

new_repo "gitignore commit is a merge"
git checkout -qb side
commit_gitignore
git checkout -q main
git merge -q --no-ff side -m merge
make_changes
expect_save_blocked head-moved

new_repo "gitignore was changed, not added"
commit_gitignore 'sessions/'
baseline
commit_gitignore
make_changes
expect_save_blocked head-moved

new_repo "branch-changed"
git checkout -qb other
make_changes
expect_save_blocked branch-changed

new_repo "git-in-progress"
git checkout -qb side
printf 'side\n' >file
git commit -qam side
git checkout -q main
printf 'main\n' >file
git commit -qam main
baseline
if git merge -q side >/dev/null 2>&1; then
  fail "$label: the merge must conflict"
fi
expect_save_blocked git-in-progress

new_repo "staged-session-files"
make_changes
git add .pistack/sessions/new.md
expect_save_blocked staged-session-files

new_repo "stash-failed"
make_changes
: >.git/index.lock
save 1
rm .git/index.lock
[[ "$out" == "blocked=stash-failed" && "$(stash_count)" == 0 ]] || fail "$label: $out"
changes_are_back

label="not-git"
mkdir "$tmpd/plain"
cd "$tmpd/plain"
run_park 3 baseline
[[ "$out" == "blocked=not-git" ]] || fail "$label: $out"
run_park 3 restore --key "$KEY"
git init -q "$tmpd/unborn"
cd "$tmpd/unborn"
label="no commit yet"
run_park 3 baseline

# --- origin の既定ブランチへの fast-forward、detached、既定ブランチへの切り替えは許す ---
new_repo "fast-forward to origin"
git clone -q --bare "$repo" "$tmpd/origin.git"
git remote add origin "$tmpd/origin.git"
git clone -q "$tmpd/origin.git" "$tmpd/other-clone"
(
  cd "$tmpd/other-clone"
  printf 'upstream\n' >upstream
  git add upstream
  git commit -qm upstream
  git push -q origin main
)
git fetch -q origin
git remote set-head origin main >/dev/null
git merge -q --ff-only origin/main
[[ "$(git rev-parse HEAD)" != "$base_head" ]] || fail "$label: HEAD did not move"
make_changes
save 0
label="gitignore commit after a fast-forward to origin"
git stash drop -q
commit_gitignore
make_changes
save 0
git reset -q --hard origin/main
label="detached at origin"
git stash drop -q
git checkout -q --detach origin/main
make_changes
save 0
label="back on the default branch"
git stash drop -q
git checkout -q -b topic
baseline
git checkout -q main
make_changes
save 0

# --- 退避のあとに変更が残る（サブモジュールの中の変更） ---
new_repo "submodule"
git init -q "$tmpd/subsrc"
(
  cd "$tmpd/subsrc"
  printf 'inner\n' >inner
  git add inner
  git commit -qm inner
)
git submodule --quiet add "$tmpd/subsrc" mod
git commit -qm "add submodule"
baseline
printf 'dirty\n' >mod/inner
save 1
[[ "$out" == "blocked=stash-failed" && "$(stash_count)" == 0 ]] || fail "$label only: $out"
printf 'dirty too\n' >file
save 4
sha="$(value stash)"
[[ "$(value blocked)" == "unclean-after-stash" && "$(git rev-parse 'stash@{0}')" == "$sha" ]] ||
  fail "$label and a file: $out"

# --- 復元の競合。作業ツリーは戻り、entry は残る ---
new_repo "restore conflict in a tracked file"
make_changes
save 0
printf 'one\nother\nthree\n' >file
git commit -qm "same line" -- file
before="$(snapshot)"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" ]] || fail "$label: $out"
sessions_intact

new_repo "restore conflict with an untracked file"
make_changes
save 0
mkdir -p dir
printf 'head side\n' >dir/untracked
git add dir
git commit -qm "same path" -- dir
before="$(snapshot)"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && "$(cat dir/untracked)" == "head side" ]] ||
  fail "$label: $out"
sessions_intact

# --- ステージ済みのセッションファイルは復元を妨げず、ステージも変わらない ---
staged_session_case() { # <expected exit> <label> <退避のあとの処理>
  local before
  new_repo "$2"
  make_changes
  save 0
  eval "$3"
  before="$(git diff --cached; git status --porcelain=v1 -- .pistack)"
  run_park "$1" restore --key "$KEY"
  [[ "$(git diff --cached -- .pistack; git status --porcelain=v1 -- .pistack)" == "$before" ]] ||
    fail "$label: the staged session files changed: $(git status --short)"
  [[ "$1" != 0 ]] || { [[ "$out" == restored=* && "$(stash_count)" == 0 ]] && changes_are_back; } || fail "$label: $out"
  [[ "$1" != 5 ]] || [[ "$out" == blocked=conflict && "$(stash_count)" == 1 && -z "$(git status --porcelain=v1 -- . ':!.pistack')" ]] ||
    fail "$label: $out $(git status --short)"
}
staged_session_case 0 "a new session file is staged" 'git add .pistack/sessions/new.md'
staged_session_case 0 "an edit of a session file is staged" \
  'git add .pistack/sessions/tracked.md; echo more >>.pistack/sessions/tracked.md'
staged_session_case 0 "a session file is removed with git rm" 'git rm -qf .pistack/sessions/tracked.md'
staged_session_case 0 "a session file is renamed" 'git mv .pistack/sessions/tracked.md .pistack/sessions/renamed.md'
# git add -N のファイルがあると、git は apply を断る
staged_session_case 5 "a session file is added with git add -N" 'git add -N .pistack/sessions/new.md'

# --- 作業ツリーが綺麗でない、entry が2件ある ---
new_repo "restore into a dirty tree"
make_changes
save 0
printf 'mine\n' >mine
before="$(snapshot)"
run_park 1 restore --key "$KEY"
[[ "$out" == "blocked=dirty" && "$(snapshot)" == "$before" ]] || fail "$label: $out"

new_repo "two entries with the same key"
for n in 1 2; do
  printf '%s\n' "$n" >file
  git stash push -q -m "ichy-durable-parked:$KEY 題名-slug" -- file
done
before="$(snapshot)"
run_park 1 restore --key "$KEY"
[[ "$out" == "blocked=multiple" && "$(snapshot)" == "$before" ]] || fail "$label: $out"

# --- apply のあとに drop できない ---
fake_git="$tmpd/fake-git"
mkdir -p "$fake_git"
cat >"$fake_git/git" <<EOF
#!/usr/bin/env bash
if [[ "\$1 \${2:-}" == "\$FAKE_GIT_FAIL" || "\$1" == "\$FAKE_GIT_FAIL" ]]; then exit 1; fi
exec "$(command -v git)" "\$@"
EOF
chmod +x "$fake_git/git"
new_repo "drop fails"
make_changes
save 0
real_path="$PATH"
export FAKE_GIT_FAIL="stash drop"
PATH="$fake_git:$PATH"
run_park 4 restore --key "$KEY"
PATH="$real_path"
[[ "$out" == "blocked=drop-failed" && "$(stash_count)" == 1 ]] || fail "$label: $out"
changes_are_back

# 試しの間 (trial) か、本物の apply の直前 (apply) に、ほかのプロセスとして DO を実行する git
cat >"$fake_git/git" <<EOF
#!/usr/bin/env bash
real="$(command -v git)"
[[ " \$* " == *" stash apply "* ]] || exec "\$real" "\$@"
when=apply
[[ -z "\${GIT_INDEX_FILE:-}" ]] || when=trial
if [[ "\$when" == "\$FAKE_GIT_WHEN" ]]; then
  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "\$FAKE_GIT_REPO"
    PATH="$real_path"
    eval "\$FAKE_GIT_DO"
  )
fi
exec "\$real" "\$@"
EOF
restore_while() { # <expected exit> <trial|apply> <ほかのプロセスの処理>
  export FAKE_GIT_WHEN="$2" FAKE_GIT_DO="$3" FAKE_GIT_REPO="$repo"
  PATH="$fake_git:$PATH"
  run_park "$1" restore --key "$KEY"
  PATH="$real_path"
}

# --- 競合すると分かったら apply をしない。その間にほかのプロセスが書いたものは残る ---
new_repo "another writer during a conflict"
printf 'base\n' >unrelated
git add unrelated
git commit -qm unrelated
baseline
make_changes
save 0
printf 'one\nother\nthree\n' >file
git commit -qm "same line" -- file
restore_while 1 trial 'printf "other session\n" >other.txt; git add other.txt; printf "edited\n" >unrelated'
[[ "$out" == "blocked=dirty" && "$(stash_count)" == 1 ]] || fail "$label: $out"
[[ "$(git status --porcelain=v1 -- . ':!.pistack')" == $'A  other.txt\n M unrelated' && "$(cat file)" == $'one\nother\nthree' &&
  "$(cat other.txt unrelated)" == $'other session\nedited' ]] || fail "$label: $(git status --short)"
sessions_intact
git rm -qf other.txt
git checkout -q -- unrelated
restore_while 5 apply 'echo "the apply must not run" >applied'
[[ "$out" == "blocked=conflict" && ! -e applied ]] || fail "$label, again: $out"

# --- 試しの間に、entry のパスへほかのプロセスが書いたら、apply をせずに dirty ---
for edit in 'printf "mine\n" >>file' 'printf "mine\n" >staged' 'mkdir dir; printf "mine\n" >dir/untracked'; do
  new_repo "another writer at a path of the entry during the trial: $edit"
  make_changes
  save 0
  restore_while 1 trial "$edit"
  [[ "$out" == "blocked=dirty" && "$(stash_count)" == 1 ]] || fail "$label: $out"
  want="$(git status --porcelain=v1 --untracked-files=all -- . ':!.pistack')"
  [[ "$(wc -l <<<"$want" | tr -d ' ')" == 1 && "$(cat "${want:3}")" == *mine ]] || fail "$label: $want"
  sessions_intact
done

new_repo "an ignored file appears during the trial"
printf 'from the task\n' >build
git add build
save 0
printf 'build\n' >>.gitignore
git commit -qm ignore -- .gitignore
restore_while 5 trial 'printf "precious\n" >build'
[[ "$out" == "blocked=conflict" && "$(stash_count)" == 1 && "$(cat build)" == precious ]] || fail "$label: $out"

new_repo "HEAD moves during the trial"
make_changes
save 0
restore_while 5 trial 'printf "head side\n" >file; git commit -qm "same file" -- file'
[[ "$out" == "blocked=conflict" && "$(stash_count)" == 1 && "$(cat file)" == "head side" &&
  -z "$(git status --porcelain=v1 -- . ':!.pistack')" ]] || fail "$label: $out $(git status --short)"

# --- それでも apply の直前に書かれて git が断ったら、何も消さない ---
for edit in 'printf "mine\n" >>file' 'mkdir dir; printf "mine\n" >dir/untracked'; do
  new_repo "another writer right before the apply: $edit"
  make_changes
  save 0
  restore_while 4 apply "$edit; printf 'other session\n' >other.txt; git add other.txt"
  [[ "$out" == "blocked=undo-failed" && "$(stash_count)" == 1 && "$(git show :other.txt)" == "other session" ]] ||
    fail "$label: $out"
  [[ "$(cat file dir/untracked)" == *mine* ]] || fail "$label: the change of the other writer is gone"
  sessions_intact
done

new_repo "git refuses the apply because of an edit that git status does not show"
make_changes
git reset -q
rm -r dir staged
save 0
git update-index --assume-unchanged file
printf 'mine\n' >>file
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(stash_count)" == 1 && "$(cat file)" == $'one\ntwo\nthree\nmine' && -e gone ]] ||
  fail "$label: $out"

# --- 試しの apply が競合ではない理由で落ちたら、書くパスが分からないので apply をしない ---
new_repo "the trial fails: a required filter with a relative path"
mkdir src tools
printf '%s\n' 1 2 3 4 5 >src/a
printf '#!/bin/sh\nexec cat\n' >tools/f
chmod +x tools/f
printf 'file filter=rel\n' >.gitattributes
git config filter.rel.clean cat
git config filter.rel.smudge ./tools/f
git config filter.rel.required true
git add src tools .gitattributes
git commit -qm filter
baseline
printf 'one\ntwo\nthree\nt\n' >file
printf 'n\n' >src/new
git add src/new
save 0
git mv src lib
printf 'lib/new\n' >>.gitignore
git commit -qm rename -- src lib .gitignore
printf 'precious\n' >lib/new
before="$(snapshot)"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && "$(cat lib/new)" == precious && "$(stash_count)" == 1 ]] ||
  fail "$label: $out $(git status --short)"

# HEAD がファイルの名前を変えていると、apply は entry に無い新しい名前へ書く
new_repo "restore conflict in a file renamed in HEAD"
printf '%s\n' 1 2 3 4 5 6 7 8 >numbers
git add numbers
git commit -qm numbers
baseline
printf '%s\n' 1 2 3 stash 5 6 7 8 >numbers
printf 'extra\n' >extra
save 0
git mv numbers renamed
printf '%s\n' 1 2 3 head 5 6 7 8 >renamed
git commit -qm rename -- numbers renamed
before="$(snapshot)"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" ]] || fail "$label: $out $(git status --short)"
sessions_intact

new_repo "HEAD renames a file and adds the untracked one"
printf '%s\n' 1 2 3 4 5 >numbers
git add numbers
git commit -qm numbers
baseline
printf '%s\n' 1 2 3 4 5 6 >numbers
printf 'extra\n' >extra
save 0
git mv numbers renamed
printf 'head side\n' >extra
git add extra
git commit -qm rename -- numbers renamed extra
before="$(snapshot)"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" ]] || fail "$label: $out $(git status --short)"

# --- git は、entry にも HEAD にも無い名前へ書き、entry に無いファイルも動かす。競合したら、そのどれも変わらない ---
commit_all() { # <message>
  git add -A -- . ':!.pistack'
  git commit -qm "$1"
}
undone_case() { # <label> <元の状態> <タスクの変更> <HEAD の変更>
  new_repo "$1"
  mkdir src
  printf '%s\n' 1 2 3 4 5 >src/a
  printf '%s\n' 6 7 8 9 0 >src/b
  eval "$2"
  commit_all base
  baseline
  eval "$3"
  save 0
  [[ -n "$(value stash)" ]] || fail "$label: nothing was saved"
  eval "$4"
  commit_all head
  before="$(snapshot)"
  run_park 5 restore --key "$KEY"
  [[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && "$(stash_count)" == 1 ]] ||
    fail "$label: $out $(git status --short)"
  [[ -z "$(find . -name .git -prune -o -type d -empty -print)" ]] || fail "$label: an empty directory is left"
  sessions_intact
}
undone_case "HEAD renames a directory, the entry has new files in it" : \
  'echo n >src/new; echo n2 >"src/な [1]* 前"; git add src' 'git mv src lib'
undone_case "the entry renames a directory, HEAD has a new file in it" : \
  'git mv src lib' 'echo n >src/new'
undone_case "HEAD turns a file into a directory" : \
  'echo t >>file' 'rm file; mkdir file; echo x >file/x'
undone_case "the entry turns a file into a directory" : \
  'rm file; mkdir file; echo x >file/x; git add -A file' 'echo h >>file'
undone_case "HEAD turns a directory into a file" : \
  'echo t >>src/a' 'rm -r src; echo f >src'
undone_case "the entry turns a directory into a file" : \
  'rm -r src; echo f >src; git add -A src' 'echo h >>src/a'
undone_case "HEAD turns a file into a symlink" : \
  'echo t >>file' 'rm file; ln -s gone file'
undone_case "the entry turns a file into a symlink" : \
  'rm file; ln -s gone file' 'echo h >>file'
undone_case "the name with ~ is taken" : \
  'echo t >>file' 'rm file; mkdir file; echo x >file/x; echo mine >"file~Stashed changes"'
# この設定では、動かしたファイルが未マージにならず、普通にステージされる
undone_case "a clean directory rename next to a conflict" 'git config merge.directoryRenames true' \
  'echo t >file; echo n >src/new; git add src/new' 'echo h >file; git mv src lib'
undone_case "a clean directory rename of the entry next to a conflict" 'git config merge.directoryRenames true' \
  'echo t >file; git mv src lib' 'echo h >file; echo n >src/new'

# ディレクトリの名前の変更にセッションファイルが巻き込まれるなら、apply しない
for renames in conflict true; do
  new_repo "a session file would move along (merge.directoryRenames=$renames)"
  git config merge.directoryRenames "$renames"
  git rm -rq --cached .pistack
  git commit -qm "no session files"
  printf 'config\n' >.pistack/config
  git add .pistack/config
  git commit -qm config
  baseline
  mkdir docs
  git mv .pistack/config docs/config
  save 0
  printf 'new\n' >.pistack/new
  git add .pistack
  git commit -qm "session files"
  before="$(snapshot)"
  run_park 5 restore --key "$KEY"
  [[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" ]] || fail "$label: $out $(git status --short)"
  [[ "$renames" == conflict ]] || grep -F 'would change a session file' "$tmpd/err" >/dev/null || fail "$label: $(cat "$tmpd/err")"
  sessions_intact
done

# コミットせずにステージしただけのセッションファイルも、git は動かす
new_repo "a staged session file would move along"
git config merge.directoryRenames true
git rm -rq --cached .pistack
git commit -qm "no session files"
printf 'config\n' >.pistack/config
git add .pistack/config
git commit -qm config
baseline
mkdir docs
git mv .pistack/config docs/config
save 0
printf 'new\n' >.pistack/new
git add .pistack/new
git commit -qm new
git add .pistack/sessions
before="$(snapshot)"
run_park 5 restore --key "$KEY"
[[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" ]] || fail "$label: $out $(git status --short)"
grep -F 'would change a session file' "$tmpd/err" >/dev/null || fail "$label: $(cat "$tmpd/err")"
sessions_intact

# 無視されたファイルは、上の階層にあっても、ディレクトリの中にあっても、書き込み先が別の名前になっても残す
ignored_case() { # <label> <タスクの変更> <HEAD の変更> <無視されたファイル> <その pattern>
  new_repo "an ignored file $1"
  mkdir src
  printf '%s\n' 1 2 3 4 5 >src/a
  commit_all src
  baseline
  eval "$2"
  save 0
  eval "$3"
  printf '%s\n' "$5" >>.gitignore
  commit_all ignore
  mkdir -p "$(dirname "$4")"
  printf 'precious\n' >"$4"
  before="$(snapshot)"
  run_park 5 restore --key "$KEY"
  [[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && "$(cat "$4")" == precious ]] ||
    fail "$label: $out $(git status --short)"
}
ignored_case "where the entry has a directory" 'mkdir build; echo n >build/x; git add build' : build build
ignored_case "in a directory where the entry has a file" 'echo n >build; git add build' : build/p build
ignored_case "at the name in a renamed directory" 'echo n >src/new; git add src/new' 'git mv src lib' lib/new lib/new
ignored_case "behind a symlink" 'echo n >src/new' 'git mv src lib; ln -s lib src' lib/new lib/new

# 同じ名前の無視されたファイルがあれば、上書きも削除もしない（git はステージ済みの新規ファイルで黙って上書きする）
for staged in 1 0; do
  new_repo "an ignored file is in the way (staged=$staged)"
  printf 'from the task\n' >build
  [[ "$staged" == 0 ]] || git add build
  save 0
  printf 'build\n' >>.gitignore
  git commit -qm ignore -- .gitignore
  printf 'precious\n' >build
  before="$(snapshot)"
  run_park 5 restore --key "$KEY"
  [[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && "$(cat build)" == precious ]] || fail "$label: $out"
done

# --- サブモジュールと入れ子のリポジトリの中は git status に出ない。書くパスにあるか、その上か下なら apply をしない ---
# 退避したあとに repo の中身を作り、復元で何も変わらないことを確かめる
# git 2.49 は、サブモジュールを置き換えた変更を entry に入れても作業ツリーに残し、save が 4 で終わる。
# そのときは、利用者が残りを片付けたのと同じ状態にする
save_submodule() {
  local path
  out="$(bash "$PARK" save --key "$KEY" --slug "題名-slug" --base-head "$base_head" --base-ref "$base_ref" 2>"$tmpd/err")" ||
    [[ "$out" == *"blocked=unclean-after-stash" ]] || fail "$label: save: $out $(cat "$tmpd/err")"
  [[ -n "$(value stash)" && "$(value stash)" != none ]] || fail "$label: nothing was saved"
  is_clean_repo && return 0
  git reset -q
  while IFS= read -r path; do
    rm -rf "./$path"
    git checkout -q -- . ':!.pistack'
    mkdir -p "$path"
  done < <(git ls-files --stage | awk '$1 == 160000 { print $4 }')
  is_clean_repo || fail "$label: not cleaned up: $(git status --short)"
}
is_clean_repo() {
  [[ -z "$(git status --porcelain=v1 -- . ':!.pistack')" ]]
}
nested_case() { # <label> <元の状態> <タスクの変更> <退避のあとの準備> <残るファイル>
  new_repo "$1"
  eval "$2"
  commit_all base
  baseline
  eval "$3"
  save_submodule
  eval "$4"
  printf 'precious\n' >"$5"
  before="$(snapshot)"
  [[ -z "$(git status --porcelain=v1 -- . ':!.pistack')" ]] || fail "$label: the work tree must look clean: $(git status --short)"
  run_park 5 restore --key "$KEY"
  [[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && "$(cat "$5")" == precious && "$(stash_count)" == 1 ]] ||
    fail "$label: $out $(git status --short)"
  sessions_intact
}
git init -q "$tmpd/ignsrc"
(
  cd "$tmpd/ignsrc"
  printf 'ign\n' >.gitignore
  git add .gitignore
  git commit -qm ignore
)
add_sub() { # <path>
  git submodule --quiet add "$tmpd/ignsrc" "$1"
}
drop_sub() { # <path> ; サブモジュールを取り除く
  git rm -qf "$1"
  rm -rf "./$1"
}
check_out='git submodule --quiet update --init'
nested_case "a submodule becomes a file" 'add_sub mod' \
  'drop_sub mod; echo f >mod; git add mod' "$check_out" mod/ign
nested_case "a submodule with a .git directory becomes a file" 'add_sub mod' \
  'drop_sub mod; echo f >mod; git add mod' \
  'rmdir mod; git clone -q "$tmpd/ignsrc" mod' mod/ign
nested_case "a directory with a submodule becomes a file" 'mkdir d; echo k >d/k; add_sub d/mod' \
  'drop_sub d/mod; git rm -rqf d; echo f >d; git add d' "$check_out" d/mod/ign
nested_case "a submodule becomes a directory" 'add_sub mod' \
  'drop_sub mod; mkdir mod; echo f >mod/ign; git add -f mod' "$check_out" mod/ign
nested_case "a submodule becomes a directory with other names" 'add_sub mod' \
  'drop_sub mod; mkdir mod; echo f >mod/new; git add mod' "$check_out" mod/ign
nested_case "files in a submodule that is not checked out" 'add_sub mod' \
  'drop_sub mod; echo f >mod; git add mod' : mod/output
nested_case "a path inside an ignored repository" 'echo b >base' \
  'mkdir build; echo f >build/x; git add build' \
  'echo build >>.gitignore; git commit -qm ignore -- .gitignore; git init -q build; echo x >build/x; git -C build add x; git -C build commit -qm x' \
  build/x
nested_case "a new path inside an ignored repository" 'echo b >base' \
  'mkdir build; echo f >build/new; git add build' \
  'echo build >>.gitignore; git commit -qm ignore -- .gitignore; git init -q build' build/x
nested_case "an ignored repository without a commit below the path" 'echo b >base' \
  'echo f >build; git add build' \
  'echo build >>.gitignore; git commit -qm ignore -- .gitignore; mkdir build; git init -q build/r' build/r/x

new_repo "a submodule that is not checked out becomes a file"
add_sub mod
commit_all base
baseline
drop_sub mod
printf 'f\n' >mod
git add mod
save_submodule
run_park 0 restore --key "$KEY"
[[ "$out" == restored=* && "$(cat mod)" == f && "$(stash_count)" == 0 ]] || fail "$label: $out"

# --- 空のディレクトリは git status に出ないが、git は未追跡ファイルを戻せない。先に分かれば何も変えない ---
for empty in extra src/empty; do
  new_repo "an empty directory is in the way ($empty)"
  mkdir src
  printf 'a\n' >src/a
  commit_all src
  baseline
  printf 'changed\n' >file
  if [[ "$empty" == extra ]]; then
    printf 'n\n' >extra
  else
    rm -r src
    printf 'n\n' >src
  fi
  save 0
  mkdir "$empty"
  before="$(snapshot)"
  run_park 5 restore --key "$KEY"
  [[ "$out" == "blocked=conflict" && "$(snapshot)" == "$before" && -d "$empty" ]] || fail "$label: $out $(git status --short)"
done

# --- ファイルとディレクトリを入れ替えただけなら、これまでどおり戻る ---
new_repo "an untracked file replaces a tracked directory"
mkdir -p src/sub
printf 'a\n' >src/a
printf 'b\n' >src/sub/b
commit_all src
baseline
rm -r src
printf 'f\n' >src
save 0
[[ -f src/a && -f src/sub/b ]] || fail "$label: the directory must be back"
run_park 0 restore --key "$KEY"
[[ "$out" == restored=* && "$(cat src)" == f && "$(stash_count)" == 0 ]] || fail "$label: $out"

# --- .pistack/tmp/ と旧 .pistack/runs、.pistack/db は退避にも汚れにも含めない ---
new_repo "pistack tmp and legacy runs/db are left alone" ""
mkdir -p .pistack/tmp/runs/r1 .pistack/tmp/db .pistack/tmp/locks .pistack/tmp/state .pistack/db
printf 'tmp-queue\n' >.pistack/tmp/runs/r1/queue
printf 'tmp-db\n' >.pistack/tmp/db/locks.db
printf 'tmp-lock\n' >.pistack/tmp/locks/num-x.lock
printf 'tmp-state\n' >.pistack/tmp/state/fallback-x.state
printf 'lock-db\n' >.pistack/db/locks.db
baseline
[[ "$base_clean" == 1 ]] || fail "$label: .pistack/tmp and legacy dirs must not count as a change"
save 0
[[ "$out" == "stash=none" ]] || fail "$label: only .pistack/tmp and legacy dirs must not be saved: $out"
[[ "$(cat .pistack/tmp/runs/r1/queue)" == "tmp-queue" &&
  "$(cat .pistack/tmp/db/locks.db)" == "tmp-db" &&
  "$(cat .pistack/db/locks.db)" == "lock-db" ]] || fail "$label: tmp or lock db changed"
make_changes
printf 'tmp-queue-2\n' >.pistack/tmp/runs/r1/queue
printf 'tmp-db-2\n' >.pistack/tmp/db/locks.db
printf 'lock-db-2\n' >.pistack/db/locks.db
save 0
sha="$(value stash)"
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || fail "$label: save printed $out"
[[ "$(cat .pistack/tmp/runs/r1/queue)" == "tmp-queue-2" &&
  "$(cat .pistack/tmp/db/locks.db)" == "tmp-db-2" &&
  "$(cat .pistack/db/locks.db)" == "lock-db-2" ]] || fail "$label: tmp or lock db changed during save"
for excluded_entry in \
  ".pistack/tmp/runs/r1/queue" \
  ".pistack/tmp/db/locks.db" \
  ".pistack/tmp/locks/num-x.lock" \
  ".pistack/tmp/state/fallback-x.state" \
  ".pistack/runs/r/queue" \
  ".pistack/db/locks.db"
do
  if git cat-file -e "$sha^3:$excluded_entry" 2>/dev/null; then
    fail "$label: $excluded_entry was saved in the stash entry"
  fi
done
run_park 0 restore --key "$KEY"
[[ "$out" == "restored=$sha" &&
  "$(cat .pistack/tmp/runs/r1/queue)" == "tmp-queue-2" &&
  "$(cat .pistack/tmp/db/locks.db)" == "tmp-db-2" &&
  "$(cat .pistack/db/locks.db)" == "lock-db-2" ]] || fail "$label: $out"
changes_are_back
sessions_intact

# --- 使い方の誤り ---
label="usage"
run_park 2
run_park 2 unknown
run_park 2 baseline --key "$KEY"
run_park 2 find --key "x/01"
run_park 2 find
run_park 2 save --key "$KEY" --slug "a b" --base-head "$base_head" --base-ref "$base_ref"
run_park 2 save --key "$KEY" --slug a --base-head HEAD --base-ref "$base_ref"

echo "test-park-worktree: OK"
