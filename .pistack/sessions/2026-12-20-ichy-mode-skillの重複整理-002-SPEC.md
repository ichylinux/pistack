---
title: "ichy-mode SKILLの重複整理"
slug: "ichy-mode-skillの重複整理"
number: 002
date: 2026-12-20
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ichy-mode SKILLの重複整理

## 1. 目的と背景

- 解決する問題: `skills/ichy-*/SKILL.md` に同一文の重複と、他節の例外の再列挙がある。片方だけ直すとドリフトする（ADR-008 の背景と同じ）。特に `skills/ichy-mode/SKILL.md` は「`振り返り` を選んだときはこの限りでない（子を起動し、序盤ゲートは始めず、claim は取得しない）」が6回、「他タイトルと未解決セッションは消さない」が4回、ADR 乖離時の `ichy-adr` 実行の段落が3回、自分でやるかの判断（ADR-010）が原則・手順・やらないことに3回ある。
- なぜ今か: ユーザの依頼（ichy-mode SKILLの重複整理）。
- 参照した根拠: ASK `/home/user/pistack/.pistack/sessions/2026-12-20-ichy-mode-skillの重複整理-001-ASK.md`（Q-001〜Q-004）、`docs/adr/ichy-mode.md` ADR-008 / ADR-010、`skills/ichy-*/SKILL.md`、`test/ichy-mode/`、`test/tooling/test-docs-pistack.sh`、`scripts/verify.sh`。

## 2. ユーザーとユースケース

- 主な利用者: ichy-* スキルを読むエージェントと保守者。
- 代表的なユースケース:
  1. 規則を1箇所直せば、ほかの箇所がそれを指すので矛盾しない。

## 3. スコープ

### やること

- ichy-* スキル全体の SKILL.md（Q-001）から、同一文の重複と他節の例外の再列挙を削り、正本の節を指す短い文にする。
- 残す文の言い回しを短くしてよい（Q-002）。振る舞いは変えない。
- 削った文を固定している doc テストの期待値を直し、文言を丸ごと固定している箇所は要点の語だけを見る形にゆるめる（Q-003）。

### やらないこと

- 決定的スクリプトとの契約文（スクリプト名・引数・出力形式・終了コード・正本の節）の削除。
- 振る舞いの変更、スクリプトの変更、`shared/hosts.md`（HOSTS.md の正本）の変更。
- 行数の目標（Q-004）。
- 標準パターンの表の行の書き換え（ADR-008）。

## 4. 要件

### 機能要件

- [x] FR-001: `skills/ichy-mode/SKILL.md` の `振り返り` の例外（子を起動し、序盤ゲートは始めず、claim は取得しない）は1箇所（手順の1、未完了セッションを実行する項目）にだけ全文で書く。「未完了セッション」の `choose` と `busy` は手順の1を指し、他の箇所は削るか節を指す。
- [x] FR-002: ADR 乖離時の `ichy-adr` 実行の規則は「ADR」の節だけに書き、手順と標準パターンは節を指す。
- [x] FR-003: 起動直前に自分でやるかの判断（軽い例・重い例を含む）は手順3にだけ書き、原則とやらないことは手順3を指す。
- [x] FR-004: ループ出口の `retro` と `cleanup --apply` の条件は手順5にだけ書き、標準パターンの箇条とタスク文の節は手順5を指すか、手順5に無い固有の事項だけを書く。
- [x] FR-005: 「席を外せる一言」の例外は節の中で1回だけ列挙する（ADR-008）。手順の子を起動する段は節を1回指す行だけにする。
- [x] FR-006: 他の ichy-* SKILL.md の同一文の重複（ichy-adr の横断の基準、ichy-cleanup の ASK status、ichy-retrospective の禁止事項、ichy-setup の provider 規則）を1箇所にまとめる。

### 非機能要件

- [x] NFR-001: 契約文（スクリプト名・引数・出力形式・終了コード・正本の節）は残す。
- [x] NFR-002: 振る舞いを変えない（規則を消さず、正本へ寄せるだけ）。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [ ] AC-001: `scripts/verify.sh` が pass する（Q-004）。環境要因で失敗するテストがあるときは、そのテストを除いた全テストが個別に pass し、そのテストが変更前と同じ理由で失敗することを記録する。
- [x] AC-002: 文言を丸ごと固定していた doc テストのうち、削った文に掛かるものは要点の語だけを見る形に直し、pass する。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-*/SKILL.md`、`test/ichy-mode/*.sh`、`test/tooling/test-docs-pistack.sh` など、削った文を固定するテスト。
- 既存パターンとの整合: ADR-008（正本の節を1つにし、他は節を指す）。
- データ・API・権限: なし。
- 代替案と却下理由: 行数目標を置く案は Q-004 で却下。重複再発を落とすテストを足す案は Q-003 で却下。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | `bash scripts/verify.sh` | exit 0 |
| AC-002 | unit | 期待値を直した doc テスト（test/ichy-mode/、test/tooling/） | pass |

- 自動化できない残余と理由: 振る舞いを変えていないことは、規則を削らず正本へ寄せたことのレビューで見る。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル: `skills/ichy-mode/SKILL.md`、`skills/ichy-adr/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-review/SKILL.md`、`skills/ichy-setup/SKILL.md`、`test/ichy-mode/test-leave-seat.sh`、`test/ichy-mode/test-numbered-choices.sh`、`test/ichy-mode/test-pdm-self-step.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/ichy-setup/test-pool-docs.sh`。`shared/hosts.md`（HOSTS.md の正本）は変えていない。
- ichy-mode の主な寄せ先: `振り返り` の例外の全文は手順の1、自分でやるかの判断は手順の3、ループ出口の retro / cleanup は手順の5、ADR 乖離時の `ichy-adr` は「ADR」の節、席の例外は席節の末尾の一覧（冒頭の再列挙を削除）、プールの列の読み方とホストごとの渡し方は `HOSTS.md` の「難易度でプールから選ぶ」、利用上限の報告の書き方は「報告フォーマット」。
- 検証コマンドと結果:
  - `LC_ALL=C.UTF-8 bash scripts/verify.sh` — exit 1。78 件の OK のあと、`test-quota-fallback.sh` の「a missing python3 exits 3 (expected 3, got 127)」で止まる。変更前（クリーンな HEAD）でも同じ箇所で同じ理由で止まる。原因は環境である。この環境の `rm` は `/bin/sh` のラッパーで、テストが作る最小 PATH には `sh` が無いため 127 になる。
  - 既定ロケール（POSIX）では、`test-skill-host-drift.sh` も HEAD のまま失敗する（`[^。]` がマルチバイトで働かない）。`LC_ALL=C.UTF-8` では pass する。
  - `test-quota-fallback.sh` を除く `test/*/test-*.sh` の全件を `LC_ALL=C.UTF-8` で個別に実行し、すべて pass した。`test-quota-fallback.sh` の SKILL.md 検査部（AC-011 の節）は、それだけを切り出して実行し pass した。
- 残課題: `scripts/verify.sh` 全体の pass は、`sh` を最小 PATH に含む環境（または rm がラッパーでない環境）での再確認が要る。表の行（標準パターン）と例のブロックに残る同一文は、ADR-008 に従い書き換えていない。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-20 | 002 | 初版 |
| 2026-12-20 | 002 | 初回実装。重複を正本の節へ寄せ、doc テストの期待を移した |
