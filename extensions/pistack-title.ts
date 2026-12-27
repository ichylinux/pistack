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
 *                                     （完了。スキル名とモデルは残す）
 *   ? π - pistack · ichy-review anthropic/claude-sonnet-4-5 high
 *                                     （質問待ち。質問で終わったターンと、拡張のダイアログの表示中）
 *   ▶ π - pistack · ichy-execute cursor/grok-4.7@500k high
 *                                     （自律走行中。ichy-mode のサブエージェントの実行中と、サブエージェントとサブエージェントの間や自分でやるステップで親が動いている間）
 *
 * セッションの slug が決まると（`session-claim.sh` が claim を取ると）、`π - <dir>`（`/name` を付けた
 * `π - <session> - <dir>` も）が slug に替わる。
 *
 *   ▶ login-review · ichy-review cursor/grok-4.7@500k high
 *                                     （自律走行中。サブエージェントの実行中）
 *   ✓ login-review · ichy-mode anthropic/claude-sonnet-4-5 high
 *                                     （完了。slug は残し、別の slug の claim で差し替える）
 *
 * slug は `session-claim.sh` が `<cwd>/.pistack/tmp/titles/pi-<session id>` に書き、拡張は自分の ID の
 * ファイルだけを読む。bash の出力とコマンドからは決めない。`quit` で自分のファイルを消す。
 *
 * 自律走行は、サブエージェントの状態ファイルか、自分でやるステップの開始の合図（`self-step-start.sh` の実行）を run 中に見つけてから、run が落ち着くまでである。
 *
 * 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ。次のどちらかで
 * 「実行中」とみなす。
 *   - pi が展開する `/skill:<name> ...` で起動したとき（`input`。実際に run が
 *     始まってから出すので、認証エラーなどで実行されなかった入力では出ない）
 *   - モデルがそのスキルの `SKILL.md` を読み終えたとき（`tool_result`。read が
 *     失敗した場合は出さない）
 * エージェントが落ち着いても（`agent_settled`）スキル名とモデルは戻さない。
 * 先頭の記号だけ `●` から `✓`（質問で終わったターンなら `?`）に変える。通知もベルも出さない。別の
 * pistack スキルが始まったときだけ名前を差し替え、それ以外は run 開始ごとに
 * 同じ名前を `●`（自律走行中の再試行なら `▶`）で書き直す。モデルは `ctx.model`（provider / id）と
 * `ctx.thinkingLevel` から `<provider>/<model> <effort>` に組む。model が
 * 無い、または provider / id が空のときはスキル名だけにする。thinkingLevel が
 * 空なら effort を付けず、末尾の空白も残さない。`/model` と Ctrl+P は
 * `model_select`、思考レベルの変更は `thinking_level_select` で、その場で
 * 書き直す。
 *
 * 既知の制約:
 *   - 質問で終わったかは、最後の応答の末尾の文からの近似である（`asksUser`）。
 *   - ダイアログは `ctx.ui` を通るものだけ `?` になる。pi 本体の画面（起動時の信頼確認など）は
 *     検知できない。`custom` は待ち時間の表示にも使われるが、区別できないので `?` にする。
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
 *     reason が `quit`）では既定タイトルを書き、プロセスの `exit` で CSI 23 t を1回だけ書いて戻す
 *     （pi は `session_shutdown` のあとにも既定タイトルを書くため）。対応する端末では
 *     pi 起動前のタイトルに戻る。対応しない端末はシーケンスを無視するので、既定タイトルが残る。
 *     `/reload` やセッション切替では積み直さず、`quit` 以外では戻さない。TTY でないときと
 *     UI が無いときはシーケンスを書かない。
 *   - 積んだ段は端末と pi のプロセスごとに記録する。強制終了で戻せなかった段は、その場では戻らないが、
 *     同じ端末の次の起動（pi の拡張か hook）が CSI 23 t で戻してから積む。
 *   - ichy-mode が起動するサブエージェントの pi は `--mode text`（UI なし）なのでタイトルを触らない。
 *     親は、状態ファイルがある間だけサブエージェントのスキル名とモデルを `▶` 付きで出し、ファイルが消えたら
 *     直近のスキル名とモデル（ichy-mode の実行中なら ichy-mode）に戻す。戻るときの記号は
 *     親がまだ run 中なら `▶`、落ち着いたあとなら `✓` か `?`。サブエージェントの名前は残さない。
 *     中断の前から残っているサブエージェントの表示は、次の run でも `●` にする。新しいサブエージェントが起動すれば `▶` になる。
 *   - slug を読むのは、タイトルを書き直すとき、サブエージェントの表示を始めるとき、bash の結果が来たときだけで、
 *     50 ms ごとの確認では読まない。`PI_SESSION_ID` を bash ツールの子に渡さない構成では slug は出ない。
 *   - サブエージェントは 50 ms ごとの確認で見つける。起動してすぐ失敗したサブエージェントは見落とし、`●` のままになりうる。
 *   - ただしサブエージェントの pi が cursor / claude-code provider を使うと、その provider が起動する
 *     ローカルのエージェント実行環境で hooks が走り、`hooks/pistack-title.mjs` が
 *     `● CC - <dir> · <skill> cursor/<model>` を同じ端末へ書いてしまう（実測）。
 *     hook 側は pi がホスト（`PI_CODING_AGENT=true` / `AI_AGENT=pi`）なら何もしないので、
 *     タイトルはこの拡張が持つ。cursor provider は hook 入力の model が `unknown` のこともある。
 */
