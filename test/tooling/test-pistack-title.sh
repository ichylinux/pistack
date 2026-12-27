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

readme_section="$(awk '
  /^## pistack スキルの表示$/ { f = 1; next }
  /^## / && f { exit }
  f { print }
' "$ROOT/README.md")"
[[ "$readme_section" == *"● π - pistack"* ]] || fail "README running mark example missing"
[[ "$readme_section" == *"✓ π - pistack"* ]] || fail "README waiting mark example missing"
[[ "$readme_section" == *"? π - pistack"* ]] || fail "README question mark example (pi) missing"
[[ "$readme_section" == *"? CC - pistack"* ]] || fail "README question mark example (CC) missing"
readme_en_section="$(awk '
  /^## Skill display in the title$/ { f = 1; next }
  /^## / && f { exit }
  f { print }
' "$ROOT/README.en.md")"
[[ "$readme_en_section" == *"? π - pistack"* ]] || fail "README.en question mark example (pi) missing"
[[ "$readme_en_section" == *"? CC - pistack"* ]] || fail "README.en question mark example (CC) missing"
for section in "$readme_section" "$readme_en_section"; do
  [[ "$section" == *'▶ login-review · ichy-review opus'* ]] || fail "README slug example (CC) missing"
  [[ "$section" == *'▶ login-review · ichy-execute cursor/grok-4.7@500k high'* ]] || fail "README slug example (pi) missing"
done
idle_line_en="$(printf '%s\n' "$readme_en_section" | grep -F 'no skill run yet' || true)"
[[ -n "$idle_line_en" ]] || fail "README.en idle title line missing"
[[ "$idle_line_en" != *"●"* && "$idle_line_en" != *"✓"* && "$idle_line_en" != "?"* ]] ||
  fail "README.en idle title must not carry a status mark"
grep -qF 'ユーザの答えを待ってターンを終えるときは、質問をメッセージの最後に置く。' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode must end a waiting turn with the question"
grep -qF '選択肢が無いときは、必ず `？` で終わる疑問文で終える（例: `進めてよいですか？`、`PR の URL は何ですか？`）。' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode must end a question without choices with a question mark"
idle_line="$(printf '%s\n' "$readme_section" | grep -F 'スキル未実行' || true)"
[[ -n "$idle_line" ]] || fail "README idle title line missing"
[[ "$idle_line" != *"●"* && "$idle_line" != *"✓"* && "$idle_line" != "?"* ]] || fail "README idle title must not carry a status mark"
[[ "$readme_section" == *"起動前のタイトル"* ]] || fail "README pre-pi title restore missing"
[[ "$readme_section" == *"対応しない端末"* ]] || fail "README unsupported-terminal behavior missing"
title_doc="$(cat "$ROOT/docs/title.md")"
[[ "$title_doc" == *"CSI 22 t"* ]] || fail "docs/title.md CSI 22 t missing"
[[ "$title_doc" == *"CSI 23 t"* ]] || fail "docs/title.md CSI 23 t missing"
for doc in docs/title.md docs/title.en.md; do
  grep -qF '.pistack/tmp/titles/' "$ROOT/$doc" || fail "$doc slug file path missing"
done
# 記号の意味の表は、タイトルの例と実装の箇条書きより先に置き、状態と行動の欄を埋める
check_mark_table() { # <section> <label>
  local mark
  for mark in '●' '▶' '?' '✓'; do
    awk -v mark="$mark" '
      /^```/ || /^- / { exit }
      index($0, "| `" mark "` |") == 1 {
        n = split($0, c, "|")
        gsub(/ /, "", c[3]); gsub(/ /, "", c[4])
        if (n == 5 && c[3] != "" && c[4] != "") found = 1
      }
      END { exit !found }
    ' <<<"$1" || fail "$2: no state and action for $mark before the examples"
  done
  [[ "$1" == *"▶ π - pistack"* ]] || fail "$2: autonomous example (pi) missing"
  [[ "$1" == *"▶ CC - pistack"* ]] || fail "$2: autonomous example (CC) missing"
}
check_mark_table "$readme_section" README
check_mark_table "$readme_en_section" README.en
command -v node >/dev/null 2>&1 || fail "node is required (node 22.6+ with TypeScript stripping)"

tmp="$(mktemp -d)"
itest_pid=""
cleanup_tmp() {
  if [[ -n "$itest_pid" ]]; then
    kill -TERM "$itest_pid" 2>/dev/null || true
    wait "$itest_pid" 2>/dev/null || true
  fi
  rm -rf "$tmp"
}
trap cleanup_tmp EXIT

cat >"$tmp/harness.mjs" <<'JS'
import path from "node:path";
import { pathToFileURL } from "node:url";
import { mock } from "node:test";
import { EventEmitter } from "node:events";
import fs from "node:fs";
import { mkdtempSync, realpathSync, rmSync, unlinkSync, utimesSync, writeFileSync } from "node:fs";
import os from "node:os";

const nodeParts = process.versions.node.split(".");
const nodeMajor = Number(nodeParts[0]);
const nodeMinor = Number(nodeParts[1]);
if (
  process.env.PISTACK_TITLE_FORCE_BOOT === "1" ||
  nodeMajor < 22 ||
  (nodeMajor === 22 && nodeMinor < 6)
) {
  process.exit(2);
}

let realpathCalls = 0;
let readCalls = 0;
let statCalls = 0;
let readdirCalls = 0;
const realpathSyncOriginal = fs.realpathSync;
const readFileSyncOriginal = fs.readFileSync;
const statSyncOriginal = fs.statSync;
const readdirSyncOriginal = fs.readdirSync;
mock.method(fs, "realpathSync", function (...args) {
  realpathCalls += 1;
  return realpathSyncOriginal.apply(this, args);
});
mock.method(fs, "readFileSync", function (...args) {
  readCalls += 1;
  return readFileSyncOriginal.apply(this, args);
});
mock.method(fs, "statSync", function (...args) {
  statCalls += 1;
  return statSyncOriginal.apply(this, args);
});
mock.method(fs, "readdirSync", function (...args) {
  readdirCalls += 1;
  return readdirSyncOriginal.apply(this, args);
});

const [extPath, repo] = process.argv.slice(2);
process.env.ICHY_MODE_TITLE_STATE = path.join(os.tmpdir(), `pistack-title-harness-${process.pid}-absent`);
try { unlinkSync(process.env.ICHY_MODE_TITLE_STATE); } catch {}

function stateKeySession(sessionId) {
  if (sessionId) return sessionId;
  if (process.env.PI_SESSION_ID) return process.env.PI_SESSION_ID;
  try {
    return realpathSync(process.cwd());
  } catch {
    return process.cwd();
  }
}

function defaultStatePath(sessionId) {
  const root = path.dirname(path.dirname(realpathSync(extPath)));
  let tmp = process.env.TMPDIR ?? "";
  while (tmp.endsWith("/")) tmp = tmp.slice(0, -1);
  if (!tmp) tmp = "/tmp";
  const key = `${root}/${stateKeySession(sessionId)}`.split("/").join("_").split(":").join("_");
  return path.join(tmp, `pistack-subagent-title-${key}`);
}

function defaultStatePathFor(cwd) {
  const root = path.dirname(path.dirname(realpathSync(extPath)));
  let tmp = process.env.TMPDIR ?? "";
  while (tmp.endsWith("/")) tmp = tmp.slice(0, -1);
  if (!tmp) tmp = "/tmp";
  let id = cwd;
  try {
    id = realpathSync(cwd);
  } catch {
    id = cwd;
  }
  const key = `${root}/${id}`.split("/").join("_").split(":").join("_");
  return path.join(tmp, `pistack-subagent-title-${key}`);
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// 高負荷では sleep の復帰が期限を越え、拡張の tick が一度も走らないうちに時間切れになる。
// 期限に加えて最低のポーリング回数を満たすまで打ち切らない。
async function waitUntil(pred, timeoutMs = 1500) {
  // Date.now を止めるケースがあるので、期限は performance.now で測る。
  const start = performance.now();
  for (let polls = 1; ; polls += 1) {
    if (pred()) return true;
    if (polls >= 10 && performance.now() - start >= timeoutMs) return false;
    await sleep(20);
  }
}
let factory;
try {
  factory = (await import(pathToFileURL(extPath).href)).default;
} catch (err) {
  console.error(err);
  process.exit(2);
}
const REVIEW = { name: "ichy-review", filePath: path.join(repo, "skills/ichy-review/SKILL.md") };
const ADR = { name: "ichy-adr", filePath: path.join(repo, "skills/ichy-adr/SKILL.md") };
const FIX = { name: "ichy-fix", filePath: path.join(repo, "skills/ichy-fix/SKILL.md") };
const MODE = { name: "ichy-mode", filePath: path.join(repo, "skills/ichy-mode/SKILL.md") };

let failures = 0;
let passed = 0;
const titleOps = [];
let titleOrder = null;
const stdoutWrite = process.stdout.write.bind(process.stdout);
process.stdout.write = function (chunk, encoding, cb) {
  const text = typeof chunk === "string" ? chunk : Buffer.isBuffer(chunk) ? chunk.toString("utf8") : "";
  if (text === "\x1b[22t" || text === "\x1b[23t") {
    titleOps.push(text);
    if (titleOrder) titleOrder.push(text);
    const done = typeof encoding === "function" ? encoding : cb;
    if (typeof done === "function") done();
    return true;
  }
  return stdoutWrite(chunk, encoding, cb);
};

if (process.env.PISTACK_TITLE_FORCE_ASSERT === "1") {
  failures += 1;
  console.error("FAIL forced assertion");
  console.error(`pistack-title: ${failures} failed, ${passed} passed`);
  process.exit(1);
}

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

function makeCtx({ hasUI = true, cwd = repo, session = undefined, idle = true, sessionId = undefined, model = undefined, thinkingLevel = undefined } = {}) {
  const titles = [];
  const ctx = {
    hasUI,
    cwd,
    model,
    thinkingLevel,
    isIdle: () => idle,
    sessionManager: {
      getCwd: () => cwd,
      getSessionName: () => session,
      // pi は拡張の process.env に PI_SESSION_ID を入れない。セッション id は ctx から取る。
      getSessionId: () => sessionId ?? "",
    },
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
const MARK_RUNNING = "\u25cf";
const MARK_AUTONOMOUS = "\u25b6";
const MARK_WAITING = "\u2713";
function runningTitle(body) {
  return `${MARK_RUNNING} ${body}`;
}
function autonomousTitle(body) {
  return `${MARK_AUTONOMOUS} ${body}`;
}
function waitingTitle(body) {
  return `${MARK_WAITING} ${body}`;
}

// 19. dispatch.sh が既定パスへ書いたファイルを、拡張が同じパスで読む
// 実ホスト同様、拡張側のプロセスには PI_SESSION_ID を渡さない。
if (process.env.PISTACK_TITLE_E2E === "1") {
  delete process.env.ICHY_MODE_TITLE_STATE;
  const { ctx, titles } = makeCtx({ sessionId: process.env.PISTACK_TITLE_E2E_SESSION || "" });
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const expected = autonomousTitle(`${BASE} · ${process.env.PISTACK_TITLE_E2E_TITLE}`);
  const visible = await waitUntil(() => titles.at(-1) === expected, 5000);
  eq(visible, true, `dispatch default state path drives the title (${expected})`);
  if (failures > 0) {
    console.error(`pistack-title: ${failures} failed, ${passed} passed`);
    process.exit(1);
  }
  console.log(`pistack-title: ${passed} assertions passed (dispatch integration)`);
  process.exit(0);
}

// tick は実パスを解決せず、状態ファイルは mtime / size が変わったときだけ読む。
// AC-011: 並列の子が書く <base>-<run id> を読む。基のファイルが無くても表示する。
{
  const runTmp = mkdtempSync(path.join(os.tmpdir(), "pistack-title-run-"));
  const savedTmpRun = process.env.TMPDIR;
  process.env.TMPDIR = runTmp;
  delete process.env.ICHY_MODE_TITLE_STATE;
  delete process.env.PI_SESSION_ID;
  const runBase = defaultStatePathFor(repo);
  const runState = `${runBase}-run1`;
  try {
    const { ctx, titles } = makeCtx({ sessionId: "" });
    const h = makeExt();
    await loaded(h, ctx, [MODE]);
    await h.session_start({}, ctx);
    await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
    writeFileSync(runState, "ichy-execute\nimplementer_pool #1\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute implementer_pool #1`)),
      true,
      "a per-run state file <base>-<run id> drives the title",
    );
    await h.session_shutdown({}, ctx);
  } finally {
    try { unlinkSync(runState); } catch {}
    rmSync(runTmp, { recursive: true, force: true });
    if (savedTmpRun === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = savedTmpRun;
  }
}

