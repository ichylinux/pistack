---
title: "test-dispatch.sh が外側の ICHY_MODE_THINKING で失敗しないようにする"
slug: "test-dispatch.sh-が外側の-ichy_mode_thinking"
number: 001
date: 2026-12-31
interviewer: "agent"
status: in-progress
---

# ASK: test-dispatch.sh が外側の ICHY_MODE_THINKING で失敗しないようにする

## 目的

- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか
- 回答の使い道: SPEC と実装

## 前提

- 作業: `test/ichy-mode/test-dispatch.sh` を、呼び出し元の環境変数 `ICHY_MODE_THINKING` に影響されないようにする。終わったと言える状態は、`ICHY_MODE_THINKING=high bash test/ichy-mode/test-dispatch.sh` が成功すること。範囲外は、`dispatch.sh` の動作の変更。
- 背景: サブエージェントの中でこの変数が設定されていると、変更と無関係に失敗する。環境が整ってから確認するとして残した。
- 現状（2026-12-31 に確認）: 2026-12-31 に再現。変数なしでは `test-dispatch: OK`、`ICHY_MODE_THINKING=high` では `test-dispatch: FAIL: review inherits the parent effort` で失敗した。テストは `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL` を unset しているが（test/ichy-mode/test-dispatch.sh:159 など）、`ICHY_MODE_THINKING` は unset していない。
- 申し送り元: 2026-12-30-ロックと実績dbの分離 H-001 `test/ichy-mode/test-dispatch.sh` の `ICHY_MODE_THINKING` 漏れと bash 3.2 検証は、環境が整ったら確認する。

## 質問と回答

<!--
1問1ブロック。ID は Q-001 から連番。回答はユーザの言葉を意味を変えずに書き、
推測で補わない。確度は 確定 / 暫定 / 未回答 のいずれか。
1問答えるごとに追記する（まとめて後で書かない）。

### Q-001 <質問>
- なぜ聞くか:
- 選択肢: （あれば。無ければ「なし」）
- 回答:
- 確度: 未回答
- 反映先: （SPEC / 実装 / 判断メモ / なし）
- 備考:
-->

### Q-001 前提の「作業」に書いた範囲で進めてよいか

- なぜ聞くか: 振り返りの申し送りから自動で起こしたメモで、範囲をユーザが確かめていないため
- 選択肢: この範囲で進める / 範囲を変える / 行わない / 別のタスクを選び直す
- 回答:
- 確度: 未回答
- 反映先: SPEC
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
