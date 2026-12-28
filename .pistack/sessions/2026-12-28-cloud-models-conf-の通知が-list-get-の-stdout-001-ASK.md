---
title: "cloud-models-conf の通知が list / get の stdout に混ざるのを直す"
slug: "cloud-models-conf-の通知が-list-get-の-stdout"
number: 001
date: 2026-12-28
interviewer: "agent"
status: in-progress
---

# ASK: cloud-models-conf の通知が list / get の stdout に混ざるのを直す

## 目的

- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか
- 回答の使い道: SPEC と実装

## 前提

- 作業: Cursor Cloud Agent でユーザストアに models.conf があるとき、`ichy-models.sh list` と `get` の stdout がモデル一覧の1行だけになるようにする。`cloud-models-conf.sh pull` の通知行が一覧の前に出ないことを自動テストで確かめたら終わりとする。
- 背景: models.conf を git config 形式の v2 にする前からあった問題で、その作業では範囲外として残した。
- 現状（2026-12-28 に確認）: `scripts/cloud-models-conf.sh:59` が `cloud-models-conf: pull ...` を stdout に出し、`skills/ichy-setup/scripts/ichy-models.sh:164` の `cloud_models_conf_pull` がその出力をそのまま通す。`skills/ichy-setup/scripts/ichy-models.sh:1735` が `show` / `list` / `get` / `set` / `unset` / `convert` の前にこれを呼ぶ。`get` の stdout は `skills/ichy-mode/scripts/arena.sh:75`、`skills/ichy-mode/scripts/dispatch.sh:262`、`skills/ichy-mode/scripts/quota-fallback.sh:813`、`bin/ichy-durable:757` が読む。`push` の通知も `scripts/cloud-models-conf.sh:73` で stdout に出て、`skills/ichy-setup/scripts/ichy-models.sh:173` がそのまま通す。
- 申し送り元: 2026-12-28-models.conf-の-git-config-形式化 H-003 クラウドでは `cloud-models-conf.sh pull` の1行が `list` / `get` の stdout に混ざる(既存の問題、別の依頼で直す)。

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
