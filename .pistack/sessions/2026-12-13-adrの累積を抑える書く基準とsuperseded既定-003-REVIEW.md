---
title: "ADRの累積を抑える書く基準とsuperseded既定"
number: 003
date: 2026-12-13
reviewer: "agent"
target: ".pistack/sessions/2026-12-10-adrの累積を抑える書く基準とsuperseded既定-001-SPEC.md が定義する変更一式（fix 後の skills/ichy-adr/SKILL.md、test/ichy-adr/test-skill-doc.sh、ほか SPEC 範囲）"
scope: "002-REVIEW の R-001〜R-003 解消確認と、fix（0c2989b / 327a5c8 / 4bddc32）由来の回帰・新規指摘の分類"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
supersedes: ["2026-12-13-adrの累積を抑える書く基準とsuperseded既定-002-REVIEW.md"]
---

# REVIEW: ADRの累積を抑える書く基準とsuperseded既定

## 対象と範囲

- 対象: SPEC `2026-12-10-adrの累積を抑える書く基準とsuperseded既定-001-SPEC.md`（status=implemented）と、002-REVIEW 対応後の `skills/ichy-adr/SKILL.md`・`test/ichy-adr/test-skill-doc.sh`。前回指摘 R-001〜R-003 の解消確認と、fix 差分の回帰／新規。
- 範囲外: 既存 ADR の遡及整理、`render-index.sh` の列追加、他セッション（`retro-の開始日と-cleanup-の照合`）の変更。
- 参照した根拠: 002-REVIEW の `## 対応ログ`、fix コミット `0c2989b` / `327a5c8` / `4bddc32`、SKILL.md:18/:104/:176、test-skill-doc.sh:40-47、`bash test/ichy-adr/test-skill-doc.sh`・`test-apply-adr.sh`・`test-delete-retro.sh`（いずれも OK）。

## 要約

前回 R-001〜R-003 はいずれも解消。fix 差分に回帰は無く、新規指摘も無し。判定: OK。

## 指摘事項

指摘事項: なし

### 前回指摘の解消確認

- R-001（002）: `skills/ichy-adr/SKILL.md:176` は「判断を変えずに superseded 連鎖を増やすこと」に更新済み。`rg -n 'superseded 連鎖を既定' skills/ichy-adr/SKILL.md` は一致なし。原則:18・手順4の supersede 既定と矛盾しない。→ 解消。
- R-002（002）: `skills/ichy-adr/SKILL.md:104` は「`明確` かつ `横断` … `不明確` と `局所` は `--skipped` に渡せるとき」に更新済み。手順2・判定表と整合。→ 解消。
- R-003（002）: `test/ichy-adr/test-skill-doc.sh:43-47` が旧「やらないこと」禁止句を FAIL にし、R-002 入口文の `need` を追加。→ 解消。

## テスト / UAT

- 既存の自動テスト: 網羅。`test-apply-adr.sh`（`--supersedes` / インプレース）、`test-skill-doc.sh`（書く基準・supersede 既定・旧禁止拒否・手順7入口）、`test-delete-retro.sh` が OK。
- 追加すべき自動テスト: なし（R-003 で不足していた static 契約は fix 済み）。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の手順: なし。
- 合格条件: 前回指摘の欠陥が再成立せず、上記テストが OK（本再レビューで確認済み）。

## 良い点

- fix が SKILL 本文2行とテスト5行に閉じ、`apply-adr.sh` 挙動を触っていないため AC-001〜004・006 の回帰リスクが低い。
- 「やらないこと」の書き換えが誤用（判断を変えずに連鎖を増やす）に限定され、原則の supersede 既定を打ち消さない。

## 未確認・前提

- 実リポジトリ `docs/adr` 全件への `--supersedes` 運用は未実施（SPEC はやらないことに移行を含む）。
- bash 3.2 実機での追加手動実行は未実施。

## 次のアクション

1. なし（指摘 0 件。セッション完了へ進めてよい）。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
