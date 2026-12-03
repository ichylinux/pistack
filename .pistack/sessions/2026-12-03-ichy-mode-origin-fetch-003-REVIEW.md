---
title: "ichy-mode origin fetch"
number: 003
date: 2026-12-03
reviewer: "agent"
target: "skills/ichy-mode/scripts/fetch-origin.sh, skills/ichy-mode/SKILL.md, README.md の ichy-mode 節, test/ichy-mode/test-fetch-origin.sh, .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md"
scope: "SPEC と実装差分の全件"
severity: { critical: 1, high: 4, medium: 1, low: 0, info: 0 }
status: superseded
supersedes: []
---

# REVIEW: ichy-mode origin fetch

## 対象と範囲

- 対象: `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md`、`README.md` の ichy-mode 節、`test/ichy-mode/test-fetch-origin.sh`、SPEC `2026-12-03-ichy-mode-origin-fetch-002-SPEC.md`。判断は ASK `2026-12-03-ichy-mode-origin-fetch-001-ASK.md`（status: done。Q-001 C、Q-002 A、Q-003 A）。
- 範囲外: 他タイトルのセッション。`skills/ichy-mode/HOSTS.md` と `skills/ichy-mode/scripts/dispatch.sh` は変更されていないことを確認しただけである。
- 参照した根拠: 上記 SPEC と ASK。`scripts/verify.sh` の `.pistack` 非無視。ローカル origin への追加実行（git 2.43.0）。`test/ichy-mode/test-fetch-origin.sh` の再実行。

## 要約

要修正。指定された受け入れ基準の成功経路は ASK の回答と一致する。成功扱いで無視ファイルを消し、セッションファイルだけで起動不能になり、失敗後も既定ブランチの ref が動く。

## 指摘事項

### R-001 [critical] 衝突する無視ファイルを成功扱いで上書きする
- 観点: correctness
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:109, skills/ichy-mode/scripts/fetch-origin.sh:140, skills/ichy-mode/scripts/fetch-origin.sh:144, .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md:95
- 問題: 未コミット判定は無視ファイルを見ない。そのあと `git merge --ff-only` と `git switch` は、先端が同じパスを持つと無視ファイルを上書きする。終了コードは 0 で、消えた内容はどの ref にも残らない。
- 根拠: SPEC の前提は「無視ファイルは未コミットに含めない」までで、上書きは書いていない。git 2.43.0 の `git switch -h` は `--overwrite-ignore` が既定（update ignored files）である。ローカル origin で、上流が `secret.txt`（内容 `secret`）を追加し、作業ツリーの `.git/info/exclude` が `secret.txt` を無視し、中身が `LOCALSECRET` のとき、porcelain は空で、スクリプトは exit 0、stdout は `fetch-origin: fast-forward`、ファイルは `secret` になり追跡された。衝突しない無視ファイル `keep.txt` は残った。別ブランチから `git switch` する経路でも、同じ無視ファイルが `fetch-origin: checkout` の成功で `secret` に変わった。既存テストは先端一致のときだけ内容が残ることを見ている（test/ichy-mode/test-fetch-origin.sh:226）。
- 修正案: 先端のツリーが、追跡されていない無視ファイルを上書きするときは、作業ツリーも ref も動かさず exit 1 にする。stderr は `fetch-origin: ignored file would be overwritten` の1行。衝突しない無視ファイルは止めない（SPEC の前提は維持）。`git switch` には `--no-overwrite-ignore` を渡し、`git merge --ff-only` の前にも同じ衝突検査をする。
- 確認方法: integration。遅れている既定ブランチと、別ブランチからの checkout の両方で、衝突する無視ファイルの内容と mtime が実行前と同じ、exit 1、HEAD とブランチ ref が不変。衝突しない無視ファイルだけの fast-forward は exit 0 で、そのファイルが残る。
- 状態: fixed

