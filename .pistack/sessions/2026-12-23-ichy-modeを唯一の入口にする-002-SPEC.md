---
title: "ichy-modeを唯一の入口にする"
slug: "ichy-modeを唯一の入口にする"
number: 002
date: 2026-12-23
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ichy-modeを唯一の入口にする

## 1. 目的と背景

- 解決する問題: ichy-setup を除く ichy-* スキルの description と README に直接起動のトリガー・呼び出し案内が残り、ichy-mode 以外の入口を選べてしまう。ichy-ask も単独の質問の入口になっている。
- なぜ今か: ichy-mode を ichy-* の依頼の唯一の入口にし、ichy-setup だけを直接の入口として残す方針が決まったため。
- 参照した根拠: `skills/*/SKILL.md` の description、`README.md` / `README.en.md` のスキル一覧、`scripts/verify.sh`、README.en.md ADR-002。

## 2. ユーザーとユースケース

- 主な利用者: pistack を使うユーザと、依頼を振り分けるエージェント。
- 代表的なユースケース:
  1. ユーザが「実装して」「レビューして」「振り返り」「ADRにまとめる」などを依頼すると、ichy-mode が受け取る。
  2. ユーザがモデルや翻訳設定を変えるときは、ichy-setup を直接使う。
  3. ichy-ask は ichy-mode の序盤ゲートとタスクメモ経由でだけ使われ、単独の質問依頼は受け付けない。

## 3. スコープ

### やること

- ichy-mode の description を全 ichy-* 依頼の唯一の入口として更新する。
- 7 ワーカーの description から直接起動トリガーを外し、内部スキルであることを示す。
- 7 ワーカーの SKILL.md 本文に直接実行の入口ではないことを追記する。
- README.md / README.en.md のスキル一覧から、ichy-mode と ichy-setup 以外の呼び出し案内を外し、入口を明示する。
- 機械検証の回帰テストを追加し、`scripts/verify.sh` を通す。

### やらないこと

- ichy-setup の直接の入口を外すこと。
- 既存の手順・仕様・スクリプトの振る舞いを変えること。
- コミット・プッシュ。

## 4. 要件

### 機能要件

- [x] FR-001: ichy-mode の description が、実装して・仕様だけ先に・レビューして・レビューして直して・指摘に対応して・セッション完了・解決済みを掃除して・振り返り・ADRにまとめる・タスクメモ・フェーズ・未完了セッション再開を拾い、ichy-setup を除く唯一の入口だと述べる。
- [x] FR-002: ichy-adr / ichy-ask / ichy-cleanup / ichy-execute / ichy-fix / ichy-retrospective / ichy-review の description から直接起動トリガーを外し、内部スキルであることを示す。ichy-ask は PdM が序盤ゲートでインライン実行し、単独の質問は受け付けないと示す。
- [x] FR-003: 7 ワーカーの SKILL.md 本文に、直接実行の入口ではないこと（ichy-ask は単独依頼を受け付けないこと）を必要最小限で書く。
- [x] FR-004: README.md / README.en.md のスキル一覧から ichy-mode と ichy-setup 以外の呼び出し案内を外し、入口が ichy-mode と ichy-setup であると書く。見出し構造は変えない。

### 非機能要件

- [x] NFR-001: README の日本語版と英語版を同じ変更で更新する（ADR-002）。
- [x] NFR-002: スキル本文にホスト固有の語を戻さない（`HOSTS.md` 参照を維持する）。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `test/tooling/test-entry-points.sh` が、ichy-mode の description に全依頼の語と唯一の入口・ichy-setup があることを判定する。
- [x] AC-002: 同テストが、7 ワーカーの description に直接起動トリガーが無く、直接の入口ではないことと、ichy-ask のインライン実行・単独質問不接受があることを判定する。
- [x] AC-003: 同テストが、7 ワーカーの SKILL.md 本文に直接実行の入口ではないことの追記があることを判定する。
- [x] AC-004: 同テストが、README.md / README.en.md のスキル一覧の入口明示と、ichy-mode / ichy-setup 以外の呼び出し案内の不在を判定する。
- [x] AC-005: `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` が exit 0 で全チェックに通る。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-mode/SKILL.md`、`skills/ichy-adr/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-review/SKILL.md`、`README.md`、`README.en.md`、`test/tooling/test-entry-points.sh`。
- 既存パターンとの整合: description は英語で書き、既存の日本語トリガー語は ichy-mode の description に集約する。ただし「指摘を全部片付けて」は廃止し、どの description にも載せない（ASK の Q-002）。SKILL.md 本文の追記は `HOSTS.md` 参照行の直後に1段落置く。README は既存の `###` 見出しを維持し、各エントリの呼び出し案内だけを内部スキルの説明に置き換える。
- データ・API・権限: 変更なし。
- 代替案と却下理由: README の見出し構造を変える案は verify の突合と既存テストの契約に反するため却下。shared/hosts.md はホスト差分の正本であり、入口方針はホスト非依存なので変更しない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit | ichy-mode description を検査 | 全依頼語・唯一の入口・ichy-setup を含む |
| AC-002 | unit | 7 ワーカー description を検査 | 直接トリガーが無く、内部スキルと ichy-ask の扱いを示す |
| AC-003 | unit | 7 ワーカー SKILL.md 本文を検査 | 直接実行の入口ではない追記がある |
| AC-004 | unit | README 日英のスキル一覧を検査 | 入口が ichy-mode と ichy-setup で、他の呼び出し案内が無い |
| AC-005 | integration | `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` | 全チェックが通る |

- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `skills/ichy-mode/SKILL.md`、`skills/ichy-adr/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-review/SKILL.md`、`README.md`、`README.en.md`、`test/tooling/test-entry-points.sh`。
- 検証コマンドと結果: `bash test/tooling/test-entry-points.sh` pass / `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` pass（このエージェントは `ICHY_MODE_SUBAGENT=1` で起動されるため、dispatch を検査する既存テストのために外して実行。`ICHY_MODE_THINKING` は子へ継承されることがあるため外す）。
- 残課題: なし。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-23 | 002 | 初版 |
| 2026-12-23 | 002 | トリガー語「指摘を全部片付けて」の廃止を追記（ASK の Q-002） |
