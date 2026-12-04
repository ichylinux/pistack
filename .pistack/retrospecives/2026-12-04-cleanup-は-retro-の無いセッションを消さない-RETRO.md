---
title: "cleanup は RETRO の無いセッションを消さない"
slug: "cleanup-は-retro-の無いセッションを消さない"
session_date: 2026-12-04
date: 2026-12-04
session_id: "cleanup-は-retro-の無いセッションを消さない/2026-12-04/2"
status: draft
---

# RETRO: cleanup は RETRO の無いセッションを消さない

## 対象セッション

- slug: cleanup-は-retro-の無いセッションを消さない
- セッション開始日: 2026-12-04

## 決定と理由

### D-001 振り返り済みは RETRO の `slug` と `session_date` の一致で判定する

- 背景: cleanup は REVIEW の `status` と指摘の `状態` だけで削除を決め、RETRO を見ていなかった。RETRO を判定に使うキーが要る。
- 決定: `.pistack/retrospecives/` を非再帰で見て、frontmatter の `slug` と `session_date` がセッションの両方に一致する `*-RETRO.md` が1つ以上あれば振り返り済みとする。`session_id` の値は一致を左右しない。ファイル名の日付や slug だけでは一致しない。
- 理由: `session_id` は開始ファイル（最小 NNN）が消えると値が動く。`--keep-latest` などで開始ファイルが消えると、動くキーでは一致しなくなる。
- 影響: `session_id` を持たない旧 RETRO も2項目が一致すれば振り返り済みになる。frontmatter にどちらかが無ければ振り返り済みではない。

### D-002 RETRO の無いセッションを消す逃げ道フラグは作らない

- 背景: RETRO を作れなかった古いセッションが永久に残る懸念があった。
- 決定: `--allow-no-retro` のようなフラグも `--force` の流用もしない。RETRO が無い限り常に KEEP とし、消すときは手で消す。
- 理由: 判断として「逃げ道なし」を選んだ（安全側の既定を1つに固定する）。
- 影響: 誤ると「永久 KEEP」に落ちる方向の失敗しかない。そのため KEEP 理由文は監査できる英語1文にし、テストで固定する。デッドロックを避けるため、KEEP を入力にする蒸留対象の列挙も同時に直す（D-005）。

### D-003 RETRO の新しさは見ない

- 背景: 存在だけを見ると、振り返り後に続きをやったセッションも消せる。厳しくすると同日の続きも消せなくなる。
- 決定: RETRO の `date`、mtime、本文の新しさは判定に使わない。
- 理由: 厳密な新しさ比較は同日の続きを消せなくし、得るものが小さい。
- 影響: 既知の限界として受け入れる。同 slug に開始日が複数あるときは、最古日の RETRO 1本で slug 全体を削除する（開始日ごとではない）。この差は cleanup の SKILL に明記した。

### D-004 `session_date` は残っている SPEC / REVIEW の最古日付とし、ASK の日付は使わない

- 背景: `session_date` をその回の削除候補だけから求めると、`--keep-latest` が残したファイルの日付とずれる。
- 決定: その slug に現存する SPEC / REVIEW のファイル名日付のうち最も古い日付1つを使う。ASK のファイル名日付は使わない。最古以外の日付だけが一致する RETRO では slug 全体を残す。
- 理由: 候補だけから求めると、既に一致している RETRO とずれて、消せるファイルまで残る。
- 影響: `--keep-latest` で最古のファイルを消すと `session_date` が動き、既存 RETRO と一致しなくなる。残りは `no RETRO` として残り、新しい開始日の RETRO を作ると削除できる。この旨を cleanup の SKILL に書いた。

### D-005 変更範囲は cleanup に限らず、蒸留対象の列挙まで広げる（ユーザ再確認待ち）

- 背景: 判断の当初回答は「cleanup の script と SKILL.md のみ」だった。
- 決定: `skills/ichy-cleanup/` の2ファイルに加え、`skills/ichy-retrospective/SKILL.md`、`list-retro-targets.sh`、`test/tooling/test-legacy-migrate.sh` も変える。
- 理由: `list-retro-targets.sh` は cleanup の `DELETE [` 行と git 追跡の KEEP 行しか読まない。ゲート導入後、RETRO の無い解決済みセッションは新しい KEEP 理由になり、蒸留対象から外れる。すると RETRO が永久に作られず、逃げ道フラグも無いので永久に KEEP になる（デッドロック）。
- 影響: 範囲拡大そのものはユーザの再確認待ちとして残した。ASK の回答は履歴として書き換えない。SPEC の「やらないこと」と NFR は実績に合わせて直す（レビュー指摘の対象になった）。

