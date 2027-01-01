---
genre: "起動時の origin 同期"
slug: "origin-sync"
---

# 起動時の origin 同期

## ADR-001 起動時に fetch し、origin/HEAD の既定ブランチへ作業ツリーを合わせる

- id: ADR-001
- status: superseded
- superseded-by: ADR-015
- source: ichy-mode-origin-fetch D-001
- 背景: サブエージェントを動かす前の作業ツリーが origin の既定ブランチの先端と違うことがあり、古いソースで判断していた。
- 決定: 既定ブランチ（origin/HEAD）に作業ツリーを合わせる。`git fetch origin` はエージェントセッション ID（`CURSOR_SESSION_ID` または `PI_SESSION_ID`）ごとに、そのセッションで ichy-mode が初めて動くときだけ行う。同じ ID の再入時は fetch しない。取得スクリプト自体は未完了セッション判定・セッショントーク・サブエージェントの起動より前で、再開でも新規でも毎回実行する。ワーカーは自分では取得しない。3ホスト共通の手順とし、ホスト差分にはしない。
- 理由: 中央の最新を取り込んで古いソースで判断しないこと、後で non-fast-forward で詰まらないことが取得の意図である。同一エージェントセッション内の連続呼び出しで毎回 fetch する必要はない。
- 影響: `skills/ichy-mode/scripts/` に決定論的な取得スクリプトを置き、SKILL.md の手順・README の ichy-mode 節・回帰テストで固定する。`dispatch.sh` は変えない。

## ADR-002 取得に失敗したら止め、サブエージェントを起動しない

- id: ADR-002
- status: accepted
- source: ichy-mode-origin-fetch D-002
- 背景: 失敗時に続行すると、古いソースでサブエージェントが動く。
- 決定: origin が無い、git リポジトリでない、ネットワークが失敗したときは exit 1 で止める。
- 理由: 取得は前提であり、満たせないまま作業を始めない。
- 影響: 失敗は stderr 1行の固定文字列。作業ツリーと ref は動かさない。

## ADR-003 合わせられないときは止め、作業ツリーを動かさない

- id: ADR-003
- status: accepted
- source: ichy-mode-origin-fetch D-003 スクリプトの責務分離の見直し D-004
- 背景: 既定ブランチへの checkout は、未コミットの変更やローカルコミットを捨てうる。
- 決定: 未コミット（ステージ済み・追跡ファイルの変更・`.pistack/` 外の未追跡）があるとき、またはローカルコミットがあって合わせられないときは、何も動かさず exit 1。
- 理由: 捨てる操作を既定にしない。
- 影響: 停止条件が増えるたびに、`fetch-origin.sh` の先頭のコメントの列挙も更新する。

## ADR-004 未追跡の .pistack/ だけは dirty 判定から外す

- id: ADR-004
- status: superseded
- superseded-by: ADR-011
- source: ichy-mode-origin-fetch D-004
- 背景: `.pistack/` は無視してはならず、セッションファイルは未追跡のまま残る。取得は未完了セッション判定より前なので、セッションが1件でもあると必ず止まった。
- 決定: 未追跡のうち `.pistack/` とその配下だけを判定から外す。`.pistack/` 配下でもステージ済み・追跡ファイルの変更は止める。
- 理由: ツール自身が書くファイルで、ツール自身を止めてはならない。
- 影響: セッションファイルは checkout 後も残る。`.pistack/` の外の未追跡は従来どおり止める。

## ADR-005 先端が HEAD の祖先であるときは dirty でも止めない

