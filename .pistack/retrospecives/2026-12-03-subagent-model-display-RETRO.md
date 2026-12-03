---
title: "subagent model display"
slug: "subagent-model-display"
session_date: 2026-12-03
date: 2026-12-03
sources:
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-003-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-004-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-005-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-006-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-001-ASK.md"
session_id: "subagent-model-display/2026-12-03/2"
status: draft
---

# RETRO: subagent model display

## 対象セッション

- slug: subagent-model-display
- セッション開始日: 2026-12-03
- ファイル:
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-002-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-003-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-004-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-005-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-006-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-subagent-model-display-001-ASK.md

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 モデルは stderr の1行と PdM の専用行。pi は実行中だけタイトルにも出す

- 背景: 通常実行では解決済みモデルが出ない。`--dry-run` のときだけ `provider` / `model` / `thinking` が出る。
- 決定: (ASK Q-001 c) 両方。加えて pi はターミナルタイトル。stderr は子の起動前に `dispatch: model <role> <skill> <label>`。`--dry-run` では出さない。PdM の最終報告は結果の行とは別の「モデル」1行に、起動した役割だけを起動順で ` / ` 区切り。
- 理由: bash 呼び出しは子の終了まで返らないため、起動時表示は完了後にまとめて見える。タイトルは実行中に見える必要がある。
- 影響: `--verbose` の argv 行とは別行。子 stderr の tail は従来どおり verbose か非ゼロのときだけ。SKILL.md にホスト名は戻さず HOSTS を参照する。

### D-002 表示する値は dispatch の解決値。空の model は inherit

- 背景: 子は親の `PI_*` を継承するため、自己申告は上書きされた実際値とずれる。
- 決定: dry-run と同じ `provider` / `model` / `thinking`。model が空なら `inherit`（thinking があれば続ける）。provider が空で model があるときは `inherit/<model>`。両方あれば `<provider>/<model>`。thinking が空なら effort は付けない。model が空のとき provider は捨てる。子が自分で書いたモデルは使わない（Q-004 a、Q-005 b）。
- 理由: 子の自己申告、空欄、unknown は Q-004 で却下。stderr を拡張が解析する案は Q-002 で却下。
- 影響: `provider` と `model` の両方に vendor が入ると二重に見える。004 R-006 は ASK どおりで wontfix。Cursor / Claude の報告に effort は付けない。

### D-003 状態ファイルは子の実行中だけ。終了で消して ichy-mode に戻す

- 背景: 直近スキル名を残す既存のタイトルでは、今動いている子のモデルが分からない。
- 決定: 子の起動前に状態ファイルへ skill / label / 期限（epoch。`--timeout` + 60秒）の3行。終了時（成功、非ゼロ、タイムアウト、SIGTERM）に消す。拡張はファイルがある間だけ `<base> · <skill> <label>`。消えたら直近の pistack スキル名（ichy-mode 実行中なら ichy-mode）。子のスキル名は残さない（Q-002 b、Q-003 b）。
- 理由: 終了後も子の名前を残す案は Q-003 で却下。
- 影響: SIGKILL で残ったファイルは期限を過ぎると無視。期限行が無い旧形式だけ、更新から6時間で無視。overlay 解除は解除時点の `active` を優先。`--dry-run`、引数誤り、pi 不在、ネストでは書かない。

### D-004 状態ファイルの key はリポジトリ実パスと親セッション

- 背景: key が pistack のインストール先だけだと、別ターミナル / 別プロジェクトが同じ `/tmp` ファイルを共有し、終了時の削除が他方の表示を消した。
- 決定: `ICHY_MODE_TITLE_STATE` があればそれ。無ければ `${TMPDIR:-/tmp}/pistack-subagent-title-<key>`。`<key>` はリポジトリルートの実パスと、親セッション id（空なら親 cwd の実パス）。dispatch は bash ツールが注入する `PI_SESSION_ID`。拡張は `ctx.sessionManager.getSessionId()`（pi は `PI_SESSION_ID` を拡張の環境に入れない）。
- 理由: 環境変数を拡張が読む案は実ホストで一致しない（004 R-001）。
- 影響: 両者の一致は、bash ツールが `PI_SESSION_ID` を子に注入する既定構成が前提。006 R-001 はこの条件文が HOSTS に無いことを open のまま残した（コードは現状維持）。

