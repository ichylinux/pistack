---
title: "GitHub Actions verify 失敗"
slug: "github-actions-verify-失敗"
number: 001
date: 2026-12-03
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: GitHub Actions verify 失敗

## 1. 目的と背景

- 解決する問題: GitHub Actions の `verify` と `verify-bash32` が、`test/tooling/test-pistack-title.sh` の `PISTACK_TITLE_IO_COUNT=1` で同じ3断言だけ落ちる。tick が状態パスを stat したこと、mtime の変化を1回だけ読んだことが、ハーネスのカウンタに現れない。
- なぜ今か: 先端 `19d2be5ba52f0cf1de08428e2629198171f6b4b2` の main 実行 https://github.com/ichylinux/pistack/actions/runs/47092002956 が失敗している。直前の緑は `f2af9bb54750f0b6494c94f5dc1fad65c8950b21`。その後に増えたタイトル拡張と IO カウントが、docs だけの変更でも同じ3断言で落ちる。
- 参照した根拠: `.github/workflows/verify.yml`（`verify` は `./scripts/verify.sh`、node 22。`verify-bash32` は `./scripts/verify-bash32.sh`。`verify-links` は schedule のみ）。`extensions/pistack-title.ts` の tick と `readOverlay`。`test/tooling/test-pistack-title.sh` の `PISTACK_TITLE_IO_COUNT` 節。node 22.23.5 で、`mock.method` は `import fs from "node:fs"` のプロパティだけを差し替え、名前付き import と `import * as` は元の関数のままである。

## 2. ユーザーとユースケース

- 主な利用者: このリポジトリの CI と、状態ファイルの変化でタイトルを更新する pistack の拡張。
- 代表的なユースケース:
  1. tick（50ms）は状態パスを `statSync` し、`realpathSync` は呼ばない。ファイルが無いときは `readFileSync` しない。
  2. mtime または size が変わったときだけ、その変化につき1回読む。変わらない mtime は再読しない。
  3. `./scripts/verify.sh` が、既存の3断言を残したまま通る。

## 3. スコープ

### やること

- `extensions/pistack-title.ts` の `statSync` / `readFileSync` / `realpathSync` を、ハーネスが `mock.method` で数える `node:fs` の default export のプロパティ経由にする。
- 既存の IO 契約（tick は stat する、tick は `realpathSync` を呼ばない、無いファイルは読まない、mtime または size の変化は1回だけ読む）を満たしたまま、`PISTACK_TITLE_IO_COUNT=1` の3断言を通す。
- `./scripts/verify.sh` を実行して確認する。

### やらないこと

- 失敗している3断言を削除・弱体化しない。初期待ち 250ms と tick 間隔 50ms を変えない。
- ワークフローのトリガ、他スキル、他テストの期待を変えない。
- ブランチを切らない。コミット・プッシュしない。
- 新規の size だけの変化ケースは足さない（現状の mtime 変化の断言と、拡張が size も同じ条件で見る実装を維持する）。
- ハーネスを `mock.module` や名前付き export の差し替えへ切り替えない。

## 4. 要件

### 機能要件

- [x] FR-001: 状態ファイルの tick は、そのパスを `statSync` する。ファイルが無い 250ms の待ちのあいだ、ハーネスの stat カウンタは 0 より大きくなる。
- [x] FR-002: その tick は `realpathSync` を呼ばない。同じ待ちと、その後の 250ms の待ちで、ハーネスの realpath カウンタは増えない。
- [x] FR-003: 状態ファイルが無いとき、tick は `readFileSync` しない。最初の 250ms の待ちで read カウンタは 0 のままである。
- [x] FR-004: mtime または size が変わったときだけ、その変化につき `readFileSync` を1回呼ぶ。変わらない mtime では再読しない。内容の変化に合わせてタイトルは更新される。

### 非機能要件

