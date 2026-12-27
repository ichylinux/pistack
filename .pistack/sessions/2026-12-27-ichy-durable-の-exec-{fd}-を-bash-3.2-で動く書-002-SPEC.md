---
title: "ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す"
slug: "ichy-durable-の-exec-{fd}-を-bash-3.2-で動く書"
number: 002
date: 2026-12-27
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す

## 1. 目的と背景

- 解決する問題: `wait_current_pi` が bash 4 以降の書き方を使うため、bash 3.2（macOS 既定）で `ichy-durable` が pi の起動直後に止まる。
- なぜ今か: CI の `verify-bash32` が `test-durable-park.sh` と `test-durable-progress.sh` で失敗し続けている。
- 参照した根拠: 元の ASK（同じ slug の 001-ASK、Q-001 で `read -t` の小数も含めて確定）、変更前の `bin/ichy-durable:811,815,817`、`scripts/verify-bash32.sh`

## 2. ユーザーとユースケース

- 主な利用者: macOS 既定の bash で `ichy-durable` を使う人と、CI
- 代表的なユースケース:
  1. bash 3.2 で `ichy-durable` を実行し、pi が終わるまで進捗を見ながら待つ。途中で Ctrl-C で止める。

## 3. スコープ

### やること

- `wait_current_pi` の fd の割り当てと待ち方を、bash 3.2 でも動くようにする。
- 同じ待ちのループから呼ばれ、同じテストを失敗させる `stage_find_title_file` の `printf '%(%s)T'`（bash 4.2 以降）を、bash 3.2 でも動くようにする。

### やらないこと

- `test-durable-park.sh` がまれに終わらない件と、CI の `verify` ジョブが終わらない件（別のタスクメモ）。
- 待ち以外の処理の変更。

## 4. 要件

### 機能要件

- [x] FR-001: bash 3.2 で、pi が終わるまで `wait_current_pi` がシェルのエラーを出さずに待ち、終了コードを返す。
- [x] FR-002: 待っている間の子は INT を受けず、Ctrl-C は `ichy-durable` の trap が処理する。
- [x] FR-003: 待ちに `sleep` コマンドを使わない。
- [x] FR-004: bash 3.2 でも、期限の過ぎたタイトル状態を無視する判定が働く。

### 非機能要件

- [x] NFR-001: bash 4 以降では、これまでと同じ組み込みの `read -t` で、同じ間隔（0.1 秒、端末では 0.5 秒）で待つ。プロセスを増やさない。
- [x] NFR-002: 固定する fd は、使用中の 9 と重ならない。

## 5. 受け入れ基準

- [x] AC-001: bash 3.2.57 で `test-durable-park.sh` が成功する。
- [x] AC-002: bash 3.2.57 で `test-durable-progress.sh` が成功する（stderr にシェルのエラーが無いことの確認を含む）。
- [x] AC-003: bash 3.2.57 で、pi の実行中にプロセスグループへ INT を送ると exit 130 で終わり、待ちの子の `KeyboardInterrupt` が stderr に出ず、ロックが消え、行が `pending` に戻る。
- [x] AC-004: 新しい bash で `test-durable-progress.sh` が成功する。

## 6. 設計方針

- 変更するファイル / モジュール: `bin/ichy-durable`（`wait_current_pi`、`stage_find_title_file`）、`test/ichy-autonomous/test-durable-signal.sh`
- 既存パターンとの整合: bash 3.2 での待ちは `wait_pi_exit` と同じ python3 を使う。INT を無視したサブシェルの中で動かす。
- 設計: bash 4 以降は fd 8 を固定で開き、`read -r -t <小数> -u 8` で待つ。bash 3.2 は小数の `-t` を受け付けない（`invalid timeout specification`、実機で確認）ので、python3 で待つ。時刻は `printf '%(%s)T'` が失敗したときだけ `date +%s` で取る。
- データ・API・権限: 変更なし
- 代替案と却下理由:
  - bash 3.2 で `read -t 1` を使う: 待ちが最長 1 秒になり、工程の変化を取りこぼす。
  - すべての bash で python3 を使う: 新しい bash で 0.1 秒ごとにプロセスが増える。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | bash 3.2.57 で既存の `test-durable-park.sh` | OK |
| AC-002 | integration | bash 3.2.57 で既存の `test-durable-progress.sh` | OK |
| AC-003 | integration | `test-durable-signal.sh` の 1a（追加） | exit 130、Traceback なし、ロックなし、`pending` |
| AC-004 | integration | 新しい bash で既存の `test-durable-progress.sh` | OK |

- 自動化できない残余と理由: なし
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `bin/ichy-durable`、`test/ichy-autonomous/test-durable-signal.sh`
- 検証の環境: `scripts/verify-bash32.sh` と同じイメージ `bash:3.2.57`。`apk` の配布元に接続できないため `verify-bash32.sh` そのものは動かせず、git、node、python3、setsid は手元のもの（glibc 版）をマウントした。
- 検証コマンドと結果（bash 3.2.57）:
  - 変更前: park と progress が `line 811: exec: {wait_fd}: not found` で失敗（再現）。
  - 変更後: `./scripts/verify.sh test/ichy-autonomous` は 10 件すべて成功。signal、park、progress はさらに 3 回続けて成功。
  - 待ちの子から INT の無視を外すと、`test-durable-signal.sh` の 1a が失敗する（テストが効いていることの確認）。
- 検証コマンドと結果（bash 5.2.21、関連テストを個別に実行）:
  - 成功: progress、wait、durable、park-worktree、run-queue、skill-doc、docs-pistack、hosts-doc、link。
  - 失敗（変更前のコードでも同じ失敗）: `test-durable-signal.sh` と `test-durable-summary.sh` は TERM のあと ``wait: `': not a pid`` で exit 1。`test-durable-park.sh` は 250 秒で終わらない。`test-claude-usage.sh` は HTTP 401、`test-pistack-layout.sh` は sqlite3 が無いため。
  - 追加した 1a だけを抜き出して実行すると、bash 5.2 では変更前のコードでも変更後でも失敗する（INT で止まらない）。
- 未確認: bash 3.2 での全件（115 件中 10 件だけ実行）。CI の `verify-bash32` で確かめる。
- 上の bash 5.2 の失敗のうち signal、summary、park の原因: `read -t` の実行中に `on_signal` が動くと、`read` の期限切れが trap の残りを捨て、待ちの後の処理へ戻る。python3 で待つ bash 3.2 では起きない。`read` の間だけ `HOLD_SIGNALS` で信号を記録だけにし、`read` を抜けてから処理するように直した。直した後は、bash 5.2.21 と 3.2.57 の両方で signal、summary、park、progress が成功した。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-27 | 002 | 初版。実装と検証の結果を追記 |
| 2026-12-27 | 002 | レビューの指摘に対応し、bash 5.2 の失敗の原因と修正を実装メモに追記 |
