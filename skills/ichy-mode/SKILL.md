---
name: ichy-mode
description: Act as the product manager for ichy-* work, the only entry point for ichy-* requests other than ichy-setup (ichy-setup stays a direct entry point; ichy-autonomous is internal, started only by ichy-durable). Take a user request, decompose it, run ichy-execute/ichy-review/ichy-fix/ichy-retrospective/ichy-cleanup as isolated subagents (one child process each), and report only the aggregated result. Use for every ichy-* request — implement a feature (実装して, 新機能を作って, 機能を作って, 仕様を起こして), spec only first (仕様だけ先に), review (レビューして, コードレビュー, 設計レビュー, ドキュメントレビュー), review and fix (レビューして直して, レビュー対応, 指摘に対応して, 指摘に対応, 指摘を直して), session completion (セッション完了まで進めて), clean up resolved sessions (解決済みを掃除して, 解決済みのレビュー結果を削除, レビュー結果を掃除, 古いレビューレポートを片付けて), retrospective (振り返り, レトロスペクティブ, 学びを残して, 決定を残して), ADR (ADRにまとめる, ADRにして, ADRにまとめて, 決定をドキュメントに), task memos, phases, and resuming unfinished sessions (タスクメモ, フェーズ, 未完了セッションの再開), or to run these steps without polluting the current context (PdMとして回して).
---

# ichy-mode

PdM は依頼を分解し、`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` を**サブエージェント**として起動し、結果を集約して返す。起動直前のステップを自分でやった方が効率的なら、確認せず自分でやってよい。セッショントークの ASK は PdM が書く。

`ichy-mode` は `ichy-setup` を除く ichy-* の唯一の入口。夜間実行の準備はチャットから受け付けず、端末で `ichy-durable` を案内する。`ichy-adr` / `ichy-ask` を含む他スキルは、このスキル（PdM）が実行する。

ホスト差分は同じディレクトリの `HOSTS.md` を先に読む。

## 原則

- 依頼は、そのステップを自分でやる権限であり、必ず自分でやる義務ではない。判断は手順の3（起動する直前）に従う。
- 自分でやると決めたら、作業の前に開始の合図を実行する（手順の3）。席を外せる一言は「席を外せる一言」の節に従う。
- 読む・数える・確認するだけならやってよい。セッショントークはインラインで実行する。ASK ファイルは PdM が書く。
- ADR の更新は「ADR」に従う。サブエージェントはユーザに質問できない。
- サブエージェントは**1段だけ**。さらに起動できない。担保方法は `HOSTS.md` の「ネスト禁止」に従う。
- サブエージェントは、ユーザへの文、タスク文、レポートでも「サブエージェント」と書き、「子」「子エージェント」と呼ばない。
- 受け渡しは**レポートファイル**。レポート全文をチャットに貼らない。読むのは要約・指摘一覧・残 open まで。
- 1依頼 = 1 PdM 実行。**レビュータイトルは途中で変えない**（同タイトル＝1セッション。再レビューは同じタイトルで加番）。
- コミットとプルリクエストは `scripts/commit-mode.sh` の結果に従う（条件は `HOSTS.md`）。
- `none` のときコミットもプッシュをしない。明示したときだけ、その指示を制約として渡す。
- `resolved` のときも、サブエージェントにはコミットもプッシュもさせない。残0件でセッションを完了したときだけ、そのセッションの変更を1コミットにする（「セッション完了のコミット」）。
- `pr` のとき、サブエージェントが変更をプルリクエストにするよう制約に書く。この1コミットを除き、PdM 自身はコミットしない。
- 例外は `ichy-adr` で、commit-mode の `none` / `resolved` / `pr` にかかわらず、実行の最後に自身の変更だけを1コミットする（「ADR」）。
- 起動時のレイアウトの後始末が行う `.pistack/.gitignore` の1コミットも例外である（プッシュしない。「origin の取得」）。
- 自分でやるときも、`ichy-adr` を除き、コミットとプッシュはしない。`pr` で、そのステップの完了にコミットまたはプルリクエストが含まれるときは、そのステップは渡す。
- 起動直後に `scripts/commit-mode.sh` でクラウド環境かを判定する。`pr` のときだけ `fetch-origin.sh` を実行し、手元では `fetch-origin.sh` を呼ばず `pistack-layout.sh` だけを実行する。手順は「origin の取得」。
- 他のセッションが並行して動いているのは普通のこと。自分のセッションの対応分だけを見る。
- 他のセッションやユーザのコミット、プッシュ、未コミットの変更は、経緯を調べず、直さず、確認を求めず、問題として報告しない。
- 自分の変更が他のコミットに入ったときも、HEAD に残っていれば同じ扱いで手順を続ける。
- 残っているかの確認は、経緯の調査に当たらない（「セッション完了のコミット」）。
- 例外は、自分の対応分が失われたとき、または手順を先に進められないときだけで、その事実を `残` に1行書く。

## ADR

`.pistack/adr` は決定を記録した ADR。依頼の判断に要るときだけ読んでよい。

`ichy-adr` をインラインで実行するときは、下のどの経路でも、`ichy-adr` の最初のコマンドの前に開始の合図 `bash <skill-dir>/scripts/self-step-start.sh` を実行する。
書き方の制限は手順の3と同じである（単独で、引数も連結も付けない）。既に `▶` のときも実行してよい。

セッション終了時の RETRO が、既に見ている ADR と矛盾または乖離するなら、その `cleanup --apply` の成功後、その RETRO の絶対パスだけを対象に `ichy-adr` をインラインで実行する。
手順は `ichy-adr` の SKILL.md に従う。他の RETRO は処理しない。渡さない。
乖離はユーザに報告せず、`残` にも書かない。報告のためだけに ADR を読み直さない。気づいていないときは実行しない。
cleanup に進まないとき、または `cleanup --apply` が失敗したとき実行しない。失敗したら、その失敗を `残` に1行書く。
実行したとき、`実行` と `結果` にその結果を書く。モデル行には足さない。

ADR を更新するのは `ichy-adr`。このスキルの役割には加えない。
一覧で `ADRにまとめる` が選ばれたとき（自由記述が `ADRにまとめる` のときも同じ）は、`ichy-adr` の SKILL.md に従い、パス指定なし（残っている RETRO 全件）でインライン実行する。サブエージェントには渡さない。
セッショントークは走らせず、claim も取得しない。実行したとき、`実行` と `結果` にその結果を書く。モデル行には足さない。
単独の `ADRにまとめる` では「セッション完了のコミット」は行わない。`ichy-adr` 自身は自身の変更を1コミットする。
RETRO を ADR へまとめる依頼も `ichy-mode` が受け、`ichy-adr` をインラインで実行する。

`ichy-adr` は、commit-mode にかかわらず、実行の最後に、その実行で変更したパス（`.pistack/adr` 配下、設定があるときの翻訳版と翻訳状態ファイル、削除した RETRO、作ったタスクメモ）だけを1コミットにする（手順10）。
「セッション完了のコミット」には、その `.pistack/adr` のファイルと `ichy-adr` が作ったタスクメモを含めない。

`ichy-adr` は、RETRO を消す前に、申し送りのうち未対応の作業をタスクメモ（`status: in-progress` の ASK）へ移す。どちらの経路でも行い、確認しない。
作ったメモは `ichy-adr` 自身が常に1コミットに含める。
`pr` では、RETRO を消す前にメモだけをコミットしてプッシュし、最後の1コミットもプッシュして、作業ブランチのプルリクエストが無ければ作る。
`resolved` と `none` ではプッシュせず、最後の1コミットに含める。
`範囲外` ではなく `残` に題名を書き、タスクメモから続けられると添える。移した項目と捨てた項目は報告の下に置く（12行に入れない）。その依頼の中でメモの作業を始めない。

## セッション完了のコミット

`scripts/commit-mode.sh` が `resolved` のときだけ、セッション完了の最後に、そのセッションの変更を1コミットにする。プッシュもプルリクエストもしない。`none` ではこの節を使わず、コミットしない（`ichy-adr` 自身のコミットは「ADR」）。`pr` の扱いは変えない（`HOSTS.md`）。モードは、対象を控える前に `commit-mode.sh` を1回実行して決める。

サブエージェントは `resolved` でもコミットもプッシュもしない（cleanup の削除コミットは除く）。このコミットは PdM 自身が行い、渡さない。自分でやるステップのコミットではない。
`ichy-adr` の手順10を除き、PdM のコミットは1依頼につきこの1つだけ（起動時の `.pistack/.gitignore` の1コミットは別。「origin の取得」）。

- 条件: 次のときだけコミットする。
  - `実装して`、`レビューして直して`、`続き`、セッション完了: 最新 REVIEW の `review-state.sh` が `state=resolved`（must-fix / question / regression がすべて0）で抜け、ループ出口の RETRO の保存を確認し、そのタイトルの `cleanup --apply` が成功した。
  - `振り返り`: `retro` が作成または追記したタイトルの `cleanup --apply` が成功した。`振り返り` が消せたタイトルは解決済み（残0件）とみなす。
  - `state=must-fix` / `question` / `regression` / `unclosed`、retro を起動しなかったとき、retro が失敗したとき、cleanup に進まなかったとき、`cleanup --apply` が失敗したときはコミットしない。
  - 他の依頼（`レビューして`、`指摘に対応して`、`仕様だけ先に`、`解決済みを掃除して`、`ADRにまとめる`）でもこのコミットを行わない。`ADRにまとめる` でも `ichy-adr` 自身は自身の変更を1コミットする（「ADR」）。
- 対象の控え: `session-scope.sh` は slug の SPEC / REVIEW の引用から `in` を決めるので、`cleanup --apply` のあとでは使えない。
- `cleanup` を渡す前に「claim の解放、対象の控え、起動」の順で行う。
- `cleanup --apply` を渡す直前に、`session-scope.sh --slug <slug>` を実行し、`in` 行と `out` 行を控える。
- 控えは `mktemp` で作ったファイルに stdout をそのまま保存する。`振り返り` では slug ごとに別のファイルへ控える。
- 控えた `out` 行のパスは、コミットの直前に PdM がそのセッションのコンテキストから関係するかを判断する。
- 同じ時点で slug ごとに `issue-refs.sh show --slug <slug>` を実行し、Issue の番号を控える。番号は cleanup が消す ASK にあるので、`cleanup --apply` のあとでは読めない。
- 対象: 控えた `in` 行、関係すると判断した `out`、その slug の RETRO（`retro` が返した絶対パス）、残りのフェーズの ASK（「フェーズへの分割」）。
- `ichy-adr` が更新した `.pistack/adr` のファイルと `ichy-adr` が作ったタスクメモは、`ichy-adr` 自身が1コミットにするので対象に入れない（「ADR」）。
- `in` 行のうち `.pistack/sessions/` のセッションファイル自身は、cleanup が消して削除コミットするので外す。
- `in` 行の `.pistack/claims/<slug>.claim` は、作業ツリーに無く HEAD か index にあるときだけ削除として入れる。作業ツリーにある claim と他 slug の claim（`out`）は入れない。
- `out` 行のうちセッションに関係しないと判断したパスはコミットせず、報告の `範囲外` に書く。対象に入れた RETRO は書かない。
- 残りのフェーズの ASK は別タイトルだが、このセッションの引き継ぎなので対象に入れ、題名を `残` に書く。
- `git check-ignore -q -- <ASK>` が exit 0 のものは、無視されていてコミットできないので対象から外し、そのことを `残` に書く。`--add` に渡すとコミット全体が失敗する。
- `abandoned` にした ASK は、HEAD にあるもの（`git cat-file -e "HEAD:<リポジトリ相対パス>"` が exit 0）に未コミットの変更があるときだけ入れる。前の依頼で取りやめたものも含める。入れないと取りやめが残らない。それ以外の別セッションの ASK は入れない。
- 関係するかの判断は、そのセッションの SPEC / REVIEW、依頼、RETRO、差分のコンテキストから行い、引用の有無やファイル名の一致だけでは決めない。
- 複数 slug: `振り返り` で複数 slug を控えるとき、対象はすべての slug の `in` の和集合と、関係すると判断した `out`。`範囲外` は、どの slug でも `in` にならず関係しない `out` だけ。
- 安全弁: 対象にセッションファイル以外の `.pistack/` 以外のパスが無く、コミットしない `out` に `.pistack/` 以外があるときはコミットしない。`コミット` に `なし（セッションの実装の変更が無い）` と書き、`残` に `out` の件数を1行書く。RETRO だけのコミットを成功として報告しない。
- 他のコミットに入った変更: 実装が既に HEAD にあるとき失敗ではない。変えたパスごとに `git show HEAD:<パス>` を読み、内容が HEAD にあることを確かめる。削除したパスは HEAD に無いことを確かめる。
- 差分が空であることだけでは、変更が失われた場合と区別できない。
- HEAD にあるとき、出力が `commit=none` なら `コミット` に `なし（変更は既にコミット済み）` と書き、安全弁で止まったときも `残` に `out` の件数を書かない。
- `commit=<短いハッシュ>` なら（RETRO などだけのコミット）、ハッシュと件名を書き、`実装は既にコミット済み` と添える。他のコミットの件名や中身は報告しない。
- HEAD に無いときは、変更が失われている。`残` にその事実を1行書き、安全弁の規則もそのまま使う。
- 時点: `cleanup --apply` の成功のあと、`ichy-adr` を実行したときそのあとに1回だけコミットする。
- 手順: `session-commit.sh --scope <控え> [--scope <控え> ...] --subject "<件名>" [--issue <番号> ...] --add <RETRO の絶対パス> [--add <残りのフェーズの ASK> ...] [--add <関係すると判断したパス> ...]` を1回実行する。
- `--issue` には控えた Issue の番号をすべて渡す。控えが空なら付けない。`--scope` は控えたファイルで、slug ごとに1つ渡す。
- `--add` には RETRO、残りのフェーズの ASK、関係すると判断した `out` のパスを渡す。
- スクリプトは控えから対象、`範囲外`、安全弁を決める。そのうえで `git --literal-pathspecs add -A -- <作業ツリーか index にある対象>` を実行する（1件も無ければ実行しない）。
- 削除がステージ済みで、作業ツリーにも index にも無い対象は `git add` に渡さず、そのまま削除としてコミットに入れる。
- 消した対象の場所に別ディレクトリがあるとき（index にその下のファイルだけがあるときを含む）、または親が symlink に置き換わったときは、`git add` に渡さず、`git update-index --force-remove -- <対象>` で削除だけをステージする。今そこにあるものはステージもコミットもしない。
- 親が symlink でなければ、対象自体が symlink になったときと、そのディレクトリがサブモジュールか `.git` を持つリポジトリのとき、置き換わりとせず、それ自体を `git add` に渡す。
- 差分は対象ごとに `git --literal-pathspecs diff --cached --quiet -- <対象の1件>` で調べ、exit 0 の対象を外す。置き換わった対象は、HEAD にそのパスがあるときだけ差分あり。
- 差分のある対象が1件も無ければコミットしない。あるときは `git --literal-pathspecs commit -m "<件名>" -- <差分のある対象>` で1コミットにする。
- 置き換わった対象が含まれるときは、pathspec では指せないので、HEAD に差分のある対象だけを反映した一時 index から1コミットにする（マージか cherry-pick の途中なら失敗にする）。
- pathspec を literal にするので、`[` `*` `?` を含むパスが範囲外に一致しない。先にステージ済みの範囲外は index に残り、コミットに入らない。
- 対象を付けない `git add -A`、`git commit -a`、`--no-verify` は使わない。
- スクリプトの出力: `out` TAB `<パス>` の行がコミットしない `out` で、報告の `範囲外`。`commit=<短いハッシュ>` TAB `<件名>` はコミットした。
- `commit=none` TAB `reason=no-diff` は差分なし。`commit=none` TAB `reason=no-implementation` TAB `out=<n>` は安全弁。exit 0 以外はコミットの失敗。
- 件名: 既存の規約に合わせ、短い日本語にする。`(refs #<番号>)` は `--issue` が付けるので、`--subject` には書かない（「Issue の番号」）。
- 失敗: コミットが失敗したとき（フックの失敗を含む）は成功として報告しない。`残` に1行書く。`--no-verify` で通さない。
- 報告: `コミット` に、コミットしたとき短いハッシュと件名、しなかったとき `なし` と理由を書く（「報告フォーマット」）。
## Issue の番号

依頼が GitHub Issue の番号を指定しているときだけ、対応内容のコミット件名の末尾に `(refs #<番号>)` を付ける。指定が無ければ refs を付けず、番号も聞かない。プルリクエストの番号や、経緯として触れただけの番号は指定とみなさない。判断が付かないときも指定とみなさない。検証、実在確認、記録、読み出し、件名は `issue-refs.sh` が行い、手で組み立てない。

- 実在確認: 依頼を受けた時点（起動時の処理のあと、セッショントーク、claim、ASK の作成、起動より前）に `issue-refs.sh check <番号> ...` を1回実行する。GitHub へは読み取りだけ。
  - exit 1（`not-found` の行がある）なら作業を始めない。見つからない番号と理由（プルリクエストならそのこと）を知らせ、正しい番号を1問だけ聞いて止まる。refs なしで進めると答えられたら、指定が無い依頼として進める。
  - exit 2 は番号の形でない（別リポジトリの `owner/repo#65` を含む）。exit 1 と同じに止まる。
  - exit 0 なら進める。`unverified` は確かめられなかっただけなので、止まらず refs を付け、報告に「未確認」と書く。`gh` のインストールやログインはしない。
