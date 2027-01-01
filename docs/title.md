# タイトルの表示

pi と Claude Code / Cursor がターミナルタイトルを書く仕組み。内部の設計であり、利用者向けの README には置かない。

## slug

slug は、`ichy-mode` がセッションの最初の claim を取ると決まる。

- 決まった slug は、claim の解放、完了、圧縮のあとも残す。同じセッションで別の slug の claim を取るか、その claim を更新（heartbeat）すると差し替える。ほかのセッションが実行中で取得に失敗した slug には替えない
- slug は `session-claim.sh` が、実行したディレクトリの `.pistack/tmp/titles/<harness>-<session id>` に書く。タイトルの側は、自分のセッション ID のファイルだけを読む。所有者が自分でないファイルと symlink は読まず、制御文字は落とす。セッションの終了時に自分のファイルを消す。強制終了では残るが、名前がセッションごとに違うので、ほかの端末には影響しない
- 1つのセッションが複数のディレクトリで claim を取ったとき、タイトルには最後に取得か heartbeat した slug が出る。ただし、探すのは作業ディレクトリ（pi では起動したディレクトリ）とその上位だけなので、`(cd <別の場所> && session-claim.sh ...)` のように、そこを通らずに取った slug は出ない
- 次のときは slug が出ず、決まるまでの形式のままになる
  - claim を取らない依頼（振り返りなど）
  - 環境変数からハーネスのセッションを1つに決められないとき。pi のツールが `PI_SESSION_ID` を渡さない構成、`CLAUDE_CODE_SESSION_ID` の無い Claude Code、複数のハーネスのセッション ID が残っていてどれか分からない環境が当たる
- Claude Code と Cursor は、claim の取得の次に来る親の hook で slug に替わる。通常は、取得したツールの直後である
- `--steal` でセッションを引き継がれた元の端末は、次の claim を取るまで同じ slug を出し続ける

## pi

`extensions/pistack-title.ts` は、直近に実行した pistack スキルと、そのセッションのモデルをターミナルのウィンドウタイトルに出す。スキル名とモデルは実行が終わっても戻さない。例外は ichy-mode がサブエージェントを動かしている間だけで、その間はサブエージェントのスキル名とモデルに差し替え、サブエージェントが終わると親の直近スキルとモデルに戻す。

- 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ。スキルがリンクされていないセッションでは出ない
- モデルは `ctx.model` の provider / id と `ctx.thinkingLevel` から `<provider>/<model> <effort>` に組む。thinking level が空なら `<provider>/<model>` だけで、末尾に空白は残さない。model が無い、または provider / id が空のときは `<base> · <skill>` のままにする。制御文字は落としてから入れる。`/model` と Ctrl+P（`model_select`）、思考レベルの変更（`thinking_level_select`）はその場で書き直す
- pi が展開する `/skill:<name>` を送ったとき（run が始まってから出すので、認証エラーなどで実行されなかった入力では出ない）と、モデルがその `SKILL.md` の read に成功したとき（暗黙起動）に出す。失敗した read では出ない
- エージェントが落ち着いても（`agent_settled`）タイトルは戻さず、直近のスキル名とモデルを出したままにする。先頭の記号だけ `✓`（質問で終わった run なら `?`）に変わる。複数ターミナルで review と fix を交互に回っても、どのターミナルがどの段階だったかを見分けられる。run を開始するたびに直近のスキル名とモデルを `●`（自律走行中の再試行では `▶` のまま）で書き直す（tmux の `rename-window` など外部がタイトルを変えても次の run で戻る）。別の pistack スキルが始まるか、`/reload` / セッション切替で拡張が作り直されるまで残る。UI があり stdout が TTY のとき、プロセスで最初の `session_start` でタイトルスタックへ `CSI 22 t` を1回だけ書き、終了時（`session_shutdown` の reason が `quit`）は pi の既定タイトルを書き、プロセスの `exit` で `CSI 23 t` を1回だけ書く（pi は `session_shutdown` のあとにも既定タイトルを書くため）。対応する端末では pi の起動前のタイトルに戻る。異常終了ではその場では戻らないが、同じ端末での次の起動（pi か Claude Code / Cursor）が前のタイトルに戻してから積む。対応しない端末ではシーケンスは無視され、終了時に書いた既定タイトルが残る。`/reload` やセッション切替では積み直さず、`quit` 以外では戻さない。TTY でないときと UI が無いときはシーケンスを書かない
- `/name` はその場で（`session_info_changed`）付け直す。セッション切替・`/reload` は新しい拡張インスタンスになるので付け直し不要
- 「実行中」は `/skill:` 起動と `SKILL.md` の read による近似なので、モデルが説明のために `SKILL.md` を読んだだけでも出て、そのまま残る
- slug が決まるまでの接頭辞は pi の既定タイトルを複製している（`π - <session> - <dir>`）。slug が決まると、`/name` の名前も含めて slug に替わる。リブランド配布（`piConfig.name` あり）では接頭辞が pi と異なり、スキル実行中のタイトルだけ `π - ...` になる
- `ichy-mode` が起動するサブエージェントの pi は `--mode text`（UI なし）でタイトルを触らない。親は、サブエージェントの実行中だけタイトルをサブエージェントのスキル名とモデルに差し替え、先頭は `▶`（ダイアログの表示中は `?`、中断の前から残っているサブエージェントは、次の run でも `●`）にする。サブエージェントが終わると ichy-mode に戻す。戻るタイトルには、その時点の親のモデルも付く。戻ったときの記号は、親がまだ run 中なら `▶`、`agent_settled` のあとなら `✓` か `?` である。overlay の途中で別の pistack スキルが active になっていれば、戻る先はそのスキルである。サブエージェントの値は状態ファイル経由で、サブエージェントの終了時にそのファイルは消える。書式と仕組みは変えない。サブエージェントの overlay が出ている間は、親のモデル付きタイトルより overlay が優先される。強制終了で残ったファイルは、dispatch が書いた期限（`--timeout` + 60秒）を過ぎると無視する（期限の無いファイルは更新から6時間）。直近のスキル名とモデルを残す方針は、この差し替えには使わない
- 不要なら `~/.pi/agent/extensions/pistack-title.ts` のリンクを外す（`./scripts/link.sh --unlink` はスキルも外すので `rm ~/.pi/agent/extensions/pistack-title.ts`）

