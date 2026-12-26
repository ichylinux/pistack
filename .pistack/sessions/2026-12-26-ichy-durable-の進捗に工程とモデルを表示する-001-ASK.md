---
title: "ichy-durable の進捗に工程とモデルを表示する"
slug: "ichy-durable-の進捗に工程とモデルを表示する"
number: 001
date: 2026-12-26
interviewer: "agent"
status: ready
---

# ASK: ichy-durable の進捗に工程とモデルを表示する

## 目的

- 明らかにしたいこと: ichy-durable の進捗表示に、各タスクが ichy-mode のフローのどの段階（spec / execute / review / fix / retro / cleanup など）を、どのモデルで処理しているかを出す範囲と見せ方
- 回答の使い道: SPEC と実装

## 前提

- 作業: `bin/ichy-durable` の進捗表示（端末のイベント行・状態行）と `summary.txt` に、実行中のタスクの現在の段階と処理中のモデルを表示する。
- 現状: 端末の状態行は「実行中 [01/03] 題名（試行 1） | 経過 2m05s」、イベント行はタスクの開始・再開・完了・待機・停止だけを出す（README.md:200、bin/ichy-durable:197-240）。`summary.txt` はタスクごとの状態・試行回数・理由・総経過時間を出す（bin/ichy-durable:792-904）。
- 段階とモデルの情報源の候補: `skills/ichy-mode/scripts/dispatch.sh` が子の起動ごとに stderr へ `dispatch: model <role> <skill> <label>` を出し、タイトル状態ファイル（`${TMPDIR:-/tmp}/pistack-subagent-title-<repo>_<session>`、1行目 skill・2行目 label・3行目期限）を書く（dispatch.sh:420-488、548-549、共有 HOSTS.md「サブエージェントのモデル表示」）。`ichy-durable` は pi に `ICHY_DURABLE_ATTEMPT` を渡して起動している（bin/ichy-durable:1588-1594）。PdM 自身のモデルは子の起動ではないため、この状態ファイルには出ない。
- 参照した根拠: README.md:190-200、bin/ichy-durable:116-240,792-904,1400-1749、skills/ichy-mode/scripts/dispatch.sh:396-560、shared/hosts.md')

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

### Q-001 進捗に段階とモデルを出す範囲はどこか

- なぜ聞くか: どこに表示するかを決めるため
- 選択肢: 端末の状態行・イベント行と summary.txt に出す / 端末の状態行・イベント行だけに出す / 端末の状態行だけに出す / 端末の状態行・イベント行、summary.txt、runner.log のすべてに出す
- 回答: 端末の状態行・イベント行、summary.txt、runner.log のすべてに出す
- 確度: 確定
- 反映先: 実装
- 備考: なし

### Q-002 PdM 自身が動いている間（子が動いていない間）の表示はどうするか

- なぜ聞くか: 子の段階と PdM の作業中の両方を見せ方を決めるため
- 選択肢: 具体的な段階名も出しモデルも出す / 「PdM」と一括で出しモデルも出す / 「PdM」とだけ出しモデルは出さない / 子が動いている間だけ出す
- 回答: 「PdM」と一括で出し、モデルは PdM のモデルを出す
- 確度: 確定
- 反映先: 実装
- 備考: なし

### Q-003 モデルの表記はどうするか

- なぜ聞くか: 表示するモデルの粒度を決めるため
- 選択肢: provider/model effort / provider/model だけ / モデル名だけ
- 回答: ichy-mode の報告と同じ provider/model effort（例: anthropic/claude-... high、inherit は inherit）
- 確度: 確定
- 反映先: 実装
- 備考: なし

### Q-004 summary.txt に残す情報はどうするか

- なぜ聞くか: 結果の要約にどこまで残すかを決めるため
- 選択肢: 最後に処理した段階とモデルを残す / 通った段階とモデルの履歴を残す / 残さない
- 回答: タスクごとに、通った段階とモデルの履歴を残す
- 確度: 確定
- 反映先: 実装
- 備考: なし

### Q-005 段階の表記はどうするか

- なぜ聞くか: 画面や summary に出す段階のラベルを決めるため
- 選択肢: ichy-mode のステップ名と PdM / 日本語の段階名と PdM / 役割名と PdM
- 回答: ichy-mode のステップ名（spec / execute / review / fix / retro / cleanup）と PdM
- 確度: 確定
- 反映先: 実装
- 備考: なし

## わかったこと

- 表示先は、端末の状態行・イベント行、`summary.txt`、`runner.log` のすべて。
- 子が動いていない間（PdM 自身の作業中）は「PdM」と一括で表示し、モデルも PdM のモデルを出す。
- モデルの表記は ichy-mode の報告と同じ `provider/model effort`（inherit は `inherit`、effort が無ければ付けない）。
- `summary.txt` にはタスクごとに、通った段階とモデルの履歴を残す。
- 段階の表記は ichy-mode のステップ名（`spec` / `execute` / `review` / `fix` / `retro` / `cleanup`）と `PdM`。

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
