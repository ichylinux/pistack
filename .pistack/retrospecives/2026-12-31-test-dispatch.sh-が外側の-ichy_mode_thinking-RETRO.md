---
title: "test-dispatch.sh が外側の ICHY_MODE_THINKING で失敗しないようにする"
slug: "test-dispatch.sh-が外側の-ichy_mode_thinking"
session_date: 2026-12-31
date: 2026-12-31
session_id: "test-dispatch.sh-が外側の-ichy_mode_thinking/2026-12-31/2"
sessions:
  - "test-dispatch.sh-が外側の-ichy_mode_thinking/2026-12-31/2"
status: draft
---

# RETRO: test-dispatch.sh が外側の ICHY_MODE_THINKING で失敗しないようにする

## 対象セッション

- slug: test-dispatch.sh-が外側の-ichy_mode_thinking
- セッション開始日: 2026-12-31

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 呼び出し元の ICHY_MODE_THINKING は test-dispatch.sh の冒頭で1回 unset する

- 背景: `test/ichy-mode/test-dispatch.sh` が呼び出し元の `ICHY_MODE_THINKING` を引き継いでいた。`skills/ichy-mode/scripts/dispatch.sh` は明示の `ICHY_MODE_THINKING` を最優先でエフォートにするため、サブエージェントの中などで `high` が設定されていると `review inherits the parent effort` で失敗した。
- 決定: テストの環境を隔離する冒頭の箇所で、最初の `dispatch.sh` の呼び出しより前に `unset ICHY_MODE_THINKING` する。`dispatch.sh` の動作は変えない。
- 理由: ケースごとの `env -u` は漏れが起きやすく、変更も多い。`test-arena.sh`、`test-pool-billing.sh`、`test-dispatch-async.sh` も冒頭で `unset` している。
- 影響: テストだけの変更（コメント1行と `unset` 1行）。値をコマンドに前置して明示するケースは影響を受けない。変数なし、`high`、`low`、`bogus`、空文字で exit 0 になった。

## 学び・教訓

- 関連テストが変更と無関係に失敗するときは、呼び出し元の環境変数の漏れを疑い、変数の有無の両方で実行して切り分ける。

## 再利用できるパターン

- テストの環境隔離は冒頭で1回 `unset` し、値が要るケースだけコマンドに前置する。
- 漏れの修正の確認は、変更前の版が変数付きで失敗することと、変更後が変数なしと変数付き（不正な値を含む）で成功することを並べて見る。

## 想定外だったこと

- 期待は呼び出し元の `ICHY_MODE_THINKING` を外せば外側の環境に左右されないことだったが、`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` でも変更前の時点からこのテストが失敗することを確認した。次回は同じ接頭辞の変数もまとめて確かめ、隔離の範囲を先に決める。

## 次回への申し送り

- 残課題: 外側の `ICHY_MODE_PROVIDER` または `ICHY_MODE_MODEL` が設定されていると `test/ichy-mode/test-dispatch.sh` は失敗する。今回は承認された範囲に無いので直していない。
- bash 3.2 での実行は確認していない。
