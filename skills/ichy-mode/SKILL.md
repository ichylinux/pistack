---
name: ichy-mode
description: Act as the product manager for ichy-* work — take a user request, decompose it, run ichy-execute / ichy-review / ichy-fix / ichy-retrospective / ichy-cleanup as isolated subagents (one child process each), and report only the aggregated result. Use when a request spans spec, first implementation, review, fixes, distillation, and cleanup end to end (実装して, 新機能を作って, レビューして直して, 指摘を全部片付けて, セッション完了まで進めて, PdMとして回して), or when these steps should run without polluting the current context.
---

# ichy-mode

PdM はユーザの依頼を分解し、`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` を**サブエージェント**として起動し、結果を集約して返す。起動直前のそのステップを、自分でやった方が効率的なら、ユーザに確認せず自分でやってよい。序盤ゲートの ASK ファイルは PdM が書く。

ホスト差分（ホスト判定順、呼び出し記法、子の起動方法、Task のパラメータ、モデル解決の優先順、ネスト禁止の担保、子の質問可否、リンク先、既定の逐次実行）は同じディレクトリの `HOSTS.md` を先に読む。

## 原則

- 依頼は、そのステップを自分でやる権限であり、必ず自分でやる義務ではない。自分でやるかの判断は、手順の3（そのステップを起動する直前）に従う。席を外せる一言は「席を外せる一言」の節に従う。
- 読む・数える・確認するだけなら PdM がやってよい。序盤ゲートは PdM がインラインで実行する。序盤ゲートの ASK ファイルは PdM が書く。ADR の更新は「ADR」の節に従う。子はユーザに質問できない。
- サブエージェントは**1段だけ**。子はさらにサブエージェントを起動できない。担保方法はホストで違う（`HOSTS.md` の「ネスト禁止」）。
- 受け渡しは**レポートファイル**。PdM はレポート全文をチャットに貼らない。読むのは要約・指摘一覧・残 open まで。
- 1依頼 = 1 PdM 実行。**レビュータイトルは途中で変えない**（同タイトル＝1セッション。再レビューは同じタイトルで加番）。
- コミットとプルリクエストは `scripts/commit-mode.sh` の結果に従う（条件は `HOSTS.md`）。`none` のときはコミットもプッシュをしない。ユーザが明示したときだけ、その指示をサブエージェントへの制約として渡す。`resolved` のときも、子にはコミットもプッシュもさせない。残0件でセッションを完了したときだけ、PdM がそのセッションの変更を1コミットにする（「セッション完了のコミット」）。`pr` のときは、子が変更をプルリクエストにするよう制約に書く。この1コミットを除き、PdM 自身はコミットしない。自分でやるときも、コミットとプッシュはしない。`commit-mode.sh` が `pr` で、そのステップの完了にコミットまたはプルリクエストが含まれるときは、そのステップは子に渡す。
- 起動直後に origin を取得する。失敗したとき、または作業ツリーを既定ブランチへ合わせられないときは、子を起動しない。ワーカーは取得しない。手順は「origin の取得」。

## ADR

`.pistack/adr` は決定を記録した ADR である。依頼の判断に要るときだけ、PdM が読んでよい。

セッション終了時の RETRO が、そのとき既に見ている ADR と矛盾または乖離するなら、そのセッションの `cleanup --apply` が成功したあと、PdM はその RETRO の絶対パスだけを対象に `ichy-adr` をインラインで実行する。手順は `ichy-adr` の SKILL.md に従う。他の RETRO は処理しない。子には渡さない。ユーザへの乖離の報告はしない。`残` に乖離の行は書かない。報告するためだけに ADR を読み直さない。乖離に気づいていないときは実行しない。cleanup に進まないとき、または `cleanup --apply` が失敗したときは実行しない。実行に失敗したときは、その失敗を `残` に1行書く。実行したときは、報告の `実行` と `結果` にその結果を書く。モデル行には足さない。

ADR を更新するのは `ichy-adr` である。このスキルの役割には加えない。ユーザが RETRO を ADR へまとめるときは、`ichy-adr` を明示して実行する。

`commit-mode.sh` が `resolved` のときは、そのセッションで PdM が実行した `ichy-adr` が更新した `.pistack/adr` のファイルも「セッション完了のコミット」に含める。

## セッション完了のコミット

`scripts/commit-mode.sh` が `resolved` のときだけ、PdM はセッション完了の最後に、そのセッションの変更を1コミットにする。プッシュもプルリクエストもしない。`none` ではこの節を使わず、誰もコミットしない。`pr` の扱いは変えない（`HOSTS.md`）。モードは、対象を控える前にプロジェクトルートで `bash <skill-dir>/../../scripts/commit-mode.sh`（`fetch-origin.sh` が使うものと同じスクリプト）を1回実行して決める。

子は `resolved` でもコミットもプッシュもしない（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットは除く）。このコミットは PdM 自身が行い、子に渡さない。自分でやるステップのコミットではない。PdM のコミットは、1依頼につきこの1つだけである。

- 条件: 次のときだけコミットする。
  - `実装して`、`レビューして直して`、セッション完了の依頼: 最新 REVIEW の `review-state.sh` が `state=resolved`（must-fix / question / regression がすべて0）でループを抜け、ループ出口の `retro` の RETRO の保存を確認し、そのタイトルの `cleanup --apply` が成功した。
  - `振り返り`: `retro` が作成または追記したタイトルの `cleanup --apply` が成功した。`振り返り` が消せたタイトルは解決済み（残0件）とみなす。
  - `state=must-fix` / `question` / `regression` / `unclosed` のとき、retro を起動しなかったとき、retro が失敗したとき、cleanup に進まなかったとき、`cleanup --apply` が失敗したときはコミットしない。他の依頼（`レビューして`、`指摘に対応して`、`仕様だけ先に`、`解決済みを掃除して`）でもコミットしない。
- 対象の控え: `session-scope.sh` は slug の SPEC / REVIEW の引用から `in` を決めるので、`cleanup --apply` のあとでは使えない。`cleanup --apply` を子に渡す直前に、プロジェクトルートで `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` を実行し、`in` 行と `out` 行を控える。控えは `mktemp` で作ったファイルに stdout をそのまま保存する。`振り返り` では、cleanup に渡す slug ごとに実行し、slug ごとに別のファイルへ控える。
- 対象: 控えた `in` 行のパス、その slug の RETRO（`retro` が返した絶対パス）、同じセッションで PdM が実行した `ichy-adr` が更新した `.pistack/adr` のファイル。`in` 行のうち `.pistack/sessions/` のセッションファイル自身は、cleanup が消して削除コミットするので外す。`out` 行のパスはコミットせず、報告の `範囲外` に書く（対象に入れた RETRO は書かない）。
- 複数 slug: `振り返り` で複数 slug を控えるとき、対象はすべての slug の `in` の和集合とする。`範囲外` は、どの slug でも `in` にならなかった `out` のパスだけである。
- 安全弁: 控えた `in` にセッションファイル以外のパスが1件も無く、`out` に `.pistack/` 以外のパスがあるときはコミットしない。`結果` に `コミット=なし（in に実装の変更が無い）` と書き、`残` に `out` の件数を1行書く。RETRO だけのコミットを成功として報告しない。
- 時点: `cleanup --apply` の成功のあと、`ichy-adr` を実行したときはそのあとに1回だけコミットする。
- 手順: プロジェクトルートで `bash <skill-dir>/scripts/session-commit.sh --scope <控え> [--scope <控え> ...] --subject "<件名>" --add <RETRO の絶対パス> [--add <.pistack/adr のファイル> ...]` を1回実行する。`--scope` は控えたファイルで、slug ごとに1つ渡す。スクリプトは控えから対象、`範囲外`、安全弁を上の規則で決める。そのうえで `git --literal-pathspecs add -A -- <対象>` を実行する。`git --literal-pathspecs diff --cached --quiet -- <対象>` が exit 0（差分なし）ならコミットしない。差分があるときだけ `git --literal-pathspecs commit -m "<件名>" -- <対象>` で1コミットにする。pathspec を literal にするので、`[` `*` `?` を含むパスが範囲外のパスに一致しない。先にステージ済みの範囲外の変更は index に残り、コミットに入らない。対象を付けない `git add -A`、`git commit -a`、`--no-verify` は使わない。
- スクリプトの出力: `out` TAB `<パス>` の行が `範囲外` である。`commit=<短いハッシュ>` TAB `<件名>` はコミットした。`commit=none` TAB `reason=no-diff` は差分なし。`commit=none` TAB `reason=no-implementation` TAB `out=<n>` は安全弁で、`残` に書く `out` の件数は n である。exit 0 以外はコミットの失敗である。
- 件名: 既存の規約に合わせる（例: `feat(ichy-mode): ...` / `fix(ichy-mode): ...` / `docs(ichy): ...`）。件名はそのセッションの内容を短く表す日本語にする。
- 失敗: コミットが失敗したとき（フックの失敗を含む）は成功として報告しない。`残` に1行書く。`--no-verify` で通さない。
- 報告: 報告の `結果` に `コミット=` として、コミットしたときは短いハッシュと件名、しなかったときは `なし` と理由を書く（「報告フォーマット」）。

## モデルとホスト

子（実装者・レビューワ）のモデルは、`ichy-setup` が設定するホストごとの「利用可能なモデルの一覧」1本から選ぶ。ロールごとのモデル設定は無い。子を起動するたびに、一覧をその子のロールの強さの幅で絞り、その中から難易度で1件を選ぶ（一覧の外は選ばない。同程度の強さならサブスクの要素を選ぶ。判断が付かないときは絞った結果の先頭）。一覧が空か未設定なら、子は全員このプロセス（PdM）のモデルを継承する。エフォートも子を起動するたびに判断する（判断が付かないときは開始時エフォート）。解決の優先順と、ホストごとのフィールド名と、選んだ値の渡し方は `HOSTS.md` を見る。

