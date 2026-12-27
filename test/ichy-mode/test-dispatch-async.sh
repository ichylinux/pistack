#!/usr/bin/env bash
# dispatch.sh --async / --label / per-run title state, and dispatch-await.sh.
# pi は ICHY_PI のスタブに置き換える。実モデルは呼ばない。
set -euo pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DISPATCH="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
AWAIT="$ROOT/skills/ichy-mode/scripts/dispatch-await.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-dispatch-async: FAIL: $*" >&2
  exit 1
}

# 設定とモデル解決を利用者の環境から切り離す
export ICHY_SETUP_CONFIG="$tmpd/models.conf"
: >"$ICHY_SETUP_CONFIG"
export TMPDIR="$tmpd/tmp"
mkdir -p "$TMPDIR"
unset ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING ICHY_MODE_TITLE_STATE
unset PI_MODEL PI_PROVIDER PI_REASONING_LEVEL PI_SESSION_ID ICHY_MODE_RUN_ID ICHY_MODE_SUBAGENT

# スタブ pi: 引数を記録し、STUB_GATE のファイルができるまで待ってから STUB_EXIT で終わる。
# 秒数で待たないので、テストが先に進む前にサブエージェントが終わることがない。
# 同時起動の確認のため、起動中に state ファイルの一覧を記録する。
cat >"$tmpd/pi" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_LOG"
ls "$TMPDIR" | grep '^pistack-subagent-title-' >>"$STUB_STATES" || true
i=0
while [[ -n "${STUB_GATE:-}" && ! -e "$STUB_GATE" ]]; do
  [[ "$i" -lt 600 ]] || exit 99
  sleep 0.05
  i=$((i + 1))
done
echo "child-ok"
exit "${STUB_EXIT:-0}"
STUB
chmod +x "$tmpd/pi"
export ICHY_PI="$tmpd/pi"
export STUB_LOG="$tmpd/args.log"
export STUB_STATES="$tmpd/states.log"
: >"$STUB_LOG"
: >"$STUB_STATES"

# AC-001: 即時に戻り、stdout は1行、status はサブエージェントの終了コード
out="$(STUB_GATE="$tmpd/gate1" STUB_EXIT=7 bash "$DISPATCH" execute --async --out-dir "$tmpd/run1" --task "hello" 2>"$tmpd/outer.err")" \
  || fail "--async should exit 0 (stderr: $(cat "$tmpd/outer.err"))"
# サブエージェントは gate が開くまで終われない。ここで status が無ければ、サブエージェントの終了を待たずに戻っている。
[[ ! -e "$tmpd/run1/status" ]] || fail "--async should return before the child ends"
[[ "$out" == "dispatch-async: $tmpd/run1" ]] || fail "unexpected stdout: $out"
[[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" -eq 1 ]] || fail "stdout should be one line"

# AC-003: dispatch-await.sh は status が揃うまで待つ（待ち始めたあとでサブエージェントを終わらせる）
(sleep 0.5; : >"$tmpd/gate1") &
set +e
ICHY_AWAIT_INTERVAL=0.2 ICHY_AWAIT_TIMEOUT=30 bash "$AWAIT" "$tmpd/run1" >"$tmpd/await1.out"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "await should exit 0 (got $ec)"
[[ "$(cat "$tmpd/await1.out")" == "$tmpd/run1 status=7" ]] || fail "await status line: $(cat "$tmpd/await1.out")"
grep -qx 'child-ok' "$tmpd/run1/stdout" || fail "child stdout should be in <out_dir>/stdout"
grep -q -- '--task-file' "$tmpd/run1/stderr" && fail "stderr should not carry argv without --verbose"
grep -q '^dispatch: model execute ichy-execute ' "$tmpd/run1/stderr" || fail "stderr should carry the model line"
[[ ! -e "$tmpd/run1/status.tmp" ]] || fail "status.tmp should be renamed away"

# AC-002: --label が stderr と title state の表示名になる。並列2件で state が衝突しない。
STUB_GATE="$tmpd/gate2" STUB_EXIT=0 bash "$DISPATCH" execute --async --out-dir "$tmpd/p1" \
  --label "implementer_pool #1" --task "a" >/dev/null 2>&1
STUB_GATE="$tmpd/gate2" STUB_EXIT=3 bash "$DISPATCH" execute --async --out-dir "$tmpd/p2" \
  --label "implementer_pool #2" --task "b" >/dev/null 2>&1
# 2件の state がどちらも見えてからサブエージェントを終わらせる
i=0
until grep -q -- '-p1$' "$STUB_STATES" && grep -q -- '-p2$' "$STUB_STATES"; do
  [[ "$i" -lt 200 ]] || break
  sleep 0.05
  i=$((i + 1))
done
: >"$tmpd/gate2"
ICHY_AWAIT_INTERVAL=0.2 ICHY_AWAIT_TIMEOUT=60 bash "$AWAIT" "$tmpd/p1" "$tmpd/p2" >"$tmpd/await2.out" \
  || fail "await for parallel runs failed"
grep -qx "$tmpd/p1 status=0" "$tmpd/await2.out" || fail "p1 status: $(cat "$tmpd/await2.out")"
grep -qx "$tmpd/p2 status=3" "$tmpd/await2.out" || fail "p2 status: $(cat "$tmpd/await2.out")"
grep -q '^dispatch: model execute ichy-execute implementer_pool #1$' "$tmpd/p1/stderr" \
  || fail "label not used in stderr: $(cat "$tmpd/p1/stderr")"
grep -q '^dispatch: model execute ichy-execute implementer_pool #2$' "$tmpd/p2/stderr" \
  || fail "label not used for p2"
# 起動中に2つの run ファイルが同時にあったこと（<base>-<run id>）
grep -q -- '-p1$' "$STUB_STATES" || fail "no per-run state file for p1 seen while running"
grep -q -- '-p2$' "$STUB_STATES" || fail "no per-run state file for p2 seen while running"
# 終了後は自分の state ファイルを消す
left="$(ls "$TMPDIR" | grep '^pistack-subagent-title-' || true)"
[[ -z "$left" ]] || fail "title state files left behind: $left"

# --label は同期モードでも使える（stderr に label が出る）
err="$(ICHY_MODE_PROVIDER=p ICHY_MODE_MODEL=m bash "$DISPATCH" review --title t --label "reviewer_pool #1" --task x 2>&1 >/dev/null || true)"
[[ "$err" == *"dispatch: model review ichy-review reviewer_pool #1"* ]] || fail "sync --label: $err"

# AC-003 の timeout: status の無い out_dir は 124
mkdir -p "$tmpd/never"
set +e
ICHY_AWAIT_INTERVAL=0.2 ICHY_AWAIT_TIMEOUT=1 bash "$AWAIT" "$tmpd/never" >/dev/null 2>"$tmpd/never.err"
ec=$?
set -e
[[ "$ec" -eq 124 ]] || fail "await timeout should exit 124 (got $ec)"
grep -q "still running: $tmpd/never" "$tmpd/never.err" || fail "timeout should list the pending dir"

# 引数誤り
set +e
bash "$AWAIT" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "await without args should exit 2 (got $ec)"

echo "test-dispatch-async: OK"
