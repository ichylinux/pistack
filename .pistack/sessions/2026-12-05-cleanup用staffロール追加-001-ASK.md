---
title: "cleanup用staffロール追加"
slug: "cleanup用staffロール追加"
number: 001
date: 2026-12-05
interviewer: "agent"
status: done
---

# ASK: cleanup用staffロール追加

## 目的

- 明らかにしたいこと: `cleanup` を `reviewer` から新しいロール（仮称 `staff`）へ移すか、その範囲と名前、設定値、既存 review への影響
- 回答の使い道: SPEC（`cleanup用staffロール追加`）と実装

## 前提

- 既知の事実:
  - 現行ロールは4つ（`pdm` / `implementer` / `reviewer` / `techlead`）。`ichy-setup/SKILL.md:14-21`
  - ステップ→ロール対応は `execute`/`fix`→`implementer`、`review`/`cleanup`→`reviewer`、`retro`→`techlead`。`skills/ichy-mode/SKILL.md:34`
  - ロール名は `shared/hosts.md`（ステップ表・fallback）、`skills/ichy-mode/scripts/dispatch.sh:182-184`、`skills/ichy-mode/scripts/quota-fallback.sh:437`、`skills/ichy-setup/scripts/ichy-models.sh:44` の `ROLES` に散在する
  - `cleanup` の削除判定は `cleanup-reviews.sh` に集約され、モデル側の判断は薄い。一方 `--apply` は不可逆削除＋削除コミットを行う。`skills/ichy-cleanup/SKILL.md`
  - 未完了セッション `セッションslug上限を40文字に`（`-002-REVIEW.md`、must-fix 2件が open）の変更が未コミットで作業ツリーに残っている
- 参照した根拠: `skills/ichy-setup/SKILL.md`、`skills/ichy-mode/SKILL.md`、`shared/hosts.md`、`skills/ichy-cleanup/SKILL.md`、`docs/adr/`（ロール一覧の ADR は無い）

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

### Q-001 作業ツリーに未完了セッション セッションslug上限を40文字に の変更が未コミットで残っている（-002-REVIEW.md の must-fix が2件 open）。staff 作業は別タイトルなので新規セッションで進められるが、git diff ベースのレビューで差分が混ざる。どちらを先にするか

- なぜ聞くか: 未コミット差分が別セッションのものなので、レビュー対象を混ぜないため
- 選択肢: 1. staff を先に / 2. slug 40文字の fix を先に
- 回答: staff 作業を先に進める。既存の未コミット差分は範囲外として扱う
- 確度: 確定
- 反映先: SPEC / 実行順序
- 備考: なし

### Q-002 staff の位置づけ: cleanup 専用か、複数スキルを載せる汎用ロールか（名前も連動）

- なぜ聞くか: ロール名と docs/adr に残す設計の軸を決めるため
- 選択肢: 1. cleanup 専用（名前も cleanup） / 2. 汎用 staff / 3. cleanup 専用だが名前は staff
- 回答: 汎用ロールにする（名前は staff）。cleanup を最初の住人にし、将来は軽い retro や軽い fix も載せられる
- 確度: 確定
- 反映先: SPEC / docs/adr / shared/hosts.md
- 備考: なし

### Q-003 staff の入居条件を「判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ」の1行でよいか（Yes/No）

- なぜ聞くか: 汎用ロールの境界を決めないと、将来 fix や retro を staff に載せるかで判断が割れるため
- 選択肢: なし
- 回答: Yes。docs/adr と ichy-setup/SKILL.md にその1行を書く
- 確度: 確定
- 反映先: SPEC / docs/adr / skills/ichy-setup/SKILL.md
- 備考: なし

### Q-004 モデル値を今回の変更に含めるか

- なぜ聞くか: ロールを足しても値が未設定なら親継承のままで、安いモデルに落とす目的が果たされないため
- 選択肢: 1. 含める / 2. ロール定義だけ（当面 inherit）
- 回答: 含める。staff の pi provider/model/thinking と Cursor / Claude の slug も設定する
- 確度: 確定
- 反映先: models.conf / ichy-setup 手順
- 備考: なし

### Q-005 pi ホストの staff に設定するモデルはどれか

- なぜ聞くか: cleanup は判断がスクリプト側にあるので、安く速いモデルを選べる。実際の値はユーザしか決められない
- 選択肢: 1. deepseek-v4.1-flash / 2. deepseek-v4-flash / 3. gemini-3.5-flash-lite / 4. 指示する
- 回答: commandcode/deepseek/deepseek-v4.1-flash、thinking は medium
- 確度: 確定
- 反映先: models.conf [pi] staff_provider/model/thinking
- 備考: なし

### Q-006 Cursor と Claude の staff slug は何にするか

- なぜ聞くか: Cursor の slug は pi の一覧から確認できないため、推測で書かない
- 選択肢: 1. composer-2.5 + haiku / 2. composer-2.5-high + haiku / 3. 指示する
- 回答: cursor=compose-2.5-fast / claude=haiku
- 確度: 暫定
- 反映先: models.conf [cursor] staff_cursor_model / [claude] staff_claude_model
- 備考: 回答は compose-2.5-fast。既存設定の表記（composer-2.5-high、pi 側は composer-2.5:fast）から composer の綴りの可能性がある。Q-007 で確認する

### Q-007 回答の compose-2.5-fast は composer-2.5-fast の意味でよいか（Yes/No）

- なぜ聞くか: Cursor の slug を綴り間違いのまま設定すると子起動が失敗するため
- 選択肢: なし
- 回答: Yes
- 確度: 確定
- 反映先: models.conf [cursor] staff_cursor_model
- 備考: なし

## わかったこと

- staff は汎用ロール（cleanup が最初の住人、将来は軽い retro / fix も載せ得る）。名前は `staff`
- 入居条件: 判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ
- モデル値は今回入れる: pi = `commandcode/deepseek/deepseek-v4.1-flash` / thinking `medium`、cursor = `composer-2.5-fast`、claude = `haiku`
- 既存の未コミット差分（`セッションslug上限を40文字に`）は範囲外。staff 作業を先に進める
- cleanup は不可逆削除と削除コミットを行うので「軽い」ではなく「判断がスクリプト側」で安いモデルに載せる

## 未解決・追加で聞きたいこと

- なし（7問すべて回答済み）

## 次のアクション

- `cleanup用staffロール追加` の SPEC を作り、`execute` にこの ASK を `判断:` として渡す
