---
title: "subagent model display"
number: 006
date: 2026-12-03
reviewer: "agent"
target: "git diff (uncommitted): README.md, extensions/pistack-title.ts, shared/hosts.md, skills/ichy-mode/SKILL.md, skills/ichy-mode/scripts/dispatch.sh, test/ichy-mode/test-dispatch.sh, test/tooling/test-pistack-title.sh; 2026-12-03-subagent-model-display-005-REVIEW.md の R-001..R-005 と各状態"
scope: "全件。R-001 / R-002 / R-005 の解消確認（差分とミューテーションで検証）、R-003 / R-004 を open のまま残す判断の妥当性、修正で新たに壊れた箇所、新規の critical / high"
severity: { critical: 0, high: 0, medium: 0, low: 3, info: 1 }
status: open
supersedes: ["2026-12-03-subagent-model-display-005-REVIEW.md"]
---

# REVIEW: subagent model display

## 対象と範囲

- 対象: 未コミット差分のうち 7 ファイル（`README.md`、`extensions/pistack-title.ts`、`shared/hosts.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/dispatch.sh`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`）と、入力レポート `...-005-REVIEW.md` の R-001〜R-005。
- 参照: ASK `...-001-ASK.md`（Q-001〜Q-006 すべて確定）、SPEC `...-002-SPEC.md`、`skills/ichy-review/HOSTS.md`（`shared/hosts.md`）。
- 範囲外（別セッション `ichy-mode-origin-fetch` の同時作業。判定に含めない）: `skills/ichy-mode/scripts/fetch-origin.sh`、`test/ichy-mode/test-fetch-origin.sh`、`README.md` の fetch-origin 段落、`skills/ichy-mode/SKILL.md` の fetch-origin 段落、`.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-*`、`2026-12-03-ichy-setup-cross-host-write-002-REVIEW.md`。
- 実行した検証:
  - `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh` → `76 assertions passed` + dispatch integration 2 件 + `test-pistack-title: OK`（exit 0）
  - `env -u ICHY_MODE_SUBAGENT bash test/ichy-mode/test-dispatch.sh` → `test-dispatch: OK`（exit 0）
  - `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（exit 0）
  - 回帰検出力の実測（ミューテーション。各回とも退避コピーから復元し sha256 一致を確認）:
    - 期限分岐を無効化（`readOverlay` を mtime のみに戻す）→ `FAIL a future expiry overrides a stale mtime`（exit 1）で落ちた
    - uid 比較行を削除 → `FAIL a state file owned by another uid is ignored`（exit 1）で落ちた
    - `dispatch.sh` の期限を固定 6 時間に変更 → `test-dispatch: FAIL: expiry line should be now + --timeout + 60`（got 1796307643, expected 1796286188..1796286198）で落ちた
  - 復元確認: `extensions/pistack-title.ts` = `03c5008…a841`、`skills/ichy-mode/scripts/dispatch.sh` = `86157e9…e357` が退避コピーと一致
  - 行番号の照合: 入力レポートが引用した `pistack-title.ts:84-97` / `:122-137` / `:139-148` / `:229-234`、`dispatch.sh:341-349` / `:353-374` / `:362` が現行の同一箇所と一致した（修正はテストと SPEC に限られ、表示経路のコードは REVIEW 005 の時点から変わっていない）

## 要約

- 判定: 要修正（must-fix 0 件 / low 3 件 / info 1 件）。R-001 / R-002 / R-005 は fixed を確認した。テストはミューテーションで実際に落ちることを実測しており、対応ログの主張は裏付けが取れた。
- R-003 / R-004 を open のまま残す判断は妥当（どちらも low、ASK Q-006 の範囲内、後続作業単位で扱える）。表示経路のコードは REVIEW 005 から不変で、新しい critical / high は無い。
- 新規は低重要度のみ: `/tmp` の key 前提が `shared/hosts.md` に条件文として書かれていない点（R-001、R-003 の継続）、50ms tick の同期 I/O（R-002、R-004 の継続）、テスト失敗時のメッセージが原因を誤って断定する点（R-003）、SPEC §9 の時点表記（R-004）。

## 前回指摘（REVIEW 005）の確認

