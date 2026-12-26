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
- 影響: 拡張本体・回帰テスト・README の表示例が対象。記号は定数化し、既存の sanitize（C0 と DEL）の対象と結果、状態ファイルの形式、tick の stat / read 回数は変えない。 記号の意味は ADR-030 で変わり、`✓` は完了、`?` が質問待ちである。 ADR-035 により、自律走行中の実行は `▶` になり、`●` は子を起動していない実行中を指す。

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
- status: superseded
- superseded-by: ADR-049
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
- status: superseded
- superseded-by: ADR-050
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
- 影響: `✓` の意味は「入力待ち」から「完了」に変わる。記号を先頭に置くこと、本体の形式、接頭辞は変わらない。通知とベルは足さない（ADR-017）。 ADR-035 により、順序の「子の overlay がある `●`」と「実行中 `●`」は、自律走行中は `▶` になる。`?` と `✓` は変わらない。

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
- source: 質問待ちと完了のマークを分ける D-003 裏のシェル実行中のタイトル表示 D-001
- 背景: Claude Code の Stop は、裏のタスクが動いていても来る。残れば一律 `●` にすると、開発サーバーのような終わらないシェルがあるとき、質問で止まっても `●` が続く。
- 決定: Stop の入力の `background_tasks` が、すべて `type: shell` で本文が質問なら `?` にする。シェルだけが残る報告と、子などシェル以外が残る質問は `●` にする。
- 理由: 終わらないシェルは自動の再開を起こさないので、実際には答えを待って止まっている。子が残るときは、終わると自動で再開する。
- 影響: `monitor` など、シェル以外のタスクが残る質問は `●` のままである。Cursor と pi にこの欄は無い。 ADR-035 により、この `●` は自律走行中は `▶` になる。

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

## ADR-035 自律走行中の実行の記号を `▶` にし、`●` は子を起動していない実行中に絞る

- id: ADR-035
- status: superseded
- superseded-by: ADR-038
- source: 自律走行中と序盤ゲートのタイトルのマークを分ける D-001
- 背景: 動いている間の記号がどれも `●` で、PdM との調整中（セッショントーク）と、席を外してよい自律走行をタイトルで見分けられなかった。
- 決定: 最初の pistack の子の起動から、ターンが完了または質問で終わるまでを自律走行とし、その間の実行中を `▶`（U+25B6）にする。子と子の間に親が動いている間も含む。依頼の種類は問わない。セッショントーク、通常の会話、pistack 以外の子は `●` のままにする。許可確認とダイアログの `?` は `▶` より優先し、解けたら `▶` に戻る。対象は pi、Claude Code、Cursor。
- 理由: 席を外してよいかをタイトルだけで判断できるようにするため。記号と、どちらの区間を変えるかは好みでしか決められないのでユーザに聞き、`▶` / `◆` / `»` / セッショントークを `○` から「自律走行を `▶`」が選ばれた。「席を外せる一言」が出ない依頼でも、子を起動したら `▶` にすることもユーザが選んだ。
- 影響: ADR-015 と ADR-030 の `●` の意味が「実行中」から「子を起動していない実行中」に狭まり、ADR-030 の「子の overlay がある `●`」は自律走行中は `▶` になる。ADR-032 の、裏のタスクが残る Stop の `●` も、自律走行中は `▶` になる。先頭に記号と空白1つ、本体の形式、通知とベルを足さないこと（ADR-017）は変わらない。README の日英に、4つの記号の状態と利用者の行動の表を置いた（着手後にユーザが追加した要件）。

## ADR-036 Claude Code の自動の再開は、UserPromptSubmit の本文の先頭で見分けて自律走行を続ける

