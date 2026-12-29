#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"

fail() {
  echo "test-link: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PISTACK_BIN_DIR="$tmp/bin"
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
bin_src="$ROOT/bin/ichy-durable"
bin_link="$PISTACK_BIN_DIR/ichy-durable"
stats_src="$ROOT/bin/ichy-stats"
stats_link="$PISTACK_BIN_DIR/ichy-stats"
[[ -f "$ext_src" ]] || fail "missing $ext_src"
[[ -f "$bin_src" ]] || fail "missing $bin_src"

# dry-run は何も作らない
"$ROOT/scripts/link.sh" --dry-run >/dev/null
[[ -e "$PISTACK_BIN_DIR" ]] && fail "dry-run created $PISTACK_BIN_DIR"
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
[[ -L "$bin_link" ]] || fail "$bin_link is not a symlink"
[[ "$(readlink "$bin_link")" == "$bin_src" ]] || fail "unexpected bin target: $(readlink "$bin_link")"
"$bin_link" --help >/dev/null || fail "linked ichy-durable --help failed"
[[ -L "$stats_link" ]] || fail "$stats_link is not a symlink"
[[ "$(readlink "$stats_link")" == "$stats_src" ]] || fail "unexpected stats bin target: $(readlink "$stats_link")"
"$stats_link" --help >/dev/null || fail "linked ichy-stats --help failed"

distributed_skills=(ichy-mode ichy-setup)
internal_skills=(ichy-adr ichy-ask ichy-autonomous ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review)
assert_only_distributed_skills() { # <base-dir> [allowed-extra-ichy-entries]
  local base="$1" extra="${2:-0}" dir skill
  for dir in pi-skills cursor-skills claude-skills; do
    for skill in "${distributed_skills[@]}"; do
      [[ -L "$base/$dir/$skill" ]] || fail "$base/$dir/$skill is not a symlink"
      [[ "$(readlink "$base/$dir/$skill")" == "$ROOT/skills/$skill" ]] ||
        fail "unexpected target for $base/$dir/$skill: $(readlink "$base/$dir/$skill")"
    done
    for skill in "${internal_skills[@]}"; do
      [[ ! -e "$base/$dir/$skill" && ! -L "$base/$dir/$skill" ]] ||
        fail "internal skill should not be linked: $base/$dir/$skill"
    done
    local count
    count="$(find "$base/$dir" -mindepth 1 -maxdepth 1 -name 'ichy-*' | wc -l | tr -d ' ')"
    [[ "$count" -eq $((${#distributed_skills[@]} + extra)) ]] || fail "expected only ${distributed_skills[*]} in $base/$dir, found $count entries"
  done
}

for dir in "$PI_SKILLS_DIR" "$CURSOR_SKILLS_DIR" "$CLAUDE_SKILLS_DIR"; do
  for skill in "${distributed_skills[@]}"; do
    [[ -L "$dir/$skill" ]] || fail "$dir/$skill is not linked"
    [[ "$(readlink "$dir/$skill")" == "$ROOT/skills/$skill" ]] || fail "unexpected skill target: $(readlink "$dir/$skill")"
  done
  for skill in "${internal_skills[@]}"; do
    [[ ! -e "$dir/$skill" && ! -L "$dir/$skill" ]] || fail "internal skill should not be linked: $dir/$skill"
  done
done
# サブエージェント定義は配布せず、ディレクトリも作らない
[[ ! -e "$CURSOR_AGENTS_DIR" ]] || fail "link.sh created $CURSOR_AGENTS_DIR"
[[ ! -e "$CLAUDE_AGENTS_DIR" ]] || fail "link.sh created $CLAUDE_AGENTS_DIR"

# claude: skills を ~/.claude の代わりのディレクトリへリンクする
for skill in "${distributed_skills[@]}"; do
  [[ -L "$CLAUDE_SKILLS_DIR/$skill" ]] || fail "claude skill link missing: $skill"
  [[ "$(readlink "$CLAUDE_SKILLS_DIR/$skill")" == "$ROOT/skills/$skill" ]] || fail "unexpected claude skill target: $(readlink "$CLAUDE_SKILLS_DIR/$skill")"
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

claude_expect="Elicitation=1 ElicitationResult=1 Interrupt=1 Notification=1 PermissionRequest=1 PostToolBatch=1 PostToolUse=1 PreToolUse=1 SessionEnd=1 SessionStart=1 Stop=1 StopFailure=1 SubagentStop=1 UserPromptSubmit=1"
cursor_expect="afterAgentResponse=1 beforeSubmitPrompt=1 postToolUse=1 preToolUse=1 sessionEnd=1 sessionStart=1 stop=1"
[[ "$(count_hooks claude "$CLAUDE_SETTINGS_FILE")" == "$claude_expect" ]] || fail "claude hooks: $(count_hooks claude "$CLAUDE_SETTINGS_FILE")"
[[ "$(count_hooks cursor "$CURSOR_HOOKS_FILE")" == "$cursor_expect" ]] || fail "cursor hooks: $(count_hooks cursor "$CURSOR_HOOKS_FILE")"
grep -qF "node '$CLAUDE_HOOKS_DIR/pistack-title.mjs'" "$CLAUDE_SETTINGS_FILE" || fail "claude hook command missing"
# 終了時にタイトルを戻す hook だけ、打ち切りの時間を延ばして登録する
hook_timeouts="$(node -e '
  const data = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const out = [];
  for (const [event, groups] of Object.entries(data.hooks))
    for (const h of groups.flatMap((g) => g.hooks)) if (h.timeout !== undefined) out.push(`${event}=${h.timeout}`);
  console.log(out.join(" "));
' "$CLAUDE_SETTINGS_FILE")"
[[ "$hook_timeouts" == "SessionEnd=5" ]] || fail "claude hook timeouts: $hook_timeouts"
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
[[ "$(count_hooks claude "$CLAUDE_SETTINGS_FILE")" == "$claude_expect" ]] || fail "claude hooks after relink: $(count_hooks claude "$CLAUDE_SETTINGS_FILE")"
[[ "$(count_hooks cursor "$CURSOR_HOOKS_FILE")" == "$cursor_expect" ]] || fail "cursor hooks after relink: $(count_hooks cursor "$CURSOR_HOOKS_FILE")"
# 通知は許可確認だけを受ける
notification_matcher="$(node -e '
  const data = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const ours = data.hooks.Notification.filter((g) => g.hooks.some((h) => h.command.includes("pistack-title.mjs")));
  console.log(ours.map((g) => g.matcher).join(","));
' "$CLAUDE_SETTINGS_FILE")"
[[ "$notification_matcher" == "permission_prompt" ]] || fail "Notification matcher: $notification_matcher"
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
grep -qF 'echo note' "$CLAUDE_SETTINGS_FILE" || fail "unlink removed other Notification hook"
grep -qF '"model": "opus"' "$CLAUDE_SETTINGS_FILE" || fail "unlink removed other keys"
grep -qF 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE' "$CLAUDE_SETTINGS_FILE" && fail "unlink left CLAUDE_CODE_DISABLE_TERMINAL_TITLE"
grep -qF './other.sh' "$CURSOR_HOOKS_FILE" || fail "unlink removed other cursor hook"
[[ -e "$ext_link" || -L "$ext_link" ]] && fail "unlink left $ext_link"
[[ -e "$bin_link" || -L "$bin_link" ]] && fail "unlink left $bin_link"
[[ -e "$stats_link" || -L "$stats_link" ]] && fail "unlink left $stats_link"
for skill in "${distributed_skills[@]}"; do
  [[ -e "$PI_SKILLS_DIR/$skill" || -L "$PI_SKILLS_DIR/$skill" ]] && fail "unlink left $PI_SKILLS_DIR/$skill"
  [[ -e "$CURSOR_SKILLS_DIR/$skill" || -L "$CURSOR_SKILLS_DIR/$skill" ]] && fail "unlink left $CURSOR_SKILLS_DIR/$skill"
  [[ -e "$CLAUDE_SKILLS_DIR/$skill" || -L "$CLAUDE_SKILLS_DIR/$skill" ]] && fail "unlink left $CLAUDE_SKILLS_DIR/$skill"
done
for skill in "${distributed_skills[@]}"; do
  [[ -e "$CLAUDE_SKILLS_DIR/$skill" || -L "$CLAUDE_SKILLS_DIR/$skill" ]] && fail "unlink left claude skill $skill"
done

# リンク先が実ファイルならスキップして exit 1
rm -f "$bin_link"
printf 'not a symlink\n' >"$bin_link"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $bin_link exists and is not a symlink"
fi
grep -qF "skip: $bin_link" <<<"$out" || fail "missing bin skip message: $out"
rm -f "$bin_link"

rm -f "$ext_link"
printf 'not a symlink\n' >"$ext_link"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $ext_link exists and is not a symlink"
fi
grep -qF "skip: $ext_link" <<<"$out" || fail "missing skip message: $out"
rm -f "$ext_link"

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
grep -qF "skip: node not found; claude hooks not registered in $nonode_claude" <<<"$err" || fail "missing claude node skip: $err"
grep -qF "skip: node not found; cursor hooks not registered in $nonode_cursor" <<<"$err" || fail "missing cursor node skip: $err"
[[ "$(printf '%s\n' "$err" | grep -c '^skip: node not found')" == "2" ]] || fail "expected one skip line per host: $err"
[[ -e "$nonode_claude" ]] && fail "link.sh without node created $nonode_claude"
[[ -e "$nonode_cursor" ]] && fail "link.sh without node created $nonode_cursor"
"$ROOT/scripts/link.sh" --unlink >/dev/null

# 独立したディレクトリで link.sh を動かす（AC-001〜AC-005）
run_link_base() { # <mode or ""> <base>
  local mode="$1" base="$2"
  if [[ -n "$mode" ]]; then
    env PISTACK_BIN_DIR="$base/bin" \
      PI_SKILLS_DIR="$base/pi-skills" PI_EXTENSIONS_DIR="$base/extensions" \
      CURSOR_SKILLS_DIR="$base/cursor-skills" CURSOR_AGENTS_DIR="$base/cursor-agents" \
      CLAUDE_SKILLS_DIR="$base/claude-skills" CLAUDE_AGENTS_DIR="$base/claude-agents" \
      CLAUDE_HOOKS_DIR="$base/claude-hooks" CLAUDE_SETTINGS_FILE="$base/claude-settings.json" \
      CURSOR_HOOKS_DIR="$base/cursor-hooks" CURSOR_HOOKS_FILE="$base/cursor-hooks.json" \
      HOME="$base/home" "$ROOT/scripts/link.sh" "$mode"
  else
    env PISTACK_BIN_DIR="$base/bin" \
      PI_SKILLS_DIR="$base/pi-skills" PI_EXTENSIONS_DIR="$base/extensions" \
      CURSOR_SKILLS_DIR="$base/cursor-skills" CURSOR_AGENTS_DIR="$base/cursor-agents" \
      CLAUDE_SKILLS_DIR="$base/claude-skills" CLAUDE_AGENTS_DIR="$base/claude-agents" \
      CLAUDE_HOOKS_DIR="$base/claude-hooks" CLAUDE_SETTINGS_FILE="$base/claude-settings.json" \
      CURSOR_HOOKS_DIR="$base/cursor-hooks" CURSOR_HOOKS_FILE="$base/cursor-hooks.json" \
      HOME="$base/home" "$ROOT/scripts/link.sh"
  fi
}

# AC-001: 空のディレクトリへ link.sh すると2スキルだけがリンクされる
base="$tmp/ac001"
mkdir -p "$base/home"
run_link_base "" "$base" >/dev/null
assert_only_distributed_skills "$base"

# AC-002: 旧内部 symlink は掃除し、別ターゲット symlink とリンク先は残す
base="$tmp/ac002"
mkdir -p "$base/home" "$base/custom-target"
for dir in pi-skills cursor-skills claude-skills; do
  mkdir -p "$base/$dir"
  ln -s "$ROOT/skills/ichy-review" "$base/$dir/ichy-review"
  ln -s "$ROOT/skills/../skills/ichy-fix" "$base/$dir/ichy-fix"
  ln -s "$base/custom-target" "$base/$dir/ichy-custom"
done
run_link_base "" "$base" >/dev/null || fail "AC-002: link.sh should exit 0"
assert_only_distributed_skills "$base" 1
for dir in pi-skills cursor-skills claude-skills; do
  [[ ! -e "$base/$dir/ichy-review" && ! -L "$base/$dir/ichy-review" ]] || fail "AC-002: old ichy-review link was not removed in $dir"
  [[ ! -e "$base/$dir/ichy-fix" && ! -L "$base/$dir/ichy-fix" ]] || fail "AC-002: old ichy-fix link was not removed in $dir"
  [[ -L "$base/$dir/ichy-custom" ]] || fail "AC-002: ichy-custom symlink was removed in $dir"
  [[ "$(readlink "$base/$dir/ichy-custom")" == "$base/custom-target" ]] || fail "AC-002: ichy-custom target changed in $dir"
  [[ -d "$base/custom-target" ]] || fail "AC-002: ichy-custom target was removed"
done

# AC-003: --dry-run は変更せず予告だけ出す
base="$tmp/ac003"
mkdir -p "$base/home"
for dir in pi-skills cursor-skills claude-skills; do
  mkdir -p "$base/$dir"
  ln -s "$ROOT/skills/ichy-review" "$base/$dir/ichy-review"
done
out="$(run_link_base "--dry-run" "$base")" || fail "AC-003: --dry-run should exit 0"
for dir in pi-skills cursor-skills claude-skills; do
  grep -qF "would unlink $base/$dir/ichy-review" <<<"$out" || fail "AC-003: missing would unlink in $dir: $out"
  grep -qF "would link $base/$dir/ichy-mode -> $ROOT/skills/ichy-mode" <<<"$out" || fail "AC-003: missing would link in $dir: $out"
  [[ -L "$base/$dir/ichy-review" ]] || fail "AC-003: dry-run removed old symlink in $dir"
  [[ ! -e "$base/$dir/ichy-mode" && ! -L "$base/$dir/ichy-mode" ]] || fail "AC-003: dry-run created ichy-mode in $dir"
done
[[ ! -e "$base/extensions" ]] || fail "AC-003: dry-run created extensions dir"

# AC-003（旧 ichy-autonomous）: リポジトリの skills/ichy-autonomous を指す旧 symlink を3ホストで掃除し、--dry-run は残す
base="$tmp/ac003-autonomous"
mkdir -p "$base/home"
for dir in pi-skills cursor-skills claude-skills; do
  mkdir -p "$base/$dir"
  ln -s "$ROOT/skills/ichy-autonomous" "$base/$dir/ichy-autonomous"
done
out="$(run_link_base "--dry-run" "$base")" || fail "AC-003 ichy-autonomous: --dry-run should exit 0"
for dir in pi-skills cursor-skills claude-skills; do
  grep -qF "would unlink $base/$dir/ichy-autonomous" <<<"$out" || fail "AC-003 ichy-autonomous: missing would unlink in $dir: $out"
  [[ -L "$base/$dir/ichy-autonomous" ]] || fail "AC-003 ichy-autonomous: dry-run removed old symlink in $dir"
done
run_link_base "" "$base" >/dev/null || fail "AC-003 ichy-autonomous: link.sh should exit 0"
for dir in pi-skills cursor-skills claude-skills; do
  [[ ! -e "$base/$dir/ichy-autonomous" && ! -L "$base/$dir/ichy-autonomous" ]] ||
    fail "AC-003 ichy-autonomous: old symlink was not removed in $dir"
done
assert_only_distributed_skills "$base"

# AC-004: 衝突は skip + exit 1、--unlink は所有 symlink だけ外す
base="$tmp/ac004"
mkdir -p "$base/home" "$base/other-target" "$base/claude-skills/ichy-review"
for dir in pi-skills cursor-skills; do
  mkdir -p "$base/$dir"
  ln -s "$ROOT/skills/ichy-review" "$base/$dir/ichy-review"
  ln -s "$ROOT/skills/ichy-fix" "$base/$dir/ichy-fix"
done
ln -s "$ROOT/skills/ichy-fix" "$base/claude-skills/ichy-fix"
ln -s "$base/other-target" "$base/cursor-skills/ichy-fix-other"
ln -s "$base/other-target" "$base/cursor-skills/ichy-adr"
if out="$(run_link_base "" "$base" 2>"$base/err")"; then
  fail "AC-004: link.sh should exit 1 on a real directory at an internal skill name"
fi
grep -qF "skip: $base/claude-skills/ichy-review" "$base/err" || fail "AC-004: missing skip message: $(cat "$base/err")"
[[ -d "$base/claude-skills/ichy-review" && ! -L "$base/claude-skills/ichy-review" ]] || fail "AC-004: real directory was changed"
[[ -L "$base/cursor-skills/ichy-adr" && "$(readlink "$base/cursor-skills/ichy-adr")" == "$base/other-target" ]] || fail "AC-004: other-target symlink was changed"
[[ -d "$base/other-target" ]] || fail "AC-004: other-target removed"

rmdir "$base/claude-skills/ichy-review"
run_link_base "--unlink" "$base" >/dev/null || fail "AC-004: --unlink should exit 0"
for dir in pi-skills cursor-skills claude-skills; do
  for skill in "${distributed_skills[@]}" "${internal_skills[@]}"; do
    if [[ "$dir" == "cursor-skills" && "$skill" == "ichy-adr" ]]; then
      continue
    fi
    [[ ! -L "$base/$dir/$skill" ]] || fail "AC-004: --unlink left repo symlink $base/$dir/$skill"
  done
done
[[ -L "$base/cursor-skills/ichy-adr" ]] || fail "AC-004: --unlink removed the other-target symlink"
[[ "$(readlink "$base/cursor-skills/ichy-adr")" == "$base/other-target" ]] || fail "AC-004: --unlink changed the other-target symlink"
[[ -L "$base/cursor-skills/ichy-fix-other" ]] || fail "AC-004: --unlink removed ichy-fix-other"

# AC-005: link.sh を2回連続実行しても冪等
base="$tmp/ac005"
mkdir -p "$base/home" "$base/pi-skills"
ln -s "$ROOT/skills/ichy-review" "$base/pi-skills/ichy-review"
run_link_base "" "$base" >/dev/null || fail "AC-005: first run should exit 0"
run_link_base "" "$base" >/dev/null || fail "AC-005: second run should exit 0"
assert_only_distributed_skills "$base"

# 相対パスで <repo>/skills/<name> を指す旧内部 symlink も3ホストで掃除する
# リポジトリと同じ親の下に置き、相対リンク先がリポジトリ内の接頭辞を共有するようにする。
rel_parent="$tmp"
if rel_tmp="$(mktemp -d "$(dirname "$ROOT")/.pistack-test-link.XXXXXX" 2>/dev/null)"; then
  rel_parent="$rel_tmp"
  trap 'rm -rf "$tmp" "$rel_tmp"' EXIT
fi
relative_target() { # <link-dir> <skill-name>
  local from_parts_str="${1#/}" target_parts_str="${ROOT#/}/skills/$2"
  local IFS='/'
  local -a from_parts target_parts
  read -r -a from_parts <<<"$from_parts_str"
  read -r -a target_parts <<<"$target_parts_str"
  local i=0 j rel="" remaining=""
  while [[ $i -lt ${#from_parts[@]} && $i -lt ${#target_parts[@]} ]]; do
    [[ "${from_parts[$i]}" == "${target_parts[$i]}" ]] || break
    i=$((i + 1))
  done
  for ((j = i; j < ${#from_parts[@]}; j++)); do rel="../$rel"; done
  for ((j = i; j < ${#target_parts[@]}; j++)); do
    if [[ -n "$remaining" ]]; then remaining="$remaining/${target_parts[$j]}"; else remaining="${target_parts[$j]}"; fi
  done
  printf '%s%s' "$rel" "$remaining"
}
base="$rel_parent/relative"
mkdir -p "$base/home"
for dir in pi-skills cursor-skills claude-skills; do
  mkdir -p "$base/$dir"
  target="$(relative_target "$base/$dir" ichy-review)"
  [[ "$target" != /* ]] || fail "relative test target should be relative: $target"
  ln -s "$target" "$base/$dir/ichy-review"
done
run_link_base "" "$base" >/dev/null || fail "relative: link.sh should exit 0"
assert_only_distributed_skills "$base"
for dir in pi-skills cursor-skills claude-skills; do
  [[ ! -e "$base/$dir/ichy-review" && ! -L "$base/$dir/ichy-review" ]] ||
    fail "relative: old internal symlink was not removed in $dir"
done

# 別ターゲット symlink だけがある場合、通常実行と --dry-run はホストごとに skip + exit 1
for host in pi cursor claude; do
  case "$host" in
    pi) colliding_dir="pi-skills" ;;
    cursor) colliding_dir="cursor-skills" ;;
    claude) colliding_dir="claude-skills" ;;
  esac
  base="$tmp/other-$host"
  mkdir -p "$base/home" "$base/other-target" "$base/$colliding_dir"
  ln -s "$base/other-target" "$base/$colliding_dir/ichy-adr"
  if out="$(run_link_base "" "$base" 2>"$base/err")"; then
    fail "other-target $host: link.sh should exit 1"
  fi
  grep -qF "skip: $base/$colliding_dir/ichy-adr" "$base/err" ||
    fail "other-target $host: missing skip message: $(cat "$base/err")"
  [[ -L "$base/$colliding_dir/ichy-adr" ]] || fail "other-target $host: symlink was removed"
  [[ "$(readlink "$base/$colliding_dir/ichy-adr")" == "$base/other-target" ]] ||
    fail "other-target $host: symlink target changed"
  [[ -d "$base/other-target" ]] || fail "other-target $host: link target was removed"

  base="$tmp/other-dry-$host"
  mkdir -p "$base/home" "$base/other-target" "$base/$colliding_dir"
  ln -s "$base/other-target" "$base/$colliding_dir/ichy-adr"
  if out="$(run_link_base "--dry-run" "$base" 2>"$base/err")"; then
    fail "other-target dry-run $host: link.sh should exit 1"
  fi
  grep -qF "skip: $base/$colliding_dir/ichy-adr" "$base/err" ||
    fail "other-target dry-run $host: missing skip message: $(cat "$base/err")"
  [[ -L "$base/$colliding_dir/ichy-adr" ]] || fail "other-target dry-run $host: symlink was removed"
  [[ "$(readlink "$base/$colliding_dir/ichy-adr")" == "$base/other-target" ]] ||
    fail "other-target dry-run $host: symlink target changed"
  [[ -d "$base/other-target" ]] || fail "other-target dry-run $host: link target was removed"
  [[ ! -e "$base/$colliding_dir/ichy-mode" && ! -L "$base/$colliding_dir/ichy-mode" ]] ||
    fail "other-target dry-run $host: created ichy-mode"
  [[ ! -e "$base/$colliding_dir/ichy-setup" && ! -L "$base/$colliding_dir/ichy-setup" ]] ||
    fail "other-target dry-run $host: created ichy-setup"
  for dir in pi-skills cursor-skills claude-skills; do
    [[ "$dir" == "$colliding_dir" ]] && continue
    [[ ! -e "$base/$dir" && ! -L "$base/$dir" ]] ||
      fail "other-target dry-run $host: created $dir"
  done
  [[ ! -e "$base/bin" ]] || fail "other-target dry-run $host: created bin dir"
  [[ ! -e "$base/extensions" ]] || fail "other-target dry-run $host: created extensions dir"
  [[ ! -e "$base/cursor-agents" ]] || fail "other-target dry-run $host: created cursor-agents dir"
  [[ ! -e "$base/claude-agents" ]] || fail "other-target dry-run $host: created claude-agents dir"
  [[ ! -e "$base/claude-hooks" ]] || fail "other-target dry-run $host: created claude-hooks dir"
  [[ ! -e "$base/claude-settings.json" ]] || fail "other-target dry-run $host: created claude settings"
  [[ ! -e "$base/cursor-hooks" ]] || fail "other-target dry-run $host: created cursor-hooks dir"
  [[ ! -e "$base/cursor-hooks.json" ]] || fail "other-target dry-run $host: created cursor hooks file"
done

# 旧版が作ったサブエージェント定義の symlink は、通常実行と --unlink が両ホストから外す。
# リポジトリに agents/ は無いので、リンク先は存在しない。
agent_stems=(ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review)
seed_agents() { # <base>
  local base="$1" dir stem
  mkdir -p "$base/home" "$base/other-target"
  printf 'other\n' >"$base/other-target/gsd.md"
  for dir in cursor-agents claude-agents; do
    mkdir -p "$base/$dir"
    for stem in "${agent_stems[@]}"; do
      ln -s "$ROOT/agents/$stem.md" "$base/$dir/$stem.md"
    done
    # ほかの定義: 別の場所へのリンク、実体、このリポジトリを指すが配布していなかった名前
    ln -s "$base/other-target/gsd.md" "$base/$dir/gsd-planner.md"
    printf 'mine\n' >"$base/$dir/mine.md"
    ln -s "$ROOT/agents/custom.md" "$base/$dir/custom.md"
  done
}
assert_other_agents() { # <base> <label>
  local dir
  for dir in cursor-agents claude-agents; do
    [[ "$(readlink "$1/$dir/gsd-planner.md")" == "$1/other-target/gsd.md" ]] || fail "$2: gsd-planner.md changed in $dir"
    [[ "$(cat "$1/$dir/mine.md")" == "mine" ]] || fail "$2: mine.md changed in $dir"
    [[ -L "$1/$dir/custom.md" ]] || fail "$2: custom.md was removed in $dir"
  done
}
base="$tmp/agents-dry"
seed_agents "$base"
out="$(run_link_base "--dry-run" "$base")" || fail "agents dry-run: should exit 0"
for dir in cursor-agents claude-agents; do
  for stem in "${agent_stems[@]}"; do
    grep -qF "would unlink $base/$dir/$stem.md" <<<"$out" || fail "agents dry-run: missing would unlink for $dir/$stem.md: $out"
    [[ -L "$base/$dir/$stem.md" ]] || fail "agents dry-run: removed $dir/$stem.md"
  done
done
assert_other_agents "$base" "agents dry-run"
for mode in "" --unlink; do
  base="$tmp/agents-run${mode}"
  seed_agents "$base"
  run_link_base "$mode" "$base" >/dev/null || fail "agents ${mode:-link}: should exit 0"
  for dir in cursor-agents claude-agents; do
    for stem in "${agent_stems[@]}"; do
      [[ ! -e "$base/$dir/$stem.md" && ! -L "$base/$dir/$stem.md" ]] || fail "agents ${mode:-link}: left $dir/$stem.md"
    done
  done
  assert_other_agents "$base" "agents ${mode:-link}"
  run_link_base "$mode" "$base" >/dev/null || fail "agents ${mode:-link}: second run should exit 0"
done

# 相対リンクと、. / .. を含むリンクも、字句的に畳んで比べる
base="$rel_parent/relative-agents"
mkdir -p "$base/home" "$base/cursor-agents" "$base/claude-agents"
target="$(relative_target "$base/cursor-agents" x)"
ln -s "${target%/skills/x}/agents/ichy-fix.md" "$base/cursor-agents/ichy-fix.md"
ln -s "$ROOT/skills/.././agents/ichy-fix.md" "$base/claude-agents/ichy-fix.md"
run_link_base "" "$base" >/dev/null || fail "relative agents: link.sh should exit 0"
for dir in cursor-agents claude-agents; do
  [[ ! -L "$base/$dir/ichy-fix.md" ]] || fail "relative agents: old link was not removed in $dir"
done

# 同じ名前の位置の実体と別の場所を指す symlink には触らない。通常実行と --dry-run は skip を出して exit 0、--unlink も exit 0
for dir in cursor-agents claude-agents; do
  base="$tmp/agents-conflict-$dir"
  mkdir -p "$base/home" "$base/$dir" "$base/agents"
  printf 'real\n' >"$base/$dir/ichy-review.md"
  ln -s "$base/agents/ichy-execute.md" "$base/$dir/ichy-execute.md"
  for mode in --dry-run "" --unlink; do
    status=0
    run_link_base "$mode" "$base" >/dev/null 2>"$base/err" || status=$?
    [[ "$status" -eq 0 ]] || fail "agents conflict $dir ${mode:-link}: should exit 0: $(cat "$base/err")"
    if [[ "$mode" != "--unlink" ]]; then
      for stem in ichy-review ichy-execute; do
        grep -qF "skip: $base/$dir/$stem.md" "$base/err" || fail "agents conflict $dir ${mode:-link}: missing skip for $stem: $(cat "$base/err")"
      done
    fi
    [[ "$(cat "$base/$dir/ichy-review.md")" == "real" ]] || fail "agents conflict $dir ${mode:-link}: the real file changed"
    [[ "$(readlink "$base/$dir/ichy-execute.md")" == "$base/agents/ichy-execute.md" ]] ||
      fail "agents conflict $dir ${mode:-link}: the other symlink changed"
  done
done

# docs/setup.md に拡張とコマンドの置き場所とターゲットが書かれている
grep -qF 'PISTACK_BIN_DIR' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention PISTACK_BIN_DIR"
grep -qF 'PISTACK_BIN_DIR' "$ROOT/docs/setup.en.md" || fail "docs/setup.en.md should mention PISTACK_BIN_DIR"
grep -qF 'extensions/' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention extensions/"
grep -qF 'PI_EXTENSIONS_DIR' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention PI_EXTENSIONS_DIR"
grep -qF 'CURSOR_SKILLS_DIR' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention CURSOR_SKILLS_DIR"
grep -qF 'CURSOR_AGENTS_DIR' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention CURSOR_AGENTS_DIR"
grep -qF 'CLAUDE_SKILLS_DIR' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention CLAUDE_SKILLS_DIR"
grep -qF 'CLAUDE_AGENTS_DIR' "$ROOT/docs/setup.md" || fail "docs/setup.md should mention CLAUDE_AGENTS_DIR"
for var in CLAUDE_HOOKS_DIR CLAUDE_SETTINGS_FILE CURSOR_HOOKS_DIR CURSOR_HOOKS_FILE; do
  grep -qF "$var" "$ROOT/docs/setup.md" || fail "docs/setup.md should mention $var"
  grep -qF "$var" "$ROOT/docs/setup.en.md" || fail "docs/setup.en.md should mention $var"
done

echo "test-link: OK"
