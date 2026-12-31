---
genre: "テストリソースのロック"
slug: "resource-lock"
---

# テストリソースのロック

## ADR-001 テストリソースのロックは再入させず、取得ごとのトークンで持つ

- id: ADR-001
- status: accepted
- source: フェーズ1-sqlite-でロックと実績を管理する-テストリソースのロック D-001
- 背景: Cursor と Claude Code のサブエージェントは、セッション ID とエージェント pid が親と同じになる。
- 決定: 排他はトークン単位にし、同じ持ち主の2回目の取得も待たせる。解放と heartbeat はトークンで行う。既存 claim の claim_is_ours は使わない。
- 理由: claim の「自分のもの」判定を使うと、並行するサブエージェントどうしが互いのロックを自分のものとみなすため。
- 影響: 取得したシェルがトークンを保持して解放する。同じ実行で2つ以上のリソースが要るときは全体ロックを1つ取る（1つずつ取ると待ち合う）。

## ADR-002 ロックの持ち主は --pid で手順のシェルにできるようにする

- id: ADR-002
- status: accepted
- source: フェーズ1-sqlite-でロックと実績を管理する-テストリソースのロック D-002
- 背景: テストはサブエージェントが実行し、サブエージェントはエージェントと同じプロセスの中で動くことがある。
- 決定: 手順は --pid "$$" を渡し、省略時だけエージェントの pid を記録する。同じホストは pid の生死、pid が空なら heartbeat と TTL で失効を決める。
- 理由: 持ち主が常にエージェントの pid だと、サブエージェントが落ちても pid が生きていて解放されないため。
- 影響: 手順は取得・テスト・解放を1回のシェル呼び出しにまとめ、EXIT trap で解放する。pid の再利用で死んだ持ち主が生きて見える場合は、待ちの上限で終わる。

## ADR-003 DB 全体を握らず、短いトランザクションで行を管理する

- id: ADR-003
- status: accepted
- source: フェーズ1-sqlite-でロックと実績を管理する-テストリソースのロック D-003 sqlite-ロックの-wal-とロック待ちの設定を確認する D-001
- 背景: 名前ごとのロックと全体ロックを SQLite で表し、失効は pid の生死で決める。
- 決定: BEGIN IMMEDIATE は取得の判定・失効行の削除・挿入の間だけ張る。失効判定は bash で行い、削除は token と heartbeat_at の一致を条件にする。WAL は使わない。
- 理由: トランザクションを張ったままテストすると DB 全体が1つのロックになる。pid の生死は SQL から見られない。短いトランザクションだけなので WAL の利点は無く、付随ファイルが増える。
- 影響: 判定後に取り直された行や更新された行を消さない。 WAL を使わないことは実装後に確認し、ユーザが確定した。`test/ichy-mode/test-resource-lock.sh` が `journal_mode` が `delete` であることと `-wal` / `-shm` が無いことを固定する。フェーズ2の統計用 DB には及ばない。

## ADR-004 linked worktree は主作業ツリーの DB を共有する

- id: ADR-004
- status: accepted
- source: フェーズ1-sqlite-でロックと実績を管理する-テストリソースのロック D-004
- 背景: arena の候補は別々の worktree で並列に動く。
- 決定: DB は <プロジェクト>/.pistack/db/locks.db。linked worktree では主作業ツリーの対応ディレクトリを使い、無ければ作る（途中が symlink か非ディレクトリなら失敗）。
- 理由: 現在のディレクトリに固定すると、同じテスト DB を使う候補どうしが互いに見えないため。無いディレクトリを作るのは、ブランチで足したパッケージでは取得できずテストを実行できないため。
- 影響: 主作業ツリー側にディレクトリができる。.pistack/db は退避と綺麗さの判定から外す。

## ADR-005 主作業ツリーに作るプロジェクトのディレクトリは呼び出し元の umask で作る

- id: ADR-005
- status: accepted
- source: フェーズ1-sqlite-でロックと実績を管理する-テストリソースのロック D-005
- 背景: スクリプトは全体を umask 077 で動かすので、主作業ツリーに作る途中の階層まで 0700 になった。
- 決定: その mkdir だけを呼び出し元の umask で実行する。.pistack/db は 0700、locks.db は 0600 のままにする。
- 理由: git は既存ディレクトリの権限を変えないので、merge 後も 0700 が残り、別ユーザのコンテナや Web サーバがソースを読めなくなるため。
- 影響: テストは umask 022 / 027 での権限を確かめる。

## ADR-006 DB はプロジェクトごとに置き、.pistack/db/ にまとめる

- id: ADR-006
- status: superseded
- superseded-by: ADR-007
- source: フェーズ1-sqlite-でロックと実績を管理する-テストリソースのロック D-006
- 背景: ロックの DB の置き場所を決める。今後、統計用の DB などが増える想定がある。
- 決定: プロジェクトごとの .pistack/db/locks.db に置き、ホスト名とリソース名をキーにする。
- 理由: 今後の DB ファイルの増加を見込んで db ディレクトリを用意する。別ホストならテスト DB も別の前提でよいので、ロックはホストごとに管理できる。
- 影響: 別ホストの行は競合とみなさず、削除もしない。.gitignore と退避の除外に db を含める。

## ADR-007 DB は .pistack/tmp/db に置く

