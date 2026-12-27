---
title: "指摘を書いた途中で中断した REVIEW を書き終えたものと区別する"
number: 003
date: 2026-12-27
reviewer: "agent"
target: "https://github.com/ichylinux/pistack/pull/76 (42c063c, git diff origin/main...HEAD)"
scope: "PR #76 の全差分（スクリプト、SKILL.md、テスト）と SPEC 002"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
written: yes
supersedes: []
---

# REVIEW: 指摘を書いた途中で中断した REVIEW を書き終えたものと区別する

## 対象と範囲

- 対象: `git diff origin/main...HEAD` の20ファイル（コミット 42c063c）。スクリプト6件、SKILL.md 4件、テスト7件、ASK 001、SPEC 002、新規の `finish-review.sh`
- 範囲外: `.pistack/claims/`、ADR-064 の改訂（SPEC 002 の「やらないこと」）、`test-durable-park.sh` が終わらない件（別の ASK）
- 参照した根拠: ASK 001 の Q-001、SPEC 002、ADR-064、`skills/ichy-mode/SKILL.md` の「未完了セッション」「接続の中断」、CI の実行結果

## 要約

判定: OK。指摘は無い。FR-001〜008 と AC-001〜009 は差分とテストで満たされている。
`written` 行の無い REVIEW の判定は変わっていない（`session-classify.sh` の else 側は変更前と同じ条件で、判定順を変えても結果は同じ）。
CI は緑ではない。bash 3.2 のジョブは main と同じ2件で失敗し、verify のジョブは確認した時点で終わっていない。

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

- 既存の自動テスト: 網羅。書きかけの判定、再開、`loop-next.sh`、cleanup、振り返りの対象は `test-review-state.sh`、印と終了コードは `test-finish-review.sh`、書き上げの前後と SKILL.md の規則は `test-loop-next.sh` が見る。`written: no` を無視する変更と、`written: yes` を書かない変更をコピーに入れると、テストが失敗することを確かめた
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: 子のモデルが、残った指摘を消さずに対象の全体を見直すか。モデルの実行が要り、結果が一定でないため
- 手動で確認する場合の手順: なし
- 合格条件: 関連テストの成功

実行した結果（`./scripts/verify.sh` にテストを指定）:

- 1回目は17件成功: `test/ichy-review` と `test/ichy-cleanup` のテスト、`test-loop-next.sh`、`test-run-queue.sh` など
- 2回目は15件成功: `test-fix-record.sh`、`test-session-cleanup.sh`、`test/ichy-fix`、`test/ichy-retrospective`、`test/tooling` の文書と配置のテストなど
- `test-durable-park.sh` は100秒で打ち切った。変更した stuck のケースは通過し、その後の TERM のケースで止まった。実装者の申告と一致する

## 良い点

- 印を `status` と分け、`--sync-frontmatter` では変えないので、fix が書きかけを書き終えた扱いにしない
- `finish-review.sh` は件数と `status` を先に書き、失敗したら `written` を変えない
- 判定は `is_review_unfinished` の1か所に保たれ、cleanup、再開、振り返りの対象が同じ結果を使う

## 未確認・前提

- CI の `verify` ジョブは、確認した時点で実行中だった。main の直近の3コミットでも同じく終わっていない。原因は調べていない
- CI の `verify-bash32` ジョブは失敗している。失敗は `test-durable-park.sh` と `test-durable-progress.sh` で、`bin/ichy-durable` の811行が原因である。このファイルは差分に無く、main の f9246e6 でも同じ2件が失敗する
- そのジョブのログに、今回変更した `test-review-state.sh`、`test-finish-review.sh`、`test-loop-next.sh` の結果は出ていない。bash 3.2 での動作は未確認である（手元に bash 3.2 が無い）
- `test-resource-lock.sh`、`test-pistack-layout.sh`、`test-no-printf-grep-pipe.sh` は実行していない。変更前から失敗するというのは実装者の申告である

## 次のアクション

- fix は不要。マージの前に、CI の `verify` が終わらない件の扱いを人が決める

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
