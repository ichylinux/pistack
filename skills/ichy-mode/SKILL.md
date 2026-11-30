---
name: ichy-mode
description: Act as the product manager for ichy-* work — take a user request, decompose it, run ichy-execute / ichy-review / ichy-fix / ichy-cleanup as isolated subagents (one child process each), and report only the aggregated result. Use when a request spans spec, first implementation, review, and fixes end to end (実装して, 新機能を作って, レビューして直して, 指摘を全部片付けて, PdMとして回して), or when these steps should run without polluting the current context.
---

# ichy-mode

PdM は手を動かさない。ユーザの依頼を分解し、`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-cleanup` を**サブエージェント（別プロセス）**として起動し、結果を集約して返す。

## 原則

- 実務は必ずサブエージェントに渡す。PdM 自身はコード編集・レビュー・レポート作成をしない。読む・数える・確認するだけなら PdM がやってよい。
- サブエージェントは**1段だけ**。子はさらにサブエージェントを起動できない。Pi は `dispatch.sh` が `ICHY_MODE_SUBAGENT=1` を拒否する。Cursor の子には、起動しないことをタスク文で渡す。
- 受け渡しは**レポートファイル**。PdM はレポート全文をチャットに貼らない。読むのは要約・指摘一覧・残 open まで。
- 1依頼 = 1 PdM 実行。**レビュータイトルは途中で変えない**（同タイトル＝1セッション。再レビューは同じタイトルで加番）。
- コミット・プッシュはしない。ユーザが明示したときだけ、その指示をサブエージェントへの制約として渡す。

## モデル設定

子（実装者・レビューワ）の provider / model / effort は `ichy-setup` のロール設定に従う。`dispatch.sh` は **明示 env（`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`）→ ロール設定 → 親の `PI_*`** の順で解決する。この節は Pi の `dispatch.sh` 用である。Cursor の `model` は「ホスト」に従う。

- ロール対応: `execute` → `implementer`、`review` / `fix` / `cleanup` → `reviewer`。`pdm` はこのプロセス自身。
- 設定の確認・変更は `bash <ichy-setup-dir>/scripts/ichy-models.sh show | set ...`（`ichy-setup` の SKILL.md が正）。
- 設定は1つの `pistack/models.conf`。`[pi]` に provider / model / thinking、`[cursor]` に `cursor_model`。`ichy-setup` は実行中ホストのセクションの値だけを変える。`dispatch.sh` は `ichy-models.sh get` で `[pi]` を読む。
- PdM 自身のモデルは実行中に変えられない。`ichy-models.sh show` が出す起動コマンドと現在のセッションが違う場合だけ、1行でユーザに知らせる（勝手に再起動しない）。

## ホスト

1ステップの起動先は1つだけ決める。Task ツールが使え、subagent_type に `ichy-execute`、`ichy-review`、`ichy-fix`、`ichy-cleanup` が揃っているときは Cursor。そうでなければ Pi（`dispatch.sh`）。同じステップで両方は使わない。

Cursor では Task で起動する。`run_in_background` は false。`tmp/pistack/` の採番が共有なので、既定は逐次。

| ステップ | ロール | subagent_type |
| --- | --- | --- |
| `execute` | `implementer` | `ichy-execute` |
| `review` | `reviewer` | `ichy-review` |
| `fix` | `reviewer` | `ichy-fix` |
| `cleanup` | `reviewer` | `ichy-cleanup` |

`model` は次の順で1つだけ渡す。

1. `ICHY_MODE_CURSOR_MODEL` が設定されていれば、その値。
2. 無ければ `bash <ichy-setup-dir>/scripts/ichy-models.sh get <role> cursor_model` が exit 0 のとき、その出力。
3. それ以外は `model` を省く。子は親のモデルを継承する。

プロンプトの先頭は `Read <absolute SKILL.md path> before anything else.` とする。パスはワーカー SKILL.md の絶対パスに置き換える。続けて「サブエージェントへのタスク文」のテンプレートを置く。最後に、子はサブエージェントを起動しない、と1行書く。

`<skill-dir>` は、親が読んでいるこの ichy-mode の SKILL.md から解決する。ワーカーの SKILL.md は同じ `skills/<name>/SKILL.md` で、その絶対パスを子に渡す。子にホームディレクトリを探させない。

上の subagent_type が無いときは、作業をインラインで代行しない。リポジトリの `.cursor/agents` リンク（`/ichy-mode` のワーカー定義）が無い、とユーザに伝える。Pi の exit 3 と同じ。

