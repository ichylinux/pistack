---
title: "cleanup用staffロール追加"
number: 003
date: 2026-12-05
reviewer: "agent"
target: "SPEC 002 の実装（コミット 08b6c87 の staff ロール関連部分）"
scope: "全件（FR-001〜007, NFR-001〜002, AC-001〜008）"
severity: { critical: 0, high: 0, medium: 1, low: 1, info: 0 }
status: superseded
supersedes: []
---

# REVIEW: cleanup用staffロール追加

## 対象と範囲

- 対象: `shared/hosts.md`、`skills/ichy-setup/SKILL.md`、`skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-mode/SKILL.md`（ロール対応）、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-mode/scripts/quota-fallback.sh`、対応する `test/` 4本
- 範囲外: 同コミットの RETRO 削除、`skills/ichy-cleanup/`、`skills/ichy-adr/`、`cleanup-reviews.sh`、`test-cleanup-reviews.sh` 等、`ichy-mode/SKILL.md` の cleanup 削除コミット例外の文言、別セッションの未コミット差分
- 参照した根拠: SPEC 002、ASK 001（Q-001〜Q-007）、`git show 08b6c87`

## 要約

AC-001〜AC-007 は実装とテストで満たされている。staff の6フィールド、cleanup→staff の対応、fallback の分離、docs の更新に不整合は無い。AC-008 は既存の衝突で未達。判定: 要相談（AC-008 の扱い）。

## 指摘事項

### R-001 [medium] AC-008 未達: verify.sh が exit 0 にならない
- 観点: tests
- 場所: `skills/ichy-mode/SKILL.md:54`、`scripts/verify.sh`
- 問題: `test-skill-host-drift` が失敗する（`CURSOR_SESSION_ID` が SKILL.md にある）。SPEC の AC-008 は未達のまま。
- 根拠: `bash scripts/verify.sh` を再実行して確認した。`CLAUDECODE` を外しても同じ。該当文は 0b7627e で入った既存の文で、08b6c87 の差分には無い。staff 変更が原因ではない。
- 修正案: 現状維持。AC-008 は SPEC のとおり未達として残し、衝突の解消（`test-fetch-origin.sh` と drift テストの食い違い）は別セッションで扱う。
- 確認方法: 別セッションで解消後に `bash scripts/verify.sh` が exit 0。
- 状態: fixed

### R-002 [low] テストケース不十分: ichy-models のテストが CLAUDECODE=1 で失敗する
- 観点: tests
- 場所: `test/ichy-setup/test-ichy-models.sh`（`techlead records inherit`）
- 問題: 親が Claude Code（`CLAUDECODE=1`）のとき `test-ichy-models` が `techlead_model=inherit` の検査で落ちる。`env -u CLAUDECODE` なら OK。staff 追加分は host を明示しており影響を受けない。SPEC の実装メモの「pass」は host 非依存の環境での結果である。
- 根拠: 同コマンドを両方の環境で実行して差を確認した。落ちる検査は staff 追加前から存在する techlead のケースである。
- 修正案: 現状維持。範囲外の既存問題として、別途テストで `ICHY_SETUP_HOST` を固定する。
- 確認方法: `CLAUDECODE=1 bash test/ichy-setup/test-ichy-models.sh` が OK。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的ではなく、AC-001〜007 に対して網羅。set/get/launch(pi/cursor/claude)/validate、dry-run の cfg_role、staff_fallback と reviewer_fallback の分離（cleanup が reviewer_fallback を無視）、quota-fallback の staff 受理と usage、hosts.md の表と2節、SKILL の1行を検査している。
- 追加すべき自動テスト: なし（R-002 のホスト固定のみ）。
- 自動化できない残余と理由: 実在の `models.conf` への値投入は SPEC で範囲外。
- 手動で確認する場合の手順: なし
- 合格条件: 該当なし

## 良い点

- cleanup が `reviewer_fallback` を見ない負のテストがある。
- docs・スクリプト・テストの3箇所で staff の入居条件と理由が固定されている。
- `skills/ichy-cleanup` 側の文書に reviewer 残存は無い（grep 確認）。

## 未確認・前提

- Cursor / Claude の Task 起動側のエージェント定義（`agents/*.md`）は変更不要と判断したが、モデル解決の実機確認はしていない。
- `models.conf` の値（deepseek-v4.1-flash 等）の妥当性は未確認（SPEC 範囲外）。

## 次のアクション

- R-001 と R-002 は現状維持で閉じ、別セッションに回す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-05 / R-001 / 判断: ASK 001 に R-001 の回答は無い。レポートの修正案（現状維持）ではなく、リポジトリ方針（ホスト固有トークンは HOSTS.md へ。drift テストの指示）に従って直した。ホスト固有トークンを `skills/ichy-mode/SKILL.md:54` から外し、`shared/hosts.md` に「### セッション ID」節（`CURSOR_SESSION_ID`、次に `PI_SESSION_ID`）を足した（`skills/ichy-mode/HOSTS.md` は同ファイルへの symlink）。`test/ichy-mode/test-fetch-origin.sh` の「SKILL.md に CURSOR_SESSION_ID がある」検査を `shared/hosts.md` に向けた（これが drift テストとの食い違いの正体）。HOSTS.md に `fetch-origin` を書くと既存の `lacks` 検査が落ちるため、スクリプト名は書いていない。
  - 検証: `env -u CLAUDECODE bash test/tooling/test-skill-host-drift.sh` → `test-skill-host-drift: OK`（修正前は FAIL を再現）。`env -u CLAUDECODE bash test/ichy-mode/test-fetch-origin.sh` → OK。`env -u CLAUDECODE bash test/tooling/test-hosts-doc.sh` → OK。
  - `bash scripts/verify.sh` の全体 exit 0 は未確認。同時刻に別セッションが `test/ichy-mode/test-dispatch.sh`（`shared/hosts.md` の `.pistack/sessions/` 検査）、`skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`README.md`、`test/tooling/test-docs-pistack.sh` 等を編集しており、全体実行は別の原因（test-dispatch の `hosts.md should still name .pistack/sessions/`、cleanup-reviews.sh の parse エラー）で止まった。これらは本作業の範囲外のため触っていない。
  - 触ったファイル: `skills/ichy-mode/SKILL.md`（54行目の1文）、`shared/hosts.md`（節を追加）、`test/ichy-mode/test-fetch-origin.sh`（検査先の変更）。
- 2026-12-05 / R-002 / 判断: 現状維持ではなく修正。`test/ichy-setup/test-ichy-models.sh` の `techlead` の `set --inherit` 行に `ICHY_SETUP_HOST=pi` を付け、ホストを固定した（`set` だけが CLAUDECODE で claude ホストに解決されていた）。
  - 検証: `CLAUDECODE=1 bash test/ichy-setup/test-ichy-models.sh` → `test-ichy-models: OK`。`env -u CLAUDECODE bash test/ichy-setup/test-ichy-models.sh` → OK。
  - 触ったファイル: `test/ichy-setup/test-ichy-models.sh`（1行）。
- 対応後の残 open: 0 件。全体の `verify.sh` が exit 0 になるかは、別セッションの編集が落ち着いてから再実行して確認すること（未確認）。
- コミット・プッシュはしない（commit-mode: none）。
