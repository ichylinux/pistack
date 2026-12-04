---
genre: "セッション進行と retro / cleanup"
slug: "ichy-mode"
---

# セッション進行と retro / cleanup

## ADR-001 ループを空で抜けたら retro を1回、RETRO の実在を確認して cleanup --apply

- id: ADR-001
- status: accepted
- source: ichy-retrospective D-005 ループ後の振り返り D-001 retro後のcleanup D-001
- 背景: review から fix への周回を `list-findings.sh --must-fix` が空で抜けても、普通の実装してとレビューして直しては retro を起動せず、決定と学びが RETRO に残らなかった。セッション完了の依頼だけが cleanup の前に retro を1回起動していた。
- 決定: 標準パターンを ... → review → retro → cleanup --apply とし、ループを must-fix が空で抜けたときだけ同タイトルで retro を1回起動する。初回レビューで既に空で fix が0回のときも同じ。実装して・レビューして直して・セッション完了の3依頼は、返った RETRO の絶対パスが実在することを確認してから、そのタイトルだけ cleanup --apply する。retro は2回起動しない。retro のタスク文にユーザは削除を承認済みとは書かず、その明記は cleanup --apply のタスク文だけに残す。must-fix が残るとき、最大3周または前の周と ID が減らないとき、retro が失敗したとき、RETRO が未保存のときは cleanup に進まない。件数は再確認しない。
- 理由: 蒸留の保存を確認してから消す順序を機械的に守れる。ファイルを残す案は依頼に合わない。
- 影響: `skills/ichy-mode/SKILL.md` の手順・標準パターン・サブエージェントへのタスク文と、`test/ichy-mode/test-session-cleanup.sh`。cleanup のスクリプト、`dispatch.sh`、`HOSTS.md` は変えない。

### 経緯

先の RETRO は、実装してとレビューして直しては RETRO を残して cleanup しないと決めた。後の RETRO が、同じ2依頼も RETRO の実在を確認して cleanup --apply するよう覆した。

## ADR-002 must-fix 残・question 残・ループに入らない経路では retro しない

- id: ADR-002
- status: accepted
- source: ループ後の振り返り D-003
- 背景: must-fix が残ったままの打ち切りと、question だけのレビューと、ループに入らない経路でも、表の行だけを追うと retro しうる。`--must-fix` は状態 open だけを出し、question は open に数えない。
- 決定: must-fix が残ったまま抜けるとき（最大3周、または前の周と ID が減らない）は retro を起動しない。question が残って止まるときも起動しない。レビューして単独、指摘に対応して、仕様だけ先に、解決済みを掃除して、`review-open` で最初から must-fix が空のときも retro を起動しない。手順に、対象外の理由は、決定が変わりうるので、蒸留が古くなる、と書く。周の数え方と ID の比較は新しく定義しない。
- 理由: 空でない状態の蒸留はすぐ古くなる。既存の打ち切り条件を弱めない。
- 影響: `test-session-cleanup.sh` が理由の文、`--force` の文、実装しての行の question 文を固定する。4依頼の行は retro を含まず、1文字単位で固定される。

## ADR-003 retro に渡すのはそのセッションの最新 REVIEW の絶対パスだけ

- id: ADR-003
- status: accepted
- source: ループ後の振り返り D-002
- 背景: セッション完了の行はそのタイトルのセッションだけを retro に渡しと書いていた。`review-open` の段落は、ループ出口の retro のあと、再開ファイルの絶対パスを対象と入力レポートに渡すと結んでいた。再レビューで新しい REVIEW ができたあと、最新は再開ファイルではない。
- 決定: retro の対象と入力レポートは、そのセッションの最新 `*-REVIEW.md` の絶対パスだけである。再開ファイルを渡すのは fix と再レビューに限る。そのタイトルのセッションだけは削除の範囲の文として残す。
- 理由: 最新のレビュー結果を蒸留する。再開ファイルは最新とは限らない。
- 影響: `test-session-cleanup.sh` が、パスだけの文、入力レポート、削除範囲、否定文を除いた承認の明記文、RETRO の実在確認を要求する。旧文に戻すと exit 1。

## ADR-004 実装しては仕様作成と初回実装を終えてから review に入る

- id: ADR-004
- status: accepted
- source: readmeセッションワークフロー図 D-003
- 背景: 初版の図は、`ichy-execute` が SPEC を書くことだけを述べ、仕様だけの枝と同じに読めた。仕様だけ先にの終端が、別依頼で SPEC のパスを渡すことを書いていなかった。
- 決定: 実装しての execute は仕様作成と初回実装を終えてから review に入る。仕様だけの続きは、レビューした SPEC の絶対パスを実装の execute に渡す。パスが無い execute は SPEC を新規に作ってしまう。
- 理由: 標準パターンがそう定めている。図は説明であり、正本と違う図は誤解を生む。
- 影響: 図のノード文言とテストの期待行集合を更新する。手順の正本は `skills/ichy-mode/SKILL.md` のまま。

