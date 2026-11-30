/**
 * pistack terminal title
 *
 * 実行中の pistack スキルをターミナルのウィンドウタイトルに出す。
 *
 *   π - pistack                       （待機中。pi の既定タイトルと同じ）
 *   π - pistack · ichy-review          （ichy-review を実行中）
 *
 * 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ。次のどちらかで
 * 「実行中」とみなす。
 *   - pi が展開する `/skill:<name> ...` で起動したとき（`input`。実際に run が
 *     始まってから出すので、認証エラーなどで実行されなかった入力では出ない）
 *   - モデルがそのスキルの `SKILL.md` を読み終えたとき（`tool_result`。read が
 *     失敗した場合は出さない）
 * エージェントが落ち着いたら（`agent_settled`）既定タイトルへ戻す。
 *
 * 既知の制約:
 *   - 「実行中」はスキルの利用意図ではなく、`/skill:` 起動と `SKILL.md` の read で
 *     判定する近似。モデルが説明のために `SKILL.md` を読んだだけでも出る。
 *   - タイトルの書式は pi の既定タイトルを複製している（pi に getter が無いため）。
 *     リブランド配布（`piConfig.name` あり）では待機時のタイトルが pi と異なる。
 *   - `turn_start` では pi はタイトルを書き換えないので付け直さない。`/name` は
 *     `session_info_changed`、セッション切替・`/reload` は新しい拡張インスタンスで戻る。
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
  let running: string | null = null;
  // /skill: 入力の予約。run が始まってから running に昇格する
  let pending: string | null = null;

  function baseTitle(ctx: ExtensionContext): string {
    const cwd = path.basename(ctx.sessionManager.getCwd());
    const session = ctx.sessionManager.getSessionName();
    return session ? `${APP_TITLE} - ${session} - ${cwd}` : `${APP_TITLE} - ${cwd}`;
  }

  function apply(ctx: ExtensionContext) {
    if (!ctx.hasUI) return;
    const base = baseTitle(ctx);
    ctx.ui.setTitle(running ? `${base} · ${running}` : base);
  }

  /** ロード済みの pistack スキルだけを対象にする。 */
  function start(ctx: ExtensionContext, name: string): void {
    if (!loaded.has(name)) return;
    running = name;
    apply(ctx);
  }

  pi.on("before_agent_start", async (event) => {
    const skills = event.systemPromptOptions.skills;
    if (!Array.isArray(skills)) return;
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
      // steer / followUp は今の run に届くので即時反映
      start(ctx, name);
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
        if (running !== name) {
          running = name;
          apply(ctx);
        }
        return;
      }
    }
  });

  // 予約した /skill: を、run が始まった時点で反映する
  pi.on("agent_start", async (_event, ctx) => {
    const name = pending;
    pending = null;
    if (name !== null) start(ctx, name);
  });

  // pi がタイトルを書き戻すのは /name のときだけ（本体の更新後に発火する）
  pi.on("session_info_changed", async (_event, ctx) => {
    if (running) apply(ctx);
  });

  pi.on("agent_settled", async (_event, ctx) => {
    pending = null;
    if (running === null) return;
    running = null;
    apply(ctx);
  });

  pi.on("session_shutdown", async () => {
    running = null;
    pending = null;
  });
}
