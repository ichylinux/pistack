---
title: "gitignore の自動コミットと park の head-moved を直す"
number: 004
date: 2026-12-28
reviewer: "agent"
target: "PR #93 / git diff origin/main...HEAD (263a133)"
scope: "全件（仕様書 002-SPEC、park-worktree.sh、テスト、README、docs/durable、shared/hosts.md、001-ASK、前回 R-001 と R-002 の確認）"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
written: yes
supersedes: ["2026-12-28-gitignore-の自動コミットと-park-の-head-moved-を直す-003-REVIEW.md"]
---

# REVIEW: gitignore の自動コミットと park の head-moved を直す

## 対象と範囲

- 対象: PR #93 の `git diff origin/main...HEAD`（263a133 まで）と仕様書 `.pistack/sessions/2026-12-28-gitignore-の自動コミットと-park-の-head-moved-を直す-002-SPEC.md`
- 範囲外: 未追跡の `.pistack/claims/`
- 参照した根拠: 前回の 003-REVIEW と対応ログ、`2026-12-26-...-001-ASK.md` の Q-001、`park-worktree.sh` 全体、`pistack-layout-lib.sh` の `pistack_ensure_gitignore`

## 要約

前回の R-001 と R-002 はどちらも解消した。差分全体を見直して、新しい指摘は無い。判定: OK。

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

前回の指摘の確認:

- 前回の R-001（docs/durable の日英に例外が無い）: 解消。`docs/durable.md:10` と `docs/durable.en.md:10` に起動時の自動コミットの除外がある。`bin`、`docs`、`shared`、`skills`、README を park の停止条件で検索し、例外を欠く記述は無かった。
- 前回の R-002（マージコミットの拒否が未テスト）: 解消。`test/ichy-autonomous/test-park-worktree.sh` の「gitignore commit is a merge」が pass する。作業用の複製で `HEAD^2` の行を消すと同ケースが fail する（save exited 0、期待は 1）。

## テスト / UAT

- 既存の自動テスト: 網羅（AC-001〜AC-004 とマージコミットの拒否）
- 追加すべき自動テスト: なし
- 実行結果: `./scripts/verify.sh` に `test-park-worktree.sh` `test-durable-park.sh` `test-durable.sh` `test-skill-doc.sh`（以上 ichy-autonomous）を指定し、4件と軽い検査が pass（全 117 件のうち指定分だけ。README の外部リンク確認は省略）。
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: 関連テストが pass すること

## 良い点

- R-002 のケースは、守っている行を消すと落ちることを確かめられる。

## 未確認・前提

- `test-pistack-layout.sh`（sqlite3 が無いと報告されている）と `test-claude-usage.sh`（HTTP 401 と報告されている）は、今回は実行していない。どちらも今回の差分とは無関係と報告されている。
- クラウドで分岐を取り込んでマージコミットができる場合は、仕様の「やらないこと」のとおり `head-moved` のままである。

## 次のアクション

- なし

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
