---
name: ichy-autonomous
description: Internal skill started only by bin/ichy-durable, not a direct entry point, to prepare a durable task queue through an interactive session talk. Accept multiple items from the open-work menu and new free-form requests, finish every session-talk ASK to ready, release all session claims, and write .pistack/tmp/runs/<id>/queue without starting workers or implementation. Not distributed to user skill directories and not started from chat; overnight queues are prepared by running ichy-durable in a terminal.
---

# ichy-autonomous

複数の依頼や未完了タスクの判断を対話で先に固め、無人ランナー `ichy-durable` が順に実行するための **queue**（`<cwd>/.pistack/tmp/runs/<id>/queue`）を作る内部スキルである。

このスキルは直接実行の入口ではない。ユーザースキルディレクトリへ配布されない。起動は `bin/ichy-durable` だけが行い、`--skill` でリポジトリの `skills/ichy-autonomous` を読み込ませる。チャットの依頼からは起動しない。夜間実行の準備は、端末で `ichy-durable` を実行して行う。

ハーネス差分（呼び出し記法、リンク先、夜間実行のランナー）は同じディレクトリの `HOSTS.md` を先に読む。`<skill-dir>` はこのスキルのディレクトリ、`<ichy-mode-dir>` は `../ichy-mode` の絶対パスである。

## `ichy-mode` から引き継ぐ節

共通の手順はこのファイルに写さず、`../ichy-mode/SKILL.md` を読み、次の節にそのまま従う。

- `## origin の取得`: 起動直後の同期と停止条件
- `## 選択肢の提示`: 一覧の組み立てと番号の解決（`request-menu.sh`）
- `## セッショントーク`: 判断が要る論点の聞き方、ASK の作成・追記・確定
- `## フェーズへの分割`: 1セッションに収まらない依頼の分割とフェーズごとの ASK 作成
- `## Issue の番号`: 番号の確認と、質問が空の依頼でも ASK を作って記録する手順
- `## 未完了セッション`: セッション単位の claim の取得と解放（`session-claim.sh`）

## `ichy-mode` との差分

`ichy-mode` の手順に対し、次の5点だけを変える。

1. **複数の対象を1回で受ける**
   - 一覧から複数の番号（例: `1,3`）と、自由記述の新しい依頼を複数受け付ける。`## 選択肢の提示` の、複数を選んだ答えを指示エラーにする規則は使わない。
   - 一覧は、出し直しを含めて常に `bash <ichy-mode-dir>/scripts/request-menu.sh build --kinds ask,resume,session --save <一覧ファイル>` で作る。`--kinds` を省かない。`## 選択肢の提示` の `build` は、このコマンドに置き換える。
   - 番号は1つずつ `bash <ichy-mode-dir>/scripts/request-menu.sh resolve --answer "<回答>" --from <一覧ファイル>` で解決する。
   - 選べるのは `ask` / `resume` / `session` の行と、自由記述の新しい依頼だけである。その他の種別は一覧に出ない。`振り返り` などの自由記述で `resolve` がその他の種別を返したら、対象外であることを伝えて選び直してもらう。
2. **全タスクのセッショントークを続けて完了させる**
   - 受けた順に全タスクのセッショントークを続けて行い、新規・`in-progress` のすべての ASK を `status: ready` にする（すでに SPEC / REVIEW がある再開セッションで、開いている ASK が無いものは除く）。
   - 質問には、`../ichy-mode/SKILL.md` の `## セッショントーク` の手順5のとおり、そのタスクの ASK の前提にある「作業」の要約を毎回添える。
   - 質問が空の新しい依頼でも省略せず ASK を作る（`../ichy-mode/SKILL.md` の `## Issue の番号` と同じ作り方で、依頼文を回答として1問記録し、`status: ready` で閉じる）。
   - 質問の答えが `別のタスクを選び直す` のときは、そのタスクだけを対象から外す。ASK は `in-progress` のまま残し、claim は解放する。確定済みと未着手のタスクはそのまま残す。出し直した一覧で選んだタスクは、差し替えとして同じ手順で続ける。外した slug は `run-queue.sh create` に渡さない。
   - チャットで分割されて `in-progress` のまま残ったフェーズの ASK は、一覧から複数の番号（例: `1,2,3`）でまとめて選べる。選ばれた ASK の未回答の質問を選ばれた順に聞き、それぞれ `status: ready` にする。
3. **フェーズ分割の順序を保つ**
   - `## フェーズへの分割` に従ってフェーズに分けたときは、その節の「質問」「閉じ方」「進める範囲」「報告」をここに書く内容で置き換える。分割案の確認と、全フェーズの ASK の作成（分割案への答えの記録を含む）はその節のとおり行う。
   - 分割時にフェーズ1の ASK へ `（全体）` を付けて残した全体に関わる未決の論点は、全フェーズ固有の質問より先に、対話で1回だけ聞く。回答はそのターンで全フェーズの ASK に記録し、聞いた質問をフェーズ1の未解決から外す。
   - 続けて、全フェーズ固有の質問を番号順に聞き、全フェーズの ASK を `status: ready` にし、全フェーズを番号順に queue へ入れる。
   - フェーズ1は起動せず、実装もしない。全 ASK を `in-progress` のまま残さず `ready` にし、端末で `ichy-durable` を実行する案内は出さない（すでに端末の対話の中にいる）。
4. **サブエージェントも実装も動かさず、claim を手放す**
   - サブエージェントを起動しない。実装もしない。
   - 対話の途中で取得したすべての claim を解放する（終わる前に、取得した slug ごとに `bash <ichy-mode-dir>/scripts/session-claim.sh release --slug "<slug>"` を実行する。残したままだと、このあとの無人ランナーが `busy` で止まる）。
5. **queue を作って案内し、その場で終わる**
   - 確定した対象 slug を実行順に並べ、次を1回実行する。
     ```bash
     bash <skill-dir>/scripts/run-queue.sh create --slug "<slug1>" [--slug "<slug2>" ...]
     ```
   - 成功したら、stdout の `queue=` と `next=` の内容をそのままユーザへ案内して終わる（`ICHY_DURABLE_RUN_ID` があるときはセッション終了後に同じランナーが無人ループを始める旨、無いときは表示された `ichy-durable --queue <id>` コマンドを案内する）。
   - 取りやめたときは `run-queue.sh create` を呼ばず、取得済みの claim を解放するだけで終わる。
   - スキル自身は無人の実行ループも起動せず、バックグラウンドプロセスを起動しない。

## やらないこと

- サブエージェントを起動すること、コードや SPEC / REVIEW / RETRO を書くこと、削除やコミットを行うこと。
- `../ichy-mode/SKILL.md` の共通手順をこのファイルへ複写・再定義すること。
- claim を残したまま終えること、またはスキルの中からランナーやバックグラウンドプロセスを起動すること。
