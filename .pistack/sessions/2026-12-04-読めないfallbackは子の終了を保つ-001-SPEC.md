---
title: "読めないfallbackは子の終了を保つ"
slug: "読めないfallbackは子の終了を保つ"
number: 001
date: 2026-12-04
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: 読めないfallbackは子の終了を保つ

## 1. 目的と背景

- 解決する問題: `test/ichy-mode/test-dispatch.sh` の「an unreadable fallback keeps the child status」が、root で動く `scripts/verify-bash32.sh` だけ失敗する。期待は子の終了コード 9、実際は 5。
- なぜ今か: 通常の verify は uid 1000 で成功し、verify-bash32（bash 3.2.57、uid 0）だけが落ちる。失敗ランは main の d1abe8a（run 47313270344）と 8bd91e0（run 47299396664）。
- 参照した根拠: `skills/ichy-mode/scripts/dispatch.sh` の終了コードコメント。`skills/ichy-setup/scripts/ichy-models.sh` の `read_value`（`[[ -r ]]`）。`test/ichy-mode/test-dispatch.sh` の chmod 000。`scripts/verify-bash32.sh` はコンテナを root で実行する。Linux では root が mode 000 のファイルを読める。uid 1000 では chmod 000 は not readable、同じファイルを bash 3.2.57（uid 0）で見ると readable で、`cat` も成功する。

## 2. ユーザーとユースケース

- 主な利用者: verify-bash32 を含む CI。契約の読み手は dispatch の呼び出し元。
- 代表的なユースケース:
  1. そのロールの fallback が設定されていて、プロセスが実際に読めるときだけ、終端パターンで終了コードを 5 にする。
  2. fallback が未設定、またはこのプロセスが読めないときは、子の終了コードを保つ。root でも同じである。

## 3. スコープ

### やること

- `test/ichy-mode/test-dispatch.sh` の unreadable fallback を、このプロセスの `[[ -r ]]` が偽になる経路にする。uid 0 とそれ以外の両方で、子 exit 9 と `GoUsageLimitError` のとき終了コード 9 になり、`dispatch: usage limit` を出さない。
- フィクスチャがこのプロセスから読めるときは、その表明を実行せず失敗させる。
- `scripts/verify-bash32.sh` のコンテナに python3 を入れる。同じイメージ（`bash:3.2.57`、digest `sha256:2556c2da19c32c1614d318645c73a7bf64d38be21cf69e98e3ca51f053983719`）では `apk add git nodejs` のあと python3 が無く、dispatch の次の `test-quota-fallback.sh` が `python3 is required` で落ちる。dispatch が先に落ちていたため、失敗ランでは見えていなかった。

### やらないこと

- プロセスが実際に読める設定を、読めない扱いにしない。root が読める mode 000 を読めないことにしない。
- root だからという理由で「an unreadable fallback keeps the child status」をスキップしない。
- chmod 000 を「読めない」の代用にしない。
- 利用上限の終了コード契約は変えない。0 と 124 は書き換えない。読める fallback と終端パターンのときだけ 5 にする。
- `read_value` の可読判定を `[[ -r ]]` 以外に変えない。dispatch の exit 5 の条件を変えない。
- 他の未完了セッション（cleanupはgit管理下を気にしない、readmeのセッションの流れをゴールデンルートに、ask後に席を外せる一言、readmeのスキル追加をadrへ）に触らない。
- 範囲外のリファクタをしない。

## 4. 要件

### 機能要件

- [x] FR-001: そのロールの fallback が未設定、または `read_value` の `[[ -r ]]` が偽のときは、子の stderr が終端パターンでも dispatch は終了コードを変えず、`dispatch: usage limit` を出さない。
- [x] FR-002: `[[ -r ]]` が真の fallback は、今までどおり、子の終了が 0 でも 124 でもなく終端パターンに一致するときだけ exit 5 と `dispatch: usage limit` になる。

### 非機能要件

