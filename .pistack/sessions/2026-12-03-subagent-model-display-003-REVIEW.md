---
title: "subagent model display"
number: 003
date: 2026-12-03
reviewer: "agent"
target: "git diff (uncommitted): dispatch.sh, extensions/pistack-title.ts, skills/ichy-mode/SKILL.md, shared/hosts.md, README.md, test/ichy-mode/test-dispatch.sh, test/tooling/test-pistack-title.sh; .pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md"
scope: "全件（SPEC の FR-001..FR-007 / NFR-001..NFR-004 / AC-001..AC-007 と、状態ファイルの寿命・競合、タイトル復帰、bash 3.2 互換、既存テスト契約）"
severity: { critical: 0, high: 1, medium: 4, low: 1, info: 0 }
status: superseded
supersedes: []
---

# REVIEW: subagent model display

## 対象と範囲

- 対象: ASK `2026-12-03-subagent-model-display-001-ASK.md`（Q-001〜Q-006 確定）と SPEC `2026-12-03-subagent-model-display-002-SPEC.md`、および SPEC に対応する未コミット差分 7 ファイル。
  - `skills/ichy-mode/scripts/dispatch.sh`
  - `extensions/pistack-title.ts`
  - `skills/ichy-mode/SKILL.md`
  - `shared/hosts.md`
  - `README.md`
  - `test/ichy-mode/test-dispatch.sh`
  - `test/tooling/test-pistack-title.sh`
- 範囲外: `.pistack/sessions/` 配下の他ファイル（ASK / SPEC / 他セッションの REVIEW）はレビュー対象にしない。差分は上記 7 ファイルだけで、範囲外のコード変更は無い。
  - 他の未完了セッション（対象にしない）: `ichy-retrospective`（review-open, 004）、`ichy-mode-origin-fetch`（review-open, 006）、`ichy-setup-cross-host-write`（review-open, 002）。
- 参照した根拠: 上記 diff、SPEC、ASK、`shared/hosts.md`、`skills/ichy-review/HOSTS.md`、`scripts/verify.sh`、`test/tooling/test-hosts-doc.sh`、pi 拡張の型（`ExtensionAPI` / `ExtensionContext`）。実行した検証: `env -u ICHY_MODE_SUBAGENT bash test/ichy-mode/test-dispatch.sh`（exit 0）、`env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh`（54 assertions, exit 0）、`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh`（all checks passed）。追加で、fake pi を使った実プロセス実験（別 `--cwd` の同時実行、SIGTERM / SIGHUP / SIGKILL、書けない状態パス）を行った。

## 要約

- 判定: 要修正。表示の値・書式・寿命（成功/失敗/タイムアウト/SIGTERM）は SPEC どおりで、AC-001〜AC-007 は自動テストで概ね担保されている。
- ただし状態ファイルの既定パスが pistack のインストール先だけで決まり、別セッション・別プロジェクトの実行と衝突する（実測で再現）。表示専用の失敗が dispatch 全体を止める点と、SIGKILL 残骸・テストの非隔離も直すべき。

## 指摘事項

### R-001 [high] 既定の状態ファイルパスが親セッションを区別せず、別ターミナル / 別プロジェクトの子と衝突する

- 観点: correctness / edge-cases（並行性）
- 場所: `skills/ichy-mode/scripts/dispatch.sh:328-343`、`extensions/pistack-title.ts:77-88`、`shared/hosts.md:134`
- 問題: 既定パスの `<key>` は「スクリプト / 拡張の実パスから求めた pistack リポジトリルート」だけである。pistack を1つインストールして使う限り、プロジェクトや親 pi セッションが違っても全 ichy-mode が同じ `/tmp/pistack-subagent-title-<key>` を共有する。結果として、(1) 別セッションの子が走るとそのセッションのタイトルまで子のスキル名に切り替わる、(2) 片方の子が終了したときの `rm -f` が他方の実行中の状態ファイルまで消し、他方の表示が早期に戻る。
- 根拠: 実測。`--cwd` だけが異なる 2 プロセス（projA の `review` と projB の `fix`）を同時に起動すると、両方が `/tmp/pistack-subagent-title-_home_ichy_workspace_pistack` を書き、後勝ちで `ichy-fix` になった。projA を SIGTERM した時点でファイル自体が消え、projB はまだ実行中だった。SPEC FR-004 はこの key を明記しているが、ASK Q-002 / Q-003（状態ファイル経由・実行中だけ）の意図（そのセッションの子の表示）を満たさない。
- 修正案: key に親セッションの識別子を足す。`PI_SESSION_ID`（dispatch は親から継承し、拡張は自分の `process.env.PI_SESSION_ID` を読める）を使い、空なら親の cwd 実パスを使う。`shared/hosts.md` のパス説明も同じ規則に更新する。
- 確認方法: integration テストを追加する。2 プロセス（別 `--cwd` か別 `PI_SESSION_ID`）の既定パスが異なること、A の終了が B の状態ファイルを消さないこと、B のファイル内容が B の skill / label のままであることを確認する。
- 状態: fixed

