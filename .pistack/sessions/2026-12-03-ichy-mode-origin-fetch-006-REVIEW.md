---
title: "ichy-mode origin fetch"
number: 006
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-mode-origin-fetch-004-REVIEW.md の R-001〜R-003 の解消確認と、対応後の未コミット差分全体"
scope: "skills/ichy-mode/scripts/fetch-origin.sh、skills/ichy-mode/SKILL.md、README.md の ichy-mode 節、test/ichy-mode/test-fetch-origin.sh、SPEC 2026-12-03-ichy-mode-origin-fetch-005-SPEC.md"
severity: { critical: 0, high: 1, medium: 1, low: 1, info: 0 }
status: fixed
supersedes: ["2026-12-03-ichy-mode-origin-fetch-004-REVIEW.md"]
---

# REVIEW: ichy-mode origin fetch

## 対象と範囲

- 対象: 004 の R-001〜R-003 が解消したか。対応後の差分は `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md`、`README.md` の ichy-mode 節、`test/ichy-mode/test-fetch-origin.sh`、SPEC `2026-12-03-ichy-mode-origin-fetch-005-SPEC.md`。判断は ASK `2026-12-03-ichy-mode-origin-fetch-001-ASK.md`（status: done。Q-001 C、Q-002 A、Q-003 A）。002 は status: superseded。005 は status: implemented。
- 範囲外: 他タイトルのセッション。`ichy-retrospective` は review-open（`2026-12-03-ichy-retrospective-004-REVIEW.md`）のまま対象にしない。未コミット差分にこのタイトル以外の変更は無い。
- 参照した根拠: 上記 SPEC と ASK、004 の指摘本文と対応ログ。`bash skills/ichy-fix/scripts/list-findings.sh` の `--must-fix` と `--open` は 004 に対して空。`bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`、git 2.43.0）。ローカル origin での追加実行は指摘の根拠に書いた。

## 要約

004 の R-001〜R-003 は解消している。要修正。手順と衝突時の fast-forward 拒否は SPEC とスイートに合っている。`git switch` が作業ツリーを動かしたあとに失敗すると、既定ブランチの oid だけを戻し、汚れた作業ツリーが残って再実行できない。

## 前回指摘の確認

| ID | 結果 |
| --- | --- |
| R-001 | 解消。4点は SKILL の「origin の取得」（`SKILL.md:47-49`）、README の ichy-mode 節（`README.md:221`）、005 の FR-003 と FR-008 と §6 と §9 にある。§9 の `update-ref` は、switch が成功したときだけ残し、失敗したら実行前の oid に戻す、と書いてある（`005-SPEC.md:151`）。§10 に履歴がある。文言検査の `stop_needles`（`test-fetch-origin.sh:137-152`）が同じ文を要求し、スイートは exit 0。この4点のスクリプトの振る舞いは、004 が確認した位置のままである。 |
| R-002 | 解消。現在ブランチが既定ブランチで先端の祖先のとき、`git merge --ff-only` が失敗し、未追跡の `.pistack` が先端の同じパスを持つと `untracked file would be overwritten` で止まる（`fetch-origin.sh:233-235`）。`cannot fast-forward` は、その祖先判定が偽のときだけである（`:241`）。HEAD もファイルも動かないことは `test-fetch-origin.sh:639-656` と、tracked file も先端側へ変わる配置での追加実行で見た。 |
| R-003 | 解消。遅れている既定ブランチで、未追跡の `.pistack/sessions/x-ASK.md` が先端の同じパスと衝突する integration が `test-fetch-origin.sh:639-656` にある。期待は exit 1、HEAD とファイルは不変、ファイルは追跡されない、stderr は `fetch-origin: untracked file would be overwritten`。スイートは exit 0。 |

## 指摘事項

