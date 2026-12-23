---
title: "ichy-modeを唯一の入口にする"
number: 005
date: 2026-12-23
reviewer: "agent"
target: "2026-12-23-ichy-modeを唯一の入口にする-004-REVIEW.md の各指摘と git diff 61fcf83..821b0dd（再レビュー）"
scope: "前回 R-001 / R-002 の解消確認、fix（821b0dd）の差分、verify.sh の失敗がこのセッションの変更によるものかの判定"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
supersedes: ["2026-12-23-ichy-modeを唯一の入口にする-004-REVIEW.md"]
---

# REVIEW: ichy-modeを唯一の入口にする

## 対象と範囲

- 対象: `git diff 61fcf83..821b0dd`（`test/tooling/test-entry-points.sh`、このセッションの 001-ASK / 002-SPEC / 004-REVIEW）と、004-REVIEW の R-001 / R-002
- 範囲外: `6e8628b`（内部スキルの配布停止）と `61fcf83`（Cursor のモデル一覧）の内容。どちらも別の作業のコミット
- 参照した根拠: 001-ASK の Q-002、002-SPEC、`skills/ichy-mode/SKILL.md:3`、scratch の worktree（`a24d403` / `1021bde` / `9186a6d` / `6e8628b` / `61fcf83` / `821b0dd`）でのテスト実行

## 前回の指摘の確認

- 前回 R-001（`指摘を全部片付けて` の欠落）: wontfix として確認。001-ASK の Q-002 に「廃止を仕様として認める」の回答があり、002-SPEC の設計方針（70行目）と変更履歴に反映されている。`skills/*/SKILL.md`、README 日英、`agents/`、`shared/`、`scripts/` のどこにもこの語は残っていない。
- 前回 R-002（既存トリガー語の欠落を検出できない）: 解消。`test/tooling/test-entry-points.sh:36` の `mode_triggers` に3語があり、39行目のループで検査される。821b0dd の worktree で3語を1つずつ外すと、それぞれ exit 1 になった。`セッション完了まで進めて` を `セッション完了` に縮めても exit 1、元のままなら OK。変更前（`a24d403`）の description にあった6語のうち、廃止した1語を除く5語がすべて検査対象になった。

## 要約

判定: OK。前回の2件は決着し、fix の差分に新しい欠陥は無い。`verify.sh` は exit 1 だが、失敗する2本はどちらもこのセッションの変更が原因ではない（「未確認・前提」）。

## 指摘事項

指摘事項: なし

## テスト / UAT

- 既存の自動テスト: 網羅（今回の差分の範囲。`test/tooling/test-entry-points.sh` が既存トリガー語の欠落を検出する）
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: `bash test/tooling/test-entry-points.sh` が OK

## 良い点

- 検査語に短縮形ではなく全文を使ったため、`セッション完了` だけが残る部分的な欠落も検出できる。
- 廃止の決定が ASK、SPEC、対応ログで一致している。

## 未確認・前提

- `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` は 821b0dd で exit 1。最初の失敗で新しいテストを始めなくなるため、全92本を個別にも実行した。失敗は次の2本だけで、fix の報告と一致する。SPEC の AC-005（exit 0）は、この環境の現在の HEAD では成り立っていない。

  | コミット | test-parse-handoff.sh | test-skill-add-adr.sh |
  | --- | --- | --- |
  | `a24d403`（このセッションの前） | fail | pass |
  | `1021bde`（このセッション） | fail | pass |
  | `9186a6d`（このセッション） | fail | pass |
  | `6e8628b`（別の作業） | fail | fail |
  | `61fcf83`（別の作業） | fail | fail |
  | `821b0dd`（このセッションの fix） | fail | fail |

  - `test/ichy-adr/test-parse-handoff.sh`: このセッションより前からの失敗。`skills/ichy-adr/scripts/common.sh:277` の `[。.]?` が、この環境の awk（mawk）では `なし。` に一致しない。同じ文字列は `(。|\.)?` なら一致した。該当行は `2a6811e` で入り、`a24d403..821b0dd` の間に `skills/ichy-adr/scripts` と `test/ichy-adr` の変更は無い。gawk など、ほかの awk での結果は未確認。
  - `test/tooling/test-skill-add-adr.sh`: 直前の `9186a6d` までは通り、`6e8628b` で失敗に変わる。`6e8628b` が `.pistack/adr/skill-add.md` に ADR-003 と ADR-004 を足して4件にしたが、テスト（`test-skill-add-adr.sh:26`）は2件を期待したままである。変更前の 61fcf83 でも失敗することだけでは、61fcf83 より前にある `1021bde` と `9186a6d` を除外できないため、コミットごとに確かめた。
- 前回レポートの `verify.sh` exit 0 は、環境が違うか `6e8628b` より前の結果と考えられるが、確かめていない。
- `verify.sh --links` の外部 URL チェックは実行していない。
- ほかの未完了セッション: `cursorのモデル一覧を番号で選ぶ`（spec-pending）。

## 次のアクション

- このセッションに残る指摘は無い。
- 上の2本の失敗は、このセッションとは別の作業として扱う。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
