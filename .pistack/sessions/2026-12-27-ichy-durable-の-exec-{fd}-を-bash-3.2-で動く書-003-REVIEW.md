---
title: "ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す"
number: 003
date: 2026-12-27
reviewer: "agent"
target: "コミット 09bf411（bin/ichy-durable、test/ichy-autonomous/test-durable-signal.sh）と 002-SPEC"
scope: "全件。比較の基準は 5b29837。bash 3.2.57 と bash 5.2.21 で実行して確認"
severity: { critical: 0, high: 1, medium: 0 }
status: superseded
written: yes
supersedes: []
fix_model: "-"
---

# REVIEW: ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す

## 対象と範囲

- 対象: コミット 09bf411 の `bin/ichy-durable`（`wait_current_pi`、`stage_find_title_file`）、`test/ichy-autonomous/test-durable-signal.sh` の 1a、002-SPEC、001-ASK の Q-001
- 範囲外: 別のタスクメモ「test-durable-park.sh がまれに終わらない原因を直す」「CI の verify ジョブが終わらない原因を直す」「test-no-printf-grep-pipe.sh の失敗を直す」の作業
- 参照した根拠: `bash:3.2.57` のコンテナと bash 5.2.21 での実行、変更前（5b29837）の複製での同じ実行、CI のジョブログ 160680422164（verify）と 160919034382（verify-bash32）

## 要約

判定: 要修正。bash 3.2 の受け入れ基準（AC-001〜003）と AC-004 は満たし、今回の差分による回帰は見つからなかった。
ただし bash 5.2 では、pi の実行中の Ctrl-C / TERM で止まらず、次の試行を始める（FR-002 を満たさない）。変更前からある不具合で、CI の ubuntu でも同じ失敗が出ている。
原因は `read -t` の期限切れが実行中の trap を打ち切ることだと特定した。2行の試験修正で signal、summary、park がすべて成功した。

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

### R-001 [high] bash 5.2 では、pi の実行中の Ctrl-C / TERM が途中で打ち切られ、終了せずに次の試行を始める
- 観点: correctness
- 場所: bin/ichy-durable:821（`read -r -t "$interval" -u 8`）、bin/ichy-durable:856（`on_signal`）
- 問題: `on_signal` が `read -t` の実行中に組み込みの中から呼ばれる。その処理が `read` の残り時間（最長 0.1 秒、端末では 0.5 秒）より長いと、`read` の期限切れが trap の処理を途中で捨て、`read` の次の行へ戻る。`exit` まで進まない。今回の差分が作った欠陥ではない（変更前の `read -t` にも同じ欠陥があり、導入は 69b7074）。ただし、この SPEC の FR-002 は bash の版を限定せずに満たしたと記録しており、ASK の Q-001 は待ち方全体を範囲に含めている。
- 失敗シナリオ: bash 5.2 で `ichy-durable` を実行し、pi の実行中に Ctrl-C を押す（または TERM を送る）。`on_signal` は INT と TERM を無視に変え、pi を止めて `CURRENT_PI_PID` を空にしたあと、`cleanup_attempt_processes` の途中で打ち切られる。`wait_current_pi` は空の pid を `wait` して ``wait: `': not a pid`` を出し、main は pi が終わったと見なして 2 回目の試行（`01-2.out`）を始める。INT と TERM は無視のままなので、もう一度 Ctrl-C を押しても止まらない。止めたはずの実行がモデルを使い続け、終了コードも 130 / 143 にならない。
- 根拠:
  - 変更前と変更後の両方で、bash 5.2.21 の `test-durable-signal.sh` と `test-durable-summary.sh` が同じ理由で exit 1、`test-durable-park.sh` が 280 秒で終わらない。1a だけを抜き出しても、両方で「the runner did not stop on INT」になる。
  - 手元の環境だけの問題ではない。変更前の main の CI（ubuntu-26.04、ジョブ 160680422164）でも、`test-durable-summary.sh` と `test-durable-signal.sh` が ``line 820: wait: `': not a pid or valid job spec`` で失敗し、ジョブは約 6 時間後に取り消された。
  - 最小の再現: trap の中で 0.4 秒かかるコマンド置換を実行するスクリプトに TERM を送ると、`read -t 0.1` で待つ版は 3 回とも trap の最後まで進まずループの後へ戻り、python3 で待つ版は 3 回とも exit 143 になる。bash 3.2 で起きないのは、`read -t` を使わないためである。
  - 複製で下の修正案を当てると、bash 5.2 で signal（1a を含む）、summary、park、progress がすべて成功した。bash 3.2.57 でも signal、park、progress が成功した。