### R-001 [high] post-checkout の失敗で ref だけ戻り、再実行できなくなる
- 観点: correctness
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:279
- 問題: 別ブランチにいてローカルの既定ブランチを fast-forward できるとき、スクリプトは先に `git update-ref` でその ref を先端へ進め、`git switch` が非0だと oid だけを戻す。git 2.43.0 の `git switch` は、作業ツリーと HEAD を動かしたあとに `post-checkout` が exit 1 だと、スイッチ自体も非0になる。戻したあとは、現在ブランチが既定ブランチの古い oid になり、インデックスと作業ツリーだけが先端の内容を持ったまま残る。次の実行は、その staged 変更を未コミットと見て止まる。失敗したのに作業ツリーが動き、同じコマンドでは先端へ戻れない。
- 根拠: ローカル origin、git 2.43.0。`feature` に独自コミットがあり、ローカル `main` は先端の祖先。`.git/hooks/post-checkout` は exit 1。1回目は exit 1、stderr は `fetch-origin: checkout failed`。ブランチは `main`、`main` の oid は実行前のまま、`file.txt` は先端の内容、porcelain は `M  file.txt`。`feature` の ref は実行前と同じ。2回目は exit 1、stderr は `fetch-origin: uncommitted changes`。porcelain は同じ `M  file.txt` のまま、`main` は先端と違う。対照として、`git merge --ff-only` は `post-merge` が exit 1 でも exit 0 で、fast-forward 経路はこの汚れ方をしない。ローカル `main` がすでに先端の `git switch`、分岐時の `git switch --detach`、ローカル `main` が無い `git switch -c` は、同じフックで exit 1 の `checkout failed` になるが、終わった時点の HEAD は先端で porcelain は空だった。破壊的なのは `update-ref` を戻す経路（`fetch-origin.sh:278-281`）だけである。コメントは「switch が成功したときだけ既定ブランチを先端へ進める」と書く（`:277`）。`post-checkout` の非0は、作業ツリーが動いたあとの失敗である。
- 修正案: `git switch` が非0でも、HEAD が先端と一致するときは oid を戻さず `finish "checkout"` する。HEAD が動いていないときだけ、実行前の oid に戻して `checkout failed` にする。`post-merge` が exit 1 でも fast-forward を成功にしているのと同じ扱いである。作業ツリーを `reset` で戻す案は採らない。常に失敗するフックでは、戻すための switch も失敗し、未追跡の `.pistack` を消す恐れがある。他の停止条件と、HEAD が動かない衝突時の oid の復帰は変えない。
- 確認方法: integration。`feature` 上でローカル既定ブランチが先端の祖先、`post-checkout` が exit 1 のとき、exit 0、stdout は `fetch-origin: checkout`、HEAD と既定ブランチが先端、元のブランチの ref は不変、porcelain にその tracked file の staged 変更は出ない。既存の pistack clash は exit 1、stderr は `fetch-origin: checkout failed`、既定ブランチの oid は実行前に戻る。`bash test/ichy-mode/test-fetch-origin.sh` が exit 0。
- 状態: fixed

### R-002 [medium] テストケース不十分: post-checkout 失敗後の復旧
- 観点: tests
- 場所: test/ichy-mode/test-fetch-origin.sh:659
- 問題: checkout 失敗の自動テストは、未追跡の `.pistack` が衝突して `git switch` が作業ツリーを動かす前に失敗する経路だけである。作業ツリーを動かしたあとに `post-checkout` が非0になる経路は無く、R-001 は手元の実行でしか見ていない。
- 根拠: `test-fetch-origin.sh:659-679` はフックの無い pistack clash で、`checkout failed` と oid の復帰を期待する。`bash test/ichy-mode/test-fetch-origin.sh` の exit 0 は、R-001 の経路を含まない。
- 修正案: 追加する自動テストは integration の1件。`feature` 上でローカル既定ブランチが先端の祖先、一時リポジトリの `post-checkout` が exit 1 のとき、exit 0、stdout は `fetch-origin: checkout`、HEAD と既定ブランチが先端、元のブランチの ref は不変、上流で変わった tracked file は先端の内容で、porcelain にその staged 変更は出ない。HEAD が動かない衝突の既存ケースは `checkout failed` と oid の復帰のまま。自動化できない残余とその理由: なし。フックは一時リポジトリの `.git/hooks/post-checkout` で再現でき、実機や外部サービスは要らない。手動で確認する場合: なし。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。oid の戻しを残したままこのケースを足すと、exit 1 か staged の変更で落ちる。
- 状態: fixed

