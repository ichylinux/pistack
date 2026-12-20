#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-link: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PI_SKILLS_DIR="$tmp/skills"
export PI_EXTENSIONS_DIR="$tmp/extensions"
export CURSOR_SKILLS_DIR="$tmp/cursor-skills"
export CURSOR_AGENTS_DIR="$tmp/cursor-agents"
export CLAUDE_SKILLS_DIR="$tmp/claude-skills"
export CLAUDE_AGENTS_DIR="$tmp/claude-agents"
# hook の登録先もホームの外へ向ける（実際の ~/.claude/settings.json に触らない）
export CLAUDE_HOOKS_DIR="$tmp/claude-hooks"
export CLAUDE_SETTINGS_FILE="$tmp/claude-settings.json"
export CURSOR_HOOKS_DIR="$tmp/cursor-hooks"
export CURSOR_HOOKS_FILE="$tmp/cursor-hooks.json"
# 既定値が残っても実ホームに届かないよう HOME も差し替える
export HOME="$tmp/home"
mkdir -p "$HOME"

ext_src="$ROOT/extensions/pistack-title.ts"
ext_link="$PI_EXTENSIONS_DIR/pistack-title.ts"
[[ -f "$ext_src" ]] || fail "missing $ext_src"

# dry-run は何も作らない
"$ROOT/scripts/link.sh" --dry-run >/dev/null
[[ -e "$PI_EXTENSIONS_DIR" ]] && fail "dry-run created $PI_EXTENSIONS_DIR"
[[ -e "$CURSOR_SKILLS_DIR" ]] && fail "dry-run created $CURSOR_SKILLS_DIR"
[[ -e "$CURSOR_AGENTS_DIR" ]] && fail "dry-run created $CURSOR_AGENTS_DIR"
[[ -e "$CLAUDE_SKILLS_DIR" ]] && fail "dry-run created $CLAUDE_SKILLS_DIR"
[[ -e "$CLAUDE_AGENTS_DIR" ]] && fail "dry-run created $CLAUDE_AGENTS_DIR"
[[ -e "$CLAUDE_HOOKS_DIR" ]] && fail "dry-run created $CLAUDE_HOOKS_DIR"
[[ -e "$CLAUDE_SETTINGS_FILE" ]] && fail "dry-run created $CLAUDE_SETTINGS_FILE"
[[ -e "$CURSOR_HOOKS_DIR" ]] && fail "dry-run created $CURSOR_HOOKS_DIR"
[[ -e "$CURSOR_HOOKS_FILE" ]] && fail "dry-run created $CURSOR_HOOKS_FILE"

# link: スキルと同じく 1 ファイル 1 拡張でリンクする
"$ROOT/scripts/link.sh" >/dev/null
[[ -L "$ext_link" ]] || fail "$ext_link is not a symlink"
[[ "$(readlink "$ext_link")" == "$ext_src" ]] || fail "unexpected target: $(readlink "$ext_link")"
[[ -L "$PI_SKILLS_DIR/ichy-review" ]] || fail "skills are no longer linked"
[[ -L "$CURSOR_SKILLS_DIR/ichy-review" ]] || fail "cursor skill link missing"
[[ "$(readlink "$CURSOR_SKILLS_DIR/ichy-review")" == "$ROOT/skills/ichy-review" ]] || fail "unexpected cursor skill target: $(readlink "$CURSOR_SKILLS_DIR/ichy-review")"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  agent_link="$CURSOR_AGENTS_DIR/$stem.md"
  agent_src="$ROOT/agents/$stem.md"
  [[ -L "$agent_link" ]] || fail "$agent_link is not a symlink"
  [[ "$(readlink "$agent_link")" == "$agent_src" ]] || fail "unexpected agent target: $(readlink "$agent_link")"
done

