#!/usr/bin/env node
/**
 * pistack terminal title (Claude Code / Cursor hooks)
 *
 * pi の `extensions/pistack-title.ts` と同じ形式のタイトルを、hook から端末へ書く。
 *
 *   ● CC - pistack · ichy-review anthropic/claude-opus-4-5 high   （実行中）
 *   ✓ CC - pistack · ichy-review anthropic/claude-opus-4-5 high   （入力待ち。完了も同じ）
 *   ● CC - pistack · ichy-execute sonnet                           （ichy-mode の子の実行中）
 *
 * Cursor でも接頭辞は `CC` で、モデルは `cursor/<model>` になる。
 *
 * 1回の hook 呼び出しは1イベントで、stdin に JSON が来る。イベントをまたぐ値
 * （直近のスキル、run 状態、親のモデル、子の一覧）はセッションごとの状態ファイルに置く。
 * タイトルは `/dev/tty` に OSC 0 で書く。`/dev/tty` を開けないとき（Claude Code の hook は制御端末を持たない）は、
 * 祖先プロセスが持つ自分の端末デバイスへ書く。stdout には何も書かない（Claude は
 * SessionStart と UserPromptSubmit の stdout を会話の文脈に入れる）。どの失敗でも exit 0。
 *
 * 既知の制約:
 *   - Claude Code は自分でもタイトルを書く。hook はイベントのたびに書き直して上書きし返すが、
 *     次の hook までの間は Claude Code のタイトルが見えることがある。
 *   - 「実行中のスキル」は `/skill-<name>`・`/<name>` の送信、`Skill` ツール、`SKILL.md` の
 *     read による近似である（pi の拡張と同じ考え方）。
 *   - 親のモデルは hook 入力の `model`、effort は hook 入力の `effort.level`（無ければ
 *     `CLAUDE_EFFORT`、`CLAUDE_CODE_EFFORT_LEVEL`）から取る。`/model` や `/effort` で変えた値は
 *     次の hook 入力で反映される。
 *   - Claude Code は Agent を既定でバックグラウンド起動する。PostToolUse は起動直後に来て
 *     `tool_response` の `isAsync` / `status: async_launched` がそれを示すので、そのときは
 *     PostToolUse で子の表示を消さず、`SubagentStop` で `agent_id` が一致する子を消す。
 *     同期の Agent 呼び出しは従来どおり PostToolUse で消す。
 *   - 裏のタスク（シェルなど）が動いたままターンが終わったときは `●` のままにする。Claude Code は
 *     Stop の入力の `background_tasks` に実行中のものを入れ、終わると再開したターンの Stop で外す。
 *     裏のタスクを手で止めて再開ターンが来ないときは、次の hook まで `●` が残る。
 *   - pi がホストのとき（`PI_CODING_AGENT=true` または `AI_AGENT=pi`）は何もしない。pi の
 *     cursor / claude-code provider はローカルのエージェント実行環境を子として起動するが、
 *     その中でもこの hooks 設定が走る（実測: `~/.claude/hooks/pistack-title.mjs` が pi の env を
 *     継承して呼ばれる）。そこで書くとタイトルが `● CC - ...`（Cursor の入力では
 *     `cursor/unknown`）になり、ホストの pi の `● π - ...` を上書きし、CSI 22 t / 23 t も
 *     二重になる。子が SIGKILL されると pop が漏れるため、タイトルだけでなく状態ファイルも書かない。
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const STATUS_RUNNING = "●";
const STATUS_WAITING = "✓";
const TITLE_STACK_PUSH = "\x1b[22t";
const TITLE_STACK_POP = "\x1b[23t";
// 子の表示は PostToolUse が来なかったとき（中断など）に残りうる。期限で捨てる。
const OVERLAY_MAX_AGE_MS = 6 * 60 * 60 * 1000;

/** 1行から制御文字（C0 と DEL）を落とす。タイトルに端末制御を差し込ませない。 */
function sanitize(value) {
  return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f]/g, "").trim() : "";
}

function realpathOrNull(target) {
  try {
    return fs.realpathSync(target);
  } catch {
    return null;
  }
}

