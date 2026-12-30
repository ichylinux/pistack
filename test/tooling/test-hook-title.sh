#!/usr/bin/env bash
# hooks/pistack-title.mjs（Claude Code / Cursor のタイトル hook）の回帰テスト。
# hook に入力 JSON を stdin で渡し、PISTACK_TITLE_TTY に書かれたバイト列を確かめる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT/hooks/pistack-title.mjs"

fail() {
  echo "test-hook-title: FAIL: $*" >&2
  exit 1
}

[[ -f "$HOOK" ]] || fail "missing $HOOK"
command -v node >/dev/null 2>&1 || fail "node is required"

# session-claim.sh は、シェルでない最も近い祖先（本物ではエージェント）の pid で自分の claim を見分ける。
# 祖先がシェルだけの環境（コンテナの中）でも同じ条件になるよう、エージェント役の node の下で自分を動かし直す
if [[ "${TEST_HOOK_TITLE_AGENT:-}" != 1 ]]; then
  TEST_HOOK_TITLE_AGENT=1 exec node -e '
const child = require("node:child_process").spawn(process.argv[1], process.argv.slice(2), { stdio: "inherit" });
for (const s of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(s, () => child.kill(s));
child.on("error", (error) => { console.error(error); process.exit(1); });
child.on("exit", (code) => process.exit(code ?? 1));
' "$BASH" "$0" "$@"
fi
unset TEST_HOOK_TITLE_AGENT

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export TMPDIR="$tmp/state"
mkdir -p "$TMPDIR"
OUT="$tmp/tty"
export PISTACK_TITLE_TTY="$OUT"
# hook は本物のホスト（Claude Code / Cursor）から呼ばれる前提で試験する。pi の中で
# 試験を走らせると pi の env が漏れるので、pi の目印は外す（hook は pi がホストなら何もしない）。
unset PI_CODING_AGENT AI_AGENT || true
# claude -p の中で試験を走らせても、対話のセッションとして試験する
unset CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_SESSION_ATTENDED || true
# slug は CLAUDE_PROJECT_DIR からも探し、session-claim.sh は実行者のセッション ID を読む
unset CURSOR_SESSION_ID PI_SESSION_ID CLAUDE_CODE_SESSION_ID CLAUDE_PROJECT_DIR ICHY_MODE_SUBAGENT || true
unset TMUX STY CLAUDE_EFFORT CLAUDE_CODE_EFFORT_LEVEL ANTHROPIC_MODEL CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX || true

ESC=$'\033'
BEL=$'\007'
DIR="$tmp/work/proj"
mkdir -p "$DIR"

# give_away <path> : 所有者を他人（65534）に変える。テストは非 root で動くので sudo -n を使う。
# 権限エラーではなく所有者の判定で弾かれることを見るため、誰でも読めるようにしてから変える
give_away() {
  chmod a+rX "$1"
  sudo -n chown 65534 "$1"
}
can_give_away=0
if sudo -n true >/dev/null 2>&1; then
  can_give_away=1
else
  echo "test-hook-title: skip: foreign-owner cases need passwordless sudo"
fi

# run_hook <json> : hook を1回動かす。stdout が空で exit 0 であることも確かめる
run_hook() {
  local stdout
  stdout="$(printf '%s' "$1" | node "$HOOK")" || fail "hook exited non-zero for: $1"
  [[ -z "$stdout" ]] || fail "hook wrote to stdout: $stdout"
}

# age_1h <path> : mtime と atime を1時間前にする。touch -d の相対時刻は BusyBox で使えないので node で付ける
age_1h() {
  node -e 'const fs=require("fs");const t=Date.now()/1000-3600;fs.utimesSync(process.argv[1],t,t)' "$1"
}

reset_out() { : >"$OUT"; }
out() { cat "$OUT"; }

expect_out() { # <expected> <label>
  local got
  got="$(out)"
  [[ "$got" == "$1" ]] || fail "$2: expected $(printf '%q' "$1") got $(printf '%q' "$got")"
}

claude() { # <session> <event> <extra json fields>
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"%s"%s}' "$1" "$DIR" "$2" "${3:+,$3}"
}

title() { printf '%s]0;%s%s' "$ESC" "$1" "$BEL"; }

# AC-001: SessionStart で push、/skill-<name> で ● とモデル
export CLAUDE_CODE_EFFORT_LEVEL=high
reset_out
run_hook "$(claude s1 SessionStart '"source":"startup","model":"claude-opus-4-5"')"
expect_out "${ESC}[22t" "SessionStart push (no skill yet)"
reset_out
run_hook "$(claude s1 UserPromptSubmit '"prompt":"/skill-ichy-review x"')"
expect_out "$(title "● CC - proj · ichy-review anthropic/claude-opus-4-5 high")" "UserPromptSubmit skill"

# AC-001: effort が無ければ末尾に空白を残さない
unset CLAUDE_CODE_EFFORT_LEVEL
reset_out
run_hook "$(claude s1 PreToolUse '"tool_name":"Bash","tool_input":{"command":"ls"},"tool_use_id":"b1"')"
expect_out "$(title "● CC - proj · ichy-review anthropic/claude-opus-4-5")" "no effort"

# provider は Bedrock / Vertex の env で変わる
reset_out
CLAUDE_CODE_USE_BEDROCK=1 run_hook "$(claude s1 PreToolUse '"tool_name":"Bash","tool_input":{}')"
expect_out "$(title "● CC - proj · ichy-review bedrock/claude-opus-4-5")" "bedrock provider"

# AC-002: Stop で ✓、スキル名とモデルは残す
reset_out
run_hook "$(claude s1 Stop '"stop_hook_active":false')"
expect_out "$(title "✓ CC - proj · ichy-review anthropic/claude-opus-4-5")" "Stop waiting mark"

# 裏のタスクが動いたままの Stop は ● のまま。再開したターンの Stop で空になれば ✓
reset_out
run_hook "$(claude s1b UserPromptSubmit '"prompt":"/ichy-fix"')"
reset_out
run_hook "$(claude s1b Stop '"stop_hook_active":false,"background_tasks":[{"id":"b1","type":"shell","status":"running","description":"x","command":"sleep 8"}],"session_crons":[]')"
expect_out "$(title "● CC - proj · ichy-fix")" "Stop with a background shell keeps running mark"
reset_out
run_hook "$(claude s1b UserPromptSubmit '"prompt":"<task-notification>done</task-notification>"')"
expect_out "$(title "● CC - proj · ichy-fix")" "background shell notification resumes"
reset_out
run_hook "$(claude s1b Stop '"stop_hook_active":false,"background_tasks":[],"session_crons":[]')"
expect_out "$(title "✓ CC - proj · ichy-fix")" "Stop with no background task waits"
# 配列でない値は無視する
reset_out
run_hook "$(claude s1b Stop '"background_tasks":"x"')"
expect_out "$(title "✓ CC - proj · ichy-fix")" "malformed background_tasks waits"
# 裏のサブエージェントと裏のシェルが残る Stop のあと、サブエージェントだけ止まっても ● のまま親に戻る
run_hook "$(claude s1b PreToolUse '"tool_name":"Agent","tool_use_id":"bgs","tool_input":{"subagent_type":"ichy-execute","run_in_background":true}')"
run_hook "$(claude s1b PostToolUse '"tool_name":"Agent","tool_use_id":"bgs","tool_input":{"subagent_type":"ichy-execute"},"tool_response":{"isAsync":true,"agentId":"agent-bgs"}')"
run_hook "$(claude s1b Stop '"background_tasks":[{"id":"b2","type":"shell","status":"running"},{"id":"agent-bgs","type":"subagent","status":"running"}]')"
reset_out
run_hook "$(claude s1b SubagentStop '"agent_id":"agent-bgs","agent_type":"ichy-execute"')"
expect_out "$(title "▶ CC - proj · ichy-fix")" "SubagentStop with a background shell keeps running mark"

# AC-002: スキルの無いセッションでは何も書かない。pistack 外の名前でも書かない
reset_out
run_hook "$(claude s2 UserPromptSubmit '"prompt":"hello"')"
run_hook "$(claude s2 UserPromptSubmit '"prompt":"/foo bar"')"
run_hook "$(claude s2 Stop '')"
expect_out "" "no pistack skill"

# model が無いセッションはスキル名だけ
reset_out
run_hook "$(claude s2 UserPromptSubmit '"prompt":"/ichy-fix"')"
expect_out "$(title "● CC - proj · ichy-fix")" "no model"

# ANTHROPIC_MODEL は入力に model が無いときの代わり
reset_out
ANTHROPIC_MODEL=opus run_hook "$(claude s2b UserPromptSubmit '"prompt":"/ichy-fix"')"
expect_out "$(title "● CC - proj · ichy-fix anthropic/opus")" "ANTHROPIC_MODEL fallback"

# AC-003: Skill ツール / SKILL.md の read / agent_id 付きは変えない
reset_out
run_hook "$(claude s3 PreToolUse '"tool_name":"Skill","tool_input":{"skill":"ichy-fix"}')"
expect_out "$(title "● CC - proj · ichy-fix")" "Skill tool"
reset_out
run_hook "$(claude s3 PostToolUse "\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$ROOT/skills/ichy-adr/SKILL.md\"}")"
expect_out "$(title "● CC - proj · ichy-adr")" "Read SKILL.md"
reset_out
run_hook "$(claude s3 PostToolUse "\"agent_id\":\"a1\",\"agent_type\":\"ichy-review\",\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$ROOT/skills/ichy-review/SKILL.md\"}")"
expect_out "$(title "● CC - proj · ichy-adr")" "subagent read keeps parent skill"
reset_out
run_hook "$(claude s3 PostToolUse "\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$ROOT/README.md\"}")"
expect_out "$(title "● CC - proj · ichy-adr")" "other read keeps skill"
reset_out
run_hook "$(claude s3 PostToolUse "\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$ROOT/skills/ichy-review/SKILL.en.md\"}")"
expect_out "$(title "● CC - proj · ichy-review")" "Read SKILL.en.md"

