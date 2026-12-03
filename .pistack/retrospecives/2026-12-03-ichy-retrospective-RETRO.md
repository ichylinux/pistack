---
title: "ichy-retrospective"
slug: "ichy-retrospective"
session_date: 2026-12-03
date: 2026-12-03
sources:
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-003-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-004-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-005-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-006-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-001-ASK.md"
session_id: "ichy-retrospective/2026-12-03/2"
status: draft
---

# RETRO: ichy-retrospective

## 対象セッション

- slug: ichy-retrospective
- セッション開始日: 2026-12-03
- ファイル:
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-003-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-004-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-005-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-006-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-retrospective-001-ASK.md

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 保存先は依頼の綴り `.pistack/retrospecives/`

- 背景: ディレクトリ名が retrospectives の typo に見える。パスは後から変えにくい。
- 決定: `.pistack/retrospecives/` のまま（ASK Q-001 B）。sessions の兄弟。
- 理由: 依頼の綴りを正とする。
- 影響: `new-retro-file.sh` がディレクトリを作る（0700、ファイル 0600）。スキルは git add も .gitignore も書かない。

### D-002 残すのは5分類。決定は ADR に切り出せる形。ADR ファイルは作らない

- 背景: cleanup で SPEC / REVIEW が消え、ASK は孤児として残ると、同じ判断を繰り返す。
- 決定: 決定と理由 / 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り。決定は背景・決定・理由・影響。本文の丸写しはしない（Q-002 A）。
- 理由: セッション要約や決定だけにすると、次に使う知識が残らない。ADR 形式そのものを今作るのは範囲外。
- 影響: テンプレートの見出しは固定。蒸留品質は自動判定しない（節と必須項目だけをテストする）。

### D-003 1セッション1ファイル。既存はスキップし、同一セッションだけ --force で上書き

- 背景: RETRO は追記型ではない。上書きは過去の蒸留を失う。同日同 slug の別セッションもありうる。
- 決定: `YYYY-MM-DD-<slug>-RETRO.md`。既存は `skip (exists)`。`--force` は同一セッションだけ上書き。別セッションは `--force` でも `refusing to overwrite another session`（Q-003 A、Q-008 A）。
- 理由: 実行ごとの集約ファイルは cleanup 後にセッションへ辿れない（Q-003 で却下）。内容ハッシュ（fingerprint）は編集で同一セッションを別セッションと誤る（004 R-001）。
- 影響: 識別子は `session_id` = `<slug>/<開始日>/<SPEC・REVIEW の最小 NNN>`。内容の編集でも追加でも初回の値を正とする。`session_id` の無い旧 RETRO は `sources` の交差。交差しなければ別セッション。記録済み `session_date` とその日付の最小 NNN から ID を作り、その日付のファイルが無いときだけ今回の最小 NNN と日付を組で更新する。

### D-004 対象は経路で分ける。追跡は削除だけを止め、蒸留は止めない

- 背景: 未解決のまま蒸留すると、決定が変わったあとに古くなる。
- 決定: 単独起動は cleanup が DELETE と判定するセッション（git 追跡のため KEEP になる解決済みも含む）。PdM 経由は引数のセッション（Q-004）。must-fix の open や `question`、SPEC のみ、解決済みのあとの未レビュー SPEC は対象外。low と info だけの open は対象にし、RETRO の未解決に残す。
- 理由: PdM はセッションを明示で渡す。判定を二重実装しない。
- 影響: `list-retro-targets.sh` は `cleanup-reviews.sh` のドライランの DELETE 行と、追跡 KEEP 行から slug を拾う。同じ slug の ASK は `ASK` 行。ASK は TARGET にしない。

### D-005 削除は cleanup だけ。同じ slug の ASK も cleanup が消す

- 背景: ASK には決定の理由が残るが、cleanup は ASK を消さないためセッション削除後に孤児になる。
- 決定: retro は SPEC / REVIEW / ASK / RETRO を消さない（Q-006 A）。削除対象セッションと同じ slug の ASK は cleanup が `DELETE [ASK]` で一緒に消す（Q-007 A の追加回答、Q-009 A）。`--keep-latest` / `--keep-superseded` でも解決済みなら ASK は消す。未解決の ASK は残す。ASK だけの slug は削除しない。明示パスの ASK は従来どおり `not a report name`。
- 理由: retro が ASK を消すと削除の責務が割れる（Q-009 で却下）。`--keep-latest` で ASK を残すと孤児になり、以後 cleanup が拾えない。
- 影響: cleanup の「ASK は知識の記録として残す」を変更。前提は ASK の内容が RETRO に移っていること。git 管理下の ASK は `--allow-tracked` のときだけ削除。