- id: ADR-036
- status: accepted
- source: 自律走行中と序盤ゲートのタイトルのマークを分ける D-002
- 背景: 裏の子の報告などによる自動の再開でも、ユーザの入力と同じ UserPromptSubmit が来る。hook の入力には `prompt` のほかに出どころを示す欄が無い。
- 決定: 本文が `<task-notification>` か `<agent-message`（前置きの1行はあってもよい）で始まれば自動の再開とみなし、自律走行の状態を変えない。ユーザの入力なら、裏の pistack の子が動いているときだけ自律走行とする。Stop は、裏のタスクか子が残れば続け、無ければ終える。シェルだけが残る質問では終える。状態は hook の状態ファイルの真偽値1つで持つ。
- 理由: 「前のターンが終わっていなければ継続」とみなす案は、中断や API エラーを取りこぼすと、ユーザの次の入力まで `▶` になるので却下した。
- 影響: 再開の本文の形が変わると `●` に落ち、次の子の起動で `▶` に戻る。圧縮（`compact`）では自律走行と裏の子の記録を残す。欄の無い旧い状態ファイルは自律走行ではないとみなす。Cursor には残りのタスクの欄が無いので、`stop` で常に終える。

## ADR-037 pi の自律走行は、既存の tick が子の状態ファイルを見つけたときに始める

- id: ADR-037
- status: superseded
- superseded-by: ADR-039
- source: 自律走行中と序盤ゲートのタイトルのマークを分ける D-003
- 背景: pi の拡張が子の起動を知る手段は、`dispatch.sh` の状態ファイルである。
- 決定: run 中に既存の tick（50 ms）が状態ファイルを見つけたら自律走行とし、`agent_settled` で終える。`agent_start` では消さない。bash の出力やコマンドは解析せず、tick の間隔も変えず、`fs.watch` も使わない。
- 理由: 出力を解析しないことは ADR-003 で決めている。コマンドで見ると `--dry-run` との区別も要る。tick の短縮や監視は、即座に失敗する子だけのために常時の負荷か共有ディレクトリの監視を増やす。`agent_start` は再試行と圧縮でも来るので、そこで消すと自律走行を失う。
- 影響: 起動直後に失敗する子（状態ファイルの寿命は実測 17〜61 ms）は見落としうる。その場合は次の子まで `●` が残るだけである。

## ADR-038 自律走行 `▶` は、最初の子の起動か、PdM が自分でやるステップの開始の合図から始める

- id: ADR-038
- status: superseded
- superseded-by: ADR-041
- source: pdmが自分でやるステップでもタイトルを自律走行中にする D-001
- 背景: ADR-035 は自律走行を最初の pistack の子の起動からとしていた。PdM がステップを子に渡さず自分でやる間は `●` のままで、席を外してよいことがタイトルで分からなかった。
- 決定: 自律走行は、最初の pistack の子の起動か、PdM が自分でやるステップの開始の合図から、ターンが完了、質問、中断、API エラーのどれかで終わるまでとし、その間の実行中を `▶`（U+25B6）にする。子と子の間に親が動いている間も含む。依頼の種類は問わない。合図は `skills/ichy-mode/scripts/self-step-start.sh` の実行で、PdM が自分でやると決めた直後、作業の前に行う。セッショントーク中、読むだけの確認、子に渡すステップ、`choose` / `busy` の停止では実行しない。終了の合図は作らない。セッショントーク、通常の会話、pistack 以外の子は `●` のままにする。許可確認とダイアログの `?` は `▶` より優先し、解けたら `▶` に戻る。対象は pi、Claude Code、Cursor。
- 理由: 席を外してよいかをタイトルだけで判断できるようにするため。子を起動しないステップには、子の起動による検知が働かない。合図のコマンドを1つ実行して hook と拡張が検知する方法をユーザが承認した。
- 影響: `●` は「自律走行に入っていない実行中」を指し、ADR-015、ADR-030、ADR-032 の `●` は自律走行中は `▶` になる。合図のスクリプトは出力も副作用も無く、何度実行しても結果は同じである。状態ファイルの形式と hook の登録は変えていない。

## ADR-039 pi の自律走行は、tick が子の状態ファイルを見つけたときか、合図のコマンドの実行で始める

