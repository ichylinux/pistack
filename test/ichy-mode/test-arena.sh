#!/usr/bin/env bash
# arena.sh の回帰テスト。pi はスタブに置き換え、一時 git リポジトリで動かす。
# 実モデルは呼ばない。
set -euo pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ARENA="$ROOT/skills/ichy-mode/scripts/arena.sh"
NEW_ARENA="$ROOT/skills/ichy-mode/scripts/new-arena-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-arena: FAIL: $*" >&2
  exit 1
}

export ICHY_SETUP_CONFIG="$tmpd/models.conf"
# 利用者の実行環境（Claude Code など）によらず、pi のホストとして動かす
export ICHY_SETUP_HOST=pi
export TMPDIR="$tmpd/tmp"
mkdir -p "$TMPDIR"
unset ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING ICHY_MODE_TITLE_STATE
unset PI_MODEL PI_PROVIDER PI_REASONING_LEVEL PI_SESSION_ID ICHY_MODE_SUBAGENT
export ICHY_AWAIT_INTERVAL=0.2
export ICHY_AWAIT_TIMEOUT=120

# スタブ pi: 記録し、作業ツリーに候補ごとのファイルを作る。
# .pistack 配下のファイルは候補差分に入らないことを確かめるために作る。
cat >"$tmpd/pi" <<'STUB'
#!/usr/bin/env bash
# The model list ichy-models.sh reads for a pool (not recorded). gone/impl-x is not listed.
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context\n'
  printf '%s\n' 'openai impl-a 1M' 'anthropic impl-b@300k 300K' 'google impl-c 1M' 'xai impl-d 1M' \
    'openai rev-same 1M' 'anthropic rev-other@1m 1M' 'openai only 1M' 'openai a 1M' 'openai b 1M' 'anthropic b 1M' 'openai x 1M'
  exit 0
fi
printf 'cwd=%s provider=%s model=%s thinking=%s\n' "$PWD" "${ICHY_MODE_PROVIDER:-}" "${ICHY_MODE_MODEL:-}" "${ICHY_MODE_THINKING:-}" >>"$STUB_LOG"
if [[ -n "${ICHY_MODE_MODEL:-}" ]]; then
  echo "change by ${ICHY_MODE_MODEL}" >"$PWD/cand-${ICHY_MODE_MODEL}.txt"
  mkdir -p "$PWD/.pistack/sessions"
  echo "# child spec" >"$PWD/.pistack/sessions/child-001-SPEC.md"
fi
# STUB_COMMIT=1: the candidate commits its change on its own branch (worktree)
if [[ "${STUB_COMMIT:-0}" == 1 && -n "${ICHY_MODE_MODEL:-}" ]]; then
  git -C "$PWD" add -A -- . ':(exclude).pistack'
  git -C "$PWD" commit -q -m "candidate ${ICHY_MODE_MODEL}"
fi
# STUB_FAIL_MODEL=<model>: that candidate exits non-zero
if [[ -n "${STUB_FAIL_MODEL:-}" && "${ICHY_MODE_MODEL:-}" == "$STUB_FAIL_MODEL" ]]; then
  echo "child-failed"
  exit 7
fi
echo "child-summary"
exit 0
STUB
chmod +x "$tmpd/pi"
export ICHY_PI="$tmpd/pi"
export STUB_LOG="$tmpd/pi.log"
: >"$STUB_LOG"

# 設定: implementer_pool は5件（うち gone/impl-x は一覧に無いので外れる）、
# reviewer_pool は親（openai）と同じ provider が先頭。@ はモデル ID の一部。
cat >"$ICHY_SETUP_CONFIG" <<'CFG'
[pi]
implementer_pool=openai/impl-a,gone/impl-x,anthropic/impl-b@300k,google/impl-c,xai/impl-d
reviewer_pool=openai/rev-same,anthropic/rev-other@1m
CFG

# 一時 git リポジトリ（HEAD あり、.pistack/sessions あり）
repo="$tmpd/repo"
mkdir -p "$repo/.pistack/sessions"
git -C "$repo" init -q
git -C "$repo" config user.email test@example.invalid
git -C "$repo" config user.name test
echo base >"$repo/base.txt"
git -C "$repo" add base.txt
git -C "$repo" commit -q -m init
SPEC="$repo/.pistack/sessions/2026-12-08-arena-test-001-SPEC.md"
REVIEW="$repo/.pistack/sessions/2026-12-08-arena-test-002-REVIEW.md"
echo "# spec" >"$SPEC"
echo "# review" >"$REVIEW"

# AC-004: 先頭3件を順に出す
got="$(PI_PROVIDER=openai bash "$ARENA" candidates)"
want="$(printf '%s\n%s\n%s' 'openai/impl-a' 'anthropic/impl-b@300k' 'google/impl-c')"
[[ "$got" == "$want" ]] || fail "candidates should be the first 3 entries in order: $got"

