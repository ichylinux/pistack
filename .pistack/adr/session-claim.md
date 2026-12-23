---
genre: "セッションの排他（claim）"
slug: "session-claim"
---

# セッションの排他（claim）

## ADR-001 並列対策の範囲は「再開先の選択・採番の衝突防止・排他」のすべてとする

- id: ADR-001
- status: accepted
- source: セッションの並列状態管理 D-001
- 背景: 同じ作業ツリーで ichy-mode を複数端末から同時に動かすと、他端末が対応中のセッションを新しい実行が拾い、`new-{spec,review,ask}-file.sh` の max+1 採番が衝突し、cleanup が相手のセッションを消しうる。所有者の記録は無く、複数未完了のときは未コミット差分のヒューリスティックだけで1件を選んでいた。
- 決定: 再開選択（`pick-resume-session.sh` の busy）、採番ロック、cleanup の `SKIP [busy]` の3つを同時に入れる。
- 理由: ユーザ判断（再開選択だけ、または採番までに留める案ではなく、排他まで含める案を選択）。範囲で claim 基盤の形が変わるため、最初に全体を決めた。
- 影響: claim 判定を `skills/ichy-cleanup/scripts/claim.sh` の1か所に置き、pick・cleanup・acquire・採番が同じ分類（absent / own / held / stale）を共有する。

## ADR-002 生存判定は pid を近道に、heartbeat TTL 30分を基本にし、子の実行中は失効しても自動で奪わない

- id: ADR-002
- status: accepted
- source: セッションの並列状態管理 D-003
- 背景: 生存信号と TTL、失効時の自動奪取の有無で、誤奪取と永久ロックのどちらを許すかが決まる。
- 決定: 自分の claim（owner がセッション ID と一致、または同一ホストで pid が自分のエージェント pid）は own。同一ホストで pid が数値なら `kill -0` で判定し、死んでいれば `child_running` に関係なく stale。別ホストや pid 空は heartbeat で判定し、TTL 既定 1800 秒（`ICHY_CLAIM_TTL_SECONDS`）を超えても `child_running=1` なら held のまま。セッション ID は `CURSOR_SESSION_ID` を優先し、空のときだけ `PI_SESSION_ID` を見る。
- 理由: ユーザ判断（TTL 30分・自動奪取に、子の実行中マーカーによる保護を足す案を選択）。長い子の実行中に TTL 切れで奪われる誤奪取を避けつつ、同一ホストの死んだプロセスは pid で速く解放できる。
- 影響: 別ホストで子が実行中のまま落ちた claim は自動では外れず、`--steal` が要る。

## ADR-003 未完了がすべて他端末に握られているときは busy で止まり、子を起動しない

- id: ADR-003
- status: accepted
- source: セッションの並列状態管理 D-004
- 背景: 止まる / 選択肢に出す / no open session として未コミット変更に進む、で他端末の作業を拾う危険が変わる。
- 決定: `pick-resume-session.sh` は held を候補から外す。残りが0で元の未完了が1件以上なら `busy` 行と `busy<TAB><state><TAB><slug><TAB><path><TAB><host>:<owner>` を新しい順に出す（終了 0、claim は取らず、ディレクトリも作らない）。一部だけ空いていれば、空いた集合で従来の resume / choose を行う。
- 理由: ユーザ判断（busy として止まる案を選択）。他端末の作業を誤って拾わないことを優先した。
- 影響: 出力に第4の結果 `busy` が増えた。claim が無ければ既存結果は不変。

## ADR-004 名指しの明示指定でも held なら止め、奪うには `--steal` か `ICHY_SESSION_STEAL=1` を要求する

- id: ADR-004
- status: accepted
- source: セッションの並列状態管理 D-005
- 背景: パスやタイトルの名指しを奪取の意思表示とみなすか、別の上書き操作を要求するかの選択。
- 決定: `session-claim.sh acquire` / `run` は held なら busy 行を出して 0 以外で終わり、claim を変えない。`run` は command を実行しない。`--steal` または `ICHY_SESSION_STEAL=1` のときだけ自分の内容で置き換える。
- 理由: ユーザ判断。誤奪取を起こしにくくするため、名指しと奪取を別の操作にした。
- 影響: 解除手段を持たない案は採らなかったので、詰まった claim は常に `--steal` で外せる。

