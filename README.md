# pistack

ichy の pi (Pi coding agent) 用スキルスタック。スキル本体はこのリポジトリで管理し、`~/.agents/skills/` へシンボリックリンクして使う。

## レイアウト

```
pistack/
├── scripts/
│   └── link-skills.sh          # skills/* を pi のスキルディレクトリへリンク
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        └── scripts/            # 任意
```

## セットアップ

```bash
./scripts/link-skills.sh --dry-run   # 確認
./scripts/link-skills.sh             # リンク (~/.agents/skills)
./scripts/link-skills.sh --unlink    # 解除
```

リンク先は `PI_SKILLS_DIR` で変更できる。pi 上では `/skill:<skill-name>` で明示的に呼び出せる（`/reload` で反映）。

## スキル一覧

### ichy-review

コード / diff / 文書 / 設計をレビューし、**詳細は Markdown レポートに保存、チャットには要約のみ**を返す。エージェント間のレビュー受け渡しはレポートファイルで行う。

- 呼び出し: `/skill:ichy-review <対象>`、または「レビューして」系の依頼で自動選択
- レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/`、なければ `/tmp/`
- ファイル名: `YYYY-MM-DD-REVIEW-<レビュータイトル>-<NNN>.md`
  - 例: `2026-11-29-REVIEW-レビュー内容のタイトル-001.md`
  - `NNN` は 001 から。同日・同タイトルは自動で加番（002, 003, ...）
  - 生成は `skills/ichy-review/scripts/new-review-file.sh "<タイトル>"` を使う（手で組み立てない）
- レポートはフロントマター付き（`status`, `severity`, `supersedes`）で、他エージェントが状態を追記・更新できる

## スキルを追加する

1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す
3. `./scripts/link-skills.sh` → `/reload` → `/skill:<skill-name>` で確認
4. この README のスキル一覧に追記

## ライセンス

LICENSE を参照。