## Claude Code / Cursor

`hooks/pistack-title.mjs` は、同じ形式のタイトルを hooks から `/dev/tty` へ OSC 0 で書く。slug が決まるまでの接頭辞は Claude Code でも Cursor でも `CC` で、slug が決まると `CC - <dir>` が slug に替わる。

- スキル名は、`/skill-<name>` か `/<name>` の送信、`Skill` ツール、`skills/<name>/SKILL.md` の read で決める。対象はこのリポジトリの `skills/` にあるスキルだけ。サブエージェントの中の hook（入力に `agent_id` がある）はスキル名と slug を変えない。pistack のスキルがまだ出ていないセッションではタイトルを書かない
- モデルは Claude Code では `anthropic/<model> <effort>`。model は hook 入力の `model`、無ければ `ANTHROPIC_MODEL`。effort は hook 入力の `effort.level`、無ければ `CLAUDE_EFFORT`、次に `CLAUDE_CODE_EFFORT_LEVEL`。`CLAUDE_CODE_USE_BEDROCK` / `CLAUDE_CODE_USE_VERTEX` なら provider は `bedrock` / `vertex`。Cursor は `cursor/<model>` で effort は付けない。model が分からなければスキル名だけにする。制御文字は落としてから入れる
- Claude Code は自分でもタイトルを書き、hook のタイトルを上書きする。そのため `scripts/link.sh`（`hook-config.mjs install --host claude`）は、hook の登録と一緒に `~/.claude/settings.json` の `env` へ `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` を入れ、Claude Code 自身のタイトル書き込みを止める。`env` の他のキーは残し、2回実行しても変わらない。Cursor の hooks.json には入れない
- `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` はユーザ設定に入るので、pistack のスキルを使わない Claude Code のセッションでは、タイトルが出なくなる。Claude Code 自身は書かず、hook も pistack のスキルが出るまで書かないためである
- `Agent`（`Task`）が pistack のサブエージェントなら、起動前から、その呼び出しが終わるまで `▶ <接頭辞> - <dir> · <スキル名> <model>`（slug が決まったあとは `▶ <slug> · <スキル名> <model>`）を出す。pistack のサブエージェントとみなすのは、`subagent_type` が組み込みの汎用（`general-purpose` / `generalPurpose`、または省略）で、プロンプトの先頭が `Read <SKILL.md のパス> before anything else.` であり、そのパスがこのリポジトリの `skills/<name>/SKILL.md` を指すときである。スキル名はこのパスから取る。ほかの用途の汎用サブエージェントでは出さない。`subagent_type` がスキル名そのもの（定義を配布していた旧版のセッション）のときも出す。model は `Agent` に渡した slug、省略したときは `inherit`。終わると親の直近スキルとモデルに戻る。同期の呼び出しは PostToolUse で消す。バックグラウンド起動（Claude Code は PostToolUse の `tool_response` が `isAsync: true` または `status: async_launched`、または `tool_input.run_in_background: true`）のときは PostToolUse で消さず、`SubagentStop` で `agent_id` が一致するサブエージェントを消す。`SubagentStop` も `scripts/link.sh`（`hook-config.mjs install --host claude`）が登録する。`agent_id` を記録できていない起動待ちは、同じ `agent_type` のものを1つ消す（汎用の種別は用途を区別できないので、ほかの汎用サブエージェントが先に終わると、この表示が早く消えることがある）。Stop と次のプロンプト送信では同期のサブエージェントの残りだけ消し、バックグラウンドのサブエージェントは `SubagentStop` まで残す。6時間を過ぎたものは無視する
- 裏のシェルなどが動いたままターンが終わったとき（Claude Code の Stop の入力の `background_tasks` が空でないとき）は実行中の記号（自律走行中なら `▶`、それ以外は `●`）のままにする。ただし、残りがシェルだけで質問で終わったときは `?` にする。終わると Claude Code が自動で再開し、そのターンの Stop で `✓`（質問で終われば `?`）になる。裏のタスクを手で止めて再開が無いときは、次の hook までその記号が残る。開発サーバーのように動き続けるものがある間も、質問で終わらない限り同じである。Cursor の入力にはこの欄が無いので、裏のタスクが残っていても Stop で `✓` か `?` になる
- SessionStart（`source` が `clear` / `compact` 以外）で `CSI 22 t`、SessionEnd（`reason` が `clear` 以外）で `CSI 23 t` を書く。対応する端末では起動前のタイトルに戻る。Claude Code は SessionEnd の hook を短い時間で打ち切るので、登録には `timeout`（5秒）を付ける。強制終了（SIGKILL）ではその場では戻らないが、同じ端末での次の起動が前のタイトルに戻してから積む
- Claude Code の非対話の起動（`claude -p` と Agent SDK。`CLAUDE_CODE_ENTRYPOINT` が `sdk-` で始まり、`CLAUDE_CODE_SESSION_ATTENDED` が `1` でない）ではタイトルを触らない。対話のセッションの中から起動すると、親の端末のタイトルを崩すためである
- `TMUX` があれば、生のシーケンスに加えて tmux のパススルー（`ESC P tmux; ... ESC \`）でも書く。tmux 3.3 以降では `set -g allow-passthrough on` が要る。`STY`（screen）なら DCS で包んで書く
- hook は stdout に何も書かず、常に exit 0 で終わる。`/dev/tty` を開けない（Claude Code の hook は制御端末を持たない）ときは、祖先プロセスが持つ端末へ書く。探すのは自分と祖先のうち端末を持つ最初のプロセスだけで、それより遠い祖先へは登らない（Linux は `/proc/<pid>/fd/0,1,2` の `/dev/pts/N`、/proc が無い環境は `ps -A -o pid=,ppid=,tty=` を1回実行して `/dev/ttysNNN`。Linux の VT `/dev/ttyN` は対象外）。書き込み先は文字デバイスで所有者が自分のものだけ。端末がどこにも無い（IDE、CI）ときは何もしない。`PISTACK_TITLE_TTY` があれば常にそれを優先する。状態は `${TMPDIR:-/tmp}/pistack-hook-title-<harness>-<session id>` に置き、所有者が自分でないファイルは読まない
- IDE を端末から起動すると、IDE の中の hook が起動元の端末のタイトルを書き換えることがある。IDE がその端末を制御端末か標準入出力として持ち続けるときに起きる。hook からは端末で動く CLI と区別できないので、防いでいない。避けるには、アプリの一覧や Dock から起動するか、Linux では `setsid -f cursor . </dev/null >/dev/null 2>&1` のように端末から切り離して起動する。代わりのプロセスで確かめた動作で、実際の IDE では確認していない
- 不要なら `node scripts/hook-config.mjs uninstall --host claude --file ~/.claude/settings.json`（Cursor は `--host cursor --file ~/.cursor/hooks.json`）で登録と、`env` の `CLAUDE_CODE_DISABLE_TERMINAL_TITLE`（値が `"1"` のときだけ）を外す。`./scripts/link.sh --unlink` も同じ。自分で入れた `"1"` も外れる。install は既存の値（`"0"` など）も `"1"` で上書きし、uninstall で元の値には戻らない
