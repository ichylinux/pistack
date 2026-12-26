---
title: "ichy-durable の停止手段"
slug: "ichy-durable-の停止手段"
number: 002
date: 2026-12-26
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ichy-durable の停止手段

## 1. 目的と背景

- 解決する問題: `ichy-durable` を止める手順と、止めたときの状態が README に書かれていない。
- なぜ今か: `ichy-durable` の停止手段をどうするか（専用の手段を作らず README に書くだけ）を ASK 001 で決めた。
- 参照した根拠: ASK 001（Q-001〜Q-003）、`bin/ichy-durable` の `on_signal`、`README.md` と `README.en.md` の「ichy-durable の運用オプション」の節、`test/tooling/test-readme-en.sh`

## 2. ユーザーとユースケース

- 主な利用者: 端末で `ichy-durable` を動かす利用者
- 代表的なユースケース:
  1. 実行中の端末で `Ctrl-C` を押して止め、次回の起動で同じタスクから再開する。
  2. 別の端末から `kill <pid>` で止め、次回の起動で同じタスクから再開する。

## 3. スコープ

### やること

- `README.md` と `README.en.md` の `ichy-durable` の節に、止め方（端末での `Ctrl-C`、別端末からの `kill <pid>`、終了コード 130 / 143）と、止めたときの状態（実行中のタスクは `pending` に戻り、次回の起動で同じタスクから再開する）を書く。

### やらないこと

- 専用の停止コマンドや停止ファイルの追加
- `bin/ichy-durable` の挙動の変更
- 専用のテストの追加

## 4. 要件

### 機能要件

- [x] FR-001: `README.md` に、端末での `Ctrl-C`（SIGINT、exit 130）と別端末からの `kill <pid>`（SIGTERM、exit 143）で止められること、実行中の `pi` と attempt の子孫プロセスを止めて掃除することを書く。
- [x] FR-002: `README.md` に、止めたとき実行中のタスクの行が `pending` に戻り、次回の起動で同じタスクから再開することを書く（セッションファイルが消えているときは除く）。
- [x] FR-003: `README.en.md` に FR-001 と FR-002 と同じ内容を英語で書く。

### 非機能要件

- [x] NFR-001: `README.md` と `README.en.md` の対の構成を崩さず、既存の `test/tooling/test-readme-en.sh` が通る。
- [x] NFR-002: 既存の規約（箇条書きの書き方など）に合わせる。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `README.md` の `ichy-durable` の節に、`Ctrl-C`、`kill <pid>`、exit 130、exit 143、`pending` に戻ること、次回の起動で同じタスクから再開することが書かれている。
- [x] AC-002: `README.en.md` の `ichy-durable` の節に、同じ内容が英語で書かれている。
- [x] AC-003: `bash test/tooling/test-readme-en.sh` が成功する。

## 6. 設計方針

- 変更するファイル / モジュール: `README.md`、`README.en.md`
- 既存パターンとの整合: `ichy-durable` の運用オプションの箇条書きに1項目として加える。
- データ・API・権限: 変更なし
- 代替案と却下理由:
  - 専用の停止コマンドや停止ファイルを作る: ASK 001 の Q-001 で不要と決まった。
  - 対話中の停止などまで書く: ASK 001 の Q-002 で範囲外と決まった。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit | `README.md` の記述を確認する | 停止手順と復帰状態が書かれている |
| AC-002 | unit | `README.en.md` の記述を確認する | 同じ内容が英語で書かれている |
| AC-003 | integration | `bash test/tooling/test-readme-en.sh` | 成功 |

- 自動化できない残余と理由: なし（内容の確認は目視とし、専用のテストは ASK 001 の Q-003 で足さないと決めた）
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `README.md`、`README.en.md`
- 検証コマンドと結果: `./scripts/verify.sh test/tooling/test-readme-en.sh` — 成功（selected tests passed）
- 残課題: なし

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-26 | 002 | 初版 |
| 2026-12-26 | 002 | 実装完了（README.md と README.en.md に停止手順を追記） |
