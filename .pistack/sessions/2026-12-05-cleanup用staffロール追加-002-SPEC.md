---
title: "cleanup用staffロール追加"
slug: "cleanup用staffロール追加"
number: 002
date: 2026-12-05
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: cleanup用staffロール追加

## 1. 目的と背景

- 解決する問題: `cleanup` のモデルが `reviewer` と同じ設定を使っている。判断がスクリプト側にある cleanup を、汎用ロール `staff` の設定で起動できるようにする。
- なぜ今か: `review` と `cleanup` が `reviewer` に同居しており、cleanup だけ安いモデルに落とせない。
- 参照した根拠: `.pistack/sessions/2026-12-05-cleanup用staffロール追加-001-ASK.md`（Q-001〜Q-007）、`skills/ichy-setup/SKILL.md`、`skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-mode/scripts/quota-fallback.sh`、`shared/hosts.md`

## 2. ユーザーとユースケース

- 主な利用者: pistack の PdM（ichy-mode）と、ロール設定を行う人（ichy-setup）
- 代表的なユースケース:
  1. `cleanup` を起動すると `staff` の provider / model / effort（またはホスト固有 slug）と `staff_fallback` が使われ、`review` は `reviewer` のままである。
  2. `ichy-models.sh` の `set` / `get` / `show` / `launch` / `validate` が `staff` の6フィールドを扱う。

## 3. スコープ

### やること

- ロール `staff` を追加する。汎用ロールであり、最初の住人は `cleanup` だけである。
- ステップ対応を `cleanup` → `staff` に変える。`review` は `reviewer` のままである。
- `staff_provider` / `staff_model` / `staff_thinking` / `staff_cursor_model` / `staff_claude_model` / `staff_fallback` を既存の set / get / show / launch / validate で扱えるようにする。
- `ichy-setup/SKILL.md` に入居条件を1行書く。判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ。
- 同じ staff 行に、cleanup を載せる理由を1行書く。cleanup は不可逆削除と削除コミットを行うため、軽い作業ではなく、判断がスクリプト側にあるので staff に載せる。
- 質問順は `pdm` → `implementer` → `reviewer` → `techlead` → `staff`。
- 既存4ロールの意味と設定値は変えない。
- PdM が後で `ichy-models.sh set` する staff の値は次のとおりである。pi は `commandcode/deepseek/deepseek-v4.1-flash`、thinking は `medium`。cursor は `composer-2.5-fast`。claude は `haiku`。

### やらないこと

- `models.conf` を書くこと。上の値の投入は PdM が行う。provider と model への分割もこの実装では行わない。
- `docs/adr` を書くこと。
- `review` を `staff` に移すこと。`retro` や `fix` のロールを変えること。
- 既存4ロールの設定値を変えること。
- 別セッション（`セッションslug上限を40文字に`）の未コミット差分を変更・巻き戻しすること。
- コミットとプッシュ（`scripts/commit-mode.sh` は `none`）。

## 4. 要件

### 機能要件

- [x] FR-001: ロール名 `staff` を `ichy-models.sh` の `ROLES` に足し、`set` / `get` / `show` / `launch` / `validate` と usage・不明ロールのエラーが `staff` を受理する。フィールドは `provider` / `model` / `thinking` / `cursor_model` / `claude_model` / `fallback`。
- [x] FR-002: `dispatch.sh` は `cleanup` の設定ロールを `staff` にする。`review` は `reviewer`、`execute` / `fix` は `implementer`、`retro` は `techlead` のまま。冒頭コメントの対応も同じ。
- [x] FR-003: `quota-fallback.sh` の `--role` は `pdm|implementer|reviewer|techlead|staff` を受理し、usage と不明ロールのエラーにその許容値を出す。`cleanup` の代替列は `staff_fallback`。
- [x] FR-004: `shared/hosts.md` のステップ表で `cleanup` のロールは `staff`。モデル解決の記述と利用上限の fallback 対応も `cleanup` は `staff`、`review` は `reviewer`。
- [x] FR-005: `ichy-mode/SKILL.md` のロール対応は `cleanup` → `staff`、`review` → `reviewer`。
- [x] FR-006: `ichy-setup/SKILL.md` のロール表・description・質問順を `staff` に更新する。入居条件の1行と、cleanup を staff に載せる理由の1行を staff 行に書く。
- [x] FR-007: PdM が後で入れる staff の値は、pi = `commandcode/deepseek/deepseek-v4.1-flash`、thinking `medium`、cursor = `composer-2.5-fast`、claude = `haiku`。この実装は `models.conf` に書かない。

### 非機能要件

