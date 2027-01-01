---
title: "menu resolve が解決できない答えに何も出さず終わる不具合を直す"
number: 003
date: 2027-01-01
reviewer: "agent"
target: "git diff 1f26dd2..96b2e31 (PR #98)"
scope: "SPEC 002 と実装差分の全件"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
written: yes
supersedes: []
---

# REVIEW: menu resolve が解決できない答えに何も出さず終わる不具合を直す

## 対象と範囲

- 対象: SPEC 002 と、`git diff 1f26dd2..96b2e31`（`skills/ichy-setup/scripts/ichy-models.sh`、`test/ichy-setup/test-setup-menu.sh`、ASK、SPEC）
- 範囲外: `menu resolve-list` と番号の解釈規則（差分に変更なし）
- 参照した根拠: ASK 001（Q-001）、`ichy-models.sh:28-29`（出力の契約）、`ichy-models.sh:2224-2255`（番号の解釈）、`skills/ichy-setup/SKILL.md` の手順

## 要約

判定: OK。`menu resolve` と `menu resolve-value` は、複数番号に `multiple`、それ以外の解決できない答えに `reprompt` を出して exit 1 で終わる。
SPEC は ASK の範囲と一致し、AC-001〜AC-003 を実装とテストが満たす。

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

- 既存の自動テスト: 変更した振る舞いを網羅。`test/ichy-setup/test-setup-menu.sh:147-158` が、両コマンドの `1,2` / `abc` / `0` / `99` について stdout と終了コードを確かめる。
- 実行結果（非 root の `ubuntu`、96b2e31 の一時クローン）: `./scripts/verify.sh test/ichy-setup/test-setup-menu.sh test/ichy-setup test/ichy-mode/test-request-menu.sh` は選んだ10件がすべて pass。スクリプトだけを 1f26dd2 に戻すと、追加したテストが `menu resolve '1,2' stdout (expected 'multiple', got '')` で fail するので、不具合を検出できる。
- 修正前後の比較: 両コマンドに19種類の答えを渡した。解決できる答えの出力は同じで、変わったのは、空だった exit 1 の stdout が `multiple` / `reprompt` になった点だけである。行の無い一覧では修正前後とも `reprompt` が1行出る。
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: 上記のテストが pass すること

## 良い点

- 変更が呼び出し側の2か所に限られ、`menu_parse_single_number` と `menu resolve-list` に触れていない。

## 未確認・前提

- 桁あふれする番号（`18446744073709551617`）は、両コマンドで1番として解決される。修正前後で同じ結果なので、この差分の欠陥ではない。SPEC の Q-001 が現状維持としているため、指摘にしていない。
- `menu resolve-list` は修正前後の出力を直接は比べていない。コードに変更が無いことと、既存テストの pass で確かめた。
- 全件のテストと CI の結果は確認していない。SPEC が未確認とする `test/ichy-mode/test-run-record.sh` も実行していない。

## 次のアクション

- 修正は不要。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