if (process.env.PISTACK_TITLE_IO_COUNT === "1") {
  const ioTmp = mkdtempSync(path.join(os.tmpdir(), "pistack-title-io-"));
  const savedTmp = process.env.TMPDIR;
  process.env.TMPDIR = ioTmp;
  delete process.env.ICHY_MODE_TITLE_STATE;
  delete process.env.PI_SESSION_ID;
  const state = defaultStatePathFor(repo);
  try {
    const { ctx, titles } = makeCtx({ sessionId: "" });
    const h = makeExt();
    await loaded(h, ctx, [MODE]);
    await h.session_start({}, ctx);
    await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
    realpathCalls = 0;
    readCalls = 0;
    statCalls = 0;
    await sleep(250);
    eq(statCalls > 0, true, "ticks stat the state path");
    eq(realpathCalls, 0, "a tick does not call realpathSync");
    eq(readCalls, 0, "a missing state file is not read");
    writeFileSync(state, "ichy-execute\ncursor/once high\n");
    const firstReads = readCalls;
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/once high`)),
      true,
      "overlay appears after the state file is written",
    );
    eq(readCalls - firstReads, 1, "the first mtime change is read once");
    const held = readCalls;
    const heldRealpath = realpathCalls;
    await sleep(250);
    eq(readCalls, held, "an unchanged mtime is not read again");
    eq(realpathCalls, heldRealpath, "later ticks still do not call realpathSync");
    writeFileSync(state, "ichy-execute\ncursor/twice high\n");
    const secondReads = readCalls;
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/twice high`)),
      true,
      "a later mtime change updates the title",
    );
    eq(readCalls - secondReads, 1, "the next mtime change is read once");
  } finally {
    try { unlinkSync(state); } catch {}
    rmSync(ioTmp, { recursive: true, force: true });
    if (savedTmp === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = savedTmp;
  }
  if (failures > 0) {
    console.error(`pistack-title: ${failures} failed, ${passed} passed`);
    process.exit(1);
  }
  console.log(`pistack-title: ${passed} assertions passed (io count)`);
  process.exit(0);
}

