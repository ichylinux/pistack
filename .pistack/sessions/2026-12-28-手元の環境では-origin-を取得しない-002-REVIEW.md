---
title: "手元の環境では origin を取得しない"
number: 002
date: 2026-12-28
reviewer: "agent"
target: "git diff 2e8561c..d42e652（PR #89）"
scope: "全件（fetch-origin.sh、ichy-mode SKILL.md、shared/hosts.md、test/ichy-mode の3本）"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
written: yes
supersedes: []
---

# REVIEW: 手元の環境では origin を取得しない

## 対象と範囲

- 対象: `git diff 2e8561c..d42e652`（コミット d42e652、PR #89）
- 範囲外: `.pistack/adr` の記述の乖離（依頼で対象外）
- 参照した根拠: `.pistack/sessions/2026-12-28-手元の環境では-origin-を取得しない-001-SPEC.md`、依頼の原文

## 要約

判定: OK。FR-001 / FR-002 / NFR-001 と依頼に反する欠陥は見つからなかった。
手元は `skills/ichy-mode/scripts/fetch-origin.sh:505-510` で後処理だけをして終了し、`pr` の取り込み経路は分岐の除去と字下げの変更だけである。

## 指摘事項

なし

## テスト / UAT

- 既存の自動テスト: 網羅。`./scripts/verify.sh test/ichy-mode test/ichy-autonomous` を実行し、失敗は `test/ichy-autonomous/test-claude-usage.sh` だけだった（usage API が HTTP 401。差分に含まれないファイルのテスト）。
- 手元の振る舞い（AC-001）: `test/ichy-mode/test-fetch-origin.sh` が none / resolved / 既定の判定、遅れたブランチ、未コミット、到達できない origin、detached、origin なし、origin/HEAD なし、merge の途中、commit-mode.sh なしを確認している。
- 手元の後処理（AC-002）: `test/ichy-mode/test-pistack-layout.sh` の none / resolved の経路と `local layout` が確認している。
- 追加すべき自動テスト: なし。
- 自動化できない残余と理由: なし。
- 合格条件: 上記の verify で、差分に関係するテストが成功すること（確認済み）。

## 良い点

- commit-mode の判定を origin の確認より前に移し、手元だけが使っていた checkout 経路と既定ブランチ ref の巻き戻しを削除したので、手元が ref と作業ツリーを動かす経路が残っていない。

## 未確認・前提

- クラウド環境は `scripts/commit-mode.sh` が `pr` のときとする（依頼の前提）。
- 手元で `.pistack/.gitignore` が無いままブランチが遅れていると、そのファイルの1コミットで後の pull がマージになりうる。SPEC の残課題に記録があり、FR-002 の指定どおりなので指摘にしていない。
- 手元で merge / cherry-pick の途中に `.pistack/.gitignore` が無いと、pathspec 付きの commit が失敗してファイルは未追跡で残る。コミット失敗時の文書化された扱い（`skills/ichy-mode/SKILL.md` の「origin の取得」）どおりなので指摘にしていない。コードの読解による判断で、実行はしていない。
- bash 3.2 での実行と、実際のサンドボックス環境での実行は確認していない。

## 次のアクション

- 修正は不要。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
