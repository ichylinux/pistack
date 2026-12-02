---
title: "ichy-setup-cross-host-write"
slug: "ichy-setup-cross-host-write"
number: 002
date: 2026-12-02
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ichy-setup-cross-host-write

## 1. 目的と背景

- 解決する問題: `ichy-models.sh set` は、検出ホストと違うセクションのモデル slug（`--cursor-model` / `--claude-model`）を渡されても stderr に note を1行出すだけで exit 0 で書き込む。その値は書き込み先ホストでしか読まれないため、ユーザは「設定したのに効かない」誤動作を起こす。
- なぜ今か: pi 上で `set implementer --cursor-model composer-2.5` を実行し、`[cursor]` に値が書かれた実例が出た。ASK 001 で「拒否する（exit 2）」と決まった。
- 参照した根拠: `skills/ichy-setup/scripts/ichy-models.sh:693-714`、`test/ichy-setup/test-ichy-models.sh:560-572`、`.pistack/2026-12-02-ichy-setup-cross-host-write-001-ASK.md`

## 2. ユーザーとユースケース

- 主な利用者: ichy-setup を実行するユーザ、および ichy-setup スキル自身。
- 代表的なユースケース:
  1. pi 上で誤って `--cursor-model` を渡したユーザが、exit 2 と「`--host cursor` を付けるか Cursor 上で設定する」案内を受け取り、誤ったセクションに書かずにやり直す。
  2. 書き込み先を意図して指定するユーザが `--host cursor` を明示して `[cursor]` に書く。

## 3. スコープ

### やること

- `set` の slug フラグ（`--cursor-model` / `--claude-model`）が検出ホストと違うセクションを指すとき、usage/validation エラー（exit 2）で拒否する。
- 対象は `--cursor-model`（`[cursor]`）と `--claude-model`（`[claude]`）の両方。
- `--host <書き込み先>` を明示して検出ホストとセクションが一致すれば従来どおり書ける。
- `skills/ichy-setup/SKILL.md` と `shared/hosts.md` の記述を新挙動に合わせる。
- `test/ichy-setup/test-ichy-models.sh` の note テスト（slug 3件）を exit 2 のテストに置き換え、他ホストのセクションへ書く既存テストに `--host` を補う。

### やらないこと

- `provider` / `model` / `thinking` を他ホスト上で書く場合の扱い（現状の note のまま）。
- `unset` / `get` / `show` / `launch` / `validate` の挙動。
- 設定ファイル（`~/.config/pistack/models.conf`）の書き換え。既存の `[cursor] implementer_cursor_model=composer-2.5` は残す。
- `--host` を明示した通過ケースの自動テスト追加（ASK Q-004）。
- コミット・プッシュ。

## 4. 要件

### 機能要件

- [x] FR-001: 検出ホストが `cursor` 以外のとき `set ... --cursor-model S` は exit 2 で終了し、設定ファイルを変更しない。stderr に `--host cursor` または cursor ホスト上での設定を促す文言を出す。
- [x] FR-002: 検出ホストが `claude` 以外のとき `set ... --claude-model S` は exit 2 で終了し、設定ファイルを変更しない。stderr に `--host claude` または claude ホスト上での設定を促す文言を出す。
- [x] FR-003: `--host` を明示して検出ホストと書き込み先セクションが一致する場合（例: `--host cursor` + `--cursor-model`）は従来どおり書ける。
- [x] FR-004: `provider` / `model` / `thinking` の他ホスト向け note（cursor / claude ホスト上）は現状のまま残す。
- [x] FR-005: `unset` / `get` / `show` / `launch` / `validate` の exit code と出力は変えない。
- [x] FR-006: `SKILL.md` と `shared/hosts.md` の該当記述を、slug フラグは拒否・note は provider/model/thinking のみ、に更新する。

### 非機能要件

