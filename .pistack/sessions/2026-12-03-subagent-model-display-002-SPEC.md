---
title: "subagent model display"
slug: "subagent-model-display"
number: 002
date: 2026-12-03
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: subagent model display

## 1. 目的と背景

- 解決する問題: ichy-mode のサブエージェント（execute / review / fix / retro / cleanup）が、解決済みのどのモデルで動いているかが見えない。
- なぜ今か: 依頼は、セッション中に実際のモデルを表示すること。表示先・値の出どころ・寿命は ASK `2026-12-03-subagent-model-display-001-ASK.md` の Q-001〜Q-006（すべて確定）で閉じた。
- 参照した根拠: 上記 ASK。`skills/ichy-mode/scripts/dispatch.sh`（解決と dry-run の `provider` / `model` / `thinking`、`--verbose` の argv、子 stderr の tail）。`extensions/pistack-title.ts`（直近スキル名を残す）。`skills/ichy-mode/SKILL.md` の報告フォーマット。`shared/hosts.md`。`README.md` のタイトル節と ichy-mode 節。`test/ichy-mode/test-dispatch.sh`。`test/tooling/test-pistack-title.sh`。`test/tooling/test-skill-host-drift.sh`（SKILL.md にホスト名を戻さない）。`test/tooling/test-docs-pistack.sh`（`shared/hosts.md` の 64 行目と 104 行目）。

## 2. ユーザーとユースケース

- 主な利用者: ichy-mode を動かしている人（PdM の親プロセス）。
- 代表的なユースケース:
  1. pi で子を起動すると、子の実行中に stderr の1行とターミナルタイトルで、スキル名と解決済みモデルが分かる。子が終わるとタイトルは ichy-mode に戻る。
  2. PdM の最終報告に、起動した役割ごとのモデルが専用の1行で並ぶ。
  3. 解決した model が空のときは `inherit` と出る。子の自己申告は使わない。

## 3. スコープ

### やること

- `skills/ichy-mode/scripts/dispatch.sh` が、通常実行で子の起動前に stderr へ1行出し、同じ値を状態ファイルへ書く。子の終了時にそのファイルを消す。
- `extensions/pistack-title.ts` が状態ファイルを読み、子の実行中だけタイトルを差し替え、ファイルが消えたら直近の pistack スキル名（ichy-mode の実行中なら ichy-mode）に戻す。
- `skills/ichy-mode/SKILL.md` の報告フォーマットに専用の「モデル」行を足す。値の取り方のホスト差分は `shared/hosts.md` に書く。
- `README.md` のタイトル節と ichy-mode 節に、同じ振る舞いを短く書く。
- `test/ichy-mode/test-dispatch.sh` と `test/tooling/test-pistack-title.sh` に自動テストを足す。

### やらないこと

- 子の自己申告（子プロセスの環境や要約）を表示に使わない。
- Cursor / Claude Code のターミナルタイトルは変えない。状態ファイルも `dispatch.sh` も、その2ホストでは使わない。
- 既存の「直近の pistack スキル名を実行後も残す」を、この差し替え以外で変えない。
- `--verbose` の argv 表示と、子 stderr を verbose または失敗のときだけ tail する契約を変えない。
- コミットとプッシュをしない。python などの依存を足さない。状態ファイルをリポジトリ内に置かない。
- `shared/hosts.md` の 64 行目と 104 行目の位置を動かさない。

## 4. 要件

### 機能要件