- [x] NFR-001: 表明は bash 3.2.57 の uid 0 と、通常の verify の uid の両方で同じ期待（終了コード 9）になる。root のときだけ表明を外さない。
- [x] NFR-002: 読めないことの判定は、このプロセスの `[[ -r ]]` と一致させる。mode 000 をその代用にしない。
- [x] NFR-003: verify-bash32 のコンテナは、quota-fallback のテストが要求する python3 を持つ。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: unreadable fallback のフィクスチャは、テストを実行しているプロセスから `[[ -r ]]` が偽である。真ならそのテストは失敗する。
- [x] AC-002: そのフィクスチャを `ICHY_SETUP_CONFIG` にし、`FAKE_PI_EXIT=9`、stderr が `GoUsageLimitError` のとき、`dispatch.sh review` は終了コード 9 で、stderr に `dispatch: usage limit` が無い。
- [x] AC-003: 既存の、読める fallback があるときの exit 5、未設定のときの子の終了コード、0 と 124 を書き換えない表明は、そのまま成功する。
- [x] AC-004: `scripts/verify-bash32.sh` はコンテナへ python3 を入れる。入れた状態で `test-quota-fallback.sh` は `python3 is required` で終わらない。

## 6. 設計方針

- 変更するファイル / モジュール: `test/ichy-mode/test-dispatch.sh`、`scripts/verify-bash32.sh`。`dispatch.sh` と `ichy-models.sh` は、`[[ -r ]]` が偽のとき既に子の終了コードを保つため変えない。
- 既存パターンとの整合: 可読性は `read_value` の `[[ -r ]]`。dispatch は `config_get` が空なら終了コードを変えない。
- データ・API・権限: フィクスチャは自分自身を指す symlink にする。`[[ -r ]]` は uid 0 でも uid 1000 でも偽になる。mode 000 のファイルは uid 0 では `[[ -r ]]` が真で、中身も読める。
- 代替案と却下理由: root のとき表明をスキップする案は、契約を検証しないため却下した。chmod 000 のままにする案は、root では読めるので「読めない」の代用にならないため却下した。mode ビットを見て root の mode 000 を読めなくする案は、プロセスが実際に読める設定を読めない扱いにするため却下した。
- 前提（現状維持）: 利用上限で 5 にする条件は、読める fallback と終端パターンがあり、子の終了が 0 と 124 以外のときだけである。判定は `[[ -r ]]` のままである。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | フィクスチャに `[[ -r ]]` | 偽。真ならテスト失敗 |
| AC-002 | integration | symlink の設定で dispatch review | exit 9、usage limit 行なし |
| AC-003 | integration | 既存の quota 表明 | 読めるときは 5、未設定と 0 と 124 は維持 |
| AC-004 | integration | verify-bash32 に python3 | quota テストが python3 不在で落ちない |

- 自動化できない残余と理由: なし。verify-bash32 は同じテストを uid 0 の bash 3.2.57 で実行する。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `test/ichy-mode/test-dispatch.sh`、`scripts/verify-bash32.sh`。`dispatch.sh` と `ichy-models.sh` は変えていない。
- 検証コマンドと結果:
  - `bash test/ichy-mode/test-dispatch.sh`（uid 1000）— pass（`test-dispatch: OK`）
  - `docker run --rm -v "$PWD":/repo -w /repo bash:3.2.57 bash test/ichy-mode/test-dispatch.sh`（uid 0、bash 3.2.57）— pass（`test-dispatch: OK`）
  - `./scripts/verify.sh` を、この環境の Cursor ホスト判定を外して実行 — pass（`verify: all checks passed`）。判定変数を残したままでは、既存の `test-ichy-models.sh` が cursor ホストの `--inherit` で落ちる。この差分とは別である。
  - `./scripts/verify-bash32.sh` — pass（`verify: all checks passed`。`test-dispatch: OK`、`test-quota-fallback: OK`）。python3 を入れる前の同じスクリプトは、dispatch の次で `test-quota-fallback: FAIL: python3 is required` だった。
- 残課題: なし。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-04 | 001 | 初版。読めない fallback のフィクスチャを symlink loop にし、verify-bash32 に python3 を足して implemented |
