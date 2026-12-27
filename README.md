日本語 | [English](README.en.md)

# pistack

ichy の Pi / Cursor / Claude Code 用スキルスタック。スキル本体はこのリポジトリで管理する。

## 由来

[poteto](https://github.com/poteto)（Lauren Tan）さんの [pstack](https://github.com/cursor/plugins/tree/main/pstack)（Cursor plugins リポジトリ内）にインスパイアされて始めたもの。

本リポジトリのコードは独自実装である。上流から文面・設計を参考にした箇所は、当該ファイル冒頭に出典（リポジトリ URL と MIT 表示）を書く。上流 pstack のスキルや設計思想は参考にさせてもらうが、上流のコピーではない。

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
```

- 前提: git と sqlite3 3.26.0 以上（テストリソースのロックで使う）
- コマンド: `~/.local/bin/<name>`（`PISTACK_BIN_DIR` で変更可）へ `bin/ichy-durable` をリンクする
- Pi スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>` として登録される。リンクされるのは `ichy-mode`、`ichy-setup` の2つだけで、内部スキルは配布されない
- Pi 拡張: `~/.pi/agent/extensions/<file>.ts`（`PI_EXTENSIONS_DIR` で変更可）。`link.sh` が `extensions/*.ts` / `*.js` を 1 ファイル 1 拡張としてリンクする
- Cursor スキル: `~/.cursor/skills/<name>`（`CURSOR_SKILLS_DIR` で変更可）。リンクされるのは `ichy-mode`、`ichy-setup` の2つだけで、内部スキルは配布されない
- Cursor エージェント: `~/.cursor/agents/<stem>.md`（`CURSOR_AGENTS_DIR` で変更可）。`link.sh` がワーカー5つの `.md` をリンクする
- Claude Code スキル: `~/.claude/skills/<name>`（`CLAUDE_SKILLS_DIR` で変更可）→ `/skill-<name>` として解決される。リンクされるのは `ichy-mode`、`ichy-setup` の2つだけで、内部スキルは配布されない
- Claude Code エージェント: `~/.claude/agents/<stem>.md`（`CLAUDE_AGENTS_DIR` で変更可）。`link.sh` がワーカー5つの `.md` をリンクする
- 配布リンクされるのは `ichy-mode`、`ichy-setup` の2つだけである。内部スキル8つ（`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`）は3ホストともリンクされず、スラッシュ候補に出ない。旧版が作った古い内部スキルのリンクは `./scripts/link.sh`（または `./scripts/link.sh --unlink`）で外れる。子はリポジトリの `skills/<name>/SKILL.md` を絶対パスで読む
- タイトルの hook（Claude Code）: `~/.claude/hooks/pistack-title.mjs`（`CLAUDE_HOOKS_DIR` で変更可）へリンクし、`~/.claude/settings.json`（`CLAUDE_SETTINGS_FILE` で変更可）の `hooks` に登録する
- タイトルの hook（Cursor）: `~/.cursor/hooks/pistack-title.mjs`（`CURSOR_HOOKS_DIR` で変更可）へリンクし、`~/.cursor/hooks.json`（`CURSOR_HOOKS_FILE` で変更可）に登録する
- hook の登録は node で行う。node が無いときは登録を飛ばして警告を出す。登録は何度実行しても1件ずつで、他の hook と設定キーは残す。`--unlink` は自分の登録だけを外す。設定ファイルが JSON として読めないときは書き換えず exit 1
- ホスト差分（呼び出し記法、子の起動方法、Task のパラメータ、モデル解決、ネスト禁止、リンク先）は `shared/hosts.md` が正本。各スキルは同じディレクトリの `HOSTS.md`（symlink）を読む
- Pi への反映には `/reload`（または再起動）が必要。エディタで `/skill:` まで打つと候補に出る。

Cursor 向けの補足:

- `.cursor-plugin` としては配布しない。`link.sh` のユーザーディレクトリリンクだけを配る
- リポジトリ内に `.cursor/skills` と `.cursor/agents` を置かない（clone 先に効かない複製を増やさない）。`link.sh` 後、スキルは `~/.cursor/skills` と `~/.agents/skills` のリンクから読まれる
- Cloud Agents には対応しない（`~/.cursor/agents` を読まないため、ワーカーが見つからない）
- Cursor は `~/.agents/skills` も読む。両方へリンクするとローカルのスキルメニューに同じ名前が 2 回出ることがある。呼び出しは各スキル見出しの通り（Pi は `/skill:<name>`、Cursor は `/ichy-*`）

Claude Code 向けの補足:

- スキルは `~/.claude/skills/<name>` から `/skill-<name>` で呼ぶ（`claude --help` の `--bare` 説明にあるとおり、`/skill-<name>` 形式で解決される）
- ホスト検出は `CLAUDECODE` env で行う。Task + `subagent_type` を持つため、`CLAUDECODE` を見ずに Cursor と判定すると誤認する（順序は `shared/hosts.md`）
- 子の起動は `Agent` ツール（`Task` は 2.1.63 以降の別名）。`subagent_type` は `agents/*.md` の `name`
- ネスト禁止は `agents/*.md` の `disallowedTools: Agent` で機械的に担保する。Cursor はこの未知キーを捨てるので、共有ファイルのままでよい
- Task 呼び出し単位で `model` を渡せる。優先順は `ICHY_MODE_CLAUDE_MODEL` > PdM が `ichy-setup` の `[claude]` の一覧（`claude_pool`）から選んだ slug > 親の継承
- 実機確認済み（2.1.332）: `claude -p` から `Agent` を `subagent_type: ichy-review` / `model: haiku` で1回呼び、子は `NO_NEST`（`Agent` / `Task` を持たず `Read` のみ）を返した。Task 単位の `model` 指定は受理され、`disallowedTools: Agent` は効いている

## pistack スキルの表示

ターミナルのタイトルの先頭の記号で、今の状態と、席を外してよいかが分かる。pi、Claude Code、Cursor で同じである。

| 記号 | 状態 | どうすればよいか |
| --- | --- | --- |
| `●` | 実行中。PdM との調整中か、通常の会話で、自律走行には入っていない | 近くで待つ。このあと質問が来ることがある |
| `▶` | 自律走行中 | 席を外してよい。`?` か `✓` に変わったら戻る |
| `?` | 答えか操作を待って止まっている（質問、許可確認、ダイアログ、Claude Code の API エラー） | 画面を開いて、答えるか操作する |
| `✓` | 完了 | 結果を確認し、次の依頼を送る |

記号の無いタイトルは、pistack のスキルをまだ実行していない。

記号の後ろは、セッションの slug が決まる前と後で変わる。slug は、`ichy-mode` がセッションの最初の claim を取ると決まる。

| 時点 | 形式 |
| --- | --- |
| slug が決まるまで | `<記号> <接頭辞> - <dir> · <skill> <model>` |
| slug が決まったあと | `<記号> <slug> · <skill> <model>` |

- 決まった slug は、claim の解放、完了、圧縮のあとも残す。同じセッションで別の slug の claim を取るか、その claim を更新（heartbeat）すると差し替える。ほかのセッションが実行中で取得に失敗した slug には替えない
- slug は `session-claim.sh` が、実行したディレクトリの `.pistack/tmp/titles/<host>-<session id>` に書く。タイトルの側は、自分のセッション ID のファイルだけを読む。所有者が自分でないファイルと symlink は読まず、制御文字は落とす。セッションの終了時に自分のファイルを消す。強制終了では残るが、名前がセッションごとに違うので、ほかの端末には影響しない
- 1つのセッションが複数のディレクトリで claim を取ったとき、タイトルには最後に取得か heartbeat した slug が出る。ただし、探すのは作業ディレクトリ（pi では起動したディレクトリ）とその上位だけなので、`(cd <別の場所> && session-claim.sh ...)` のように、そこを通らずに取った slug は出ない
- 次のときは slug が出ず、決まるまでの形式のままになる
  - claim を取らない依頼（振り返りなど）
  - 環境変数からホストのセッションを1つに決められないとき。pi のツールが `PI_SESSION_ID` を渡さない構成、`CLAUDE_CODE_SESSION_ID` の無い Claude Code、複数のホストのセッション ID が残っていてどれか分からない環境が当たる
- Claude Code と Cursor は、claim の取得の次に来る親の hook で slug に替わる。通常は、取得したツールの直後である
- `--steal` でセッションを引き継がれた元の端末は、次の claim を取るまで同じ slug を出し続ける

### pi

pi では、直近に実行した pistack スキルと、そのセッションのモデルがターミナルのタイトルに出る。スキル名とモデルは実行が終わっても残る。`ichy-mode` が子を動かしている間だけ、タイトルは子のスキル名とモデルに替わり、子が終わると ichy-mode に戻す。

```text
π - pistack                    # スキル未実行（pi の既定タイトル。拡張は触らない）
● π - pistack · ichy-adr anthropic/claude-sonnet-4-5 high  # セッションの run 中（pistack 以外の run でも同じ。表示は直近のスキル）
✓ π - pistack · ichy-adr anthropic/claude-sonnet-4-5 high  # 完了（スキル名とモデルは残す）
? π - pistack · ichy-mode anthropic/claude-sonnet-4-5 high  # 質問待ち（質問で終わった run と、拡張のダイアログの表示中）
▶ π - pistack · ichy-execute cursor/grok-4.7@500k high  # 自律走行中。ichy-mode の子の実行中（overlay が優先）
▶ π - pistack · ichy-mode anthropic/claude-sonnet-4-5 high  # 自律走行中。子と子の間と、自分でやるステップで親が動いている間
▶ login-review · ichy-execute cursor/grok-4.7@500k high  # slug が決まったあと。子の実行中
✓ login-review · ichy-mode anthropic/claude-sonnet-4-5 high  # slug が決まったあと。完了
```

- 対象はこのリポジトリのスキルだけ。スキルがリンクされていないセッションでは出ない
- `/skill:<name>` を送って実行が始まったとき、またはモデルがそのスキルの説明を読んだときに出る。説明のために読んだだけでも出て、そのまま残る。実行されなかった入力では出ない
- モデルを `/model` や Ctrl+P で切り替えると、タイトルのモデルもその場で変わる。思考レベルを変えたときも同じである
- 終了すると、対応する端末では起動前のタイトルに戻る。対応しない端末では、終了時の既定タイトルが残る。異常終了ではその場では戻らないが、同じ端末での次の起動（pi か Claude Code / Cursor）が前のタイトルに戻してから積む
- `/name` で付けた名前は、slug が決まるまでのタイトルに出る。slug が決まると、その名前も含めて slug に替わる。リブランド配布では、スキル実行中のタイトルだけ `π - ...` になる
- 不要なら `~/.pi/agent/extensions/pistack-title.ts` のリンクを外す（`./scripts/link.sh --unlink` はスキルも外すので `rm ~/.pi/agent/extensions/pistack-title.ts`）

### Claude Code / Cursor

Claude Code と Cursor でも、同じ形式のタイトルが出る。slug が決まるまでの接頭辞はどちらも `CC` で、slug が決まると `CC - <dir>` が slug に替わる。

```text
● CC - pistack · ichy-review anthropic/claude-opus-4-5 high  # run 中
✓ CC - pistack · ichy-review anthropic/claude-opus-4-5 high  # 完了（Stop のあと）
? CC - pistack · ichy-mode anthropic/claude-opus-4-5 high    # 質問待ち（質問か API エラーで終わったターンと、許可確認やダイアログの表示中）
▶ CC - pistack · ichy-execute sonnet                         # 自律走行中。ichy-mode の子（Agent）の実行中
▶ CC - pistack · ichy-mode anthropic/claude-opus-4-5 high    # 自律走行中。子と子の間と、自分でやるステップで親が動いている間
● CC - pistack · ichy-review cursor/gpt-5                    # Cursor
▶ login-review · ichy-review opus                            # slug が決まったあと。子の実行中
✓ login-review · ichy-mode anthropic/claude-opus-4-5 high    # slug が決まったあと。完了
```

- スキルを呼び出したとき、またはそのスキルの説明を読んだときに出る。対象はこのリポジトリのスキルだけ。pistack のスキルがまだ出ていないセッションではタイトルを書かない
- Claude Code のモデルは `anthropic/<model> <effort>`。Cursor は `cursor/<model>` で、effort は付けない。モデルが分からなければスキル名だけにする
- `./scripts/link.sh` は、Claude Code 自身のタイトル書き込みを止める。`CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` はユーザ設定に入るので、pistack のスキルを使わない Claude Code のセッションでは、タイトルが出なくなる
- `ichy-mode` の子が動いている間は、子のスキル名とモデルが出る。終わると親の直近スキルとモデルに戻る。子にモデルを渡さなかったときは `inherit` と出る
- 裏でシェルなどが動いたままターンが終わったときは、実行中の記号のままになる。質問で終わって残りがシェルだけのときは `?` になる。Cursor では、裏のタスクが残っていても完了か質問待ちになる
- 終了すると、対応する端末では起動前のタイトルに戻る。異常終了ではその場では戻らないが、同じ端末での次の起動が前のタイトルに戻してから積む
- `claude -p` など非対話の起動ではタイトルを触らない
- tmux 3.3 以降では `set -g allow-passthrough on` が要る
- IDE を端末から起動すると、IDE の中の hook が起動元の端末のタイトルを書き換えることがある。IDE がその端末を制御端末か標準入出力として持ち続けるときに起きる。hook からは端末で動く CLI と区別できないので、防いでいない。避けるには、アプリの一覧や Dock から起動するか、Linux では `setsid -f cursor . </dev/null >/dev/null 2>&1` のように端末から切り離して起動する。代わりのプロセスで確かめた動作で、実際の IDE では確認していない
- 不要なら `./scripts/link.sh --unlink` で外す。Claude Code では `CLAUDE_CODE_DISABLE_TERMINAL_TITLE` も外れる。自分で入れた `"1"` も外れる。入れるときは既存の値（`"0"` など）も `"1"` で上書きし、外しても元の値には戻らない

## スキル一覧

手順は各 `skills/<name>/SKILL.md` に書く。この一覧には、直接呼べるスキルだけを載せ、何をするかだけを書く。直接の入口は `ichy-mode` と `ichy-setup` である。内部スキルは `ichy-mode` が使うもので、直接は呼ばない。ユーザースキルディレクトリへ配布リンクされるのは `ichy-mode` と `ichy-setup` の2つだけで、内部スキル8つ（`ichy-autonomous` を含む）は3ホストともリンクされずスラッシュ候補に出ない。古いリンクは `./scripts/link.sh`（または `--unlink`）で外れる。

夜間実行の queue（`.pistack/tmp/runs/<id>/queue`）は内部スキル `ichy-autonomous` が作る。チャットからは起動しない。端末で `ichy-durable` を実行すると（queue が無ければ）先にこの対話が開く。対話では複数の依頼や未完了タスクのセッショントークを済ませ、queue を作る。queue ができたときは、対話が終わると同じ `ichy-durable` がそのまま無人の実行に入り、タスクごとに新しい `pi` プロセスで `ichy-mode` を起動し、利用上限の待機と再開をはさみながら進める。

`ichy-durable` の運用オプション（全体は `ichy-durable --help`）:

- `--on-question stop|park`: タスクが質問などで止まったときの動作。既定の `stop` は全体を止める（exit 1）。`park` は、そのタスクの未コミットの変更を `git stash` に退避して次のタスクへ進み、退避したタスクか、その完了を待つ後のフェーズが残れば exit 8 で終わる。退避した変更は、同じ queue を次に起動したとき、そのタスクの前に戻す。
- `park` でも、変更をそのタスクのものと決められないときや、作業ツリーを綺麗に戻せないときは exit 1 で全体を止める（始める前から変更があった、タスクがコミットした、ブランチが変わったなど）。`/proc` が無い macOS では残ったプロセスを確かめられないので、`pi` を起動したあとの `park` はできず、exit 1 で止まる。
- 退避したタスクの後で別のタスクが変更を残して中断すると、次の起動は、その変更が片付くまで前のタスクを始めずに exit 1 で止まる。中断したタスクを先に対話の `ichy-mode` で完了させる。
- `--payg-after HH:MM`: その時刻まではサブスクの枠だけで待ち、過ぎたら従量課金のモデルも使う。`--deadline` より前の時刻を指定する。`--mode payg` とは同時に使えない。
- 止めるときは、実行中の端末で `Ctrl-C` を押す（SIGINT、exit 130）か、別の端末から `kill <pid>` を送る（SIGTERM、exit 143）。実行中の `pi` を止め、attempt の子孫プロセスを掃除して終わる。実行中のタスクの行は `pending` に戻り（セッションファイルがすでに消えているときは除く）、次に同じ queue を起動するとそのタスクから再開する。専用の停止コマンドや停止ファイルは無い。
- 結果は `.pistack/tmp/runs/<id>/summary.txt` に書く。タスクごとの状態、止まった理由、最後の出力（質問の文）、退避の場所、続け方、起動からの総経過時間（`elapsed:` 行、`8m31s` の形）が載る。タスクごとに、その実行で通った工程とモデルの履歴も `  stage: <工程> <モデル>`（例: `  stage: execute anthropic/claude-sonnet-4 high`、モデルが不明なら `  stage: PdM`）の行で残す。
- 実行中は端末（stdout）に進捗を出す。タスクの開始、再開、完了、待機、止まったときに1行ずつ書き、各行の先頭の時刻には起動からの累計経過を添える（`[02:05:10 +8m31s] ...` の形）。終了行にも総経過を出す。工程またはモデルが変わったときは `[01/03] 工程: 題名 execute anthropic/claude-sonnet-4 high` のような行も出す。工程は子のスキルに対応する `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` と、子が動いていない間の `PdM` で、モデルは ichy-mode の報告と同じ `provider/model effort`（`inherit` はそのまま、分からないときは省略）で表す。PdM のモデルは開始時のスナップショット、子の工程とモデルは `dispatch.sh` のタイトル状態ファイルから読む。端末では「実行中 [01/03] 題名（試行 1） execute anthropic/claude-sonnet-4 high | 経過 2m05s」のような状態行を1行で書き換える。動いているかどうかが画面で分かる。`--no-progress` で画面への出力を止める（`runner.log` と `summary.txt` は従来どおり書き、工程とモデルの履歴も残る）。`runner.log` には工程とモデルの変化を `stage` イベント（`slug=... attempt=... stage=... model=...`）で追記する。

[skills/ichy-autonomous/SKILL.md](skills/ichy-autonomous/SKILL.md)

### ichy-mode

依頼を分解し、内部スキルを主にサブエージェントとして実行して、結果だけを返す。実装、レビュー、指摘の修正、振り返り、ADR へのまとめ、解決済みセッションの掃除は、どれも `ichy-mode` に依頼する。解決済みのセッションは、同じタイトルの SPEC、REVIEW、ASK をまとめて削除する。`解決済みを掃除して` と依頼すると、実装せずに取りやめた ASK も、確認のうえで削除する（git から戻せないものと、フェーズに分けたものは残す）。修正（fix）が新しい回帰を生んだときは、より強いモデルで直せる見込みがあれば、モデルの一覧から選んで修正をもう1回だけ試し、それでも残れば止まって報告する。要件が複雑だと PdM が判断したときは、テックリードが先に SPEC を書き、実装者がその SPEC から実装する。一つのセッションで終わらない大きな要件は、分割案をユーザに確認してからフェーズに分け、フェーズごとに ASK を作る。そのセッションでは最初のフェーズだけを進め、残りは次のセッションでタスクメモから選んで続ける。依頼で GitHub Issue の番号を指定すると、対応内容のコミットの件名の末尾に `(refs #65)` の形で番号を付ける。`gh` で確かめられるときは、その Issue が無ければ作業を始める前に知らせて止まる。確かめられないときは止まらず、報告に「未確認」と書く。番号はセッションの ASK に残るので、再開するときに言い直さなくてよい。テストと検証の実行はそのステップの子（実装役）が行い、PdM はその結果を確かめる。子を起動するたびに、その直前に担当ロール・ステップ・provider/model/エフォートを1文でユーザに伝える。Pi は `/skill:ichy-mode`、Cursor は `/ichy-mode`、Claude Code は `/skill-ichy-mode`。

[skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md)

### ichy-setup

ホストごとに、子が使ってよいモデルの一覧を1本だけ設定する。ロールごとの設定は無く、PdM が子を起動するたびに、ロールの強さの幅（固定）で一覧を絞って1件を選ぶ。一覧が空なら子は PdM のモデルを継承する。`models.conf` の書式は v1（`version=1`）で、`version=1` が無い旧形式 v0 は読まず移行もしない（ichy-setup で作り直す）。プロジェクトの `.pistack/config` に ADR の原本の言語と、翻訳版の言語・保存先を書く。モデル設定とは別である。Pi は `/skill:ichy-setup`、Cursor は `/ichy-setup`、Claude Code は `/skill-ichy-setup`。

[skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md)

## セッションの流れ

入口は `ichy-mode` で、図中のワーカーは `ichy-mode` が1段だけ起動するサブエージェントであり、セッショントークの ASK だけは `ichy-mode` が書く。例外は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) にある。RETRO は cleanup のあとも残り、`ADRにまとめる` と依頼すると、横断的な決定だけが `.pistack/adr` にまとまる。

```mermaid
stateDiagram-v2
  state "ichy-mode（PdM）" as mode
  state "セッショントーク（PdM）" as gate
  state "ichy-execute" as execute
  state "ichy-review" as review1
  state "ichy-fix" as fix
  state "ichy-review" as review2
  state "ichy-retrospective" as retro
  state "ichy-cleanup" as cleanup
  [*] --> mode
  mode --> gate
  gate --> execute
  execute --> review1
  review1 --> fix
  fix --> review2
  review2 --> retro
  retro --> cleanup
  cleanup --> [*]
```

## ライセンス

[MIT](LICENSE) を参照。