### D-006 ゲートは削除理由が決まる最後の分岐に置き、既存の KEEP 理由を優先する

- 背景: 未解決、spec only、newer SPEC pending review、`--keep-latest`、`--keep-superseded`、git 追跡の既存 KEEP 理由がある。
- 決定: 新しいゲートは `reason` を決める最後の `elif` に足す。既存理由が付いたファイルには掛けない。
- 理由: 既存の優先順位を1つも変えずに済み、既存テスト（約60ケース）を書き換えずに緑を保てる。
- 影響: `--keep-latest` / `--keep-superseded` で残る ASK にも同じゲートが掛かる。RETRO を消さない・作らないは維持する。

### D-007 RETRO frontmatter の unescape を書き込み側に合わせる

- 背景: 書き込み側は `slug` を YAML escape して書くのに、読み取り側は引用符を落とすだけで unescape しなかった。
- 決定: 囲みの `"` を外してから `\"` と `\\` を戻す。frontmatter 読み取りの共通化（`session-classify.sh` へ寄せる）は範囲外として見送った。
- 理由: `slug` に `"` や `\` が入ると、正しく作られた RETRO と一致せず永久 KEEP になる。
- 影響: スキル経由の slug は `"` と `\` を `-` に落とすため、到達するのは手で名付けたファイルだけ。それでも挙動を揃えた。

## 学び・教訓

- 削除条件を厳しくする変更では、その KEEP を入力にしている別ツールを同時に探す。片方だけ直すと「誰も解消できない状態」ができる。
- 「新しい分岐を足したら、既存テストが全部その分岐経由になっていないか」を確認する。fixture が前提条件を持たないと、主経路の被覆が黙ってゼロになる。
- 判定キーは、値が動かない項目を選ぶ。動く値（開始ファイルに依存する id）を使うと、後で必ず揺れる。
- 理由文は事実と一致させる。`--keep-latest` の後は RETRO が存在しても `no RETRO` と出るので、SKILL に説明を足した。
- `./scripts/verify.sh` は `ICHY_MODE_SUBAGENT` を外さないと `test-dispatch.sh` が先に落ちる。検証は `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING` で回す。

## 再利用できるパターン

- ゲート追加の手順: (1) 既存の判定分岐の一番後ろに足す、(2) KEEP 理由を英語1文にしてテストで固定する、(3) KEEP を入力にする利用者を列挙して同時に直す、(4) 既存テストの fixture に「新しい前提を満たす状態」を足して主経路を残す。
- 被覆の確かめ方: 実装の該当1行を壊して、狙ったテストだけが落ちることを確認する（ミューテーション）。落ちなければ被覆が無い。

## 想定外だったこと

- 期待: cleanup の script と SKILL だけで完結する。実際: 蒸留対象の列挙が `DELETE` 行しか読まないため、RETRO が永久に作られないデッドロックが出た。次回の備え: 状態を厳しくする変更では「その状態を誰が解消するか」を最初に書く。
- 期待: 既存テストは緑のまま非退行。実際: 追加した KEEP 分岐が全 fixture を覆い隠し、`DELETE [` の主経路がどのテストも通らなくなった。次回の備え: 分岐ごとに到達を数える。
- 期待: 引用符を含む slug はスキル経由で作られない。実際: 読み取り側の unescape 不備は手命名のファイルで再現した。

## 次回への申し送り

- cleanup は slug 単位、retrospective は開始日単位でセッションを区切る。この非対称は既知の限界で、最古日の RETRO 1本で slug 全体が消える。変えるなら正典側で決める。
- 範囲拡大（`ichy-retrospective` の2ファイル、legacy-migrate）はユーザの再確認待ちのまま残っている。
- `session-classify.sh` の frontmatter 読み取り共通化は見送った。触るなら SPEC のスコープを先に直す。

## 未解決

- 範囲拡大のユーザ再確認（D-005）。判断が変わると `list-retro-targets.sh` の分岐が戻る可能性がある。