# AC-004: 2件未満は exit 1
printf '[pi]\nimplementer_pool=openai/only\n' >"$tmpd/one.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/one.conf" bash "$ARENA" candidates >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "one pool entry should exit 1 (got $ec)"

# AC-005: 親と別 provider の reviewer を選ぶ。全部同じなら exit 3
judge="$(PI_PROVIDER=openai bash "$ARENA" pick-judge)"
[[ "$judge" == "$(printf 'provider=anthropic\nmodel=rev-other@1m\nthinking=')" ]] \
  || fail "pick-judge should choose the other provider: $judge"
printf '[pi]\nreviewer_pool=openai/a,openai/b\n' >"$tmpd/same.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/same.conf" PI_PROVIDER=openai bash "$ARENA" pick-judge >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "no cross-provider judge should exit 3 (got $ec)"

# AC-014: claude は別ベンダーの judge を持てないので arena を起動しない（exit 3）
set +e
ICHY_SETUP_HOST=claude bash "$ARENA" candidates >/dev/null 2>&1; ec1=$?
ICHY_SETUP_HOST=claude PI_PROVIDER=openai bash "$ARENA" pick-judge >/dev/null 2>&1; ec2=$?
ICHY_SETUP_HOST=claude bash "$ARENA" prepare --cwd "$repo" >/dev/null 2>&1; ec3=$?
set -e
[[ "$ec1" -eq 3 && "$ec2" -eq 3 && "$ec3" -eq 3 ]] || fail "claude host should exit 3 (got $ec1 $ec2 $ec3)"

# AC-015: cursor は cursor_pool の slug を候補にし、judge は親と別ベンダーの slug を選ぶ
cur="$tmpd/cursor.conf"
cat >"$cur" <<'CFG'
[pi]
[cursor]
implementer_cursor_pool=claude-sonnet-4,gpt-5,gemini-2.5-pro,grok-4
reviewer_cursor_pool=claude-haiku-4,gpt-5-mini
CFG
got="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" candidates)"
want="$(printf '%s\n%s\n%s' 'claude-sonnet-4' 'gpt-5' 'gemini-2.5-pro')"
[[ "$got" == "$want" ]] || fail "cursor candidates should be the first 3 slugs: $got"
# 親が分からない（スナップショットも --parent も無い）と exit 3。[pdm] cursor_model は読まない
printf '[cursor]\npdm_cursor_model=claude-sonnet-4\n' >"$tmpd/cursor-pdmkey.conf"
cat "$cur" >>"$tmpd/cursor-pdmkey.conf"
set +e
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/no-such-snapshot" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-pdmkey.conf" bash "$ARENA" pick-judge >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "cursor judge must not read pdm cursor_model (exit $ec)"
printf 'baseline=none\neffort=\n' >"$tmpd/snap-none"
set +e
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-none" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "a none snapshot gives no parent (exit $ec)"
# --parent が無ければ開始時スナップショットの baseline を親にする
printf 'baseline=claude-sonnet-4\neffort=\n' >"$tmpd/snap-claude"
judge="$(ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-claude" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge)"
[[ "$judge" == "$(printf 'provider=openai\nmodel=gpt-5-mini\nthinking=')" ]] \
  || fail "cursor judge should be another vendor than the snapshot slug (claude): $judge"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --parent gpt-5 >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "cursor judge with --parent gpt-5 should pick a non-openai slug (exit $ec)"
printf '[cursor]\nimplementer_cursor_pool=claude-a,claude-b\nreviewer_cursor_pool=claude-c\n' >"$tmpd/cursor-noparent.conf"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-noparent.conf" bash "$ARENA" pick-judge >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "unknown parent slug should exit 3 (got $ec)"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" fanout --run "$tmpd" --arena x --spec y >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "fanout should refuse non-pi hosts (exit $ec)"

# prepare: 候補の worktree とブランチ
prep="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo")"
run="$(printf '%s\n' "$prep" | sed -n 's/^run=//p')"
[[ -d "$run" ]] || fail "prepare should print an existing run dir"
[[ "$(printf '%s\n' "$prep" | sed -n 's/^candidates=//p')" == "3" ]] || fail "prepare should make 3 candidates"
[[ "$(git -C "$repo" worktree list | grep -c "$run/wt/")" -eq 3 ]] || fail "three candidate worktrees expected"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq 3 ]] || fail "three arena branches expected"

ARENA_FILE="$(bash "$NEW_ARENA" --session "$REVIEW")"
[[ "$(basename "$ARENA_FILE")" == "2026-12-08-arena-test-003-ARENA.md" ]] || fail "ARENA numbering: $ARENA_FILE"