### R-003 [low] 既定ブランチ上の .pistack 衝突が手順に無い
- 観点: consistency
- 場所: skills/ichy-mode/SKILL.md:53, README.md:221, test/ichy-mode/test-fetch-origin.sh:137
- 問題: 手順は、現在ブランチが既定ブランチで先端の祖先なら fast-forward する、と書く。未追跡の `.pistack` については、未コミットにしない、とだけ書く。スクリプトは、その未追跡が先端の同じパスを持つとき fast-forward せず `untracked file would be overwritten` で止める。005 の FR-011 にはその停止がある。SKILL と README と文言検査には無い。
- 根拠: `SKILL.md:53` は祖先なら fast-forward する、で例外が無い。`README.md:221` に `untracked file would be overwritten` は無い。005 の FR-011 は、その衝突で作業ツリーも ref も動かさず、stderr をその文字列にする、と書く（`005-SPEC.md:57`）。実装は `fetch-origin.sh:234-235`。`stop_needles`（`test-fetch-origin.sh:137-146`）はこの文字列を要求しない。スイートの exit 0 は、手順にこの文が無くても通る。
- 修正案: SKILL の「origin の取得」と README の ichy-mode 節に、FR-011 と同じ条件と stderr を1文足す。`stop_needles` にその文を足す。スクリプトの振る舞いは変えない。
- 確認方法: integration。足した文を SKILL から外すと文言検査が exit 1。`bash test/ichy-mode/test-fetch-origin.sh` が exit 0。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 004 の R-001〜R-003 については足りている。`bash test/ichy-mode/test-fetch-origin.sh` は exit 0。無視ファイル、未追跡の `.pistack` の例外、既定ブランチ上の `.pistack` 衝突、別ブランチからの衝突と oid の復帰、他 worktree、rebase 停止、detached、SKILL と README の4点はここにある。
- 追加すべき自動テスト: R-002 の integration 1件。期待結果は R-001 の確認方法。R-003 の文は、同じスイートの SKILL / README 検査に足す。
- 自動化できない残余と理由: なし。`post-checkout` の失敗は一時リポジトリのフックで再現できる。実ネットワークと認証プロンプトは、SPEC がローカル origin と `GIT_TERMINAL_PROMPT=0` で閉じている。
- 手動で確認する場合の手順: なし。
- 合格条件: R-001 の経路が `test-fetch-origin.sh` に入り、1回目で作業ツリーを汚さず先端に合う。既存の衝突は oid を戻したまま。R-003 の1文が SKILL と README にあり、文言検査がそれを固定する。スイートは exit 0。

## 良い点

- Q-001 C、Q-002 A、Q-003 A は、スイート上の fast-forward、失敗時に子を起動しないこと、未コミットと既定ブランチ上の先行・分岐で作業ツリーを動かさないことに残っている。
- 004 が要求した4点の文は、SKILL、README、005、文言検査の両方にある。`list-findings.sh --must-fix` と `--open` は 004 に対して空である。
- 既定ブランチ上の `.pistack` 衝突では、同じコミットが tracked file も変えていても、`file.txt` は実行前の内容のまま、HEAD は動かず、stderr は `fetch-origin: untracked file would be overwritten` だった。
- `merge.ff=false` でも `branch.main.mergeOptions=--no-ff` でも、fast-forward は親が1つのまま先端へ進んだ。
- 他 worktree が既定ブランチの rebase で detached のとき、この実行では `checkout failed` で終わり、既定ブランチの oid は実行前のまま、実行した側は元のブランチに留まり、`rebase-merge` は残った。
- `HOSTS.md` と `dispatch.sh` に `fetch-origin` は無い。文言検査がそれを固定し、スイートは exit 0。

