---
title: "ichy-mode origin fetch"
number: 004
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-mode-origin-fetch-003-REVIEW.md の R-001〜R-006 の解消確認と、対応後の未コミット差分全体"
scope: "skills/ichy-mode/scripts/fetch-origin.sh、skills/ichy-mode/SKILL.md、README.md の ichy-mode 節、test/ichy-mode/test-fetch-origin.sh、SPEC 2026-12-03-ichy-mode-origin-fetch-002-SPEC.md"
severity: { critical: 0, high: 0, medium: 1, low: 2, info: 0 }
status: superseded
supersedes: ["2026-12-03-ichy-mode-origin-fetch-003-REVIEW.md"]
---

# REVIEW: ichy-mode origin fetch

## 対象と範囲

- 対象: 003 の R-001〜R-006 が解消したか。対応後の差分は `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md`、`README.md` の ichy-mode 節、`test/ichy-mode/test-fetch-origin.sh`、SPEC `2026-12-03-ichy-mode-origin-fetch-002-SPEC.md`。判断は ASK `2026-12-03-ichy-mode-origin-fetch-001-ASK.md`（status: done。Q-001 C、Q-002 A、Q-003 A）。
- 範囲外: 他タイトルのセッション。`ichy-retrospective` は review-open（`2026-12-03-ichy-retrospective-004-REVIEW.md`）のまま対象にしない。`skills/ichy-mode/HOSTS.md` と `skills/ichy-mode/scripts/dispatch.sh` に `fetch-origin` が無いことは確認しただけである。
- 参照した根拠: 上記 SPEC と ASK、003 の指摘本文と対応ログ。`bash test/ichy-mode/test-fetch-origin.sh`（exit 0、`test-fetch-origin: OK`、git 2.43.0）。003 に対する `list-findings.sh --must-fix` と `--open` は空。

## 要約

003 の R-001〜R-006 は解消している。要修正。スクリプトとテストは ASK の回答と 003 の修正案に合っている。手順と SPEC は、そのあと入った停止と `.pistack` の例外を書いていないか、逆を書いている。

## 前回指摘の確認

| ID | 結果 |
| --- | --- |
| R-001 | 解消。先端が追跡されていない無視ファイルと同じパスを持つとき、fast-forward の前（`fetch-origin.sh:207`）と checkout の前（`:226`）に止まり、stderr は `fetch-origin: ignored file would be overwritten`。`git switch` は `--no-overwrite-ignore`（`:244`、`:251`、`:258`、`:263`）。衝突しない無視ファイルは止まらない。`test-fetch-origin.sh` の ignored overwrite ff / checkout、ignored keep ff、ignored dir がこれを固定し、スイートは exit 0。 |
| R-002 | 解消。未追跡の `.pistack`、`.pistack/`、`.pistack/*` だけを未コミットから外す（`fetch-origin.sh:168-171`）。ステージ済み、追跡ファイルの変更、外の未追跡は `uncommitted changes`。pistack untracked ff / aligned、pistack staged、pistack plus edit がスイートにあり exit 0。 |
| R-003 | 解消。rebase / merge / cherry-pick の途中（`fetch-origin.sh:184`）と、他 worktree が既定ブランチを checkout しているとき（`:222`）は、ref も作業ツリーも動かさず `checkout blocked`。既定ブランチの `update-ref` は switch の前に行い、switch が失敗したら実行前の oid に戻す（`:249-253`）。other worktree、rebase stopped、pistack clash がスイートにあり exit 0。 |
| R-004 | 解消。detached かつ HEAD が先端と一致しないときは `detached HEAD` で止める（`fetch-origin.sh:217-218`）。一致するときはその前の `already-aligned`（`:187-189`）。detached unique と detached at tip がスイートにあり exit 0。 |
| R-005 | 解消。上の経路は `test-fetch-origin.sh` に入り、`bash test/ichy-mode/test-fetch-origin.sh` は exit 0。対応ログにある「検査を外すと落ちる」の再実行はしていない。 |
| R-006 | 解消。README の ichy-mode 節は、止めるのを「現在ブランチが既定ブランチで、先行または分岐のため fast-forward できないとき」に限り、既定ブランチ以外はそのコミットを残して先端に合わせると書く（`README.md:221`）。文言検査（`test-fetch-origin.sh:128-129`）がスイートにあり exit 0。 |

## 指摘事項

