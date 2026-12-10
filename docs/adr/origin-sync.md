---
genre: "起動時の origin 同期"
slug: "origin-sync"
---

# 起動時の origin 同期

## ADR-001 起動時に fetch し、origin/HEAD の既定ブランチへ作業ツリーを合わせる

- id: ADR-001
- status: accepted
- source: ichy-mode-origin-fetch D-001
- 背景: 子を動かす前の作業ツリーが origin の既定ブランチの先端と違うことがあり、古いソースで判断していた。
- 決定: 既定ブランチ（origin/HEAD）に作業ツリーを合わせる。`git fetch origin` はエージェントセッション ID（`CURSOR_SESSION_ID` または `PI_SESSION_ID`）ごとに、そのセッションで ichy-mode が初めて動くときだけ行う。同じ ID の再入時は fetch しない。取得スクリプト自体は未完了セッション判定・序盤ゲート・子の起動より前で、再開でも新規でも毎回実行する。ワーカーは自分では取得しない。3ホスト共通の手順とし、ホスト差分にはしない。
- 理由: 中央の最新を取り込んで古いソースで判断しないこと、後で non-fast-forward で詰まらないことが取得の意図である。同一エージェントセッション内の連続呼び出しで毎回 fetch する必要はない。
- 影響: `skills/ichy-mode/scripts/` に決定論的な取得スクリプトを置き、SKILL.md の手順・README の ichy-mode 節・回帰テストで固定する。`dispatch.sh` は変えない。

## ADR-002 取得に失敗したら止め、子を起動しない

- id: ADR-002
- status: accepted
- source: ichy-mode-origin-fetch D-002
- 背景: 失敗時に続行すると、古いソースで子が動く。
- 決定: origin が無い、git リポジトリでない、ネットワークが失敗したときは exit 1 で止める。
- 理由: 取得は前提であり、満たせないまま作業を始めない。
- 影響: 失敗は stderr 1行の固定文字列。作業ツリーと ref は動かさない。

## ADR-003 合わせられないときは止め、作業ツリーを動かさない

- id: ADR-003
- status: accepted
- source: ichy-mode-origin-fetch D-003
- 背景: 既定ブランチへの checkout は、未コミットの変更やローカルコミットを捨てうる。
- 決定: 未コミット（ステージ済み・追跡ファイルの変更・`.pistack/` 外の未追跡）があるとき、またはローカルコミットがあって合わせられないときは、何も動かさず exit 1。
- 理由: 捨てる操作を既定にしない。
- 影響: 停止条件が増えるたびに、SKILL.md と README の停止条件の列挙も更新する。

## ADR-004 未追跡の .pistack/ だけは dirty 判定から外す

- id: ADR-004
- status: accepted
- source: ichy-mode-origin-fetch D-004
- 背景: `.pistack/` は無視してはならず、セッションファイルは未追跡のまま残る。取得は未完了セッション判定より前なので、セッションが1件でもあると必ず止まった。
- 決定: 未追跡のうち `.pistack/` とその配下だけを判定から外す。`.pistack/` 配下でもステージ済み・追跡ファイルの変更は止める。
- 理由: ツール自身が書くファイルで、ツール自身を止めてはならない。
- 影響: セッションファイルは checkout 後も残る。`.pistack/` の外の未追跡は従来どおり止める。

## ADR-005 先端が HEAD の祖先であるときは dirty でも止めない

- id: ADR-005
- status: accepted
- source: ichy-mode-origin-fetch D-005 fetch-originゲートの緩和 D-001 fetch-originゲートの緩和 D-002 fetch-originゲートの緩和 D-003
- 背景: 取り込むものが無いのに、進行中の未コミット差分だけで子を起動できない状態になっていた。
- 決定: 先端が HEAD の祖先であるとき（一致を含む）も、未コミットでも `already-aligned` で成功し、作業ツリーもローカルブランチの ref も動かさない。判定順は fetch → origin/HEAD → sequencer → 祖先なら成功（無視ファイルと他 worktree は見ない） → 未コミット → 移動 とする。
- 理由: 取得の意図は最新を取り込むこと。先端が HEAD の祖先であれば触る理由が無い。
- 影響: 早期成功は後続のガードを通らないため、順序そのものをテストで固定する。

## ADR-006 無視ファイルを上書きしうるときは成功扱いにしない

- id: ADR-006
- status: accepted
- source: ichy-mode-origin-fetch D-006 fetch-originゲートの緩和 D-003
- 背景: `git status --porcelain` は無視ファイルを見ないが、`git switch` は既定で無視ファイルを上書きする。上書きされると、内容はどの ref にも残らない。
- 決定: 先端のツリーが追跡されていない無視ファイルを上書きするときは、exit 1（`ignored file would be overwritten`）。`git switch` には `--no-overwrite-ignore` を渡し、`git merge --ff-only` の前にも同じ衝突検査をする。衝突検査は、先端が HEAD の祖先でない移動経路だけで行う。祖先なら `already-aligned` で戻るため検査しない。
- 理由: 成功扱いで利用者のファイルを消さない。衝突しない無視ファイルは止めない。
- 影響: 無視ファイルの衝突検査が fast-forward と checkout の両経路に入る。mtime と内容が実行前と同じことをテストで見る。