# AC-004b: Claude Code の Agent（バックグラウンド起動）は PostToolUse で消さず SubagentStop で戻す
run_hook "$(claude s4b SessionStart '"source":"startup","model":"claude-opus-4-5"')"
run_hook "$(claude s4b UserPromptSubmit '"prompt":"/skill-ichy-mode 実装して"')"
reset_out
run_hook "$(claude s4b PreToolUse '"tool_name":"Agent","tool_use_id":"bg1","tool_input":{"subagent_type":"ichy-execute","prompt":"x"}')"
expect_out "$(title "▶ CC - proj · ichy-execute inherit")" "background Agent overlay"
reset_out
run_hook "$(claude s4b PostToolUse '"tool_name":"Agent","tool_use_id":"bg1","tool_input":{"subagent_type":"ichy-execute"},"tool_response":{"isAsync":true,"status":"async_launched","agentId":"agent-bg1"}')"
expect_out "$(title "▶ CC - proj · ichy-execute inherit")" "async Agent launch keeps overlay"
reset_out
run_hook "$(claude s4b PreToolUse '"tool_name":"Bash","tool_input":{}')"
expect_out "$(title "▶ CC - proj · ichy-execute inherit")" "background overlay survives tool hooks"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"other","agent_type":"ichy-fix"')"
expect_out "$(title "▶ CC - proj · ichy-execute inherit")" "unrelated SubagentStop keeps overlay"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"agent-bg1","agent_type":"ichy-execute"')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "SubagentStop returns to parent"
# tool_input の run_in_background でも PostToolUse で消さない。agent_id が無いときは agent_type で戻す
reset_out
run_hook "$(claude s4b PreToolUse '"tool_name":"Agent","tool_use_id":"bg2","tool_input":{"subagent_type":"ichy-fix","run_in_background":true}')"
reset_out
run_hook "$(claude s4b PostToolUse '"tool_name":"Agent","tool_use_id":"bg2","tool_input":{"subagent_type":"ichy-fix","run_in_background":true}')"
expect_out "$(title "▶ CC - proj · ichy-fix inherit")" "run_in_background keeps overlay"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"unknown","agent_type":"ichy-fix"')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "SubagentStop without agentId falls back to skill"
# 並行するバックグラウンドのサブエージェントは、1つ止まっても残りを出す
reset_out
run_hook "$(claude s4b PreToolUse '"tool_name":"Agent","tool_use_id":"bg3","tool_input":{"subagent_type":"ichy-execute","model":"sonnet"}')"
run_hook "$(claude s4b PostToolUse '"tool_name":"Agent","tool_use_id":"bg3","tool_input":{"subagent_type":"ichy-execute"},"tool_response":{"isAsync":true,"status":"async_launched","agentId":"agent-bg3"}')"
run_hook "$(claude s4b PreToolUse '"tool_name":"Agent","tool_use_id":"bg4","tool_input":{"subagent_type":"ichy-fix"}')"
reset_out
run_hook "$(claude s4b PostToolUse '"tool_name":"Agent","tool_use_id":"bg4","tool_input":{"subagent_type":"ichy-fix"},"tool_response":{"isAsync":true,"status":"async_launched","agentId":"agent-bg4"}')"
expect_out "$(title "▶ CC - proj · ichy-fix inherit")" "parallel background shows newest"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"agent-bg3","agent_type":"ichy-execute"')"
expect_out "$(title "▶ CC - proj · ichy-fix inherit")" "stopping one background keeps the other"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"agent-bg4","agent_type":"ichy-fix"')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "all background children stopped"

# バックグラウンドのサブエージェントは Stop と次のプロンプトでも残り、SubagentStop で親に戻る
reset_out
run_hook "$(claude s4b PreToolUse '"tool_name":"Agent","tool_use_id":"bg5","tool_input":{"subagent_type":"ichy-execute"}')"
reset_out
run_hook "$(claude s4b PostToolUse '"tool_name":"Agent","tool_use_id":"bg5","tool_input":{"subagent_type":"ichy-execute"},"tool_response":{"isAsync":true,"agentId":"agent-bg5"}')"
reset_out
run_hook "$(claude s4b Stop '')"
expect_out "$(title "▶ CC - proj · ichy-execute inherit")" "Stop keeps a background child"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"agent-bg5","agent_type":"ichy-execute"')"
expect_out "$(title "✓ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "SubagentStop after Stop returns waiting parent"
reset_out
run_hook "$(claude s4b PreToolUse '"tool_name":"Agent","tool_use_id":"bg6","tool_input":{"subagent_type":"ichy-execute"}')"
reset_out
run_hook "$(claude s4b PostToolUse '"tool_name":"Agent","tool_use_id":"bg6","tool_input":{"subagent_type":"ichy-execute"},"tool_response":{"isAsync":true,"agentId":"agent-bg6"}')"
reset_out
run_hook "$(claude s4b UserPromptSubmit '"prompt":"hello"')"
expect_out "$(title "▶ CC - proj · ichy-execute inherit")" "next prompt keeps a background child"
reset_out
run_hook "$(claude s4b SubagentStop '"agent_id":"agent-bg6","agent_type":"ichy-execute"')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "background child ends while parent runs"

# 入力の effort.level を表示し、環境変数より優先する。無い入力では CLAUDE_EFFORT、CLAUDE_CODE_EFFORT_LEVEL に落ちる
reset_out
CLAUDE_CODE_EFFORT_LEVEL=low run_hook "$(claude s4e SessionStart '"source":"startup","model":"claude-opus-4-5","effort":{"level":"medium"}')"
reset_out
run_hook "$(claude s4e UserPromptSubmit '"prompt":"/ichy-fix"')"
expect_out "$(title "● CC - proj · ichy-fix anthropic/claude-opus-4-5 medium")" "input effort"
reset_out
run_hook "$(claude s4e PreToolUse '"tool_name":"Bash","tool_input":{},"effort":{"level":"high"}')"
expect_out "$(title "● CC - proj · ichy-fix anthropic/claude-opus-4-5 high")" "effort change"
reset_out
CLAUDE_EFFORT=xhigh CLAUDE_CODE_EFFORT_LEVEL=low run_hook "$(claude s4f SessionStart '"source":"startup","model":"claude-opus-4-5"')"
reset_out
CLAUDE_EFFORT=xhigh CLAUDE_CODE_EFFORT_LEVEL=low run_hook "$(claude s4f UserPromptSubmit '"prompt":"/ichy-fix"')"
expect_out "$(title "● CC - proj · ichy-fix anthropic/claude-opus-4-5 xhigh")" "CLAUDE_EFFORT fallback"

# AC-004: Agent の起動前と終了後でサブエージェントの表示を出し、親へ戻す
run_hook "$(claude s4 SessionStart '"source":"startup","model":"claude-opus-4-5"')"
run_hook "$(claude s4 UserPromptSubmit '"prompt":"/skill-ichy-mode 実装して"')"
reset_out
run_hook "$(claude s4 PreToolUse '"tool_name":"Agent","tool_use_id":"t1","tool_input":{"subagent_type":"ichy-execute","model":"sonnet","prompt":"x"}')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "Agent overlay"
reset_out
run_hook "$(claude s4 PreToolUse '"agent_id":"a1","tool_name":"Bash","tool_input":{}')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "overlay survives child tool hooks"
reset_out
run_hook "$(claude s4 PreToolUse '"tool_name":"Task","tool_use_id":"t2","tool_input":{"subagent_type":"ichy-review"}')"
expect_out "$(title "▶ CC - proj · ichy-review inherit")" "inherit model and newest overlay"
reset_out
run_hook "$(claude s4 PostToolUse '"tool_name":"Task","tool_use_id":"t2","tool_input":{"subagent_type":"ichy-review"}')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "back to remaining overlay"
reset_out
run_hook "$(claude s4 PostToolUse '"tool_name":"Agent","tool_use_id":"t1","tool_input":{"subagent_type":"ichy-execute"}')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "back to parent"
reset_out
run_hook "$(claude s4 PreToolUse '"tool_name":"Agent","tool_use_id":"t3","tool_input":{"subagent_type":"Explore"}')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "non-pistack agent"
# Stop で残ったサブエージェントの表示を消す
run_hook "$(claude s4 PreToolUse '"tool_name":"Agent","tool_use_id":"t4","tool_input":{"subagent_type":"ichy-fix"}')"
reset_out
run_hook "$(claude s4 Stop '')"
expect_out "$(title "✓ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "Stop clears overlays"

# 組み込みの汎用の種別では、プロンプトの先頭の SKILL.md から役割を決める
general() { # <type field or ""> <tool_use_id> <prompt> [extra tool_input fields]
  printf '"tool_name":"Agent","tool_use_id":"%s","tool_input":{%s"prompt":"%s"%s}' "$2" "${1:+\"subagent_type\":\"$1\",}" "$3" "${4:+,$4}"
}
OPUS_PARENT="CC - proj · ichy-mode anthropic/claude-opus-4-5"
review_prompt="Read $ROOT/skills/ichy-review/SKILL.md before anything else.\n\n目的: x"
run_hook "$(claude g4 SessionStart '"source":"startup","model":"claude-opus-4-5"')"
run_hook "$(claude g4 UserPromptSubmit '"prompt":"/skill-ichy-mode 実装して"')"
# pistack と無関係な汎用サブエージェントは役割とせず、自律走行にもしない
other_repo="$tmp/other/skills/ichy-review"
mkdir -p "$other_repo"
printf 'x\n' >"$other_repo/SKILL.md"
n=0
for prompt in \
  "Find the callers of foo" \
  "Summarize the repo. Read $ROOT/skills/ichy-review/SKILL.md before anything else." \
  "Read $ROOT/skills/ichy-review/SKILL.md and explain it" \
  "Read $ROOT/README.md before anything else." \
  "Read $ROOT/skills/no-such/SKILL.md before anything else." \
  "Read $other_repo/SKILL.md before anything else."; do
  n=$((n + 1))
  reset_out
  run_hook "$(claude g4 PreToolUse "$(general general-purpose "o$n" "$prompt")")"
  expect_out "$(title "● $OPUS_PARENT")" "unrelated general subagent: $prompt"
done
reset_out
run_hook "$(claude g4 PreToolUse "$(general Explore ox "$review_prompt")")"
expect_out "$(title "● $OPUS_PARENT")" "another agent type is not a pistack role"
# 5つの役割。種別の省略も汎用である
for role in execute review fix retrospective cleanup; do
  reset_out
  run_hook "$(claude g4 PreToolUse "$(general general-purpose "r-$role" "Read $ROOT/skills/ichy-$role/SKILL.md before anything else.\n\n目的: x" '"model":"sonnet"')")"
  expect_out "$(title "▶ CC - proj · ichy-$role sonnet")" "general subagent role: $role"
  reset_out
  run_hook "$(claude g4 PostToolUse "$(general general-purpose "r-$role" x)")"
  expect_out "$(title "▶ $OPUS_PARENT")" "general subagent end: $role"
done
reset_out
run_hook "$(claude g4 PreToolUse "$(general "" r-none "$review_prompt")")"
expect_out "$(title "▶ CC - proj · ichy-review inherit")" "omitted type"
run_hook "$(claude g4 PostToolUse "$(general "" r-none x)")"
reset_out
en_review_prompt="Read $ROOT/skills/ichy-review/SKILL.en.md before anything else.\n\n目的: x"
run_hook "$(claude g4 PreToolUse "$(general general-purpose "r-en" "$en_review_prompt" '"model":"sonnet"')")"
expect_out "$(title "▶ CC - proj · ichy-review sonnet")" "general subagent SKILL.en.md"
run_hook "$(claude g4 PostToolUse "$(general general-purpose "r-en" x)")"
# 裏の起動は agent_id で戻す。記録できていないときは汎用の種別で戻す
run_hook "$(claude g4 PreToolUse "$(general general-purpose b1 "$review_prompt")")"
# bash 3.2 は "$(... "...{a,b}...")" の内側を波括弧展開して JSON を割るので、カンマを含む {} は変数に入れてから渡す
b1_done="$(general general-purpose b1 x)"',"tool_response":{"isAsync":true,"agentId":"agent-g1"}'
run_hook "$(claude g4 PostToolUse "$b1_done")"
reset_out
run_hook "$(claude g4 SubagentStop '"agent_id":"other","agent_type":"general-purpose"')"
expect_out "$(title "▶ CC - proj · ichy-review inherit")" "an unrelated general SubagentStop keeps the role"
reset_out
run_hook "$(claude g4 SubagentStop '"agent_id":"agent-g1","agent_type":"general-purpose"')"
expect_out "$(title "▶ $OPUS_PARENT")" "general SubagentStop returns to parent"
run_hook "$(claude g4 PreToolUse "$(general general-purpose b2 "$review_prompt" '"run_in_background":true')")"
reset_out
run_hook "$(claude g4 SubagentStop '"agent_id":"unknown","agent_type":"general-purpose"')"
expect_out "$(title "▶ $OPUS_PARENT")" "general SubagentStop without agentId"

# AC-005: SessionEnd で pop。clear では push も pop もしない
reset_out
run_hook "$(claude s4 SessionEnd '"reason":"prompt_input_exit"')"
expect_out "${ESC}[23t" "SessionEnd pop"
reset_out
run_hook "$(claude s5 SessionEnd '"reason":"clear"')"
run_hook "$(claude s5 SessionStart '"source":"clear"')"
run_hook "$(claude s5 SessionStart '"source":"compact"')"
expect_out "" "clear / compact do not touch the title stack"