/** hook 自身の位置からリポジトリの `skills/` を求める（`hooks/` の隣）。 */
function repoSkillsDir() {
  const self = realpathOrNull(fileURLToPath(import.meta.url));
  if (!self) return null;
  const dir = path.join(path.dirname(path.dirname(self)), "skills");
  try {
    return fs.statSync(dir).isDirectory() ? dir : null;
  } catch {
    return null;
  }
}

function pistackSkills(skillsDir) {
  const names = new Set();
  let entries = [];
  try {
    entries = fs.readdirSync(skillsDir);
  } catch {
    return names;
  }
  for (const name of entries) {
    if (fs.existsSync(path.join(skillsDir, name, "SKILL.md"))) names.add(name);
  }
  return names;
}

/** Cursor の入力は lowerCamel のイベント名を持つ。Claude の名前にそろえる。 */
const CURSOR_EVENTS = {
  sessionStart: "SessionStart",
  sessionEnd: "SessionEnd",
  beforeSubmitPrompt: "UserPromptSubmit",
  preToolUse: "PreToolUse",
  postToolUse: "PostToolUse",
  stop: "Stop",
};

function detectHost(input) {
  const raw = typeof input.hook_event_name === "string" ? input.hook_event_name : "";
  if (Object.prototype.hasOwnProperty.call(CURSOR_EVENTS, raw)) return "cursor";
  if (typeof input.conversation_id === "string" && typeof input.session_id !== "string") return "cursor";
  return "claude";
}

function eventName(input, host) {
  const raw = typeof input.hook_event_name === "string" ? input.hook_event_name : "";
  return host === "cursor" ? CURSOR_EVENTS[raw] ?? raw : raw;
}

function workDir(input) {
  if (typeof input.cwd === "string" && input.cwd) return input.cwd;
  if (Array.isArray(input.workspace_roots) && typeof input.workspace_roots[0] === "string") {
    return input.workspace_roots[0];
  }
  return process.cwd();
}

function stateFile(host, input) {
  let id = "";
  if (host === "cursor" && typeof input.conversation_id === "string") id = input.conversation_id;
  if (!id && typeof input.session_id === "string") id = input.session_id;
  if (!id) {
    const cwd = workDir(input);
    id = realpathOrNull(cwd) ?? cwd;
  }
  let tmp = process.env.TMPDIR || os.tmpdir() || "/tmp";
  while (tmp.length > 1 && tmp.endsWith("/")) tmp = tmp.slice(0, -1);
  const key = `${host}-${id}`.split("/").join("_").split(":").join("_");
  return path.join(tmp, `pistack-hook-title-${key}`);
}

function emptyState() {
  return { active: null, running: false, model: "", effort: "", overlays: [] };
}

function readState(file) {
  let stat;
  try {
    stat = fs.statSync(file);
  } catch {
    return emptyState();
  }
  // 他人が用意したファイルをタイトルに使わない
  if (typeof process.getuid === "function" && stat.uid !== process.getuid()) return emptyState();
  try {
    const parsed = JSON.parse(fs.readFileSync(file, "utf8"));
    const state = emptyState();
    if (typeof parsed.active === "string") state.active = parsed.active;
    state.running = parsed.running === true;
    if (typeof parsed.model === "string") state.model = parsed.model;
    if (typeof parsed.effort === "string") state.effort = parsed.effort;
    if (Array.isArray(parsed.overlays)) {
      state.overlays = parsed.overlays
        .filter((o) => o && typeof o.key === "string" && typeof o.skill === "string" && typeof o.model === "string")
        .map((o) => {
          const overlay = { key: o.key, skill: o.skill, model: o.model };
          if (typeof o.agentId === "string" && o.agentId) overlay.agentId = o.agentId;
          if (o.background === true) overlay.background = true;
          if (typeof o.expires === "number") overlay.expires = o.expires;
          return overlay;
        });
    }
    return state;
  } catch {
    return emptyState();
  }
}

/**
 * 一時ファイルは O_EXCL で作る（既存の symlink を辿って他のファイルへ書かない）。
 * 名前が残っていれば、そのエントリ自体を消してから1回だけ作り直す。
 */
