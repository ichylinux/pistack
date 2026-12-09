---
genre: "pistack タイトル拡張"
slug: "title"
---

# pistack タイトル拡張

## ADR-001 IO は node:fs の default export のプロパティ経由で呼ぶ

- id: ADR-001
- status: accepted
- source: github-actions-verify-失敗 D-001
- 背景: CI の `verify` と `verify-bash32` が、`PISTACK_TITLE_IO_COUNT=1` の同じ3断言（tick が状態パスを stat したこと、mtime 変化を1回だけ読んだこと）で落ちていた。ファイルが無い 250ms のあいだ stat カウンタが 0 のままで、タイトル自体は更新されていた。
- 決定: `extensions/pistack-title.ts` の `statSync` / `readFileSync` / `realpathSync` を `import fs from "node:fs"` のプロパティ経由にする。テストの断言・数え方・tick 間隔・キャッシュ条件は変えない。
- 理由: node 22.23.5 の `mock.method(fs, ...)` は default import のプロパティだけを差し替え、名前付き import と `import * as` の束縛は元の関数のままである。失敗断言の削除・弱体化は依頼で禁止され、ハーネスを `mock.module` へ変える案は CI が今数えている方式を捨てる。
- 影響: 変更は拡張1ファイル。観測面（stat する、realpath を呼ばない、無いファイルは読まない、変化につき1回読む）とタイミングは不変。

## ADR-002 size だけの変化は新規断言せず、mtime と size をキャッシュキーにし続ける

- id: ADR-002
- status: accepted
- source: github-actions-verify-失敗 D-002
- 背景: 拡張は mtime と size の両方をキャッシュキーにしている。size だけ変わるケースの断言は無い。
- 決定: 新規の size だけのケースを足さない。既存の mtime 変化の断言と実装を維持する。
- 理由: 変わった観測面はハーネスのカウンタが tick の IO を数えることだけで、キャッシュ条件は変えていない。断言を増やすと依頼の範囲を超えてテストの意味が広がる。
- 影響: テストファイルは未変更。実装は mtime と size の両方を見たまま。

## ADR-003 子のタイトル値は状態ファイル経由にし、子の実行中だけ表示する

- id: ADR-003
- status: accepted
- source: subagent-model-display D-002
- 背景: 拡張は bash の出力を解析できない。dispatch の stderr を読む案は成立しない。
- 決定: `dispatch.sh` が状態ファイル（skill / label / 期限）を書き、拡張が読む。これは ichy-mode の子の値を出すときだけである。子の終了時に削除し、タイトルを親の直近のスキルとモデルに戻す。`--dry-run` では書かない。子の失敗・タイムアウト・シグナルでも消す。
- 理由: ファイルなら拡張から読める。寿命を子の実行中に限れば、終了後に古い表示が残らない。
- 影響: 状態ファイルは `/tmp/pistack-subagent-title-<key>`。書き込みは一時ファイル + rename にする。親のタイトルの値は状態ファイルを使わず ctx から組む（ADR-008）。

## ADR-004 key はリポジトリ実パスと親セッション id。拡張は ctx から id を取る

- id: ADR-004
- status: accepted
- source: subagent-model-display D-003
- 背景: 最初の実装は dispatch も拡張も `process.env.PI_SESSION_ID` を読んでいたが、pi はこの変数を LLM 向け bash / powershell ツールの子プロセスにだけ注入し、pi 本体の `process.env` には入れない。そのため実ホストでは key が一致せず、タイトルは動かなかった。
- 決定: key はリポジトリルートの実パスと親セッション id（空なら親 cwd の実パス）。拡張は `ctx.sessionManager.getSessionId()` を使い、環境変数は ctx から取れないときの上書きにだけ使う。dispatch は bash ツールが子に注入する `PI_SESSION_ID` を読む。
- 理由: 両側が同じ値を再現できる経路でなければならない。
- 影響: この一致は bash ツールが `PI_SESSION_ID` を子に注入する構成が前提。`exposeSessionEnvironment: false` で bash ツールを作り直す構成ではタイトルは出ない。

### 経緯

最初は dispatch も拡張も環境変数 `PI_SESSION_ID` を読んだが、拡張の `process.env` には入らず key が一致しなかった。拡張を `ctx.sessionManager.getSessionId()` に変えた。