- [x] NFR-001: 拡張の tick 間隔は 50ms のまま、テストの初期待ちは 250ms のままである。3つの失敗断言の期待値（stat が真、最初の mtime 変化の read 差分が 1、次の mtime 変化の read 差分が 1）は変えない。
- [x] NFR-002: `./scripts/verify.sh` が exit 0 になる。node は 22 系（TypeScript stripping）である。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `PISTACK_TITLE_IO_COUNT=1` で `test/tooling/test-pistack-title.sh` を実行すると exit 0 である。残っている断言は次を含む。`ticks stat the state path` は expected true。`a tick does not call realpathSync` は 0。`a missing state file is not read` は 0。`the first mtime change is read once` は 1。`an unchanged mtime is not read again` は read が増えない。`later ticks still do not call realpathSync` は増えない。`the next mtime change is read once` は 1。状態ファイルを書いたあとのタイトルは、その内容の skill と label になる。
- [x] AC-002: `./scripts/verify.sh` が exit 0 で `verify: all checks passed` を出す。

## 6. 設計方針

- 変更するファイル / モジュール: `extensions/pistack-title.ts`。`test/tooling/test-pistack-title.sh` の断言は維持し、ハーネスの数え方は変えない。この SPEC。
- 既存パターンとの整合: ハーネスは `import fs from "node:fs"` に `mock.method(fs, "statSync" | "readFileSync" | "realpathSync")` を掛け、元の関数へ委譲する。拡張の tick はこれまでどおり `readOverlay` が stat し、mtime と size が同じならキャッシュした行を使い、違うときだけ読む。セッション key の実パス解決は tick の外で一度だけ行う。
- データ・API・権限: 状態ファイルのパス、所有者チェック、期限、6時間の mtime 判定は変えない。読む API は同期の `statSync` / `readFileSync` のままである。
- 代替案と却下理由: 名前付き import のままハーネスを `mock.module` に変える案は、CI が今数えている `mock.method` の呼び方を捨てるので却下する。`import * as fs` は node 22.23.5 で `mock.method` の差し替えを見ないので却下する。失敗断言を消して緑にする案は依頼で禁止されている。

前提（現状維持。書いてない端はこう閉じる）:

- 観測（カウンタが 0 のままタイトルは更新される）は、名前付き import が `mock.method` の対象外であることの確認に使う。契約の意味は変えない。
- size だけの変化を新しく断言しない。拡張は mtime と size の両方をキャッシュキーにし続ける。
- テストファイルは、断言を維持できるなら編集しない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit | `PISTACK_TITLE_IO_COUNT=1 bash test/tooling/test-pistack-title.sh` | exit 0。stat は増える。無いファイルは read 0。mtime 変化は各1回。tick の realpath は 0。タイトルは更新される |
| AC-002 | integration | `./scripts/verify.sh` | exit 0。`verify: all checks passed` |

- 自動化できない残余と理由: なし。GitHub Actions 自体は再実行しない。同じ `./scripts/verify.sh` をローカルで実行する。
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- なし。判断は `なし`。スコープが分かれうる点（size だけの新規断言、ハーネスの mock 方式の変更）は §6 の前提（現状維持）で閉じた。

## 9. 実装メモ

- 変更ファイル: `extensions/pistack-title.ts`、この SPEC。`test/tooling/test-pistack-title.sh` は断言も数え方も変えていない。
- 検証コマンドと結果: `bash test/tooling/test-pistack-title.sh` は exit 0（`pistack-title: 9 assertions passed (io count)`、`76 assertions passed`、dispatch integration 2件、`test-pistack-title: OK`）。`./scripts/verify.sh` は exit 0（`verify: all checks passed`）。node は v22.23.5。
- 残課題: なし
- 実装: `statSync` / `readFileSync` / `realpathSync` を `import fs from "node:fs"` のプロパティ経由にした。tick の間隔、キャッシュ（mtime と size が同じなら再読しない）、tick の外での実パス解決は元のまま。名前付き import と `import * as` は `mock.method` の差し替えを見ないため使わない。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-03 | 001 | 初版 |
| 2026-12-03 | 001 | 初回実装。受け入れ基準を満たした。 |
