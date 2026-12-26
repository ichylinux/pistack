---
title: "ichy-adr の変更を常にコミットする"
number: 004
date: 2026-12-26
reviewer: "agent"
target: "git diff（未コミット）と 001-SPEC"
scope: "shared/hosts.md, skills/ichy-adr/SKILL.md, skills/ichy-mode/SKILL.md, test/ 5件, SPEC"
severity: { critical: 0, high: 0, medium: 1 }
status: open
supersedes: ["2026-12-26-ichy-adr-の変更を常にコミットする-003-REVIEW.md"]
---

# REVIEW: ichy-adr の変更を常にコミットする

## 対象と範囲

- 対象: `git diff` の未コミット差分（8ファイル）と 001-SPEC。003-REVIEW の R-001 の解消確認と、全件の新規指摘
- 範囲外: なし
- 参照した根拠: `skills/ichy-adr/SKILL.md`、`skills/ichy-mode/SKILL.md`、`shared/hosts.md`、`skills/ichy-adr/scripts/record-translation.sh`、HEAD 版の `skills/ichy-mode/SKILL.md`

## 要約

判定: 要修正（medium 1件）。003 の R-001 は解消している。
前の実行が作って未コミットのまま残ったタスクメモが、どのコミットにも入らない。

前回指摘の確認:

- 003 R-001: 解消（skills/ichy-adr/SKILL.md:33 と :173 に翻訳状態ファイル、skills/ichy-mode/SKILL.md、shared/hosts.md、SPEC の FR-001、test/ichy-adr/test-skill-doc.sh の断言）

## 指摘事項

### R-001 [medium] 前の実行で作った未コミットのタスクメモが、手順10の対象から漏れる
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-adr/SKILL.md:173（同 :128、:33）
- 問題: 手順10の対象は「この実行で作成または更新したタスクメモ」だけである。前の実行で作り、未コミットで残ったメモは含まれない。`pr` の手順7には「前の実行で作り、まだ届いていないメモも含む」があるが、`resolved` と `none` には無い。HEAD 版の ichy-mode にあった「前の実行で移したメモを含む」が、この差分で落ちた。
- 失敗シナリオ: `resolved` で、前の実行がメモを作ったあと中断する、またはコミットがフックで失敗する。次の実行は `parse-handoff.sh` の2列目でそのメモを見つけて新しく作らず、RETRO を消す。手順10は RETRO の削除をコミットするが、メモは未追跡のまま残る。PdM のコミットも ichy-adr のメモを除くので誰もコミットしない。`git clean` やワークツリーの破棄で、申し送りの唯一の引き継ぎ先が失われる。
- 根拠: skills/ichy-adr/SKILL.md:173 の列挙と、「この実行で変更したパス以外の未コミットの変更を巻き込むこと」の禁止（「やらないこと」）。skills/ichy-adr/SKILL.md の手順7は、2列目にパスがある項目のメモを作り直さない。
- 修正案: 手順10の対象に「この実行で消す RETRO の申し送りを持つタスクメモのうち、未コミットのもの（前の実行で作ったものを含む）」を足す。:33 の列挙も揃え、契約テストの断言を足す。
- 確認方法: `./scripts/verify.sh test/ichy-adr/test-skill-doc.sh`
- 状態: open

## テスト / UAT

- 既存の自動テスト: 部分的（文言の契約テストのみ）
- 追加すべき自動テスト: integration（文書契約）。手順10の対象に、前の実行で作った未コミットのメモが含まれること
- 自動化できない残余と理由: なし
- 合格条件: 上記と関連テストの成功

## 良い点

- 翻訳状態ファイルの扱いが、SKILL.md、ichy-mode、hosts.md、SPEC で揃った。

## 未確認・前提

- 手順10の git コマンドと `pr` の実プッシュ、PR 作成は実行していない。
- 実行したテスト: 関連9件は成功（9/110、`ICHY_MODE_*` と `PI_*` を外して実行）。残りは実行していない。

## 次のアクション

- R-001 を ichy-fix で直す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
