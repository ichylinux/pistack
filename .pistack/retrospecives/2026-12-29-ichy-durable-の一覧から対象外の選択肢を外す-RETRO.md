---
title: "ichy-durable の一覧から対象外の選択肢を外す"
slug: "ichy-durable-の一覧から対象外の選択肢を外す"
session_date: 2026-12-29
date: 2026-12-29
session_id: "ichy-durable-の一覧から対象外の選択肢を外す/2026-12-29/1"
sessions:
  - "ichy-durable-の一覧から対象外の選択肢を外す/2026-12-29/1"
status: draft
---

# RETRO: ichy-durable の一覧から対象外の選択肢を外す

## 対象セッション

- slug: ichy-durable-の一覧から対象外の選択肢を外す
- セッション開始日: 2026-12-29

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 一覧の種別の絞り込みは、行を追加する箇所で行う

- 背景: `ichy-durable` の依頼なし一覧に、queue で実行できない選択肢（adr / retro / cleanup / handoff / other-request / wait）が出ていた。
- 決定: `request-menu.sh build` に `--kinds <kind,...>` を足し、行を追加する `add_row` で絞る。`ichy-autonomous` は `--kinds ask,resume,session` を使う。無指定は全種別。
- 理由: queue で実行できない選択肢を出さないため。SKILL.md 側で行を間引く案は、保存一覧の番号とずれるので却下した。
- 影響: 番号は残った行だけに1から振られ、`--save` も同じ内容になる。`ichy-mode` の一覧は変わらない。不明・空の種別と `resolve --kinds` は exit 2。残る行が無いときは `state=` 行と `prompt=free-text` を出す。

## 学び・教訓

- 番号付き一覧の表示を絞るときは、表示側で間引かず、表示と保存の両方を作る生成側で絞る。

## 再利用できるパターン

- SKILL.md に書いたコマンドは、テストでそのまま実行し、オプション（ここでは `--kinds`）を外した否定検査も置く。

## 想定外だったこと

- 期待: 関連テストがすべて pass。実際: `test/ichy-autonomous/test-durable.sh` の AC-014（サブスクのみの pool の期待値）が fail。実装時の記録では、変更を含まない HEAD の worktree でも同じ失敗だった（レビューでは HEAD を再実行していない）。次回は、この失敗を見たら HEAD でも起きるかを先に確かめる。

## 次回への申し送り

- AC-014 の失敗で test-durable.sh はそこで止まるため、それより後のケースは未確認。
- `ichy-durable` の対話の実行と、全件のテスト（CI が実行する）は未確認。
- `choose` の一覧への新しい依頼の自由記述は、`resolve` が `reprompt` を返す。変更前からの動作で、今回の範囲外。
