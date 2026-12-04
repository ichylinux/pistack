---
title: "cleanupはgit管理下を気にしない"
slug: "cleanupはgit管理下を気にしない"
number: 002
date: 2026-12-04
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: cleanupはgit管理下を気にしない

## 1. 目的と背景

- 解決する問題: 自宅とオフィスの移動で WIP をコミットすることがあるため、ichy-cleanup が git 管理下のセッションファイルを残してしまう。
- なぜ今か: 追跡の有無が削除を止めると、コミット済みの解決済みセッションが掃除できない。
- 参照した根拠: 依頼。ASK `2026-12-04-cleanupはgit管理下を気にしない-001-ASK.md` の Q-001 / Q-002。`skills/ichy-cleanup/scripts/cleanup-reviews.sh` の `is_tracked` と `--allow-tracked`。

## 2. ユーザーとユースケース

- 主な利用者: 解決済みセッションを消す ichy-cleanup の利用者と、その手順を書く ichy-mode。
- 代表的なユースケース:
  1. git 管理下の解決済み SPEC / REVIEW / ASK を、他の削除条件を満たせばフラグなしの `--apply` で消す。
  2. 廃止した `--allow-tracked` を渡すと未知オプションで止まり、ファイルは残る。

## 3. スコープ

### やること

- 削除判定から git 追跡を外す。`--allow-tracked` はオプションごと削除する。
- 共有の保存先の一文、ichy-cleanup の手順と判定、ichy-mode の `--allow-tracked` 指示、`list-retro-targets.sh` の KEEP 分岐、`docs/adr/cleanup.md` ADR-002 の当該語を、この挙動に合わせる。
- `skills/ichy-retrospective/SKILL.md` の対象条件と `docs/adr/retrospective.md` ADR-004 の決定・影響文を、追跡を削除条件にしない形に合わせる。
- 対応する自動テストを更新する。

### やらないこと

- 未解決、spec only、未レビューの新しい SPEC、RETRO 未保存、`--keep-latest`、`--keep-superseded`、閉じていないフェンスの扱い。
- `git add` / `git commit` / `git checkout`。削除方法を `rm` 以外に変えること。
- RETRO 本文。ADR-002 の当該語と ADR-004 の決定・影響文以外。
- 範囲外のスキルと無関係なリファクタ。

## 4. 要件

### 機能要件

- [x] FR-001: git 管理下の SPEC / REVIEW / ASK も、他の削除条件を満たせば削除する。追跡を理由に KEEP しない。
- [x] FR-002: `--allow-tracked` は受け付けない。渡すと既存の未知オプションと同じく stderr に `unknown option: --allow-tracked` を出し、exit 1 で、ファイルは消さない。
- [x] FR-003: 未解決、spec only、未レビューの新しい SPEC、一致する RETRO が無い、`--keep-latest` の最新1件、`--keep-superseded`、閉じていないフェンスは、追跡の有無にかかわらず今までどおり残す。
- [x] FR-004: 削除は `rm` のみ。cleanup は `git add` / `git commit` / `git checkout` をしない。RETRO ファイルは消さない。
- [x] FR-005: 6つの SKILL.md（ichy-cleanup / ichy-review / ichy-execute / ichy-ask / ichy-fix / ichy-mode）の保存先の一文は同じで、git 管理下かどうかを削除条件にしない、と書く。`--allow-tracked` は書かない。
- [x] FR-006: `list-retro-targets.sh` は `no RETRO for this session; run ichy-retrospective first` の KEEP を蒸留対象のまま読む。`tracked by git` の KEEP は読まない。
- [x] FR-007: `docs/adr/cleanup.md` ADR-002 から `--allow-tracked` を外す。`--force` は書かない、は残す。ADR-002 の他の文は変えない。
- [x] FR-008: `docs/adr/retrospective.md` ADR-004 の決定は、`DELETE` 行と `no RETRO` の `KEEP` 行の両方を列挙対象と書く。影響文も同じ。`test/tooling/test-docs-pistack.sh` が決定行と SPEC のスコープを固定する。

### 非機能要件

