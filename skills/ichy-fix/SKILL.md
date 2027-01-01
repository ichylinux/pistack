---
name: ichy-fix
description: Read an ichy-review markdown report and resolve open findings — implement fixes and tests, verify, and update the report. Internal skill started by ichy-mode; it is not a direct entry point. Re-review or verifying whether fixes landed is ichy-review, not ichy-fix.
---

# ichy-fix

review レポートを唯一の入力として、`状態: open` の指摘を実際に直す。レポートは「何を直すか」の正であり、勝手に範囲を広げない。

ハーネス差分（呼び出し記法、サブエージェントの起動方法、モデル解決、サブエージェントがユーザに質問できるか、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

このスキルは `ichy-mode` が起動する内部スキルであり、直接実行の入口ではない。

## 手順

1. **レポートを特定する**
   ```bash
   bash <skill-dir>/scripts/list-findings.sh          # 引数なしは <cwd>/.pistack/sessions の最新 *-REVIEW.md
   bash <skill-dir>/scripts/list-findings.sh <report.md> --all
   bash <skill-dir>/scripts/list-findings.sh <report.md> --must-fix # --open のうち重要度が low / info 以外
   bash <skill-dir>/scripts/list-findings.sh <report.md> --regression # 状態 regression の指摘（fix 由来の回帰。数えない。直すのは回帰の再 fix だけ）
   bash <skill-dir>/scripts/list-findings.sh <report.md> --question   # 状態 question の指摘（--open にも --must-fix にも出ない）
   bash <skill-dir>/scripts/list-findings.sh <report.md> --strict   # 場所・問題・状態の欠落/空値を警告。状態値が open/fixed/wontfix/question/regression 以外も警告（exit は通常どおり）
   bash <skill-dir>/scripts/list-findings.sh .pistack --include-closed # superseded も選択対象に含める
   ```
   - 出力は `ID / 重要度 / 状態 / タイトル` の TSV。ディレクトリ指定時は `status: superseded` を除外して mtime 最新を選ぶ（`fixed` / `ok` などは除外せず選ばれうる。`--open` が空なら対応不要としてよい）。同秒タイブレークはファイル名の辞書順。引数なし、`.pistack`、`.pistack/`、`./.pistack` は `<cwd>/.pistack/sessions/` を非再帰で探索する。自動選択の対象は `*-REVIEW.md` のみで、同じディレクトリの `*-SPEC.md` は対象外（触らない）。ディレクトリが無いときは `not found` で終わり、ディレクトリは作らない。`tmp` は `tmp` というディレクトリである。保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。`.pistack/.gitignore` は ichy-mode の起動時にだけ作る。ほかでは git add も .gitignore も書かない。cleanup は git 管理下かどうかを削除条件にしない。
   - `--strict` の警告は `--open` と `--must-fix` では未対応ブロックのみ（`--must-fix` は low / info を除く）。`--all` では全ブロックを検査する（未知の状態値は常に stderr に警告）。
   - 明示パスは名前検証せず読む（読み取り専用のため）。削除する `cleanup-reviews.sh` は明示パスにも新形式名を要求する。この非対称は意図的。
   - **exit 3** は異常ではなく「レポートに `### R-###` 指摘ブロックが0件」の正常系（未記入テンプレート含む）。このときは対応不要と返してよい。
   - 複数レポートがあり対象が曖昧なとき、`判断:` の行が無いなら、推測せず1問だけ確認する。判断があるときは質問しない。判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。タスクの入力レポートがあればそれを使う。無ければ、list-findings の既定で最新の REVIEW を対象にし、その選択を `現状維持` と対応ログに書く。
   - `状態` が `fixed` / `wontfix` / `superseded` / `regression` の指摘は触らない。`regression` は fix 由来の回帰の印で、`--open` にも `--must-fix` にも出ない。見つけたら、対応ログに「regression が残っているため人の判断を待つ」と書き、レポートは `partial` のまま返す。直すのは人か、新しいレビューの後である。例外は、次の「回帰の再 fix」だけである。
   - **回帰の再 fix**: タスクの `今回の範囲` に `回帰の再 fix: <ID>, ...` があるときだけ、挙げられた ID の `状態: regression` の指摘を直す。挙げられていない regression は触らない。同じレポートの `open` の指摘も、通常の規則どおりこの1回でまとめて直す。直す前に、`前提` にある前回の REVIEW の対応ログを読み、前の fix が何を変えて壊したかを確かめる。前の fix が直した指摘を元に戻さない。直して検証まで通した regression は `fixed` にする。直せなかった regression は `wontfix` や `question` にせず `regression` のまま残し、理由を対応ログに書く。