### R-002 [medium] 状態ファイルを書けないと dispatch 全体が子を起動せずに失敗する

- 観点: errors / edge-cases
- 場所: `skills/ichy-mode/scripts/dispatch.sh:350-356`、`skills/ichy-mode/scripts/dispatch.sh:372-374`
- 問題: `set -euo pipefail` のため、`printf ... >"$tmp"` か `mv -f` が失敗すると `write_title_state` が落ち、dispatch は子を起動しないまま exit 1 で終わる。モデル行も出ない。タイトル表示だけの付加機能が、レビューや実装の本処理を止める。SPEC §6 は「書けないときは dispatch.sh の失敗とする」と決めているが、これは ASK Q-001〜Q-006 に無い新しい失敗モードである（サンドボックスや read-only な TMPDIR で本体が動かなくなる）。
- 根拠: 実測。`ICHY_MODE_TITLE_STATE=/nonexistent/dir/state` で `dispatch.sh execute` は exit=1、stdout 空、fake pi の出力も無し（子は起動していない）。stderr は bash のリダイレクトエラー1行のみ。
- 修正案: 現状維持（従来の dispatch の振る舞いを保つ）。状態ファイルの書き込み失敗は stderr に警告を1行出して続行し、子の起動とモデル行の出力は行う。`title_state` は書けたときだけ設定して EXIT で消す。
- 確認方法: テスト（integration）: 書けない状態パスでも子が起動し exit 0 になり、stderr に `dispatch: model ...` と警告が出る。
- 状態: fixed

### R-003 [medium] テストケース不十分: dispatch が書く既定パスと拡張が読む既定パスが一致することを検証していない

- 観点: tests
- 場所: `test/ichy-mode/test-dispatch.sh:578-601`、`test/tooling/test-pistack-title.sh:30-38, 444-471`、`extensions/pistack-title.ts:77-88`、`skills/ichy-mode/scripts/dispatch.sh:328-343`
- 問題: 両テストは「同じ規則をテスト側でもう一度実装」し、それぞれ自分の側だけを確かめている（dispatch 側は `script_real`、拡張側は `realpathSync(extPath)` からパスを再計算）。そのため dispatch と拡張の key 計算がずれても両テストは緑のまま、実機ではタイトルが一度も差し替わらない。FR-004 の「拡張は dispatch と同じパスを計算する」は現在、実装の一致に依存していて回帰検知がない。
- 根拠: テストコードのパス再計算箇所（上記行）。実装は現時点で一致している（`repo_root` と `repoRoot` は同じ規則）が、一致を直接突き合わせるテストは無い。
- 修正案: integration テストを1本足す。`TMPDIR` をテスト専用ディレクトリにしたうえで fake pi で `dispatch.sh` を起動し、子の実行中に実際にできた状態ファイルのパスを node ハーネスへ渡して、タイトルが `<base> · <skill> <label>` になることを確認する（両者の規則を共有ヘルパに寄せられればなお良い）。
- 自動化できない残余と理由: なし。実 pi の起動は不要（fake pi とハーネスで経路を再現できる）。
- 手動で確認する場合の操作と合格条件: なし（自動化する）。
- 状態: fixed

### R-004 [medium] SIGKILL / クラッシュ後は状態ファイルが残り、タイトルが子のまま固定される

