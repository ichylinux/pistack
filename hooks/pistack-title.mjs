#!/usr/bin/env node
/**
 * pistack terminal title (Claude Code / Cursor hooks)
 *
 * pi の `extensions/pistack-title.ts` と同じ形式のタイトルを、hook から端末へ書く。
 *
 *   ● CC - pistack · ichy-review anthropic/claude-opus-4-5 high   （実行中）
 *   ✓ CC - pistack · ichy-review anthropic/claude-opus-4-5 high   （完了）
 *   ? CC - pistack · ichy-review anthropic/claude-opus-4-5 high   （質問待ち。許可確認、ダイアログ、API エラーも同じ）
 *   ▶ CC - pistack · ichy-execute sonnet                           （自律走行中。ichy-mode のサブエージェントの実行中）
 *   ▶ CC - pistack · ichy-mode anthropic/claude-opus-4-5 high      （自律走行中。サブエージェントとサブエージェントの間と、自分でやるステップで親が動いている間）
 *
 * セッションの slug が決まると（`session-claim.sh` が claim を取ると）、`CC - <dir>` が slug に替わる。
 *
 *   ▶ login-review · ichy-review opus                              （自律走行中。サブエージェントの実行中）
 *   ✓ login-review · ichy-mode anthropic/claude-opus-4-5 high      （完了。slug は残し、別の slug の claim で差し替える）
 *
 * slug は `session-claim.sh` が `<cwd>/.pistack/tmp/titles/<host>-<session id>` に書き、hook は自分の ID の
 * ファイルだけを読む。コマンドと claim の一覧からは決めない。SessionEnd で自分のファイルを消す。
 *
 * 自律走行は、pistack のサブエージェントの起動か、自分でやるステップの開始の合図（`self-step-start.sh` の実行）から、ターンが完了、質問、中断、API エラーのどれかで終わるまでである。
 *
 * Cursor でも接頭辞は `CC` で、モデルは `cursor/<model>` になる。
 *
 * 1回の hook 呼び出しは1イベントで、stdin に JSON が来る。イベントをまたぐ値
 * （直近のスキル、slug、run 状態、自律走行か、親のモデル、サブエージェントの一覧、答え待ちの一覧）はセッションごとの状態ファイルに置く。
 * タイトルは `/dev/tty` に OSC 0 で書く。`/dev/tty` を開けないとき（Claude Code の hook は制御端末を持たない）は、
 * 祖先プロセスが持つ自分の端末デバイスへ書く。stdout には何も書かない（Claude は
 * SessionStart と UserPromptSubmit の stdout を会話の文脈に入れる）。どの失敗でも exit 0。
 *
 * SessionStart は CSI 22 t で今のタイトルを積み、SessionEnd は CSI 23 t で戻す。積んだ段は端末とホストのプロセスごとに
 * 記録する。強制終了で戻せなかった段は、同じ端末の次の起動（hook か pi の拡張）が CSI 23 t で戻してから積む。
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
 *     PostToolUse でサブエージェントの表示を消さず、`SubagentStop` で `agent_id` が一致するサブエージェントを消す。
 *     同期の Agent 呼び出しは従来どおり PostToolUse で消す。
 *   - 裏のタスク（シェルなど）が動いたままターンが終わったときは実行中（`●` か `▶`）のままにする。ただし、残りが
 *     シェルだけで質問で終わったときは `?` にする（開発サーバーは終わらず、再開が来ない）。Claude Code は
 *     Stop の入力の `background_tasks` に実行中のものを入れ、終わると再開したターンの Stop で外す。
 *     裏のタスクを手で止めて再開ターンが来ないときは、次の hook まで実行中の記号が残る。
 *   - 裏のサブエージェントやタスクが終わると、Claude Code は自分で UserPromptSubmit を出して再開する。入力に出どころの
 *     欄は無いので、本文の先頭で見分ける（`isAutomaticPrompt`）。知らない形は `●` に落ち、次のサブエージェントで `▶` に戻る。
 *   - Claude Code は API エラーで終わったターンで Stop の代わりに StopFailure を出すので、`?` にする。
 *     公式ドキュメントに基づく扱いで、実機での発火、サブエージェントのエラーで来るか、必要な版は未確認である。
 *   - 質問で終わったかは、最後の応答の末尾の文からの近似である（`asksUser`）。
 *   - 許可した瞬間を知らせるイベントは無い。許可した長いコマンドが終わるまで `?` が残る。
 *   - Cursor には許可確認と質問ダイアログの表示を知らせる hook が無く、その間は `●` か `▶` のまま。
 *   - pi がホストのとき（`PI_CODING_AGENT=true` または `AI_AGENT=pi`）は何もしない。pi の
 *     cursor / claude-code provider はローカルのエージェント実行環境を子として起動するが、
 *     その中でもこの hooks 設定が走る（実測: `~/.claude/hooks/pistack-title.mjs` が pi の env を
 *     継承して呼ばれる）。そこで書くとタイトルが `● CC - ...`（Cursor の入力では
 *     `cursor/unknown`）になり、ホストの pi の `● π - ...` を上書きし、CSI 22 t / 23 t も
 *     二重になる。子が SIGKILL されると pop が漏れるため、タイトルだけでなく状態ファイルも書かない。
 *   - Claude Code の非対話の起動（`claude -p` と Agent SDK。`CLAUDE_CODE_ENTRYPOINT` が `sdk-` で始まり、
 *     `CLAUDE_CODE_SESSION_ATTENDED` が `1` でない）でも
 *     何もしない。対話のセッションの中から起動されると、祖先の探索で親の端末に届く。強制終了で pop が
 *     漏れると親のタイトルが積まれたまま残り、親の終了時の pop が起動前のタイトルに戻らない（親が生きている間は記録でも戻せない）。
 *   - slug は、claim の取得の次に来る親の hook で出る。`session-claim.sh` がホストのセッションを1つに
 *     決められないとき（ID が無い、複数のホストの ID がある）は、`CC - <dir>` のままになる。
 *     サブエージェントの中の hook（`agent_id` がある）は slug を読まない。
 *   - IDE を端末から起動し、IDE がその端末を制御端末か標準入出力として持ち続けると、IDE の中の hook が
 *     起動元の端末のタイトルを書き換える。端末で動く CLI と区別できないので防がない。避け方は README にある。
 */
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const STATUS_RUNNING = "●";
/** 自律走行中。席を外してよい。 */
const STATUS_AUTONOMOUS = "▶";
/** 完了。 */
const STATUS_WAITING = "✓";
/** ユーザの答えや操作を待っている。 */
const STATUS_ASKING = "?";
const TITLE_STACK_PUSH = "\x1b[22t";
const TITLE_STACK_POP = "\x1b[23t";
// サブエージェントの表示と答え待ちは、終わりのイベントが来なかったとき（中断など）に残りうる。期限で捨てる。
const OVERLAY_MAX_AGE_MS = 6 * 60 * 60 * 1000;