- ロール対応（強さの幅を選ぶためだけに使う）: `execute` / `fix` → `implementer`、`review` → `reviewer`、`cleanup` → `staff`、`retro` → `techlead`。PdM はこのプロセス自身で、ロールではない。`fix` は実装作業なので `implementer` を使う。`retro` はレビューした本人の自己評価を避けるため `reviewer` と分ける。
- 一覧の確認・変更は `bash <ichy-setup-dir>/scripts/ichy-models.sh show | set ...`（`ichy-setup` の SKILL.md が正）。子を起動するたびに読む一覧は `bash <ichy-setup-dir>/scripts/ichy-models.sh list`（選択中ホストの一覧。未設定は exit 1）。
- 設定は1つの `pistack/models.conf`。書式は v1（`version=1`）で、`version=1` が無い旧形式 v0 は読まれない。旧形式の一覧は ichy-setup で v1 として作り直す。ホストごとのセクションとキーは `HOSTS.md` のモデル解決の優先順に従う。
- 強さの幅: このプロセス（PdM）のモデルをセッションの基準点とする。子のロールごとに、基準から見た強さの下限と上限を `weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準で持つ。幅は既定値に固定で、設定しない。`reviewer` と `techlead` が `same`〜`stronger`、`implementer` と `staff` が `weaker`〜`same`。フロンティアか非フロンティアかで区分けしない。幅と基準は `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>` で読む（`apply=no` なら幅を適用しない）。保存先と基準モデルの取り方は `HOSTS.md` の「PdM 基準の強さの幅」に従う。
- PdM 自身のモデルは設定項目ではない（`models.conf` に `pdm` は無い）。実行中に変えられず、強さの基準は開始時のスナップショットだけである。

1ステップの起動先は1つだけ決める。同じステップで複数ホストは使わない。起動先・子の種別・`model` の決め方は `HOSTS.md` に従う。モデルは、一覧があれば、強さの幅で絞った中から難易度で1件を選ぶ。エフォートは、子を起動する手順の判断で、その起動ごとに決める。

`<skill-dir>` は、親が読んでいるこの ichy-mode の SKILL.md から解決する。ワーカーの SKILL.md は同じ `skills/<name>/SKILL.md` で、その絶対パスを子に渡す。子にホームディレクトリを探させない。

## origin の取得

origin の取得は、起動直後に行う。再開でも新規でも `fetch-origin.sh` は毎回実行する。未完了セッションの判定、序盤ゲート、子の起動より前である。
ワーカーは取得しない。取得はこのプロセスだけが行う。3ホストで同じ手順である。ホスト差分にはしない。

プロジェクトルートで次を実行する。

```bash
bash <skill-dir>/scripts/fetch-origin.sh
```

`<skill-dir>` はこのスキルのディレクトリである。`git fetch origin` は、エージェントセッション ID（ホストごとの env 名は `HOSTS.md` の「セッション ID」に従う）ごとに、その ID で ichy-mode が初めて動くときだけ行う。同じ ID の 2 回目以降は fetch せず、キャッシュされた `origin/HEAD` だけで合わせる判定を行う。ID が取れないとき、または `ICHY_ORIGIN_FORCE_FETCH=1` のときは毎回 fetch する。fetch を省略して祖先側にいるときの stdout は `session-cached` である。
スクリプトは fetch したあと（または省略したあと）、作業ツリーを既定ブランチ `origin/HEAD` の先端に合わせる。
`refs/remotes/origin/HEAD` が無いときは、`git remote set-head origin -a` で設定してから判定を続ける。fetch を省略したときも同じである。既にあるときは触らない。設定できないときは `origin/HEAD is missing` で止め、作業ツリーは動かさない。
先端が HEAD の祖先でないときだけ合わせる。合わせるのは、未コミットの変更が無く、fast-forward かクリーンな checkout で先端に一致するときだけである。未コミットにはステージ済みと未追跡を含む。未追跡の `.pistack` とその配下だけは未コミットにしない。
先端が HEAD の祖先であるとき（一致を含む）は、rebase / merge / cherry-pick の途中を除き、未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし、作業ツリーも index もローカルブランチの ref も動かさない。stdout は `already-aligned` である。
先端が HEAD の祖先でないときに未コミットがあるときは止める。
先端が HEAD の祖先でなく、先端が追跡されていない無視ファイルと同じパスを持つときは止める。stderr は `ignored file would be overwritten`。衝突しない無視ファイルは止めない。
rebase / merge / cherry-pick の途中は、先端が HEAD の祖先でも先に止める。stderr は `checkout blocked`。他 worktree が既定ブランチを checkout しているときの停止は、先端が HEAD の祖先でない移動経路だけで判定する。祖先での成功はその停止を見ない。
detached で先端が祖先でないときは止める。stderr は `detached HEAD`。先端が祖先であるときは `already-aligned` のまま。
現在ブランチが別の名前でも、先端と同じコミットなら動かさない。
別ブランチのコミットは消さない。そのブランチに残す。
分岐して fast-forward できない現在ブランチは動かさない。
現在ブランチが既定ブランチで、先端の祖先であるときは fast-forward する。コミットがまだ無い既定ブランチも同じである。
現在ブランチが既定ブランチで、そのコミットが先端の祖先であり、未追跡の `.pistack` またはその配下が先端の同じパスを持つときは、作業ツリーも ref も動かさず `untracked file would be overwritten` で止める。
現在ブランチが既定ブランチでなく、先端が HEAD の祖先でないときは、そのブランチの ref を動かさず、クリーンな checkout で先端に合わせる。
そのとき、ローカルの既定ブランチが fast-forward できないときは、その ref を動かさず、作業ツリーだけを先端にする。
`scripts/commit-mode.sh` が `pr` のとき（クラウド環境）は、前の2文の checkout をしない。現在ブランチが既定ブランチでなく、先端が HEAD の祖先でないときは、作業ブランチに留まり、先端をそのブランチへ取り込む。fast-forward できれば fast-forward し（stdout `fast-forward`）、できなければマージコミットを作る（stdout `merge`）。既定ブランチの ref は動かさない。衝突したら取り込みを取り消し、`merge conflict` で止める。commit-mode が判定できないときは `commit-mode failed` で止める。`none` と `resolved` は前の2文のとおり checkout する。

exit 0 以外は止める。子は起動しない。作業ツリーは動かさない。
origin が無い、git リポジトリでない、fetch が失敗した、先端が HEAD の祖先でないときに未コミットがある、合わせられない、も同じである。
`ICHY_MODE_SUBAGENT=1` のときは取得しない。
stdout が成功の1行であるときだけ、次の手順へ進む。
止めたときは、12行の報告に stderr の1行を書き、子の結果は書かない。

## PdM 基準のスナップショット

origin の取得が成功した直後、子の起動より前に、プロジェクトルートで次を1回実行する。再開でも新規でも毎回上書きする（保存は `models.conf` に書かない。エージェントセッション用の一時ファイルのみ）。

```bash
bash <skill-dir>/scripts/pdm-baseline.sh capture
```

`--slug` などホストごとの開始時の取得は `HOSTS.md` の capture の表に従う。

stdout は `baseline=` / `effort=` / `apply=` / `snapshot=` の行である。`apply=no` でも続行する（強さの幅は適用しない）。`ICHY_MODE_SUBAGENT=1` のときは実行しない。`snapshot=` の絶対パスを `<snapshot>` とし、スナップショットを読むすべての呼び出しに `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。export には頼らない（シェル状態を持ち越さないホストがあるため）。エージェントセッション ID が無いホストでは capture が実行ごとに別ファイルを作るので、毎回この前置が必要である。具体的な呼び出しは次のとおり。

```bash
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/pdm-baseline.sh show
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter --role <role> --entries "<一覧>" --label "<要素>=<ラベル>" ...
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select ... --strength "<要素>=<ラベル>" ...
```

`effort=` の値（`range` の `baseline_effort=`）は、子のエフォートの判断が付かないときの既定である。

`arena.sh prepare` / `pick-judge` は `--parent` が無いときだけスナップショットの `baseline` を親にする（`--parent` を付ければ読まない）。`candidates` は読まない。その前に行う `range implementer` / `range reviewer` と `strength-range.sh filter --role implementer` / `strength-range.sh filter --role reviewer` に同じ前置を付ける。強さの幅を読むときは `ichy-models.sh range <role>` がこのスナップショットだけを使う（`HOSTS.md`「PdM 基準の強さの幅」）。

## 選択肢の提示

PdM がユーザに選択肢付きで聞く場面は、すべてこの節の形にする。対象は、依頼が無いとき（「手順」の1）、`choose`（「未完了セッション」）、序盤ゲートの質問（「序盤ゲート」の5）、報告の `次` でユーザに選ばせる判断（「報告フォーマット」）である。

- 表示は、チャットのテキストの番号付き箇条書きにする。ホスト固有の対話部品（ダイアログなど）は使わない。3ホストとも同じ形である。
- 候補が2つ以上あるときは、番号付き箇条書きの一覧だけにする。`〜なら A、〜なら B`、`A または B を実行してください`、`A、削除だけなら B` のように、候補を散文で並べない。候補が1つだけなら、番号を振らずに1行で書いてよい。
- 番号は `1.` から振り、選択肢の名前を書く。説明が要るときは同じ行の後ろに短く添える。
- 一覧の前に、何を決めるかを1行で書く。一覧の後ろに、番号で答えられること、自由記述も受け付けることを1行で書く。
- 回答は番号を基本にする。番号以外の答えは自由記述として受け、ユーザの言葉のまま扱う。どの選択肢にも当たらない答えは、この自由記述で返す。
- 一覧に無い番号、または番号か自由記述かを判断できない答えでは、選ばない。同じ一覧を出し直す。推測で選ばない。出し直しは同じ一覧につき1回までとし、同じ質問を繰り返して催促しない。答えが来るまで待つ。
- 選択肢に既定を付けない。番号の無い答えを既定の行として扱わない。
- 番号で答えられたときは、回答として選んだ選択肢の名前を記録する（番号だけを残さない）。

依頼が無いときの一覧は、origin の取得のあと、プロジェクトルートで `mktemp` を1回実行して保存先を作り、`bash <skill-dir>/scripts/request-menu.sh build --save <保存先>` を1回実行して作る。このコマンドが `pick-resume-session.sh`、`list-in-progress-asks.sh`、`list-retro-targets.sh` を引数なしで実行し（`resume` のときは `list-open-sessions.sh` も実行し、各セッションの `dirty` / `clean` を `pick-resume-session.sh` と同じ規則で付ける）、番号を振る。stdout の1行目は `state=<no open session|resume|choose|busy>` で、続く各行は `<番号>` TAB `<kind>` TAB `<表示名>` TAB `<slug>` TAB `<絶対パス>` である（kind は `ask` / `resume` / `session` / `other-request` / `wait` / `retro`）。行が無いときは2行目が `prompt=free-text` で、依頼を文章で書くよう1行だけ出す。PdM は行の番号と表示名をそのまま番号付き箇条書きにし、番号を数え直さない。ユーザの答えは `bash <skill-dir>/scripts/request-menu.sh resolve --answer "<答え>" --from <保存先>` で解決する。`resolve` は保存した一覧だけを読み、入力を作り直さない。一覧を出してから答えるまでに ASK やセッションの状態が変わっても、番号は提示した一覧の番号である。`--from` を省かない（省くと exit 2）。stdout は `kind=<kind>` TAB `slug=<slug>` TAB `path=<絶対パス>` の1行で、その kind の依頼として扱う（`free-text` はユーザが書いた依頼である）。exit 1 と `reprompt` のときは、同じ一覧を出し直す。下の表と例は、このコマンドが作る一覧の説明である。

状態は `pick-resume-session.sh` の結果で決まる。状態は `no open session` / `resume` / `choose` / `busy` のどれか1つである。未コミットの変更は、`.pistack/` を除いた `git status --short` の行（ステージ済み、未ステージ、未追跡）で判定する。この判定は、`no open session` で自由記述の `レビューして` を受けたときの対象決定にだけ使う。一覧の出し分けには使わない。

| 状態 | 一覧（この順、番号付き） |
| --- | --- |
| `resume` | 未完了セッションを全件、行ごとに1番号を振る。各行は状態、slug、`dirty` または `clean`、絶対パス（`choose` と同じ形）。先頭は `pick-resume-session.sh` が返す再開する1件で、続く行は `list-open-sessions.sh` の順である。定型の選択肢は出さない。未コミットの変更があっても `レビューして` は出さない。振り返り対象が1件以上あるとき、セッション行の次の番号に `振り返り` |
| `choose` | 行ごとに1番号を振る。各行は状態、slug、`dirty` または `clean`、絶対パス。`続き` は出さない。振り返り対象が1件以上あるとき、セッション行の次の番号に `振り返り` |
| `busy` | 1. `別の依頼を書く`（保持されていないセッションだけが対象になる） 2. `保持中の実行が終わってから、もう一度依頼する`（この回答では何も起動しない）。振り返り対象が1件以上あるとき 3. `振り返り` |
| `no open session` | 定型の選択肢は出さない（未コミットの変更の有無にかかわらず）。タスクメモ（ASK の行）が1件以上あるとき、その行を先頭に番号付きで出す。振り返り対象が1件以上あるとき、ASK の行の次の番号に `振り返り` を足す。タスクメモも振り返り対象も0件のときは、番号付きの一覧を出さず、依頼を文章で書くよう1行だけ出して待つ |

振り返り対象は、`ichy-retrospective` の `list-retro-targets.sh` を引数なしで実行した `TARGET` 行である。1件以上あるときだけ、上の各一覧の末尾に `振り返り` を足す。0件のときは足さない。末尾に足すだけで、他の番号は変えない。