### R-001 [medium] 新しい停止と .pistack 例外が SKILL と SPEC に無い
- 観点: consistency
- 場所: skills/ichy-mode/SKILL.md:46, README.md:221, .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md:49, .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md:134
- 問題: 003 の対応でスクリプトが変えた4つの振る舞いを、手順と SPEC が書いていない。未追跡をすべて止める文は、`.pistack` の例外と逆である。SPEC §9 は失敗時に oid を戻すことを書いていない。
- 根拠: `fetch-origin.sh:100` は無視ファイルの衝突で `ignored file would be overwritten`、`:168-171` は未追跡の `.pistack` を未コミットにしない、`:184` と `:222` は sequencer と他 worktree で `checkout blocked`、`:217` は先端と違う detached で `detached HEAD`。SKILL は「未コミットにはステージ済みと未追跡を含む」（`SKILL.md:46`）とし、既定ブランチ以外はクリーンな checkout とする（`:51`）。README の ichy-mode 節も同じ未追跡の停止と、「既定ブランチ以外は、そのコミットを残して作業ツリーを先端に合わせる」だけである（`README.md:221`）。SPEC の FR-003 は未追跡を含めて止めると書き（`:49`）、FR-008 は既定ブランチ以外を checkout すると書く（`:54`）。§6 は「無視ファイルは未コミットに含めない」までで、上書きは書いていない（`:95`）。§9 は「作業ツリーを動かす前に `git update-ref` でその ref だけを先端へ進める」と書き、戻すことは書いていない（`:134`）。残課題はなし（`:133`）。003 の対応ログは、この4点を要件は書き換えず次のレビューに回す、と残している。文言検査は旧文を要求し、新しい停止文は要求しない（`test-fetch-origin.sh:99`、`:128`）。
- 修正案: 次の4点を、SKILL の「origin の取得」、README の ichy-mode 節、SPEC の FR-003 と FR-008 と §6 と §9 に、スクリプトの stderr と同じ言葉で書く。先端が追跡されていない無視ファイルと同じパスを持つときは止め、衝突しない無視ファイルは止めない。未追跡の `.pistack` とその配下だけは未コミットにしない。他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は止める。detached で先端と一致しないときは止め、一致するときは `already-aligned` のまま。§9 の `update-ref` は、switch が成功したときだけ残し、失敗したら実行前の oid に戻す、に直す。§10 に履歴を足す。文言検査に同じ文を足す。スクリプトの振る舞いは変えない。
- 確認方法: integration。`bash test/ichy-mode/test-fetch-origin.sh` が exit 0。足した文を SKILL または README から戻すと、文言検査が失敗する。
- 状態: fixed

### R-002 [low] 既定ブランチの .pistack 衝突を cannot fast-forward と返す
- 観点: errors
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:208
- 問題: 現在ブランチが既定ブランチで先端の祖先でも、未追跡の `.pistack` が先端の同じパスを持つと `git merge --ff-only` は上書きを拒む。スクリプトはその失敗を `cannot fast-forward` にする。HEAD もファイルも動かない。履歴は fast-forward できる。
- 根拠: ローカル origin、git 2.43.0。遅れている `main` の未追跡が `.pistack/sessions/x-ASK.md`（内容 `local-session`）で、先端が同じパスを追加した。porcelain は `?? .pistack/`。スクリプトは exit 1、stderr は `fetch-origin: cannot fast-forward`、HEAD は実行前と同じ、ファイルは `local-session`。内容が同じ `same` でも同じ stderr で、ファイルは追跡されない。無視ファイル検査は `--ignored` だけを見るので、この未追跡は通る（`fetch-origin.sh:95`、`:205-208`）。別ブランチからの同じ衝突は `checkout failed` で oid を戻す（`:251-253`、`test-fetch-origin.sh:622-643`）。fast-forward 側のケースはテストに無い。
- 修正案: この衝突では作業ツリーも ref も動かさず exit 1 にする。stderr は `cannot fast-forward` 以外の1行の固定文字列にする。履歴が先行または分岐のときだけ `cannot fast-forward` を使う。
- 確認方法: integration。既定ブランチが遅れ、未追跡の `.pistack` が先端と衝突するとき、exit 1、HEAD とファイルが実行前と同じ、stderr が `cannot fast-forward` ではない。衝突の無い `.pistack` だけの fast-forward は exit 0 のまま。
- 状態: fixed

### R-003 [low] テストケース不十分: 既定ブランチ上の .pistack 衝突
- 観点: tests
- 場所: test/ichy-mode/test-fetch-origin.sh:622
- 問題: `.pistack` が先端と衝突する自動テストは、別ブランチからの checkout だけである。既定ブランチ上の fast-forward 衝突は無く、R-002 は手元の実行でしか見ていない。
- 根拠: `test-fetch-origin.sh:622-643` は feature 上で `checkout failed` と oid の復帰を期待する。`:575-584` の pistack untracked ff は、先端が `.pistack` を持たない。`bash test/ichy-mode/test-fetch-origin.sh` の exit 0 は、R-002 の経路を含まない。
- 修正案: 同じ integration に1件足す。遅れている既定ブランチで、未追跡の `.pistack/sessions/*.md` が先端の同じパスと衝突するとき、exit 1、HEAD とファイルが不変、stderr は R-002 の固定文字列。衝突が無い fast-forward は既存のまま。層は integration。見た目や実ネットワークは残さない。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。merge の失敗を成功扱いにすると、そのケースが落ちる。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 003 の R-001〜R-006 については足りている。`bash test/ichy-mode/test-fetch-origin.sh` は exit 0。無視ファイルの上書きと非衝突、`.pistack` だけの遅れと先端一致、ステージ済み、他 worktree、porcelain が空の rebase 停止、ブランチに属さない detached、README の停止文はここにある。
- 追加すべき自動テスト: R-003 の integration 1件。期待結果は R-002 の確認方法。R-001 の文言は、同じスイートの SKILL / README 検査に足す。
- 自動化できない残余と理由: なし。実ネットワークと認証プロンプトは、SPEC がローカル origin と `GIT_TERMINAL_PROMPT=0` で閉じている。
- 手動で確認する場合の手順: なし。
- 合格条件: R-001 の4点が SKILL、README、SPEC にあり、文言検査がそれを固定する。R-002 の fast-forward 衝突が `test-fetch-origin.sh` に入り、スイートが exit 0 になる。

