---
title: "commandcode の ZDR 対応"
slug: "commandcode-の-zdr-対応"
number: 001
date: 2026-12-30
interviewer: "agent"
status: done
---

# ASK: commandcode の ZDR 対応

## 目的

- 明らかにしたいこと: 依頼「commandcode の ZDR に対応して」で、何を変えるか（対象と範囲）を決める
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実: Command Code の Provider API は `x-cmd-zdr: 1` ヘッダ（CLI では `CMD_ZDR=1`）で zero data retention（ZDR）を有効にする。ZDR では ZDR 対応の上流のみにルーティングされ、上流がないモデルは 422 `cmd_zdr_no_providers` で失敗する。ZDR で上流が変わると、モデルによっては料金が上がることがある。
- 既知の事実: このマシンの pi には `pi-commandcode-provider` 0.8.14 が入っており、ZDR の opt-in を `~/.pi/agent/settings.json` の `commandcode.enableZDR: true` または `CMD_ZDR=1` で扱える。現在の `~/.pi/agent/settings.json` に `commandcode.enableZDR` は無い。
- 既知の事実: pistack のスキル・スクリプトは Command Code の API を直接呼ばず、サブエージェントの起動は `pi` 経由である。`~/.config/pistack/models.conf` の commandcode の一覧に、ZDR 非対応と文書に明記されたモデル（`typesafe/jev`、`claude-fable-5` / `5.1` など）は入っていない。
- 参照した根拠: https://commandcode.ai/docs/provider#zero-data-retention-zdr 、https://commandcode.ai/docs/resources/zdr 、`~/.pi/agent/settings.json`、`pi-commandcode-provider` の README と `src/zdr.ts`、`shared/hosts.md`、`skills/ichy-mode/SKILL.md`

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

### Q-001 この依頼で変える対象はどれか

- なぜ聞くか: 「対応」の対象がこのマシンの pi の設定なのか pistack のリポジトリなのかを決めると、変更先と SPEC の範囲が決まるため
- 選択肢: 1. このマシンの pi で commandcode の ZDR を有効にする / 2. pistack のリポジトリに ZDR 対応を入れる / 3. 両方
- 回答: 1 と 2 両方で
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 pistack 側では ZDR にどう対応するか

- なぜ聞くか: pistack 側の変更の種類（自動フォールバックか、候補・一覧からの除外か、文書だけか）を決めるため
- 選択肢: 1. ZDR で 422 になったモデルを別モデルへ切り替えて再起動する / 2. ZDR が有効なとき ichy-setup の候補や一覧から ZDR 非対応モデルを外す / 3. 文書だけ / 4. その他
- 回答: 2
- 確度: 確定
- 反映先: SPEC
- 備考: なし

## わかったこと

- このマシンの pi で ZDR を有効にする。
- pistack 側では、ZDR が有効なとき `ichy-setup` の候補や一覧から ZDR 非対応モデルを外す（既知の非対応モデルを判定表に持つ）。

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

- `ichy-setup` と pi の設定を更新し、関連するテストと文書を揃える
