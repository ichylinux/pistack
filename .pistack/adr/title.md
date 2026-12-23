---
genre: "pistack タイトル拡張"
slug: "title"
---

# pistack タイトル拡張

## ADR-003 子のタイトル値は状態ファイル経由にし、子の実行中だけ表示する

- id: ADR-003
- status: accepted
- source: subagent-model-display D-002
- 背景: 拡張は bash の出力を解析できない。dispatch の stderr を読む案は成立しない。
- 決定: `dispatch.sh` が状態ファイル（skill / label / 期限）を書き、拡張が読む。これは ichy-mode の子の値を出すときだけである。子の終了時に削除し、タイトルを親の直近のスキルとモデルに戻す。`--dry-run` では書かない。子の失敗・タイムアウト・シグナルでも消す。
- 理由: ファイルなら拡張から読める。寿命を子の実行中に限れば、終了後に古い表示が残らない。
- 影響: 状態ファイルは `/tmp/pistack-subagent-title-<key>`。書き込みは一時ファイル + rename にする。親のタイトルの値は状態ファイルを使わず ctx から組む（ADR-008）。

## ADR-006 制御文字を落とし、所有者が自分でないファイルは読まない

- id: ADR-006
- status: accepted
- source: subagent-model-display D-005
- 背景: 状態ファイルのパスはリポジトリ実パスとセッション id から推測でき、同一マシンの別ユーザーが先に作れる。sticky bit は削除を防ぐが作成は防がない。
- 決定: タイトルに使う前に制御文字を落とす。所有者が自分でないファイルは読まない。書き込みは一時ファイル + rename にする。
- 理由: タイトルに任意の制御シーケンスを差し込ませない。
- 影響: 拒否経路（所有者違い）と許可経路の両方をテストで固定する。

## ADR-008 タイトルに出すモデルは、すべての pistack スキルで親の ctx から組む

- id: ADR-008
- status: accepted
- source: タイトルにモデルを表示 D-001
- 背景: モデルが出るのは ichy-mode が子を起動している間の overlay だけで、PdM がインラインで走らせる ichy-adr などは `<base> · <skill>` のままだった。対象を ichy-adr に絞ると、同じ仕組みの他のスキルに同じ不満が残る。
- 決定: タイトル組み立てを `skillTitle(ctx, skill)` に集約し、`apply()` と `endOverlay()` の両方から通す。対象スキルを列挙して分けない。
- 理由: ASK の回答（確定）が「今タイトルに出ているスキル全部」。子を持つ／持たないで分けると経路が2本になる。
- 影響: 拡張の変更は1関数の追加と2呼び出しに収まる。テストは `makeCtx` に `model` / `thinkingLevel` を足すだけで既存ケースを書き換えずに済む。

## ADR-009 タイトルのモデルは、子の overlay と同じ provider/model effort で書く

- id: ADR-009
- status: accepted
- source: タイトルにモデルを表示 D-002
- 背景: 子と親で書式が揃うと、タイトルを見ただけで同じ規則で読める。
- 決定: `ctx.model.provider` / `ctx.model.id` と `ctx.thinkingLevel` から組む。`thinkingLevel` が空なら `<provider>/<model>` だけにし、末尾に空白を残さない。
- 理由: ASK の回答（確定）が子の overlay と同一書式。effort を別トークンに分けない。
- 影響: 期待文字列が README とテストに固定される。effort の有無で文字列が変わるので、末尾空白の検査が要る。

## ADR-010 モデルは実行が落ち着いた後も直近の値を残す

- id: ADR-010
- status: accepted
- source: タイトルにモデルを表示 D-003
- 背景: 既存方針が「直近のスキル名を settle 後も残す」であり、複数ターミナルでどの段階かをタイトルで見分ける目的がある。
- 決定: `agent_settled` ではタイトルを戻さない。run を開始するたびにスキル名とモデルを書き直す。
- 理由: ASK の回答（確定）が「スキル名と同じく settle 後も残す」。モデルだけ run 中に限定すると、同じタイトルの意味が段階で変わる。
- 影響: 既存断言（settle 後も同じ文字列）の意味を変えない。モデルが変わったときは `model_select` 側で追随する。