function openExclusive(tmp) {
  try {
    return fs.openSync(tmp, "wx", 0o600);
  } catch (err) {
    if (!err || err.code !== "EEXIST") throw err;
  }
  fs.unlinkSync(tmp);
  return fs.openSync(tmp, "wx", 0o600);
}

function writeState(file, state) {
  const tmp = `${file}.${process.pid}.tmp`;
  let fd;
  try {
    fd = openExclusive(tmp);
    fs.writeSync(fd, JSON.stringify(state));
    fs.closeSync(fd);
    fd = undefined;
    fs.renameSync(tmp, file);
  } catch {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch {
        // 閉じられなくても続ける
      }
    }
    try {
      fs.unlinkSync(tmp);
    } catch {
      // 一時ファイルが無ければそれでよい
    }
  }
}

// 状態ファイルの読み・変更・書きを1プロセスずつにする（並行する hook で更新を失わない）
const LOCK_WAIT_MS = 500;
const LOCK_RETRY_MS = 5;
const LOCK_STALE_MS = 10 * 1000;

function sleepMs(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function ownUid() {
  return typeof process.getuid === "function" ? process.getuid() : null;
}

function isStale(stat) {
  return Date.now() - stat.mtimeMs > LOCK_STALE_MS;
}

/** 同じエントリのままか（取り直されたロックは inode か mtime が変わる）。 */
function sameEntry(a, b) {
  return a.dev === b.dev && a.ino === b.ino && a.mtimeMs === b.mtimeMs;
}

/** エントリを一意な別名へ移してから消す。中身があっても名前は空く。移せたら true。 */
function discard(entry) {
  const aside = `${entry}.stale.${process.pid}.${Date.now()}`;
  try {
    fs.renameSync(entry, aside);
  } catch {
    return false;
  }
  try {
    fs.rmSync(aside, { recursive: true, force: true });
  } catch {
    // 別名のまま残っても、ロックの名前は空いている
  }
  return true;
}

/**
 * 古いと判断したロック（`judged` はそのときの lstat）を回収する。
 * 回収は `${lock}.reclaim` ディレクトリで1プロセスずつにし、その中で判断したロックが
 * まだ同じまま古いときだけ消す。判断のあとに別のプロセスが取り直したロックは消さない。
 * 返り値: もう一度取りに行ってよいなら true、回収できない（待っても変わらない）なら false。
 */
export function reclaimStaleLock(lock, judged) {
  const guard = `${lock}.reclaim`;
  try {
    fs.mkdirSync(guard, { mode: 0o700 });
  } catch (err) {
    if (!err || err.code !== "EEXIST") return false;
    // 回収の途中で落ちたプロセスが残した guard は、古くなったら捨てる
    let stat;
    try {
      stat = fs.lstatSync(guard);
    } catch {
      return true;
    }
    const uid = ownUid();
    if (uid !== null && stat.uid !== uid) return false;
    if (isStale(stat)) return discard(guard);
    return true;
  }
  try {
    let current;
    try {
      current = fs.lstatSync(lock);
    } catch {
      return true;
    }
    if (!sameEntry(current, judged) || !isStale(current)) return true;
    return discard(lock);
  } finally {
    try {
      fs.rmdirSync(guard);
    } catch {
      // 既に無ければそれでよい
    }
  }
}

/**
 * `${file}.lock` ディレクトリを取る。取れなければ null（呼び出し側はロックなしで進める）。
 * 待つのは自分の新しいロックだけ。他人のロックと、回収できない古いロックは待たない。
 */
export function acquireLock(file) {
  const lock = `${file}.lock`;
  const deadline = Date.now() + LOCK_WAIT_MS;
  for (;;) {
    try {
      fs.mkdirSync(lock, { mode: 0o700 });
      return lock;
    } catch (err) {
      if (!err || err.code !== "EEXIST") return null;
    }
    let stat = null;
    try {
      stat = fs.lstatSync(lock);
    } catch {
      // 直前に外れた。次の試行で取る
    }
    if (stat) {
      const uid = ownUid();
      if (uid !== null && stat.uid !== uid) return null;
      // 落ちたプロセスが残したロックは古くなったら捨てる
      if (isStale(stat) && !reclaimStaleLock(lock, stat)) return null;
    }
    if (Date.now() >= deadline) return null;
    sleepMs(LOCK_RETRY_MS);
  }
}

function releaseLock(lock) {
  try {
    fs.rmdirSync(lock);
  } catch {
    // 既に無ければそれでよい
  }
}

/** プロンプト先頭の `/skill-<name>` または `/<name>`（名前は最初の空白まで）。 */
function skillFromPrompt(prompt, skills) {
  if (typeof prompt !== "string" || !prompt.startsWith("/")) return null;
  const head = prompt.slice(1).split(/\s/, 1)[0];
  if (head.startsWith("skill-") && skills.has(head.slice(6))) return head.slice(6);
  return skills.has(head) ? head : null;
}

/** ツール入力のパスが `skills/<name>/SKILL.md` を実パスで指していれば、その name。 */
function skillFromReadPath(toolInput, cwd, skillsDir, skills) {
  if (!toolInput || typeof toolInput !== "object") return null;
  for (const field of ["file_path", "path", "target_file"]) {
    const value = toolInput[field];
    if (typeof value !== "string" || !value) continue;
    const resolved = realpathOrNull(path.resolve(cwd, value.split("\\").join("/")));
    if (!resolved) continue;
    const rel = path.relative(skillsDir, resolved).split(path.sep);
    if (rel.length === 2 && rel[1] === "SKILL.md" && skills.has(rel[0])) return rel[0];
  }
  return null;
}

function isTruthyEnv(name) {
  const value = process.env[name];
  return typeof value === "string" && value !== "" && value !== "0" && value.toLowerCase() !== "false";
}

function parentLabel(host, state) {
  let model = sanitize(state.model);
  if (!model && host === "claude") model = sanitize(process.env.ANTHROPIC_MODEL);
  if (!model) return "";
  if (host === "cursor") return `cursor/${model}`;
  let provider = "anthropic";
  if (isTruthyEnv("CLAUDE_CODE_USE_BEDROCK")) provider = "bedrock";
  else if (isTruthyEnv("CLAUDE_CODE_USE_VERTEX")) provider = "vertex";
  const effort =
    sanitize(state.effort) || sanitize(process.env.CLAUDE_EFFORT) || sanitize(process.env.CLAUDE_CODE_EFFORT_LEVEL);
  return effort ? `${provider}/${model} ${effort}` : `${provider}/${model}`;
}

function titleFor(host, input, state) {
  const prefix = "CC";
  const base = `${prefix} - ${sanitize(path.basename(workDir(input)))}`;
  const overlay = state.overlays[state.overlays.length - 1];
  if (overlay) return `${STATUS_RUNNING} ${base} · ${overlay.skill} ${overlay.model}`;
  if (!state.active) return null;
  const label = parentLabel(host, state);
  const body = label ? `${base} · ${state.active} ${label}` : `${base} · ${state.active}`;
  return `${state.running ? STATUS_RUNNING : STATUS_WAITING} ${body}`;
}

/** 生のシーケンスに加え、tmux / screen の中では外側の端末にも届くよう包んで書く。 */
function wrap(seq) {
  let out = seq;
  if (process.env.TMUX) {
    out += `\x1bPtmux;${seq.split("\x1b").join("\x1b\x1b")}\x1b\\`;
  } else if (process.env.STY) {
    out += `\x1bP${seq}\x1b\\`;
  }
  return out;
}

const ANCESTOR_DEPTH = 16;
// Linux の VT（/dev/ttyN）は OSC 0 のタイトルを扱わず、GUI セッションの VT に書くのも避けたいので、
// 擬似端末（Linux の /dev/pts/N、macOS の /dev/ttysNNN）だけを対象にする。
const TTY_PATH = /^\/dev\/(?:pts\/\d+|ttys\d+)$/;

/** `ps` の TTY 列（`pts/3`、`ttys003`、`??`）を /dev のパスにする。端末が無ければ null。 */
function ttyPathFromPs(value) {
  const name = typeof value === "string" ? value.trim() : "";
  if (!name || name === "?" || name === "??" || name === "-") return null;
  const candidate = name.startsWith("/dev/") ? name : `/dev/${name}`;
  return TTY_PATH.test(candidate) ? candidate : null;
}

/** 親の pid を /proc から読む。`comm` に空白や `)` が入るので、最後の `)` の後ろを見る。 */
function procParent(pid, deps) {
  try {
    const stat = deps.readFile(`/proc/${pid}/stat`);
    const rest = stat.slice(stat.lastIndexOf(")") + 2).split(" ");
    const ppid = Number(rest[1]);
    return Number.isInteger(ppid) && ppid > 0 ? ppid : null;
  } catch {
    return null;
  }
}

/** `ps -A -o pid=,ppid=,tty=` の出力を pid -> { ppid, tty } の表にする。 */
function parsePsTable(text) {
  const table = new Map();
  for (const line of String(text).split("\n")) {
    const [pid, ppid, tty] = line.trim().split(/\s+/);
    if (/^\d+$/.test(pid ?? "") && /^\d+$/.test(ppid ?? "")) table.set(Number(pid), { ppid: Number(ppid), tty: tty ?? "" });
  }
  return table;
}

/**
 * 自分とその祖先のうち、端末を持つ最初のプロセスが持つ端末デバイスのパスを返す。
 * hook は制御端末を持たないことがある（Claude Code が起動する hook など）。
 * それより遠い祖先へは登らない。Linux は /proc/<pid>/fd/0,1,2 の readlink、
 * /proc が無い環境（macOS など）は `ps` を1回だけ起動して表から辿る。
 */
export function ancestorTerminals(deps) {
  const seen = new Set();
  let table = null;
  if (!deps.hasProc) {
    try {
      table = parsePsTable(deps.ps(["-A", "-o", "pid=,ppid=,tty="]));
    } catch {
      return [];
    }
  }
  let pid = deps.pid;
  for (let depth = 0; depth < ANCESTOR_DEPTH && pid && pid > 1 && !seen.has(pid); depth += 1) {
    seen.add(pid);
    const found = [];
    let next = null;
    if (table === null) {
      for (const fd of [0, 1, 2]) {
        let target = "";
        try {
          target = deps.readLink(`/proc/${pid}/fd/${fd}`);
        } catch {
          continue;
        }
        if (TTY_PATH.test(target) && !found.includes(target)) found.push(target);
      }
      next = procParent(pid, deps);
    } else {
      const row = table.get(pid);
      if (!row) break;
      const tty = ttyPathFromPs(row.tty);
      if (tty) found.push(tty);
      next = row.ppid > 0 ? row.ppid : null;
    }
    if (found.length > 0) return found;
    pid = next;
  }
  return [];
}

/** 書き込んでよい端末か。文字デバイスで、所有者が自分のものだけ。 */
export function isOwnTerminal(stat, uid) {
  return stat.isCharacterDevice() && (uid === null || stat.uid === uid);
}

function systemDeps() {
  return {
    pid: process.pid,
    hasProc: fs.existsSync("/proc/self/stat"),
    readLink: (p) => fs.readlinkSync(p),
    readFile: (p) => fs.readFileSync(p, "utf8"),
    ps: (args) => execFileSync("ps", args, { encoding: "utf8", timeout: 500, stdio: ["ignore", "pipe", "ignore"] }),
  };
}

/** 制御端末が無いときの書き込み先。祖先の端末のうち、検査を通った最初のもの。 */
export function findAncestorTerminal(deps = systemDeps(), statFn = (p) => fs.statSync(p)) {
  const uid = ownUid();
  for (const candidate of ancestorTerminals(deps)) {
    try {
      if (isOwnTerminal(statFn(candidate), uid)) return candidate;
    } catch {
      // 消えた端末は飛ばす
    }
  }
  return null;
}

function writeTo(target, flags, text) {
  let fd;
  try {
    fd = fs.openSync(target, flags);
    fs.writeSync(fd, text);
    return true;
  } catch {
    return false;
  } finally {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch {
        // 閉じられなくても続ける
      }
    }
  }
}