// AC-004: 一時ディレクトリに無関係なファイルがたくさんあっても、tick は毎回 readdir しない。
// 並列の子の <base>-<run id> は従来どおり表示に反映する。
if (process.env.PISTACK_TITLE_DIR_COST === "1") {
  const manyTmp = mkdtempSync(path.join(os.tmpdir(), "pistack-title-many-"));
  const savedTmpMany = process.env.TMPDIR;
  process.env.TMPDIR = manyTmp;
  delete process.env.ICHY_MODE_TITLE_STATE;
  delete process.env.PI_SESSION_ID;
  const FILE_COUNT = 2000;
  for (let i = 0; i < FILE_COUNT; i += 1) {
    writeFileSync(path.join(manyTmp, `unrelated-${String(i).padStart(5, "0")}`), "");
  }
  const manyBase = defaultStatePathFor(repo);
  const manyRunState = `${manyBase}-run1`;
  try {
    const { ctx, titles } = makeCtx({ sessionId: "" });
    const h = makeExt();
    await loaded(h, ctx, [MODE]);
    await h.session_start({}, ctx);
    await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
    // 定期再列挙を止め、以後の反映が監視イベントだけに依るようにする。
    const frozenAt = Date.now();
    let nowMs = frozenAt;
    const clock = mock.method(Date, "now", () => nowMs);
    await sleep(120);
    readdirCalls = 0;
    await sleep(300);
    eq(readdirCalls, 0, "ticks do not list a large unchanged state directory");
    writeFileSync(manyRunState, "ichy-execute\ncursor/many high\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/many high`)),
      true,
      "a per-run state file in a large directory still drives the title",
    );
    eq(readdirCalls <= 2, true, `the large directory is listed only on change (got ${readdirCalls})`);
    const listedAfterAdd = readdirCalls;
    unlinkSync(manyRunState);
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-mode`)),
      true,
      "removing the per-run state file restores the parent title",
    );
    eq(
      readdirCalls - listedAfterAdd <= 2,
      true,
      `removing the per-run file does not start per-tick listing (got ${readdirCalls - listedAfterAdd})`,
    );
    await h.session_shutdown({}, ctx);

    // 監視できない環境。Date.now は止めたままなので、定期再列挙では反映されない。
    for (const mode of ["throw", "error"]) {
      let watcher = null;
      let watchCalls = 0;
      let closeCalls = 0;
      const watch = mock.method(fs, "watch", () => {
        watchCalls += 1;
        if (mode === "throw") throw Object.assign(new Error("watch limit"), { code: "ENOSPC" });
        // イベントを一切届けない watcher。
        watcher = new EventEmitter();
        watcher.close = () => { closeCalls += 1; };
        watcher.unref = () => {};
        return watcher;
      });
      try {
        const broken = makeCtx({ sessionId: "" });
        const b = makeExt();
        await loaded(b, broken.ctx, [MODE]);
        await b.session_start({}, broken.ctx);
        await b.input({ text: "/skill:ichy-mode", source: "interactive" }, broken.ctx);
        await b.agent_start({}, broken.ctx);
        eq(watchCalls, 1, `fs.watch is attempted (${mode})`);
        if (mode === "error") {
          let thrown = null;
          try {
            watcher.emit("error", Object.assign(new Error("watch failed"), { code: "EMFILE" }));
          } catch (err) {
            thrown = err.message;
          }
          eq(thrown, null, "a watcher error is handled");
          eq(closeCalls, 1, "a failed watcher is closed");
        }
        writeFileSync(manyRunState, "ichy-execute\ncursor/many high\n");
        eq(
          await waitUntil(() => broken.titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/many high`)),
          true,
          `a per-run state file drives the title without a watcher (${mode})`,
        );
        eq(watchCalls, 1, `a failed watcher is not restarted (${mode})`);
        await b.session_shutdown({}, broken.ctx);
        unlinkSync(manyRunState);
      } finally {
        watch.mock.restore();
      }
    }
    // 監視は生きているがイベントも error も届かない場合は、定期再列挙だけが検出する。
    {
      let watchCalls = 0;
      const watch = mock.method(fs, "watch", () => {
        watchCalls += 1;
        const watcher = new EventEmitter();
        watcher.close = () => {};
        watcher.unref = () => {};
        return watcher;
      });
      try {
        const quiet = makeCtx({ sessionId: "" });
        const q = makeExt();
        await loaded(q, quiet.ctx, [MODE]);
        await q.session_start({}, quiet.ctx);
        await q.input({ text: "/skill:ichy-mode", source: "interactive" }, quiet.ctx);
        await q.agent_start({}, quiet.ctx);
        eq(watchCalls, 1, "fs.watch is started for the quiet watcher");
        writeFileSync(manyRunState, "ichy-execute\ncursor/many high\n");
        await sleep(150);
        eq(
          quiet.titles.at(-1),
          runningTitle(`${BASE} · ichy-mode`),
          "a missed watch event is not seen before the rescan interval",
        );
        nowMs += 1000;
        eq(
          await waitUntil(() => quiet.titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/many high`)),
          true,
          "a missed watch event is recovered by the periodic rescan",
        );
        await q.session_shutdown({}, quiet.ctx);
        unlinkSync(manyRunState);
      } finally {
        watch.mock.restore();
      }
    }
    clock.mock.restore();
  } finally {
    try { unlinkSync(manyRunState); } catch {}
    rmSync(manyTmp, { recursive: true, force: true });
    if (savedTmpMany === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = savedTmpMany;
  }
  if (failures > 0) {
    console.error(`pistack-title: ${failures} failed, ${passed} passed`);
    process.exit(1);
  }
  console.log(`pistack-title: ${passed} assertions passed (dir cost)`);
  process.exit(0);
}

if (process.env.PISTACK_TITLE_STACK === "1") {
  await runTitleStackCases();
  if (failures > 0) {
    console.error(`pistack-title: ${failures} failed, ${passed} passed`);
    process.exit(1);
  }
  console.log(`pistack-title: ${passed} assertions passed (title stack)`);
  process.exit(0);
}

// waitUntil はイベントループが期限を越えて止まっても条件を見直し、満たされない条件は失敗にする
{
  let done = false;
  setTimeout(() => (done = true), 60);
  const waiting = waitUntil(() => done, 40);
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 100);
  eq(await waiting, true, "waitUntil rechecks after the event loop stalls past the deadline");
  eq(await waitUntil(() => false, 40), false, "waitUntil gives up on a condition that never holds");
}

// 1. 明示起動: idle の input では出さず、run が始まってから出す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await h.input({ text: "/skill:ichy-review 対象", source: "interactive" }, ctx);
  eq(titles, [], "idle input must not set the title");
  // 実際の順序は input → before_agent_start → agent_start（最初のプロンプトも同じ）
  await loaded(h, ctx, [REVIEW, FIX]);
  await h.agent_start({}, ctx);
  eq(titles, [runningTitle(`${BASE} · ichy-review`)], "agent_start promotes the pending skill");
  await h.agent_settled({}, ctx);
  eq(
    titles,
    [runningTitle(`${BASE} · ichy-review`), waitingTitle(`${BASE} · ichy-review`)],
    "agent_settled keeps the last skill in the title",
  );
  eq(titles[0].codePointAt(0), 0x25cf, "the running mark is U+25CF");
  eq(titles[0].codePointAt(1), 0x20, "the running mark is followed by one space");
  eq(titles.at(-1).codePointAt(0), 0x2713, "the waiting mark is U+2713");
  eq(titles.at(-1).codePointAt(1), 0x20, "the waiting mark is followed by one space");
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
  const afterFirst = titles.length;
  await h.input({ text: "続きを実装して", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.length - afterFirst, 1, "a plain run re-applies the active skill once");
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), "a plain run shows the running mark");
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-review`), "a plain run does not clear the last skill");
  await h.input({ text: "/skill:ichy-fix", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-fix`), "another pistack skill replaces the last one");
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-fix`), "the replacement also survives agent_settled");
}

// 質問で終わった run は ?、報告・失敗・中断は ✓。次の run の開始で ● に戻る
const assistant = (text, extra = {}) => ({ role: "assistant", content: [{ type: "text", text }], ...extra });
const ASK_TEXT = "変更しました。\n\nコミットもしますか？";
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const askTitle = `? ${BASE} · ichy-review`;
  const cases = [
    ["question", [assistant(ASK_TEXT)], {}, askTitle],
    ["report", [assistant(ASK_TEXT), assistant("実装しました。")], {}, waitingTitle(`${BASE} · ichy-review`)],
    ["question before a tool result", [assistant(ASK_TEXT), { role: "toolResult", content: [] }], {}, askTitle],
    ["aborted run", [assistant(ASK_TEXT)], { aborted: true }, waitingTitle(`${BASE} · ichy-review`)],
    ["error message", [assistant(ASK_TEXT, { stopReason: "error" })], {}, waitingTitle(`${BASE} · ichy-review`)],
    ["aborted message", [assistant(ASK_TEXT, { stopReason: "aborted" })], {}, waitingTitle(`${BASE} · ichy-review`)],
    ["no messages", undefined, {}, waitingTitle(`${BASE} · ichy-review`)],
  ];
  for (const [label, messages, settled, expected] of cases) {
    const before = titles.length;
    await h.agent_end({ messages }, ctx);
    eq(titles.length, before, `${label}: agent_end does not write`);
    await h.agent_settled(settled, ctx);
    eq(titles.at(-1), expected, `${label}: settled mark`);
    await h.model_select({}, ctx);
    eq(titles.at(-1), expected, `${label}: model_select keeps the mark`);
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), `${label}: the next run shows the running mark`);
  }
  await h.session_shutdown({}, ctx);
}

// 拡張のダイアログの間は ?、終わると元の記号に戻る
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.ui_prompt_start({}, ctx);
  await h.ui_prompt_end({}, ctx);
  eq(titles, [], "a dialog without a skill does not write");
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const body = `${BASE} · ichy-review`;
  await h.ui_prompt_start({}, ctx);
  eq(titles.at(-1), `? ${body}`, "a dialog during a run");
  await h.ui_prompt_end({}, ctx);
  eq(titles.at(-1), runningTitle(body), "the run continues after the dialog");
  await h.agent_settled({}, ctx);
  await h.ui_prompt_start({}, ctx);
  eq(titles.at(-1), `? ${body}`, "a dialog after a report");
  await h.ui_prompt_end({}, ctx);
  eq(titles.at(-1), waitingTitle(body), "back to the completed mark");
  await h.agent_start({}, ctx);
  await h.agent_end({ messages: [assistant(ASK_TEXT)] }, ctx);
  await h.agent_settled({}, ctx);
  await h.ui_prompt_start({}, ctx);
  await h.ui_prompt_end({}, ctx);
  eq(titles.at(-1), `? ${body}`, "back to the question mark");

  await h.agent_start({}, ctx);
  const savedState = process.env.ICHY_MODE_TITLE_STATE;
  const state = path.join(os.tmpdir(), `pistack-title-dialog-${process.pid}`);
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\nsonnet\n");
    const child = `${BASE} · ichy-execute sonnet`;
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(child)), true, "overlay before the dialog");
    await h.ui_prompt_start({}, ctx);
    eq(titles.at(-1), `? ${child}`, "a dialog keeps the child's body");
    const held = titles.length;
    await sleep(150);
    eq(titles.length, held, "ticks do not rewrite the title during the dialog");
    await h.ui_prompt_end({}, ctx);
    eq(titles.at(-1), autonomousTitle(child), "the child's running mark returns");
  } finally {
    try { unlinkSync(state); } catch {}
    if (savedState === undefined) delete process.env.ICHY_MODE_TITLE_STATE;
    else process.env.ICHY_MODE_TITLE_STATE = savedState;
  }
  await h.ui_prompt_start({}, ctx);
  await h.session_shutdown({}, ctx);
  const closedAt = titles.length;
  await h.ui_prompt_end({}, ctx);
  await h.ui_prompt_start({}, ctx);
  eq(titles.length, closedAt, "dialog events after shutdown do not write");
}
{
  const { ctx, titles } = makeCtx({ hasUI: false });
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.ui_prompt_start({}, ctx);
  await h.ui_prompt_end({}, ctx);
  eq(titles, [], "no UI, no title");
  await h.session_shutdown({}, ctx);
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
  eq(titles, [runningTitle(`${BASE} · ichy-review`)], "steered skill commands apply immediately");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), "steering the same skill restores the title");
}

// 5. 暗黙起動: read が成功したときだけ、ロード済みの SKILL.md に一致したら出す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW, FIX, MODE]);
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-review/SKILL.md" } }, ctx);
  eq(titles, [runningTitle(`${BASE} · ichy-review`)], "a successful read of a loaded SKILL.md starts the title");
  await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-fix/SKILL.md" } }, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-fix`), "reading another loaded SKILL.md switches the title");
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
  eq(titles, [runningTitle(`${BASE} · ichy-review`)], "windows-style separators resolve to the same file");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), "unnamed session keeps the plain base");
  setSession("s1");
  await h.session_info_changed({}, ctx);
  eq(titles.at(-1), runningTitle(`π - s1 - ${path.basename(repo)} · ichy-review`), "session_info_changed re-applies with the new name");
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), waitingTitle(`π - s1 - ${path.basename(repo)} · ichy-review`), "settling keeps the renamed title with the last skill");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), "agent_start restores the active skill after an external rewind");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-fix`), "a skill after session_shutdown is shown again");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-fix`), "the repeated skill command keeps the same skill");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), "an unloaded skill command keeps the previous skill");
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
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), "active survives when loaded is cleared");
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
  eq(titles, [runningTitle(`${BASE} · ichy-review`), runningTitle(`${BASE} · ichy-fix`)], "non-idle steer switches from one skill to another");
}

// 15. 状態ファイルがある間だけ子のスキル名とモデルを出し、消えたら ichy-mode に戻す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-mode`), "ichy-mode is the sticky title before a child");
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-overlay`);
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/grok-4.7@500k high\n");
    const childTitle = autonomousTitle(`${BASE} · ichy-execute cursor/grok-4.7@500k high`);
    eq(await waitUntil(() => titles.at(-1) === childTitle), true, "state file switches the title to the child skill and model");
    const mid = titles.length;
    await h.agent_settled({}, ctx);
    eq(titles.length, mid, "agent_settled does not drop the dispatch overlay");
    eq(titles.at(-1), childTitle, "the overlay is still the child after settle");
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === waitingTitle(`${BASE} · ichy-mode`)), true, "removing the state file restores ichy-mode");
    writeFileSync(state, "ichy-fix\n\n");
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-fix inherit`)), true, "an empty model line is inherit");
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === waitingTitle(`${BASE} · ichy-mode`)), true, "clearing the empty model line restores ichy-mode");
    const before = titles.length;
    writeFileSync(state, "bad skill\ncursor/x high\n");
    await sleep(200);
    eq(titles.length, before, "a skill line with a space does not change the title");
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = path.join(os.tmpdir(), `pistack-title-harness-${process.pid}-absent`);
  }
}

