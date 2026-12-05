---
title: "cleanup用staffロール追加"
number: 005
date: 2026-12-05
reviewer: "agent"
target: "REVIEW 004 の対応（R-001）の差分"
scope: "前回 R-001 の解消確認と、対応差分で入った新しい問題"
severity: { critical: 0, high: 0, medium: 0, low: 0, info: 0 }
status: ok
supersedes: ["2026-12-05-cleanup用staffロール追加-004-REVIEW.md"]
---

# REVIEW: cleanup用staffロール追加

## 対象と範囲

- 対象: `shared/hosts.md` の `### セッション ID` 節の位置
- 範囲外: 同じファイルにある別セッション（委譲時にモデルを伝える）の未コミット差分
- 参照した根拠: 前回 REVIEW 004

## 要約

前回 R-001 は解消した。`### セッション ID` 節は分岐リストのあと、`## 一覧` の直前にあり、導入文の直後に pi の分岐行が続く。新しい問題は無い。判定: OK

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium / low / info。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 場所: path/to/file:123
- 問題:
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

なし

## テスト / UAT

- 既存の自動テスト: 部分的。`test-hosts-doc.sh` / `test-fetch-origin.sh` / `test-skill-host-drift.sh` / `test-ichy-models.sh`（CLAUDECODE=1）がすべて OK
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: `bash scripts/verify.sh` 全体（AC-008）は、別セッションの未コミット差分が同じ作業ツリーにあるため、このセッションだけの結果として判定できない
- 手動で確認する場合の手順: 別セッションの差分が片付いてから `bash scripts/verify.sh` → exit 0
- 合格条件: 上の4本が OK

## 良い点

## 未確認・前提

- `verify.sh` 全体の exit 0（AC-008）は未確認。

## 次のアクション

- なし。別セッションの差分が片付いたら `verify.sh` 全体を再実行する。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
