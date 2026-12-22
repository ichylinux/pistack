---
title: "verifyの並列化と待ち時間の短縮"
number: 005
date: 2026-12-22
reviewer: "agent"
target: "git diff 8460ac8..HEAD -- scripts test (57e9956)"
scope: "前回 R-001 の解消確認と修正分"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
supersedes: ["2026-12-22-verifyの並列化と待ち時間の短縮-004-REVIEW.md"]
---

# REVIEW: verifyの並列化と待ち時間の短縮

## 対象と範囲

- 対象: `test/tooling/test-pistack-title.sh` の修正分（57e9956）。`scripts/` に差分は無い
- 範囲外: 案 C（プロセス起動の削減）、スキルのスクリプト、CI の構成
- 参照した根拠: 001-SPEC、004-REVIEW と対応ログ、`skills/ichy-mode/scripts/dispatch.sh:526-527`、HEAD の GitHub Actions（run 51051977372、51051994075）

## 要約

判定: OK。前回の R-001 は解消し、修正で入った欠陥は見つからなかった。
HEAD の CI は2回とも `verify` と `verify-bash32` が成功した。

### 前回の指摘の確認

| 前回 | 結果 | 確認したこと |
| --- | --- | --- |
| R-001 | 解消 | 状態ファイルを置く `mv` のあとに 0.5 秒待つスタブで、修正前（8460ac8）は `did not print the model line` で落ち、HEAD は通る。スタブなしではどちらも通る。HEAD を4コアで12本同時に動かし、全部通った |

## 指摘事項

なし

## テスト / UAT

- 既存の自動テスト: 網羅。待ちを足しただけで、探す文字列と、出ないときに失敗することは変わっていない
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: `./scripts/verify.sh` が exit 0、CI の `verify` と `verify-bash32` が成功（どちらも満たした）

## 良い点

- 待ちは上限付き（0.05秒 × 100回）で、行が出たらすぐ進む。偽の子は30秒動くので、待つ間に dispatch が終わって状態ファイルが消えることもない。

## 未確認・前提

- 全体の `./scripts/verify.sh` は再実行していない（PdM の88本 pass を前提とする）。
- モデル行を出さない複製で失敗することは、PdM の確認を前提とし、再実行していない。
- macOS は未確認。bash 3.2 は CI の `verify-bash32` の成功で確認した。
- 同じ形の待ち方が他のテストにあるかは調べていない。

## 次のアクション

- なし。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