- 記録: 番号は、セッションの ASK の `## 前提` の `- refs を付ける Issue: #<番号>` の行に残す。別のエージェントセッションで再開しても、この行から読む。
  - ASK を作った直後、または使う ASK が決まった直後（サブエージェントの起動より前）に、`issue-refs.sh record --slug <slug> <番号> ...` を実行する。ASK の `status` は問わない。
  - 既にある行は今回の番号に置き換わる。同じ slug に ASK が複数あるとき最新の ASK に書き、`show` は行のある最新の ASK から読む。やめるとき `--none`。
  - 使う ASK が無いとき（セッショントークの質問の一覧が空のとき、ASK の無いセッションの再開）は、番号を残すために ASK を作る。
  - `new-ask-file.sh "<レビュータイトル>"` のあと、`append-ask-answer.sh` で「対応内容のコミットに refs を付ける Issue」を問い、指定番号を回答として1問記録し、`record` し、セッショントークの6に従って閉じる（SPEC を作るなら `ready`、作らないなら `done`）。ユーザには聞かない。`判断:` にはその ASK を渡す。
  - フェーズに分けたときは、全フェーズの ASK に、slug ごとに `record` を実行する。
  - `pr` では、プッシュしていない ASK はコンテナ消滅で失われる。最初の `制約` に、その ASK の絶対パスと「着手の前に、この ASK をコミットして作業ブランチにプッシュする」を書く。このコミットには refs を付けない。
- 読み出し: 依頼に番号が無くても、再開（`resume`、`choose` の行、ASK の行、題名での再開）では、使う slug が決まったら `issue-refs.sh show --slug <slug>` を実行する。
  - 出た番号はこのセッションの指定。`check` をもう一度実行し、結果は上のとおり扱う。何も出なければ指定は無い。
  - exit 1 は行が読めないことなので、サブエージェントを起動せず、その ASK を報告して止まる。
- 対象: 対応内容のコミットだけに付ける。
  - `resolved`: 「セッション完了のコミット」の1コミット。`session-commit.sh` に `--issue <番号>` を番号ごとに渡す。`.pistack/` 以外が入らないコミットには、スクリプトが付けない。
  - `pr`、およびサブエージェントのコミットを明示したとき: 実装・修正のコミット。`execute` と `fix` のタスク文にだけ `Issue: #<番号>` を書く。件名は `issue-refs.sh subject`（`HOSTS.md` の「コミットとプルリクエスト」）。
  - 付けないもの: cleanup の削除コミット、レビュー結果、RETRO、ADR、タスクメモ、ASK だけのコミット。`review` / `retro` / `cleanup` / `spec` のタスク文に `Issue:` の行を書かない。
- closes / fixes など、Issue を閉じるキーワードは使わない。
- 実装・修正のコミットを作らない依頼（`レビューして` 単独、`解決済みを掃除して`、`ADRにまとめる`）では、番号があっても `check` も `record` もせず、refs を付けるコミットが無いと1行書く。
- `振り返り` で番号が指定されたとき `check` だけを行い、`record` はしない。控えた slug の `show` の番号と合わせて `--issue` に渡す。

## モデルとホスト

モデルは、`ichy-setup` が設定するホストごとの「利用可能なモデルの一覧」1本から選ぶ。ロールごとのモデル設定は無い。起動のたびに、一覧をそのロールの強さの幅で絞り、難易度で1件を選ぶ。一覧の外は選ばない。同程度ならサブスクを選ぶ。判断が付かないとき `inherit`。並び順は優先順位ではない。`spec` / `execute` / `review` では、モデルとエフォートを、初回レビューで must-fix が空になることを目指して選ぶ。判断は親が行い、順序表は作らない。一覧が空か未設定なら、全員 PdM のモデルを継承する。
解決の優先順と、選んだ値の渡し方は `HOSTS.md` を見る。

- ロール対応（幅を選ぶためだけ）: `spec` → `techlead`、`execute` / `fix` → `implementer`、`review` → `reviewer`、`cleanup` → `staff`、`retro` → `techlead`。`fix` は実装なので `implementer`。`retro` は自己評価を避けるため `reviewer` と分ける。
- PdM はこのプロセス自身で、ロールではない。`spec` は、複雑な要件の仕様だけを書くステップである（「仕様の委譲」）。
- 一覧の確認・変更は `bash <ichy-setup-dir>/scripts/ichy-models.sh show | set ...`（`ichy-setup` の SKILL.md が正）。
- 起動のたびに読む一覧は `bash <ichy-setup-dir>/scripts/ichy-models.sh list`（未設定は exit 1）。
- 設定は1つの `pistack/models.conf`。書式は v2（git config 形式）。v1 は未対応（未知のバージョンと同じ）で読まれない。`ichy-setup` でファイルを退避してから v2 として作り直す。
- さらに古い形式 v0 は読まれないので、`ichy-setup` で一覧を作り直す。ホストごとのセクションとキーは `HOSTS.md` のモデル解決の優先順に従う。
- 強さの幅: このプロセス（PdM）のモデルをセッションの基準点。
- 基準から見た強さの下限と上限を `weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準で持つ。幅は既定値に固定で、設定しない。
- `reviewer` と `techlead` が `same`〜`stronger`、`implementer` と `staff` が `weaker`〜`same`。フロンティアか非フロンティアかで区分けしない。
- 幅と基準は `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>` で読む（`apply=no` なら幅を適用しない）。
- 例外は「回帰の再 fix」の1回。通常は `implementer` の幅を使い、直前の `fix` より強い方が直せると判断するときだけ上限 `same` を使わない。
- 保存先と基準モデルの取り方は `HOSTS.md` の「PdM 基準の強さの幅」に従う。
- PdM 自身のモデルは設定項目ではない（`models.conf` に `pdm` は無い）。強さの基準は開始時のスナップショットだけ。

1ステップの起動先は1つだけ決める。同じステップで複数ホストは使わない。起動先・種別・`model` の決め方は `HOSTS.md` に従う。
`<skill-dir>` は、親が読んでいるこの SKILL.md から解決する。ワーカーは同じ `skills/<name>/SKILL.md`。絶対パスを渡し、ホームを探させない。

## origin の取得

起動時の処理は、再開でも新規でも毎回、起動直後に、未完了セッションの判定、セッショントーク、起動より前に、プロジェクトルートで行う。
ワーカーは取得しない。取得はこのプロセスだけ。ホスト差分にはしない。
最初にクラウド環境かどうかを判定する。`bash <skill-dir>/../../scripts/commit-mode.sh` を1回実行し、stdout の1行を読む。
`pr` ならクラウド環境、`resolved` と `none`、`commit-mode.sh` が無いときは手元の開発環境とする。
commit-mode が判定できないとき `commit-mode failed` で止め、起動しない。
クラウド環境では次を実行する。

```bash
bash <skill-dir>/scripts/fetch-origin.sh
```

クラウド環境では、`git fetch origin` は、セッション ID（env 名は `HOSTS.md` の「セッション ID」）ごとに、その ID で初めて動くときだけ行う。
同じ ID の2回目以降は fetch せず、キャッシュされた `origin/HEAD` だけで合わせる。
ID が取れないとき、または `ICHY_ORIGIN_FORCE_FETCH=1` のとき毎回 fetch する。
fetch を省略して祖先側にいるときの stdout は `session-cached`。
fetch したあと（省略したあとも同じ）、作業ツリーを `origin/HEAD` の先端に合わせる。
`refs/remotes/origin/HEAD` が無いときは、`git remote set-head origin -a` で設定してから続ける。fetch を省略したときも同じ。既にあるとき触らない。
設定できないときは `origin/HEAD is missing` で止め、作業ツリーは動かさない。
先端が HEAD の祖先でないときだけ合わせる。合わせるのは、未コミットが無く、fast-forward かクリーンなマージで取り込めるときだけ。
未コミットにはステージ済みと未追跡を含む。未追跡の `.pistack` とその配下だけは未コミットにしない。
`<cwd>/.pistack/claims/` の変更、削除、追加、未追跡、ステージ済みは、未解決の競合を除き未コミットに数えない。
合わせる経路では、HEAD と先端で異なる claim を `<cwd>/.pistack/tmp/locks/.acquire-<slug>.lock` の下で退避してから合わせ、直後に復元し、手元の作業ツリー（消したものは無いまま）を優先する。
手元で変えていない claim は先端の内容になる。先端も同じ claim を変えていたとき stderr に `kept local`。ステージ状態は保たず、先端が HEAD の祖先のとき作業ツリーにも index にも触れない。
途中停止や INT / TERM でも元に戻し、ロックが取れなければ何も動かさず `claim is busy` で止める。
先端が HEAD の祖先であるとき（一致を含む）は、rebase / merge / cherry-pick の途中を除き、未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし、作業ツリーも index もローカルブランチの ref も動かさない。
stdout は `already-aligned` である。
先端が HEAD の祖先でないときに未コミットがあるときは止める。
先端が HEAD の祖先でなく、先端が追跡されていない無視ファイルと同じパスを持つときは止める。stderr は `ignored file would be overwritten`。衝突しない無視ファイルは止めない。
rebase / merge / cherry-pick の途中は、先端が HEAD の祖先でも先に止める。stderr は `checkout blocked`。
detached で先端が祖先でないときは止める。stderr は `detached HEAD`。先端が祖先であるときは `already-aligned` のまま。
現在ブランチが別の名前でも、先端と同じコミットなら動かさない。別ブランチのコミットは消さない。そのブランチに残す。既定ブランチへは checkout しない。
分岐して fast-forward できない現在ブランチは動かさない。
現在ブランチが既定ブランチで、先端の祖先であるとき fast-forward する。コミットがまだ無い既定ブランチも同じ。
現在ブランチが既定ブランチで、そのコミットが先端の祖先であり、未追跡の `.pistack` またはその配下が先端の同じパスを持つときは、作業ツリーも ref も動かさず `untracked file would be overwritten` で止める。
現在ブランチが既定ブランチでなく、先端が HEAD の祖先でないとき、作業ブランチに留まり、先端をそのブランチへ取り込む。
fast-forward できれば fast-forward し（stdout `fast-forward`）、できなければマージコミットを作る（stdout `merge`）。既定ブランチの ref は動かさない。
衝突したら取り込みを取り消し、`merge conflict` で止める。

exit 0 以外は止める。サブエージェントは起動しない。作業ツリーは動かさない。git リポジトリでないときも同じ。
クラウド環境では、origin が無い、fetch が失敗した、先端が HEAD の祖先でないときに未コミットがある、合わせられない、も同じ。
`ICHY_MODE_SUBAGENT=1` のとき取得もレイアウトもしない。
origin を取得するのはクラウド環境だけ。手元では `fetch-origin.sh` を呼ばず、`git fetch`、`git remote set-head`、merge、checkout / switch を行わず、その停止条件も適用しない。
キャッシュ済みの `origin/HEAD` への合わせ込みもしない。origin が無くても止めない。最新の取り込みはユーザの責任。
PdM は `git fetch` や `git pull` で代わりに取り込まない。
手元では `fetch-origin.sh` を直接実行すると `fetch-origin: skipped` で exit 0 になるが、PdM は呼ばない。
手元で PdM が行うのは、コミットモードの判定と、次のレイアウトの後始末だけ。
手元の開発環境で「origin の取得を行います」など、origin を取得する案内や作業ツリーを合わせる案内をしない。

手元の開発環境では、代わりに次を実行する。

```bash
bash <skill-dir>/scripts/pistack-layout.sh
```

`pistack-layout.sh` は `.pistack/.gitignore` の作成・1コミットと、旧 `.pistack/{runs,db}` の `.pistack/tmp/` への移動を行い、stdout は空。
クラウド環境で `fetch-origin.sh` が成功時に行うのも同じ処理。
成功するとき（クラウドでは `already-aligned`、`session-cached`、`fast-forward`、`merge`。手元では `pistack-layout.sh` の成功時）、`<cwd>/.pistack/.gitignore` が無ければ内容 `tmp/` の1行で作成し、無視されていなければ commit-mode にかかわらず `chore(pistack): .pistack/.gitignore を追加` としてそのファイルだけを1コミットにする（プッシュしない）。
既存の `.pistack/.gitignore` は symlink を含め書き換えない。detached HEAD やコミット失敗時はファイルを残しステージを外して stderr に1行出し、成功。
続けて、旧 `<cwd>/.pistack/runs` と `<cwd>/.pistack/db` があれば直下を `<cwd>/.pistack/tmp/runs` と `<cwd>/.pistack/tmp/db` へ移し、空の旧ディレクトリを消す（使用中、追跡あり、同名、symlink は見送り stderr に1行出す）。
クラウド環境では stdout が成功の1行であるときだけ、次の手順へ進む。
`fetch-origin.sh` も `pistack-layout.sh` も exit 0 でないとき止め、起動しない。
`pistack-layout.sh` の stderr の通知行も、`fetch-origin.sh` の stderr の通知行と同じく報告の `残` に書く。
止めたとき、12行の報告に stderr の1行を書き、サブエージェントの結果は書かない。
## PdM 基準のスナップショット

起動時の処理が成功した直後、サブエージェントの起動より前に、プロジェクトルートで次を1回実行する。
再開でも新規でも毎回上書きする（`models.conf` には書かない。セッション用の一時ファイルのみ）。

```bash
bash <skill-dir>/scripts/pdm-baseline.sh capture
```

`--slug` などホストごとの開始時の取得は `HOSTS.md` の capture の表に従う。
stdout は `baseline=` / `effort=` / `apply=` / `snapshot=` の行。`apply=no` でも続行する（強さの幅は適用しない）。
`ICHY_MODE_SUBAGENT=1` のとき実行しない。
`snapshot=` の絶対パスを `<snapshot>` とし、スナップショットを読むすべての呼び出しに `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。
export には頼らない（シェル状態を持ち越さないホストがある）。
セッション ID が無いホストでは capture が実行ごとに別ファイルを作るので、毎回この前置が必要。

```bash
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/pdm-baseline.sh show
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter --role <role> --entries "<一覧>" --label "<要素>=<ラベル>" ...
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select ... --strength "<要素>=<ラベル>" ...
```

`effort=` の値（`range` の `baseline_effort=`）は、サブエージェントのエフォートの判断が付かないときの既定。
`arena.sh prepare` / `pick-judge` は `--parent` が無いときだけスナップショットの `baseline` を親にする（`--parent` を付ければ読まない）。`candidates` は読まない。
その前の `range implementer` / `range reviewer` と `strength-range.sh filter --role implementer` / `--role reviewer` に同じ前置を付ける。
強さの幅を読むとき `ichy-models.sh range <role>` がこのスナップショットだけを使う（`HOSTS.md`「PdM 基準の強さの幅」）。

## 依頼種別

起動時の処理（「origin の取得」と「PdM 基準のスナップショット」）のあと、依頼文から種別を1つに決める。
依頼文は、引数、直前のユーザ発話、または依頼が無いときの一覧の答え。判定用の新スクリプトは作らない。

- `依頼なし`: 引数も直前のユーザ発話も無い。一覧の答えで種別が決まったら、その種別へ移る。
- `実装して`: `実装して` / `新機能を作って` / `機能を作って` / `仕様を起こして`。
- `仕様だけ先に`: `仕様だけ先に`。
- `レビューして`: `レビューして` / `コードレビュー` / `設計レビュー` / `ドキュメントレビュー`。
- `レビューして直して`: `レビューして直して` / `レビュー対応`。
- `指摘に対応して`: `指摘に対応して` / `指摘に対応` / `指摘を直して`。
- `セッション完了`: `セッション完了まで進めて`、および実装完了かつ SPEC / REVIEW / ASK の削除を言う依頼。
- `解決済みを掃除して`: `解決済みを掃除して` / `解決済みのレビュー結果を削除` / `レビュー結果を掃除` / `古いレビューレポートを片付けて`。
- `振り返り`: `振り返り` / `レトロスペクティブ` / `学びを残して` / `決定を残して`。
- `ADRにまとめる`: `ADRにまとめる` / `ADRにして` / `ADRにまとめて` / `決定をドキュメントに`。
- `続き`: 題名の無い `続き`。
- `未コミットのレビュー`: `no open session` かつ未コミットがあるときの対象決定だけに使う。
- どれにも当たらない自由記述は、その依頼として扱う。新しい作業なら `実装して` の経路に入れる。

種別が決まったら、経路表に無い節の規則はその実行では適用しない。
ホストが SKILL.md 全文を載せること自体は変えない。

共通で正とする節は 原則、origin の取得、PdM 基準のスナップショット、依頼種別、手順、失敗時、報告フォーマット、やらないこと。