# 非対話の Claude Code（claude -p、Agent SDK）では端末にも状態ファイルにも触らない
for entrypoint in sdk-cli sdk-ts sdk-py; do
  reset_out
  for payload in 'SessionStart|"source":"startup"' 'UserPromptSubmit|"prompt":"/ichy-fix"' 'Stop|' 'SessionEnd|"reason":"other"'; do
    CLAUDE_CODE_ENTRYPOINT="$entrypoint" run_hook "$(claude headless "${payload%%|*}" "${payload#*|}")"
    [[ ! -e "$TMPDIR/pistack-hook-title-claude-headless" ]] || fail "headless $entrypoint wrote a state file on ${payload%%|*}"
  done
  expect_out "" "headless $entrypoint does not touch the terminal"
done
# 対話の Claude Code では、これまでどおり push と pop を書く
reset_out
CLAUDE_CODE_ENTRYPOINT=cli run_hook "$(claude s-cli SessionStart '"source":"startup"')"
CLAUDE_CODE_ENTRYPOINT=cli run_hook "$(claude s-cli SessionEnd '"reason":"prompt_input_exit"')"
expect_out "${ESC}[22t${ESC}[23t" "interactive push and pop"
# 継承した sdk- の値が残っていても、対話のセッションなら書く
reset_out
export CLAUDE_CODE_ENTRYPOINT=sdk-cli CLAUDE_CODE_SESSION_ATTENDED=1
run_hook "$(claude s-inherit SessionStart '"source":"startup"')"
run_hook "$(claude s-inherit SessionEnd '"reason":"prompt_input_exit"')"
expect_out "${ESC}[22t${ESC}[23t" "interactive session with an inherited sdk entrypoint"
reset_out
export CLAUDE_CODE_SESSION_ATTENDED=0
run_hook "$(claude s-inherit SessionStart '"source":"startup"')"
run_hook "$(claude s-inherit SessionEnd '"reason":"other"')"
expect_out "" "unattended session does not touch the terminal"
unset CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_SESSION_ATTENDED
# Cursor は、Claude Code から継承した env では止めない
reset_out
CLAUDE_CODE_ENTRYPOINT=sdk-cli run_hook "$(printf '{"conversation_id":"c-inherit","cursor_version":"1","workspace_roots":["%s"],"hook_event_name":"sessionStart"}' "$DIR")"
expect_out "${ESC}[22t" "cursor ignores the inherited entrypoint"

# AC-006: tmux / screen のパススルー
run_hook "$(claude s6 UserPromptSubmit '"prompt":"/ichy-fix"')"
raw="$(title "✓ CC - proj · ichy-fix")"
reset_out
TMUX=/tmp/tmux-0/default,1,0 run_hook "$(claude s6 Stop '')"
tmux_inner="${raw//$ESC/$ESC$ESC}"
expect_out "${raw}${ESC}Ptmux;${tmux_inner}${ESC}\\" "tmux passthrough"
reset_out
STY=123.pts-0 run_hook "$(claude s6 Stop '')"
expect_out "${raw}${ESC}P${raw}${ESC}\\" "screen passthrough"
reset_out
TMUX=/tmp/tmux-0/default,1,0 run_hook "$(claude s7 SessionStart '"source":"startup"')"
expect_out "${ESC}[22t${ESC}Ptmux;${ESC}${ESC}[22t${ESC}\\" "tmux push passthrough"

# AC-007: 壊れた JSON、開けない出力先でも exit 0、stdout は空
run_hook 'not json'
run_hook ''
PISTACK_TITLE_TTY="$tmp/no/such/dir/tty" run_hook "$(claude s6 Stop '')"

# AC-008: 制御文字はタイトルに入らない
reset_out
run_hook "$(claude s8 SessionStart '"source":"compact","model":"evil\u001b]0;pwned\u0007x"')"
run_hook "$(claude s8 UserPromptSubmit '"prompt":"/ichy-fix"')"
expect_out "$(title "● CC - proj · ichy-fix anthropic/evil]0;pwnedx")" "control characters stripped"

# 他人の状態ファイルは読まない（chown できる環境だけで確かめる）
if [[ "$can_give_away" == 1 ]]; then
  run_hook "$(claude s9 UserPromptSubmit '"prompt":"/ichy-fix"')"
  state_file="$(ls "$TMPDIR"/pistack-hook-title-claude-s9)"
  give_away "$state_file"
  reset_out
  run_hook "$(claude s9 Stop '')"
  expect_out "" "foreign state file ignored"
fi

# AC-009: Cursor の入力
cursor() { # <event> <extra>
  printf '{"conversation_id":"c1","generation_id":"g1","model":"gpt-5","hook_event_name":"%s","workspace_roots":["%s"]%s}' "$1" "$DIR" "${2:+,$2}"
}
reset_out
run_hook "$(cursor sessionStart '')"
expect_out "${ESC}[22t" "cursor sessionStart push"
reset_out
run_hook "$(cursor beforeSubmitPrompt '"prompt":"/ichy-review please"')"
expect_out "$(title "● CC - proj · ichy-review cursor/gpt-5")" "cursor prompt"
reset_out
run_hook "$(cursor preToolUse '"tool_name":"Task","tool_use_id":"k1","tool_input":{"subagent_type":"ichy-fix","model":"gpt-5-high"}')"
expect_out "$(title "▶ CC - proj · ichy-fix gpt-5-high")" "cursor subagent"
reset_out
run_hook "$(cursor postToolUse '"tool_name":"Task","tool_use_id":"k1","tool_input":{"subagent_type":"ichy-fix"}')"
expect_out "$(title "▶ CC - proj · ichy-review cursor/gpt-5")" "cursor subagent end"
reset_out
k1g_input='"tool_name":"Task","tool_use_id":"k1g","tool_input":{"subagent_type":"generalPurpose","model":"gpt-5-high","prompt":"Read '"$ROOT"'/skills/ichy-fix/SKILL.md before anything else."}'
run_hook "$(cursor preToolUse "$k1g_input")"
expect_out "$(title "▶ CC - proj · ichy-fix gpt-5-high")" "cursor general subagent"
reset_out
run_hook "$(cursor postToolUse '"tool_name":"Task","tool_use_id":"k1g","tool_input":{"subagent_type":"generalPurpose"}')"
reset_out
k1g_en='"tool_name":"Task","tool_use_id":"k1gen","tool_input":{"subagent_type":"generalPurpose","model":"gpt-5-high","prompt":"Read '"$ROOT"'/skills/ichy-fix/SKILL.en.md before anything else."}'
run_hook "$(cursor preToolUse "$k1g_en")"
expect_out "$(title "▶ CC - proj · ichy-fix gpt-5-high")" "cursor general subagent SKILL.en.md"
reset_out
run_hook "$(cursor postToolUse '"tool_name":"Task","tool_use_id":"k1gen","tool_input":{"subagent_type":"generalPurpose"}')"
expect_out "$(title "▶ CC - proj · ichy-review cursor/gpt-5")" "cursor general subagent end"
reset_out
run_hook "$(cursor stop '"status":"completed"')"
expect_out "$(title "✓ CC - proj · ichy-review cursor/gpt-5")" "cursor stop"
reset_out
run_hook "$(cursor sessionEnd '')"
expect_out "${ESC}[23t" "cursor sessionEnd pop"

# SessionStart の resume でも push する
reset_out
run_hook "$(claude s11 SessionStart '"source":"resume","model":"claude-opus-4-5"')"
expect_out "${ESC}[22t" "SessionStart resume push"

# 期限を過ぎたサブエージェントの表示は無視して親へ戻る（FR-005 の6時間）
run_hook "$(claude s12 SessionStart '"source":"startup","model":"claude-opus-4-5"')"
run_hook "$(claude s12 UserPromptSubmit '"prompt":"/ichy-mode"')"
run_hook "$(claude s12 PreToolUse '"tool_name":"Agent","tool_use_id":"e1","tool_input":{"subagent_type":"ichy-fix","model":"sonnet"}')"
state12="$TMPDIR/pistack-hook-title-claude-s12"
node -e '
  const fs = require("fs");
  const file = process.argv[1];
  const st = JSON.parse(fs.readFileSync(file, "utf8"));
  if (st.overlays.length !== 1) process.exit(1);
  st.overlays[0].expires = Date.now() - 1000;
  fs.writeFileSync(file, JSON.stringify(st));
' "$state12" || fail "could not age the overlay"
reset_out
run_hook "$(claude s12 PreToolUse '"tool_name":"Bash","tool_input":{}')"
expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "expired overlay ignored"

# 並行する hook でもサブエージェントの表示の追加と除去を失わない
overlay_count() { # <state file>
  node -e 'console.log(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).overlays.length)' "$1"
}
for round in 1 2 3 4 5 6 7 8 9 10; do
  sid="par$round"
  run_hook "$(claude "$sid" SessionStart '"source":"startup","model":"claude-opus-4-5"')"
  run_hook "$(claude "$sid" UserPromptSubmit '"prompt":"/ichy-mode"')"
  pids=()
  for k in a b c; do
    printf '%s' "$(claude "$sid" PreToolUse "\"tool_name\":\"Agent\",\"tool_use_id\":\"$k\",\"tool_input\":{\"subagent_type\":\"ichy-review\"}")" | node "$HOOK" >/dev/null &
    pids+=("$!")
  done
  for p in "${pids[@]}"; do wait "$p" || fail "parallel PreToolUse exited non-zero"; done
  n="$(overlay_count "$TMPDIR/pistack-hook-title-claude-$sid")"
  [[ "$n" == "3" ]] || fail "round $round: expected 3 overlays after parallel PreToolUse, got $n"
  pids=()
  for k in a b c; do
    printf '%s' "$(claude "$sid" PostToolUse "\"tool_name\":\"Agent\",\"tool_use_id\":\"$k\",\"tool_input\":{\"subagent_type\":\"ichy-review\"}")" | node "$HOOK" >/dev/null &
    pids+=("$!")
  done
  for p in "${pids[@]}"; do wait "$p" || fail "parallel PostToolUse exited non-zero"; done
  n="$(overlay_count "$TMPDIR/pistack-hook-title-claude-$sid")"
  [[ "$n" == "0" ]] || fail "round $round: expected 0 overlays after parallel PostToolUse, got $n"
  reset_out
  run_hook "$(claude "$sid" PreToolUse '"tool_name":"Bash","tool_input":{}')"
  expect_out "$(title "▶ CC - proj · ichy-mode anthropic/claude-opus-4-5")" "round $round: back to parent"
  [[ ! -e "$TMPDIR/pistack-hook-title-claude-$sid.lock" ]] || fail "round $round: lock left behind"
done

# 古いロックは捨てて書く
run_hook "$(claude s13 UserPromptSubmit '"prompt":"/ichy-fix"')"
mkdir "$TMPDIR/pistack-hook-title-claude-s13.lock"
age_1h "$TMPDIR/pistack-hook-title-claude-s13.lock"
reset_out
run_hook "$(claude s13 Stop '')"
expect_out "$(title "✓ CC - proj · ichy-fix")" "stale lock is removed"

# ロックの周りに残骸が無いこと（回収の guard と別名に移したロック）
no_lock_debris() { # <state file> <label>
  local f
  for f in "$1".lock "$1".lock.*; do
    [[ ! -e "$f" ]] || fail "$2: left behind $(basename "$f")"
  done
}

# now_ms : 壁時計のミリ秒。EPOCHREALTIME は bash 5 専用なので node で取る（bash 3.2 / 4.4 でも動く）
now_ms() {
  node -e 'console.log(Date.now())'
}

