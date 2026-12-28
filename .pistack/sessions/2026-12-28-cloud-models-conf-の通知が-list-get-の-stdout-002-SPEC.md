---
title: "cloud-models-conf の通知が list / get の stdout に混ざるのを直す"
slug: "cloud-models-conf-の通知が-list-get-の-stdout"
number: 002
date: 2026-12-28
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: cloud-models-conf の通知が list / get の stdout に混ざるのを直す

## 1. 目的と背景

- 解決する問題: Cursor Cloud Agent でユーザストアに `models.conf` があるとき、`ichy-models.sh list` と `get` の stdout の1行目に `cloud-models-conf: pull ...` が入り、2行目が一覧になる。呼び出し側は stdout を一覧として読むので、先頭行が混ざると一覧の解釈が壊れる。
- なぜ今か: `models.conf` を v2 に変換したあと再評価したところ、stdout 混入が残っていた。ASK の回答どおり、当初の修正を進める。
- 参照した根拠:
  - ASK `/agent/repos/pistack/.pistack/sessions/2026-12-28-cloud-models-conf-の通知が-list-get-の-stdout-001-ASK.md`（Q-001〜Q-004、変換後の再評価）
  - `scripts/cloud-models-conf.sh:59` が pull 成功通知を stdout に出す。skip は既に stderr（同 53 行）
  - `skills/ichy-setup/scripts/ichy-models.sh:157-164` の `cloud_models_conf_pull` がその出力を通す
  - `skills/ichy-setup/scripts/ichy-models.sh:1733-1736` が `show` / `list` / `get` / `set` / `unset` / `convert` の前に pull する
  - `get` の stdout は `skills/ichy-mode/scripts/arena.sh` の `pool_entries`、`skills/ichy-mode/scripts/dispatch.sh` の `config_get`、`skills/ichy-mode/scripts/quota-fallback.sh` が読む
  - `shared/hosts.md`「読み方: `ichy-models.sh list` が選択中ホストの一覧を1行で出す」
  - 再評価（2026-12-28）: `list` と `get cursor_pool` の stdout は1行目が pull 通知、2行目が一覧
  - `test/ichy-setup/test-convert.sh:338-339` は pull が stdout に1行出す前提で、`get` の最終行だけを見ている

## 2. ユーザーとユースケース

- 主な利用者: Cursor Cloud Agent 上の ichy-mode / ichy-setup、および `ichy-models.sh list` / `get` の stdout を一覧として読むスクリプト（`arena.sh`、`dispatch.sh`、`quota-fallback.sh`、`bin/ichy-durable`）
- 代表的なユースケース:
  1. ユーザストアに v2 の `models.conf` がある Cloud Agent で `ichy-models.sh list` を実行し、選択中ホストの一覧を1行で得る
  2. 同じ環境で `ichy-models.sh get cursor_pool`（または `get pool` / `get claude_pool`）を実行し、指定した一覧を1行で得る
  3. 起動時の `start` スクリプトが `cloud-models-conf.sh pull` を実行し、ストアから runtime へコピーする

## 3. スコープ

### やること

- ユーザストアに `models.conf` があるとき、`ichy-models.sh list` の stdout を選択中ホストのモデル一覧の1行だけにする
- 同じ条件で、`ichy-models.sh get <pool|cursor_pool|claude_pool>` の stdout をその一覧の1行だけにする
- `cloud-models-conf.sh pull` の通知行が `list` / `get` の一覧の前に出ないことを自動テストで確かめる
- pull がストアから runtime へコピーする既存の動作は維持する
- 既存テストが pull 通知を stdout の一部として扱っている箇所を、新しい契約に合わせる

### やらないこと

- `models.conf` の再変換
- 一覧の内容・並び・フィルタ規則の変更
- push 通知の扱いを変えること（`set` / `unset` / `convert` の stdout に出る push 行を含む）
- `show` の表示形式（`host:` / `config:` / `status:` / 各ホストの一覧 / strength 節）の変更
- `ICHY_SETUP_CONFIG` 指定時やユーザストアが無いときの同期条件の変更
- ASK に無い改善、リファクタ、依存更新

