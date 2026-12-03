---
title: "READMEセッションワークフロー図"
number: 003
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-readmeセッションワークフロー図-002-REVIEW.md の R-001〜R-004 の解消確認と、それが引用する README.md の「## セッションの流れ」、test/tooling/test-readme-session-flow.sh、.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md"
scope: "前回 R-001〜R-004 が、正本 skills/ichy-mode/SKILL.md の手順と標準パターンに対して解消したか。判断はなし。書いてない端は現状維持。extensions/pistack-title.ts と test/tooling/test-pistack-title.sh はこの差分に無く、./scripts/verify.sh がそこで落ちることは範囲外。"
severity: { critical: 0, high: 0, medium: 0, low: 0, info: 0 }
status: ok
supersedes: ["2026-12-03-readmeセッションワークフロー図-002-REVIEW.md"]
---

# REVIEW: READMEセッションワークフロー図

## 対象と範囲

- 対象: `2026-12-03-readmeセッションワークフロー図-002-REVIEW.md` の R-001〜R-004。引用先は `README.md` の「## セッションの流れ」（:157-203）、`test/tooling/test-readme-session-flow.sh`、`.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md`（status: implemented）。
- 範囲外: 再開、失敗時の表、ホスト差分、モデル選択、ターミナルタイトル。`extensions/pistack-title.ts` と `test/tooling/test-pistack-title.sh`。スキルの SKILL.md、`scripts/`、既存テストの期待値。この差分にそれらへの変更は無い。`./scripts/verify.sh` が `test-pistack-title.sh` で落ちることは、この再レビューの指摘にしない。
- 参照した根拠: `skills/ichy-mode/SKILL.md` の「手順」「標準パターン」（:75、:192、:194）。`skills/ichy-execute/SKILL.md` の原則と入力と引き継ぎ（:8、:28、:106）。`scripts/verify.sh` の `test/*/test-*.sh` 探索（:167-170）。この作業ツリーの `git status --short`。

## 要約

002 の R-001〜R-004 は、図・FR-005・AC-006 / AC-008 / AC-009・単体テストのどれも、前回の修正案どおり入っている。ノードのラベルと戻り辺を外したコピーは exit 1、現行は exit 0。
`list-findings.sh --open` と `--must-fix` は 002 に対して空だった。新しい未対応は無い。
判定: OK。

## 指摘事項

なし

## 前回指摘の解消確認（002）

| ID | 前回の指摘 | 確認結果 | 状態 |
| --- | --- | --- | --- |
| R-001 | 実装しての execute が初回実装を含まない | `README.md:189` の exec は「SPEC を書いたあと初回実装してから review に入る」。`:191` の implRev は「同タイトルで SPEC と変更差分をレビュー」。`:200` の specOnly は仕様だけの SPEC で、初回実装は無い。FR-005（`001-SPEC.md:51`）と同じ。正本は `skills/ichy-mode/SKILL.md:192`（execute のあと review）と `skills/ichy-execute/SKILL.md:8` `:28`（既定は仕様作成 + 初回実装、仕様のみは Phase 1 で止まる）と `:106`（レビューへ SPEC と変更差分）。`/tmp/rv-readme` のコピーで exec から「初回実装」を外し keep にだけ残すと exit 1（`exec label missing 初回実装`）。specOnly に足すと exit 1（`specOnly label contains 初回実装`）。implRev から「SPEC と変更差分をレビュー」を外すと exit 1 | fixed |
| R-002 | 仕様だけ先にの続きが SPEC のパスを渡さない | `README.md:202` の specEnd は「別依頼の実装へ同じ ASK と、レビューした SPEC のパスを渡し、序盤ゲートはやり直さない」。FR-005（`001-SPEC.md:51`）も同じ。正本は `skills/ichy-mode/SKILL.md:194`（同じ ASK、序盤ゲートはやり直さない、SPEC のパスも引き継ぐ）と `:75`。コピーで specEnd から「SPEC のパスを渡し」を外すと exit 1（`specEnd label missing SPEC path handoff`） | fixed |
| R-003 | 周回の戻りと初回実装を判定しない | AC-006（`001-SPEC.md:69`）と `test-readme-session-flow.sh:127-130` に `loopFix --> loopRev`、`implFix --> implRev`、`exec --> implRev`、`specOnly --> specRev` がある。図は `README.md:187` `:194` `:191` `:201`。AC-009（`001-SPEC.md:72`）とテスト `:162-208` は exec / specOnly / implRev / specEnd のラベルだけを見る。コピーで4辺を1本ずつ消すと、いずれも exit 1（`missing edge`）。`exec --> implRev` と `specOnly --> specRev` はノード定義と同じ行なので、矢印だけを外してラベルは残した | fixed |
| R-004 | AC-008 がこの差分の成否を判定できない | AC-008（`001-SPEC.md:71`）は、新規テストが実行可能で単体 exit 0 であり、パスが `test/*/test-*.sh` の形であること。スイート全体の exit 0 は受け入れに無い。テスト `:17-21` が自分の相対パスと実行ビットを見る。実ファイルは `755`。`bash test/tooling/test-readme-session-flow.sh` は exit 0（`test-readme-session-flow: OK`）。コピーの実行ビットを外すと exit 1（`not executable`）。`bash -n` は exit 0。`git status --short` に `extensions/pistack-title.ts` と `test/tooling/test-pistack-title.sh` は無い。`scripts/verify.sh:167-170` の探索は `test/*/test-*.sh` で、このパスは含まれる | fixed |