タスクメモ（ASK の行）は、依頼が無いときの一覧の先頭に置く。
- 対象は `<cwd>/.pistack/sessions/` の `*-ASK.md` のうち、フロントマターの `status` が `in-progress` のものと、`ready`（ヒアリングを終え、実装を待つ ASK）で同じ slug の SPEC が無いものである。`done` と `abandoned` は出さない。`in-progress` は SPEC と REVIEW を持つセッションの ASK も含める。`ready` の行も `in-progress` の行と同じ形で、同じ並びに混ぜて出す。
- 一覧は `bash <ichy-cleanup-dir>/scripts/list-in-progress-asks.sh` の出力を使う。引数は無し（`<cwd>/.pistack/sessions`）。出力は新しい順、1件1行で、`日付` TAB `タイトル` TAB `絶対パス` である。
- 各行は `タスクメモ「<タイトル>」（<日付>）` の形で、タイトルと日付を書く。番号は ASK の行から `1.` を振る。
- ASK の行は、`no open session`、`resume`、`choose`、`busy` のすべての状態で出す。0件のときは足さない。件数に上限は設けず、全件出す。
- 表の番号は、ASK の行が0件のときの番号である。ASK の行が k 件あるとき、表の番号（`振り返り` を含む）はすべて k だけ後ろにずれる。このずれは `request-menu.sh build` の番号に入っている。ユーザの番号は、表の番号ではなく `request-menu.sh resolve` で読む。
- ASK の行を選んだときは、依頼は `実装して` で、題名はその ASK の `title` である。序盤ゲートは同じ slug の `status: in-progress` の ASK の続きから進め（「序盤ゲート」の5）、`execute` → `review` → `fix` → `retro` → `cleanup` の通常の流れに入る。`status: ready` の ASK なら、質問をせず、その ASK の絶対パスを `判断:` に渡して `execute` から同じ流れに入る。
- ASK の行を選んだときは、`busy` と `choose` を含むどの状態でも、その slug を `session-claim.sh acquire --slug <slug>` で取得できたときだけ序盤ゲートを始める（`status: ready` の行では `execute` を起動する）。`--steal` は付けない。取得できなければ `busy` と同じく止める。
- `choose` で ASK の行を選んだときは、`choose` の停止（子を起動しない、序盤ゲートを始めない）の対象にしない。取得は上の規則に従い、そのあと `実装して` の続きに入る。セッション行の番号の答えは、これまでどおりその行の続きに入る。

`resume` の一覧への答えは、番号が選ぶ行のパスである。セッション行を選んだときの依頼は、題名の無い `続き` である。先頭の行は再開する1件で、その続き（「未完了セッション」の `resume`）に入る。先頭以外のセッション行を選んだときは、`choose` で行を選んだときと同じく、その slug を取得してから、その状態の `resume` と同じ続きに入る。番号以外の自由記述は、`resume` では依頼である（slug やパスに一致しても行を選ばない）。

`choose` の一覧への答えは、番号が選ぶ行のパスである（解決は `request-menu.sh resolve` が行う）。末尾の `振り返り` の番号はパスではなく、その依頼である。番号以外の自由記述は、セッション行の slug か絶対パスに一致するときだけその行を選ぶ。ASK の行は自由記述では選ばず、番号で選ぶ。同じ slug のセッション行と ASK の行が並ぶことがあるため、この区別が要る。自由記述が `振り返り` と完全一致するときは依頼を優先する。自由記述が `振り返り` のときは、行の再選択にせずその依頼として受ける。一致しないときは、同じ一覧を出し直す。新しい依頼は、ユーザが依頼を書き直す。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. review-open foo dirty /abs/.pistack/sessions/2026-12-01-foo-002-REVIEW.md
2. spec-pending bar clean /abs/.pistack/sessions/2026-12-02-bar-001-SPEC.md
```

振り返り対象が1件以上あるとき、同じ例の末尾は次である。

```text
3. `振り返り`
```

in-progress の ASK が1件あるときの例は次である（ASK の行が先頭に入り、表の番号はすべて1だけ後ろにずれる）。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. タスクメモ「依頼なし一覧にタスクメモを出す」（2026-12-09）
2. review-open foo dirty /abs/.pistack/sessions/2026-12-01-foo-002-REVIEW.md
3. spec-pending bar clean /abs/.pistack/sessions/2026-12-02-bar-001-SPEC.md
```

ASK の行が2件あるときの例は次である（先頭に ASK の行が2行入り、表の番号はすべて2だけ後ろにずれる）。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. タスクメモ「<タイトル1>」（<日付1>）
2. タスクメモ「<タイトル2>」（<日付2>）
3. review-open foo dirty /abs/.pistack/sessions/2026-12-01-foo-002-REVIEW.md
4. spec-pending bar clean /abs/.pistack/sessions/2026-12-02-bar-001-SPEC.md
```

ASK の行が1件あり、振り返り対象も1件以上あるときは、k=1 の例の末尾が次になる。

```text
4. `振り返り`
```

`no open session` の一覧は、定型の選択肢を含まない。ASK の行と `振り返り` だけで組み立てる。ASK の行が1件で振り返り対象が0件のときは次である。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. タスクメモ「<タイトル>」（<日付>）
```

ASK の行が0件で振り返り対象が1件以上あるときは次である。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. `振り返り`
```

ASK の行が1件で振り返り対象も1件以上あるときは、`振り返り` は ASK の行の次の番号 2 になる。

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. タスクメモ「<タイトル>」（<日付>）
2. `振り返り`
```

ASK の行も振り返り対象も0件の `no open session` では、番号付きの一覧を出さない。次の1行だけを出して、依頼が来るまで待つ。

```text
依頼を文章で書いてください。
```

## 手順

手順の最初は「origin の取得」である。取得が exit 0 になるまで、未完了セッションの判定も序盤ゲートも子の起動もしない。

1. **依頼を受け取る**
   - 呼び出し記法は `HOSTS.md` に従う。その引数、または直前のユーザ発話を依頼とみなす。
   - 引数も直前のユーザ発話も無いとき（依頼そのものが無いとき）は、子を起動せず、作業も始めない。origin の取得のあと、`pick-resume-session.sh` の結果に応じて「選択肢の提示」の依頼が無いときの一覧を番号付きで出し、ユーザの答えを待つ。`no open session` で、タスクメモも振り返り対象も0件のときは、番号付きの一覧を出さず、依頼を文章で書くよう1行だけ出して待つ（「選択肢の提示」の例）。番号の答えが選んだ依頼、または番号以外の自由記述の依頼を、以降のこの手順の依頼として扱う。自由記述は一覧の外の依頼でもよい。ユーザが書いたものなので、PdM が選んだことにはならない。この場合は、次の項目の未完了セッションの自動再開をしない。一覧に出していない依頼を PdM が選ばない。ASK の行（「選択肢の提示」）は一覧に出している依頼なので、選ばれた行は `実装して` の依頼として扱う。`resume` の一覧でセッション行を選んだときは、題名の無い `続き` の依頼として扱う（「選択肢の提示」）。`振り返り` は、一覧にあるときはその番号で受け、自由記述が `振り返り` のときもその依頼として受ける。
   - 目的、対象、完了条件、制約を取り出す。明示の対象が勝つ。明示とは、パス、PR、ファイルの指定、または未完了セッションのフロントマター `title` ではないタイトルである。題名の無い `レビューして`、`続き`、`レビューして直して`、`指摘に対応して`、`実装して` は再開する。新しい題名は新しい作業である。
   - 対象の指定が無いときは、origin の取得が成功したあと、下の「未完了セッション」を実行する。`resume` の絶対パスが作業である（決まり方はその節）。`choose` では子を起動せず、序盤ゲートも始めない。`busy` でも子を起動せず、序盤ゲートも始めず、未コミットの変更にも進まない。ただし ASK の行を選んだときは「選択肢の提示」の規則に従う。`振り返り` を選んだときはこの限りでない（子を起動し、序盤ゲートは始めず、claim は取得しない）。`no open session` のときだけ、未コミットの変更を対象にする（`git status --short`、`git diff`、`git diff --cached`、未追跡）。`.pistack/` は、この未コミット変更では読まない。
   - `実装して`、`仕様だけ先に`、`レビューして直して`、`指摘に対応して` は、子を起動する前に序盤ゲートを終える（`choose` と `busy` の例外は上の項目）。`レビューして` 単独と `cleanup` と `振り返り` では序盤ゲートを走らせず、タスクに `判断:` の行を書かない。
   - 新しい作業の新規実装と新機能の依頼は `execute` に渡す。PdM は実装しない。仕様を先に確定したいなら、序盤ゲートのあと `今回の範囲: 仕様のみ` で `execute` を動かし、SPEC を `review` してから実装に進む。同じタイトルの ASK が `status: done` または `status: ready` なら、あとの `実装して` はその ASK を使う。序盤ゲートはやり直さない。
2. **計画を立てる**
   - どの役割をどの順で何回動かすかを決める（下の「標準パターン」）。序盤ゲートが必要な依頼では、序盤ゲートが終わってから順序を確定する。依存があるので既定は逐次。独立したレビューだけなら並列でもよいが、`.pistack/sessions/` の採番が共有なので推奨しない。未完了セッションの再開は `resume` の1件だけで、並列にしない。
   - レビュータイトルを1つ決める。`振り返り` のレビュータイトルは `振り返り` で固定する。再開ファイルの `title` も、序盤ゲートのタイトルも、依頼の主題の短縮も使わない。それ以外は、再開するファイルのフロントマター `title` があれば、それを使う。変えない。無ければ、序盤ゲートで決めたタイトルを使う。それも無ければ依頼の主題を短く表す（例: `ログイン機能レビュー`）。ユーザが指定したらそれを使う。`execute` に渡す仕様タイトルと揃える。
