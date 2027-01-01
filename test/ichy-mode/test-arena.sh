#!/usr/bin/env bash
# arena.sh の回帰テスト。pi はスタブに置き換え、一時 git リポジトリで動かす。
# 実モデルは呼ばない。
set -euo pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MODELS_SH="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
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
unset ICHY_MODE_PDM_BASELINE_FILE ICHY_PDM_BASELINE_REPO CURSOR_SESSION_ID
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

# 設定: ホストの一覧1本（gone/impl-x は pi の一覧に無いので外れる）。@ はモデル ID の一部。
# 候補は --pick（implementer の幅で絞った2〜3件、PdM が選ぶ）。judge は --judge（reviewer の幅で絞った列から PdM が選んだ1件、親と別 provider）。
bash "$MODELS_SH" set --pool \
  'openai/impl-a,gone/impl-x,anthropic/impl-b@300k,google/impl-c,xai/impl-d,openai/rev-same,anthropic/rev-other@1m' >/dev/null
PICK='openai/impl-a,anthropic/impl-b@300k,google/impl-c'
JUDGE='anthropic/rev-other@1m'

# 一時 git リポジトリ（HEAD あり、.pistack/sessions あり）
repo="$tmpd/repo"
mkdir -p "$repo/.pistack/sessions"
git -C "$repo" init -q
git -C "$repo" config user.email test@example.invalid
git -C "$repo" config user.name test
echo base >"$repo/base.txt"
git -C "$repo" add base.txt
git -C "$repo" commit -q -m init
# 実行環境の git トップ（実リポジトリ）やエージェントセッションのスナップショットを読まない
export ICHY_PDM_BASELINE_REPO="$repo"
SPEC="$repo/.pistack/sessions/2026-12-08-arena-test-001-SPEC.md"
REVIEW="$repo/.pistack/sessions/2026-12-08-arena-test-002-REVIEW.md"
echo "# spec" >"$SPEC"
echo "# review" >"$REVIEW"

# AC-007: --pick は必須。省くと exit 1、stdout は空、stderr に --pick
set +e
PI_PROVIDER=openai bash "$ARENA" candidates >"$tmpd/nopick.out" 2>"$tmpd/nopick.err"
nopick_ec=$?
set -e
[[ "$nopick_ec" -eq 1 && ! -s "$tmpd/nopick.out" ]] || fail "candidates without --pick exits 1 with no output (got $nopick_ec)"
grep -qF -- '--pick' "$tmpd/nopick.err" || fail "candidates without --pick names --pick"
# AC-004: --pick の順に出す
got="$(PI_PROVIDER=openai bash "$ARENA" candidates --pick "$PICK")"
want="$(printf '%s\n%s\n%s' 'openai/impl-a' 'anthropic/impl-b@300k' 'google/impl-c')"
[[ "$got" == "$want" ]] || fail "candidates should be the picked entries in order: $got"

# AC-004: 2件未満は exit 1
ICHY_SETUP_CONFIG="$tmpd/one.conf" bash "$MODELS_SH" set --pool 'openai/only' >/dev/null
set +e
ICHY_SETUP_CONFIG="$tmpd/one.conf" bash "$ARENA" candidates >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "one pool entry should exit 1 (got $ec)"

# AC-009 / AC-010: --judge は1件を検査して出す。省略 1、空 3、一覧に無い・複数 1、親と同じ provider 3。stdout は空
judge="$(PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'anthropic/rev-other@1m')"
[[ "$judge" == "$(printf 'provider=anthropic\nmodel=rev-other@1m\nthinking=')" ]] \
  || fail "pick-judge should print the entry it is given: $judge"
judge="$(PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'anthropic/impl-b@300k')"
[[ "$judge" == "$(printf 'provider=anthropic\nmodel=impl-b@300k\nthinking=')" ]] \
  || fail "pick-judge keeps the given entry, not the first of the list: $judge"
expect_judge_exit() { # <expected exit> <msg> <command...>
  local want="$1" msg="$2" jec=0
  shift 2
  "$@" >"$tmpd/pj.out" 2>"$tmpd/pj.err" || jec=$?
  [[ "$jec" -eq "$want" ]] || fail "$msg (exit $want expected, got $jec)"
  [[ ! -s "$tmpd/pj.out" ]] || fail "$msg prints nothing on stdout"
}
expect_judge_exit 1 "pick-judge without --judge" env PI_PROVIDER=openai bash "$ARENA" pick-judge
expect_judge_exit 3 "pick-judge with an empty --judge" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge ""
expect_judge_exit 1 "pick-judge with an entry outside the list" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'nowhere/zzz'
expect_judge_exit 1 "pick-judge with two entries" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'anthropic/rev-other@1m,openai/rev-same'
expect_judge_exit 3 "pick-judge with the parent provider" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'openai/rev-same'
expect_judge_exit 1 "pick-judge with the removed --judge-from" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge-from 'anthropic/rev-other@1m'
# 改行で複数に分かれた --judge は、どれか1行が一覧にあっても1要素ではないので exit 1
nl_judge=$'nowhere/zzz\nanthropic/rev-other@1m'
expect_judge_exit 1 "pick-judge with a newline-separated --judge" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge "$nl_judge"
nl_judge2=$'anthropic/rev-other@1m\nnowhere/zzz'
expect_judge_exit 1 "pick-judge with a newline-separated --judge (listed first)" env PI_PROVIDER=openai bash "$ARENA" pick-judge --judge "$nl_judge2"
ICHY_SETUP_CONFIG="$tmpd/same.conf" bash "$MODELS_SH" set --pool 'openai/a,openai/b' >/dev/null
expect_judge_exit 3 "a list of one provider has no other-provider judge" env ICHY_SETUP_CONFIG="$tmpd/same.conf" PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'openai/b'

# reviewer の幅に入る要素が無い（filter が mode=nearest）ときは空の --judge-from を渡す。
# 空は省略と区別され、一覧全体に戻らず exit 3。
ICHY_SETUP_CONFIG="$tmpd/weak.conf" bash "$MODELS_SH" set --pool 'alt/weak,parent/weak' >/dev/null
cat >"$tmpd/pi-weak" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then printf 'provider model\nalt weak\nparent weak\n'; exit 0; fi
exit 0
STUB
chmod +x "$tmpd/pi-weak"
printf 'baseline=parent/strong\neffort=\n' >"$tmpd/snap-parent"
SR="$ROOT/skills/ichy-mode/scripts/strength-range.sh"
jf="$(ICHY_PI="$tmpd/pi-weak" ICHY_SETUP_CONFIG="$tmpd/weak.conf" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-parent" bash "$SR" filter \
  --role reviewer --entries 'alt/weak,parent/weak' --label alt/weak=weaker --label parent/weak=weaker 2>"$tmpd/sr.err" | paste -sd, -)"
grep -q 'mode=nearest' "$tmpd/sr.err" || fail "all-weaker entries are out of the reviewer range"
[[ -n "$jf" ]] || fail "filter still prints the nearest entries"
# 手順 0 のとおり、mode=nearest のときは --judge-from を空にする
set +e
ICHY_PI="$tmpd/pi-weak" ICHY_SETUP_CONFIG="$tmpd/weak.conf" PI_PROVIDER=parent bash "$ARENA" pick-judge --judge "" >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "an empty --judge-from must not fall back to the whole list (exit $ec)"
wt_b="$(git -C "$repo" worktree list | wc -l | tr -d ' ')"
br_b="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
tmp_b="$(ls "$TMPDIR" | wc -l | tr -d ' ')"
set +e
ICHY_PI="$tmpd/pi-weak" ICHY_SETUP_CONFIG="$tmpd/weak.conf" PI_PROVIDER=parent bash "$ARENA" prepare --cwd "$repo" --pick 'alt/weak,parent/weak' --judge "" >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "prepare with an empty --judge-from exits 3 (got $ec)"
[[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq "$wt_b" ]] || fail "an empty --judge-from adds no worktree"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$br_b" ]] || fail "an empty --judge-from adds no branch"
[[ "$(ls "$TMPDIR" | wc -l | tr -d ' ')" -eq "$tmp_b" ]] || fail "an empty --judge-from leaves no run dir"
# 範囲内が親ベンダーだけでも不発（pi / cursor）
set +e
ICHY_PI="$tmpd/pi-weak" ICHY_SETUP_CONFIG="$tmpd/weak.conf" PI_PROVIDER=parent bash "$ARENA" pick-judge --judge 'parent/weak' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "only the parent provider in range gives no judge (exit $ec)"