## 手順

1. **依頼を受け取る**
   - `/skill:ichy-mode <依頼>` の引数（Cursor では `/ichy-mode`）、または直前のユーザ発話を依頼とみなす。
   - 目的 / 対象 / 完了条件 / 制約を取り出す。対象が曖昧なら1問だけ確認する。指定がなければ未コミットの変更を既定の対象にする（`git status --short` / `git diff` / `git diff --cached` / 未追跡）。
   - 新規実装・新機能の依頼は `execute` に渡す。PdM は実装しない。仕様を先に確定したいなら `今回の範囲: 仕様のみ` で `execute` を動かし、SPEC を `review` してから実装に進む。
2. **計画を立てる**
   - どの役割をどの順で何回動かすかを決める（下の「標準パターン」）。依存があるので既定は逐次。独立したレビューだけなら並列でもよいが、`tmp/pistack/` とレポート採番が共有なので推奨しない。
   - レビュータイトルを1つ決める。依頼の主題を短く表す（例: `ログイン機能レビュー`）。ユーザが指定したらそれを使う。`execute` に渡す仕様タイトルと揃える。
3. **サブエージェントを起動する**
   - ホストが Cursor なら、上の「ホスト」の Task で起動する。`dispatch.sh` は実行しない。
   - ホストが Pi のときだけ、次を実行する。
   ```bash
   bash <skill-dir>/scripts/dispatch.sh <review|fix|execute|cleanup> \
     --title "<レビュータイトル>" \
     --task "<自己完結したタスク文>"
   ```
   - `<skill-dir>` はこのスキルのディレクトリ（`ichy-mode`）。`--task` 省略時は stdin から読む。`--task-file` / `--cwd` / `--timeout` / `--dry-run` / `--keep-tmp` / `--verbose` も使える。
   - `--title` は `review` / `fix` で**必須**（無ければ exit 2）。`execute` / `cleanup` では任意。
   - `--cwd` を PdM のカレントと変えると、子のレポートはそのディレクトリの `tmp/pistack/` に出る。PdM も同じ `--cwd` で残件を探す。
   - 子の stdout は**スキルが定義した要約**（12行以内）。詳細は子が書いたレポートにある。
   - 子には `ichy-review` 等の SKILL.md が system prompt として渡り、`<skill-dir>` は実パスに解決される。`--tools` は read/bash/edit/write/grep/find/ls に限定（grep/find/ls は既定無効の組み込みツール）。
   - 終了コード: `0` 成功 / `2` 引数誤り / `3` 前提不足（pi 不在 or 対象スキルの SKILL.md 不在）/ `4` ネスト起動 / `124` タイムアウト / それ以外は子の失敗。
4. **結果を検証する**（PdM の仕事）
   - 子の要約だけで完了と言わない。レポートのパスが返っているか、ファイルが存在するかを確認する。
   - 残件は `skills/ichy-fix/scripts/list-findings.sh <report> --open` と `--must-fix` で数える（PdM が読むのは TSV の数行まで）。同じタイトルのセッションには SPEC と REVIEW が混在しうるので、残件を数えるときは `*-REVIEW.md` を見る（`*-SPEC.md` は数えない）。
   - `ichy-fix` の結果は `## 対応ログ` の検証コマンドと結果まで見る。「検証していない fixed」は未完了として扱う。
   - 判断待ち（`question`）は要約してユーザに返す。PdM が勝手に決めない。
5. **反復する**
   - `review` → `fix` → 同タイトルで `review`（再レビュー）までを基本1周とする。新規実装は `execute` から始める。
   - 次の周の `fix` を起動するのは、最新の `*-REVIEW.md` に対する `list-findings.sh --must-fix` が1行以上のときだけ。空なら `--open` に行が残っていても止め、その行を報告する。
   - 「指摘に対応して」は重要度に関係なく `fix` を1回だけ起動し、戻ったら止める。
   - 最大3周。前の周の `--must-fix` と比べて ID が減らないとき、または同じ ID が残るときは、周を重ねず理由を添えて報告する。
6. **報告する**（12行以内）
   - 実行した役割と順序、各結果1〜2行、レポートの絶対パス、残タスク、次の判断。
   - パッチ・指摘本文・子の要約の丸写しはしない。

## 標準パターン