// default のプロパティで呼ぶ。名前付き import も `import * as` も、
// node:test の mock.method が差し替えた関数を見ない。
import { execFileSync } from "node:child_process";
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
 * 積んだか、戻したか（戻す予約を含む）。拡張モジュールは `/reload` で再評価されるので、
 * プロセスに置いて push と pop を1対1に保つ。
 */
const TITLE_STACK_KEY = Symbol.for("pistack.terminalTitleStack");

type TitleStackState = { pushed: boolean; popped: boolean; record?: string };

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

// --- 積んだ段の記録。hook と pi の拡張で同じ内容に保つ ---
// `<tmp>/pistack-title-stack-<dev>-<ino>-<pid>` が、端末に積んだまま戻していない1段を表す。<dev> と <ino> は端末、
// <pid> はホストのプロセスで、中身はその起動時刻（取れなければ空行）。持ち主が死んだ記録は、次の起動が段を戻してから消す。

function stackRecordPath(terminal: { dev: number; ino: number }, pid: number): string {
  let tmp = process.env.TMPDIR ?? "";
  while (tmp.endsWith("/")) tmp = tmp.slice(0, -1);
  return path.join(tmp || "/tmp", `pistack-title-stack-${terminal.dev}-${terminal.ino}-${pid}`);
}

/** `/proc/<pid>/stat` の状態と起動時刻（22番目の値）。`comm` に空白や `)` が入るので、最後の `)` の後ろを数える。 */
function procStat(pid: number): { state: string; start: string } | null {
  try {
    const stat = fs.readFileSync(`/proc/${pid}/stat`, "utf8");
    const rest = stat.slice(stat.lastIndexOf(")") + 2).split(" ");
    return { state: rest[0] ?? "", start: rest[19] ?? "" };
  } catch {
    return null;
  }
}

