---
title: "コミットに Issue 番号の refs を付ける"
number: 004
date: 2026-12-23
reviewer: "agent"
target: "566cb2c..cc174d6"
scope: "003 の R-001 の解消確認と修正による回帰の有無。機能全体（bc82f66..cc174d6）の見落としも見る"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
supersedes: ["2026-12-23-コミットに-issue-番号の-refs-を付ける-003-REVIEW.md"]
---

# REVIEW: コミットに Issue 番号の refs を付ける

## 対象と範囲

- 対象: 修正の差分 `566cb2c..cc174d6`（870f65b の `skills/ichy-mode/scripts/session-commit.sh` と `test/ichy-mode/test-issue-refs.sh`、および 003 の対応ログ）。機能全体の差分 `bc82f66..cc174d6` も読んだ。
- 範囲外: 差分より前からある2件（「未確認・前提」）。
- 参照した根拠: ASK 001、SPEC 002、REVIEW 003、一時リポジトリでの手元実行、CI の結果。

## 要約

判定: OK。前回の R-001 は解消した。修正による回帰も、新規の指摘も無い。

| 前回の ID | 結果 | 確認したこと |
| --- | --- | --- |
| R-001 [medium] | 解消 | `session-commit.sh:155-164` が、コミットする `targets` のうち `.pistack/` の外のパスを `changes` に集め、`:178-181` がその差分があるときだけ refs を付ける。前回の再現手順（`git rm` 済みの削除と RETRO）で、件名に refs が付かなくなった |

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

- 既存の自動テスト: 網羅（R-001 の範囲）。足したケース（`test/ichy-mode/test-issue-refs.sh:229-241`）は、`session-commit.sh` だけを修正前（566cb2c）に戻すと exit 1 になり、修正後は OK になる。
- 手元で実行したコマンドと結果:
  - `./scripts/verify.sh`: 2回実行し、どちらも exit 0（all checks passed）
  - `bash test/ichy-mode/test-issue-refs.sh`、`test-session-commit.sh`、`test-session-cleanup.sh`: OK
- 一時リポジトリでの `session-commit.sh` の実行結果（すべて RETRO を `--add` で渡した）:

| 状態 | `--issue 65` | 件名の refs | コミットに入った `.pistack/` の外の変更 |
| --- | --- | --- | --- |
| `git rm` 済みの削除だけ | あり | 無し | 無し |
| `git rm` 済みの削除と、別ファイルの変更 | あり | 有り | 別ファイルの変更 |
| 未ステージの削除 | あり | 有り | 削除 |
| `--add` で渡した新規ファイル | あり | 有り | 新規ファイル |
| `git mv` 済みの改名 | あり | 有り | 改名先の追加だけ（改名元の削除は落ちる。「未確認・前提」の既存の問題） |
| ファイルの変更 | なし | 無し | ファイルの変更 |

- 追加すべき自動テスト: なし
- 自動化できない残余と理由: 実際の GitHub での `found` / `not-found`（テストはネットワークに出ない制約がある）。PdM と子が文書の手順どおりにスクリプトを呼ぶこと（LLM の判断である）。
- 手動で確認する場合の手順: ログイン済みの環境のプロジェクトルートで `bash skills/ichy-mode/scripts/issue-refs.sh check <実在する Issue> <PR の番号> <無い番号>` を実行する。
- 合格条件: 順に `found`、`not-found`（`pull-request`）、`not-found`（`no such issue`）が出て、exit 1 になる。

## 良い点

- 足したテストは、期待する件名を実際にコミットされたパスから決める（`test/ichy-mode/test-issue-refs.sh:234-241`）。削除がコミットから落ちる既存の問題を後で直しても、このテストは書き換えなくてよい。

## 未確認・前提

- 差分より前からある問題で、指摘にしない（003 と同じ。別の作業で直す候補）:
  - `git rm` 済みの削除は、`session-commit.sh:159-163` で対象から外れ、完了のコミットに入らない。`git mv` では、改名先だけがコミットに入り、改名元の削除は index に残る。
  - `skills/ichy-mode/scripts/loop-next.sh` の `printf | grep -q` は `pipefail` の下でまれに不一致になる。今回の `verify.sh` の2回では起きなかった。
- 実際の GitHub での `found` / `not-found` は確かめていない。
- bash 3.2 は手元で実行していない。cc174d6 の CI では `verify` と `verify-bash32` が success だった。

## 次のアクション

- このセッションの指摘は残っていない。`retro` に進める。
- 「未確認・前提」の既存の2件を別の作業にするかは PdM が決める。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