| 依頼 | 動かす順序 | ゲート |
| --- | --- | --- |
| レビューして | `review` | 終了。残件と重要度を返す |
| 指摘に対応して（既存レポート） | レポート特定 → `fix` | `fix` が返ったら終了。周回しない。`question` はユーザへ |
| レビューして直して | `review` → `fix` → `review`（同タイトル） | `--must-fix` が空なら終了。空でなければ最大3周。旧レポートが `superseded` か確認 |
| 実装して（新機能・初回実装） | `execute` → `review` → `fix` → `review`（同タイトル） | blocking な仕様質問が残れば実装せずユーザへ。実装後は `--must-fix` が空なら終了。最大3周 |
| 仕様だけ先に | `execute`（仕様のみ）→ `review` | SPEC を承認してから `execute`（実装）へ。SPEC のパスを引き継ぐ |
| 解決済みを掃除して | `cleanup`（ドライラン）→ ユーザ確認 → `cleanup --apply` | 削除件数をユーザに確認してから apply。PdM が直接削除しない |

- 既存レポートはユーザ指定を優先。無指定ならカレントの `tmp/pistack/` で最新の `*-REVIEW.md`（無ければ `/tmp/` の `pistack/`）。
- `ichy-cleanup` のドライランは PdM が直接叩いてよい（読み取りのみ）。`--apply` は必ずサブエージェントに渡し、タスク文に「ユーザは削除を承認済み」と明記する（子は非対話で確認できないため）。
- 子は Pi では `-p`（非対話）で動く。確認が必要な事項は子の最終メッセージに `question` として返させる。

## サブエージェントへのタスク文（テンプレート）

子は現在の会話を見られない。次を必ず埋めて自己完結させる。

```text
目的: <このサブエージェントで達成すること>
作業ディレクトリ: <repo の絶対パス>
対象: <ファイル / diff / PR / 文書。未指定なら未コミット変更>
仕様書: <execute / review で対象にする SPEC の絶対パス。無ければ n/a>
レビュータイトル: <固定のタイトル。再レビューでも変えない>
入力レポート: <fix のときだけ絶対パス。review / cleanup は n/a>
今回の範囲: <例: critical と high のみ / 指摘 R-001〜R-004 / 全件>
制約: コミット・プッシュしない。範囲外を変更しない。<ユーザ指定があれば転記>
返すもの: SKILL.md の「要約」形式（12行以内）と、作成/更新したレポートの絶対パス
```

- このプロセスは非対話（`pi -p`）。ユーザに聞きたいことがあれば、実行を止めて最終メッセージに `question` として1つにまとめる。
- 再レビューでは「前回のレポート `<path>` の各 R-### が解消したかを確認し、同タイトルで新しいレポートを作る」と明示する。
- `fix` にはレポートのパスを必ず渡す。渡さないと子が別レポートを選ぶことがある。

## 失敗時

| 終了コード | PdM の対応 |
| --- | --- |
| `3` | 前提不足（`pi` 不在 or 対象スキルの `SKILL.md` 不在）。**PdM がインラインで代行しない**。環境を直すかユーザに返す |
| `4` | ネスト起動。PdM の呼び方が誤り。1段だけに直す |
| `124` | タイムアウト。部分的なレポートを確認し、再実行するかユーザに判断を返す |
| その他 | 子の stderr tail を1〜3行に要約して報告。勝手にリトライを繰り返さない |

- 子が「レポートを作れなかった」「検証できなかった」と言ったら、失敗として扱う。要約の文言だけで成功にしない。
- `execute` が `status: blocked` を返したら、`review` / `fix` に進まない。質問を最大3件に絞ってユーザに返す。

## やらないこと

- PdM 自身によるコード編集・レビュー・レポートの作成/更新・削除。
- サブエージェントの出力をそのまま貼る、レポートを読まずに「完了」と言う。
- レビュータイトルを途中で変える（セッションが分裂し、`superseded` と採番が壊れる）。
- 無限ループ、ユーザ確認なしの `cleanup --apply`、依頼なしの `git commit` / `git push`。
- `ichy-review` / `ichy-fix` / `ichy-cleanup` の手順をこのスキルに写して再実装すること（各 SKILL.md が正）。

## 報告フォーマット

```text
## ichy-mode
- 依頼: <1行>
- 実行: review → fix → review
- 結果: <各役割1行。must-fix 件数・残 open・question>
- レポート: /abs/path/to/report.md
- 残: <なし / 項目>
- 次: <ユーザに求める判断。無ければ「なし」>
```