- [x] NFR-001: 既存4ロールの設定キーと解決順は変えない。未設定の `staff` は他ロールへフォールバックせず親を継承する。
- [x] NFR-002: テストは既存の書き方に合わせ、追加は `staff` の往復と `cleanup` → `staff` の対応に限る。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `ichy-models.sh show` が `staff` を出す。`set staff` で `provider` / `model` / `thinking` / `cursor_model` / `claude_model` / `fallback` を一時設定に書き、`get` と `launch`（pi / cursor / claude）と `validate` がそれを読む。不明ロールは exit 2 のまま。
- [x] AC-002: `dispatch.sh cleanup --dry-run` の `cfg_role` は `staff` で、`staff_*` の provider / model / thinking を argv に載せる。`review` の `cfg_role` は `reviewer` のまま。
- [x] AC-003: `staff_fallback` があり子 stderr が終端パターンに一致するとき、`cleanup` は exit 5 かつ `dispatch: usage limit`。`reviewer_fallback` だけでは `cleanup` は利用上限にしない。`review` は `reviewer_fallback` のまま。
- [x] AC-004: `quota-fallback.sh select --role staff` は不明ロールにならない。`--role` の usage と不明ロールのエラーに `staff` がある。
- [x] AC-005: `shared/hosts.md` のステップ表に `| `cleanup` | `staff` | `ichy-cleanup` |` がある。モデル解決の節と利用上限の節に `cleanup` は `staff` がある。
- [x] AC-006: `ichy-setup/SKILL.md` の staff 行に「判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ」と「cleanup は不可逆削除と削除コミットを行うため、軽い作業ではなく、判断がスクリプト側にある」がある。質問順に `staff` がある。
- [x] AC-007: `ichy-mode/SKILL.md` のロール対応に `cleanup` → `staff` があり、`review` / `cleanup` → `reviewer` は無い。
- [ ] AC-008: `bash scripts/verify.sh` が exit 0。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-setup/SKILL.md`、`skills/ichy-setup/scripts/ichy-models.sh`、`shared/hosts.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-mode/scripts/quota-fallback.sh`、対応するテスト。
- 既存パターンとの整合: ロール追加は `ROLES` とステップ→ロールの case に足す。フィールド名は `<role>_<field>` のまま。`HOSTS.md` は `shared/hosts.md` への symlink なので正本だけを変える。
- データ・API・権限: 新しい設定キーは `staff_provider` / `staff_model` / `staff_thinking` / `staff_cursor_model` / `staff_claude_model` / `staff_fallback`。実ファイル `models.conf` は作らない。
- 代替案と却下理由: cleanup 専用のロール名は ASK で却下。`docs/adr` への入居条件の記載は、正典の書き手が ichy-adr であるためこの変更では行わない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit | `test/ichy-setup/test-ichy-models.sh` で staff の show / set / get / launch / validate | 6フィールドが往復し、validate が ok |
| AC-002 | unit | `test/ichy-mode/test-dispatch.sh` の dry-run | cleanup は `cfg_role=staff`、review は `reviewer` |
| AC-003 | unit | 同ファイルの fallback マッピング | cleanup は `staff_fallback` だけを見る |
| AC-004 | unit | `test/ichy-mode/test-quota-fallback.sh` | `--role staff` が exit 2 の unknown role にならない |
| AC-005 | unit | `test/tooling/test-hosts-doc.sh` と `test/ichy-mode/test-quota-fallback.sh` | ステップ表と両節に staff 対応がある |
| AC-006 | unit | `test/ichy-setup/test-ichy-models.sh` が SKILL の staff 行を固定 | 入居条件と cleanup の理由がある |
| AC-007 | unit | `test/ichy-mode/test-dispatch.sh` が ichy-mode のロール対応を固定 | `cleanup` → `staff` |
| AC-008 | integration | `bash scripts/verify.sh` | exit 0 |

- 自動化できない残余と理由: 実在の `models.conf` への値の投入は PdM の `ichy-models.sh set` であり、この実装の対象外。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `skills/ichy-setup/SKILL.md`、`skills/ichy-setup/scripts/ichy-models.sh`、`shared/hosts.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-mode/scripts/quota-fallback.sh`、`test/ichy-setup/test-ichy-models.sh`、`test/ichy-mode/test-dispatch.sh`、`test/ichy-mode/test-quota-fallback.sh`、`test/tooling/test-hosts-doc.sh`
- 検証コマンドと結果: `bash test/ichy-setup/test-ichy-models.sh`、`bash test/ichy-mode/test-dispatch.sh`、`bash test/ichy-mode/test-quota-fallback.sh`、`bash test/tooling/test-hosts-doc.sh` は pass。`bash scripts/verify.sh` は exit 1。停止箇所は `test-skill-host-drift`。`skills/ichy-mode/SKILL.md` の origin 取得の文が `CURSOR_SESSION_ID` を含み、drift テストの禁止語と、`test-fetch-origin.sh` の必須文字列が衝突する。この文は HEAD にあり、今回の差分ではない。`models.conf` は書いていない。
- 残課題: AC-008。上記の既存衝突が残るため `verify.sh` は通らない。staff の値の投入は PdM の `ichy-models.sh set`。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-05 | 002 | 初版 |
| 2026-12-05 | 002 | 初回実装。AC-001〜AC-007 を満たした。AC-008 は既存の verify 衝突で未達 |
