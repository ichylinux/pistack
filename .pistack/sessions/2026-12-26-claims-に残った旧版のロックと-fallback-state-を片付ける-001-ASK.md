---
title: "claims に残った旧版のロックと fallback state を片付ける"
slug: "claims-に残った旧版のロックと-fallback-state-を片付ける"
number: 001
date: 2026-12-26
interviewer: "agent"
status: abandoned
---

# ASK: claims に残った旧版のロックと fallback state を片付ける

## 目的

- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか
- 回答の使い道: SPEC と実装

## 前提

- 作業: 既存リポジトリの .pistack/claims/ に残る旧版の num-*.lock、.acquire-*.lock、fallback-*.state を .pistack/tmp/ 配下へ移すか削除し、claims/ に未追跡ファイルとして残らないようにする。終わったと言える状態: 旧版のロックと state が claims/ に残らず、関連テストが通ること。
- 背景: RETRO の申し送り H-001。ロックと fallback state の置き場所は .pistack/tmp/ に移ったが、旧版が claims/ に残る場合は移していない。
- 現状（2026-12-26 に確認）: 新しいロックは .pistack/tmp/locks/（skills/ichy-cleanup/scripts/number-lock.sh:20）、fallback state は .pistack/tmp/state/（shared/hosts.md:360）に置く。skills/ichy-mode/scripts/pistack-layout-lib.sh:177-178 は旧 runs/ と db/ だけを移す。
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
- 回答: 行わない
- 確度: 確定
- 反映先: 判断メモ
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
