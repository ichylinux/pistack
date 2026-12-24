---
name: ichy-autonomous
description: Prepare a durable task queue through an interactive intake gate. Accept multiple items from the open-work menu and new free-form requests, finish every early-gate ASK to ready, release all session claims, and write .pistack/runs/<id>/queue without starting workers or implementation. Direct entry point paired with ichy-durable. Use when asked to queue tasks for an unattended or overnight run (夜間実行, 夜間キュー, まとめてキューに入れて, 寝ている間に進める準備, 複数タスクの仕込み, ichy-durable の準備).
---

# ichy-autonomous

複数の依頼や未完了タスクの判断を対話で先に固め、無人ランナー `ichy-durable` が順に実行するための **queue**（`<cwd>/.pistack/runs/<id>/queue`）を作る直接実行の入口スキルである。

ホスト差分（呼び出し記法、リンク先、夜間実行のランナー）は同じディレクトリの `HOSTS.md` を先に読む。`<skill-dir>` はこのスキルのディレクトリ、`<ichy-mode-dir>` は `../ichy-mode` の絶対パスである。

## `ichy-mode` から引き継ぐ節

共通の手順はこのファイルに写さず、`../ichy-mode/SKILL.md` を読み、次の節にそのまま従う。

- `## origin の取得`: 起動直後の同期と停止条件
- `## 選択肢の提示`: 一覧の組み立てと番号の解決（`request-menu.sh`）
- `## 序盤ゲート`: 判断が要る論点の聞き方、ASK の作成・追記・確定
- `## フェーズへの分割`: 1セッションに収まらない依頼の分割とフェーズごとの ASK 作成
- `## Issue の番号`: 番号の確認と、質問が空の依頼でも ASK を作って記録する手順
- `## 未完了セッション`: セッション単位の claim の取得と解放（`session-claim.sh`）

## `ichy-mode` との差分

`ichy-mode` の手順に対し、次の5点だけを変える。

1. **複数の対象を1回で受ける**
   - 一覧から複数の番号（例: `1,3`）と、自由記述の新しい依頼を複数受け付ける。
   - 番号は1つずつ `bash <ichy-mode-dir>/scripts/request-menu.sh resolve --menu "<一覧ファイル>" --choice <番号>` で解決する。
   - 選べるのは `ask` / `resume` / `session` の行と、自由記述の新しい依頼だけである。その他の種別（`retro` / `cleanup` / `adr` / `handoff` など）が選ばれたら、対象外であることを伝えて選び直してもらう。
2. **全タスクの序盤ゲートを続けて完了させる**
   - 受けた順に全タスクの序盤ゲートを続けて行い、新規・`in-progress` のすべての ASK を `status: ready` にする（すでに SPEC / REVIEW がある再開セッションで、開いている ASK が無いものは除く）。
   - 質問が空の新しい依頼でも省略せず ASK を作る（`../ichy-mode/SKILL.md` の `## Issue の番号` と同じ作り方で、依頼文を回答として1問記録し、`status: ready` で閉じる）。
3. **フェーズ分割の順序を保つ**
   - `## フェーズへの分割` に従ってフェーズに分けたときは、今回進めるものとして選んだフェーズを番号順に queue へ入れる（選ばなかった残りのフェーズの ASK は `in-progress` または `ready` のまま残し、queue には入れない）。
4. **子も実装も動かさず、claim を手放す**
   - 子を起動しない。実装もしない。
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

- 子を起動すること、コードや SPEC / REVIEW / RETRO を書くこと、削除やコミットを行うこと。
- `../ichy-mode/SKILL.md` の共通手順をこのファイルへ複写・再定義すること。
- claim を残したまま終えること、またはスキルの中からランナーやバックグラウンドプロセスを起動すること。