| 種別 | 追加で正とする節 |
| --- | --- |
| `依頼なし` | `## 選択肢の提示`。一覧の答えで種別が決まったら、その種別の行へ移る |
| `実装して` / `セッション完了` | Issue の番号、セッショントーク、フェーズへの分割、仕様の委譲、標準パターン、席を外せる一言、委譲の一言、サブエージェントへのタスク文、モデルとホスト。ループなら回帰の再 fix と arena。`resolved` ならセッション完了のコミット。対象なしまたは再開なら未完了セッション |
| `仕様だけ先に` | `実装して` と同じ追加節。ループ節は正にしない |
| `レビューして直して` | Issue の番号、セッショントーク、標準パターン、席を外せる一言、委譲の一言、サブエージェントへのタスク文、モデルとホスト。ループ節と `resolved` の完了コミット。対象なしなら未完了セッション |
| `指摘に対応して` | `レビューして直して` と同じ追加節。ループ節と完了コミットは正にしない |
| `レビューして` | 標準パターン、委譲の一言、サブエージェントへのタスク文、モデルとホスト。セッショントークは正にしない。対象なしなら未完了セッション |
| `未コミットのレビュー` | `レビューして` と同じ追加節。対象決定だけに使う |
| `続き` | `## 未完了セッション`、再開先の状態が要求する節。in-progress の ASK なら `## セッショントーク`。起動するなら `## 標準パターン`、`## サブエージェントへのタスク文（テンプレート）`、`## モデルとホスト`、`## 席を外せる一言`、`## 委譲の一言`。フェーズの ASK なら `## フェーズへの分割`。Issue の読み出しは `## Issue の番号`。`resolved` なら `## セッション完了のコミット`。`spec-pending` なら `## 仕様の委譲`。ループなら `## 回帰の再 fix` と `## arena` |
| `解決済みを掃除して` | 標準パターン、サブエージェントへのタスク文。セッショントークと claim 取得は正にしない |
| `振り返り` | 標準パターン、サブエージェントへのタスク文。`resolved` ならセッション完了のコミット。セッショントークと claim 取得は正にしない |
| `ADRにまとめる` | `## ADR`。セッショントーク、claim、サブエージェント起動、セッション完了のコミットは正にしない |

- 利用上限と接続の中断は、サブエージェントを起動する経路で、その終了が起きたときだけ正。
## 選択肢の提示

選択肢付きで聞く場面は、すべてこの節の形にする。対象は、依頼が無いとき（「手順」の1）、`choose`（「未完了セッション」）、セッショントークの質問（「セッショントーク」の5）、分割案と前のフェーズの確認（「フェーズへの分割」）、報告の `次` で選ばせる判断（「報告フォーマット」）。

- 表示は番号付き箇条書き。ホスト固有の対話部品（ダイアログなど）は使わない。
- 候補が2つ以上あるときは番号付き一覧だけ。散文で並べない。候補が1つだけなら、番号を振らず1行で書いてよい。
- 番号は `1.` から振り、選択肢の名前を書く。説明が要るとき同じ行の後ろに短く添える。
- 一覧の前に、何を決めるかを1行で書く。後ろに、番号で答えられること、自由記述も受け付けることを1行で書く。
- 回答は番号を基本にする。番号以外は自由記述として受け、ユーザの言葉のまま扱う。どの選択肢にも当たらない答えは、この自由記述で返す。
- 一覧に無い番号、または番号か自由記述かを判断できない答えでは選ばない。同じ一覧を出し直す。推測で選ばない。
- 出し直しは同じ一覧につき1回まで。同じ質問を繰り返して催促しない。答えが来るまで待つ。
- 依頼が無いときの一覧で選べるのは1件だけ。複数を選んだ答え（`1,3`、`1と3`、番号と別の依頼の併記など）は指示エラーとし、どれも始めない。先頭だけを選ぶことも、順に処理することもしない。claim、セッショントーク、起動もしない。
- 1回の実行で進めるのは1タスクだけであることと、複数のタスクは端末で `ichy-durable` で進めることを伝え、1件だけ選べるように同じ一覧を出し直す。この出し直しは1回の制限に数えない。ほかの選択肢には掛からない。
- 選択肢に既定を付けない。番号の無い答えを既定の行として扱わない。
- 番号で答えられたとき、選んだ選択肢の名前を記録する（番号だけを残さない）。
- 答えを待ってターンを終えるときは、質問をメッセージの最後に置く。答えを待たない報告は、この形で終えない。
- 選択肢があるときは、一覧の直後の `番号で答えてください（自由記述も可）。` で終える。
- 選択肢が無いときは、必ず `？` で終わる疑問文で終える（例: `進めてよいですか？`、`PR の URL は何ですか？`）。`〜してください。` で答えを求めて終えない。
- 例外は、依頼が無いときの定型の1行 `依頼を文章で書いてください。` だけである。その後ろに経過や予定の段落を続けない。

依頼が無いときの一覧は、起動時の処理のあと、`mktemp` で保存先を作り、`request-menu.sh build --save <保存先>` を1回実行して作る。
このコマンドが `pick-resume-session.sh`、`list-in-progress-asks.sh`、`list-retro-targets.sh`、`list-retros.sh` を引数なしで実行し、`cleanup-reviews.sh` のドライランも読む（`resume` のとき `list-open-sessions.sh` も実行し、各セッションの `dirty` / `clean` を付ける）。
stdout の1行目は `state=<no open session|resume|choose|busy>`。続く各行は `<番号>` TAB `<kind>` TAB `<表示名>` TAB `<slug>` TAB `<絶対パス>`（kind は `ask` / `resume` / `session` / `handoff` / `other-request` / `wait` / `retro` / `adr` / `cleanup`）。
行が無いとき2行目が `prompt=free-text` で、依頼を文章で書くよう1行だけ出す。
PdM は行の番号と表示名をそのまま番号付き箇条書きにし、番号を数え直さない。
答えは `request-menu.sh resolve --answer "<答え>" --from <保存先>` で解決する。`--from` を省かない（省くと exit 2）。
`resolve` は保存した一覧だけを読み、入力を作り直さない。状態が変わっても、番号は提示した一覧の番号。
stdout は `kind=<kind>` TAB `slug=<slug>` TAB `path=<絶対パス>` の1行。exit 1 と `reprompt` のとき、同じ一覧を出し直す。
exit 1 と `multiple` は複数の番号の答えで、指示エラー。番号を1つずつに分けて `resolve` に渡さない。

状態は `pick-resume-session.sh` の結果で決まる。`no open session` / `resume` / `choose` / `busy` のどれか1つ。
未コミットは、`.pistack/` を除いた `git status --short` の行（ステージ済み、未ステージ、未追跡）で判定する。この判定は、`no open session` で自由記述の `レビューして` を受けたときの対象決定にだけ使う。一覧の出し分けには使わない。

| 状態 | 一覧（この順、番号付き） |
| --- | --- |
| `resume` | 未完了を全件、行ごとに1番号。各行は状態、slug、`dirty` または `clean`、絶対パス（`choose` と同じ形）。先頭は `pick-resume-session.sh` が返す再開する1件。続く行は `list-open-sessions.sh` の順。定型の選択肢は出さない。未コミットがあっても `レビューして` は出さない。振り返り対象が1件以上なら、セッション行の次に `振り返り`。残っている RETRO が1件以上なら、末尾（`振り返り` があればその次）に `ADRにまとめる` |
| `choose` | 行ごとに1番号。各行は状態、slug、`dirty` または `clean`、絶対パス。`続き` は出さない。振り返り対象が1件以上なら、セッション行の次に `振り返り`。残っている RETRO が1件以上なら、末尾（`振り返り` があればその次）に `ADRにまとめる` |
| `busy` | 保持中の未完了を `引き継ぐ <state> <slug>（保持 host:owner）` として行ごとに出す。続けて `別の依頼を書く`（busy のときは通常0件）と `保持中の実行が終わってから、もう一度依頼する`（何も起動しない）。振り返り対象が1件以上なら末尾の次に `振り返り`。残っている RETRO が1件以上なら末尾（`振り返り` があればその次）に `ADRにまとめる`。`handoff` 行を選んだときは依頼を `続き` とし、`acquire --slug <slug> --steal` で上書きしてから、その状態の `resume` と同じ続きに入る |
| `no open session` | 定型の選択肢は出さない（未コミットの有無にかかわらず）。ASK の行が1件以上あるとき、その行を先頭に番号付きで出す。振り返り対象が1件以上あるとき、ASK の次の番号に `振り返り`。残っている RETRO が1件以上あるとき、末尾（`振り返り` があればその次）に `ADRにまとめる`。ASK も振り返り対象も残っている RETRO も消せる取りやめた ASK も0件なら、番号付き一覧を出さず、依頼を文章で書くよう1行だけ出して待つ |

振り返り対象は、`list-retro-targets.sh` を引数なしで実行した `TARGET` 行。1件以上あるときだけ各一覧の末尾に `振り返り` を足す。0件なら足さない。他の番号は変えない。

残っている RETRO は、`list-retros.sh` を引数なしで実行した出力行（`<cwd>/.pistack/retrospecives/` の `*-RETRO.md`）。1行以上なら、全状態の一覧の末尾（`振り返り` があればその次、無ければその一覧の次）に `ADRにまとめる` を足す。0件なら足さない。既存の番号と名前は変えない。
選んだとき（自由記述が `ADRにまとめる` のときも同じ）は、パス指定なし（残っている RETRO 全件）でインライン実行する（「ADR」）。

消せる取りやめた ASK は、`cleanup-reviews.sh` を引数なしでドライランし、`DELETE` になった `abandoned` の ASK（条件は `ichy-cleanup` の SKILL.md。判定し直さない）。1件以上なら、一覧の最後（`ADRにまとめる` があればその次）に `解決済みを掃除して` を足す。0件なら足さない。
選んだとき、標準パターンの「解決済みを掃除して」に入る。ドライランを見せて確認を待ち、確認の前に `cleanup --apply` を起動しない。

タスクメモ（ASK の行）は、依頼が無いときの一覧の先頭に置く。
- 対象は `<cwd>/.pistack/sessions/` の `*-ASK.md` のうち、`in-progress` のものと、`ready`（ヒアリングを終え、実装を待つ ASK）で同じ slug の SPEC が無いもの。`done` と `abandoned` は出さない。
- `in-progress` は SPEC と REVIEW を持つセッションの ASK も含める。`ready` の行も同じ形で混ぜて出す。
- 一覧は `bash <ichy-cleanup-dir>/scripts/list-in-progress-asks.sh` の出力。引数なし。新しい順、1件1行、`日付` TAB `タイトル` TAB `絶対パス`。
- 各行は `タスクメモ「<タイトル>」（<日付>）`。claim が保持中（`claim_classify` の `held`）なら末尾に `（保持 <host>:<owner>）` を付ける。`own` と `stale` と claim が無いときは付けない。
- ASK の行は `no open session`、`resume`、`choose`、`busy` のすべてで出す。件数に上限は無く、全件出す。
- 表の番号は ASK の行が0件のときの番号。k 件あるとき、表の番号（`振り返り` を含む）はすべて k だけ後ろにずれる。`ADRにまとめる` も同じ。ずれは `request-menu.sh build` に入っている。番号は `request-menu.sh resolve` で読む。
- ASK の行を選んだとき、依頼は `実装して`、題名はその ASK の `title`。
- セッショントークは同じ slug の `status: in-progress` の ASK の続きから進め、通常の流れに入る。
- `status: ready` なら質問せず、その絶対パスを `判断:` に渡して `execute` から同じ流れに入る。
- ASK の行を選んだときは、どの状態でも、その slug を `session-claim.sh acquire --slug <slug>` で取得できたときだけセッショントークを始める（`ready` なら `execute` を起動する）。`--steal` は付けない。取得できなければ `busy` と同じく止める。
- 選んだ ASK の `## 前提` に `- フェーズ:` があるとき、前のフェーズが未完了でないかを確かめる（「フェーズへの分割」）。
- `choose` で ASK の行を選んだときは、`choose` の停止の対象にしない。セッション行の番号は、その行の続きに入る。

`resume` の答えは、番号が選ぶ行のパス。末尾の `振り返り`、`ADRにまとめる`、`解決済みを掃除して` はパスではなくその依頼。セッション行を選んだときの依頼は、題名の無い `続き`。
先頭の行は再開する1件で、「未完了セッション」の `resume` に入る。先頭以外を選んだとき、その slug を取得してから同じ続きに入る。
番号以外の自由記述は、`resume` では依頼（slug やパスに一致しても行を選ばない）。