// 最後の応答がユーザの答えを求めて終わっているかの判定。pi の拡張の asksUser と同じ内容に保つ。
const LIST = /^(?:[-*+]|[(（]?\d{1,3}[.)）]|[(（]?[a-z][.)）])\s+/;
// 記号としての「?」や URL の ? は拾わない
const QUESTION_MARK = /[^\s「『"'(（\[][?？](?![\w=&/%#])/;
const KA = /(?:ますか|ですか|でしょうか|ましょうか|ませんか|よいか|いいか|良いか)(?:[。．.）)」』]|$)/;
// 依頼の形だけを拾う。「ご指定いただいた」のような済んだことの説明は拾わない
const ANSWER = "(?:答えて|回答して|選んで|選択して|指定して|決めて|指示して|返信して|入力して|承認して|許可して|教えて|知らせて|聞かせて|書いて|お答え|ご回答|お選び|ご選択|ご指定|ご指示|ご返信|ご判断|ご承認|お知らせ|お聞かせ)";
const PLEASE = "(?:ください|下さい|(?:いただ|頂)(?:け(?!た|まし|るように)|きた[いく]|きますよう))";
const REQUEST = new RegExp(`${ANSWER}${PLEASE}|(?:回答|返答|返信|選択|指定|指示|判断|承認)を?お願い`);
// 番号で答える指示と案内。「番号で選べるようにした」のような説明は拾わない
const BY_NUMBER = new RegExp(
  `番号(?:で|を|だけ)[^。]{0,20}(?:(?:${ANSWER}|返して)(?:${PLEASE}|[)）」。．！!\\s]*$)|お願い|答えられます|(?:回答|返信)できます)`,
);
// 「問題があれば教えてください」のような条件付きの定型句は、答えを待つ文としない
const CONDITION = /あれば|場合|なら|たら|(?<!なけ)れば|ときは|時は|必要に応じて/;
const REQUEST_EN = /\b(?:let me know|tell me|reply with|please (?:reply|respond|choose|select|pick|answer|specify|confirm|approve)|(?:choose|pick|select) (?:one|an option|a number|from|between))\b/i;
const CONDITION_EN = /\b(?:if|when|once|should you)\b/i;
// 報告に写した依頼の行。依頼の文が疑問文でも、答えを待ってはいない
const QUOTED = /^依頼[^:：]{0,10}[:：]/;

/**
 * 本文の末尾が質問か。見るのは最後の段落、その直前か末尾にある一覧、一覧の直前の1行だけ。
 * コードブロック（本文として読む text / md などを除く）、引用行、HTML コメントは除く。
 */
export function asksUser(text) {
  if (typeof text !== "string") return false;
  const lines = [];
  let fence = null;
  for (const raw of stripComments(text.replace(/\r\n?/g, "\n")).split("\n")) {
    const line = raw.trim();
    const mark = /^(`{3,}|~{3,})\s*([\w+-]*)/.exec(line);
    if (fence) {
      if (mark && mark[1][0] === fence.char && mark[1].length >= fence.length && !mark[2]) { fence = null; continue; }
      if (!fence.prose) continue;
    } else if (mark) {
      fence = { char: mark[1][0], length: mark[1].length, prose: /^(?:|text|txt|md|markdown)$/i.test(mark[2]) };
      continue;
    }
    if (line.startsWith(">")) continue;
    lines.push({ line: line.replace(/`[^`]*`/g, "X").replace(/\*\*|__/g, ""), indented: /^(?: {2}|\t)/.test(raw) });
  }
  const blocks = [];
  let open = false;
  let quoted = false;
  for (const { line, indented } of lines) {
    if (!line || /^(?:-{3,}|\*{3,}|_{3,})$/.test(line)) { open = false; continue; }
    const list = LIST.test(line);
    const last = blocks[blocks.length - 1];
    // 空行のあとでも、字下げした行は一覧の項目の続きである
    const inList = last?.list && (list || open || indented);
    if (list) quoted = QUOTED.test(line.replace(LIST, ""));
    const skip = quoted && (list || (inList && indented));
    if (inList || (open && last && !list)) { if (!skip) last.lines.push(line); }
    else blocks.push({ list, lines: skip ? [] : [line] });
    open = true;
  }
  const tail = [];
  let i = blocks.length - 1;
  if (i >= 0 && !blocks[i].list) tail.push(...blocks[i--].lines);
  if (i >= 0 && blocks[i].list) {
    tail.push(...blocks[i].lines);
    if (i > 0) tail.push(blocks[i - 1].lines[blocks[i - 1].lines.length - 1]);
  }
  return tail.some((line) => line.split(/(?<=[。！!])/).some(asks));
}