## 4. 要件

### 機能要件

- [x] FR-001: ユーザストアに読める `models.conf` があり、対象の一覧が設定されているとき、`ichy-models.sh list` の stdout は選択中ホストのモデル一覧1行だけである。`cloud-models-conf:` で始まる行を含まない
- [x] FR-002: 同じ条件で、`ichy-models.sh get pool` / `get cursor_pool` / `get claude_pool` の stdout は、指定した一覧1行だけである。`cloud-models-conf:` で始まる行を含まない
- [x] FR-003: FR-001 / FR-002 の実行でも、pull はこれまでどおりユーザストアの `models.conf` を runtime へコピーする
- [x] FR-004: `cloud-models-conf.sh pull` がコピーに成功したとき、通知は出す。出し先は stdout ではなく、skip 通知と同じ stderr である。直接 `pull` したときの stdout は空である
- [x] FR-005: `cloud-models-conf.sh push` の成功通知は、これまでどおり stdout に出す

### 非機能要件

- [x] NFR-001: 受け入れは自動テストで判定する。手動確認だけで完了にしない
- [x] NFR-002: 既存の `list` / `get` の終了コード（成功 0、未設定 1、検証失敗 2）は変えない
- [x] NFR-003: pull の skip（ストアファイルが無い）は、これまでどおり stderr に出し、exit 0 のままにする

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: 一時ディレクトリにユーザストアと runtime を用意し、ストアに v2 の `models.conf`（例: `[cursor] model = from-store`）を置き、runtime 側は空か古い内容にする。`ICHY_SETUP_CONFIG` は未設定、`ICHY_CLOUD_MODELS_STORE` は一時ストア、`ICHY_CLOUD_MODELS_PULL=1`、ホストは cursor。`ichy-models.sh list` を実行する。exit 0。stdout は `from-store` の1行だけ。stdout に `cloud-models-conf:` を含まない。runtime のファイル内容はストアと一致する
- [x] AC-002: AC-001 と同じ配置で `ichy-models.sh get cursor_pool` を実行する。exit 0。stdout は `from-store` の1行だけ。stdout に `cloud-models-conf:` を含まない
- [x] AC-003: 同じ配置で `bash scripts/cloud-models-conf.sh pull` を実行する。exit 0。stdout は空。stderr に `cloud-models-conf: pull ` で始まる行がある。runtime はストアの内容になる
- [x] AC-004: 同じ配置で runtime を別内容にして `bash scripts/cloud-models-conf.sh push` を実行する。exit 0。stdout に `cloud-models-conf: push ` で始まる行がある。ストアは runtime の内容になる
- [x] AC-005: ストアにファイルが無いとき `cloud-models-conf.sh pull` は exit 0。stdout は空。stderr に `pull skipped` がある
- [x] AC-006: `test/ichy-setup/test-convert.sh` のクラウド同期の `get pool` は、stdout 全体が一覧1行であることを見る。最終行だけを見る回避は残さない

## 6. 設計方針

- 変更するファイル / モジュール:
  - `scripts/cloud-models-conf.sh`: `cmd_pull` の成功通知を stdout から stderr へ移す
  - `skills/ichy-setup/scripts/ichy-models.sh`: 変更しない。`cloud_models_conf_pull` は pull の stderr をそのまま通し、`list` / `get` は自分の一覧だけを stdout に出す
  - `test/ichy-setup/test-cloud-models-conf.sh`: AC-003 / AC-004 / AC-005 と、可能なら AC-001 / AC-002 を足す
  - `test/ichy-setup/test-ichy-models.sh`: 既存は `ICHY_CLOUD_MODELS_PULL=0` なので、クラウド pull を有効にした `list` / `get` の stdout 検査を足すならここでもよい
  - `test/ichy-setup/test-convert.sh`: AC-006