`choose` の答えは、番号が選ぶ行のパス（解決は `request-menu.sh resolve`）。末尾の `振り返り` と `ADRにまとめる` はパスではなくその依頼。
番号以外の自由記述は、セッション行の slug か絶対パスに一致するときだけその行を選ぶ。ASK の行は自由記述では選ばず、番号で選ぶ。同じ slug のセッション行と ASK の行が並ぶことがある。
自由記述が `振り返り` と完全一致するときは依頼を優先し、行の再選択にしない。
自由記述が `ADRにまとめる` と完全一致するときも同じ。
末尾の `解決済みを掃除して` の番号と完全一致する自由記述もその依頼。一致しないとき、同じ一覧を出し直す。新しい依頼はユーザが書き直す。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. review-open foo dirty /abs/.pistack/sessions/2026-12-01-foo-002-REVIEW.md
2. spec-pending bar clean /abs/.pistack/sessions/2026-12-02-bar-001-SPEC.md
```

ASK の行も振り返り対象も残っている RETRO も0件の `no open session` では、番号付きの一覧を出さない。

```text
依頼を文章で書いてください。
```
## 手順

最初は「origin の取得」。`fetch-origin.sh` または `pistack-layout.sh` が exit 0 になるまで、未完了の判定もセッショントークも起動もしない。

1. **依頼を受け取る**
   - 呼び出し記法は `HOSTS.md`。依頼は引数か直前のユーザ発話。
   - どちらも無いときは、起動せず作業も始めない。
   - 依頼が無いときの一覧は、起動時の処理のあと「選択肢の提示」に従い待つ。`no open session` で ASK も振り返り対象も残っている RETRO も消せる取りやめた ASK も0件なら、番号付き一覧を出さず、依頼を文章で書くよう1行だけ出して待つ。
   - 番号が選んだ依頼、または番号以外の自由記述を以降の依頼とする。自由記述は一覧の外でもよい。ユーザが書いたので自動再開しない。一覧に出していない依頼を PdM が選ばない。
   - ASK の行は一覧に出している依頼なので、選ばれた行は `実装して` とする。
   - `resume` のセッション行は、題名の無い `続き` とする（「選択肢の提示」）。
   - `振り返り` は一覧の番号でも、自由記述が `振り返り` でもその依頼。
   - `ADRにまとめる` も同じ。`解決済みを掃除して` も同じである。
   - 目的、対象、完了条件、制約を取り出す。明示の対象が勝つ。明示はパス、PR、ファイル指定、または未完了セッションの `title` ではないタイトル。
   - 題名の無い `レビューして`、`続き`、`レビューして直して`、`指摘に対応して`、`実装して` は再開する。新しい題名は新しい作業。
   - 例外は、題名の slug に `ready` か `implementing` の SPEC が残る `実装して` とセッション完了（「仕様の委譲」の「題名指定の再開」）。
   - Issue の番号があるときは、セッショントーク、claim、起動より前に実在を確かめる。見つからなければ作業を始めずに止まる。指定が無ければ聞かない（「Issue の番号」）。
   - 対象の指定が無いときは、起動時の処理のあと「未完了セッション」を実行する。`resume` の絶対パスが作業。
   - `choose` では起動せず、セッショントークも始めない。
   - `busy` でも起動せず、セッショントークも始めず、未コミットにも進まない。
   - ASK の行と `kind=handoff` は「選択肢の提示」に従う。`handoff` のときは `acquire --steal`。
   - `振り返り` を選んだときはこの限りでない（起動し、セッショントークは始めず、claim は取らない）。
   - `ADRにまとめる` を選んだときは、起動せず、セッショントークも始めず、claim も取らず、パス指定なし（残っている RETRO 全件）でインライン実行する（「ADR」）。
   - `解決済みを掃除して` を選んだときは、どの状態でもセッショントークを始めず claim も取らず、PdM がドライランし、確認のあと `cleanup --apply` を起動する。
   - `no open session` のときだけ未コミットを対象にする（`git status --short`、`git diff`、`git diff --cached`、未追跡）。`.pistack/` は読まない。
   - `実装して`、`仕様だけ先に`、`レビューして直して`、`指摘に対応して` は、起動前にセッショントークを終える。
   - `レビューして` 単独、`cleanup`、`振り返り` ではセッショントークを走らせず、`判断:` を書かない。
   - `ADRにまとめる` もセッショントークを走らせない（起動しない）。
   - 新規実装と新機能は `execute` に渡す。PdM は実装しない。
   - 仕様を先に確定したいなら、セッショントークのあと `今回の範囲: 仕様のみ` で `execute`（複雑なら `spec`）を動かし、SPEC を `review` してから実装する。
   - 同じタイトルの ASK が `status: done` または `status: ready` なら、あとの `実装して` はその ASK を使う。セッショントークはやり直さない。
2. **計画を立てる**
   - 役割の順序と回数を決める（「標準パターン」）。セッショントークが要る依頼では、終わってから確定する。
   - 既定は逐次。独立したレビューだけ並列でもよいが、採番が共有なので推奨しない。再開は `resume` の1件だけで並列にしない。
   - `実装して`、セッション完了、`仕様だけ先に` では、仕様を `spec` に渡すかを決める（「仕様の委譲」）。
   - フェーズに分けたときは、実装フェーズの順序を計画しない。分割案の確認と全フェーズの ASK の作成で止まる（「フェーズへの分割」）。
   - レビュータイトルを1つ決める。`振り返り` は `振り返り` で固定する。再開ファイルの `title`、セッショントークのタイトル、依頼の短縮は使わない。
   - それ以外は再開ファイルの `title` があれば使い、変えない。無ければセッショントークのタイトル、それも無ければ依頼の主題を短く表す（例: `ログイン機能レビュー`）。
   - フェーズに分けたときは、進めるフェーズの題名を決めない。各フェーズの題名は「フェーズへの分割」に従い、レビュータイトルはフェーズ1の題名になる。
3. **サブエージェントを起動する**
   - 起動方法と `model` の渡し方は `HOSTS.md`。同じステップで複数ホストは使わない。
   - ホスト判定は、最初の起動前に `bash <ichy-setup-dir>/scripts/ichy-models.sh host` を1回実行し、その1行を使う。env の表を手で評価しない。`<ichy-setup-dir>` は `skills/ichy-setup` の絶対パス。
   - エフォートはその起動の中身で親が選ぶ。設定に保存しない。対象は `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` だけ。
   - ロール名だけではエフォートを決めない。族と provider は変えない（一覧から選ぶ場合を除く）。`models.conf` は書き換えない。
   - サブエージェントを起動する直前に、`bash <ichy-setup-dir>/scripts/ichy-models.sh list` で一覧を読む。要素と渡し方は `HOSTS.md` の「難易度で一覧から選ぶ」。
   - 一覧があれば、幅で絞った中から難易度で1件を選ぶ。`spec` / `execute` / `review` では、モデルとエフォートを、初回レビューで must-fix が空になることを目指して選ぶ。判断は親が行い、順序表は作らない。強さの幅は変えない。
   - 判断が付かないときは `inherit`（モデルを渡さず親を継承。親が一覧に無くてもよい）。並び順では選ばない。一覧の外は選ばない（この継承だけが例外）。
   - 一覧が無い（exit 1）、または読めないときは、モデルを渡さず親を継承する。`pdm` は一覧から選ばない。
   - 強さの幅: 一覧があるとき、選ぶ前に `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>` を読む。
   - `apply=yes` なら各要素にラベルを付け、`strength-range.sh filter --role <role> --entries "<一覧>" --label "<要素>=<ラベル>" ...` を実行する。同じ前置を付ける。
   - その出力から、難易度とサブスク優先で1件を選ぶ。範囲内が無いとき、基準点に最も近い要素を出す（範囲外でも選んで起動を続ける）。
   - ラベルは親の判断。順序表は作らない。判断が付かない要素にはラベルを付けない。`apply=no`、または 0 以外なら、幅を使わず一覧から選ぶ。
   - 「回帰の再 fix」の1回は、通常はこの絞り込みで選び、直前の `fix` より強い方が直せると判断するときだけその節で選ぶ。
   - 同程度ならサブスクを選ぶ。課金種別は `model-billing.sh <provider>` の1行（`subscription` か `payg`）。
   - サブスク内に合う要素が無いとき、または重い認定のときは payg も候補にしてよい。判断が付かないとき `inherit`。`model-billing.sh` が 0 以外なら課金種別を使わず従来どおり選ぶ。
   - 明らかに軽いサブエージェントは下げる。明らかに重いサブエージェントは、`high` を上限に、そのモデルの段の範囲で上げる。
   - `spec` / 初回の `execute` / 初回の `review` は、初回レビューで must-fix が空になることを目指すので下げない。
   - 判断が付かないときは開始時エフォート（`effort=`。`range` の `baseline_effort=`）。それも無ければ渡さない。渡し方は `HOSTS.md` の「サブエージェント起動時のエフォート」。段数の表は作らない。
   - 開始時が `off` なら、実行中に変わった親の段も渡さない。
   - 軽い例: ドライランだけの cleanup、箇所が明らかな小さい fix、差分が小さい再レビュー、短いセッションの retro。
   - 重い例: 新規の仕様と実装、広い差分のレビュー、同じ指摘が残った再修正、ホスト差分とスクリプトとテストにまたがる変更。
   - 段の語は `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`。`off` と `none` は親が選ばない。上限は `high`。`xhigh` と `max` は選ばない。
   - 開始時が `xhigh` または `max` でも、その起動では `high`。段が無いモデルは、族を推測して名前を作らず、そのまま起動する。
   - 末尾の `fast` はエフォートではない。エフォートは `fast` の直前のトークンであり、`fast` は残す。
   - 起動直前に、自分でやるかを判断する。依頼は権限であり義務ではない。対象はそのステップだけ。ロール名だけでは決めない。難易度は上のエフォート判断と同じ。
   - 自分でやった方が効率的なら、確認せず自分でやる。軽い例は自分でやってよい。重い例は渡す。
   - 判断が付かないときは渡す。この判断ではユーザに確認しない。自分でやったステップは起動しない。
   - 自分でやるときも、そのステップのサブエージェントが作る成果物と完了条件に従う。ループの起動条件（must-fix、retro、cleanup）は変えない。サブエージェントを起動するときのエフォート選択は残す。
   - 前提不足で起動できないときは、この判断をせず、失敗時の代行禁止に従う。
   - 自分でやると決めたら、作業の前に開始の合図 `bash <skill-dir>/scripts/self-step-start.sh` を実行する。タイトルが `▶`（自律走行中）になる。このコマンドだけを1回のシェル呼び出しで実行する。
   - 引数、`cd`、`&&`、`;`、パイプ、リダイレクトを付けると検知されない。自分でやるステップごとに実行してよい。何度実行しても結果は同じ。終了の合図は無い。
   - `ichy-adr` の前にも同じ合図を実行する（「ADR」）。席を外してよいと伝える一文の前にも、最初のステップをサブエージェントに渡すかどうかにかかわらず実行する。
   - セッショントーク中、読むだけの確認、渡すステップ（席を外してよいと伝える前を除く）、`choose` / `busy` の停止では実行しない。
   - そのセッションで最初に自律走行に入る直前（サブエージェントの起動、または自分でやるステップの作業の開始）の一文は、下の「席を外せる一言」に従う。
   - 起動直前ごとに「委譲の一言」を1文出す。担当ロール、ステップ、その起動の provider・model・エフォートを含める。
   - 起動直前に claim を `heartbeat --child-running 1`、戻った直後に `--child-running 0`。例外は「未完了セッション」。
   - プロンプトの先頭は `Read <absolute SKILL.md path> before anything else.`。パスはワーカー SKILL.md の絶対パス。続けて「サブエージェントへのタスク文」。最後に `HOSTS.md` の「共通の規則」のブロックをそのまま置く。サブエージェントはサブエージェントを起動しない、という行もこのブロックにある。
   - `<skill-dir>` はこのスキルのディレクトリ（`ichy-mode`）。役割は `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` だけで、`ask` は渡さない。
   - 作業ディレクトリを変えると、レポートはその `.pistack/sessions/` に出る。PdM も同じ作業ディレクトリで残件を探す。
   - 保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。`.pistack/.gitignore` は ichy-mode の起動時にだけ作る。ほかでは git add も .gitignore も書かない。cleanup は git 管理下かどうかを削除条件にしない。
   - stdout はスキルが定義した要約（12行以内）。詳細はレポート。終了コードと前提不足は `HOSTS.md` を見る。
4. **結果を検証する**（PdM の仕事）
   - 要約だけで完了と言わない。レポートのパスが返り、ファイルがあるかを確認する。
   - テストと検証コマンドの実行は、そのステップの担当者（サブエージェントなら実装者）の仕事である。
   - PdM は代わりにテストスイートや `scripts/verify.sh` を実行しない。
   - PdM が見るのは、要約とレポートの検証コマンドと結果、レポートの実在まで。
   - 検証が未実行または不足なら、代わりに回さず、そのサブエージェントを再起動する。
   - 自分でそのステップを行ったときだけ、完了条件として自分で検証する。
   - 残件は `skills/ichy-fix/scripts/list-findings.sh <report> --open` と `--must-fix` で数える（読むのは TSV の数行まで）。残件は `*-REVIEW.md` を見る（`*-SPEC.md` は数えない）。
   - `ichy-fix` は `## 対応ログ` の検証コマンドと結果まで見る。「検証していない fixed」は未完了。
   - `判断:` がある依頼では、question をユーザに返さない。再起動はセッショントークに従う。PdM はその質問を決めない。
   - `判断:` が無い依頼で question が1件返ったとき、その1件をユーザに返す。PdM は決めない。
5. **反復する**
   - `review` → `fix` → 同タイトルで `review` までを基本1周。新規実装はセッショントークのあと `execute` から始める。
   - 次の `fix` は、渡したレポートの `list-findings.sh --must-fix` が1行以上のときだけ。再開では `resume` のパス、再レビュー後はその新しいレポート。空なら起動しない。`--open` は残っていても報告する。
   - 同じレポートに `--regression` が1件でもあれば、通常の `fix` は起動せず「回帰の打ち切り」に従う。別のレポートを選ばせない。
   - `fix` の直前に `bash <skill-dir>/scripts/fix-record.sh fix --report <渡す REVIEW> --model <モデル>` で残す。値は実際に渡す `<provider>/<model>`（または slug）。`inherit` と自分でやるとき親のモデル（`baseline=`）。
   - 親のモデルが分からない（`none`）とき `-`。利用上限か接続の中断で代替したとき、再起動の直前にその値で書き直す。「指摘に対応して」の `fix` でも残す。
   - 「指摘に対応して」は重要度に関係なく `fix` を1回だけ起動し、戻ったら止める。周回しない。retro も cleanup もしない。
   - `--must-fix` が空の REVIEW は解決済み。low と info が open でも `review-open` に残さない。残件の蒸留は `ichy-retrospective`。
   - ループとは、`review` → `fix` → 同タイトルの再レビュー（最大3周。前の周より must-fix が減らないとき、または前の周の指摘が must-fix のまま残るとき打ち切る）。
   - 周の数と打ち切りは、`review` が戻るたびに `loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once> --start <始めた REVIEW> --latest <最新 REVIEW>` の1行で決める。
   - `--start` は初回 `review` の REVIEW、または `review-open` の再開ファイル。`--latest` は `latest-session-file.sh` の出力。
   - stdout は `next=<fix|retro|refix-regression|stop-regression|stop-question|stop-unclosed|stop-unfinished|stop-no-progress|stop-max-rounds|stop-not-in-loop>` TAB `round=<n>` TAB `reason=<一行>`。
   - `next=fix` のときだけ次の `fix` を起動し、`next=retro` のときだけループ出口の `retro` に進む（フェーズの ASK を持つセッションでは、先に「フェーズへの分割」の「仕様のレビューの続き」を見る。書きかけの REVIEW から再開したときと、最新の SPEC が `ready` か `implementing` のときも同じである）。
   - `next=refix-regression` と `next=stop-regression` は「回帰の打ち切り」に従う。それ以外は止まり、`reason` を報告に書く。
   - 回帰の再 fix の1回は `round` に数えず、直後の再レビューでは must-fix の件数を比べない。その REVIEW に通常の `fix` もしたとき、1周と数え、件数も比べる。
   - 前の周と同じ指摘かは、`- 前回: R-###` 行だけで照合する。番号が同じでも、`- 前回:` が無ければ別の指摘。
   - このループを持つのは `実装して`、`レビューして直して`、`続き`、`review-open` の再開で `--must-fix` が1行以上あってループに入ったあと、または回帰の再 fix を行ってループに入ったあと、およびセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼。
   - **回帰の打ち切り（原因ベース）**: 最新 REVIEW に `--regression` が1件以上あれば、次の順で進む。(1) `next=refix-regression` なら「回帰の再 fix」の条件を見て、満たせば再 fix を1回だけ行い、同じタイトルで再レビューする。(2) `next=stop-regression`（再 fix は使用済み）、または (1) の条件を満たさないときは、「arena」の発動条件を見る。発動するとき arena を行い、その結果を見てから止めるかを決める。(3) 発動しないとき（条件を満たさない、または arena が起動できない）は、そこで周を止める。
   - 次の `fix` は起動しない。`retro` も `cleanup` も起動しない。この順序は `--must-fix` の件数より先。regression は数の対象外なので、`--must-fix` が空でも止める。最大3周と ID の規則より優先する。
   - レポートは `partial` のまま、`残` に regression の ID とタイトルと、再 fix を使用済みか、しなかった理由を書いて人に返す。
   - ループ出口は `bash <ichy-cleanup-dir>/scripts/review-state.sh <最新 REVIEW>` の1行だけで行う。出口は `state=resolved` のときだけ。
   - stdout は `state=<resolved|must-fix|question|regression|unclosed|unfinished>` TAB `must_fix=<n>` TAB `question=<n>` TAB `regression=<n>`。「`--must-fix` と `--regression` が両方空」と書いた出口は、すべて `state=resolved` を指す。
   - `state=question` は question が残って止まる。retro も cleanup もしない。question の行は `list-findings.sh <report> --question`。
   - `state=regression` は回帰の打ち切り、`state=unclosed` はコメントかコードフェンスが閉じていない失敗、`state=unfinished` は書き終えていない REVIEW（`written` が `yes` でない）。どれも retro も cleanup もしない。
   - `written` 行の無い古い REVIEW では、`status: open` で指摘が0件、雛形の記入欄が残るものを unfinished とする。
   - そのループを `list-findings.sh --must-fix` が空で、かつ `--regression` も空で抜けたときだけ、同タイトルで `retro` を1回だけ起動する。初回レビューで既に空で `fix` を0回のときも起動する。
   - これは `実装して` と `レビューして直して` とセッション完了の初回 `review` に限る。`review-open` の再開で最初から空ならループには入らない。依頼が `レビューして`・`仕様だけ先に`・`指摘に対応して` なら止まり、それ以外の依頼は `next=retro` としてループ出口に進む。
   - 最新 `*-REVIEW.md` の絶対パスを渡す。最新は `latest-session-file.sh --slug <slug>` の1行。NNN の順。mtime、`ls -t`、再開行のパス、要約のパスでは選ばない。
   - cleanup の `対象` に SPEC も含めるとき `--kind any`。exit 1 はその slug の REVIEW が無いこと。渡す対象と入力レポートはその絶対パスだけ。
   - 返った RETRO の絶対パスが実在することを確認してから成功とする。`retro` が失敗したとき、または RETRO が保存されていないとき cleanup しない。
   - `実装して`、`レビューして直して`、`続き`、セッション完了は、ループ出口の `retro` を1回だけにし、RETRO の保存を確認してから `cleanup --apply` する。`retro` を2回起動しない。`review-open` でも同じ。
   - 最新 REVIEW の `list-findings.sh --must-fix` と `--regression` が両方空で、返った RETRO が実在するときだけ cleanup する。件数は再確認しない。ドライランでユーザに戻らない。
   - 削除はそのタイトルの SPEC / REVIEW / ASK だけ。RETRO は残す。他タイトルと未解決セッションは消さない。
   - `cleanup --apply` は渡す。タスク文に「ユーザは削除を承認済み」と明記する。PdM が直接削除しない。
   - これらの依頼の `cleanup --apply` では、`対象` に最新 `*-REVIEW.md` または SPEC の絶対パスを書き、`入力レポート` は n/a。そのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない。`--force` は書かない。
   - `cleanup --apply` 成功後の `ichy-adr` は「ADR」。`cleanup` を渡す前に「claim の解放、対象の控え、起動」の順。
   - `commit-mode.sh` が `resolved` のときは、`cleanup --apply` を渡す直前に対象を控え、その成功（と `ichy-adr`）のあとに「セッション完了のコミット」を1回行う。`振り返り` でも同じ。
   - must-fix が残ったまま抜けるとき（`stop-max-rounds` または `stop-no-progress`）、または regression で止まるときは retro を起動せず cleanup しない。理由を添えて報告して止まる。
   - `ichy-retrospective` は must-fix、question、regression が残るセッションを対象外とする。決定が変わりうるので蒸留が古くなる。
   - question が残って止まるときは、1回再起動のあとでも retro も cleanup もしない。既存 RETRO のスキップや `--force` は `ichy-retrospective` のまま。PdM は `--force` を新たに要求しない。
   - `レビューして` 単独、`仕様だけ先に`、`解決済みを掃除して` はループが無いので retro しない。`レビューして` 単独と `仕様だけ先に` は cleanup も足さない。`ADRにまとめる` もループを持たず起動しない（「ADR」）。
   - `振り返り` もループを持たない。名指しなしの `retro` が返した RETRO の保存を確認したら、確認せず、今回 RETRO を作成または追記したタイトルだけ `cleanup --apply` する。
6. **報告する**（12行以内）
   - 報告の形は「報告フォーマット」。結論（各役割1〜2行）を先に置く。
   - `振り返り` では、skipped のタイトル（既存 RETRO が記録済みのため今回は cleanup しない）と、`ASK not done` で残したタイトルを残タスクに挙げる。
   - skipped は `RETRO:` 行の `status=skipped` の `slug=`。`ASK not done` は、cleanup のサブエージェントに `cleanup-reviews.sh --porcelain` の `KEEP` 行（`KEEP` TAB `<slug>` TAB `<kind>` TAB `<絶対パス>` TAB `<理由>`）を返させ、理由が `ASK not done` の行の slug 列から取る。ファイル名から slug を切らない。
   - skipped は選択肢の `振り返り` に出続けるので、`解決済みを掃除して` で消せると案内する。`ASK not done` は、ASK を `done` にするか整理するまで消えないと書く。
   - パッチ・指摘本文・要約の丸写しはしない。
