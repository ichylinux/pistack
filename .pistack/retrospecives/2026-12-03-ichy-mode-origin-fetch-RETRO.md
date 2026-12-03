---
title: "ichy-mode origin fetch"
slug: "ichy-mode-origin-fetch"
session_date: 2026-12-03
date: 2026-12-03
sources:
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-005-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-003-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-004-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-006-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-008-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-009-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-010-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-001-ASK.md"
session_id: "ichy-mode-origin-fetch/2026-12-03/2"
status: draft
---

# RETRO: ichy-mode origin fetch

## 対象セッション

- slug: ichy-mode-origin-fetch
- セッション開始日: 2026-12-03
- ファイル:
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-002-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-005-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-003-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-004-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-006-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-008-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-009-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-010-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-001-ASK.md

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 取得は fetch のあと origin/HEAD に作業ツリーを合わせる

- 背景: 起動時の作業ツリーが origin の既定ブランチ先端と違うことがある。
- 決定: `git fetch origin` のあと、作業ツリーを `origin/HEAD` の先端に合わせる（ASK Q-001 C）。再開でも新規でも、未完了判定・序盤ゲート・子の起動より前。
- 理由: 中央の最新を取り込んでから判断する。fetch だけで作業ツリーを動かさない案は Q-001 で却下。
- 影響: `skills/ichy-mode/scripts/fetch-origin.sh`。手順は SKILL と README の ichy-mode 節。HOSTS と `dispatch.sh` には書かない。

### D-002 失敗か合わせられないときは止め、子を起動しない

- 背景: 合わせる操作が未コミットやローカルコミットを捨てうる。
- 決定: origin 無し、git でない、fetch 失敗、合わせられないときは exit 1。作業ツリーを動かさず子を起動しない（Q-002 A、Q-003 A）。`reset` / `rebase` / `checkout -B` / `branch -f` は使わない。
- 理由: 失敗しても子を起動する案は Q-002 と Q-003 で却下。分岐したブランチを `reset` で先端に合わせる案は却下。
- 影響: stderr は英語1行（`not a git repository` / `origin is missing` / `fetch failed` / `origin/HEAD is missing` / `cannot fast-forward` など）。終了コードは 0 / 1 / 2。`cannot fast-forward` は履歴が先行または分岐のときだけ。

### D-003 先端一致なら未コミットがあっても成功する

- 背景: 007 以前は HEAD が先端と一致していても未コミットで止まり、進行中の差分があるだけで子を起動できなかった。
- 決定: fetch と `origin/HEAD` の解決のあと、未コミット判定より前に operation_in_progress と先端一致を見る。一致なら `already-aligned` で、ステージ済み・未ステージ・未追跡があっても作業ツリーも index も動かさない。不一致のときだけ従来の未コミット停止。
- 理由: 一致していれば取り込むものが無く、作業ツリーに触らない。dirty 判定そのものを緩める案は、不一致時の停止が変わるので却下。
- 影響: 判定順だけ。先端一致の早期成功は `git status` を読まない（008 R-005 は wontfix。007 §6 に記録）。成功時 stderr は空。

### D-004 未追跡の .pistack は未コミットに数えない。衝突は上書きしない

- 背景: 未追跡の `.pistack` だけで取得が止まり、逆に衝突する無視ファイルは成功扱いで上書きされえた。
- 決定: 未追跡の `.pistack` とその配下だけは未コミットにしない。それ以外の未追跡・ステージ済み・追跡変更は不一致時に `uncommitted changes`。先端が追跡されていない無視ファイル、または未追跡 `.pistack` と同じパスを持つときは、作業ツリーも ref も動かさず止める（`ignored file would be overwritten` / `untracked file would be overwritten`）。衝突しない無視ファイルは止めない。
- 理由: セッションファイルで取得を止めない。衝突を強行するとセッションファイルを上書きする。
- 影響: 005 の FR-003 / FR-011 / AC-017 / AC-018。無視ファイルは未コミットに含めない、は維持。

### D-005 他 worktree と sequencer の途中は先端一致でも止める。revert は対象外

- 背景: rebase / merge / cherry-pick の途中や、他 worktree が既定ブランチを checkout しているときに ref や作業ツリーを動かしうる。
- 決定: そのときは `checkout blocked`。HEAD が先端と一致していても止める。dirty でも `uncommitted changes` ではなく `checkout blocked`。`rebase-merge` と `rebase-apply` の両方。`git revert`（`REVERT_HEAD`）は見ない。先端一致の revert 衝突は `already-aligned`。
- 理由: 一致していても sequencer を通す案は ref と作業ツリーを動かしうるので却下。revert を対象に広げるかは PdM の判断で、010 R-003 は wontfix。
- 影響: 007 FR-001 / AC-003。SPEC §6 に revert 対象外を1行記録。`rebase-apply` の停止は 010 R-001 でテストを追加して固定。