# elapsed_ms <json> : hook を1回動かした所要時間（ms）を echo する
elapsed_ms() {
  local start end
  start="$(now_ms)"
  run_hook "$1"
  end="$(now_ms)"
  echo $((end - start))
}
# 待ち時間（500 ms）を待たないことは、ロックの無いときの所要時間（3回の最大）との差で見る
base_ms=0
for _ in 1 2 3; do
  ms="$(elapsed_ms "$(claude s15 PreToolUse '"tool_name":"Bash","tool_input":{}')")"
  if ((ms > base_ms)); then base_ms="$ms"; fi
done
max_ms=$((base_ms + 400))

# 中身があって消せない古い自分のロックは待たずに回収し、タイトルを書く
run_hook "$(claude s16 UserPromptSubmit '"prompt":"/ichy-fix"')"
lock16="$TMPDIR/pistack-hook-title-claude-s16.lock"
mkdir "$lock16"
touch "$lock16/x"
age_1h "$lock16"
reset_out
ms="$(elapsed_ms "$(claude s16 Stop '')")"
expect_out "$(title "✓ CC - proj · ichy-fix")" "non-empty stale lock"
((ms < max_ms)) || fail "non-empty stale lock: took ${ms} ms (limit ${max_ms} ms)"
no_lock_debris "$TMPDIR/pistack-hook-title-claude-s16" "non-empty stale lock"

# 他人のロックは待たず、触らず、ロックなしでタイトルを書く（chown できる環境だけで確かめる）
if [[ "$can_give_away" == 1 ]]; then
  for age in now old; do
    sid="s17$age"
    run_hook "$(claude "$sid" UserPromptSubmit '"prompt":"/ichy-fix"')"
    lock17="$TMPDIR/pistack-hook-title-claude-$sid.lock"
    mkdir "$lock17"
    if [[ "$age" == "old" ]]; then age_1h "$lock17"; fi
    give_away "$lock17"
    reset_out
    ms="$(elapsed_ms "$(claude "$sid" Stop '')")"
    expect_out "$(title "✓ CC - proj · ichy-fix")" "foreign lock ($age)"
    ((ms < max_ms)) || fail "foreign lock ($age): took ${ms} ms (limit ${max_ms} ms)"
    [[ -d "$lock17" && ! -O "$lock17" ]] || fail "foreign lock ($age) was touched"
  done
fi

# 古いロックの回収は、判断のあとに取り直されたロックを消さない
# （hook のパスを argv で渡すと hook 本体が動くので、env で渡す）
HOOK_PATH="$HOOK" UNIT_DIR="$tmp" node --input-type=module -e '
  import fs from "node:fs";
  const { reclaimStaleLock, acquireLock } = await import(process.env.HOOK_PATH);
  const dir = process.env.UNIT_DIR;
  const check = (ok, msg) => { if (!ok) { console.error(msg); process.exit(1); } };
  const old = new Date(Date.now() - 3600 * 1000);

  // 判断したロックが消え、別のプロセスが新しく取り直した
  const lock = `${dir}/u1.lock`;
  fs.mkdirSync(lock);
  fs.utimesSync(lock, old, old);
  const judged = fs.lstatSync(lock);
  fs.rmdirSync(lock);
  fs.mkdirSync(lock);
  const fresh = fs.lstatSync(lock);
  check(reclaimStaleLock(lock, judged) === true, "retaken: should retry");
  check(fs.existsSync(lock) && fs.lstatSync(lock).mtimeMs === fresh.mtimeMs, "retaken lock was removed");

  // 同じ inode のまま mtime だけ新しくなった（取り直されたのと同じ扱い）
  fs.utimesSync(lock, old, old);
  const judged2 = fs.lstatSync(lock);
  const now = new Date();
  fs.utimesSync(lock, now, now);
  check(reclaimStaleLock(lock, judged2) === true && fs.existsSync(lock), "touched lock was removed");

  // 別のプロセスが回収中（guard が新しい）なら消さずに待つ
  fs.utimesSync(lock, old, old);
  const judged3 = fs.lstatSync(lock);
  fs.mkdirSync(`${lock}.reclaim`);
  check(reclaimStaleLock(lock, judged3) === true && fs.existsSync(lock), "lock removed while another reclaim runs");
  check(fs.existsSync(`${lock}.reclaim`), "foreign reclaim guard was removed");
  fs.rmdirSync(`${lock}.reclaim`);

  // 判断したロックがそのまま古ければ消す
  check(reclaimStaleLock(lock, judged3) === true && !fs.existsSync(lock), "stale lock was not removed");

  // 回収の途中で落ちて残った古い guard も捨て、ロックを取れる
  fs.mkdirSync(lock);
  fs.utimesSync(lock, old, old);
  fs.mkdirSync(`${lock}.reclaim`);
  fs.utimesSync(`${lock}.reclaim`, old, old);
  const got = acquireLock(`${dir}/u1`);
  check(got === lock, "could not acquire after a stale guard");
  fs.rmdirSync(lock);
  const left = fs.readdirSync(dir).filter((n) => n.startsWith("u1."));
  check(left.length === 0, `left behind: ${left.join(" ")}`);

  // 他人所有のロックと回収ガードは、uid を差し替えて非 root でも確かめる（root の chown テストに頼らない）
  const realGetuid = process.getuid;
  try {
    const foreign = `${dir}/u2.lock`;
    fs.mkdirSync(foreign);
    fs.utimesSync(foreign, old, old);
    const foreignStat = fs.lstatSync(foreign);
    process.getuid = () => foreignStat.uid + 1;

    // 他人の古いロック: 待たず、触らず、null
    const t0 = Date.now();
    check(acquireLock(`${dir}/u2`) === null, "foreign lock was acquired");
    check(Date.now() - t0 < 200, "foreign lock was waited for");
    check(fs.existsSync(foreign) && fs.lstatSync(foreign).mtimeMs === foreignStat.mtimeMs, "foreign lock was touched");

    // 他人所有の古い回収ガード: 消さず、false（待っても変わらない）
    const guard = `${foreign}.reclaim`;
    fs.mkdirSync(guard);
    fs.utimesSync(guard, old, old);
    check(reclaimStaleLock(foreign, foreignStat) === false, "reclaim with foreign guard should return false");
    check(fs.existsSync(guard), "foreign reclaim guard was removed");
    check(fs.existsSync(foreign) && fs.lstatSync(foreign).mtimeMs === foreignStat.mtimeMs, "foreign lock was touched by reclaim");
    fs.rmdirSync(guard);
  } finally {
    process.getuid = realGetuid;
  }
' </dev/null || fail "stale lock reclaim unit checks"

# 古いロックが残った状態から並行する hook が来ても、サブエージェントの表示の追加を失わない
for round in 1 2 3 4 5 6 7 8 9 10; do
  sid="stalepar$round"
  run_hook "$(claude "$sid" SessionStart '"source":"startup","model":"claude-opus-4-5"')"
  run_hook "$(claude "$sid" UserPromptSubmit '"prompt":"/ichy-mode"')"
  mkdir "$TMPDIR/pistack-hook-title-claude-$sid.lock"
  age_1h "$TMPDIR/pistack-hook-title-claude-$sid.lock"
  pids=()
  for k in a b c d e f; do
    printf '%s' "$(claude "$sid" PreToolUse "\"tool_name\":\"Agent\",\"tool_use_id\":\"$k\",\"tool_input\":{\"subagent_type\":\"ichy-review\"}")" | node "$HOOK" >/dev/null &
    pids+=("$!")
  done
  for p in "${pids[@]}"; do wait "$p" || fail "parallel PreToolUse with stale lock exited non-zero"; done
  n="$(overlay_count "$TMPDIR/pistack-hook-title-claude-$sid")"
  [[ "$n" == "6" ]] || fail "round $round: expected 6 overlays after parallel PreToolUse with a stale lock, got $n"
  no_lock_debris "$TMPDIR/pistack-hook-title-claude-$sid" "round $round with stale lock"
done

# 一時ファイルの名前に先に置かれた symlink を辿らない
victim="$tmp/victim"
printf 'keep\n' >"$victim"
state14="$TMPDIR/pistack-hook-title-claude-s14"
printf '%s' "$(claude s14 UserPromptSubmit '"prompt":"/ichy-fix"')" |
  # BASHPID は bash 4 以降なので、サブシェルの pid は子の PPID で取る（exec した node も同じ pid になる）
  (sub_pid="$(exec sh -c 'echo "$PPID"')" && ln -s "$victim" "$state14.$sub_pid.tmp" && exec node "$HOOK") >/dev/null ||
  fail "hook with planted symlink exited non-zero"
[[ "$(cat "$victim")" == "keep" ]] || fail "hook wrote through a planted symlink"
# 置いた symlink が hook の一時ファイル名と一致していれば、hook がそれを消している（一致しなければ試験になっていない）
for planted in "$state14".*.tmp; do
  [[ ! -L "$planted" ]] || fail "planted symlink was not the hook's temp name: $planted"
done
[[ -f "$state14" && ! -L "$state14" ]] || fail "state file was not written as a regular file"
node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$state14" || fail "state file is not JSON"

# --- 質問待ち（?）---------------------------------------------------------

# step <session> <event> <extra> <mark> <label> : 1イベントを渡し、ichy-fix のタイトルの記号を見る
step() {
  reset_out
  run_hook "$(claude "$1" "$2" "$3")"
  expect_out "$(title "$4 CC - proj · ichy-fix")" "$5"
}
# silent <session> <event> <extra> <label> : 何も書かず、状態ファイルも変えない
silent() {
  local file="$TMPDIR/pistack-hook-title-claude-$1" before
  before="$(cat "$file")"
  reset_out
  run_hook "$(claude "$1" "$2" "$3")"
  expect_out "" "$4"
  [[ "$(cat "$file")" == "$before" ]] || fail "$4: state changed"
}
begin() { run_hook "$(claude "$1" UserPromptSubmit '"prompt":"/ichy-fix"')"; }
waits_of() { # <session>
  node -e 'console.log(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).waits.length)' "$TMPDIR/pistack-hook-title-claude-$1"
}
ASKS='"last_assistant_message":"変更しました。\n\nコミットもしますか？"'
REPORTS='"last_assistant_message":"実装しました。テストは全件 pass です。"'
BG='"background_tasks":[{"id":"x1","type":"subagent","status":"running"}]'
SHELL_BG='"background_tasks":[{"id":"x2","type":"shell","status":"running"}]'
MIXED_BG='"background_tasks":[{"id":"x2","type":"shell","status":"running"},{"id":"x1","type":"subagent","status":"running"}]'
LS='"tool_name":"Bash","tool_input":{"command":"ls secret-dir"}'
CAT='"tool_name":"Bash","tool_input":{"command":"cat x"}'

# 質問で終わったターンは ?、報告と本文の無い Stop は ✓。次のプロンプトで ● に戻る
begin q1
step q1 Stop "$ASKS" "?" "Stop with a question"
step q1 UserPromptSubmit '"prompt":"1"' "●" "answering resumes"
step q1 Stop "$REPORTS" "✓" "Stop with a report"
step q1 Stop '"stop_hook_active":false' "✓" "Stop without a message"
step q1 Stop "$ASKS,$BG" "●" "a question with a child left keeps running"
step q1 Stop "$ASKS,$MIXED_BG" "●" "a question with a child and a shell left keeps running"
step q1 Stop "$REPORTS,$SHELL_BG" "●" "a report with a shell left keeps running"
step q1 Stop "$ASKS,$SHELL_BG" "?" "a question with only a shell left waits"
step q1 UserPromptSubmit '"prompt":"1"' "●" "answering resumes with a shell left"
# ichy-mode の報告は、写した依頼が疑問文でも完了である
step q1 Stop '"last_assistant_message":"## ichy-mode\n- 依頼: この指摘は直せますか？\n- 次: なし"' "✓" "a report that quotes a question"