- 修正案: bash 4 以降の `read` の間だけ、既にある `HOLD_SIGNALS` で信号を記録だけにし、`read` を抜けてから処理する。`read -r -t "$interval" -u 8 _ || true` の直前に `HOLD_SIGNALS=1`、直後に `release_signals` を置く。プロセスは増えず、待ちの間隔も変わらない（NFR-001 を保つ）。理由（`read -t` の期限切れが実行中の trap を打ち切る）を短いコメントで残す。SPEC の実装メモの「原因は特定していない」も直す。
- 確認方法: bash 5.2 と bash 3.2.57 の両方で `test-durable-signal.sh`、`test-durable-summary.sh`、`test-durable-park.sh`、`test-durable-progress.sh` が成功する。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 網羅。R-001 は、既存の `test-durable-signal.sh` の 1 と `test-durable-summary.sh` の TERM、追加された 1a が検出する。
- 受け入れ基準の確認:
  - AC-001 / AC-002: 成功。変更前は `line 811: exec: {wait_fd}: not found` で失敗することも再現した。
  - AC-003: 成功。待ちの子から `trap '' INT` を外すと `KeyboardInterrupt` が出て 1a が失敗するので、1a は INT の無視を検査できている。
  - AC-004: bash 5.2.21 で成功。
  - bash 3.2.57 で `test/ichy-autonomous` の 10 件がすべて成功。
- 1a を足すことの CI への影響: verify ジョブの結果は変わらない。同じファイルの 1（TERM）が 1a より前で既に失敗している。R-001 を直すと 1 も 1a も成功する。1a を外す必要は無い。
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: R-001 の「確認方法」

## 良い点

- fd 8 は `bin/` と `skills/` のほかの場所で使われておらず、端末用の fd 9 とも重ならない（NFR-002）。
- `printf '%(...)T'` は `bin/`、`scripts/`、`skills/`、`test/` で `stage_find_title_file` の 1 か所だけで、置き換えの漏れは無い。bash 3.2.57 では exit 1 になり、`date` に切り替わる（FR-004）。`exec {fd}` と小数の `read -t` も、bash 3.2 で通る経路には残っていない。

## 未確認・前提

- このコミットの CI（verify、verify-bash32）は queued のままで、結果を確認できていない。終わらない verify ジョブがランナーを占めているためと見られる。
- ASK の「CI の verify-bash32 が成功する」は、この変更だけでは満たせない見込みである。`test/tooling/test-no-printf-grep-pipe.sh` が `test/ichy-mode/test-fetch-origin-claims.sh:450` を理由に、bash 3.2 でも 5.2 でも失敗する。別のタスクメモがある既存の失敗で、これまでの CI は先に park と progress で止まり、ここまで届いていなかった。
- bash 3.2.57 で `test/ichy-autonomous` 以外の 105 件を実行し、101 件が成功した。残り 4 件は、上の 1 件と、`test-pistack-layout.sh`（コンテナに sqlite3 が無い）、`test-resource-lock.sh`（出力が無く、理由は未確認）、`test-hook-title-ancestor.sh`（`real ps: ancestor terminal not found`、理由は未確認）である。コンテナは `scripts/verify-bash32.sh` と違い、`apk` のパッケージではなく手元の git、python3、node、setsid をマウントしている。
- bash 4.x と macOS の実機では実行していない。

## 次のアクション

- R-001 を直す。直ると、別のタスクメモ「test-durable-park.sh がまれに終わらない原因を直す」の症状も消える見込みである（修正案を当てた複製で park が終わった）。「CI の verify ジョブが終わらない原因を直す」も同じ原因の可能性が高いが、CI では確かめていない。
- verify-bash32 を成功させるには、タスクメモ「test-no-printf-grep-pipe.sh の失敗を直す」も要る。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-27 / R-001 / fixed

- 照合: 指摘は現在のコードで成立していた。
- 対応: `wait_current_pi` の `read -t` の間だけ `HOLD_SIGNALS=1` にし、直後の `release_signals` で記録した信号を処理する。理由をコメントに残した。SPEC の実装メモに原因と結果を追記した。
- 入れ子: `wait_current_pi` の呼び出しは main の1か所だけで、その直前に `release_signals` で保留が解かれている。`stage_poll` と `progress_tick` は保留を使わない。`park_or_stop` と `restore_parked_changes` の保留とは重ならない。
- 取りこぼし: 同じ形の最小スクリプトに、`read` の期限の前後で INT / TERM を 400 回送り、400 回とも trap の最後まで進んで終了した（bash 5.2.21）。保留を外すと 24 回とも trap が打ち切られた。
- 保ったこと: `sleep` を使わない、プロセスを増やさない、待ちの間隔（0.1 秒 / 端末 0.5 秒）、子が INT を受けない。bash 3.2 の経路は変えていない。
- 検証（timeout 付き。すべて exit 0）:
  - bash 5.2.21: `test-durable-signal.sh`、`test-durable-summary.sh`、`test-durable-park.sh`、`test-durable-progress.sh`。signal と park はさらに 3 回ずつ成功。
  - bash 5.2.21: `./scripts/verify.sh` で durable、durable-wait、park-worktree、run-queue、skill-doc、docs-pistack、hosts-doc、link。
  - bash 3.2.57（docker。git と python3 などは手元のものをマウント）: 上の4件と `test-durable-wait.sh`。
- 未確認: 全件（CI が実行する）、`test-pistack-layout.sh`（手元に sqlite3 が無い）、bash 4.x、端末につないだときの実行。
- 触ったファイル: `bin/ichy-durable`、002-SPEC
