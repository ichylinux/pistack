#!/usr/bin/env bash
# ichy-durable が書く summary.txt の内容・権限・書けないときの動作の結合テスト（偽 pi と一時リポジトリ）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DURABLE="${DURABLE_UNDER_TEST:-$ROOT/bin/ichy-durable}"
RQ="$ROOT/skills/ichy-autonomous/scripts/run-queue.sh"
NEW_ASK="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING \
  ICHY_MODE_PDM_BASELINE_FILE PI_PROVIDER PI_MODEL PI_REASONING_LEVEL \
  ICHY_PI ICHY_SETUP_CONFIG ICHY_CLAUDE_USAGE ICHY_DURABLE_RUN_ID \
  ICHY_DURABLE_ATTEMPT ICHY_USAGE_LIMIT_LOG ICHY_COMMIT_MODE ICHY_DURABLE_PROC \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE || true

tmpd="$(mktemp -d)"
BG_PIDS=()
cleanup() {
  local p
  for p in ${BG_PIDS[@]+"${BG_PIDS[@]}"}; do
    kill -KILL "$p" 2>/dev/null || true
  done
  rm -rf "$tmpd"
}
trap cleanup EXIT

label="setup"
fail() {
  echo "test-durable-summary: FAIL: $label: $*" >&2
  exit 1
}

# tzdata の無い環境でも +0900 になる書き方
export TZ="JST-9"
export HOME="$tmpd/home"
export TMPDIR="$tmpd/tmp"
export GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$TMPDIR"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main

# 仮想時計
fake_bin="$tmpd/fake-bin"
mkdir -p "$fake_bin"
export FAKE_CLOCK_FILE="$tmpd/clock"
real_date="$(command -v date)"
cat >"$fake_bin/date" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "+%s" ]]; then exec cat "\$FAKE_CLOCK_FILE"; fi
exec "$real_date" "\$@"
EOF
cat >"$fake_bin/sleep" <<'EOF'
#!/usr/bin/env bash
read -r now <"$FAKE_CLOCK_FILE"
printf '%s\n' "$((now + $1))" >"$FAKE_CLOCK_FILE"
EOF
chmod +x "$fake_bin/date" "$fake_bin/sleep"
BASE="$(python3 -c 'import time; print(int(time.mktime((2026, 12, 24, 23, 0, 0, -1, -1, -1))))')"