/** プロセスの起動時刻。取れなければ空文字。 */
function startTime(pid: number): string {
  if (fs.existsSync("/proc/self/stat")) return procStat(pid)?.start ?? "";
  try {
    const env = { ...process.env, LC_ALL: "C", TZ: "UTC" };
    return execFileSync("ps", ["-o", "lstart=", "-p", String(pid)], { encoding: "utf8", env, timeout: 500, stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return "";
  }
}

/** 記録の持ち主が生きているか。PID の再利用は起動時刻の違いで見分ける。 */
function ownerAlive(pid: number, recorded: string): boolean {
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
function isOwnRecord(file: string): boolean {
  const stat = fs.lstatSync(file);
  return stat.isFile() && (typeof process.getuid !== "function" || stat.uid === process.getuid());
}

/**
 * 同じ端末の、持ち主の死んだ記録を消し、自分の記録を作る。`dead` は消せた数（同時に起動しても二重に数えない）。
 * 記録を作れなければ `record` は null。
 */
function takeStackRecord(terminal: { dev: number; ino: number }, pid: number): { dead: number; record: string | null } {
  const record = stackRecordPath(terminal, pid);
  const dir = path.dirname(record);
  const prefix = path.basename(record).slice(0, -String(pid).length);
  let dead = 0;
  let names: string[] = [];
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

function removeStackRecord(file: string): void {
  try {
    if (isOwnRecord(file)) fs.unlinkSync(file);
  } catch {
    // 無ければそれでよい
  }
}

/** 記録の鍵の端末。標準出力が文字デバイスのときだけ。 */
function stackTerminal(): { dev: number; ino: number } | null {
  try {
    const stat = fs.fstatSync(1);
    return stat.isCharacterDevice() ? stat : null;
  } catch {
    return null;
  }
}

function pushTitleOnce(ctx: ExtensionContext): void {
  const state = titleStackState();
  if (state.pushed || !terminalCanTakeTitleStack(ctx)) return;
  state.pushed = true;
  const terminal = stackTerminal();
  if (terminal) {
    const taken = takeStackRecord(terminal, process.pid);
    if (taken.record) state.record = taken.record;
    for (let i = 0; i < taken.dead; i += 1) process.stdout.write(TITLE_STACK_POP);
  }
  process.stdout.write(TITLE_STACK_PUSH);
}

/**
 * プロセスの終了時に1回だけ戻すよう予約する。pi は session_shutdown のハンドラのあとに
 * 既定タイトルを書き直すので、その場で戻すと打ち消される。
 * ctx は終了時には無効になっているので、予約のときにだけ見る。
 */
function popTitleAtExit(ctx: ExtensionContext): void {
  const state = titleStackState();
  if (!state.pushed || state.popped || !terminalCanTakeTitleStack(ctx)) return;
  state.popped = true;
  process.once("exit", () => {
    if (process.stdout.isTTY !== true) return;
    process.stdout.write(TITLE_STACK_POP);
    // 書いたあとで消す。先に消すと、打ち切られたときに記録の無い1段が残る
    if (state.record) removeStackRecord(state.record);
  });
}

/** 実行中。タブの先頭で分かるように、制御文字ではない記号だけを使う。 */
const STATUS_RUNNING = "●";
/** 自律走行中。席を外してよい。 */
const STATUS_AUTONOMOUS = "▶";
/** 完了。 */
const STATUS_WAITING = "✓";
/** ユーザの答えや操作を待っている。 */
const STATUS_ASKING = "?";

function statusTitle(body: string, mark: string): string {
  return `${mark} ${body}`;
}

// 最後の応答がユーザの答えを求めて終わっているかの判定。hooks/pistack-title.mjs の asksUser と同じ内容に保つ。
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
export function asksUser(text: unknown): boolean {
  if (typeof text !== "string") return false;
  const lines: { line: string; indented: boolean }[] = [];
  let fence: { char: string; length: number; prose: boolean } | null = null;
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
  const blocks: { list: boolean; lines: string[] }[] = [];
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
  const tail: string[] = [];
  let i = blocks.length - 1;
  if (i >= 0 && !blocks[i].list) tail.push(...blocks[i--].lines);
  if (i >= 0 && blocks[i].list) {
    tail.push(...blocks[i].lines);
    if (i > 0) tail.push(blocks[i - 1].lines[blocks[i - 1].lines.length - 1]);
  }
  return tail.some((line) => line.split(/(?<=[。！!])/).some(asks));
}

/** HTML コメントを除く。閉じないコメントは残す。正規表現では、閉じない開始記号が続くと時間が長さの2乗で伸びる。 */
function stripComments(text: string): string {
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

function asks(s: string): boolean {
  if (QUESTION_MARK.test(s) || KA.test(s.trim()) || BY_NUMBER.test(s)) return true;
  if (REQUEST.test(s) && !CONDITION.test(s)) return true;
  return REQUEST_EN.test(s) && !CONDITION_EN.test(s);
}

/** `agent_end` の messages から、最後の応答が質問で終わったかを見る。失敗と中断は質問にしない。 */
function endedWithQuestion(messages: unknown): boolean {
  if (!Array.isArray(messages)) return false;
  for (let i = messages.length - 1; i >= 0; i -= 1) {
    const message = messages[i];
    if (message?.role !== "assistant") continue;
    if (message.stopReason === "error" || message.stopReason === "aborted") return false;
    if (!Array.isArray(message.content)) return false;
    const parts: string[] = [];
    for (const part of message.content) {
      if (part?.type === "text" && typeof part.text === "string") parts.push(part.text);
    }
    return asksUser(parts.join("\n"));
  }
  return false;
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

/** PdM が自分でやるステップの開始の合図。hooks/pistack-title.mjs と同じ内容に保つ。 */
const SELF_STEP_COMMAND =
  /^\s*(?:(?:(?:\/usr)?\/bin\/)?bash[ \t]+)?(?:"([^"$`\\]+)"|'([^']+)'|([^\s"'$`\\;&|<>()]+))\s*$/;

/**
 * シェルのコマンドが、合図のスクリプトの実行そのものか。
 * パスを含むだけのコマンド、引数付き、ほかのコマンドとの連結は合図としない。
 */
function isSelfStepStart(command: unknown, cwd: string, skillsDir: string): boolean {
  const match = typeof command === "string" ? SELF_STEP_COMMAND.exec(command) : null;
  const target = match && (match[1] ?? match[2] ?? match[3]);
  if (!target || path.basename(target) !== "self-step-start.sh") return false;
  return realpathOrNull(path.resolve(cwd, target)) === path.join(skillsDir, "ichy-mode", "scripts", "self-step-start.sh");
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

/** slug として使える値だけを返す。使えなければ空文字。hooks/pistack-title.mjs と同じ内容に保つ。 */
function cleanSlug(value: string): string {
  const line = value.split("\n", 1)[0] ?? "";
  if (/[ \t\v\f\r/\\]/.test(line)) return "";
  const slug = sanitize(line);
  return slug === "." || slug === ".." ? "" : slug;
}

/**
 * `session-claim.sh` が書いた、このセッションの slug ファイルを ctx.cwd から上へすべて探し、新しい順に返す。
 * ファイルは claim を取ったディレクトリごとに残るので、最後に取得か heartbeat したものが先頭になる。
 * ほかの端末の slug を拾わないよう、セッション id が取れないときは探さない。
 */
function findSlugFiles(ctx: ExtensionContext): string[] {
  let id = "";
  try {
    id = ctx.sessionManager.getSessionId();
  } catch {
    return [];
  }
  if (!id || !ctx.cwd) return [];
  const key = `pi-${id}`.replace(/[/:]/g, "_");
  const found: { file: string; mtime: number }[] = [];
  let dir = path.resolve(ctx.cwd);
  for (;;) {
    const file = path.join(dir, ".pistack", "tmp", "titles", key);
    try {
      const stat = fs.lstatSync(file, { throwIfNoEntry: false });
      // 他人が用意したファイルと symlink をタイトルに使わない
      if (stat?.isFile() && (typeof process.getuid !== "function" || stat.uid === process.getuid())) {
        found.push({ file, mtime: stat.mtimeMs });
      }
    } catch {
      // 読めなければ上を探す
    }
    const parent = path.dirname(dir);
    if (parent === dir) break;
    dir = parent;
  }
  return found.sort((a, b) => b.mtime - a.mtime).map((f) => f.file);
}

// 監視イベントを取りこぼしても、これ以上は同じディレクトリを再列挙しない。
const STATE_DIR_RESCAN_MS = 1000;

type CandidateCache = {
  dir: string;
  prefix: string;
  names: string[];
  listedAt: number;
  dirty: boolean;
  watcher: fs.FSWatcher | null;
  watcherFailed: boolean;
};

function closeCandidateWatcher(cache: CandidateCache): void {
  if (cache.watcher) {
    try {
      cache.watcher.close();
    } catch {
      // 既に閉じていれば無視する
    }
    cache.watcher = null;
  }
  cache.dir = "";
  cache.prefix = "";
  cache.names = [];
  cache.listedAt = 0;
  cache.dirty = true;
}

function startCandidateWatcher(cache: CandidateCache, dir: string, prefix: string): void {
  if (cache.watcher || cache.watcherFailed) return;
  try {
    const watcher = fs.watch(dir, { persistent: false }, (_event, filename) => {
      if (cache.watcher !== watcher) return;
      if (filename == null) {
        cache.dirty = true;
        return;
      }
      const name = filename.toString();
      if (name === cache.prefix || name.startsWith(`${cache.prefix}-`)) cache.dirty = true;
    });
    watcher.on("error", () => {
      if (cache.watcher !== watcher) return;
      try {
        watcher.close();
      } catch {
        // 既に閉じていれば無視する
      }
      cache.watcher = null;
      cache.watcherFailed = true;
      cache.dirty = true;
    });
    if (typeof watcher.unref === "function") watcher.unref();
    cache.watcher = watcher;
  } catch {
    // 監視できない環境では従来どおり毎 tick 列挙する。
    cache.watcherFailed = true;
  }
}

/**
 * dispatch.sh が書く状態ファイル（`<base>` と、並列のサブエージェントが書く `<base>-<run id>`）を、
 * 新しい順に並べる。並列のサブエージェントは同じ base を共有しないので、どれか1つが表示を決める。
 * 一時ディレクトリはファイルが多いので、列挙はディレクトリが変わったときだけにする。
 */
function candidateStateFiles(base: string, cache: CandidateCache, fresh: boolean): string[] {
  // 基の状態ファイルは従来どおり毎 tick stat する（読み込みは mtime が変わったときだけ）。
  const baseStat = fs.statSync(base, { throwIfNoEntry: false });
  const dir = path.dirname(base);
  const prefix = path.basename(base);
  if (cache.dir !== dir || cache.prefix !== prefix) {
    if (cache.watcher) {
      try {
        cache.watcher.close();
      } catch {
        // 既に閉じていれば無視する
      }
    }
    cache.watcher = null;
    cache.dir = dir;
    cache.prefix = prefix;
    cache.names = [];
    cache.listedAt = 0;
    cache.dirty = true;
  }
  startCandidateWatcher(cache, dir, prefix);
  const now = Date.now();
  const mustList =
    fresh || cache.watcherFailed || cache.dirty || now - cache.listedAt >= STATE_DIR_RESCAN_MS;
  if (mustList) {
    cache.dirty = false;
    try {
      const all = fs.readdirSync(dir);
      cache.names = all.filter((name) => name === prefix || name.startsWith(`${prefix}-`));
    } catch {
      cache.names = [];
      return baseStat?.isFile() ? [base] : [];
    }
    cache.listedAt = now;
  }
  const found: { file: string; mtimeMs: number }[] = [];
  if (baseStat?.isFile()) found.push({ file: base, mtimeMs: baseStat.mtimeMs });
  for (const name of cache.names) {
    if (name === prefix) continue;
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
  cache: { body: StateBody | null; candidates: CandidateCache },
  fresh: boolean,
): { skill: string; model: string } | null {
  const base = stateFilePath(root, key);
  if (!base) return null;
  // 期限切れや他人のファイルを飛ばして、残りの中で最新のものを使う。
  for (const file of candidateStateFiles(base, cache.candidates, fresh)) {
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
  // claim を取ったセッションの slug。解放や完了のあとも、別の slug の claim を取るまで残す。
  let slug = "";
  // agent_start から agent_settled まで真。
  let agentRunning = false;
  // run 中にサブエージェントか、自分でやるステップの開始の合図を見つけてから agent_settled まで真。agent_start は再試行でも来るので、そこでは消さない。
  let autonomous = false;
  // 最後に中断した時刻（epoch ミリ秒）。中断では dispatch.sh が SIGKILL され、状態ファイルが残る。
  // これ以前に書かれたファイルは、次の run のサブエージェントとは扱わない。
  let interruptedAt = 0;
  // 直前の run が質問で終わったか。次の run の開始で消す。
  let asked = false;
  // 拡張のダイアログが答えを待っているか。
  let prompting = false;
  // session_shutdown のあとに届くダイアログの終了では書かない。
  let closed = false;
  // /skill: 入力の予約。run が始まってから active に昇格する
  let pending: string | null = null;
  // 状態ファイルの監視に使う直近の ctx
  let uiCtx: ExtensionContext | null = null;
  // サブエージェントの実行中だけ出すタイトル。直近スキルとは別に戻す。
  let overlayShown: string | null = null;
  let overlaying = false;
  let returnActive: string | null = null;
  // セッション key の実パス解決は tick の外で一度だけ行う。
  let sessionKeyCache: string | null = null;
  const overlayCache: { body: StateBody | null; candidates: CandidateCache } = {
    body: null,
    candidates: {
      dir: "",
      prefix: "",
      names: [],
      listedAt: 0,
      dirty: true,
      watcher: null,
      watcherFailed: false,
    },
  };

  function remember(ctx: ExtensionContext) {
    uiCtx = ctx;
    if (sessionKeyCache === null) sessionKeyCache = sessionKey(ctx);
  }

  function currentOverlay(ctx: ExtensionContext, fresh = false) {
    if (sessionKeyCache === null) sessionKeyCache = sessionKey(ctx);
    return readOverlay(root, sessionKeyCache, overlayCache, fresh);
  }

  // 接頭辞の算出に使う。拡張は base だけでは書かない。
  function baseTitle(ctx: ExtensionContext): string {
    const cwd = path.basename(ctx.sessionManager.getCwd());
    const session = ctx.sessionManager.getSessionName();
    return session ? `${APP_TITLE} - ${session} - ${cwd}` : `${APP_TITLE} - ${cwd}`;
  }

  /** slug ファイルを読み直す。読めないときは今の slug を残す。変わったら true。 */
  function refreshSlug(ctx: ExtensionContext): boolean {
    const [file] = findSlugFiles(ctx);
    if (!file) return false;
    let next = "";
    try {
      next = cleanSlug(fs.readFileSync(file, "utf8"));
    } catch {
      return false;
    }
    if (!next || next === slug) return false;
    slug = next;
    return true;
  }

  /** スキル名の前に置く部分。slug が決まるまでは pi の既定タイトルと同じ。 */
  function titleHead(ctx: ExtensionContext): string {
    return slug || baseTitle(ctx);
  }

  /** 親タイトル用。サブエージェントの状態ファイルのラベルとは別で、model が無いときは inherit にしない。 */
  function parentModelLabel(ctx: ExtensionContext): string {
    const model = ctx.model;
    if (!model) return "";
    const provider = typeof model.provider === "string" ? sanitize(model.provider) : "";
    const id = typeof model.id === "string" ? sanitize(model.id) : "";
    if (!provider || !id) return "";
    const effort = typeof ctx.thinkingLevel === "string" ? sanitize(ctx.thinkingLevel) : "";
    return effort ? `${provider}/${id} ${effort}` : `${provider}/${id}`;
  }

  /** サブエージェントの表示が無いときの記号。答え待ち、実行中、質問で終わった run、完了の順に見る。 */
  function parentMark(): string {
    if (prompting) return STATUS_ASKING;
    if (agentRunning) return autonomous ? STATUS_AUTONOMOUS : STATUS_RUNNING;
    return asked ? STATUS_ASKING : STATUS_WAITING;
  }

  /** 表示中のサブエージェントの状態ファイルが、最後の中断より前に書かれたものか。 */
  function isLeftover(): boolean {
    const body = overlayCache.body;
    // Date.now() は整数なので、mtime の端数を落として比べる
    return body !== null && Math.floor(body.mtimeMs) <= interruptedAt;
  }

  /** サブエージェントの表示中の記号。中断の前から残っているサブエージェントだけなら、自律走行としない。 */
  function overlayMark(): string {
    if (prompting) return STATUS_ASKING;
    return isLeftover() && !autonomous ? STATUS_RUNNING : STATUS_AUTONOMOUS;
  }

  function skillTitle(ctx: ExtensionContext, skill: string): string {
    const label = parentModelLabel(ctx);
    const base = titleHead(ctx);
    const body = label ? `${base} · ${skill} ${label}` : `${base} · ${skill}`;
    return statusTitle(body, parentMark());
  }

  function beginOverlay(ctx: ExtensionContext, skill: string, model: string, force: boolean) {
    if (agentRunning && !isLeftover()) autonomous = true;
    if (!overlaying) {
      overlaying = true;
      returnActive = active;
      // `session-claim.sh run -- dispatch.sh` では、bash の結果より先にサブエージェントが現れる
      refreshSlug(ctx);
    }
    const title = statusTitle(`${titleHead(ctx)} · ${skill} ${model}`, overlayMark());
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
    refreshSlug(ctx);
    // tick 以外の明示的な更新では、監視イベントの到着を待たずに列挙する。
    const overlay = currentOverlay(ctx, true);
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
    asked = false;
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
      if (loaded.has(name)) {
        agentRunning = true;
        asked = false;
      }
      const before = active;
      start(ctx, name);
      if (before === name && active === name) apply(ctx);
    }
    return { action: "continue" };
  });

  // 暗黙起動: モデルが SKILL.md を読み終えたら実行中とみなす（失敗した read は除く）
  pi.on("tool_result", async (event, ctx) => {
    remember(ctx);
    if (event.toolName === "bash") {
      // claim を取った直後に反映する。後ろのコマンドが失敗した結果でも、claim は取れていることがある
      if (refreshSlug(ctx) && (active || overlaying)) apply(ctx);
      return;
    }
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

  // 自分でやるステップはサブエージェントの状態ファイルを作らないので、合図のコマンドの実行だけを見る。
  pi.on("tool_execution_start", async (event, ctx) => {
    remember(ctx);
    if (!agentRunning || autonomous || event.toolName !== "bash") return;
    const args = event.args as { command?: unknown } | undefined;
    if (!isSelfStepStart(args?.command, ctx.cwd, skillsDir)) return;
    autonomous = true;
    apply(ctx);
  });

  // 予約した /skill: を、run が始まった時点で反映する。
  // 同じスキルのまま、または予約が無い run でも、直近のスキル名を 1 回書き直す。
  // pi がタイトルを base に戻したあとも、次の run 開始で復帰する。
  pi.on("agent_start", async (_event, ctx) => {
    remember(ctx);
    agentRunning = true;
    asked = false;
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
  // overlay があるときは apply がサブエージェントの文字列を優先する。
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

  // 本文は agent_end にだけある。再試行がありうるので、記号は agent_settled で変える。
  pi.on("agent_end", async (event) => {
    asked = endedWithQuestion(event.messages);
  });

  // run 中でなくても（ユーザが開いたコマンドの選択画面でも）答え待ちとして扱う。
  pi.on("ui_prompt_start", async (_event, ctx) => {
    if (closed) return;
    remember(ctx);
    prompting = true;
    apply(ctx);
  });

  pi.on("ui_prompt_end", async (_event, ctx) => {
    if (closed) return;
    remember(ctx);
    prompting = false;
    apply(ctx);
  });

  // 実行が終わってもスキル名とモデルは戻さない。記号だけ ✓（質問で終わったなら ?）にする。
  // サブエージェントのモデル表示は状態ファイルが消えるまで残し、agent_settled では書き直さない。
  pi.on("agent_settled", async (event, ctx) => {
    remember(ctx);
    if (event.aborted) asked = false;
    if (event.aborted) interruptedAt = Date.now();
    pending = null;
    agentRunning = false;
    autonomous = false;
    if (overlaying) return;
    if (active) apply(ctx);
  });

  pi.on("session_shutdown", async (event, ctx) => {
    clearInterval(timer);
    closeCandidateWatcher(overlayCache.candidates);
    closed = true;
    asked = false;
    prompting = false;
    active = null;
    slug = "";
    pending = null;
    agentRunning = false;
    autonomous = false;
    interruptedAt = 0;
    overlaying = false;
    overlayShown = null;
    returnActive = null;
    if (ctx.hasUI) ctx.ui.setTitle(baseTitle(ctx));
    if (event.reason !== "quit") return;
    popTitleAtExit(ctx);
    for (const slugFile of findSlugFiles(ctx)) {
      try {
        fs.unlinkSync(slugFile);
      } catch {
        // 消せなくても、名前がセッションごとに違うので、ほかの端末には影響しない
      }
    }
  });
}