| 前回 | 重要度 | 前回の状態 | 今回の判定 | 根拠 |
| --- | --- | --- | --- | --- |
| R-001 期限行の判定が自動テストで未固定 | medium | fixed | fixed（実測で確認） | unit 3 ケース（未来 + 古い mtime / 過去 + 新しい mtime / 非数値）。`test/tooling/test-pistack-title.sh:668-709`。dispatch 側は `--timeout 90` で 3 行目が `now+150±5`。`test/ichy-mode/test-dispatch.sh:530-551`。期限分岐を無効化すると unit が、期限を固定値にすると dispatch が落ちることを実測した |
| R-002 uid 拒否経路のテスト | low | fixed | fixed（実測で確認） | `process.getuid` を `real()+1` に差し替えて拒否 → 戻して復帰。`test/tooling/test-pistack-title.sh:712-748`。比較行を消すと落ちることを実測した |
| R-003 `PI_SESSION_ID` 非注入構成の key ずれ | low | open | open（妥当、継続） | 本 R-001 |
| R-004 50ms ごとの同期 I/O | low | open | open（妥当、継続） | 本 R-002 |
| R-005 SPEC §5・§6 と期限行の食い違い | low | fixed | fixed（妥当） | `...-002-SPEC.md:81` が「3行（skill / label / 期限）」、`:90` が期限優先 + 旧形式のみ 6 時間、`:100` が 3 行、`:115` が実測値（76）、`:127` に変更履歴。テストの docs アサーション（`test-dispatch.sh:712-729`）も通る |

## 指摘事項

### R-001 [low] `shared/hosts.md` が `/tmp` の key 前提（bash ツールの `PI_SESSION_ID` 注入）を条件として書いていない

- 観点: edge-cases（互換）/ consistency（文書）
- 場所: `shared/hosts.md:131-137`、`extensions/pistack-title.ts:84-113`、`skills/ichy-mode/scripts/dispatch.sh:330-351`
- 問題: 前回 R-003 の継続。拡張は `ctx.sessionManager.getSessionId()`、dispatch は bash ツールが子に注入する `PI_SESSION_ID` を key にするため、bash ツールが `exposeSessionEnvironment: false` で作られた構成（拡張が自前の bash ツールに差し替える場合）では両者の key が一致せず、タイトルが出ない。文書は仕組み（どちらが何を読むか）を説明しているが、「この表示は bash ツールが `PI_SESSION_ID` を注入する構成が前提」という条件文が無く、読者は常に一致すると読める。既定ホストでは動くので low。
- 根拠: `shared/hosts.md:135` は「`dispatch.sh` は bash ツールが子に注入する `PI_SESSION_ID` を読む。…拡張は …`ctx.sessionManager.getSessionId()` を key にする」と事実だけを並べる。`pistack-title.ts:104-113` は ctx id があれば cwd key に落ちない。`dispatch.sh:344-347` の fallback は `pwd -P`。pi 1.7.0 `dist/core/tools/bash.d.ts:81` の `exposeSessionEnvironment?: boolean`、`dist/core/tools/bash.js:162-176`。
- 修正案: コードは現状維持（`現状維持`）。`shared/hosts.md` の当該段落末尾に1文だけ足す: 「この一致は bash ツールが `PI_SESSION_ID` を子に注入する構成（pi の既定）が前提である。`exposeSessionEnvironment: false` で bash ツールを作り直す構成ではタイトルは出ない（stderr のモデル行と PdM の報告は影響を受けない）。」ASK Q-006 の範囲を超えるコード変更はしない。
- 確認方法: 文言のみ。`test/ichy-mode/test-dispatch.sh` の docs アサーションに `exposeSessionEnvironment` の1語を足せば固定できる。実装を変えないため unit / integration の追加は不要。
- 状態: open

### R-002 [low] 50ms tick の同期 I/O が残る（REVIEW 005 R-004 の継続）

