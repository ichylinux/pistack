---
title: "cleanupはgit管理下を気にしない"
slug: "cleanupはgit管理下を気にしない"
number: 001
date: 2026-12-04
interviewer: "agent"
status: done
---

# ASK: cleanupはgit管理下を気にしない

## 目的

- 明らかにしたいこと: git 管理下を気にしない cleanup にするとき、`--allow-tracked` の互換と正典（ADR）更新の扱いを決める。
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実: 依頼は「ichy-cleanup は Git 管理下かどうかを気にする必要はない」。理由は自宅とオフィスの移動時に WIP コミットすることがあるため。現状は `cleanup-reviews.sh` が `--allow-tracked` 無しで追跡ファイルを KEEP する（`skills/ichy-cleanup/scripts/cleanup-reviews.sh:400,437`）。`--allow-tracked` は ichy-cleanup / ichy-review / ichy-execute / ichy-ask / ichy-fix / ichy-mode の SKILL と `test/tooling/test-docs-pistack.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-session-cleanup.sh`、`skills/ichy-retrospective/scripts/list-retro-targets.sh` に出る。`docs/adr/cleanup.md` ADR-002 にも「`--allow-tracked` は書かない」とある。
- 参照した根拠: skills/ichy-cleanup/SKILL.md, skills/ichy-cleanup/scripts/cleanup-reviews.sh, docs/adr/cleanup.md, test/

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

### Q-001 `--allow-tracked` はオプションごと削除しますか、互換のため残して無視しますか

- なぜ聞くか: 判定を外すだけならフラグを残して無視する選択もあるが、削除すると呼び出し側の誤用が即座に分かる。
- 選択肢: (a) オプションごと削除 / (b) 残すが無視
- 回答: (a) オプションごと削除（`--allow-tracked` を渡すと未知オプションで exit 1）
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

### Q-002 docs/adr/cleanup.md の `--allow-tracked` 記述を今回の範囲で直しますか

- なぜ聞くか: フラグを削除すると ADR-002 の一文が古くなり、正典と実装が乖離するため。
- 選択肢: (a) 今回の実装で ADR-002 の当該語だけ直す / (b) 今回は触らず ichy-adr に回す
- 回答: (a) 今回の実装で ADR-002 の当該語だけ直す
- 確度: 確定
- 反映先: SPEC / 実装
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- Q-001 `--allow-tracked` を削除するか、互換のため残して無視するか
- Q-002 `docs/adr/cleanup.md` ADR-002 の `--allow-tracked` 記述を今回直すか、`ichy-adr` に回すか

## 次のアクション

-
