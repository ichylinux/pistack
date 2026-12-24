---
title: "フェーズ2 ichy-durable運用オプション"
slug: "フェーズ2-ichy-durable運用オプション"
number: 001
date: 2026-12-24
interviewer: "agent"
status: ready
---

# ASK: フェーズ2 ichy-durable運用オプション

## 目的

- 明らかにしたいこと: フェーズ1の夜間ランナーに運用オプション（question の park、期限エスカレーション、7 日枠、サマリログ、macOS の usage API 対応）を追加する
- 回答の使い道: SPEC / 実装

## 前提

- フェーズ: 2/2
- フェーズ一覧（実施順）:
  1. フェーズ1 ichy-durable最小構成
  2. フェーズ2 ichy-durable運用オプション
- このフェーズの範囲: 走行中の question を park して次タスクへ進むポリシー、`--payg-after` の期限エスカレーション、7 日枠到達時の停止・報告、朝のサマリログ整備、usage API の macOS 対応
- 範囲外（フェーズ1）: `bin/ichy-durable` の最小実装、`skills/ichy-autonomous/SKILL.md`、Claude 5h パターン、`resets_at` 待ちと再開、`--mode wait|payg`、`--deadline`、再開回数上限、サブスク限定 pool、`link.sh` の `bin/` 対応、テスト
- 前のフェーズへの依存: フェーズ1（`ichy-durable` と queue の仕組み）
- 既知の事実:
  - ランナーは `bin/ichy-durable`、対話入口は `skills/ichy-autonomous/SKILL.md`
  - フェーズ1 の既定は wait モード、`--mode wait|payg`、`--deadline`、再開回数上限
  - `inherit`（PdM のモデル）は最後の候補として残し、PdM が payg なら payg に戻るのは許容
  - コミットモードは resolved（ローカル pi）
- 参照した根拠: shared/hosts.md（利用上限・quota-fallback）、skills/ichy-mode/SKILL.md（序盤ゲート・引き継ぎ・ループ出口）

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

### Q-001 この分割案で進めますか？

- なぜ聞くか: 大きな要件を、動く状態で終わる単位に分けるため
- 選択肢: 1. この分割案で進める / 2. 分割せずに進める
- 回答: この分割案で進める。修正: 2フェーズ構成に変更し、フェーズ1に ichy-autonomous を含める。ichy-durable を単一入口とし、未完了 queue が無ければ対話で ichy-autonomous を起動してから無人ループへ入る。/skill:ichy-autonomous 単体は対話パートのみで ichy-durable --queue <id> を案内する
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 ichy-autonomous を配布するホスト

- なぜ聞くか: 入口スキルの配布範囲を決めるため
- 選択肢: 1. 3 ホストすべて（pi / Cursor / Claude Code） / 2. pi だけ
- 回答: 3 ホストすべて（pi / Cursor / Claude Code。ichy-mode / ichy-setup と同じ扱い）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