function writeTerminal(chunks) {
  if (chunks.length === 0) return;
  const text = chunks.map(wrap).join("");
  const override = process.env.PISTACK_TITLE_TTY;
  if (override) {
    writeTo(override, "a", text);
    return;
  }
  if (writeTo("/dev/tty", "a", text)) return;
  // 制御端末が無い（Claude Code の hook など）。祖先が持つ端末へ書く。それも無ければ何もしない
  try {
    const target = findAncestorTerminal();
    // 端末を開いて制御端末にしてしまわないよう O_NOCTTY を付ける
    if (target) writeTo(target, fs.constants.O_WRONLY | fs.constants.O_APPEND | (fs.constants.O_NOCTTY ?? 0), text);
  } catch {
    // 端末が無い（IDE、CI、非対話）ときは何もしない
  }
}

function toolUseKey(input) {
  for (const field of ["tool_use_id", "tool_call_id"]) {
    if (typeof input[field] === "string" && input[field]) return input[field];
  }
  return "default";
}

function isAgentTool(name) {
  return name === "Agent" || name === "Task";
}

/** PostToolUse の tool_response が非同期起動（バックグラウンドの子）を示すか。 */
function isAsyncAgentResponse(value) {
  if (!value || typeof value !== "object") return false;
  if (value.isAsync === true) return true;
  return typeof value.status === "string" && value.status === "async_launched";
}