## ADR-005 期限は固定値ではなく、起動ごとの timeout + 余裕にする

- id: ADR-005
- status: accepted
- source: subagent-model-display D-004
- 背景: 古さ判定が固定6時間で、`--timeout 28800` のような実行では子が動いているのに表示が消えた。
- 決定: 状態ファイルの3行目に期限（epoch 秒）を書き、拡張は期限を mtime より優先する。期限が未来なら古い mtime でも維持し、期限が過去なら新しい mtime でも解除する。期限の無い旧形式は更新から6時間で無視する。
- 理由: 子の実行中だけ表示することを timeout に紐づける。
- 影響: SIGKILL で残ったファイルも期限切れで無視される。

## ADR-006 制御文字を落とし、所有者が自分でないファイルは読まない

- id: ADR-006
- status: accepted
- source: subagent-model-display D-005
- 背景: 状態ファイルのパスはリポジトリ実パスとセッション id から推測でき、同一マシンの別ユーザーが先に作れる。sticky bit は削除を防ぐが作成は防がない。
- 決定: タイトルに使う前に制御文字を落とす。所有者が自分でないファイルは読まない。書き込みは一時ファイル + rename にする。
- 理由: タイトルに任意の制御シーケンスを差し込ませない。
- 影響: 拒否経路（所有者違い）と許可経路の両方をテストで固定する。

## ADR-007 無関係な既存のテスト失敗は wontfix とし、この変更に混ぜない

- id: ADR-007
- status: accepted
- source: ループ後の振り返り D-005
- 背景: `ticks stat the state path`、`the first mtime change is read once`、`the next mtime change is read once` の3件が node v22.23.5 で落ちた。`test/tooling/test-pistack-title.sh` と `extensions/pistack-title.ts` の `git diff` は空で、クリーンな `19d2be5` でも同じ3件、exit 1 だった。
- 決定: その3件はこの変更では直さない。`verify.sh` を exit 0 にする作業は別に扱う。`test-session-cleanup.sh` は exit 0 を保ち、`verify.sh` は exit 1 のままとする。
- 理由: この差分が入れた失敗ではない。無関係な既存失敗を同じ変更に混ぜない。
- 影響: `verify.sh` はそのテストで止まる。個別に実行した他のテストは exit 0 である。

## ADR-008 タイトルに出すモデルは、すべての pistack スキルで親の ctx から組む

- id: ADR-008
- status: accepted
- source: タイトルにモデルを表示 D-001
- 背景: モデルが出るのは ichy-mode が子を起動している間の overlay だけで、PdM がインラインで走らせる ichy-adr などは `<base> · <skill>` のままだった。対象を ichy-adr に絞ると、同じ仕組みの他のスキルに同じ不満が残る。
- 決定: タイトル組み立てを `skillTitle(ctx, skill)` に集約し、`apply()` と `endOverlay()` の両方から通す。対象スキルを列挙して分けない。
- 理由: ASK の回答（確定）が「今タイトルに出ているスキル全部」。子を持つ／持たないで分けると経路が2本になる。
- 影響: 拡張の変更は1関数の追加と2呼び出しに収まる。テストは `makeCtx` に `model` / `thinkingLevel` を足すだけで既存ケースを書き換えずに済む。

## ADR-009 タイトルのモデルは、子の overlay と同じ provider/model effort で書く

- id: ADR-009
- status: accepted
- source: タイトルにモデルを表示 D-002
- 背景: 子と親で書式が揃うと、タイトルを見ただけで同じ規則で読める。
- 決定: `ctx.model.provider` / `ctx.model.id` と `ctx.thinkingLevel` から組む。`thinkingLevel` が空なら `<provider>/<model>` だけにし、末尾に空白を残さない。
- 理由: ASK の回答（確定）が子の overlay と同一書式。effort を別トークンに分けない。
- 影響: 期待文字列が README とテストに固定される。effort の有無で文字列が変わるので、末尾空白の検査が要る。

## ADR-010 モデルは実行が落ち着いた後も直近の値を残す