# ランナーは試行の ID で残プロセスを探すので、並列に走るほかのテストと同じ ID にしない
RUN_ID="20261224-230000-$$"
export PI_HOOK="$tmpd/hook.bash" PI_CALLS="$tmpd/calls"
FAKE_PI="$tmpd/fake-pi.sh"
cat >"$FAKE_PI" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
title="${5#*「}"
title="${title%%」*}"
printf '%s\n' "$title" >>"$PI_CALLS"
n="$(grep -cxF -- "$title" "$PI_CALLS")"
finish() {
  rm -f .pistack/sessions/*-"$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')"-*
  exit 0
}
source "$PI_HOOK"
EOF
chmod +x "$FAKE_PI"
cat >"$tmpd/usage.sh" <<EOF
#!/usr/bin/env bash
printf 'five_hour_utilization=10\nfive_hour_resets_at=\nseven_day_utilization=100\nseven_day_resets_at=%s\n' "$((BASE + 86400))"
EOF
printf '#!/usr/bin/env bash\nexit 3\n' >"$tmpd/usage-fail.sh"

new_project() { # <label> <title...>
  local title ask args=()
  label="$1"
  shift
  : >"$PI_CALLS"
  printf '%s\n' "$BASE" >"$FAKE_CLOCK_FILE"
  proj="$(mktemp -d "$tmpd/proj.XXXXXX")"
  cd "$proj"
  git init -q
  printf 'base\n' >file
  # pistack の .pistack/.gitignore と同じ形（tmp/ を無視し、sessions と claims は追跡可能）
  mkdir -p .pistack .pistack/sessions
  printf 'tmp/\n' >.pistack/.gitignore
  printf 'another session\n' >.pistack/sessions/tracked.md
  git add .
  git commit -qm init
  for title in "$@"; do
    ask="$(ASK_DIR='' bash "$NEW_ASK" "$title")"
    sed -i.bak 's/^status: in-progress$/status: ready/' "$ask" && rm -f "$ask.bak"
    args+=(--slug "$(sed -n 's/^slug: "\(.*\)"$/\1/p' "$ask")")
  done
  ICHY_DURABLE_RUN_ID="$RUN_ID" bash "$RQ" create "${args[@]}" >/dev/null
  run_dir="$proj/.pistack/tmp/runs/$RUN_ID"
  queue="$run_dir/queue"
  sum="$run_dir/summary.txt"
}

check_summary() { # <exit code> ; 終わったあとの summary.txt と出力が、終了コードと queue に合う
  local st n total=0 want=""
  [[ -f "$sum" ]] || fail "no summary.txt: $(cat "$tmpd/err")"
  [[ "$(python3 -c 'import os, sys; print("%o" % (os.stat(sys.argv[1]).st_mode & 0o777))' "$sum")" == 600 ]] || fail "mode is not 600"
  grep -E "^result: $1 [a-z7]" "$sum" >/dev/null || fail "result does not match exit $1: $(cat "$sum")"
  grep -E '^ended: 2026-12-2[45]T' "$sum" >/dev/null || fail "no end time"
  grep -qE '^elapsed: ([0-9]+h[0-9]{2}m|[0-9]+m[0-9]{2}s|[0-9]+s)$' "$sum" || fail "no elapsed line: $(cat "$sum")"
  for st in done parked stopped pending; do
    n="$(grep -c "^$st"$'\t' "$queue" || true)"
    total=$((total + n))
    want+=" $st=$n"
  done
  grep -xF "tasks: total=$total$want" "$sum" >/dev/null || fail "expected 'tasks: total=$total$want': $(cat "$sum")"
  [[ "$(grep -xcF "ichy-durable: summary: $sum" "$tmpd/err")" == 1 ]] || fail "stderr: $(cat "$tmpd/err")"
  [[ ! -s "$tmpd/out" ]] || fail "stdout must be empty: $(cat "$tmpd/out")"
  [[ -z "$(find "$run_dir" -name '.summary*')" ]] || fail "a temporary file is left"
}

run() { # <expected exit> <args...>
  local want="$1" ec=0
  shift
  # --no-progress: この試験は stdout が空であること（進捗の表示は test-durable-progress.sh）
  PATH="$fake_bin:$PATH" ICHY_PI="$FAKE_PI" ICHY_CLAUDE_USAGE="${USAGE:-$tmpd/usage-fail.sh}" \
    "$DURABLE" --mode payg --queue "$RUN_ID" --no-progress "$@" >"$tmpd/out" 2>"$tmpd/err" </dev/null || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "exit $ec, expected $want: $(cat "$tmpd/err")"
}

has() {
  grep -F -- "$1" "$sum" >/dev/null || fail "summary has no '$1': $(cat "$sum")"
}
has_not() {
  if grep -F -- "$1" "$sum" >/dev/null; then
    fail "summary has '$1': $(cat "$sum")"
  fi
}

# --- exit 0。実行中に読むと running。30秒待った分が出る ---
new_project "all done" Alpha Beta
cat >"$PI_HOOK" <<EOF
[[ "\$title\$n" != Alpha1 ]] || exit 1
cp "$sum" "$tmpd/during-\$title"
finish
EOF
run 0
check_summary 0
has "queue: $RUN_ID"
has 'started: 2026-12-24T23:00:00+0900'
has 'ended: 2026-12-24T23:00:30+0900'
has 'elapsed: 30s'
has 'options: on_question=park payg_after=- deadline=- max_resumes=5'
has 'waited: 30s'
has "log: $run_dir/runner.log"
[[ "$(grep -A1 -xF '[01] done  Alpha (alpha)' "$sum")" == *$'\n  attempts: 2  resumes: 1  waited: 30s' ]] || fail "$(cat "$sum")"
has_not 'next:'
grep -xF 'result: running' "$tmpd/during-Alpha" >/dev/null || fail "$(cat "$tmpd/during-Alpha")"
grep -xF 'ended: -' "$tmpd/during-Alpha" >/dev/null || fail "$(cat "$tmpd/during-Alpha")"
grep -xF 'elapsed: 0s' "$tmpd/during-Alpha" >/dev/null || fail "$(cat "$tmpd/during-Alpha")"
grep -xF 'waiting_until: 2026-12-24T23:00:30+0900' "$tmpd/during-Alpha" >/dev/null || fail "$(cat "$tmpd/during-Alpha")"
grep -xF '[01] done  Alpha (alpha)' "$tmpd/during-Beta" >/dev/null || fail "$(cat "$tmpd/during-Beta")"

# --- exit 8。質問の文、パス、stash、制御文字 ---
new_project "parked" Alpha Beta
cat >"$PI_HOOK" <<'EOF'
[[ "$title" == Alpha ]] || finish
printf 'changed\n' >file
for i in $(seq 1 24); do printf 'line-%02d\n' "$i"; done
printf 'Which \033[31mcolor\000 do you want?\tA or B \377\n'
EOF
run 8 --on-question park
check_summary 8
sha="$(git rev-parse 'stash@{0}')"
has '[01] parked  Alpha (alpha)'
has '  reason: pdm-stopped state=start'
has "  file: $(ls "$proj"/.pistack/sessions/*-alpha-*)"
has "  out: $run_dir/logs/01-1.out"
has "  err: $run_dir/logs/01-1.err"
has "  stash: $sha stash@{0}"
has $'    | Which [31mcolor do you want?\tA or B \xef\xbf\xbd'
has '    | line-06'
has_not 'line-05'
[[ "$(grep -c '^    | ' "$sum")" == 20 ]] || fail "expected 20 lines of output"
if LC_ALL=C grep -q $'\033' "$sum" || [[ "$(tr -d '\000' <"$sum" | cksum)" != "$(cksum <"$sum")" ]]; then
  fail "a control character is left"
fi
has "  - 続ける: ichy-durable --queue $RUN_ID"
has "  - [01] 質問に答えて自分で続ける: 作業ツリーが綺麗な状態で git stash pop 'stash@{0}' を実行し"

parked_proj="$proj"

# --- ランナーが戻せない退避には「ランナーが戻す」と案内せず、理由に合う手順を出す ---
runner_restores='ランナーが変更を戻してから再開する'
has "$runner_restores"
new_project "unclean after stash" Alpha
printf 'printf "dist/\\n" >>.gitignore\nmkdir -p dist\nprintf "built\\n" >dist/out\nprintf "changed\\n" >file\n' >"$PI_HOOK"
printf 'node_modules/\n' >>.gitignore
git add .gitignore
git commit -qm ignore
# 退避で .gitignore が戻ると、無視されていた dist/ が未追跡として現れる
run 1 --on-question park
check_summary 1
has 'park=blocked:unclean-after-stash'
has_not "$runner_restores"
has "  - [01] 退避しても作業ツリーに変更が残った。残った変更を確かめ、消さずに git stash apply 'stash@{0}' で退避を戻す。"
has "  - 続ける: ichy-durable --queue $RUN_ID（下の [01] の手順のあと）"
: >"$PI_CALLS"
run 1 --on-question park
label="restore into a dirty tree"
check_summary 1
[[ ! -s "$PI_CALLS" ]] || fail "pi was started"
has '  reason: restore-dirty'
has_not "$runner_restores"
has "  - [01] 作業ツリーに変更があるので退避を戻せない。"
has "このタスクの退避で残った変更なら、消さずに git stash apply 'stash@{0}' で退避を戻す。"
label="the step for unclean-after-stash works"
git stash apply -q 'stash@{0}'
[[ "$(tail -n 1 .gitignore)" == dist/ && "$(cat file dist/out)" == $'changed\nbuilt' ]] || fail "the changes are not back"

# 退避が途中で失敗して、変更が全部残ったとき。無視されたディレクトリを名指しする pathspec で、git に失敗させる
new_project "every change is left after the stash" Alpha
printf 'printf "changed\\n" >file\nprintf "new\\n" >untracked\n' >"$PI_HOOK"
real_git="$(command -v git)"
mkdir -p "$tmpd/fail-git"
cat >"$tmpd/fail-git/git" <<EOF
#!/usr/bin/env bash
[[ "\$1 \${2:-}" != "stash push" ]] || set -- "\$@" ':(top,exclude,literal).pistack/tmp/runs'
exec "$real_git" "\$@"
EOF
chmod +x "$tmpd/fail-git/git"
PATH="$tmpd/fail-git:$PATH" run 1 --on-question park
check_summary 1
has 'park=blocked:unclean-after-stash'
has "消さずに git stash apply 'stash@{0}' で退避を戻す。already exists と出たファイルは、作業ツリーにあるものがそのまま残る。"
has "git stash show --include-untracked 'stash@{0}'"
has "git stash drop 'stash@{0}' を実行してから"
if git stash apply 'stash@{0}' >"$tmpd/apply" 2>&1; then
  fail "git must refuse to write over the untracked file"
fi
grep -F 'untracked already exists' "$tmpd/apply" >/dev/null || fail "unexpected message: $(cat "$tmpd/apply")"
[[ "$(git stash show --include-untracked --name-only 'stash@{0}' | sort)" == $'file\nuntracked' &&
  "$(cat file untracked)" == $'changed\nnew' ]] || fail "the changes are not complete"
[[ "$(git show 'stash@{0}:file' 'stash@{0}^3:untracked')" == $'changed\nnew' ]] || fail "the entry cannot be read"
git stash drop -q 'stash@{0}'
: >"$PI_CALLS"
printf 'cat file untracked >"%s"\nfinish\n' "$tmpd/left" >"$PI_HOOK"
run 0
[[ "$(cat "$PI_CALLS" "$tmpd/left")" == $'Alpha\nchanged\nnew' ]] || fail "Alpha did not go on with its changes"

for option in park stop; do
  new_project "restore conflict ($option)" Alpha
  printf 'printf "task\\n" >file\n' >"$PI_HOOK"
  run 8 --on-question park
  printf 'other\n' >file
  git commit -qam other
  if [[ "$option" == park ]]; then
    run 8 --on-question park
    check_summary 8
    has "  - 続ける: ichy-durable --queue $RUN_ID"
    has_not 'の手順のあと'
  else
    run 1 --on-question stop
    check_summary 1
    has 'の手順のあと'
  fi
  has '  reason: restore-conflict'
  has_not "$runner_restores"
  has "git stash pop 'stash@{0}' を実行して、競合を手で解く"
  has "git stash list に ichy-durable-parked:$RUN_ID/01 が残っていれば"
done

new_project "two entries" Alpha
for i in 1 2; do
  printf '%s\n' "$i" >file
  git stash push -q -m "ichy-durable-parked:$RUN_ID/01 alpha"
done
run 1
check_summary 1
has_not "$runner_restores"
has "  - [01] 同じタスクの退避が複数ある。git stash show -p 'stash@{1}' で中身を確かめ"

new_project "changes of another task" Alpha Beta
printf '[[ "$title" == Beta ]] || { printf "a\\n" >alpha-wip; exit 0; }\nprintf "b\\n" >beta-wip\necho "Claude Code error: hit your 5-hour limit" >&2\nexit 1\n' >"$PI_HOOK"
run 1 --on-question park --max-resumes 0
run 1 --on-question park
check_summary 1
has '  reason: other-task-changes owner=beta'
has_not "$runner_restores"
has '  - [01] 作業ツリーに残っている変更を確かめる。中断した beta の変更なら、先に対話の ichy-mode で「続き」を選んで完了させる。'
has "  - 続ける: ichy-durable --queue $RUN_ID（下の [01] の手順のあと）"

proj="$parked_proj"
cd "$proj"
run_dir="$proj/.pistack/tmp/runs/$RUN_ID"
queue="$run_dir/queue"
sum="$run_dir/summary.txt"
printf 'finish\n' >"$PI_HOOK"

# --- 2回目の起動。前に終わったタスクは earlier run。戻さなかった退避が残れば知らせる ---
rm -f "$proj"/.pistack/sessions/*-alpha-*
run 0
label="second run"
check_summary 0
has '[02] done (earlier run)  Beta (beta)'
has '[01] done  Alpha (alpha)'
has "  stash: $sha stash@{0}"
has "  - [01] 完了したタスクの退避が残っている。要らなければ git stash drop 'stash@{0}'"
[[ "$(cat file)" == base && "$(git rev-parse 'stash@{0}')" == "$sha" ]] || fail "the entry of a finished task was touched"

# --- 異常終了の繰り返しで park したタスクには、質問ではなくログを確かめるよう案内する ---
for change in "" 'printf "changed\n" >file'; do
  new_project "parked after crashes (${change:-no change})" Alpha Beta
  printf '[[ "$title" == Alpha ]] || finish\n%s\nexit 1\n' "$change" >"$PI_HOOK"
  run 8 --max-resumes 0
  check_summary 8
  has '  reason: max-resumes count=0 cause=crash exit=1'
  has_not '質問に答えて'
  has 'err のログで原因を確かめてから'
  if [[ -n "$change" ]]; then has "git stash pop 'stash@{0}' を実行し"; else has_not 'git stash'; fi
done

# --- 変更の無い park と、1行が長い出力 ---
new_project "long line" Alpha
printf 'python3 -c "print(\\"x\\" * 1000 + \\"あ\\" * 4000)"\n' >"$PI_HOOK"
run 8 --on-question park
check_summary 8
[[ "$(python3 -c '
import io, sys
line = [l for l in io.open(sys.argv[1], encoding="utf-8") if l.startswith("    | ")]
print(len(line), line[0][6:].rstrip("\n") == "あ" * 4000)' "$sum" 2>&1)" == "1 True" ]] || fail "expected the last 4000 characters"
has '  - [01] 質問に答えて自分で続ける: 対話の ichy-mode で「続き」を選ぶ'
has_not '  stash:'

# --- exit 1 ---
new_project "stopped" Alpha Beta
printf 'echo "a question"\n' >"$PI_HOOK"
run 1 --on-question stop
check_summary 1
has '[01] stopped  Alpha (alpha)'
has '    | a question'
has '[02] pending  Beta (beta)'

# --- 回帰で止まり、再 fix が使用済み。そのままでは同じ所で止まることと、次の手順を summary と stderr に出す ---
regression_review() { # <front matter に足す行>
  local f
  f="$(printf '%s\n' "$proj"/.pistack/sessions/*-alpha-001-ASK.md)"
  f="${f%-001-ASK.md}-002-REVIEW.md"
  review_file="$f"
  printf -- '---\ntitle: "Alpha"\nslug: "alpha"\nstatus: open\n%s---\n\n## 指摘事項\n\n### R-001 [high] t\n- 場所: a:1\n- 問題: x\n- 状態: regression\n\n## 対応ログ\n' "$1" >"$f"
}
same_place='そのまま再開しても同じ所で止まる。'
rereview='    2. 対話の ichy-mode に、次の文をそのまま渡して再レビューする: レビューして。対象は '
finish_by_queue="    3. 新しいレポートに regression と question が無ければ、ichy-durable --queue $RUN_ID で完了まで進める"
go_on='残りのタスクを先に進める: '
usual="ichy-durable: resume with: ichy-durable --queue $RUN_ID (log: "
in_err() {
  grep -F -- "$1" "$tmpd/err" >/dev/null || fail "stderr has no '$1': $(cat "$tmpd/err")"
}
not_in_err() {
  if grep -F -- "$1" "$tmpd/err" >/dev/null; then fail "stderr has '$1': $(cat "$tmpd/err")"; fi
}
printf 'echo "a regression"\n' >"$PI_HOOK"
new_project "regression with the re-fix used" Alpha Beta
regression_review 'regression_refix: "a/b"
'
run 1 --on-question stop
check_summary 1
has '  reason: pdm-stopped state=resume'
has "  - 続ける: ichy-durable --queue $RUN_ID（下の [01] の手順のあと）"
for text in "  - [01] $same_place" '-alpha-002-REVIEW.md の regression の指摘を読み' "$rereview" \
  "$finish_by_queue" "  - [01] $go_on" \
  "/park-worktree.sh' save --key $RUN_ID/01 --slug 'alpha' " "      ichy-durable --queue $RUN_ID --on-question park"; do
  has "$text"
  in_err "$text"
done
not_in_err "$usual"
# 再レビューの手順が、続ける手順より前に出る
for file in "$sum" "$tmpd/err"; do
  a="$(grep -nF -- "$rereview" "$file" | head -n 1 | cut -d: -f1)"
  b="$(grep -nF -- "$finish_by_queue" "$file" | head -n 1 | cut -d: -f1)"
  (( a < b )) || fail "the re-review should come first: $(cat "$file")"
done
# SPEC が無いときは、止まった REVIEW を対象にする
has "レビューして。対象は $review_file とその実装、"

# 案内のとおりに進める。SPEC があれば対象に名指しし、再レビューで回帰が無くなれば queue が最後まで進む
new_project "the steps lead to the end" Alpha Beta
regression_review 'regression_refix: "a/b"
'
spec_file="${review_file%-002-REVIEW.md}-001-SPEC.md"
printf -- '---\ntitle: "Alpha"\nslug: "alpha"\nnumber: 001\nstatus: implemented\n---\n' >"$spec_file"
run 1 --on-question stop
check_summary 1
has "レビューして。対象は $spec_file とその実装、タイトルは「Alpha」。前回の $review_file の各指摘"
in_err "レビューして。対象は $spec_file とその実装、タイトルは「Alpha」。前回の $review_file の各指摘"
loop_next() {
  bash "$ROOT/skills/ichy-mode/scripts/loop-next.sh" --request resume --start "$1" --latest "$1"
}
[[ "$(loop_next "$review_file")" == next=stop-regression$'\t'* ]] || fail "the old REVIEW should stop"
new_review="$(REVIEW_DIR='' bash "$ROOT/skills/ichy-review/scripts/new-review-file.sh" Alpha --supersede-previous 2>/dev/null)"
bash "$ROOT/skills/ichy-review/scripts/finish-review.sh" "$new_review" >/dev/null || fail "cannot finish $new_review"
[[ "$(loop_next "$new_review")" == next=stop-not-in-loop$'\t'* ]] || fail "the new REVIEW should not stop on a regression: $(loop_next "$new_review")"
# 対話の「続き」は再開先に選ばないが、queue は SPEC から続ける
[[ "$(bash "$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh")" == "no open session" ]] || fail "a clean session should not be listed"
[[ "$(bash "$RQ" state --slug alpha)" == resume$'\t'"$spec_file" ]] || fail "the queue should go on from the SPEC"
printf 'finish\n' >"$PI_HOOK"
run 0
check_summary 0
printf 'echo "a regression"\n' >"$PI_HOOK"

new_project "regression, no other task" Alpha
regression_review 'regression_refix: "a/b"
'
run 1 --on-question stop
check_summary 1
has "$same_place"
in_err "$same_place"
has_not "$go_on"
not_in_err "$go_on"

run 8 --on-question park
label="parked regression"
check_summary 8
has "$same_place"
in_err "$same_place"
has_not "$go_on"
has "    1. このタスクの退避があれば作業ツリーに戻し、$review_file の regression"
has_not '質問に答えて自分で続ける'

# 退避があるときは、戻したあと「続き」ではなく回帰の手順へ進ませる
new_project "parked regression with changes" Alpha
regression_review 'regression_refix: "a/b"
'
printf 'printf "x\\n" >file\necho "a regression"\n' >"$PI_HOOK"
run 8 --on-question park
check_summary 8
has "  - [01] 作業ツリーが綺麗な状態で git stash pop 'stash@{0}' を実行し、下の回帰の手順へ進む"
has "  - [01] $same_place"
has_not '質問に答えて自分で続ける'
printf 'echo "a regression"\n' >"$PI_HOOK"

# 再 fix が未使用なら、再開すれば進む。判定に失敗したときも、従来の案内のまま
new_project "regression with the re-fix unused" Alpha Beta
regression_review ''
run 1 --on-question stop
check_summary 1
has "  - 続ける: ichy-durable --queue $RUN_ID"
has_not "$same_place"
has_not 'の手順のあと'
in_err "$usual"

new_project "the next step cannot be told" Alpha Beta
regression_review 'regression_refix: "a/b"
'
mkdir -p "$tmpd/fail-bash"
cat >"$tmpd/fail-bash/bash" <<EOF
#!$(command -v bash)
[[ "\${1:-}" != */loop-next.sh ]] || exit 1
exec "$(command -v bash)" "\$@"
EOF
chmod +x "$tmpd/fail-bash/bash"
PATH="$tmpd/fail-bash:$PATH" run 1 --on-question stop
check_summary 1
has_not "$same_place"
has_not 'の手順のあと'
in_err "$usual"

