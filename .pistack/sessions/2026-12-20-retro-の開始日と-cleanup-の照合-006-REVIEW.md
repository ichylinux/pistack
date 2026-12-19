---
title: "RETRO の開始日と cleanup の照合"
number: 006
date: 2026-12-20
reviewer: "agent"
target: "REVIEW 005 の R-001〜R-003 の解消確認（fix 差分）"
scope: "fix-retro-start-date.sh / cleanup-reviews.sh / 対応テスト"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
supersedes: ["2026-12-20-retro-の開始日と-cleanup-の照合-005-REVIEW.md"]
---

# REVIEW: RETRO の開始日と cleanup の照合

## 対象と範囲

- 対象: REVIEW 005 の R-001〜R-003 の fix 差分（fix-retro-start-date.sh:485-494、cleanup-reviews.sh:732-770、対応テスト）。
- 範囲外: 別セッション pdm基準の開始時スナップショット の未コミット変更。
- 参照した根拠: 上記コード、retro/cleanup の全テスト（16本、すべて exit 0）。verify-bash32.sh は未実行。

## 要約

判定: OK。R-001（本文の重複キーが日付のみ）、R-002（全 SKIP [busy] で mismatch_info を戻す）、R-003（テスト追加）は解消。回帰・新規の指摘なし。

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

## テスト / UAT

- 既存の自動テスト: （網羅 / 部分的 / なし）
- 追加すべき自動テスト: （unit / integration / e2e、ケース、期待結果）
- 自動化できない残余と理由:
- 手動で確認する場合の手順: （操作 → 期待結果。自動化できるものをここに書かない）
- 合格条件:

## 良い点

## 未確認・前提

## 次のアクション

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
