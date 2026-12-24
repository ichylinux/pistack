---
title: "フェーズ1 ichy-durable最小構成"
slug: "フェーズ1-ichy-durable最小構成"
number: 001
date: 2026-12-24
interviewer: "agent"
status: done
---

# ASK: フェーズ1 ichy-durable最小構成

## 目的

- 明らかにしたいこと: ichy-durable（夜間実行ランナー）と ichy-autonomous（複数タスクの対話入口）の最小構成を、テスト付きで実装する
- 回答の使い道: SPEC / 実装

## 前提

- フェーズ: 1/2
- フェーズ一覧（実施順）:
  1. フェーズ1 ichy-durable最小構成
  2. フェーズ2 ichy-durable運用オプション
- このフェーズの範囲: `bin/ichy-durable` の最小実装（単一入口: 未完了 queue の再開、無ければ `pi` 対話起動で `ichy-autonomous` を実行→無人ループ）、`skills/ichy-autonomous/SKILL.md`（複数タスク選択、序盤ヒアリング一括で ASK を `ready` に、`.pistack/runs/<id>/queue` 作成）、Claude 5h 上限パターンの追加、usage API による 5h/7d 確認、`five_hour.resets_at` 待ちと `続き` 再開、`--mode wait|payg`（既定 wait）、`--deadline`、再開回数上限、サブスク限定 pool の一時設定、`link.sh` の `bin/` → `~/.local/bin` 対応、テスト
- 範囲外（フェーズ2）: 走行中の question の park、`--payg-after` の期限エスカレーション、7 日枠到達時の詳細、朝のサマリログ整備、usage API の macOS 対応
- 前のフェーズへの依存: なし
- 既知の事実:
  - ランナー名は `ichy-durable`、新スキルは `ichy-autonomous`。`bin/` にシェルスクリプトを置く
  - 利用上限の検出・フォールバックは pi ホスト（`dispatch.sh` / `quota-fallback.sh`）が対象。ランナーは `pi` を起動する
  - wait モードは `ICHY_SETUP_CONFIG` でサブスク要素だけの一時 `models.conf` を渡す。通常の `models.conf` は書き換えない
  - `inherit`（PdM のモデル）は最後の候補として残し、PdM が payg なら上限時に payg に戻るのは許容
  - UX: `ichy-durable` が単一入口。未完了 queue が無ければ対話用に `pi` を起動して `/skill:ichy-autonomous` を実行し、queue 作成後に同じプロセスで無人ループへ入る。`/skill:ichy-autonomous` 単体は対話パートのみで、`ichy-durable --queue <id>` を案内する（バックグラウンド起動はしない）
  - 既存 ichy-mode の手順は二重管理せず、`ichy-autonomous` は ichy-mode を参照する薄い差分スキルにする
  - コミットモードは resolved（ローカル pi）。検証は `scripts/verify.sh`、テストは `test/<name>/test-*.sh`
- 参照した根拠: README.md（レイアウト・link.sh の配布対象）、scripts/verify.sh（README のスキル一覧突合・シェル検証）、shared/hosts.md（利用上限は pi の dispatch.sh のみ）、skills/ichy-mode/SKILL.md・scripts/quota-fallback.sh（フォールバック規則と終端パターン）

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