## ADR-011 /model と思考レベルの変更は、その場でタイトルへ反映する

- id: ADR-011
- status: accepted
- source: タイトルにモデルを表示 D-004
- 背景: モデル切替はセッションのモデルをその場で変え、`ctx.model` と `ctx.thinkingLevel` は即時に新しい値になる。次のターンまで待つ理由がない。
- 決定: `model_select` と `thinking_level_select` のハンドラで `remember(ctx)` のあと `apply(ctx)` を呼ぶ。overlay が出ている間は既存の overlay 優先をそのまま通す。
- 理由: ASK の回答（確定）が「即時更新」。`apply()` を共有すれば overlay の分岐を二重に持たない。
- 影響: ハンドラが2つ増える。pi はモデル切替時に思考レベル更新と `model_select` を続けて emit するため、/model 1回で同じ文字列を2回 `setTitle` しうる（未対応の low 指摘として残る）。

## ADR-012 親タイトルでは、モデルが欠けたら inherit を出さずスキル名だけにする

- id: ADR-012
- status: accepted
- source: タイトルにモデルを表示 D-005
- 背景: 子の overlay のラベルは model 欠落を `inherit` と表すが、親タイトルで `inherit` と出すと「どのモデルか不明」が「親を継承」に見える。
- 決定: `ctx.model` が無い、または provider / id が空（sanitize 後を含む）のときは `<base> · <skill>` にフォールバックする。親用の `parentModelLabel` を子用の `model_display_label()` と別に持つ。
- 理由: SPEC のスコープで、子の書式・仕組みは変えないと決めている。親と子で欠落時の表現を共有すると、子側の変更が親に波及する。
- 影響: モデルを渡さない既存ケースの期待がそのまま通る。`dispatch.sh` は触らない。

## ADR-013 モデルは保存せず、描画のたびに ctx から読む

- id: ADR-013
- status: accepted
- source: タイトルにモデルを表示 D-006
- 背景: `model_select` の `event.model` だけを保存する案は、settle 後も `ctx` が正であるという受け入れ基準とずれる。
- 決定: `parentModelLabel(ctx)` が呼び出し時に `ctx.model` / `ctx.thinkingLevel` を読み、状態を持たない。
- 理由: pi の `ctx.model` / `ctx.thinkingLevel` は呼び出し時解決の getter なので、イベントをまたいだ複製は不要。SPEC でこの代替案を却下済み。
- 影響: `agent_settled` や overlay 解除の時点で最新のモデルが出る。モデル変更を自前で追跡する状態が増えない。

## ADR-014 タイトルの sanitize は C0 と DEL を落とし、C1 と双方向制御は落とさない

- id: ADR-014
- status: accepted
- source: タイトルにモデルを表示 D-007
- 背景: タイトルに入る文字列の出所が、状態ファイル（他ユーザーが先に作れる）に加えて `ctx.model` / `ctx.thinkingLevel`（pi のモデルレジストリ由来）にも増えた。
- 決定: provider / id / effort に既存の `sanitize`（C0 と DEL を落とし、前後空白を除く）を通す。C1（`\u009b` を含む）や U+202E は落とさない。
- 理由: SPEC の要件が「既存の `sanitize` と同じ扱い」と明記している。値の出所はローカル設定で、子のラベルと同じ露出であり、レビューでも攻撃面は実質増えていないと判断された。
- 影響: 実装は仕様どおりで、レビューでは info（現状維持）として残った。将来 C1 まで落とすなら、子ラベルと共通の1か所で変える。

## ADR-015 スキル付きタイトルの先頭に ●（実行中）/ ✓（入力待ち）を置く