## ADR-005 所有者の表示は `pick-resume-session.sh` だけで出し、`list-open-sessions.sh` の3列契約は変えない

- id: ADR-005
- status: accepted
- source: セッションの並列状態管理 D-006
- 背景: 一覧と再開判断のどちらに所有者情報を足すかで、既存の出力契約とテストの更新範囲が変わる。
- 決定: busy 行にだけ `host:owner` を載せる。`list-open-sessions.sh` は3列のまま。
- 理由: ユーザ判断。既存契約を壊さず、変更範囲を再開判断に閉じるため。
- 影響: 既存の3列を読む利用者・テストは変更不要。

## ADR-007 cleanup は親の claim を他人のまま扱い、PdM が cleanup を渡す直前に release する

- id: ADR-007
- status: accepted
- source: セッションの並列状態管理 D-008
- 背景: pi では cleanup の子が別プロセス・別セッション ID で動くため、親 PdM の claim が held に見え、完了したセッションが常に `SKIP [busy]` になって消えなかった。Cursor の in-process Task はセッション ID を継承する前提なので own になり、ホストで結果が変わっていた。
- 決定: ichy-mode は cleanup ステップを子に渡す直前に `session-claim.sh release --slug <slug>` を実行し、そのステップの間は claim を持たない。ichy-cleanup 側にも「呼び出し元は release してから渡す」と書く。cleanup のコードに同一実行を渡す経路は作らない。
- 理由: 他端末のセッションを消さないという範囲の決定（D-001）を保つため、子から見た親 claim は他人のままにした。削除対象は完了済みなので、cleanup の間に作業中の保護は要らない。コードを増やさず手順とテストで閉じられる。
- 影響: release から削除までの短い窓に、他端末が同じ完了済みセッションを resume で拾える（未文書・未対処の low として残る）。

## ADR-008 待ち時間・TTL の環境変数が不正値のときは既定に戻して1行警告する

- id: ADR-008
- status: accepted
- source: セッションの並列状態管理 D-009
- 背景: 当初は `ICHY_CLAIM_TTL_SECONDS=abc` で `pick-resume-session.sh` が何も出さず終了 1、`ICHY_NUMBER_LOCK_TIMEOUT=0` で採番が失敗していた。
- 決定: TTL は 0 以上の整数でなければ 1800、採番ロックと取得ロックの待ちは 1 以上の整数でなければ 10 秒に戻し、stderr に1行警告する。
- 理由: 仕様の「〜の整数のときそれを使う」は、条件外なら既定を使うと読むのが自然で、設定ミス1つで再開判定全体が止まるのは過剰。
- 影響: 警告の接頭辞が `claim:` なので、どのスクリプトからの警告かは呼び出し元から分かりにくい。

## ADR-009 死んだロックの奪取は `<lockdir>.steal` の mkdir 守りの下でだけ行い、meta は動かさない

- id: ADR-009
- status: accepted
- source: セッションの並列状態管理 D-010
- 背景: 最初の修正は meta を rename して中身を確かめる方式だったが、meta が存在しない瞬間を作った。待機側はそれを「meta 無し + 2秒以上経過 = stale」と誤認し、8並列の反復で、タイムアウト・`numbering lock lost`・NNN 重複（SPEC の上書き）が再現した。
- 決定: 奪取は `<lockdir>.steal` を mkdir できた1プロセスだけが行い、守りの中で pid の死亡を再確認してからロックディレクトリごと消す。meta は `set -C` で排他作成し、所有者本人以外は消さない。守りが 10 秒より古ければ奪取者が死んだとみなして外す。release は自分の pid の meta を確かめてから消す。
- 理由: 「meta が無い」を復旧の根拠にしない形にしないと、窓は構造的に残る。mkdir の成否だけで復旧権を1人に決めれば、生きたロックの誤奪取と死んだ奪取者による永久ロックの両方を避けられる。
- 影響: 採番の並列テストは 10 ラウンド × 8 並列で安定して通る。取得直後に2秒以上止まった取得者が他人の meta を消しうる理論上の窓と、奪取の clear 失敗で空回りする経路が low として残る。
## ADR-010 `session-claim.sh run` は、シグナルの trap を claim の取得より前に設定し、書き込みの直前に取得済みの印を付ける