# 許可確認。許可は PostToolUse、失敗と理由付きの拒否は PostToolBatch で終わる
begin q2
step q2 PermissionRequest "$LS" "?" "permission request"
grep -qF 'secret-dir' "$TMPDIR/pistack-hook-title-claude-q2" && fail "the state file has the command"
step q2 PostToolUse "$LS" "●" "allowed tool finished"
step q2 PermissionRequest "$LS" "?" "second permission request"
step q2 PostToolBatch '' "●" "batch ends the wait"
for tool in AskUserQuestion ExitPlanMode; do
  step q2 PermissionRequest "\"tool_name\":\"$tool\",\"tool_input\":{\"q\":1}" "?" "$tool dialog"
  step q2 PostToolUse "\"tool_name\":\"$tool\",\"tool_input\":{\"q\":1,\"answers\":{\"a\":\"b\"}}" "●" "$tool answered"
done
# 同じ入力の待ちは件数で数える
step q2 PermissionRequest "$LS" "?" "same input, first"
step q2 PermissionRequest "$LS" "?" "same input, second"
step q2 PostToolUse "$LS" "?" "same input, one left"
step q2 PostToolUse "$LS" "●" "same input, none left"

# サブエージェントの中のモデルは、親の表示を変えない
step q2 PermissionRequest "$LS,\"agent_id\":\"A\",\"model\":\"child-model\",\"effort\":{\"level\":\"max\"}" "?" "child permission keeps the parent model"
step q2 PostToolBatch '"agent_id":"A","model":"child-model"' "●" "child batch keeps the parent model"

# ほかのツールとほかのエージェントのイベントでは消えない
begin q3
step q3 PermissionRequest "$LS" "?" "parent wait"
step q3 PreToolUse "$CAT" "?" "another tool starts"
step q3 PostToolUse '"tool_name":"Read","tool_input":{"file_path":"/x"}' "?" "another tool finished"
step q3 PostToolUse "$CAT" "?" "another command finished"
step q3 PostToolUse "$LS,\"agent_id\":\"A\"" "?" "same command of another agent"
step q3 PostToolBatch '"agent_id":"A"' "?" "batch of another agent"
step q3 PostToolBatch '' "●" "own batch"

# 2つのサブエージェントが待つ
step q3 PermissionRequest "$LS,\"agent_id\":\"A\"" "?" "child A waits"
step q3 PermissionRequest "$LS,\"agent_id\":\"B\"" "?" "child B waits"
step q3 PostToolUse "$LS,\"agent_id\":\"A\"" "?" "child A allowed"
step q3 PostToolBatch '"agent_id":"A"' "?" "child A batch"
step q3 PostToolBatch '"agent_id":"B"' "●" "child B batch"

# 裏のサブエージェントの待ちは、親のターンが進んでも残り、そのサブエージェントの終了で消える
begin q4
step q4 Stop "$REPORTS,$BG" "●" "background child left"
step q4 PermissionRequest "$LS,\"agent_id\":\"A\"" "?" "background child waits"
step q4 UserPromptSubmit '"prompt":"<task-notification>x</task-notification>"' "?" "parent prompt keeps the child wait"
step q4 Stop "$REPORTS,$BG" "?" "parent Stop keeps the child wait"
step q4 SubagentStop '"agent_id":"internal","agent_type":""' "?" "internal agent stop keeps the child wait"
step q4 SubagentStop '"agent_id":"A","agent_type":"x"' "●" "child stop clears its wait"

# サブエージェントの表示中は本体を変えず、記号だけ変える
begin q5
run_hook "$(claude q5 PreToolUse '"tool_name":"Agent","tool_use_id":"o1","tool_input":{"subagent_type":"ichy-execute","model":"sonnet"}')"
reset_out
run_hook "$(claude q5 PermissionRequest "$LS,\"agent_id\":\"A\"")"
expect_out "$(title "? CC - proj · ichy-execute sonnet")" "overlay with a wait"
reset_out
run_hook "$(claude q5 PostToolBatch '"agent_id":"A"')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "overlay after the wait"
# 拒否では、裏でないサブエージェントの表示も消える
run_hook "$(claude q5 PermissionRequest "$LS,\"agent_id\":\"A\"")"
step q5 Interrupt '"source":"user","reason":"permission_denied"' "✓" "denied permission drops the overlay"

# 拒否と中断
begin q6
silent q6 Interrupt '"source":"user","reason":"stop"' "interrupt without a wait"
step q6 PermissionRequest "$LS" "?" "wait before a denial"
step q6 Interrupt '"source":"user","reason":"permission_denied"' "✓" "denied permission"
silent q6 Interrupt '"source":"user","reason":"stop"' "interrupt after a denial"

# MCP の入力要求
begin q7
step q7 Elicitation '"mcp_server_name":"srv"' "?" "elicitation"
step q7 ElicitationResult '"mcp_server_name":"other","action":"accept"' "?" "result of another server"
step q7 ElicitationResult '"mcp_server_name":"srv","action":"cancel"' "●" "elicitation result"

# 通知だけが来る許可確認。ほかの待ちがあるときは増やさない
step q7 Notification '"notification_type":"permission_prompt"' "?" "permission notification"
step q7 PostToolUse "$CAT" "●" "tool after the notification"
step q7 PermissionRequest "$LS" "?" "wait before its notification"
silent q7 Notification '"notification_type":"permission_prompt"' "notification of a known wait"
step q7 PostToolUse "$LS" "●" "known wait ends"
for kind in idle_prompt elicitation_dialog agent_needs_input; do
  silent q7 Notification "\"notification_type\":\"$kind\"" "notification $kind"
done
silent q7 Notification '' "notification without a type"

# 裏のタスクが無い Stop と新しいセッションは待ちをすべて消す。期限切れの待ちは無視する
begin q8
step q8 PermissionRequest "$LS,\"agent_id\":\"A\"" "?" "leftover wait"
step q8 Stop "$REPORTS,\"background_tasks\":[]" "✓" "Stop clears all waits"
[[ "$(waits_of q8)" == "0" ]] || fail "Stop left waits"
step q8 PermissionRequest "$LS" "?" "wait to expire"
state_q8="$TMPDIR/pistack-hook-title-claude-q8"
node -e '
  const fs = require("fs");
  const st = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  st.waits[0].expires = Date.now() - 1000;
  fs.writeFileSync(process.argv[1], JSON.stringify(st));
' "$state_q8"
step q8 PreToolUse "$CAT" "●" "expired wait ignored"
step q8 PermissionRequest "$LS" "?" "wait before a compact"
step q8 SessionStart '"source":"compact"' "?" "compact keeps the wait"
step q8 SessionStart '"source":"clear"' "✓" "clear drops the wait"

# 新しい欄が無い旧版の状態と、型の合わない値
state_q9="$TMPDIR/pistack-hook-title-claude-q9"
printf '%s' '{"active":"ichy-fix","running":false,"model":"m","effort":"","overlays":[]}' >"$state_q9"
reset_out
run_hook "$(claude q9 PreToolUse "$CAT")"
expect_out "$(title "● CC - proj · ichy-fix anthropic/m")" "old state file"
printf '%s' '{"active":"ichy-fix","running":true,"asked":"yes","waits":[null,1,{"kind":"tool"},{"agent":"","kind":"bad","name":"","input":"","expires":9e15}]}' >"$state_q9"
step q9 SubagentStop '' "●" "malformed waits ignored"
printf '%s' '{"active":"ichy-fix","running":false,"asked":"yes","waits":"x"}' >"$state_q9"
step q9 SubagentStop '' "✓" "malformed asked ignored"

# Cursor は応答と stop の順序が決まらない。どちらが先でも同じ結果にする
cstep() { # <event> <extra> <mark> <label>
  reset_out
  run_hook "$(cursor "$1" "$2")"
  expect_out "$(title "$3 CC - proj · ichy-review cursor/gpt-5")" "$4"
}
CASK='"text":"どちらにしますか。"'
CREPORT='"text":"実装しました。"'
cstep beforeSubmitPrompt '"prompt":"/ichy-review"' "●" "cursor prompt before a question"
cstep afterAgentResponse "$CASK" "●" "cursor question while running"
cstep stop '"status":"completed"' "?" "cursor response then stop"
cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor answer"
cstep stop '"status":"completed"' "✓" "cursor stop first"
cstep afterAgentResponse "$CASK" "?" "cursor response after stop"
cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor second answer"
cstep afterAgentResponse "$CREPORT" "●" "cursor report while running"
cstep stop '"status":"completed"' "✓" "cursor report then stop"
cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor third prompt"
cstep stop '"status":"completed"' "✓" "cursor stop before a report"
cstep afterAgentResponse "$CREPORT" "✓" "cursor report after stop"
for status in aborted error; do
  cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor prompt before $status"
  cstep afterAgentResponse "$CASK" "●" "cursor question before $status"
  cstep stop "\"status\":\"$status\"" "✓" "cursor $status is not a question"
done

# --- 自律走行（▶）---------------------------------------------------------

child_start() { # <session> <mark> <label> : 裏のサブエージェント A を起動する
  reset_out
  run_hook "$(claude "$1" PreToolUse '"tool_name":"Agent","tool_use_id":"A1","tool_input":{"subagent_type":"ichy-execute","model":"sonnet"}')"
  expect_out "$(title "$2 CC - proj · ichy-execute sonnet")" "$3"
  run_hook "$(claude "$1" PostToolUse '"tool_name":"Agent","tool_use_id":"A1","tool_input":{"subagent_type":"ichy-execute"},"tool_response":{"isAsync":true,"agentId":"A"}')"
}
child_stop='"agent_id":"A","agent_type":"ichy-execute"'
NOTIFIED='"prompt":"<task-notification>\n<task-id>A</task-id>\n</task-notification>"'
HANDBACK='"prompt":"<agent-message from=\"A\">\nreport\n</agent-message>"'
HANDBACK_PREFIXED='"prompt":"Another Claude session sent a message:\n<agent-message from=\"A\">\nreport"'

# サブエージェントの起動から始まり、サブエージェントとサブエージェントの間も続く。記号は U+25B6 と空白1つ
begin a1
step a1 PreToolUse '"tool_name":"Agent","tool_use_id":"E","tool_input":{"subagent_type":"Explore"}' "●" "a non-pistack child is not autonomous"
child_start a1 "▶" "a pistack child starts the autonomous run"
[[ "$(title $'\xe2\x96\xb6 x')" == "$(title "▶ x")" ]] || fail "the autonomous mark must be U+25B6"
step a1 SubagentStop "$child_stop" "▶" "autonomous after the child"
step a1 PreToolUse "$CAT" "▶" "autonomous between children"
step a1 PermissionRequest "$LS" "?" "a permission wins between children"
step a1 PostToolUse "$LS" "▶" "autonomous after the permission"
step a1 SessionStart '"source":"compact"' "▶" "compact keeps the autonomous run"
step a1 Stop "$REPORTS" "✓" "the autonomous run finishes"
step a1 UserPromptSubmit '"prompt":"next"' "●" "the next input starts over"
child_start a1 "▶" "the next child is autonomous again"
step a1 SubagentStop "$child_stop" "▶" "autonomous before a question"
step a1 Stop "$ASKS" "?" "the autonomous run ends with a question"
step a1 UserPromptSubmit '"prompt":"1"' "●" "the answer starts over"