- id: ADR-015
- status: accepted
- source: タイトルの状態表示 D-001
- 背景: タイトルは <base> · <skill> <provider>/<model> <effort> で、タブでは末尾が切れる。agent_settled 後もスキル名とモデルを残す方針（ADR-010）のため、実行中と入力待ちが同じ文字列になっていた。
- 決定: スキル付きタイトルの先頭に U+25CF ●（run 中）または U+2713 ✓（settled）を置き、直後に ASCII 空白1つ。本体の組み立て（base / スキル名 / 親モデル / overlay の子ラベル）は変えない。
- 理由: タブで切られない先頭に置く必要がある（末尾配置は却下）。記号の種類は好みでしか決められないためユーザに確認し、● / ✓ が選ばれた。
- 影響: 拡張本体・回帰テスト・README の表示例が対象。記号は定数化し、既存の sanitize（C0 と DEL）の対象と結果、状態ファイルの形式、tick の stat / read 回数は変えない。 記号の意味は ADR-030 で変わり、`✓` は完了、`?` が質問待ちである。

## ADR-016 完了と入力待ちは分けず、settled は一律 ✓ にする

- id: ADR-016
- status: superseded
- superseded-by: ADR-030
- source: タイトルの状態表示 D-002
- 背景: pi の agent_settled は完了と入力待ちの両方で発火する。分けるには「最後が ? か」のような近似判定が要る。
- 決定: settled は一律 ✓ とし、意味は「あなたの番」に寄せる。aborted な run の settle も ✓。
- 理由: 近似判定の複雑さと誤判定を避ける。ユーザの回答も「分けない」だった。
- 影響: run 状態は agent_start で真、agent_settled で偽の1フラグで足りる。agentRunning を false に戻す経路が1つに絞られ、aborted の取りこぼしだけが退行リスクになる。

## ADR-017 通知・ベル・OSC を足さず、タイトルだけで知らせる

- id: ADR-017
- status: accepted
- source: タイトルの状態表示 D-003
- 背景: ターミナルを最小化するとタイトルも見えないため、通知の要否はユーザにしか決められない。
- 決定: タイトルだけ。OS 通知、ベル、OSC 777 / 99、Windows toast を足さない。
- 理由: ユーザの回答が「タイトルだけ。通知もベルも足さない」だった。
- 影響: 依存追加なし。拡張は ctx.hasUI と ctx.ui.setTitle の範囲に留まり、要件として固定できる。

## ADR-020 終了時は「pi 起動前のタイトル」へ戻す（端末のタイトルスタックを push / pop する）

- id: ADR-020
- status: accepted
- source: pi終了時のタイトル復元 D-001
- 背景: pi 1.8.0 は起動時に OSC 0 でタイトルを書き、終了時は戻さない。拡張の `session_shutdown` も pi の既定タイトル `π - <dir>` を書くため、終了後もそれが残っていた。端末は alacritty で、`CSI 22 t` / `CSI 23 t` によるタイトルスタックに対応している。
- 決定: プロセスで最初の `session_start` で `CSI 22 t` を1回書き、`quit` の `session_shutdown` で既定タイトルを `setTitle` したあと `CSI 23 t` を1回書く。
- 理由: ユーザ判断（起動前のタイトルへ戻す、を選択）。空タイトルや固定文字列ではなく、起動前の値をそのまま戻すのが期待に合う。
- 影響: 対応端末では起動前の文字列に戻る。復元は端末側の実装依存で、ハーネスはバイト列しか検証できない。

## ADR-021 タイトルスタック非対応の端末では何もしない

- id: ADR-021
- status: accepted
- source: pi終了時のタイトル復元 D-002
- 背景: tmux 経由など `CSI 22 t` / `CSI 23 t` を解釈しない端末がありうる。
- 決定: 非対応端末向けの空タイトルや固定の代替文字列は書かない。`quit` 時の既定タイトル `setTitle` だけを残す。
- 理由: ユーザ判断（非対応端末では何もしない、を選択）。「今と同じ `π - <dir>` が残る」を受け入れる方が、端末ごとに違う代替文字列を出すより一貫する。
- 影響: 非対応端末の見え方は変更前と同一。`setTitle` を pop の前に置く順序もこの決定から来ている（pop のあとに書くと、対応端末で戻したタイトルを上書きしてしまう）。