### D-005 状態ファイルが書けなくても子は起動する

- 背景: 書き込み失敗が `set -e` で dispatch 全体を止め、表示専用の失敗でレビューや実装が動かなくなった。
- 決定: 警告を1行出して続行する。モデル行は出す。`title_state` は書けたときだけ終了時に消す。ディレクトリは作らない。
- 理由: SPEC が一度「書けないときは失敗」としたのは ASK に無い失敗モードだった（003 R-002）。
- 影響: 書けないパスの integration。表示が無くても本処理は進む。

### D-006 Cursor / Claude Code は渡した slug か inherit。状態ファイルは使わない

- 背景: その2ホストは `dispatch.sh` を通らない。
- 決定: 報告値は Task / `Agent` に渡した model slug。省略時は `inherit`。effort は付けない。タイトルも状態ファイルも変えない（Q-006 の範囲に文書とテストを含める。コミットはしない）。
- 理由: 状態ファイル経路は pi の dispatch 専用。
- 影響: HOSTS の「サブエージェントのモデル表示」。`shared/hosts.md` の 64 行目と 104 行目は動かさない。

## 学び・教訓

- 表示専用の失敗で本体の dispatch を止めない。書けないときは警告して子を起動する。
- 拡張と bash 子で同じ key を作るとき、拡張の環境に無い変数を前提にしない。拡張は ctx、dispatch は bash ツールが注入する値、と読み手を分ける。
- 既定パスを共有するテストは `TMPDIR` で隔離する。並行実行や実行中の ichy-mode で偽陽性になる。
- 回帰は「テストが緑」ではなく、分岐を無効化した変異で落ちるところまで見る（期限・uid・dispatch の期限計算）。

## 再利用できるパターン

- 解決値の表示は dry-run が既に出している変数から label を作り、通常実行だけ stderr と状態ファイルに出す。
- 状態ファイルは同一ディレクトリの一時ファイルを `mv` して差し替える。掃除は EXIT trap に集約する。
- 古い残骸はプロセス生存確認ではなく期限（`--timeout` + 余裕）で無視する。期限行が無い旧形式だけ固定の経過時間に倒す。

## 想定外だったこと

- 期待: `PI_SESSION_ID` を拡張も読める。実際: pi は bash ツールの子にだけ注入し、拡張の環境には入れない。key がずれてタイトルが出ない。備え: 拡張は `getSessionId()`、dispatch は注入された `PI_SESSION_ID`。
- 期待: インストール先だけで key は一意。実際: 別 cwd の2プロセスが同じファイルを奪い、片方の SIGTERM が他方の実行中ファイルを消した。備え: key に親セッション（空なら cwd）を足す。
- 期待: 状態ファイルは付加機能なので、書けなくても従来どおり動く。実際: リダイレクト失敗で子が起動しなかった。備え: 書き込み失敗は警告して続行。
- 期待: 終了時に消せばタイトルは子の実行中だけ。実際: SIGKILL では EXIT trap が走らず、タイトルが子のまま残る。備え: 3行目の期限を過ぎたファイルを拡張が無視する。

## 次回への申し送り

- 006 は `status: open`。must-fix は無い。open のまま: R-001（HOSTS に `exposeSessionEnvironment: false` ではタイトルが出ない、という条件文が無い。コードは現状維持）、R-002（50ms ごとの `statSync` / `readFileSync`。`fs.watch` か mtime キャッシュは未着手）、R-003（ハーネス失敗を「node が古い」と断定する）、R-004（SPEC §9 の時点ラベルが 69 ではなくテスト追加後の 76 を「REVIEW 005 対応時点」と書いている。info）。
- `skills/` と `extensions/` が別チェックアウトだと key がずれる、は未実測のまま。bash 3.2 実機は無い。実ターミナルの描画は `setTitle` の文字列まで。
- 同一セッションで子を並列にすると状態ファイルは後勝ち。SKILL は逐次なので仕様内。表示仕様（Q-001〜Q-006、すべて確度 確定）は変えない。
