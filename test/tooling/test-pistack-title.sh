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
  eq(titles, [`${BASE} · ichy-review`], "agent_settled keeps the last skill in the title");
  eq(h.turn_start, undefined, "turn_start is not needed (pi does not rewrite the title there)");
}

// 1b. 終了後の通常の run でも直近のスキル名を残す（別の pistack スキルで差し替わる）
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.agent_settled({}, ctx);
  await h.input({ text: "続きを実装して", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), `${BASE} · ichy-review`, "a plain run does not clear the last skill");
  eq(titles.length, 2, "a plain run re-applies the active skill once");
  await h.input({ text: "/skill:ichy-fix", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), `${BASE} · ichy-fix`, "another pistack skill replaces the last one");
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), `${BASE} · ichy-fix`, "the replacement also survives agent_settled");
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

// 4b. 同じスキルの steer でも 1 回付け直す（run 中の外部巻き戻しを復帰する）
{
  const { ctx, titles } = makeCtx({ idle: false });
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  ctx.ui.setTitle(BASE);
  const before = titles.length;
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  eq(titles.length - before, 1, "steering the same skill redraws once");
  eq(titles.at(-1), `${BASE} · ichy-review`, "steering the same skill restores the title");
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
  eq(titles.at(-1), `π - s1 - ${path.basename(repo)} · ichy-review`, "settling keeps the renamed title with the last skill");
}

// 8. session_shutdown は状態を捨てて既定タイトルへ戻す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.session_shutdown({}, ctx);
  eq(titles.at(-1), BASE, "session_shutdown restores pi base title");
  await h.agent_start({}, ctx);
  eq(titles.at(-1), BASE, "after shutdown a plain agent_start stays on base");
}

// 9. 外部がタイトルを base に戻しても、次の run 開始で直近のスキル名に復帰する
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  ctx.ui.setTitle(BASE);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), `${BASE} · ichy-review`, "agent_start restores the active skill after an external rewind");
}

// 10. session_shutdown の後に別スキルを再び出せる
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.session_shutdown({}, ctx);
  await h.input({ text: "/skill:ichy-fix", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), `${BASE} · ichy-fix`, "a skill after session_shutdown is shown again");
}

// 11. 同じ /skill: を連続で投げると、run ごとに 1 回ずつ付け直す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [FIX]);
  const before = titles.length;
  await h.input({ text: "/skill:ichy-fix", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.input({ text: "/skill:ichy-fix", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.length - before, 2, "repeating the same skill command redraws once per run");
  eq(titles.at(-1), `${BASE} · ichy-fix`, "the repeated skill command keeps the same skill");
}

// 12. 予約はあるが対象スキルが未ロードなら、直前のスキル名を消さない
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const before = titles.length;
  await h.input({ text: "/skill:gsd-plan", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.length - before, 1, "an unloaded pending skill redraws the previous title once");
  eq(titles.at(-1), `${BASE} · ichy-review`, "an unloaded skill command keeps the previous skill");
}

// 13. スキル未実行の session_info_changed はタイトルを書かない
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.session_info_changed({}, ctx);
  eq(titles, [], "session_info_changed with no active skill does not write");
}

// 14. スキル未実行で settled → 通常入力 → agent_start を通しても書かない
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.agent_settled({}, ctx);
  await h.input({ text: "hello", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles, [], "settled then a plain run with no active skill does not write");
}

// 拡張由来の入力が挟まると idle の予約は消える
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.input({ text: "x", source: "extension" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles, [], "an extension input between reservation and run cancels the reservation");
}
// skills が配列でないときは loaded だけ空にし、active は直近表示として残す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const before = titles.length;
  await loaded(h, ctx, undefined);
  await h.agent_start({}, ctx);
  eq(titles.length - before, 1, "non-array skills keep redrawing the sticky active skill");
  eq(titles.at(-1), `${BASE} · ichy-review`, "active survives when loaded is cleared");
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  eq(titles.length, before + 1, "start() ignores names no longer in loaded");
}
// 既に別スキルが出ているときの non-idle steer
{
  const { ctx, titles } = makeCtx({ idle: false });
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.input({ text: "/skill:ichy-fix", source: "interactive" }, ctx);
  eq(titles, [`${BASE} · ichy-review`, `${BASE} · ichy-fix`], "non-idle steer switches from one skill to another");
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