- id: ADR-005
- status: accepted
- source: ichy-mode-origin-fetch D-005 fetch-originゲートの緩和 D-001 fetch-originゲートの緩和 D-002 fetch-originゲートの緩和 D-003
- 背景: 取り込むものが無いのに、進行中の未コミット差分だけでサブエージェントを起動できない状態になっていた。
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
- status: superseded
- superseded-by: ADR-016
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
- 背景: 同一 Cursor チャットで ichy-mode を再入するたびに `git fetch origin` が走り、レイテンシだけが積み上がっていた。サブエージェントは既に fetch しないが、PdM のゲートは毎回ネットワークしていた。
- 決定: `CURSOR_SESSION_ID` または `PI_SESSION_ID` が取れるとき、`$TMPDIR` のマーカーで「この ID で fetch 済み」を記録する。2 回目以降は `git fetch origin` を省略し、キャッシュされたリモート追跡 ref だけで合わせる判定を行う。fetch を省略して祖先側にいる成功の stdout は `session-cached` とする。ID が取れないときは毎回 fetch する。
- 理由: セッションの最初に一度リモートと握り合わせれば、同じエージェントセッションの連続呼び出しで毎回 fetch する必要はない。
- 影響: `fetch-origin.sh` と SKILL.md の origin 節・契約テスト。`ICHY_ORIGIN_FORCE_FETCH=1` で毎回 fetch に戻せる。

## ADR-010 クラウド環境では作業ブランチに留まり、既定ブランチを取り込む

- id: ADR-010
- status: accepted
- source: 決定的判断のツール化レビュー D-006
- 背景: クラウド環境（commit-mode が pr）は、環境が指定した作業ブランチで作業し、そのブランチを push して PR を作る。起動時の取得が既定ブランチへ checkout すると、以後の作業とコミットが作業ブランチから外れ、既定ブランチへ直接積まれうる。
- 決定: `scripts/commit-mode.sh` が `pr` のとき、現在ブランチが既定ブランチでなく先端が HEAD の祖先でないときは checkout しない。作業ブランチに留まり、先端をそのブランチへ取り込む。fast-forward できれば fast-forward（`fast-forward`）、できなければマージコミット（`merge`）。既定ブランチの ref は動かさない。衝突したら取り込みを取り消し、`merge conflict` で止める。`none` と、既定ブランチ上・detached・未コミット・sequencer 途中の扱いは従来どおり。commit-mode が判定できないときは `commit-mode failed` で止める。
- 理由: 取得の意図は最新の既定ブランチを取り込むことで、どのブランチで作業するかを変えることではない。クラウド環境のブランチ指定と両立させる。
- 影響: `fetch-origin.sh` は自分の位置から `scripts/commit-mode.sh` を呼ぶ（無いときは `none`）。stdout に `merge` が増える。契約テストは既定を `ICHY_COMMIT_MODE=none` に固定し、`pr` の経路を別に検証する。

## ADR-011 dirty 判定から外すのは、未追跡の .pistack/ と、`resolved` での追跡された ASK の未ステージの変更だけにする

- id: ADR-011
- status: superseded
- superseded-by: ADR-016
- source: 申し送りのメモをセッション完了のコミットに含める D-002
- 背景: 引き継ぎの ASK が完了コミットで追跡ファイルになると、あとで回答や `abandoned` を書いた変更が作業ツリーに残る。ADR-004 は追跡ファイルの変更をすべて止めるので、origin が進むと `uncommitted changes` で止まった（レビューで再現）。
- 決定: 未追跡の `.pistack/` とその配下は、これまでどおり判定から外す。加えて commit-mode が `resolved` のときだけ、追跡された `.pistack/sessions/*-ASK.md` の未ステージの変更を外す。ステージ済み、ほかの追跡ファイルの変更、`.pistack/` 外の未追跡は止める。`pr` と `none` は変えない。
- 理由: 取得は未完了セッションの判定より前なので、止まると次の依頼でサブエージェントを起動できない。先端が同じ ASK を変えているときは git が拒むので、緩めても上書きしない。
- 影響: 先端が同じ ASK を変えているときは `checkout failed` で止まり、作業ツリーと ref は動かない。

## ADR-012 origin/HEAD が欠落しているときだけ `git remote set-head origin -a` で設定して続ける

