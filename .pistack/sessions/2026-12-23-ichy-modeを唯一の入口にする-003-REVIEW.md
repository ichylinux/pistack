---
title: "ichy-modeを唯一の入口にする"
number: 003
date: 2026-12-23
reviewer: "agent"
target: "2026-12-23-ichy-modeを唯一の入口にする-002-SPEC.md と未コミット差分"
scope: "SPEC の受け入れ基準と未コミット差分（skills/ichy-*/SKILL.md、README.md、README.en.md、test/tooling/test-entry-points.sh）の全件"
severity: { critical: 0, high: 0, medium: 3 }
status: superseded
supersedes: []
---

# REVIEW: ichy-modeを唯一の入口にする

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-23-ichy-modeを唯一の入口にする-002-SPEC.md`、`skills/ichy-adr/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-review/SKILL.md`、`README.md`、`README.en.md`、`test/tooling/test-entry-points.sh`
- 範囲外: なし（`session-scope.sh --slug` の `in` 行と一致）
- 参照した根拠: git diff、git show HEAD の旧 description、`scripts/verify.sh` の実行結果、`test/ichy-mode/test-dispatch.sh`

## 要約

要修正: 既存の日本語トリガー語の移設漏れ、それを検出できないテスト、子環境で失敗する AC-005 検証コマンドの3件（すべて medium）。

## 指摘事項

### R-001 [medium] 既存の日本語トリガー語が ichy-mode に集約されていない
- 観点: consistency
- 場所: skills/ichy-mode/SKILL.md:3（削除元は skills/ichy-adr/SKILL.md:3、skills/ichy-cleanup/SKILL.md:3、skills/ichy-execute/SKILL.md:3、skills/ichy-fix/SKILL.md:3、skills/ichy-retrospective/SKILL.md:3、skills/ichy-review/SKILL.md:3）
- 問題: SPEC の設計方針「既存の日本語トリガー語は ichy-mode の description に集約する」に反し、6 ワーカーの description から削除した日本語トリガー語の大半が ichy-mode の description に移されていない。ichy-mode にあるのは FR-001 の列挙語だけで、`ADRにして` / `ADRにまとめて` / `決定をドキュメントに` / `解決済みのレビュー結果を削除` / `レビュー結果を掃除` / `古いレビューレポートを片付けて` / `仕様を起こして` / `レビュー対応` / `指摘を直して` / `レトロスペクティブ` / `学びを残して` / `決定を残して` / `コードレビュー` / `設計レビュー` / `ドキュメントレビュー` がどこにも残っていない。ichy-ask の `質問して` など4語を消したのは ASK Q-001 の回答どおり意図的だが、他 6 スキルの語は移設対象である。
- 失敗シナリオ: ユーザが「ADRにして」「レトロスペクティブ」「仕様を起こして」「コードレビュー」のような従来のトリガー語で依頼する → ワーカー側 description にはもう無く、ichy-mode 側にも無いため、スキル選択の手掛かりが減り、ichy-mode が呼ばれず通常応答や別スキルになる。
- 根拠: 旧 description は `git show HEAD:skills/<name>/SKILL.md` の3行目に上記の語を持っていた。新しい `skills/ichy-mode/SKILL.md:3` には FR-001 の語（実装して、仕様だけ先に、レビューして、レビューして直して、指摘に対応して、セッション完了、解決済みを掃除して、振り返り、ADRにまとめる、タスクメモ、フェーズ、未完了セッション）しかない。
- 修正案: ichy-ask の単独質問系トリガー（質問して、聞き出して、インタビューして、要件を確認したい）は追加せず、上記の他 6 スキルの既存トリガー語を `skills/ichy-mode/SKILL.md` の description に追記する。
- 確認方法: ichy-mode の description に上記の語が含まれ、7 ワーカーの description には含まれないことを確認する。
- 状態: fixed

### R-002 [medium] テストケース不十分: description のトリガー移設漏れと再混入を捕捉できない
- 観点: tests
- 場所: test/tooling/test-entry-points.sh:26-38
- 問題: ichy-mode description の検査は FR-001 の語の存在だけを見て、ワーカー description の負の検査は `Use when` / `Use before` / `or when asked` の3文字列の不在だけを見る。そのため既存トリガー語が移設されずに消えても（R-001 の状態）、ワーカー description に `Use for review (レビューして)` のような別形式の直接トリガーが再混入しても pass する。
- 失敗シナリオ: R-001 の移設漏れがある現状のまま全テストが pass する。さらに、将来だれかが `skills/ichy-review/SKILL.md:3` に `Use for code review (コードレビュー)` を足しても、禁止3文字列に当たらないので test-entry-points.sh は pass し、直接起動トリガーの復活を検出できない。
- 根拠: test/tooling/test-entry-points.sh:37 の `case` は3文字列だけ、28-33 行の `for word` は FR-001 の語だけを検査している。実際に R-001 の語の欠落状態で全テストが通っている。
- 修正案: 旧ワーカー description の日本語トリガー語を一覧にして、ichy-ask の4語を除く語が ichy-mode description に含まれること、7 ワーカー description に旧トリガー語（ichy-ask は4語を含む）と `Use for` / `Use to` 等の依頼トリガーが含まれないことを検査する。
- 確認方法: test-entry-points.sh に語の検査を追加し、いずれかの語を消す／ワーカーへ足すと fail することを確認する。`bash test/tooling/test-entry-points.sh` が通ることも確認する。
- 状態: fixed

### R-003 [medium] AC-005 の検証コマンドが ICHY_MODE_THINKING を継承して失敗する
- 観点: correctness
- 場所: .pistack/sessions/2026-12-23-ichy-modeを唯一の入口にする-002-SPEC.md:65、:82、:94（関連: test/ichy-mode/test-dispatch.sh:128-136）
- 問題: AC-005 と実装メモの検証コマンドは `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` で、外すのは `ICHY_MODE_SUBAGENT` だけである。ichy-mode の子は PdM が選んだエフォートとして `ICHY_MODE_THINKING` を環境に持つことがあり、その状態では既存の `test/ichy-mode/test-dispatch.sh` が `ICHY_MODE_THINKING` を優先して `review inherits the parent effort` で失敗する。
- 失敗シナリオ: PdM がエフォートを指定して子を起動する → 子が AC-005 のコマンドをそのまま実行する → `ICHY_MODE_THINKING` が残っているため `test/ichy-mode/test-dispatch.sh` が exit 1 し、`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が exit 0 にならない（このレビュー実行では `ICHY_MODE_THINKING=medium` で実際に同じ失敗を再現した）。
- 根拠: `ICHY_MODE_THINKING=medium env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は `test-dispatch: FAIL: review inherits the parent effort` で失敗し、`env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` は `verify: all checks passed` で通った。`HOSTS.md` は子に `ICHY_MODE_THINKING` を渡すとしている。
- 修正案: SPEC の AC-005、テスト計画の AC-005 行、実装メモの検証コマンドを `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` に直す（`test-dispatch.sh` を直す案は既存テストの変更なので今回のスコープ外）。
- 確認方法: `ICHY_MODE_THINKING=medium env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` が exit 0 になること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（新規の `test/tooling/test-entry-points.sh` が AC-001〜AC-004 を判定し、既存の `./scripts/verify.sh` が回帰を検査する。ただし R-002 のとおり description のトリガー移設と再混入は検出できない）
- 追加すべき自動テスト: unit（test/tooling/test-entry-points.sh）で、旧日本語トリガー語が ichy-mode description に集約されていること、7 ワーカーの description に直接トリガー語や `Use for` 形式が無いことを検査する。integration は `ICHY_MODE_THINKING` を設定した環境でも AC-005 のコマンドが通ること。
- 自動化できない残余と理由: なし（すべて静的検査とシェルテストで自動化できる）
- 手動で確認する場合の手順: なし
- 合格条件: 上記の自動テストと AC-005 の検証コマンドが exit 0

## 良い点

- 7 ワーカーの description から直接起動トリガーが除かれ、内部スキルであることが明示されている。
- 7 ワーカーの SKILL.md 本文に内部スキルの注記が追加され、`HOSTS.md` 参照行の直後で既存の構成と整合している。
- README の日英が同じ変更で更新され、見出し構造を維持している（NFR-001、NFR-002）。
- ichy-mode の SKILL.md から `ichy-adr` の直接実行を許す記述が除かれ、一覧経由と依頼経由の両方が `ichy-mode` に閉じている。

## 未確認・前提

- `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` が exit 0 で全チェックに通ることは確認した。`--links` の外部 URL チェックは実行していない。
- 他に未完了セッションはない（`.pistack/sessions/` は本セッションの ASK / SPEC / REVIEW のみ）。

## 次のアクション

- R-001〜R-003 を修正し、再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-23 R-001: `skills/ichy-mode/SKILL.md` の description に、旧 6 ワーカーから削除した日本語トリガー語（ADRにして / ADRにまとめて / 決定をドキュメントに / 解決済みのレビュー結果を削除 / レビュー結果を掃除 / 古いレビューレポートを片付けて / 機能を作って / 仕様を起こして / レビュー対応 / 指摘に対応 / 指摘を直して / レトロスペクティブ / 学びを残して / 決定を残して / コードレビュー / 設計レビュー / ドキュメントレビュー）を追記。ichy-ask の4語は追加せず。検証: `bash test/tooling/test-entry-points.sh` -> OK。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-23 R-002: `test/tooling/test-entry-points.sh` に、旧トリガー語の ichy-mode 集約検査、7 ワーカー description の旧トリガー語（ichy-ask は4語を含む）と `Use for` / `Use to` / `Use after` / `Use if` 等の直接トリガー不在検査を追加。一時的に語を消す／ワーカーへ足すと fail することを確認し、復元後に `bash test/tooling/test-entry-points.sh` -> OK。触ったファイル: `test/tooling/test-entry-points.sh`
- 2026-12-23 R-003: `002-SPEC.md` の AC-005、テスト計画 AC-005 行、実装メモの検証コマンドを `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` に修正。検証: `ICHY_MODE_THINKING=medium env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` -> `verify: all checks passed`（初回は高負荷で `test-number-lock.sh` が 15 秒制限超過、単独再実行と全体再実行で pass）。触ったファイル: `.pistack/sessions/2026-12-23-ichy-modeを唯一の入口にする-002-SPEC.md`
