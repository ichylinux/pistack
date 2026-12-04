---
title: "READMEのスキル追加をADRへ"
slug: "readmeのスキル追加をadrへ"
number: 001
date: 2026-12-04
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: READMEのスキル追加をADRへ

## 1. 目的と背景

- 解決する問題: `README.md` の「## スキルを追加する」は寄稿手順であり、README の節として置く内容ではない。手順の所在を `docs/adr` の正典に残さないと、節を削ったときに契約が消える。
- なぜ今か: ユーザ依頼は、その節を不要として削除し、同じ手順を ADR に残すことである。表記の ARD は ADR の誤記である。
- 参照した根拠: `README.md` の「## スキルを追加する」（「## セッションの流れ」のあと、「## ライセンス」の前。手順は5項目）。`docs/adr` の既存ジャンルは `list-genres.sh` の12件。見出し期待は `test/tooling/test-readme-session-flow.sh`。手順を消すときの doc テストは `docs/adr/verify.md` の ADR-006。書き込みは `skills/ichy-adr/scripts/apply-adr.sh`。索引は手で編集しない。

## 2. ユーザーとユースケース

- 主な利用者: スキルを追加する人と、README でリポジトリの説明を読む人。
- 代表的なユースケース:
  1. README を開いたとき、「スキルを追加する」節も、その置き換えも、ADR へのポインタも無い。
  2. スキルを足す人は `docs/adr/skill-add.md` の ADR-001 の決定から、SKILL.md の形、scripts と test の置き方、link.sh 後の確認、README 一覧への追記、verify.sh を読む。

## 3. スコープ

### やること

- `README.md` から「## スキルを追加する」節を削除する。置き換えの文も、ADR へのポインタも置かない。
- 同じ5項目を、`apply-adr.sh` で新規ジャンル `skill-add` の ADR-001 の決定に残す。索引はスクリプトが更新する。
- `test/tooling/test-readme-session-flow.sh` の見出し期待から「## スキルを追加する」を外す。
- 手順の5項目が決定に残っていることを `test/tooling/test-skill-add-adr.sh` で固定する。

### やらないこと

- 他の README 節（由来、レイアウト、セットアップ、pistack スキルの表示、スキル一覧、セッションの流れ、ライセンス）の本文を変えること。
- スキルの実行時の振る舞い、`scripts/link.sh`、`scripts/verify.sh` の検査規則を変えること。
- 索引 `docs/adr/README.md` を手で編集すること。ジャンルを2つ以上作ること。ADR を2つ以上書くこと。経緯節を足すこと。分割すること。
- `--source` にパスや架空の RETRO を書くこと。`--source` 自体を渡さない。
- 既存ジャンルへこの手順を混ぜること。

## 4. 要件

### 機能要件

- [x] FR-001: `README.md` に「## スキルを追加する」が無い。その位置（「## セッションの流れ」の mermaid 終了から「## ライセンス」まで）に、置き換えの文も ADR へのポインタも無い。他の `## ` 見出しは現状のままである。
- [x] FR-002: 正典にジャンル `skill-add`（表示名「スキルの追加」）が1ファイルで追加され、ADR は ADR-001 の1つだけである。決定は次の5項目を落とさない。
  1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
  2. 決定論的な処理は `skills/<skill-name>/scripts/` に置く。回帰テストは `test/<skill-name>/test-*.sh`。ディレクトリ名は `skills/` と一致。リポジトリ全体のテストだけは予約名 `test/tooling/`（対応する `skills/tooling` は不要）。実行対象は各ディレクトリ直下の `test-*.sh` のみ。fixtures は Markdown 等に留め、`test/` 配下に `test-*.sh` 以外の `.sh` や symlink（ファイル・ディレクトリとも）を置かない。違反は `verify.sh` が FAIL する。
  3. `./scripts/link.sh` のあと、Pi は `/reload` して `/skill:<skill-name>` で確認する。Cursor は `/<skill-name>`、Claude Code は `/skill-<skill-name>` で確認する。
  4. この README のスキル一覧に追記する。
  5. `./scripts/verify.sh` で README 一覧・ignore・相対リンク・`test/` 内テストを確認する（外部 URL は `--links`。週次は CI `verify-links`）。
- [x] FR-003: 見出し期待の doc テストは、残る7見出し（由来、レイアウト、セットアップ、pistack スキルの表示、スキル一覧、セッションの流れ、ライセンス）だけを期待する。

### 非機能要件