function agentIdFromResponse(value) {
  if (!value || typeof value !== "object" || typeof value.agentId !== "string") return "";
  return sanitize(value.agentId);
}

/** Stop の入力が、まだ動いている裏のタスクを示すか。欄が無いホスト（Cursor、古い Claude Code）では false。 */
function hasBackgroundTasks(input) {
  return Array.isArray(input.background_tasks) && input.background_tasks.length > 0;
}

/**
 * pi がホストか。pi は自分と子プロセスに `PI_CODING_AGENT=true` と `AI_AGENT=pi` を入れる。
 * provider（pi-cursor-sdk など）が起動する子のエージェント実行環境もこの env を継承するので、
 * そこから走った hook はホストの pi のタイトルに触ってはいけない。
 * 本物のホスト（Claude Code / Cursor）ではこの env は無い。
 */
function piIsHost() {
  return process.env.PI_CODING_AGENT === "true" || process.env.AI_AGENT === "pi";
}

function handle(input) {
  if (piIsHost()) return;
  const skillsDir = repoSkillsDir();
  // リポジトリ外に置かれた（コピーされた）hook では何もしない
  if (!skillsDir) return;
  const skills = pistackSkills(skillsDir);
  const host = detectHost(input);
  const event = eventName(input, host);
  const file = stateFile(host, input);
  // ロックが取れないときもタイトルは書く。そのときだけ、並行する hook と重なれば更新を失いうる
  const lock = acquireLock(file);
  try {
    update(input, host, event, file, skillsDir, skills);
  } finally {
    if (lock) releaseLock(lock);
  }
}