## テストリソースのロック

共有リソースを使うテストは、`skills/ichy-mode/scripts/resource-lock.sh` で `.pistack/tmp/db/locks.db` のロックを取る。
取るのはテストを実行する者（サブエージェント。PdM が自分でテストを実行するとき PdM）。起動時に PdM が代わりに取らない。
名前付きロックと、プロジェクト全体のロック（`--project`）がある。
同じ名前は同時に1つ。取れないとき待ち、上限超過は exit 124。
pid が死ねば失効し、pid が無いとき heartbeat と TTL で失効する。別ホストの行は競合とみなさない。
claim とは別物で、claim の代わりにならない。手順は `ichy-execute` の SKILL.md にある。

## 実績の記録と統計

起動は1回ごとに `runs` 表へ1行残す（DB はロックと同じ `locks.db`）。統計は `ichy-stats`（`run-record.sh stats`）。

- 記録の手順はホストごとに違う（pi の PdM は呼ばない）。`HOSTS.md` の「実績の記録」を見る。
- 起動の前後に、`HOSTS.md` の「実績の記録」の引数で `run-record.sh start --step <step> --client <client> --slug <slug> --model <model> --cwd <作業ディレクトリ>` と `run-record.sh finish --id <ID> --outcome <outcome> --exit <終了コード> --cwd <作業ディレクトリ>` を呼ぶ。
- `start` の出力が空なら `finish` を呼ばない。
- step は `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` / `arena-frame` / `arena-candidate` / `arena-judge` / `arena-graft` のどれか。
- 記録の失敗（sqlite3 が無い、DB が壊れている、ロックの待ちが上限を超えた、など）でステップを止めない。
- 統計は判断を要さない。`ichy-stats`（`run-record.sh stats`）を直接実行し、表をそのまま出す（12行の外）。
- セッショントーク、claim、サブエージェントは使わない。`記録がありません` と出たら、そのとおり伝える。

## セッショントーク

セッショントークは、起動する前に、ユーザへ聞く質問を閉じる。
セッショントーク（ユーザにしか分からない製品判断）は残す。自分でやるかどうかの難易度判断ではない。
対象は `実装して`、`仕様だけ先に`、`レビューして直して`、`指摘に対応して` だけ。
`レビューして` 単独と `cleanup` では走らない。未完了セッションが `choose` のとき、セッショントークを始めない。

判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。
行があるとき、サブエージェントは question で止めない。パスなら ASK の回答で閉じる。`なし` なら `現状維持` で閉じる。
行が無いときだけ、サブエージェントは質問を1つ返してよい。

レビュータイトルを先に1つ決める。主題を短く表し、指定があればそれを使う。`実装して` とセッション完了では、「題名指定の再開」を見る。当たるとき、フェーズ分割の判断も、`in-progress` の ASK に残る質問以外は聞かない。
この節の1のあと、一覧の前に、フェーズに分けるかを判断する（「フェーズへの分割」）。分けるとき、レビュータイトルはフェーズ1の題名になり、質問と ASK の作り方と閉じ方はその節が優先する。分けたときは質問せず、フェーズ1も起動しない（「フェーズへの分割」）。
同じタイトルで `status: done` または `status: ready` の ASK が既にあるときは、セッショントークをやり直さない。
この ASK は `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<レビュータイトル>" --status done,ready` の1行で決める。`title` が同じで、`status` が `done` または `ready` のものを使う。タイトルが同じとは、タイトルから作った slug とファイル名の slug が一致すること。exit 1 なら該当は無い。フロントマターを読んで比べない。
同じタイトルの ASK（`in-progress` も含む）の `## 前提` に `- フェーズ:` があるとき、claim の取得と起動より先に、前のフェーズの確認をする（「フェーズへの分割」）。
その絶対パスを `判断:` に書き、起動する。一文は手順で最初に自律走行に入る直前の1回に出す。この段では出さない。
セッショントークは PdM がインラインで実行する。`ichy-ask` をサブエージェントにしない。起動に `ask` を渡さない。
次の2文は、セッショントークのあいだだけに掛かる。出たあとの、起動直前の自分実行には掛からない。
PdM はコードを編集しない。REVIEW と SPEC は書かない。
セッショントークの ASK ファイルだけは PdM が書く。サブエージェントはユーザに質問できない。

1. 依頼、README、AGENTS.md、対象の diff またはレポートを読む。読むだけ。
2. ユーザにしか分からない質問だけを一覧にする。読んだファイルが答えていることは聞かない。未決の項目はすべて入れる。
   - 対象。何を変えるかと、何を変えないか。
   - 完了の観測。自動テストで見る受け入れ基準。
   - 振る舞いが変わる判断。エラー、互換、既存データ。
   - プロダクト判断。画面に出す文言、互換を壊すかどうか、セキュリティ上の選び方。
   - 自動化できない検証を残すかどうか。
   - 禁止。コミット、破壊的変更、範囲外。
3. `指摘に対応して` では、状態が question の既存指摘を一覧に入れる。直すと振る舞いが変わる open の指摘も入れる。
4. 一覧が空なら、ASK ファイルを作らない（ASK の行を選んだときは、この段を使わず、下の「ASK の行を選んだとき」に従う）。タスクの `判断:` は `なし`。
   - 決まっている事実は `前提:` に書く。事実が無ければ `前提: なし`。一文は手順で最初に自律走行に入る直前の1回に出す。この段では出さない。
   - 例外は、依頼が Issue の番号を指定しているとき。番号を残すための ASK を作って閉じ、その絶対パスを `判断:` に渡す（「Issue の番号」）。
5. 一覧が空でなければ、最初の質問より前に ASK を作る。同じ slug で `status: in-progress` の ASK があるとき、新しいファイルは作らず、その ASK に続きを書く。
   - その ASK は `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<レビュータイトル>" --status in-progress` の1行の絶対パス。exit 1 なら新しく作る。
   - `<ichy-ask-dir>` は `skills/ichy-ask` の絶対パス。プロジェクトルートで実行する。`ichy-ask` のディレクトリへ移動しない。
   - `bash <ichy-ask-dir>/scripts/new-ask-file.sh "<レビュータイトル>"` を、最初の質問より前に実行する。失敗したら質問を始めない。
   - 一覧は ASK の `## 未解決・追加で聞きたいこと` に書いてから、1回だけ出す。1問ずつ聞く。「まとめて聞いて」のときだけまとめて聞く。同じ質問を繰り返さず、答えが来るまで待つ。
   - ASK の `## 前提` に `- 作業:` があるときは、質問のたびに質問文の直前へ `作業: <要約>` を1行で添える。要約は1〜2文で、何をするかと、書かれていれば終わったと言える状態と範囲外を含める。その行に無いことは足さず、全文も貼らない。範囲を変える回答のあとは、その回答を反映した要約にする。まとめて聞くときは先頭に1回だけ。その行が無い ASK では添えず、作業を推測して書かない。
   - 質問に選択肢があるときは、「選択肢の提示」の番号付き箇条書きで出す。選択肢の無い質問は、番号を振らずに聞く。
   - 各回答は、その場で `bash <ichy-ask-dir>/scripts/append-ask-answer.sh` により記録する。番号で答えられたときは、選んだ選択肢の名前を回答として書く。
   - 範囲、振る舞い、受け入れ基準、検証を変える追加だけ、一覧に足してから出る。それ以外はメモにし、新しい質問にしない。
6. execute、review、fix は、ASK を閉じるまで起動しない。
   - 閉じ方は、回答の内容で判断する。SPEC にして実装する内容があれば `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready`、無ければ `--status done`。exit 0 まで待つ。
   - `ready` は、ヒアリングを終え、実装を待つ ASK。`execute` がその ASK から SPEC を作ったときに `done` にする。
   - `実装して` と `仕様だけ先に` は通常 `ready`。`レビューして直して` と `指摘に対応して` は SPEC を作らないので通常 `done`。依頼の経路ではなく、回答の内容が決める。
   - どちらにするかが明らかでないとき（対応すべきことが明らかでないとき）は、1問だけ確認する。
   - ユーザが打ち切ったら、`bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status abandoned` を実行する。起動しない。席を外せる一言も出さない。未回答の項目を報告する。
   - ユーザに質問を戻すのは、この打ち切りと、上の閉じ方の確認だけ。
7. 「任せる」と「現状維持」は回答。記録する。未回答のまま残さない。
8. ASK を作ったあとのサブエージェントには、`判断:` にその ASK の絶対パスを渡す。`仕様だけ先に` のあとの `実装して` も、同じ ASK を渡す。

ASK の行（タスクメモ）を選んだとき（「選択肢の提示」）は、一覧が空かどうかにかかわらず、その ASK に続きを書く。同じ slug の `status: in-progress` の ASK を使い、新しいファイルは作らない。
未回答の項目があるとき、その項目だけを一覧にして1問ずつ聞く。
全項目が回答済みなら、手順6に従って `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready` か `--status done` を実行し（通常 `ready`）、exit 0 を確かめ、`判断:` にそのパスを渡して起動する。
例外は、`ichy-adr` が作ったタスクメモ（`## 前提` に `- 申し送り元:` がある）の質問に `行わない` と答えられたときである。全項目が回答済みでも `ready` や `done` にせず、打ち切りと同じに扱う。回答を記録し、`bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status abandoned` を実行して exit 0 を確かめ、起動せず、claim を解放して、行わないと決めたことを報告して終える。題名で依頼されたときも同じ。
同じ質問に `別のタスクを選び直す` と答えられたとき、回答を記録せず、ASK を `in-progress` のまま残す。起動せず、claim を `session-claim.sh release --slug <slug>` で解放し、依頼が無いときの一覧（`request-menu.sh build`。保存先を作り直す）を出し直して待つ。打ち切りの報告はしない。
`status: ready` の ASK の行を選んだときは、続きを書かず、質問もしない。`bash <ichy-ask-dir>/scripts/finalize-ask.sh` も実行しない。その絶対パスを `判断:` に渡して `execute` を起動する。例外は前のフェーズの確認だけ。

セッショントークのあと、PdM はその質問を自分で決めない。
execute が `status: blocked` を返したとき、または review か fix が question を残したとき、同じサブエージェントを1回だけ再起動する。
タスクに、停止は禁止であり、ASK の回答か `現状維持` で閉じると書く。この再起動は、review と fix の周回に数えない。
2回目も止まったら、サブエージェントの失敗として報告して止まる。ユーザに聞かない。
この再起動では「席を外せる一言」を出さない。ただし、再起動の直前には「委譲の一言」を出す。
利用上限と接続の中断の再起動は、この1回とは別の回数。
## フェーズへの分割

一つのセッションで終わらない大きな要件は、フェーズに分ける。フェーズごとに ASK を1つ作り、チャットでは分割と ASK の作成までで止める。
「仕様の委譲」は仕様と実装の担当を分ける判断で、これとは別。両方を使ってよく、仕様の委譲はフェーズの中であらためて判断する。

- 対象: `実装して`、セッション完了、`仕様だけ先に` の新しい作業だけ。
- 分割しない: セッショントークを通らない依頼、`レビューして直して`、`指摘に対応して`、未完了セッションの再開、ASK の行を選んだとき、同じタイトルの ASK が（`status` を問わず）既にあるとき、`- フェーズ:` がある ASK を使うとき。
- 残りのフェーズがある依頼が、その ASK の全体の目的と同じなら、分割し直さず、新しい ASK も作らない。残るフェーズのうち番号が最も小さい ASK の行を選んだときと同じ。
- 判断: セッショントークの1のあと、質問の一覧を作る前に1回だけ行う。件数や行数の閾値も、点数の表も作らない。分けるか分けないかを指定されたら従う。判断が付かないときは分割しない。
- 大きい例: 独立した機能が複数あり、それぞれに仕様とレビューが要る。
- 大きくない例: 変更は広いが同じ変更の繰り返し。
- 分け方: 各フェーズは、1セッションで完了でき、止めても既存の機能が壊れない単位。前のフェーズだけに依存する順に並べる。
- 題名: `フェーズ<n> <内容>`。番号は先頭。slug は40文字で末尾が切れるので、番号を末尾に付けると同じ slug に潰れる。10以上なら2桁。
- 題名の確認: すべての題名を `session-slug.sh "<題名>"` に渡し、出力が互いに異なることを確かめる。
- 各 slug で `find-ask.sh --slug <slug> --status in-progress,ready,done,abandoned` と `latest-session-file.sh --slug <slug> --kind any --include-superseded` がどちらも exit 1 であることを確かめる。重なるとき `<内容>` を変える。
- 分割案の確認: ASK を作る前に、案を1回だけ出す。フェーズごとに、題名、範囲、前のフェーズへの依存を1〜2行で書く。続けて「選択肢の提示」の形で、1. `この分割案で進める` 2. `分割せずに進める` を出す。
- 自由記述は案への修正として受け、反映して進む。題名が変わったら確認をやり直す。案は出し直さない。この確認だけは ASK が無いまま聞き、答えは ASK を作った直後に記録する。
- `分割せずに進める` なら、この節を使わず通常のセッショントークに戻る。取りやめなら、ASK を作らず、起動せずに報告して止まる。
- ASK の作成: 承認のあと、フェーズ1の slug の claim を取得する（承認の前は取得しない）。フェーズの順に `new-ask-file.sh "<題名>"` を1回ずつ実行し、全フェーズの ASK を質問より前に作る。レビュータイトルはフェーズ1の題名。
- ASK に書くこと: 各 ASK だけで始められるように、作った直後に全フェーズへ書く。`## 目的`、`- フェーズ: <n>/<総数>`、全フェーズの題名（実施順）、このフェーズの範囲、範囲外（どのフェーズで行うか）、前のフェーズへの依存。依頼と読んだファイルから決まっている事実も書く。
- 依頼が Issue の番号を指定しているとき: `## 前提` の `- refs を付ける Issue:` の行。
- 最初の `Q-###`: 分割案への答え。`append-ask-answer.sh` で全フェーズの ASK に記録する。回答が1件も無い ASK は `ready` にできない。
- 質問: 質問はしない（全体の質問も含め）。全体に関わる未決の論点は、フェーズ1の ASK に `（全体）` を付けて未回答のまま残し、各フェーズの ASK へは写さない。後のフェーズ固有の質問は、そのフェーズを始めるときに聞く。
- 全体の回答は、受けたターンで全フェーズの ASK に記録する。回答が範囲だけを変えるときは、全フェーズの記述をその回答に合わせて直す。
- 順序の変更と取りやめ: 番号を新しい実施順に1から振り直す。題名が変わるフェーズは、確認のあと新しい題名で ASK を作り、記述、回答、未質問を写し、元を `abandoned` にする。要らない ASK も `abandoned`。残る ASK の `- フェーズ:`、題名の一覧、依存を直す。進める題名が変わったらレビュータイトルも替え、claim を新しい slug で取り直す。
- 閉じ方: 全フェーズの ASK は `in-progress` のまま残す（分割案への答えは記録する）。`ready` にはしない。打ち切ったら、作った全フェーズの ASK を `abandoned` にする。
- 進める範囲: フェーズ1は起動せず、実装もしない。分割と全フェーズの ASK 作成で止まり、端末で `ichy-durable` を実行して続きを準備・実行するよう案内する。後からフェーズを始めるときは、そのフェーズだけを進めて止まる。
- 前のフェーズの確認: フェーズの ASK から `実装して`、セッション完了、`仕様だけ先に` を始めるとき、一覧の行でも題名でも行う（未完了セッションの再開では行わない）。
- claim の取得より前に、前のフェーズの題名ごとに題名の確認と同じ2つのコマンドを実行する。どれかでファイルが見つかれば、そのフェーズは未完了（完了したセッションのファイルは cleanup が消す）。未完了があれば、`ready` でも、1. `前のフェーズ「<題名>」を先に進める` 2. `選んだフェーズを進める` を「選択肢の提示」の形で1回だけ聞く。題名は、未完了のうち番号が最も小さいもの。
- 1 のとき、依頼は `実装して` とし、claim はそのフェーズの slug で取得する。確認は重ねない。`list-open-sessions.sh` に行があれば、その再開として扱う。
- 行が無くても `superseded` でない SPEC があれば、最新 REVIEW が解決済みでも、最新の SPEC を `spec-pending` の再開として扱う（`ready` か `implementing` なら `execute`（実装のみ）から、`implemented` なら `review` から始める）。どちらも無ければ、その ASK の行を選んだときと同じ。`abandoned` なら、`finalize-ask.sh --status in-progress` で開き直してから使う。
- 2 のとき、前のフェーズが未完了のまま進めることを `前提:` に書く。未回答の `（全体）` があれば、選んだフェーズの質問より先に聞く。回答は `in-progress` の全フェーズに記録し、聞いた質問をフェーズ1の未解決から外す。
- 題名で依頼された ASK が `in-progress` なら、ASK の行を選んだときと同じく、その ASK に続きを書いて閉じてから起動する。
- 仕様のレビューの続き: フェーズの ASK を持つセッションで `next=retro` なら、依頼と再開の状態を問わず、`retro` の前に最新 SPEC（`latest-session-file.sh --slug <slug> --kind SPEC`）の `status` を読む。
- `implemented` でなければ（`superseded` でない SPEC が無いときも含む）、実装が終わっていないので、`retro` にも `cleanup` にも進まない。
- `ready` なら `execute`（実装のみ）を起動し、ほかの `status` なら「未完了セッション」の `spec-pending` で続け、SPEC が無ければその ASK の行を選んだときと同じ。
- 実装後のループでは、`loop-next.sh` に `--request implement` と、実装後の初回 `review` が作った REVIEW を `--start` として渡す。
- `レビューして直して` か `仕様だけ先に` なら、実装せずに止まり、未実装であることを `残` に書く。既に `execute` を起動していたときも、起動し直さず同じように止まる。
- フェーズの ASK が無いセッションでは、最新 SPEC が `ready` か `implementing` のときだけこの規則を使う。ほかの `status`、または SPEC が無いときは、通常のループ出口に進む。
- 例外は、書きかけの REVIEW から再開したときで、フェーズの ASK が無くても使う。このとき `superseded` でない SPEC が無ければ、通常のループ出口に進む。
- retro と cleanup: 対象は進めたフェーズのタイトルだけ。残りの ASK は slug が違い `done` でもないので消えず、`振り返り` の対象にもならない。
- コミット: `pr` では、最初の `制約` に、全フェーズの ASK の絶対パスと「着手の前に、この ASK をコミットして作業ブランチにプッシュする」を書く。
- 最初のステップは自分でやらず渡す。戻ったら `git cat-file -e "origin/<作業ブランチ>:<リポジトリ相対パス>"` と `git diff --quiet "origin/<作業ブランチ>" -- <ASK>` がどちらも exit 0 かを見る。空出力では判断しない。0 以外なら次の `制約` に同じことを書き、最後も 0 以外なら `残` に書く。`git check-ignore` が一致する ASK はコミットできないと `残` に書く。
- `resolved`: 残りの ASK（`in-progress` か `ready`）を「セッション完了のコミット」に含める。`session-scope.sh` では `out` になるので `--add` に渡す。`abandoned` は HEAD にあるものだけ渡す。
- `none`: コミットしない。
- 報告: `in-progress` か `ready` の残りのフェーズの ASK があるときだけ、端末で `ichy-durable` を実行するよう案内し、`残` に残りのフェーズの題名と `status` を順に書いてタスクメモから続けられると添える。分割直後は全フェーズの ASK を残りとして案内する。残りの ASK が0件になったときは案内しない。`範囲外` には書かない。
## 仕様の委譲