## 良い点

- Q-001 C、Q-002 A、Q-003 A は、既定ブランチの fast-forward、失敗時に子を起動しないこと、未コミットと既定ブランチ上の先行・分岐で作業ツリーを動かさないことに残っている。
- 003 が再現した上書き、セッションファイルだけの停止、失敗後に既定ブランチの ref が残ること、ブランチに属さない detached の checkout は、スイート上で再現しない。
- 追加の実行では、`merge.ff=false` でも fast-forward は親が1つのまま先端へ進んだ。他 worktree が既定ブランチの rebase で detached のとき、その ref は祖先でないため動かさず、rebase の続行は残った。衝突しない無視ディレクトリだけの fast-forward は、中の無視ファイルを残して exit 0 だった。
- `HOSTS.md` と `dispatch.sh` に `fetch-origin` は無い。`ICHY_MODE_SUBAGENT=1` は fetch より前に止まる。

## 未確認・前提

- `./scripts/verify.sh` 全体は再実行していない。確認したのは `test/ichy-mode/test-fetch-origin.sh` と、上の追加のローカル origin だけである。
- 003 の対応ログにある、検査を外したときの失敗は再実行していない。
- 実ネットワーク、認証ヘルパ、転送の途中で一部の remote-tracking ref だけ更新して失敗する fetch は見ていない。
- サブモジュール、大文字小文字を区別しないファイルシステム、assume-unchanged は見ていない。
- prune、tags、depth、`git remote set-head`、フック無効化は、SPEC 第6節のとおりしない実装のままである。

## 次のアクション

- R-001 の文書をスクリプトに合わせる。R-002 の stderr と R-003 の1件は、同じ修正に足してよい。
- 直したあと同じタイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001

- 何をしたか: 002 の要件・スコープ・受け入れ基準は書き換えず、`status: superseded` にした。005 の FR-003、FR-008、§6、§9 に4点を書き、§9 の `update-ref` は switch が成功したときだけ残し、失敗したら実行前の oid に戻す、とした。§10 に履歴を足した。SKILL の「origin の取得」と README の ichy-mode 節に、スクリプトの stderr と同じ言葉で同じ4点を書いた。文言検査に同じ文を足した。この4点のスクリプトの振る舞いは変えていない。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`）。SKILL から「未追跡の `.pistack` とその配下だけは未コミットにしない。」を外すと exit 1（`SKILL.md should mention`）。README の ichy-mode 節から同じ文を外すと exit 1（`README.md ichy-mode section should mention`）。どちらも戻して exit 0。
- 触ったファイル: `skills/ichy-mode/SKILL.md`、`README.md`、`test/ichy-mode/test-fetch-origin.sh`、`.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-005-SPEC.md`、`.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md`（status のみ）

### 2026-12-03 R-002

- 何をしたか: Q-003。作業ツリーも ref も動かさず exit 1 のまま。履歴が fast-forward できる未追跡の `.pistack` 衝突の stderr を `fetch-origin: untracked file would be overwritten` にした。`cannot fast-forward` は先行または分岐のときだけ使う。その経路で merge がそれ以外の理由で失敗したときは `checkout failed`。
- 検証: 同スクリプトの pistack ff clash は exit 1、HEAD とファイルは実行前と同じ。衝突の無い pistack untracked ff は exit 0 のまま。merge の失敗を成功扱いにすると `pistack ff clash stderr (got [fetch-origin: checkout failed])`。
- 触ったファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`、`.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-005-SPEC.md`

### 2026-12-03 R-003

- 何をしたか: 遅れている既定ブランチで、未追跡の `.pistack/sessions/x-ASK.md` が先端の同じパスと衝突する integration を1件足した。exit 1、HEAD とファイルは不変、ファイルは追跡されない、stderr は `fetch-origin: untracked file would be overwritten`。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` は exit 0。merge の失敗を成功扱いにすると、そのケースが落ちる。
- 触ったファイル: `test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 全体

- 検証: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。
- 残 open: 0
