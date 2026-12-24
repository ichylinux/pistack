---
title: "フェーズ1 ichy-durable最小構成"
number: 004
date: 2026-12-24
reviewer: "agent"
target: "003-REVIEW の R-001 / R-002 の解消確認と、002-SPEC.md の9節に列挙された実装差分"
scope: "bin/ichy-durable、002-SPEC.md、test/ichy-autonomous、verify.sh"
severity: { critical: 0, high: 0, medium: 2 }
status: open
supersedes: ["2026-12-24-フェーズ1-ichy-durable最小構成-003-REVIEW.md"]
---

# REVIEW: フェーズ1 ichy-durable最小構成

## 対象と範囲

- 対象: `003-REVIEW` の R-001 / R-002 の解消確認と、`002-SPEC.md` の9節の変更ファイル
- 範囲外: フェーズ2の内容。別セッションの変更（タイトル記号まわりの README、`shared/hosts.md`、`test/tooling/*` などの該当箇所）
- 参照した根拠: `001-ASK`、`002-SPEC`、`003-REVIEW` の対応ログ、偽 pi による再現、`./scripts/verify.sh`

## 要約

判定: 要修正。前回の R-001（PdM が exit 非0）と R-002（対話中の deadline 超過）は解消した。
ただし、ランナー自体が cleanup とコミットの間で落ちた場合は、起動し直すと未コミットのまま次へ進む。
また、待機中の TERM が遅れる競合があり、`verify.sh` が1回失敗した。どちらも前回の fix とは無関係である。

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium の3段だけ（low / info は書かない）。
指摘にするのは、入力や状態 → 誤った結果・クラッシュ・規約違反の具体的な失敗シナリオを示せるものだけ。
「こうした方が良い」だけのものは書かない。失敗シナリオは必須で、空にしない。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
再レビューの指摘は分類（回帰（fix 由来） / 新規（fix と無関係））を書き、回帰は状態 regression にする。初回は分類を書かない。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 分類: （再レビューのみ: 回帰（fix 由来） / 新規（fix と無関係））
- 前回: （再レビューのみ: 前回レポートで同じ欠陥の R-###。別の欠陥には書かない）
- 場所: path/to/file:123
- 問題:
- 失敗シナリオ: （入力や状態 → 誤った結果 / クラッシュ / 規約違反）
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

### R-001 [medium] ランナーが cleanup とコミットの間で止まると、起動し直しで未確認のまま完了扱いにして次のタスクへ進む
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: bin/ichy-durable:832（`on_signal` の bin/ichy-durable:511、SPEC の FR-008 の6行目と FR-011 も同じ）
- 問題: 起動し直したとき、行が `running` や `pending` でも、状態が `done`（セッションのファイルが無い）なら、試行の終了コードを確かめずに完了とする。試行の途中で止まった行かどうかを見ていない。
- 失敗シナリオ: タスク1の PdM が `cleanup --apply` を終え、コミットの前にマシンが再起動する（Ctrl-C や TERM でも同じ）。利用者が `ichy-durable` をもう一度実行すると、タスク1は `done` になり、タスク2が始まる。タスク1の未コミットの変更がタスク2の変更と混ざり、全体は exit 0 になる。
- 根拠: 行1を `running`、タスク1の ASK を削除した queue を偽 pi で再開した。`runner.log` は `start`、`done slug=t1`、`attempt slug=t2`、`end status=0` で、警告は出なかった。`on_signal` は行を `pending` に戻すだけで、状態を見ない。SPEC の6節の「未コミットの変更が残った作業ツリーで次のタスクを始めないため」と矛盾する。前回の R-001 の fix は、ランナーが生きていて pi の終了コードを受け取る経路だけを塞いでいる。
- 修正案: `reset_unfinished_tasks_for_restart` の前に、`running` の行の状態が `done` なら `stopped` にし、「完了のコミットを確認できない」と出して exit 1 にする。次の起動では、これまでどおり利用者の確認後として先へ進む。`on_signal` は、状態が `done` なら行を `running` のまま残す。SPEC の FR-008 / FR-011 / FR-024 も合わせる。
- 確認方法: `test/ichy-autonomous/test-durable.sh` に、行1が `running` で ASK が無い2タスク queue を再開するケースを足す（integration）。pi が起動せず、行1が `stopped`、exit 1。もう一度実行するとタスク2から完走すること。`test-durable-signal.sh` に、偽 pi がファイルを消して待っている間の TERM のケースも足す。
- 状態: open

### R-002 [medium] 待機の開始直後の TERM が、待機の区切りが終わるまで効かないことがある
- 観点: errors
- 分類: 新規（fix と無関係）
- 場所: bin/ichy-durable:416（`on_signal` は bin/ichy-durable:492、テストは test/ichy-autonomous/test-durable-signal.sh:137）
- 問題: `sleep "$chunk" &` と `wait` の開始直後に届いた TERM が、`sleep` の終了まで処理されないことがある。区切りは最大60秒である。
- 失敗シナリオ: 待機に入った直後に `kill -TERM` を送ると、終了とロックの解放が最大60秒遅れる（FR-024）。`test-durable-signal.sh` の「10秒未満」に反して `verify.sh` が exit 1 になる（AC-028 が不安定になる）。
- 根拠: 今回の `./scripts/verify.sh` で `SIGTERM during 30s wait took too long` が出て exit 1。単体の66回は成功した。`wait` の記録の直後に TERM を送る負荷テストでは600回中1回、`wait` 03:16:51、`end signal=143` 03:17:21 と30秒遅れた。原因は bash 4.4 の trap の遅延か、fork 直後の `sleep` が TERM を取りこぼす競合と推定する（どちらかは未特定）。
- 修正案: 区切りの上限を60秒から5秒以下にする。どちらの競合でも遅れが区切り1回分に収まる。
- 確認方法: `test-durable-signal.sh` の待機中 TERM のケースで、`wait` の記録の直後に TERM を送る試行を繰り返し、すべて10秒未満で exit 143 になること（integration）。`test-durable-wait.sh` の仮想時計のテストが通ること。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 部分的。前回の2件のケースは追加され、`test-durable.sh` と `test-durable-wait.sh` は通る
- 追加すべき自動テスト: R-001 と R-002 の「確認方法」（integration）
- 自動化できない残余と理由: 実際に5時間枠に当たったときの pi の stderr。枠を使い切らないと再現できない
- 手動で確認する場合の手順: 最初に枠に当たった夜の `.pistack/runs/<id>/runner.log` を見る
- 合格条件: `limit` と `wait` のあとに、同じタスクの `attempt` が続く

## 良い点

- 前回の R-001: 解消。状態が `done` でも pi が非0なら `stopped`・exit 1 になる。SPEC の FR-008・FR-010・6節とテストも一致している
- 前回の R-002: 解消。deadline を対話の起動前に計算し、疑似端末のテストで exit 6 と `pending` を確認している

## 未確認・前提

- `./scripts/verify.sh`（`ICHY_MODE_*`、`PI_*` などを外して実行）は、R-002 の1件だけで exit 1。ほかのテストは通った
- 実際の usage API、実際の pi での無人ループ、macOS と bash 3.2 の実機では動かしていない
- 前回の fix と無関係なファイルは、前回のレビュー結果を前提にし、全行は読み直していない

## 次のアクション

- R-001 と R-002 を直し、同じタイトルで再レビューする

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