- id: ADR-039
- status: accepted
- source: pdmが自分でやるステップでもタイトルを自律走行中にする D-002
- 背景: pi の拡張は、子の起動を `dispatch.sh` の状態ファイルで知る。ADR-037 は bash の出力もコマンドも解析しないとしていたが、PdM が自分でやるステップには子の状態ファイルが無い。
- 決定: 子の起動は、run 中に既存の tick（50 ms）が状態ファイルを見つけたときに検知する。自分でやるステップは、run 中の `tool_execution_start` の `bash` で `self-step-start.sh` の実行だけを見て検知する。どちらも `agent_settled` で終え、`agent_start` では消さない。bash の出力とほかのコマンドは解析せず、tick の間隔も変えず、`fs.watch` も使わない。
- 理由: 出力を解析しないことは ADR-003 で決めている。子の起動をコマンドで見ると `--dry-run` との区別が要る。`agent_start` は再試行と圧縮でも来るので、そこで消すと自律走行を失う。`tool_call` はハンドラでツールを止めうるので、観測だけの `tool_execution_start` を選んだ。
- 影響: コマンドを解析しない規則の例外は、この合図だけである。tick での stat / read の回数は変わらない。起動直後に失敗する子は見落としうるが、次の子か合図まで `●` が残るだけである。

## ADR-040 開始の合図は、コマンド全体がこのリポジトリの実スクリプトの実行であるときだけ認める

- id: ADR-040
- status: accepted
- source: pdmが自分でやるステップでもタイトルを自律走行中にする D-003
- 背景: hook と拡張は、PdM が実行するすべてのシェルのコマンドを受け取る。スクリプトの名前は `cat` や `grep`、編集のコマンドにも現れる。
- 決定: コマンド全体が `bash <パス>` か `<パス>`（引用符は可）で、実パスがこのリポジトリのスクリプトのときだけ合図とみなす。引数付き、連結、リダイレクト、同名の別ファイル、`agent_id` のあるサブエージェント内の実行は対象にしない。
- 理由: 部分一致では、スクリプトを読んだり編集したりするだけでも `▶` になる。
- 影響: 環境変数の前置、`~` のパス、`cd ... &&` の連結では検知しないので、SKILL.md は絶対パスでの単独の実行を定める。検知の正規表現と関数は hook と拡張に同じ内容で置いたので、変えるときは両方を直す。

## ADR-041 自律走行 `▶` は、最初の子の起動か、PdM が自分でやるステップか ADR のまとめの開始の合図から始める

- id: ADR-041
- status: accepted
- source: adr-のまとめ中も自律走行中の記号にする D-001
- 背景: ADR-038 は、自律走行を最初の pistack の子の起動か、PdM が自分でやるステップの開始の合図からとしていた。ADR のまとめ（`ichy-adr` のインライン実行）は子に渡さず、review や fix のようなステップでもないので、合図を実行する規則が無く、その間は `●` のままだった。ユーザが実画面を見て、`▶` が適切だと指摘した。
- 決定: 自律走行は、最初の pistack の子の起動か、PdM が自分でやるステップか ADR のまとめの開始の合図から、ターンが完了、質問、中断、API エラーのどれかで終わるまでとし、その間の実行中を `▶`（U+25B6）にする。子と子の間に親が動いている間も含む。依頼の種類は問わない。合図は `skills/ichy-mode/scripts/self-step-start.sh` の単独の実行で、PdM が自分でやると決めた直後の作業の前と、`ichy-adr` の最初のコマンドの前（単独の `ADRにまとめる` でも、セッション完了後の更新でも）に行う。セッショントーク中、読むだけの確認、子に渡すステップ、`choose` / `busy` の停止では実行しない。終了の合図は作らない。セッショントーク、通常の会話、pistack 以外の子は `●` のままにする。許可確認とダイアログの `?` は `▶` より優先し、解けたら `▶` に戻る。対象は pi、Claude Code、Cursor。
- 理由: 席を外してよいかをタイトルだけで判断できるようにするため。`ichy-adr` はユーザに確認せず進むので、席を外してよい。hook で `ichy-adr` のスクリプトの実行を検知する案は、合図のスクリプトの単独実行だけを認める ADR-040 と合わず、連結したコマンドの解析も要るので採らなかった。
- 影響: `●` は「自律走行に入っていない実行中」を指し、ADR-015、ADR-030、ADR-032 の `●` は自律走行中は `▶` になる。hook、拡張、状態ファイルの形式、「席を外せる一言」の条件は変わらない。合図のスクリプトは出力も副作用も無く、何度実行しても結果は同じである。

## ADR-042 Claude Code 自身のタイトル書き込みは、link.sh が settings.json の env で止める