/** HTML コメントを除く。閉じないコメントは残す。正規表現では、閉じない開始記号が続くと時間が長さの2乗で伸びる。 */
function stripComments(text) {
  let out = "";
  let from = 0;
  for (;;) {
    const start = text.indexOf("<!--", from);
    const end = start === -1 ? -1 : text.indexOf("-->", start + 4);
    if (end === -1) return out + text.slice(from);
    out += text.slice(from, start);
    from = end + 3;
  }
}

function asks(s) {
  if (QUESTION_MARK.test(s) || KA.test(s.trim()) || BY_NUMBER.test(s)) return true;
  if (REQUEST.test(s) && !CONDITION.test(s)) return true;
  return REQUEST_EN.test(s) && !CONDITION_EN.test(s);
}

/** 1行から制御文字（C0 と DEL）を落とす。タイトルに端末制御を差し込ませない。 */
function sanitize(value) {
  return typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f]/g, "").trim() : "";
}

/** slug として使える値だけを返す。使えなければ空文字。pi の拡張の cleanSlug と同じ内容に保つ。 */
function cleanSlug(value) {
  const line = typeof value === "string" ? value.split("\n", 1)[0] : "";
  if (/[ \t\v\f\r/\\]/.test(line)) return "";
  const slug = sanitize(line);
  return slug === "." || slug === ".." ? "" : slug;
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
  afterAgentResponse: "AgentResponse",
};

/** 答え待ちの検知だけに使うイベント。サブエージェントの中からも来るので、親のモデルと effort を更新しない。 */
const WAIT_EVENTS = new Set([
  "PermissionRequest",
  "PostToolBatch",
  "Notification",
  "Elicitation",
  "ElicitationResult",
  "Interrupt",
  "AgentResponse",
]);
const WAIT_KINDS = new Set(["tool", "elicitation", "notice"]);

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

/** slug ファイルの名前。`session-claim.sh` の title_session_key と同じ規則。セッション ID が無ければ null。 */
function slugKey(host, input) {
  let id = "";
  if (host === "cursor" && typeof input.conversation_id === "string") id = input.conversation_id;
  if (!id && typeof input.session_id === "string") id = input.session_id;
  return id ? `${host}-${id}`.replace(/[/:]/g, "_") : null;
}

/**
 * 自分の slug ファイルを、作業ディレクトリと CLAUDE_PROJECT_DIR から上へすべて探す。
 * claim を取ったディレクトリの下位に移ったあとの hook でも見つけるためである。
 */
function findSlugFiles(key, input) {
  const found = new Map();
  if (!key) return [];
  for (const start of [workDir(input), process.env.CLAUDE_PROJECT_DIR]) {
    if (!start) continue;
    let dir = path.resolve(start);
    for (;;) {
      const file = path.join(dir, ".pistack", "tmp", "titles", key);
      try {
        const stat = fs.lstatSync(file);
        const uid = ownUid();
        // 他人が用意したファイルと symlink をタイトルに使わない
        if (stat.isFile() && (uid === null || stat.uid === uid)) found.set(file, stat.mtimeMs);
      } catch {
        // 無ければ上を探す
      }
      const parent = path.dirname(dir);
      if (parent === dir) break;
      dir = parent;
    }
  }
  return [...found].map(([file, mtime]) => ({ file, mtime }));
}

/**
 * 一番新しい slug ファイルを状態に取り込む。slug ファイルは claim を取ったディレクトリごとに残るので、
 * 取り込み済みのものより古いファイルは使わない（作業ディレクトリが戻っても、前の slug に戻さない）。
 */
function refreshSlug(state, key, input) {
  const [latest] = findSlugFiles(key, input).sort((a, b) => b.mtime - a.mtime);
  if (!latest || latest.mtime < state.slugMtime) return;
  try {
    const slug = cleanSlug(fs.readFileSync(latest.file, "utf8"));
    if (!slug) return;
    state.slug = slug;
    state.slugMtime = latest.mtime;
  } catch {
    // 読めなければ今の slug を残す
  }
}