# claude: skills と agents を ~/.claude の代わりのディレクトリへリンクする
[[ -L "$CLAUDE_SKILLS_DIR/ichy-review" ]] || fail "claude skill link missing"
[[ "$(readlink "$CLAUDE_SKILLS_DIR/ichy-review")" == "$ROOT/skills/ichy-review" ]] || fail "unexpected claude skill target: $(readlink "$CLAUDE_SKILLS_DIR/ichy-review")"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  agent_link="$CLAUDE_AGENTS_DIR/$stem.md"
  agent_src="$ROOT/agents/$stem.md"
  [[ -L "$agent_link" ]] || fail "$agent_link is not a symlink"
  [[ "$(readlink "$agent_link")" == "$agent_src" ]] || fail "unexpected claude agent target: $(readlink "$agent_link")"
done

# hook: 両ホストの hooks ディレクトリへリンクし、設定ファイルに登録する
hook_src="$ROOT/hooks/pistack-title.mjs"
for hook_link in "$CLAUDE_HOOKS_DIR/pistack-title.mjs" "$CURSOR_HOOKS_DIR/pistack-title.mjs"; do
  [[ -L "$hook_link" ]] || fail "$hook_link is not a symlink"
  [[ "$(readlink "$hook_link")" == "$hook_src" ]] || fail "unexpected hook target: $(readlink "$hook_link")"
done

# count_hooks <host> <file> : 自分の登録の件数（イベントごと）を "Event=n" で並べる
count_hooks() {
  node -e '
    const [host, file] = process.argv.slice(1);
    const data = JSON.parse(require("fs").readFileSync(file, "utf8"));
    const out = [];
    for (const [event, list] of Object.entries(data.hooks || {})) {
      let n = 0;
      for (const entry of list) {
        const inner = host === "claude" ? entry.hooks || [] : [entry];
        n += inner.filter((h) => String(h.command || "").includes("pistack-title.mjs")).length;
      }
      out.push(`${event}=${n}`);
    }
    console.log(out.sort().join(" "));
  ' "$1" "$2"
}

claude_expect="PostToolUse=1 PreToolUse=1 SessionEnd=1 SessionStart=1 Stop=1 SubagentStop=1 UserPromptSubmit=1"
cursor_expect="beforeSubmitPrompt=1 postToolUse=1 preToolUse=1 sessionEnd=1 sessionStart=1 stop=1"
[[ "$(count_hooks claude "$CLAUDE_SETTINGS_FILE")" == "$claude_expect" ]] || fail "claude hooks: $(count_hooks claude "$CLAUDE_SETTINGS_FILE")"
[[ "$(count_hooks cursor "$CURSOR_HOOKS_FILE")" == "$cursor_expect" ]] || fail "cursor hooks: $(count_hooks cursor "$CURSOR_HOOKS_FILE")"
grep -qF "node '$CLAUDE_HOOKS_DIR/pistack-title.mjs'" "$CLAUDE_SETTINGS_FILE" || fail "claude hook command missing"
grep -qF '"version": 1' "$CURSOR_HOOKS_FILE" || fail "cursor hooks.json version missing"

# 既存の設定キーと他の hook を残し、2回目でも登録は1件ずつ
"$ROOT/scripts/link.sh" --unlink >/dev/null
cat >"$CLAUDE_SETTINGS_FILE" <<'JSON'
{
  "model": "opus",
  "hooks": {
    "Stop": [{ "hooks": [{ "type": "command", "command": "echo other-stop" }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "echo note" }] }]
  }
}
JSON
cat >"$CURSOR_HOOKS_FILE" <<'JSON'
{ "version": 1, "hooks": { "stop": [{ "command": "./other.sh" }] } }
JSON
"$ROOT/scripts/link.sh" >/dev/null
"$ROOT/scripts/link.sh" >/dev/null
[[ "$(count_hooks claude "$CLAUDE_SETTINGS_FILE")" == "Notification=0 $claude_expect" ]] || fail "claude hooks after relink: $(count_hooks claude "$CLAUDE_SETTINGS_FILE")"
[[ "$(count_hooks cursor "$CURSOR_HOOKS_FILE")" == "$cursor_expect" ]] || fail "cursor hooks after relink: $(count_hooks cursor "$CURSOR_HOOKS_FILE")"
grep -qF '"model": "opus"' "$CLAUDE_SETTINGS_FILE" || fail "claude settings lost other keys"
grep -qF 'echo other-stop' "$CLAUDE_SETTINGS_FILE" || fail "claude settings lost other Stop hook"
grep -qF 'echo note' "$CLAUDE_SETTINGS_FILE" || fail "claude settings lost Notification hook"
grep -qF './other.sh' "$CURSOR_HOOKS_FILE" || fail "cursor hooks lost other hook"
grep -qF '"CLAUDE_CODE_DISABLE_TERMINAL_TITLE": "1"' "$CLAUDE_SETTINGS_FILE" || fail "link.sh did not set CLAUDE_CODE_DISABLE_TERMINAL_TITLE in claude settings"
grep -qF 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE' "$CURSOR_HOOKS_FILE" && fail "cursor hooks got the claude env"