- id: ADR-042
- status: accepted
- source: claudecode-のターミナルタイトル修正 D-001 claudecode-のターミナルタイトル修正 D-005
- 背景: hook が動いても、Claude Code がイベントのたびにタイトルを書き戻すので、pistack のタイトルが残らなかった。
- 決定: hook を登録する経路で、`~/.claude/settings.json` の `env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE` を `"1"` にする。既存の値は見ずに上書きし、外すときは `"1"` のときだけ消す。元の値には戻さない。Cursor には入れない。
- 理由: hook の書き直しだけでは、製品側に上書きされる。止めることはユーザが選んだ。元の値の復元は、回答の無い振る舞いを増やす。
- 影響: `env` はすべての Claude Code セッションに効くので、pistack のスキルを使わないセッションでは、タイトルを誰も書かない。利用者が入れた別の値は失われる。

## ADR-043 /dev/tty を開けない hook は、端末を持つ最初の祖先の、自分が所有する端末だけに書く

- id: ADR-043
- status: accepted
- source: claudecode-のターミナルタイトル修正 D-002 claudecode-のターミナルタイトル修正 D-003
- 背景: Claude Code の hook には制御端末が無く、`/dev/tty` を開けない。遠い祖先まで登ると、IDE を起動した端末などまで書き換える。祖先から得たパスは、他人の端末や通常のファイルでもありうる。
- 決定: `PISTACK_TITLE_TTY`、`/dev/tty`、自分と祖先（最大16段）の順に探し、端末を持つ最初のプロセスで止める。候補は `/dev/pts/N` と `/dev/ttysNNN` に限り、文字デバイスで所有者が自分のものだけへ `O_NOCTTY` で書く。どこにも無ければ、何もせず exit 0 で終わる。
- 理由: 遠い祖先へ書くと「端末が無いときは何もしない」が崩れる。hook は誰の権限でも走りうるので、他人の端末へ書かず、制御端末も奪わない。
- 影響: 近い端末が検査に落ちても、遠い端末へは行かない。Linux の VT には書かない。IDE を端末から起動し、IDE がその端末を持ち続ける場合は防げない。

## ADR-044 Claude Code の API エラーで終わったターンは、StopFailure の hook で `?` にする

- id: ADR-044
- status: accepted
- source: claude-code-の-api-エラー後にタイトルの実行中の記号が残るのを直 D-001
- 背景: ターンが API エラーで終わると Stop が来ず、次の hook まで `●` か `▶` が残っていた。
- 決定: `StopFailure` を登録し、実行中と自律走行を終えて `?` にする。次の入力で `●` に戻る。`agent_id` のある `StopFailure` では何も書かない。pi と Cursor は変えない。
- 理由: `▶` は席を外してよいという意味なので、残ると止まったことに気づけない。記号は、質問待ちと区別できないことを承知のうえで、ユーザが `?` を選んだ。
- 影響: リンク済みの環境では `link.sh` の再実行が要る。裏の子が残る間は既存の優先順に従い、子が終わると `?` になる。

## ADR-045 Claude Code の親のターンの状態は、親の hook だけが書く

- id: ADR-045
- status: accepted
- source: claude-code-の-api-エラー後にタイトルの実行中の記号が残るのを直 D-002
- 背景: 子のツール、許可確認、通知も親と同じ「実行中、質問なし」を書いていた。親が API エラーで止まったあとに裏の子が動くと、`?` の記録が消えた。
- 決定: `agent_id` のある hook は、親の状態を書かない。許可確認、通知、MCP の入力要求は、待ちの一覧だけを書く。Cursor の扱いは変えない。
- 理由: 裏の子は、親が止まったあともツールを使う。待ちは確認が出ていることだけを示し、親が動いていることは示さない。待ちから書かなければ、通知に `agent_id` が付くかどうかに結果が左右されない。
- 影響: 中断のあとに裏の子がツールを使っても、子の終了後に `●` ではなく `✓` になる。

## ADR-046 非対話の Claude Code の hook は端末に触らず、SessionEnd の hook には timeout を付ける

