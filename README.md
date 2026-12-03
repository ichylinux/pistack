# pistack

ichy の Pi / Cursor / Claude Code 用スキルスタック。スキル本体はこのリポジトリで管理する。Pi では `~/.agents/skills/` へシンボリックリンクして使う。

## 由来

[poteto](https://github.com/poteto)（Lauren Tan）さんの [pstack](https://github.com/cursor/plugins/tree/main/pstack)（Cursor plugins リポジトリ内）にインスパイアされて始めたもの。

pstack はスキルを1ディレクトリに集積し、エージェントプラグイン（`/add-plugin pstack` 等）として配布する構成である。pistack は pi にプラグイン機構がないため、リポジトリ内のスキルを `~/.agents/skills/` へシンボリックリンクして配る形を採用している。

本リポジトリのコードは独自実装である。上流から文面・設計を参考にした箇所は、当該ファイル冒頭に出典（リポジトリ URL と MIT 表示）を書く。上流 pstack のスキルや設計思想は参考にさせてもらうが、上流のコピーではない。

## レイアウト

```
pistack/
├── .cursor/
│   └── agents/                 # ../../agents/<worker>.md へのリンク（ワーカー5つ、Cloud Agents 用）
├── agents/
│   ├── ichy-execute.md
│   ├── ichy-review.md
│   ├── ichy-fix.md
│   ├── ichy-retrospective.md
│   └── ichy-cleanup.md
├── shared/
│   └── hosts.md                # ホスト差分の正本（pi / Cursor / Claude Code）
├── scripts/
│   ├── link.sh                 # skills を3ホストへ、agents を Cursor と Claude Code へ、extensions を pi へリンク
│   └── verify.sh               # README 一覧・ignore・リンク・test/*/test-*.sh の機械検証
├── extensions/
│   └── pistack-title.ts        # 直近の pistack スキルをターミナルタイトルに出す（Pi 専用）
├── test/
│   ├── <skill-name>/           # スキル脚本の回帰テスト（test-*.sh はこの直下のみ）
│   └── tooling/                # 予約名: リポジトリ機械（verify 等）のテスト
├── .pistack/                   # 名前空間の根
│   ├── sessions/               # REVIEW / SPEC / ASK
│   └── retrospecives/          # RETRO（ichy-retrospective）
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        ├── HOSTS.md            # ../../shared/hosts.md への symlink
        └── scripts/            # 任意（テストは test/ へ）
```

セッションファイルは `sessions/` に置き、RETRO はその兄弟の `retrospecives/` に置く。名前空間の根を他の pistack ディレクトリと共有しない。

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
./scripts/verify.sh           # 機械検証（外部 URL は --links）
```

- スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>` として登録される（`enableSkillCommands` 既定 true）
- 拡張: `~/.pi/agent/extensions/<file>.ts`（`PI_EXTENSIONS_DIR` で変更可）。`link.sh` は `extensions/*.ts` / `*.js` を 1 ファイル 1 拡張としてリンクする
- Cursor スキル: `~/.cursor/skills/<name>`（`CURSOR_SKILLS_DIR` で変更可）
- Cursor エージェント: `~/.cursor/agents/<stem>.md`（`CURSOR_AGENTS_DIR` で変更可）。`link.sh` がワーカー5つの `.md` をリンクする
- Claude Code スキル: `~/.claude/skills/<name>`（`CLAUDE_SKILLS_DIR` で変更可）→ `/skill-<name>` として解決される
- Claude Code エージェント: `~/.claude/agents/<stem>.md`（`CLAUDE_AGENTS_DIR` で変更可）。`link.sh` がワーカー5つの `.md` をリンクする
- ホスト差分（呼び出し記法、子の起動方法、Task のパラメータ、モデル解決、ネスト禁止、リンク先）は `shared/hosts.md` が正本。各スキルは同じディレクトリの `HOSTS.md`（symlink）を読む
- Pi への反映には `/reload`（または再起動）が必要。エディタで `/skill:` まで打つと候補に出る。
- `scripts/verify.sh` は bash 3.2（macOS 既定）でも動く必要がある（bash 4+ 構文は `verify.sh` が FAIL させる。空配列の `"${arr[@]}"` は `set -u` 下で 3.2 ではエラー）。拡張の回帰テストは node 22.6+（TypeScript stripping）を要求する。手元で確かめるには:

  ```bash
  ./scripts/verify-bash32.sh   # docker 必須。コンテナ内で verify.sh を実行する
  ```

Cursor 向けの補足:

- `.cursor-plugin` としては配布しない。`link.sh` のユーザーディレクトリリンクと、リポジトリ内 `.cursor/agents/` のシンボリックリンクだけを配る
- スキルはリポジトリ内に `.cursor/skills` を置かない（clone 先に効かない複製を増やさない）。`link.sh` 後は `~/.cursor/skills` と `~/.agents/skills` のリンクから読まれる
- Cloud Agents は `~/.cursor/agents` を読まない。ワーカー用 `.md` はプロジェクトの `.cursor/agents/` リンクが必要（上記 `CURSOR_AGENTS_DIR` へのリンクはローカルエディタ向け）
- Cursor は `~/.agents/skills` も読む。両方へリンクするとローカルのスキルメニューに同じ名前が 2 回出ることがある。呼び出しは各スキル見出しの通り（Pi は `/skill:<name>`、Cursor は `/ichy-*`）

Claude Code 向けの補足:

- スキルは `~/.claude/skills/<name>` から `/skill-<name>` で呼ぶ（`claude --help` の `--bare` 説明にあるとおり、`/skill-<name>` 形式で解決される）
- ホスト検出は `CLAUDECODE` env で行う。Task + `subagent_type` を持つため、`CLAUDECODE` を見ずに Cursor と判定すると誤認する（順序は `shared/hosts.md`）
- 子の起動は `Agent` ツール（`Task` は 2.1.63 以降の別名）。`subagent_type` は `agents/*.md` の `name`
- ネスト禁止は `agents/*.md` の `disallowedTools: Agent` で機械的に担保する。Cursor はこの未知キーを捨てるので、共有ファイルのままでよい
- Task 呼び出し単位で `model` を渡せる。優先順は `ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 親の継承。設定は `ichy-setup` の `[claude]` セクションを使う
- 実機確認済み（2.1.332）: `claude -p` から `Agent` を `subagent_type: ichy-review` / `model: haiku` で1回呼び、子は `NO_NEST`（`Agent` / `Task` を持たず `Read` のみ）を返した。Task 単位の `model` 指定は受理され、`disallowedTools: Agent` は効いている

## pistack スキルの表示

`extensions/pistack-title.ts` は、直近に実行した pistack スキルをターミナルのウィンドウタイトルに出す。実行が終わっても戻さない。例外は ichy-mode が子を動かしている間だけで、その間は子のスキル名とモデルに差し替え、子が終わると ichy-mode に戻す。

```text
π - pistack                    # スキル未実行（pi の既定タイトル。拡張は触らない）
π - pistack · ichy-review      # ichy-review の実行中 / 実行後
π - pistack · ichy-execute cursor/grok-4.7@500k high  # ichy-mode の子の実行中だけ
```

- 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ（`gsd-*` など他のスキルは出さない）。スキルがリンクされていないセッションでは出ない
- pi が展開する `/skill:<name>` を送ったとき（run が始まってから出すので、認証エラーなどで実行されなかった入力では出ない）と、モデルがその `SKILL.md` の read に成功したとき（暗黙起動）に出す。失敗した read では出ない
- エージェントが落ち着いても（`agent_settled`）タイトルは戻さず、直近のスキル名を出したままにする。複数ターミナルで review と fix を交互に回っても、どのターミナルがどの段階だったかを見分けられる。run を開始するたびに直近のスキル名を書き直す（tmux の `rename-window` など外部がタイトルを変えても次の run で戻る）。別の pistack スキルが始まるか、`/reload` / セッション切替で拡張が作り直されるまで残る。pi を終了すると pi の既定タイトルに戻る
- `/name` はその場で（`session_info_changed`）付け直す。セッション切替・`/reload` は新しい拡張インスタンスになるので付け直し不要
- 「実行中」は `/skill:` 起動と `SKILL.md` の read による近似なので、モデルが説明のために `SKILL.md` を読んだだけでも出て、そのまま残る
- スキル名を付けるときの接頭辞は pi の既定タイトルを複製している（`π - <session> - <dir>`）。リブランド配布（`piConfig.name` あり）では接頭辞が pi と異なり、スキル実行中のタイトルだけ `π - ...` になる
- `ichy-mode` が起動する子 pi は `--mode text`（UI なし）でタイトルを触らない。親は、子の実行中だけタイトルを子のスキル名とモデルに差し替え、子が終わると `ichy-mode` に戻す。値は状態ファイル経由で、子の終了時にそのファイルは消える。強制終了で残ったファイルは、dispatch が書いた期限（`--timeout` + 60秒）を過ぎると無視する（期限の無いファイルは更新から6時間）。直近のスキル名を残す方針は、この差し替えには使わない
- 不要なら `~/.pi/agent/extensions/pistack-title.ts` のリンクを外す（`./scripts/link.sh --unlink` はスキルも外すので `rm ~/.pi/agent/extensions/pistack-title.ts`）

## スキル一覧

手順は各 `skills/<name>/SKILL.md` に書く。この一覧には、何をするかだけを書く。

### ichy-review

コード、diff、文書、設計をレビューする。詳細はレポートに残り、チャットには要約だけを返す。Pi は `/skill:ichy-review`、Cursor は `/ichy-review`、Claude Code は `/skill-ichy-review`。

[skills/ichy-review/SKILL.md](skills/ichy-review/SKILL.md)

### ichy-fix

`ichy-review` の未対応の指摘を直し、検証して、レポートに記録する。Pi は `/skill:ichy-fix`、Cursor は `/ichy-fix`、Claude Code は `/skill-ichy-fix`。

[skills/ichy-fix/SKILL.md](skills/ichy-fix/SKILL.md)

### ichy-cleanup

解決済みのセッション（同じタイトルの SPEC、REVIEW、ASK）を削除する。未解決のセッションは残す。Pi は `/skill:ichy-cleanup`、Cursor は `/ichy-cleanup`、Claude Code は `/skill-ichy-cleanup`。

[skills/ichy-cleanup/SKILL.md](skills/ichy-cleanup/SKILL.md)

### ichy-retrospective

終わったセッションの決定と学びを RETRO に残す。ファイルは消さない。削除は `ichy-cleanup` が行う。Pi は `/skill:ichy-retrospective`、Cursor は `/ichy-retrospective`、Claude Code は `/skill-ichy-retrospective`。

[skills/ichy-retrospective/SKILL.md](skills/ichy-retrospective/SKILL.md)

### ichy-ask

質問と回答を ASK ファイルに残す。実装、レビュー、修正はしない。Pi は `/skill:ichy-ask`、Cursor は `/ichy-ask`、Claude Code は `/skill-ichy-ask`。

[skills/ichy-ask/SKILL.md](skills/ichy-ask/SKILL.md)

### ichy-execute

依頼を SPEC に落とし、その仕様から初回実装する。Pi は `/skill:ichy-execute`、Cursor は `/ichy-execute`、Claude Code は `/skill-ichy-execute`。

[skills/ichy-execute/SKILL.md](skills/ichy-execute/SKILL.md)

### ichy-mode

依頼を分解し、`ichy-execute`、`ichy-review`、`ichy-fix`、`ichy-retrospective`、`ichy-cleanup` をサブエージェントとして起動して、結果だけを返す。Pi は `/skill:ichy-mode`、Cursor は `/ichy-mode`、Claude Code は `/skill-ichy-mode`。

[skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md)

### ichy-setup

PdM、実装者、レビューワが使うモデルと thinking level を設定する。Pi は `/skill:ichy-setup`、Cursor は `/ichy-setup`、Claude Code は `/skill-ichy-setup`。

[skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md)

## セッションの流れ

1つの依頼は1つのレビュータイトルで進む。この図は説明であり、手順の正本は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) の標準パターンと、各ワーカーの SKILL.md にあるセッションファイルの役割である。依頼の種類は入口で一度決まり、序盤ゲートのあとも同じ依頼の続きである。

```mermaid
flowchart TD
  req["依頼"] --> fetch["origin を取得"]
  fetch -->|失敗| halt["子を起動しない"]
  fetch -->|成功| kind{"依頼"}
  kind -->|レビューして| revOnly["ichy-review が REVIEW を .pistack/sessions/ に書く。指摘の正。序盤ゲートは走らない"]
  revOnly --> revEnd["残件を返して終了"]
  kind -->|解決済みを掃除して| dry["ichy-cleanup のドライラン。PdM は直接削除しない。序盤ゲートは走らない"]
  dry --> confirm{"削除の承認"}
  confirm -->|承認| apply["ichy-cleanup が解決済みセッションの SPEC と REVIEW と ASK を削除する。RETRO は残す"]
  confirm -->|承認しない| noDel["削除しない"]
  kind -->|指摘に対応して| gate["序盤ゲート。ASK は PdM が書く。ichy-ask は子にしない"]
  kind -->|レビューして直して| gate
  kind -->|実装して| gate
  kind -->|セッション完了まで進める| gate
  kind -->|仕様だけ先に| gate
  gate -->|質問が無い| noAsk["質問が無いので ASK は作らない"]
  gate -->|質問がある| ask["質問と回答を ASK として .pistack/sessions/ に残す。done まで子を起動しない"]
  noAsk --> route{"同じ依頼の続き"}
  ask --> route
  route -->|指摘に対応して| pick["対象の REVIEW を特定する"]
  pick --> fixOnce["ichy-fix が渡された REVIEW の open を1回だけ直す。周回しない"]
  fixOnce --> fixEnd["1回で終了"]
  route -->|レビューして直して| loopRev["ichy-review が同タイトルで REVIEW を .pistack/sessions/ に書く。指摘の正"]
  loopRev --> loopMust{"must-fix"}
  loopMust -->|1行以上。最大3周| loopFix["ichy-fix が REVIEW の open を直す"]
  loopFix --> loopRev
  loopMust -->|空| loopRetro["ichy-retrospective が RETRO を .pistack/retrospecives/ に1回書く。決定と学び。削除しない"]
  loopRetro -->|保存できた| loopKeep["SPEC と REVIEW と ASK を残す。cleanup しない"]
  loopRetro -->|失敗| loopRetroFail["cleanup しない"]
  loopMust -->|残ったまま打切| loopStop["retro を起動しない"]
  route -->|実装して| exec["ichy-execute が SPEC を .pistack/sessions/ に書く。目的、スコープ、要件、受け入れ基準が実装の正。SPEC を書いたあと初回実装してから review に入る"]
  route -->|セッション完了まで進める| exec
  exec --> implRev["ichy-review が同タイトルで SPEC と変更差分をレビューし、REVIEW を .pistack/sessions/ に書く"]
  implRev --> implMust{"must-fix"}
  implMust -->|1行以上。最大3周| implFix["ichy-fix が REVIEW の open を直す"]
  implFix --> implRev
  implMust -->|空| implRetro["ichy-retrospective が RETRO を .pistack/retrospecives/ に1回書く。決定と学び。削除しない"]
  implRetro -->|失敗| retroFail["cleanup しない"]
  implRetro -->|保存できた| tail{"依頼"}
  tail -->|実装して| keep["SPEC と REVIEW と ASK を残す。cleanup しない"]
  tail -->|セッション完了まで進める| clean["そのタイトルの SPEC と REVIEW と ASK を ichy-cleanup が削除する。RETRO は残す"]
  implMust -->|残ったまま打切| implStop["retro を起動しない。cleanup しない"]
  route -->|仕様だけ先に| specOnly["ichy-execute が仕様だけの SPEC を .pistack/sessions/ に書く"]
  specOnly --> specRev["ichy-review が SPEC をレビューし REVIEW を書く"]
  specRev --> specEnd["別依頼の実装へ同じ ASK と、レビューした SPEC のパスを渡し、序盤ゲートはやり直さない"]
```

## スキルを追加する

1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す。テストの置き方は次のとおり（`./scripts/verify.sh` で機械検証する）。
   - 回帰テストは `test/<skill-name>/test-*.sh` に置き、`skills/` には含めない
   - `test/<skill-name>/` の名前は `skills/` のディレクトリ名と一致させる
   - リポジトリ全体のテストだけは予約名 `test/tooling/`（対応する `skills/tooling` は不要）
   - 実行対象は各ディレクトリ直下の `test-*.sh` のみ
   - fixtures は Markdown 等に留め、`test/` 配下に `test-*.sh` 以外の `.sh` や symlink（ファイル・ディレクトリとも）を置かない
   - 上記に違反すると `verify.sh` が FAIL する
3. `./scripts/link.sh` のあと、Pi は `/reload` して `/skill:<skill-name>` で確認する。Cursor は `/<skill-name>`、Claude Code は `/skill-<skill-name>` で確認する
4. この README のスキル一覧に追記
5. `./scripts/verify.sh` で README 一覧・ignore・相対リンク・`test/` 内テストを確認（外部 URL は `--links`。週次は CI `verify-links`）

## ライセンス

[MIT](LICENSE) を参照。