- id: ADR-010
- status: accepted
- source: タイトルにモデルを表示 D-003
- 背景: 既存方針が「直近のスキル名を settle 後も残す」であり、複数ターミナルでどの段階かをタイトルで見分ける目的がある。
- 決定: `agent_settled` ではタイトルを戻さない。run を開始するたびにスキル名とモデルを書き直す。
- 理由: ASK の回答（確定）が「スキル名と同じく settle 後も残す」。モデルだけ run 中に限定すると、同じタイトルの意味が段階で変わる。
- 影響: 既存断言（settle 後も同じ文字列）の意味を変えない。モデルが変わったときは `model_select` 側で追随する。

## ADR-011 /model と思考レベルの変更は、その場でタイトルへ反映する

- id: ADR-011
- status: accepted
- source: タイトルにモデルを表示 D-004
- 背景: モデル切替はセッションのモデルをその場で変え、`ctx.model` と `ctx.thinkingLevel` は即時に新しい値になる。次のターンまで待つ理由がない。
- 決定: `model_select` と `thinking_level_select` のハンドラで `remember(ctx)` のあと `apply(ctx)` を呼ぶ。overlay が出ている間は既存の overlay 優先をそのまま通す。
- 理由: ASK の回答（確定）が「即時更新」。`apply()` を共有すれば overlay の分岐を二重に持たない。
- 影響: ハンドラが2つ増える。pi はモデル切替時に思考レベル更新と `model_select` を続けて emit するため、/model 1回で同じ文字列を2回 `setTitle` しうる（未対応の low 指摘として残る）。

## ADR-012 親タイトルでは、モデルが欠けたら inherit を出さずスキル名だけにする

- id: ADR-012
- status: accepted
- source: タイトルにモデルを表示 D-005
- 背景: 子の overlay のラベルは model 欠落を `inherit` と表すが、親タイトルで `inherit` と出すと「どのモデルか不明」が「親を継承」に見える。
- 決定: `ctx.model` が無い、または provider / id が空（sanitize 後を含む）のときは `<base> · <skill>` にフォールバックする。親用の `parentModelLabel` を子用の `model_display_label()` と別に持つ。
- 理由: SPEC のスコープで、子の書式・仕組みは変えないと決めている。親と子で欠落時の表現を共有すると、子側の変更が親に波及する。
- 影響: モデルを渡さない既存ケースの期待がそのまま通る。`dispatch.sh` は触らない。

## ADR-013 モデルは保存せず、描画のたびに ctx から読む

- id: ADR-013
- status: accepted
- source: タイトルにモデルを表示 D-006
- 背景: `model_select` の `event.model` だけを保存する案は、settle 後も `ctx` が正であるという受け入れ基準とずれる。
- 決定: `parentModelLabel(ctx)` が呼び出し時に `ctx.model` / `ctx.thinkingLevel` を読み、状態を持たない。
- 理由: pi の `ctx.model` / `ctx.thinkingLevel` は呼び出し時解決の getter なので、イベントをまたいだ複製は不要。SPEC でこの代替案を却下済み。
- 影響: `agent_settled` や overlay 解除の時点で最新のモデルが出る。モデル変更を自前で追跡する状態が増えない。

## ADR-014 タイトルの sanitize は C0 と DEL を落とし、C1 と双方向制御は落とさない

- id: ADR-014
- status: accepted
- source: タイトルにモデルを表示 D-007
- 背景: タイトルに入る文字列の出所が、状態ファイル（他ユーザーが先に作れる）に加えて `ctx.model` / `ctx.thinkingLevel`（pi のモデルレジストリ由来）にも増えた。
- 決定: provider / id / effort に既存の `sanitize`（C0 と DEL を落とし、前後空白を除く）を通す。C1（`\u009b` を含む）や U+202E は落とさない。
- 理由: SPEC の要件が「既存の `sanitize` と同じ扱い」と明記している。値の出所はローカル設定で、子のラベルと同じ露出であり、レビューでも攻撃面は実質増えていないと判断された。
- 影響: 実装は仕様どおりで、レビューでは info（現状維持）として残った。将来 C1 まで落とすなら、子ラベルと共通の1か所で変える。

## ADR-015 スキル付きタイトルの先頭に ●（実行中）/ ✓（入力待ち）を置く