2. **現物と照合する**
   - レポートは作成時点のスナップショット。各指摘の `場所`（`path:line`）を読み直し、まだ成立しているか確認する。
   - 既に解消済みなら、修正せず `状態: fixed` にし、対応ログに「差分時点で解消済み」と根拠を書く。
   - 前提が崩れて判断できないとき、`判断:` の行が無いなら、状態を question にして質問を返す。勝手に `wontfix` にしない。判断があるときは状態: question にしない。コードを直したときだけ `fixed` にする。直さないときは `wontfix` とし、理由に ASK の `Q-###` か `現状維持` を書く。
3. **修正する**
   - 指摘ごとに最小の変更で直す。指摘外のリファクタ・整形・依存更新を混ぜない。
   - ソースに、pistack のセッションの中でしか辿れない根拠を書かない。`Q-###` と `R-###` をコメント、識別子、リテラルに残さない。
   - 不変条件を書くときは、その ID を付けない。対応ログと、依頼されたコミットメッセージには、今までどおり ID を書く。
   - 同じ箇所に複数の指摘が触るならまとめて直してよいが、対応ログは ID ごとに書く。
   - テスト指摘は「自動テストを足す」以外の対応をしない。手動確認・目視で代替したら未対応として扱う。
   - 重要度の扱い。`critical` と `high` は必須。`medium` は今回の作業単位で直す。`low` と `info` は旧レポートにだけ現れる（ichy-review は今は critical / high / medium だけを書く）。旧レポートの `low` は直せるなら直す。`判断:` の行が無いとき、旧レポートの `info` は question にする。
   - 判断があるときは、`info` を question のまま残さない。open の指摘は `fixed` か `wontfix` で閉じる。理由には ASK の `Q-###` か `現状維持` を書く。コードを直していない指摘は `fixed` にしない。
4. **検証する**
   - レポートの `確認方法` / `合格条件` をそのまま実行する。既存のテストスイートがあれば必ず回す（例: リポジトリルートで `./scripts/verify.sh`）。
   - CI が全件のテストを実行するリポジトリでは、テストは変更に関連するものだけでよい。関連テストは、変更したファイルの名前で grep するなどして、おおまかに選ぶ。CI が無いとき、または CI が全件を実行するか分からないときは全件を実行する。実行した範囲を `## 対応ログ` に書く。
   - 実行できなかった検証は「未確認」と明記する。推測で `fixed` にしない。
**テストリソースのロック**

テストが、同じホストのほかの実行と共有するもの（DB、固定ポート、共有の一時ファイルなど）を使うときは、テストの前にロックを取り、あとで解放する。使わないテストでは取らない。名前は対象のプロジェクトの文書にあればそれに従い、無ければ DB は `db-<データベース名>`、ポートは `port-<番号>` にする。特定できないとき、または2つ以上要るときは `--project` を使う（1つずつ取ると互いに待ち合うため）。

作業ディレクトリで、取得、テスト、解放を1回のシェル呼び出しにまとめる。`<ichy-mode-dir>` は `skills/ichy-mode` の絶対パスに置き換える。

```bash
bash <<'EOF'
lock="$(bash <ichy-mode-dir>/scripts/resource-lock.sh acquire --resource <名前> --pid "$$")" || exit
trap 'bash <ichy-mode-dir>/scripts/resource-lock.sh release --token "$lock"' EXIT
<テストコマンド> </dev/null
EOF
```

