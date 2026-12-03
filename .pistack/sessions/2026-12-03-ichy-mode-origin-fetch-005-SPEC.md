---
title: "ichy-mode origin fetch"
slug: "ichy-mode-origin-fetch"
number: 005
date: 2026-12-03
owner: "agent"
status: implemented
supersedes: ["2026-12-03-ichy-mode-origin-fetch-002-SPEC.md"]
---

# SPEC: ichy-mode origin fetch

## 1. 目的と背景

- 解決する問題: ichy-mode が起動したとき、子を動かす前の作業ツリーが origin の既定ブランチの先端と違うことがある。起動のたびに origin の最新を取り、合わせられるときだけ作業ツリーをその先端にする。
- なぜ今か: 依頼は「ichy-mode は最初に必ず origin の最新を取得する」。取得の中身と失敗時は ASK `2026-12-03-ichy-mode-origin-fetch-001-ASK.md` で閉じた（Q-001 C、Q-002 A、Q-003 A）。002 は、無視ファイルの上書き、未追跡の `.pistack`、他 worktree と sequencer、detached、`update-ref` の戻しを要件に書いていない。この版でそれを要件にする。
- 参照した根拠: 上記 ASK。`2026-12-03-ichy-mode-origin-fetch-002-SPEC.md`。`skills/ichy-mode/SKILL.md` の手順・序盤ゲート・未完了セッション。`README.md` の ichy-mode 節。`skills/ichy-mode/HOSTS.md`（ホスト差分はここへ書かない）。`test/ichy-mode/test-clarify-gate.sh`（文言契約）。`skills/ichy-mode/scripts/dispatch.sh`（ワーカー起動。取得は足さない）。

## 2. ユーザーとユースケース

- 主な利用者: ichy-mode を起動する人（PdM の親プロセス）。ワーカーは取得しない。
- 代表的なユースケース:
  1. 再開でも新規でも、起動直後に origin を取得し、作業ツリーを既定ブランチ `origin/HEAD` の先端に合わせてから未完了セッション判定へ進む。
  2. origin が無い、git リポジトリでない、fetch が失敗した、未コミットがある（未追跡の `.pistack` とその配下を除く）、現在ブランチを fast-forward できないときは、作業ツリーを動かさず子を起動しない。

## 3. スコープ

### やること

- `skills/ichy-mode/scripts/fetch-origin.sh` に、fetch と作業ツリーを先端へ合わせる処理を置く。
- `skills/ichy-mode/SKILL.md` に、起動直後・未完了セッション判定・序盤ゲート・子の起動より前、という手順を書く。再開でも新規でも行う。ワーカーは取得しない。3ホスト共通で、ホスト差分としては書かない。止める条件は、無視ファイルの上書き、未追跡の `.pistack`、他 worktree と sequencer、detached を含む。
- `README.md` の ichy-mode 節に同じ手順を書く。
- `test/ichy-mode/test-fetch-origin.sh` で手順の文言と、ローカル origin に対する取得の成否を固定する。
- 現在ブランチが既定ブランチで先端の祖先であり、未追跡の `.pistack` が先端の同じパスを持つときは、fast-forward せず止める。

### やらないこと

- `HOSTS.md` を変えない。ワーカーの SKILL、`dispatch.sh` の起動手順、既存の未完了セッション `ichy-retrospective` を変えない。
- コミットとプッシュをしない。`git fetch` に prune、`--tags`、`--depth` を足さない。`git remote set-head` をしない。
- `reset`、`rebase`、`checkout -B`、`branch -f` でブランチのコミットを捨てない。
- 実ネットワークに依存するテストを書かない。自動化できない確認を残さない。
- `test/ichy-mode/test-clarify-gate.sh` が要求する既存文言を消さない。

## 4. 要件

### 機能要件