- 観点: edge-cases / errors（寿命）
- 場所: `extensions/pistack-title.ts:90-106, 175-182`、`skills/ichy-mode/scripts/dispatch.sh:213-222`
- 問題: EXIT trap は SIGKILL では実行されないため、dispatch が `kill -9` されたり OS が落ちたりすると状態ファイルが残る。拡張はファイルの mtime も所有者も見ず、存在する限り overlay を出し続けるので、そのセッションのタイトルは次の dispatch まで（場合によっては永久に）子のスキル名のままになる。ASK Q-003 の「子の実行中だけ」に反する。
- 根拠: 実測。子のスリープ中に dispatch を SIGKILL すると状態ファイルが残った。SIGTERM / SIGHUP / タイムアウト / 子の非ゼロ終了では消えることを確認済み（AC-005 の範囲は満たす）。
- 修正案: 拡張側で古さを判定する。mtime が一定時間（`ICHY_MODE_TIMEOUT` 相当 + 余裕、既定 1800s 超）より古いファイルは無視して overlay を出さない。もしくは dispatch が pid（と開始時刻）を3行目に書き、拡張が生存確認して死んでいれば無視する。`shared/hosts.md` / README の「子の終了時に消える」に、強制終了時は拡張が古いファイルを無視する旨を足す。
- 確認方法: unit テスト（拡張）: mtime を古くした状態ファイルではタイトルが変わらない / 既存 overlay は解除される。
- 状態: fixed

### R-005 [medium] テストが既定パスを共有するため、並行実行や実行中の ichy-mode と衝突して落ちる

- 観点: tests
- 場所: `test/ichy-mode/test-dispatch.sh:578-601`、`test/tooling/test-pistack-title.sh:452-471`
- 問題: 既定パスを見るケースが実マシンの `/tmp/pistack-subagent-title-<pistack key>` をそのまま使う。他の ichy-mode の子や、同じ既定パスを使う別テストが同時に走っていると「default state path is already in use」で失敗する。`scripts/verify.sh` は逐次実行なので通るが、テストの隔離が無く、実行環境に依存する偽陽性になる。
- 根拠: 実測。2つの新テストを同時に実行すると `test-pistack-title.sh` が `FAIL default state path is already in use` で 1 件失敗した（単独実行では 54/54 成功）。
- 修正案: 既定パスを見るケースだけ `TMPDIR` をそのテスト専用の一時ディレクトリにして隔離する（両スクリプト）。R-001 を直せば同じ key でもセッションが分かれるが、テストの隔離はそれとは独立に必要。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし。
- 状態: fixed

### R-006 [low] overlay 解除先が「出現前の active」固定で、overlay 中に active が変わると古い名前が残る

- 観点: correctness
- 場所: `extensions/pistack-title.ts:138-158`
- 問題: `endOverlay` は `returnActive`（overlay 出現前の `active`）だけを使い、現在の `active` を見ない。overlay 中に別の pistack スキルが `start` / `tool_result` で active になると、解除直後のタイトルだけ古いスキル名になる（次の `agent_start` の `apply` で自己修正する）。SPEC §6 の前提（戻す先は出現前）どおりの実装だが、解除時点の状態と食い違う。
- 根拠: コード（`beginOverlay` / `endOverlay` / `apply`）。現状の ichy-mode の逐次実行では active は overlay 中に変わらないため実害は小さい。
- 修正案: 解除時は `active` を優先し、`active` が null のときだけ `returnActive` に落とす（SPEC §6 の前提を同じ変更で更新する）。
- 確認方法: unit テスト（拡張）: overlay 中に `start` で active を変え、状態ファイル削除後のタイトルが新しい active になること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001〜AC-005 は `test/ichy-mode/test-dispatch.sh`（fake pi）、AC-006 は `test/tooling/test-pistack-title.sh`（node ハーネス）、AC-007 は両スクリプトの文言アサーションで担保されている。`verify.sh` は exit 0。
- 追加すべき自動テスト:
  - integration: dispatch → 実ファイル → 拡張ハーネスの縦通し（R-003）。
  - integration: 2 セッション / 2 プロジェクトの同時 dispatch でパスが分かれ、互いのファイルを消さない（R-001）。
  - integration: 書けない状態パスでも子が起動し exit 0、警告 + モデル行が出る（R-002）。
  - unit: 古い mtime の状態ファイルを無視する（R-004）。
  - unit: overlay 中に active が変わったときの解除先（R-006）。
  - tests: 既定パスのケースを `TMPDIR` で隔離する（R-005）。
- 自動化できない残余と理由: 無し。実 pi の起動は不要（fake pi とハーネスで同じ経路を通せる）。実ターミナルのタイトル描画そのものは自動化しないが、`setTitle` の呼び出し内容で判定できる。
- 手動で確認する場合の手順: なし（UAT を既定の検証手段にしない）。
- 合格条件: 上記の追加テストが `scripts/verify.sh` に含まれて exit 0。

## 良い点