- id: ADR-046
- status: accepted
- source: 終了時にターミナルタイトルが戻らない D-001 終了時にターミナルタイトルが戻らない D-002
- 背景: 対話のセッションの中で動く `claude -p` が、親の端末のタイトルを push し、SIGKILL されると戻さなかった。Claude Code は SessionEnd の hook を短い時間で打ち切るので、負荷が高いと pop が出ないこともあった。
- 決定: `CLAUDE_CODE_ENTRYPOINT` が `sdk-` で始まり、`CLAUDE_CODE_SESSION_ATTENDED` が `1` でないとき、hook は端末にも状態ファイルにも書かない。`hook-config.mjs` は SessionEnd の登録にだけ `timeout: 5` を付ける。
- 理由: 非対話の起動は自分の画面を持たない。起動元の env だけで決めると、それを継承した対話の起動でもタイトルが出なくなる。pop を先に書く案は、並行する hook が pop のあとにタイトルを書きうるので採らなかった。
- 影響: `claude -p` を端末で直接動かしたときも、タイトルは出ない。登録済みの環境は `link.sh` の再実行が要る。Claude Code 自身が SIGKILL されたときは戻らない。

## ADR-047 一時ディレクトリの候補探索に fs.watch とキャッシュと1000msの定期再列挙を採用する

- id: ADR-047
- status: accepted
- source: pi-のタイトル拡張が-50ms-ごとに一時ディレクトリを列挙するのをやめる D-001
- 背景: `extensions/pistack-title.ts` の 50ms tick（`refreshOverlay`）が毎 tick 一時ディレクトリ全体を `fs.readdirSync` しており、4422 件のファイルがある状態で 1 セッションあたり 2 秒間に 118〜126ms（1 コアの 5.9〜6.3%）の CPU 時間を消費していた。
- 決定: 拡張インスタンスごとのキャッシュ（`CandidateCache`）を持ち、`fs.watch`（`persistent: false`、`unref()`）で対象接頭辞に一致するイベントを検知して dirty にしたとき、監視開始直後、明示的な更新（`apply`）、および 1000ms ごとの取りこぼし用定期再列挙のときだけ `fs.readdirSync` する。基の状態ファイルは毎回直接 stat し、`fs.watch` の開始失敗・`error` 時は従来の毎 tick 列挙にフォールバックする。
- 理由: ディレクトリの mtime/ctime の変化だけで判定する案は、この環境で連続作成 200 回のうち 195 回で mtimeNs が変わらず新規ファイルを見落とすため不採用。1000ms の固定間隔のみの案は並列子の表示が最大 1 秒遅れるため不採用。`dispatch.sh` 側にポインタファイルを書く案はスコープ外かつ既存の状態ファイル契約を変えるため不採用。`fs.watchFile` は並列子の run id が事前に分からず解決にならないため不採用。
- 影響: 4422 件のファイルがある一時ディレクトリでの CPU 時間が 2 秒間 118〜126ms（5.9〜6.3%）から 15ms（0.77%）、`readdirSync` 回数が 39 回/2秒から 2 回/2秒へ減少（0 件では 11ms）。状態ファイルの形式・`dispatch.sh`・50ms tick 間隔・タイトル表示仕様は変更なし。`session_shutdown` と対象ディレクトリ・base 変更時に watcher を閉じる必要がある。

## ADR-048 明示的な apply ではキャッシュを使わず即座にディレクトリを再列挙する

- id: ADR-048
- status: accepted
- source: pi-のタイトル拡張が-50ms-ごとに一時ディレクトリを列挙するのをやめる D-002
- 背景: `agent_start`、`agent_settled`、`ui_prompt_*` などの明示的な更新直前に状態ファイルが書かれるケースがある。
- 決定: tick（`refreshOverlay`）はキャッシュを使う一方、`apply` からの参照は `fresh` として `fs.watch` の非同期イベント到着を待たずに `fs.readdirSync` で再列挙する。
- 理由: 監視イベントの非同期到着を待つと、状態ファイルを書いた直後に `agent_settled` が来る既存の即時反映動作が壊れるため。
- 影響: 既存の即時反映動作を保ったまま、通常時の tick 費用だけを削減できる。

## ADR-049 pop は reason が `quit` のときだけ予約し、プロセスの `exit` で1回書く

