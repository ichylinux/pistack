---
title: "subagent model display"
slug: "subagent-model-display"
number: 001
date: 2026-12-03
interviewer: "agent"
status: done
---

# ASK: subagent model display

## 目的

- 明らかにしたいこと: ichy-mode でセッションを動かしているとき、サブエージェント（execute / review / fix / retro / cleanup）が実際にどのモデルで動いたかを、どこにどう表示するか。
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実:
  - `skills/ichy-mode/scripts/dispatch.sh` は `--dry-run` のときだけ `provider=` / `model=` / `thinking=` を出す。通常実行では出さない（`--verbose` のときだけ argv を stderr に出す）。
  - PdM の bash 呼び出しは子の終了まで返らないため、「起動時の表示」は実際には子の完了後にまとめて見える。
  - 子は親の `PI_*` を継承するので、子の自己申告は `--provider` / `--model` で上書きされた実際値と一致しないことがある。
  - Cursor / Claude Code は `dispatch.sh` を通らない（Task 起動）。モデルは `[cursor]` / `[claude]` の slug か親継承になる。
  - 現在値: implementer=`cursor` / `grok-4.7@500k`（effort は親の `high`）、reviewer / pdm は親継承（`commandcode` / `deepseek/deepseek-v4.1-flash` / `high`）。
  - `test/ichy-mode/test-dispatch.sh` は fake pi で argv と終了コードだけを検証している。
  - 題名 `subagent model display` の ASK は無い。未完了の `ichy-setup-cross-host-write`（review-open）は対象にしない。
- 参照した根拠: skills/ichy-mode/SKILL.md「モデルとホスト」「報告フォーマット」、skills/ichy-mode/scripts/dispatch.sh:226-300（モデル解決と dry-run 出力）、shared/hosts.md「モデル解決の優先順」、README.md、test/ichy-mode/test-dispatch.sh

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

### Q-001 表示する場所: (a) dispatch.sh が通常実行でも stderr に1行 / (b) PdM の最終報告に「モデル」行 / (c) 両方 / (d) 子の要約に自分のモデル行

- なぜ聞くか: なし
- 選択肢: (a) dispatch.sh のみ / (b) PdM 報告のみ / (c) 両方 / (d) 子の要約
- 回答: (c) 両方。加えて pi の場合はターミナルタイトルにも出す。
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-002 タイトルに出すモデル値を拡張はどこから取るか: (a) dispatch.sh の stderr 行を bash 結果から読む / (b) dispatch.sh が状態ファイルを書き拡張が読む / (c) 拡張が models.conf を直接読む / (d) 任せる

- なぜ聞くか: なし
- 選択肢: (a) stderr 行 / (b) 状態ファイル / (c) models.conf / (d) 任せる
- 回答: (b) 状態ファイル。加えて、ichy-mode からディスパッチされたスキル名（ichy-review / ichy-fix など）も表示する。
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-003 状態ファイルとタイトルの寿命: (a) 直近を残す / (b) 子の実行中だけ、終了時に削除して ichy-mode に戻す / (c) セッション中ずっと / (d) 任せる

- なぜ聞くか: なし
- 選択肢: (a) 直近を残す / (b) 実行中だけ / (c) セッション中ずっと / (d) 任せる
- 回答: (b) 子の実行中だけ。終了時に状態ファイルを削除し、タイトルは ichy-mode に戻す。
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-004 解決値が空のとき（親の PI_MODEL も空、provider だけ等）の表記

- なぜ聞くか: なし
- 選択肢: (a) inherit / (b) 項目を落とす / (c) unknown / (d) 任せる
- 回答: (a) inherit と出す。
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-005 PdM の最終報告にモデルをどう書くか

- なぜ聞くか: なし
- 選択肢: (a) 結果行に付ける / (b) 専用1行 / (c) 最後の子だけ / (d) 任せる
- 回答: (b) 専用の「モデル」1行にまとめる（例: execute=cursor/grok-4.7@500k high / review=commandcode/… high）。
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-006 変更範囲と検証

- なぜ聞くか: なし
- 選択肢: (a) 全部 / (b) 実装のみ / (c) 実装+テスト / (d) 任せる
- 回答: (a) 全部含める。dispatch.sh（状態ファイル + stderr 1行）、extensions/pistack-title.ts（タイトル）、skills/ichy-mode/SKILL.md（報告フォーマット）、shared/hosts.md（必要なら）、README、test/ichy-mode/test-dispatch.sh と test/tooling/test-pistack-title.sh に自動テスト。コミット・プッシュはしない。
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- Q1 表示する場所: (a) `dispatch.sh` が通常実行でも stderr に1行（role と provider/model/ thinking）/ (b) PdM の最終報告に「モデル」行 / (c) 両方 / (d) 子の要約（各 SKILL.md の要約）に自分のモデル行
- Q2 対象ホスト: pi のみ（`dispatch.sh`）か、Cursor / Claude Code も SKILL.md の文面で同じ表示を約束するか
- Q3 表示する値: dispatch が渡した解決済みの値を出すか、子の自己申告を出すか。親継承で値が空のとき何を出すか（`inherit (parent)` / 親の `PI_MODEL` まで解決 / 空欄）
- Q4 常時表示か `--verbose` 限定か（stderr の既存消費者とテストへの影響）
- Q5 受け入れ基準: `test/ichy-mode/test-dispatch.sh` に stderr 1行の検証を足すか。README（と `shared/hosts.md`）も更新するか
- Q6 範囲と禁止: 変更してよい範囲は `skills/ichy-mode` + `shared/hosts.md` + README + `test/` に限定でよいか。コミット・プッシュはしない（既定）

## 次のアクション

-