# AC-014: claude は別ベンダーの judge を持てないので arena を起動しない（exit 3）
set +e
ICHY_SETUP_HOST=claude bash "$ARENA" candidates >/dev/null 2>&1; ec1=$?
ICHY_SETUP_HOST=claude PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'gpt-5' >/dev/null 2>&1; ec2=$?
ICHY_SETUP_HOST=claude bash "$ARENA" prepare --cwd "$repo" >/dev/null 2>&1; ec3=$?
set -e
[[ "$ec1" -eq 3 && "$ec2" -eq 3 && "$ec3" -eq 3 ]] || fail "claude host should exit 3 (got $ec1 $ec2 $ec3)"

# AC-015: cursor は cursor_pool の slug を候補にし、judge は親と別ベンダーの slug を選ぶ
cur="$tmpd/cursor.conf"
ICHY_SETUP_CONFIG="$cur" bash "$MODELS_SH" set --cursor-pool \
  'claude-sonnet-4,gpt-5,gemini-2.5-pro,grok-4,claude-haiku-4,gpt-5-mini' >/dev/null
got="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" candidates --pick 'claude-sonnet-4,gpt-5,gemini-2.5-pro')"
want="$(printf '%s\n%s\n%s' 'claude-sonnet-4' 'gpt-5' 'gemini-2.5-pro')"
[[ "$got" == "$want" ]] || fail "cursor candidates should be the first 3 slugs: $got"
# 親が分からない（スナップショットも --parent も無い）と exit 3。旧 pdm_cursor_model 相当のキーは読まない
printf '[pistack]\n\tversion = 2\n[cursor]\n\tpdm-cursor-model = claude-sonnet-4\n\tmodel = claude-sonnet-4\n\tmodel = gpt-5\n\tmodel = gemini-2.5-pro\n\tmodel = grok-4\n\tmodel = claude-haiku-4\n\tmodel = gpt-5-mini\n' >"$tmpd/cursor-pdmkey.conf"
set +e
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/no-such-snapshot" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-pdmkey.conf" bash "$ARENA" pick-judge --judge 'gpt-5' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "cursor judge must not read pdm cursor_model (exit $ec)"
printf 'baseline=none\neffort=\n' >"$tmpd/snap-none"
set +e
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-none" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --judge 'gpt-5' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "a none snapshot gives no parent (exit $ec)"
# --parent が無ければ開始時スナップショットの baseline を親にする
printf 'baseline=claude-sonnet-4\neffort=\n' >"$tmpd/snap-claude"
judge="$(ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-claude" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --judge 'gpt-5-mini')"
[[ "$judge" == "$(printf 'provider=openai\nmodel=gpt-5-mini\nthinking=')" ]] \
  || fail "cursor judge should be another vendor than the snapshot slug (claude): $judge"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --parent claude-sonnet-4 --judge "" >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "cursor: an empty --judge-from gives no judge (exit $ec)"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --parent claude-sonnet-4 --judge 'claude-haiku-4' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "cursor: only the parent vendor in range gives no judge (exit $ec)"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --parent gpt-5 --judge 'gemini-2.5-pro' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "cursor judge with --parent gpt-5 should pick a non-openai slug (exit $ec)"
ICHY_SETUP_CONFIG="$tmpd/cursor-noparent.conf" bash "$MODELS_SH" set --cursor-pool 'claude-a,claude-b,claude-c' >/dev/null
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-noparent.conf" bash "$ARENA" pick-judge --judge 'claude-a' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "unknown parent slug should exit 3 (got $ec)"
# a hand-written v2 Cursor list with padding around the values: the entries are the
# trimmed slugs, for --pick, --judge-from, and the vendor of the default judge
printf '[pistack]\n\tversion = 2\n[cursor]\n\tmodel =   claude-haiku  \n\tmodel = claude-sonnet\n\tmodel = gpt-5\n' >"$tmpd/cursor-space.conf"
got="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-space.conf" bash "$ARENA" candidates --pick 'claude-haiku,gpt-5')" ||
  fail "cursor: --pick takes trimmed entries of a spaced list"
[[ "$got" == "$(printf 'claude-haiku\ngpt-5')" ]] || fail "cursor: --pick of a spaced list: $got"
got="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-space.conf" bash "$ARENA" candidates --pick 'claude-haiku, claude-sonnet, gpt-5')"
[[ "$got" == "$(printf 'claude-haiku\nclaude-sonnet\ngpt-5')" ]] || fail "cursor: candidates of a spaced list are trimmed: $got"
judge="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$tmpd/cursor-space.conf" bash "$ARENA" pick-judge --parent claude-opus --judge 'gpt-5')" ||
  fail "cursor: --judge takes a trimmed entry of a spaced list"
[[ "$judge" == "$(printf 'provider=openai\nmodel=gpt-5\nthinking=')" ]] ||
  fail "cursor: the judge of a spaced list is another vendor: $judge"
set +e
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" fanout --run "$tmpd" --arena x --spec y >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "fanout should refuse non-pi hosts (exit $ec)"

# 改行を含む --judge の prepare は exit 1、stdout は空、worktree・ブランチ・run dir を増やさない
wt_nl="$(git -C "$repo" worktree list | wc -l | tr -d ' ')"
br_nl="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
tmp_nl="$(ls "$TMPDIR" | wc -l | tr -d ' ')"
set +e
(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$nl_judge" >"$tmpd/nl.out" 2>/dev/null); ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "prepare with a newline-separated --judge should exit 1 (got $ec)"
[[ ! -s "$tmpd/nl.out" ]] || fail "prepare with a newline-separated --judge prints nothing (got: $(cat "$tmpd/nl.out"))"
[[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq "$wt_nl" ]] || fail "a newline-separated --judge adds no worktree"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$br_nl" ]] || fail "a newline-separated --judge adds no branch"
[[ "$(ls "$TMPDIR" | wc -l | tr -d ' ')" -eq "$tmp_nl" ]] || fail "a newline-separated --judge leaves no run dir"

# prepare: 候補の worktree とブランチ
prep="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
run="$(printf '%s\n' "$prep" | sed -n 's/^run=//p')"
[[ -d "$run" ]] || fail "prepare should print an existing run dir"
[[ "$(printf '%s\n' "$prep" | sed -n 's/^candidates=//p')" == "3" ]] || fail "prepare should make 3 candidates"
[[ "$(git -C "$repo" worktree list | grep -c "$run/wt/")" -eq 3 ]] || fail "three candidate worktrees expected"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq 3 ]] || fail "three arena branches expected"
[[ "$(cat "$run/judge")" == "$(printf 'provider=anthropic\nmodel=rev-other@1m\nthinking=')" ]] \
  || fail "prepare should record the judge chosen from --judge-from: $(cat "$run/judge")"

ARENA_FILE="$(bash "$NEW_ARENA" --session "$REVIEW")"
[[ "$(basename "$ARENA_FILE")" == "2026-12-08-arena-test-003-ARENA.md" ]] || fail "ARENA numbering: $ARENA_FILE"