## テスト / UAT

- 既存の自動テスト: 足りる。`test/tooling/test-readme-session-flow.sh` が mermaid 1つ、見出し順、スキル一覧の ###、リード文、AC-006 の枝（戻り4本を含む）、AC-007 の文言、AC-009 のノードラベル、自分のパスと実行ビットを見る。この再レビューで実ツリーは exit 0。`/tmp/rv-readme` へ README とテストだけを複製し、ラベルと辺と実行ビットを1つずつ崩すと exit 1。実ツリーの README は `cmp` で複製前と一致したまま。
- 追加すべき自動テスト: なし。R-001〜R-004 の確認方法は、上記の integration で落ちる。
- 自動化できない残余と理由: なし。図の描画は SPEC が受け入れにしない。手順の差はノードと辺の文字列で判定できる。
- 手動で確認する場合の手順: なし。
- 合格条件: 現行の `bash test/tooling/test-readme-session-flow.sh` が exit 0。exec の「初回実装」、specOnly へ「初回実装」を足すこと、implRev の「SPEC と変更差分をレビュー」、specEnd の「SPEC のパスを渡し」、戻り4辺のそれぞれ、実行ビット、のいずれかを欠くと exit 1。`./scripts/verify.sh` 全体の exit 0 は、この SPEC の合格条件にしない。

## 良い点

- 実装してとセッション完了まで進めるは、SPEC のあと初回実装してから同じ implRev に入る。仕様だけ先には初回実装が無い。
- specEnd は同じ ASK と、レビューした SPEC のパスと、序盤ゲートをやり直さないことを1つの終端に書いている。
- 「初回実装」と「SPEC のパスを渡し」はブロック全体の部分一致ではなく、`label_of` が取り出したノードのラベルだけを見る。別ノードに同じ語を残しても exec の欠落は exit 1 になる。
- 差分は README の節、新規テスト、001-SPEC、002-REVIEW に閉じている。

## 未確認・前提

- `./scripts/verify.sh` は再実行していない。002 の対応ログは `test-pistack-title.sh` の `ticks stat the state path`、`the first mtime change is read once`、`the next mtime change is read once` で exit 1 と記録している。その2ファイルはこの差分に無く、AC-008 はスイート全体の exit 0 を合格条件にしない。
- `./scripts/verify-bash32.sh` は実行していない。新規テストに `${var,,}` は無い。この環境の `bash -n test/tooling/test-readme-session-flow.sh` は exit 0。
- mermaid の描画結果は見ていない。SPEC が目視を受け入れにしない。
- `skills/ichy-fix/SKILL.md` の全文は読んでいない。fix の回数と周回は前回と同じく `skills/ichy-mode/SKILL.md` の標準パターンで足りる。今回の4件はその手順を変えていない。
- 周回上限の別枝、削除件数の文言、旧レポートの `superseded` 確認は、前回が指摘にせず SPEC §6 が枝を増やさないと閉じている。今回の差分でその枝は増えていない。
- `bash skills/ichy-cleanup/scripts/list-open-sessions.sh` は `no open session`。002 に対する `list-findings.sh --open` と `--must-fix` は stdout が空で exit 0。この確認のあと 002 の `status` を `superseded` にした。

## 次のアクション

- なし。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