- 観点: performance
- 場所: `extensions/pistack-title.ts:122-137`（`statSync` + `readFileSync`）、`:229-234`（50ms タイマー）、`:84-102`（`sessionKey` の `realpathOrNull`）
- 問題: 前回から変化なし。タイマーは 50ms ごとに `readOverlay` を呼び、状態ファイルが無い間も `statSync`（と失敗時の例外生成）を 20 回/秒続ける。セッション id が空の host では `sessionKey` が毎回 `realpathSync` を呼ぶ。リポジトリルートは `repoRoot()` で 1 回に固定済み（`:154`）だが、`sessionKey` の実パス解決は tick 内に残る。表示専用機能としてはコストが高く、ネットワーク FS では詰まりうる。
- 根拠: コード。`readFileSync` は `statSync` 成功後に無条件で走る。`refreshOverlay` → `readOverlay` → `stateFilePath` → `sessionKey` の経路が毎 tick 通る（`:220-234`）。
- 修正案: `sessionKey` の結果を `remember` の初回か `session_start` で 1 回計算して保持し、tick は `statSync` 1 回（mtime / size が変わったときだけ read）にする。`fs.watch` に置き換えられるならタイマーをやめる。ASK は表示先と寿命だけを決めており、実装構造の変更は Q-006 の範囲内。
- 確認方法: unit（拡張）: tick 1 回あたりの `realpathSync` 呼び出し 0、`readFileSync` は mtime 変化時のみ 1。`fs` をスパイして回数を数える。既存の overlay テストが緑のままであること。
- 状態: open

### R-003 [low] テスト失敗時に「node が古い」と誤って断定するメッセージが出る

- 観点: tests（診断性）
- 場所: `test/tooling/test-pistack-title.sh:756-763`
- 問題: `run_harness` はハーネスの exit 1 をすべて「node 22.6+ でない」と報告する。実際にはアサーション失敗でも同じ文言になり、原因を取り違える。今回のミューテーション検証では `FAIL a future expiry overrides a stale mtime` の直後に `FAIL: node v26.13.1 could not run the harness (node 22.6+ with TypeScript stripping is required)` が出て、node のバージョン問題に見えた（node は 22.6+ を満たしている）。修正で落ちたことを確認する作業を誤診させる。
- 根拠: `run_harness` の `if ! node ...; then fail "node $(node --version) could not run the harness ..."`。個別の `FAIL` 行は出るが、最後の総括が誤り。ミューテーション 2 回（期限分岐・uid 比較）で同じ挙動を実測した。
- 修正案: ハーネスの失敗を区別する。例: ハーネスが `failures > 0` で exit 1、起動不能で exit 2 を返すようにし、wrapper は exit 2 のときだけ node バージョンの文言を出す。または文言を「the harness failed (assertion failure or node < 22.6)」に変え、`node --version` を添える。
- 確認方法: integration（シェル）: `PISTACK_TITLE_E2E` 相当の強制失敗を1ケース入れ、wrapper の最終行がアサーション失敗を示すこと。ミューテーション（期限分岐の無効化）で `FAIL` と正しい総括が出ること。
- 状態: open

### R-004 [info] SPEC §9 の「REVIEW 005 対応時点」の assertion 数が対応後の値になっている

- 観点: consistency（文書）
- 場所: `.pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md:115`
- 問題: 「2026-12-03 の REVIEW 005 対応時点」と書きながら `76 assertions passed` を載せている。REVIEW 005 の実行時点は 69 で、76 は R-001 / R-002 のテストを足した後（今回の確認時点）の値である。時点のラベルと数字が1段ずれている。「以後は数字だけに依存しない」と添えてあるため実害は無い。
- 根拠: 入力レポート `...-005-REVIEW.md` の実行結果は `69 assertions passed`。今回の実行は `76 assertions passed`（`test-pistack-title.sh` の追加 7 アサーション分）。
- 修正案: 「REVIEW 005 対応後（テスト追加後）の時点」に直すか、数字を消してコマンドだけにする。
- 確認方法: 文言の一致のみ。テストは変えない。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 網羅に近い。FR-001〜FR-007 / AC-001〜AC-007 の主経路は `test/ichy-mode/test-dispatch.sh`（stderr 1 行の厳密一致、verbose 併存、inherit 4 変種、5 role の skill 名、状態ファイルの 3 行、期限 = `--timeout`+60、dry-run、書けないパス、symlink 先を壊さない、セッション / cwd 分離、exit 7 / timeout / SIGTERM 後の削除、docs 文言）と `test/tooling/test-pistack-title.sh`（overlay / 復帰 / 空 label / 空白入り skill / UI 無し / shutdown / 既定パス key / 別セッション / mtime 6 時間 / 期限優先 / uid / 制御文字）で固定されている。期限と uid は今回ミューテーションで回帰検出力を実測した。
- 追加すべき自動テスト: 本 R-001 は文言アサーション 1 語、本 R-003 は wrapper の失敗メッセージ 1 ケース。表示経路のコードに未テストの分岐は残っていない（空の状態ファイル（1 行目が空）だけ未テストだが、`readOverlay` は `!skill` で null を返す単純な分岐で、既存の「空白入り skill」テストと同じ経路を通る）。
- 自動化できない残余と理由: 実ターミナルへのタイトル描画そのもの（フォント・ウィンドウマネージャ依存）。`setTitle` に渡る文字列までは自動テストで判定済み。
- 手動で確認する場合の手順: なし（UAT を既定の検証手段にしない）。
- 合格条件: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が exit 0 のまま、上記 2 点が追加されていること。