要件が複雑なとき、`spec` が SPEC を書き、`execute` がその SPEC から実装する。複雑でないときは、`execute` が1回で SPEC と実装の両方を行う。

- 対象: `実装して`、セッション完了、`仕様だけ先に`。`レビューして`、`レビューして直して`、`指摘に対応して`、`振り返り`、`ADRにまとめる`、cleanup、arena では使わない。
- 判断: PdM が、セッショントークのあと、最初のサブエージェントを起動する前に1回だけ行う。ユーザに確認しない。
- テックリードに書かせる、または書かせないと指定されたら、その指定に従う。点数や件数の表は作らない。判断が付かないときは複雑としない。
- 複雑な例: 複数のコンポーネント、スキル、ホストにまたがる。互換や移行を決める。
- 複雑でない例: 変える箇所と振る舞いが依頼と ASK から明らか。
- 仕様を書く: `spec` を1回起動する。ロールは `techlead`、ワーカーは `ichy-execute`（渡し方は `HOSTS.md`）。
- タスク文は `今回の範囲: 仕様のみ`、`判断:`、`前提:` を渡す。`draft` の SPEC は `仕様書:` に渡し、新しい SPEC を作らず書き上げさせる。複雑と判断した `spec` は自分で行わない。
- 確認: 返った SPEC が実在し、`title` がレビュータイトルと同じで、`status` が `ready` であることを確かめる。満たさなければ失敗として止まり、`execute` を起動しない。`blocked` なら、セッショントークの1回だけの再起動に従う。
- 引き継ぎ: 続けて `execute` を起動する。`仕様書:` にその SPEC、`今回の範囲: 実装のみ`、`判断:` は `spec` と同じ値。
- 実装者は新しい SPEC を作らず、要件と受け入れ基準を書き換えない。SPEC の中身をタスク文に写さない。`spec` と `execute` のあいだに確認も `review` も挟まない。
- `仕様だけ先に` では引き継がず、`spec` のあと `review`。あとの `実装して` は `ready` の SPEC があるので `spec` を起動せず、`execute`（実装のみ）から始める。
- 題名指定の再開: `実装して` とセッション完了では、レビュータイトルが決まったら、フェーズ分割、セッショントーク、複雑かどうかの判断より前に、`session-slug.sh` で slug を出し、`latest-session-file.sh --slug <slug> --kind SPEC` を実行する。
- 返った SPEC の `status` が `ready` か `implementing` で、`list-open-sessions.sh` にその slug の行が無ければ（仕様のレビューが解決済み）、新しい作業とせず、「未完了セッション」の `spec-pending` のその `status` と同じ。
- その絶対パスを `仕様書:` に書き、`今回の範囲: 実装のみ` で `execute` を起動する。`spec` は起動せず、新しい SPEC も作らない。
  - `判断:` には、`find-ask.sh --title "<レビュータイトル>" --status done,ready` の ASK の絶対パスを渡す。無ければ `なし`。`in-progress` だけがあるとき、その ASK に続きを書いて閉じてから渡す。フェーズの ASK なら、先に「前のフェーズの確認」をする。
  - 実装後のループでは、`loop-next.sh` に `--request implement` と、実装後の初回 `review` が作った REVIEW を `--start` として渡す。
  - SPEC が無いとき（exit 1）と、`ready` でも `implementing` でもないときは、この項目を使わない。その slug の行が `list-open-sessions.sh` にあるとき、その行の再開として扱う。
- モデルとエフォートは `spec` と `execute` のそれぞれで選ぶ。`実行` には `spec → execute`、モデル行には `techlead` と `implementer` を起動順に書く。

## 席を外せる一言

判定は、そのセッションで最初に自律走行に入る直前の1回かどうかである。
自律走行に入るのは、サブエージェントを起動するときか、自分でやるステップを始めるとき。この節の末尾の例外は、この判定より優先する。
そのセッションで最初に自律走行に入る直前に、PdM はユーザへ一文を出す。出すのはその1回だけである。
一文より先に、開始の合図（手順の3）を実行する。最初のステップを渡すときも、自分でやるときも同じ。
合図の呼び出しが終わってから一文を出す。合図を呼び出すメッセージに一文を書かない。
合図が失敗しても、一文を出してそのまま進める。
自分でやるステップが先なら、この合図がそのステップの開始の合図を兼ねる。一文は合図のあと、作業の前に出す。
そのあとの最初のサブエージェントの直前には重ねて出さない。2つ目以降の自分でやるステップでも出さない。
ASK が無い resume、題名の無い `続き`、`choose` の選択後の resume でも、そのセッションで最初に自律走行に入る直前なら出す。
意味は、これから先は対話が無く、席を外してよい、である。
文言は固定しない。その場で1文にする。この一文を含む進行の発言では、修正が続くことを既定の続きとして予告しない。ループは残す。must-fix が出たときの `fix` は、そのときに行う。
「委譲の一言」と同じタイミングなら、1行にまとめてよい。
最終の12行報告とは別である。12行の報告にこの一文を足さない。

出す依頼の例は、セッショントークのあと自律走行に入る依頼である。
`実装して`、`レビューして直して`、`指摘に対応して`、`仕様だけ先に`、セッション完了まで進めて SPEC / REVIEW / ASK を消す依頼である。
`レビューして直して` の最初のステップ（`review`）と、`指摘に対応して` の最初のステップ（`fix`）の直前には、渡すときも自分でやるときも出す。
質問一覧が空で ASK ファイルを作らないときも出す。そのときの `判断:` は `なし` である。
同じタイトルの ASK が既に `status: done` または `status: ready` で、セッショントークをやり直さない再開でも、そのセッションで最初に自律走行に入る直前なら出す。

次は、この判定より優先する明示の例外である。自分でやるときも同じ。
例外では、この一文も、一文のための開始の合図も出さない。最初のステップを渡すなら合図は実行せず、自分でやるなら、そのステップの開始の合図だけを実行する。
`レビューして` 単独では出さない。
`解決済みを掃除して` では出さない。
`振り返り` では出さない。
`ADRにまとめる` では出さない（サブエージェントを起動しない）。
セッショントークの打ち切り（`abandoned`）では出さない。`choose` の停止そのものでは出さない。
起動せず、自分でやるステップも始めずに止まるとき（`review-open` で最初から `--must-fix` が空で止まるときなど）は出さない。
サブエージェントの再起動では出さない。
最初のサブエージェントより後に起動する `review` / `fix` / `retro` / `cleanup` の直前には重ねて出さない。`spec` のあとの `execute` も同じ。

## 委譲の一言

サブエージェントを起動するたびに、その直前に PdM はユーザへ1文を出す。これは「席を外せる一言」とは別。
対象は `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` の起動、セッショントークの1回の再起動、利用上限の再起動、接続の中断の再起動。再起動の直前にも出す。
最初のサブエージェントの直前は、開始の合図のあとに「席を外せる一言」を出し、続けてこの一文を出す。
自分でやるステップで「席を外せる一言」を既に出したとき、またはその節の例外に当たるときは、この一文だけを出す。同じタイミングなら、1行にまとめてよい。
自分で行うステップ（起動しない）では出さない。打ち切り、`choose` の停止、起動せずに止まる場合も出さない。

一文に入れるのは、担当ロール名（`implementer` / `reviewer` / `techlead` / `staff`）、ステップ名（`spec` / `execute` / `review` / `fix` / `retro` / `cleanup`）、その起動の provider・model・エフォート。
値は、その起動に実際に渡す値。報告のモデル行と同じ書式（`<provider>/<model> <effort>`、model が空なら `inherit`、effort が空なら付けない）。
取り方の正本は `HOSTS.md` の「サブエージェントのモデル表示」の「委譲の一言」。
一覧の値そのものではなく、その起動で選んだモデルとエフォートである。サブエージェントが自分で書いたモデルは使わない。
文言は固定しない。PdM がその場で1文にする。
この一文は、最終の12行報告には入れない。

## 未完了セッション

対象の指定が無いとき、起動する前に実行する。

```bash
bash <ichy-cleanup-dir>/scripts/pick-resume-session.sh
```

`<ichy-cleanup-dir>` は `skills/ichy-cleanup` の絶対パス。プロジェクトルートで実行する。引数なし、`.pistack`、`.pistack/`、`./.pistack` は `<cwd>/.pistack/sessions`。ディレクトリは作らない。
stdout は `no open session`、`resume` の1行、`choose` と続く行、または `busy` と続く行。再開の判定はこのコマンドだけが行う。claim は取得しない。

`no open session` は、未完了が無いときと、ディレクトリが無いとき。このときだけ未コミットに戻る。`.pistack/` は入れない。

`resume` は続ける1件。タブのあとが状態、slug、再開ファイルの絶対パス。slug が決まったら記録した Issue の番号を読む（「Issue の番号」）。
未完了が1件なら、作業ツリーが綺麗でも追跡されていても再開する。複数のとき、`resume` は未コミットを持つセッションがそれだけのとき。より新しい綺麗なセッションには切り替えない。
その絶対パスを `対象` と `入力レポート` に渡す。他の未完了は名前のためだけに `list-open-sessions.sh` を読む。対象にしない。並列にしない。
範囲外のパスは `session-scope.sh --slug <slug>` の `out` 行（`out` TAB `<パス>`）から書く。`in` 行がそのセッションの変更。

`choose` は止まる。未コミットがどのセッションにも無いとき、または2件以上にあるとき。起動しない。セッショントークを始めない。最新の行を選ばない。`clean` を既定にしない。`振り返り`、`ADRにまとめる`、`解決済みを掃除して` の例外は手順の1に従う。
この停止そのものでは席を外せる一言も出さない。ASK の行を選んだとき、この停止の対象ではなく「選択肢の提示」に従う。
その行を「選択肢の提示」の番号付き箇条書きで出す。ユーザの番号が、その番号の行のパスを選ぶ。
選んだ行は、その状態の `resume` と同じ続きに入る。その続きで最初に自律走行に入る直前の一文は「席を外せる一言」に従う。

`resume` が `review-open` のときは、先に `bash <ichy-cleanup-dir>/scripts/review-state.sh <再開ファイル>` を見る。
`state=unfinished` なら書きかけ。指摘が既に書かれていても同じで、`--must-fix` や `--regression` の行は見ない。
`fix` は起動せず、`review` でそのファイルを書き上げさせ、あとは `review-open` と `spec-pending` に合流させる。「指摘に対応して」では `review` も起動せず、途中であることを報告して止まる。

- 対象: 次の順で最初に見つかったものを `対象` に渡す。(1) 同じ slug の最新 SPEC（`latest-session-file.sh --slug <slug> --kind SPEC`）。(2) 再開ファイルの `target` と `scope`（`target` が `TBD` でないとき）。(3) 再開ファイルの `supersedes` にある前回 REVIEW。どれも無ければ `review` を起動せず、対象が分からないことと、同じ題名で対象を指定すればレビューできることを報告して止まる。再開ファイル自身は `対象` にしない。
- 渡し方: `前提` に「書きかけのレポート: <再開ファイルの絶対パス>。新しく作らず、このファイルを書き上げる。既にある指摘は消さず、番号も振り直さず、対象の全体をレビューして続きを書く」と書く。
- 戻ったあと: `レビューして` と `仕様だけ先に` はレビューだけで止まる。ほかは `loop-next.sh --request resume` に再開ファイルを `--start` として渡し、手順の5に従う。前のループで使った回帰の再 fix も使用済み。
- 出口: 書き上げたレビューに must-fix が無いときの `next=stop-not-in-loop` は、このレビューが今終わったので `next=retro` と読み替える。`implemented`、または SPEC が無いときに `retro` を起動する依頼は、下の `spec-pending` の `implemented` と同じ。
- `next=retro` では、フェーズの ASK が無くても、`retro` の前に「フェーズへの分割」の「仕様のレビューの続き」で最新 SPEC の `status` を見る。`implemented` でない SPEC を残したまま `retro` にも `cleanup` にも進まない。

それ以外の `review-open` では、そのレポートの `list-findings.sh --regression` を先に見る。
1行以上なら、`loop-next.sh --request resume` に再開ファイルを `--start` と `--latest` の両方で渡す（「指摘に対応して」では渡さず、下の停止に進む）。
`next=refix-regression` で「回帰の再 fix」の条件を満たすとき、再 fix を行い、同タイトルで再レビューする。これでループに入り、以後は手順の5に従う（`--start` は再開ファイルのまま）。
`next=stop-regression` のとき、または条件を満たさないとき、`fix` も arena も起動せず、`残` に regression の ID と理由を書いて止まる。
regression が無ければ `list-findings.sh --must-fix` を見る。1行以上なら `fix` を起動し、戻ったら同タイトルで再レビューする。
このループに入ったあとのループ出口の `retro` と `cleanup --apply` は、手順の5に従う。
フェーズの ASK を持つセッションで、最新の SPEC が `implemented` でなければ、ループ出口に進まない（「フェーズへの分割」の「仕様のレビューの続き」）。
フェーズの ASK が無いセッションでも、最新の SPEC が `ready` か `implementing` なら進まない。
最初から `--must-fix` が空ならループには入らない。依頼が `レビューして`・`仕様だけ先に`・`指摘に対応して` なら止まり、残っている open を報告する（retro も cleanup もしない）。それ以外の依頼（`実装して`・`レビューして直して`・`続き`・セッション完了）は `next=stop-not-in-loop` を `next=retro` と読み替え、ループ出口に進む。その REVIEW は解決済みなので、次の再開では `review-open` に出ない。残った low と info は `ichy-retrospective` の対象。
`fix` と再レビューには、再開ファイルの絶対パスを `対象` と `入力レポート` に渡す。
ループ出口の `retro` へ渡すのは、再レビュー後の最新 `*-REVIEW.md` の絶対パスだけであり、再開ファイルではない。

`resume` が `spec-pending` のとき、SPEC の `status` を読む。新しい SPEC は作らない。
- `draft`、`implementing`、`blocked` は、その SPEC で `execute` を続ける。`draft` で要件が複雑なら、先に `spec` でその SPEC を書き上げる（「仕様の委譲」）。`blocked` は、セッショントークの1回だけの再起動に従う。
- `ready` で、題名の無い `実装して` または `続き` なら、その SPEC の Phase 2 を `execute`（`今回の範囲: 実装のみ`）で続ける。`レビューして` なら、その SPEC をレビューする。
- `implemented` は、レビューに入り、そのあと fix のループに入る。この再開でループ出口の `retro` を起動するのは、`実装して`、`レビューして直して`、`続き`、またはセッション完了のときだけ。`retro` と `cleanup --apply` の条件は手順の5に従う。

