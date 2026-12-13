---
title: "RETRO の開始日と cleanup の照合"
slug: "retro-の開始日と-cleanup-の照合"
number: 001
date: 2026-12-13
interviewer: "agent"
status: done
---

# ASK: RETRO の開始日と cleanup の照合

## 目的

- 明らかにしたいこと: RETRO の `session_date` と cleanup が照合する「セッション開始日」がずれる欠陥を、どこで直し、既存 RETRO とメッセージをどう扱うか。
- 回答の使い道: SPEC（実装は別セッション。今回は仕様のみ）

## 前提

- 既知の事実: `new-retro-file.sh` は「セッション開始日」を、渡されたレポートの日付以下で最も新しい開始日として決める（`skills/ichy-retrospective/scripts/new-retro-file.sh:258-266`）。ichy-mode はループ出口の `retro` に最新 `*-REVIEW.md` を渡す（ADR-003）。そのため、ASK / SPEC が前日で REVIEW が翌日という複数日セッションでは RETRO の `session_date` が翌日になり、cleanup が照合する「SPEC / REVIEW の最古日付」（ADR-006 @ cleanup）と一致せず、`no RETRO for this session; run ichy-retrospective first` で削除できない。実際に `セッション完了時のコミット` で発生し、PdM が RETRO のフロントマター（`session_date` / `session_id` / `sessions` と本文の開始日）を手で直して回避した。retro の再起動はループ出口の規則で禁止され、新しい RETRO を作ると重複する。
- 参照した根拠: `skills/ichy-retrospective/scripts/new-retro-file.sh:250-300`、`skills/ichy-cleanup/scripts/cleanup-reviews.sh` の RETRO 照合、`docs/adr/cleanup.md` ADR-003 / ADR-006、`docs/adr/ichy-mode.md` ADR-003（retro に渡すのは最新 REVIEW だけ）、`docs/adr/retrospective.md`。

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

### Q-001 直す場所。RETRO を作るときに本当のセッション開始日（SPEC / REVIEW の最古日付）を記録する（new-retro-file.sh 側）か、ichy-mode が渡す対象を変えるか、cleanup の照合を緩めるか。

- なぜ聞くか: 記録を正しくしつつ、既存のずれも cleanup が沈黙せず気づけるようにしたいため。
- 選択肢: 1. retro 側 / 2. ichy-mode 側（ADR-003 supersede） / 3. cleanup 側（照合を緩める） / 4. 1 と 3 の併用
- 回答: 4. 1 と 3 の併用。new-retro-file.sh が SPEC / REVIEW の最古日付を開始日にし、cleanup 側も照合の理由を分けて検出できるようにする。
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 同じずれを持つ既存 RETRO の扱い。

- なぜ聞くか: 既存の RETRO が cleanup を止め続けるのを避けたいため。
- 選択肢: 1. 遡らない / 2. 検出だけ / 3. 遡って直す
- 回答: 3. 遡って直す。ずれている RETRO の session_date / session_id / sessions と本文の開始日を、正しい開始日（SPEC / REVIEW の最古日付）に書き換える。
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-003 cleanup が「RETRO はあるが開始日が合わない」と検出したときの振る舞い。

- なぜ聞くか: cleanup は他スキルの成果物を書き換えず、不可逆な削除の前に人へ返すため（PdM の安全性の説明を踏まえた回答）。
- 選択肢: 1. 理由だけ / 2. 理由と直し方 / 3. 自動で直して削除 / 4. 既定は 2、明示時だけ直す
- 回答: 2. 削除せず、理由と直し方（どの日付に直すか）を出す。cleanup は RETRO を書き換えない。
- 確度: 確定
- 反映先: SPEC
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- Q1 直す場所。RETRO を作るときに本当のセッション開始日（SPEC / REVIEW の最古日付）を記録する（`new-retro-file.sh` 側）か、ichy-mode が渡す対象を変えるか、cleanup の照合を緩めるか。
- Q2 既存 RETRO（同じずれを持つもの）を遡って直すか、今後の新規だけにするか。
- Q3 ずれを検出したときの cleanup の理由表示を、`no RETRO` から分けるか。

## 次のアクション

-