### D-006 開始点は SPEC / REVIEW の最小 NNN。ASK は材料だけ

- 背景: ASK の NNN の方が小さいと、TARGET の日付と RETRO 名の日付がずれる。
- 決定: セッション開始日・タイトル・`session_id` の NNN は SPEC / REVIEW の最小 NNN。ASK は sources に残し、開始日・タイトル・NNN を決めない（003 R-005）。開始点が増減しても、既存 RETRO の `session_id` 一致か `sources` 交差なら同じファイルを `--force` で上書きし、`session_date` は初回のまま。
- 理由: TARGET は SPEC / REVIEW しか受け取れない。ASK を開始点に含めるかは Q-007（材料に含める）の範囲を超える。
- 影響: TARGET の日付と RETRO 名の日付は一致する。006 R-004（TARGET と RETRO 名の範囲差）と R-006（`title:` の無い開始点は slug に落ちる）は、ASK が答えていないため wontfix。

### D-007 書き込み先は実在の `.pistack/sessions` だけ。実リポジトリを削除検証に使わない

- 背景: 任意パスで `.pistack/` の外へ RETRO を書けた。symlink の sessions を拒否していなかった。実装中に追跡済み ASK の削除が stage された。
- 決定: `.pistack` と `sessions` の symlink は `refusing symlink`。論理パスと `pwd -P` の両方で `<...>/.pistack/sessions` 以外は `not under .pistack/sessions`。テストと削除の検証は `mktemp -d`。実リポジトリで `cleanup-reviews.sh --apply` を実行しない。
- 理由: 追跡ファイルの削除は `rm -f` だけでは stage されない。stage を伴う操作が差分に混ざった（003 R-001。原因は推定として SPEC §9 に記録）。
- 影響: 003 R-001 は `git checkout HEAD --` で復元。003 R-002 / R-003 の拒否をテストで固定。

## 学び・教訓

- 同一セッションの判定を単一ファイルの内容ハッシュにすると、編集で別セッションになり、別セッションの偶然の一致でも同一になる。識別子は名前（slug / 開始日 / 最小 NNN）から作り、初回の値を後から動かさない。
- 開始点が後から増減する前提を先に書く。書かないと、最小 NNN の追加・削除で2本目の RETRO ができる。
- 削除系の検証は実リポジトリの `.pistack/` を対象にしない。`verify.sh` の前後で `git status --short .pistack` が変わらないことを見る。
- 文書の「別セッションとして上書きしない」と実装の「開始点が増減しても同一に寄せる」が逆を向いたら、実装に文書を合わせる（006 R-001）。判定語は doc テストで固定する。

## 再利用できるパターン

- 削除可否は cleanup のドライランを実行して DELETE 行を読む。判定をスキル側に再実装しない。
- 旧形式の移行は `session_id` が無いときだけ `sources` の交差に倒し、交差が無ければ上書きしない側に倒す。
- ワーカー追加は `dispatch.sh` の role、`agents/*.md` の `model: inherit` と `disallowedTools: Agent`、`.cursor/agents` の symlink、`shared/hosts.md` の表、README の見出しを同じ変更に含める。

## 想定外だったこと

- 期待: 最小 NNN ファイルの内容ハッシュで同日同 slug の別セッションを分けられる。実際: 編集でも別セッションになり、ハッシュが同じ別内容でも同一になる。備え: 内容に依存しない `session_id` と、無い場合の `sources` 交差。
- 期待: テストは一時ディレクトリだけで、追跡済み ASK は残る。実際: 実 `.pistack/` の ASK 削除が staged で差分に混ざった。備え: 復元し、実リポジトリで `--apply` しない。
- 期待: 開始点の定義を1つにすれば TARGET と RETRO 名は常に一致する。実際: ASK を開始点に含めるかは未回答のまま、範囲差が low として残った。備え: 未回答は wontfix として現状維持にし、ASK の回答欄は書き換えない。

## 次回への申し送り

- 006 は `status: fixed`。R-004（TARGET と RETRO 名の開始点の範囲）と R-006（title が slug に落ちる）は wontfix。ASK が答えるまでコードは変えない。
- 004 は `status: partial` のまま R-002〜R-004 が open と読める。指摘本文は書き換えない。解消は 005 / 006 の対応ログが正。
- 蒸留品質は目視。bash 3.2 実機（`verify-bash32.sh`）は未実行。`verify.sh` は `ICHY_MODE_SUBAGENT` を外して通した。