- id: ADR-010
- status: accepted
- source: 環境と負荷で落ちるテストを直す D-001
- 背景: `run` は claim を取得したあとで trap を設定していた。その間に INT か TERM が届くと、claim と取得ロックが残った。負荷でテストが落ちる原因の1つで、テストではなく本体の不具合だった。
- 決定: trap を取得の前に設定する。claim を書く直前に「取得済み」の印を付け、取得に失敗したら外す。後始末は、自分の pid の取得ロックを外してから、自分の claim だけを消す。
- 理由: テストの `timeout` を延ばすと、本体の不具合が隠れるだけである。取得が終わるまでシグナルを保留すると、ロック待ちのあいだ（既定10秒）止められない。印を書き込みの前に付ければ、書いた直後のシグナルでも後始末が claim を消せる。
- 影響: 取得の途中で止めても 130 / 143 で終わり、claim と取得ロックが残らず、コマンドも実行しない。取得に失敗したときは、他人の claim も、前からある自分の claim も消さない。`acquire` / `heartbeat` / `release` と `claim.sh` の動作は変わらない。

## ADR-011 `run` 自身はシグナルを終了コードとして記録し続け、claim の削除はシグナルを無視するサブシェルで行う

- id: ADR-011
- status: accepted
- source: 環境と負荷で落ちるテストを直す D-002
- 背景: 後始末には2つの要求がある。途中で2回目のシグナルが届いても claim を消し終えることと、届いたシグナルを 130 / 143 で返すことである。EXIT trap の実行中に、シグナルの trap が `exit` を呼ぶと、EXIT trap はもう走らず claim が残った。`run` 自身がシグナルを無視すると claim は消えるが、削除中に初めて届いたシグナルが捨てられ、コマンドの終了コードで終わった。
- 決定: 終了の経路を1つの関数に集め、`exit` の前に trap を「終了コードを記録するだけ」のものに替える。ロックと claim の削除は、`trap '' INT TERM` を先頭に置いた関数にしてサブシェルで動かす。サブシェルがシグナルを無視する前に止められたら、`run` 自身が同じ関数をやり直す。
- 理由: 記録する役（`run`）と、中断されない役（サブシェル）を分ければ、終了コードと後始末が両立する。`trap ''` は起動するコマンドにも引き継がれるので、プロセスグループ全体へのシグナルでも `rm` が死なない。`trap ':'` は引き継がれず、`rm` が死ぬ。
- 影響: claim がある間に届いたシグナルは 130 / 143 で返る。claim を消し終えて終了する間際のシグナルでは、まれにコマンドの終了コードになる。後始末のあとに trap を既定へ戻しても無くならない境目なので、受け入れた。サブシェルがグループ宛てのシグナルで止まると、標準エラーに `Terminated` が出ることがある。

## ADR-012 busy の一覧では保持中セッションを見せ、番号で選んだときだけ `--steal` で引き継ぐ

- id: ADR-012
- status: accepted
- source: オフィスから自宅への WIP 再開で busy になった問題
- 背景: 未完了がすべて held のとき、`pick-resume-session.sh` は `busy` を出すが、依頼なし一覧は `別の依頼を書く` と待機だけで、どのセッションが保持されているか分からず、端末を替えて続きを再開しづらかった。`.pistack/claims/` は git 管理外なので、コミットした作業ツリーとセッションファイルを引っ張っても、別マシンに残った claim は heartbeat または `child_running=1` で held のまま残りうる（ADR-002）。
- 決定: `request-menu.sh` の `busy` 状態では、`pick-resume-session.sh` の `busy` 行を `handoff` 種別の番号付き行として並べ、表示名に `host:owner` を含める。ユーザがその行を選んだときだけ、PdM は `session-claim.sh acquire --slug <slug> --steal` で claim を上書きし、依頼を `続き` としてそのセッションの再開フローに入る。
- 理由: 誤奪取を防ぐため自動 steal はしない（ADR-004）。保持元を明示したうえで、ユーザが番号を選んだ操作だけを奪取の意思表示とする。
- 影響: busy 時の番号表の例（振り返り・ADR の位置）は保持中件数でずれる。ASK の行は従来どおり `--steal` なしで acquire する。