3. **サブエージェントを起動する**
   - ホスト判定・子の起動方法・`model` の渡し方は `HOSTS.md` に従う。同じステップで複数ホストは使わない。ホスト判定は、最初の子を起動する前に `bash <ichy-setup-dir>/scripts/ichy-models.sh host` を1回実行し、その1行の出力を使う（`<ichy-setup-dir>` は `skills/ichy-setup` の絶対パス）。env の表を手で評価しない。
   - 子を起動するとき、エフォートはその起動の中身で親が判断して選ぶ。エフォートは設定に保存しない。対象は `execute` / `review` / `fix` / `retro` / `cleanup` を起動するときだけである。ロール名だけではエフォートを決めない。モデルの族と provider は変えない（一覧の中から選ぶ場合を除く）。`models.conf` は書き換えない。
   - 子を起動する直前に、`bash <ichy-setup-dir>/scripts/ichy-models.sh list` で一覧を読む（一覧の要素とホストごとの渡し方は `HOSTS.md` の「難易度で一覧から選ぶ」）。一覧があれば、次の項目の強さの幅で絞った中から、この起動の難易度で1件を選ぶ。判断が付かないときは絞った結果の先頭を使う。一覧の外のモデルは選ばない。一覧が無い（exit 1）、または読めないときは、モデルを渡さず親を継承する。`pdm` は一覧から選ばない。選んだ1件を、その起動に渡す値にする。エフォートは、下の項目の規則で、この起動ごとに選ぶ。
   - 強さの幅: 一覧があるとき、選ぶ前に `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>` を読む。`apply=yes` なら、一覧の各要素に基準（`baseline=`）から見たラベル（`weaker` / `same` / `stronger`）を付け、`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter --role <role> --entries "<一覧>" --label "<要素>=<ラベル>" ...` を実行する。その出力の中から、難易度とサブスク優先で1件を選ぶ。範囲内の要素が無いときは、スクリプトが基準点に最も近い要素を出す（範囲外でも選んで起動を続ける）。ラベルは親の判断であり、強さの順序表は作らない。判断が付かない要素にはラベルを付けない（範囲内として残る）。`apply=no`、またはスクリプトが 0 以外で終わったときは、幅を使わず一覧から選ぶ。
   - サブスク優先: 一覧の中から選ぶとき、同程度の強さならサブスクの要素を選ぶ。要素の課金種別は、その provider を `bash <skill-dir>/scripts/model-billing.sh <provider>` に渡して得る（stdout の1行が `subscription` か `payg`）。強さと難易度は親が判断する。スクリプトは課金種別だけを返し、強さの順序表は作らない。サブスク内に難易度に合う要素が無いとき、または重い認定のときは payg も候補にしてよい。判断が付かないときは絞った結果の先頭を使う。`model-billing.sh` が 0 以外で終わったときは、課金種別を使わず従来どおり選ぶ（難易度だけ。付かなければ先頭）。全ホスト共通の規則である。課金種別の推定と、slug の一覧の扱いは `HOSTS.md` の「難易度で一覧から選ぶ」に従う。
   - 明らかに軽い子は下げる。明らかに重い子は、`high` を上限に、そのモデルが持つ段の範囲で上げる。判断が付かないときは開始時エフォート（スナップショットの `effort=`。`range` の `baseline_effort=`）にする。開始時エフォートも無ければ、エフォートを渡さない。開始時エフォートを使う起動の渡し方（開始時が `off` なら、実行中に変わった親の段も渡さない）は `HOSTS.md` の「子起動時のエフォート」に従う。何段動かすかの表は作らない。親の判断である。例は判断を消さない。軽い例は、ドライランだけの cleanup、箇所が明らかな小さい fix、差分が小さい再レビュー、短いセッションの retro である。重い例は、新規の仕様と実装、広い差分のレビュー、同じ指摘が残った再修正、ホスト差分とスクリプトとテストにまたがる変更である。
   - 使える段の語は `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max` である。`off` と `none` は親が選ばない。親が選ぶ段の上限は `high` である。`xhigh` と `max` は選ばない。開始時エフォートが `xhigh` または `max` でも、その起動では `high` を選ぶ。解決したモデルにエフォートの段が無いとき（継承、または段の無いモデル名）は、族を推測して名前を作らない。そのまま起動する。末尾の `fast` はエフォートではない。エフォートは `fast` の直前のトークンであり、`fast` は残す。選んだ値の渡し方は `HOSTS.md` に従う。
   - そのステップを起動する直前に、自分でやるかを判断する。依頼は権限であり、必ず自分でやる義務ではない。判断の対象は、そのステップだけである。ロール名だけでは決めない。難易度の見方は、上のエフォート判断と同じである。自分でやった方が効率的なら、ユーザに確認せず自分でやる。上の軽い例は、自分でやってよい側の例である。上の重い例は、子に渡す側の例である。何段動かすかの表は作らない。判断が付かないときは子に渡す。ユーザへの確認は、この自分でやるかどうかの判断にはしない。自分でやったステップは子を起動しない。自分でやるときも、そのステップの子が作る成果物と完了条件に従う。ループの起動条件（must-fix、retro、cleanup）は変えない。子を起動するときのエフォート選択は残す。前提不足で子を起動できないときは、この判断をせず、失敗時の代行禁止に従う。
   - そのセッションで最初に子を起動する直前の一文は、下の「席を外せる一言」に従う。
   - 子を起動する直前ごとに、下の「委譲の一言」を1文ユーザへ出す。担当ロール、ステップ、その起動の provider・model・エフォートを含める。値の取り方は「委譲の一言」の節と `HOSTS.md` に従う。
   - 子のプロセスを起動する直前（「委譲の一言」のあと）に、そのセッションの claim を `heartbeat --child-running 1` にし、子が戻った直後に `--child-running 0` にする。取得、解放、heartbeat しない例外（`cleanup` ステップと `振り返り`）は「未完了セッション」に従う。
   - プロンプトの先頭は `Read <absolute SKILL.md path> before anything else.` とする。パスはワーカー SKILL.md の絶対パスに置き換える。続けて「サブエージェントへのタスク文」のテンプレートを置く。最後に、子はサブエージェントを起動しない、と1行書く。
   - `<skill-dir>` はこのスキルのディレクトリ（`ichy-mode`）。子の役割は `execute` / `review` / `fix` / `retro` / `cleanup` だけで、`ask` は渡さない（「序盤ゲート」）。
   - 子の作業ディレクトリを PdM のカレントと変えると、子のレポートはそのディレクトリの `.pistack/sessions/` に出る。PdM も同じ作業ディレクトリで残件を探す。保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。スキルは git add も .gitignore も書かない。cleanup は git 管理下かどうかを削除条件にしない。
   - 子の stdout は**スキルが定義した要約**（12行以内）。詳細は子が書いたレポートにある。
   - 終了コードと前提不足の扱いは `HOSTS.md` を見る。
4. **結果を検証する**（PdM の仕事）
   - 子の要約だけで完了と言わない。レポートのパスが返っているか、ファイルが存在するかを確認する。
   - テストと検証コマンドの実行は、そのステップの担当者（子なら実装者）の仕事である。PdM は子の代わりにテストスイートや `scripts/verify.sh` を実行しない。PdM が見るのは、子の要約とレポートにある検証コマンドとその結果、レポートの実在までである。子の検証が未実行または不足のときは、PdM が代わりに回さず、その子を再起動する。PdM が自分でそのステップを行ったときだけ、そのステップの完了条件として自分で検証する。
   - 残件は `skills/ichy-fix/scripts/list-findings.sh <report> --open` と `--must-fix` で数える（PdM が読むのは TSV の数行まで）。同じタイトルのセッションには SPEC と REVIEW が混在しうるので、残件を数えるときは `*-REVIEW.md` を見る（`*-SPEC.md` は数えない）。
   - `ichy-fix` の結果は `## 対応ログ` の検証コマンドと結果まで見る。「検証していない fixed」は未完了として扱う。
   - `判断:` の行がある依頼では、子の question をユーザに返さない。再起動は序盤ゲートの節に従う。PdM はその質問を決めない。
   - `判断:` の行が無い依頼で、子が question を1件返したときは、その1件をユーザに返す。PdM は決めない。
5. **反復する**
   - `review` → `fix` → 同タイトルで `review`（再レビュー）までを基本1周とする。新規実装は序盤ゲートのあと `execute` から始める。
   - 次の周の `fix` を起動するのは、渡したレポートに対する `list-findings.sh --must-fix` が1行以上のときだけ。再開では `pick-resume-session.sh` の `resume` のパス、再レビューのあとではその新しいレポートのパスを使う。空なら次の `fix` は起動しない。`--open` に行が残っていても、その行を報告する。同じレポートに `--regression` の行が1件でもあれば、`fix` は起動せず、次の「回帰の打ち切り」に従う。子に別のレポートを選ばせない。`--must-fix` が空の REVIEW は解決済みであり、low と info が open でも `review-open` に残さない（low と info は旧レポートにだけ現れる。ichy-review は今は critical / high / medium だけを書く）。残件の蒸留は `ichy-retrospective` が行う。
   - 「指摘に対応して」は重要度に関係なく `fix` を1回だけ起動し、戻ったら止める。周回しない。retro を起動しない。cleanup も足さない。
   - ループとは、`review` → `fix` → 同タイトルの再レビュー（最大3周。前の周より must-fix が減らないとき、または前の周の指摘が must-fix のまま残るときは、周を重ねず打ち切る）である。周の数と打ち切りは PdM が数えず、`review` が戻るたびに `bash <skill-dir>/scripts/loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once> --start <ループを始めた REVIEW> --latest <最新 REVIEW>` の1行で決める。`--start` は、この依頼の初回 `review` が作った REVIEW、または `review-open` の再開ファイルである。`--latest` は `latest-session-file.sh` の出力である。stdout は `next=<fix|retro|stop-regression|stop-question|stop-unclosed|stop-no-progress|stop-max-rounds|stop-not-in-loop>` TAB `round=<n>` TAB `reason=<一行>` である。`next=fix` のときだけ次の `fix` を起動し、`next=retro` のときだけループ出口の `retro` に進む。それ以外は止まり、`reason` を報告に書く（`stop-regression` は下の回帰の打ち切りと arena に従う）。前の周と同じ指摘かどうかは、再レビューが各指摘に書く `- 前回: R-###` 行だけで照合する。番号の文字列が同じでも、`- 前回:` が無ければ別の指摘である。このループを持つのは `実装して`、`レビューして直して`、`review-open` の再開で `--must-fix` が1行以上あってループに入ったあと、およびセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼である。
   - **回帰の打ち切り（原因ベース）**: `review`（初回または再レビュー）のあと、最新 REVIEW に `list-findings.sh <report> --regression` の行が1件以上あれば、まず「arena」の節の発動条件を見る。発動するときは arena を行い、その結果を見てから止めるかどうかを決める。発動しないとき（条件を満たさない、または arena が起動できない）は、そこで周を止める。次の `fix` は起動しない。`retro` も `cleanup` も起動しない。`--must-fix` の件数より先に判定する（regression は数の対象外なので、`--must-fix` が空でも止める）。周の上限（最大3周）と ID の規則より優先する。レポートは `partial` のまま、報告の `残` に regression の ID とタイトルを書いて人に返す。regression が無いときは、以下の従来の規則に従う。
   - ループ出口の判定は `bash <ichy-cleanup-dir>/scripts/review-state.sh <最新 REVIEW>` の1行だけで行う。stdout は `state=<resolved|must-fix|question|regression|unclosed>` TAB `must_fix=<n>` TAB `question=<n>` TAB `regression=<n>` である。出口は `state=resolved` のときだけである。この SKILL.md で「`--must-fix` と `--regression` が両方空」と書いた出口の条件は、すべて `state=resolved` を指す。`state=question` は question が残って止まるときであり、`--must-fix` と `--regression` が両方空でも retro も cleanup もしない（question の行は `list-findings.sh <report> --question` で出す）。`state=regression` は回帰の打ち切り、`state=unclosed` はレポートのコメントかコードフェンスが閉じていない失敗であり、どちらも retro も cleanup もしない。
   - そのループを `list-findings.sh --must-fix` が空で、かつ `--regression` も空で抜けたときだけ、同タイトルで `retro` を1回だけ起動する。初回レビューで既に空で `fix` を0回のときも、ループの手順を終えるので起動する。これは `実装して` と `レビューして直して` とセッション完了の初回 `review` に限る。`review-open` の再開で最初から空のときはループに入らないので retro も cleanup もしない。
   - そのセッションの最新 `*-REVIEW.md` の絶対パスを渡す。最新 `*-REVIEW.md` は `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug>` の1行の出力である（NNN の順で選ぶ。mtime、`ls -t`、再開行のパス、子の要約のパスでは選ばない）。この SKILL.md の「最新 `*-REVIEW.md`」は、すべてこの出力を指す。cleanup の `対象` に SPEC も含めて選ぶときは `--kind any` を付ける。exit 1 は、その slug の REVIEW が無いことである。子に渡す対象は、その絶対パスだけにする。入力レポートもそのパスにする（タスク文は「サブエージェントへのタスク文」）。返った RETRO の絶対パスが実在することを PdM が確認してから成功とする。`retro` が失敗したとき、または RETRO が保存されていないときは失敗として止まる。cleanup に進まない。
   - `実装して`、`レビューして直して`、およびセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼は、上のループ出口の `retro` を1回だけにし、その RETRO の保存を確認してから `cleanup --apply` する。`retro` を2回起動しない。再開状態が `review-open` でも同じである。最新 REVIEW の `list-findings.sh --must-fix` と `--regression` が両方空で、返った RETRO の絶対パスが実在するときだけ cleanup する。must-fix が残るとき、`retro` が失敗したとき、または RETRO が保存されていないときは cleanup しない。件数は再確認しない。ドライランでユーザに戻らない。削除はそのタイトルの SPEC / REVIEW / ASK だけである。RETRO は残す。他タイトルと未解決セッションは消さない。`cleanup --apply` はサブエージェントに渡す。タスク文に「ユーザは削除を承認済み」と明記する。PdM が直接削除しない。この3依頼の `cleanup --apply` では、`対象` にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書き、`入力レポート` は n/a のままである。子はそのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない。`--force` は書かない。
   - その `cleanup --apply` が成功したあとの `ichy-adr` は「ADR」の節に従う。
   - `commit-mode.sh` が `resolved` のときは、`cleanup --apply` を子に渡す直前に対象を控え、その成功（と `ichy-adr`）のあとに「セッション完了のコミット」を1回行う。`振り返り` でも同じである。それ以外の終わり方ではコミットしない。
   - must-fix が残ったまま抜けるとき（`loop-next.sh` が `stop-max-rounds` または `stop-no-progress` を返す）、または regression で止まるときは retro を起動せず cleanup しない。理由を添えて報告して止まる。`ichy-retrospective` は must-fix、question、または regression が残るセッションを対象外としている。理由は、決定が変わりうるので、蒸留が古くなる。
   - question が残って止まるときは、序盤ゲートの1回再起動のあとでも retro も cleanup もしない。
   - 既存 RETRO があるときのスキップや `--force` は `ichy-retrospective` の規則のままである。PdM は `--force` を新たに要求しない。
   - `レビューして` 単独、`仕様だけ先に`、`解決済みを掃除して` は、このループが無いので retro を起動しない。`レビューして` 単独と `仕様だけ先に` は cleanup も足さない。
   - `振り返り` もこのループを持たない。名指しなしの `retro` が返した RETRO の保存を確認したら、ユーザに確認せず、今回 RETRO を作成または追記したタイトルだけ `cleanup --apply` する。ドライランでユーザに戻らない。タイトルの決め方と cleanup 子への渡し方は「サブエージェントへのタスク文」に従う。