## ADR-007 ref は switch が成功してから進め、失敗したら戻す

- id: ADR-007
- status: accepted
- source: ichy-mode-origin-fetch D-007 fetch-originゲートの緩和 D-003
- 背景: 別ブランチにいるとき、ローカル既定ブランチを `git update-ref` で先に進め、そのあと `git switch` していた。switch が失敗すると exit 1 だが ref だけ先端に残り、他の worktree の HEAD がずれた。
- 決定: 他の worktree が既定ブランチを checkout しているとき、または rebase / merge / cherry-pick の途中のときは、ref も作業ツリーも動かさず exit 1。switch が成功したときだけ ref を進め、失敗したら実行前の oid に戻す。post-checkout の失敗でも作業ツリーを戻して再実行できる状態にする。他 worktree による停止は移動経路だけで判定し、sequencer は祖先でも常に先に止める。
- 理由: exit 1 のあとに副作用を残さない。失敗したら何も変わらないことを契約にする。
- 影響: worktree 一覧と sequencer の検出が取得の前提条件になる。停止の stderr は1行の固定文字列。

## ADR-008 detached で先端が祖先でないときは止める

- id: ADR-008
- status: accepted
- source: ichy-mode-origin-fetch D-008 fetch-originゲートの緩和 D-001
- 背景: HEAD が detached で先端が祖先でないとき、現在ブランチが無いのでローカルコミットを残す処理が働かず、既定ブランチへ checkout して exit 0 になっていた。どのブランチからも辿れないコミットは reflog だけに残る。
- 決定: detached で先端が祖先でないときは止める。祖先であるときは `already-aligned`。何も動かさず exit 1 とするのは、先端が祖先でないときだけである。
- 理由: 辿れないコミットを作らない。
- 影響: detached の扱いが停止条件に加わる。ローカルブランチ（`refs/heads`）のどれにもコミットが載らないことを、`git for-each-ref --contains ... refs/heads` でテストが見る。

## ADR-009 エージェントセッションごとの fetch は初回だけ

- id: ADR-009
- status: accepted
- source: ichy-mode-origin-fetch D-009
- 背景: 同一 Cursor チャットで ichy-mode を再入するたびに `git fetch origin` が走り、レイテンシだけが積み上がっていた。子は既に fetch しないが、PdM のゲートは毎回ネットワークしていた。
- 決定: `CURSOR_SESSION_ID` または `PI_SESSION_ID` が取れるとき、`$TMPDIR` のマーカーで「この ID で fetch 済み」を記録する。2 回目以降は `git fetch origin` を省略し、キャッシュされたリモート追跡 ref だけで合わせる判定を行う。fetch を省略して祖先側にいる成功の stdout は `session-cached` とする。ID が取れないときは毎回 fetch する。
- 理由: セッションの最初に一度リモートと握り合わせれば、同じエージェントセッションの連続呼び出しで毎回 fetch する必要はない。
- 影響: `fetch-origin.sh` と SKILL.md の origin 節・契約テスト。`ICHY_ORIGIN_FORCE_FETCH=1` で毎回 fetch に戻せる。


## ADR-010 クラウド環境では作業ブランチから離れず、先端をそのブランチへ取り込む

- id: ADR-010
- status: accepted
- source: 決定的判断のツール化レビュー X-001
- 背景: クラウド環境（Claude Code on the web、Cursor Cloud Agent）では、環境が指定した作業ブランチにコミットしてプッシュする。既定ブランチ以外にいて origin/HEAD が先に進んでいたとき、「クリーンな checkout で先端に合わせる」経路で既定ブランチへ切り替わり、作業ブランチから外れた。
- 決定: `CLAUDE_CODE_REMOTE=true`、または Cursor Cloud Agent（`CURSOR_AGENT` があり `CURSOR_CONVERSATION_ID` が `bc-` で始まる）で、現在ブランチが既定ブランチでなく、先端が HEAD の祖先でないときは、作業ブランチから離れない。HEAD が先端の祖先なら fast-forward（stdout `fast-forward`）、分岐していれば未コミットが無いときに `git merge --no-edit` で取り込む（stdout `merge`）。衝突したら merge を中止して `merge conflict` で止める。未コミット、無視ファイルの上書き、detached の停止は従来どおりである。手元環境の振る舞いは変えない。
- 理由: クラウドのコンテナは回収されると消えるので、作業ブランチを離れると、プッシュする先と PR が食い違う。既定ブランチの最新を取り込む意図は、作業ブランチへの取り込みでも満たせる。
- 影響: `fetch-origin.sh`、SKILL.md の「origin の取得」、契約テスト。判定の信号は `scripts/commit-mode.sh` が既定で `pr` を出す条件と同じで、`ICHY_COMMIT_MODE` の上書きは見ない。
