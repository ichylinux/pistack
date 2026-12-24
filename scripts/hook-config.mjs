#!/usr/bin/env node
// Register / unregister the pistack title hook in a host's hooks config.
//
//   node scripts/hook-config.mjs install   --host claude|cursor --file <config.json> --command <cmd>
//   node scripts/hook-config.mjs uninstall --host claude|cursor --file <config.json>
//
// claude: <file> は Claude Code の settings.json。`hooks.<Event>[]` に
//         `{ matcher?, hooks: [{ type: "command", command }] }` を足す。
// cursor: <file> は Cursor の hooks.json。`{ version: 1, hooks: { <event>: [{ command }] } }`。
//
// claude の install は settings.json の `env` に CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 も入れる
// （Claude Code 自身のタイトル書き込みを止め、hook のタイトルを上書きさせない）。uninstall は値が
// "1" のときだけ外す（ユーザが自分で入れた "1" とは区別できない）。cursor は env を触らない。
//
// 自分の登録は command に MARKER を含むもので見分ける。install は先に自分の登録を外してから
// 足すので冪等。他の hook と設定キーは残す。JSON が壊れていたら何も書かずに exit 1。
import fs from "node:fs";
import path from "node:path";

const MARKER = "pistack-title.mjs";
const TITLE_ENV = "CLAUDE_CODE_DISABLE_TERMINAL_TITLE";

const CLAUDE_EVENTS = [
  ["SessionStart", null],
  ["UserPromptSubmit", null],
  ["PreToolUse", "*"],
  ["PermissionRequest", "*"],
  ["PostToolUse", "*"],
  ["PostToolBatch", null],
  ["Notification", "permission_prompt"],
  ["Elicitation", null],
  ["ElicitationResult", null],
  ["SubagentStop", null],
  ["Stop", null],
  ["StopFailure", null],
  ["Interrupt", null],
  ["SessionEnd", null],
];
// Claude Code は SessionEnd の hook を短い時間で打ち切る（実測で3秒の hook は途中で切れる）。高負荷でも
// タイトルを戻し終えられるよう、登録で時間（秒）を延ばす
const CLAUDE_TIMEOUTS = { SessionEnd: 5 };
const CURSOR_EVENTS = [
  "sessionStart",
  "beforeSubmitPrompt",
  "preToolUse",
  "postToolUse",
  "afterAgentResponse",
  "stop",
  "sessionEnd",
];

function usage(message) {
  process.stderr.write(`hook-config: ${message}\n`);
  process.exit(2);
}

function parseArgs(argv) {
  const [action, ...rest] = argv;
  if (action !== "install" && action !== "uninstall") usage("first argument must be install or uninstall");
  const opts = { action };
  for (let i = 0; i < rest.length; i += 2) {
    const key = rest[i];
    const value = rest[i + 1];
    if (value === undefined) usage(`missing value for ${key}`);
    if (key === "--host") opts.host = value;
    else if (key === "--file") opts.file = value;
    else if (key === "--command") opts.command = value;
    else usage(`unknown argument: ${key}`);
  }
  if (opts.host !== "claude" && opts.host !== "cursor") usage("--host must be claude or cursor");
  if (!opts.file) usage("--file is required");
  if (opts.action === "install" && !opts.command) usage("--command is required for install");
  return opts;
}

function isOurs(entry) {
  return entry && typeof entry.command === "string" && entry.command.includes(MARKER);
}

function readConfig(file) {
  let text;
  try {
    text = fs.readFileSync(file, "utf8");
  } catch (err) {
    if (err && err.code === "ENOENT") return { exists: false, data: {} };
    throw err;
  }
  if (text.trim() === "") return { exists: true, data: {} };
  const data = JSON.parse(text);
  if (!data || typeof data !== "object" || Array.isArray(data)) throw new Error("top level is not an object");
  return { exists: true, data };
}

