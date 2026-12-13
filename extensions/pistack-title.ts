/**
 * pistack terminal title
 *
 * pistack スキルをターミナルのウィンドウタイトルに出す。実行が終わっても直近の
 * スキル名を出したままにする（複数ターミナルで review と fix を交互に回したとき、
 * どのターミナルがどの段階だったかを見分けるため）。
 *
 *   π - pistack                       （スキル未実行。pi の既定タイトル。拡張は触らない）
 *   ● π - pistack · ichy-review anthropic/claude-sonnet-4-5 high
 *                                     （実行中。モデルは ctx から組む）
 *   ✓ π - pistack · ichy-review anthropic/claude-sonnet-4-5 high
 *                                     （入力待ち。完了も同じ記号。スキル名とモデルは残す）
 *
 * 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ。次のどちらかで
 * 「実行中」とみなす。
 *   - pi が展開する `/skill:<name> ...` で起動したとき（`input`。実際に run が
 *     始まってから出すので、認証エラーなどで実行されなかった入力では出ない）
 *   - モデルがそのスキルの `SKILL.md` を読み終えたとき（`tool_result`。read が
 *     失敗した場合は出さない）
 * エージェントが落ち着いても（`agent_settled`）スキル名とモデルは戻さない。
 * 先頭の記号だけ `●` から `✓` に変える。通知もベルも出さない。別の
 * pistack スキルが始まったときだけ名前を差し替え、それ以外は run 開始ごとに
 * 同じ名前を `●` で書き直す。モデルは `ctx.model`（provider / id）と
 * `ctx.thinkingLevel` から `<provider>/<model> <effort>` に組む。model が
 * 無い、または provider / id が空のときはスキル名だけにする。thinkingLevel が
 * 空なら effort を付けず、末尾の空白も残さない。`/model` と Ctrl+P は
 * `model_select`、思考レベルの変更は `thinking_level_select` で、その場で
 * 書き直す。
 *
 * 既知の制約:
 *   - 「実行中」はスキルの利用意図ではなく、`/skill:` 起動と `SKILL.md` の read で
 *     判定する近似。モデルが説明のために `SKILL.md` を読んだだけでも出て、そのまま
 *     残る（別の pistack スキルが始まるか、`/reload` / セッション切替で拡張が作り直されるまで）。
 *   - スキル名を付けるときの接頭辞は pi の既定タイトルを複製している（pi に getter が無いため。
 *     `π - <session> - <dir>`）。リブランド配布（`piConfig.name` あり）では接頭辞が pi と異なり、
 *     スキル実行中のタイトルだけ `π - ...` になる。
 *   - `turn_start` では pi はタイトルを書き換えないので付け直さない。`/name` は
 *     `session_info_changed`、セッション切替・`/reload` は新しい拡張インスタンスで戻る。
 *   - UI があり stdout が TTY のとき、プロセスで最初の `session_start` でタイトルスタックへ
 *     CSI 22 t を1回だけ積む（pi の最初のタイトル書き込みより前）。終了（`session_shutdown` の
 *     reason が `quit`）では既定タイトルを書いたあと CSI 23 t を1回だけ戻す。対応する端末では
 *     pi 起動前のタイトルに戻る。対応しない端末はシーケンスを無視するので、既定タイトルが残る。
 *     `/reload` やセッション切替では積み直さず、`quit` 以外では戻さない。TTY でないときと
 *     UI が無いときはシーケンスを書かない。
 *   - ichy-mode が起動する子 pi は `--mode text`（UI なし）なのでタイトルを触らない。
 *     親は、状態ファイルがある間だけ子のスキル名とモデルを `●` 付きで出し、ファイルが消えたら
 *     直近のスキル名とモデル（ichy-mode の実行中なら ichy-mode）に戻す。戻るときの記号は
 *     親がまだ run 中なら `●`、落ち着いたあとなら `✓`。子の名前は残さない。
 *   - ただし子 pi が cursor / claude-code provider を使うと、その provider が起動する
 *     ローカルのエージェント実行環境で hooks が走り、`hooks/pistack-title.mjs` が
 *     `● CC - <dir> · <skill> cursor/<model>` を同じ端末へ書いてしまう（実測）。
 *     hook 側は pi がホスト（`PI_CODING_AGENT=true` / `AI_AGENT=pi`）なら何もしないので、
 *     タイトルはこの拡張が持つ。cursor provider は hook 入力の model が `unknown` のこともある。
 */
