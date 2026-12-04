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

## ADR-003 タイトル用の値は状態ファイル経由にし、子の実行中だけ表示する

- id: ADR-003
- status: accepted
- source: subagent-model-display D-002
- 背景: 拡張は bash の出力を解析できない。dispatch の stderr を読む案は成立しない。
- 決定: `dispatch.sh` が状態ファイル（skill / label / 期限）を書き、拡張が読む。子の終了時に削除し、タイトルを `ichy-mode` に戻す。`--dry-run` では書かない。子の失敗・タイムアウト・シグナルでも消す。
- 理由: ファイルなら拡張から読める。寿命を子の実行中に限れば、終了後に古い表示が残らない。
- 影響: 状態ファイルは `/tmp/pistack-subagent-title-<key>`。書き込みは一時ファイル + rename にする。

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

