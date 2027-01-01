#!/usr/bin/env bash
# ichy-durable --on-question park の退避・復元・保留・park しない停止の結合テスト（偽 pi と一時リポジトリ）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DURABLE="${DURABLE_UNDER_TEST:-$ROOT/bin/ichy-durable}"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
export NEW_SPEC="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING \
  ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL \
  ICHY_PI ICHY_SETUP_CONFIG ICHY_CLAUDE_USAGE ICHY_DURABLE_RUN_ID \
  ICHY_DURABLE_ATTEMPT ICHY_USAGE_LIMIT_LOG ICHY_COMMIT_MODE ICHY_DURABLE_PROC \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-durable-park: FAIL: $label: $*" >&2
  exit 1
}
label="setup"

export TZ="Asia/Tokyo"
export HOME="$tmpd/home"
export TMPDIR="$tmpd/tmp"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$TMPDIR"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
git config --global protocol.file.allow always

# ランナーは試行の ID で残プロセスを探すので、並列に走るほかのテストと同じ ID にしない
RUN_ID="20261224-230000-$$"
KEY="$RUN_ID/01"

# 偽 pi。題名ごとの回数を n に入れ、テストが書いた $PI_HOOK（title / n / calls を使う）を読む。
export PI_HOOK="$tmpd/hook.bash"
FAKE_PI="$tmpd/fake-pi.sh"
cat >"$FAKE_PI" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
prompt="${5:-}"
title="${prompt#*「}"
title="${title%%」*}"
printf '%s\n' "$title" >>"$PI_CALLS"
n="$(grep -cxF -- "$title" "$PI_CALLS")"

