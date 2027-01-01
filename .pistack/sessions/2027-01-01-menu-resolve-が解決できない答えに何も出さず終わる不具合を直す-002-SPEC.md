---
title: "menu resolve が解決できない答えに何も出さず終わる不具合を直す"
slug: "menu-resolve-が解決できない答えに何も出さず終わる不具合を直す"
number: 002
date: 2027-01-01
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: menu resolve が解決できない答えに何も出さず終わる不具合を直す

## 1. 目的と背景

- 解決する問題: `menu resolve` と `menu resolve-value` が解決できない答えを受けると、何も出さず exit 1 になる。冒頭コメントは `multiple` / `reprompt` を出すとしている。
- なぜ今か: 振り返りの申し送り。範囲はユーザが確認した（ASK Q-001）。
- 参照した根拠: 同じ slug の 001-ASK、`skills/ichy-setup/scripts/ichy-models.sh` の `menu_parse_single_number`、`cmd_menu_resolve`、`cmd_menu_resolve_value`。原因は `n="$(menu_parse_single_number ...)"` が出力を取り込み、`set -e` で終わること。

## 2. ユーザーとユースケース

- 主な利用者: ichy-setup を実行するエージェント。
- 代表的なユースケース:
  1. 番号の答えを解決できないとき、stdout の `multiple` / `reprompt` を見て聞き直す。

## 3. スコープ

### やること

- 2つのコマンドが `multiple` / `reprompt` を stdout に出して exit 1 で終わるようにする。
- stdout と終了コードを確かめるテストを足す。

### やらないこと

- `menu resolve-list` の振る舞いの変更。
- 番号の解釈規則、終了コード、ドキュメントの変更。

## 4. 要件

### 機能要件

- [x] FR-001: 複数番号の答えに `multiple` を出して exit 1 で終わる。
- [x] FR-002: それ以外の解決できない答えに `reprompt` を出して exit 1 で終わる。

### 非機能要件

- [x] NFR-001: 解決できる答えの出力と、`menu resolve-list` の振る舞いを変えない。

## 5. 受け入れ基準

- [x] AC-001: `menu resolve` と `menu resolve-value` に `1,2` を渡すと、stdout は `multiple`、終了コードは 1。
- [x] AC-002: 同じく `abc` を渡すと、stdout は `reprompt`、終了コードは 1。
- [x] AC-003: 同じく範囲外の番号を渡すと、stdout は `reprompt`、終了コードは 1。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-setup/scripts/ichy-models.sh`、`test/ichy-setup/test-setup-menu.sh`。
- 既存パターンとの整合: 呼び出し側の2か所で、失敗時に取り込んだ出力を stdout に出して exit 1 にする。
- データ・API・権限: 変更なし。
- 代替案と却下理由: `menu_parse_single_number` を変数渡しに変える案は、変更が大きくなる。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | `1,2` | `multiple` / 1 |
| AC-002 | integration | `abc` | `reprompt` / 1 |
| AC-003 | integration | `0`、`99` | `reprompt` / 1 |

- 自動化できない残余と理由: なし
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- [ ] Q-001 [non-blocking] 非常に大きい番号（例: `18446744073709551617`）は桁あふれで範囲内の番号として解決される（置いた前提: 現状維持。今回の不具合とは別）

## 9. 実装メモ

- 変更ファイル: `skills/ichy-setup/scripts/ichy-models.sh`、`test/ichy-setup/test-setup-menu.sh`
- 検証コマンドと結果: 非 root（`ubuntu`、リポジトリの一時コピー）で実行。
  - `./scripts/verify.sh test/ichy-setup`: pass（9 / 123）。
  - `ichy-models.sh` を参照するほかのテスト（`grep -l` で選んだ16件）: 15件 pass、`test/ichy-mode/test-run-record.sh` は sqlite3 が無いため fail（未確認）。
  - 修正前のスクリプトでは、追加したテストが `menu resolve '1,2' stdout` で fail する。
- 残課題: Q-001（桁あふれ。現状維持）

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2027-01-01 | 002 | 初版 |
| 2027-01-01 | 002 | 実装して implemented |