// default のプロパティで呼ぶ。名前付き import も `import * as` も、
// node:test の mock.method が差し替えた関数を見ない。
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const APP_TITLE = "π";
/** タイトルスタックへ今のタイトルを積む（CSI 22 t）。 */
const TITLE_STACK_PUSH = "\x1b[22t";
/** タイトルスタックから戻す（CSI 23 t）。 */
const TITLE_STACK_POP = "\x1b[23t";
/**
 * 積んだか、戻したか。拡張モジュールは `/reload` で再評価されるので、
 * プロセスに置いて push と pop を1対1に保つ。
 */
const TITLE_STACK_KEY = Symbol.for("pistack.terminalTitleStack");

type TitleStackState = { pushed: boolean; popped: boolean };

function titleStackState(): TitleStackState {
  const bag = globalThis as unknown as Record<symbol, TitleStackState | undefined>;
  const existing = bag[TITLE_STACK_KEY];
  if (existing) return existing;
  const created: TitleStackState = { pushed: false, popped: false };
  bag[TITLE_STACK_KEY] = created;
  return created;
}

function terminalCanTakeTitleStack(ctx: ExtensionContext): boolean {
  return ctx.hasUI && process.stdout.isTTY === true;
}

function pushTitleOnce(ctx: ExtensionContext): void {
  const state = titleStackState();
  if (state.pushed || !terminalCanTakeTitleStack(ctx)) return;
  state.pushed = true;
  process.stdout.write(TITLE_STACK_PUSH);
}

function popTitleOnce(ctx: ExtensionContext): void {
  const state = titleStackState();
  if (!state.pushed || state.popped || !terminalCanTakeTitleStack(ctx)) return;
  state.popped = true;
  process.stdout.write(TITLE_STACK_POP);
}

/** 実行中。タブの先頭で分かるように、制御文字ではない記号だけを使う。 */
const STATUS_RUNNING = "●";
/** 入力待ち。完了も同じ記号にする。 */
const STATUS_WAITING = "✓";

function statusTitle(body: string, runningNow: boolean): string {
  return `${runningNow ? STATUS_RUNNING : STATUS_WAITING} ${body}`;
}

/** 拡張自身の位置からリポジトリの `skills/` を求める（`extensions/` の隣）。 */
function repoSkillsDir(): string | null {
  try {
    const file = fs.realpathSync(fileURLToPath(import.meta.url));
    const dir = path.join(path.dirname(path.dirname(file)), "skills");
    return fs.statSync(dir).isDirectory() ? dir : null;
  } catch {
    return null;
  }
}

function realpathOrNull(target: string): string | null {
  try {
    return fs.realpathSync(target);
  } catch {
    return null;
  }
}

/** `skills/<name>/SKILL.md` を実パスで指しているか。 */
function isUnderSkillsDir(skillsDir: string, file: string): boolean {
  const rel = path.relative(skillsDir, file);
  return rel !== "" && !rel.startsWith("..") && !path.isAbsolute(rel);
}

function repoRoot(): string | null {
  try {
    const file = fs.realpathSync(fileURLToPath(import.meta.url));
    const dir = path.dirname(path.dirname(file));
    return fs.statSync(dir).isDirectory() ? dir : null;
  } catch {
    return null;
  }
}

/**
 * dispatch.sh と同じ規則。`ICHY_MODE_TITLE_STATE`、なければ /tmp 上の実パスキー。
 *
 * pi は `PI_SESSION_ID` を bash ツールの子プロセスにだけ注入し、拡張の
 * `process.env` には入れない。拡張は ctx のセッション id を使う。dispatch.sh は
 * 同じセッション id を子の環境変数として受け取るので、両者の key が一致する。
 */
function sessionKey(ctx: ExtensionContext): string {
  let id = "";
  try {
    id = ctx.sessionManager.getSessionId();
  } catch {
    id = "";
  }
  if (id) return id;
  // ctx から取れないホスト向けの明示上書き
  const fromEnv = process.env.PI_SESSION_ID;
  if (fromEnv && fromEnv.length > 0) return fromEnv;
  // セッション id が無いときは dispatch.sh と同じく親 cwd の実パス
  const cwd = ctx.cwd || process.cwd();
  return realpathOrNull(cwd) ?? cwd;
}

type StateBody = {
  file: string;
  mtimeMs: number;
  size: number;
  lines: string[];
};