// 15b. 状態ファイルが tick より先に現れたとき、agent_settled は子タイトルを1回だけ書く
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-mode`), "parent title is showing before the early state file");
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-settle-before-tick`);
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    const before = titles.length;
    await h.agent_settled({}, ctx);
    const childTitle = autonomousTitle(`${BASE} · ichy-execute cursor/x high`);
    eq(titles.length, before + 1, "agent_settled writes the child title once when the state file appears before the tick");
    eq(titles.at(-1), childTitle, "the title written before the tick is the running child title");
    await sleep(200);
    eq(titles.length, before + 1, "the following tick does not write the child title again");
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = path.join(os.tmpdir(), `pistack-title-harness-${process.pid}-absent`);
  }
}

// 16. UI が無いときは状態ファイルがあっても setTitle しない
{
  const { ctx, titles } = makeCtx({ hasUI: false });
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-noui`);
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/grok-4.7@500k high\n");
    await sleep(200);
    eq(titles, [], "no setTitle without a UI even if the state file exists");
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = path.join(os.tmpdir(), `pistack-title-harness-${process.pid}-absent`);
  }
}

// 17. session_shutdown のあとは状態ファイルを書いてもタイトルを変えない
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-shutdown`);
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/grok-4.7@500k high\n");
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/grok-4.7@500k high`)), true, "overlay is visible before shutdown");
    await h.session_shutdown({}, ctx);
    eq(titles.at(-1), BASE, "shutdown restores the base title while a dispatch file exists");
    const n = titles.length;
    unlinkSync(state);
    writeFileSync(state, "ichy-review\ncursor/other high\n");
    await sleep(250);
    eq(titles.length, n, "shutdown stops applying the state file");
    eq(titles.at(-1), BASE, "the title stays on the base after shutdown");
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = path.join(os.tmpdir(), `pistack-title-harness-${process.pid}-absent`);
  }
}

// 18. 環境変数が無いときは拡張と同じ既定パスを読む（TMPDIR で隔離する）
// key は process.env.PI_SESSION_ID ではなく ctx のセッション id である。
{
  const sessionId = `pistack-title-default-${process.pid}`;
  const { ctx, titles } = makeCtx({ sessionId });
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-mode`), "default-path case starts from ichy-mode");
  const dir = mkdtempSync(path.join(os.tmpdir(), "pistack-title-default-"));
  const savedTmp = process.env.TMPDIR;
  const savedSession = process.env.PI_SESSION_ID;
  process.env.TMPDIR = dir;
  // 実ホストでは拡張の環境に無い。あっても ctx の id と違えば使わない。
  process.env.PI_SESSION_ID = `env-session-${process.pid}`;
  delete process.env.ICHY_MODE_TITLE_STATE;
  const state = defaultStatePath(sessionId);
  try {
    writeFileSync(state, "ichy-retrospective\ninherit\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-retrospective inherit`)),
      true,
      "the default state path is read without ICHY_MODE_TITLE_STATE",
    );
    // 環境変数の key に書いても、ctx のセッション id を使うので読まない
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-mode`)), true, "removing the ctx-key file restores ichy-mode");
    const before = titles.length;
    writeFileSync(defaultStatePath(`env-session-${process.pid}`), "ichy-fix\ncursor/env high\n");
    await sleep(250);
    eq(titles.length, before, "the env PI_SESSION_ID key is ignored when ctx has a session id");
  } finally {
    for (const f of [state, defaultStatePath(`env-session-${process.pid}`)]) {
      try { unlinkSync(f); } catch {}
    }
    if (savedTmp === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = savedTmp;
    if (savedSession === undefined) delete process.env.PI_SESSION_ID;
    else process.env.PI_SESSION_ID = savedSession;
    process.env.ICHY_MODE_TITLE_STATE = path.join(os.tmpdir(), `pistack-title-harness-${process.pid}-absent`);
    try { rmSync(dir, { recursive: true, force: true }); } catch {}
    await waitUntil(() => titles.at(-1) === runningTitle(`${BASE} · ichy-mode`));
  }
}

// 18b. 別のセッション id の ctx は別の状態ファイルを見る
{
  const dir = mkdtempSync(path.join(os.tmpdir(), "pistack-title-sessions-"));
  const savedTmp = process.env.TMPDIR;
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.TMPDIR = dir;
  delete process.env.ICHY_MODE_TITLE_STATE;
  const a = makeCtx({ sessionId: `session-a-${process.pid}` });
  const b = makeCtx({ sessionId: `session-b-${process.pid}` });
  const ha = makeExt();
  const hb = makeExt();
  try {
    await loaded(ha, a.ctx, [MODE]);
    await ha.input({ text: "/skill:ichy-mode", source: "interactive" }, a.ctx);
    await ha.agent_start({}, a.ctx);
    await loaded(hb, b.ctx, [MODE]);
    await hb.input({ text: "/skill:ichy-mode", source: "interactive" }, b.ctx);
    await hb.agent_start({}, b.ctx);
    eq(defaultStatePath(`session-a-${process.pid}`) !== defaultStatePath(`session-b-${process.pid}`), true, "different ctx session ids give different state paths");
    writeFileSync(defaultStatePath(`session-a-${process.pid}`), "ichy-execute\ncursor/a high\n");
    eq(
      await waitUntil(() => a.titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/a high`)),
      true,
      "session a sees its own state file",
    );
    await sleep(250);
    eq(b.titles.at(-1), runningTitle(`${BASE} · ichy-mode`), "session b does not see session a's state file");
  } finally {
    for (const f of [defaultStatePath(`session-a-${process.pid}`), defaultStatePath(`session-b-${process.pid}`)]) {
      try { unlinkSync(f); } catch {}
    }
    if (savedTmp === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = savedTmp;
    if (saved === undefined) delete process.env.ICHY_MODE_TITLE_STATE;
    else process.env.ICHY_MODE_TITLE_STATE = saved;
    try { rmSync(dir, { recursive: true, force: true }); } catch {}
  }
}

// 19. 古い状態ファイルは無視し、既存の overlay も解除する
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-stale`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  const old = new Date(Date.now() - 7 * 60 * 60 * 1000);
  try {
    writeFileSync(state, "ichy-execute\ncursor/stale high\n");
    utimesSync(state, old, old);
    await sleep(250);
    eq(titles.at(-1), runningTitle(`${BASE} · ichy-mode`), "a stale state file does not change the title");
    writeFileSync(state, "ichy-execute\ncursor/fresh high\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/fresh high`)),
      true,
      "a fresh state file still overlays",
    );
    utimesSync(state, old, old);
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-mode`)),
      true,
      "an overlay ends when its state file becomes stale",
    );
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 20. overlay 中に active が変わったら、解除先は新しい active
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE, FIX]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-active`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/x high`)),
      true,
      "overlay starts on the child title",
    );
    await h.tool_result({ toolName: "read", isError: false, input: { path: "skills/ichy-fix/SKILL.md" } }, ctx);
    eq(titles.at(-1), autonomousTitle(`${BASE} · ichy-execute cursor/x high`), "the overlay stays while the state file exists");
    unlinkSync(state);
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-fix`)),
      true,
      "ending the overlay falls back to the current active skill",
    );
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 21. タイトルに端末制御文字を入れない
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-ctrl`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/x \u001b]0;pwned\u0007 high\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/x ]0;pwned high`)),
      true,
      "control bytes are stripped from the label",
    );
    eq(titles.at(-1).includes("\u001b"), false, "no ESC reaches setTitle");
    writeFileSync(state, "\u001bichy-fix\ncursor/y high\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-fix cursor/y high`)),
      true,
      "control bytes are stripped from the skill line",
    );
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 22. 3行目の期限を mtime より優先する
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-expiry`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  const old = new Date(Date.now() - 7 * 60 * 60 * 1000);
  const future = Math.floor(Date.now() / 1000) + 3600;
  const past = Math.floor(Date.now() / 1000) - 3600;
  try {
    // (a) 期限が未来なら、mtime が7時間前でも維持する
    writeFileSync(state, `ichy-execute\ncursor/future high\n${future}\n`);
    utimesSync(state, old, old);
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/future high`)),
      true,
      "a future expiry overrides a stale mtime",
    );
    // (b) 期限が過去なら、mtime が直近でも解除する
    writeFileSync(state, `ichy-execute\ncursor/past high\n${past}\n`);
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-mode`)),
      true,
      "a past expiry ends the overlay even with a fresh mtime",
    );
    // (c) 3行目が非数値なら mtime の6時間判定に落ちる
    writeFileSync(state, "ichy-execute\ncursor/nonnum high\nnot-a-number\n");
    utimesSync(state, old, old);
    await sleep(250);
    eq(titles.at(-1), autonomousTitle(`${BASE} · ichy-mode`), "a non-numeric expiry falls back to the stale mtime rule");
    writeFileSync(state, "ichy-execute\ncursor/nonnum high\nnot-a-number\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/nonnum high`)),
      true,
      "a non-numeric expiry with a fresh mtime still overlays",
    );
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 23. 所有者が自分でない状態ファイルは読まない
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-uid`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  const realGetuid = process.getuid;
  try {
    writeFileSync(state, "ichy-execute\ncursor/uid high\n");
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/uid high`)),
      true,
      "the owner's state file is read",
    );
    // 所有者だけを変える（chown には root が要るので uid 比較の入力を差し替える）
    process.getuid = () => realGetuid() + 1;
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-mode`)),
      true,
      "a state file owned by another uid is ignored",
    );
    process.getuid = realGetuid;
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-execute cursor/uid high`)),
      true,
      "the overlay returns when the uid matches again",
    );
  } finally {
    process.getuid = realGetuid;
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 24. 親タイトルは ctx.model と thinkingLevel から組み、settle 後も残す
{
  const model = { provider: "anthropic", id: "claude-sonnet-4-5" };
  const { ctx, titles } = makeCtx({ model, thinkingLevel: "high" });
  const h = makeExt();
  await loaded(h, ctx, [ADR]);
  await h.input({ text: "/skill:ichy-adr", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const body = `${BASE} · ichy-adr anthropic/claude-sonnet-4-5 high`;
  eq(titles.at(-1), runningTitle(body), "a skill run shows provider/model and effort");
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), waitingTitle(body), "agent_settled keeps the model in the title");
}

// 25. model が無い、または provider / id が空ならスキル名だけ
{
  const cases = [
    undefined,
    { provider: "", id: "claude" },
    { provider: "anthropic", id: "" },
    { provider: "  ", id: "claude" },
    { provider: "\u001b", id: "claude" },
    { provider: "anthropic", id: "\u0007" },
  ];
  for (const model of cases) {
    const { ctx, titles } = makeCtx({ model, thinkingLevel: "high" });
    const h = makeExt();
    await loaded(h, ctx, [REVIEW]);
    await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(`${BASE} · ichy-review`), `missing model parts fall back to the skill (${JSON.stringify(model)})`);
  }
}