- id: ADR-015
- status: accepted
- source: タイトルの状態表示 D-001
- 背景: タイトルは <base> · <skill> <provider>/<model> <effort> で、タブでは末尾が切れる。agent_settled 後もスキル名とモデルを残す方針（ADR-010）のため、実行中と入力待ちが同じ文字列になっていた。
- 決定: スキル付きタイトルの先頭に U+25CF ●（run 中）または U+2713 ✓（settled）を置き、直後に ASCII 空白1つ。本体の組み立て（base / スキル名 / 親モデル / overlay の子ラベル）は変えない。
- 理由: タブで切られない先頭に置く必要がある（末尾配置は却下）。記号の種類は好みでしか決められないためユーザに確認し、● / ✓ が選ばれた。
- 影響: 拡張本体・回帰テスト・README の表示例が対象。記号は定数化し、既存の sanitize（C0 と DEL）の対象と結果、状態ファイルの形式、tick の stat / read 回数は変えない。

## ADR-016 完了と入力待ちは分けず、settled は一律 ✓ にする

- id: ADR-016
- status: accepted
- source: タイトルの状態表示 D-002
- 背景: pi の agent_settled は完了と入力待ちの両方で発火する。分けるには「最後が ? か」のような近似判定が要る。
- 決定: settled は一律 ✓ とし、意味は「あなたの番」に寄せる。aborted な run の settle も ✓。
- 理由: 近似判定の複雑さと誤判定を避ける。ユーザの回答も「分けない」だった。
- 影響: run 状態は agent_start で真、agent_settled で偽の1フラグで足りる。agentRunning を false に戻す経路が1つに絞られ、aborted の取りこぼしだけが退行リスクになる。

## ADR-017 通知・ベル・OSC を足さず、タイトルだけで知らせる

- id: ADR-017
- status: accepted
- source: タイトルの状態表示 D-003
- 背景: ターミナルを最小化するとタイトルも見えないため、通知の要否はユーザにしか決められない。
- 決定: タイトルだけ。OS 通知、ベル、OSC 777 / 99、Windows toast を足さない。
- 理由: ユーザの回答が「タイトルだけ。通知もベルも足さない」だった。
- 影響: 依存追加なし。拡張は ctx.hasUI と ctx.ui.setTitle の範囲に留まり、要件として固定できる。

## ADR-018 対象スキルの範囲は変えず、子の overlay にも ● を付ける

- id: ADR-018
- status: accepted
- source: タイトルの状態表示 D-004
- 背景: 子（dispatch）の実行中に出す overlay のタイトルを記号なしにするかが、既存方針との一貫性の判断になった。
- 決定: 対象スキルの範囲は変えない。overlay の子タイトルも ● <base> · <child> <model> とし、親が settled でも overlay の間は ● を維持する。
- 理由: 子が動いている間は実行中であり、● の意味と一致する。ユーザも overlay に ● を付ける選択をした。
- 影響: overlay の表示・解除の規則が要る。解除後の記号は親の run 状態で決める（親が run 中なら ●、settled なら ✓）。supervisor の早期 return 条件が overlaying だけになる。

## ADR-019 tick より先の settle は ● 子タイトルを1回書く方を正とし、要件と基準を実装に合わせる

- id: ADR-019
- status: accepted
- source: タイトルの状態表示 D-005
- 背景: 受け入れ基準は「agent_settled で件数も末尾も変わらない」と無条件に書いていたが、有効な状態ファイルが tick より先に現れた窓では overlay が未表示で、settle が子タイトルを1回書く。1周目は基準側だけを条件付きにし、2周目で要件側（無条件に ✓ 親と読める文面）が取り残されていたことが分かった。
- 決定: 実装は変えない。基準を「overlay が表示済みの間は不変。状態ファイルが tick より先なら表示のため1回だけ ● 子」に条件化し、要件側も「状態ファイルが無く overlay も無いときだけ ✓ 親」に直す。境界は unit テストで固定する。
- 理由: 「有効な状態ファイルがある間は常に ●」という上位の要求に実装が一致しており、記号の一貫性を優先する。コードを変えるより文面を実装に寄せる方が、既存の overlay 規則を壊さない。
- 影響: 要件・基準・テスト計画の文面と unit テストのみ。ハンドラが同期実行なので、状態ファイル書き込み直後に settle を駆動すれば順序が決定的になり、境界を自動テストで再現できる。

