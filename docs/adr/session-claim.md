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

## ADR-006 採番ロックの pid は採番プロセス、claim の pid はシェル以外の祖先とする

- id: ADR-006
- status: accepted
- source: セッションの並列状態管理 D-007
- 背景: 同じ「pid」でも、ロックと claim では生存させたい寿命が違う。
- 決定: 採番ロック `claims/num-<slug>.lock` の pid は採番プロセス自身。claim の pid は親をたどって最初に見つかるシェル以外のプロセス（bash / sh / dash / ash / ksh / zsh / busybox を除く）。取れなければ空にして heartbeat 判定に落とす。
- 理由: 採番ロックにエージェント pid を書くと、採番プロセスが死んでもエージェントが生きている限りロックが残る。逆に claim はコマンドのシェルが終わったあとも生き続ける必要がある。
- 影響: 同一ホストで死んだ採番ロックは奪える。別ホストのロックは pid が死んでいても奪わず、待ち（既定 10 秒、`ICHY_NUMBER_LOCK_TIMEOUT`）でタイムアウトする。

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

## ADR-010 子から見た親 claim の扱い（review 子の pick が自分のセッションで busy になる件）は現状維持とする

- id: ADR-010
- status: accepted
- source: セッションの並列状態管理 D-011
- 背景: pi では ichy-review の子が対象の名指し無しで `pick-resume-session.sh` を使うと、親の claim（`child_running=1`）を他人と判定し、唯一の未完了でも busy で何もせず終わる。Cursor ではセッション ID の継承で own になる前提なので、ホストで結果が変わる。
- 決定: コードも文書も変えない。
- 理由: ASK のどの回答もこの扱いを決めておらず、3つの修正案（子の経路から pick を外す / pick に同一実行の owner・pid を渡す / `child_running=1` を区別して子に返す）はいずれも振る舞いの変更で、判断を要する。PdM が対象を名指しする通常経路では実害が出ない。
- 影響: 名指しなしで子が未完了を探す経路は pi では塞がったまま。扱うときは3案から選ぶ質問を ASK に足してから決める。

## ADR-011 ロック待ちのポーリングは 50ms にし、`sleep 0.05` が使えないプロセスでは `sleep 1` に落とす

- id: ADR-011
- status: accepted
- source: verify.sh-高速化 D-001
- 背景: `./scripts/verify.sh` は warm 計測で 4 分 6 秒かかっていた。主因の一つは、`claim.sh` の `claim_mutex_acquire` が 1 秒固定でポーリングし、それがロック競合テスト（8 並列 × 複数ラウンド）で掛け算になることだった。
- 決定: 待ちは `claim_mutex_acquire` の 1 箇所に置いたまま、初回に `sleep 0.05` を試し、成功したらそのプロセスでは以降 50ms で待つ。失敗したらそのプロセスでは以降 `sleep 1` で待つ。ポーリング間隔の新しい環境変数は足さない。`ICHY_CLAIM_LOCK_TIMEOUT` / `ICHY_NUMBER_LOCK_TIMEOUT` の意味（1 以上の整数、それ以外は既定 10 秒と警告）は変えない。
- 理由: ユーザ判断（目標時間ではなく「見つけたものはすべて」直す。ロック競合はポーリング短縮とラウンド削減の両方を選択）。
- 影響: verify 全体は実装時点で約 2 分 12 秒になった。`sleep` が端数を受け付けないホストでは従来どおり 1 秒ポーリングで動く（このホストでの確認は `sleep` の関数差し替えだけ）。

## ADR-012 50ms 経路の期限はミリ秒の実時間と 50ms の回数で判定し、`EPOCHREALTIME` は bash 5 以上でだけ読む

- id: ADR-012
- status: accepted
- source: verify.sh-高速化 D-004 verify.sh-高速化 D-007
- 背景: D-004 の `timeout + 1` は最大約 1 秒の超過を生み、SPEC の期限の意味と合わなかった。実時間のミリ秒判定に変えた最初の修正は `EPOCHREALTIME` を無条件に読み、bash 3.2/4 では環境から渡った定数を時計として使うため、生きたロックに対して待ちが終わらない回帰になった（docker の bash:3.2.57 で再現）。
- 決定: 50ms 経路は、ミリ秒時計（bash 5 以上の `EPOCHREALTIME`、無ければ `date +%s%N`）で `now_ms - start_ms >= timeout * 1000`、または sleep した 50ms の回数で `slices * 50 >= timeout * 1000` に達したら切る。ミリ秒時計が無ければ `now - start >= timeout + 1` か回数の上限で切る。`sleep 1` 経路は `now - start >= timeout` のまま。上限はレビュー案の整数秒ではなく、50ms の回数にした。
- 理由: 実待ちを timeout 秒以上かつ超過を小さく保つため。回数の上限は時計が止まっても必ず止まり、毎回の `date` の fork も要らない。`EPOCHREALTIME` は bash 5 未満では特殊変数ではなく、環境から入る値を信用しない（D-005 と同じ原則）。回帰の修正を fix の範囲に入れたのはユーザ判断（ASK 003 Q-001）。
- 影響: 期限の超過はおおむね `sleep 0.05` の 1 回分と 1 周の処理時間。`test-session-claim.sh` に止まった時計の 2 ケース（環境の `EPOCHREALTIME`、unset して入れた定数）と、端数を揃えた最小待ち 2 ケース（1000ms 以上 1500ms 未満）を足した。所要時間は約 14 秒。

### 経緯

当初は 50ms 経路の期限を整数秒の `now - start >= timeout + 1` にした。`now - start >= timeout` のままでは実待ちが `(timeout-1, timeout]` 秒になり、`timeout=1` が 0.08〜0.13 秒で `lock timed out` になったため。この形は実待ちが最大で約 timeout+1 秒になり、2026-12-08 の REVIEW で「指定秒数より最大 1 秒長く待つ」と指摘されたので、ミリ秒の実時間と 50ms の回数で判定する形に置き換えた。

## ADR-013 `CLAIM_MUTEX_POLL` は読み込み時に初期化し、環境の値を使わない

- id: ADR-013
- status: accepted
- source: verify.sh-高速化 D-005
- 背景: 探った結果を覚える変数 `CLAIM_MUTEX_POLL` を初期化していなかったため、親が export した値でプローブを飛ばしていた。`0.05` が渡り `sleep 0.05` が失敗するホストでは、`sleep` の失敗を無視して待たずにループし、期限まで CPU を回す。
- 決定: `claim.sh` の読み込み時に `CLAIM_MUTEX_POLL=""`（export しない）で初期化する。
- 理由: 新しい環境変数は足さず、ポーリングの成否はプロセス内に閉じるという設計方針に反して、事実上の設定用環境変数になっていたため。
- 影響: 値は環境から入らなくなった。ただし環境から来た変数の export 属性は残り、探った値が子プロセスに渡る（`claim.sh` を読む子は再初期化するので動作への影響は無い。申し送り参照）。