# AC-015（続き）: cursor でも prepare / tasks / finish が動き、候補の worktree は残らない
curprep="$(cd "$repo" && ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" prepare --cwd "$repo" --parent claude-sonnet-4 --pick 'claude-sonnet-4,gpt-5,gemini-2.5-pro' --judge 'gpt-5')"
currun="$(printf '%s\n' "$curprep" | sed -n 's/^run=//p')"
[[ -d "$currun" ]] || fail "cursor prepare should make a run dir"
# C6 は prepare が残した judge を使う。C0 のあとに一覧が並べ替わっても、show-judge は prepare の値
c0="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" pick-judge --parent claude-sonnet-4 --judge 'gpt-5' | sed -n 's/^model=//p')"
[[ "$c0" == "gpt-5" ]] || fail "cursor C0 picks gpt-5 first: $c0"
cur2="$tmpd/cursor2.conf"
ICHY_SETUP_CONFIG="$cur2" bash "$MODELS_SH" set --cursor-pool 'claude-sonnet-4,gemini-2.5-pro,gpt-5,grok-4' >/dev/null
curprep2="$(cd "$repo" && ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur2" bash "$ARENA" prepare --cwd "$repo" --parent claude-sonnet-4 --pick 'claude-sonnet-4,gemini-2.5-pro,gpt-5' --judge 'gemini-2.5-pro')"
currun2="$(printf '%s\n' "$curprep2" | sed -n 's/^run=//p')"
# 保存後に一覧をさらに並べ替えても、記録は変わらない
ICHY_SETUP_CONFIG="$cur2" bash "$MODELS_SH" set --cursor-pool 'claude-sonnet-4,grok-4,gpt-5' >/dev/null
c6="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur2" bash "$ARENA" show-judge --run "$currun2" | sed -n 's/^model=//p')"
[[ "$c6" == "gemini-2.5-pro" ]] || fail "C6 uses the judge prepare recorded, not C0 or the current list: $c6"
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur2" bash "$ARENA" finish --run "$currun2" --arena "$ARENA_FILE" >/dev/null
curtasks="$(ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" tasks --run "$currun" --arena "$ARENA_FILE" --spec "$SPEC")"
[[ "$(printf '%s\n' "$curtasks" | wc -l | tr -d ' ')" -eq 3 ]] || fail "cursor tasks should list 3 candidates"
[[ "$(printf '%s\n' "$curtasks" | sed -n 1p | cut -d'|' -f2)" == "claude-sonnet-4" ]] || fail "cursor task 1 should carry the slug"
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" finish --run "$currun" --arena "$ARENA_FILE" >/dev/null
curid="$(basename "$currun")"
[[ -z "$(git -C "$repo" branch --list "arena/$curid*")" ]] || fail "cursor finish should remove its arena branches"