# 壊れた設定ファイルは書き換えず exit 1
cp "$CURSOR_HOOKS_FILE" "$tmp/cursor-hooks.saved"
printf '{ broken' >"$CURSOR_HOOKS_FILE"
if "$ROOT/scripts/link.sh" >/dev/null 2>&1; then
  fail "link.sh should exit 1 when hooks.json is not valid JSON"
fi
[[ "$(cat "$CURSOR_HOOKS_FILE")" == "{ broken" ]] || fail "broken hooks.json was rewritten"
cp "$tmp/cursor-hooks.saved" "$CURSOR_HOOKS_FILE"

# unlink: 拡張のリンクも外す
"$ROOT/scripts/link.sh" --unlink >/dev/null
[[ -e "$CLAUDE_HOOKS_DIR/pistack-title.mjs" || -L "$CLAUDE_HOOKS_DIR/pistack-title.mjs" ]] && fail "unlink left claude hook"
[[ -e "$CURSOR_HOOKS_DIR/pistack-title.mjs" || -L "$CURSOR_HOOKS_DIR/pistack-title.mjs" ]] && fail "unlink left cursor hook"
grep -qF 'pistack-title.mjs' "$CLAUDE_SETTINGS_FILE" && fail "unlink left claude hook registration"
grep -qF 'pistack-title.mjs' "$CURSOR_HOOKS_FILE" && fail "unlink left cursor hook registration"
grep -qF 'echo other-stop' "$CLAUDE_SETTINGS_FILE" || fail "unlink removed other Stop hook"
grep -qF '"model": "opus"' "$CLAUDE_SETTINGS_FILE" || fail "unlink removed other keys"
grep -qF 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE' "$CLAUDE_SETTINGS_FILE" && fail "unlink left CLAUDE_CODE_DISABLE_TERMINAL_TITLE"
grep -qF './other.sh' "$CURSOR_HOOKS_FILE" || fail "unlink removed other cursor hook"
[[ -e "$ext_link" || -L "$ext_link" ]] && fail "unlink left $ext_link"
[[ -e "$PI_SKILLS_DIR/ichy-review" || -L "$PI_SKILLS_DIR/ichy-review" ]] && fail "unlink left skills"
[[ -e "$CURSOR_SKILLS_DIR/ichy-review" || -L "$CURSOR_SKILLS_DIR/ichy-review" ]] && fail "unlink left cursor skills"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  agent_link="$CURSOR_AGENTS_DIR/$stem.md"
  [[ -e "$agent_link" || -L "$agent_link" ]] && fail "unlink left $agent_link"
  agent_link="$CLAUDE_AGENTS_DIR/$stem.md"
  [[ -e "$agent_link" || -L "$agent_link" ]] && fail "unlink left $agent_link"
done
[[ -e "$CLAUDE_SKILLS_DIR/ichy-review" || -L "$CLAUDE_SKILLS_DIR/ichy-review" ]] && fail "unlink left claude skills"

# リンク先が実ファイルならスキップして exit 1
printf 'not a symlink\n' >"$ext_link"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $ext_link exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $ext_link" || fail "missing skip message: $out"
rm -f "$ext_link"