### R-002 [high] 未追跡の .pistack だけで取得が止まる
- 観点: correctness
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:78, .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md:49, scripts/verify.sh:87, README.md:222
- 問題: 未コミット判定が porcelain の未追跡をすべて止める。`.pistack/` は無視してはならず、セッションファイルは未追跡のまま残る。取得は未完了セッション判定より前なので、セッションが1件でもあると再開も新規も子を起動できない。
- 根拠: `scripts/verify.sh:86` は `.pistack` が無視されていると失敗する。README は `.pistack/` を戻り先に含めず、未完了が1件なら作業ツリーが綺麗でも再開すると書く。ローカル origin で、遅れている `main` の未追跡が `.pistack/sessions/x-ASK.md` だけのとき、porcelain は `?? .pistack/`、スクリプトは exit 1、stderr は `fetch-origin: uncommitted changes`、HEAD は動かない。すでに先端でも同じ stderr で止まる。ASK の Q-003 は未コミットで止める、までである。ツール自身が書くセッションファイルまで止めることは、書いていない。
- 修正案: 未追跡のうちパスが `.pistack` または `.pistack/` 配下のものだけを判定から外す。それ以外の未追跡、ステージ済み、追跡ファイルの変更は止める。セッションファイルは checkout 後も残す。
- 確認方法: integration。未追跡が `.pistack/sessions/*.md` だけのとき、遅れは exit 0 で `fetch-origin: fast-forward`、先端一致は `fetch-origin: already-aligned`。ファイル内容は残る。`.pistack/` の外の未追跡は従来どおり exit 1。`.pistack/` 配下をステージした変更は exit 1。
- 状態: fixed

### R-003 [high] 失敗しても既定ブランチの ref が fast-forward される
- 観点: correctness
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:137, .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md:134
- 問題: 別ブランチにいるとき、ローカル既定ブランチを `git update-ref` で先に進め、そのあと `git switch` する。switch が失敗すると exit 1 だが ref は先端のまま残る。他の worktree の HEAD がずれ、進行中の rebase の下でも既定ブランチだけが進む。
- 根拠: SPEC の実装メモが、作業ツリーを動かす前に `git update-ref` すると書いている。dirty 判定（同ファイル:78）は porcelain だけで、他 worktree と sequencer を見ない。再現は git 2.43.0、ローカル origin。worktree W が `feature`、worktree A が古い `main` のとき、W で実行すると exit 1、stderr は `fetch-origin: checkout failed`、`refs/heads/main` は origin の先端になる。A のファイルは古いまま、HEAD だけ新しい先端を指し、`git status --porcelain` は `M  f`（ユーザが作っていないステージ済み差分）になる。`git rebase -i` を `break` で止め、porcelain が空で `rebase-merge` がある状態でも、exit 1 のあと `refs/heads/main` は先端へ進み、rebase は残った。
- 修正案: 他の worktree が既定ブランチを checkout しているとき、または rebase / merge / cherry-pick の途中のときは、ref も作業ツリーも動かさず exit 1。switch が成功するときだけ ref を進める。switch が失敗したら ref を実行前の oid に戻す。stderr は1行の固定文字列にする。
- 確認方法: integration。既定ブランチを別 worktree が checkout している状態で、もう一方のブランチから実行し、exit 1、両方の HEAD、既定ブランチの oid、ファイル内容が実行前と同じ。porcelain が空の rebase 停止中も、exit 1、既定ブランチの oid と rebase 状態が実行前と同じ。
- 状態: fixed

### R-004 [high] detached の唯一のコミットを残さず checkout する
- 観点: edge-cases
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:89, skills/ichy-mode/scripts/fetch-origin.sh:119
- 問題: HEAD が detached で先端と違うとき、現在ブランチが無いので `keep_prev` は何もしない。スクリプトは既定ブランチへ checkout して exit 0 になる。どのブランチからも辿れないコミットは reflog だけに残る。
- 根拠: FR-005 が止めるのは、HEAD がすでに先端と一致するときだけである（同ファイル:89、test/ichy-mode/test-fetch-origin.sh:203）。Q-003 は、ローカルコミットがあって既定ブランチへ合わせられないときは止め、作業ツリーを動かさない。detached でブランチ ref が無い場合は SPEC も ASK も書いていない。再現では、どのブランチにも含まれない1コミット上で detached のまま実行すると exit 0、stdout は `fetch-origin: checkout`、ブランチは `main` になる。`git branch -a --contains` はそのコミットを出さず、`git fsck --no-reflogs` は unreachable commit と出す。reflog には `checkout: moving from <commit> to main` が残る。
- 修正案: 現状維持。detached かつ HEAD が先端と一致しないときは、作業ツリーも ref も動かさず exit 1。stderr は1行の固定文字列。一致するときの `fetch-origin: already-aligned` は維持する。
- 確認方法: integration。他の ref から辿れないコミットで detached のとき、exit 1、HEAD の oid と detached のままであること、そのコミットが `git branch --contains` に残ること。先端と一致する detached は exit 0 で HEAD もブランチも動かない。
- 状態: fixed