6. **報告する**（12行以内）
   - 結論（各役割1〜2行の結果）を先に、そのあと実行した役割と順序、モデルの1行、レポートの絶対パス、残タスク、他の未完了、範囲外、次の判断。ユーザが先に知りたいのは結果である。
   - `振り返り` の報告では、`retro` が skipped にしたタイトル（既存 RETRO が記録済みのため、今回は cleanup しない）と、cleanup が `ASK not done` で残したタイトルを残タスクに挙げる。skipped のタイトルは `RETRO:` 行の `status=skipped` の `slug=` から取る。`ASK not done` のタイトルは、cleanup 子に `cleanup-reviews.sh --porcelain` の `KEEP` 行（`KEEP` TAB `<slug>` TAB `<kind>` TAB `<絶対パス>` TAB `<理由>`）を返させ、理由が `ASK not done` の行の slug 列から取る。ファイル名から slug を切り出さない。skipped のタイトルは選択肢の `振り返り` に出続けるので、`解決済みを掃除して` で消せると案内する。`ASK not done` のタイトルは、ASK を `done` にするか整理するまで消えないと書く。
   - パッチ・指摘本文・子の要約の丸写しはしない。

## 序盤ゲート

序盤ゲートは、子を起動する前に、ユーザへ聞く質問を閉じる。
序盤ゲート（ユーザにしか分からない製品判断）は残す。自分でやるかどうかの難易度判断ではない。
対象は `実装して`、`仕様だけ先に`、`レビューして直して`、`指摘に対応して` だけである。
`レビューして` 単独と `cleanup` では走らない。未完了セッションが `choose` のときは、序盤ゲートを始めない。

判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。
行があるとき、子は question で止めない。
パスなら ASK の回答で閉じる。
`なし` なら `現状維持` で閉じる。
行が無いときだけ、子は質問を1つ返してよい。

レビュータイトルを先に1つ決める。依頼の主題を短く表し、ユーザが指定したらそれを使う。
同じタイトルで `status: done` または `status: ready` の ASK が既にあるときは、序盤ゲートをやり直さない。
候補は `<cwd>/.pistack/sessions/` の `*-ASK.md` である。
`title` がレビュータイトルと同じで、`status` が `done` または `ready` のものを使う。
複数あるときは `number` が最大のものを使う。
この ASK は `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<レビュータイトル>" --status done,ready` の1行（`<status>` TAB `<number>` TAB `<絶対パス>`）で決める。タイトルが同じとは、タイトルから作った slug とファイル名の slug が一致することである（大小文字や記号だけの違いは同じタイトルである）。exit 1 なら該当は無い。PdM はフロントマターを読んで比べない。
その絶対パスを `判断:` に書き、子を起動する。一文は手順で最初の子を起動する直前の1回に出す。この段では出さない。
序盤ゲートは PdM がインラインで実行する。
`ichy-ask` を子のサブエージェントにしない。
子の起動に `ask` を渡さない。
序盤ゲートはサブエージェントにしない。
次の2文は、序盤ゲートのあいだだけに掛かる。ゲートを出たあとの、起動直前の自分実行には掛からない。
PdM はコードを編集しない。REVIEW と SPEC は書かない。
序盤ゲートの ASK ファイルだけは PdM が書く。子はユーザに質問できない。

1. 依頼、README、AGENTS.md、対象の diff またはレポートを読む。読むだけである。
2. ユーザにしか分からない質問だけを一覧にする。読んだファイルが答えていることは聞かない。まだ決まっていない項目は、すべて一覧に入れる。最初の質問より前に、いま分かっている項目で一覧を閉じる。
   - 対象。何を変えるかと、何を変えないか。
   - 完了の観測。自動テストで見る受け入れ基準。
   - 振る舞いが変わる判断。エラー、互換、既存データ。
   - プロダクト判断。欠陥ではないが結果が分かれる選択。画面に出す文言、互換を壊すかどうか、セキュリティ上の選び方。
   - 自動化できない検証を残すかどうか。
   - 禁止。コミット、破壊的変更、範囲外。
3. `指摘に対応して` では、状態が question の既存指摘を一覧に入れる。直すと振る舞いが変わる open の指摘も入れる。
4. 一覧が空なら、ASK ファイルを作らない（ASK の行を選んだときは、この段を使わず、下の「ASK の行を選んだとき」に従う）。タスクの `判断:` は `なし` とする。決まっている事実は `前提:` に書く。事実が無ければ `前提: なし` とする。その後に子を起動する。一文は手順で最初の子を起動する直前の1回に出す。この段では出さない。
5. 一覧が空でなければ、最初の質問より前に ASK を作る。同じ slug で `status: in-progress` の ASK があるときは、新しいファイルは作らず、その ASK に続きを書く。その ASK は `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<レビュータイトル>" --status in-progress` の1行の絶対パスである（複数あるときは `number` が最大のもの）。exit 1 なら新しく作る。`<ichy-ask-dir>` は `skills/ichy-ask` の絶対パスである。プロジェクトルートで実行する。`ichy-ask` のディレクトリへ移動しない。
   - `bash <ichy-ask-dir>/scripts/new-ask-file.sh "<レビュータイトル>"` を、最初の質問より前に実行する。失敗したら質問を始めない。
   - 一覧は、ASK の `## 未解決・追加で聞きたいこと` に書いてから、チャットに1回だけ出して聞く。
   - 1問ずつ聞く。ユーザが「まとめて聞いて」と言ったときだけ、まとめて聞く。
   - 同じ質問を繰り返さない。1問は1回だけ聞き、答えが来るまで待つ。催促のために一覧を出し直さない。
   - 質問に選択肢があるときは、「選択肢の提示」の番号付き箇条書きで出す。選択肢の無い質問は、番号を振らずに聞く。
   - 各回答は、その場で `bash <ichy-ask-dir>/scripts/append-ask-answer.sh` により記録する。番号で答えられたときは、選んだ選択肢の名前を回答として書く。
   - 範囲、振る舞い、受け入れ基準、検証のいずれかを変える追加だけ、一覧に足してから序盤ゲートを出る。それ以外の追加はメモにし、新しい質問にしない。
6. execute、review、fix は、ASK を閉じるまで起動しない。閉じる status は、ゲートのあとに `execute` が SPEC を作るかどうかで決める。
   - 閉じ方は、PdM がゲートの回答の内容で判断する。回答に、このあと `execute` が SPEC にして実装する内容があれば `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready`、無ければ `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status done` を実行し、exit 0 になるまで待つ。`ready` は、ヒアリングを終え、実装を待つ ASK である。`execute` がその ASK から SPEC を作ったときに `done` にする。
   - `実装して` と `仕様だけ先に`（実装に進むゲート）は、通常 `ready` である。`レビューして直して` と `指摘に対応して` は SPEC を作らないので、通常 `done` である。依頼の経路ではなく、回答の内容が決める。
   - どちらにするかが明らかでないとき（pistack を実行しているアプリとして対応すべきことが明らかでないとき）は、ユーザに1問だけ確認する。
   - ユーザが序盤ゲートを打ち切ったら、`bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status abandoned` を実行する。子を起動しない。席を外せる一言も出さない。未回答の項目を報告する。
   - ユーザに質問を戻すのは、この打ち切りと、上の閉じ方の確認だけである。
7. 「任せる」と「現状維持」は回答である。記録する。未回答のまま残さない。
8. ASK を作ったあとの子には、`判断:` にその ASK の絶対パスを渡す。`仕様だけ先に` のあとの `実装して` も、同じ ASK を渡す。序盤ゲートはやり直さない。

ASK の行（タスクメモ）を選んだとき（「選択肢の提示」）は、一覧が空かどうかにかかわらず、その ASK に続きを書く。同じ slug の `status: in-progress` の ASK を使い、新しいファイルは作らない。未回答の項目があるときは、その項目だけを一覧にして1問ずつ聞く（手順5）。全項目が回答済みのときは、手順6に従って回答の内容で `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready` か `--status done` を実行し（通常 `ready`）、exit 0 を確かめ、`判断:` にその ASK の絶対パスを渡して子を起動する（手順6と8）。どちらの場合も、序盤ゲートはやり直さない。
`status: ready` の ASK の行を選んだときは、続きを書かず、質問もしない。`finalize-ask.sh` も実行しない。その ASK の絶対パスを `判断:` に渡して `execute` を起動する（手順8）。

序盤ゲートのあと、PdM はその質問を自分で決めない。
execute が `status: blocked` を返したとき、または review か fix が状態 question を残したときは、同じ子を1回だけ再起動する。
タスクに、停止は禁止であり、ASK の回答か `現状維持` で閉じると書く。
この再起動は、review と fix の周回に数えない。
2回目も止まったら、子の失敗として報告して止まる。ユーザに聞かない。
この再起動では「席を外せる一言」を出さない。ただし、再起動の直前には「委譲の一言」を出す。
利用上限の再起動は、この1回とは別の回数である。手順は「利用上限」。

## 席を外せる一言

判定は、そのセッションで最初に子を起動する直前の1回かどうかである。この節の末尾の例外は、この判定より優先する。
そのセッションで最初に子を起動する直前に、PdM はユーザへ一文を出す。
出すのはその1回だけである。
自分でやるステップそのものでは出さない。自分でやったステップのあとでも、そのセッションで最初に起動する子の直前には出す。
ASK が無い resume、題名の無い `続き`、`choose` の選択後の resume でも、そのセッションで最初に子を起動する直前なら出す。
意味は、これから先は対話が無く、席を外してよい、である。
文言は固定しない。PdM がその場で1文にする。短く書く。
「委譲の一言」と同じタイミングなら、1行にまとめてよい。
最終の12行報告とは別である。12行の報告にこの一文を足さない。

出す依頼の例は、ゲートのあと子を起動する依頼である。
`実装して`、`レビューして直して`、`指摘に対応して`、`仕様だけ先に`、セッション完了まで進めて SPEC / REVIEW / ASK を消す依頼である。
`レビューして直して` の最初の子（`review`）と、`指摘に対応して` の最初の子（`fix`）の直前には出す。

質問一覧が空で ASK ファイルを作らないときも出す。
そのときの `判断:` は `なし` である。
同じタイトルの ASK が既に `status: done` または `status: ready` で、序盤ゲートをやり直さない再開でも、そのセッションで最初に子を起動する直前なら出す。

次は、この判定より優先する明示の例外である。
`レビューして` 単独では出さない。
`解決済みを掃除して` では出さない。
`振り返り` では出さない。
序盤ゲートの打ち切り（`abandoned`）では出さない。子を起動しない。
`choose` の停止そのものでは出さない。
子を起動せずに止まる（`review-open` で最初から `--must-fix` が空のときなど）では出さない。
子の再起動では出さない。
最初の子より後に起動する `review` / `fix` / `retro` / `cleanup` の子の直前には重ねて出さない。

## 委譲の一言

子を起動するたびに、その直前に PdM はユーザへ1文を出す。これは「席を外せる一言」とは別で、回数も出す条件も違う。
対象は `execute` / `review` / `fix` / `retro` / `cleanup` の各子の起動、序盤ゲートの1回の再起動、利用上限の再起動である。再起動の直前にも出す。
最初の子の直前は、先に「席を外せる一言」を出し、続けてこの一文を出す。2文が同じタイミングなら、1行にまとめて短く出してよい。
PdM 自身が行うステップ（子を起動しない）では出さない。打ち切り、`choose` の停止、子を起動せずに止まる場合も出さない。

一文に入れるのは、担当ロール名（`implementer` / `reviewer` / `techlead` / `staff`）、ステップ名（`execute` / `review` / `fix` / `retro` / `cleanup`）、その起動の provider・model・エフォートである。
値は、その起動に実際に渡す値である。報告のモデル行と同じ書式（`<provider>/<model> <effort>`、model が空なら `inherit`、effort が空なら付けない）と、同じ取り方に従う。取り方の正本は `HOSTS.md` の「サブエージェントのモデル表示」の「委譲の一言」である。一覧の値そのものではなく、その起動で選んだモデルとエフォートである。子が自分で書いたモデルは使わない。
文言は固定しない。PdM がその場で1文にする。
この一文は、最終の12行報告には入れない。