## 良い点

- R-001 / R-002 の修正が「主張」ではなく実際の回帰テストになっている。ミューテーションで期限分岐・uid 比較・dispatch の期限計算のいずれも落ちることをこちらで再現できた。指摘どおりの層（unit + dispatch integration）で入っている。
- 期限テストが (a) 未来 + 古い mtime / (b) 過去 + 新しい mtime の両方向を固定しており、片方向だけの「とりあえず緑」になっていない。dispatch 側も `--timeout 90` の値そのものを検証していて、固定値の書き漏れを検出できる。
- uid テストが `chown`（root 必要）ではなく `process.getuid` の差し替えで拒否経路を通しており、権限の無い環境でも再現できる。差し替えを `finally` で戻している。
- 修正範囲が「テスト + SPEC」に閉じている。表示経路のコード（`dispatch.sh` の解決・書き込み、`pistack-title.ts` の overlay）は REVIEW 005 の時点から行番号まで同一で、修正による新たな regression の入り込む余地が無い。
- `shared/hosts.md` の説明が「どちらが何を読むか」だけでなく「環境変数は ctx から取れないときの上書きにだけ使う」まで書いており、実装の意図と一致している。

## 未確認・前提

- 実ターミナルでの end-to-end（タイトルの実描画）は実行していない。`setTitle` に渡る文字列とハーネスで判定した。
- bash 3.2 実機は無い。`scripts/verify.sh` の `bash -n` とコード読解で確認した（新規コードに bash 4 構文・`set -u` 下の空配列展開は無い）。
- `exposeSessionEnvironment: false` 構成の実機 pi は未確認（R-001 はこの構成が既定でない前提で low）。
- 同一セッション内で子を並列起動すると同じ状態ファイルを共有する（後勝ち・先の終了で削除）。SKILL.md は逐次実行なので仕様内と判断し、指摘にしていない。今回の変更でこの性質は変わっていない。
- `skills/` と `extensions/` が別チェックアウトだと key がずれる（前回からの未解決）。今回も未実測。
- `process.getuid` の差し替えは POSIX 前提（Windows では `getuid` が無い）。テストスイートは bash 前提なので対象外とした。
- 範囲外（`ichy-mode-origin-fetch`）の差分は読んでいない。`verify.sh` が通ったことだけ確認した。

## 次のアクション

- must-fix は無い。R-001 / R-002 / R-003 / R-004 はすべて low / info。未解決の REVIEW が残るため、`cleanup` の対象にはならない。
- R-001 は `shared/hosts.md` の1文、R-004 は SPEC の1語で閉じる。R-003 は wrapper の終了コード分岐とテスト1ケース。
- R-002（50ms tick の同期 I/O）は拡張の構造に触るので、単独の作業単位として `fs.watch` か mtime キャッシュを選ぶ。ASK Q-006 の範囲内。
- 表示仕様そのもの（ASK Q-001〜Q-006）は変更しない。新しい critical / high は無く、実装の欠陥ではなく改善余地として残す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 最終確認（PdM 依頼）

- 入力: `2026-12-03-subagent-model-display-005-REVIEW.md`。R-001〜R-005 を差分・テスト・実行・ミューテーションで確認した。
- R-001 / R-002 / R-005: fixed を確認（ミューテーションで回帰検出力を実測）。R-003 / R-004: open を継続（本 R-001 / R-002）。
- 新規: テスト失敗時の誤診メッセージ（R-003）、SPEC §9 の時点表記（R-004）。
- 表示経路のコードは REVIEW 005 から不変（行番号一致で確認）。修正はテストと SPEC に限定されている。
- 前回レポート `...-005-REVIEW.md` の `status` を `superseded` に更新した（本文は変更していない）。