### R-005 [high] テストケース不十分: 上書き、セッション、失敗時の ref
- 観点: tests
- 場所: test/ichy-mode/test-fetch-origin.sh:226
- 問題: 追加された自動テストは SPEC の AC-001 から AC-016 をローカル origin で固定している。R-001 から R-004 の経路は無く、AC-014 は先端一致の無視ファイルだけを見ている。
- 根拠: `test/ichy-mode/test-fetch-origin.sh` を再実行し exit 0（`test-fetch-origin: OK`）。この成功は、無視ファイルの上書き、`.pistack/` だけの未追跡、他 worktree、rebase 停止、ブランチに属さない detached を含まない。
- 修正案: 同じ integration に次を足す。衝突する無視ファイルの fast-forward と checkout は exit 1、内容不変。衝突しない無視ファイルだけの fast-forward は exit 0、内容が残る。未追跡が `.pistack/sessions/` だけの遅れと先端一致は成功し、ファイルが残る。`.pistack/` の外の未追跡と、`.pistack/` 配下のステージ済みは exit 1。既定ブランチを別 worktree が checkout しているときと、porcelain が空の rebase 停止中は exit 1、ref と作業ツリーが不変。ブランチに属さない detached は exit 1、HEAD 不変。先端と一致する detached は現状の already-aligned のまま。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。上の各ケースを落とす改変で失敗すること。
- 状態: fixed

### R-006 [medium] README の停止条件が既定ブランチ以外まで広がっている
- 観点: consistency
- 場所: README.md:221, skills/ichy-mode/SKILL.md:49
- 問題: README は「分岐して fast-forward できない現在ブランチのときは止める。子は起動しない。作業ツリーは動かさない」と書く。実装と SKILL が止めるのは、現在ブランチが既定ブランチのときだけである。既定ブランチ以外は、その ref を残して作業ツリーを先端に合わせる。
- 根拠: SPEC の FR-007 と FR-008。SKILL は「分岐して fast-forward できない現在ブランチは動かさない」と ref の話にし、続く行で既定ブランチ以外はクリーンな checkout と書く（skills/ichy-mode/SKILL.md:49）。`test/ichy-mode/test-fetch-origin.sh` の other-diverged は exit 0、stdout `fetch-origin: checkout` を期待する。README の文面だと、この場合は停止して作業ツリーを動かさない。
- 修正案: README の停止を「現在ブランチが既定ブランチで、先行または分岐のため fast-forward できないとき」に限る。既定ブランチ以外は、そのコミットを残して作業ツリーを先端に合わせると書く。
- 確認方法: `test/ichy-mode/test-fetch-origin.sh` の README 文言検査に、既定ブランチのときだけ止める文と、それ以外は checkout する文を足す。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`bash test/ichy-mode/test-fetch-origin.sh` は exit 0。AC-001 から AC-016 のローカル origin、文言、ネスト拒否、origin 無し、fetch 失敗、未コミット、既定ブランチの先行と分岐、別ブランチからの checkout、detached の先端一致はここにある。
- 追加すべき自動テスト: R-005 の integration。層はすべて integration。期待結果は各指摘の確認方法。
- 自動化できない残余と理由: なし。実ネットワークと認証プロンプトは、SPEC がローカル origin と `GIT_TERMINAL_PROMPT=0` で閉じている。
- 手動で確認する場合の手順: なし。
- 合格条件: R-001 から R-004 の確認方法が `test-fetch-origin.sh` に入り、そのスクリプトが exit 0 になる。

## 良い点

- Q-001 C、Q-002 A、Q-003 A は、既定ブランチの fast-forward、origin 無し、git リポジトリでない、fetch 失敗、未コミット、既定ブランチ上の先行と分岐、別ブランチの ref を残す checkout に反映されている。
- 取得は `fetch-origin.sh` に閉じ、SKILL と README は手順と失敗時に子を起動しないことだけを書いている。`HOSTS.md` と `dispatch.sh` に `fetch-origin` は無い。
- `ICHY_MODE_SUBAGENT=1` は fetch より前に止まり、remote-tracking ref を動かさない。fetch は `GIT_TERMINAL_PROMPT=0`。成功と失敗のメッセージは1行。
- テストはローカルパスの origin だけで、`test-fetch-origin.sh` は exit 0 だった。追加の確認では、既定ブランチ名 `develop` の fast-forward と、`merge.ff=false` でもマージコミットを作らない fast-forward が動いた。

## 未確認・前提

