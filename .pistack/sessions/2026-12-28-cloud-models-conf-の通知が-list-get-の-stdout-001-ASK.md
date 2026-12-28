---
title: "cloud-models-conf の通知が list / get の stdout に混ざるのを直す"
slug: "cloud-models-conf-の通知が-list-get-の-stdout"
number: 001
date: 2026-12-28
interviewer: "agent"
status: ready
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
- 回答: 範囲を変える。models.conf のバージョンが古かったら環境セットアップし直してからタスクの有効性を再評価したい
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 「環境セットアップし直す」が指す作業は何か

- なぜ聞くか: 古い版のときのやり直し方が決まらないと、再評価の前提が決まらないため
- 選択肢: models.conf を v2 に変換する / この Cloud Agent 環境のセットアップをやり直す / 変換と環境セットアップの両方を行う
- 回答: models.conf を v2 に変換する。このクラウド環境で v2 を使用するように
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-003 v2 に変換したあと、list / get の stdout に pull 通知が混ざる問題が残っていたら、当初の修正を進めるか

- なぜ聞くか: 再評価のあと、このタスクを続けるかが決まらないと実装に進めないため
- 選択肢: 残っていれば当初の修正を進める / 変換だけ行い、このタスクは止める / 変換して再評価したあと、改めて決める
- 回答: 残っていれば当初の修正を進める
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-004 変換が終わるまでこの実装を待つか、変換を後回しにして当初の修正を進めるか

- なぜ聞くか: 変換は ichy-setup の作業で、このセッションでは変換しないため
- 選択肢: いったん止めて、変換後にこのタスクを再開する / 変換は後回しにして、いま当初の修正を進める
- 回答: いったん止めて、変換後にこのタスクを再開する
- 確度: 確定
- 反映先: 判断メモ
- 備考: なし

## わかったこと

- 範囲を変える。models.conf のバージョンが古ければ、環境セットアップをやり直してから、このタスクがまだ有効かを再評価する。
- 「環境セットアップし直す」は models.conf を v2 に変換し、このクラウド環境で v2 を使うことである。
- v2 に変換したあと、stdout 混入が残っていれば当初の修正を進める。
- 変換が終わるまでこの実装は止め、変換後にこのタスクを再開する。
- 変換後の再評価（2026-12-28）: models.conf は v2。`list` と `get cursor_pool` の stdout には、一覧の前に `cloud-models-conf: pull ...` が残っている。当初の修正を進める。

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

- 当初の作業どおり、`list` と `get` の stdout をモデル一覧の1行だけにする