- id: ADR-012
- status: accepted
- source: origin-head-欠落時の自動復旧 D-001
- 背景: クラウド環境ではリポジトリの取得時に `refs/remotes/origin/HEAD` が作られず、起動直後の取得が `origin/HEAD is missing` で止まった。
- 決定: origin/HEAD がシンボリック ref としても通常の ref としても無いときだけ、`git remote set-head origin -a` を1回実行して解決し直す。解決できなければ従来どおり止め、作業ツリーを動かさない。fetch を省略する経路でも同じにする。
- 理由: `set-head -a` は origin に問い合わせるので、既定ブランチの名前を誤らない。`main` などを推測する案は、誤る可能性があるので却下した。既にある origin/HEAD を書き換えると利用者の設定を壊すので、欠落時に限る。
- 影響: 出力と停止の文言は変わらない。欠落時だけ問い合わせが1回増える。壊れた origin/HEAD は自動で直さず、止まる。

## ADR-013 .pistack/ の追跡は pistack 側の .pistack/.gitignore で制御し、起動時に作ってコミットする

- id: ADR-013
- status: accepted
- source: 未追跡データを-.pistack-tmp-に移し-gitignore-を自動作成 D-002
- 背景: 実行データが増えるたびに、利用側のルート .gitignore に行を足していた。
- 決定: .pistack/.gitignore（内容は tmp/）が無ければ起動時のレイアウトの後始末（手元では `pistack-layout.sh`、クラウドでは `fetch-origin.sh` 経由）が作り、commit-mode に関係なくそのファイルだけをコミットする（プッシュしない）。.pistack が親の設定で無視されていれば、ファイルは作るが Git 操作はしない。ルート .gitignore の .pistack/claims/・.pistack/runs/・.pistack/db/ の行は消す。
- 理由: .pistack/ 配下の Git 管理は pistack がコントロールする方針である。全体を管理外にしたい利用者は、自分でルート .gitignore に .pistack/ を書くので、その場合に勝手にコミットしない。
- 影響: 既にある .pistack/.gitignore は書き換えない。作成や移動に失敗しても起動は止めず、通知だけにする（開始を止めるほどの前提ではない）。2台がそれぞれ自動コミットすると分岐し、利用者の rebase が要る。

## ADR-014 origin に合わせる前に追跡された claim を退避し、合わせた後に手元を優先して戻す

- id: ADR-014
- status: accepted
- source: 未追跡データを-.pistack-tmp-に移し-gitignore-を自動作成 D-005
- 背景: claim を追跡すると未コミットの変更が常に残り、起動時の origin 合わせが止まりうる。
- 決定: 先端と blob が違う claim だけを、取得ロックを取ってから退避し、合わせた後に手元を優先して戻す。
- 理由: 判定から外すだけでは、手元で消した claim が fast-forward で黙って復活し、手元と先端の両方が変えた claim では git が拒んで止まる。git stash は利用者や夜間実行の退避に混ざり、skip-worktree は先端が消した場合と本物のマージで手元を守れない。
- 影響: ステージの状態は保たず内容だけを保つ。中断時は claim に加えて、開始したマージと進めた ref も戻す必要がある。

## ADR-015 origin の取得と作業ツリーの合わせ込みはクラウド環境だけで行う

