---
title: "Cursorのモデル一覧を番号で選ぶ"
number: 003
date: 2026-12-23
reviewer: "agent"
target: "61fcf83..af093bb"
scope: "全件（SPEC 002 に対する実装）"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
supersedes: []
---

# REVIEW: Cursorのモデル一覧を番号で選ぶ

## 対象と範囲

- 対象: `61fcf83..af093bb` の `skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-candidates.sh`、`test/ichy-setup/test-pool-docs.sh`、および SPEC 002 の実装記録。
- 範囲外: 未完了セッション「ichy-modeを唯一の入口にする」。変更前から失敗しているテスト2本の修正。
- 参照した根拠: ASK 001（Q-001〜Q-005）、SPEC 002（FR / NFR / AC）、変更前後の全テストの個別実行、偽 CLI による `candidates` の手元実行。

## 要約

判定: OK。FR-001〜FR-008 と ASK の回答に反する箇所は見つからなかった。指摘は無い。
AC-008（verify.sh の全通過）は未達だが、失敗する2本は変更前にも同じ内容で失敗し、この差分が原因ではない。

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

- 既存の自動テスト: 網羅。AC-001〜AC-007 に対応するケースがあり、CLI の不在・失敗・0件、Unicode 空白、重複、PATH の探索順（`agent` → `cursor-agent`）も通る。
- 追加すべき自動テスト: なし。
- 自動化できない残余と理由: ichy-setup の番号の聞き取り（エージェントの対話手順であり、スクリプトの試験では再現できない）。実物の Cursor CLI の出力形式（外部サービスとアカウントに依存する）。
- 手動で確認する場合の手順: Cursor CLI のあるマシンで `bash skills/ichy-setup/scripts/ichy-models.sh candidates --host cursor` を実行し、続けて出た名前を1つ選んで `--name <名前> --annotate` を付けて実行する。
- 合格条件: 1回目はモデル名だけが並び、見出し・表示名・案内文が混ざらない。2回目は `agent --list-models` にあるそのモデルの slug が、Fast 付きも含めて全件出る。

実行した検証:

| 内容 | 結果 |
| --- | --- |
| `test-candidates.sh` | OK（mawk 1.3.4、gawk 5.2.1、original-awk 20231127） |
| `test-pool-docs.sh` | OK |
| `test/*/test-*.sh` を変更前後のクローンで個別実行 | どちらも92本中90本が OK。失敗は同じ2本で、メッセージも同じ |
| `verify.sh`（`ICHY_MODE_SUBAGENT` と `ICHY_MODE_THINKING` を外して実行） | exit 1（`test-parse-handoff.sh` で停止） |
| `test-parse-handoff.sh` を gawk と `C.UTF-8` で実行 | OK（失敗は環境が原因、という申告と一致） |
| 実物の `claude` で `candidates --host claude` | exit 3、stdout は空 |

## 良い点

- 一覧の有無をホスト名で固定せず `candidates` の成否で決めるので、Claude Code が将来 `--list-models` を受け付けても対話手順を変えずに済む。
- 失敗した CLI の stdout を捨ててから判定しており、途中まで出た slug が候補に漏れない。
- モデル名の規則を1か所（`AWK_MODEL_NAME`）にまとめ、pi の出力は既存テストのまま通る。

## 未確認・前提

- 実物の Cursor CLI での動作。この環境に `agent` / `cursor-agent` が無い。出力形式は SPEC の記録（`Available models`、`<slug> - <表示名>`、`Tip:`）を前提にした。
- Cursor CLI が、使えるモデルが無いときなどに案内文だけを出して exit 0 で終わるかどうか。終わる場合、解析は FR-002 のとおり各行の最初の語を slug とするため、`No models available ...` のような行から `no` というモデル名が出て、カンマ区切りの経路に入らない（偽 CLI で挙動だけ確認した）。実物がこの出力をする根拠が無いので指摘にしていない。
- bash 3.2 での実行。

## 次のアクション

- この差分に対する ichy-fix は不要。
- 変更前から失敗している `test/ichy-adr/test-parse-handoff.sh` と `test/tooling/test-skill-add-adr.sh` は別の作業で扱う。それまで AC-008 は満たせない。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
