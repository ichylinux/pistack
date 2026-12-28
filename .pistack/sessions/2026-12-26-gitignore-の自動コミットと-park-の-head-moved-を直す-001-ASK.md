---
title: "gitignore の自動コミットと park の head-moved を直す"
slug: "gitignore-の自動コミットと-park-の-head-moved-を直す"
number: 001
date: 2026-12-26
interviewer: "agent"
status: done
---

# ASK: gitignore の自動コミットと park の head-moved を直す

## 目的

- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか
- 回答の使い道: SPEC と実装

## 前提

- 作業: .pistack/.gitignore が無いリポジトリで夜間実行の park を最初に使うとき、ichy-mode の起動が .pistack/.gitignore を自動コミットして HEAD が進んでも、park が head-moved で止まらないようにする。終わったと言える状態: そのリポジトリで park が成功し、自動コミットの前後で HEAD の進み方を扱えること。
- 背景: RETRO の申し送り H-001。.pistack/.gitignore を起動時に自動コミットするようになり、park の head-moved 検査と衝突しうる。現在のコードでは未対応。
- 現状（2026-12-26 に確認）: skills/ichy-mode/scripts/pistack-layout-lib.sh:87 が起動時に .pistack/.gitignore をコミットする。skills/ichy-autonomous/scripts/park-worktree.sh:124 は base_head と一致しなければ head-moved で止まる。
- 申し送り元: 2026-12-26-未追跡データを-.pistack-tmp-に移し-gitignore-を自動作成 H-001 残した前提（未対応）: 旧版のロックと fallback の state は claims/ に残す。.gitignore が無いリポジトリで夜間実行の park を最初に使うと、自動コミットで HEAD が進み head-moved で止まる。2台の自動コミットの分岐は rebase で直す。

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
- 回答: この範囲で進める
- 確度: 確定
- 反映先: SPEC
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
