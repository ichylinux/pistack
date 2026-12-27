---
title: "ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す"
slug: "ichy-durable-の-exec-{fd}-を-bash-3.2-で動く書"
number: 001
date: 2026-12-27
interviewer: "agent"
status: in-progress
---

# ASK: ichy-durable の exec {fd} を bash 3.2 で動く書き方に直す

## 目的

- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか
- 回答の使い道: SPEC と実装

## 前提

- 作業: bin/ichy-durable の wait_current_pi が使う `exec {wait_fd}<> <(...)` を、bash 3.2 でも動く書き方に直す。終わったと言える状態: CI の verify-bash32 が成功する。INT を子が受けないこと、sleep コマンドを使わずに待つことは保つ。
- 背景: CI の verify-bash32 が test-durable-park.sh と test-durable-progress.sh で失敗しているが、別の変更に由来するので範囲外とした。
- 現状（2026-12-27 に確認）: bin/ichy-durable:811 と 817 が `{wait_fd}` の自動割り当てを使う。bash 3.2 はこの書き方に対応しない。main の f9246e6 の CI ログでも `line 811: exec: {wait_fd}: not found` で同じ2件が失敗し、main の先頭 dcf0544 にも同じ行がある。
- 申し送り元: 2026-12-27-指摘を書いた途中で中断した-review-を書き終えたものと区別する H-002 未対応: CI の `verify-bash32` は `test-durable-park.sh` と `test-durable-progress.sh` で失敗する。原因は `bin/ichy-durable` の811行で、今回の差分には無く、main でも同じ2件が失敗する。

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