## ADR-020 終了時は「pi 起動前のタイトル」へ戻す（端末のタイトルスタックを push / pop する）

- id: ADR-020
- status: accepted
- source: pi終了時のタイトル復元 D-001
- 背景: pi 1.8.0 は起動時に OSC 0 でタイトルを書き、終了時は戻さない。拡張の `session_shutdown` も pi の既定タイトル `π - <dir>` を書くため、終了後もそれが残っていた。端末は alacritty で、`CSI 22 t` / `CSI 23 t` によるタイトルスタックに対応している。
- 決定: プロセスで最初の `session_start` で `CSI 22 t` を1回書き、`quit` の `session_shutdown` で既定タイトルを `setTitle` したあと `CSI 23 t` を1回書く。
- 理由: ユーザ判断（起動前のタイトルへ戻す、を選択）。空タイトルや固定文字列ではなく、起動前の値をそのまま戻すのが期待に合う。
- 影響: 対応端末では起動前の文字列に戻る。復元は端末側の実装依存で、ハーネスはバイト列しか検証できない。

## ADR-021 タイトルスタック非対応の端末では何もしない

- id: ADR-021
- status: accepted
- source: pi終了時のタイトル復元 D-002
- 背景: tmux 経由など `CSI 22 t` / `CSI 23 t` を解釈しない端末がありうる。
- 決定: 非対応端末向けの空タイトルや固定の代替文字列は書かない。`quit` 時の既定タイトル `setTitle` だけを残す。
- 理由: ユーザ判断（非対応端末では何もしない、を選択）。「今と同じ `π - <dir>` が残る」を受け入れる方が、端末ごとに違う代替文字列を出すより一貫する。
- 影響: 非対応端末の見え方は変更前と同一。`setTitle` を pop の前に置く順序もこの決定から来ている（pop のあとに書くと、対応端末で戻したタイトルを上書きしてしまう）。

## ADR-022 制御シーケンスは `setTitle` に混ぜず `process.stdout.write` へ単独で書く

- id: ADR-022
- status: accepted
- source: pi終了時のタイトル復元 D-003
- 背景: pi-tui の `setTitle` は OSC 0（`ESC ] 0 ; <title>`）で包んで stdout に書く。
- 決定: `CSI 22 t` / `CSI 23 t` は `ctx.ui.setTitle` ではなく `process.stdout.write` に完全な短いバイト列として1回で書く。タイトル文字列に ESC は混ぜない。
- 理由: `setTitle` に渡すと OSC 0 の中に CSI が入り、タイトル文字列として扱われて機能しない。出口は同じ `process.stdout` なので TUI 描画や終了時のリストアとも競合しない。
- 影響: 生のエスケープはこの2つに限定される（NFR-002）。テストも `setTitle` の引数に ESC が無いことを別途 assert している。

## ADR-023 push / pop の状態は `globalThis` + `Symbol.for` に置く

- id: ADR-023
- status: accepted
- source: pi終了時のタイトル復元 D-004
- 背景: `/reload` は同一 isolate で拡張モジュールを再評価するだけなので、モジュール局所変数は初期化される。
- 決定: 「積んだ / 戻した」の印は `globalThis[Symbol.for("pistack.terminalTitleStack")]` に持つ。フラグは書き込み前に立てる。
- 理由: 局所変数だと reload のたびに二重 push になる。書き込み前にフラグを立てれば、書き込みが throw しても他人のスタックを pop しない。
- 影響: reload を跨いで 1 対 1 が保たれる。反面、テストがこの内部キー名を直接知ることになり、置き場所を変えるリファクタで無言の no-op になる（未解決 R-003）。

## ADR-024 pop は reason が `quit` のときだけ、既定タイトルの `setTitle` のあとに1回