# --parent が無い cursor の prepare は開始時スナップショットの baseline を親にする（前置が要る）
set +e
(cd "$repo" && ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" prepare --cwd "$repo" --pick 'claude-sonnet-4,gpt-5,gemini-2.5-pro' --judge 'gpt-5' >/dev/null 2>&1); ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "cursor prepare without --parent or snapshot should exit 3 (got $ec)"
snapprep="$(cd "$repo" && ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-claude" ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" prepare --cwd "$repo" --pick 'claude-sonnet-4,gpt-5,gemini-2.5-pro' --judge 'gpt-5')" \
  || fail "cursor prepare with a snapshot should succeed"
snaprun="$(printf '%s\n' "$snapprep" | sed -n 's/^run=//p')"
[[ -d "$snaprun" ]] || fail "cursor prepare with a snapshot should make a run dir"
ICHY_SETUP_HOST=cursor ICHY_SETUP_CONFIG="$cur" bash "$ARENA" finish --run "$snaprun" --arena "$ARENA_FILE" >/dev/null

# judge と graft は collect のあとにだけ動くので、仮のパッチを置く（あとの collect が書き直す）
for n in 1 2 3; do printf 'patch\n' >"$run/c$n.patch"; done
# frame / judge / graft は sync の dispatch を通る（スタブが記録する）
PI_PROVIDER=openai bash "$ARENA" frame --run "$run" --arena "$ARENA_FILE" --title "arena test" --review "$REVIEW" >/dev/null
grep -q 'provider= model= ' "$STUB_LOG" || fail "frame should inherit the parent (no ICHY_MODE_* here)"
# 開始時 medium・現在 xhigh: 段を渡さない起動は開始時の medium、前置した選択はその値、xhigh は high に丸める
printf 'baseline=openai/pdm\neffort=medium\n' >"$tmpd/snap-medium"
printf 'baseline=openai/pdm\neffort=max\n' >"$tmpd/snap-max"
: >"$STUB_LOG"
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-medium" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai \
  bash "$ARENA" frame --run "$run" --arena "$ARENA_FILE" --title "arena test" --review "$REVIEW" >/dev/null
grep -qxF "cwd=$repo provider= model= thinking=medium" "$STUB_LOG" || fail "frame uses the start effort: $(cat "$STUB_LOG")"
: >"$STUB_LOG"
ICHY_MODE_PROVIDER=google ICHY_MODE_MODEL=impl-c ICHY_MODE_THINKING=low \
  ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-medium" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai \
  bash "$ARENA" frame --run "$run" --arena "$ARENA_FILE" --title "arena test" --review "$REVIEW" >/dev/null
grep -qxF "cwd=$repo provider=google model=impl-c thinking=low" "$STUB_LOG" || fail "frame takes the picked entry and level: $(cat "$STUB_LOG")"
: >"$STUB_LOG"
ICHY_MODE_THINKING=xhigh ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-medium" PI_PROVIDER=openai \
  bash "$ARENA" graft --run "$run" --arena "$ARENA_FILE" --spec "$SPEC" --title "arena test" >/dev/null 2>&1
grep -qxF "cwd=$repo provider= model= thinking=high" "$STUB_LOG" || fail "graft caps xhigh to high: $(cat "$STUB_LOG")"
: >"$STUB_LOG"
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-max" PI_PROVIDER=openai \
  bash "$ARENA" judge --run "$run" --arena "$ARENA_FILE" --title "arena test" >/dev/null
grep -qxF "cwd=$repo provider=anthropic model=rev-other@1m thinking=high" "$STUB_LOG" || fail "judge caps the start effort: $(cat "$STUB_LOG")"
: >"$STUB_LOG"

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
grep -q '^dispatch: model execute ichy-execute pool #1$' "$run/c1.out/stderr" \
  || fail "candidate 1 stderr should carry the pool label"

# AC-007: collect は候補の変更（追跡・未追跡）を含み、.pistack は含まない
collect_out="$(PI_PROVIDER=openai bash "$ARENA" collect --run "$run")"
[[ "$collect_out" == *"c1 files=1"* ]] || fail "collect output: $collect_out"
grep -q 'cand-impl-a.txt' "$run/c1.patch" || fail "patch 1 should contain the new file"
grep -q 'cand-impl-b@300k.txt' "$run/c2.patch" || fail "patch 2 should contain its file"
grep -q '\.pistack' "$run/c1.patch" && fail "patch must not contain .pistack files"

# judge / graft も記録に残る（judge は prepare が記録した別 provider、graft は親を継承）
PI_PROVIDER=openai bash "$ARENA" judge --run "$run" --arena "$ARENA_FILE" --title "arena test" >/dev/null
grep -q 'provider=anthropic model=rev-other@1m thinking=' "$STUB_LOG" || fail "judge should use the other provider"
PI_PROVIDER=openai bash "$ARENA" graft --run "$run" --arena "$ARENA_FILE" --spec "$SPEC" --title "arena test" \
  >/dev/null 2>"$tmpd/graft.err"
grep -q '^dispatch: model execute ichy-execute inherit$' "$tmpd/graft.err" \
  || fail "graft should inherit the parent: $(cat "$tmpd/graft.err")"
last="$(tail -n 1 "$STUB_LOG")"
[[ "$last" == "cwd=$repo provider= model= thinking=" ]] \
  || fail "graft should run in the main work tree: $last"

# 開始時 off・現在 xhigh: 実際の pi の argv に --thinking が出ない（前置 env でなく argv を記録）
cat >"$tmpd/pi-argv" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$ARGV_LOG"
echo ok
STUB
chmod +x "$tmpd/pi-argv"
export ARGV_LOG="$tmpd/argv.log"
printf 'baseline=openai/pdm\neffort=off\n' >"$tmpd/snap-off"
: >"$ARGV_LOG"
ICHY_PI="$tmpd/pi-argv" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-off" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai   bash "$ARENA" judge --run "$run" --arena "$ARENA_FILE" --title "arena test" >/dev/null 2>&1
[[ -s "$ARGV_LOG" ]] || fail "the argv stub did not run for judge"
grep -q -- '--thinking' "$ARGV_LOG" && fail "judge passes no --thinking when the start effort is off: $(cat "$ARGV_LOG")"
: >"$ARGV_LOG"
ICHY_PI="$tmpd/pi-argv" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-off" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai   bash "$ARENA" graft --run "$run" --arena "$ARENA_FILE" --spec "$SPEC" --title "arena test" >/dev/null 2>&1
grep -q -- '--thinking' "$ARGV_LOG" && fail "graft passes no --thinking when the start effort is off: $(cat "$ARGV_LOG")"
: >"$ARGV_LOG"
ICHY_PI="$tmpd/pi-argv" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-off" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai   bash "$ARENA" frame --run "$run" --arena "$ARENA_FILE" --title "arena test" --review "$REVIEW" >/dev/null 2>&1
grep -q -- '--thinking' "$ARGV_LOG" && fail "frame passes no --thinking when the start effort is off: $(cat "$ARGV_LOG")"
# 開始時の段が無い（未取得）なら dispatch の通常の優先順（現在の段）に落ち、上限 high で切られる
: >"$ARGV_LOG"
ICHY_PI="$tmpd/pi-argv" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/none-snap" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai \
  bash "$ARENA" graft --run "$run" --arena "$ARENA_FILE" --spec "$SPEC" --title "arena test" >/dev/null 2>&1
grep -q -- '--thinking high' "$ARGV_LOG" || fail "an unknown start effort falls back to the parent and is capped: $(cat "$ARGV_LOG")"

# fanout の段: --efforts は候補の順、空は開始時エフォート（上限 high）。現在の PI_REASONING_LEVEL は使わない
ARENA_E="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepE="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runE="$(printf '%s\n' "$prepE" | sed -n 's/^run=//p')"
: >"$STUB_LOG"
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-medium" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai \
  bash "$ARENA" fanout --run "$runE" --arena "$ARENA_E" --spec "$SPEC" --efforts 'low,,xhigh' >/dev/null
for want in \
  "cwd=$runE/wt/1 provider=openai model=impl-a thinking=low" \
  "cwd=$runE/wt/2 provider=anthropic model=impl-b@300k thinking=medium" \
  "cwd=$runE/wt/3 provider=google model=impl-c thinking=high"; do
  grep -qxF "$want" "$STUB_LOG" || fail "fanout effort record missing: $want ($(cat "$STUB_LOG"))"
done
set +e
PI_PROVIDER=openai bash "$ARENA" fanout --run "$runE" --arena "$ARENA_E" --spec "$SPEC" --efforts 'low,low' >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "--efforts needs one level per candidate (exit $ec)"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runE" --arena "$ARENA_E" >/dev/null

# fanout も開始時 off・現在 xhigh なら、各候補の実際の pi の argv に --thinking が出ない
ARENA_O="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepO="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runO="$(printf '%s\n' "$prepO" | sed -n 's/^run=//p')"
: >"$ARGV_LOG"
ICHY_PI="$tmpd/pi-argv" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-off" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai \
  bash "$ARENA" fanout --run "$runO" --arena "$ARENA_O" --spec "$SPEC" >/dev/null 2>&1
[[ "$(grep -c -- '--model' "$ARGV_LOG" || true)" -eq 3 ]] || fail "the argv stub should run once per fanout candidate: $(cat "$ARGV_LOG")"
grep -q -- '--thinking' "$ARGV_LOG" && fail "fanout passes no --thinking when the start effort is off: $(cat "$ARGV_LOG")"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runO" --arena "$ARENA_O" >/dev/null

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
ICHY_SETUP_CONFIG="$tmpd/one.conf" bash "$MODELS_SH" set --pool 'openai/only' >/dev/null
before="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
set +e
ICHY_SETUP_CONFIG="$tmpd/one.conf" bash "$ARENA" prepare --cwd "$repo" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "prepare with one entry should exit 1 (got $ec)"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$before" ]] || fail "prepare must not create branches on failure"

# implementer の幅に入る要素が1件だけ（幅外の2件は stronger）。judge は別 provider で確保できる。
# 手順 2 のとおり --count を付けずに絞ると1件だけが残り、prepare は幅外の候補の worktree も
# ブランチも作らず exit 1。空の --pick "" も一覧の並びから候補を補わない。
ICHY_SETUP_CONFIG="$tmpd/narrow.conf" bash "$MODELS_SH" set --pool 'parent/pdm,p1/a,p2/b' >/dev/null
cat >"$tmpd/pi-narrow" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then printf 'provider model\nparent pdm\np1 a\np2 b\n'; exit 0; fi
printf 'launched provider=%s model=%s\n' "${ICHY_MODE_PROVIDER:-}" "${ICHY_MODE_MODEL:-}" >>"$STUB_LOG"
exit 0
STUB
chmod +x "$tmpd/pi-narrow"
printf 'baseline=parent/pdm\neffort=\n' >"$tmpd/snap-narrow"
narrow() { ICHY_PI="$tmpd/pi-narrow" ICHY_SETUP_CONFIG="$tmpd/narrow.conf" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-narrow" PI_PROVIDER=parent "$@"; }
npick="$(narrow bash "$SR" filter --role implementer --entries 'parent/pdm,p1/a,p2/b' \
  --label parent/pdm=same --label p1/a=stronger --label p2/b=stronger 2>"$tmpd/narrow.err" | head -n 3 | paste -sd, -)"
grep -q 'mode=in-range' "$tmpd/narrow.err" || fail "the narrow list has one entry in the implementer range"
[[ "$npick" == "parent/pdm" ]] || fail "the implementer filter keeps only the in-range entry: $npick"
narrow bash "$ARENA" pick-judge --judge 'p1/a' >/dev/null || fail "the narrow list still has a cross-provider judge"
wt_n="$(git -C "$repo" worktree list | wc -l | tr -d ' ')"
br_n="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
tmp_n="$(ls "$TMPDIR" | wc -l | tr -d ' ')"
log_n="$(wc -l <"$STUB_LOG" | tr -d ' ')"
for np in "$npick" ""; do
  set +e
  narrow bash "$ARENA" prepare --cwd "$repo" --pick "$np" --judge 'p1/a' >/dev/null 2>&1; ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "prepare with fewer than two in-range candidates exits 1 (--pick '$np', got $ec)"
  [[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq "$wt_n" ]] || fail "no worktree for an out-of-range candidate (--pick '$np')"
  [[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$br_n" ]] || fail "no branch for an out-of-range candidate (--pick '$np')"
  [[ "$(ls "$TMPDIR" | wc -l | tr -d ' ')" -eq "$tmp_n" ]] || fail "no run dir without two in-range candidates (--pick '$np')"
done
[[ "$(wc -l <"$STUB_LOG" | tr -d ' ')" -eq "$log_n" ]] || fail "no out-of-range candidate is launched"

# apply=yes で強さの判断が付かない要素（ラベルなし）が混ざっても、--pick を省かない。
# 一覧は same・stronger・判断不能の順。絞った列（1件目と3件目）だけが候補になり、
# 幅外（stronger）の2件目は worktree もブランチも作られない。省いても一覧の並びから候補は補われない（--pick は必須で exit 1）。
ICHY_SETUP_CONFIG="$tmpd/mixed.conf" bash "$MODELS_SH" set --pool 'parent/pdm,other/strong,third/unknown' >/dev/null
cat >"$tmpd/pi-mixed" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then printf 'provider model\nparent pdm\nother strong\nthird unknown\n'; exit 0; fi
exit 0
STUB
chmod +x "$tmpd/pi-mixed"
mixed() { ICHY_PI="$tmpd/pi-mixed" ICHY_SETUP_CONFIG="$tmpd/mixed.conf" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-narrow" PI_PROVIDER=parent "$@"; }
mpick="$(mixed bash "$SR" filter --role implementer --entries 'parent/pdm,other/strong,third/unknown' \
  --label parent/pdm=same --label other/strong=stronger 2>"$tmpd/mixed.err" | head -n 3 | paste -sd, -)"
grep -q 'mode=in-range' "$tmpd/mixed.err" || fail "the mixed list has entries in the implementer range"
[[ "$mpick" == "parent/pdm,third/unknown" ]] || fail "an unlabelled entry stays and the stronger one goes: $mpick"
set +e
mixed bash "$ARENA" candidates >/dev/null 2>&1; mix_ec=$?
set -e
[[ "$mix_ec" -eq 1 ]] || fail "without --pick candidates exits 1; the list order is not used (got $mix_ec)"
mprep="$(cd "$repo" && mixed bash "$ARENA" prepare --cwd "$repo" --pick "$mpick" --judge 'third/unknown')" || fail "prepare takes the narrowed --pick"
mrun="$(printf '%s\n' "$mprep" | sed -n 's/^run=//p')"
[[ "$(cut -d'|' -f2 "$mrun/candidates.tsv" | paste -sd, -)" == "parent/pdm,third/unknown" ]] ||
  fail "only the narrowed entries become candidates: $(cat "$mrun/candidates.tsv")"
! grep -q 'other/strong' "$mrun/candidates.tsv" || fail "no worktree for the out-of-range entry"
[[ "$(git -C "$repo" branch --list "arena/$(basename "$mrun")/*" | wc -l | tr -d ' ')" -eq 2 ]] ||
  fail "two branches for the two narrowed candidates"
mixed bash "$ARENA" finish --run "$mrun" --arena "$ARENA_FILE" >/dev/null

# no cross-provider judge: prepare exits 3 before it creates a worktree, a branch, or a run dir
ICHY_SETUP_CONFIG="$tmpd/nojudge.conf" bash "$MODELS_SH" set --pool 'openai/a,anthropic/b,openai/x' >/dev/null
wt_before="$(git -C "$repo" worktree list | wc -l | tr -d ' ')"
br_before="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
tmp_before="$(ls "$TMPDIR" | wc -l | tr -d ' ')"
set +e
ICHY_SETUP_CONFIG="$tmpd/nojudge.conf" PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick 'openai/a,anthropic/b' --judge 'openai/x' >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "prepare without a cross-provider judge should exit 3 (got $ec)"
[[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq "$wt_before" ]] || fail "prepare without judge must not add worktrees"
[[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$br_before" ]] || fail "prepare without judge must not add branches"
[[ "$(ls "$TMPDIR" | wc -l | tr -d ' ')" -eq "$tmp_before" ]] || fail "prepare without judge must not leave a run dir"

# 候補の一部が失敗しても、2件以上成功していれば続ける。使える候補だけを judge と graft に渡す
new_run() { # <pick> ; ARENA_F と runF を作る
  local out
  ARENA_F="$(bash "$NEW_ARENA" --session "$REVIEW")"
  out="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$1" --judge "$JUDGE")"
  runF="$(printf '%s\n' "$out" | sed -n 's/^run=//p')"
}
fanoutF() { # <expected exit> <VAR=value...>
  local want="$1" ec=0
  shift
  env PI_PROVIDER=openai "$@" bash "$ARENA" fanout --run "$runF" --arena "$ARENA_F" --spec "$SPEC" \
    >"$tmpd/fanoutF.out" 2>"$tmpd/fanoutF.err" || ec=$?
  [[ "$ec" -eq "$want" ]] || fail "fanout should exit $want (got $ec): $(cat "$tmpd/fanoutF.err")"
}
collectF() { # <expected lines>
  local got
  got="$(PI_PROVIDER=openai bash "$ARENA" collect --run "$runF" 2>"$tmpd/collectF.err")" || fail "collect should exit 0"
  [[ "$got" == "$1" ]] || fail "collect printed: $got"
}
finishF() {
  PI_PROVIDER=openai bash "$ARENA" finish --run "$runF" --arena "$ARENA_F" >/dev/null
  [[ -z "$(git -C "$repo" branch --list 'arena/*')" ]] || fail "finish should remove arena branches"
}
task_text() { # <judge|graft>
  if [[ "$1" == judge ]]; then
    bash "$ARENA" task judge --run "$runF" --arena "$ARENA_F"
  else
    bash "$ARENA" task graft --run "$runF" --arena "$ARENA_F" --spec "$SPEC"
  fi
}
expect_not_started() { # judge と graft は exit 1 で、子を起動しない
  local kind ec
  for kind in judge graft; do
    : >"$STUB_LOG"
    ec=0
    if [[ "$kind" == judge ]]; then
      PI_PROVIDER=openai bash "$ARENA" judge --run "$runF" --arena "$ARENA_F" --title "arena test" >"$tmpd/ns.out" 2>&1 || ec=$?
    else
      PI_PROVIDER=openai bash "$ARENA" graft --run "$runF" --arena "$ARENA_F" --spec "$SPEC" --title "arena test" >"$tmpd/ns.out" 2>&1 || ec=$?
    fi
    [[ "$ec" -eq 1 && ! -s "$STUB_LOG" ]] || fail "$kind should exit 1 and start nothing (got $ec): $(cat "$tmpd/ns.out")"
    ec=0
    task_text "$kind" >"$tmpd/ns.out" 2>/dev/null || ec=$?
    [[ "$ec" -eq 1 && ! -s "$tmpd/ns.out" ]] || fail "task $kind should exit 1 with no text (got $ec)"
  done
}

# 3件中1件が非0: fanout は 0。失敗した候補は stderr と ARENA に残り、タスク文に載らない
new_run "$PICK"
fanoutF 0 STUB_FAIL_MODEL=impl-b@300k
grep -qx "$runF/c2.out status=7" "$tmpd/fanoutF.out" || fail "fanout should list the failed candidate status: $(cat "$tmpd/fanoutF.out")"
grep -qF 'candidate c2 did not succeed (status 7)' "$tmpd/fanoutF.err" || fail "fanout should name the failed candidate"
expect_not_started # collect の前
collectF "$(printf '%s\n' 'c1 files=1 result=ok' 'c2 files=1 result=failed' 'c3 files=1 result=ok' 'usable=2' 'next=judge')"
for lang in ja en; do
  conf="$tmpd/part-$lang.conf"
  ICHY_SETUP_CONFIG="$conf" bash "$MODELS_SH" set --pool "$PICK,$JUDGE" --language "$lang" >/dev/null
  for kind in judge graft; do
    text="$(ICHY_SETUP_CONFIG="$conf" task_text "$kind")"
    [[ "$text" == *"$runF/c1.patch"* && "$text" == *"$runF/c3.patch"* ]] || fail "$lang $kind should get the two usable patches: $text"
    [[ "$text" != *"c2.patch"* ]] || fail "$lang $kind must not get the failed patch: $text"
    if [[ "$lang" == en ]]; then
      grep -qxF -- '- Left out because they failed or changed nothing (do not use them): c2' <<<"$text" || fail "$lang $kind names c2: $text"
    else
      grep -qxF -- '- 失敗したか変更が無いので除いた候補（使わない）: c2' <<<"$text" || fail "$lang $kind names c2: $text"
    fi
  done
done
PI_PROVIDER=openai bash "$ARENA" judge --run "$runF" --arena "$ARENA_F" --title "arena test" >/dev/null || fail "judge runs with two usable candidates"
PI_PROVIDER=openai bash "$ARENA" graft --run "$runF" --arena "$ARENA_F" --spec "$SPEC" --title "arena test" >/dev/null 2>&1 ||
  fail "graft runs with two usable candidates"
finishF
grep -qxF -- '- 結果: 失敗（status 7）。ジャッジと統合に渡していない' "$ARENA_F" || fail "ARENA should record the failure"
[[ "$(grep -cxF -- '- 結果: 成功' "$ARENA_F")" == 2 ]] || fail "ARENA should record the two that succeeded"
grep -qF 'cand-impl-b@300k.txt' "$ARENA_F" || fail "ARENA keeps what the failed candidate left"

# 成功が1件: 従来どおり失敗の status で終わり、judge と統合をしない
new_run 'openai/impl-a,anthropic/impl-b@300k'
fanoutF 7 STUB_FAIL_MODEL=impl-b@300k
collectF "$(printf '%s\n' 'c1 files=1 result=ok' 'c2 files=1 result=failed' 'usable=1' 'next=finish')"
expect_not_started
finishF

# 時間切れの候補も失敗と同じに扱う。あとから status 0 が書かれても、使える候補に戻らない
cat >"$tmpd/pi-slow" <<'STUB'
#!/usr/bin/env bash
if [[ "${ICHY_MODE_MODEL:-}" == "${STUB_SLOW_MODEL:-}" ]]; then
  while [[ ! -e "$STUB_RELEASE" ]]; do sleep 0.1; done
  exit 0
fi
exec "$STUB_PI" "$@"
STUB
chmod +x "$tmpd/pi-slow"
export STUB_PI="$tmpd/pi" STUB_RELEASE="$tmpd/release"
for pick in "$PICK" 'openai/impl-a,anthropic/impl-b@300k'; do
  rm -f "$STUB_RELEASE"
  new_run "$pick"
  want=0
  [[ "$pick" == "$PICK" ]] || want=124
  fanoutF "$want" ICHY_PI="$tmpd/pi-slow" STUB_SLOW_MODEL=impl-b@300k ICHY_AWAIT_TIMEOUT=10
  grep -qx "$runF/c2.out status=timeout" "$tmpd/fanoutF.out" || fail "fanout should list the timeout: $(cat "$tmpd/fanoutF.out")"
  grep -qx "$runF/c1.out status=0" "$tmpd/fanoutF.out" || fail "fanout should list the others after a timeout"
  : >"$STUB_RELEASE"
  for ((i = 0; i < 100; i++)); do
    [[ ! -f "$runF/c2.out/status" ]] || break
    sleep 0.1
  done
  [[ "$(cat "$runF/c2.out/status")" == 0 ]] || fail "the slow candidate should end"
  PI_PROVIDER=openai bash "$ARENA" collect --run "$runF" >"$tmpd/collectF.out"
  grep -qx 'c2 files=0 result=failed' "$tmpd/collectF.out" || fail "a timed out candidate stays failed: $(cat "$tmpd/collectF.out")"
  finishF
done

# fanout が待ち終える前に終わっても、status が 0 の候補だけを使う（c1 は成功、c2 は実行中、c3 は非0）
wait_status() { # <n...>
  local n i
  for n in "$@"; do
    for ((i = 0; i < 300; i++)); do
      [[ ! -f "$runF/c$n.out/status" ]] || break
      sleep 0.1
    done
    [[ -f "$runF/c$n.out/status" ]] || fail "candidate c$n should end"
  done
}
for how in await-error killed; do
  rm -f "$STUB_RELEASE"
  new_run "$PICK"
  if [[ "$how" == await-error ]]; then
    fanoutF 2 ICHY_PI="$tmpd/pi-slow" STUB_SLOW_MODEL=impl-b@300k STUB_FAIL_MODEL=impl-c ICHY_AWAIT_TIMEOUT=30m
    wait_status 1 3
  else
    env PI_PROVIDER=openai ICHY_PI="$tmpd/pi-slow" STUB_SLOW_MODEL=impl-b@300k STUB_FAIL_MODEL=impl-c \
      bash "$ARENA" fanout --run "$runF" --arena "$ARENA_F" --spec "$SPEC" >/dev/null 2>&1 &
    fanout_pid=$!
    wait_status 1 3
    kill -TERM "$fanout_pid"
    wait "$fanout_pid" 2>/dev/null && fail "fanout should have been stopped"
  fi
  [[ ! -e "$runF/c2.failed" && ! -e "$runF/c3.failed" ]] || fail "$how: fanout should end before it records failures"
  collectF "$(printf '%s\n' 'c1 files=1 result=ok' 'c2 files=0 result=failed' 'c3 files=1 result=failed' 'usable=1' 'next=finish')"
  grep -qF 'candidate c2 did not succeed (did not finish before collect)' "$tmpd/collectF.err" || fail "$how: collect should name c2: $(cat "$tmpd/collectF.err")"
  grep -qF 'candidate c3 did not succeed (status 7)' "$tmpd/collectF.err" || fail "$how: collect should name c3: $(cat "$tmpd/collectF.err")"
  expect_not_started
  # あとから status 0 が書かれて collect し直しても、使える候補に戻らない
  : >"$STUB_RELEASE"
  wait_status 2
  PI_PROVIDER=openai bash "$ARENA" collect --run "$runF" >"$tmpd/collectF.out" 2>/dev/null
  [[ "$(tail -n 1 "$tmpd/collectF.out")" == next=finish ]] || fail "$how: c2 must stay failed: $(cat "$tmpd/collectF.out")"
  finishF
  grep -qxF -- '- 結果: 失敗（did not finish before collect）。ジャッジと統合に渡していない' "$ARENA_F" || fail "$how: ARENA should record c2"
done

# 起動できない候補も、ほかを止めない
new_run "$PICK"
printf 'x\n' >"$runF/c2.out"
fanoutF 0
grep -qF 'candidate c2 did not succeed (not started, status ' "$tmpd/fanoutF.err" || fail "fanout should say c2 was not started: $(cat "$tmpd/fanoutF.err")"
finishF

# status 0 でも変更が空の候補は使わない。2件未満になれば判定に進まない
cat >"$tmpd/pi-empty" <<'STUB'
#!/usr/bin/env bash
if [[ "${ICHY_MODE_MODEL:-}" == "$STUB_EMPTY_MODEL" ]]; then
  echo nothing
  exit 0
fi
exec "$STUB_PI" "$@"
STUB
chmod +x "$tmpd/pi-empty"
new_run "$PICK"
fanoutF 0 ICHY_PI="$tmpd/pi-empty" STUB_EMPTY_MODEL=impl-c
collectF "$(printf '%s\n' 'c1 files=1 result=ok' 'c2 files=1 result=ok' 'c3 files=0 result=empty' 'usable=2' 'next=judge')"
grep -qF 'candidate c3 changed nothing' "$tmpd/collectF.err" || fail "collect should name the empty candidate"
text="$(bash "$ARENA" task judge --run "$runF" --arena "$ARENA_F")"
[[ "$text" != *"c3.patch"* && "$text" == *"除いた候補（使わない）: c3"* ]] || fail "judge must not get an empty patch: $text"
finishF
grep -qxF -- '- 結果: 変更なし。ジャッジと統合に渡していない' "$ARENA_F" || fail "ARENA should record the empty candidate"
new_run "$PICK"
fanoutF 0 ICHY_PI="$tmpd/pi-empty" STUB_EMPTY_MODEL=impl-c STUB_FAIL_MODEL=impl-b@300k
collectF "$(printf '%s\n' 'c1 files=1 result=ok' 'c2 files=1 result=failed' 'c3 files=0 result=empty' 'usable=1' 'next=finish')"
expect_not_started
finishF

# Cursor は fanout を使わないので、mark-failed で失敗を伝える
new_run "$PICK"
for n in 1 2 3; do printf '%s\n' "$n" >"$runF/wt/$n/cand.txt"; done
ICHY_SETUP_HOST=cursor bash "$ARENA" mark-failed --run "$runF" --candidate c2 --reason 'connection lost' 2>"$tmpd/mark.err"
grep -qF 'candidate c2 did not succeed (connection lost)' "$tmpd/mark.err" || fail "mark-failed should say so: $(cat "$tmpd/mark.err")"
ec=0
ICHY_SETUP_HOST=cursor bash "$ARENA" mark-failed --run "$runF" --candidate c9 2>/dev/null || ec=$?
[[ "$ec" -eq 1 && ! -e "$runF/c9.failed" ]] || fail "mark-failed with an unknown candidate should exit 1 (got $ec)"
ICHY_SETUP_HOST=cursor bash "$ARENA" collect --run "$runF" >"$tmpd/collectF.out"
[[ "$(tail -n 1 "$tmpd/collectF.out")" == next=judge ]] || fail "two usable candidates on cursor: $(cat "$tmpd/collectF.out")"
text="$(ICHY_SETUP_HOST=cursor bash "$ARENA" task graft --run "$runF" --arena "$ARENA_F" --spec "$SPEC")"
[[ "$text" == *"c1.patch"* && "$text" == *"c3.patch"* && "$text" != *"c2.patch"* ]] || fail "cursor graft gets the usable ones: $text"
ICHY_SETUP_HOST=cursor bash "$ARENA" mark-failed --run "$runF" --candidate 3 2>/dev/null
ICHY_SETUP_HOST=cursor bash "$ARENA" collect --run "$runF" >"$tmpd/collectF.out"
[[ "$(tail -n 1 "$tmpd/collectF.out")" == next=finish ]] || fail "one usable candidate on cursor"
expect_not_started
finishF
grep -qxF -- '- 結果: 失敗（connection lost）。ジャッジと統合に渡していない' "$ARENA_F" || fail "ARENA should record the reason"

# a candidate that commits on its branch still yields its change in the patch, and HEAD of the main tree does not move
ARENA_C="$(bash "$NEW_ARENA" --session "$REVIEW")"
head_before="$(git -C "$repo" rev-parse HEAD)"
prepC="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runC="$(printf '%s\n' "$prepC" | sed -n 's/^run=//p')"
STUB_COMMIT=1 PI_PROVIDER=openai bash "$ARENA" fanout --run "$runC" --arena "$ARENA_C" --spec "$SPEC" >/dev/null
PI_PROVIDER=openai bash "$ARENA" collect --run "$runC" >/dev/null
grep -q 'cand-impl-a.txt' "$runC/c1.patch" || fail "a committed candidate change must still be in the patch"
[[ "$(git -C "$repo" rev-parse HEAD)" == "$head_before" ]] || fail "candidate commits must not move the main HEAD"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runC" --arena "$ARENA_C" >/dev/null
grep -q 'cand-impl-a.txt' "$ARENA_C" || fail "ARENA should record the committed candidate diff"
[[ -z "$(git -C "$repo" branch --list 'arena/*')" ]] || fail "finish should remove the committing candidate branches"

# AC-008: prepare は --pick か --judge が無いと exit 1 で、worktree・ブランチ・run dir を増やさない
wt_x="$(git -C "$repo" worktree list | wc -l | tr -d ' ')"
br_x="$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')"
tmp_x="$(ls "$TMPDIR" | wc -l | tr -d ' ')"
for missing in "--judge $JUDGE" "--pick $PICK"; do
  set +e
  PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" $missing >/dev/null 2>&1; ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "prepare with only one of --pick/--judge exits 1 ($missing, got $ec)"
  [[ "$(git -C "$repo" worktree list | wc -l | tr -d ' ')" -eq "$wt_x" ]] || fail "prepare with $missing adds no worktree"
  [[ "$(git -C "$repo" branch --list 'arena/*' | wc -l | tr -d ' ')" -eq "$br_x" ]] || fail "prepare with $missing adds no branch"
  [[ "$(ls "$TMPDIR" | wc -l | tr -d ' ')" -eq "$tmp_x" ]] || fail "prepare with $missing leaves no run dir"
done

# AC-011: prepare が記録した judge は show-judge に出て、一覧を書き換えても変わらない。
# <run>/judge が無ければ judge は exit 1 で、サブエージェントを起動しない
ARENA_J="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepJ="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge 'google/impl-c')"
runJ="$(printf '%s\n' "$prepJ" | sed -n 's/^run=//p')"
[[ "$(PI_PROVIDER=openai bash "$ARENA" show-judge --run "$runJ" | sed -n 's/^provider=//p')" == google ]] ||
  fail "show-judge prints the judge prepare recorded"
bash "$MODELS_SH" set --pool 'openai/impl-a,anthropic/rev-other@1m' >/dev/null
[[ "$(PI_PROVIDER=openai bash "$ARENA" show-judge --run "$runJ" | sed -n 's/^model=//p')" == impl-c ]] ||
  fail "show-judge keeps the judge after the list changes"
rm -f "$runJ/judge"
: >"$STUB_LOG"
set +e
PI_PROVIDER=openai bash "$ARENA" judge --run "$runJ" --arena "$ARENA_J" --title "arena test" >/dev/null 2>&1; ec=$?
set -e
[[ "$ec" -eq 1 && ! -s "$STUB_LOG" ]] || fail "judge without a recorded judge exits 1 and starts nothing (got $ec)"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runJ" --arena "$ARENA_J" >/dev/null

# AC-009: --judge は一覧で先にある別 provider ではなく、渡した要素を使う
printf '#!/usr/bin/env bash\nprintf "provider model\\nanthropic a\\ngoogle g\\n"\n' >"$tmpd/pi-ac9"
chmod +x "$tmpd/pi-ac9"
ICHY_PI="$tmpd/pi-ac9" ICHY_SETUP_CONFIG="$tmpd/ac9.conf" bash "$MODELS_SH" set --pool 'anthropic/a,google/g' >/dev/null
got="$(ICHY_PI="$tmpd/pi-ac9" ICHY_SETUP_CONFIG="$tmpd/ac9.conf" PI_PROVIDER=openai bash "$ARENA" pick-judge --judge 'google/g')"
[[ "$got" == "$(printf 'provider=google\nmodel=g\nthinking=')" ]] || fail "AC-009: the given judge, not an earlier entry: $got"

# AC-012: language en switches the generated prompts; unset keeps the Japanese text
# The original $run was finished above, and AC-011 narrowed the default pool, so restore it.
bash "$MODELS_SH" set --pool \
  'openai/impl-a,gone/impl-x,anthropic/impl-b@300k,google/impl-c,xai/impl-d,openai/rev-same,anthropic/rev-other@1m' >/dev/null
ARENA_L="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepL="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runL="$(printf '%s\n' "$prepL" | sed -n 's/^run=//p')"
[[ -d "$runL" ]] || fail "AC-012: prepare should make a run dir for language prompts"
for n in 1 2 3; do printf '%s\n' "$n" >"$runL/wt/$n/cand.txt"; done
bash "$ARENA" collect --run "$runL" >/dev/null
ja_frame="$(bash "$ARENA" task frame --run "$runL" --arena "$ARENA_L" --title "arena test")"
[[ "$ja_frame" == *"techlead として"* ]] || fail "unset language keeps the Japanese frame prompt"
ja_judge="$(bash "$ARENA" task judge --run "$runL" --arena "$ARENA_L" --title "arena test")"
[[ "$ja_judge" == *"読み取り専用のジャッジとして動く"* ]] || fail "unset language keeps the Japanese judge prompt"
ja_graft="$(bash "$ARENA" task graft --run "$runL" --arena "$ARENA_L" --spec "$SPEC" --title "arena test")"
[[ "$ja_graft" == *"統合役として動く"* ]] || fail "unset language keeps the Japanese graft prompt"
bash "$ARENA" tasks --run "$runL" --arena "$ARENA_L" --spec "$SPEC" >/dev/null
grep -q '既存の SPEC を読む' "$runL/c1.task" || fail "unset language keeps the Japanese candidate task"
lang_en="$tmpd/lang-en.conf"
ICHY_SETUP_CONFIG="$lang_en" bash "$MODELS_SH" set --pool \
  'openai/impl-a,gone/impl-x,anthropic/impl-b@300k,google/impl-c,xai/impl-d,openai/rev-same,anthropic/rev-other@1m' --language en >/dev/null
en_frame="$(ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" task frame --run "$runL" --arena "$ARENA_L" --title "arena test")"
[[ "$en_frame" == *"As techlead"* ]] || fail "AC-012: en frame prompt is English: $en_frame"
[[ "$en_frame" != *"techlead として"* ]] || fail "AC-012: en frame prompt is not Japanese"
en_judge="$(ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" task judge --run "$runL" --arena "$ARENA_L" --title "arena test")"
[[ "$en_judge" == *"read-only judge"* ]] || fail "AC-012: en judge prompt is English: $en_judge"
en_graft="$(ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" task graft --run "$runL" --arena "$ARENA_L" --spec "$SPEC" --title "arena test")"
[[ "$en_graft" == *"Act as the integrator"* ]] || fail "AC-012: en graft prompt is English: $en_graft"
ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" tasks --run "$runL" --arena "$ARENA_L" --spec "$SPEC" >/dev/null
grep -q 'Implement Phase 2 only' "$runL/c1.task" || fail "AC-012: en candidate task is English"
grep -q '既存の SPEC を読む' "$runL/c1.task" && fail "AC-012: en candidate task is not Japanese"
ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" tasks --run "$runL" --arena "$ARENA_L" --spec "$SPEC" --judgement なし >/dev/null
grep -q '^- 判断: なし$' "$runL/c1.task" || fail "AC-012: en candidate task with --judgement なし writes - 判断: なし"
grep -q 'Judgement:' "$runL/c1.task" && fail "AC-012: en candidate task must not write Judgement:"
en_graft_none="$(ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" task graft --run "$runL" --arena "$ARENA_L" --spec "$SPEC" --title "arena test" --judgement なし)"
[[ "$en_graft_none" == *"- 判断: なし"* ]] || fail "AC-012: en graft with --judgement なし writes - 判断: なし: $en_graft_none"
[[ "$en_graft_none" != *"Judgement:"* ]] || fail "AC-012: en graft must not write Judgement:"
ask_path="$tmpd/arena-ask.md"
printf 'ask\n' >"$ask_path"
ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" tasks --run "$runL" --arena "$ARENA_L" --spec "$SPEC" --judgement "$ask_path" >/dev/null
grep -q "^- 判断: ${ask_path}$" "$runL/c1.task" || fail "AC-012: en candidate task with ASK path writes - 判断: <path>"
en_graft_ask="$(ICHY_SETUP_CONFIG="$lang_en" bash "$ARENA" task graft --run "$runL" --arena "$ARENA_L" --spec "$SPEC" --title "arena test" --judgement "$ask_path")"
[[ "$en_graft_ask" == *"- 判断: ${ask_path}"* ]] || fail "AC-012: en graft with ASK path writes - 判断: <path>: $en_graft_ask"
PI_PROVIDER=openai bash "$ARENA" finish --run "$runL" --arena "$ARENA_L" >/dev/null

# AC-014 / AC-015: max_effort caps arena launches
bash "$MODELS_SH" set --pool \
  'openai/impl-a,gone/impl-x,anthropic/impl-b@300k,google/impl-c,xai/impl-d,openai/rev-same,anthropic/rev-other@1m' >/dev/null
ARENA_M="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepM="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runM="$(printf '%s\n' "$prepM" | sed -n 's/^run=//p')"
[[ -d "$runM" ]] || fail "AC-014: prepare should make a run dir for max_effort"
printf 'baseline=openai/pdm\neffort=max\n' >"$tmpd/snap-me-max"
bash "$MODELS_SH" set --max-effort xhigh >/dev/null
: >"$STUB_LOG"
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-me-max" PI_PROVIDER=openai \
  bash "$ARENA" frame --run "$runM" --arena "$ARENA_M" --title "arena test" --review "$REVIEW" >/dev/null
grep -qxF "cwd=$repo provider= model= thinking=xhigh" "$STUB_LOG" || fail "AC-014: max_effort xhigh lets a start effort of max pass xhigh: $(cat "$STUB_LOG")"
bash "$MODELS_SH" set --max-effort off >/dev/null
cat >"$tmpd/pi-argv-me" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$ARGV_LOG"
printf 'reasoning=%s\n' "${PI_REASONING_LEVEL-unset}" >>"$ARGV_LOG"
echo ok
STUB
chmod +x "$tmpd/pi-argv-me"
: >"$ARGV_LOG"
printf 'baseline=openai/pdm\neffort=high\n' >"$tmpd/snap-me-high"
ICHY_PI="$tmpd/pi-argv-me" ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-me-high" PI_REASONING_LEVEL=xhigh PI_PROVIDER=openai \
  bash "$ARENA" frame --run "$runM" --arena "$ARENA_M" --title "arena test" --review "$REVIEW" >/dev/null 2>&1
grep -q -- '--thinking' "$ARGV_LOG" && fail "AC-014: max_effort off passes no --thinking: $(cat "$ARGV_LOG")"
grep -qxF 'reasoning=unset' "$ARGV_LOG" || fail "AC-014: max_effort off unsets PI_REASONING_LEVEL: $(cat "$ARGV_LOG")"
bash "$MODELS_SH" set --max-effort medium >/dev/null
ARENA_ME="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepME="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runME="$(printf '%s\n' "$prepME" | sed -n 's/^run=//p')"
: >"$STUB_LOG"
printf 'baseline=openai/pdm\neffort=high\n' >"$tmpd/snap-me-high"
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-me-high" PI_PROVIDER=openai \
  bash "$ARENA" fanout --run "$runME" --arena "$ARENA_ME" --spec "$SPEC" --efforts 'low,,xhigh' >/dev/null
for want in \
  "cwd=$runME/wt/1 provider=openai model=impl-a thinking=low" \
  "cwd=$runME/wt/2 provider=anthropic model=impl-b@300k thinking=medium" \
  "cwd=$runME/wt/3 provider=google model=impl-c thinking=medium"; do
  grep -qxF "$want" "$STUB_LOG" || fail "AC-015: fanout max_effort medium record missing: $want ($(cat "$STUB_LOG"))"
done
PI_PROVIDER=openai bash "$ARENA" finish --run "$runME" --arena "$ARENA_ME" >/dev/null
bash "$MODELS_SH" set --max-effort "" >/dev/null
ARENA_MD="$(bash "$NEW_ARENA" --session "$REVIEW")"
prepMD="$(cd "$repo" && PI_PROVIDER=openai bash "$ARENA" prepare --cwd "$repo" --pick "$PICK" --judge "$JUDGE")"
runMD="$(printf '%s\n' "$prepMD" | sed -n 's/^run=//p')"
: >"$STUB_LOG"
ICHY_MODE_PDM_BASELINE_FILE="$tmpd/snap-me-high" PI_PROVIDER=openai \
  bash "$ARENA" fanout --run "$runMD" --arena "$ARENA_MD" --spec "$SPEC" --efforts 'low,,xhigh' >/dev/null
for want in \
  "cwd=$runMD/wt/1 provider=openai model=impl-a thinking=low" \
  "cwd=$runMD/wt/2 provider=anthropic model=impl-b@300k thinking=high" \
  "cwd=$runMD/wt/3 provider=google model=impl-c thinking=high"; do
  grep -qxF "$want" "$STUB_LOG" || fail "AC-015: unset max_effort still caps xhigh to high: $want ($(cat "$STUB_LOG"))"
done
PI_PROVIDER=openai bash "$ARENA" finish --run "$runMD" --arena "$ARENA_MD" >/dev/null
PI_PROVIDER=openai bash "$ARENA" finish --run "$runM" --arena "$ARENA_M" >/dev/null

echo "test-arena: OK"