### D-006 detached は捨てず、update-ref は switch が成功したときだけ残す

- 背景: detached の唯一のコミットを残さず checkout していた。失敗しても既定ブランチの ref だけ fast-forward され、post-checkout 失敗では ref だけ戻って再実行できなくなった。
- 決定: detached かつ先端と不一致なら作業ツリーも ref も動かさず `detached HEAD`（Q-003 の現状維持）。一致する detached は `already-aligned`。別ブランチからローカル既定を fast-forward する `update-ref` は、`git switch` が成功したときだけ残す。switch が非0でも HEAD が先端なら oid を戻さず `checkout` で終える。HEAD が実行前のままのときだけ実行前の oid に戻して `checkout failed`。
- 理由: コミットを捨てない。ref だけ進むと次の実行が詰まる。HEAD が既に先端なら戻すと再実行不能になる。
- 影響: 003 R-003 / R-004、006 R-001。既定ブランチ以外の独自コミットは残し、FF できるときだけ checkout、できないときは detached checkout（002 FR-008）。

### D-007 ワーカーは取得しない

- 背景: 取得は親の起動手順であり、ホスト差分ではない。
- 決定: `ICHY_MODE_SUBAGENT=1` では fetch せず `refusing nested fetch`。`dispatch.sh` は取得スクリプトを呼ばない。
- 理由: ワーカーが自分で取得すると、親の停止条件をすり抜ける。
- 影響: FR-009。3ホスト共通。prune / tags / depth / `git remote set-head` は足さない。`GIT_TERMINAL_PROMPT=0`。

## 学び・教訓

- 取り込むものが無い（HEAD が先端）ことと、作業ツリーが dirty であることは分ける。止めるのは後者だけでは足りない。
- ref を先に進めてから checkout するときは、失敗時に実行前の oid へ戻す。ただし HEAD が既に先端なら戻さない。
- `cannot fast-forward` は履歴の先行・分岐にだけ使う。上書き衝突は別の stderr にする。
- sequencer の停止は、実装が見るバックエンド（`rebase-merge` と `rebase-apply`、`MERGE_HEAD`、`CHERRY_PICK_HEAD`）をテストがそれぞれ落とせるようにする。片方だけだと変異が緑のまま残る。

## 再利用できるパターン

- 決定論的な取得は `skills/ichy-mode/scripts/` に置き、SKILL は実行方法と失敗時に子を起動しないことだけを書く。成否はローカル origin の integration だけで見る。
- 停止理由は stderr の英語1行に対応させる。文言は SKILL と README に同じ文を1回だけ書き、テストは回数で重複を戻さない。
- 判定順を変える仕様は、順序を逆にした変異でスイートが落ちることを確認してから閉じる。

## 想定外だったこと

- 期待: 無視ファイルは未コミットに含めないので安全。実際: 先端が同じパスを持つと成功扱いで上書きしえた。備え: merge / checkout の前に衝突検査を置き、作業ツリーも ref も動かさず止める。
- 期待: 未追跡は一様に `uncommitted changes`。実際: 未追跡の `.pistack` だけで取得が止まった。備え: `.pistack` 配下だけ未コミットから外し、先端とパスが衝突するときだけ上書き拒否で止める。
- 期待: checkout 失敗時に ref を戻せば再実行できる。実際: post-checkout が非0でも HEAD は先端に進んでおり、戻すと再実行できなくなった。備え: HEAD が先端なら戻さず成功、実行前のままなら戻す。
- 期待: 先端一致でも dirty なら止めるのが安全。実際: 取り込むものが無いのに進行中の差分だけで子を起動できなかった。備え: 一致を未コミット判定より前に置く。sequencer はそのさらに前。

## 次回への申し送り

- 現行契約は 007（`status: implemented`）。002 と 005 は superseded。`git revert` の途中は対象外で、先端一致なら `already-aligned`（010 R-003 wontfix、007 §6）。
- 先端一致の早期成功は `git status` 失敗を見ない（008 R-005 wontfix）。status が失敗する具体状態はレビューでは未再現。
- 実ネットワークの fetch と、実リポジトリでの `fetch-origin.sh` はレビューでは未実行。テストはローカル origin のみ。
