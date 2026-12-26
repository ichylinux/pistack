---
title: "SQLite ロックの WAL とロック待ちの設定を確認する"
slug: "sqlite-ロックの-wal-とロック待ちの設定を確認する"
number: 001
date: 2026-12-26
interviewer: "agent"
status: in-progress
---

# ASK: SQLite ロックの WAL とロック待ちの設定を確認する

## 目的

- 明らかにしたいこと: SQLite によるロックの実装で、`PRAGMA journal_mode = WAL;` と `PRAGMA busy_timeout = 5000;` のような WAL とロック待ちの設定がどうなっているか
- 回答の使い道: 判断メモ（変更が要ると分かれば SPEC / 実装）

## 前提

- 既知の事実（2026-12-26 のメモ時点。実装前の SPEC の記述で、実装は未確認）:
  - SQLite のロックは別セッションで対応中（「フェーズ1 SQLite でロックと実績を管理する: テストリソースのロック」）。DB は `.pistack/db/locks.db`、コマンドは `skills/ichy-mode/scripts/resource-lock.sh` の予定
  - WAL: SPEC は採用しない方針。却下理由は「短いトランザクションだけなので利点が無く、付随ファイルが増える」
  - ロック待ち: SPEC は `sqlite3` CLI の `.timeout` を使う方針。`acquire` は 200ms、`heartbeat` と `release` は 5000ms
  - `acquire` は `locked` / `busy` で失敗したら待ちに入り、試行を繰り返す。上限は既定 300 秒（`ICHY_TEST_LOCK_TIMEOUT`）
  - フェーズ2（実績の蓄積と統計）も `.pistack/db/` に DB を置く想定
- 参照した根拠: フェーズ1の 002-SPEC.md（「設計」と「代替案と却下理由」。完了後の cleanup で消える）

## 質問と回答

<!--
1問1ブロック。ID は Q-001 から連番。回答はユーザの言葉を意味を変えずに書き、
推測で補わない。確度は 確定 / 暫定 / 未回答 のいずれか。
1問答えるごとに追記する（まとめて後で書かない）。

### Q-001 <質問>
- なぜ聞くか:
- 選択肢: （あれば。無ければ「なし」）
- 回答:
- 確度: 未回答
- 反映先: （SPEC / 実装 / 判断メモ / なし）
- 備考:
-->

### Q-001

- なぜ聞くか:
- 選択肢:
- 回答:
- 確度: 未回答
- 反映先:
- 備考:

## わかったこと

-

## 未解決・追加で聞きたいこと

- 実装後の `journal_mode` は何か（SPEC どおり WAL を使っていないか）。その方針のままでよいか
- 実装後のロック待ちは、すべての `sqlite3` 呼び出しに設定されているか。値（200ms / 5000ms）は妥当か
- フェーズ2の統計用 DB では、WAL とロック待ちをどうするか

## 次のアクション

- フェーズ1の実装が完了してから確認する。再開は `/ichy-mode` のタスクメモの一覧から、またはタイトル「SQLite ロックの WAL とロック待ちの設定を確認する」で依頼する
- 最初に `resource-lock.sh` の `sqlite3` 呼び出しと、`sqlite3 .pistack/db/locks.db 'PRAGMA journal_mode;'` の結果を見る（`busy_timeout` は接続ごとの設定なので、DB ファイルからは分からない。コードで確認する）