## ADR-022 制御シーケンスは `setTitle` に混ぜず `process.stdout.write` へ単独で書く

- id: ADR-022
- status: accepted
- source: pi終了時のタイトル復元 D-003
- 背景: pi-tui の `setTitle` は OSC 0（`ESC ] 0 ; <title>`）で包んで stdout に書く。
- 決定: `CSI 22 t` / `CSI 23 t` は `ctx.ui.setTitle` ではなく `process.stdout.write` に完全な短いバイト列として1回で書く。タイトル文字列に ESC は混ぜない。
- 理由: `setTitle` に渡すと OSC 0 の中に CSI が入り、タイトル文字列として扱われて機能しない。出口は同じ `process.stdout` なので TUI 描画や終了時のリストアとも競合しない。
- 影響: 生のエスケープはこの2つに限定される（NFR-002）。テストも `setTitle` の引数に ESC が無いことを別途 assert している。

## ADR-024 pop は reason が `quit` のときだけ、既定タイトルの `setTitle` のあとに1回

- id: ADR-024
- status: accepted
- source: pi終了時のタイトル復元 D-005
- 背景: `session_shutdown` の reason は `quit` | `reload` | `new` | `resume` | `fork`。
- 決定: `quit` 以外では pop しない。`quit` でもプロセス内で1回まで。`setTitle(既定タイトル)` を先に行い、そのあとに pop する。
- 理由: `reload` / `new` / `resume` / `fork` ではプロセスが続くので、pop すると 1 対 1 が崩れる。`setTitle` を先にするのは D-002 の非対応端末の見え方を保つため。
- 影響: uncaught exception / fatal runtime error / SIGKILL では `session_shutdown` が出ず、スタックに1段残る。SIGTERM / SIGHUP は pi が graceful shutdown として扱い reason `quit` になるため、復元を試みる。

## ADR-025 UI があり stdout が TTY のときだけシーケンスを書く

- id: ADR-025
- status: accepted
- source: pi終了時のタイトル復元 D-006
- 背景: `--mode text` の子 pi や非対話実行ではタイトルを触らない既存方針がある。
- 決定: `hasUI` が偽、または `process.stdout.isTTY` が偽なら push も pop も書かない。pop 時にも同じ条件を再確認する。
- 理由: 端末でない stdout に制御シーケンスを混ぜると、パイプやログを汚す。`hasUI` が途中で落ちた場合に pop だけ書く事故も防ぐ。
- 影響: 子 pi・CI・リダイレクト時は挙動が変わらない。

## ADR-026 Claude Code / Cursor のタイトルは hooks から /dev/tty へ OSC 0 で書く

- id: ADR-026
- status: accepted
- source: claude-codeのターミナルタイトル D-001
- 背景: pi では `extensions/pistack-title.ts` が直近の pistack スキルとモデルをタイトルに出すが、Claude Code と Cursor では何も出ず、複数ターミナルでどれがどの段階か見分けられなかった。
- 決定: hook スクリプト `hooks/pistack-title.mjs` を1本、Claude Code と Cursor で共有し、イベントごとに `/dev/tty`（テストでは `PISTACK_TITLE_TTY` で差し替え）へ OSC 0 を書く。status line は使わない。
- 理由: Claude Code には pi の拡張 API に当たるものが無い。ユーザが status line ではなく hooks から書く方式を選んだ。
- 影響: `scripts/link.sh` が hook を各ホストの hooks ディレクトリへリンクし、Claude の `settings.json` と Cursor の `hooks.json` に冪等に登録する（`--unlink` は自分の登録だけ外す、node が無ければ `skip:` を1行出して飛ばす）。hook は stdout に何も書かず常に exit 0（Claude の SessionStart / UserPromptSubmit では stdout が文脈に入るため）。