## 未完了セッション

対象の指定が無いとき、子を起動する前にこれを実行する。

```bash
bash <ichy-cleanup-dir>/scripts/pick-resume-session.sh
```

`<ichy-cleanup-dir>` は `skills/ichy-cleanup` の絶対パスである。プロジェクトルートで実行する。引数なし、`.pistack`、`.pistack/`、`./.pistack` は `<cwd>/.pistack/sessions` である。ディレクトリは作らない。

stdout は `no open session`、`resume` の1行、`choose` と続く行、または `busy` と続く行である。再開の判定はこのコマンドだけが行う。このコマンドは claim を取得しない。

`no open session` は、未完了が無いときと、ディレクトリが無いときである。このときだけ、未コミットの変更に戻る。`.pistack/` は、その対象に入れない。

`resume` は続ける1件である。タブのあとが状態、slug、再開ファイルの絶対パスである。依頼が無いときの一覧では、この1件を先頭に、未完了セッションを全件並べる（「選択肢の提示」）。先頭以外の行を選んだときは、`choose` で行を選んだときと同じ続きに入る。未完了が1件なら、作業ツリーが綺麗でも、ファイルが追跡されていても、その1件を再開する。未完了が複数のとき、`resume` は未コミットの差分を持つセッションがそれだけのときである。より新しい綺麗なセッションには切り替えない。その絶対パスを `対象` と `入力レポート` に渡す。他の未完了セッションは、名前を書くためだけに `list-open-sessions.sh` を読む。slug と状態を12行の要約に書く。対象にはしない。起動しない。並列には走らせない。セッションが引用しない変更は、要約に範囲外と書く。対象にしない。範囲外のパスは目で突き合わせず、`bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` の `out` 行（`out` TAB `<パス>`）から書く。`in` 行がそのセッションの変更である。

`choose` は止まる。未コミットの差分がどのセッションにも無いとき、または2件以上のセッションにあるときである。子を起動しない。序盤ゲートを始めない。`振り返り` の例外は手順の1に従う。この停止そのものでは席を外せる一言も出さない。ASK の行を選んだときは、この停止の対象ではなく「選択肢の提示」の規則に従う。最新の行を選ばない。`clean` を既定にしない。質問は1つで、PdM が聞く。選択肢は続く行で、各行は状態、slug、`dirty` または `clean`、絶対パスである。PdM はその行を「選択肢の提示」の番号付き箇条書きで出す。ユーザの番号が、その番号の行のパスを選ぶ。選んだ行は、その状態の `resume` と同じ続きに入る。その続きで最初に子を起動する直前の一文は「席を外せる一言」に従う。

`resume` が `review-open` のときは、そのレポートの `list-findings.sh --regression` を先に見る。1行以上なら回帰の打ち切りとして、`fix` を起動せず、報告の `残` に regression の ID を書いて止まる（retro も cleanup もしない）。そうでなければ、そのレポートの `list-findings.sh --must-fix` を見る。1行以上なら `fix` を起動し、戻ったら同タイトルで再レビューする。このループに入ったあとのループ出口の `retro` と `cleanup --apply` は、手順の5に従う。最初から `--must-fix` が空のときはループに入らず止め、残っている open の行を報告する。retro も cleanup もしない。その REVIEW は解決済みなので、次の再開では `review-open` に出ない。残った low と info は `ichy-retrospective` の対象である。`fix` と再レビューには、再開ファイルの絶対パスを `対象` と `入力レポート` に渡す。ループ出口の `retro` へ渡すのは、再レビュー後の最新 `*-REVIEW.md` の絶対パスだけであり、再開ファイルではない。子に別のレポートを選ばせない。

`resume` が `spec-pending` のときは、SPEC の `status` を読む。新しい SPEC は作らない。

- `draft`、`implementing`、`blocked` は、その SPEC で `execute` を続ける。`blocked` は、序盤ゲートの節の1回だけの再起動に従う。
- `ready` で、題名の無い `実装して` または `続き` なら、その SPEC の Phase 2 を続ける。`レビューして` なら、その SPEC をレビューする。
- `implemented` は、レビューに入り、そのあと fix のループに入る。この再開でループ出口の `retro` を起動するのは、依頼が `実装して`、`レビューして直して`、またはセッション完了まで進めて SPEC / REVIEW / ASK を消す依頼のときだけである。`retro` と `cleanup --apply` の条件は手順の5に従う。

ASK が無い resume と、題名の無い `続き` でも、最初の子を起動する直前の一文は「席を外せる一言」に従う。
`resume` のとき、同じ slug の ASK が `status: done` または `status: ready` なら、序盤ゲートはやり直さない。この再開でも、最初の子を起動する直前の一文は「席を外せる一言」に従う。`status: in-progress` なら、その ASK を続ける。別の ASK は作らない。同じ slug とは、再開行の slug と `*-ASK.md` のファイル名の slug が一致することである。その ASK は `bash <ichy-ask-dir>/scripts/find-ask.sh --slug <slug> --status done,ready` と `find-ask.sh --slug <slug> --status in-progress` の出力で決める（どちらも `number` が最大の1件）。

`busy` は、未完了が1件以上あり、そのすべてを他の実行が保持しているときである。1行目は `busy` だけである。続く各行は `busy`、状態、slug、再開ファイルの絶対パス、`host:owner` をタブでつないだものである。`host` は claim のホスト名、`owner` は claim のセッション ID である。子を起動しない。序盤ゲートを始めない。未コミットの変更には進まない。`振り返り` の例外は手順の1に従う。`no open session` ではない。一部だけが保持されているときは、保持されていないセッションだけを、これまでどおり `resume` と `choose` の対象にする。ASK の行は、保持の有無にかかわらず一覧に出す。選んだときは「選択肢の提示」の `busy` の規則に従う。

claim は `<cwd>/.pistack/claims/<slug>.claim` にある。1つの slug につき1ファイルである。中身は `host`、`owner`（ホストごとのセッション ID。名前は `HOSTS.md` の「セッション ID」に従う。取れなければ空）、`pid`（このコマンドのシェルではなく、生き残っているエージェントの pid。取れなければ空）、`started_at`、`heartbeat_at`（epoch 秒）、`child_running`（`0` または `1`）である。自分のセッション ID が空でなく `owner` と一致するときは自分の claim である。同じホストで `pid` が自分のエージェントと一致するときも自分の claim である。自分の claim は候補から外さない。

別ホスト、または pid を比べられないときは、`heartbeat_at` から TTL 以内なら保持中である。TTL は既定 1800 秒で、`ICHY_CLAIM_TTL_SECONDS` で上書きできる。TTL を過ぎて `child_running` が `0` なら失効であり、奪ってよい。TTL を過ぎても `child_running` が `1` なら保持中のままで、自動では奪わない。同じホストで pid が生きていれば保持中である。pid が死んでいれば `child_running` に関係なく失効である。pid が空、または取れないときは heartbeat の判定に落とす。

実行を始めるとき、再開するセッションまたは新規タイトルの slug を取得する。`choose` と `busy` では取得しない。ただし ASK の行を選んだときは、どの状態でもその slug を取得する（「選択肢の提示」の ASK の行の規則）。`振り返り` では slug を取得しない。`no open session` のあと新しいタイトルで作業を始めるときと、`choose` の答えでパスが決まってから子を起動するときは、その slug を取得する。パスやタイトルの明示指定でも同じである。

```bash
bash <skill-dir>/scripts/session-claim.sh acquire --slug <slug>
bash <skill-dir>/scripts/session-claim.sh acquire --title "<レビュータイトル>"
```

`<skill-dir>` は `ichy-mode` のディレクトリである。再開行、`choose` の行、ASK の行のように slug が出力に書かれているときは `--slug` にその slug を渡す。新しいタイトルで始めるときは `--title` にレビュータイトルを渡し、slug を手で作らない。slug だけが要るとき（同じ slug の ASK や cleanup の `--slug` を探すとき）は `bash <ichy-cleanup-dir>/scripts/session-slug.sh "<レビュータイトル>"` の1行の出力を使う。作成スクリプトのファイル名と claim の名前は、この slug と同じである。失敗したら stdout は `busy` で、終了コードは 0 ではない。子を起動しない。奪って続けるのは `acquire --steal` か、`ICHY_SESSION_STEAL` が `1` のときだけである。そのとき claim は自分のものに置き換わる。

子のプロセスを起動する直前（「委譲の一言」のあと）に `session-claim.sh heartbeat --slug <slug> --child-running 1`、子が戻った直後に `--child-running 0` を実行する。正常終了、エラー、および EXIT / INT / TERM では `session-claim.sh release --slug <slug>` で解放する。1つのシェルで包むときは `session-claim.sh run --slug <slug> -- <command>` が、取得から EXIT / INT / TERM での解放までを行う。`cleanup` ステップを子に渡す直前に、slug を持っているときだけ `session-claim.sh release --slug <slug>` を実行し、そのステップの間は claim を持たない。`振り返り` は slug を持たないので heartbeat も release もしない。削除対象は完了済みセッションなので、作業中の保護は不要。このステップでは heartbeat しない。子が戻ったあと、その slug は取り直さない。

## 標準パターン

どの行でも、その前に「origin の取得」が成功している。取得が失敗したとき、または作業ツリーを既定ブランチへ合わせられないときは、その行へ進まない。子は起動しない。

| 依頼 | 動かす順序 | ゲート |
| --- | --- | --- |
| レビューして | `review` | 終了する。残件と重要度を返す。序盤ゲートは走らない |
| 指摘に対応して（既存レポート） | 序盤ゲート → レポート特定 → `fix` | `fix` が返ったら終了する。周回しない。question で止めない |
| レビューして直して | 序盤ゲート → `review` → `fix` → `review`（同タイトル）→ `retro` → `cleanup --apply` | `list-findings.sh --must-fix` と `--regression` が両方空で抜けたら同タイトルで `retro` を1回だけ起動する。RETRO の保存を確認してから、そのタイトルだけ `cleanup --apply` する。初回レビューで既に空で `fix` を0回のときも起動する。must-fix が残るとき、または regression があるときは retro も cleanup もしない。空でなければ最大3周。旧レポートが `superseded` か確認する（`latest-session-file.sh` が新しいレポートを返す）。question で止めない。question が残って止まるときも retro も cleanup もしない |
| 実装して（新機能・初回実装） | 序盤ゲート → `execute` → `review` → `fix` → `review`（同タイトル）→ `retro` → `cleanup --apply` | 序盤ゲートを終えてから子を起動する。question で止めない。`list-findings.sh --must-fix` と `--regression` が両方空で抜けたら同タイトルで `retro` を1回だけ起動する。RETRO の保存を確認してから、そのタイトルだけ `cleanup --apply` する。初回レビューで既に空で `fix` を0回のときも起動する。must-fix が残るとき、または regression があるときは retro も cleanup もしない。question が残って止まるときも retro も cleanup もしない。最大3周 |
| セッション完了まで進め、蒸留して SPEC / REVIEW / ASK を消す | 序盤ゲート → `execute` → `review` → `fix` → `review`（同タイトル）→ `retro` → `cleanup --apply` | 実装完了を依頼されたときだけ。ループ出口の `retro` を1回だけにし、`retro` を2回起動しない。最新 REVIEW の `list-findings.sh --must-fix` と `--regression` が両方空なら、そのセッションの最新 `*-REVIEW.md` の絶対パスだけを `retro` に渡す。入力レポートもそのパスである。RETRO の保存を確認してから cleanup する。削除はそのタイトルのセッションだけである。`retro` が失敗したら cleanup しない。件数は再確認しない。must-fix が残るとき、または regression があるときは cleanup しない。最大3周 |
| 仕様だけ先に | 序盤ゲート → `execute`（仕様のみ）→ `review` | 実装の `execute` は同じ ASK を `判断:` に渡す。序盤ゲートはやり直さない。SPEC のパスも引き継ぐ |
| 解決済みを掃除して | `cleanup`（ドライラン）→ ユーザ確認 → `cleanup --apply` | 削除件数をユーザに確認してから apply する。PdM が直接削除しない。序盤ゲートは走らない |
| 振り返り | `retro`（名指しなし、タイトルは `振り返り`、slug は取得しない）→ `cleanup --apply`（今回 RETRO を作成または追記したタイトルだけ） | 序盤ゲートは走らない。対象が0件なら `0 sessions` を報告し cleanup しない。`retro` が失敗したとき、または RETRO が保存されていないときは cleanup しない。保存を確認したら、ユーザに確認せず apply する。ドライランでユーザに戻らない。削除対象は、今回の `retro` が RETRO を作成（created）または追記（appended）したタイトルだけである。そのタイトルが無ければ cleanup しない。skipped と failed のタイトル、他タイトル、未解決セッション、`done` でない ASK が残るセッションは消さない。RETRO は残す。PdM が直接削除しない |

