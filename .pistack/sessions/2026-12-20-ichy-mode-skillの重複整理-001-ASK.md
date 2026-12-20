---
title: "ichy-mode SKILLの重複整理"
slug: "ichy-mode-skillの重複整理"
number: 001
date: 2026-12-20
interviewer: "agent"
status: in-progress
---

# ASK: ichy-mode SKILLの重複整理

## 目的

- 明らかにしたいこと: `skills/ichy-mode/SKILL.md` の重複文と例外の再列挙を、契約文を残してどこまで削るか、テストと合格条件をどうするか。
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実: 会話の合意は「決定的スクリプトとの契約文は残し、同一文の重複と他節の例外再列挙は削る」。`skills/ichy-mode/SKILL.md` は603行。同一文が複数回現れる（「ドライランだけの cleanup、箇所が明らかな小さい fix、差分が小さい再レビュー、短いセッションの retro」2回、「他タイトルと未解決セッションは消さない」4回、「序盤ゲートは始めず、claim は取得しない」6回）。`docs/adr/ichy-mode.md` ADR-008 は「席を外せる一言の条件の正本は専用の節だけにし、他の箇所は節を指す」と決めているが、原則・手順・標準パターンに条件が再列挙されている。doc テストが SKILL.md の文言を固定している（`test/ichy-mode/`、`test/tooling/test-docs-pistack.sh` は SKILL.md を82箇所参照）。
- 参照した根拠: `skills/ichy-mode/SKILL.md`、`docs/adr/ichy-mode.md` ADR-008、`docs/adr/verify.md` ADR-006、`test/ichy-mode/`、`test/tooling/test-docs-pistack.sh`、`scripts/verify.sh`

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

### Q-001 対象ファイルの範囲

- なぜ聞くか: 変更範囲とテストの範囲が決まるため
- 選択肢: 1. skills/ichy-mode/SKILL.md だけ / 2. SKILL.md と HOSTS.md / 3. ichy-* スキル全体
- 回答: ichy-* スキル全体：各 SKILL.md の同じ種類の重複もまとめて整理する
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 削る基準

- なぜ聞くか: 削除の許容範囲と振る舞い互換が決まるため
- 選択肢: 1. 重複と再列挙の削除だけ / 2. 言い回しの短縮も許す / 3. 振る舞いの変更も許す
- 回答: 言い回しの短縮も許す：重複を削ったうえで、残す文も短くしてよい。振る舞いは変えない
- 確度: 確定
- 反映先: SPEC
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- Q-001 対象ファイルの範囲（`skills/ichy-mode/SKILL.md` だけか、他スキルや `shared/hosts.md` も含めるか）
- Q-002 削る基準（重複と再列挙の削除だけか、言い回しの短縮や振る舞いの変更まで許すか）
- Q-003 doc テストの扱い（削った文を固定するテストの期待更新と、重複再発を落とすテストを足すか）
- Q-004 完了の合格条件（`scripts/verify.sh` の pass に加えて、行数の目標を置くか）

## 次のアクション

-
