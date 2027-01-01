# レイアウト

リポジトリのディレクトリ構成と `.pistack/` の置き場所。内部の設計であり、利用者向けの README には置かない。

```
pistack/
├── bin/
│   ├── ichy-durable            # 夜間実行のランナー（対話の queue 作成と pi の無人ループ）
│   └── ichy-stats              # 実行実績の統計表を出すコマンド
├── docs/
│   ├── durable.md              # 夜間実行（ichy-durable）の仕組み
│   ├── durable.en.md           # 英語版
│   ├── layout.md               # この文書
│   ├── layout.en.md            # 英語版
│   ├── setup.md                # リンク先とハーネスごとの仕組み
│   ├── setup.en.md             # 英語版
│   ├── title-marks.md          # タイトル記号の優先順と制約
│   ├── title-marks.en.md       # 英語版
│   ├── title.md                # タイトル表示の仕組み
│   └── title.en.md             # 英語版
├── shared/
│   └── hosts.md                # ハーネス差分の正本（pi / Cursor / Claude Code）
├── scripts/
│   ├── link.sh                 # skills を3ハーネスへ、hooks を Cursor と Claude Code へ、extensions と bin をリンク
│   ├── hook-config.mjs         # タイトルの hook を Claude Code / Cursor の hooks 設定に登録・解除する
│   └── verify.sh               # README 一覧・ignore・リンク・test/*/test-*.sh の機械検証
├── extensions/
│   └── pistack-title.ts        # 直近の pistack スキルをターミナルタイトルに出す（Pi 専用）
├── hooks/
│   └── pistack-title.mjs       # 同じタイトルを hooks から出す（Claude Code / Cursor）
├── test/
│   ├── <skill-name>/           # スキル脚本の回帰テスト（test-*.sh はこの直下のみ）
│   └── tooling/                # 予約名: リポジトリ機械（verify 等）のテスト
├── .pistack/                   # 名前空間の根
│   ├── .gitignore              # tmp/ を無視（ichy-mode の起動時に自動作成）
│   ├── sessions/               # REVIEW / SPEC / ASK
│   ├── claims/                 # 実行中セッションの所有者
│   ├── tmp/                    # リポジトリに入れない実行データ（runs / db (locks.db, stats.db) / stats / locks / state / titles）
│   └── retrospecives/          # RETRO（ichy-retrospective）
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        ├── HOSTS.md            # ../../shared/hosts.md への symlink
        └── scripts/            # 任意（テストは test/ へ）
```

セッションファイルは `sessions/` に置き、RETRO はその兄弟の `retrospecives/` に置く。実行中の所有者は同じ根の `claims/` に、リポジトリに入れない実行データ（夜間実行の queue とログの `tmp/runs/`、テストリソースのロックの `locks.db` と実績（`runs` 表）の `stats.db` の `tmp/db/`、`ichy-stats --save` で保存した統計表の `tmp/stats/`、ロックの `tmp/locks/`、利用上限の状態の `tmp/state/`、ターミナルのタイトルに出す slug の `tmp/titles/`）は `tmp/` 配下に置く。`ichy-mode` の起動時に（手元の開発環境では `pistack-layout.sh`、クラウド環境では `fetch-origin.sh` が）`.pistack/.gitignore`（内容は `tmp/`）が無ければ自動作成し、無視されていなければその1ファイルだけをコミットする。`.pistack/` 全体を Git に入れない利用者は、自分でルート `.gitignore` に `.pistack/` を書く。名前空間の根を他の pistack ディレクトリと共有しない。
