---
title: "ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す"
number: 004
date: 2026-12-27
reviewer: "agent"
target: "コミット 25e0a33（bin/ichy-durable の wait_current_pi）。あわせて 5b29837 から 4d5dd87 までの bin/ichy-durable、test/ichy-autonomous/test-durable-signal.sh、002-SPEC"
scope: "全件（再レビュー）。前回 003-REVIEW の R-001 の解消の確認を含む。bash 5.2.21、5.3.20、3.2.57 で実行して確認"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
written: yes
supersedes: ["2026-12-27-ichy-durable-の-exec-{fd}-を-bash-3.2-で動く書-003-REVIEW.md"]
---

# REVIEW: ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す

## 対象と範囲

- 対象: コミット 25e0a33 の `wait_current_pi`、5b29837 から 4d5dd87 までの `bin/ichy-durable` と `test/ichy-autonomous/test-durable-signal.sh`、002-SPEC、001-ASK の Q-001
- 範囲外: main から入る README、docs、ほかのテストの変更。別のタスクメモの作業（park が終わらない、CI の verify が終わらない、test-no-printf-grep-pipe.sh）
- 参照した根拠: 前回レポート、bash 5.2.21（手元）、`bash:3.2.57` と `bash:5.3`（5.3.20）のコンテナでの実行、作業ブランチに main（86eab2e）を合わせた複製での実行、CI のジョブログ

## 要約

判定: OK。前回の R-001 は解消した。指摘は無く、修正による回帰も見つからなかった。
ただし、ASK が終わりの条件とした「CI の `verify-bash32` が成功する」は、まだ満たせない見込みである。`test-no-printf-grep-pipe.sh` の失敗は main の 7d737b1 で消えたが、次に `test-hook-title-ancestor.sh` が失敗する（今回の変更とは無関係）。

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

指摘事項: なし

### 前回の指摘の確認

| 前回の ID | 結果 | 確かめたこと |
| --- | --- | --- |
| R-001 [high] | 解消 | 修正前（5fa70da）は `test-durable-signal.sh` と `test-durable-summary.sh` が bash 5.2.21 と 5.3.20 で失敗し、修正後はどちらも成功する |


## テスト / UAT

- 既存の自動テスト: 網羅。R-001 は `test-durable-signal.sh` の 1 と 1a、`test-durable-summary.sh` の TERM が検出する。修正前のコードで失敗することも確かめた。
- 実行結果（bash 5.2.21）:
  - 作業ブランチの複製: signal と summary が成功。
  - main（86eab2e）を合わせた複製: summary、park、progress が成功。signal は1回目に 2b で失敗し（下の「未確認・前提」の1つ目）、`./scripts/verify.sh test/ichy-autonomous` では失敗しなかった。`verify.sh` で失敗したのは `test-claude-usage.sh`（この環境では usage API が HTTP 401 を返す）だけである。
  - signal を5本、summary、park、progress を1本ずつ同時に動かすことを4回繰り返し、32 本すべて成功。park は毎回終わった。
- 実行結果（bash 3.2.57、main を合わせた複製）: 全 115 件のうち 112 件が成功。signal、summary、park、progress、`test-no-printf-grep-pipe.sh` を含む。
- 実行結果（bash 5.3.20 のコンテナ）: signal と summary が成功。
- 端末での実行（前回の対応で未確認だったもの）: 疑似端末で動かし、pi の実行中の無作為な時点で Ctrl-C と TERM を 20 回ずつ送った。40 回とも exit 130 / 143、pi の起動は1回、行は `pending`、ロックは残らなかった。修正前は4回のうち3回で止まらず、2回目の試行を始めた。
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: 前回の R-001 の「確認方法」。bash 5.2 と 3.2.57 の両方で満たした

## 良い点

- 信号の保留は `read` の間だけで、直後の `release_signals` が必ず処理する。main の呼び出し元は `wait_current_pi` の直前に保留を解いており、入れ子にならない（bin/ichy-durable:1838、1853、1854）。
- 待ちの間隔とプロセスの数は変わらない。bash 3.2 の経路も変わらない。

## 未確認・前提

- bash 5.2 では、まれに信号の処理が失敗する。上限待ちの `test-durable-signal.sh` 2b が、main を合わせた複製で1回 exit 2 になった。繰り返して再現した1回では、`trap: line 2: unexpected EOF while looking for matching `)'` が出て、行が `running` のまま exit 2 で終わった。
  - 頻度: 2b の試行は、数えた分だけで約 6,000 回あり、失敗は上の2回だけである。1回目の失敗の stderr は残しておらず、同じ原因かは推定である。
  - 原因の見立て: bash 5.2 が `$(...)` を解釈している瞬間に信号が届くと、trap の文字列の解釈が壊れる。`$(date +%s)` を回すだけの最小スクリプトでも、TERM 2,500 回のうち 16 回で同じエラーが出た。`$(...)` を使わない版は 2,500 回で 0 回、bash 5.3.20 と 3.2.57 はそれぞれ 3,600 回で 0 回だった。
  - 指摘にしない理由: bash 5.2 側の不具合で、今回の差分が作ったものではない。起きる場所も `wait_current_pi` の外の、変えていない処理である。`$(...)` を使うすべての箇所で起こりうるので、直すかどうかは別の作業として決める。CI の ubuntu-26.04 の bash の版は確かめていない。
- CI の結果は確かめていない。main（86eab2e）と作業ブランチ（4d5dd87）の verify と verify-bash32 は、確認した時点で queued だった。
- `verify-bash32` は、次に `test/tooling/test-hook-title-ancestor.sh` の「実物の ps」の検査で失敗する見込みである。
  - 手元の bash 3.2.57 のコンテナで、`real ps: ancestor terminal not found` により失敗した。
  - 過去の CI の verify-bash32 でも、同じ理由で3回失敗している（ジョブ 160509027804、160512514845、160527736328）。その後の実行は先に park と progress で止まり、ここまで届いていなかった。
  - 見立て: コンテナの busybox の `ps` は端末を `pts/0` ではなく `136,0` と出すため、祖先の端末を見つけられない。bash 5.2 の手元では成功する。この失敗のタスクメモは見当たらない。
- bash 3.2.57 で失敗した残り2件は `test-pistack-layout.sh` と `test-resource-lock.sh` である。このコンテナに sqlite3 が無いためと見られる。CI のコンテナは sqlite を入れるので、過去の CI では成功している。
- bash 5.3.20 のコンテナでは park と progress が失敗した。日本語のタイトルの slug が `untitled` になるためで、信号の処理とは関係しない。変更前の CI（ubuntu-26.04、ジョブ 160680422164）では progress が成功しており、このコンテナに固有と見られるが、原因は特定していない。
- コンテナは `scripts/verify-bash32.sh` と違い、git、python3、node、setsid は手元のものをマウントしている。
- main はレビュー中に 482fbfa まで進んだ。競合が無いことは確かめたが、その内容を合わせたテストは実行していない。
- bash 4.x と macOS の実機では実行していない。

## 次のアクション

- PR を作り、CI の verify と verify-bash32 の結果を見る。
- `verify-bash32` を成功させるには、`test-hook-title-ancestor.sh` の失敗を別の作業で直す。
- 「test-no-printf-grep-pipe.sh の失敗を直す」のタスクメモは、7d737b1 で済んだ可能性が高い。「test-durable-park.sh がまれに終わらない原因を直す」と「CI の verify ジョブが終わらない原因を直す」は、CI の結果を見てから閉じるかを決める。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