- [x] FR-001: 親の ichy-mode は、起動直後に取得する。再開でも新規でも行う。未完了セッションの判定、序盤ゲート、子の起動より前である。失敗したとき、または合わせられないときは、その先へ進まない。子は起動しない。
- [x] FR-002: 取得コマンドは、プロジェクトルートで `bash <skill-dir>/scripts/fetch-origin.sh` である。中身は `git fetch origin` のあと、作業ツリーを `origin/HEAD` の先端に合わせる。
- [x] FR-003: 未コミットの変更があるときは止める。ステージ済み、未ステージ、未追跡を含む。未追跡の `.pistack` とその配下だけは未コミットにしない。作業ツリーは動かさない。子は起動しない。先端が追跡されていない無視ファイルと同じパスを持つときは `ignored file would be overwritten` で止める。衝突しない無視ファイルは止めない。他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は `checkout blocked` で止める。detached で先端と一致しないときは `detached HEAD` で止める。一致するときは `already-aligned` のまま。
- [x] FR-004: origin が無い、git リポジトリでない（作業ツリーでない場合を含む）、`git fetch origin` が失敗したときは止める。作業ツリーは動かさない。子は起動しない。fetch が失敗したときは remote-tracking ref も更新しない。
- [x] FR-005: `HEAD` のコミットがすでに `origin/HEAD` の先端と一致するときは成功とする。作業ツリーも現在ブランチも動かさない。別のブランチ名のまま一致していても動かさない。
- [x] FR-006: 現在ブランチが既定ブランチで、そのコミットが先端の祖先であるときは fast-forward する。未コミットの空の既定ブランチ（コミットがまだ無い）も、同じ fast-forward とする。
- [x] FR-007: 現在ブランチが既定ブランチで、分岐または先行のため fast-forward できないときは止める。そのブランチも作業ツリーも動かさない。子は起動しない。stderr は `cannot fast-forward`。この文字列は、履歴が先行または分岐のときだけ使う。
- [x] FR-008: 現在ブランチが既定ブランチでないときは、現在ブランチの ref を動かさない。クリーンな checkout で作業ツリーを先端に合わせる。ローカルの既定ブランチが先端と一致する、または先端へ fast-forward できるときは、そのブランチを先端にして checkout する。ローカルの既定ブランチが fast-forward できないときは、その ref を動かさず `checkout --detach` で作業ツリーだけ先端にする。ローカルの既定ブランチが無いときは、先端にそのブランチを作って checkout する。先端が追跡されていない無視ファイルと同じパスを持つときは `ignored file would be overwritten` で止める。衝突しない無視ファイルは止めない。未追跡の `.pistack` とその配下だけは未コミットにしない。他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は `checkout blocked` で止める。detached で先端と一致しないときは `detached HEAD` で止める。一致するときは `already-aligned` のまま。
- [x] FR-009: ワーカーは取得しない。`ICHY_MODE_SUBAGENT=1` のときは fetch せず止める。作業ツリーも remote-tracking ref も動かさない。`dispatch.sh` は取得スクリプトを呼ばない。
- [x] FR-010: 手順は `skills/ichy-mode/SKILL.md` と `README.md` の ichy-mode 節に書き、`HOSTS.md` には書かない。
- [x] FR-011: 現在ブランチが既定ブランチで、そのコミットが先端の祖先であり、未追跡の `.pistack` またはその配下が先端の同じパスを持つときは止める。作業ツリーも ref も動かさない。子は起動しない。stderr は `untracked file would be overwritten`。

### 非機能要件