# AC-015（続き）: cursor でも prepare / tasks / finish が動き、候補の worktree は残らない
curprep="$(cd "$repo" && ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" prepare --cwd "$repo" --parent claude-sonnet-4)"
currun="$(printf '%s\n' "$curprep" | sed -n 's/^run=//p')"
[[ -d "$currun" ]] || fail "cursor prepare should make a run dir"
curtasks="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" tasks --run "$currun" --arena "$ARENA_FILE" --spec "$SPEC")"
[[ "$(printf '%s\n' "$curtasks" | wc -l | tr -d ' ')" -eq 3 ]] || fail "cursor tasks should list 3 candidates"
[[ "$(printf '%s\n' "$curtasks" | sed -n 1p | cut -d'|' -f2)" == "claude-sonnet-4" ]] || fail "cursor task 1 should carry the slug"
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" finish --run "$currun" --arena "$ARENA_FILE" >/dev/null
curid="$(basename "$currun")"
[[ -z "$(git -C "$repo" branch --list "arena/$curid*")" ]] || fail "cursor finish should remove its arena branches"

# --parent が無い cursor の prepare は開始時スナップショットの baseline を親にする（前置が要る）
set +e
(cd "$repo" && ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" prepare --cwd "$repo" >/dev/null 2>&1); ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "cursor prepare without --parent or snapshot should exit 3 (got $ec)"
snapprep="$(cd "$repo" && ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-claude" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" prepare --cwd "$repo")" \
  || fail "cursor prepare with a snapshot should succeed"
snaprun="$(printf '%s\n' "$snapprep" | sed -n 's/^run=//p')"
[[ -d "$snaprun" ]] || fail "cursor prepare with a snapshot should make a run dir"
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" finish --run "$snaprun" --arena "$ARENA_FILE" >/dev/null

# frame / judge / graft は sync の dispatch を通る（スタブが記録する）
PI_PROVIDER=openai bash "$ARENA" frame --run "$run" --arena "$ARENA_FILE" --title "arena test" --review "$REVIEW" >/dev/null
grep -q 'provider= model= ' "$STUB_LOG" || fail "frame should use the techlead config (no ICHY_MODE_* here)"

# AC-006: fanout は候補ごとに別の provider / model / thinking と、その worktree で起動する
: >"$STUB_LOG"
PI_PROVIDER=openai bash "$ARENA" fanout --run "$run" --arena "$ARENA_FILE" --spec "$SPEC" >"$tmpd/fanout.out"
grep -qx "$run/c1.out status=0" "$tmpd/fanout.out" || fail "fanout candidate 1 status: $(cat "$tmpd/fanout.out")"
grep -qx "$run/c3.out status=0" "$tmpd/fanout.out" || fail "fanout candidate 3 status"
for want in \
  "cwd=$run/wt/1 provider=openai model=impl-a thinking=" \
  "cwd=$run/wt/2 provider=anthropic model=impl-b@300k thinking=" \
  "cwd=$run/wt/3 provider=google model=impl-c thinking="; do
  grep -qxF "$want" "$STUB_LOG" || fail "fanout record missing: $want"
done
grep -q -- '--label' "$run/c1.out/stderr" 2>/dev/null && fail "label is not an argv in the child stderr"
grep -q '^dispatch: model execute ichy-execute implementer_pool #1$' "$run/c1.out/stderr" \
  || fail "candidate 1 stderr should carry the pool label"

# AC-007: collect は候補の変更（追跡・未追跡）を含み、.pistack は含まない
collect_out="$(PI_PROVIDER=openai bash "$ARENA" collect --run "$run")"
[[ "$collect_out" == *"c1 files=1"* ]] || fail "collect output: $collect_out"
grep -q 'cand-impl-a.txt' "$run/c1.patch" || fail "patch 1 should contain the new file"
grep -q 'cand-impl-b@300k.txt' "$run/c2.patch" || fail "patch 2 should contain its file"
grep -q '\.pistack' "$run/c1.patch" && fail "patch must not contain .pistack files"

# judge / graft も記録に残る（judge は別 provider、graft は implementer の一次）
PI_PROVIDER=openai bash "$ARENA" judge --run "$run" --arena "$ARENA_FILE" --title "arena test" >/dev/null
grep -q 'provider=anthropic model=rev-other@1m thinking=' "$STUB_LOG" || fail "judge should use the other provider"
PI_PROVIDER=openai bash "$ARENA" graft --run "$run" --arena "$ARENA_FILE" --spec "$SPEC" --title "arena test" \
  >/dev/null 2>"$tmpd/graft.err"
grep -q '^dispatch: model execute ichy-execute openai/impl-a$' "$tmpd/graft.err" \
  || fail "graft should use the implementer primary: $(cat "$tmpd/graft.err")"
last="$(tail -n 1 "$STUB_LOG")"
[[ "$last" == "cwd=$repo provider= model= thinking=" ]] \
  || fail "graft should run in the main work tree: $last"

# AC-008: finish は候補の diff stat と patch を ARENA に書き、worktree とブランチを消す
PI_PROVIDER=openai bash "$ARENA" finish --run "$run" --arena "$ARENA_FILE" >/dev/null
grep -q '^status: finished$' "$ARENA_FILE" || fail "ARENA status should be finished"
grep -q '^### c1（openai/impl-a）$' "$ARENA_FILE" || fail "ARENA should list candidate 1"
grep -q 'cand-impl-a.txt' "$ARENA_FILE" || fail "ARENA should record the candidate diff"
[[ "$(git -C "$repo" worktree list | grep -c "$run/wt/" || true)" -eq 0 ]] || fail "candidate worktrees should be removed"
[[ -z "$(git -C "$repo" branch --list 'arena/*')" ]] || fail "arena branches should be removed"
[[ ! -e "$run" ]] || fail "run dir should be removed"
[[ -f "$repo/base.txt" ]] || fail "main work tree must be untouched"

# 候補が2件未満のとき prepare は何も作らない
printf '[pi]\nimplementer_pool=openai/only\n' >"$tmpd/one.conf"
before="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
set +e
ICHY_SETUP_CONFIG="$tmpd/one.conf" bash "$ARENA" prepare --cwd "$repo" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "prepare with one entry should exit 1 (got $ec)"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$before" ]] || fail "prepare must not create branches on failure"

# R-003: no cross-provider judge: prepare exits 3 before it creates a worktree, a branch, or a run dir
printf '[pi]\nimplementer_pool=openai/a,anthropic/b\nreviewer_pool=openai/x\n' >"$tmpd/nojudge.conf"
wt_before="$(git -C "$repo" worktree list | wc -l | tr -d ' ')"
br_before="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
tmp_before="$(ls "$TMPDIR" | wc -l | tr -d ' ')"
set +e
ICHY_SETUP_CONFIG="$tmpd/nojudge.conf" PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "prepare without a cross-provider judge should exit 3 (got $ec)"
[[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq "$wt_before" ]] || fail "prepare without judge must not add worktrees"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$br_before" ]] || fail "prepare without judge must not add branches"
[[ "$(ls "$TMPDIR" | wc -l | tr -d ' ')" -eq "$tmp_before" ]] || fail "prepare without judge must not leave a run dir"

# R-004: a candidate that exits non-zero makes fanout fail with that status; the status is still listed
ARENA_F="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepF="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo")"
runF="$(printf '%s\n' "$prepF" | sed -n 's/^run=//p')"
set +e
STUB_FAIL_MODEL=impl-b@300k PI_PROVIDER=openai bash "$ARENA" fanout --run "$runF" --arena "$ARENA_F" --spec "$SPEC" \
  >"$tmpd/fanoutF.out" 2>"$tmpd/fanoutF.err"
ecF=$?
set -e
[[ "$ecF" -eq 7 ]] || fail "fanout with a failed candidate should exit with its status (got $ecF)"
grep -qx "$runF/c2.out status=7" "$tmpd/fanoutF.out" || fail "fanout should list the failed candidate status: $(cat "$tmpd/fanoutF.out")"
grep -q 'did not succeed' "$tmpd/fanoutF.err" || fail "fanout should say a candidate did not succeed"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runF" --arena "$ARENA_F" >/dev/null
[[ -z "$(git -C "$repo" branch --list 'arena/*')" ]] || fail "finish after a failed fanout should remove arena branches"

# R-005: a candidate that commits on its branch still yields its change in the patch, and HEAD of the main tree does not move
ARENA_C="$(bash "$NEW_ARENA" --session "$REVIEW")"
head_before="$(git -C "$repo" rev-parse HEAD)"
prepC="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo")"
runC="$(printf '%s\n' "$prepC" | sed -n 's/^run=//p')"
STUB_COMMIT=1 PI_PROVIDER=openai bash "$ARENA" fanout --run "$runC" --arena "$ARENA_C" --spec "$SPEC" >/dev/null
PI_PROVIDER=openai bash "$ARENA" collect --run "$runC" >/dev/null
grep -q 'cand-impl-a.txt' "$runC/c1.patch" || fail "a committed candidate change must still be in the patch"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$head_before" ]] || fail "candidate commits must not move the main HEAD"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runC" --arena "$ARENA_C" >/dev/null
grep -q 'cand-impl-a.txt' "$ARENA_C" || fail "ARENA should record the committed candidate diff"
[[ -z "$(git -C "$repo" branch --list 'arena/*')" ]] || fail "finish should remove the committing candidate branches"

echo "test-arena: OK"