- [x] FR-001: 通常実行（`--dry-run` でない）では、子に argv を渡す前の解決値で、stderr に次の1行を出す。`dispatch: model <role> <skill> <label>`。`role` は `review` / `fix` / `execute` / `cleanup` / `retro`。`skill` は `ichy-review` / `ichy-fix` / `ichy-execute` / `ichy-cleanup` / `ichy-retrospective`。`--dry-run` ではこの行を出さない。
- [x] FR-002: `label` は dry-run の `provider` / `model` / `thinking` と同じ解決値から作る。model が空なら `inherit`（thinking があれば `inherit <thinking>`）。provider が空で model があるときは `inherit/<model>`。provider と model があるときは `<provider>/<model>`。thinking があれば末尾に空白で続ける。thinking が空なら effort は付けない。model が空のとき provider は既存どおり捨て、label に出さない。
- [x] FR-003: 通常実行では、子の起動前に状態ファイルへ skill と label と期限を書く。1行目が skill、2行目が label、3行目が期限（epoch 秒。`--timeout` + 60秒）。子の終了時（成功、非ゼロ、タイムアウト、SIGTERM）にファイルを消す。書けないときは警告を1行出して続行し、子は起動する。`--dry-run` では書かない。失敗で子を起動しない経路（引数誤り、pi 不在、ネスト）でも書かない。
- [x] FR-004: 状態ファイルのパスは、`ICHY_MODE_TITLE_STATE` が空でなければそのパス。空なら `${TMPDIR:-/tmp}/pistack-subagent-title-<key>`。`TMPDIR` の末尾の `/` は除く。空文字は `/tmp`。`<key>` はリポジトリルートの実パスと、親セッションの id（空なら親の cwd の実パス）を `/` でつないだ文字列の `/` と `:` を `_` にしたもの。親セッションの id は、`dispatch.sh` が bash ツールの子に注入される `PI_SESSION_ID`、拡張が `ctx.sessionManager.getSessionId()` から取る（pi は `PI_SESSION_ID` を拡張の環境に入れないため）。両者は同じ値になる。拡張は bash の出力を解析せず、このパスを自分で計算する。
- [x] FR-005: 拡張は、状態ファイルがある間、タイトルを `<base> · <skill> <label>` にする。label の行が空なら `inherit`。ファイルが消えたら、直近の pistack スキル名に戻す（子のスキル名は残さない）。UI が無いときは `setTitle` しない。`session_shutdown` では監視を止め、pi の既定タイトルへ戻す。
- [x] FR-006: PdM の最終報告は、結果の行とは別の「モデル」1行に、起動した役割だけを起動順で ` / ` 区切りにする。各値は `<provider>/<model> <effort>`。空の決まり方は FR-002 と同じ。子が自分で書いたモデルは使わない。ホストごとの取り方は `shared/hosts.md` に書き、SKILL.md にはホスト名を戻さない。
- [x] FR-007: Cursor / Claude Code の報告値は、Task / `Agent` に渡した model slug。省略したときは `inherit`。`dispatch.sh` と状態ファイルは使わない。

### 非機能要件