function emptyState() {
  return { active: null, slug: "", slugMtime: 0, running: false, autonomous: false, model: "", effort: "", overlays: [], asked: false, waits: [] };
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
    state.slug = cleanSlug(parsed.slug);
    if (typeof parsed.slugMtime === "number") state.slugMtime = parsed.slugMtime;
    state.running = parsed.running === true;
    state.autonomous = parsed.autonomous === true;
    if (typeof parsed.model === "string") state.model = parsed.model;
    if (typeof parsed.effort === "string") state.effort = parsed.effort;
    if (Array.isArray(parsed.overlays)) {
      state.overlays = parsed.overlays
        .filter((o) => o && typeof o.key === "string" && typeof o.skill === "string" && typeof o.model === "string")
        .map((o) => {
          const overlay = { key: o.key, skill: o.skill, model: o.model };
          if (typeof o.agentId === "string" && o.agentId) overlay.agentId = o.agentId;
          if (typeof o.agentType === "string" && o.agentType) overlay.agentType = o.agentType;
          if (o.background === true) overlay.background = true;
          if (typeof o.expires === "number") overlay.expires = o.expires;
          return overlay;
        });
    }
    state.asked = parsed.asked === true;
    if (Array.isArray(parsed.waits)) {
      state.waits = parsed.waits
        .filter(
          (w) =>
            w &&
            WAIT_KINDS.has(w.kind) &&
            typeof w.agent === "string" &&
            typeof w.name === "string" &&
            typeof w.input === "string" &&
            typeof w.expires === "number",
        )
        .map((w) => ({ agent: w.agent, kind: w.kind, name: w.name, input: w.input, expires: w.expires }));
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

/** 裏のサブエージェントやタスクが終わって Claude Code が自分で始めた入力か。ユーザの入力と区別する欄は無い。 */
function isAutomaticPrompt(prompt) {
  return (
    typeof prompt === "string" &&
    /^\s*(?:Another Claude session sent a message:\s*)?<(?:task-notification|agent-message)[\s>]/.test(prompt)
  );
}

/** ツール入力のパスが `skills/<name>/SKILL.md` または `SKILL.en.md` を実パスで指していれば、その name。 */
function skillFromReadPath(toolInput, cwd, skillsDir, skills) {
  if (!toolInput || typeof toolInput !== "object") return null;
  for (const field of ["file_path", "path", "target_file"]) {
    const value = toolInput[field];
    if (typeof value !== "string" || !value) continue;
    const resolved = realpathOrNull(path.resolve(cwd, value.split("\\").join("/")));
    if (!resolved) continue;
    const rel = path.relative(skillsDir, resolved).split(path.sep);
    if (rel.length === 2 && /^SKILL(?:\.en)?\.md$/.test(rel[1]) && skills.has(rel[0])) return rel[0];
  }
  return null;
}

/** PdM が自分でやるステップの開始の合図。extensions/pistack-title.ts と同じ内容に保つ。 */
const SELF_STEP_COMMAND =
  /^\s*(?:(?:(?:\/usr)?\/bin\/)?bash[ \t]+)?(?:"([^"$`\\]+)"|'([^']+)'|([^\s"'$`\\;&|<>()]+))\s*$/;

/**
 * シェルのコマンドが、合図のスクリプトの実行そのものか。
 * パスを含むだけのコマンド、引数付き、ほかのコマンドとの連結は合図としない。
 */