function update(input, host, event, file, skillsDir, skills) {
  const state = readState(file);
  const now = Date.now();
  state.overlays = state.overlays.filter((o) => typeof o.expires === "number" && o.expires > now);
  // サブエージェントの中の hook は、親の直近スキルを変えない
  const inSubagent = typeof input.agent_id === "string" && input.agent_id !== "";
  const cwd = workDir(input);
  const chunks = [];
  let writeTitle = true;

  if (typeof input.model === "string" && sanitize(input.model)) state.model = sanitize(input.model);
  if (input.effort && typeof input.effort === "object" && typeof input.effort.level === "string") {
    const effort = sanitize(input.effort.level);
    if (effort) state.effort = effort;
  }

  switch (event) {
    case "SessionStart": {
      const source = typeof input.source === "string" ? input.source : "";
      if (source !== "clear" && source !== "compact") chunks.push(TITLE_STACK_PUSH);
      state.running = false;
      state.overlays = [];
      break;
    }
    case "UserPromptSubmit": {
      state.running = true;
      // 実行中のバックグラウンドの子は残し、起動前に取り残された表示だけ消す
      state.overlays = state.overlays.filter((o) => o.background === true);
      const name = inSubagent ? null : skillFromPrompt(input.prompt, skills);
      if (name) state.active = name;
      break;
    }
    case "PreToolUse": {
      state.running = true;
      const tool = typeof input.tool_name === "string" ? input.tool_name : "";
      const toolInput = input.tool_input && typeof input.tool_input === "object" ? input.tool_input : {};
      if (tool === "Skill" && !inSubagent && typeof toolInput.skill === "string" && skills.has(toolInput.skill)) {
        state.active = toolInput.skill;
      }
      if (isAgentTool(tool) && typeof toolInput.subagent_type === "string" && skills.has(toolInput.subagent_type)) {
        const model = sanitize(toolInput.model) || "inherit";
        const key = toolUseKey(input);
        state.overlays = state.overlays.filter((o) => o.key !== key);
        const overlay = { key, skill: toolInput.subagent_type, model, expires: now + OVERLAY_MAX_AGE_MS };
        if (toolInput.run_in_background === true) overlay.background = true;
        state.overlays.push(overlay);
      }
      break;
    }
    case "PostToolUse": {
      state.running = true;
      const tool = typeof input.tool_name === "string" ? input.tool_name : "";
      const toolInput = input.tool_input && typeof input.tool_input === "object" ? input.tool_input : {};
      if (isAgentTool(tool)) {
        const key = toolUseKey(input);
        const asyncLaunch = isAsyncAgentResponse(input.tool_response) || toolInput.run_in_background === true;
        if (asyncLaunch) {
          const agentId = agentIdFromResponse(input.tool_response);
          state.overlays = state.overlays.map((o) => {
            if (o.key !== key) return o;
            const next = { ...o, background: true };
            if (agentId) next.agentId = agentId;
            return next;
          });
        } else {
          state.overlays = state.overlays.filter((o) => o.key !== key);
        }
      }
      if (!inSubagent) {
        const name = skillFromReadPath(input.tool_input, cwd, skillsDir, skills);
        if (name) state.active = name;
      }
      break;
    }
    case "SubagentStop": {
      const agentId = typeof input.agent_id === "string" ? sanitize(input.agent_id) : "";
      const agentType = typeof input.agent_type === "string" ? sanitize(input.agent_type) : "";
      const before = state.overlays.length;
      if (agentId) state.overlays = state.overlays.filter((o) => o.agentId !== agentId);
      // PostToolUse より先に SubagentStop が来た起動待ち（agentId 未記録）は、同じ skill のものだけ落とす
      if (state.overlays.length === before && agentType) {
        for (let i = state.overlays.length - 1; i >= 0; i -= 1) {
          const o = state.overlays[i];
          if (o.background === true && !o.agentId && o.skill === agentType) {
            state.overlays.splice(i, 1);
            break;
          }
        }
      }
      break;
    }
    case "Stop": {
      // 裏のタスクが残っていれば、終わったときに自動で再開するので、まだ入力待ちではない
      state.running = hasBackgroundTasks(input);
      // バックグラウンドの子は止まるまで出す。同期の子の残りだけ消す
      state.overlays = state.overlays.filter((o) => o.background === true);
      break;
    }
    case "SessionEnd": {
      writeTitle = false;
      const reason = typeof input.reason === "string" ? input.reason : "";
      if (reason !== "clear") chunks.push(TITLE_STACK_POP);
      break;
    }
    default:
      writeTitle = false;
  }

  if (writeTitle) {
    const title = titleFor(host, input, state);
    if (title) chunks.push(`\x1b]0;${title}\x07`);
  }
  if (event === "SessionEnd") {
    try {
      fs.unlinkSync(file);
    } catch {
      // 無ければそれでよい
    }
  } else {
    writeState(file, state);
  }
  writeTerminal(chunks);
}

function main() {
  let text = "";
  try {
    text = fs.readFileSync(0, "utf8");
  } catch {
    return;
  }
  let input;
  try {
    input = JSON.parse(text);
  } catch {
    return;
  }
  if (!input || typeof input !== "object") return;
  try {
    handle(input);
  } catch {
    // タイトルのためにホストの処理を止めない
  }
}

// テストが関数を import したときは動かさない
function isMain() {
  const entry = typeof process.argv[1] === "string" ? realpathOrNull(process.argv[1]) : null;
  return entry !== null && entry === realpathOrNull(fileURLToPath(import.meta.url));
}

if (isMain()) {
  main();
  process.exitCode = 0;
}