new_project "unverified completion" Alpha
printf 'rm -f .pistack/sessions/*\nexit 1\n' >"$PI_HOOK"
run 1
check_summary 1
has '  - [01] 直前のコミットと作業ツリーを確かめてから続ける。次の起動では確認済みとして先へ進む'

# --- exit 5 ---
new_project "7-day limit" Alpha Beta
printf 'echo "Claude Code error: hit your weekly limit" >&2\nexit 1\n' >"$PI_HOOK"
USAGE="$tmpd/usage.sh" run 5
check_summary 5
has 'resets_at: 2026-12-25T23:00:00+0900'
has '[01] pending  Alpha (alpha)'
has '[02] pending  Beta (beta)'
has "  - 続ける: ichy-durable --queue $RUN_ID（2026-12-25T23:00:00+0900 以降）"
run 5
label="7-day limit without the API"
check_summary 5
has 'resets_at: unknown'

# --- exit 6 と、書けないときの動作 ---
new_project "deadline" Alpha
printf 'exit 1\n' >"$PI_HOOK"
printf '%s\n' "$((BASE + 59 * 60 + 40))" >"$FAKE_CLOCK_FILE"
run 6 --deadline 00:00
check_summary 6
has 'options: on_question=park payg_after=- deadline=00:00 max_resumes=5'