- 既存パターンとの整合: pull / push の skip は既に stderr。成功時の pull だけが stdout だった。`list` / `get` の契約は「一覧を1行で出す」
- データ・API・権限: ストアと runtime のパス、コピーの向き、`ICHY_CLOUD_MODELS_STORE` / `ICHY_SETUP_CONFIG` の意味は変えない
- 選んだ設計: pull 成功通知を stderr に出す。原因は pull が stdout に書くことなので、出し先を直す。`ichy-models.sh` 側で `list` / `get` のときだけ stdout を捨てると、直接の `pull` と `show` / `set` の前の pull は stdout のまま残り、同じ通知がコマンドごとに違う場所へ出る
- 捨てた案:
  - `list` / `get` のときだけ pull の stdout を捨てる、または stderr へ回す: 今回の受け入れは満たすが、pull 単体の stdout 契約が残る
  - pull 成功通知を出さない: 起動ログからコピーの成否が見えなくなる
  - push も stderr へ移す: 範囲外（push 通知の扱いを変えない）
  - `show` の本文を変える: 範囲外。pull 通知が `show` の stdout 先頭から消えるのは、pull の出し先を直した結果であり、`show` の `host:` 以降の形式は変えない
- 守る既存の契約: pull はストアファイルが無ければ何もコピーせず exit 0。`ICHY_SETUP_CONFIG` があるときは `ichy-models.sh` は同期しない。push 成功通知は stdout
- 実装の順序: SPEC を implementing にする → pull 通知を stderr へ → テストを足す / 既存の最終行回避を直す → 関連テストを実行 → SPEC を implemented にする

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 一時ストアありで `ichy-models.sh list` | stdout は一覧1行。pull 通知なし。runtime はストアと一致 |
| AC-002 | integration | 一時ストアありで `ichy-models.sh get cursor_pool` | stdout は一覧1行。pull 通知なし |
| AC-003 | unit | `cloud-models-conf.sh pull` 成功 | stdout 空、stderr に pull 通知、コピーされる |
| AC-004 | unit | `cloud-models-conf.sh push` 成功 | stdout に push 通知、ストアが更新される |
| AC-005 | unit | ストアファイル無しの pull | exit 0、stdout 空、stderr に skip |
| AC-006 | integration | `test-convert.sh` のクラウド `get pool` | stdout 全体が一覧 |

- 自動化できない残余と理由: なし
- 手動で確認する場合の操作と合格条件: 自動テストで足りる。実装後にこの VM で `bash skills/ichy-setup/scripts/ichy-models.sh list` と `get cursor_pool` を実行し、stdout が1行であることは補助確認にしてよいが、合否は自動テストで決める

## 8. 未解決の質問

- なし

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル:
  - `scripts/cloud-models-conf.sh`（pull 成功通知を stderr へ）
  - `test/ichy-setup/test-cloud-models-conf.sh`（AC-001〜AC-005）
  - `test/ichy-setup/test-convert.sh`（AC-006。pull 通知は stderr を見る）
  - `skills/ichy-setup/scripts/ichy-models.sh` は変更していない
- 検証コマンドと結果:
  - `./scripts/verify.sh test/ichy-setup` — pass（8 tests）
  - `./scripts/verify.sh test/ichy-setup/test-cloud-models-conf.sh test/ichy-setup/test-ichy-models.sh test/ichy-setup/test-convert.sh` — pass
  - この VM で `ichy-models.sh list` と `get cursor_pool` の stdout は一覧1行。pull 通知は stderr
- 残課題: なし。CI の全件は未実行（リポジトリの方針どおり関連テストのみ）

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-28 | 002 | 初版 |
| 2026-12-28 | 002 | 初回実装。pull 成功通知を stderr へ移し、list / get の stdout を一覧1行にした |