- [x] NFR-001: bash 3.2 で動く（連想配列と bash 4 の大文字小文字展開を使わない）。
- [x] NFR-002: 追跡の判定に git を呼ばない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: 一致する RETRO がある git 管理下の解決済み REVIEW は、フラグなしの `--apply` で消え、出力に `tracked by git` は無い。RETRO は残り、`git rev-parse HEAD` は変わらない。
- [x] AC-002: 同じ条件のファイルに `--allow-tracked --apply` を渡すと exit 1、stderr は `unknown option: --allow-tracked`、ファイルは残る。`--help` に `--allow-tracked` は無い。
- [x] AC-003: git 管理下の SPEC と、その後にできた未追跡の解決済み REVIEW は、一致する RETRO があるとき `--apply` で両方消える。git 管理下の解決済み ASK も、同じセッションの REVIEW と一緒に消える。
- [x] AC-004: git 管理下でも、未解決 REVIEW、SPEC のみ、一致する RETRO が無い解決済み REVIEW は残る。理由はそれぞれ未解決、`spec only; no REVIEW in session`、`no RETRO for this session; run ichy-retrospective first` であり、`tracked by git` ではない。
- [x] AC-005: `cleanup-reviews.sh` に `--allow-tracked`、`is_tracked`、`git -C` は無い。
- [x] AC-006: 6つの SKILL.md が同じ保存先の一文を持ち、その文は git 管理下かどうかを削除条件にしない、と書き、どのファイルにも `--allow-tracked` は無い。ichy-mode の手順とタスク文にも `--allow-tracked` は無い。
- [x] AC-007: `list-retro-targets.sh` は `tracked by git` を分岐に持たず、`no RETRO for this session` の分岐は残る。git 管理下で RETRO が無い解決済みセッションは TARGET になり、cleanup の理由は no RETRO である。must-fix が open の追跡セッションは TARGET にならない。git 管理下で一致する RETRO がある解決済みセッションは DELETE であり TARGET である。
- [x] AC-008: `docs/adr/cleanup.md` の ADR-002 に `--allow-tracked` は無く、`--force` は書かない、は残る。
- [x] AC-009: `test/tooling/test-docs-pistack.sh` が ADR-004 の決定行（`no RETRO` の `KEEP` も読む、決定に `DELETE` 行だけ、が無い）と、SPEC 002 の「やらないこと」に ADR-004 の決定・影響文の除外があることを固定する。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-review/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`docs/adr/cleanup.md`、`docs/adr/retrospective.md`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/tooling/test-docs-pistack.sh`。
- 既存パターンとの整合: 未知オプションは既存の `--*` 分岐（exit 1 と usage）。KEEP 理由の優先順は追跡の分岐を抜くだけ。共有の一文は `test-docs-pistack.sh` の `canonical` で揃える。
- データ・API・権限: 削除は作業ツリーの `rm`。git の索引は触らない。
- 代替案と却下理由: `--allow-tracked` を残して無視する案は、Q-001 の回答がオプションごと削除であるため却下した。ADR 全体の書き換えは、Q-002 が当該語だけであるため却下した。
- 前提: Q-001 はオプションごと削除し、渡したときは未知オプションで exit 1。Q-002 は ADR-002 の当該語だけを直す。他の KEEP 理由と削除コマンドは変えない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 追跡済み解決 REVIEW を `--apply` | 削除、HEAD 不変、RETRO 残存 |
| AC-002 | integration | `--allow-tracked` と `--help` | exit 1 と usage からフラグが消える |
| AC-003 | integration | 追跡 SPEC と未追跡 REVIEW、追跡 ASK | セッションごと削除 |
| AC-004 | integration | 追跡でも未解決 / spec only / RETRO 無し | 従来の理由で残す |
| AC-005 | unit | スクリプト本文 | git 呼び出しとフラグが無い |
| AC-006 | unit | 6 SKILL と ichy-mode の手順 | 同じ一文、フラグ無し |
| AC-007 | integration | list-retro-targets | no RETRO 分岐だけ、追跡は TARGET 判定を変えない |
| AC-008 | unit | ADR-002 | 当該語だけ消える |
| AC-009 | unit | test-docs-pistack | ADR-004 決定行と SPEC スコープ |

- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-review/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`skills/ichy-retrospective/SKILL.md`、`docs/adr/cleanup.md`、`docs/adr/retrospective.md`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/tooling/test-docs-pistack.sh`
- 検証コマンドと結果: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` — pass（verify: all checks passed）。親の `ICHY_MODE_SUBAGENT=1` のままの `bash scripts/verify.sh` は、dispatch がネストを拒否して exit 4 になる。
- 残課題: なし。ADR-004 の影響文は、`DELETE` に加え `no RETRO` の `KEEP` も蒸留対象として読む、に直した。`skills/ichy-retrospective/SKILL.md` の対象条件も同じである。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-04 | 002 | 初版 |
| 2026-12-04 | 002 | 初回実装。status を implemented にした |
| 2026-12-04 | 002 | ADR-004 の影響文を、`DELETE` に加え `no RETRO` の `KEEP` も蒸留対象として読む、に直した。`skills/ichy-retrospective/SKILL.md` の対象条件も同じにした |
| 2026-12-05 | 002 | ichy-fix R-001 / R-002。ADR-004 決定行の追随、スコープ（やること・やらないこと・FR-008 / AC-009・設計方針）を実装と整合 |