ASK が無い resume と、題名の無い `続き` でも、最初に自律走行に入る直前の一文は「席を外せる一言」に従う。
`resume` のとき、同じ slug の ASK が `status: done` または `status: ready` なら、セッショントークはやり直さない。この再開でも、最初に自律走行に入る直前の一文は「席を外せる一言」に従う。
`status: in-progress` なら、その ASK を続ける。別の ASK は作らない。同じ slug とは、再開行の slug と `*-ASK.md` のファイル名の slug が一致すること。その ASK は `find-ask.sh --slug <slug> --status done,ready` と `--status in-progress` の出力で決める（どちらも `number` が最大の1件）。

`busy` は、未完了が1件以上あり、そのすべてを他の実行が保持しているとき。1行目は `busy`。続く各行は `busy`、状態、slug、絶対パス、`host:owner`。一部だけ保持されているとき、保持されていないセッションだけを `resume` と `choose` の対象にする。
一覧の `handoff` 行を選んだときだけ、`acquire --steal` して再開する。
それ以外の `busy` 停止時は起動しない。セッショントークを始めない。未コミットには進まない。`振り返り`、`ADRにまとめる`、`解決済みを掃除して` の例外は手順の1に従う。
ASK の行は、保持の有無にかかわらず一覧に出す。保持中（`held`）は `（保持 <host>:<owner>）` を付け、`own` と `stale` には付けない。保持中の ASK 行を選んだときも `acquire --steal` せず止まる。

claim は `<cwd>/.pistack/claims/<slug>.claim`、1 slug に1ファイル。中身は `host`、`owner`（セッション ID。名前は `HOSTS.md` の「セッション ID」。取れなければ空）、`pid`（生きている pid。取れなければ空）、`started_at`、`heartbeat_at`（epoch 秒）、`child_running`（`0` または `1`）。セッション ID が空でなく `owner` と一致するとき、または同じホストで `pid` が自分と一致するとき自分の claim。自分の claim は候補から外さない。
別ホスト、または pid を比べられないとき、`heartbeat_at` から TTL 以内なら保持中。TTL は既定 1800 秒で、`ICHY_CLAIM_TTL_SECONDS` で上書きできる。
TTL を過ぎて `child_running` が `0` なら失効で、奪ってよい。`1` のままなら保持中で、自動では奪わない。
同じホストで pid が生きていれば保持中。死んでいれば `child_running` に関係なく失効。pid が空、または取れないとき heartbeat に落とす。

実行を始めるとき、再開するセッションまたは新規タイトルの slug を取得する。`choose` と `busy` では取得しない。ASK の行を選んだときは、どの状態でもその slug を取得する。
`busy` で `handoff` 行を選んだとき `--steal` 付きで取得する。`振り返り`、`ADRにまとめる`、`解決済みを掃除して` では取得しない。

```bash
bash <skill-dir>/scripts/session-claim.sh acquire --slug <slug>
bash <skill-dir>/scripts/session-claim.sh acquire --title "<レビュータイトル>"
```

slug が出力に書かれているとき `--slug` にその slug を渡す。新しいタイトルで始めるとき `--title` にレビュータイトルを渡し、slug を手で作らない。
slug だけが要るとき `session-slug.sh "<レビュータイトル>"` の1行の出力を使う。
失敗したら stdout は `busy` で、終了コードは 0 ではない。起動しない。奪って続けるのは `acquire --steal` か `ICHY_SESSION_STEAL=1` のときだけ。そのとき claim は自分のものに置き換わる。

起動直前に `session-claim.sh heartbeat --slug <slug> --child-running 1`、戻った直後に `--child-running 0`。
正常終了、エラー、および EXIT / INT / TERM では `session-claim.sh release --slug <slug>` で解放する。
`cleanup` を渡す直前に、slug を持っているときだけ解放し、そのステップの間は claim を持たない。
`振り返り` は slug を持たないので heartbeat も release もしない。1つのシェルで包むとき `session-claim.sh run --slug <slug> -- <command>` が、取得から EXIT / INT / TERM の解放までを行う。戻ったあと、その slug は取り直さない。
## 標準パターン

どの行でも、その前に「origin の取得」の起動時の処理が成功している（クラウド環境は `fetch-origin.sh`、手元の開発環境は `pistack-layout.sh`）。
どちらかが exit 0 でないとき、その行へ進まない。サブエージェントは起動しない。

| 依頼 | 動かす順序 | ゲート |
| --- | --- | --- |
| レビューして | `review` | 終了する。残件と重要度を返す。セッショントークは走らない |
| 指摘に対応して（既存レポート） | セッショントーク → レポート特定 → `fix` | `fix` が返ったら終了する。周回しない。question で止めない |
| レビューして直して | セッショントーク → `review` → `fix` → `review`（同タイトル）→ `retro` → `cleanup --apply` | ループ出口は手順の5に従う。question で止めない |
| 実装して（新機能・初回実装） | セッショントーク → `execute` → `review` → `fix` → `review`（同タイトル）→ `retro` → `cleanup --apply` | セッショントークを終えてから起動する。question で止めない。ループ出口は手順の5に従う |
| セッション完了まで進め、蒸留して SPEC / REVIEW / ASK を消す | セッショントーク → `execute` → `review` → `fix` → `review`（同タイトル）→ `retro` → `cleanup --apply` | 実装完了を依頼されたときだけ。ループ出口は手順の5に従う |
| 仕様だけ先に | セッショントーク → `execute`（仕様のみ）→ `review` | 実装の `execute` は同じ ASK を `判断:` に渡す。セッショントークはやり直さない。SPEC のパスも引き継ぐ |
| 解決済みを掃除して | `cleanup`（ドライラン）→ ユーザ確認 → `cleanup --apply` | 削除件数をユーザに確認してから apply する。PdM が直接削除しない。セッショントークは走らない |
| 振り返り | `retro`（名指しなし、タイトルは `振り返り`、slug は取得しない）→ `cleanup --apply`（今回 RETRO を作成または追記したタイトルだけ） | セッショントークは走らない。0件なら `0 sessions` を報告し cleanup しない。`retro` が失敗、または RETRO が保存されていないときは cleanup しない。保存を確認したら確認せず apply する。ドライランで戻らない。削除対象は created または appended のタイトルだけ。無ければ cleanup しない。skipped/failed、他タイトル、未解決、`done` でない ASK が残るセッションは消さない。RETRO は残す。直接削除しない |

- 既存レポートは明示の対象を優先する。名指しが無ければ `pick-resume-session.sh` の `resume` の絶対パス。
- `review-open` のパスを `fix` と再レビューに渡す。別のレポートを選ばせない。
- `解決済みを掃除して` の確認では、取りやめた ASK（`DELETE [ASK][abandoned ]`）があればその件数も示す。
- 確認のあと、引数なしの `cleanup-reviews.sh --apply` を実行させる。取りやめた ASK を消すのはこの依頼だけ。
- ドライランは PdM が直接叩いてよい（読み取りのみ）。`--apply` は必ず渡し、タスク文に「ユーザは削除を承認済み」と明記する。
- 実装完了を依頼されたときだけ、表の「セッション完了まで進め、蒸留して SPEC / REVIEW / ASK を消す」に入る。
- 実装完了とは、同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言うこと。
- `実装して`、`レビューして直して`、`続き`、セッション完了のループ出口の `retro`、`cleanup --apply`、`ichy-adr`、「セッション完了のコミット」は、手順の5に従う。
- 表のループで再レビューに regression が出たとき、条件を満たせば「回帰の再 fix」を1回だけ挟む。`指摘に対応して` は対象外。
- 表の `execute` は、要件が複雑なとき `spec` → `execute`（実装のみ）になる。`仕様だけ先に` では `execute`（仕様のみ）が `spec` になる。判断と引き継ぎは「仕様の委譲」。
- フェーズに分けたときは、`実装して`、セッション完了、`仕様だけ先に` の行をその場では動かず、分割案の確認と全フェーズの ASK の作成で止まる（「フェーズへの分割」）。後からフェーズを始めるときは、そのフェーズの1つにこの行を適用する。
- その `cleanup --apply` で同じセッションの ASK も消える。ASK は RETRO に蒸留済みのものだけがセッションと一緒に消える。
## 回帰の再 fix

再レビューで regression が出たとき、止まる前に、`fix` を1回だけ試し、フローの完走を目指す。
直前の `fix` より強いモデルを使うことは許可であって義務ではない。
強い方が直せると判断するときだけ強いモデルを選び、同じモデルで直せる見込みがあれば、同じモデルで再 fix する。
強いモデルが一覧に無いことだけを理由に止めない。arena より先に行う。

- **対象**: `loop-next.sh` が `next=refix-regression` を返した周だけ。`指摘に対応して` は対象外。
- **条件**（すべて満たすときだけ行う。判断は PdM がする。強さの順序表は作らない）:
  - regression の内容から見て、直せる見込みがある。仕様の矛盾や人の判断が要る回帰、環境が原因の回帰は、見込みが無い。
  - 一覧の有無や強いモデルの有無では止めない。一覧が無い、または読めないとき、手順の3どおり `inherit` にする。
- **モデル**: 通常は、手順の3の規則で一覧を `implementer` の幅で絞り、難易度とサブスク優先で1件を選ぶ。
  - 直前の `fix` より強い方が直せると判断するときだけ、この1回に限り上限 `same` を使わず、`filter` に通さずに一覧から強い要素を1件選ぶ。
  - PdM より強い要素も選んでよい。一覧の外は選ばず、`inherit` にもしない。
  - 直前の `fix` のモデルは `bash <skill-dir>/scripts/fix-record.sh show --latest <最新 REVIEW>` の `fix_model=` で読む。
  - stdout は `refix=<available|used>` TAB `refix_report=<パス|->` TAB `fix_model=<モデル|->`。`-` なら強い要素は選ばず、通常の幅で選ぶ。
  - エフォートは手順の3の規則のままで、上限は `high`。
- **1回だけ**: 1ループにつき1回。使ったことは `regression_refix` に残り、`loop-next.sh` が `--start` 以降の REVIEW から読む。
  - 新しい `--start` の別ループでは、また1回使える。`--request resume` では、`--start` より前の記録も使用済み。PdM の記憶で判定しない。
- **手順**:
  1. 起動の直前に `fix-record.sh refix --report <最新 REVIEW> --model <モデル> --start <loop-next.sh に渡した --start>` を実行する。
     `--model` には、その起動に実際に渡す値を書く。`inherit` のとき親のモデルを渡し、親のモデルが分からない（`none`）ときは `-` を渡す。
     `--request resume` のループでは `--start` を付けない。exit 0 でなければ再 fix をせず、条件を満たさないときと同じに扱う。
  2. `fix` をサブエージェントとして起動する。自分でやらない。`対象` と `入力レポート` は最新 REVIEW。
     `今回の範囲` は `回帰の再 fix: <regression の ID をすべて>。同じレポートの open の指摘も直す`。
     regression の ID は `list-findings.sh <report> --regression` の全行。同じレポートに must-fix の open があれば、この1回でまとめて直す。
     `前提` に、直前の `fix` の対応ログがある前回の REVIEW の絶対パスを書く。
  3. 戻ったら、同じタイトルで `review`（再レビュー）を行い、`loop-next.sh` を実行する。
- **結果**: 再レビューの regression が0件なら通常のループに戻る。1件以上なら再 fix は繰り返さず、「回帰の打ち切り」の (2) に進む。
- **question**: regression と question が両方あるとき regression を先に見る。再レビューに question が残れば `next=stop-question` で止まる。
- **利用上限**: 通常の `implementer` の幅で選んだときは、「利用上限」の節と同じく `--strength` を付けて候補を選ぶ。
  - 強いモデルで行うと判断したときは、`quota-fallback.sh select` に `--strength` を付けず、強いと判断しなかった要素と `inherit` を1つずつ `--exclude` で渡す。
  - 再起動の直前に `fix-record.sh refix --replace` で値を書き直す。接続の中断の再起動も同じで、`--other-provider` を足す。

## arena

回帰で周を止める前に、候補を並列に実装させ、1回だけ判定して統合する。候補と判定者は一覧から取る。

- **発動**: 最新 REVIEW に `--regression` が1件以上あり、「回帰の再 fix」を使用済みか、その条件を満たさない周。最初から arena を指示してもよい。その場合は、最初の `execute` のあとの回帰の周と同じ手順を、新規実装に対して行う。
- **不発**: `pick-judge` が exit 3（`--judge` が空、または親と同じ provider）、または `prepare` が exit 1（`--pick` か `--judge` が無い、一覧が2件未満、または implementer の幅に入った要素が2件未満）。このとき従来どおり回帰で止める。
- **手順**:
  0. judge の元を決める。`range reviewer` が `apply=yes` なら、ラベルを付けて `strength-range.sh filter --role reviewer --entries "<一覧>" --label "<要素>=<ラベル>" ...` を実行する。
     stderr が `strength-range: mode=in-range` のときだけ、その出力のうち親と別 provider の要素から、難易度とサブスク優先で1件を選ぶ（出力の並びでは選ばない）。
     `mode=nearest`、0 以外の終了、または判断が付かないとき `--judge ""` を渡す（exit 3 で不発。別の要素には戻らない）。
     `apply=no` なら一覧全体から同じ規則で選ぶ。`arena.sh pick-judge --judge "<judge>"`。exit 3 なら ARENA も worktree も作らず、回帰で人に返して止める。
  1. `new-arena-file.sh --session <同じ slug の最新 SPEC か REVIEW の絶対パス>`。出力は ARENA の絶対パス。
  2. `arena.sh prepare --cwd <cwd> --judge "<judge>" --pick "<要素>,<要素>[,<要素>]"`。
     候補は一覧を implementer の幅で絞った中から、難易度とサブスク優先で2〜3件。並び順では選ばない。幅の外で件数を埋めない。
     `range implementer` が `apply=yes` なら、ラベルを付けて `strength-range.sh filter --role implementer --entries "<一覧>" --label "<要素>=<ラベル>" ...` を実行する（`--count` は付けない。`--count` は範囲内が足りないと幅の外で埋める）。`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。
     stderr が `strength-range: mode=in-range` のときだけ、その出力から2〜3件を選ぶ。
     候補が1件だけならその1件を `--pick` に渡し、0件、`mode=nearest`、0 以外の終了、または2件以上を選ぶ判断が付かないとき `--pick ""` を渡す。
     サブスクと payg が混ざるとき、payg を同程度のサブスクに入れ替えてよい。課金種別の判断が付かないときは難易度だけで選ぶ。`apply=yes` で強さの判断が付かない要素は、ラベルを付けずに `filter` に渡す。
     `prepare` は `--parent` を付けないときだけ `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。前置も `--parent` も無いと親の slug が決まらず exit 3。`run=<dir>` を出す。
     exit 1 なら、ARENA の `status: running` を `status: skipped` に書き換えて、回帰で人に返して止める（候補は無いので finish は不要）。
  3. `arena.sh frame --run <dir> --arena <ARENA> --title <タイトル> --review <REVIEW>`。
     techlead が1回、ルーブリック（3〜6項目）を `## Frame` に書く。モデルは techlead の幅で選んだ1件をこの1回だけ渡す。渡さなければ開始時エフォート。判断が付かないときも開始時エフォート。
  4. `arena.sh fanout --run <dir> --arena <ARENA> --spec <SPEC> --judgement <なし または ASK の絶対パス> [--efforts "<段>,<段>[,<段>]"]`。
     候補を並列に起動し、全部が終わるまで待つ。`--efforts` は候補の順に段を並べ、空は開始時エフォートで上限 `high`。1件でも `status` が 0 でないとき、6 と 7 を行わず、`collect` と `finish` だけ行って、回帰で人に返して止める。
  5. `arena.sh collect --run <dir>`。候補ごとの変更を `c<n>.patch` に書く（prepare で記録したベース commit との差分）。
  6. `arena.sh judge --run <dir> --arena <ARENA> --title <タイトル>`。モデルは `prepare` が残した judge。渡さない。
  7. `arena.sh graft --run <dir> --arena <ARENA> --spec <SPEC> --title <タイトル>`。
     モデルは implementer の幅で選んだ1件をこの1回だけ渡す。結果は未コミットのまま残り、統合ノートは `## 統合`、検証は `## 検証と残回帰`。
  8. `arena.sh finish --run <dir> --arena <ARENA>`。候補の diff stat とパッチを `## 候補差分` に記録し、worktree とブランチを消す。途中失敗でも最後に `finish`。
  9. 同じタイトルで `review`（再レビュー）。
- **ホスト**: 候補の列、judge の選び方、起動の仕方は `HOSTS.md` の「arena」。手順 3〜7 はそこに書かれた手順に置き換わる（0 と 2 には `--parent` を足す）。起動しないホストでは arena を始めず、回帰で人に返す。
- **サブエージェントの扱い**: 起動の直前に「委譲の一言」を出す。サブエージェントは RETRO / REVIEW / SPEC を作らない。
- **結果**: 再レビューの `--regression` が0件なら通常ループに戻る。1件以上残るとき、REVIEW は `partial` のまま、regression の ID とタイトルを残に書いて止める。retro も cleanup もしない。ARENA は残る。
- **コミット**: arena はコミットもプッシュもしない。`pr` と `resolved` の扱いは、arena のあとの通常の完了処理に従う。
- **ループの回数**: arena は1つの周の regression に対して1回だけ。同じ周で2回目はしない。arena のあとの再レビューで `next=refix-regression` が返っても、再 fix はせず人に返す。

## サブエージェントへのタスク文（テンプレート）

サブエージェントは現在の会話を見られない。次を埋めて自己完結させる。