- id: ADR-049
- status: accepted
- source: pi-を-ctrl+d-で終了したときに端末タイトルを戻す D-001
- 背景: pi 1.11.0 / 1.12.0 の `dispose()` は `session_shutdown` のあとに `resetExtensionUI()` から既定タイトルを書き直す。`session_shutdown` の中で書いた `CSI 23 t` はこれに打ち消され、終了後も `π - <dir>` が残っていた（擬似端末で実測）。
- 決定: `quit` の `session_shutdown` では既定タイトルの `setTitle` と予約だけを行い、`process.once("exit")` で `CSI 23 t` をプロセス内で1回だけ書く。`reload` / `new` / `resume` / `fork`、TTY でないとき、UI が無いときは予約しない。`exit` では無効になった ctx に触らず、`process.stdout` だけを見る。
- 理由: pop は pi の最後のタイトル書き込みより後でなければならない。pi は対話終了でもシグナル終了でも `dispose()` のあとに `process.exit` を呼ぶので、`exit` が最後になる。`setTimeout` / `setImmediate` で遅らせる案は順序が保証されないので採らない。`quit` 以外ではプロセスが続くので、pop すると push との 1 対 1 が崩れる。
- 影響: SIGKILL などの異常終了では戻らず、残ったタイトルを次の起動が元のタイトルとして積む。テストはハンドラのあとの既定タイトルの書き込みと ctx の無効化を模して、pop が最後になることを確かめる。実物の pi の終了順は CI では確かめない。

## ADR-050 slug が決まったら、タイトルの接頭辞と dir を slug に替える

- id: ADR-050
- status: accepted
- source: ターミナルタイトルにセッションの-slug-を出す D-001
- 背景: 同じリポジトリの複数の端末で並列に動かすと、`<接頭辞> - <dir>` がどれも同じになり、どの端末がどのセッションを進めているか見分けられない。
- 決定: pi、Claude Code、Cursor とも、slug が決まったあとは `<記号> <slug> · <skill> <model>` にする（例: `▶ login-review · ichy-review opus`）。外すのは接頭辞と dir だけで、pi の `/name` の名前も一緒に外れる。slug が決まるまで（最初の claim の取得まで）と、slug を持たない依頼では、これまでの形式 `<記号> <接頭辞> - <dir> · <skill> <model>` のままにする。このときの接頭辞は、これまでどおり pi が `π`、Claude Code と Cursor が `CC` である。記号、スキル名、モデルの表記は変えない。Claude の model は `anthropic|bedrock|vertex/<model> <effort>`、Cursor は `cursor/<model>` で、空なら付けない。
- 理由: 端末のタブは後ろから切れやすいので、残す項目と位置で見分けやすさが変わる。ユーザは、slug だけ、slug とスキル、今の項目をすべて残す、の3案ではなく、slug、スキル、モデルを残して接頭辞と dir だけを外す形を選んだ。
- 影響: ADR-008、ADR-009、ADR-012 の `<base> · <skill>` は、slug が決まったあとは `<base>` が slug に替わる。モデルの組み立てと、欠けたときの扱いは変わらない。README（日英）、`shared/hosts.md`、冒頭コメント、テストに両方の形式を書いた。

## ADR-051 slug は完了後も残し、別の claim の取得か heartbeat で差し替える

- id: ADR-051
- status: accepted
- source: ターミナルタイトルにセッションの-slug-を出す D-002
- 背景: claim はセッションの終わりに解放される。完了した端末に戻ったとき、どのセッションの完了かも分かる必要がある。
- 決定: 決まった slug は、claim の解放、ターンの完了、圧縮のあとも残す。同じセッションで別の slug の claim を取るか heartbeat したら差し替える。取得に失敗した slug（`busy`）には替えない。
- 理由: 完了した端末がどのセッションのものかを見分けるためで、直近の値を完了後も残す ADR-010 と同じ考え方である。前提として示し、ユーザに異論は無かった。
- 影響: ADR-010 の対象が slug に広がる。`acquire --steal` で引き継がれた元の端末は、次の claim まで同じ slug を出し続ける。

## ADR-052 slug は session-claim.sh がセッション ID ごとのファイルに書き、表示側は自分の ID の分だけを読む

