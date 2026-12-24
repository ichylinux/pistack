---
title: "フェーズ1 ichy-durable最小構成"
number: 003
date: 2026-12-24
reviewer: "agent"
target: "2026-12-24-フェーズ1-ichy-durable最小構成-002-SPEC.md と、その9節に列挙された実装差分"
scope: "SPEC、bin/ichy-durable、skills/ichy-autonomous、dispatch / quota-fallback、link / verify、文書、テスト"
severity: { critical: 0, high: 1, medium: 1 }
status: superseded
supersedes: []
---

# REVIEW: フェーズ1 ichy-durable最小構成

## 対象と範囲

- 対象: `002-SPEC.md` と、その9節の変更ファイル（`{...}` の省略表記を展開したもの）
- 範囲外: フェーズ2の内容。同じ作業ツリーに混在する、タイトルの記号（`▶` など）の変更（`extensions/pistack-title.ts`、`hooks/pistack-title.mjs`、`test/tooling/test-hook-title.sh`、`test/tooling/test-pistack-title.sh`、README と `shared/hosts.md` の該当箇所）
- 参照した根拠: 同じ slug の `001-ASK`、`skills/ichy-mode/SKILL.md`、`skills/ichy-cleanup/scripts/{claim,list-open-sessions,latest-session-file}.sh`、`skills/ichy-ask/scripts/find-ask.sh`、一時ディレクトリでの偽 pi による再現

## 要約

判定: 要修正。骨格は SPEC どおりで、`verify.sh` も通る。
ただし、セッション完了のコミットの前に PdM が落ちると、完了とみなして次へ進む（high）。
また、対話中に deadline を過ぎると、期限が翌日に延びる（medium）。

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

### R-001 [high] cleanup のあと、コミットの前に PdM が落ちたタスクを完了とみなし、未コミットのまま次のタスクへ進む
- 観点: correctness
- 場所: bin/ichy-durable:927（SPEC の FR-008 の6行目と FR-010 の1も同じ欠陥を持つ）
- 問題: 試行のあとの状態が `done`（セッションのファイルが無い）なら、pi の終了コードも上限の証拠も見ずに完了とする。しかし `ichy-mode` は、`cleanup --apply` でファイルを消したあとに、`ichy-adr` と「セッション完了のコミット」を行う。ファイルが無いことは、コミットが終わったことを示さない。
- 失敗シナリオ: コミットモードが `resolved` で、タスク1の cleanup の子が成功する。そのあと、コミットの前に PdM が5時間枠に当たり、exit 1 で終わる。ランナーはタスク1を `done` にし、待たずにタスク2を始める。タスク1の実装は未コミットで残り、タスク2の変更と同じ作業ツリーに混ざる。全体は exit 0 なので、朝の利用者はコミット漏れに気づけない。origin が進んでいれば、未コミットの変更のためにタスク2の origin の取得も止まる。
- 根拠: 順序は `skills/ichy-mode/SKILL.md:50`（`cleanup --apply` の成功のあと、`ichy-adr` のあとに1回だけコミットする）。偽 pi がタスク1のファイルを消し、stderr に `Claude Code API error: You've hit your 5-hour limit` を出して exit 1 で終わる筋書きで再現した。`runner.log` は `exit code=1`、`done`、タスク2の `attempt` の順になり、`limit` も `wait` も無く、最後は `end status=0` だった。SPEC の6節は、止まったら全体を止める理由に「未コミットの変更が残った作業ツリーで次のタスクを始めないため」を挙げており、それとも矛盾する。
- 修正案: 試行のあとの状態が `done` で、pi が 0 以外で終わったときは、完了処理が途中かもしれないので次へ進まない。セッションのファイルが無く、`続き` では再開できないため、`stopped` にして exit 1 とし、「セッションのファイルは消えたが、完了のコミットを確認できない」と出力のパスを stderr に出す。SPEC の FR-010 の1も「状態が `done` で、pi が 0 で終わった」に改める。起動し直したときは状態が `done` なので、利用者が確認したあとに次のタスクから続けられる。
- 確認方法: `test/ichy-autonomous/test-durable.sh` に、2タスクの queue で、1回目の偽 pi がファイルを消して exit 1 になるケースを足す（integration）。タスク2が起動せず、1行目が `stopped`、exit 1 になること。起動し直すと、タスク2から完走すること。
- 状態: fixed

