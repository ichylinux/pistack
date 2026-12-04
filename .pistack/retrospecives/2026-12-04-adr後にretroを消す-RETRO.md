---
title: "adr後にRETROを消す"
slug: "adr後にretroを消す"
session_date: 2026-12-04
date: 2026-12-04
session_id: "adr後にretroを消す/2026-12-04/1"
status: draft
---

# RETRO: adr後にRETROを消す

## 対象セッション

- slug: adr後にretroを消す
- セッション開始日: 2026-12-04

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 正典へ写し終えた RETRO は ichy-adr が消す

- 背景: `ichy-adr` は RETRO の決定を `docs/adr` の正典へ写したあとも、写し終えた RETRO を残していた。技能文書は「RETRO は消さない」「It does not delete RETROs」「RETRO を消すのは ichy-cleanup」と書いていた。
- 決定: 正典へ入れ終えた振り返りファイルは、写し終えた時点で `ichy-adr` が消す。`ichy-cleanup` は `.pistack/retrospecives/` を探索も削除もしない。セッションファイルの削除主体は cleanup のままとする。`ichy-retrospective` に SPEC / REVIEW / ASK / RETRO の削除は足さない。
- 理由: 写し終えた振り返りを、写し終えた時点で消す。削除の主体を `ichy-adr` に変える。`ichy-mode` の削除範囲と、cleanup が要求する「RETRO は残す」は変えない。
- 影響: `skills/ichy-adr/SKILL.md` は手順 7 として、写し終えた RETRO だけを `delete-retro.sh` で消すと書く。README の `### ichy-adr` に、決定がすべて正典へ書けた RETRO を消す1文を足す。旧文（「It does not delete RETROs」「RETRO は消さない。」「RETRO を消すのは ichy-cleanup」「SPEC / REVIEW / ASK / RETRO の削除」）は残さない。`dispatch.sh`、`agents`、`shared/hosts.md`、`link.sh`、`skills/ichy-mode`、`skills/ichy-cleanup`、`skills/ichy-retrospective` は変えない。

### D-002 消してよいのは、全決定の source がジャンルファイルに揃ったときだけ

- 背景: 「決定がすべて正典へ書けた」を機械判定しないと、書けなかったファイルまで消える。
- 決定: 次をすべて満たすファイルだけを消す。`parse-retro.sh` が exit 0 で決定 id を1件以上返す。フロントマターの `slug` が空でない。各 id について、正典のジャンルファイル（フラットな `<genre>.md` と、分割後の `<genre>/<part>.md`）に `- source:` の値が `<slug> <id>` と一致する行がある。索引 `README.md` の行は根拠にしない。
- 理由: 索引は決定の本文を持たない。分割 part は `apply-adr.sh` が `- source: %s` を書く場所なので根拠にする。決定節が無い、フィールドが複数行、id が重複、symlink、決定が0件、`slug` が無い、いずれかの source が欠けるときは消さない。
- 影響: `skills/ichy-adr/scripts/common.sh` にフロントマターの `slug` を読む関数を足す。索引だけに source があるファイルと、source の slug が違うファイルは残る。今回の `apply-adr.sh` が失敗して source が揃わないファイルも残る。

### D-003 削除は apply の成功ごとではなく、写し終えたあとの delete-retro.sh で行う

- 背景: 削除の置き場所として、エージェントが `rm` する案と、`apply-adr.sh` の成功のたびに消す案があった。
- 決定: 削除は `skills/ichy-adr/scripts/delete-retro.sh` が行う。手順 7 で、写し終えた RETRO だけを渡す。今回の apply が失敗したファイルは成功ではないので渡さない。パスを渡された実行と、パスが無い実行の呼び方を技能文書に書く。
- 理由: エージェントが `rm` するだけでは、失敗時に消さないことを契約テストで見られない。1つの RETRO の決定は複数ジャンルに分かれるため、apply の1回の成功では全部が書けたことを判定できない。
- 影響: 呼び出しは `delete-retro.sh --docs <dir> [--dir <retros>] [retro.md]`。`--docs` は必須。パスがあるときはそのファイルだけを見て、`--dir` は選別に使わない。パスが無いときは `--dir`、無ければ `<cwd>/.pistack/retrospecives`。stdout は `deleted: <絶対パス>` と `kept: <絶対パス>`。パス指定で消したときは exit 0、残せたときは exit 1。引数なしで列挙が0件、または列挙できたファイルをすべて消したときは exit 0。1件でも残したときと、列挙か正典の検査が失敗したときは exit 1。引数誤りは exit 2。

### D-004 入力に入っていないファイルと、列挙に失敗したときは消さない

- 背景: パスを渡す実行と、渡さない実行で、消してよい範囲が違う。
- 決定: パスを渡された実行は、そのファイルが成功したときだけそのファイルを消す。渡していない RETRO は残る。パスと `--dir` を同時に渡したときはパスだけを対象にする。明示パスは `list-retros.sh` のファイル名パターンを要求しない。パスが無い実行は、`list-retros.sh` が列挙できたファイルのうち、成功した各ファイルだけを消す。名前が `YYYY-MM-DD-<slug>-RETRO.md` でないファイルは列挙に入らないので残る。列挙が失敗したとき（対象ディレクトリや、名前が一致するファイルが symlink のときを含む）は何も消さない。`0 retros`（振り返りディレクトリが無い、または列挙が0件）では何も消さない。ディレクトリは作らない。
- 理由: 入力に入っていない RETRO は消さない。パターン外は引数なしの列挙に入らない。列挙が失敗したときは何も消さない。
- 影響: source が揃っていても、引数に無い隣の RETRO は残る。別ディレクトリの RETRO も残る。列挙失敗は削除の前に exit 1 し、成功候補も残る。

