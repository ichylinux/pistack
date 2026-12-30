---
title: "ZDRのon/offをmodels.confで管理"
slug: "zdrのon-offをmodels.confで管理"
number: 001
date: 2026-12-30
interviewer: "agent"
status: in-progress
---

# ASK: ZDRのon/offをmodels.confで管理

## 目的

- 明らかにしたいこと: commandcode の ZDR の on/off を models.conf でどう持ち、既存の判定（環境変数と pi の settings.json）とどう関係させるか
- 回答の使い道: SPEC と実装

## 前提

- 作業: ZDR の on/off を models.conf で設定・表示できるようにし、ZDR 非対応 commandcode モデルの除外と `set --check` の拒否をその値に従わせる。終わったと言える状態: models.conf の ZDR の値が `show` / `set` / `unset` で読み書きでき、除外と拒否がその値で切り替わり、既存の `models.conf` と終了コードの契約が保たれる。範囲外: ZDR 非対応モデルの判定表の見直しと、pi 側（settings.json）の ZDR 設定の変更。
- 背景: ユーザ依頼「ZDRのon/offをmodels.confで管理したい」（2026-12-30、まずメモだけ作る）。現状 ZDR の有効判定は pistack の設定ファイルではなく、環境変数と pi の settings.json にある。
- 現状（2026-12-30 に確認）: ZDR 有効判定は `CMD_ZDR=1` / `COMMANDCODE_ZDR=1` を優先し、どちらも無ければ `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/settings.json` の `commandcode.enableZDR` がリテラル `true` のときだけ有効。ZDR 有効時は固定表4件（`typesafe/jev`、`typesafe/jev-1.14.0`、`claude-fable-5`、`claude-fable-5-1`）を `list` / `get pool` / `candidates` から外し、`set --pool ... --check` は exit 2 で拒否して何も書かない。`show` は保存値をそのまま表示する（`skills/ichy-setup/scripts/ichy-models.sh:779-860` 付近、`skills/ichy-setup/SKILL.md:56,156-162`、`shared/hosts.md:148,152`）。
- 現状（models.conf）: 書式は git config 形式の v2 で、`[pistack]` の `version = 2`、`[pi]` / `[cursor]` / `[claude]` の `model =` 列、`language`、`max_effort` を持つ。`~/.config/pistack/models.conf` に ZDR の項は無い。
- 参照した根拠: `skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`~/.config/pistack/models.conf`、`.pistack/retrospecives/2026-12-30-commandcode-の-zdr-対応-RETRO.md`（D-001〜D-004）。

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

### Q-001 ZDR の値は models.conf の値をどう使い、既存の判定（環境変数と pi の settings.json）とどう関係させるか

- なぜ聞くか: models.conf で管理する以上、未設定時の既定と既存の判定の優先順を決めないと実装とテストの前提が決まらないため
- 選択肢: models.conf を最優先にし、未設定のときだけ今の判定（環境変数 → settings.json）に従う / models.conf の値だけを使い、未設定は無効 / models.conf の値だけを使い、未設定は有効 / 別の決め方
- 回答:
- 確度: 未回答
- 反映先: SPEC
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- Q-001: ZDR の値は models.conf の値をどう使い、既存の判定（環境変数と pi の settings.json）とどう関係させるか

## 次のアクション

-