- [x] NFR-001: ジャンルファイルと索引の書き込みは `skills/ichy-adr/scripts/apply-adr.sh` だけが行う。`--source` は渡さない。状態は `accepted`。
- [x] NFR-002: `scripts/link.sh` と `scripts/verify.sh` と `skills/` は差分に含めない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `bash test/tooling/test-readme-session-flow.sh` が exit 0 になる。期待する `## ` 見出しは「## 由来」「## レイアウト」「## セットアップ」「## pistack スキルの表示」「## スキル一覧」「## セッションの流れ」「## ライセンス」の7行であり、「## スキルを追加する」を含まない。
- [x] AC-002: `bash test/tooling/test-skill-add-adr.sh` が exit 0 になる。`docs/adr/skill-add.md` の決定に FR-002 の5項目の文言がある。そのファイルに `- source:` が無い。README に「## スキルを追加する」が無く、セッションの流れの mermaid 終了から「## ライセンス」まで空行以外が無い。索引 `docs/adr/README.md` に `skill-add.md` へのリンクがある。
- [x] AC-003: `./scripts/verify.sh` が exit 0 になる。

## 6. 設計方針

- 変更するファイル / モジュール: `README.md`。`docs/adr/skill-add.md` と `docs/adr/README.md`（`apply-adr.sh` が書く）。`test/tooling/test-readme-session-flow.sh`。`test/tooling/test-skill-add-adr.sh`（新規）。この SPEC。
- 既存パターンとの整合: ADR は `apply-adr.sh` の節形式。doc テストは `grep -qF` と見出しの完全一致。新規テストは `test/tooling/test-*.sh` で実行ビットを付ける。
- データ・API・権限: なし。
- 代替案と却下理由: 既存12ジャンルへの再利用は、手順の意味が乗らないため却下した。`verify` は検証と文書契約であり、手順を消すときの doc テスト更新（ADR-006）は既にある。今回残すのはスキル追加の5項目であり、検証契約ではない。`diagram` は README のセッションの流れ図だけである。他は削除、同期、表示、設定、RETRO、レポート、タイトル、ADR 運用である。ジャンルを増やさず README にポインタを残す案は、節を削除しポインタも置かない依頼に合わない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | `bash test/tooling/test-readme-session-flow.sh` | exit 0。見出し7行に「## スキルを追加する」が無い |
| AC-002 | integration | `bash test/tooling/test-skill-add-adr.sh` | exit 0。決定に5項目があり、source が無く、README の当該位置に本文が無い |
| AC-003 | integration | `./scripts/verify.sh` | exit 0 |

- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし。`判断:` は `なし`。曖昧さは non-blocking の前提「現状維持」で閉じた。
  - 既存ジャンルに意味が乗らないので新規は1つ。slug は `skill-add`、表示名は「スキルの追加」、ADR は ADR-001。
  - `--source` は渡さない。経緯は足さない。分割しない。索引は手で編集しない。
  - 他の README 節、スキルの実行時、`link.sh`、`verify.sh` の検査規則は変えない。節の置き換えとポインタは置かない。
  - 5項目の文言は README にあった手順のまま決定に残す。

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル: `README.md`（「## スキルを追加する」を削除。置き換えもポインタも無し）。`docs/adr/skill-add.md` と `docs/adr/README.md`（`apply-adr.sh` が書いた。索引は手編集していない）。`test/tooling/test-readme-session-flow.sh` の見出し期待。`test/tooling/test-skill-add-adr.sh`（新規）。この SPEC。`scripts/link.sh`、`scripts/verify.sh`、`skills/` は変えていない。
- 検証コマンドと結果: `bash test/tooling/test-skill-add-adr.sh` は exit 0。`bash test/tooling/test-readme-session-flow.sh` は exit 0。`ICHY_SETUP_HOST=pi ./scripts/verify.sh` は exit 0（`verify: all checks passed`。`test-skill-add-adr: OK` と `test-readme-session-flow: OK` を含む）。ホストを上書きしない `./scripts/verify.sh` は、範囲外の `test/ichy-setup/test-ichy-models.sh` が `techlead_model=inherit` を欠くとして exit 1 になる。このプロセスは `CURSOR_AGENT` があるとホストを cursor と判定する。`ICHY_SETUP_HOST=pi` は GitHub Actions の `./scripts/verify.sh` と同じ pi 解決になる。当該テストと `skills/ichy-setup` は変更していない。
- 残課題: なし。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-04 | 001 | 初版 |
| 2026-12-04 | 001 | 受け入れ基準を確認し、status を implemented にした |
