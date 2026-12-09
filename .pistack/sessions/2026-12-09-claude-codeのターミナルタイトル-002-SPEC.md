---
title: "Claude Codeのターミナルタイトル"
slug: "claude-codeのターミナルタイトル"
number: 002
date: 2026-12-09
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: Claude Codeのターミナルタイトル

## 1. 目的と背景

- 解決する問題: pi では `extensions/pistack-title.ts` が直近の pistack スキルとモデルをターミナルタイトルに出すが、Claude Code と Cursor のホストで pistack スキルを回すとタイトルに何も出ない。複数ターミナルで review と fix を回したとき、どのターミナルがどの段階かを見分けられない。
- なぜ今か: Claude Code と Cursor のホストでも ichy-mode を回すようになった（ASK 001 の前提）。
- 参照した根拠: `.pistack/sessions/2026-12-08-claude-codeのターミナルタイトル-001-ASK.md`（Q-001〜Q-007、すべて確定）、`extensions/pistack-title.ts`、`docs/adr/title.md`（ADR-003〜019）、`.pistack/retrospecives/2026-12-05-pi終了時のタイトル復元-RETRO.md`（D-001〜D-006）、`README.md` の「pistack スキルの表示」、`scripts/link.sh`、`shared/hosts.md`「サブエージェントのモデル表示」「リンク先と配布」。

## 2. ユーザーとユースケース

- 主な利用者: Claude Code（CLI）または Cursor（cursor-agent CLI を含む）で pistack スキルを回す開発者。
- 代表的なユースケース:
  1. Claude Code で `/skill-ichy-review` を送ると、タイトルが `● CC - pistack · ichy-review anthropic/<model> <effort>` になり、ターンが終わると `✓ CC - ...` になる。
  2. ichy-mode が `Agent` で `ichy-execute` を `model: sonnet` で起動している間、タイトルが `● CC - pistack · ichy-execute sonnet` になり、終わると `ichy-mode` に戻る。
  3. tmux の中で Claude Code を動かしても、外側の端末のタイトルが変わる。
  4. Claude Code を終えると、起動前の端末タイトルに戻る（タイトルスタック対応端末）。

## 3. スコープ

### やること

- hooks から `/dev/tty` に OSC 0 でタイトルを書くスクリプトを1本（Claude Code と Cursor で共有）追加する。
- `scripts/link.sh` が、そのスクリプトを各ホストの hooks ディレクトリへリンクし、ホストの hooks 設定ファイルに登録する（`--dry-run` は何もしない、`--unlink` は登録とリンクを外す）。
- 自動テスト（hook スクリプトに入力 JSON を渡して出力バイト列を確かめる / link.sh の登録と解除）。
- README（日本語・英語）と `shared/hosts.md` の文書更新。

### やらないこと

- status line を使う表示（Q-002）。
- `CLAUDE_CODE_DISABLE_TERMINAL_TITLE` の設定（Q-003。設定せず、hook の中で毎回書き直す）。
- pi の拡張 `extensions/pistack-title.ts` と `dispatch.sh` の変更。
- 通知・ベル・OSC 777 / 99 の追加（ADR-017 と同じ）。
- 手動確認（Q-007）。
- ユーザのホーム配下の実ファイルをこの作業で直接書き換えること（登録は link.sh を実行したときだけ起きる）。

## 4. 要件

### 機能要件

