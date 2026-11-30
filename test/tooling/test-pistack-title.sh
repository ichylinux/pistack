#!/usr/bin/env bash
# extensions/pistack-title.ts のタイトル切替ロジックの回帰テスト。
# pi は起動せず、`pi.on(...)` のハンドラをスタブで直接駆動する（node 22.6+ が必要）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
EXT="$ROOT/extensions/pistack-title.ts"

fail() {
  echo "test-pistack-title: FAIL: $*" >&2
  exit 1
}

[[ -f "$EXT" ]] || fail "missing $EXT"
command -v node >/dev/null 2>&1 || fail "node is required (node 22.6+ with TypeScript stripping)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/harness.mjs" <<'JS'
import path from "node:path";
import { pathToFileURL } from "node:url";

const [extPath, repo] = process.argv.slice(2);
const factory = (await import(pathToFileURL(extPath).href)).default;
const REVIEW = { name: "ichy-review", filePath: path.join(repo, "skills/ichy-review/SKILL.md") };
const FIX = { name: "ichy-fix", filePath: path.join(repo, "skills/ichy-fix/SKILL.md") };
const MODE = { name: "ichy-mode", filePath: path.join(repo, "skills/ichy-mode/SKILL.md") };

let failures = 0;
let passed = 0;

function eq(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) {
    failures++;
    console.error(`FAIL ${label}\n  expected: ${e}\n  actual:   ${a}`);
    return;
  }
  passed++;
}

function makeCtx({ hasUI = true, cwd = repo, session = undefined, idle = true } = {}) {
  const titles = [];
  const ctx = {
    hasUI,
    cwd,
    isIdle: () => idle,
    sessionManager: { getCwd: () => cwd, getSessionName: () => session },
    ui: { setTitle: (title) => titles.push(title) },
  };
  return { ctx, titles, setSession: (name) => (ctx.sessionManager.getSessionName = () => name) };
}

function makeExt() {
  const handlers = {};
  factory({ on: (name, fn) => (handlers[name] = fn) });
  return handlers;
}

async function loaded(handlers, ctx, skills) {
  await handlers.before_agent_start({ type: "before_agent_start", systemPromptOptions: { skills } }, ctx);
}

const BASE = `π - ${path.basename(repo)}`;

// 1. 明示起動: idle の input では出さず、run が始まってから出す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await h.input({ text: "/skill:ichy-review 対象", source: "interactive" }, ctx);
  eq(titles, [], "idle input must not set the title");
  // 実際の順序は input → before_agent_start → agent_start（最初のプロンプトも同じ）
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.agent_start({}, ctx);
  eq(titles, [`${BASE} · ichy-review`], "agent_start promotes the pending skill");
  await h.agent_settled({}, ctx);
  eq(titles, [`${BASE} · ichy-review`, BASE], "agent_settled restores the base title");
  eq(h.turn_start, undefined, "turn_start is not needed (pi does not rewrite the title there)");
}

// 2. 起動しなかった入力では出ない（認証エラー・後続拡張の handled など）
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_settled({}, ctx);
  eq(titles, [], "a prompt that never starts must not leave the skill in the title");
}

// 3. 対象外の入力
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  for (const text of ["/skill:foo", "/skill:gsd-plan", "  /skill:ichy-review", "review"]) {
    await h.input({ text, source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
  }
  eq(titles, [], "unknown skills, gsd skills, leading spaces and plain text must not match");
}
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "extension" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles, [], "messages injected by extensions must not match");
}
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, []); // スキルがリンクされていないセッション
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles, [], "skills that are not loaded in this session must not match");
}

// 4. steer / followUp は今の run に届くので即時反映
{
  const { ctx, titles } = makeCtx({ idle: false });
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive", streamingBehavior: "steer" }, ctx);
  eq(titles, [`${BASE} · ichy-review`], "steered skill commands apply immediately");
}

// 5. 暗黙起動: read が成功したときだけ、ロード済みの SKILL.md に一致したら出す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX, MODE]);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-review/SKILL.md" } }, ctx);
  eq(titles, [`${BASE} · ichy-review`], "a successful read of a loaded SKILL.md starts the title");
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-fix/SKILL.md" } }, ctx);
  eq(titles.at(-1), `${BASE} · ichy-fix`, "reading another loaded SKILL.md switches the title");
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-fix/SKILL.md" } }, ctx);
  eq(titles.length, 2, "reading the same SKILL.md again does not redraw");
}
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.tool_result({ toolName: "read", isError: true, input: { path: "skills/ichy-review/SKILL.md" } }, ctx);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-mode/SKILL.md" } }, ctx);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "/etc/hostname" } }, ctx);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/does-not-exist/SKILL.md" } }, ctx);
  eq(titles, [], "failed reads, unloaded skills and non-skill files must not match");
  eq(h.tool_call, undefined, "tool_call must not be used (it fires before the read succeeds)");
}
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills\\ichy-review\\SKILL.md" } }, ctx);
  eq(titles, [`${BASE} · ichy-review`], "windows-style separators resolve to the same file");
}

// 6. UI が無いモード（--mode text の子）では何もしない
{
  const { ctx, titles } = makeCtx({ hasUI: false });
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-review/SKILL.md" } }, ctx);
  await h.agent_settled({}, ctx);
  eq(titles, [], "no setTitle calls without a UI");
}

// 7. セッション名を含むベースタイトルと /name の再適用
{
  const { ctx, titles, setSession } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), `${BASE} · ichy-review`, "unnamed session keeps the plain base");
  setSession("s1");
  await h.session_info_changed({}, ctx);
  eq(titles.at(-1), `π - s1 - ${path.basename(repo)} · ichy-review`, "session_info_changed re-applies with the new name");
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), `π - s1 - ${path.basename(repo)}`, "settling restores the renamed base");
}

// 8. session_shutdown は状態だけ捨てる（タイトルは書かない）
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.session_shutdown({}, ctx);
  await h.agent_start({}, ctx);
  eq(titles, [], "session_shutdown clears state without writing the title");
}

if (failures > 0) {
  console.error(`pistack-title: ${failures} failed, ${passed} passed`);
  process.exit(1);
}
console.log(`pistack-title: ${passed} assertions passed`);
JS

run_harness() { # <node-args...>
  if ! node "$@" "$tmp/harness.mjs" "$EXT" "$ROOT"; then
    fail "node $(node --version) could not run the harness (node 22.6+ with TypeScript stripping is required)"
  fi
}

# 空配列の "${arr[@]}" は bash 3.2 + set -u でエラーになるので、配列を使わず分岐する
if node --experimental-strip-types -e '0' >/dev/null 2>&1; then
  run_harness --experimental-strip-types
else
  run_harness
fi

echo "test-pistack-title: OK"