function stateFilePath(root: string | null, key: string): string | null {
  const override = process.env.ICHY_MODE_TITLE_STATE;
  if (override && override.length > 0) return override;
  if (!root) return null;
  let tmp = process.env.TMPDIR ?? "";
  while (tmp.endsWith("/")) tmp = tmp.slice(0, -1);
  if (tmp.length === 0) tmp = "/tmp";
  // リポジトリだけだと同じチェックアウトを使う別セッションと衝突する。
  // 親セッション id（無ければ親の cwd）まで含める。key は呼び出し側が一度だけ解決する。
  const raw = `${root}/${key}`.split("/").join("_").split(":").join("_");
  return path.join(tmp, `pistack-subagent-title-${raw}`);
}

// 期限行が無いファイル（旧 dispatch / 手書き）は、更新からの経過時間で古さを判定する。
// SIGKILL などで dispatch の EXIT trap が走らずに残ったファイルは無視する。
const MAX_STATE_AGE_MS = 6 * 60 * 60 * 1000;

/** 1行から制御文字（ESC など）を落とす。タイトルに端末制御を差し込ませない。 */
function sanitize(value: string): string {
  return value.replace(/[\u0000-\u001f\u007f]/g, "").trim();
}

/**
 * dispatch.sh が書く状態ファイル（`<base>` と、並列の子が書く `<base>-<run id>`）を、
 * 新しい順に並べる。並列の子は同じ base を共有しないので、どれか1つが表示を決める。
 */
function candidateStateFiles(base: string): string[] {
  // 基の状態ファイルは従来どおり毎 tick stat する（読み込みは mtime が変わったときだけ）。
  const baseStat = fs.statSync(base, { throwIfNoEntry: false });
  const dir = path.dirname(base);
  const prefix = path.basename(base);
  let names: string[];
  try {
    names = fs.readdirSync(dir);
  } catch {
    return baseStat ? [base] : [];
  }
  const found: { file: string; mtimeMs: number }[] = [];
  for (const name of names) {
    if (name !== prefix && !name.startsWith(`${prefix}-`)) continue;
    const file = path.join(dir, name);
    try {
      const stat = fs.statSync(file);
      if (stat.isFile()) found.push({ file, mtimeMs: stat.mtimeMs });
    } catch {
      // 読めないファイルは候補にしない
    }
  }
  found.sort((a, b) => b.mtimeMs - a.mtimeMs);
  return found.map((entry) => entry.file);
}

function readOverlay(
  root: string | null,
  key: string,
  cache: { body: StateBody | null },
): { skill: string; model: string } | null {
  const base = stateFilePath(root, key);
  if (!base) return null;
  // 期限切れや他人のファイルを飛ばして、残りの中で最新のものを使う。
  for (const file of candidateStateFiles(base)) {
    const overlay = readStateFile(file, cache);
    if (overlay) return overlay;
  }
  cache.body = null;
  return null;
}

function readStateFile(
  file: string,
  cache: { body: StateBody | null },
): { skill: string; model: string } | null {
  let stat: ReturnType<typeof fs.statSync> | undefined;
  try {
    stat = fs.statSync(file, { throwIfNoEntry: false });
  } catch {
    cache.body = null;
    return null;
  }
  if (!stat) {
    cache.body = null;
    return null;
  }
  // 他人が用意したファイルをタイトルに使わない
  if (typeof process.getuid === "function" && stat.uid !== process.getuid()) return null;
  let lines: string[];
  const prev = cache.body;
  if (prev && prev.file === file && prev.mtimeMs === stat.mtimeMs && prev.size === stat.size) {
    lines = prev.lines;
  } else {
    let text: string;
    try {
      text = fs.readFileSync(file, "utf8");
    } catch {
      return null;
    }
    lines = text.split("\n");
    cache.body = { file, mtimeMs: stat.mtimeMs, size: stat.size, lines };
  }
  const skill = sanitize(lines[0] ?? "");
  if (!skill || skill.includes(" ") || skill.includes("\t")) return null;
  const model = sanitize(lines[1] ?? "");
  // 3行目は dispatch.sh が書く期限（epoch 秒）。あれば mtime より優先する。
  // 期限の経過は tick ごとに見る。ファイルの再読込は mtime と size が変わったときだけ。
  const expiry = (lines[2] ?? "").trim();
  if (/^\d+$/.test(expiry)) {
    if (Date.now() > Number(expiry) * 1000) return null;
  } else if (Date.now() - stat.mtimeMs > MAX_STATE_AGE_MS) {
    return null;
  }
  return { skill, model: model.length > 0 ? model : "inherit" };
}