function isSelfStepStart(command, cwd, skillsDir) {
  const match = typeof command === "string" ? SELF_STEP_COMMAND.exec(command) : null;
  const target = match && (match[1] ?? match[2] ?? match[3]);
  if (!target || path.basename(target) !== "self-step-start.sh") return false;
  return realpathOrNull(path.resolve(cwd, target)) === path.join(skillsDir, "ichy-mode", "scripts", "self-step-start.sh");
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

/** 先頭の記号。答え待ち、サブエージェントの表示、実行中、質問で終わったターン、完了の順に見る。 */
function markFor(state) {
  if (state.waits.length > 0) return STATUS_ASKING;
  if (state.overlays.length > 0 || state.running) return state.autonomous ? STATUS_AUTONOMOUS : STATUS_RUNNING;
  return state.asked ? STATUS_ASKING : STATUS_WAITING;
}

function titleFor(host, input, state) {
  const prefix = "CC";
  const base = state.slug || `${prefix} - ${sanitize(path.basename(workDir(input)))}`;
  const overlay = state.overlays[state.overlays.length - 1];
  if (overlay) return `${markFor(state)} ${base} · ${overlay.skill} ${overlay.model}`;
  if (!state.active) return null;
  const label = parentLabel(host, state);
  const body = label ? `${base} · ${state.active} ${label}` : `${base} · ${state.active}`;
  return `${markFor(state)} ${body}`;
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

export function systemDeps() {
  return {
    pid: process.pid,
    hasProc: fs.existsSync("/proc/self/stat"),
    readLink: (p) => fs.readlinkSync(p),
    readFile: (p) => fs.readFileSync(p, "utf8"),
    ps: (args) => execFileSync("ps", args, { encoding: "utf8", timeout: 500, stdio: ["ignore", "pipe", "ignore"] }),
  };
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

// 非ブロッキングの fd で、端末の出力が詰まっているときに待つ上限
const TTY_WRITE_TIMEOUT_MS = 500;

/** 非ブロッキングの fd へ全部書く。EAGAIN は上限まで待って書き直し、超えたら投げる。 */
function writeAll(fd, text, io) {
  const buffer = Buffer.from(text, "utf8");
  const deadline = Date.now() + TTY_WRITE_TIMEOUT_MS;
  let offset = 0;
  while (offset < buffer.length) {
    try {
      offset += io.writeSync(fd, buffer, offset);
    } catch (error) {
      if (error.code !== "EAGAIN" || Date.now() >= deadline) throw error;
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 10);
    }
  }
}

/**
 * 制御端末が無いときの書き込み。祖先の端末を順に開き、開いた fd を検査して、通った最初の fd にだけ書く。
 * 検査と書き込みが同じ fd なので、間にパスの指す先が変わっても別の対象には書かない。
 * 書いた端末のパスを返す。書ける端末が無ければ null。
 */
export function writeAncestorTerminal(text, deps = systemDeps(), io = fs) {
  const uid = ownUid();
  // O_NOCTTY は端末を制御端末にしないため。O_NONBLOCK は、対象が FIFO などに変わっていても open で止まらないため
  const { O_WRONLY, O_APPEND, O_NOCTTY = 0, O_NONBLOCK = 0 } = fs.constants;
  for (const candidate of ancestorTerminals(deps)) {
    let fd;
    let passed = false;
    try {
      fd = io.openSync(candidate, O_WRONLY | O_APPEND | O_NOCTTY | O_NONBLOCK);
      passed = isOwnTerminal(io.fstatSync(fd), uid);
      if (!passed) continue;
      writeAll(fd, text, io);
      return candidate;
    } catch {
      // 消えた端末や開けない端末は飛ばす。書き始めた後の失敗では、別の端末へは書かない
      if (passed) return null;
    } finally {
      if (fd !== undefined) {
        try {
          io.closeSync(fd);
        } catch {
          // 閉じられなくても続ける
        }
      }
    }
  }
  return null;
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
    writeAncestorTerminal(text);
  } catch {
    // 端末が無い（IDE、CI、非対話）ときは何もしない
  }
}

// --- 積んだ段の記録。hook と pi の拡張で同じ内容に保つ ---
// `<tmp>/pistack-title-stack-<dev>-<ino>-<pid>` が、端末に積んだまま戻していない1段を表す。<dev> と <ino> は端末、
// <pid> はホストのプロセスで、中身はその起動時刻（取れなければ空行）。持ち主が死んだ記録は、次の起動が段を戻してから消す。

function stackRecordPath(terminal, pid) {
  let tmp = process.env.TMPDIR ?? "";
  while (tmp.endsWith("/")) tmp = tmp.slice(0, -1);
  return path.join(tmp || "/tmp", `pistack-title-stack-${terminal.dev}-${terminal.ino}-${pid}`);
}

/** `/proc/<pid>/stat` の状態と起動時刻（22番目の値）。`comm` に空白や `)` が入るので、最後の `)` の後ろを数える。 */
function procStat(pid) {
  try {
    const stat = fs.readFileSync(`/proc/${pid}/stat`, "utf8");
    const rest = stat.slice(stat.lastIndexOf(")") + 2).split(" ");
    return { state: rest[0] ?? "", start: rest[19] ?? "" };
  } catch {
    return null;
  }
}

/** プロセスの起動時刻。取れなければ空文字。 */
function startTime(pid) {
  if (fs.existsSync("/proc/self/stat")) return procStat(pid)?.start ?? "";
  try {
    const env = { ...process.env, LC_ALL: "C", TZ: "UTC" };
    return execFileSync("ps", ["-o", "lstart=", "-p", String(pid)], { encoding: "utf8", env, timeout: 500, stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return "";
  }
}

/** 記録の持ち主が生きているか。PID の再利用は起動時刻の違いで見分ける。 */
function ownerAlive(pid, recorded) {
  try {
    process.kill(pid, 0);
  } catch {
    // EPERM も、自分のホストではないので死んだものとする
    return false;
  }
  if (procStat(pid)?.state === "Z") return false;
  if (!recorded) return true;
  const current = startTime(pid);
  return !current || current === recorded;
}

/** 自分が所有する通常ファイルか。symlink は辿らない。無ければ投げる。 */
function isOwnRecord(file) {
  const stat = fs.lstatSync(file);
  return stat.isFile() && (typeof process.getuid !== "function" || stat.uid === process.getuid());
}

/**
 * 同じ端末の、持ち主の死んだ記録を消し、自分の記録を作る。`dead` は消せた数（同時に起動しても二重に数えない）。
 * 記録を作れなければ `record` は null。
 */
function takeStackRecord(terminal, pid) {
  const record = stackRecordPath(terminal, pid);
  const dir = path.dirname(record);
  const prefix = path.basename(record).slice(0, -String(pid).length);
  let dead = 0;
  let names = [];
  try {
    names = fs.readdirSync(dir);
  } catch {
    // 読めなければ数えない
  }
  for (const name of names) {
    const owner = name.startsWith(prefix) ? name.slice(prefix.length) : "";
    if (!/^\d+$/.test(owner)) continue;
    const file = path.join(dir, name);
    try {
      if (!isOwnRecord(file)) continue;
      if (ownerAlive(Number(owner), fs.readFileSync(file, "utf8").split("\n", 1)[0].trim())) continue;
      fs.unlinkSync(file);
      dead += 1;
    } catch {
      // 読めない記録と、ほかの起動が先に消した記録は数えない
    }
  }
  try {
    if (fs.lstatSync(record, { throwIfNoEntry: false })) {
      // symlink と他人のファイルは消さず、記録を作らない
      if (!isOwnRecord(record)) return { dead, record: null };
      fs.unlinkSync(record);
    }
    fs.writeFileSync(record, `${startTime(pid)}\n`, { flag: "wx", mode: 0o600 });
    return { dead, record };
  } catch {
    return { dead, record: null };
  }
}

function removeStackRecord(file) {
  try {
    if (isOwnRecord(file)) fs.unlinkSync(file);
  } catch {
    // 無ければそれでよい
  }
}

// 持ち主にしないシェル。hook と `sh -c` はすぐ終わる。claim.sh の claim_agent_pid と同じ一覧
const OWNER_SHELLS = new Set(["bash", "sh", "dash", "ash", "ksh", "zsh", "busybox"]);

/** 祖先のうち、シェルでない最初のプロセス。特定できなければ null。 */
function hostProcess() {
  const hasProc = fs.existsSync("/proc/self/stat");
  const table = new Map();
  if (!hasProc) {
    try {
      for (const line of String(systemDeps().ps(["-A", "-o", "pid=,ppid=,comm="])).split("\n")) {
        const row = /^\s*(\d+)\s+(\d+)\s+(.+?)\s*$/.exec(line);
        if (row) table.set(Number(row[1]), { ppid: Number(row[2]), comm: row[3] });
      }
    } catch {
      return null;
    }
  }
  let pid = process.ppid;
  for (let depth = 0; depth < ANCESTOR_DEPTH && pid > 1; depth += 1) {
    let comm = "";
    let next = null;
    if (hasProc) {
      try {
        comm = fs.readFileSync(`/proc/${pid}/comm`, "utf8").trim();
      } catch {
        return null;
      }
      next = procParent(pid, systemDeps());
    } else {
      const row = table.get(pid);
      comm = row?.comm ?? "";
      next = row?.ppid ?? null;
    }
    if (!comm) return null;
    if (!OWNER_SHELLS.has(path.basename(comm).replace(/^-/, ""))) return pid;
    pid = next;
  }
  return null;
}

/** 記録の鍵の端末の stat。`/dev/tty` は端末ごとの値にならないので使わない。 */
function stackTerminal() {
  const override = process.env.PISTACK_TITLE_TTY;
  const candidates = override ? [override] : ancestorTerminals(systemDeps());
  for (const candidate of candidates) {
    try {
      const stat = fs.statSync(candidate);
      if (override || isOwnTerminal(stat, ownUid())) return stat;
    } catch {
      // 消えた端末は飛ばす
    }
  }
  return null;
}

/** 端末とホストのプロセス。どちらかを特定できなければ null。 */
function stackOwner() {
  const terminal = stackTerminal();
  const pid = terminal ? hostProcess() : null;
  return pid ? { terminal, pid } : null;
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

/** `Agent` / `Task` の種別が、組み込みの汎用か（Claude Code は `general-purpose`、Cursor は `generalPurpose`）。省略も汎用である。 */
function isGeneralAgentType(type) {
  return type === undefined || type === "" || type === "general-purpose" || type === "generalPurpose";
}

/** サブエージェントのプロンプトの先頭。`shared/hosts.md` の「サブエージェントの起動方法」が決める形である。 */
const CHILD_PROMPT = /^\s*Read[ \t]+[`"']?([^\n`"']+?\/SKILL(?:\.en)?\.md)[`"']?[ \t]+before anything else\b/;

/**
 * 起動するサブエージェントの pistack の役割（スキル名）。pistack のサブエージェントでなければ null。
 * 汎用の種別は pistack 以外でも使うので、プロンプトの先頭がこのリポジトリの SKILL.md を指すときだけ役割とする。
 * 種別がスキル名の起動は、配布していた定義を読み込んだまま動いているセッションのものである。
 */
function childSkill(toolInput, cwd, skillsDir, skills) {
  const type = toolInput.subagent_type;
  if (typeof type === "string" && skills.has(type)) return type;
  if (!isGeneralAgentType(type) || typeof toolInput.prompt !== "string") return null;
  const match = CHILD_PROMPT.exec(toolInput.prompt);
  return match ? skillFromReadPath({ file_path: match[1] }, cwd, skillsDir, skills) : null;
}

/** PostToolUse の tool_response が非同期起動（バックグラウンドのサブエージェント）を示すか。 */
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

/** 残っている裏のタスクがシェルだけか。サブエージェントなどは終わると自動で再開するので、シェルと区別する。 */
function onlyShellsLeft(input) {
  return hasBackgroundTasks(input) && input.background_tasks.every((t) => t?.type === "shell");
}

/** ツール入力の照合用の値。コマンドや質問文を状態ファイルに残さないよう、ハッシュだけを使う。 */
function inputDigest(value) {
  return createHash("sha256").update(JSON.stringify(value ?? null)).digest("hex");
}

function withoutNotice(waits) {
  return waits.filter((w) => w.kind !== "notice");
}

/** 条件に合う待ちを1件だけ除く。同じ入力の待ちが並んでも、終わった分だけ減らす。 */
function dropOneWait(waits, match) {
  const index = waits.findIndex(match);
  return index === -1 ? waits : waits.filter((_, i) => i !== index);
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

/**
 * Claude Code の非対話の起動か。自分の画面を持たないので、端末のタイトルに触らない。
 * 対話の起動は、継承した `sdk-` の値を直さない（`claude -p` の中で起動した tmux など）。Claude Code が起動のたびに
 * 入れ直す CLAUDE_CODE_SESSION_ATTENDED が `1` なら対話とみなす。この env が無い版は起動元だけで決める。
 */
function isHeadlessClaude(host) {
  if (host !== "claude" || process.env.CLAUDE_CODE_SESSION_ATTENDED === "1") return false;
  return (process.env.CLAUDE_CODE_ENTRYPOINT ?? "").startsWith("sdk-");
}

function handle(input) {
  if (piIsHost()) return;
  const host = detectHost(input);
  if (isHeadlessClaude(host)) return;
  const skillsDir = repoSkillsDir();
  // リポジトリ外に置かれた（コピーされた）hook では何もしない
  if (!skillsDir) return;
  const skills = pistackSkills(skillsDir);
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
  // サブエージェントの中の hook は、親の直近スキルと slug を変えない
  const inSubagent = typeof input.agent_id === "string" && input.agent_id !== "";
  const titleKey = slugKey(host, input);
  if (!inSubagent && event !== "SessionEnd") refreshSlug(state, titleKey, input);
  const now = Date.now();
  state.overlays = state.overlays.filter((o) => typeof o.expires === "number" && o.expires > now);
  state.waits = state.waits.filter((w) => w.expires > now);
  // 待ちを数える単位。親は空文字
  const agent = sanitize(input.agent_id);
  // 親のターンの状態は親の hook だけが書く。裏のサブエージェントは、親が中断や API エラーで止まったあともツールを使う。
  // Cursor の扱いは変えない
  const resumeParent = () => {
    if (host !== "cursor" && agent) return;
    state.running = true;
    state.asked = false;
  };
  // 待ちは確認やダイアログが出ていることだけを示すので、親のターンの状態は書かない。通知と MCP の入力要求は、
  // 裏のサブエージェントの分が agent_id なしで来ると親の分と区別できない。表示の ? は待ちの一覧だけで出る
  const beginWait = (kind, name, digest) => {
    state.waits = withoutNotice(state.waits);
    state.waits.push({ agent, kind, name, input: digest, expires: now + OVERLAY_MAX_AGE_MS });
  };
  const cwd = workDir(input);
  const chunks = [];
  let writeTitle = true;
  let popped = false;

  if (!WAIT_EVENTS.has(event)) {
    if (typeof input.model === "string" && sanitize(input.model)) state.model = sanitize(input.model);
    if (input.effort && typeof input.effort === "object" && typeof input.effort.level === "string") {
      const effort = sanitize(input.effort.level);
      if (effort) state.effort = effort;
    }
  }

  switch (event) {
    case "SessionStart": {
      const source = typeof input.source === "string" ? input.source : "";
      if (source !== "clear" && source !== "compact") {
        const owner = stackOwner();
        const dead = owner ? takeStackRecord(owner.terminal, owner.pid).dead : 0;
        for (let i = 0; i < dead; i += 1) chunks.push(TITLE_STACK_POP);
        chunks.push(TITLE_STACK_PUSH);
      }
      // 自律走行の途中の圧縮では、親がそのまま動き続ける
      if (source !== "compact") state.autonomous = false;
      if (!state.autonomous) state.running = false;
      // 裏のサブエージェントは圧縮のあとも動き続け、終わりは SubagentStop で来る
      state.overlays = source === "compact" ? state.overlays.filter((o) => o.background === true) : [];
      if (source !== "compact") {
        state.asked = false;
        state.waits = [];
      }
      break;
    }
    case "UserPromptSubmit": {
      resumeParent();
      // 裏のサブエージェントの許可確認は、親に次のプロンプトが来ても表示されたままである
      state.waits = withoutNotice(state.waits).filter((w) => w.agent !== "");
      // 実行中のバックグラウンドのサブエージェントは残し、起動前に取り残された表示だけ消す
      state.overlays = state.overlays.filter((o) => o.background === true);
      // ユーザの入力で始まる実行は、裏のサブエージェントが動いていなければ自律走行ではない。
      // Cursor は裏のサブエージェントの終わりを知らせないので、残った表示では判断しない
      if (!inSubagent && !isAutomaticPrompt(input.prompt)) {
        state.autonomous = host !== "cursor" && state.overlays.length > 0;
      }
      const name = inSubagent ? null : skillFromPrompt(input.prompt, skills);
      if (name) state.active = name;
      break;
    }
    case "PreToolUse": {
      // 並行するツールの開始で消さないよう、待ちには触らない
      resumeParent();
      const tool = typeof input.tool_name === "string" ? input.tool_name : "";
      const toolInput = input.tool_input && typeof input.tool_input === "object" ? input.tool_input : {};
      if (tool === "Skill" && !inSubagent && typeof toolInput.skill === "string" && skills.has(toolInput.skill)) {
        state.active = toolInput.skill;
      }
      const child = isAgentTool(tool) ? childSkill(toolInput, cwd, skillsDir, skills) : null;
      if (child) {
        const model = sanitize(toolInput.model) || "inherit";
        const key = toolUseKey(input);
        state.overlays = state.overlays.filter((o) => o.key !== key);
        const overlay = { key, skill: child, model, expires: now + OVERLAY_MAX_AGE_MS };
        overlay.agentType = sanitize(toolInput.subagent_type) || "general-purpose";
        if (toolInput.run_in_background === true) overlay.background = true;
        state.overlays.push(overlay);
        state.autonomous = true;
      }
      // シェルのツール名は Claude Code が Bash、Cursor が Shell
      if ((tool === "Bash" || tool === "Shell") && !inSubagent && isSelfStepStart(toolInput.command, cwd, skillsDir)) {
        state.autonomous = true;
      }
      break;
    }
    case "PostToolUse": {
      resumeParent();
      const tool = typeof input.tool_name === "string" ? input.tool_name : "";
      // 質問とプランの確認は、回答が tool_input に足されるので入力を比べない
      const anyInput = tool === "AskUserQuestion" || tool === "ExitPlanMode";
      const digest = inputDigest(input.tool_input);
      state.waits = dropOneWait(
        withoutNotice(state.waits),
        (w) => w.kind === "tool" && w.agent === agent && w.name === tool && (anyInput || w.input === digest),
      );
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
      if (agentId) state.waits = state.waits.filter((w) => w.agent !== agentId);
      const before = state.overlays.length;
      if (agentId) state.overlays = state.overlays.filter((o) => o.agentId !== agentId);
      // PostToolUse より先に SubagentStop が来た起動待ち（agentId 未記録）は、同じ種別のものを1つだけ落とす
      if (state.overlays.length === before && agentType) {
        for (let i = state.overlays.length - 1; i >= 0; i -= 1) {
          const o = state.overlays[i];
          if (o.background === true && !o.agentId && (o.agentType ?? o.skill) === agentType) {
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
      state.waits = state.running ? withoutNotice(state.waits).filter((w) => w.agent !== "") : [];
      if (host !== "cursor") {
        state.asked = (!state.running || onlyShellsLeft(input)) && asksUser(input.last_assistant_message);
        // シェルが動いていても、質問で終わったなら答えを待って止まっている
        if (state.asked) state.running = false;
      }
      // Cursor の本文は afterAgentResponse で来る。順序は決まらないので、ここでは中断と失敗だけ消す
      else if (input.status === "aborted" || input.status === "error") state.asked = false;
      // バックグラウンドのサブエージェントは止まるまで出す。同期のサブエージェントの残りだけ消す
      state.overlays = state.overlays.filter((o) => o.background === true);
      // 裏のサブエージェントかタスクが残っていれば、自動の再開まで自律走行を続ける。Cursor は残りが分からないので終える
      if (host === "cursor" || (!state.running && state.overlays.length === 0)) state.autonomous = false;
      break;
    }
    case "StopFailure": {
      // サブエージェントのエラーでは親のターンは終わらない
      if (inSubagent) return;
      // Stop は来ない。本文はエラー文なので質問の判定に使わず、入力を待つ状態にする
      state.running = false;
      state.autonomous = false;
      state.asked = true;
      state.waits = withoutNotice(state.waits).filter((w) => w.agent !== "");
      state.overlays = state.overlays.filter((o) => o.background === true);
      break;
    }
    case "PermissionRequest": {
      beginWait("tool", typeof input.tool_name === "string" ? input.tool_name : "", inputDigest(input.tool_input));
      break;
    }
    case "Elicitation": {
      beginWait("elicitation", sanitize(input.mcp_server_name), "");
      break;
    }
    case "ElicitationResult": {
      const name = sanitize(input.mcp_server_name);
      state.waits = dropOneWait(state.waits, (w) => w.kind === "elicitation" && w.name === name);
      break;
    }
    case "Notification": {
      // PermissionRequest が来ない許可確認（sandbox のネットワークなど）を拾う。ほかの待ちがあれば同じ確認の通知である
      if (input.notification_type !== "permission_prompt" || state.waits.length > 0) return;
      beginWait("notice", "", "");
      break;
    }
    case "PostToolBatch": {
      // 失敗や拒否では PostToolUse が来ないので、ここで残りを消す
      state.waits = withoutNotice(state.waits).filter((w) => w.agent !== agent);
      break;
    }
    case "Interrupt": {
      // 中断では Stop が来ない。待ちも自律走行も無い中断は、次の hook に任せる
      if (state.waits.length === 0 && !state.autonomous && input.reason !== "permission_denied") return;
      state.autonomous = false;
      state.waits = [];
      state.asked = false;
      state.running = false;
      state.overlays = state.overlays.filter((o) => o.background === true);
      break;
    }
    case "AgentResponse": {
      state.asked = asksUser(input.text);
      break;
    }
    case "SessionEnd": {
      writeTitle = false;
      const reason = typeof input.reason === "string" ? input.reason : "";
      if (reason !== "clear") {
        chunks.push(TITLE_STACK_POP);
        popped = true;
      }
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
    for (const target of [file, ...findSlugFiles(titleKey, input).map((f) => f.file)]) {
      try {
        fs.unlinkSync(target);
      } catch {
        // 無ければそれでよい
      }
    }
  } else {
    writeState(file, state);
  }
  writeTerminal(chunks);
  // 先に消すと、書く前に打ち切られたときに記録の無い1段が残る
  if (popped) {
    const owner = stackOwner();
    if (owner) removeStackRecord(stackRecordPath(owner.terminal, owner.pid));
  }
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