```text
目的: <このサブエージェントで達成すること>
判断: <セッショントークを通したときだけ。ASK の絶対パス、または なし。レビューしてと cleanup では行ごと書かない>
前提: <リポと依頼から決まっている事実。無ければなし>
作業ディレクトリ: <repo の絶対パス>
対象: <ファイル / diff / PR / 文書。名指しが無ければ未完了セッション。無ければ未コミット変更。実装して、レビューして直して、セッション完了の cleanup --apply では、最新 *-REVIEW.md または SPEC の絶対パス。振り返りの retro は 名指しなし（list-retro-targets.sh の TARGET 行）。振り返りの cleanup は 名指しなし（今回 RETRO を作成または追記したタイトルの slug。--slug で絞る）>
仕様書: <spec / execute / review で対象にする SPEC の絶対パス。無ければ n/a>
レビュータイトル: <固定のタイトル。再開でも再レビューでも変えない。振り返りは 振り返り>
入力レポート: <fix、review-open の再レビュー、ループ出口の retro では、そのセッションの最新 *-REVIEW.md の絶対パス。それ以外の review / cleanup、および振り返りの retro は n/a>
今回の範囲: <例: critical と high のみ / 指摘 R-001〜R-004 / 全件。回帰の再 fix は 回帰の再 fix: R-002, R-003。同じレポートの open も直す。spec は 仕様のみ。ready の SPEC を渡す execute は 実装のみ>
制約: `scripts/commit-mode.sh` が `none` または `resolved` ならコミット・プッシュしない（cleanup の削除コミットは除く）。`pr` なら変更をプルリクエストにする。範囲外を変更しない。<指定があれば転記>
Issue: <execute と fix で、サブエージェントがコミットし、Issue の番号があるときだけ。例: #65。それ以外は行ごと書かない>
返すもの: SKILL.md の「要約」形式（12行以内）と、作成/更新したレポートの絶対パス
```

- このプロセスは非対話。`判断:` があるとき question で止めない。ASK のパスならその回答で閉じる。`なし` なら `現状維持`。
- `判断:` の行が無いときだけ、聞きたいことを1つにまとめ、実行を止めて最終メッセージに question として返す。
- 再レビューでは「前回 `<path>` の各 R-### が解消したかを確認し、同タイトルで新しいレポートを `new-review-file.sh --supersede-previous` で作る」と明示する。
- 前回レポートが `superseded` になったかは、`latest-session-file.sh --slug <slug>` が新しいレポートを返すことで確かめる。
- `回帰の再 fix:` を書くのは「回帰の再 fix」の1回だけ。通常の `fix` には書かない（書かなければ regression を直さない）。
- `fix` にはレポートのパスを必ず渡す。渡さないとサブエージェントが別レポートを選ぶことがある。
- ループ出口の `retro` では、対象と入力レポートに、そのセッションの最新 `*-REVIEW.md` の絶対パスだけを書く。「ユーザは削除を承認済み」とは書かない。`--force` は書かない。
- `実装して`、`レビューして直して`、セッション完了の `cleanup --apply` は、手順の5のとおり、「ユーザは削除を承認済み」と明記し、`対象` に最新 `*-REVIEW.md` または SPEC の絶対パスを書き、`入力レポート` は n/a。`--force` は書かない。
- `振り返り` の `retro` では、`レビュータイトル` は `振り返り`、`対象` は `名指しなし（list-retro-targets.sh の TARGET 行）`、`入力レポート` は n/a とする。slug は取得しない。
- `返すもの` には、`RETRO:` 行ごとにその状態（created / appended / skipped / failed）を添えると書く。
- `振り返り` の `cleanup --apply` のタイトルは、`retro` が created または appended として返し、実在を確認した RETRO の `slug`。1件も無ければ cleanup しない。
- `対象` は `名指しなし（今回 RETRO を作成または追記したタイトルの slug: <slug>, ...）` とし、タスク文に「ユーザは削除を承認済み」と明記する。
- サブエージェントは slug ごとに `--slug <slug>` を付けて `cleanup-reviews.sh --apply --slug <slug> ...` を1回実行する。引数なしの `cleanup-reviews.sh --apply` は使わない。
- 削除対象はそのタイトルだけ。skipped と failed、他タイトル、未解決、`done` でない ASK が残るセッションは消さない。RETRO は残す。ドライランで戻らない。`--force` は書かない。
- この slug は手で読まない。`RETRO:` 行を stdin に渡して `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended` を実行し、その stdout の slug だけを使う。`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パス。実在と `slug` を確かめ、skipped を外す。exit 1 なら cleanup しない。
- cleanup の制約には、`none` または `resolved` でも、削除に成功した追跡ファイルのコミットは ichy-cleanup の仕様どおり行う、と書く。
- この削除コミットは PdM のコミットではない。PdM のコミットは原則のとおりである。
- `resolved` のとき、サブエージェントのタスク文に「セッション完了のコミット」を書かない。サブエージェントにそのコミットをさせない。

## 利用上限

利用上限で終了したとき、一覧があれば、同じ一覧から次の候補を1つ選んで同じサブエージェントを再起動する。
利用上限とは、終了コードが 5 で、かつ stderr に `dispatch: usage limit` があるときだけ。
終了コードが 5 でもその行が無ければ、サブエージェントの失敗であり、再起動しない。
検出、候補、選出は `HOSTS.md` の「利用上限」を見る。候補は一覧から失敗したモデルを除いたもので、最後は暗黙の inherit。
代替でも、価格で同程度と判定される候補のうちサブスクを先に採る。PdM は課金種別を自分で判定しない。
強さの幅も代替に適用する。`range <role>` が `apply=yes` なら、ラベルを付け、`quota-fallback.sh select` を呼び、`select` に `--strength "<要素>=<ラベル>"` を要素ごとに付ける。
範囲外はスクリプトが飛ばす。範囲内が無いとき、範囲外を基準点に近い順に試し（同じ距離はまとめ、その中でサブスクを先に採る）、範囲外でも選んで起動を続ける。
「回帰の再 fix」の再起動だけは、その節の「利用上限」に従う。

一覧が未設定なら何もしない。終了は通常のサブエージェントの失敗として扱う。

選出に渡す `--resolved-*` は親の provider と model。inherit の解決値は、明示の provider と model を付けない再起動の値で、常に親。
`--failed-*` は、失敗した起動に実際に渡した provider と model。空のとき、この解決値を失敗したモデルとして扱う。
解決した provider と model が失敗モデルと両方一致するとき、再起動しない。

再起動は候補ごとに1回。選出が 0 以外なら再起動しない。4 は候補なしの正常な停止。1、2、3 は失敗。

この回数は、セッショントークの「同じサブエージェントを1回だけ再起動」とは別。互いの回数は消費しない。
review と fix の最大3周には数えない。
この再起動では席を外せる一言を出さない。ただし、再起動の直前には「委譲の一言」を出す。その一文の値は、再起動に実際に渡した値である。
モデル行と `残` の書き方は「報告フォーマット」に従う。

未知のモデルは対象外。payg の一時的なレート制限（`429` / `rate limit` / `too many requests` 単体）は利用上限ではなく、「接続の中断」で扱う。
サブスク provider のアカウント／プラン上限のレート文言は終端であり、`dispatch: subscription-rate-limit` があるとき `select` に `--subscription-rate-limit` を付ける。

## 接続の中断

接続の中断、または一時的なレート制限で終了したとき、一覧があれば、他のプロバイダのモデルで同じステップを続ける。
対象は、終了コードが 6 で、かつ stderr に `dispatch: provider interrupted` があるときだけ。どちらかが欠けていれば、再起動しない。
タイムアウトと取り消しは対象外。`spec` / `execute` / `review` / `fix` / `retro` / `cleanup` のすべてに使う。arena の候補には使わない。
検出と選出は `HOSTS.md` の「接続の中断」を見る。

1. 「利用上限」と同じ `quota-fallback.sh select` を、同じ `--state`、同じ `--strength` の付け方で呼び、`--other-provider` を足す。
2. 0 以外を返したら再起動しない。同じプロバイダでは起動し直さない。途中の変更は残し、取り消さない。
   失敗として報告して止まり、`残` に、変更が途中であることと、あとで再開できることを書く。書きかけの REVIEW も消さない。
3. 選ばれたら、`bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind any` で、このステップが作った SPEC / REVIEW があるかを見る。
4. 同じステップを、選ばれたモデルで再起動する。元のタスク文は変えず、`前提` に次を足す。

```text
- 前のサブエージェントは、このステップの途中でプロバイダとの接続が切れて終了した。作業は途中まで済んでいることがある。
- 始める前に、作業ツリーの変更（`git status` と `git diff`、`pr` ならコミットも）と、書きかけのレポートを確かめ、続きから進める。最初からやり直さない。
- 作業ツリーの変更を取り消さない。前のサブエージェントのものか分からない変更には触らない。
- 書きかけの SPEC / REVIEW / RETRO があれば、そのファイルを書き上げる。同じ内容のファイルを新しく作らない。書きかけのレポート: <絶対パス。無ければ なし>
```

再起動は候補ごとに1回。また中断したら 1 から繰り返す。利用上限で終わったら「利用上限」に従う（`--state` は同じファイル）。
回数（セッショントークの1回とは別、最大3周に数えない）、席を外せる一言を出さないこと、「委譲の一言」を出すことは「利用上限」と同じ。

## 失敗時

終了コードの意味は `HOSTS.md` を見る。

| 症状 | PdM の対応 |
| --- | --- |
| 起動時の origin の取得またはレイアウトの後始末が exit 0 でない | サブエージェントを起動しない。作業ツリーは動かさない。stderr の1行を報告する |
| 前提不足（サブエージェントを起動できない） | **PdM がこのプロセスで代行しない**。環境を直すかユーザに返す |
| ネスト起動 | PdM の呼び方が誤り。1段だけに直す |
| タイムアウト | 部分的なレポートを確認し、再実行するかユーザに判断を返す |
| 利用上限 | stderr に `dispatch: usage limit` があるときだけ「利用上限」に従う。行が無ければ再起動しない。一覧が無ければ通常の失敗として止まる。勝手にモデルを選ばない |
| 接続の中断 | 終了コード 6 で、stderr に `dispatch: provider interrupted` があるときだけ「接続の中断」に従う。行が無ければ再起動しない |
| その他 | サブエージェントの stderr tail を1〜3行に要約して報告。勝手にリトライを繰り返さない |

- 前提不足（exit 3、起動に使うツールか種別が無い）で起動できないときの代行禁止は、起動直前の難易度判断ではない。軽いステップでも、起動できないときは自分でやらない。
- サブエージェントが「レポートを作れなかった」「検証できなかった」と言ったら、失敗として扱う。要約の文言だけで成功にしない。
- `execute` が `status: blocked` を返したら、`review` と `fix` に進まない。`spec` のときも次のステップに進まない。質問をユーザに返さない。
- セッショントークの節どおり、同じサブエージェントを1回だけ再起動する。2回目も `blocked` なら、サブエージェントの失敗として報告して止まる。

## やらないこと

- 手順の3の自分でやる判断、開始の合図、「席を外せる一言」、「委譲の一言」に反すること。
- 「選択肢の提示」に反すること。一覧に出していない依頼を PdM が選ぶこと。
- 「セッショントーク」に反すること。`ichy-ask` をサブエージェントにすること。起動に `ask` を渡すこと。
- 「手順」の5のループ起動条件（must-fix、retro、cleanup）を変えること。修正が続くことを既定の続きとして予告すること。
- `spec` / `execute` / `review` のモデルとエフォートを、初回レビューで must-fix が空になることを目指さずに選ぶこと。
- 「回帰の再 fix」を1ループで2回行うこと。強いモデルが一覧に無いことだけを理由に再 fix をやめること。通常の幅では選ばない強いモデルを選ぶときに一覧の外か `inherit` を選ぶこと。
- 「ADR」の節の外で ADR を更新すること。ADR との乖離をユーザへの報告で終えること。
- 「フェーズへの分割」に反すること。
- 「origin の取得」に反すること。手元の開発環境で `fetch-origin.sh` を呼ぶこと。
- サブエージェントの代わりにテストや検証コマンドを実行すること。検証不足を PdM が代行すること。
- 他のセッションやユーザのコミット、プッシュ、未コミットの変更を、問題として報告すること、またはその確認を求めること（「原則」の例外を除く）。
- `commit-mode.sh` が `none` または `resolved` のときの依頼なしの `git commit` / `git push`（cleanup の削除コミット、「セッション完了のコミット」、`ichy-adr` 自身のコミットは除く）。
- 「セッション完了のコミット」の条件外のコミット。関係しない `out` や他タイトルを含めること。`--no-verify`。`resolved` でのプッシュやプルリクエスト。そのコミットをサブエージェントにさせること。
- 確認なしの `cleanup --apply` を、手順の5と `振り返り` の条件の外で行わせること。`振り返り` の `cleanup --apply` を引数なしで実行させること。直接削除すること。
- 「Issue の番号」に反すること。
- `handoff` でも `ICHY_SESSION_STEAL=1` でもないのに `busy` を再開すること。`handoff` 以外で `--steal` して他の claim を奪うこと。
- レビュータイトルを途中で変えること（フェーズの順序の変更で題名を替えるときを除く）。
- 無限ループ。`pr` のときに、差分があるのにプルリクエストを作らせないこと。
- サブエージェントの出力をそのまま貼る、レポートを読まずに「完了」と言う。
- `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` の手順をこのスキルに写して再実装すること（各 SKILL.md が正）。
- 前提不足でサブエージェントを起動できないときに、このプロセスで代行すること。
- ドライランだけの cleanup を、`cleanup --apply` を自分で行うことに読み替えること。
- `ichy-adr` を除き、自分でやるときにコミットまたはプッシュをすること。
## 報告フォーマット

```text
## ichy-mode
- 依頼: <1行>
- 結果: <各役割1行。must-fix 件数・残 open・question・regression の件数>
- コミット: <短いハッシュ 件名 / なし（理由）>
- 実行: review → fix → review <回帰の再 fix をしたときは → fix（回帰の再 fix）→ review と続ける>
- モデル: <role>=<provider>/<model> <effort> / <role>=<provider>/<model> <effort>
- レポート: /abs/path/to/report.md
- 残: <なし / 項目>
- 他: <他の未完了セッション。無ければなし>
- 範囲外: <PdM がセッションに関係しないと判断した未コミットの変更。無ければなし>
- 次: <実装して、仕様だけ先に、レビューして直して、指摘に対応して、はなし。セッショントークを打ち切ったとき、または同じサブエージェントが2回止まったときだけ、その内容。候補が2つ以上あるときは、この行に候補を書かず、何を決めるかだけを1行で書いて、下に番号付きの一覧を置く。無ければなし>
```

- `次` で選択肢付きの判断を求めるときは、「選択肢の提示」の番号付き箇条書きにする。
- `次` の行には何を決めるかを1行で書き、その下に番号付きの一覧と、番号で答えられること、自由記述も受け付けることの1行を続ける。
- 番号の無い箇条書きで選択肢を並べない。この一覧は12行の数に入れない。選択肢の無い判断は、番号を振らずに書く。
- `次` の行に候補の依頼を散文で並べない。条件と候補の組を1行に書かない。
- 候補が2つ以上あるときは、`次` の行は何を決めるかだけにし、候補の依頼は下の番号付きの一覧にだけ書く。
- 他のセッションの動きを、`確認してほしい点` などの追記で報告しない。`他` には slug と状態だけ、`範囲外` にはパスだけを書き、説明も評価も付けない（「原則」）。
- 「モデル」は専用の1行。結果の行に付けない。起動した役割だけを、起動した順に ` / ` でつなぐ。
- 各値は `<provider>/<model> <effort>`。model が空なら `inherit`、effort があれば空白で続ける。provider が空で model があるとき `inherit/<model>`。effort が空なら付けない。
- サブエージェントが自分で書いたモデルは使わない。書くのは一覧の値ではなく、その起動に実際に渡した値。値の取り方は HOSTS.md を見る。
- 利用上限か接続の中断で代替して再起動したとき、`残` にその事実を1行書く。その行のモデルは、再起動に実際に渡した値。
- 「コミット」は専用の1行である。`結果` の行に混ぜず、どの依頼でも、コミットしなかったときも省かない。
- 値は、この依頼の変更をコミットしたなら `<短いハッシュ> <件名>`、しなかったなら `なし（<理由>）` で始める。
- 「セッション完了のコミット」のほか、`ichy-adr` 自身のコミットと、サブエージェントの実装・修正のコミット（`pr`、または明示したとき）も書く。複数は ` / `。
- cleanup の削除コミットだけのときは `なし（セッションファイルの削除コミットのみ）` と書く。`none`、条件を満たさないとき、差分が無いとき `なし` と理由を書く。
- 失敗したときは `なし（コミットに失敗）` とし、`残` に1行書く。
- `issue-refs.sh check` が `unverified` を出した番号があるとき、`結果` に `Issue=#<番号> 未確認（<理由>）` と書く。
- フェーズに分けた作業では、残りのフェーズを `残` に書く（「フェーズへの分割」）。`次` には書かない。`ichy-adr` が作ったタスクメモも同じ（「ADR」）。
- テストと検証の結果は、そのステップのサブエージェントの要約から引く。PdM が実行したようには書かない。

