---
title: "ichy-retrospective"
slug: "ichy-retrospective"
number: 001
date: 2026-12-03
interviewer: "agent"
status: done
---

# ASK: ichy-retrospective

## 目的

- 明らかにしたいこと: 新スキル `ichy-retrospective` の仕様（保存先、残す内容、出力形式、対象の選び方、起動経路、削除との関係）
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実:
  - pistack は skill を `skills/<name>/SKILL.md` に置き、`scripts/link.sh` で3ホストへ配る
  - セッションは `<cwd>/.pistack/sessions/` の `YYYY-MM-DD-<slug>-<NNN>-{SPEC,REVIEW,ASK}.md`
  - `ichy-cleanup` が「削除可能（DELETE 対象）」を判定する。ASK は cleanup の対象外
  - `ichy-mode` は `dispatch.sh <review|fix|execute|cleanup>` で子を1段だけ起動する
  - 新スキル追加時は README の「スキル一覧」見出しとの一致、`test/<name>/test-*.sh`、`./scripts/verify.sh` が必須
- 参照した根拠: README.md、skills/ichy-cleanup/SKILL.md、skills/ichy-mode/SKILL.md、shared/hosts.md、scripts/link.sh、scripts/verify.sh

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

### Q-001 保存先ディレクトリ名はどれか

- なぜ聞くか: 依頼の .pistack/retrospecives/ は retrospeCtives の typo の可能性がある。パスは後から変えにくい
- 選択肢: A: .pistack/retrospectives/ / B: .pistack/retrospecives/（依頼の綴り） / C: 別名
- 回答: B: .pistack/retrospecives/（依頼の綴りのまま）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 控えておくべき内容に何を含めるか

- なぜ聞くか: 残す内容の範囲が RETRO のテンプレートと抽出基準を決める
- 選択肢: A: 決定と理由 / 学び / 再利用パターン / 想定外 / 申し送り / B: 決定と理由だけ / C: セッション本文の要約
- 回答: A: 決定と理由 / 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り の5分類。
- 確度: 確定
- 反映先: SPEC
- 備考: 将来、決定と理由を Architecture Decision Record として蒸留する予定。RETRO の決定は「背景・決定・理由・影響」が後から ADR に切り出せる形にする（ADR 形式そのものを今作るのは範囲外）

### Q-003 出力ファイルの粒度と形式

- なぜ聞くか: 保存の単位が、採番・上書き・複数セッションの扱いを決める
- 選択肢: A: セッションごとに1ファイル / B: 実行ごとに集約した1ファイル / C: 追記型の単一ファイル
- 回答: A: セッションごとに1ファイル（YYYY-MM-DD-<slug>-RETRO.md）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-004 どのセッションを対象にするか

- なぜ聞くか: 対象の決め方が、抽出スクリプトの引数と既定値を決める
- 選択肢: A: cleanup が DELETE と判定するセッションだけ / B: 引数で指定したセッションだけ / C: 全セッション
- 回答: 単独起動の場合は A（cleanup が DELETE と判定する削除可能なセッション）。PdM（ichy-mode）からの呼び出しの場合は B（引数で指定されたセッション）。
- 確度: 確定
- 反映先: SPEC
- 備考: 起動経路によって既定の対象が変わる。PdM 経由はセッションを明示で渡す前提

### Q-005 起動経路をどこまで用意するか

- なぜ聞くか: ワーカーにするなら dispatch.sh・agents・shared/hosts.md・ichy-mode の標準パターンまで範囲に入る
- 選択肢: A: 単独 + ichy-mode ワーカー（cleanup 前に自動） / B: 単独 + ワーカー（自動では挟まない） / C: 単独のみ
- 回答: A: 単独スキル + ichy-mode のワーカー（retro）。cleanup の前に PdM が自動で挟む。
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-006 保存後に元セッションを削除するか