- [x] FR-001: タイトルの形式は pi と同じで、接頭辞は Claude Code では `CC`、Cursor では `Cursor` とする。`<mark> <prefix> - <dir> · <skill> <label>`。`<mark>` は実行中 `●`、入力待ち（完了も同じ）`✓`。`<dir>` は hook 入力の作業ディレクトリ（Claude は `cwd`、Cursor は `workspace_roots[0]`、無ければプロセスの cwd）の basename。（Q-001）
- [x] FR-002: 親の `<label>` は `<provider>/<model> <effort>`。Claude Code: provider は `anthropic`（`CLAUDE_CODE_USE_BEDROCK` が真なら `bedrock`、`CLAUDE_CODE_USE_VERTEX` が真なら `vertex`）、model は hook 入力の `model`（文字列。SessionStart で受け取ったものを保存し、以後の入力に `model` があれば更新）、無ければ環境変数 `ANTHROPIC_MODEL`、effort は環境変数 `CLAUDE_CODE_EFFORT_LEVEL`。Cursor: provider は `cursor`、model は hook 入力の `model`、effort は付けない（Cursor の slug に含まれる）。model が空なら `<label>` を付けずスキル名だけにする（ADR-012 と同じ）。effort が空なら末尾に空白を残さない。
- [x] FR-003: 「実行中のスキル」は、このリポジトリの `skills/*/SKILL.md` があるスキル名だけを対象にし、次で決める。(a) プロンプト送信（Claude `UserPromptSubmit` / Cursor `beforeSubmitPrompt`）の `prompt` 先頭が `/skill-<name>` または `/<name>`（名前は最初の空白まで）、(b) `Skill` ツールの起動前で `tool_input.skill` が名前、(c) ツール終了後に `tool_input` の `file_path` / `path` / `target_file` が、実パスで `skills/<name>/SKILL.md` を指す。サブエージェントの中の hook（入力に `agent_id` がある）はスキル名を変えない。直近のスキル名は次の pistack スキルが始まるまで残す。
- [x] FR-004: hook はイベントのたびにタイトルを書き直す（Claude Code の自動タイトルを上書きし返す。Q-003）。プロンプト送信・ツールの起動前と終了後は `●`、`Stop`（Cursor `stop`）は `✓`。直近のスキルもサブエージェントの表示も無いときはタイトルを書かない（pi の「スキル未実行は触らない」と同じ）。
- [x] FR-005: `Agent`（別名 `Task`）の起動前に `tool_input.subagent_type` が pistack スキル名なら、そのツール呼び出しが終わるまでタイトルを `● <prefix> - <dir> · <subagent_type> <model>` にする。`<model>` は `tool_input.model`、無ければ `inherit`（`shared/hosts.md` の Cursor / Claude Code の書式）。終了後の hook（同じ `tool_use_id`）で外し、直近の親スキルとモデルに戻す。並列に複数あるときは最後に始まったものを出す。`Stop` とプロンプト送信で残りを消す。期限（6時間）を過ぎたものは無視する。（Q-004）
- [x] FR-006: `SessionStart`（`source` が `clear` / `compact` 以外）で CSI 22 t を1回書く。`SessionEnd`（`reason` が `clear` 以外）で CSI 23 t を1回書く。Cursor は `sessionStart` / `sessionEnd` で同じ。（Q-005）
- [x] FR-007: 環境変数 `TMUX` が空でなければ、各シーケンスを生のまま書いたあと、tmux パススルー（`ESC P tmux ; <ESC を二重にした本体> ESC \`）でも書く。`TMUX` が空で `STY` が空でなければ、screen の DCS（`ESC P <本体> ESC \`）でも書く。（Q-006）
- [x] FR-008: `scripts/link.sh` が `hooks/pistack-title.mjs` を Claude Code（`${CLAUDE_HOOKS_DIR:-$HOME/.claude/hooks}`）と Cursor（`${CURSOR_HOOKS_DIR:-$HOME/.cursor/hooks}`）へリンクし、`${CLAUDE_SETTINGS_FILE:-$HOME/.claude/settings.json}` の `hooks` と `${CURSOR_HOOKS_FILE:-$HOME/.cursor/hooks.json}` に登録する。登録は冪等で、既存の他の hook と設定キーを保つ。`--unlink` は自分の登録だけを外す。`--dry-run` は何も書かない。node が無いときは登録を飛ばして警告を1行出す。

### 非機能要件

- [x] NFR-001: hook は stdout に何も書かない（Claude の `SessionStart` / `UserPromptSubmit` では stdout が文脈に入るため）。常に exit 0。入力 JSON が壊れていても、`/dev/tty` が開けなくても exit 0。
- [x] NFR-002: タイトルに入れる値は制御文字（C0 と DEL）を落とす（ADR-006 / ADR-014 と同じ）。状態ファイルは所有者が自分のものだけを読み、書き込みは一時ファイル + rename にする。
- [x] NFR-003: 依存は node（hook と登録スクリプト）だけ。node 18 以上の標準モジュールで動く（TypeScript stripping を使わない）。
- [x] NFR-004: 出力先はテストで差し替えられる（環境変数 `PISTACK_TITLE_TTY`。既定 `/dev/tty`）。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: Claude 入力で `SessionStart`（source `startup`、model `claude-opus-4-5`）→ `UserPromptSubmit`（prompt `/skill-ichy-review x`）を流すと、出力は `ESC[22t` のあと `ESC]0;● CC - <dir> · ichy-review anthropic/claude-opus-4-5 high BEL`（`CLAUDE_CODE_EFFORT_LEVEL=high`）。effort が無ければ `anthropic/claude-opus-4-5` で終わり末尾に空白が無い。
- [x] AC-002: 続けて `Stop` を流すと `ESC]0;✓ CC - <dir> · ichy-review ... BEL`。スキルが無いセッションで `UserPromptSubmit`（`hello`）/ `Stop` を流しても何も書かない。pistack 外の名前 `/foo` でも書かない。
- [x] AC-003: `PreToolUse`（`Skill`、`tool_input.skill: ichy-fix`）でスキル名が `ichy-fix` になる。`PostToolUse`（`Read`、`file_path` がリポジトリの `skills/ichy-adr/SKILL.md`）で `ichy-adr` になる。`agent_id` 付きの入力ではスキル名が変わらない。
- [x] AC-004: `PreToolUse`（`Agent`、`subagent_type: ichy-execute`、`model: sonnet`、`tool_use_id: t1`）で `● CC - <dir> · ichy-execute sonnet`。model が無ければ `inherit`。同じ `tool_use_id` の `PostToolUse` で親の `ichy-mode` のタイトルに戻る。pistack 外の `subagent_type`（`Explore`）では差し替えない。
- [x] AC-005: `SessionEnd`（reason `prompt_input_exit`）で `ESC[23t` を書く。`SessionStart` source `clear` / `SessionEnd` reason `clear` では書かない。
- [x] AC-006: `TMUX` を設定すると、OSC の生バイトのあとに `ESC Ptmux; ESC ESC ]0;...BEL ESC \` が続く。`STY` だけなら `ESC P ESC ]0;...BEL ESC \`。
- [x] AC-007: どのイベントでも stdout は空、exit 0。壊れた JSON、出力先を開けない場合も exit 0。
- [x] AC-008: タイトルの model に ESC などの制御文字を入れても、出力のタイトル本体に入らない。
- [x] AC-009: Cursor 入力（`hook_event_name: beforeSubmitPrompt`、`conversation_id`、`model: gpt-5`、`workspace_roots`、prompt `/ichy-review`）で `● Cursor - <dir> · ichy-review cursor/gpt-5`、`stop` で `✓`、`sessionStart` / `sessionEnd` で CSI 22 t / 23 t。
- [x] AC-010: `link.sh` は env で差し替えたディレクトリに hook をリンクし、Claude の settings.json（既存の他キーと他の hook を残す）と Cursor の hooks.json に登録する。2回実行しても登録は1件ずつ。`--dry-run` は設定ファイルを作らない。`--unlink` は自分の登録だけを外し、他の hook を残す。

## 6. 設計方針

- 変更するファイル / モジュール: 新規 `hooks/pistack-title.mjs`（hook 本体）、新規 `scripts/hook-config.mjs`（設定ファイルへの登録と解除）、`scripts/link.sh`、新規 `test/tooling/test-hook-title.sh`、`test/tooling/test-link.sh`（ホーム外のパスを env で渡す）、`README.md`、`README.en.md`、`shared/hosts.md`。
- 既存パターンとの整合: 記号・sanitize・期限の規則は `extensions/pistack-title.ts` と同じ。リポジトリ外にコピーされたら何もしない（`skills/` が隣に無い）。link.sh の env による差し替えと `skip:` の流儀を踏襲する。
- データ・API・権限: 状態はセッションごとのファイル `${TMPDIR:-/tmp}/pistack-hook-title-<host>-<session id>`（JSON。session id は Claude `session_id`、Cursor `conversation_id`、無ければ cwd。`/` と `:` を `_` に）。直近スキル、run 状態、親モデル、サブエージェントの一覧（key・skill・model・期限）を持つ。
- 代替案と却下理由: status line（Q-002 で不採用）。`CLAUDE_CODE_DISABLE_TERMINAL_TITLE` を link.sh で設定（Q-003 で不採用）。bash + jq で書く案は jq が必須依存になるため不採用。Claude の plugin として配る案は link.sh の配布経路（ユーザーディレクトリへのリンク）と別経路になるため不採用。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | node で hook に SessionStart / UserPromptSubmit を流す | 出力ファイルのバイト列が一致 |
| AC-002 | integration | Stop、スキル無し、pistack 外 | ✓ / 何も書かない |
| AC-003 | integration | Skill / Read SKILL.md / agent_id | スキル名の切替と不変 |
| AC-004 | integration | Agent の Pre / Post、inherit、Explore | 差し替えと復帰 |
| AC-005 | integration | SessionEnd / clear | CSI 23 t の有無 |
| AC-006 | integration | TMUX / STY | パススルーのバイト列 |
| AC-007 | integration | stdout、壊れた JSON、開けない出力先 | 空 stdout、exit 0 |
| AC-008 | integration | 制御文字入りの model | ESC が本体に無い |
| AC-009 | integration | Cursor の入力 | Cursor 接頭辞と push / pop |
| AC-010 | integration | link.sh の link / 再実行 / dry-run / unlink | 登録件数と他設定の保持 |

- 自動化できない残余と理由: 実際の端末・tmux がタイトルを表示するか、Claude Code / Cursor が hook に `/dev/tty` を開かせるかは、出力バイト列の外である（Q-007 で手動確認は残さない）。
- 手動で確認する場合の操作と合格条件: なし（Q-007）。

## 8. 未解決の質問

- [x] Q-001 [non-blocking] Cursor の接頭辞（ASK は Claude の `CC` だけを決めた）。置いた前提: ホスト名の略を使う規則に合わせて `Cursor`。
- [x] Q-002 [non-blocking] 終了時、タイトルスタック非対応の端末に既定タイトルを書くか。置いた前提: `現状維持`（Claude Code の既定の振る舞いに任せ、pop だけ書く）。
- [x] Q-003 [non-blocking] Cursor の hook 入力でサブエージェントの値がどのフィールドに来るか。置いた前提: Claude と同じ `preToolUse` / `postToolUse` の `Task` と `tool_input.subagent_type` / `tool_input.model` を読む。

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル: `hooks/pistack-title.mjs`（新規）、`scripts/hook-config.mjs`（新規）、`scripts/link.sh`、`test/tooling/test-hook-title.sh`（新規）、`test/tooling/test-link.sh`、`README.md`、`README.en.md`、`shared/hosts.md`。
- 検証コマンドと結果:
  - `bash test/tooling/test-hook-title.sh` — OK（AC-001〜009。root 実行のため所有者違いの状態ファイルを無視するケースも通過）
  - `bash test/tooling/test-link.sh` — OK（AC-010）
  - `bash test/tooling/test-pistack-title.sh` / `test-readme-en.sh` / `test-hosts-doc.sh` / `test-docs-pistack.sh` — OK
  - `./scripts/verify.sh` — exit 1。静的検査は通過し、`test/ichy-mode/test-quota-fallback.sh`（「missing python3 exits 3」が 127）で停止。`test/*/test-*.sh` を個別に全件実行すると、失敗は `test-quota-fallback.sh` と `test/tooling/test-skill-host-drift.sh`（`skills/ichy-mode/SKILL.md` のホスト固有語）の2件だけで、どちらも変更前（stash した状態）でも同じく失敗する既存の失敗である。
- 残課題:
  - 実際の端末・tmux での表示、Claude Code / Cursor の hook が `/dev/tty` を開けるかは自動テストの外（Q-007 により手動確認なし）。
  - Claude Code の hook 入力の `model` は主に SessionStart にしか来ないため、セッション中の `/model` の変更は次に `model` が来るまで反映されない。
  - Cursor の hook 入力のフィールド（`tool_use_id`、`tool_input.subagent_type` / `model`）は Claude と同じ名前を前提にした（Q-003 の前提）。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-09 | 002 | 初版 |
| 2026-12-09 | 002 | 初回実装。status を implemented に |
