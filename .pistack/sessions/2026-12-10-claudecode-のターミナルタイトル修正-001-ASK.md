---
title: "ClaudeCode のターミナルタイトル修正"
slug: "claudecode-のターミナルタイトル修正"
number: 001
date: 2026-12-10
interviewer: "agent"
status: done
---

# ASK: ClaudeCode のターミナルタイトル修正

## 目的

- 明らかにしたいこと: Claude Code でタイトルが変わらない不具合の直し方のうち、ユーザにしか決められない点
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実: hook は登録済みで動いており、状態ファイル（/tmp/pistack-hook-title-claude-<session>）には active=ichy-mode が入る。hook プロセスには制御端末が無く、/dev/tty の open が ENXIO で失敗するため何も書かれない
- 参照した根拠: hooks/pistack-title.mjs の writeTerminal、README.md:129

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

### Q-001 Claude Code 自身のタイトル書き込みを CLAUDE_CODE_DISABLE_TERMINAL_TITLE で止めるか

- なぜ聞くか: README.md:129 の方針を変えるかはユーザ判断
- 選択肢: 現状維持 / 止める / 任せる
- 回答: 現状維持（設定しない。hook がイベントのたびに書き直すだけ）
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-002 （Q-001 の見直し）Claude Code 自身のタイトル書き込みを CLAUDE_CODE_DISABLE_TERMINAL_TITLE で止めるか

- なぜ聞くか: ユーザが実行後に方針を変えた
- 選択肢: 現状維持 / 止める / 任せる
- 回答: 止める。止めないと Claude Code にタイトルを横取りされる（Q-001 の現状維持を撤回）
- 確度: 確定
- 反映先: SPEC / 実装 / README
- 備考: Q-001 の回答より優先する。提示した選択肢2: link.sh などで ~/.claude/settings.json の env に CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 を入れ、README.md:129 も直す

## わかったこと

-

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