- [x] NFR-001: 成否のテストはローカルパスの origin だけで完結する。実ネットワークを使わない。
- [x] NFR-002: 決定論的な取得は `skills/ichy-mode/scripts/fetch-origin.sh` だけに置く。SKILL と README は、実行方法、失敗時に子を起動しないこと、および止める条件（無視ファイルの上書き、未追跡の `.pistack`、他 worktree と sequencer、detached）を書く。
- [x] NFR-003: 受け入れ基準は `test/ichy-mode/test-fetch-origin.sh` で判定する。手動確認を残さない。
- [x] NFR-004: スクリプトの成功時 stdout と失敗時 stderr は、各1行の固定文字列である。終了コードは 0 成功、1 中止、2 引数誤り。`-h` と `--help` は使い方を出して 0。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: ローカル origin の既定ブランチが `main` で、作業ツリーが `main` 上かつ先端の祖先で未コミットが無いとき、`fetch-origin.sh` は exit 0、stdout が `fetch-origin: fast-forward` の1行、`HEAD` とブランチ `main` が先端と一致する。直後の再実行は exit 0、stdout が `fetch-origin: already-aligned`、`HEAD` は変わらない。
- [x] AC-002: `HEAD` がすでに先端と一致し、作業ツリーがクリーンなとき、exit 0、stdout が `fetch-origin: already-aligned` の1行、stderr は空。`HEAD`、現在ブランチ、追跡ファイルの内容と mtime は実行前と同じ。別ブランチが同じコミットを指しているときも、そのブランチに留まる。
- [x] AC-003: git リポジトリでないディレクトリでは exit 1、stderr が `fetch-origin: not a git repository` の1行。ディレクトリにファイルを増やさない。
- [x] AC-004: コミットはあるが origin が無いとき、exit 1、stderr が `fetch-origin: origin is missing` の1行。`HEAD` は変わらない。
- [x] AC-005: origin の URL が無いパスのとき、exit 1、stderr が `fetch-origin: fetch failed` の1行。`HEAD` と `refs/remotes/origin/main` は実行前と同じ。
- [x] AC-006: 先端にいる、または遅れている作業ツリーに、未ステージの変更、ステージ済みの変更、未追跡ファイルのいずれかがあるとき、exit 1、stderr が `fetch-origin: uncommitted changes` の1行。未追跡の `.pistack` とその配下だけは、この未コミットに含めない。`HEAD`、現在ブランチ、その変更の内容は実行前と同じ。
- [x] AC-007: 現在ブランチが既定ブランチで、origin より先行している、または分岐しているとき、exit 1、stderr が `fetch-origin: cannot fast-forward` の1行。`refs/heads` のそのブランチのコミットと、作業ツリー上のそのコミットのファイル内容は実行前と同じ。
- [x] AC-008: 現在ブランチが既定ブランチ以外で独自コミットを持ち、ローカルの既定ブランチが先端と一致するか先端へ fast-forward できるとき、exit 0、stdout が `fetch-origin: checkout` の1行。現在ブランチの ref は実行前と同じコミットを指す。`HEAD` は先端と一致し、ブランチ名は既定ブランチである。
- [x] AC-009: 現在ブランチが既定ブランチ以外で、ローカルの既定ブランチが fast-forward できないとき、exit 0、stdout が `fetch-origin: checkout` の1行。`HEAD` は detached で先端と一致する。現在ブランチとローカル既定ブランチの ref は実行前と同じコミットを指す。
- [x] AC-010: ローカルの既定ブランチが無く、別ブランチにいるとき、exit 0、stdout が `fetch-origin: checkout` の1行。別ブランチの ref は実行前と同じ。`HEAD` は新しくできた既定ブランチで、先端と一致する。
- [x] AC-011: `ICHY_MODE_SUBAGENT=1` で、ローカルが origin より遅れているとき、exit 1、stderr が `fetch-origin: refusing nested fetch` の1行。`HEAD` と `refs/remotes/origin/main` は実行前と同じ。
- [x] AC-012: `skills/ichy-mode/SKILL.md` に、起動直後、再開と新規の両方、未完了セッションの判定と序盤ゲートと子の起動より前、`fetch-origin.sh`、`git fetch origin`、`origin/HEAD`、ステージ済みと未追跡、すでに一致なら動かさない、別ブランチのコミットは残す、fast-forward できない現在ブランチは動かさない、失敗時は子を起動せず作業ツリーを動かさない、ワーカーは取得しない、ホスト差分にはしない、が書かれている。同じファイルに、先端が追跡されていない無視ファイルと同じパスを持つときは止める、`ignored file would be overwritten`、衝突しない無視ファイルは止めない、未追跡の `.pistack` とその配下だけは未コミットにしない、他 worktree が既定ブランチを checkout しているときと rebase / merge / cherry-pick の途中は止める、`checkout blocked`、detached で先端と一致しないときは止める、`detached HEAD`、一致するときは `already-aligned` のまま、が書かれている。`README.md` の `### ichy-mode` 節にも、スクリプト名、`origin/HEAD`、その順序、ワーカーは取得しない、失敗時は子を起動せず作業ツリーを動かさない、ホスト差分にはしない、現在ブランチが既定ブランチで先行または分岐のため fast-forward できないときは止める、既定ブランチ以外はそのコミットを残して先端に合わせる、および上と同じ停止の文が書かれている。`skills/ichy-mode/HOSTS.md` と `skills/ichy-mode/scripts/dispatch.sh` に `fetch-origin` は無い。
- [x] AC-013: fetch のあと `refs/remotes/origin/HEAD` が symbolic ref で無いとき、exit 1、stderr が `fetch-origin: origin/HEAD is missing` の1行。`HEAD` は変わらない。
- [x] AC-014: 先端と一致し、未コミットは無視ファイルだけであるとき、exit 0、stdout が `fetch-origin: already-aligned`。無視ファイルは残り、`HEAD` は変わらない。
- [x] AC-015: 引数が1つでもあれば exit 2。`-h` または `--help` だけのときは exit 0 で使い方を出す。
- [x] AC-016: 既定ブランチにコミットがまだ無く、`origin/HEAD` が取れて未コミットが無いとき、exit 0、stdout が `fetch-origin: fast-forward`。`HEAD` はその先端と一致し、ブランチ名は既定ブランチである。
- [x] AC-017: 現在ブランチが既定ブランチで先端の祖先であり、未追跡の `.pistack/sessions/*.md` が先端の同じパスと衝突するとき、exit 1、stderr が `fetch-origin: untracked file would be overwritten` の1行。`HEAD` とそのファイルの内容は実行前と同じで、ファイルは追跡されない。衝突の無い未追跡の `.pistack` だけの fast-forward は exit 0 のまま。
- [x] AC-018: 先端のツリーが追跡されていない無視ファイルと同じパスを持つとき、fast-forward の前も別ブランチからの checkout の前も exit 1、stderr が `fetch-origin: ignored file would be overwritten`。`HEAD` とファイルは実行前と同じ。衝突しない無視ファイルだけの fast-forward は exit 0。
- [x] AC-019: 他 worktree が既定ブランチを checkout しているとき、または rebase / merge / cherry-pick の途中は exit 1、stderr が `fetch-origin: checkout blocked`。ref も作業ツリーも動かさない。
- [x] AC-020: detached で `HEAD` が先端と一致しないときは exit 1、stderr が `fetch-origin: detached HEAD`。`HEAD` と ref は動かさない。一致するときは exit 0、stdout が `fetch-origin: already-aligned`。
- [x] AC-021: 別ブランチにいて、ローカル既定ブランチを fast-forward でき、未追跡の `.pistack` が先端の同じパスと衝突して checkout が失敗するときは、既定ブランチの ref を実行前の oid に戻す。stderr は `fetch-origin: checkout failed`。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md`、`README.md` の ichy-mode 節、`test/ichy-mode/test-fetch-origin.sh`、この SPEC。
- 既存パターンとの整合: 決定論的処理は `skills/ichy-mode/scripts/`、回帰テストは `test/ichy-mode/test-*.sh`。未コミットの検出は、既存の `git status --short` と同じく `git status --porcelain=v1` に出るものだけ（無視ファイルは含めない）。未追跡の `.pistack` とその配下だけは未コミットにしない。スクリプトの stderr は `dispatch.sh` と同様に英語の1行。
- データ・API・権限: リモートは `origin` だけ。既定ブランチは fetch 後の `refs/remotes/origin/HEAD` の symbolic ref から取る。認証のプロンプトは出さず、`GIT_TERMINAL_PROMPT=0` で fetch する。失敗は exit 1。
- 代替案と却下理由: fetch のみで作業ツリーを動かさない案は Q-001 で却下。失敗しても子を起動する案は Q-002 と Q-003 で却下。現在ブランチを `reset` で先端に合わせる案は、分岐したブランチを動かすので採用しない。未追跡の `.pistack` が先端と衝突するときも fast-forward を強行する案は、セッションファイルを上書きするので採用しない。

前提（現状維持。書いてない端はこう閉じる）:

- 無視ファイルは未コミットに含めない。先端が追跡されていない無視ファイルと同じパスを持つときは `ignored file would be overwritten` で止める。衝突しない無視ファイルは止めない。
- 未追跡の `.pistack` とその配下だけは未コミットにしない。
- 他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は `checkout blocked` で止める。
- detached で先端と一致しないときは `detached HEAD` で止める。一致するときは `already-aligned` のまま。
- 別ブランチにいてローカル既定ブランチを fast-forward できるときの `git update-ref` は、switch が成功したときだけ残し、失敗したら実行前の oid に戻す。
- 現在ブランチが既定ブランチで先端の祖先であり、未追跡の `.pistack` が先端の同じパスを持つときは、作業ツリーも ref も動かさず `untracked file would be overwritten` で止める。`cannot fast-forward` は、履歴が先行または分岐のときだけ使う。
- `origin/HEAD` が取れないときは止め、`git remote set-head` で補わない。
- fetch の引数は `origin` だけ。prune、tags、depth、タイムアウト、hook の無効化はしない。
- 現在ブランチが既定ブランチでなく、ローカル既定ブランチを fast-forward できないときは、その ref を残して detached checkout する。
- ワーカー判定は `ICHY_MODE_SUBAGENT=1` だけ。スクリプトに引数は無い。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | ローカル origin、`main` が遅れている | fast-forward。再実行は already-aligned |
| AC-002 | integration | すでに先端。別ブランチが同じコミット | already-aligned。ブランチと mtime 不変 |
| AC-003 | integration | git でないディレクトリ | exit 1 `not a git repository` |
| AC-004 | integration | origin 無し | exit 1 `origin is missing` |
| AC-005 | integration | origin のパスが無い | exit 1 `fetch failed`。remote ref 不変 |
| AC-006 | integration | 未ステージ、ステージ済み、未追跡。`.pistack` だけは除く | exit 1 `uncommitted changes`。内容不変 |
| AC-007 | integration | 既定ブランチが先行、または分岐 | exit 1 `cannot fast-forward`。ref 不変 |
| AC-008 | integration | 別ブランチ。ローカル既定は FF 可能 | checkout。別ブランチの ref は残る |
| AC-009 | integration | 別ブランチ。ローカル既定は FF 不可 | detached checkout。両方の ref は残る |
| AC-010 | integration | ローカル既定ブランチが無い | 既定ブランチを作って checkout |
| AC-011 | integration | `ICHY_MODE_SUBAGENT=1` | fetch しない |
| AC-012 | integration | SKILL と README の文言、HOSTS と dispatch に名前が無い | 手順と停止の固定文字列がある |
| AC-013 | integration | `origin/HEAD` が無い | exit 1 `origin/HEAD is missing` |
| AC-014 | integration | 無視ファイルのみ | already-aligned |
| AC-015 | integration | 余分な引数、`-h` | exit 2 / exit 0 |
| AC-016 | integration | コミットの無い既定ブランチ | fast-forward |
| AC-017 | integration | 既定ブランチが遅れ、未追跡の `.pistack` が先端と衝突 | exit 1 `untracked file would be overwritten`。HEAD とファイルは不変 |
| AC-018 | integration | 無視ファイルが先端と同じパス | exit 1 `ignored file would be overwritten`。衝突しない無視ファイルは fast-forward |
| AC-019 | integration | 他 worktree、rebase の途中 | exit 1 `checkout blocked`。ref 不変 |
| AC-020 | integration | detached が先端と違う、または先端と一致 | `detached HEAD` / `already-aligned` |
| AC-021 | integration | 別ブランチから `.pistack` が衝突 | `checkout failed`。既定ブランチの oid は戻る |

- 自動化できない残余と理由: なし
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- なし。Q-001 は fetch のあと `origin/HEAD` に合わせる。Q-002 は origin が無い、git リポジトリでない、fetch の失敗では止めて子を起動しない。Q-003 は未コミット、またはローカルコミットのため合わせられないときは止めて、子を起動せず、作業ツリーを動かさない。書いてない端は §6 の前提（現状維持）で閉じた。

## 9. 実装メモ

- 変更ファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md`、`README.md` の ichy-mode 節、`test/ichy-mode/test-fetch-origin.sh`、この SPEC。旧 SPEC は `status: superseded`。
- 検証コマンドと結果: `bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`、git 2.43.0）。SKILL または README から停止の文を外すと文言検査が exit 1。merge の失敗を成功扱いにすると pistack ff clash が落ちる。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。
- 残課題: なし
- 実装: クリーンな checkout は `git switch`。detached は `git switch --detach`。`git checkout -- <branch>` はパス指定になるので使わない。別ブランチにいてローカル既定ブランチを fast-forward できるときは、作業ツリーを動かす前に `git update-ref` でその ref だけを先端へ進める。この `update-ref` は、switch が成功したときだけ残し、失敗したら実行前の oid に戻す。先端が追跡されていない無視ファイルと同じパスを持つときは `ignored file would be overwritten` で止める。衝突しない無視ファイルは止めない。未追跡の `.pistack` とその配下だけは未コミットにしない。他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は `checkout blocked` で止める。detached で先端と一致しないときは `detached HEAD` で止める。一致するときは `already-aligned` のまま。既定ブランチ上で未追跡の `.pistack` が先端の同じパスを持つときは `untracked file would be overwritten` で止め、`cannot fast-forward` は履歴が先行または分岐のときだけ使う。fetch は `GIT_TERMINAL_PROMPT=0`。作業ツリーの無いリポジトリは `not a git repository` で止める。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-03 | 005 | 改版（2026-12-03-ichy-mode-origin-fetch-002-SPEC.md を置換）。無視ファイルの上書き、未追跡の `.pistack`、他 worktree と sequencer、detached、`update-ref` の戻しを要件に書いた。既定ブランチ上の `.pistack` 衝突は `untracked file would be overwritten` で止める。 |