- `--pid "$$"` で持ち主をこのシェルにする。シェルが強制終了してもロックは失効する。`</dev/null` は、テストが残りのスクリプトを stdin として読まないために付ける。
- 待ちは既定で最大 300 秒。`ICHY_TEST_LOCK_TIMEOUT` で変えられる。ツールの制限時間は、待ちとテストの合計より長くする。
- exit 124（待ちの上限）と exit 3（sqlite3 が無いか古い）では、ロックなしでテストを実行しない。そのテストを「未確認」とし、stderr の理由を書く。
- 例はテストの終了コードを返し、成功でも失敗でもロックを残さない。

5. **レポートを更新する**
   - 書き換えてよいのは次の3つだけ。**指摘本文（タイトル・問題・根拠・修正案）は編集しない。**
     - 各ブロックの `- 状態: open` を `fixed`、`wontfix`、`question` のいずれかに変える。判断があるときは question にしない。回帰の再 fix で挙げられた ID だけは、`- 状態: regression` を `fixed` に変えてよい。
     - `## 対応ログ` への追記（日付 / ID / 何をしたか / 検証コマンドと結果 / 触ったファイル）
     - フロントマターの `status`（`--sync-frontmatter` が同時に書く `severity` カウントを含む）。`written`（レビューを書き終えたかの印）は変えない。`ichy-review` の `finish-review.sh` も実行しない
   - レポート全体の `status` は **ichy-review の定義に従う**（`open` / `ok` / `partial` / `fixed` / `superseded`）。残 open が 0 なら `fixed`、残れば `partial`、1件も動かせていなければ `open` のまま。regression が1件でもあれば `partial`。`superseded` は変更しない。手で決めず、各ブロックの `状態` を書き換えたあと `bash <skill-dir>/scripts/list-findings.sh <report.md> --sync-frontmatter` を実行して、この規則の `status` と `severity` カウントを書かせる。stdout の `open=` を要約の残 open 件数に使う。
   - `wontfix` は理由が明確なときだけ。理由を対応ログに必ず書く。
   - レポートは `<cwd>/.pistack/sessions/` に残す。スキルは git add しない。試験用の `new-review-file.sh` 生成物は作業後に削除する（自動選択の対象のため）。
6. **要約を返す**
   - 12行以内。対応した ID と結果、実行した検証と結果、残 open 件数を書く。`判断:` の行が無いときだけ、残った question の内容も書く。
   - パッチ全文や指摘本文の引用は貼らない。求められたときだけ該当箇所を出す。

## やらないこと

- レポートに無い改善を混ぜる（気づいたら対応ログに「追加発見」として書き、次のレビューに回す）
- 検証せずに `fixed` にする
- `git commit` / `git push`（依頼があったときだけ。その場合は指摘1件=1コミット、メッセージに `R-###` を含める。タスクに `Issue:` の行があるときは、修正のコミットの件名を `issue-refs.sh subject` で組み立て、末尾に `(refs #<番号>)` を付ける（`HOSTS.md` の「コミットとプルリクエスト」）。行が無ければ付けない。レポートだけのコミットには付けない）
- レポート自体をレビューし直す（それは `ichy-review` の仕事）

## 状態の意味

| 状態 | 意味 |
| --- | --- |
| open | 未対応 |
| fixed | 修正し、検証まで通した |
| wontfix | 対応しないと決めた（理由必須） |
| question | 判断か情報が要る。`判断:` の行が無いときだけ使い、依頼者かレビュアーに返す |
| regression | fix 由来の回帰（ichy-review が書く）。打ち切りの印。このスキルは状態を変えず、直さない。例外は、タスクが `回帰の再 fix:` で挙げた ID で、直したら `fixed` にする |

## 引き継ぎ

- 対応後に再レビューが必要なら `ichy-review` を同じタイトルで実行する（新レポートが加番され、旧レポートは `superseded`）。
- 依頼が「前回のレビューの対応確認」なら、このスキルではなく `ichy-review` を使う。
- レポートが不要になったら `ichy-cleanup` で SPEC ごと削除する（REVIEW の `open` が残るセッションは対象外。SPEC の `状態` は解決判定に使わない）。
