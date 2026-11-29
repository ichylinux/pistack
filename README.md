# pistack

ichy の pi (Pi coding agent) 用スキルスタック。スキル本体はこのリポジトリで管理し、`~/.agents/skills/` へシンボリックリンクして使う。

## 由来

[poteto](https://github.com/poteto)（Lauren Tan）さんの [pstack](https://github.com/cursor/plugins/tree/main/pstack)（Cursor plugins リポジトリ内）にインスパイアされて始めたもの。

pstack はスキルを1ディレクトリに集積し、エージェントプラグイン（`/add-plugin pstack` 等）として配布する構成である。pistack は pi にプラグイン機構がないため、リポジトリ内のスキルを `~/.agents/skills/` へシンボリックリンクして配る形を採用している。

本リポジトリのコードは独自実装である。上流から文面・設計を参考にした箇所は、当該ファイル冒頭に出典（リポジトリ URL と MIT 表示）を書く。上流 pstack のスキルや設計思想は参考にさせてもらうが、上流のコピーではない。

## レイアウト

```
pistack/
├── scripts/
│   ├── link.sh                 # skills/* を ~/.agents/skills へリンク
│   └── verify.sh               # README 一覧・ignore・リンク・test/*/test-*.sh の機械検証
├── test/
│   ├── <skill-name>/           # スキル脚本の回帰テスト（test-*.sh はこの直下のみ）
│   └── tooling/                # 予約名: リポジトリ機械（verify 等）のテスト
├── tmp/                        # レビューレポート出力先（git 管理外）
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        └── scripts/            # 任意（テストは test/ へ）
```

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
./scripts/verify.sh           # 機械検証（外部 URL は --links）
```

- スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>` として登録される（`enableSkillCommands` 既定 true）
- 反映には `/reload`（または再起動）が必要。エディタで `/skill:` まで打つと候補に出る。
- `scripts/verify.sh` は bash 3.2（macOS 既定）でも動く必要がある（bash 4+ 構文は `verify.sh` が FAIL させる。空配列の `"${arr[@]}"` は `set -u` 下で 3.2 ではエラー）。手元で確かめるには:

  ```bash
  ./scripts/verify-bash32.sh   # docker 必須。コンテナ内で verify.sh を実行する
  ```

## スキル一覧

### ichy-review

コード / diff / 文書 / 設計をレビューし、**詳細は Markdown レポートに保存、チャットには要約のみ**を返す。エージェント間のレビュー受け渡しはレポートファイルで行う。

- 呼び出し: `/skill:ichy-review [対象] [タイトル]`（`/skill:ichy` で補完候補に出る）、または「レビューして」系の依頼で自動選択。引数はスキルへの要求として渡される
- 既定の対象: 未コミットの変更（`git status --short` / `git diff` / `git diff --cached` / 未追跡ファイル）
- レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/`、なければ `/tmp/`
- ファイル名: `YYYY-MM-DD-REVIEW-<レビュータイトル>-<NNN>.md`
  - 例: `2026-11-29-REVIEW-レビュー内容のタイトル-001.md`
  - `NNN` は**タイトルごとの連番**（001, 002, ...）。同タイトル＝1つのレビュー/修正セッションで、再レビューは同じタイトルのまま加番。別タイトルになったら 001 に戻る
  - 生成は `skills/ichy-review/scripts/new-review-file.sh "<タイトル>"` を使う（手で組み立てない）
- 観点に **テストと UAT** を含む。手動 UAT を前提にせず、自動化可能な検証は自動テスト（unit / integration / e2e）で担保することを要求。自動化できない残余だけ UAT に残す（理由・手順・合格条件を書かせる）
- レポートはフロントマター付き（`number`, `status`, `severity`, `supersedes`）で、他エージェントが状態を追記・更新できる

### ichy-fix

`ichy-review` のレポートを読み、`状態: open` の指摘を実際に直す。指摘ごとに修正 → 検証 → レポートへの記録まで行う。

- 呼び出し: `/skill:ichy-fix [レポート]`、または「レビュー対応して」「指摘を直して」系の依頼
- 既定の対象: カレントの `tmp/`（無ければ `/tmp/`）で最新の `*-REVIEW-*.md`
- 指摘の一覧: `skills/ichy-fix/scripts/list-findings.sh <report.md|dir> [--open|--all] [--strict] [--include-closed]`（TSV で `ID / 重要度 / 状態 / タイトル`）。`--strict` は場所・問題・状態の欠落/空値を警告（`--open` 時は open のみ）。ディレクトリ指定時は superseded を除き mtime 最新を自動選択（`fixed` / `ok` は残りうる。`--open` が空なら対応不要）
- レポートは**指摘本文を書き換えない**。更新するのは各指摘の `状態`、`## 対応ログ`、フロントマターの `status` のみ
- 検証はレポートの `確認方法` / `合格条件` をそのまま実行。テスト指摘は自動テストを足すまで `fixed` にしない
- `wontfix` は理由必須。判断が要るものは `question` で返す。コミットは依頼があったときだけ（指摘1件=1コミット、メッセージに `R-###`）

### ichy-cleanup

`ichy-review` のレポートをセッション（同じタイトルの `001`〜`NNN`）単位で判定し、解決済みのセッションだけを削除する。未解決のレポートが1件でも残るセッションは `001` から一切消さない。

- 呼び出し: `/skill:ichy-cleanup`、または「レビュー結果を掃除して」「解決済みのレビューを削除」系の依頼
- 既定の対象: カレントの `tmp/` 配下のみ（`tmp/` が無いときだけ `/tmp/`）。再帰探索はしない
- 既定はドライラン。`skills/ichy-cleanup/scripts/cleanup-reviews.sh tmp` が `DELETE` / `KEEP`（残す理由付き）を一覧し、`--apply` で削除する
- 解決済みの定義: `ok` / `fixed` で未対応指摘0件、指摘0件（未記入テンプレート含む）、または `superseded`。`superseded` はセッション終了として扱い、セッションが解決済みならファイルも既定で削除する
- 残すもの: セッション内に未解決が残るレポート（`session unresolved (see <report>)` と表示）、`status` 欠落・不明、`--keep-superseded` 指定時の `superseded`
- 安全弁: `fixed` でも `状態: open` が1件でもあればそのセッションは未解決扱い。git 管理下のファイル（`--allow-tracked`）も既定で残す
- `--keep-latest` で同じタイトルの最新レポートを1件だけ残せる（履歴を残したいとき）。`--keep-superseded` は `superseded` のファイルだけ残す
- 判定はフロントマターの `status` と各指摘の `状態` のみ。本文を読んで推測しない

## スキルを追加する

1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す。テストの置き方は次のとおり（`./scripts/verify.sh` で機械検証する）。
   - 回帰テストは `test/<skill-name>/test-*.sh` に置き、`skills/` には含めない
   - `test/<skill-name>/` の名前は `skills/` のディレクトリ名と一致させる
   - リポジトリ全体のテストだけは予約名 `test/tooling/`（対応する `skills/tooling` は不要）
   - 実行対象は各ディレクトリ直下の `test-*.sh` のみ
   - fixtures は Markdown 等に留め、`test/` 配下に `test-*.sh` 以外の `.sh` や symlink（ファイル・ディレクトリとも）を置かない
   - 上記に違反すると `verify.sh` が FAIL する
3. `./scripts/link.sh` → `/reload` → `/skill:<skill-name>` で確認
4. この README のスキル一覧に追記
5. `./scripts/verify.sh` で README 一覧・ignore・相対リンク・`test/` 内テストを確認（外部 URL は `--links`。週次は CI `verify-links`）

## ライセンス

[MIT](LICENSE) を参照。