- id: ADR-052
- status: accepted
- source: ターミナルタイトルにセッションの-slug-を出す D-003
- 背景: slug を知っているのは `session-claim.sh` で、表示するのは hook（Claude Code / Cursor）と pi の拡張である。Claude Code の claim は `owner` が空なので、claim の一覧から自分の分を選べない。
- 決定: `acquire`、`run` の取得、`heartbeat` が成功したとき、`session-claim.sh` が slug を `<host>-<id>` のファイルに書く。hook と拡張は、自分のセッション ID のファイルだけを読む。`agent_id` のある hook は読まず、記録済みの親の slug を使う。終了時（`SessionEnd`、pi の `quit`）に消す。書けなくても claim の終了コードと stdout は変えない。
- 理由: シェルが展開を終えた値を書くので、変数、連結、`--title` のどれでも結果が同じになる。コマンドの解析は、展開と slug への変換を再現できない。claim の stdout はリダイレクトで消え、pi の出力を解析しない ADR-003 にも反する。`claim_self_owner` に Claude Code の ID を足すと、claim の保持の判定が変わる。hook の状態ファイルへ直接書くと、hook のロックと JSON の形式を bash でも守る必要がある。
- 影響: claim の形式、`owner`、保持の判定は変わらない。Claude Code と Cursor では、取得の次に来る親の hook で表示が替わる。サブエージェントは親と同じ ID なので、同じ作業ディレクトリで claim を取ると親の slug が替わる（claim を取るのは PdM だけという規則が前提）。強制終了ではファイルが残るが、ほかの端末には影響しない。

## ADR-053 slug ファイルは一時ディレクトリでなく、claim を取った $PWD の .pistack/tmp/titles/ に置く

- id: ADR-053
- status: accepted
- source: ターミナルタイトルにセッションの-slug-を出す D-004
- 背景: 書く側（ツールの中のシェル）と読む側（hook、拡張）は別のプロセスで、同じ場所を見つける必要がある。
- 決定: `<$PWD>/.pistack/tmp/titles/<host>-<id>` に置く。読む側は作業ディレクトリから上へ探し、hook は `CLAUDE_PROJECT_DIR` からも探す。
- 理由: `${TMPDIR:-/tmp}` では、ツールと hook の `TMPDIR` が違うと見つからない。また `CLAUDE_CODE_SESSION_ID` はテストにも引き継がれるので、一時ディレクトリで `session-claim.sh` を動かすテストが、実行者のタイトルを替えてしまう。
- 影響: `.pistack/tmp/` は無視済みなので git には出ない。探索で通らないディレクトリで取った claim の slug は出ない（README に制約として記載）。

## ADR-054 ホストのセッションを1つに決められないときは、slug を書かない

- id: ADR-054
- status: accepted
- source: ターミナルタイトルにセッションの-slug-を出す D-005
- 背景: tmux などが別のセッションの ID を引き継ぎ、env に複数のホストの ID が並ぶことがある。
- 決定: `AI_AGENT` などで1つに決められなければ slug ファイルを書かず、タイトルは slug が決まるまでの形式のままにする。子の起動（`ICHY_MODE_SUBAGENT=1`）と非対話の Claude Code でも書かない。claim の取得は成功させる。
- 理由: env にある ID のすべてに書くと、ほかの端末の slug を替えてしまう。間違えるより、出さないほうを選んだ。非対話の Claude Code では hook が動かず、ファイルを消せない（ADR-046 と同じ条件）。
- 影響: ID を渡さない構成では slug が出ない。タイトル用の ID の決め方は、claim の `owner` とは別の規則になる。

## ADR-055 slug ファイルが複数見つかったら、mtime が一番新しいものを使う

- id: ADR-055
- status: accepted
- source: ターミナルタイトルにセッションの-slug-を出す D-006
- 背景: slug ファイルは claim を取ったディレクトリごとに残る。最初に見つかったものを使う初回の実装では、2つのディレクトリで claim を取ると、hook が古い slug に戻り、pi では上位で取り直した slug が出なかった。
- 決定: hook も pi の拡張も上位まですべて探し、mtime が一番新しいものを使う。hook は採用した mtime を状態の `slugMtime` に残し、それより古いファイルは使わない。終了時は、見つかった自分のファイルをすべて消す。
- 理由: 最後に取得か heartbeat した slug を出すためである。hook は作業ディレクトリが移ると探す範囲も変わるので、mtime の記録が要る。pi は探す起点が固定なので要らない。
- 影響: 無関係な2つのディレクトリで claim を取ると、終了時に片方のファイルが残りうる。

