---
title: "ichy-modeを唯一の入口にする"
number: 004
date: 2026-12-23
reviewer: "agent"
target: "2026-12-23-ichy-modeを唯一の入口にする-002-SPEC.md と未コミット差分（再レビュー）"
scope: "SPEC の受け入れ基準と未コミット差分（skills/ichy-*/SKILL.md、README.md、README.en.md、test/tooling/test-entry-points.sh）の全件、および 003-REVIEW.md の各指摘の解消確認"
severity: { critical: 0, high: 0, medium: 2 }
status: superseded
supersedes: ["2026-12-23-ichy-modeを唯一の入口にする-003-REVIEW.md"]
---

# REVIEW: ichy-modeを唯一の入口にする

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-23-ichy-modeを唯一の入口にする-002-SPEC.md`、`skills/ichy-adr/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-review/SKILL.md`、`README.md`、`README.en.md`、`test/tooling/test-entry-points.sh`
- 範囲外: なし（`session-scope.sh --slug` の `in` 行と一致）
- 参照した根拠: `git diff`、`git show HEAD:skills/*/SKILL.md`、前回レポート `2026-12-23-ichy-modeを唯一の入口にする-003-REVIEW.md` とその対応ログ、`bash test/tooling/test-entry-points.sh`（OK）、`ICHY_MODE_THINKING=medium env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh`（exit 0、`verify: all checks passed`）

## 前回の指摘の確認

- 前回 R-001（旧ワーカーの日本語トリガー語の移設漏れ）: 移設漏れ自体は解消した。6 ワーカーの旧トリガー語はすべて `skills/ichy-mode/SKILL.md:3` に含まれる。ichy-ask の4語は ASK Q-001 の回答どおり追加されていない。ただし fix の書き換えで、もともと ichy-mode にあった `指摘を全部片付けて` が description から落ちた（下の R-001）。
- 前回 R-002（トリガー移設漏れと再混入を検出できないテスト）: 解消。`test/tooling/test-entry-points.sh` が旧ワーカー語の ichy-mode 集約、7 ワーカー description の旧語と `Use when` / `Use for` / `Use to` / `Use after` / `Use if` 等の再混入を検査している。ただし既存 ichy-mode トリガー語の保存は検査しておらず、下の R-001 の回帰を検出できなかった（下の R-002）。
- 前回 R-003（AC-005 の検証コマンドが `ICHY_MODE_THINKING` を継承して失敗）: 解消。SPEC の AC-005（65行目）、テスト計画（82行目）、実装メモ（94行目）が `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` に修正され、`ICHY_MODE_THINKING=medium` の状態で exit 0 を確認した。

## 要約

要修正: fix が ichy-mode の既存トリガー語 `指摘を全部片付けて` を落とした回帰と、その欠落を検出できないテストの2件（すべて medium）。前回 R-001〜R-003 は解消または一部解消。

## 指摘事項

### R-001 [medium] fix が ichy-mode の既存トリガー語「指摘を全部片付けて」を落とした
- 観点: correctness
- 分類: 回帰（fix 由来）
- 場所: skills/ichy-mode/SKILL.md:3
- 問題: 前回 R-001 の修正で ichy-mode の description を書き換えた際、修正前の description にあった `指摘を全部片付けて` が削除され、他のどのスキルの description にも残っていない。SPEC の設計方針「既存の日本語トリガー語は ichy-mode の description に集約する」に反する。
- 失敗シナリオ: ユーザが従来のトリガー語「指摘を全部片付けて」で依頼する → ichy-mode を含むどの SKILL.md の description にもその語が無いため、スキル選択の手掛かりが減り、ichy-mode が呼ばれずに通常応答や別スキルになる。
- 根拠: `git show HEAD:skills/ichy-mode/SKILL.md:3` に `(実装して, 新機能を作って, レビューして直して, 指摘を全部片付けて, セッション完了まで進めて, PdMとして回して)` があった。fix の差分で `skills/ichy-mode/SKILL.md:3` が書き換わり、`指摘を全部片付けて` は消えている（対応ログの触ったファイルは `skills/ichy-mode/SKILL.md`）。現行の全 description を検索しても存在しない。
- 修正案: `skills/ichy-mode/SKILL.md:3` の review and fix の語群に `指摘を全部片付けて` を戻す。
- 確認方法: `awk '/^description: /' skills/*/SKILL.md | grep -F '指摘を全部片付けて'` が ichy-mode で1件ヒットし、`bash test/tooling/test-entry-points.sh` が OK になること（下の R-002 の語追加後）。
- 状態: wontfix

### R-002 [medium] テストケース不十分: 既存 ichy-mode トリガー語の欠落を検出できない
- 観点: tests
- 分類: 新規（fix と無関係）
- 場所: test/tooling/test-entry-points.sh:26-33
- 問題: ichy-mode description の検査語（`worker_triggers` と最初の `for word`）は旧ワーカーの語と FR-001 の語だけで、修正前から ichy-mode にあった `指摘を全部片付けて` / `新機能を作って` / `セッション完了まで進めて` / `PdMとして回して` を検査していない。既存トリガー語が消えてもテストが pass する。
- 失敗シナリオ: fix が `指摘を全部片付けて` を description から落とした現状（R-001）でも `bash test/tooling/test-entry-points.sh` は OK で、回帰がすり抜ける。今後 `新機能を作って` や `PdMとして回して` を消しても同様に pass する。
- 根拠: `test/tooling/test-entry-points.sh:26-33` の検査語一覧に上記の語が無い。実際に R-001 の欠落状態で `test-entry-points: OK` になることを確認した。
- 追加する自動テスト: unit（`test/tooling/test-entry-points.sh`）。ichy-mode の description に修正前から存在したトリガー語（`指摘を全部片付けて`、`新機能を作って`、`セッション完了まで進めて`、`PdMとして回して`）がすべて含まれることを検査し、いずれか1語でも消すと fail するようにする。
- 自動化できない残余と理由: なし。
- 手動で確認する場合は: なし（語を1つ消して fail、戻して OK を確認する）。
- 確認方法: 上記の語を1つずつ description から一時的に外すと `bash test/tooling/test-entry-points.sh` が fail し、戻すと OK になること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（`test/tooling/test-entry-points.sh` が AC-001〜AC-004 を判定し、`./scripts/verify.sh` が回帰を検査する。R-002 のとおり既存 ichy-mode トリガー語の保存は未検査）
- 追加すべき自動テスト: unit（`test/tooling/test-entry-points.sh`）で、既存 ichy-mode トリガー語の保存を検査する。integration の AC-005 は既存の `verify.sh` 実行で確認済み。
- 自動化できない残余と理由: なし（静的検査とシェルテストで自動化できる）
- 手動で確認する場合の手順: なし
- 合格条件: `bash test/tooling/test-entry-points.sh` が OK、`ICHY_MODE_THINKING=medium env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` が exit 0

## 良い点

- 前回 R-001 の移設漏れは、旧 6 ワーカーのトリガー語を ichy-mode description に集約して解消している（ichy-ask の4語は ASK の判断どおり追加していない）。
- 前回 R-002 のテストは、旧ワーカー語の再混入と `Use for` 等の直接トリガー形式を検出できるようになっている。
- 前回 R-003 の検証コマンドは SPEC の3箇所とも修正され、`ICHY_MODE_THINKING=medium` の子環境でも `verify.sh` が exit 0 で通った。
- 7 ワーカーの SKILL.md 本文への内部スキル注記と README 日英の入口明示は前回から維持されている。

## 未確認・前提

- `verify.sh --links` の外部 URL チェックは実行していない（`--links` 指定なしの全チェックは exit 0）。
- `README.md` / `README.en.md` の未コミット差分には Claude Code のタイトル表示に関する記述変更も含まれるが、本セッションの SPEC の範囲外の内容として欠陥は確認しなかった。
- 他に未完了セッションはない（`pick-resume-session.sh` は `no open session`）。

## 次のアクション

- R-001 の回帰は fix では直さず、ichy-mode が周を止めて判断する。R-002 のテスト追加と合わせて修正し、再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-23 R-001（ユーザの判断）

- 対応: wontfix。トリガー語「指摘を全部片付けて」の廃止を仕様として認める（ASK の Q-002）。語は戻さない。
- 触ったファイル: SPEC の設計方針と変更履歴（コードは変更なし）

### 2026-12-23 R-002

- 対応: fixed。`mode_triggers`（`新機能を作って`、`セッション完了まで進めて`、`PdMとして回して`）を追加し、ichy-mode の description に全語があることを検査する。`指摘を全部片付けて` は廃止したため検査しない（ASK の Q-002）。
- 検証: 3語を1つずつ description から外すと `bash test/tooling/test-entry-points.sh` が fail（exit 1）、戻すと OK。`セッション完了まで進めて` を `セッション完了` に縮めた場合も fail。
- 検証: `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` は exit 1。`test/ichy-adr/test-parse-handoff.sh` の失敗で止まる。全テストを個別に実行すると `test/tooling/test-skill-add-adr.sh`（ADR は4件、テストの期待は2件）も失敗し、ほかは通る。2本とも変更前のコミット 61fcf83 でも同じ失敗になり、この修正とは無関係。
- 触ったファイル: `test/tooling/test-entry-points.sh`
- 追加発見: 上の2本の既存の失敗は範囲外のため直していない。