- [x] NFR-001: 子の stderr を親の stderr に tail するのは、従来どおり `--verbose` または子の終了コードが非ゼロのときだけ。成功かつ非 verbose では、子の stderr は出さず、FR-001 の1行だけが親の追加分である。
- [x] NFR-002: `--verbose` は従来の `dispatch: <role> (cwd=` と `dispatch: argv:` を出す。FR-001 の行はそれとは別行である。
- [x] NFR-003: bash は 3.2 互換（bash 4 のパラメータ展開を使わない。`set -u` 下で空配列を展開しない）。拡張のテストは node 22.6+ で、pi を起動しない。
- [x] NFR-004: 受け入れ基準は `test/ichy-mode/test-dispatch.sh` と `test/tooling/test-pistack-title.sh` で判定する。手動確認は残さない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `PI_PROVIDER=cursor` `PI_MODEL=grok-4.7@500k` `PI_REASONING_LEVEL=high` で `execute` を通常実行すると、stderr に `dispatch: model execute ichy-execute cursor/grok-4.7@500k high` がある。stdout は子の要約だけである。子が stderr に印を書いても、非 verbose かつ exit 0 の親 stderr にはその印が無い。
- [x] AC-002: 同じ解決で `--verbose` のとき、親 stderr に AC-001 の行と `dispatch: execute (cwd=` と `dispatch: argv:` があり、子の stderr の印もある。
- [x] AC-003: model も thinking も空の通常実行は `dispatch: model review ichy-review inherit`。thinking だけ `high` のときは `dispatch: model review ichy-review inherit high`。provider 無しで model と thinking があるときは `inherit/<model> <thinking>`。provider と model があり thinking が空のときは `<provider>/<model>` で末尾に effort が無い。provider だけで model が無い通常実行は、既存の警告に加え `inherit` の行になる。
- [x] AC-004: 通常実行の子がスリープしている間、状態ファイルの1行目は skill、2行目は label である。終了後はファイルが無い。`--dry-run` は `dispatch: model` を出さず、状態ファイルを作らない。dry-run の stdout の `provider=` / `model=` / `thinking=` は従来どおり。
- [x] AC-005: `review` / `fix` / `execute` / `cleanup` / `retro` の通常実行は、それぞれ `ichy-review` / `ichy-fix` / `ichy-execute` / `ichy-cleanup` / `ichy-retrospective` を stderr の行に含む。子の exit 7、タイムアウト 124、親への SIGTERM のあと、状態ファイルは残らない。
- [x] AC-006: 拡張で直近が `ichy-mode` のとき、状態ファイルに `ichy-execute` と `cursor/grok-4.7@500k high` を書くと、タイトルは `<base> · ichy-execute cursor/grok-4.7@500k high` になる。`agent_settled` では戻らない。ファイルを消すと `<base> · ichy-mode` に戻り、`ichy-execute` のまま残らない。2行目が空なら `<base> · <skill> inherit`。UI 無しでは `setTitle` しない。`session_shutdown` のあとファイルを書いてもタイトルは既定のままである。
- [x] AC-007: `skills/ichy-mode/SKILL.md` の報告フォーマットに `モデル:` があり、結果の行に付けないこと、`inherit`、子が自分で書いたモデルは使わないこと、`HOSTS.md` を見ることが書かれている。`shared/hosts.md` に `dispatch: model`、`ICHY_MODE_TITLE_STATE`、`ichy-retrospective`、Cursor / Claude Code は渡した slug か `inherit` であることが書かれ、64 行目は `.pistack/` を含み、104 行目は従来の引用のままである。`README.md` は、子の実行中だけタイトルを差し替え、終わると `ichy-mode` に戻すこと、および「モデル」行に触れている。`親はずっと` は README に残っていない。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-mode/scripts/dispatch.sh`、`extensions/pistack-title.ts`、`skills/ichy-mode/SKILL.md`、`shared/hosts.md`（末尾に節を足す）、`README.md`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`、この SPEC。
- 既存パターンとの整合: 解決順は `dispatch.sh` の既存の3段（明示 env、ロール設定、親の `PI_*`）。表示は dry-run と同じ変数を使う。タイトルの接頭辞は既存の `baseTitle`。直近スキルを残す経路は、状態ファイルが無いときの `apply` のまま。
- データ・API・権限: 状態ファイルは `/tmp`（または `TMPDIR` / `ICHY_MODE_TITLE_STATE`）。リポジトリには書かない。中身は3行（skill / label / 期限）。書き込みは一時ファイルを `mv` して差し替える。拡張は短い間隔でそのパスを読む。
- 代替案と却下理由: stderr を拡張が解析する案は Q-002 で却下。子の自己申告は親の環境を継承してずれるため使わない。終了後も子の名前を残す案は Q-003 で却下。空の model を空欄や unknown にする案は Q-004 で却下。

前提（現状維持。書いてない端はこう閉じる）:

- thinking が空のときは effort 語 `inherit` を足さない。`inherit` は model が空のときの表示、または provider が空で model があるときの provider 側だけに使う。
- 状態ファイルの skill に空白が含まれる、または1行目が空のときは、拡張はタイトルを変えない。
- `ICHY_MODE_TITLE_STATE` のディレクトリは作らない。書けないときは警告を1行出して続行し、子は起動する。
- オーバーレイ中も `active`（直近スキル）は子の名前に書き換えない。解除時は解除時点の `active` を優先し、無いときはファイル出現前の直近スキルに戻す。直近が無いときは pi の既定タイトルに戻す。
- SIGKILL などで残った状態ファイルは、3行目の期限（`--timeout` + 60秒）を過ぎると拡張が無視する。期限行が無い旧形式（2行）だけ、更新から6時間を過ぎると無視する。
- Cursor / Claude Code の報告に effort は付けない。slug か `inherit` だけである。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 通常実行。子が stderr に印 | モデル行あり。印は出ない。stdout は子の要約 |
| AC-002 | integration | `--verbose` | モデル行、argv、子の印 |
| AC-003 | integration | 空、thinking のみ、provider 無し、effort 無し、provider のみ | label が FR-002 のとおり |
| AC-004 | integration | スリープ中のファイル、終了後、dry-run | 3行（skill / label / 期限）が一致。終了後と dry-run はファイル無し。dry-run にモデル行無し |
| AC-005 | integration | 5 role、exit 7、timeout、SIGTERM | skill 名。ファイルは残らない |
| AC-006 | unit | 状態ファイルの出現と削除、空 label、UI 無し、shutdown | タイトルの差し替えと復帰 |
| AC-007 | integration | SKILL / hosts / README の文言 | 固定文字列がある。hosts の 64 と 104 は動かない |

- 自動化できない残余と理由: なし
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- なし。Q-001 は stderr と報告の両方に加え、pi のタイトルにも出す。Q-002 は状態ファイルと、タイトルに子スキル名も出す。Q-003 は子の実行中だけで、終了時に消して ichy-mode に戻す。Q-004 は空なら `inherit`。Q-005 は報告の専用1行。Q-006 は dispatch、拡張、SKILL、hosts、README、両テストを含め、コミットしない。書いてない端は §6 の前提（現状維持）で閉じた。

## 9. 実装メモ

- 変更ファイル: `skills/ichy-mode/scripts/dispatch.sh`、`extensions/pistack-title.ts`、`skills/ichy-mode/SKILL.md`、`shared/hosts.md`（末尾の節）、`README.md`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`、この SPEC。
- 検証コマンドと結果（2026-12-03 の REVIEW 005 対応後（テスト追加後）の時点。以後は数字だけに依存しない）: `env -u ICHY_MODE_SUBAGENT bash test/ichy-mode/test-dispatch.sh` は exit 0（`test-dispatch: OK`）。`env -u ICHY_MODE_SUBAGENT bash test/tooling/test-pistack-title.sh` は exit 0（`pistack-title: 76 assertions passed` + dispatch integration 2件 + `test-pistack-title: OK`）。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。
- 残課題: なし
- 実装: 表示ラベルは dry-run と同じ `provider` / `model` / `thinking` から作る。model が空なら `inherit`（thinking があれば続ける）。provider が空で model があるときは `inherit/<model>`。thinking が空なら effort は付けない。通常実行だけ stderr に `dispatch: model <role> <skill> <label>` を出し、同じ3行（期限を含む）を状態ファイルへ書く。パスは `ICHY_MODE_TITLE_STATE` か `${TMPDIR:-/tmp}/pistack-subagent-title-<実パスキー>`。子の終了、タイムアウト、SIGTERM では EXIT で消す。`--dry-run` では出さない。子 stderr の tail は従来どおり `--verbose` か失敗のときだけ。拡張は 50ms ごとにそのファイルを読み、ある間だけタイトルを差し替える。消えたら差し替え前のスキル名に戻す。`session_shutdown` では監視を止める。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-03 | 002 | 初版 |
| 2026-12-03 | 002 | 初回実装。受け入れ基準を満たした。 |
| 2026-12-03 | 002 | レビュー対応。状態ファイルを親セッション単位に分け、書けないときは続行し、古いファイルを無視する。解除先は解除時点の active を優先する。 |
| 2026-12-03 | 002 | レビュー対応（R-001〜R-004）。拡張の key を ctx のセッション id にし、期限行と制御文字・所有者・noclobber の防御を足した。 |
| 2026-12-03 | 002 | レビュー対応（REVIEW 005 R-005）。§6 の中身を3行、前提の古さ判定を期限優先に直し、§9 の検証結果を実測値に合わせた。 |