# 裏のサブエージェントが残る Stop と、自動の再開では続く
for resume in "$NOTIFIED" "$HANDBACK" "$HANDBACK_PREFIXED"; do
  begin a2
  child_start a2 "▶" "child before a Stop"
  reset_out
  run_hook "$(claude a2 Stop "$ASKS,$BG")"
  expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "Stop with a child left stays autonomous"
  step a2 SubagentStop "$child_stop" "▶" "the child ends before the resume"
  step a2 UserPromptSubmit "$resume" "▶" "automatic resume stays autonomous: $resume"
  step a2 Stop "$REPORTS,\"background_tasks\":[]" "✓" "the resumed turn finishes"
  step a2 UserPromptSubmit "$resume" "●" "a late notification does not start an autonomous run"
done

# 裏のサブエージェントが動いている間のユーザの入力では続き、サブエージェントが無ければ ● に戻る
begin a3
child_start a3 "▶" "child before an input"
reset_out
run_hook "$(claude a3 UserPromptSubmit '"prompt":"進み具合は？"')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "an input while the child runs"
step a3 SubagentStop "$child_stop" "▶" "the child ends after the input"
step a3 Stop "$REPORTS,$SHELL_BG" "▶" "a report with a shell left stays autonomous"
step a3 UserPromptSubmit "$NOTIFIED" "▶" "the shell notification stays autonomous"
step a3 Stop "$REPORTS,$SHELL_BG" "▶" "another report with a shell left"
step a3 UserPromptSubmit '"prompt":"説明して <task-notification>"' "●" "an input with only a shell left starts over"

# 裏のサブエージェントの実行中に圧縮が入っても、サブエージェントの表示と自律走行を続ける。同期のサブエージェントの残りは消す
begin a6
child_start a6 "▶" "child before a compact"
reset_out
run_hook "$(claude a6 SessionStart '"source":"compact"')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "compact keeps the background child"
reset_out
run_hook "$(claude a6 UserPromptSubmit '"prompt":"進み具合は？"')"
expect_out "$(title "▶ CC - proj · ichy-execute sonnet")" "an input after a compact while the child runs"
step a6 SubagentStop "$child_stop" "▶" "the child ends after a compact"
step a6 UserPromptSubmit "$NOTIFIED" "▶" "the resume after a compact"
step a6 Stop "$REPORTS,\"background_tasks\":[]" "✓" "the run with a compact finishes"
run_hook "$(claude a6 PreToolUse '"tool_name":"Agent","tool_use_id":"S1","tool_input":{"subagent_type":"ichy-execute","model":"sonnet"}')"
step a6 SessionStart '"source":"compact"' "▶" "compact drops a synchronous child"
child_start a6 "▶" "child before a clear"
step a6 SessionStart '"source":"clear"' "✓" "clear drops the background child"

# シェルだけが残る質問で終わる
begin a4
child_start a4 "▶" "child before a question"
step a4 SubagentStop "$child_stop" "▶" "child done before a question"
step a4 Stop "$ASKS,$SHELL_BG" "?" "a question with only a shell left ends the autonomous run"
step a4 UserPromptSubmit "$NOTIFIED" "●" "the shell notification after a question"

# 中断と拒否で終わる。残った裏のサブエージェントの表示は ●
begin a5
child_start a5 "▶" "child before an interrupt"
step a5 SubagentStop "$child_stop" "▶" "child done before an interrupt"
step a5 Interrupt '"source":"user","reason":"stop"' "✓" "an interrupt ends the autonomous run"
silent a5 Interrupt '"source":"user","reason":"stop"' "a second interrupt"
step a5 UserPromptSubmit '"prompt":"next"' "●" "the input after an interrupt"
child_start a5 "▶" "child left by an interrupt"
reset_out
run_hook "$(claude a5 Interrupt '"source":"user","reason":"stop"')"
expect_out "$(title "● CC - proj · ichy-execute sonnet")" "a child left after an interrupt is not autonomous"
step a5 SubagentStop "$child_stop" "✓" "the left child ends"
step a5 UserPromptSubmit "$HANDBACK" "●" "its report does not resume the autonomous run"
child_start a5 "▶" "child before a denial"
step a5 SubagentStop "$child_stop" "▶" "child done before a denial"
step a5 PermissionRequest "$LS" "?" "wait before a denial"
step a5 Interrupt '"source":"user","reason":"permission_denied"' "✓" "a denial ends the autonomous run"
step a5 PreToolUse "$CAT" "●" "tools after a denial"

# API エラーで終わったターンは ?。エラー文は質問の判定に使わない
API_ERROR='"error":"server_error","last_assistant_message":"API Error: 500 Internal server error"'
begin f1
step f1 StopFailure "$API_ERROR" "?" "an API error while running"
step f1 UserPromptSubmit '"prompt":"retry"' "●" "the input after an API error"
child_start f1 "▶" "child before an API error"
step f1 SubagentStop "$child_stop" "▶" "child done before an API error"
step f1 StopFailure "$API_ERROR" "?" "an API error ends the autonomous run"
step f1 UserPromptSubmit '"prompt":"retry"' "●" "the input after an autonomous API error"
step f1 PermissionRequest "$LS" "?" "wait before an API error"
step f1 StopFailure "$API_ERROR" "?" "an API error during a wait"
[[ "$(waits_of f1)" == "0" ]] || fail "an API error left a wait of the parent"
step f1 UserPromptSubmit '"prompt":"retry"' "●" "the input after a wait and an API error"
run_hook "$(claude f1 PreToolUse '"tool_name":"Agent","tool_use_id":"S1","tool_input":{"subagent_type":"ichy-execute","model":"sonnet"}')"
step f1 StopFailure "$API_ERROR" "?" "an API error drops a synchronous child"

# サブエージェント由来の StopFailure は親のターンを終わらせない
begin f2
child_start f2 "▶" "child before its API error"
silent f2 StopFailure "$API_ERROR,\"agent_id\":\"a1\",\"agent_type\":\"ichy-execute\"" "an API error inside a subagent"

# 裏のサブエージェントが残る間は既存の優先順
reset_out
run_hook "$(claude f2 StopFailure "$API_ERROR")"
expect_out "$(title "● CC - proj · ichy-execute sonnet")" "a child left after an API error is not autonomous"
step f2 SubagentStop "$child_stop" "?" "the child left by an API error ends"

# 親のターンが終わったあとのサブエージェントのツールと許可確認は、親の終わり方を消さない
child_tool="$LS,\"agent_id\":\"A\""
child_overlay() { # <session> <event> <extra> <mark> <label>
  reset_out
  run_hook "$(claude "$1" "$2" "$3")"
  expect_out "$(title "$4 CC - proj · ichy-execute sonnet")" "$5"
}
begin f4
child_start f4 "▶" "child before an API error and its tools"
child_overlay f4 StopFailure "$API_ERROR" "●" "the parent fails while the child runs"
child_overlay f4 PreToolUse "$child_tool" "●" "a child tool starts after an API error"
child_overlay f4 PostToolUse "$child_tool" "●" "a child tool finishes after an API error"
step f4 SubagentStop "$child_stop" "?" "child tools keep the API error"

begin f5
child_start f5 "▶" "child before an API error and a permission prompt"
child_overlay f5 StopFailure "$API_ERROR" "●" "the parent fails before the child asks"
child_overlay f5 PermissionRequest "$child_tool" "?" "the child asks after an API error"
child_overlay f5 PostToolUse "$child_tool" "●" "the child is allowed after an API error"
step f5 SubagentStop "$child_stop" "?" "a child permission keeps the API error"

begin f6
child_start f6 "▶" "child before an interrupt and its tools"
child_overlay f6 Interrupt '"source":"user","reason":"stop"' "●" "the parent is interrupted while the child runs"
child_overlay f6 PreToolUse "$child_tool" "●" "a child tool starts after an interrupt"
child_overlay f6 PostToolUse "$child_tool" "●" "a child tool finishes after an interrupt"
step f6 SubagentStop "$child_stop" "✓" "child tools keep the interrupt"

# agent_id の無い通知と MCP の入力要求は、裏のサブエージェントの分でも親の終わり方を消さない
NOTICE='"notification_type":"permission_prompt"'
for end in StopFailure:"?" Interrupt:"✓"; do
  event="${end%%:*}"
  mark="${end#*:}"
  extra="$API_ERROR"
  [[ "$event" == StopFailure ]] || extra='"source":"user","reason":"stop"'

  begin f7
  child_start f7 "▶" "child before $event and a notification"
  child_overlay f7 "$event" "$extra" "●" "the parent ends by $event before the notification"
  child_overlay f7 Notification "$NOTICE" "?" "a child notification after $event"
  child_overlay f7 PostToolUse "$child_tool" "●" "the child is allowed after the notification"
  step f7 SubagentStop "$child_stop" "$mark" "a notification keeps $event"

  begin f8
  child_start f8 "▶" "child before $event and an elicitation"
  child_overlay f8 "$event" "$extra" "●" "the parent ends by $event before the elicitation"
  child_overlay f8 Elicitation '"mcp_server_name":"srv"' "?" "an elicitation after $event"
  child_overlay f8 ElicitationResult '"mcp_server_name":"srv","action":"accept"' "●" "the elicitation is answered"
  step f8 SubagentStop "$child_stop" "$mark" "an elicitation keeps $event"
done

# agent_id のある入力の送信も、親の終わり方を消さない
begin f9
child_start f9 "▶" "child before an API error and its input"
child_overlay f9 StopFailure "$API_ERROR" "●" "the parent fails before the child input"
child_overlay f9 UserPromptSubmit '"agent_id":"A","prompt":"x"' "●" "a child input after an API error"
step f9 SubagentStop "$child_stop" "?" "a child input keeps the API error"

# 親の実行中の通知は ? になり、そのあと実行中の記号に戻る
begin f10
child_start f10 "▶" "child before a notification of the running parent"
step f10 SubagentStop "$child_stop" "▶" "child done before the notification"
step f10 Notification "$NOTICE" "?" "a notification during an autonomous run"
step f10 PostToolUse "$CAT" "▶" "autonomous after the notification"

begin f3
child_start f3 "▶" "child before a permission prompt and an API error"
run_hook "$(claude f3 PermissionRequest "$LS,\"agent_id\":\"a1\"")"
reset_out
run_hook "$(claude f3 StopFailure "$API_ERROR")"
expect_out "$(title "? CC - proj · ichy-execute sonnet")" "a waiting background child stays ? after an API error"
[[ "$(waits_of f3)" == "1" ]] || fail "an API error dropped the wait of a background child"

# clear で終わる。真偽値でない値は自律走行としない
begin a6
child_start a6 "▶" "child before a clear"
step a6 SessionStart '"source":"clear"' "✓" "clear ends the autonomous run"
step a6 PreToolUse "$CAT" "●" "tools after a clear"
printf '%s' '{"active":"ichy-fix","running":true,"autonomous":"yes"}' >"$TMPDIR/pistack-hook-title-claude-a7"
step a7 PreToolUse "$CAT" "●" "malformed autonomous ignored"

# Cursor の stop は、どの終わり方でも自律走行を終える
for status in completed aborted error; do
  cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor prompt before a child ($status)"
  run_hook "$(cursor preToolUse '"tool_name":"Task","tool_use_id":"k2","tool_input":{"subagent_type":"ichy-fix"}')"
  cstep postToolUse '"tool_name":"Task","tool_use_id":"k2","tool_input":{"subagent_type":"ichy-fix"}' "▶" "cursor between children ($status)"
  cstep stop "\"status\":\"$status\"" "✓" "cursor $status ends the autonomous run"
done
cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor input after an autonomous run"