- なぜ聞くか: 削除は取り消せない。retrospective と cleanup の責務の境界を決める
- 選択肢: A: 削除しない（cleanup に任せる） / B: 保存成功時にその場で削除 / C: --apply 指定時だけ削除
- 回答: A: 削除しない。保存だけ行い、削除は ichy-cleanup に任せる（PdM 経由ならそのまま cleanup へ、単独なら別実行）。
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-007 ASK を RETRO の対象に含めるか

- なぜ聞くか: ASK には決定の理由が残るが、cleanup の対象外で既に保存されている。二重保存か、知識の集約かの選択
- 選択肢: A: 含める（ASK 自体は残す） / B: 含めない / C: ASK が done のときだけ含める
- 回答: A: 含める。同じ slug の ASK があれば Q&A から決定と理由・学びを拾って RETRO に入れる。ASK も同じセッションなら削除する（ユーザの追加回答。当初の「ASK は残す」を上書き）。
- 確度: 確定
- 反映先: SPEC
- 備考: ASK の削除主体は Q-009 で確定する。ichy-cleanup は現状 ASK を削除しない（SKILL.md「やらないこと」）ため、そのままでは実現しない

### Q-008 同じセッションを再度蒸留したとき（RETRO が既にある）の既定動作

- なぜ聞くか: RETRO は追記型ではない。上書きは過去の蒸留を失う
- 選択肢: A: スキップ（--force で上書き） / B: 常に上書き / C: 別番号で新規作成し古い RETRO を superseded に
- 回答: A: 既存 RETRO を残し、そのセッションはスキップ。--force で上書き。
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-009 ASK の削除は誰が行うか

- なぜ聞くか: ichy-cleanup は ASK を削除しない仕様。Q-007 の追加回答（同じセッションの ASK も削除）を実現する主体を決める
- 選択肢: A: ichy-cleanup を拡張して ASK も削除 / B: ichy-retrospective が ASK だけ削除 / C: PdM が cleanup 後に削除
- 回答: A: ichy-cleanup を拡張し、削除対象セッションと同じ slug の ASK も一緒に削除する。
- 確度: 確定
- 反映先: SPEC
- 備考: ichy-cleanup の「ASK は知識の記録として残す」「--apply で ASK を消さない」仕様を変更する。ASK の内容は RETRO に移っていることが前提

## わかったこと

- 保存先は `.pistack/retrospecives/`（依頼の綴り）。セッションごとに `YYYY-MM-DD-<slug>-RETRO.md` を作る
- 残す内容は 決定と理由 / 学び・教訓 / 再利用パターン / 想定外 / 申し送り の5分類。決定は将来 ADR に切り出せる「背景・決定・理由・影響」の形にする
- 単独起動の対象は cleanup が DELETE と判定するセッション。PdM 経由は引数で指定されたセッション
- `ichy-mode` のワーカー（`retro`）にし、cleanup の前に自動で挟む
- retro は保存だけ行い、削除はしない。既存 RETRO はスキップし `--force` で上書き
- 同じ slug の ASK も参照し、セッション削除時に ASK も削除する。削除は `ichy-cleanup` を拡張して行う

## 未解決・追加で聞きたいこと

- （解決済み）Q-001 保存先ディレクトリ名: `.pistack/retrospectives/` か、依頼どおり `.pistack/retrospecives/` か
- Q-002 残す内容の範囲: 決定と理由 / 学び / 再利用パターン / 想定外 / 申し送り のどれを残すか
- Q-003 出力の粒度と形式: セッションごと1ファイルか、実行ごとに集約した1ファイルか
- Q-004 対象の選び方: cleanup が DELETE と判定するセッションだけか、指定/全セッションか
- Q-005 起動経路: 単独スキルだけか、`ichy-mode` のワーカー（`retro`）にもするか、cleanup 前に自動か
- Q-006 保存後に元セッションを削除するか（cleanup を呼ぶか、別実行に任せるか）

## 次のアクション

- `ichy-execute` で SPEC 化と初回実装（対象: skills/ichy-retrospective、ichy-mode の retro ロール、ichy-cleanup の ASK 削除、README / shared/hosts.md / agents / test）