- 既存レポートは明示の対象を優先する。名指しが無ければ `pick-resume-session.sh` の `resume` の絶対パスである。`review-open` のパスを `fix` と再レビューに渡す。子に別のレポートを選ばせない。
- `ichy-cleanup` のドライランは PdM が直接叩いてよい（読み取りのみ）。`--apply` は必ずサブエージェントに渡し、タスク文に「ユーザは削除を承認済み」と明記する（子は非対話で確認できないため）。
- 実装完了を依頼されたときだけ、表の「セッション完了まで進め、蒸留して SPEC / REVIEW / ASK を消す」に入る。実装完了とは、同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言うことである。
- `実装して`、`レビューして直して`、セッション完了のループ出口の `retro`、`cleanup --apply`、`ichy-adr`、「セッション完了のコミット」は、手順の5に従う。
- その `cleanup --apply` で同じセッションの ASK も消える。ASK は RETRO に蒸留済みのものだけがセッションと一緒に消える。

## arena

回帰（`regression`）で周を止める前に、候補を並列に実装させ、1回だけ判定して統合する。参考元は pstack の arena（Frame / Fan out / Cross-judge / Pick / Graft / Verify）。候補と判定者はホストの一覧から取る。arena 専用の設定行は作らない。

- **発動**: `review`（初回または再レビュー）の最新 REVIEW に `--regression` が1件以上ある周。PdM がタスク内容から最初から arena を指示してもよい（その場合は、最初の `execute` のあとの回帰の周で行うのと同じ手順を、新規実装に対して行う）。
- **不発**（人に返して止める）: `arena.sh pick-judge` が exit 3（reviewer の幅に入った要素が無い、またはその中に親と別 provider が無い）、または `arena.sh prepare` が exit 1（一覧が2件未満、または implementer の幅に入った要素が2件未満）。このときは従来どおり回帰で止める。
- **手順**（PdM が順に実行する。`<skill-dir>` はこのスキル）:
  0. judge の元を決める。`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range reviewer` が `apply=yes` なら、一覧の各要素にラベルを付けて `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter --role reviewer --entries "<一覧>" --label "<要素>=<ラベル>" ...` を実行する。stderr が `strength-range: mode=in-range` のときだけ、その出力をカンマでつないだ列を `<judge-from>` とする。`mode=nearest`（範囲内が1件も無い）やスクリプトが 0 以外のときは、`<judge-from>` を空にして `--judge-from ""` を渡す（`arena.sh` は空の列を exit 3 にする。一覧全体には戻らない）。`--judge-from` を省いて一覧全体から選ぶのは `apply=no`（基準が無い）ときだけである。`bash <skill-dir>/scripts/arena.sh pick-judge [--judge-from "<judge-from>"]`。exit 3 なら ARENA も worktree も作らず、回帰で人に返して止める。
  1. `bash <skill-dir>/scripts/new-arena-file.sh --session <同じ slug の最新 SPEC か REVIEW の絶対パス>`。出力は ARENA の絶対パス。
  2. `bash <skill-dir>/scripts/arena.sh prepare --cwd <cwd> [--judge-from "<judge-from>"] [--pick "<要素>,<要素>[,<要素>]"]`。候補は一覧を implementer の幅で絞った最大3件である。幅の外の要素で件数を埋めない。`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range implementer` が `apply=yes` なら、一覧の各要素にラベルを付けて `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter --role implementer --entries "<一覧>" --label "<要素>=<ラベル>" ...` を実行する（`--count` は付けない。`--count` は範囲内が足りないと幅の外で埋める）。stderr が `strength-range: mode=in-range` のときだけ、その出力の先頭3件を候補の起点にする。`mode=nearest`（範囲内が1件も無い）やスクリプトが 0 以外のときは `--pick ""`（空。exit 1 で不発）を渡す。候補の選び方は子起動と同じサブスク優先に従う。起点にサブスクと payg の要素が混ざるときだけ（課金種別の決め方は `HOSTS.md`）、payg の要素を、一覧の残りにある同程度の強さで implementer の幅に入るサブスクの要素に入れ替える。その順で `--pick` に渡す（件数は2件以上 `min(3, 一覧の件数)` 以下。起点が1件なら1件のまま渡し、`prepare` が exit 1 で不発にする）。`apply=yes` で強さの判断が付かない要素は、ラベルを付けずに `filter` に渡す（範囲内として残る）。課金種別の判断が付かないときは、起点を入れ替えずにそのまま `--pick` に渡す。一覧を読めないときは `--pick ""`（空。exit 1 で不発）を渡す。`--pick` を省いて一覧の先頭3件を使うのは、`apply=no` のときと、渡す列が一覧の先頭3件と完全に一致するときだけである。`--judge-from` は手順 0 と同じ列を渡す。`arena.sh prepare` は `--parent` を付けないとき（`HOSTS.md` の arena 手順）だけ `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。前置も `--parent` も無いと親の slug が決まらず exit 3 になる。judge は親と別 provider が優先で、`prepare` が選んだ judge を run dir に残し、手順 6 がそれを使う。`run=<dir>` を出す（候補の worktree とブランチを作る。作る前に候補の列と judge を確かめる）。exit 1 なら、ARENA の `status: running` を `status: skipped` に書き換えて、回帰で人に返して止める（候補は無いので finish は不要）。
  3. `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh frame --run <dir> --arena <ARENA> --title <タイトル> --review <REVIEW>`。techlead が1回、ルーブリック（3〜6項目）を ARENA の `## Frame` に書く。モデルは、通常の子の起動と同じく一覧を techlead の幅で絞って選んだ1件を、この1回だけ渡す（一覧が無ければ渡さない）。段は、この起動の判断で選んだ値を渡す。渡さなければ `arena.sh` が開始時エフォート（`baseline_effort=`。`xhigh` / `max` は `high`）を使う。モデルと段の渡し方は `HOSTS.md` の「arena」の節に従う。
  4. `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh fanout --run <dir> --arena <ARENA> --spec <SPEC> --judgement <なし または ASK の絶対パス> [--efforts "<段>,<段>[,<段>]"]`。候補（手順 2 で決めた最大3件。`--pick` が無ければ一覧の先頭から）を並列に起動し、全部が終わるまで待つ。`--efforts` は候補の順に、候補ごとに判断した段を並べる（判断が付かない候補は空にする）。空の候補と `--efforts` を省いたときは開始時エフォートを使い、上限 `high` を掛ける。候補ごとの `status` が出る。**候補の1件でも `status` が 0 でないとき（exit 非0 を含む）は、6 と 7 を行わず、`collect`（5）と `finish`（8）だけ行って、回帰で人に返して止める**（FR-015: 候補が揃わない）。
  5. `bash <skill-dir>/scripts/arena.sh collect --run <dir>`。候補ごとの変更を `c<n>.patch` に書く（HEAD ではなく、prepare で記録したベース commit との差分。候補がコミットしても取りこぼさない）。
  6. `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh judge --run <dir> --arena <ARENA> --title <タイトル>`。モデルは `prepare` が残した judge である（PdM は渡さない）。段は手順 3 と同じ。親と別 provider の reviewer が1回、採点と base の推薦を ARENA の `## ジャッジ` に書く（REVIEW は作らない）。
  7. `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh graft --run <dir> --arena <ARENA> --spec <SPEC> --title <タイトル>`。モデルは一覧を implementer の幅で絞って選んだ1件を、この1回だけ渡す（一覧が無ければ渡さない）。段は手順 3 と同じ。implementer が1回、統合役として主作業ツリーで候補の良い部分を寄せ集める。結果は未コミットの変更として残り、統合ノートは `## 統合`、検証は `## 検証と残回帰` に書く。
  8. `bash <skill-dir>/scripts/arena.sh finish --run <dir> --arena <ARENA>`。候補の diff stat とパッチを ARENA の `## 候補差分` に記録し、候補の worktree とブランチを消す。手順の途中で失敗したときも、候補が残らないように `finish` を最後に実行する。
  9. 同じタイトルで `review`（再レビュー）。
- **ホスト**: 候補の列、judge の選び方、子の起動の仕方はホストごとに違う。`HOSTS.md` の「arena」の節に従う。子を起動する手順 3〜7 は、そこに書かれた手順に置き換わる（0 と 2 には `--parent` を足す）。起動しないホストでは arena を始めず、回帰で人に返す。
- **子の扱い**: arena の子（frame / judge / graft / 候補）も、起動の直前に「委譲の一言」を出す。エフォートは起動ごとの判断に従う（判断が付かないときは開始時エフォート）。子は RETRO / REVIEW / SPEC を作らない。成果物は各子の指示した節と、主作業ツリーの変更だけである。
- **結果**:
  - 再レビューの `--regression` が0件のとき、通常ループに戻る（`--must-fix` の規則と retro / cleanup は従来どおり）。
  - 1件以上残るとき、REVIEW は `partial` のまま、regression は残したまま、regression の ID とタイトルを残に書いて人に返して止める。retro も cleanup も起動しない。ARENA は残る（統合ノートと候補差分の記録）。
- **コミット**: arena はコミットもプッシュもしない。`pr` と `resolved` のときの扱いは、arena のあとの通常の完了処理に従う。
- **ループの回数**: arena は1つの周の regression に対して1回だけ行う。arena のあとの再レビューで回帰が残れば、人に返す（同じ周で2回目の arena はしない）。

## サブエージェントへのタスク文（テンプレート）

子は現在の会話を見られない。次を必ず埋めて自己完結させる。

```text
目的: <このサブエージェントで達成すること>
判断: <ゲートを通したときだけ。ASK の絶対パス、または なし。レビューしてと cleanup では行ごと書かない>
前提: <リポと依頼から決まっている事実。無ければなし>
作業ディレクトリ: <repo の絶対パス>
対象: <ファイル / diff / PR / 文書。名指しが無ければ未完了セッション。無ければ未コミット変更。実装して、レビューして直して、およびセッション完了の cleanup --apply では、そのセッションの最新 *-REVIEW.md または SPEC の絶対パス。振り返りの retro は 名指しなし（list-retro-targets.sh の TARGET 行）。振り返りの cleanup は 名指しなし（今回 RETRO を作成または追記したタイトルの slug。--slug で絞る）>
仕様書: <execute / review で対象にする SPEC の絶対パス。無ければ n/a>
レビュータイトル: <固定のタイトル。再開でも再レビューでも変えない。振り返りは 振り返り>
入力レポート: <fix、review-open の再レビュー、またはループ出口の retro で、そのセッションの最新 *-REVIEW.md の絶対パス。それ以外の review / cleanup、および振り返りの retro は n/a>
今回の範囲: <例: critical と high のみ / 指摘 R-001〜R-004 / 全件>
制約: `scripts/commit-mode.sh` が `none` または `resolved` ならコミット・プッシュしない（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットは除く）。`pr` なら変更をプルリクエストにする。範囲外を変更しない。<ユーザ指定があれば転記>
返すもの: SKILL.md の「要約」形式（12行以内）と、作成/更新したレポートの絶対パス
```