new_project "summary.txt is a symlink" Alpha Beta
printf 'keep\n' >"$tmpd/target"
ln -s "$tmpd/target" "$sum"
printf 'finish\n' >"$PI_HOOK"
run 0
[[ -L "$sum" && "$(cat "$tmpd/target")" == keep ]] || fail "the link or its target changed"
[[ "$(grep -c 'warning: cannot write' "$tmpd/err")" == 1 ]] || fail "expected one warning: $(cat "$tmpd/err")"

# --- ほかのランナーが動いているあいだは変えない。TERM では 143 と書く ---
new_project "another runner" Alpha
printf 'trap "exit 143" TERM\n: >"%s"\n/bin/sleep 60 &\nwait "$!"\n' "$tmpd/started" >"$PI_HOOK"
(
  exec env PATH="$fake_bin:$PATH" ICHY_PI="$FAKE_PI" \
    "$DURABLE" --mode payg --queue "$RUN_ID" --no-progress >"$tmpd/out1" 2>"$tmpd/err1" </dev/null
) &
runner=$!
BG_PIDS+=("$runner")
i=0
while [[ ! -e "$tmpd/started" ]]; do
  i=$((i + 1))
  (( i < 1000 )) || fail "pi did not start: $(cat "$tmpd/err1")"
  /bin/sleep 0.02
done
printf 'marker\n' >>"$sum"
before="$(cat "$sum")"
ec=0
ICHY_PI="$FAKE_PI" "$DURABLE" --mode payg --queue "$RUN_ID" >/dev/null 2>"$tmpd/err" </dev/null || ec=$?
[[ "$ec" -eq 7 && "$(cat "$sum")" == "$before" ]] || fail "exit $ec, or summary.txt changed"
if grep -F 'summary:' "$tmpd/err" >/dev/null; then
  fail "exit 7 must not name the summary"
fi
kill -TERM "$runner"
ec=0
wait "$runner" || ec=$?
label="TERM"
[[ "$ec" -eq 143 ]] || fail "exit $ec: $(cat "$tmpd/err1")"
cp "$tmpd/err1" "$tmpd/err"
cp "$tmpd/out1" "$tmpd/out"
check_summary 143

echo "test-durable-summary: OK"
