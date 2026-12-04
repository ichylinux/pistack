---
genre: "スキルの追加"
slug: "skill-add"
---

# スキルの追加

## ADR-001 スキルを追加する手順は README に置かず、この決定に残す

- id: ADR-001
- status: accepted
- 背景: README の「スキルを追加する」は、SKILL.md の形、scripts と test の置き方、link.sh 後の確認、README のスキル一覧への追記、verify.sh による確認という5項目の寄稿手順である。セッションの流れのあとにあり、ライセンスの前にある。この手順は README の節として置く内容ではなく、正典に残す内容である。
- 決定: README から「スキルを追加する」節を削除する。置き換えの文も、正典へのポインタも README に置かない。手順の所在はこの決定である。手順は次のとおり。
  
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
- 理由: README の節としては不要であり、ADR として文書化しておく内容だからである。節を消すときに手順の中身を落とすと、スキルを追加するときの契約が残らない。README に置き換えやポインタを置くと、節を削る依頼に合わない。
- 影響: README の見出しから「スキルを追加する」が消える。その見出しを期待する doc テストの期待も一緒に直す。他の README 節、スキルの実行時の振る舞い、link.sh、verify.sh の検査規則は変えない。

