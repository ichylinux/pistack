# pistack

ichy の pi (Pi coding agent) 用スキルスタック。スキル本体はこのリポジトリで管理し、`~/.agents/skills/` へシンボリックリンクして使う。

## レイアウト

```
pistack/
├── scripts/
│   └── link.sh                 # skills/* と prompts/* を pi のディレクトリへリンク
├── prompts/
│   └── <command-name>.md       # プロンプトテンプレート（/command-name になる）
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        └── scripts/            # 任意
```

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
```

- スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>`
- プロンプトテンプレート: `~/.pi/agent/prompts/<name>.md`（`PI_PROMPTS_DIR` で変更可）→ `/<name>`
- 反映には `/reload`（または再起動）が必要。`/ichy-` まで入力すると候補に出る。

## スキル一覧

### ichy-review

コード / diff / 文書 / 設計をレビューし、**詳細は Markdown レポートに保存、チャットには要約のみ**を返す。エージェント間のレビュー受け渡しはレポートファイルで行う。

- 呼び出し: `/ichy-review [対象] [タイトル]`（プロンプトテンプレート、`/ichy-` で補完候補に出る）、`/skill:ichy-review`、または「レビューして」系の依頼で自動選択
- 既定の対象: 未コミットの変更（`git status --short` / `git diff` / `git diff --cached` / 未追跡ファイル）
- レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/`、なければ `/tmp/`
- ファイル名: `YYYY-MM-DD-REVIEW-<レビュータイトル>-<NNN>.md`
  - 例: `2026-11-29-REVIEW-レビュー内容のタイトル-001.md`
  - `NNN` は**タイトルごとの連番**（001, 002, ...）。同タイトル＝1つのレビュー/修正セッションで、再レビューは同じタイトルのまま加番。別タイトルになったら 001 に戻る
  - 生成は `skills/ichy-review/scripts/new-review-file.sh "<タイトル>"` を使う（手で組み立てない）
- 観点に **テストと UAT** を含む。手動 UAT を前提にせず、自動化可能な検証は自動テスト（unit / integration / e2e）で担保することを要求。自動化できない残余だけ UAT に残す（理由・手順・合格条件を書かせる）
- レポートはフロントマター付き（`number`, `status`, `severity`, `supersedes`）で、他エージェントが状態を追記・更新できる

## スキルを追加する

1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す
3. `./scripts/link.sh` → `/reload` → `/skill:<skill-name>` で確認
4. `/command` として呼びたい場合は `prompts/<command>.md` も追加する
5. この README のスキル一覧に追記

## ライセンス

LICENSE を参照。
