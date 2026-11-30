/**
 * pistack terminal title
 *
 * 実行中の pistack スキルをターミナルのウィンドウタイトルに出す。
 *
 *   π - pistack                       （待機中。pi の既定タイトルと同じ）
 *   π - pistack · ichy-review          （ichy-review を実行中）
 *
 * 対象はこのリポジトリの `skills/<name>/SKILL.md` を持つスキルだけ。次のどちらかで
 * 「実行中」とみなす。
 *   - `/skill:<name> ...` で明示的に起動したとき
 *   - モデルが `<skills>/<name>/SKILL.md` を読んだとき（暗黙の起動）
 * エージェントが落ち着いたら（`agent_settled`）既定タイトルへ戻す。
 *
 * 既知の制約:
 *   - タイトルは pi がセッション切替・`/name`・`/reload` で書き戻すため、次ターンで
 *     付け直す（`turn_start`）。実行していない間は pi の既定タイトルのまま。
 *   - ichy-mode が起動する子 pi は `--mode text`（UI なし）なのでタイトルを触らない。
 *     親は実行中ずっと `ichy-mode` を出し、子のスキル名は出ない。
 */
import { readdirSync, realpathSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const APP_TITLE = "π";
const SKILL_COMMAND = /^\/skill:([A-Za-z0-9._-]+)/;
const SKILL_FILE_IN_PATH = /(?:^|\/)skills\/([^/]+)\/SKILL\.md$/;

/** 拡張自身の位置からリポジトリルートを求め、`skills/` 配下のスキル名を集める。 */
function pistackSkillNames(): Set<string> {
  const names = new Set<string>();
  let root: string;
  try {
    root = path.dirname(path.dirname(realpathSync(fileURLToPath(import.meta.url))));
  } catch {
    return names;
  }
  try {
    for (const name of readdirSync(path.join(root, "skills"))) {
      try {
        if (statSync(path.join(root, "skills", name, "SKILL.md")).isFile()) names.add(name);
      } catch {
        // SKILL.md を持たないディレクトリは対象外
      }
    }
  } catch {
    // skills/ が無い配置（パッケージ配布など）では何も出さない
  }
  return names;
}

export default function (pi: ExtensionAPI) {
  const skills = pistackSkillNames();
  let running: string | null = null;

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

  function start(ctx: ExtensionContext, name: string) {
    if (skills.size === 0 || !skills.has(name)) return;
    running = name;
    apply(ctx);
  }

  pi.on("input", async (event, ctx) => {
    const match = SKILL_COMMAND.exec(event.text.trim());
    if (match) start(ctx, match[1]);
    return { action: "continue" };
  });

  // 暗黙起動: モデルが SKILL.md を読んだら実行中とみなす
  pi.on("tool_call", async (event, ctx) => {
    if (event.toolName !== "read") return;
    const input = event.input as { path?: unknown } | undefined;
    if (typeof input?.path !== "string") return;
    const match = SKILL_FILE_IN_PATH.exec(input.path);
    if (match) start(ctx, match[1]);
  });

  // pi がタイトルを書き戻す操作（turn 境界・セッション名変更・reload）の後に付け直す
  pi.on("turn_start", async (_event, ctx) => {
    if (running) apply(ctx);
  });

  pi.on("session_info_changed", async (_event, ctx) => {
    if (running) apply(ctx);
  });

  pi.on("agent_start", async (_event, ctx) => {
    if (running) apply(ctx);
  });

  pi.on("agent_settled", async (_event, ctx) => {
    running = null;
    apply(ctx);
  });

  pi.on("session_shutdown", async (_event, ctx) => {
    running = null;
    apply(ctx);
  });
}
