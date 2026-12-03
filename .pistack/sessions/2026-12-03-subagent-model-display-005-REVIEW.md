---
title: "subagent model display"
number: 005
date: 2026-12-03
reviewer: "agent"
target: "git diff (uncommitted): extensions/pistack-title.ts, skills/ichy-mode/scripts/dispatch.sh, skills/ichy-mode/SKILL.md, shared/hosts.md, README.md, test/ichy-mode/test-dispatch.sh, test/tooling/test-pistack-title.sh; 2026-12-03-subagent-model-display-004-REVIEW.md の R-001..R-006 と各状態"
scope: "全件。前回 R-001..R-006 の fixed / open / wontfix の妥当性、修正で壊れた箇所と新規の重大問題、状態ファイルの期限・所有者・key 一致、テストの実効性、SPEC FR-003/FR-004 との整合"
severity: { critical: 0, high: 0, medium: 1, low: 4, info: 0 }
status: superseded
supersedes: ["2026-12-03-subagent-model-display-004-REVIEW.md"]
---

# REVIEW: subagent model display

## 対象と範囲

- 対象: 未コミット差分 7 ファイル（`extensions/pistack-title.ts`、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-mode/SKILL.md`、`shared/hosts.md`、`README.md`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`）と、前回レポート `2026-12-03-subagent-model-display-004-REVIEW.md` の R-001〜R-006。
- 参照: ASK `...-001-ASK.md`（Q-001〜Q-006 確定）、SPEC `...-002-SPEC.md`、前回までの REVIEW 003 / 004、pi 1.7.0 `dist/core/extensions/types.d.ts` / `dist/core/tools/bash.js` / `dist/core/tools/bash.d.ts` / `docs/extensions.md`。
- 範囲外（別セッション `ichy-mode-origin-fetch` の同時作業。判定に含めない): `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`、`.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-*`、`README.md` と `skills/ichy-mode/SKILL.md` の fetch-origin 段落。
- 実行した検証:
  - `env -u ICHY_MODE_SUBAGENT bash test/ichy-mode/test-dispatch.sh` → `test-dispatch: OK`（exit 0）
  - `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh` → `69 assertions passed` + dispatch integration 2 件 + `OK`（exit 0）
  - `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（exit 0。範囲外の fetch-origin テストも通った）
  - 期限行の手動確認（リポジトリ外の一時ハーネス `/tmp/expiry-check.mjs`、状態ファイルは `/tmp`）: 期限が過去 → overlay なし / 期限が未来 + mtime 7 時間前 → overlay あり / ファイル削除 → `ichy-mode` に復帰。実装は設計どおり動く。

## 要約

- 判定: 前回の must-fix（R-001 high / R-002 medium）は解消。R-003・R-004 も実装は入り、R-006 の wontfix は妥当。差分とテストを読む限り、表示経路に新しい破壊的欠陥は見つからない。
- 残るのは、直したばかりの期限行と所有者チェックを自動テストが固定していない点（medium 1 / low 1）と、`PI_SESSION_ID` を注入しない bash ツール構成での key ずれ（low）、前回からの同期 I/O（low）、SPEC の記述が実装に追随していない点（low）。
- 期限行は手動で正しく動くことを確認した。問題はコードではなく回帰テストの欠落である。

## 前回指摘（REVIEW 004）の確認

| 前回 | 重要度 | 前回の状態 | 今回の判定 | 根拠 |
| --- | --- | --- | --- | --- |
| R-001 拡張が `PI_SESSION_ID` を読めない | high | fixed | fixed（妥当） | 拡張は `ctx.sessionManager.getSessionId()`、dispatch は bash ツールが注入する同じ id。`extensions/pistack-title.ts:84-97`、`skills/ichy-mode/scripts/dispatch.sh:344-349`。pi の注入は `dist/core/tools/bash.js:162-169`（`ctx.sessionManager.getSessionId()`）。縦通しテストが通る |
| R-002 縦通しが実ホストを再現しない | medium | fixed | fixed（妥当） | `env -u PI_SESSION_ID` の拡張 + dispatch の id、両方 id 無しで cwd 一致の 2 本。`test/tooling/test-pistack-title.sh:681-777`。実測 exit 0 |
| R-003 古さ判定が固定 6 時間 | low | fixed | fixed（テスト不足は本 R-001） | 3 行目に `now + timeout_s + 60`、拡張は期限優先。`dispatch.sh:353-374`、`pistack-title.ts:139-148` |
| R-004 状態ファイルの無検証・/tmp の予測パス | low | fixed | fixed（uid のテスト不足は本 R-002） | `sanitize`、uid 比較、`set -C` の noclobber。`pistack-title.ts:118-133`、`dispatch.sh:362`。symlink 先を壊さないテストあり |
| R-005 50ms ごとの同期 I/O | low | open | open（妥当、継続） | 本 R-004 |
| R-006 二重 vendor | info | wontfix | wontfix（妥当） | ASK Q-005 の決定どおり。`commandcode/deepseek/deepseek-v4.1-flash high` は仕様 |

## 指摘事項

### R-001 [medium] テストケース不十分: 期限行（3 行目）の判定が自動テストで固定されていない

- 観点: tests
- 場所: `test/tooling/test-pistack-title.sh:577-602`、`test/ichy-mode/test-dispatch.sh:518-529`、`extensions/pistack-title.ts:139-148`
- 問題: R-003 の修正で期限行を優先する分岐を足したが、拡張側のテストは mtime のケース（3 行目なし）しか通っていない。REVIEW 004 の対応ログは「期限が未来なら古い mtime でも維持、期限が過去なら新しい mtime でも解除」をテストしたと書いているが、ハーネスに 3 行目を書くケースが無い（`writeFileSync` はすべて 2 行、`utimesSync` のみ）。dispatch 側も 3 行目が「数字である」ことしか見ておらず、値が `timeout_s + 60` に追随することは固定していない。分岐が壊れても（例: 常に mtime で判定、期限の比較ミス）テストは緑のままになる。
- 根拠: 期限行を書く `writeFileSync` が `test/tooling/test-pistack-title.sh` に 1 件も無い（grep で `\n<epoch>` の書き込みなし）。`test-dispatch.sh:526` は `grep -Eq '^[0-9]+$'` のみ。手動確認では実装は正しく動いた（上記「実行した検証」）ため、コードの欠陥ではなく回帰テストの欠落である。
- 修正案: 次の自動テストを足す。
  - unit（拡張、`test-pistack-title.sh`）: (a) 期限が未来 + mtime 7 時間前 → overlay を維持。(b) 期限が過去 + mtime 直近 → overlay を出さない（既存 overlay は解除）。(c) 3 行目が非数値 → mtime の 6 時間判定に落ちる。(d) 2 行目までで期限なし + 古い mtime → 無視（既存 19 を維持）。
  - integration（dispatch、`test-dispatch.sh`）: `--timeout 90` で 3 行目が `now+150` の範囲（例: 実時刻 ±5 秒の許容）に入ること。固定値の書き漏れを検出する。
- 確認方法: 上記を追加した状態で `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh` と `test/ichy-mode/test-dispatch.sh` が exit 0。期限判定を mtime のみに戻すと (a)(b) が落ちること。
- 状態: fixed

### R-002 [low] テストケース不十分: 所有者 uid チェックの拒否経路が未テスト

- 観点: tests
- 場所: `extensions/pistack-title.ts:125-128`、`test/tooling/test-pistack-title.sh`
- 問題: R-004 で「所有者が自分でない状態ファイルは読まない」を足したが、拒否される側のテストが無い。読み取りを許可する側（自分のファイル）だけが既存テストで通っている。条件を落としても、uid 比較を逆にしても気づけない。
- 根拠: `test-pistack-title.sh` に `getuid` / `uid` / `chown` を触る箇所が無い。所有者を実際に変えるには root が要るが、拡張は読み取り時に `process.getuid()` を呼ぶ（`pistack-title.ts:126`）ので、ハーネス側で `process.getuid` を差し替えれば同じ経路を再現できる。
- 修正案: unit（拡張）: 状態ファイルを書いたあと `const real = process.getuid; process.getuid = () => real() + 1;` にして、overlay が出ない（既存 overlay は解除される）こと。戻したあと overlay が出ることも固定する。追加する自動テスト: unit 2 ケース。自動化できない残余: なし。
- 確認方法: `test-pistack-title.sh` に上記を足して exit 0。uid 比較を削ると拒否ケースが落ちること。
- 状態: fixed

### R-003 [low] bash ツールが `PI_SESSION_ID` を注入しない構成では key が再びずれる

- 観点: edge-cases（互換）
- 場所: `extensions/pistack-title.ts:84-97`、`skills/ichy-mode/scripts/dispatch.sh:341-349`、`shared/hosts.md:136`
- 問題: R-001 の修正は「bash ツールが子に `PI_SESSION_ID` を注入する」前提に立つ。pi の bash ツールは `exposeSessionEnvironment: false` で作れる（拡張が自前の bash ツールを差し替える構成）。その構成では dispatch に `PI_SESSION_ID` が無く、dispatch は `pwd -P` を key にする一方、拡張は ctx のセッション id を key にする。両者は一致せず、タイトルは出ない。既定ホスト（組み込み bash ツール）では注入されるので実害は限定的だが、`shared/hosts.md` はこの前提を書いていない。
- 根拠: `docs/extensions.md:2441-2445` と `dist/core/tools/bash.d.ts:81`（`exposeSessionEnvironment?: boolean`）、`dist/core/tools/bash.js:162-176`（false なら `PI_SESSION_ID` を削除したまま）。`dispatch.sh:344-346` の fallback は cwd、`pistack-title.ts:90-95` の fallback は ctx id より後なので、ctx id がある限り cwd key は読まれない。
- 修正案: いずれか。(1) 拡張は ctx id のパスにファイルが無いときだけ、cwd キーのパスも読む（表示専用の fallback。同一セッション内の衝突はその構成に限る）。(2) PdM から `ICHY_MODE_SESSION_ID` のような明示の id を dispatch に渡す（PdM の環境にも id が無い構成では効かない）。(3) 現状維持なら `shared/hosts.md` に「この表示は bash ツールが `PI_SESSION_ID` を注入する構成が前提」と 1 行書く。既定ホストでは動くので low。
- 確認方法: integration: `exposeSessionEnvironment: false` 相当（`env -u PI_SESSION_ID` で dispatch、ctx には id を渡す）でタイトルが出る（(1) を採る場合）。現状維持なら文書の文言テスト。
- 状態: open

### R-004 [low] 50ms ごとの同期 I/O が残る（前回 R-005 の継続）

- 観点: performance
- 場所: `extensions/pistack-title.ts:100-113`（`sessionKey` の `realpathSync`）、`122-137`（`statSync` + `readFileSync`）、`229-234`（50ms タイマー）
- 問題: 前回 R-005 のうち、リポジトリルートの解決はインスタンスで 1 回になった（`pistack-title.ts:165`）が、タイマーは 50ms ごとに `statSync` + `readFileSync` を続け、セッション id が空のときは `sessionKey` が毎回 `realpathSync(ctx.cwd)` を呼ぶ。状態ファイルが無い間も 20 回/秒の I/O が続く。前回どおり表示専用機能としてはコストが高く、ネットワーク FS では詰まりうる。前回 open のまま据え置かれており、今回も open とする。
- 根拠: コード。パスは起動時に決まる要素（root / cwd）と、テスト用の `ICHY_MODE_TITLE_STATE` だけなので、cwd の realpath は `session_start` 時に固定できる。
- 修正案: cwd（と `sessionKey`）を `remember` の初回か `session_start` で 1 回計算して保持し、tick は `statSync` 1 回（内容が変わったときだけ read）にする。`fs.watch` に置き換えられるならタイマーをやめる。少なくとも `sessionKey` の `realpathSync` を tick から外す。
- 確認方法: unit（拡張）: tick 1 回あたりの `realpathSync` 呼び出し 0、`readFileSync` は mtime 変化時のみ 1。スパイで回数を数える。
- 状態: open

### R-005 [low] SPEC の §5・§6 が 2 行 / 6 時間のままで、FR-003（3 行・期限）と食い違う

- 観点: consistency（文書）
- 場所: `.pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md:81`、`:90`、`:115`
- 問題: FR-003 と実装・`shared/hosts.md`・README は「3 行目に期限、期限を優先」だが、§6 は「中身は2行」、前提は「SIGKILL で残ったファイルは更新から6時間を過ぎると無視する」のまま。§9 の検証メモも `54 assertions passed` で、現在の 69 と合わない。仕様書だけを読むと、期限行のない実装を正と誤認する。
- 根拠: 上記行の記述と `dispatch.sh:360-362`、`pistack-title.ts:139-148`、実行結果（69 assertions）。
- 修正案: §6 の「中身は2行」を「3 行（skill / label / 期限）」に、前提の 6 時間を「期限行が無い旧形式だけ 6 時間」に直す。§9 の assertion 数を現行値に更新する（以後は数字を書かないか、コマンドだけにする）。
- 確認方法: 文言の一致（`test/ichy-mode/test-dispatch.sh` の docs アサーションに SPEC の期限記述を足すか、目視）。実装は変えない。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。FR-001〜FR-007 / AC-001〜AC-007 の主経路は `test-dispatch.sh`（fake pi、状態ファイルの作成・削除・失敗時続行・symlink・セッション分離）と `test-pistack-title.sh`（ハーネス、overlay / 復帰 / 空 label / UI 無し / shutdown / 既定パス key / 別セッション / mtime 古さ / 制御文字）で固定され、縦通し 2 本も実ホスト相当（拡張に `PI_SESSION_ID` を渡さない）で通る。
- 追加すべき自動テスト: 本 R-001（期限行の未来・過去・非数値、dispatch の期限値）と R-002（uid 拒否）。R-003 を現状維持にするなら文書の文言テスト、直すなら `exposeSessionEnvironment: false` 相当の縦通し。
- 自動化できない残余と理由: 実ターミナルへのタイトル描画そのもの（フォント・ウィンドウマネージャ依存）。`setTitle` に渡る文字列までは自動テストで判定できるため、残余は描画だけである。
- 手動で確認する場合の手順: なし（UAT を既定の検証手段にしない）。
- 合格条件: 上記の追加テストが `scripts/verify.sh` に含まれて exit 0。

## 良い点

- R-001 の修正が「環境変数を拡張で読む」から「同じ API の同じ値（`sessionManager.getSessionId()`）を両者で使う」に変わった。ホストの注入範囲に依存しない筋の良い直し方で、単体（ctx 優先・別セッションで別パス）と縦通しの両方で固定している。
- R-002 の縦通しが `env -u PI_SESSION_ID` で拡張を起動し、dispatch にだけ id を与える。実ホストの環境をそのまま再現しており、前回の「テストが本番と違う」問題を正しく潰している。
- 期限行を追加したことで `--timeout` が 6 時間を超える実行でも表示が途切れない。mtime だけの旧形式との互換も残している。
- 状態ファイルの防御が層になっている: `set -C` で symlink を辿らない、uid 不一致を無視、C0 制御文字を除去。symlink のテストは wrapper の `$$` を `exec` で引き継いで再現しており、`set -C` を外すと落ちることを確認済みと対応ログにある。
- 失敗経路（書けないパス、子の exit 7、タイムアウト 124、SIGTERM）で状態ファイルが残らないことを同じテストで固定している。

## 未確認・前提

- 実ターミナルでの end-to-end（タイトルの実描画）は実行していない。`setTitle` に渡る文字列とハーネスで判定した。
- bash 3.2 実機は無い。`scripts/verify.sh` の `bash -n` と grep、コード読解で確認した（新規コードに bash 4 構文・`set -u` 下の空配列展開は無い）。
- `skills/` のリンク先チェックアウトと `extensions/` のリンク先チェックアウトが別リポジトリだと key がずれる（前回からの未解決）。今回は未実測。
- 同一セッション内で子を並列起動すると同じパスを共有する（後勝ち・先の終了で削除）。SKILL.md は逐次実行なので仕様内と判断し、指摘にしていない。今回の変更でこの性質は変わっていない。
- R-003 の `exposeSessionEnvironment: false` 構成は、既定ホストでは起きない前提で low とした。実機の pi 設定では未確認。
- 範囲外（`ichy-mode-origin-fetch`）の差分は読んでいない。`verify.sh` が通ったことだけ確認した。

## 次のアクション

- R-001 / R-002 のテストを足す（コードは変えずに固定できる）。期限行は実装が正しいことを手動で確認済み。
- R-003 は、既定ホスト前提を `shared/hosts.md` に明記するか、拡張に cwd キーの fallback を足すかを決める。
- R-004（同期 I/O）と R-005（SPEC の追随）は次の作業単位で片付ける。
- 前回 R-006（二重 vendor）は現状維持（ASK Q-005）。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 最終確認（PdM 依頼）

- 入力: `2026-12-03-subagent-model-display-004-REVIEW.md`。R-001〜R-006 を差分・テスト・実行で確認した。
- 前回 R-001〜R-004: 実装で解消を確認（fixed の妥当性を確認）。R-005 は open を継承（本 R-004）。R-006 は wontfix を維持。
- 新規: 期限行と uid のテスト欠落（本 R-001 / R-002）、`PI_SESSION_ID` 非注入構成の key ずれ（R-003）、SPEC の記述追随漏れ（R-005）。
- 実行: `test-dispatch.sh` OK、`test-pistack-title.sh` 69 + 2 integration OK、`verify.sh` all checks passed、期限行の手動ハーネス確認（`/tmp`、リポジトリ外）。
- 前回レポート `...-004-REVIEW.md` の `status` を `superseded` に更新した（本文は変更していない）。

### 2026-12-03 修正（ichy-fix）

- R-001 fixed: 期限行（3行目）の判定を自動テストで固定した。unit 3ケース（期限が未来 + mtime 7時間前 → overlay 維持 / 期限が過去 + mtime 直近 → 解除 / 期限が非数値 → mtime 6時間判定に落下）と、dispatch 1ケース（`--timeout 90` のとき3行目が実測時刻 + 150秒 ±5秒の範囲）。コードは変えていない（実装は手動確認どおり正しかった）。回帰検出の確認として、`readOverlay` の期限分岐を無効化（`if (false && ...)`）して実行し、`FAIL a future expiry overrides a stale mtime` で落ちることを実測したあと、ファイルを元に戻した（sha256 一致）。
- R-002 fixed: 所有者 uid の拒否経路を unit で固定した。自分のファイルで overlay が出る → `process.getuid` を `real() + 1` に差し替え → overlay が解除され `ichy-mode` に戻る → 戻すと再び overlay。uid 比較行を無効化（`if (false) return null`）すると `FAIL a state file owned by another uid is ignored` で落ちることを実測し、ファイルを元に戻した（sha256 一致）。
- R-005 fixed: SPEC `...-002-SPEC.md` の記述を実装に合わせた。§6 の「中身は2行」→「3行（skill / label / 期限）」、前提の「更新から6時間」→「3行目の期限を過ぎたら無視。期限行の無い旧形式だけ6時間」、§7 の AC-004 行「2行が一致」→「3行が一致」、§9 の検証結果を実測値に更新。§10 に変更履歴を1行足した。実装は変えていない。
- R-003 open（現状維持）: 既定ホスト（組み込み bash ツール）では `PI_SESSION_ID` が注入され、`exposeSessionEnvironment: false` は既定構成ではない。拡張に cwd key の fallback を足すと別セッションとの衝突面が増えるため、今回は仕様上の許容範囲として据え置く（ASK Q-006 の範囲、判断行あり）。
- R-004 open（現状維持）: 50ms ごとの `statSync` + `readFileSync` は残る。tick あたりの I/O 回数を測るテストは今回の範囲（R-001 / R-002 / R-005）外で、`sessionKey` の実パス解決を tick から外す変更は拡張の構造に触るため見送った。
- 検証（実行したコマンドと出力）:
  - `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh` → `pistack-title: 76 assertions passed` + `(dispatch integration)` 2件 + `test-pistack-title: OK`（exit 0）
  - `env -u ICHY_MODE_SUBAGENT bash test/ichy-mode/test-dispatch.sh` → `test-dispatch: OK`（exit 0）
  - `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（exit 0）
- 触ったファイル: `test/tooling/test-pistack-title.sh`、`test/ichy-mode/test-dispatch.sh`、`.pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md`、`.pistack/sessions/2026-12-03-subagent-model-display-004-REVIEW.md`（対応ログへの訂正追記のみ）、このレポート。
- 未確認: 実ターミナルでのタイトル描画（従来どおり `setTitle` に渡る文字列まで）。bash 3.2 実機は無く、`bash -n` とコード読解で確認。
- 追加発見: なし。