- 状態ファイルは同一ディレクトリの一時ファイルを `mv -f` で差し替えており、拡張が部分的な2行を読む競合が無い。
- 掃除を EXIT trap に集約し、成功・子の非ゼロ・タイムアウト（124）・SIGTERM/SIGHUP で残らないことを実測で確認できた。`--keep-tmp` の既存メッセージも維持されている。
- label の決め方が dry-run の解決値と一致し、AC-003 の端（inherit / inherit high / inherit/<model> / effort 無し / provider のみ）がテストで固定されている。
- SKILL.md にはホスト名を戻さず HOSTS.md を参照させており、`test-skill-host-drift.sh` / `test-hosts-doc.sh` と整合する。
- `--dry-run` と `--verbose` の既存契約（行の有無・argv・子 stderr の tail）を変えず、既存テストも更新されている。

## 未確認・前提

- 実 pi での end-to-end（実ターミナルのタイトル表示、子の実起動）は実行していない。fake pi と node ハーネスのみ。
- bash は 5.1 で実行した。bash 3.2 実機は無く、`verify.sh` の grep（bash 4 のパラメータ展開）とコード読解で確認した。新規コードに bash 4 構文・`set -u` 下の空配列展開は無いと判断した。
- PdM の最終報告の「モデル」行は SKILL.md / hosts.md の文面のみで、コードによる強制は無い（仕様どおり）。
- `--cwd` が別でも `repo_root` が同じになることは実測で確認した。逆に、スキルのリンク先と拡張のリンク先が別チェックアウトだと key がずれてタイトルが出ない可能性がある（未実測、設計上の前提）。

## 次のアクション

- R-001（セッション識別子を key に追加）と R-002（書けないときは続行）を先に直す。続けて R-003〜R-005 のテストを追加し、R-004 / R-006 の拡張側の扱いを決める。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001〜R-006

- R-001 fixed: 既定パスの `<key>` を「リポジトリルート + 親セッション（`PI_SESSION_ID`、空なら親 cwd の実パス）」に変えた。dispatch と拡張で同じ規則。`shared/hosts.md` / README も更新。2 セッション同時実行と cwd フォールバックの integration テストを追加。
- R-002 fixed: 状態ファイルを書けないときは stderr に警告1行を出して続行し、子の起動とモデル行はそのまま行う。`title_state` は書けたときだけ設定する。書けないパスでも子が起動し exit 0 になるテストを追加。
- R-003 fixed: `test/tooling/test-pistack-title.sh` に縦通しテストを追加。専用 `TMPDIR` + `PI_SESSION_ID` で fake pi の dispatch を実行し、拡張が既定パスを自分で計算して同じファイルを読むことを確認（キー計算のずれを検知する）。
- R-004 fixed: 拡張が状態ファイルの mtime を見て、6時間より古いものは無視する（`MAX_STATE_AGE_MS`）。古いファイルではタイトルが変わらず、表示中の overlay も解除される unit テストを追加。`shared/hosts.md` / README に明記。
- R-005 fixed: 既定パスを見るケースを `TMPDIR`（と `PI_SESSION_ID`）で隔離した。dispatch 側はテスト専用 `TMPDIR`、拡張側は `mkdtempSync` の専用ディレクトリを使う。並行実行でも「already in use」にならない。
- R-006 fixed: `endOverlay` は解除時点の `active` を優先し、無いときだけ出現前の `returnActive` に落とす。overlay 中に active を変えてからファイルを消す unit テストを追加。
- SPEC 更新: FR-003 / FR-004 / §6 の前提（書けないときは続行、key、解除先、古いファイル）を実装に合わせた。FR-007 や表示先・書式・寿命の決定は変えていない。
- 検証: `env -u ICHY_MODE_SUBAGENT bash test/ichy-mode/test-dispatch.sh` → `test-dispatch: OK`。`env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh` → `pistack-title: 61 assertions passed` + `1 assertions passed (dispatch integration)` + `test-pistack-title: OK`。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（exit 0）。
- 補足: 作業中に他セッション（`ichy-mode-origin-fetch`）の未コミット差分が並行して増えた。こちらの変更は上記ファイルに限定し、他セッションのファイルには触れていない。初回の verify はその並行更新中の `test-fetch-origin.sh` で一時的に失敗したが、再実行で全通過した。
- 触ったファイル: `skills/ichy-mode/scripts/dispatch.sh`、`extensions/pistack-title.ts`、`shared/hosts.md`、`README.md`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`、`.pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md`、この REVIEW。
- 追加発見: なし。