export default function (pi: ExtensionAPI) {
  // リポジトリ外に置かれた（コピーされた）拡張では何もしない
  const skillsDir = repoSkillsDir();
  if (!skillsDir) return;
  // 状態ファイルのパスに使うリポジトリルート。毎 tick の実パス解決を避ける。
  const root = repoRoot();

  // before_agent_start で受け取る、このセッションで実際にロードされたスキル
  let loaded = new Map<string, string>(); // name -> 実パスの SKILL.md
  // タイトルに出している pistack スキル。agent_settled でも消さず、次に別の
  // pistack スキルが始まるまで残す。
  let active: string | null = null;
  // agent_start から agent_settled まで真。overlay の記号はこれとは別に常に実行中。
  let agentRunning = false;
  // /skill: 入力の予約。run が始まってから active に昇格する
  let pending: string | null = null;
  // 状態ファイルの監視に使う直近の ctx
  let uiCtx: ExtensionContext | null = null;
  // 子の実行中だけ出すタイトル。直近スキルとは別に戻す。
  let overlayShown: string | null = null;
  let overlaying = false;
  let returnActive: string | null = null;
  // セッション key の実パス解決は tick の外で一度だけ行う。
  let sessionKeyCache: string | null = null;
  const overlayCache: { body: StateBody | null } = { body: null };

  function remember(ctx: ExtensionContext) {
    uiCtx = ctx;
    if (sessionKeyCache === null) sessionKeyCache = sessionKey(ctx);
  }

  function currentOverlay(ctx: ExtensionContext) {
    if (sessionKeyCache === null) sessionKeyCache = sessionKey(ctx);
    return readOverlay(root, sessionKeyCache, overlayCache);
  }

  // 接頭辞の算出に使う。拡張は base だけでは書かない。
  function baseTitle(ctx: ExtensionContext): string {
    const cwd = path.basename(ctx.sessionManager.getCwd());
    const session = ctx.sessionManager.getSessionName();
    return session ? `${APP_TITLE} - ${session} - ${cwd}` : `${APP_TITLE} - ${cwd}`;
  }

  /** 親タイトル用。子の状態ファイルのラベルとは別で、model が無いときは inherit にしない。 */
  function parentModelLabel(ctx: ExtensionContext): string {
    const model = ctx.model;
    if (!model) return "";
    const provider = typeof model.provider === "string" ? sanitize(model.provider) : "";
    const id = typeof model.id === "string" ? sanitize(model.id) : "";
    if (!provider || !id) return "";
    const effort = typeof ctx.thinkingLevel === "string" ? sanitize(ctx.thinkingLevel) : "";
    return effort ? `${provider}/${id} ${effort}` : `${provider}/${id}`;
  }

  function skillTitle(ctx: ExtensionContext, skill: string): string {
    const label = parentModelLabel(ctx);
    const base = baseTitle(ctx);
    const body = label ? `${base} · ${skill} ${label}` : `${base} · ${skill}`;
    return statusTitle(body, agentRunning);
  }

  function beginOverlay(ctx: ExtensionContext, skill: string, model: string, force: boolean) {
    if (!overlaying) {
      overlaying = true;
      returnActive = active;
    }
    const title = statusTitle(`${baseTitle(ctx)} · ${skill} ${model}`, true);
    if (!force && title === overlayShown) return;
    overlayShown = title;
    if (ctx.hasUI) ctx.ui.setTitle(title);
  }

  function endOverlay(ctx: ExtensionContext) {
    if (!overlaying) return;
    overlaying = false;
    overlayShown = null;
    // 解除時点の直近スキルを優先する。overlay 中に別スキルが active に
    // なっていれば、古い戻す先ではなくそちらを出す。
    const back = active !== null ? active : returnActive;
    returnActive = null;
    if (!ctx.hasUI) return;
    ctx.ui.setTitle(back ? skillTitle(ctx, back) : baseTitle(ctx));
  }

  function apply(ctx: ExtensionContext) {
    const overlay = currentOverlay(ctx);
    if (overlay) {
      beginOverlay(ctx, overlay.skill, overlay.model, true);
      return;
    }
    if (overlaying) {
      endOverlay(ctx);
      return;
    }
    if (!ctx.hasUI || !active) return;
    ctx.ui.setTitle(skillTitle(ctx, active));
  }

  function refreshOverlay(ctx: ExtensionContext) {
    const overlay = currentOverlay(ctx);
    if (overlay) {
      beginOverlay(ctx, overlay.skill, overlay.model, false);
      return;
    }
    endOverlay(ctx);
  }

  // tick は stat だけ。中身は mtime と size が変わったときだけ読む。
  const timer = setInterval(() => {
    if (uiCtx) refreshOverlay(uiCtx);
  }, 50);
  if (typeof timer.unref === "function") timer.unref();

  /** ロード済みの pistack スキルだけを対象にする。 */
  function start(ctx: ExtensionContext, name: string): void {
    if (!loaded.has(name)) return;
    if (active === name) return;
    agentRunning = true;
    active = name;
    apply(ctx);
  }

  pi.on("session_start", async (_event, ctx) => {
    pushTitleOnce(ctx);
    sessionKeyCache = sessionKey(ctx);
    overlayCache.body = null;
    uiCtx = ctx;
  });

  pi.on("before_agent_start", async (event, ctx) => {
    remember(ctx);
    const skills = event.systemPromptOptions.skills;
    if (!Array.isArray(skills)) {
      // `loaded` だけ空にする。`active` は直近表示として残し、次の run でも書き直す。
      loaded = new Map();
      return;
    }
    const next = new Map<string, string>();
    for (const skill of skills) {
      if (typeof skill?.name !== "string" || typeof skill.filePath !== "string") continue;
      const file = realpathOrNull(skill.filePath);
      if (file && isUnderSkillsDir(skillsDir, file)) next.set(skill.name, file);
    }
    loaded = next;
  });

  pi.on("input", async (event, ctx) => {
    remember(ctx);
    pending = null;
    if (event.source === "extension") return { action: "continue" };
    // pi の _expandSkillCommand と同じ判定（先頭が完全一致し、名前は最初の空白まで）
    if (!event.text.startsWith("/skill:")) return { action: "continue" };
    const space = event.text.indexOf(" ");
    const name = space === -1 ? event.text.slice(7) : event.text.slice(7, space);
    if (ctx.isIdle()) {
      // 実際に run が始まったら agent_start で出す（ロード状況は before_agent_start 後に確定する）
      pending = name;
    } else {
      // steer / followUp は今の run に届くので即時反映する。
      // 同じスキルでも 1 回書き直す（run 中に外部が base へ戻しても復帰する）。
      if (loaded.has(name)) agentRunning = true;
      const before = active;
      start(ctx, name);
      if (before === name && active === name) apply(ctx);
    }
    return { action: "continue" };
  });

  // 暗黙起動: モデルが SKILL.md を読み終えたら実行中とみなす（失敗した read は除く）
  pi.on("tool_result", async (event, ctx) => {
    remember(ctx);
    if (event.toolName !== "read" || event.isError) return;
    const input = event.input as { path?: unknown } | undefined;
    if (typeof input?.path !== "string") return;
    // Windows の区切りでも解決できるようにする（read 成功時のみ到達する）
    const candidate = realpathOrNull(path.resolve(ctx.cwd, input.path.split("\\").join("/")));
    if (!candidate) return;
    for (const [name, file] of loaded) {
      if (file === candidate) {
        start(ctx, name);
        return;
      }
    }
  });

  // 予約した /skill: を、run が始まった時点で反映する。
  // 同じスキルのまま、または予約が無い run でも、直近のスキル名を 1 回書き直す。
  // pi がタイトルを base に戻したあとも、次の run 開始で復帰する。
  pi.on("agent_start", async (_event, ctx) => {
    remember(ctx);
    agentRunning = true;
    const name = pending;
    pending = null;
    if (name !== null) {
      const before = active;
      start(ctx, name);
      if (active !== before) return;
    }
    if (active) apply(ctx);
  });

  // /model と Ctrl+P、思考レベルの変更は、その場の ctx で書き直す。
  // overlay があるときは apply が子の文字列を優先する。
  pi.on("model_select", async (_event, ctx) => {
    remember(ctx);
    apply(ctx);
  });

  pi.on("thinking_level_select", async (_event, ctx) => {
    remember(ctx);
    apply(ctx);
  });

  // /name のあと（本体がタイトルを更新したあと）も直近のスキル名を付け直す
  pi.on("session_info_changed", async (_event, ctx) => {
    remember(ctx);
    if (active) apply(ctx);
  });

  // 実行が終わってもスキル名とモデルは戻さない。記号だけ ✓ にする。
  // 子のモデル表示は状態ファイルが消えるまで残し、agent_settled では書き直さない。
  pi.on("agent_settled", async (_event, ctx) => {
    remember(ctx);
    pending = null;
    agentRunning = false;
    if (overlaying) return;
    if (active) apply(ctx);
  });

  pi.on("session_shutdown", async (event, ctx) => {
    clearInterval(timer);
    active = null;
    pending = null;
    agentRunning = false;
    overlaying = false;
    overlayShown = null;
    returnActive = null;
    if (ctx.hasUI) ctx.ui.setTitle(baseTitle(ctx));
    if (event.reason === "quit") popTitleOnce(ctx);
  });
}