## ADR-027 接頭辞はホストを問わず `CC`、形式は pi と同じ

- id: ADR-027
- status: accepted
- source: claude-codeのターミナルタイトル D-002
- 背景: タイトルの形式と、pi の `π` に当たる接頭辞を決める必要があった。初回実装は Cursor のとき接頭辞を `Cursor` にしていた。
- 決定: `<mark> CC - <dir> · <skill> <label>`。`<mark>` は実行中 `●`、入力待ち `✓`。Cursor でも `CC`。Claude の label は `anthropic|bedrock|vertex/<model> <effort>`、Cursor は `cursor/<model>`（effort は slug に含まれるので付けない）。model が空なら label を付けない。
- 理由: ユーザの回答は「pi と同じ形式で、π の代わりに CC」で、ホストによる使い分けは決めていない。Cursor も対象に含めると答えている。回答に無い区別を実装が足した形になったため、回答どおりに揃えた。
- 影響: README（日英）、hook 冒頭コメント、テストの期待値が `CC` で揃う。 記号の意味は ADR-030 で変わり、`✓` は完了、`?` が質問待ちである。

## ADR-028 サブエージェント実行中は、そのスキル名とモデルを overlay で出す

- id: ADR-028
- status: accepted
- source: claude-codeのターミナルタイトル D-004
- 背景: pi は dispatch の状態ファイルで子を出している。Claude Code / Cursor の子は `Agent`（別名 `Task`）で起動される。
- 決定: `Agent` の起動前に `subagent_type` が pistack スキルなら、同じ `tool_use_id` の終了後まで `<subagent_type> <model>`（model が無ければ `inherit`）を出す。並列なら最後に始まったもの、Stop とプロンプト送信で残りを消し、6時間を過ぎたものは無視する。サブエージェントの中の hook（入力に `agent_id`）はスキル名を変えない。
- 理由: ユーザが「子のスキルとモデルを出す」を選んだ。`inherit` は hosts 文書にある Cursor / Claude Code のモデル表示の書式に合わせた。
- 影響: Cursor の hook 入力のフィールド名（`tool_use_id`、`tool_input.subagent_type` / `model`）は Claude と同じと仮定しており未検証。違っても子の表示が出ないだけで害は無いため現状維持。

## ADR-029 依存は node だけにし、配布は link.sh の経路に乗せる

- id: ADR-029
- status: accepted
- source: claude-codeのターミナルタイトル D-006
- 背景: hook と設定ファイルへの登録を何で書くか。
- 決定: hook と登録スクリプト（`scripts/hook-config.mjs`）は node 18 以上の標準モジュールの `.mjs`（TypeScript stripping を使わない）。
- 理由: bash + jq は jq が必須依存になる。Claude の plugin として配ると link.sh の配布経路（ユーザーディレクトリへのリンク）と別経路になる。
- 影響: リポジトリ外にコピーされた hook（隣に `skills/` が無い）は何もしない。
## ADR-030 質問待ちは `?`、完了は `✓` と分ける

- id: ADR-030
- status: accepted
- source: 質問待ちと完了のマークを分ける D-001
- 背景: 完了と入力待ちを一律 ✓ にしていたため（ADR-016）、完了と思って画面を開いたら質問だった、ということがよく起きた。許可確認やダイアログの間は ● のままで、止まっていることも分からなかった。
- 決定: ユーザの答えや操作を待って止まっている状態（質問、番号付きの選択肢、ツールの許可確認、ホストの質問ダイアログ）を半角の `?` にする。対象は Claude Code、Cursor、pi。記号は、許可確認かダイアログの待ちがある `?`、子の overlay がある `●`、実行中 `●`、直前のターンが質問で終わった `?`、それ以外 `✓` の順で最初に当てはまるものにする。中断された run は `✓` にする。
- 理由: ユーザが見分けられないことを困りごとに挙げ、範囲は「止まっている状態すべて」、記号は `?` / `❓` / `◆` から `?` を選んだ。
- 影響: `✓` の意味は「入力待ち」から「完了」に変わる。記号を先頭に置くこと、本体の形式、接頭辞は変わらない。通知とベルは足さない（ADR-017）。