session_files() { # 題名が title のセッションファイル
  grep -lxF -- "title: \"$title\"" .pistack/sessions/*.md || true
}
finish() { # セッションを片付けて、正常に終わる
  session_files | while IFS= read -r f; do rm -f "$f"; done
  exit 0
}
ask_question() { # 未完了の SPEC を残して、質問して終わる
  local spec
  if ! ls .pistack/sessions/*-SPEC.md 2>/dev/null | grep -F -- "$(printf '%s' "$title" | tr 'A-Z ' 'a-z-')" >/dev/null; then
    spec="$(ASK_DIR='' SPEC_DIR='' bash "$NEW_SPEC" "$title")"
    sed -i.bak 's/^status: draft$/status: implementing/' "$spec" && rm -f "$spec.bak"
  fi
  printf 'Which one should I use for %s?\n' "$title"
  exit 0
}
scope_status() {
  git status --porcelain=v1 --untracked-files=all -- . \
    ':!.pistack/sessions' ':!.pistack/claims' ':!.pistack/tmp/runs' ':!.pistack/tmp'
}
source "$PI_HOOK"
EOF
chmod +x "$FAKE_PI"
export PI_CALLS="$tmpd/calls"

# 既定は pistack と同じく .pistack/tmp/ を無視する形
PISTACK_IGNORE='/.pistack/tmp/'
new_project() { # <label> <title...> ; 綺麗なリポジトリと queue を作り、その中へ移る。.gitignore は $IGNORE で変えられる
  local title ask slug args=()
  label="$1"
  shift
  : >"$PI_CALLS"
  proj="$(mktemp -d "$tmpd/proj.XXXXXX")"
  cd "$proj"
  git init -q
  printf 'one\ntwo\nthree\n' >file
  printf 'delete me\n' >gone
  printf 'old\n' >old-name
  mkdir -p .pistack/adr .pistack/sessions
  printf 'adr 1\n' >.pistack/adr/0001.md
  printf 'another session\n' >.pistack/sessions/tracked.md
  printf '%s\n' "${IGNORE-$PISTACK_IGNORE}" >.gitignore
  git add .
  git add -f .pistack
  git commit -qm init
  for title in "$@"; do
    ask="$(ASK_DIR='' bash "$NEW_ASK" "$title")"
    sed -i.bak 's/^status: in-progress$/status: ready/' "$ask" && rm -f "$ask.bak"
    slug="$(sed -n 's/^slug: "\(.*\)"$/\1/p' "$ask")"
    args+=(--slug "$slug")
  done
  ICHY_DURABLE_RUN_ID="$RUN_ID" bash "$RQ" create "${args[@]}" >/dev/null
  queue="$proj/.pistack/tmp/runs/$RUN_ID/queue"
  rlog="$proj/.pistack/tmp/runs/$RUN_ID/runner.log"
}

RUN_LIMIT=120
limited() { # <command...> ; RUN_LIMIT 秒で終わらなければ、プロセスグループごと KILL して 124
  python3 -c '
import os, signal, subprocess, sys
proc = None
def kill_group():
    if proc is not None:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
def stop(sig, frame):
    kill_group()
    os._exit(128 + sig)
for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    signal.signal(s, stop)
proc = subprocess.Popen(sys.argv[2:], preexec_fn=os.setpgrp)
try:
    rc = proc.wait(timeout=int(sys.argv[1]))
except subprocess.TimeoutExpired:
    kill_group()
    sys.exit(124)
sys.exit(128 - rc if rc < 0 else rc)
' "$RUN_LIMIT" "$@"
}

run() { # <expected exit> <args...>
  local want="$1" ec=0
  shift
  ICHY_PI="$FAKE_PI" limited "$DURABLE" --mode payg --queue "$RUN_ID" --no-progress "$@" >"$tmpd/out" 2>"$tmpd/err" </dev/null || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "exit $ec, expected $want: $(cat "$tmpd/err")"
  [[ ! -s "$tmpd/out" ]] || fail "stdout must stay empty: $(cat "$tmpd/out")"
}

# 進捗は既定のまま（stdout に出る）。出た行は $tmpd/shown に残す
run_shown() { # <expected exit> <args...>
  local want="$1" ec=0
  shift
  ICHY_PI="$FAKE_PI" limited "$DURABLE" --mode payg --queue "$RUN_ID" "$@" >"$tmpd/shown" 2>"$tmpd/err" </dev/null || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "exit $ec, expected $want: $(cat "$tmpd/err")"
}

rows() { # 行の状態を空白区切りで出す
  sed 1d "$queue" | cut -f1 | tr '\n' ' ' | sed 's/ $//'
}

expect_rows() {
  [[ "$(rows)" == "$1" ]] || fail "rows are '$(rows)', expected '$1'"
}

expect_calls() { # 起動した題名を空白区切りで
  local got
  got="$(tr '\n' ' ' <"$PI_CALLS" | sed 's/ $//')"
  [[ "$got" == "$1" ]] || fail "pi ran for '$got', expected '$1'"
}

stash_count() {
  git stash list | wc -l | tr -d ' '
}

expect_reason() { # <text> ; runner.log と stderr の両方に出る
  grep -F -- "$1" "$rlog" >/dev/null || fail "runner.log has no '$1': $(cat "$rlog")"
  grep -F -- "$1" "$tmpd/err" >/dev/null || fail "stderr has no '$1': $(cat "$tmpd/err")"
}

snapshot() { # セッションファイルと tmp を除いた作業ツリー、index、stash、HEAD
  git status --porcelain=v1 --untracked-files=all -- . ':!.pistack/sessions' ':!.pistack/tmp'
  git diff HEAD -- . ':!.pistack/sessions' ':!.pistack/tmp'
  git stash list --format=%H
  git rev-parse HEAD
}

# --- いろいろな変更を退避して次へ進み、起動し直すと元どおりに戻り、完了する ---
# 既定の .gitignore のほかに、.pistack の下を何も無視しない形と、全部を無視する形でも通す
make_changes='
  printf "one\nTWO\nthree\n" >file
  printf "staged\n" >staged; git add staged
  mkdir -p dir; printf "untracked\n" >dir/untracked
  rm gone
  git mv old-name new-name
  printf "adr changed\n" >.pistack/adr/0001.md
'
for ignore in "$PISTACK_IGNORE" "" /.pistack/; do
  ignored="ignored: ${ignore//$'\n'/ }"
  IGNORE="$ignore" new_project "park and go on ($ignored)" Alpha Beta
  # コミット済みのタスクメモと、ほかのセッションの claim がある
  git add -f .pistack/sessions
  git commit -qm "task memos"
  mkdir -p .pistack/claims
  printf 'claim\n' >.pistack/claims/other.claim
  printf 'user work\n' >file
  git stash push -q -m "user entry"
  user_sha="$(git rev-parse 'stash@{0}')"
  rm -f "$tmpd"/beta.*
  cat >"$PI_HOOK" <<EOF
case "\$title" in
  Alpha)
    $make_changes
    ask_question
    ;;
  Beta)
    scope_status >"$tmpd/beta.status"
    ls .pistack/sessions/*alpha*-SPEC.md >"$tmpd/beta.spec"
    cp ".pistack/tmp/runs/$RUN_ID/queue" "$tmpd/beta.queue"
    test -s ".pistack/tmp/runs/$RUN_ID/runner.log"
    printf "beta\n" >beta
    git add -A
    git reset -q -- .pistack
    git rm -q --cached -- .pistack/sessions/*beta*
    git commit -qm beta
    finish
    ;;
esac
EOF
  run 8 --on-question park
  expect_rows "parked done"
  expect_calls "Alpha Beta"
  [[ -e "$tmpd/beta.queue" && ! -s "$tmpd/beta.status" ]] || fail "Beta did not start in a clean tree: $(cat "$tmpd/beta.status")"
  grep -xF 'status: implementing' "$(cat "$tmpd/beta.spec")" >/dev/null || fail "the SPEC of Alpha is gone"
  [[ "$(git show --format= --name-only HEAD -- . ':!.pistack/sessions/*beta*')" == "beta" ]] || fail "Beta committed changes of Alpha"
  [[ "$(stash_count)" == 2 ]] || fail "expected one more stash entry"
  [[ "$(git stash list --format=%gs | sed -n 1p)" == *": ichy-durable-parked:$KEY alpha" ]] || fail "stash message: $(git stash list)"
  park_sha="$(git rev-parse 'stash@{0}')"
  grep -F $'\tpark\tslug=alpha reason=pdm-stopped state=resume stash='"$park_sha" "$rlog" >/dev/null || fail "no park line: $(cat "$rlog")"
  grep -F $'\tend\tstatus=8 parked=1 held=0' "$rlog" >/dev/null || fail "no end line"
  grep -F "ichy-durable --queue $RUN_ID" "$tmpd/err" >/dev/null || fail "no resume command"
  [[ "$(git rev-parse 'stash@{1}')" == "$user_sha" ]] || fail "the user's entry changed"
  [[ "$(cat .pistack/claims/other.claim)" == claim ]] || fail "the claim is gone"

  # 起動し直す前に、利用者が新しいタスクメモをステージしていてもよい
  printf 'memo\n' >.pistack/sessions/memo.md
  git add -f .pistack/sessions/memo.md
  parked_proj="$proj"
  for option in park stop; do
    label="restart with --on-question $option ($ignored)"
    proj="$(mktemp -d "$tmpd/restart.XXXXXX")"
    cp -a "$parked_proj/." "$proj"
    cd "$proj"
    queue="$proj/.pistack/tmp/runs/$RUN_ID/queue"
    rlog="$proj/.pistack/tmp/runs/$RUN_ID/runner.log"
    : >"$PI_CALLS"
    cat >"$PI_HOOK" <<EOF
{
  cat file staged dir/untracked new-name .pistack/adr/0001.md
  test ! -e gone
  test ! -e old-name
  git stash list --format=%H
  git diff --cached --name-only -- .pistack
  cat .pistack/claims/other.claim
} >"$tmpd/restored"
git add -A
git reset -q -- .pistack/sessions .pistack/claims .pistack/tmp
git commit -qm alpha
finish
EOF
    run 0 --on-question "$option"
    expect_calls "Alpha"
    expect_rows "done done"
    [[ "$(cat "$tmpd/restored")" == $'one\nTWO\nthree\nstaged\nuntracked\nold\nadr changed\n'"$user_sha"$'\n.pistack/sessions/memo.md\nclaim' ]] ||
      fail "changes are not back, or an entry is wrong: $(cat "$tmpd/restored")"
    grep -F $'\trestore\tslug=alpha stash='"$park_sha" "$rlog" >/dev/null || fail "no restore line"
    [[ -z "$(git status --porcelain=v1 --untracked-files=all -- . ':!.pistack')" && "$(cat beta new-name)" == $'beta\nold' ]] ||
      fail "the finished work tree is wrong: $(git status --short)"
  done
done

# --- 戻した変更を持つタスクが、もう一度質問で止まっても park できる ---
new_project "park twice" Alpha Beta
cat >"$PI_HOOK" <<'EOF'
[[ "$title" == Alpha ]] || finish
printf '%s\n' "$n" >>progress
ask_question
EOF
run 8 --on-question park
run 8 --on-question park
expect_calls "Alpha Beta Alpha"
[[ "$(stash_count)" == 1 && "$(git show 'stash@{0}^3:progress')" == $'1\n2' ]] || fail "the second park lost changes"

# --- 始める前から変更がある ---
new_project "dirty before the task" Alpha Beta
printf 'mine\n' >mine
printf 'ask_question\n' >"$PI_HOOK"
run 1 --on-question park
expect_rows "stopped pending"
expect_calls "Alpha"
expect_reason "park=blocked:dirty-before-task"
[[ "$(stash_count)" == 0 && "$(cat mine)" == mine ]] || fail "the work tree changed"

# --- 回帰で止まったあと、summary が案内する2つのコマンドをそのまま実行すると、次のタスクへ進む ---
new_project "the steps after a regression" Alpha Beta
regression_review() {
  local f
  f="$(printf '%s\n' "$proj"/.pistack/sessions/*-alpha-001-ASK.md)"
  f="${f%-001-ASK.md}-002-REVIEW.md"
  printf -- '---\ntitle: "Alpha"\nslug: "alpha"\nstatus: open\n%s---\n\n## 指摘事項\n\n### R-001 [high] t\n- 場所: a:1\n- 問題: x\n- 状態: regression\n\n## 対応ログ\n' "regression_refix: \"a/b\""$'\n' >"$f"
}
regression_review
printf 'my note\n' >.pistack/sessions/note.md
cat >"$PI_HOOK" <<'EOF'
if [[ "$title" == Alpha ]]; then
  if [[ "$n" == 1 ]]; then
    printf 'alpha\n' >file
    printf 'new\n' >alpha-new
  fi
  [[ "$(cat file alpha-new)" == $'alpha\nnew' ]] || exit 9
  echo "a regression"
  exit 0
fi
scope_status >"$PI_CALLS.beta"
finish
EOF
run 1 --on-question stop
expect_rows "stopped pending"
# 退避せずに park だけを付けても進まない
run 1 --on-question park
expect_reason "park=blocked:dirty-before-task"
expect_rows "stopped pending"
steps="$(sed -n 's/^      //p' "$proj/.pistack/tmp/runs/$RUN_ID/summary.txt")"
[[ "$(wc -l <<<"$steps" | tr -d ' ')" == 2 ]] || fail "expected two commands: $steps"
[[ "$(sed -n 2p <<<"$steps")" == "ichy-durable --queue $RUN_ID --on-question park" ]] || fail "second command: $steps"
saved="$(bash -c "$(sed -n 1p <<<"$steps")")" || fail "the first command failed: $saved"
[[ "$saved" == stash=* && "$saved" != stash=none ]] || fail "the changes were not saved: $saved"
: >"$PI_CALLS"
run 8 --on-question park
expect_calls "Alpha Beta"
expect_rows "parked done"
[[ ! -s "$PI_CALLS.beta" ]] || fail "Beta started with changes: $(cat "$PI_CALLS.beta")"
[[ "$(stash_count)" == 1 && "$(git show 'stash@{0}:file' 'stash@{0}^3:alpha-new')" == $'alpha\nnew' ]] ||
  fail "the changes of Alpha are not in the stash"
[[ "$(cat .pistack/sessions/note.md)" == "my note" ]] || fail "a session file was moved"

# --- 残プロセスを走査できない ---
new_project "no process scan" Alpha Beta
printf 'printf "x\\n" >file\nask_question\n' >"$PI_HOOK"
export ICHY_DURABLE_PROC="$tmpd/no-such-proc"
run 1 --on-question park
expect_rows "stopped pending"
expect_reason "park=blocked:no-process-scan"
[[ "$(stash_count)" == 0 && "$(cat file)" == x ]] || fail "the work tree changed"
unset ICHY_DURABLE_PROC

# --- HEAD が動いた、ブランチが変わった、セッションファイルがステージされた、merge の途中 ---
blocked_case() { # <reason> <pi の処理>
  new_project "$1" Alpha Beta
  printf 'printf "x\\n" >new-file\n%s\nask_question\n' "$2" >"$PI_HOOK"
  run 1 --on-question park
  expect_rows "stopped pending"
  expect_calls "Alpha"
  expect_reason "park=blocked:$1"
  [[ "$(stash_count)" == 0 && "$(cat new-file)" == x ]] || fail "the work tree changed"
}
blocked_case head-moved 'printf "y\n" >file; git commit -qam work'
blocked_case branch-changed 'git checkout -qb other'
blocked_case staged-session-files 'git add -- .pistack/sessions'
blocked_case git-in-progress 'git rev-parse HEAD >"$(git rev-parse --git-path MERGE_HEAD)"'

# --- .pistack/.gitignore が無いリポジトリでは、起動時の後始末が HEAD を進めても park できる ---
export LAYOUT="$ROOT/skills/ichy-mode/scripts/pistack-layout.sh"
IGNORE="" new_project "gitignore commit at start" Alpha Beta
base="$(git rev-parse HEAD)"
cat >"$PI_HOOK" <<'EOF'
bash "$LAYOUT"
[[ "$title" == Alpha ]] || finish
printf 'x\n' >file
ask_question
EOF
run 8 --on-question park
expect_rows "parked done"
[[ "$(git log --format=%s "$base"..HEAD)" == "chore(pistack): .pistack/.gitignore を追加" ]] || fail "no layout commit: $(git log --oneline)"
[[ "$(stash_count)" == 1 && "$(cat file)" == $'one\ntwo\nthree' ]] || fail "the changes were not parked"
cat >"$PI_HOOK" <<'EOF'
bash "$LAYOUT"
[[ "$(cat file)" == x ]]
git checkout -q -- file
finish
EOF
run 0 --on-question park
expect_rows "done done"
[[ "$(stash_count)" == 0 ]] || fail "the entry is still there"

# --- git のリポジトリでない ---
new_project "not-git" Alpha Beta
rm -rf .git
printf 'ask_question\n' >"$PI_HOOK"
GIT_CEILING_DIRECTORIES="$tmpd" run 1 --on-question park
expect_rows "stopped pending"
expect_reason "park=blocked:not-git"

# --- origin/HEAD への fast-forward のあとは park できる ---
new_project "fast-forward to origin" Alpha Beta
git clone -q --bare . "$tmpd/origin.git"
git remote add origin "$tmpd/origin.git"
git clone -q "$tmpd/origin.git" "$tmpd/upstream"
(
  cd "$tmpd/upstream"
  printf 'up\n' >upstream
  git add upstream
  git commit -qm upstream
  git push -q origin main
)
cat >"$PI_HOOK" <<'EOF'
[[ "$title" == Alpha ]] || finish
git fetch -q origin
git remote set-head origin main >/dev/null
git merge -q --ff-only origin/main
printf 'x\n' >file
ask_question
EOF
run 8 --on-question park
expect_rows "parked done"
[[ -e upstream && "$(cat file)" == $'one\ntwo\nthree' ]] || fail "wrong work tree"

# --- 退避のあとに変更が残る ---
new_project "unclean after stash" Alpha Beta
git init -q "$tmpd/subsrc"
(
  cd "$tmpd/subsrc"
  printf 'inner\n' >inner
  git add inner
  git commit -qm inner
)
git submodule --quiet add "$tmpd/subsrc" mod
git commit -qm "add submodule"
printf 'printf "dirty\\n" >mod/inner\nprintf "x\\n" >file\nask_question\n' >"$PI_HOOK"
run 1 --on-question park
expect_rows "stopped pending"
expect_calls "Alpha"
[[ "$(stash_count)" == 1 ]] || fail "the entry must stay"
expect_reason "park=blocked:unclean-after-stash stash=$(git rev-parse 'stash@{0}')"

# --- 復元の競合。park なら次へ、stop なら止まる ---
conflict_case() { # <label> <退避のあとに HEAD を変える処理>
  local option
  for option in park stop; do
    new_project "$1 ($option)" Alpha Beta Gamma
    cat >"$PI_HOOK" <<'EOF'
[[ "$title" == Alpha ]] || exit 7
printf 'one\nTWO\nthree\n' >file
printf 'untracked\n' >extra
ask_question
EOF
    run 8 --on-question park --max-resumes 0
    expect_rows "parked parked parked"
    eval "$2"
    : >"$PI_CALLS"
    printf 'note\n' >>"$(ls .pistack/sessions/*alpha*-SPEC.md)"
    local before sessions
    before="$(snapshot)"
    sessions="$(cksum .pistack/sessions/*alpha*)"
    printf 'printf "%%s\\n" "$title" >"done-$title"\ngit add "done-$title"\ngit commit -qm "$title"\nfinish\n' >"$PI_HOOK"
    if [[ "$option" == park ]]; then
      run_shown 8 --on-question park
      grep -F '退避を戻せないので次へ: Alpha' "$tmpd/shown" >/dev/null ||
        fail "no progress line for the conflict: $(cat "$tmpd/shown")"
      expect_rows "parked done done"
      expect_calls "Beta Gamma"
      git reset -q --hard HEAD~2
    else
      run 1 --on-question stop
      expect_rows "stopped pending pending"
      expect_calls ""
    fi
    grep -F $'\trestore\tslug=alpha blocked=restore-conflict' "$rlog" >/dev/null || fail "no restore line"
    [[ "$(snapshot)" == "$before" ]] || fail "the work tree is not back: $(snapshot)"
    [[ "$(cksum .pistack/sessions/*alpha*)" == "$sessions" ]] || fail "a session file changed"
    [[ "$(stash_count)" == 1 ]] || fail "the entry must stay"
  done
}
conflict_case "conflict in a tracked file" 'printf "one\nother\nthree\n" >file; git commit -qam same-line'
conflict_case "conflict with an untracked file" 'printf "head side\n" >extra; git add extra; git commit -qm same-path'

# --- 復元の前に変更がある、同じキーの entry が2件ある ---
new_project "restore into a dirty tree" Alpha
printf 'printf "x\\n" >file\nask_question\n' >"$PI_HOOK"
run 8 --on-question park
printf 'mine\n' >mine
: >"$PI_CALLS"
run 1 --on-question park
expect_calls ""
expect_rows "stopped"
expect_reason "restore-dirty"
[[ "$(cat mine)" == mine && "$(stash_count)" == 1 ]] || fail "a change or the entry is gone"

new_project "two entries" Alpha
for i in 1 2; do
  printf '%s\n' "$i" >file
  git stash push -q -m "ichy-durable-parked:$KEY alpha"
done
run 1 --on-question park
expect_calls ""
expect_reason "restore-multiple"
[[ "$(stash_count)" == 2 ]] || fail "an entry is gone"

# --- 試行の前から stuck / ask-open。/proc が無くても park する ---
for state in stuck ask-open; do
  new_project "$state before the first attempt" Alpha Beta
  if [[ "$state" == stuck ]]; then
    rm .pistack/sessions/*alpha*-ASK.md
    review="$(REVIEW_DIR='' bash "$ROOT/skills/ichy-review/scripts/new-review-file.sh" Alpha)"
    bash "$ROOT/skills/ichy-review/scripts/finish-review.sh" "$review" >/dev/null
  else
    sed -i.bak 's/^status: ready$/status: in-progress/' .pistack/sessions/*alpha*-ASK.md
    rm -f .pistack/sessions/*.bak
  fi
  printf 'finish\n' >"$PI_HOOK"
  ICHY_DURABLE_PROC="$tmpd/no-such-proc" run 8 --on-question park
  expect_rows "parked done"
  expect_calls "Beta"
  grep -F "reason=$state path=" "$rlog" >/dev/null || fail "no park reason"
done

# --- park しない停止 ---
new_project "unverified completion" Alpha Beta
cat >"$PI_HOOK" <<'EOF'
session_files | while IFS= read -r f; do rm -f "$f"; done
exit 1
EOF
run 1 --on-question park
expect_rows "stopped pending"
expect_calls "Alpha"
grep -F $'\tstopped\tslug=alpha reason=unverified-completion exit=1' "$rlog" >/dev/null || fail "wrong reason"

new_project "running row without session files" Alpha Beta
sed -i.bak '2s/^pending/running/' "$queue" && rm -f "$queue.bak"
rm .pistack/sessions/*alpha*
run 1 --on-question park
expect_rows "stopped pending"
expect_calls ""

# 利用上限で再開回数を使い切ったら、次のタスクも同じ上限に当たるので park しない
printf '#!/usr/bin/env bash\nexit 3\n' >"$tmpd/usage-fail.sh"
export ICHY_CLAUDE_USAGE="$tmpd/usage-fail.sh"
# Beta がこの行で終わると、変更を作業ツリーに残したまま全体が止まる
limit_exit='echo "Claude Code error: hit your 5-hour limit" >&2; exit 1'
new_project "max resumes by a usage limit" Alpha Beta
printf 'printf "x\\n" >file\n%s\n' "$limit_exit" >"$PI_HOOK"
run 1 --max-resumes 0
expect_rows "stopped pending"
expect_calls "Alpha"
grep -F $'\tstopped\tslug=alpha reason=max-resumes count=0 cause=limit' "$rlog" >/dev/null || fail "wrong reason: $(cat "$rlog")"
[[ "$(stash_count)" == 0 && "$(cat file)" == x ]] || fail "the work tree changed"

# --- クラッシュで再開回数を使い切ったタスクは park する。stop と、退避できないときは全体を止める ---
crash_alpha='[[ "$title" == Alpha ]] || { scope_status >"$PI_CALLS.beta"; finish; }
printf "x\n" >file
exit 9
'
new_project "max resumes by crashes" Alpha Beta
printf '%s' "$crash_alpha" >"$PI_HOOK"
run 8 --max-resumes 0
expect_rows "parked done"
expect_calls "Alpha Beta"
[[ ! -s "$PI_CALLS.beta" ]] || fail "Beta started with changes: $(cat "$PI_CALLS.beta")"
[[ "$(stash_count)" == 1 && "$(git show 'stash@{0}:file')" == x ]] || fail "the changes of Alpha are not in the stash"
grep -F $'\tpark\tslug=alpha reason=max-resumes count=0 cause=crash exit=9 stash=' "$rlog" >/dev/null || fail "no park line: $(cat "$rlog")"
grep -F $'\tend\tstatus=8 parked=1 held=0' "$rlog" >/dev/null || fail "no end line"

new_project "max resumes by crashes with stop" Alpha Beta
printf '%s' "$crash_alpha" >"$PI_HOOK"
run 1 --on-question stop --max-resumes 0
expect_rows "stopped pending"
expect_calls "Alpha"
[[ "$(stash_count)" == 0 && "$(cat file)" == x ]] || fail "the work tree changed"
if grep -F 'park=' "$rlog" >/dev/null; then fail "the stopped line must not mention park"; fi

new_project "max resumes by crashes that cannot be parked" Alpha Beta
printf 'mine\n' >mine
printf '%s' "$crash_alpha" >"$PI_HOOK"
run 1 --max-resumes 0
expect_rows "stopped pending"
expect_calls "Alpha"
expect_reason "park=blocked:dirty-before-task"

# --- 既定は park。git が無い場所や /proc が無い環境でも、これまでどおり動く ---
new_project "park is the default" Alpha Beta
printf '[[ "$title" == Alpha ]] || finish\nprintf "x\\n" >file\nask_question\n' >"$PI_HOOK"
run 8
expect_rows "parked done"
expect_calls "Alpha Beta"
[[ "$(stash_count)" == 1 ]] || fail "the changes of Alpha are not in the stash"

mkdir -p "$tmpd/no-git"
printf '#!/usr/bin/env bash\nexit 127\n' >"$tmpd/no-git/git"
chmod +x "$tmpd/no-git/git"
for where in not-git no-git-command no-proc; do
  for how in finish ask_question; do
    new_project "the default with $where ($how)" Alpha Beta
    printf '%s\n' "$how" >"$PI_HOOK"
    want=0
    [[ "$how" == finish ]] || want=1
    case "$where" in
      not-git)
        rm -rf .git
        GIT_CEILING_DIRECTORIES="$tmpd" run "$want"
        ;;
      no-git-command) PATH="$tmpd/no-git:$PATH" run "$want" ;;
      no-proc) ICHY_DURABLE_PROC="$tmpd/no-such-proc" run "$want" ;;
    esac
    if [[ "$how" == finish ]]; then expect_rows "done done"; else expect_rows "stopped pending"; fi
  done
done

# --- 前のフェーズが park されたら、後のフェーズは保留にする ---
set_phase() { # <ASK> <n/総数> <題名...>
  local ask="$1" phase="$2"
  shift 2
  {
    awk '/^## 前提/ { print; exit } { print }' "$ask"
    printf '\n- フェーズ: %s\n' "$phase"
    printf '  - %s\n' "$@"
    printf '\n'
    awk '/^## 質問と回答/ { f = 1 } f' "$ask"
  } >"$ask.new"
  mv "$ask.new" "$ask"
}
new_project "phases" "フェーズ1 土台" "フェーズ2 上物" "フェーズ3 仕上げ" "無関係" "フェーズ2 別件"
titles=("フェーズ1 土台" "フェーズ2 上物" "フェーズ3 仕上げ")
set_phase "$(ls .pistack/sessions/*フェーズ1-土台-*)" 1/3 "${titles[@]}"
set_phase "$(ls .pistack/sessions/*フェーズ2-上物-*)" 2/3 "${titles[@]}"
set_phase "$(ls .pistack/sessions/*フェーズ3-仕上げ-*)" 3/3 "フェーズ2 上物" "フェーズ3 仕上げ" "フェーズ1 土台"
set_phase "$(ls .pistack/sessions/*フェーズ2-別件-*)" 2/2 "フェーズ2 別件"
cat >"$PI_HOOK" <<'EOF'
[[ "$title" == "フェーズ1 土台" ]] || finish
ask_question
EOF
run 8 --on-question park
expect_rows "parked pending pending done pending"
expect_calls "フェーズ1 土台 無関係"
grep -F $'\thold\tslug=フェーズ2-上物 reason=waiting-for-phase phase=フェーズ1-土台' "$rlog" >/dev/null || fail "no hold line: $(cat "$rlog")"
grep -F $'\thold\tslug=フェーズ2-別件 reason=waiting-for-phase phase=?' "$rlog" >/dev/null || fail "no hold line for an unknown phase"
grep -F $'\tend\tstatus=8 parked=1 held=3' "$rlog" >/dev/null || fail "no end line"

# --- deadline を過ぎていたら、退避した変更を戻さずに終わる ---
new_project "deadline before restore" Alpha Beta
printf '[[ "$title" == Alpha ]] && finish\nprintf "x\\n" >file\nask_question\n' >"$PI_HOOK"
run 8 --on-question park
clock_bin="$tmpd/clock-bin"
mkdir -p "$clock_bin"
export FAKE_CLOCK_FILE="$tmpd/clock"
real_date="$(command -v date)"
cat >"$clock_bin/date" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "+%s" ]]; then exec cat "\$FAKE_CLOCK_FILE"; fi
exec "$real_date" "\$@"
EOF
chmod +x "$clock_bin/date"
sed -i.bak '2s/^done/pending/' "$queue" && rm -f "$queue.bak"
ask="$(ASK_DIR='' bash "$NEW_ASK" Alpha)"
sed -i.bak 's/^status: in-progress$/status: ready/' "$ask" && rm -f "$ask.bak"
base="$(python3 -c 'import time; print(int(time.mktime((2026, 12, 24, 23, 0, 0, -1, -1, -1))))')"
printf '%s\n' "$base" >"$FAKE_CLOCK_FILE"
printf 'printf "%%s\\n" "%s" >"$FAKE_CLOCK_FILE"\nfinish\n' "$((base + 7200))" >"$PI_HOOK"
: >"$PI_CALLS"
PATH="$clock_bin:$PATH" run 6 --on-question park --deadline 00:30
expect_calls "Alpha"
expect_rows "done pending"
[[ "$(stash_count)" == 1 && "$(cat file)" == $'one\ntwo\nthree' ]] || fail "changes were put back into a run that ends"

# --- park したタスクの後のタスクが変更を残して中断したら、次の起動は前のタスクを始めない ---
# Alpha を変更なしで park し、Beta が変更を残して終わったところまで進める
interrupt_beta() { # <終了コード> <Beta の pi の終わり方> <args...>
  local want="$1"
  {
    printf '[[ "$title" == Beta ]] || ask_question\n'
    printf 'printf "beta wip\\n" >beta-wip\nprintf "beta\\n" >file\n'
    printf '%s\n' "$2"
  } >"$PI_HOOK"
  shift 2
  printf '%s\n' "$((base + 59 * 60 + 40))" >"$FAKE_CLOCK_FILE"
  PATH="$clock_bin:$PATH" run "$want" --on-question park "$@"
  expect_calls "Alpha Beta"
  [[ "$(stash_count)" == 0 ]] || fail "Alpha must have nothing to stash"
  : >"$PI_CALLS"
}
for how in max-resumes seven-day deadline TERM INT KILL; do
  new_project "interrupted by $how after a park" Alpha Beta
  case "$how" in
    max-resumes) interrupt_beta 1 "$limit_exit" --max-resumes 0 ;;
    seven-day) interrupt_beta 5 'echo "Claude Code error: hit your weekly limit" >&2; exit 1' ;;
    deadline) interrupt_beta 6 'exit 1' --deadline 00:00 ;;
    TERM) interrupt_beta 143 'kill -TERM "$PPID"; exec sleep 60' ;;
    INT) interrupt_beta 130 'kill -INT "$PPID"; exec sleep 60' ;;
    KILL) interrupt_beta 137 'kill -KILL "$PPID"' ;;
  esac
  printf 'finish\n' >"$PI_HOOK"
  # 起動のたびに行は pending に戻る。何度起動しても、オプションが違っても同じに止まる
  for option in park stop park; do
    run 1 --on-question "$option"
    expect_calls ""
    expect_rows "stopped pending"
    grep -F $'\tstopped\tslug=alpha reason=other-task-changes owner=beta' "$rlog" >/dev/null || fail "no reason: $(cat "$rlog")"
    grep -F "'Beta' (beta)" "$tmpd/err" >/dev/null || fail "stderr does not name Beta: $(cat "$tmpd/err")"
    [[ "$(cat beta-wip file)" == $'beta wip\nbeta' ]] || fail "the changes of Beta are gone"
  done
  ec=0
  ICHY_PI="$FAKE_PI" limited "$DURABLE" --mode payg >/dev/null 2>"$tmpd/err" </dev/null || ec=$?
  [[ "$ec" -eq 1 ]] || fail "exit $ec without --queue: $(cat "$tmpd/err")"
  expect_calls ""
  # Alpha が片付けば、Beta は自分の変更を持ったまま始まる
  rm .pistack/sessions/*alpha*
  printf 'cat beta-wip file >"%s"\nfinish\n' "$tmpd/beta.start" >"$PI_HOOK"
  run 0
  expect_calls "Beta"
  [[ "$(cat "$tmpd/beta.start")" == $'beta wip\nbeta' ]] || fail "Beta started without its changes"
done

# --- 前のタスクに退避があっても、止めた理由は中断したタスクを指し、退避は残る ---
new_project "interrupted after a park with an entry" Alpha Beta
printf '[[ "$title" == Beta ]] || { printf "a\\n" >alpha-wip; ask_question; }\nprintf "b\\n" >beta-wip\n%s\n' "$limit_exit" >"$PI_HOOK"
run 1 --on-question park --max-resumes 0
: >"$PI_CALLS"
run 1 --on-question park
expect_calls ""
grep -F "reason=other-task-changes owner=beta" "$rlog" >/dev/null || fail "no reason: $(cat "$rlog")"
[[ "$(stash_count)" == 1 && "$(cat beta-wip)" == b && ! -e alpha-wip ]] || fail "a change or the entry is gone"

# --- 中断したタスク自身の続きは止めない。後のタスクが前に試行済みでも同じである ---
new_project "a task goes on with its own changes" Alpha Beta
printf '[[ "$title" == Beta ]] || ask_question\n%s\n' "$limit_exit" >"$PI_HOOK"
run 1 --on-question park --max-resumes 0
printf 'printf "%%s\\n" "$n" >>alpha-wip\n%s\n' "$limit_exit" >"$PI_HOOK"
run 1 --on-question park --max-resumes 0
run 1 --max-resumes 0
expect_calls "Alpha Beta Alpha Alpha"
[[ "$(cat alpha-wip)" == $'2\n3' ]] || fail "Alpha did not go on with its changes"

# --- 全部 park したあとの変更は、後のタスクのものではない。これまでどおり始める ---
new_project "a change made after every task was parked" Alpha Beta
printf 'ask_question\n' >"$PI_HOOK"
run 8 --on-question park
printf 'mine\n' >mine
: >"$PI_CALLS"
printf 'finish\n' >"$PI_HOOK"
run 0
expect_calls "Alpha Beta"

# --- 変更を戻したあと、試行の前に止まったときも、変更はそのタスクのものとみなす ---
new_project "stopped between restore and attempt" Alpha Beta
printf '[[ "$title" == Beta ]] || { printf "a\\n" >alpha-wip; ask_question; }\n%s\n' "$limit_exit" >"$PI_HOOK"
run 1 --on-question park --max-resumes 0
park_sha="$(git rev-parse 'stash@{0}')"
git stash pop -q
printf 'x\trestore\tslug=alpha stash=%s\n' "$park_sha" >>"$rlog"
: >"$PI_CALLS"
printf 'finish\n' >"$PI_HOOK"
run 0
expect_calls "Alpha Beta"

# --- 復元が途中で終わり、変更が残ったかもしれないときも、前のタスクを始めない ---
real_git="$(command -v git)"
fake_git="$tmpd/fake-git"
mkdir -p "$fake_git"
cat >"$fake_git/git" <<EOF
#!/usr/bin/env bash
if [[ "\$1 \${2:-}" == "stash apply" && -z "\${GIT_INDEX_FILE:-}" ]]; then
  # ほかのプロセスが直前に書いたので、git が断る
  [[ "\$FAKE_GIT" != undo-failed ]] || { printf 'other session\n' >file; exec "$real_git" "\$@"; }
  "$real_git" "\$@"
  [[ "\$FAKE_GIT" != runner-killed ]] || kill -KILL "\$(cat "$tmpd/runner.pid")"
  kill -KILL "\$PPID"
  exit 1
fi
exec "$real_git" "\$@"
EOF
chmod +x "$fake_git/git"
for how in undo-failed park-script-killed runner-killed; do
  new_project "restore ends with $how" Alpha Beta
  cat >"$PI_HOOK" <<EOF
printf '%s\n' "\$PPID" >"$tmpd/runner.pid"
[[ "\$title" == Alpha ]] || printf 'beta\n' >file
ask_question
EOF
  run 8 --on-question park
  [[ "$(stash_count)" == 1 ]] || fail "only Beta must have an entry"
  : >"$PI_CALLS"
  want=1
  [[ "$how" != runner-killed ]] || want=137
  FAKE_GIT="$how" PATH="$fake_git:$PATH" run "$want" --on-question park
  expect_calls "Alpha"
  case "$how" in
    undo-failed) expect_reason "restore-undo-failed" ;;
    park-script-killed) expect_reason "restore-failed" ;;
    runner-killed) [[ "$(tail -n 1 "$rlog")" == *$'\trestore\tslug=beta begin' ]] || fail "wrong last line: $(cat "$rlog")" ;;
  esac
  left="$(git status --porcelain=v1 -- file; cat file)"
  [[ "$left" == *" file"* && "$(stash_count)" == 1 ]] || fail "the restore must leave changes and the entry: $left"
  [[ "$how" != undo-failed || "$left" == *"other session" ]] || fail "the change of the other process is gone: $left"
  : >"$PI_CALLS"
  for option in park stop park; do
    run 1 --on-question "$option"
    expect_calls ""
    expect_rows "stopped pending"
    grep -F $'\tstopped\tslug=alpha reason=other-task-changes owner=beta' "$rlog" >/dev/null || fail "no reason: $(cat "$rlog")"
  done
  # Alpha が無ければ、Beta 自身の復元が、綺麗でないので止まる
  rm .pistack/sessions/*alpha*
  run 1 --on-question park
  expect_calls ""
  expect_reason "restore-dirty"
  [[ "$(git status --porcelain=v1 -- file; cat file)" == "$left" && "$(stash_count)" == 1 ]] || fail "a change or the entry is gone"
done

# --- runner.log の行ごとに、作業ツリーの変更の持ち主を決める ---
label="owner of the changes"
owner_after() { # <expected owner> <event と detail を | で区切った行...>
  local want="$1" line got
  shift
  for line in "$@"; do
    printf 'x\t%s\t%s\n' "${line%%|*}" "${line#*|}"
  done >"$tmpd/owner.log"
  got="$(ICHY_DURABLE_SOURCE_ONLY=1 bash -c 'source "$1"; RUNNER_LOG="$2"; last_task_in_work_tree' _ "$DURABLE" "$tmpd/owner.log")"
  [[ "$got" == "$want" ]] || fail "'$got', expected '$want' after: $*"
}
for line in 'exit|slug=a attempt=x code=1' 'limit|slug=a source=usage_api' 'wait|slug=a reason=limit until=1' \
  'mode|from=wait to=payg' 'end|signal=143' 'start|queue=x' 'hold|slug=b reason=waiting-for-phase phase=a' 'done|slug=b' \
  'stopped|slug=a reason=pdm-stopped state=resume park=blocked:unclean-after-stash stash=1'; do
  owner_after a 'attempt|slug=a kind=start' "$line"
done
owner_after "" 'attempt|slug=a kind=start' 'park|slug=a reason=pdm-stopped stash=none'
owner_after "" 'attempt|slug=a kind=start' 'done|slug=a'
for line in stash=1 blocked=restore-undo-failed blocked=restore-drop-failed blocked=restore-failed; do
  owner_after b 'park|slug=a stash=none' 'restore|slug=b begin' "restore|slug=b $line"
  owner_after b 'park|slug=a stash=none' "restore|slug=b $line"
done
owner_after b 'park|slug=a stash=none' 'restore|slug=b begin' 'start|queue=x'
for line in dirty multiple conflict; do
  owner_after "" 'park|slug=a stash=none' 'restore|slug=b begin' "restore|slug=b blocked=restore-$line"
  owner_after b 'attempt|slug=b kind=start' 'restore|slug=b begin' "restore|slug=b blocked=restore-$line"
  owner_after b 'attempt|slug=b kind=start' "restore|slug=b blocked=restore-$line"
done

# --- pi の実行中の TERM / INT は、送る時刻がいつでも止まる ---
new_project "signals at various times" Alpha
for sig in TERM INT; do
  want=143
  [[ "$sig" != INT ]] || want=130
  for i in 1 2 3 4 5 6 7 8 9 10; do
    label="$sig at delay $i"
    printf 'sleep 0.%02d; kill -%s "$PPID"; exec sleep 60\n' "$((i * 4))" "$sig" >"$PI_HOOK"
    RUN_LIMIT=20 run "$want" --on-question park
    expect_rows "pending"
  done
done

# --- pi を待つ間に毎回通る関数は、bash 3.2 がシグナルを失う書き方をしない ---
# 失う時刻の幅が狭く、上のように送っても滅多に当たらないので、書き方で確かめる。
# continue / break の処理中に届いたシグナルは、trap の中身が実行されずに消える
label="constructs that lose a signal on bash 3.2"
polled="wait_current_pi resume_stop stage_poll stage_find_title_file stage_read_baseline
  stage_sanitize stage_apply progress_tick fmt_duration progress_write"
for fn in $polled; do
  body="$(ICHY_DURABLE_SOURCE_ONLY=1 bash -c 'source "$1"; declare -f "$2"' _ "$DURABLE" "$fn")" || fail "no function $fn"
  if grep -E '(^|[^[:alnum:]_])(continue|break)([^[:alnum:]_]|$)' <<<"$body" >/dev/null; then
    fail "$fn uses continue or break: $body"
  fi
  # コマンド置換の子を回収する間の INT も消える。stage_apply の置換は、工程が変わったときだけ通る
  if [[ "$fn" != stage_apply ]] && grep -E '\$\(([^(]|$)|`' <<<"$body" >/dev/null; then
    fail "$fn uses a command substitution: $body"
  fi
done
# 前景のコマンドも同じなので、次に見るまでの間は wait で待つ
body="$(ICHY_DURABLE_SOURCE_ONLY=1 bash -c 'source "$1"; declare -f wait_current_pi' _ "$DURABLE")"
grep -E 'python3 .* &( |$)' <<<"$body" >/dev/null || fail "wait_current_pi waits for a foreground command: $body"
grep -F 'wait "$WAIT_SLEEP_PID"' <<<"$body" >/dev/null || fail "wait_current_pi does not use wait: $body"

# --- 終了処理は、待ちのジョブを wait しない ---
# ジョブが終わる瞬間にシグナルが届くと、bash 5.3 は回収済みのジョブの wait から戻らず、pi も止まらない。
# これも滅多に当たらないので、書き方で確かめる
label="stop does not wait for the poll job"
body="$(ICHY_DURABLE_SOURCE_ONLY=1 bash -c 'source "$1"; declare -f teardown_attempt' _ "$DURABLE")"
grep -F 'kill -TERM "$WAIT_SLEEP_PID"' <<<"$body" >/dev/null || fail "teardown_attempt does not stop the poll job: $body"
! grep -E '(^|[^[:alnum:]_])wait .*WAIT_SLEEP_PID' <<<"$body" >/dev/null || fail "teardown_attempt waits for the poll job: $body"
body="$(ICHY_DURABLE_SOURCE_ONLY=1 bash -c 'source "$1"; declare -f stop_for_signal' _ "$DURABLE")"
grep -w teardown_attempt <<<"$body" >/dev/null || fail "stop_for_signal does not call teardown_attempt: $body"

# --- 終了処理が途中で捨てられても、やり直して終わる ---
drop="$tmpd/drop-stop.sh"
cat >"$drop" <<'EOF'
#!/usr/bin/env bash
ICHY_DURABLE_SOURCE_ONLY=1 source "$REAL_DURABLE"
eval "real_$(declare -f stop_for_signal)"
dropped=0
stop_for_signal() {
  if (( dropped == 0 )); then
    dropped=1
    [[ "$DROP" == early ]] || { terminate_current_pi; CURRENT_PI_PID=""; CURRENT_ATTEMPT_ID=""; }
    # row: set_task_row が行をメモリだけ更新し、queue を書く前に捨てられた形
    [[ "$DROP" != row ]] || QUEUE_STATUSES[$CURRENT_TASK_IDX]="pending"
    return 0
  fi
  real_stop_for_signal "$@"
}
main "$@"
EOF
chmod +x "$drop"
for how in early late row; do
  for sig in TERM INT; do
    new_project "stop dropped $how on $sig" Alpha Beta
    want=143
    [[ "$sig" != INT ]] || want=130
    printf 'kill -%s "$PPID"; exec sleep 60\n' "$sig" >"$PI_HOOK"
    REAL_DURABLE="$DURABLE" DROP="$how" DURABLE="$drop" RUN_LIMIT=20 run "$want" --on-question park
    expect_rows "pending pending"
    expect_calls "Alpha"
    ! grep -F $'\twait\t' "$rlog" >/dev/null || fail "the runner waited: $(cat "$rlog")"
  done
done

# --- 再開待ちの間に終了処理が捨てられても、やり直して終わる ---
# 送り手は、試行の残プロセス走査で消されないように ICHY_DURABLE_ATTEMPT を外して起動する
new_project "stop dropped while waiting to resume" Alpha
cat >"$PI_HOOK" <<EOF
env -u ICHY_DURABLE_ATTEMPT bash -c '
  for i in {1..100}; do
    if grep -qF "\$(printf "\twait\t")" "\$1"; then kill -TERM "\$2"; exit; fi
    sleep 0.1
  done' _ "$rlog" "\$PPID" >/dev/null 2>&1 &
exit 1
EOF
REAL_DURABLE="$DURABLE" DROP=early DURABLE="$drop" RUN_LIMIT=20 run 143 --on-question park
expect_rows "pending"
expect_calls "Alpha"

# --- 止まらないランナーは、時間上限で失敗させて残さない ---
label="time limit"
hang="$tmpd/hang.sh"
cat >"$hang" <<EOF
#!/usr/bin/env bash
trap '' TERM
printf '%s\n' "\$PPID" >"$tmpd/hang.ppid"
printf '%s\n' "\$\$" >"$tmpd/hang.pid"
exec sleep 60
EOF
chmod +x "$hang"
if (DURABLE="$hang" RUN_LIMIT=2 run 0) 2>"$tmpd/hang.err"; then
  fail "a runner that does not stop passed"
fi
grep -F 'exit 124, expected 0' "$tmpd/hang.err" >/dev/null || fail "wrong failure: $(cat "$tmpd/hang.err")"
expect_hang_gone() {
  local i pid
  pid="$(cat "$tmpd/hang.pid")"
  for i in 1 2 3 4 5; do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 1
  done
  kill -KILL "$pid" 2>/dev/null || true
  fail "the runner is still alive: $pid"
}
expect_hang_gone

# --- テストが止められたときは、時間上限を待たずにランナーを残さない ---
# ランナーは別のプロセスグループなので、limited の python がシグナルを受けて KILL する
for sig in TERM INT HUP; do
  label="the test is stopped by $sig"
  case "$sig" in TERM) want=143 ;; INT) want=130 ;; HUP) want=129 ;; esac
  rm -f "$tmpd/hang.pid" "$tmpd/hang.ppid"
  RUN_LIMIT=20 limited "$hang" &
  job=$!
  for i in {1..100}; do
    [[ ! -s "$tmpd/hang.pid" ]] || break
    sleep 0.1
  done
  [[ -s "$tmpd/hang.pid" ]] || fail "the runner did not start"
  kill -"$sig" "$(cat "$tmpd/hang.ppid")"
  ec=0
  wait "$job" || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "exit $ec, expected $want"
  expect_hang_gone
done

echo "test-durable-park: OK"