# --- 自分でやるステップの開始の合図 -----------------------------------------
# 合図のスクリプトの実行そのものだけで始まる。終わり方はサブエージェントの起動で始まったときと同じ
SELF="$ROOT/skills/ichy-mode/scripts/self-step-start.sh"
shell_cmd() { # <tool> <command> : tool_name と tool_input の欄を JSON で組む
  node -e 'const [t,c]=process.argv.slice(1);process.stdout.write(JSON.stringify({tool_name:t,tool_input:{command:c}}).slice(1,-1))' "$1" "$2"
}
SIGNAL="$(shell_cmd Bash "bash $SELF")"
begin b1
step b1 PreToolUse "$CAT" "●" "a command before the signal"
step b1 PreToolUse "$SIGNAL" "▶" "the signal starts the autonomous run"
step b1 PostToolUse "$SIGNAL" "▶" "autonomous after the signal"
step b1 PreToolUse "$SIGNAL" "▶" "the signal is idempotent"
step b1 PreToolUse "$CAT" "▶" "autonomous during the step"
step b1 PermissionRequest "$LS" "?" "a permission prompt during the step"
step b1 PostToolUse "$LS" "▶" "autonomous after the permission during the step"
step b1 Stop "$REPORTS" "✓" "the step finishes"
step b1 UserPromptSubmit '"prompt":"next"' "●" "the input after the step"
step b1 PreToolUse "$SIGNAL" "▶" "the signal before a question"
step b1 Stop "$ASKS" "?" "the step ends with a question"
step b1 UserPromptSubmit '"prompt":"1"' "●" "the answer after the step"
step b1 PreToolUse "$SIGNAL" "▶" "the signal before an interrupt"
step b1 Interrupt '"source":"user","reason":"stop"' "✓" "an interrupt ends the step"
step b1 UserPromptSubmit '"prompt":"next"' "●" "the input after the interrupted step"
step b1 PreToolUse "$SIGNAL" "▶" "the signal before an API error"
step b1 StopFailure "$API_ERROR" "?" "an API error ends the step"

# 実行の書き方の違いと、リンク経由のパス
ln -s "$ROOT/skills/ichy-mode" "$tmp/linked skill"
for command in "$SELF" "  bash  $SELF"$'\n' "bash \"$SELF\"" "bash '$SELF'" "/bin/bash $SELF" "/usr/bin/bash $SELF" \
  "bash \"$tmp/linked skill/scripts/self-step-start.sh\""; do
  begin b2
  step b2 PreToolUse "$(shell_cmd Bash "$command")" "▶" "signal form: $command"
done

# 実行ではないコマンド、連結、引数付き、同名の別のファイルでは始まらない
mkdir -p "$tmp/other/ichy-mode/scripts"
cp "$SELF" "$tmp/other/ichy-mode/scripts/self-step-start.sh"
begin b3
for command in "cat $SELF" "grep -n x $SELF" "sed -i s/a/b/ $SELF" "echo bash $SELF" "echo 'bash $SELF'" "bash -n $SELF" \
  "bash $SELF --help" "bash $SELF && ls" "ls; bash $SELF" "bash $SELF | cat" "bash $SELF > x" "bash $SELF &" \
  "ls"$'\n'"bash $SELF" "bash"$'\n'"$SELF" "# bash $SELF" "bash \"\$($SELF)\"" "$(dirname "$SELF")" \
  "bash $tmp/other/ichy-mode/scripts/self-step-start.sh" "bash ${SELF%/*}/dispatch.sh" "bash self-step-start.sh" ""; do
  step b3 PreToolUse "$(shell_cmd Bash "$command")" "●" "not a signal: $command"
done
step b3 PreToolUse '"tool_name":"Bash","tool_input":{"command":["bash"]}' "●" "a command that is not a string"
step b3 PreToolUse "$(shell_cmd Write "bash $SELF")" "●" "another tool with the same text"
step b3 PostToolUse "$SIGNAL" "●" "PostToolUse alone does not start it"
step b3 PreToolUse "$SIGNAL,\"agent_id\":\"A\"" "●" "the signal inside a subagent"

# Cursor のシェルのツール名は Shell
for status in completed aborted error; do
  cstep beforeSubmitPrompt '"prompt":"1"' "●" "cursor prompt before the signal ($status)"
  cstep preToolUse "$(shell_cmd Shell "cat $SELF")" "●" "cursor reads the script ($status)"
  cstep preToolUse "$(shell_cmd Shell "bash $SELF")" "▶" "cursor signal ($status)"
  cstep stop "\"status\":\"$status\"" "✓" "cursor $status ends the step"
done

# pi がホストのときは、追加したイベントでも何もしない
for event in PermissionRequest PostToolBatch Notification Elicitation ElicitationResult Interrupt StopFailure afterAgentResponse; do
  reset_out
  PI_CODING_AGENT=true run_hook "$(claude q10 "$event" "$LS,\"notification_type\":\"permission_prompt\"")"
  expect_out "" "$event under pi"
done
for state_pi in "$TMPDIR"/pistack-hook-title-*-q10; do
  [[ ! -e "$state_pi" ]] || fail "a state file was written under pi: $state_pi"
done

# スキルがまだ出ていないセッションでは書かない
reset_out
run_hook "$(claude q11 PermissionRequest "$LS")"
run_hook "$(claude q11 Stop "$ASKS")"
expect_out "" "no skill, no question mark"

# リポジトリ外にコピーされた hook は何もしない
cp "$HOOK" "$tmp/copied.mjs"
reset_out
printf '%s' "$(claude s10 UserPromptSubmit '"prompt":"/ichy-fix"')" | node "$tmp/copied.mjs" >/dev/null
expect_out "" "copied hook does nothing"

# pi がホストのときは何もしない（pi の provider が起動する子のエージェント実行環境でも hooks は走る）。
# タイトルも CSI 22 t / 23 t も書かず、状態ファイルも作らない。
for marker in PI_CODING_AGENT AI_AGENT; do
  reset_out
  state_pi="$TMPDIR/pistack-hook-title-claude-spi-$marker"
  rm -f "$state_pi"
  if [[ "$marker" == "PI_CODING_AGENT" ]]; then value="true"; else value="pi"; fi
  printf '%s' "$(claude "spi-$marker" SessionStart '"source":"startup","model":"claude-opus-4-5"')" |
    env "$marker=$value" node "$HOOK" >/dev/null || fail "hook with $marker exited non-zero"
  printf '%s' "$(claude "spi-$marker" UserPromptSubmit '"prompt":"/skill-ichy-review x"')" |
    env "$marker=$value" node "$HOOK" >/dev/null || fail "hook with $marker exited non-zero"
  expect_out "" "$marker makes the hook do nothing"
  [[ ! -e "$state_pi" ]] || fail "$marker: hook wrote a state file"
done

# 目印が「それらしくない値」なら通常どおり書く（pi 以外のホストを取り逃がさない）
reset_out
printf '%s' "$(claude spi-other UserPromptSubmit '"prompt":"/skill-ichy-review x"')" |
  env PI_CODING_AGENT=0 AI_AGENT=claude node "$HOOK" >/dev/null || fail "hook with non-pi markers exited non-zero"
expect_out "$(title "● CC - proj · ichy-review")" "non-pi markers keep the title"

# --- セッションの slug ---
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
LS_TOOL='"tool_name":"Bash","tool_input":{"command":"ls"}'
OPUS='anthropic/claude-opus-4-5 high'

slug_step() { # <session> <event> <extra json fields> <expected title> <label>
  reset_out
  run_hook "$(claude "$1" "$2" "$3")"
  expect_out "$(title "$4")" "slug: $5"
}
slug_mode() { # <session> : ichy-mode を実行中にする
  run_hook "$(claude "$1" SessionStart '"source":"startup","model":"claude-opus-4-5","effort":{"level":"high"}')"
  run_hook "$(claude "$1" UserPromptSubmit '"prompt":"/ichy-mode 実装して"')"
}
claim_in() { # <dir> <session> <args...>
  ( cd "$1" && shift && id="$1" && shift && CLAUDE_CODE_SESSION_ID="$id" bash "$SC" "$@" >/dev/null 2>&1 )
}

# 取得の前は今の形式、取得のあとは slug。コマンドの書き方に左右されない
slug_mode t1
slug_step t1 PostToolUse "$LS_TOOL" "● CC - proj · ichy-mode $OPUS" "before the claim"
( cd "$DIR" && CLAUDE_CODE_SESSION_ID=t1 bash -c \
  'T="Login review"; true && bash "$0" acquire --title "$T" && true' "$SC" >/dev/null ) || fail "slug: acquire"
slug_step t1 PostToolUse "$LS_TOOL" "● login-review · ichy-mode $OPUS" "after the claim"
AGENT_REVIEW='"tool_name":"Agent","tool_use_id":"g1","tool_input":{"subagent_type":"ichy-review","model":"opus"}'
slug_step t1 PreToolUse "$AGENT_REVIEW" "▶ login-review · ichy-review opus" "child"
slug_step t1 PostToolUse "$AGENT_REVIEW" "▶ login-review · ichy-mode $OPUS" "after the child"

# 同じディレクトリの別セッションは、自分の slug だけを出す
slug_mode t2
slug_mode t3
claim_in "$DIR" t2 acquire --slug beta || fail "slug: acquire beta"
[[ -z "$(sed -n 's/^owner=//p' "$DIR/.pistack/claims/beta.claim")" ]] || fail "slug: the claim owner should be empty"
slug_step t2 PostToolUse "$LS_TOOL" "● beta · ichy-mode $OPUS" "another session"
slug_step t1 PostToolUse "$LS_TOOL" "▶ login-review · ichy-mode $OPUS" "the first session keeps its slug"
slug_step t3 PostToolUse "$LS_TOOL" "● CC - proj · ichy-mode $OPUS" "a session without a claim"

# 解放と完了のあとも残し、別の slug の取得で替える。busy では替えない
claim_in "$DIR" t1 release --slug login-review || fail "slug: release"
slug_step t1 Stop '' "✓ login-review · ichy-mode $OPUS" "Stop after the release"
slug_step t1 SessionStart '"source":"compact"' "✓ login-review · ichy-mode $OPUS" "compaction"
claim_in "$DIR" t1 acquire --slug gamma || fail "slug: acquire gamma"
slug_step t1 UserPromptSubmit '"prompt":"1"' "● gamma · ichy-mode $OPUS" "the next claim"
printf 'host=%s\nowner=other\npid=%s\nstarted_at=%s\nheartbeat_at=%s\nchild_running=0\n' \
  "$(sed -n 's/^host=//p' "$DIR/.pistack/claims/gamma.claim")" "$$" "$(date +%s)" "$(date +%s)" \
  >"$DIR/.pistack/claims/held.claim"
if claim_in "$DIR" t1 acquire --slug held; then fail "slug: a held claim should be busy"; fi
slug_step t1 PostToolUse "$LS_TOOL" "● gamma · ichy-mode $OPUS" "a busy claim"
( cd "$DIR" && CURSOR_SESSION_ID=c-two bash "$SC" acquire --slug one >/dev/null &&
  CURSOR_SESSION_ID=c-two bash "$SC" acquire --slug two >/dev/null &&
  CURSOR_SESSION_ID=c-two bash "$SC" heartbeat --slug one --child-running 0 ) || fail "slug: two claims"

# Cursor
cursor_slug() { # <event> <extra json fields>
  printf '{"conversation_id":"c-two","cwd":"%s","hook_event_name":"%s","model":"gpt-5",%s}' "$DIR" "$1" "$2"
}
reset_out
run_hook "$(cursor_slug beforeSubmitPrompt '"prompt":"/ichy-review"')"
expect_out "$(title "● one · ichy-review cursor/gpt-5")" "slug: Cursor shows the last heartbeat of two claims"

# slug ファイルを直接置く
TITLES="$DIR/.pistack/tmp/titles"
put_slug() { printf '%b' "$2" >"$TITLES/claude-$1"; } # <session> <content>