// 26. thinkingLevel が空なら provider/model だけで、末尾に空白を残さない
{
  for (const thinkingLevel of ["", undefined]) {
    const { ctx, titles } = makeCtx({
      model: { provider: "cursor", id: "grok-4.7@500k" },
      thinkingLevel,
    });
    const h = makeExt();
    await loaded(h, ctx, [REVIEW]);
    await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
    const expected = runningTitle(`${BASE} · ichy-review cursor/grok-4.7@500k`);
    eq(titles.at(-1), expected, `empty thinking level omits the effort (${JSON.stringify(thinkingLevel)})`);
    eq(expected.endsWith(" "), false, "the model label has no trailing space");
  }
}

// 27. model_select と thinking_level_select は即時に書き直す
{
  const { ctx, titles } = makeCtx({
    model: { provider: "anthropic", id: "claude-sonnet-4-5" },
    thinkingLevel: "high",
  });
  const h = makeExt();
  await loaded(h, ctx, [ADR]);
  await h.input({ text: "/skill:ichy-adr", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const before = titles.length;
  ctx.model = { provider: "cursor", id: "grok-4.7@500k" };
  await h.model_select({ model: ctx.model, source: "set" }, ctx);
  eq(titles.length, before + 1, "model_select redraws once without agent_start");
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-adr cursor/grok-4.7@500k high`), "model_select shows the new model immediately");
  ctx.thinkingLevel = "low";
  await h.thinking_level_select({ level: "low" }, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-adr cursor/grok-4.7@500k low`), "thinking_level_select shows the new effort immediately");
}

// 28. 子の overlay が優先され、消えたら親のモデル付きタイトルに戻る
{
  const { ctx, titles } = makeCtx({
    model: { provider: "anthropic", id: "claude-sonnet-4-5" },
    thinkingLevel: "high",
  });
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-mode anthropic/claude-sonnet-4-5 high`), "the parent title includes the model before a child");
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-parent-model`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/grok-4.7@500k high\n");
    const childTitle = autonomousTitle(`${BASE} · ichy-execute cursor/grok-4.7@500k high`);
    eq(await waitUntil(() => titles.at(-1) === childTitle), true, "the overlay wins over the parent model");
    ctx.model = { provider: "cursor", id: "other" };
    await h.model_select({ model: ctx.model, source: "set" }, ctx);
    eq(titles.at(-1), childTitle, "model_select does not replace an active overlay");
    unlinkSync(state);
    eq(
      await waitUntil(() => titles.at(-1) === autonomousTitle(`${BASE} · ichy-mode cursor/other high`)),
      true,
      "ending the overlay restores the parent model title",
    );
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 29. 親タイトルのモデル文字列から制御文字を落とす
{
  const { ctx, titles } = makeCtx({
    model: { provider: "cur\u001bsor", id: "grok\u0007" },
    thinkingLevel: "hi\u001bgh",
  });
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(`${BASE} · ichy-review cursor/grok high`), "control bytes are stripped from the parent model");
  eq(titles.at(-1).includes("\u001b"), false, "no ESC from the parent model reaches setTitle");
  eq(titles.at(-1).includes("\u0007"), false, "no BEL from the parent model reaches setTitle");
}

// 30. settled 後の model_select は ✓ のままモデルだけ替える
{
  const { ctx, titles } = makeCtx({
    model: { provider: "anthropic", id: "claude-sonnet-4-5" },
    thinkingLevel: "high",
  });
  const h = makeExt();
  await loaded(h, ctx, [ADR]);
  await h.input({ text: "/skill:ichy-adr", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.agent_settled({}, ctx);
  ctx.model = { provider: "cursor", id: "grok-4.7@500k" };
  await h.model_select({ model: ctx.model, source: "set" }, ctx);
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-adr cursor/grok-4.7@500k high`), "model_select after settle keeps the waiting mark");
  ctx.thinkingLevel = "low";
  await h.thinking_level_select({ level: "low" }, ctx);
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-adr cursor/grok-4.7@500k low`), "thinking_level_select after settle keeps the waiting mark");
  eq(titles.at(-1).includes("\u0007"), false, "the waiting title has no BEL");
  eq(titles.at(-1).includes("\u001b"), false, "the waiting title has no ESC");
}

