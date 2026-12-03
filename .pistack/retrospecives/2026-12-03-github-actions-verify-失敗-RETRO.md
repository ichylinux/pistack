---
title: "GitHub Actions verify 失敗"
slug: "github-actions-verify-失敗"
session_date: 2026-12-03
date: 2026-12-03
session_id: "github-actions-verify-失敗/2026-12-03/1"
status: draft
---

# RETRO: GitHub Actions verify 失敗

## 対象セッション

- slug: github-actions-verify-失敗
- セッション開始日: 2026-12-03

## 決定と理由

### D-001 IO は `node:fs` の default export のプロパティ経由で呼ぶ

- 背景: CI の `verify` と `verify-bash32` が、`PISTACK_TITLE_IO_COUNT=1` の同じ3断言（tick が状態パスを stat したこと、mtime 変化を1回だけ読んだこと）で落ちていた。ファイルが無い 250ms のあいだ stat カウンタが 0 のままで、タイトル自体は更新されていた。
- 決定: `extensions/pistack-title.ts` の `statSync` / `readFileSync` / `realpathSync` を `import fs from "node:fs"` のプロパティ経由にする。テストの断言・数え方・tick 間隔・キャッシュ条件は変えない。
- 理由: node 22.23.5 の `mock.method(fs, ...)` は default import のプロパティだけを差し替え、名前付き import と `import * as` の束縛は元の関数のままである。失敗断言の削除・弱体化は依頼で禁止され、ハーネスを `mock.module` へ変える案は CI が今数えている方式を捨てる。
- 影響: 変更は拡張1ファイル。観測面（stat する、realpath を呼ばない、無いファイルは読まない、変化につき1回読む）とタイミングは不変。他のテスト・ワークフロー・他スキルは触らない。

### D-002 size だけの変化は新規断言せず、mtime と size をキャッシュキーにし続ける

- 背景: 拡張は mtime と size の両方をキャッシュキーにしている。size だけ変わるケースの断言は無い。
- 決定: 新規の size だけのケースを足さない。既存の mtime 変化の断言と実装を維持する。
- 理由: 変わった観測面は「ハーネスのカウンタが tick の IO を数えること」だけで、キャッシュ条件は変えていない。断言を増やすと、依頼の範囲を超えてテストの意味が広がる。
- 影響: テストファイルは未変更。実装は mtime と size の両方を見たまま。

### D-003 合格はローカルの `./scripts/verify.sh` とし、Actions の再実行を受け入れにしない

- 背景: 失敗は CI で見つかったが、レビュー環境から Actions を再実行できない。
- 決定: AC は `PISTACK_TITLE_IO_COUNT=1` のハーネス exit 0 と `./scripts/verify.sh` exit 0 の2つ。node の版（22 系、v22.23.5）を記録する。
- 理由: 同じスクリプトを同じ node で回せば同じ結果になる。再実行できないものを合格条件にすると、確認できないまま「合格」と書くことになる。
- 影響: 未確認として「Actions は未再実行」が残る。次の push で確認する前提。

## 学び・教訓

- `mock.method(ns, "fn")` は名前付き import の束縛を差し替えない。IO を数えるテストは「実装がどう import するか」を契約の一部にする。
- 「カウンタが 0 なのに機能は動く」失敗は、値の不一致ではなく計測点の不一致である。実装の呼び出し経路を計測点に合わせ、断言は変えない。
- docs だけの変更でも同じ断言が落ちるなら、原因は直近のコード変更（ここでは import 形式）にある。
- 失敗の切り分けは、落ちたファイルが `git diff` に無いこと、直前の緑のコミットとの差、同じ node でのローカル再現、の3点で行う。

## 再利用できるパターン

- モックで観測する契約は、まず import 形式を確認する。default export のプロパティ経由なら `mock.method` が効く。
- テストの期待値・タイミング・断言を変えずに、実装の呼び出し経路だけを直す。差分が小さいほど、失敗が直った理由が説明できる。
- CI の再実行を合格条件にしないときは、ローカルの同一コマンドと実行系の版を SPEC に書く。

## 想定外だったこと

- 期待: 名前付き import でも `mock.method` が差し替える。実際: 差し替えられず、カウンタは 0 のまま、タイトルは更新されていた。次回は、モックを掛ける前に import 形式を確認する。
- 期待: CI の失敗は bash 3.2 固有。実際: `verify-bash32` も `verify` も同じ3断言（node ハーネス側）で落ちていた。

## 次回への申し送り

- 変更は拡張1ファイル。AC は2つとも緑（ハーネス 9 assertions / 76 assertions、`verify: all checks passed`）。
- GitHub Actions は未再実行。次の push で `verify` と `verify-bash32` を確認する。
- `verify-bash32` の失敗は bash 3.2 固有ではなく、同じ node ハーネスの3断言である。
