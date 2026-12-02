/**
 * pistack terminal title
 *
 * pistack スキルをターミナルのウィンドウタイトルに出す。実行が終わっても直近の
 * スキル名を出したままにする（複数ターミナルで review と fix を交互に回したとき、
 * どのターミナルがどの段階だったかを見分けるため）。
 *
 *   π - pistack                       （スキル未実行。pi の既定タイトル。拡張は触らない）
 *   π - pistack · ichy-review          （ichy-review を実行中 / 実行後）
 *
 * 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ。次のどちらかで
 * 「実行中」とみなす。
 *   - pi が展開する `/skill:<name> ...` で起動したとき（`input`。実際に run が
 *     始まってから出すので、認証エラーなどで実行されなかった入力では出ない）
 *   - モデルがそのスキルの `SKILL.md` を読み終えたとき（`tool_result`。read が
 *     失敗した場合は出さない）
 * エージェントが落ち着いても（`agent_settled`）タイトルは戻さない。別の
 * pistack スキルが始まったときだけ名前を差し替え、それ以外は run 開始ごとに
 * 同じ名前を書き直す。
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
 *   - pi を終了すると（`session_shutdown`）pi の既定タイトルへ戻す。
 *   - ichy-mode が起動する子 pi は `--mode text`（UI なし）なのでタイトルを触らない。
 *     親は実行中ずっと `ichy-mode` を出し、子のスキル名は出ない。
 */
import { realpathSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const APP_TITLE = "π";

/** 拡張自身の位置からリポジトリの `skills/` を求める（`extensions/` の隣）。 */
function repoSkillsDir(): string | null {
  try {
    const file = realpathSync(fileURLToPath(import.meta.url));
    const dir = path.join(path.dirname(path.dirname(file)), "skills");
    return statSync(dir).isDirectory() ? dir : null;
  } catch {
    return null;
  }
}

function realpathOrNull(target: string): string | null {
  try {
    return realpathSync(target);
  } catch {
    return null;
  }
}

/** `skills/<name>/SKILL.md` を実パスで指しているか。 */
function isUnderSkillsDir(skillsDir: string, file: string): boolean {
  const rel = path.relative(skillsDir, file);
  return rel !== "" && !rel.startsWith("..") && !path.isAbsolute(rel);
}

export default function (pi: ExtensionAPI) {
  // リポジトリ外に置かれた（コピーされた）拡張では何もしない
  const skillsDir = repoSkillsDir();
  if (!skillsDir) return;

  // before_agent_start で受け取る、このセッションで実際にロードされたスキル
  let loaded = new Map<string, string>(); // name -> 実パスの SKILL.md
  // タイトルに出している pistack スキル。agent_settled でも消さず、次に別の
  // pistack スキルが始まるまで残す。
  let active: string | null = null;
  // /skill: 入力の予約。run が始まってから active に昇格する
  let pending: string | null = null;

  // 接頭辞の算出に使う。拡張は base だけでは書かない。
  function baseTitle(ctx: ExtensionContext): string {
    const cwd = path.basename(ctx.sessionManager.getCwd());
    const session = ctx.sessionManager.getSessionName();
    return session ? `${APP_TITLE} - ${session} - ${cwd}` : `${APP_TITLE} - ${cwd}`;
  }

  function apply(ctx: ExtensionContext) {
    if (!ctx.hasUI || !active) return;
    const base = baseTitle(ctx);
    ctx.ui.setTitle(`${base} · ${active}`);
  }

  /** ロード済みの pistack スキルだけを対象にする。 */
  function start(ctx: ExtensionContext, name: string): void {
    if (!loaded.has(name)) return;
    if (active === name) return;
    active = name;
    apply(ctx);
  }

  pi.on("before_agent_start", async (event) => {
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
      const before = active;
      start(ctx, name);
      if (before === name && active === name) apply(ctx);
    }
    return { action: "continue" };
  });

  // 暗黙起動: モデルが SKILL.md を読み終えたら実行中とみなす（失敗した read は除く）
  pi.on("tool_result", async (event, ctx) => {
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
    const name = pending;
    pending = null;
    if (name !== null) {
      const before = active;
      start(ctx, name);
      if (active !== before) return;
    }
    if (active) apply(ctx);
  });

  // /name のあと（本体がタイトルを更新したあと）も直近のスキル名を付け直す
  pi.on("session_info_changed", async (_event, ctx) => {
    if (active) apply(ctx);
  });

  // 実行が終わってもタイトルは戻さない（直近の段階を残す）。予約だけ捨てる。
  pi.on("agent_settled", async () => {
    pending = null;
  });

  pi.on("session_shutdown", async (_event, ctx) => {
    active = null;
    pending = null;
    if (ctx.hasUI) ctx.ui.setTitle(baseTitle(ctx));
  });
}