### D-005 今回の apply 失敗が列挙に残るときは、引数なしの削除を使わない

- 背景: 引数なしの `delete-retro.sh` は、列挙のうち source が揃ったファイルを消す。今回の apply で書いたファイルだけを消す操作ではない。
- 決定: 今回 apply が失敗したファイルが列挙に含まれるときは、引数なしを使わない。成功したファイルのパスだけを渡す。引数なしは、列挙が成功し、かつ今回の apply 失敗が列挙に残っていないときだけ使う。引数なしは source が揃った列挙ファイルだけを消し、揃わないファイルは残す。
- 理由: 失敗で source が欠けたファイルは、渡しても消えない。以前から source が揃っているファイルは、渡すと消える。失敗が列挙に残ったまま引数なしを使うと、今回の対象外で既に揃っているファイルまで消える。
- 影響: 一部失敗の実行では、成功分をパス指定で消す。引数なしは、列挙全体の source が揃っているときの一括削除に限る。

### D-006 削除は作業ツリーの rm であり、振り返りディレクトリは残す

- 背景: 追跡済みの RETRO を消したあとの git の見え方と、空になったディレクトリの扱いが分かれうる。
- 決定: 削除は作業ツリーの `rm` であり、`git rm` はしない。`retrospecives` ディレクトリ自体は消さない。最後の1件を消してもディレクトリは残る。追跡済みファイルを消したあとの差分は、ステージされていない削除である。
- 理由: 削除は `cleanup-reviews.sh` と同じく `rm` のみにする。`git rm` と、ディレクトリ自体を消すことは範囲外である。
- 影響: `delete-retro.sh` の本文に `git` は無い。追跡済みファイルの削除は `git status --short` がステージされていない削除であり、`git diff --cached` は空である。

## 学び・教訓

- 1つの RETRO の決定は複数ジャンルに分かれる。apply が1回成功しても、そのファイルを消してよいかはその場では分からない。次は、全決定の `- source:` がジャンルファイルに揃ってから削除を判定する。
- 人が `rm` する手順だけでは、失敗時に残ることをテストできない。次は削除をスクリプトにし、消える場合と残る場合を一時ディレクトリの契約テストで固定する。
- 索引の行は、決定が書けた証拠にならない。次はフラットなジャンルファイルと分割 part の `- source:` だけを見る。
- 引数なしの削除は、列挙のうち source が既に揃っているファイルを消す。今回の apply 失敗が列挙に残っているときは引数なしを使わず、成功したパスだけを渡す。
- `CURSOR_AGENT` があると `./scripts/verify.sh` はホストを cursor と判定し、範囲外の `test/ichy-setup/test-ichy-models.sh` が落ちうる。次は `env -u CURSOR_AGENT ./scripts/verify.sh` を使い、落ちた理由を残す。この実装では、外した実行が exit 0 だった。

## 再利用できるパターン

- 削除ゲート: `parse-retro.sh` が exit 0 で決定 id を1件以上、フロントマターの `slug` が空でない、各 id の `- source:` が `<slug> <id>` でジャンルファイル（`<genre>.md` と `<genre>/<part>.md`）にある。一つでも欠ければ残す。索引 `README.md` は数えない。
- 対象の切り方: パスがあればそのファイルだけ（`--dir` は選別に使わない。ファイル名パターンも要求しない）。パスが無ければ `list-retros.sh` の列挙に限り、列挙失敗時は削除しない。`YYYY-MM-DD-<slug>-RETRO.md` でない名前は列挙に入らない。
- 終了の返し方: stdout は `deleted: <絶対パス>` と `kept: <絶対パス>`。パス指定で消したときは 0、残せたときは 1。引数なしは、列挙 0 件または全部消したとき 0、1件でも残すか検査失敗で 1。引数誤りは 2。
- テストの置き方: 一時ディレクトリと `grep -qF` だけで行い、リポジトリの `.pistack/retrospecives/` と `docs/adr` を読み書きしない。消えたこと、隣が残ったこと、ディレクトリと正典が残ったことを同じテストで見る。手順の文言と、消した旧文が無いことは doc テストで固定する。スクリプトは Bash 3.2 で、`scripts/verify.sh` が禁じるパラメータ展開を使わない。ソースに `Q-###` と `R-###` を残さず、技能文書にホスト呼び出し記法を書かない。

## 想定外だったこと

- 

## 次回への申し送り

- 未解決の指摘は無い。残課題は無い。
- 実在の `.pistack/retrospecives/` と `docs/adr` は、実装の試しで読み書きしていない。正典は手で書き換えていない。実データへ適用すると、source が揃った RETRO だけが作業ツリーから消える。以前から source が揃っているファイルは、パスを渡すと消える。
- パスを渡さない実行で、今回の apply 失敗が列挙に残っているときは、引数なしの `delete-retro.sh` を使わない。成功したファイルのパスだけを渡す。
- `ichy-cleanup` は `.pistack/retrospecives/` を探索も削除もしない。セッションファイルの削除主体は cleanup のままである。
- 確認コマンドは `bash test/ichy-adr/test-delete-retro.sh`、`bash test/ichy-adr/test-skill-doc.sh`、`env -u CURSOR_AGENT ./scripts/verify.sh`。いずれも exit 0。`CURSOR_AGENT` を付けたままの `./scripts/verify.sh` は再実行していない。