- id: ADR-015
- status: accepted
- source: 手元の環境では-origin-を取得しない D-001
- 背景: ichy-mode の起動時の git fetch と合わせ込みが、手元の開発環境でサンドボックスを有効に使う妨げになる。
- 決定: scripts/commit-mode.sh が `pr` のときだけ、起動時に origin を取得して作業ツリーを origin/HEAD の先端に合わせる。fetch はエージェントセッション ID ごとに初回だけ行う（ADR-009）。取得は未完了セッション判定・セッショントーク・サブエージェントの起動より前で、ワーカーは取得しない。`resolved`、`none`、commit-mode.sh が無いときは、fetch、set-head、merge、switch とその停止条件を行わず、`fetch-origin: skipped` で exit 0 とする。手元の git pull はユーザが行う。
- 理由: 開発環境でサンドボックスを有効に使うため。利用者の開発環境で最新を取り込む責任は、利用者自身が持つ。
- 影響: 手元では、遅れたブランチ、未コミット、origin への不達、detached、origin や origin/HEAD の欠落、merge の途中でも止まらず、古いソースで作業しうる。このジャンルの取得、停止条件、合わせ込みの ADR（ADR-002、003、005、006、008、009、010、012、014）はクラウド環境だけに適用される。ADR-006 の git switch の経路は無い。ADR-010 の `none` は従来どおりという記述は、この決定に置き換わる。.pistack/.gitignore の作成と1コミット（ADR-013）は手元でも続く。

## ADR-016 手元だけが使っていた取り込みの経路は削除する

- id: ADR-016
- status: accepted
- source: 手元の環境では-origin-を取得しない D-002
- 背景: 手元で取り込みをしなくなり、手元だけが通る処理に呼び出し元が無くなった。
- 決定: 別ブランチから既定ブランチへの checkout、他 worktree の確認、既定ブランチの ref の更新と巻き戻し、`resolved` の追跡された ASK を未コミットに数えない例外は削除する。クラウド環境では、rebase / merge / cherry-pick の途中なら先端が祖先でも先に止め、未追跡の .pistack/ とその配下は未コミットの判定から外す。commit-mode の判定は origin の確認より前に置く。
- 理由: 使うのは手元だけだった。削除すれば、手元が ref と作業ツリーを動かす経路が残らない。
- 影響: クラウド環境の取り込みの振る舞いは変わらない。

## ADR-017 起動時に環境を判定し、`fetch-origin.sh` はクラウド環境だけで呼ぶ

- id: ADR-017
- status: accepted
- source: origin-の取得の案内を正確にする D-001
- 背景: origin の取得はクラウド環境（commit-mode が `pr`）だけで行う決定（ADR-015）があるのに、起動時の手順は `fetch-origin.sh` を常に呼んでいた。手元でも「origin の取得を行います」と案内しうる状態で紛らわしかった。
- 決定: PdM は起動直後に `scripts/commit-mode.sh` を判定し、`pr` なら `fetch-origin.sh`、それ以外（`resolved` / `none` / スクリプト無し）ならレイアウトの後始末だけを呼ぶ。手元では origin の取得を案内しない。
- 理由: 案内の文言を環境で言い分けるだけでは、PdM が不要な `fetch-origin.sh` を呼び続ける。
- 影響: SKILL.md、`shared/hosts.md`、`docs/layout.md` / `docs/layout.en.md` の手順が変わり、文言テストで固定した。`fetch-origin.sh` の手元向け契約（`fetch-origin: skipped` で exit 0）は ADR-015 と既存の契約テストのため残し、手元経路の削除（`pr` 専用化）は却下した。

## ADR-018 レイアウトの後始末を `pistack-layout.sh` に分け、手元でも起動時に呼ぶ

- id: ADR-018
- status: accepted
- source: origin-の取得の案内を正確にする D-002
- 背景: `.pistack/.gitignore` の作成・1コミットと旧 `.pistack/{runs,db}` の移動は `fetch-origin.sh` に同居し、環境にかかわらず行われていた。呼び出しをやめるだけだと手元でこれが失われる。
- 決定: 後始末を別スクリプト `pistack-layout.sh` に分けて手元の起動時にも呼ぶ。手元の `fetch-origin.sh` はレイアウトをしない。
- 理由: 手元で今までどおり動くようにする。
- 影響: 共有ライブラリの通知の接頭辞を可変にした（手元は `pistack-layout:`、クラウドは `fetch-origin:` のまま）。新しい入口は `ICHY_MODE_SUBAGENT=1` を拒否し、シグナル時の後始末もテストする。