agent_real="$CURSOR_AGENTS_DIR/ichy-execute.md"
rm -f "$agent_real"
printf 'not a symlink\n' >"$agent_real"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $agent_real exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $agent_real" || fail "missing agent skip message: $out"
rm -f "$agent_real"

claude_agent_real="$CLAUDE_AGENTS_DIR/ichy-review.md"
rm -f "$claude_agent_real"
printf 'not a symlink\n' >"$claude_agent_real"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $claude_agent_real exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $claude_agent_real" || fail "missing claude agent skip message: $out"
rm -f "$claude_agent_real"

# 設定ファイルが無いまま --unlink しても、設定ファイルを作らない
nocfg_claude="$tmp/nocfg/claude-settings.json"
nocfg_cursor="$tmp/nocfg/cursor-hooks.json"
CLAUDE_SETTINGS_FILE="$nocfg_claude" CURSOR_HOOKS_FILE="$nocfg_cursor" \
  "$ROOT/scripts/link.sh" --unlink >/dev/null || fail "unlink without config files should exit 0"
[[ -e "$nocfg_claude" ]] && fail "unlink created $nocfg_claude"
[[ -e "$nocfg_cursor" ]] && fail "unlink created $nocfg_cursor"

# node が無いときは登録を飛ばして skip を出し、exit 0 で設定ファイルを作らない
nonode_bin="$tmp/nonode-bin"
mkdir -p "$nonode_bin"
for tool in bash env dirname basename mkdir ln rm sed; do
  tool_path="$(command -v "$tool")" || fail "missing $tool"
  ln -s "$tool_path" "$nonode_bin/$tool"
done
[[ -e "$nonode_bin/node" ]] && fail "nonode PATH must not contain node"
nonode_claude="$tmp/nonode/claude-settings.json"
nonode_cursor="$tmp/nonode/cursor-hooks.json"
if ! err="$(PATH="$nonode_bin" CLAUDE_SETTINGS_FILE="$nonode_claude" CURSOR_HOOKS_FILE="$nonode_cursor" \
  "$ROOT/scripts/link.sh" 2>&1 >/dev/null)"; then
  fail "link.sh without node should exit 0: $err"
fi
printf '%s\n' "$err" | grep -qF "skip: node not found; claude hooks not registered in $nonode_claude" || fail "missing claude node skip: $err"
printf '%s\n' "$err" | grep -qF "skip: node not found; cursor hooks not registered in $nonode_cursor" || fail "missing cursor node skip: $err"
[[ "$(printf '%s\n' "$err" | grep -c '^skip: node not found')" == "2" ]] || fail "expected one skip line per host: $err"
[[ -e "$nonode_claude" ]] && fail "link.sh without node created $nonode_claude"
[[ -e "$nonode_cursor" ]] && fail "link.sh without node created $nonode_cursor"
"$ROOT/scripts/link.sh" --unlink >/dev/null

# README に拡張の置き場所とターゲットが書かれている
grep -qF 'extensions/' "$ROOT/README.md" || fail "README should mention extensions/"
grep -qF 'PI_EXTENSIONS_DIR' "$ROOT/README.md" || fail "README should mention PI_EXTENSIONS_DIR"
grep -qF 'CURSOR_SKILLS_DIR' "$ROOT/README.md" || fail "README should mention CURSOR_SKILLS_DIR"
grep -qF 'CURSOR_AGENTS_DIR' "$ROOT/README.md" || fail "README should mention CURSOR_AGENTS_DIR"
grep -qF 'CLAUDE_SKILLS_DIR' "$ROOT/README.md" || fail "README should mention CLAUDE_SKILLS_DIR"
grep -qF 'CLAUDE_AGENTS_DIR' "$ROOT/README.md" || fail "README should mention CLAUDE_AGENTS_DIR"
for var in CLAUDE_HOOKS_DIR CLAUDE_SETTINGS_FILE CURSOR_HOOKS_DIR CURSOR_HOOKS_FILE; do
  grep -qF "$var" "$ROOT/README.md" || fail "README should mention $var"
  grep -qF "$var" "$ROOT/README.en.md" || fail "README.en should mention $var"
done

echo "test-link: OK"
