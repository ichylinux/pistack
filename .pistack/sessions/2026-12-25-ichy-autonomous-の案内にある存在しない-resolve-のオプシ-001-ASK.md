---
title: "ichy-autonomous の案内にある存在しない resolve のオプションを直す"
slug: "ichy-autonomous-の案内にある存在しない-resolve-のオプシ"
number: 001
date: 2026-12-25
interviewer: "agent"
status: ready
---

# ASK: ichy-autonomous の案内にある存在しない resolve のオプションを直す

## 目的

- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか
- 回答の使い道: SPEC と実装

## 前提

- 作業: skills/ichy-autonomous/SKILL.md が案内する `request-menu.sh resolve --menu "<一覧ファイル>" --choice <番号>` を、実在する `resolve --answer "<番号>" --from <一覧ファイル>` に直す。案内のコマンドが実際のスクリプトで動くことを確かめるテストを足し、関連テストが通れば終わり。
- 背景: 取りやめた ASK の掃除を実装したときに見つかった。その作業の範囲外なので直さなかった。案内どおりに実行すると引数の誤りで失敗する。
- 現状（2026-12-25 に確認）: 2026-12-25 に確認: skills/ichy-autonomous/SKILL.md:29 が --menu と --choice を案内している。skills/ichy-mode/scripts/request-menu.sh:6 と :90 が受け付けるのは --answer と --from で、--menu と --choice は無い。test/ichy-autonomous に --choice を検査するテストは無い。
- 申し送り元: 2026-12-25-取りやめた-ask-を掃除の対象にする H-002 未修正（今回の範囲外）: `skills/ichy-autonomous/SKILL.md` は `request-menu.sh resolve --menu ... --choice ...` と案内しているが、そのオプションは無い。正しくは `resolve --answer "<回答>" --from <一覧ファイル>` である。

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
- 選択肢: この範囲で進める / 範囲を変える / 行わない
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