## 未確認・前提

- `./scripts/verify.sh` 全体は再実行していない。確認したのは `test/ichy-mode/test-fetch-origin.sh` と、根拠に書いたローカル origin だけである。
- 004 の対応ログにある、文言を外したときの失敗と、merge の失敗を成功扱いしたときの失敗は再実行していない。文言がファイルにあり、スイートがそれを要求して exit 0 であることは見た。
- 実ネットワーク、認証ヘルパ、転送の途中で一部の remote-tracking ref だけ更新して失敗する fetch は見ていない。
- サブモジュール、大文字小文字を区別しないファイルシステム、assume-unchanged は見ていない。
- `git update-ref` 自体がロックや old oid の不一致で失敗する経路は起こしていない。そのときの stderr は `cannot fast-forward` で、ref は動かない（`fetch-origin.sh:278`）。
- `post-checkout` 以外で、switch が作業ツリーを動かしたあとに非0になる経路は見ていない。
- prune、tags、depth、`git remote set-head`、フック無効化は、SPEC 第6節のとおりしない実装のままである。

## 次のアクション

- R-001 の戻しを、HEAD が先端へ動いた失敗と、動いていない失敗で分ける。R-002 の1件は同じ修正に足す。R-003 の1文は手順と文言検査に足す。
- 直したあと同じタイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 / R-001 / fixed

- 何をしたか: `git switch` が非0でも HEAD が先端と一致するときは oid を戻さず `finish "checkout"` する。HEAD が実行前のままのときだけ、実行前の oid に戻して `checkout failed` にする。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`）。既存の pistack clash は同じスイートで exit 1、`checkout failed`、oid 復帰のまま。戻しを常に行う形へ一時的に戻すと `post-checkout failure still checks out (expected [0], got [1])` で exit 1。スクリプトは `cmp` で一致を確認して戻した。git 2.47.3 で `post-checkout` の exit 1 は switch を非0にし、HEAD は先端のままになることを確認した。
- 触ったファイル: `skills/ichy-mode/scripts/fetch-origin.sh`

### 2026-12-03 / R-002 / fixed

- 何をしたか: `test/ichy-mode/test-fetch-origin.sh` に `pair hook-ff` を足した。`feature` 上でローカル既定ブランチが先端の祖先、一時リポジトリの `post-checkout` が exit 1 のとき、exit 0、stdout は `fetch-origin: checkout`、HEAD と既定ブランチが先端、元ブランチの ref は不変、tracked file は先端の内容、porcelain にその staged 変更は出ない。
- 検証: 同上のスイート exit 0。oid の戻しを残した変異は上記のとおり exit 1。
- 触ったファイル: `test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 / R-003 / fixed

- 何をしたか: SKILL の「origin の取得」と README の ichy-mode 節に、既定ブランチ上で未追跡の `.pistack` が先端の同じパスを持つときは作業ツリーも ref も動かさず `untracked file would be overwritten` で止める、という1文を足した。`stop_needles` に同じ文を足した。スクリプトの振る舞いは変えていない。
- 検証: その文を SKILL から外すと文言検査が exit 1（`SKILL.md should mention`）。外した文は `cmp` で一致を確認して戻した。スイートは exit 0。
- 触ったファイル: `skills/ichy-mode/SKILL.md`、`README.md`、`test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 / 全体

- 検証: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。このプロセスは `ICHY_MODE_SUBAGENT=1` のため、付けたままだと `dispatch.sh` がネストを拒否する。残 open は 0。レポートの `status` は `fixed`。