- id: ADR-024
- status: accepted
- source: pi終了時のタイトル復元 D-005
- 背景: `session_shutdown` の reason は `quit` | `reload` | `new` | `resume` | `fork`。
- 決定: `quit` 以外では pop しない。`quit` でもプロセス内で1回まで。`setTitle(既定タイトル)` を先に行い、そのあとに pop する。
- 理由: `reload` / `new` / `resume` / `fork` ではプロセスが続くので、pop すると 1 対 1 が崩れる。`setTitle` を先にするのは D-002 の非対応端末の見え方を保つため。
- 影響: uncaught exception / fatal runtime error / SIGKILL では `session_shutdown` が出ず、スタックに1段残る。SIGTERM / SIGHUP は pi が graceful shutdown として扱い reason `quit` になるため、復元を試みる。

## ADR-025 UI があり stdout が TTY のときだけシーケンスを書く

- id: ADR-025
- status: accepted
- source: pi終了時のタイトル復元 D-006
- 背景: `--mode text` の子 pi や非対話実行ではタイトルを触らない既存方針がある。
- 決定: `hasUI` が偽、または `process.stdout.isTTY` が偽なら push も pop も書かない。pop 時にも同じ条件を再確認する。
- 理由: 端末でない stdout に制御シーケンスを混ぜると、パイプやログを汚す。`hasUI` が途中で落ちた場合に pop だけ書く事故も防ぐ。
- 影響: 子 pi・CI・リダイレクト時は挙動が変わらない。

## ADR-026 Claude Code / Cursor のタイトルは hooks から /dev/tty へ OSC 0 で書く

- id: ADR-026
- status: accepted
- source: claude-codeのターミナルタイトル D-001
- 背景: pi では `extensions/pistack-title.ts` が直近の pistack スキルとモデルをタイトルに出すが、Claude Code と Cursor では何も出ず、複数ターミナルでどれがどの段階か見分けられなかった。
- 決定: hook スクリプト `hooks/pistack-title.mjs` を1本、Claude Code と Cursor で共有し、イベントごとに `/dev/tty`（テストでは `PISTACK_TITLE_TTY` で差し替え）へ OSC 0 を書く。status line は使わない。
- 理由: Claude Code には pi の拡張 API に当たるものが無い。ユーザが status line ではなく hooks から書く方式を選んだ。
- 影響: `scripts/link.sh` が hook を各ホストの hooks ディレクトリへリンクし、Claude の `settings.json` と Cursor の `hooks.json` に冪等に登録する（`--unlink` は自分の登録だけ外す、node が無ければ `skip:` を1行出して飛ばす）。hook は stdout に何も書かず常に exit 0（Claude の SessionStart / UserPromptSubmit では stdout が文脈に入るため）。

## ADR-027 接頭辞はホストを問わず `CC`、形式は pi と同じ

- id: ADR-027
- status: accepted
- source: claude-codeのターミナルタイトル D-002
- 背景: タイトルの形式と、pi の `π` に当たる接頭辞を決める必要があった。初回実装は Cursor のとき接頭辞を `Cursor` にしていた。
- 決定: `<mark> CC - <dir> · <skill> <label>`。`<mark>` は実行中 `●`、入力待ち `✓`。Cursor でも `CC`。Claude の label は `anthropic|bedrock|vertex/<model> <effort>`、Cursor は `cursor/<model>`（effort は slug に含まれるので付けない）。model が空なら label を付けない。
- 理由: ユーザの回答は「pi と同じ形式で、π の代わりに CC」で、ホストによる使い分けは決めていない。Cursor も対象に含めると答えている。回答に無い区別を実装が足した形になったため、回答どおりに揃えた。
- 影響: README（日英）、hook 冒頭コメント、テストの期待値が `CC` で揃う。

## ADR-028 サブエージェント実行中は、そのスキル名とモデルを overlay で出す

- id: ADR-028
- status: accepted
- source: claude-codeのターミナルタイトル D-004
- 背景: pi は dispatch の状態ファイルで子を出している。Claude Code / Cursor の子は `Agent`（別名 `Task`）で起動される。
- 決定: `Agent` の起動前に `subagent_type` が pistack スキルなら、同じ `tool_use_id` の終了後まで `<subagent_type> <model>`（model が無ければ `inherit`）を出す。並列なら最後に始まったもの、Stop とプロンプト送信で残りを消し、6時間を過ぎたものは無視する。サブエージェントの中の hook（入力に `agent_id`）はスキル名を変えない。
- 理由: ユーザが「子のスキルとモデルを出す」を選んだ。`inherit` は hosts 文書にある Cursor / Claude Code のモデル表示の書式に合わせた。
- 影響: Cursor の hook 入力のフィールド名（`tool_use_id`、`tool_input.subagent_type` / `model`）は Claude と同じと仮定しており未検証。違っても子の表示が出ないだけで害は無いため現状維持。