- [x] NFR-001: 拒否時は書き込み前に終了し、設定ファイルを作らない・変更しない。
- [x] NFR-002: 既存テストは（置き換えた note テストを除き）通ったまま。
- [x] NFR-003: bash 3.2 互換の書き方（既存スクリプトの流儀）を保つ。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `ICHY_SETUP_HOST=pi` で `set implementer --cursor-model slug-1` を実行すると exit 2、stderr に `--host cursor` を含み、設定ファイルに `implementer_cursor_model` が現れない（ファイル未作成も可）。
- [x] AC-002: `ICHY_SETUP_HOST=pi` で `set implementer --claude-model claude-sonnet-5` を実行すると exit 2、stderr に `--host claude` を含む。
- [x] AC-003: `ICHY_SETUP_HOST=cursor` で `set implementer --claude-model claude-sonnet-5` を実行すると exit 2。
- [x] AC-004: `ICHY_SETUP_HOST=claude` で `set implementer --cursor-model slug-1` を実行すると exit 2。
- [x] AC-005: `ICHY_SETUP_HOST=claude` で `set implementer --model some-model` を実行すると、従来どおり exit 0 で `provider/model/thinking are not used on the claude host` の note を出す（FR-004 の回帰）。
- [x] AC-006: 既存テストスイート `bash test/ichy-setup/test-ichy-models.sh` が OK で終わる（unset / get / show / launch / validate を含む）。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-setup/scripts/ichy-models.sh`（`cmd_set` の先頭検証）、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-ichy-models.sh`。
- 既存パターンとの整合: `cmd_set` の既存検証と同じく `die`（stderr + exit 2）を使い、書き込み前に止める。フラグとフィールドの対応は固定（`--cursor-model` → `[cursor]`、`--claude-model` → `[claude]`）。
- データ・API・権限: 設定ファイルの形式・セクションは変えない。CLI の引数と exit code のみ変更。
- 代替案と却下理由: 警告強化（exit 0 のまま）は ASK Q-001 で却下。`--force` 追加はスコープ外。`--host` 明示時も拒否する案は「書き込み先を明示した意図」を潰すため却下（ASK Q-001 の案内文に反する）。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit | pi ホスト + `--cursor-model` | exit 2、`--host cursor` を案内、書き込みなし |
| AC-002 | unit | pi ホスト + `--claude-model` | exit 2、`--host claude` を案内 |
| AC-003 | unit | cursor ホスト + `--claude-model` | exit 2 |
| AC-004 | unit | claude ホスト + `--cursor-model` | exit 2 |
| AC-005 | unit | claude ホスト + `--model` | exit 0、note を維持 |
| AC-006 | unit | テストスクリプト全体 | OK |

- 自動化できない残余と理由: `--host` を明示した通過ケースは ASK Q-004 の判断で自動テストにしない（既存の `--host` 付き書き込みテストが経路を踏む）。
- 手動で確認する場合の操作と合格条件: `ICHY_SETUP_HOST=pi bash skills/ichy-setup/scripts/ichy-models.sh set implementer --cursor-model x --host cursor` が exit 0 で `[cursor]` に書くこと。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `skills/ichy-setup/scripts/ichy-models.sh`（`cmd_set` の先頭に slug/host 拒否を追加、slug の note 4件を削除、冒頭コメント更新）、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-ichy-models.sh`（slug の note テスト3件を `reject_case` 4件に置換、他ホスト節への既存書き込みに `--host` を補完）。
- 検証コマンドと結果: `bash test/ichy-setup/test-ichy-models.sh` → OK。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → all checks passed。`bash scripts/verify-bash32.sh` → 全チェック OK（bash 3.2 コンテナ内で verify.sh を含めて完走）。`ICHY_MODE_SUBAGENT=1` のままの `verify.sh` は dispatch テストのネスト拒否（exit 4）で止まる（サブエージェント環境由来で差分とは無関係）。
- 残課題: なし（`--host` 明示の通過ケースは ASK Q-004 により自動テスト対象外。手動確認: pi ホスト + `--cursor-model x --host cursor` が exit 0 で `[cursor]` に書く）。
- 備考: キー削除の `--cursor-model ""` もフラグ単位の規則で拒否対象（削除は `unset` を使う）。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-02 | 002 | 初版 |
| 2026-12-02 | 002 | 実装完了（slug フラグの他ホスト書き込みを exit 2 で拒否、docs とテストを更新） |