### R-002 [medium] 対話中に deadline を過ぎると、期限が翌日の同じ時刻になる
- 観点: edge-cases
- 場所: bin/ichy-durable:780
- 問題: FR-019 の deadline は「起動時刻より後で最初に来るその時刻」である。実装は、対話の pi が終わり、ロックを取ったあとの時刻から計算している。
- 失敗シナリオ: 22:50 に `ichy-durable --deadline 23:00` を起動し、対話で質問に答え終えたのが 23:10 になる。期限は当日の 23:00 ではなく翌日の 23:00 になる。exit 6 で止まるはずの無人ループが始まり、最長で約24時間、利用枠を使い続ける。
- 根拠: 対話の起動は `bin/ichy-durable:710`、期限の計算は `:780` で、間に対話の全時間が入る。疑似端末と偽の `date` で上の時刻を再現すると、無人ループの pi が起動し、exit 0 で終わった。既存の deadline のテスト（`test/ichy-autonomous/test-durable-wait.sh` の5）は `--queue` 付きだけで、対話を通らない。
- 修正案: 引数と前提の検査のあと、対話の pi を起動する前に現在時刻を取り、`DEADLINE_EPOCH` を計算する。
- 確認方法: `test/ichy-autonomous/test-durable.sh` の疑似端末のテストに、対話の偽 pi が仮想時計を期限の後まで進めるケースを足す（integration）。無人の pi が起動せず、行が `pending`、exit 6 になること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001〜028 に対応するテストはあるが、上の2件の経路は通らない
- 追加すべき自動テスト: R-001 と R-002 の「確認方法」の2ケース（どちらも integration）
- 自動化できない残余と理由: 実際に5時間枠に当たったときの pi の stderr。枠を使い切らないと再現できない
- 手動で確認する場合の手順: 最初に枠に当たった夜の `.pistack/runs/<id>/runner.log` を見る
- 合格条件: `limit` と `wait` のあとに、同じタスクの `attempt` が続く

## 良い点

- 再開の対象をランナーがパスで名指しし、`choose` で止まる経路を避けている
- アクセストークンは python3 の中だけで読み、失敗時の出力にも出さない
- 仮想時計で、待機、サスペンドからの復帰、deadline を実時間を使わずに検証している

## 未確認・前提

- `./scripts/verify.sh` は、この子プロセスの環境変数（`ICHY_MODE_*` と `PI_*`）を外すと exit 0。付けたままだと `test-delegation-line.sh` が exit 4、`ICHY_MODE_SUBAGENT` だけを外すと `test-dispatch.sh` が落ちる。環境変数の影響とみて、指摘にしていない
- 実際の usage API、実際の pi での無人ループ、macOS と bash 3.2 の実機では動かしていない
- usage API が使えない状態が続くと、1800秒の待機が既定の5回で尽き、5時間枠のリセット前に止まりうる。FR-011 と FR-013 の4のとおりの動作で、macOS 対応はフェーズ2なので指摘にしていない

## 次のアクション

- R-001 と R-002 を直し、同じタイトルで再レビューする

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-24 / R-001 (`fixed`): 試行後の状態が `done` でも `pi` の終了コードが 0 以外のときは完了とみなさず、タスクを `stopped` にして「セッションのファイルは消えたが、完了のコミットを確認できない」と stdout/stderr ログのパスを stderr に出し exit 1 で止めるよう修正した。あわせて `002-SPEC.md` の FR-008（6行目）・FR-010（1）・6節を更新し、`test/ichy-autonomous/test-durable.sh` に2タスク queue で1回目の偽 pi がファイルを消して exit 1 になるケース（タスク2未起動・1行目 `stopped`・exit 1、および再起動後にタスク2から完走）を追加した。検証: `bash test/ichy-autonomous/test-durable.sh` → OK、`env -u ICHY_MODE_* -u PI_* ./scripts/verify.sh` → exit 0（実際の5時間枠到達時の `runner.log` 手動確認は実枠消費が必要なため未確認）。触ったファイル: `bin/ichy-durable`, `.pistack/sessions/2026-12-24-フェーズ1-ichy-durable最小構成-002-SPEC.md`, `test/ichy-autonomous/test-durable.sh`
- 2026-12-24 / R-002 (`fixed`): `DEADLINE_EPOCH` の計算位置をロック取得後から引数・前提検査直後（対話の `pi` 起動前）へ移し、対話中に deadline を過ぎても翌日に延びずループ開始前の判定で止まるよう修正した。`test/ichy-autonomous/test-durable.sh` の疑似端末テストに、対話の偽 pi が仮想時計を期限後まで進めるケース（無人の pi 未起動・行 `pending`・exit 6）を追加した。検証: `bash test/ichy-autonomous/test-durable.sh` → OK、`env -u ICHY_MODE_* -u PI_* ./scripts/verify.sh` → exit 0。触ったファイル: `bin/ichy-durable`, `test/ichy-autonomous/test-durable.sh`
