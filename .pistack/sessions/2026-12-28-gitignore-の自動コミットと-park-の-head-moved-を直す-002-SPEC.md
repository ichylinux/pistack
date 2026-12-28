---
title: "gitignore の自動コミットと park の head-moved を直す"
slug: "gitignore-の自動コミットと-park-の-head-moved-を直す"
number: 002
date: 2026-12-28
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: gitignore の自動コミットと park の head-moved を直す

## 1. 目的と背景

- 解決する問題: `.pistack/.gitignore` が無いリポジトリで `ichy-durable --on-question park` を最初に使うと、タスク開始時の baseline のあとに、ichy-mode の起動がそのファイルを自動コミットして HEAD が進む。park の `head-moved` 検査がこれで止まり、全体が `stopped` になる。
- なぜ今か: RETRO の申し送り H-001 の残した前提（未対応）。
- 参照した根拠: `bin/ichy-durable` の `park-worktree.sh baseline`（base_head の取得）、`skills/ichy-autonomous/scripts/park-worktree.sh` の `cmd_save`、`skills/ichy-mode/scripts/pistack-layout-lib.sh` の `pistack_ensure_gitignore`（手元は `pistack-layout.sh`、クラウドは `fetch-origin.sh` が呼ぶ）。判断は 001-ASK の Q-001。

## 2. ユーザーとユースケース

- 主な利用者: 夜間実行（`ichy-durable --on-question park`）を使う人。
- 代表的なユースケース:
  1. `.pistack/.gitignore` の無いリポジトリで queue を起動し、1件目が質問で止まる。変更が退避され、次のタスクへ進む。

## 3. スコープ

### やること

- `park-worktree.sh save` の HEAD の検査で、起動時の自動コミット1つ分の前進を許す。
- テストと、park の停止条件を書いた文書の更新。

### やらないこと

- 自動コミットの作り方、`bin/ichy-durable` の base_head の取り方の変更。
- タスクのコミットや、マージコミット（`fetch-origin.sh` が分岐を取り込んだ場合）を許すこと。
- 自動コミットに失敗して未追跡のまま残った `.gitignore` の扱いの変更。

## 4. 要件

### 機能要件

- [x] FR-001: HEAD が「自動コミット」で、その親が base_head なら、`save` は `head-moved` にせず退避する。
- [x] FR-002: 「自動コミット」の親が origin の既定ブランチに含まれる場合も退避する（クラウドの fast-forward のあとの自動コミット）。
- [x] FR-003: 「自動コミット」は、親が1つで、差分が `<cwd>/.pistack/.gitignore` の追加1件だけで、内容が `tmp/` の1行のコミットとする。件名は見ない（commit-msg hook が書き換えうる）。
- [x] FR-004: それ以外の HEAD の移動は、これまでどおり `head-moved` で何も変えない。

### 非機能要件

- [x] NFR-001: 既存の退避・復元の契約（終了コード、stdout の形）を変えない。

## 5. 受け入れ基準

- [x] AC-001: `.pistack/.gitignore` の無いリポジトリで、偽 pi が実物の `pistack-layout.sh` を実行してから質問で止まると、`ichy-durable --on-question park` はその行を `parked` にして次のタスクへ進み、再起動で変更が戻って完了する。
- [x] AC-002: baseline のあとに自動コミットだけがある場合、`save` は exit 0 で退避する。`<cwd>` が下位ディレクトリでも同じである。
- [x] AC-003: baseline のあとに origin への fast-forward と自動コミットがある場合、`save` は exit 0 で退避する。
- [x] AC-004: 次の場合、`save` は `blocked=head-moved` で何も変えない: 自動コミットの上か下に別のコミットがある、`.gitignore` と別のファイルを1コミットにした、内容が違う、既存の `.gitignore` の変更。

## 6. 設計方針

- 変更するファイル / モジュール: `park-worktree.sh`（判定関数を足し、`cmd_save` の検査に使う）、`shared/hosts.md`、`README.md`、`test/ichy-autonomous/`。
- 既存パターンとの整合: 既存の `upstream_contains_head` を、対象のコミットを引数に取る形にする。
- データ・API・権限: 変更なし。
- 代替案と却下理由: durable が baseline の前に `.gitignore` を作る案は、作成処理の呼び出し元が増え、commit を runner が行うことになる。baseline を取り直す案は、子プロセスの中で起きるコミットを runner が知れない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | test-durable-park.sh | exit 8、再起動で exit 0 |
| AC-002 | unit | test-park-worktree.sh | 退避する |
| AC-003 | unit | test-park-worktree.sh | 退避する |
| AC-004 | unit | test-park-worktree.sh | head-moved |

- 自動化できない残余と理由: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `skills/ichy-autonomous/scripts/park-worktree.sh`、`test/ichy-autonomous/test-park-worktree.sh`、`test/ichy-autonomous/test-durable-park.sh`、`shared/hosts.md`、`README.md`、`README.en.md`
- 検証コマンドと結果: `./scripts/verify.sh` に `test-park-worktree.sh` `test-durable-park.sh` `test-durable.sh` `test-skill-doc.sh`（以上 ichy-autonomous）`test-pistack-layout.sh` `test-numbered-choices.sh` `test-session-cleanup.sh`（以上 ichy-mode）を指定した。`test-park-worktree` `test-durable-park` `test-durable` `test-skill-doc` `test-numbered-choices` `test-session-cleanup` と軽い検査は pass。`test-pistack-layout` は、この環境に sqlite3 が無く途中で止まるため未確認。修正前の `park-worktree.sh` では、追加した単体テストが `head-moved` で失敗することを確かめた。
- 残課題: なし

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-28 | 002 | 初版 |