- id: ADR-007
- status: accepted
- source: 未追跡データを-.pistack-tmp-に移し-gitignore-を自動作成 D-001
- 背景: claims/、runs/、db/ はすべてルート .gitignore で無視されていた。pistack が .pistack/ 配下の追跡を制御する方針になり、Git 管理下に置かない実行データを .pistack/tmp/ 配下へ集めることになった。
- 決定: プロジェクトごとのテストリソースのロック DB は <プロジェクト>/.pistack/tmp/db/locks.db に置く。linked worktree では主作業ツリーの対応ディレクトリを使い、無ければ作る。
- 理由: 実行データは .pistack/tmp/ 配下に置くという決定に従う。.pistack/tmp/ は .pistack/.gitignore で無視される。
- 影響: 主作業ツリー側に .pistack/tmp/db ディレクトリができる。旧 .pistack/db は ichy-mode の起動時に .pistack/tmp/db へ移す。

## ADR-008 実績はロックと同じ DB の新しい表に置く

- id: ADR-008
- status: superseded
- superseded-by: ADR-012
- source: フェーズ2-sqlite-でロックと実績を管理する-実績の蓄積と統計 D-001
- 背景: ロック用の SQLite があり、依頼はその同じ DB に対応実績を貯めて統計を見ることだった。
- 決定: 別の `stats.db` を作らず、`.pistack/tmp/db/locks.db` に表 `runs` を足す。ファイル名は変えない。DB の共通処理は `db-lib.sh` に切り出してロックと共用する。
- 理由: 依頼が「同じ DB」であり、ファイル名の改名は移行が要る。
- 影響: ロックの CLI と文言は不変で、既存のロックのテストは変更なしで通る。`runs` のある DB でロックの取得と解放ができる。cleanup は DB を消さない。

## ADR-009 DB は WAL にしない

- id: ADR-009
- status: accepted
- source: フェーズ2-sqlite-でロックと実績を管理する-実績の蓄積と統計 D-002
- 背景: 同じ DB に、並行する起動の書き込みが加わる。
- 決定: journal_mode は変えず、短いトランザクションと busy timeout 5000ms で扱う。
- 理由: journal_mode を変えると、ロックのテストに反する。
- 影響: 20件の並行 `start` で行が失われないことをテストで確かめた。

## ADR-010 起動1回につき1行を、開始時に作り終了時に更新する

- id: ADR-010
- status: accepted
- source: フェーズ2-sqlite-でロックと実績を管理する-実績の蓄積と統計 D-003
- 背景: 記録の時点には、起動ごと、セッション完了ごと、両方の案があった。レビュー結果の元になる REVIEW は cleanup で消える。
- 決定: `start` で INSERT し、`finish` で UPDATE する。レビューの判定と指摘数は `finish` のときに取り込む。cleanup の直前のまとめ記録はしない。
- 理由: ユーザが起動ごとを選んだ。直前のまとめ記録では、途中で止まった起動が残らない。後から REVIEW を読む方式は、ファイルが消えるので使えない。
- 影響: 終了処理の前に死んだ起動は「未終了」で残る。PdM が自分で行ったステップは数えないので、最後のレビューを PdM が行うと完了に数えないことがある。

## ADR-011 トークン数と料金は記録しない

- id: ADR-011
- status: accepted
- source: フェーズ2-sqlite-でロックと実績を管理する-実績の蓄積と統計 D-005
- 背景: 効率を把握する情報の候補だった。
- 決定: effort、終了の種類、重要度別の指摘数などは残し、トークン数と料金は記録しない。
- 理由: `dispatch.sh` の `--mode text` の出力に含まれず、出力形式を変えると要約の受け渡しに影響する。
- 影響: 統計の効率指標は件数、時間、結果、レビュー指摘に限る。

## ADR-012 ロックは locks.db、実行実績は stats.db に分ける

- id: ADR-012
- status: accepted
- source: ロックと実績dbの分離 D-001
- 背景: `locks` 表と `runs` 表が同じ `locks.db` に同居し、責務が分かれていなかった。
- 決定: ロックは `.pistack/tmp/db/locks.db` の `locks` 表だけ、実績は `.pistack/tmp/db/stats.db` の `runs` 表だけに保存し、統計も `stats.db` から読む。
- 理由: ロックの管理と実行履歴の責務を分けるためである。
- 影響: 表の列と意味、CLI の引数、終了コード、`ICHY_RUN_RECORD=0` の契約は変えない。両方の DB に symlink の拒否と権限 600 を適用する。

## ADR-013 旧 locks.db の runs 表は、通常の操作の入口で自動で stats.db へ移して削除する

- id: ADR-013
- status: accepted
- source: ロックと実績dbの分離 D-002 ロックと実績dbの分離 D-003
- 背景: 旧版の `locks.db` に実行履歴が残っている環境がある。並行する記録とロック取得の安全性も保つ必要がある。
- 決定: `db-lib.sh` の `migrate_runs` が、`runs` 表があるときだけ `stats.db` を ATTACH し、`BEGIN IMMEDIATE` の中で表の作成、`INSERT OR IGNORE`、旧表の削除を行う。`run-record.sh` の各モードと `resource-lock.sh acquire` の入口で呼ぶ。別のプロセスが先に移行を終えた `no such table: main.runs` からも回復する。
- 理由: ユーザが、移行して旧表を削除すると確定した。空の `stats.db` から始める案はこれに反し、手動の移行スクリプトは通常の操作で分離されないので却下した。
- 影響: 行は失われず、`stats.db` にある同じ ID の行は壊さない。旧表が無ければ `stats.db` を作らない。12並列の混在起動のテストで確かめる。