## ADR-029 依存は node だけにし、配布は link.sh の経路に乗せる

- id: ADR-029
- status: accepted
- source: claude-codeのターミナルタイトル D-006
- 背景: hook と設定ファイルへの登録を何で書くか。
- 決定: hook と登録スクリプト（`scripts/hook-config.mjs`）は node 18 以上の標準モジュールの `.mjs`（TypeScript stripping を使わない）。
- 理由: bash + jq は jq が必須依存になる。Claude の plugin として配ると link.sh の配布経路（ユーザーディレクトリへのリンク）と別経路になる。
- 影響: リポジトリ外にコピーされた hook（隣に `skills/` が無い）は何もしない。

## ADR-030 状態ファイルの更新はロックで排他するが、ロックが取れなくてもタイトルは書く

- id: ADR-030
- status: accepted
- source: claude-codeのターミナルタイトル D-008
- 背景: hook はイベントごとに別プロセスで、並列のツール呼び出しで読み・変更・rename が重なり overlay の追加や除去が消えた。最初に入れたロック（取れなければ最大2秒待って何も書かない）は、消せないロック（他ユーザが共有 `/tmp` に先置き、中身入り）で全 hook が毎回2秒止まりタイトルを書かなくなる回帰と、古いロックの回収の競合（2プロセスが同時に排他区間に入る）を生んだ。
- 決定: `${file}.lock` ディレクトリを `mkdir` で取り、最大 500 ms 待つ。ロックの所有者が自分でなければ待たずに諦める。古い自分のロックは `${lock}.reclaim` ガードを取った1プロセスだけが回収し、判断したロックと同じエントリ（dev / ino / mtime）のまま古いときだけ一意な別名へ rename してから消す。ロックが取れないときもロックなしで更新してタイトルを書く。
- 理由: 他人の状態ファイルは無視してタイトルは書く、という元の振る舞いを守るため。rename と同一エントリの再確認で、判断後に別プロセスが取り直したロックを消さない。ユーザごとの 0700 ディレクトリへの移動は、状態ファイル名と既存テストの前提を変えないため行わず、他人のロックは待たないので遅延と停止は起きないとした。
- 影響: ロックなしで進む場合（他人のロック・回収不能・待ち切れ）は、並行する hook と重なれば更新を失いうる。ガード自体が古くなったときの回収には同じ形の競合が極めて低い確率で残る（現状維持）。unit のため `acquireLock` / `reclaimStaleLock` を export し、`process.argv[1]` の実パスが hook 自身のときだけ `main` を動かす。

## ADR-031 状態の一時ファイルは排他作成し、symlink を辿らない

- id: ADR-031
- status: accepted
- source: claude-codeのターミナルタイトル D-009
- 背景: 一時ファイル名 `${file}.${pid}.tmp` は予測でき、`writeFileSync` は既存の symlink を辿るため、共有 `/tmp` で任意ファイルを上書きされうる。
- 決定: `openSync(tmp, "wx", 0o600)` で作り、既存エントリがあればそれ自体を unlink して1回だけ作り直す。
- 理由: 小さい変更で symlink 先の上書きを防げる。
- 影響: テストは hook の pid を先に知って実際の一時ファイル名に罠を置き、名前が一致していなければ FAIL する確認も持つ。

## ADR-032 unlink 後に空の hooks 設定ファイルを残す（現状維持）

- id: ADR-032
- status: accepted
- source: claude-codeのターミナルタイトル D-011
- 背景: link.sh はホストを使っていないユーザにも hooks ディレクトリと設定ファイルを作り、`--unlink` 後も空の設定を残す。
- 決定: 変えない。
- 理由: ユーザの回答に答えが無く、既存の skills / agents ディレクトリも同じく作る流儀である。
- 影響: 変えるなら、登録が空になったら自分が作ったファイルを消す規則をユーザに決めてもらってから。