## ADR-031 質問で終わったかは最後の応答の本文で判定し、ichy-mode の質問の終え方を固定する

- id: ADR-031
- status: accepted
- source: 質問待ちと完了のマークを分ける D-002
- 背景: ターンの終わりのイベントは完了と質問を区別しない。最後の応答の本文は3ホストとも hook か拡張で取れる。
- 決定: 本文の末尾（最後の段落、末尾かその直前の一覧、一覧の直前の1行）に、疑問の文末、番号で答える指示、回答の依頼があれば質問とする。迷う形は `?` に寄せるが、条件付きの定型句は除く。ichy-mode は質問を最後に置き、選択肢があれば `番号で答えてください（自由記述も可）。`、無ければ `？` で終わる疑問文で終える。
- 理由: 本文の判定は通常の会話と他のスキルも対象にでき、古い印の始末が要らない。スクリプトで印を付ける案は実行忘れと ichy-mode 以外に弱く、LLM の判定は毎ターンの時間と費用がかかる。`?` に寄せるのは、質問なのに `✓` になるのが元の困りごとだからである。
- 影響: 判定は近似で、誤ることがある（README に明記）。ichy-mode の質問の書き方が、タイトル表示の契約になる。

## ADR-032 シェルだけが裏に残る質問は `?`、ほかの裏のタスクが残る Stop は `●` にする

- id: ADR-032
- status: accepted
- source: 質問待ちと完了のマークを分ける D-003
- 背景: Claude Code の Stop は、裏のタスクが動いていても来る。残れば一律 `●` にすると、開発サーバーのような終わらないシェルがあるとき、質問で止まっても `●` が続く。
- 決定: Stop の入力の `background_tasks` が、すべて `type: shell` で本文が質問なら `?` にする。シェルだけが残る報告と、子などシェル以外が残る質問は `●` にする。
- 理由: 終わらないシェルは自動の再開を起こさないので、実際には答えを待って止まっている。子が残るときは、終わると自動で再開する。
- 影響: `monitor` など、シェル以外のタスクが残る質問は `●` のままである。Cursor と pi にこの欄は無い。

## ADR-033 Cursor の許可確認と質問ダイアログは検知しない

- id: ADR-033
- status: accepted
- source: 質問待ちと完了のマークを分ける D-005
- 背景: Cursor の hook の一覧には、許可確認や質問ダイアログの表示を知らせるものが無い。
- 決定: Cursor は質問で終わったターンだけを `?` にし、許可確認とダイアログは非対応として README に書く。
- 理由: `preToolUse` や `beforeShellExecution` は確認の要否に関係なく来るので、代わりに使うと許可済みのツールのたびに `?` が出る。
- 影響: Cursor で許可確認に止まっている間は `●` のままである。

## ADR-034 質問の判定は hook と pi 拡張に1つずつ置き、共通のケースで一致を保つ

- id: ADR-034
- status: accepted
- source: 質問待ちと完了のマークを分ける D-006
- 背景: 同じ判定を `.mjs` の hook と `.ts` の拡張の両方で使う。
- 決定: 共通のモジュールに分けず、同じ関数を両方に置く。`test/tooling/title-question-cases.json` を両方に当てて一致を確かめる。
- 理由: hook と拡張は、リポジトリの外にコピーされたら何もせずに終わる契約である。静的な import は読み込みの時点で失敗し、この契約を破る。
- 影響: 判定を変えるときは、両方の関数と共通のケースを同時に直す。