# サブエージェントの中の hook は読まない
slug_mode t4
put_slug t4 'early\n'
slug_step t4 PreToolUse "$LS_TOOL,\"agent_id\":\"A\"" "● CC - proj · ichy-mode $OPUS" "subagent before the parent reads"
slug_step t4 PreToolUse "$LS_TOOL" "● early · ichy-mode $OPUS" "parent"
put_slug t4 'late\n'
for event in PreToolUse PostToolUse SubagentStop; do
  slug_step t4 "$event" "$LS_TOOL,\"agent_id\":\"A\",\"agent_type\":\"ichy-review\"" "● early · ichy-mode $OPUS" "subagent $event"
  grep -qF '"slug":"early"' "$TMPDIR/pistack-hook-title-claude-t4" || fail "slug: $event changed the state"
done
slug_step t4 PreToolUse "$LS_TOOL" "● late · ichy-mode $OPUS" "parent after the subagent"

# 使えない値では今の slug を保つ
for bad in '' '\n' 'a b\n' 'a\tb\n' 'a/b\n' 'a\\\\b\n' '.\n' '..\n' '\033\007\n'; do
  put_slug t4 "$bad"
  slug_step t4 PreToolUse "$LS_TOOL" "● late · ichy-mode $OPUS" "bad value $(printf '%q' "$bad")"
done
put_slug t4 'cl\033ea\007n\177\nsecond\n'
slug_step t4 PreToolUse "$LS_TOOL" "● clean · ichy-mode $OPUS" "control characters"
printf 'linked\n' >"$tmp/linked"
rm -f "$TITLES/claude-t4"
ln -s "$tmp/linked" "$TITLES/claude-t4"
slug_step t4 PreToolUse "$LS_TOOL" "● clean · ichy-mode $OPUS" "symlink"
rm -f "$TITLES/claude-t4"
mkdir "$TITLES/claude-t4"
slug_step t4 PreToolUse "$LS_TOOL" "● clean · ichy-mode $OPUS" "not a regular file"
rmdir "$TITLES/claude-t4"
# 所有者だけを変える（chown には root が要るので uid 比較の入力を差し替える）
put_slug t4 'foreign\n'
cat >"$tmp/uid.mjs" <<'JS'
import fs from "node:fs";
const lstat = fs.lstatSync;
fs.lstatSync = (file, ...rest) => {
  const stat = lstat(file, ...rest);
  if (String(file).includes("/titles/")) stat.uid += 1;
  return stat;
};
JS
reset_out
printf '%s' "$(claude t4 PreToolUse "$LS_TOOL")" | node --import "$tmp/uid.mjs" "$HOOK" || fail "slug: uid hook"
expect_out "$(title "● clean · ichy-mode $OPUS")" "slug: a file owned by another uid"

# 下位のディレクトリと CLAUDE_PROJECT_DIR から見つける。どちらにも無ければ記録済みの slug を保つ
slug_mode t5
put_slug t5 'deep\n'
mkdir -p "$DIR/a/b" "$tmp/outside"
at_dir() { # <cwd>
  printf '{"session_id":"t5","cwd":"%s","hook_event_name":"PreToolUse",%s}' "$1" "$LS_TOOL"
}
reset_out
run_hook "$(at_dir "$tmp/outside")"
expect_out "$(title "● CC - outside · ichy-mode $OPUS")" "slug: outside without a record"
reset_out
CLAUDE_PROJECT_DIR="$DIR" run_hook "$(at_dir "$tmp/outside")"
expect_out "$(title "● deep · ichy-mode $OPUS")" "slug: CLAUDE_PROJECT_DIR"
put_slug t5 'deeper\n'
reset_out
run_hook "$(at_dir "$DIR/a/b")"
expect_out "$(title "● deeper · ichy-mode $OPUS")" "slug: a directory below"
reset_out
run_hook "$(at_dir "$tmp/outside")"
expect_out "$(title "● deeper · ichy-mode $OPUS")" "slug: the recorded slug stays"

# 2つのディレクトリで claim を取ったら、作業ディレクトリに関係なく最後に取得か heartbeat した slug を出す
in_dir() { # <cwd> <expected title> <label>
  reset_out
  run_hook "$(printf '{"session_id":"t8","cwd":"%s","hook_event_name":"PostToolUse",%s}' "$1" "$LS_TOOL")"
  expect_out "$(title "$2")" "slug: $3"
}
mkdir -p "$DIR/sub" "$tmp/other"
slug_mode t8
claim_in "$DIR" t8 acquire --slug first || fail "slug: acquire first"
in_dir "$DIR" "● first · ichy-mode $OPUS" "the first directory"
claim_in "$tmp/other" t8 acquire --slug second || fail "slug: acquire second"
in_dir "$tmp/other" "● second · ichy-mode $OPUS" "the second directory"
in_dir "$DIR" "● second · ichy-mode $OPUS" "back in the first directory"
claim_in "$DIR" t8 heartbeat --slug first --child-running 0 || fail "slug: heartbeat first"
in_dir "$DIR" "● first · ichy-mode $OPUS" "a heartbeat in the first directory"
claim_in "$DIR/sub" t8 acquire --slug nested || fail "slug: acquire nested"
claim_in "$DIR" t8 heartbeat --slug first --child-running 0 || fail "slug: heartbeat above"
in_dir "$DIR/sub" "● first · ichy-mode $OPUS" "a newer file above an older one"

# スキルがまだ出ていないセッションでは書かない
put_slug t6 'quiet\n'
reset_out
run_hook "$(claude t6 PreToolUse "$LS_TOOL")"
expect_out "" "slug: no skill"

# slug の欄が無い旧い状態ファイル
printf '{"active":"ichy-fix","running":true,"model":"","effort":"","overlays":[]}' >"$TMPDIR/pistack-hook-title-claude-t7"
slug_step t7 PreToolUse "$LS_TOOL" "● CC - proj · ichy-fix" "a state file without the field"

# SessionEnd は自分のファイルだけを消す
put_slug t4 'mine\n'
run_hook "$(claude t4 SessionEnd '"reason":"clear"')"
[[ ! -e "$TITLES/claude-t4" ]] || fail "slug: SessionEnd left its file"
[[ -f "$TITLES/claude-t5" && -f "$TITLES/claude-t1" && -f "$TITLES/cursor-c-two" ]] ||
  fail "slug: SessionEnd removed the file of another session"
run_hook '{"conversation_id":"c-two","cwd":"'"$DIR"'","hook_event_name":"sessionEnd"}'
[[ ! -e "$TITLES/cursor-c-two" ]] || fail "slug: Cursor sessionEnd left its file"

# --- 強制終了で残った段の記録 ---
reset_out
tty_id="$(node -e 'const s=require("fs").statSync(process.argv[1]);process.stdout.write(`${s.dev}-${s.ino}`)' "$OUT")"
PUSH="${ESC}[22t"
POP="${ESC}[23t"
( exit 0 ) & dead=$!
wait "$dead"
( exit 0 ) & dead2=$!
wait "$dead2"
# stack_dir <name> : 記録を分けるための空の TMPDIR
stack_dir() { export TMPDIR="$tmp/stack-$1"; mkdir -p "$TMPDIR"; reset_out; }
record() { printf '%s' "$TMPDIR/pistack-title-stack-${2:-$tty_id}-$1"; } # <pid> [dev-ino]
records() { find "$TMPDIR" -name 'pistack-title-stack-*' | wc -l | tr -d ' '; }
start() { run_hook "$(claude "$1" SessionStart '"source":"startup"')"; }
end() { run_hook "$(claude "$1" SessionEnd '"reason":"other"')"; }

# AC-004: 正常終了は記録を残さない。記録は 0600
stack_dir normal
start n1
[[ "$(records)" == 1 ]] || fail "AC-004: no record after SessionStart"
[[ "$(find "$TMPDIR" -name 'pistack-title-stack-*' -perm 600 | wc -l | tr -d ' ')" == 1 ]] || fail "NFR-003: record mode"
end n1
[[ "$(records)" == 0 ]] || fail "AC-004: a record is left after SessionEnd"
reset_out
start n2
expect_out "$PUSH" "AC-004: start after a normal end"

# AC-006: 別の端末の記録
stack_dir other
printf '1\n' >"$(record "$dead" 1-1)"
start o1
expect_out "$PUSH" "AC-006: another terminal"
[[ -f "$(record "$dead" 1-1)" ]] || fail "AC-006: record removed"

# AC-007: 死んだ記録が2つ
stack_dir two
printf '1\n' >"$(record "$dead")"
printf '\n' >"$(record "$dead2")"
start t21
expect_out "$POP$POP$PUSH" "AC-007: two dead records"
[[ ! -e "$(record "$dead")" && ! -e "$(record "$dead2")" ]] || fail "AC-007: dead records left"

# AC-008: PID の再利用は起動時刻で見分ける
stack_dir reuse
sleep 60 &
live=$!
printf '1\n' >"$(record "$live")"
start r1
expect_out "$POP$PUSH" "AC-008: reused pid"
# 起動時刻が空なら PID だけで決める
reset_out
printf '\n' >"$(record "$live")"
start r2
expect_out "$PUSH" "AC-005: a live owner without a start time"
[[ -f "$(record "$live")" ]] || fail "AC-005: live record removed"
kill "$live" 2>/dev/null || true
wait "$live" 2>/dev/null || true

# AC-009: /clear をはさんでも記録は残らない
stack_dir clear
start c1
run_hook "$(claude c1 SessionEnd '"reason":"clear"')"
[[ "$(records)" == 1 ]] || fail "AC-009: SessionEnd(clear) removed the record"
run_hook "$(claude c2 SessionStart '"source":"clear"')"
run_hook "$(claude c2 SessionEnd '"reason":"prompt_input_exit"')"
expect_out "$PUSH$POP" "AC-009: output"
[[ "$(records)" == 0 ]] || fail "AC-009: record left"

# AC-010: 記録を置けなくても今までどおり書く
export TMPDIR="$tmp/no/such/tmp"
reset_out
start w1
expect_out "$PUSH" "AC-010: start"
reset_out
end w1
expect_out "$POP" "AC-010: end"

# AC-011: symlink と他人のファイルは数えず、消さず、辿らない
stack_dir link
printf '1\n' >"$tmp/stack-target"
ln -s "$tmp/stack-target" "$(record "$dead")"
start l1
expect_out "$PUSH" "AC-011: symlink"
[[ -L "$(record "$dead")" && "$(cat "$tmp/stack-target")" == 1 ]] || fail "AC-011: symlink or target changed"
if [[ "$can_give_away" == 1 ]]; then
  printf '1\n' >"$(record "$dead2")"
  give_away "$(record "$dead2")"
  reset_out
  start l2
  expect_out "$PUSH" "AC-011: a file of another user"
  [[ -f "$(record "$dead2")" ]] || fail "AC-011: foreign file removed"
fi

# AC-012: 触らない条件では記録を読み書きしない
stack_dir quiet
printf '1\n' >"$(record "$dead")"
PI_CODING_AGENT=true start q1
CLAUDE_CODE_ENTRYPOINT=sdk-cli start q2
run_hook "$(claude q3 SessionStart '"source":"clear"')"
run_hook "$(claude q3 SessionStart '"source":"compact"')"
run_hook "$(claude q3 SessionEnd '"reason":"clear"')"
expect_out "" "AC-012: no output"
[[ "$(records)" == 1 && -f "$(record "$dead")" ]] || fail "AC-012: records changed"

# AC-013: tmux では POP と PUSH をそれぞれ包む
stack_dir tmux
printf '1\n' >"$(record "$dead")"
TMUX=/tmp/tmux-0/default,1,0 start m1
expect_out "$POP${ESC}Ptmux;${ESC}$POP${ESC}\\$PUSH${ESC}Ptmux;${ESC}$PUSH${ESC}\\" "AC-013: tmux"

echo "test-hook-title: OK"