- `./scripts/verify.sh` 全体は再実行していない。SPEC の実装メモは exit 0 と書いている。確認したのは `test/ichy-mode/test-fetch-origin.sh` だけである。
- 実ネットワーク、認証ヘルパ、転送の途中で一部の remote-tracking ref だけ更新して失敗する fetch は見ていない。
- サブモジュール、大文字小文字を区別しないファイルシステム、linked worktree 以外の複数 worktree 名は見ていない。
- 書いていない端のうち、上の指摘にしたもの以外は SPEC 第6節の前提どおりとした。prune、tags、depth、`git remote set-head`、フック無効化はしない実装のままである。

## 次のアクション

- R-001 から R-004 を直し、R-005 のケースを `test/ichy-mode/test-fetch-origin.sh` に足す。R-006 は README の1文を直す。
- 直したあと同じタイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001

- 何をしたか: 先端のツリーが追跡されていない無視ファイルと同じパスを持つとき、`git merge --ff-only` の前と checkout の前に衝突検査を入れ、作業ツリーも ref も動かさず exit 1 にした。stderr は `fetch-origin: ignored file would be overwritten`。`git switch` には `--no-overwrite-ignore` を渡した。衝突しない無視ファイルは止めない。ディレクトリと blob の衝突も同じ検査で止める。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` の ignored overwrite ff / checkout、ignored keep ff、ignored dir。検査を外すと `ignored overwrite ff (expected [1], got [0])`。
- 触ったファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 R-002

- 何をしたか: 未追跡のうちパスが `.pistack` または `.pistack/` 配下のものだけを未コミット判定から外した。ステージ済み、追跡ファイルの変更、それ以外の未追跡は `uncommitted changes` のまま。Q-003 の停止は維持し、セッションファイルだけを例外にした。
- 検証: 同スクリプトの pistack untracked ff / aligned、pistack staged、pistack plus edit。例外を外すと `pistack untracked ff (expected [0], got [1])`。
- 触ったファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 R-003

- 何をしたか: 他の worktree が既定ブランチを checkout しているとき、または rebase / merge / cherry-pick の途中は、ref も作業ツリーも動かさず exit 1。stderr は `fetch-origin: checkout blocked`。既定ブランチの fast-forward は `git switch` が成功したときだけ残し、失敗したら実行前の oid に戻して `fetch-origin: checkout failed`。
- 検証: 同スクリプトの other worktree、rebase stopped、pistack clash（switch 失敗で oid が戻ること）。worktree 検査を外すと stderr が `checkout failed`。rollback を外すと main の oid が先端のまま残る。sequencer 検査を外すと rebase の stderr が `detached HEAD`。
- 触ったファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 R-004

- 何をしたか: 現状維持（Q-003）。detached かつ HEAD が先端と一致しないときは、作業ツリーも ref も動かさず exit 1。stderr は `fetch-origin: detached HEAD`。先端と一致する detached の `fetch-origin: already-aligned` はそのまま。
- 検証: 同スクリプトの detached unique と、既存の detached at tip。停止を外すと `detached unique (expected [1], got [0])`。
- 触ったファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 R-005

- 何をしたか: R-001 から R-004 の経路を `test/ichy-mode/test-fetch-origin.sh` に足した。衝突する無視ファイルの fast-forward と checkout、衝突しない無視ファイルの fast-forward、`.pistack/sessions/` だけの遅れと先端一致、`.pistack/` 配下のステージ済み、他 worktree、porcelain が空の rebase 停止、ブランチに属さない detached。`.pistack/` の外の未追跡は既存の untracked ケースのまま。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`）。上の改変で各ケースが落ちることを確認した。
- 触ったファイル: `test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 R-006

- 何をしたか: README の停止を「現在ブランチが既定ブランチで、先行または分岐のため fast-forward できないとき」に限った。既定ブランチ以外は、そのコミットを残して作業ツリーを先端に合わせると書いた。
- 検証: 同スクリプトの README 文言検査。該当文を戻すと `README.md ichy-mode section should mention: 現在ブランチが既定ブランチで、先行または分岐のため fast-forward できないときは止める。`。
- 触ったファイル: `README.md`、`test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 全体

- 検証: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。
- 追加発見: `skills/ichy-mode/SKILL.md` と SPEC §9 は、無視ファイルの上書き、未追跡 `.pistack` の例外、他 worktree と sequencer、ブランチに属さない detached の停止をまだ書いていない。要件は書き換えず、次のレビューに回す。