function removeClaude(data) {
  const hooks = data.hooks;
  if (!hooks || typeof hooks !== "object" || Array.isArray(hooks)) return;
  for (const event of Object.keys(hooks)) {
    const groups = hooks[event];
    if (!Array.isArray(groups)) continue;
    const kept = [];
    for (const group of groups) {
      if (!group || typeof group !== "object" || !Array.isArray(group.hooks)) {
        kept.push(group);
        continue;
      }
      const inner = group.hooks.filter((h) => !isOurs(h));
      if (inner.length === group.hooks.length) kept.push(group);
      else if (inner.length > 0) kept.push({ ...group, hooks: inner });
    }
    if (kept.length > 0) hooks[event] = kept;
    else delete hooks[event];
  }
  if (Object.keys(hooks).length === 0) delete data.hooks;
}

function addClaude(data, command) {
  if (!data.hooks || typeof data.hooks !== "object" || Array.isArray(data.hooks)) data.hooks = {};
  for (const [event, matcher] of CLAUDE_EVENTS) {
    const group = matcher === null ? {} : { matcher };
    const entry = { type: "command", command };
    if (CLAUDE_TIMEOUTS[event]) entry.timeout = CLAUDE_TIMEOUTS[event];
    group.hooks = [entry];
    if (!Array.isArray(data.hooks[event])) data.hooks[event] = [];
    data.hooks[event].push(group);
  }
}

function isPlainObject(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function addClaudeEnv(data) {
  if (!isPlainObject(data.env)) data.env = {};
  data.env[TITLE_ENV] = "1";
}

function removeClaudeEnv(data) {
  if (!isPlainObject(data.env) || data.env[TITLE_ENV] !== "1") return;
  delete data.env[TITLE_ENV];
  if (Object.keys(data.env).length === 0) delete data.env;
}

function removeCursor(data) {
  const hooks = data.hooks;
  if (!hooks || typeof hooks !== "object" || Array.isArray(hooks)) return;
  for (const event of Object.keys(hooks)) {
    if (!Array.isArray(hooks[event])) continue;
    const kept = hooks[event].filter((h) => !isOurs(h));
    if (kept.length > 0) hooks[event] = kept;
    else delete hooks[event];
  }
}

function addCursor(data, command) {
  if (data.version === undefined) data.version = 1;
  if (!data.hooks || typeof data.hooks !== "object" || Array.isArray(data.hooks)) data.hooks = {};
  for (const event of CURSOR_EVENTS) {
    if (!Array.isArray(data.hooks[event])) data.hooks[event] = [];
    data.hooks[event].push({ command });
  }
}

function writeConfig(file, data) {
  // dotfiles 管理などで設定ファイルが symlink なら、リンクを壊さず実体を書き換える
  let target = file;
  try {
    target = fs.realpathSync(file);
  } catch {
    target = file;
  }
  fs.mkdirSync(path.dirname(target), { recursive: true });
  const tmp = `${target}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, `${JSON.stringify(data, null, 2)}\n`);
  fs.renameSync(tmp, target);
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  let config;
  try {
    config = readConfig(opts.file);
  } catch (err) {
    process.stderr.write(`hook-config: cannot read ${opts.file}: ${err.message}\n`);
    process.exit(1);
  }
  if (opts.action === "uninstall" && !config.exists) return;
  const data = config.data;
  const before = JSON.stringify(data);
  if (opts.host === "claude") {
    removeClaude(data);
    if (opts.action === "install") {
      addClaude(data, opts.command);
      addClaudeEnv(data);
    } else {
      removeClaudeEnv(data);
    }
  } else {
    removeCursor(data);
    if (opts.action === "install") addCursor(data, opts.command);
  }
  // 中身が変わらないときは書かない（整形もし直さない）
  if (config.exists && JSON.stringify(data) === before) return;
  writeConfig(opts.file, data);
  process.stdout.write(`${opts.action === "install" ? "registered" : "unregistered"} ${opts.host} hooks in ${opts.file}\n`);
}

main();