// 31. aborted の agent_settled でも末尾は待ちの親タイトルになる
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.agent_settled({ aborted: true }, ctx);
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-review`), "an aborted settle writes the waiting parent title");
}

// 32. settle のあと状態ファイルが現れると子の実行中タイトルになり、消えると待ちの親に戻る
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.agent_settled({}, ctx);
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-mode`), "the parent is waiting before a late state file");
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-after-settle`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    const childTitle = autonomousTitle(`${BASE} · ichy-execute cursor/x high`);
    eq(await waitUntil(() => titles.at(-1) === childTitle), true, "a state file after settle shows the running child title");
    unlinkSync(state);
    eq(
      await waitUntil(() => titles.at(-1) === waitingTitle(`${BASE} · ichy-mode`)),
      true,
      "removing the state file after settle restores the waiting parent title",
    );
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 自律走行: 子の起動から run が落ち着くまで ▶。次の run は ● から始まる
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  const savedState = process.env.ICHY_MODE_TITLE_STATE;
  const state = path.join(os.tmpdir(), `pistack-title-autonomous-${process.pid}`);
  process.env.ICHY_MODE_TITLE_STATE = state;
  const parent = `${BASE} · ichy-mode`;
  const child = `${BASE} · ichy-execute cursor/x high`;
  const runChild = async (label) => {
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(child)), true, `${label}: the child shows the autonomous mark`);
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(parent)), true, `${label}: the parent keeps it between children`);
  };
  try {
    await loaded(h, ctx, [MODE]);
    await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(parent), "a run without a child is not autonomous");
    await runChild("first child");
    eq(titles.at(-1).codePointAt(0), 0x25b6, "the autonomous mark is U+25B6");
    eq(titles.at(-1).codePointAt(1), 0x20, "the autonomous mark is followed by one space");
    await h.ui_prompt_start({}, ctx);
    eq(titles.at(-1), `? ${parent}`, "a dialog between children wins");
    await h.ui_prompt_end({}, ctx);
    eq(titles.at(-1), autonomousTitle(parent), "the autonomous mark returns after the dialog");
    await h.agent_end({ messages: [assistant("", { stopReason: "error" })] }, ctx);
    await h.agent_start({}, ctx);
    eq(titles.at(-1), autonomousTitle(parent), "a retry keeps the autonomous mark");
    await h.agent_end({ messages: [assistant("実装しました。")] }, ctx);
    await h.agent_settled({}, ctx);
    eq(titles.at(-1), waitingTitle(parent), "an autonomous run finishes");
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(parent), "the next run starts with the running mark");
    await runChild("second run");
    await h.agent_end({ messages: [assistant(ASK_TEXT)] }, ctx);
    await h.agent_settled({}, ctx);
    eq(titles.at(-1), `? ${parent}`, "an autonomous run ends with a question");
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(parent), "the answer starts with the running mark");
    await runChild("third run");
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(child)), true, "a child before the interrupt");
    await h.agent_settled({ aborted: true }, ctx);
    eq(await waitUntil(() => titles.at(-1) === runningTitle(child)), true, "a child left after an interrupt is not autonomous");
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === waitingTitle(parent)), true, "the interrupted run is finished");
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(parent), "the run after an interrupt starts with the running mark");

    // 中断では dispatch.sh が SIGKILL され、状態ファイルが残る。次の run の子とは扱わない
    await runChild("run before a leftover");
    const expiry = Math.floor(Date.now() / 1000) + 2;
    writeFileSync(state, `ichy-execute\ncursor/x high\n${expiry}\n`);
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(child)), true, "a child before the kill");
    await h.agent_settled({ aborted: true }, ctx);
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(child), "a leftover file does not make the next run autonomous");
    await sleep(120);
    eq(titles.at(-1), runningTitle(child), "the ticks keep the running mark for a leftover file");
    await sleep(Math.max(0, (expiry * 1000) - Date.now()));
    eq(await waitUntil(() => titles.at(-1) === runningTitle(parent)), true, "an expired leftover leaves the run not autonomous");
    await runChild("a new child after a leftover");

    // 残ったファイルを新しい子が書き直したら、期限切れを待たずに ▶ になる
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(child)), true, "a child before the second kill");
    await h.agent_settled({ aborted: true }, ctx);
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(child), "the second leftover is not autonomous");
    await sleep(20);
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(child)), true, "rewriting the leftover file starts the autonomous run");
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === autonomousTitle(parent)), true, "the rewritten child keeps the run autonomous");
    await h.session_shutdown({}, ctx);
  } finally {
    try { unlinkSync(state); } catch {}
    if (savedState === undefined) delete process.env.ICHY_MODE_TITLE_STATE;
    else process.env.ICHY_MODE_TITLE_STATE = savedState;
  }
}

// 自分でやるステップの開始の合図: run 中の bash の実行だけで ▶ になり、run が落ち着くと終わる
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  const parent = `${BASE} · ichy-mode`;
  const script = path.join(repo, "skills/ichy-mode/scripts/self-step-start.sh");
  const run = (command, toolName = "bash") =>
    h.tool_execution_start({ type: "tool_execution_start", toolCallId: "t", toolName, args: { command } }, ctx);
  await loaded(h, ctx, [MODE]);
  await run(`bash ${script}`);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  eq(titles.at(-1), runningTitle(parent), "the signal outside a run is ignored");
  for (const command of [
    `cat ${script}`, `grep -n x ${script}`, `echo bash ${script}`, `bash -n ${script}`, `bash ${script} x`,
    `bash ${script} && ls`, `ls; bash ${script}`, `bash ${script} > x`, `ls\nbash ${script}`, "bash self-step-start.sh", "", undefined,
  ]) {
    await run(command);
    eq(titles.at(-1), runningTitle(parent), `not a signal: ${command}`);
  }
  await run(`bash ${script}`, "write");
  eq(titles.at(-1), runningTitle(parent), "another tool is not a signal");
  await h.tool_execution_start({ type: "tool_execution_start", toolCallId: "t", toolName: "bash" }, ctx);
  eq(titles.at(-1), runningTitle(parent), "a call without args is not a signal");
  for (const command of [`bash ${script}`, script, `bash "${script}"`, `bash '${script}'`]) {
    await run(command);
    eq(titles.at(-1), autonomousTitle(parent), `the signal starts the autonomous run: ${command}`);
    const count = titles.length;
    await run(command);
    eq(titles.length, count, "a repeated signal changes nothing");
    await h.ui_prompt_start({}, ctx);
    eq(titles.at(-1), `? ${parent}`, "a dialog during the step wins");
    await h.ui_prompt_end({}, ctx);
    eq(titles.at(-1), autonomousTitle(parent), "the mark returns after the dialog");
    await h.agent_settled({}, ctx);
    eq(titles.at(-1), waitingTitle(parent), "the step finishes");
    await h.agent_start({}, ctx);
    eq(titles.at(-1), runningTitle(parent), "the run after the step starts with the running mark");
  }
}

// 33. active が無いまま overlay が出て消えると、記号なしの base に戻る
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await h.session_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-no-active`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    const childTitle = autonomousTitle(`${BASE} · ichy-execute cursor/x high`);
    eq(await waitUntil(() => titles.at(-1) === childTitle), true, "an overlay appears with no active skill");
    unlinkSync(state);
    eq(await waitUntil(() => titles.at(-1) === BASE), true, "removing that overlay restores the unmarked base title");
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// 34. settle 後の session_info_changed は待ちの記号のまま書き直す
{
  const { ctx, titles } = makeCtx();
  const h = makeExt();
  await loaded(h, ctx, [REVIEW]);
  await h.input({ text: "/skill:ichy-review", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  await h.agent_settled({}, ctx);
  const before = titles.length;
  await h.session_info_changed({}, ctx);
  eq(titles.length, before + 1, "session_info_changed after settle rewrites the title");
  eq(titles.at(-1), waitingTitle(`${BASE} · ichy-review`), "session_info_changed after settle keeps the waiting mark");
}

// 35. overlay 中の thinking_level_select は子の実行中タイトルを置き換えない
{
  const { ctx, titles } = makeCtx({
    model: { provider: "anthropic", id: "claude-sonnet-4-5" },
    thinkingLevel: "high",
  });
  const h = makeExt();
  await loaded(h, ctx, [MODE]);
  await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
  await h.agent_start({}, ctx);
  const state = path.join(os.tmpdir(), `pistack-title-test-${process.pid}-think-overlay`);
  const saved = process.env.ICHY_MODE_TITLE_STATE;
  process.env.ICHY_MODE_TITLE_STATE = state;
  try {
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    const childTitle = autonomousTitle(`${BASE} · ichy-execute cursor/x high`);
    eq(await waitUntil(() => titles.at(-1) === childTitle), true, "overlay is showing before thinking_level_select");
    ctx.thinkingLevel = "low";
    await h.thinking_level_select({ level: "low" }, ctx);
    eq(titles.at(-1), childTitle, "thinking_level_select does not replace the child running title");
  } finally {
    try { unlinkSync(state); } catch {}
    process.env.ICHY_MODE_TITLE_STATE = saved;
  }
}

// セッションの slug（session-claim.sh が書くファイル）
{
  const root = mkdtempSync(path.join(os.tmpdir(), "pistack-title-slug-"));
  const dir = path.join(root, "proj");
  const titlesDir = path.join(dir, ".pistack", "tmp", "titles");
  fs.mkdirSync(titlesDir, { recursive: true });
  const slugFile = path.join(titlesDir, "pi-s_1");
  const state = path.join(root, "state");
  const savedState = process.env.ICHY_MODE_TITLE_STATE;
  const savedSession = process.env.PI_SESSION_ID;
  process.env.ICHY_MODE_TITLE_STATE = state;
  // 拡張の env の ID ではなく、ctx の ID を使う
  process.env.PI_SESSION_ID = "other";
  writeFileSync(path.join(titlesDir, "pi-other"), "other\n");
  const slugBase = "π - proj";
  const model = { provider: "anthropic", id: "opus" };
  const label = "anthropic/opus high";
  const bash = { toolName: "bash", isError: false, input: { command: "x" } };
  let lstatCalls = 0;
  const lstatOriginal = fs.lstatSync;
  const lstat = mock.method(fs, "lstatSync", function (...args) {
    if (String(args[0]).startsWith(titlesDir)) lstatCalls += 1;
    return lstatOriginal.apply(this, args);
  });
  const all = [];
  const setup = async (options = {}) => {
    const made = makeCtx({ cwd: dir, sessionId: "s:1", model, thinkingLevel: "high", ...options });
    const h = makeExt();
    all.push([h, made.ctx]);
    await h.session_start({}, made.ctx);
    await loaded(h, made.ctx, [MODE, REVIEW]);
    return { h, ...made };
  };
  const run = async (h, ctx) => {
    await h.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
    await h.agent_start({}, ctx);
  };
  try {
    const { h, ctx, titles } = await setup({ session: "named" });
    await run(h, ctx);
    eq(titles.at(-1), runningTitle(`π - named - proj · ichy-mode ${label}`), "slug: undecided keeps the prefix");
    await h.tool_result(bash, ctx);
    eq(titles.length, 1, "slug: a bash result without a slug file does not rewrite the title");

    // 失敗した結果でも、ファイルがあれば反映する
    writeFileSync(slugFile, "login-review\n");
    await h.tool_result({ ...bash, isError: true }, ctx);
    eq(titles.at(-1), runningTitle(`login-review · ichy-mode ${label}`), "slug: a failed bash result shows the slug");
    const count = titles.length;
    await h.tool_result(bash, ctx);
    eq(titles.length, count, "slug: an unchanged slug does not rewrite the title");

    // 親の表示が続く間の tick では探さない
    lstatCalls = 0;
    await sleep(250);
    eq(lstatCalls, 0, "slug: ticks do not look for the slug file");

    // 子の状態ファイルの直前に slug が替わり、bash の結果がまだ来ていない
    writeFileSync(slugFile, "fix-cache\n");
    writeFileSync(state, "ichy-execute\ncursor/x high\n");
    eq(await waitUntil(() => titles.length > count), true, "slug: the child appears");
    eq(titles[count], autonomousTitle("fix-cache · ichy-execute cursor/x high"), "slug: the first child title has the slug");
    lstatCalls = 0;
    await sleep(250);
    eq(lstatCalls, 0, "slug: ticks during a child do not look for the slug file");
    writeFileSync(slugFile, "third\n");
    await h.tool_result(bash, ctx);
    eq(titles.at(-1), autonomousTitle("third · ichy-execute cursor/x high"), "slug: a new slug during a child");
    unlinkSync(state);
    const back = autonomousTitle(`third · ichy-mode ${label}`);
    eq(await waitUntil(() => titles.at(-1) === back), true, "slug: the parent title after the child");

    // 使えない値と、読まないファイルでは今の slug を保つ
    for (const bad of ["", "\n", "a b\n", "a\tb\n", "a/b\n", "a\\b\n", ".\n", "..\n", "\x1b\x07\n"]) {
      writeFileSync(slugFile, bad);
      await h.model_select({}, ctx);
      eq(titles.at(-1), back, `slug: bad value ${JSON.stringify(bad)}`);
    }
    unlinkSync(slugFile);
    writeFileSync(path.join(root, "linked"), "linked\n");
    fs.symlinkSync(path.join(root, "linked"), slugFile);
    await h.model_select({}, ctx);
    eq(titles.at(-1), back, "slug: a symlink is not read");
    unlinkSync(slugFile);
    fs.mkdirSync(slugFile);
    await h.model_select({}, ctx);
    eq(titles.at(-1), back, "slug: a directory is not read");
    fs.rmdirSync(slugFile);
    writeFileSync(slugFile, "foreign\n");
    const realGetuid = process.getuid;
    process.getuid = () => realGetuid() + 1;
    await h.model_select({}, ctx);
    process.getuid = realGetuid;
    eq(titles.at(-1), back, "slug: a file owned by another uid is not read");
    writeFileSync(slugFile, "cl\x1bea\x07n\x7f\nsecond\n");
    await h.model_select({}, ctx);
    eq(titles.at(-1), autonomousTitle(`clean · ichy-mode ${label}`), "slug: control characters are removed");

    await h.agent_settled({}, ctx);
    eq(titles.at(-1), waitingTitle(`clean · ichy-mode ${label}`), "slug: the slug stays after agent_settled");

    // スキル未実行では書かない。スキルが出たら slug を付ける。取得したディレクトリの下位でも見つける
    fs.mkdirSync(path.join(dir, "a", "b"), { recursive: true });
    const idle = await setup({ cwd: path.join(dir, "a", "b"), thinkingLevel: undefined, model: undefined });
    await idle.h.tool_result(bash, idle.ctx);
    eq(idle.titles, [], "slug: no title without a skill");
    await run(idle.h, idle.ctx);
    eq(idle.titles.at(-1), runningTitle("clean · ichy-mode"), "slug: no trailing space without a model");

    // 別の ID と、ID の無いセッションでは使わない
    for (const sessionId of ["s:2", ""]) {
      const none = await setup({ sessionId });
      await run(none.h, none.ctx);
      await none.h.tool_result(bash, none.ctx);
      eq(none.titles.at(-1), runningTitle(`${slugBase} · ichy-mode ${label}`), `slug: session id ${JSON.stringify(sessionId)}`);
    }

    // 下位で起動し、下位と上位の両方で claim を取ったら、位置に関係なく新しいほうを出し、quit で両方消す
    const lowerDir = path.join(dir, "a", "b", ".pistack", "tmp", "titles");
    fs.mkdirSync(lowerDir, { recursive: true });
    const upperFile = path.join(titlesDir, "pi-s_3");
    const lowerFile = path.join(lowerDir, "pi-s_3");
    const two = await setup({ cwd: path.join(dir, "a", "b"), sessionId: "s:3" });
    await run(two.h, two.ctx);
    writeFileSync(lowerFile, "lower\n");
    fs.utimesSync(lowerFile, 1000, 1000);
    await two.h.tool_result(bash, two.ctx);
    eq(two.titles.at(-1), runningTitle(`lower · ichy-mode ${label}`), "slug: the directory pi started in");
    writeFileSync(upperFile, "upper\n");
    fs.utimesSync(upperFile, 2000, 2000);
    await two.h.tool_result(bash, two.ctx);
    eq(two.titles.at(-1), runningTitle(`upper · ichy-mode ${label}`), "slug: a newer file above");
    fs.utimesSync(lowerFile, 3000, 3000);
    await two.h.tool_result(bash, two.ctx);
    eq(two.titles.at(-1), runningTitle(`lower · ichy-mode ${label}`), "slug: a newer file below");
    await two.h.session_shutdown({ reason: "quit" }, two.ctx);
    eq([fs.existsSync(lowerFile), fs.existsSync(upperFile)], [false, false], "slug: quit removes the files of every directory");

    // reload では残し、quit では自分のファイルだけを消す
    await h.session_shutdown({ reason: "reload" }, ctx);
    eq(fs.existsSync(slugFile), true, "slug: reload keeps the file");
    const headless = await setup({ hasUI: false });
    await headless.h.session_shutdown({ reason: "quit" }, headless.ctx);
    eq(fs.existsSync(slugFile), false, "slug: quit removes the file, also without a UI");
    eq(fs.existsSync(path.join(titlesDir, "pi-other")), true, "slug: quit keeps the file of another session");
  } finally {
    for (const [h, ctx] of all) await h.session_shutdown({ reason: "reload" }, ctx);
    lstat.mock.restore();
    process.env.ICHY_MODE_TITLE_STATE = savedState;
    if (savedSession === undefined) delete process.env.PI_SESSION_ID;
    else process.env.PI_SESSION_ID = savedSession;
    rmSync(root, { recursive: true, force: true });
  }
}

// 36. タイトルスタックはプロセスで1回 push し、quit のあと、プロセスの終了時に1回 pop する
async function runTitleStackCases() {
  const PUSH = "\x1b[22t";
  const POP = "\x1b[23t";
  const savedIsTTY = process.stdout.isTTY;
  const defineTTY = (value) => {
    Object.defineProperty(process.stdout, "isTTY", {
      configurable: true,
      enumerable: true,
      get() {
        return value;
      },
    });
  };

  // このケースで増えた exit リスナーだけを、プロセスの終了の代わりに1回ずつ呼ぶ。
  const exitBefore = new Set(process.rawListeners("exit"));
  const fireExit = () => {
    const added = process.rawListeners("exit").filter((fn) => !exitBefore.has(fn));
    for (const fn of added) fn.call(process, 0);
    return added.length;
  };

  defineTTY(false);
  titleOps.length = 0;
  {
    const { ctx, titles } = makeCtx();
    const h = makeExt();
    await h.session_start({ type: "session_start", reason: "startup" }, ctx);
    await h.session_shutdown({ type: "session_shutdown", reason: "quit" }, ctx);
    eq(fireExit(), 0, "a non-TTY quit registers no exit listener");
    eq(titleOps, [], "a non-TTY session_start and quit write no title-stack sequence");
    eq(titles.at(-1), BASE, "quit without a TTY still sets the pi base title");
    eq(titles.every((title) => !title.includes("\u001b")), true, "setTitle text has no ESC when not a TTY");
  }

  defineTTY(true);
  titleOps.length = 0;
  {
    const { ctx, titles } = makeCtx({ hasUI: false });
    const h = makeExt();
    await h.session_start({ type: "session_start", reason: "startup" }, ctx);
    await h.session_shutdown({ type: "session_shutdown", reason: "quit" }, ctx);
    eq(fireExit(), 0, "without a UI, quit registers no exit listener");
    eq(titleOps, [], "without a UI, session_start and quit write no title-stack sequence");
    eq(titles, [], "without a UI, quit does not call setTitle");
  }

  defineTTY(true);
  titleOps.length = 0;
  const order = [];
  titleOrder = order;
  const { ctx, titles } = makeCtx();
  const origSet = ctx.ui.setTitle;
  ctx.ui.setTitle = (title) => {
    order.push(`set:${title}`);
    origSet(title);
  };
  const h1 = makeExt();
  await h1.session_start({ type: "session_start", reason: "startup" }, ctx);
  eq(titleOps, [PUSH], "the first session_start pushes the title stack once");
  eq(titles, [], "the push is not a setTitle");
  eq(order, [PUSH], "the push is recorded before pi writes the default title");
  // pi は session_start のあと updateTerminalTitle() で既定タイトルを書く。ハーネスはその1回を模擬する。
  ctx.ui.setTitle(BASE);
  eq(order, [PUSH, `set:${BASE}`], "the push precedes pi's first default title write");

  const h2 = makeExt();
  await h2.session_start({ type: "session_start", reason: "reload" }, ctx);
  eq(titleOps, [PUSH], "a recreated extension does not push again");

  for (const reason of ["reload", "new", "resume", "fork"]) {
    const beforeOps = titleOps.length;
    const beforeTitles = titles.length;
    await h1.session_shutdown({ type: "session_shutdown", reason }, ctx);
    eq(titleOps.length, beforeOps, `session_shutdown reason ${reason} does not pop`);
    eq(titles.at(-1), BASE, `session_shutdown reason ${reason} sets the pi base title`);
    eq(titles.length, beforeTitles + 1, `session_shutdown reason ${reason} calls setTitle once`);
    eq(fireExit(), 0, `session_shutdown reason ${reason} registers no exit listener`);
  }

  const orderAtQuit = order.length;
  await h2.session_shutdown({ type: "session_shutdown", reason: "quit" }, ctx);
  eq(titleOps, [PUSH], "quit does not pop before the process exits");
  await h2.session_shutdown({ type: "session_shutdown", reason: "quit" }, ctx);
  // pi は session_shutdown のあと resetExtensionUI() で既定タイトルを書き直し、ctx を無効にする。
  ctx.ui.setTitle(BASE);
  Object.defineProperty(ctx, "hasUI", {
    configurable: true,
    get() {
      throw new Error("stale ctx");
    },
  });
  eq(fireExit(), 1, "two quits register one exit listener");
  Object.defineProperty(ctx, "hasUI", { configurable: true, writable: true, value: true });
  eq(titleOps, [PUSH, POP], "the process exit pops the title stack once");
  eq(order.slice(orderAtQuit), [`set:${BASE}`, `set:${BASE}`, `set:${BASE}`, POP], "the pop comes after pi's last title write");
  eq(titles.at(-1), BASE, "quit sets the pi base title");
  eq(titles.every((title) => !title.includes("\u001b")), true, "setTitle text has no ESC");

  await h2.session_shutdown({ type: "session_shutdown", reason: "quit" }, ctx);
  eq(fireExit(), 0, "a quit after the pop registers no exit listener");
  eq(titleOps, [PUSH, POP], "a quit after the pop does not pop again");

  const h3 = makeExt();
  await h3.session_start({ type: "session_start", reason: "startup" }, ctx);
  eq(titleOps, [PUSH, POP], "a session_start after quit does not push again");

  // 実順序は古い shutdown(reload) → 新しい session_start(reload) → quit。
  // 前のケースがプロセス寿命の push / pop を使い切るので、このケースだけ印を消して別の寿命を見る。
  delete globalThis[Symbol.for("pistack.terminalTitleStack")];
  titleOps.length = 0;
  const reloadOrder = [];
  titleOrder = reloadOrder;
  const reload = makeCtx();
  const reloadSet = reload.ctx.ui.setTitle;
  reload.ctx.ui.setTitle = (title) => {
    reloadOrder.push(`set:${title}`);
    reloadSet(title);
  };
  const hA = makeExt();
  await hA.session_start({ type: "session_start", reason: "startup" }, reload.ctx);
  eq(titleOps, [PUSH], "startup before reload shutdown pushes once");
  const opsAfterStartup = titleOps.length;
  await hA.session_shutdown({ type: "session_shutdown", reason: "reload" }, reload.ctx);
  eq(titleOps.length, opsAfterStartup, "shutdown(reload) does not push");
  eq(titleOps, [PUSH], "shutdown(reload) does not pop");
  const hB = makeExt();
  await hB.session_start({ type: "session_start", reason: "reload" }, reload.ctx);
  eq(titleOps, [PUSH], "session_start(reload) after shutdown(reload) does not push");
  const reloadOrderAtQuit = reloadOrder.length;
  await hB.session_shutdown({ type: "session_shutdown", reason: "quit" }, reload.ctx);
  reload.ctx.ui.setTitle(BASE);
  eq(fireExit(), 1, "quit after the real reload order registers one exit listener");
  eq(titleOps, [PUSH, POP], "quit after the real reload order pops once");
  eq(reloadOrder.slice(reloadOrderAtQuit), [`set:${BASE}`, `set:${BASE}`, POP], "quit after reload sets the base title and then pops");

  titleOrder = null;
  Object.defineProperty(process.stdout, "isTTY", {
    configurable: true,
    enumerable: true,
    writable: true,
    value: savedIsTTY,
  });
}

if (failures > 0) {
  console.error(`pistack-title: ${failures} failed, ${passed} passed`);
  process.exit(1);
}
console.log(`pistack-title: ${passed} assertions passed`);
JS

# 拡張の tick は状態ファイルのあるディレクトリを readdir する。ハーネスは session_shutdown しない
# インスタンスを数十個残すので、共有の /tmp を使うとその件数だけでイベントループが詰まる。
mkdir "$tmp/harness-tmp"

run_harness() { # <node-args...>
  local status=0 dir
  # 端末で実行すると拡張が記録を残すので、前の harness の分を数えないように毎回分ける
  dir="$(mktemp -d "$tmp/harness-tmp/run.XXXXXX")"
  set +e
  TMPDIR="$dir" node "$@" "$tmp/harness.mjs" "$EXT" "$ROOT"
  status=$?
  set -e
  if [[ "$status" -eq 0 ]]; then
    return 0
  fi
  if [[ "$status" -eq 1 ]]; then
    fail "the harness failed (assertion failure)"
  fi
  fail "node $(node --version) could not run the harness (node 22.6+ with TypeScript stripping is required)"
}

check_harness_wrapper() { # <strip|plain>
  local mode="$1" out="" status=0 last=""
  set +e
  if [[ "$mode" == "strip" ]]; then
    out=$(PISTACK_TITLE_FORCE_ASSERT=1 run_harness --experimental-strip-types 2>&1)
  else
    out=$(PISTACK_TITLE_FORCE_ASSERT=1 run_harness 2>&1)
  fi
  status=$?
  set -e
  [[ "$status" -eq 1 ]] || fail "forced assertion should exit 1 (got $status)"
  last="$(printf '%s\n' "$out" | tail -n 1)"
  [[ "$last" == *"assertion failure"* ]] || fail "wrapper last line should report an assertion failure: $last"
  [[ "$out" == *"FAIL forced assertion"* ]] || fail "forced assertion did not print FAIL"
  [[ "$out" != *"could not run the harness"* ]] || fail "wrapper blamed node for an assertion failure"

  set +e
  if [[ "$mode" == "strip" ]]; then
    out=$(PISTACK_TITLE_FORCE_BOOT=1 run_harness --experimental-strip-types 2>&1)
  else
    out=$(PISTACK_TITLE_FORCE_BOOT=1 run_harness 2>&1)
  fi
  status=$?
  set -e
  [[ "$status" -ne 0 ]] || fail "forced boot failure should not pass"
  last="$(printf '%s\n' "$out" | tail -n 1)"
  [[ "$last" == *"could not run the harness"* ]] || fail "wrapper last line should report a boot failure: $last"
  [[ "$last" != *"assertion failure"* ]] || fail "wrapper reported an assertion failure for a boot failure"
}

run_harness_e2e() { # <state tmpdir> <ctx session id (empty ok)> <expected title> <node-args...>
  local state_tmp="$1" session="$2" expected="$3"
  shift 3
  # 実ホスト同様、拡張側のプロセスには PI_SESSION_ID を渡さない。
  # セッション id は ctx（PISTACK_TITLE_E2E_SESSION）から取る。
  if ! env -u PI_SESSION_ID \
    PISTACK_TITLE_E2E=1 PISTACK_TITLE_E2E_TITLE="$expected" \
    PISTACK_TITLE_E2E_SESSION="$session" TMPDIR="$state_tmp" \
    node "$@" "$tmp/harness.mjs" "$EXT" "$ROOT"; then
    fail "dispatch -> extension integration failed (node $(node --version))"
  fi
}

# 空配列の "${arr[@]}" は bash 3.2 + set -u でエラーになるので、配列を使わず分岐する
if node --experimental-strip-types -e '0' >/dev/null 2>&1; then
  check_harness_wrapper strip
  PISTACK_TITLE_IO_COUNT=1 run_harness --experimental-strip-types
  PISTACK_TITLE_DIR_COST=1 run_harness --experimental-strip-types
  PISTACK_TITLE_STACK=1 run_harness --experimental-strip-types
  run_harness --experimental-strip-types
else
  check_harness_wrapper plain
  PISTACK_TITLE_IO_COUNT=1 run_harness
  PISTACK_TITLE_DIR_COST=1 run_harness
  PISTACK_TITLE_STACK=1 run_harness
  run_harness
fi

# --- dispatch と拡張が同じ既定パスを読む（縦通し）---------------
e2e_session="pistack-title-e2e-$$"
e2e_bin="$tmp/e2e-bin"
mkdir -p "$e2e_bin"
cat >"$e2e_bin/pi" <<'FAKE'
#!/usr/bin/env bash
sleep "${FAKE_PI_SLEEP:-1}"
printf 'child summary line\n'
FAKE
chmod +x "$e2e_bin/pi"

wait_for_e2e_state() { # <dir>
  local dir="$1" i=0 f
  while [[ "$i" -lt 100 ]]; do
    for f in "$dir"/pistack-subagent-title-*; do
      [[ -f "$f" && "$f" != *.tmp.* ]] && return 0
    done
    sleep 0.05
    i=$((i + 1))
  done
  return 1
}

wait_for_model_line() { # <stderr file>
  local i=0
  while [[ "$i" -lt 100 ]]; do
    ! grep -q 'dispatch: model execute ichy-execute cursor/grok-4.7@500k high' "$1" || return 0
    sleep 0.05
    i=$((i + 1))
  done
  return 1
}

check_e2e_leftovers() { # <dir>
  local leftover
  for leftover in "$1"/pistack-subagent-title-*; do
    [[ "$leftover" == *.tmp.* ]] && continue
    [[ ! -e "$leftover" ]] || fail "dispatch left a state file after SIGTERM: $leftover"
  done
}

run_e2e_case() { # <name> <parent has PI_SESSION_ID: 1|0> <node-args...>
  local name="$1" with_session="$2"
  shift 2
  local dir="$tmp/e2e-$name" ctx_session=""
  mkdir -p "$dir/tmp"
  if [[ "$with_session" -eq 1 ]]; then
    # dispatch には bash ツールが PI_SESSION_ID を渡す。拡張の環境には無い。
    env -u ICHY_MODE_TITLE_STATE -u ICHY_MODE_SUBAGENT \
      TMPDIR="$dir/tmp" PI_SESSION_ID="$e2e_session" FAKE_PI_SLEEP=30 \
      ICHY_MODE_PROVIDER=cursor ICHY_MODE_MODEL='grok-4.7@500k' ICHY_MODE_THINKING=high \
      PATH="$e2e_bin:$PATH" \
      bash "$ROOT/skills/ichy-mode/scripts/dispatch.sh" execute --task t \
      >"$dir/out" 2>"$dir/err" &
    ctx_session="$e2e_session"
  else
    # 両方に無いときは、dispatch の親 cwd と拡張の ctx.cwd で key が一致する。
    ( cd "$ROOT" && exec env -u ICHY_MODE_TITLE_STATE -u ICHY_MODE_SUBAGENT -u PI_SESSION_ID \
      TMPDIR="$dir/tmp" FAKE_PI_SLEEP=30 \
      ICHY_MODE_PROVIDER=cursor ICHY_MODE_MODEL='grok-4.7@500k' ICHY_MODE_THINKING=high \
      PATH="$e2e_bin:$PATH" \
      bash "$ROOT/skills/ichy-mode/scripts/dispatch.sh" execute --task t ) \
      >"$dir/out" 2>"$dir/err" &
  fi
  itest_pid=$!
  if ! wait_for_e2e_state "$dir/tmp"; then
    fail "dispatch ($name) did not write a default state file: $(cat "$dir/err")"
  fi
  # dispatch は状態ファイルのあとにモデル行を出すので、行が出るまで待つ
  wait_for_model_line "$dir/err" ||
    fail "dispatch ($name) did not print the model line: $(cat "$dir/err")"
  run_harness_e2e "$dir/tmp" "$ctx_session" \
    "ichy-execute cursor/grok-4.7@500k high" "$@"
  kill -TERM "$itest_pid" 2>/dev/null || true
  wait "$itest_pid" 2>/dev/null || true
  itest_pid=""
  check_e2e_leftovers "$dir/tmp"
}

if node --experimental-strip-types -e '0' >/dev/null 2>&1; then
  run_e2e_case session 1 --experimental-strip-types
  run_e2e_case cwd 0 --experimental-strip-types
else
  run_e2e_case session 1
  run_e2e_case cwd 0
fi

echo "test-pistack-title: OK"