- このプロセスは非対話である。`判断:` の行があるとき、子は question で止めない。値が ASK の絶対パスならその回答で閉じる。値が `なし` なら `現状維持` で閉じる。
- `判断:` の行が無いときだけ、ユーザに聞きたいことを1つにまとめ、実行を止めて最終メッセージに question として返す。
- 再レビューでは「前回のレポート `<path>` の各 R-### が解消したかを確認し、同タイトルで新しいレポートを `new-review-file.sh --supersede-previous` で作る」と明示する。前回レポートが `superseded` になったかは、`latest-session-file.sh --slug <slug>` が新しいレポートを返すことで確かめる。
- `fix` にはレポートのパスを必ず渡す。渡さないと子が別レポートを選ぶことがある。
- ループ出口の `retro` では、対象と入力レポートに、そのセッションの最新 `*-REVIEW.md` の絶対パスだけを書く。「ユーザは削除を承認済み」とは書かない。`--force` は書かない。
- `実装して`、`レビューして直して`、およびセッション完了の `cleanup --apply` のタスク文は、手順の5のとおり、「ユーザは削除を承認済み」と明記し、`対象` にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書き、`入力レポート` は n/a とする。`--force` は書かない。
- `振り返り` の `retro` では、`レビュータイトル` は `振り返り`、`対象` は `名指しなし（list-retro-targets.sh の TARGET 行）`、`入力レポート` は n/a とする。slug は取得しない。`返すもの` には、`RETRO:` 行ごとにその状態（created / appended / skipped / failed）を添えると書く。
- `振り返り` の `cleanup --apply` のタイトルは、`retro` が created または appended として返し、PdM が実在を確認した RETRO の frontmatter `slug` である。1件も無ければ cleanup を起動しない。`対象` は `名指しなし（今回 RETRO を作成または追記したタイトルの slug: <slug>, ...）` とし、タスク文に「ユーザは削除を承認済み」と明記する。子は slug ごとに `--slug <slug>` を付けて `cleanup-reviews.sh --apply --slug <slug> ...` を1回実行する。引数なしの `cleanup-reviews.sh --apply` は使わない。削除対象はそのタイトルだけである。skipped と failed のタイトル、他タイトル、未解決セッション、`done` でない ASK が残るセッションは消さない。RETRO は残す。ドライランでユーザに戻らない。`--force` は書かない。 この slug は手で読まない。`retro` が返した `RETRO:` 行（`new-retro-file.sh --porcelain` の行）を stdin に渡して `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended` を実行し、その stdout の slug（1行1件）だけを使う（`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パス）。このコマンドが RETRO の実在とフロントマターの `slug` を確かめ、skipped を外す。exit 1 なら cleanup を起動しない。
- cleanup 子のタスク文の制約には、`scripts/commit-mode.sh` が `none` または `resolved` でも、削除に成功した追跡ファイルのコミットは ichy-cleanup の仕様どおり行う、と書く。この削除コミットは PdM のコミットではない。PdM のコミットは原則のとおりである。
- `resolved` のとき、子のタスク文に「セッション完了のコミット」を書かない。子にそのコミットをさせない。

## 利用上限

子が利用上限で終了したとき、一覧が設定されていれば、PdM が同じ一覧から次の候補を1つ選んで同じ子を再起動する。利用上限とは、終了コードが 5 で、かつ stderr に `dispatch: usage limit` があるときだけである。終了コードが 5 でもその行が無ければ、子の失敗であり、再起動しない。検出、候補、選出は HOSTS.md の「利用上限」を見る。候補は一覧から失敗したモデルを除いたもので、最後は暗黙の inherit（親の継承）である。代替でも、価格で同程度と判定される候補のうちサブスクを先に採る。この判定は選出のスクリプトが行い、PdM は課金種別を自分で判定しない。強さの幅も代替に適用する。そのロールの `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>` が `apply=yes` なら、PdM は一覧の各要素（`inherit` を含めてよい）に基準から見たラベルを付け、`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select ...` を呼び、`select` に `--strength "<要素>=<ラベル>"` を要素ごとに付ける。範囲外の候補はスクリプトが飛ばし、範囲内で採れる候補が無いときは、範囲外の候補を基準点に近い順に試して（距離が同じ候補はまとめ、その中でサブスクを先に採る）、範囲外でも選んで起動を続ける。

一覧が未設定なら何もしない。終了は通常の子の失敗として扱う。

選出に渡す `--resolved-*` は親の provider と model である。inherit の解決値は、明示の provider と model を付けない再起動で実際に選ばれる provider と model であり、常に親である（ロールのモデル設定は無い）。`--failed-*` は、失敗した起動に実際に渡した provider と model である。空のときは、この解決値を失敗したモデルとして扱う。解決した provider と model が失敗モデルと両方一致するときは、再起動しない。その組がこの起動列で既に失敗しているとき（state か `--exclude` で除外済み）も、再起動しない。

再起動は候補ごとに1回である。選出が 0 以外を返したときは再起動しない。4 は候補なしの正常な停止である。1、2、3 は失敗であり、stderr を報告して止まる。列を尽きたときも、それ以上再起動しない。子の失敗として報告して止まる。

この回数は、序盤ゲートの「同じ子を1回だけ再起動」とは別である。そちらの回数は消費しない。序盤ゲートの再起動も、この回数を消費しない。

review と fix の最大3周には数えない。

この再起動では席を外せる一言を出さない。ただし、再起動の直前には「委譲の一言」を出す。その一文の値は、再起動に実際に渡した値である。

モデル行と `残` の書き方は「報告フォーマット」に従う。

未知のモデルは対象外である。payg の一時的なレート制限（`429` / `rate limit` / `too many requests` 単体）は対象外である。サブスク provider のアカウント／プラン上限のレート文言は終端であり、`dispatch: subscription-rate-limit` があるときは `select` に `--subscription-rate-limit` を付ける。

## 失敗時

終了コードの意味は `HOSTS.md` を見る。

| 症状 | PdM の対応 |
| --- | --- |
| origin の取得が exit 0 でない | 子を起動しない。作業ツリーは動かさない。stderr の1行を報告する |
| 前提不足（子を起動できない） | **PdM がこのプロセスで代行しない**。環境を直すかユーザに返す |
| ネスト起動 | PdM の呼び方が誤り。1段だけに直す |
| タイムアウト | 部分的なレポートを確認し、再実行するかユーザに判断を返す |
| 利用上限 | stderr に `dispatch: usage limit` があるときだけ「利用上限」に従う。行が無ければ再起動しない。一覧が無ければ通常の失敗として止まる。勝手にモデルを選ばない |
| その他 | 子の stderr tail を1〜3行に要約して報告。勝手にリトライを繰り返さない |

- 前提不足（exit 3、ワーカー定義が揃わない）で子を起動できないときの代行禁止は、起動直前の難易度判断ではない。軽いステップでも、子を起動できないときは自分でやらない。
- 子が「レポートを作れなかった」「検証できなかった」と言ったら、失敗として扱う。要約の文言だけで成功にしない。
- `execute` が `status: blocked` を返したら、`review` と `fix` に進まない。質問をユーザに返さない。序盤ゲートの節どおり、同じ子を1回だけ再起動する。2回目も `blocked` なら、子の失敗として報告して止まる。

## やらないこと

- 起動直前に自分でやるかの判断（手順の3）に反すること。「席を外せる一言」の節に反して出すこと。ドライランだけの cleanup を、`cleanup --apply` を自分で行うことに読み替えること。自分でやるときにコミットまたはプッシュをすること。
- 前提不足で子を起動できないとき（exit 3、ワーカー定義が揃わない）に、このプロセスで代行すること。それは難易度判断ではない。
- 選択肢付きの質問を、番号付き箇条書き以外の形（ホスト固有のダイアログや、番号の無い文章だけ）で聞くこと。候補が2つ以上あるのに、`次` の行や報告の中で `〜なら A、〜なら B` のように散文で並べること。依頼が無いときに、一覧に出していない依頼を PdM が選ぶこと（ユーザが自由記述で書いた依頼を受けることは含まない）。
- 序盤ゲート（ユーザにしか分からない製品判断）を、自分でやるかどうかの判断で飛ばすこと。ループの起動条件（must-fix、retro、cleanup）を変えること。
- 「ADR」の節の外で ADR を更新すること。
- ADR との乖離をユーザへの報告で終えること。
- origin の取得が exit 0 でないあとに子を起動すること。合わせられない作業ツリーを動かすこと。
- ワーカーに origin を取得させること。分岐したブランチのコミットを捨てて先端に合わせること。
- `ichy-ask` を子として起動すること。子の起動に `ask` を渡すこと。
- 子を起動する直前の「委譲の一言」を省くこと。子を起動しないステップで「委譲の一言」を出すこと。委譲の一言に一覧の値をそのまま書くこと、子が自分で書いたモデルを書くこと。
- サブエージェントの出力をそのまま貼る、レポートを読まずに「完了」と言う。
- 子の代わりにテストスイートや検証コマンドを実行して、子の完了を確かめること。子の検証が足りないときに PdM が代行すること。
- レビュータイトルを途中で変える（セッションが分裂し、`superseded` と採番が壊れる）。
- 無限ループ。`commit-mode.sh` が `none` または `resolved` のときの依頼なしの `git commit` / `git push`（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットと、`resolved` の「セッション完了のコミット」は除く）。`pr` のときに、差分があるのにプルリクエストを作らせないこと。ユーザ確認なしの `cleanup --apply` を、手順の5と `振り返り`（「サブエージェントへのタスク文」）の条件の外で行わせること。`振り返り` の `cleanup --apply` を引数なし（完了済みの全タイトル）で実行させること。PdM が直接削除すること。
- `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` の手順をこのスキルに写して再実装すること（各 SKILL.md が正）。
- 「セッション完了のコミット」の条件を満たさないときにコミットすること。`out` 行のパスや他タイトルの変更をそのコミットに含めること。`--no-verify` を使うこと。`resolved` でプッシュやプルリクエストをすること。そのコミットを子にさせること。
- `busy` のセッションを再開して子を起動すること。`--steal` でも `ICHY_SESSION_STEAL=1` でもないのに、他の実行の claim を奪うこと。

## 報告フォーマット

```text
## ichy-mode
- 依頼: <1行>
- 結果: <各役割1行。must-fix 件数・残 open・question・regression の件数>
- 実行: review → fix → review
- モデル: <role>=<provider>/<model> <effort> / <role>=<provider>/<model> <effort>
- レポート: /abs/path/to/report.md
- 残: <なし / 項目>
- 他: <他の未完了セッション。無ければなし>
- 範囲外: <セッションが引用していない変更。無ければなし>
- 次: <実装して、仕様だけ先に、レビューして直して、指摘に対応して、はなし。序盤ゲートを打ち切ったとき、または同じ子が2回止まったときだけ、その内容。候補が2つ以上あるときは、この行に候補を書かず、何を決めるかだけを1行で書いて、下に番号付きの一覧を置く。無ければなし>
```

- `次` で選択肢付きの判断を求めるときは、「選択肢の提示」の番号付き箇条書きにする。`次` の行には何を決めるかを1行で書き、その下に番号付きの一覧と、番号で答えられること、自由記述も受け付けることの1行を続ける。番号の無い箇条書きで選択肢を並べない。この一覧は12行の数に入れない。選択肢の無い判断は、番号を振らずに書く。
- `次` の行に候補の依頼を散文で並べない。`蒸留して掃除するなら 振り返り、削除だけなら 解決済みを掃除して を実行してください` のような、条件と候補の組を1行に書かない。候補が2つ以上あるときは、`次` の行は何を決めるかだけにし、候補の依頼は下の番号付きの一覧にだけ書く。
- 順序は「依頼 → 結果 → 実行」である。結論を先に読ませ、経過（何を何回動かしたか）はそのあとに置く。
- 「モデル」は専用の1行である。結果の行に付けない。起動した役割だけを、起動した順に ` / ` でつなぐ。
- 各値は `<provider>/<model> <effort>` である。model が空なら `inherit` とし、effort があれば空白で続ける。provider が空で model があるときは `inherit/<model>` とする。effort が空なら付けない。
- 子が自分で書いたモデルは使わない。書くのは一覧の値ではなく、その起動に実際に渡した値である。値の取り方は HOSTS.md を見る。
- 利用上限で代替して再起動したときは、`残` にその事実を1行書く。その行のモデルは、再起動に実際に渡した値である。
- `結果` の最後に、「セッション完了のコミット」の結果を `コミット=<短いハッシュ 件名 / なし（理由）>` として書く。`resolved` 以外、条件を満たさないとき、差分が無いときは `なし` と理由を書く。失敗したときは `なし` とし、`残` に1行書く。
- テストと検証の結果は、そのステップの子の要約から引く。PdM が実行したようには書かない。
