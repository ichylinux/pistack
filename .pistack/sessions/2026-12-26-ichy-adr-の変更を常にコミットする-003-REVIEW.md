---
title: "ichy-adr の変更を常にコミットする"
number: 003
date: 2026-12-26
reviewer: "agent"
target: "git diff（未コミット）と 001-SPEC"
scope: "shared/hosts.md, skills/ichy-adr/SKILL.md, skills/ichy-mode/SKILL.md, test/ 5件, SPEC"
severity: { critical: 0, high: 0, medium: 1 }
status: superseded
supersedes: ["2026-12-26-ichy-adr-の変更を常にコミットする-002-REVIEW.md"]
fix_model: "openrouter/deepseek/deepseek-v4.1-flash-1214"
---

# REVIEW: ichy-adr の変更を常にコミットする

## 対象と範囲

- 対象: `git diff` の未コミット差分（8ファイル）と 001-SPEC。002-REVIEW の R-001〜R-003 の解消確認
- 範囲外: なし
- 参照した根拠: `skills/ichy-adr/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-adr/scripts/record-translation.sh`、`list-translation-targets.sh`

## 要約

判定: 要修正（medium 1件）。前回の R-001〜R-003 は解消している。
翻訳設定があるとき、状態ファイル `.pistack/adr-translation.state` が手順10のコミット対象から漏れる。

前回指摘の確認:

- 002 R-001: 解消（skills/ichy-adr/SKILL.md:175 の除外とステージ済み削除の扱い、:181 の差分判定）
- 002 R-002: 解消（skills/ichy-adr/SKILL.md:176 の `check-ignore`）
- 002 R-003: 解消（skills/ichy-mode/SKILL.md:43 と test/ichy-mode/test-session-cleanup.sh の断言）

## 指摘事項

### R-001 [medium] 翻訳状態ファイルが手順10のコミット対象に無く、未コミットで残る
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-adr/SKILL.md:173（同じ列挙が :33）
- 問題: 対象は `.pistack/adr` 配下、翻訳版ディレクトリ、削除した RETRO、タスクメモだけである。手順9の `record-translation.sh` が書き換える `<repo>/.pistack/adr-translation.state` はどれにも当たらない。
- 失敗シナリオ: 翻訳設定がある利用者が ichy-adr を実行する。翻訳版はコミットされるが state は未追跡か変更ありのまま残る。PdM の「セッション完了のコミット」も ADR の成果物を含めないので、誰もコミットしない。`pr` ではコンテナの回収で state が失われ、次の実行が全ジャンルを再翻訳する。
- 根拠: skills/ichy-adr/scripts/record-translation.sh:130 が `$tr_root/.pistack/adr-translation.state` に書き、list-translation-targets.sh:78 が次の実行で読む。「その実行で変更したパスだけを1コミットにする」（skills/ichy-adr/SKILL.md:172）とも合わない。
- 修正案: 手順10と :33 の対象に `.pistack/adr-translation.state`（この実行で更新したとき）を足す。001-SPEC の FR-001 と、ichy-mode・hosts.md の変更パスの列挙も揃える。
- 確認方法: `test/ichy-adr/test-skill-doc.sh` に対象の列挙の断言を足し、`./scripts/verify.sh test/ichy-adr/test-skill-doc.sh` を実行する。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（文言の契約テストのみ）
- 追加すべき自動テスト: 契約テストで、手順10の対象に状態ファイルが含まれること
- 自動化できない残余と理由: なし
- 合格条件: 上記と関連テストの成功

## 良い点

- ステージ済み削除、未追跡削除、ignore の扱いが手順10に明記された。

## 未確認・前提

- 手順10の git コマンドは今回は実行していない（前回の対応ログの再現確認に依る）。`pr` の実プッシュと PR 作成も未実行。
- 実行したテスト: `test-skill-doc`（ichy-adr）、`test-session-cleanup`、`test-numbered-choices`、`test-pdm-self-step`、`test-commit-mode`、`test-hosts-doc` は成功（6/110）。残りは実行していない。

## 次のアクション

- R-001 を ichy-fix で直す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-26 R-001

- 何をしたか: 手順10と原則のコミット対象に、設定があるときの翻訳状態ファイル（`.pistack/adr-translation.state`、この実行で更新したとき）を追加した。`skills/ichy-mode/SKILL.md` と `shared/hosts.md` の変更パスの列挙、001-SPEC の FR-001 も揃えた。`test/ichy-adr/test-skill-doc.sh` に翻訳状態ファイルの列挙の断言を追加した。
- 検証コマンドと結果: `./scripts/verify.sh test/ichy-adr/test-skill-doc.sh test/ichy-adr/test-translation.sh test/ichy-mode/test-session-cleanup.sh test/ichy-mode/test-numbered-choices.sh test/ichy-mode/test-pdm-self-step.sh test/tooling/test-commit-mode.sh test/tooling/test-hosts-doc.sh test/tooling/test-docs-pistack.sh test/tooling/test-skill-host-drift.sh` → 成功（9 of 110、残りは未実行）
- 触ったファイル: `skills/ichy-adr/SKILL.md`、`skills/ichy-mode/SKILL.md`、`shared/hosts.md`、`.pistack/sessions/2026-12-26-ichy-adr-の変更を常にコミットする-001-SPEC.md`、`test/ichy-adr/test-skill-doc.sh`
