日本語 | [English](README.en.md)

# pistack

ichy の Pi / Cursor / Claude Code 用スキルスタック。

## 由来

[poteto](https://github.com/poteto)（Lauren Tan）さんの [pstack](https://github.com/cursor/plugins/tree/main/pstack)（Cursor plugins リポジトリ内）にインスパイアされて始めたもの。

コードは独自実装で、上流のコピーではない。上流 pstack のスキルや設計思想は参考にしており、文面や設計を参考にしたファイルには、冒頭に出典（リポジトリ URL と MIT 表示）がある。

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
```

- 前提: git と sqlite3 3.26.0 以上（テストリソースのロックで使う）
- タイトルの表示（Claude Code / Cursor）には node も要る。`link.sh` が `~/.claude/settings.json` と `~/.cursor/hooks.json` に hook を登録し、`--unlink` で外す
- Pi では、リンクのあとに `/reload`（または再起動）が必要。ほかのハーネス（Cursor、Claude Code）でも、反映されないときは開いているセッションを再起動する

## pistack スキルの表示

ターミナルのタイトルの先頭の記号で、今の状態と、席を外してよいかが分かる。pi、Claude Code、Cursor で同じである。

| 記号 | 状態 | どうすればよいか |
| --- | --- | --- |
| `●` | 実行中。PdM との調整中か、通常の会話で、自律走行には入っていない | 近くで待つ。このあと質問が来ることがある |
| `▶` | 自律走行中 | 席を外してよい。`?` か `✓` に変わったら戻る |
| `?` | 答えか操作を待って止まっている（質問、許可確認、ダイアログ、Claude Code の API エラー） | 画面を開いて、答えるか操作する |
| `✓` | 完了 | 結果を確認し、次の依頼を送る |

記号の無いタイトルは、pistack のスキルをまだ実行していない。

記号の後ろは、slug（作業ごとの短い名前）が決まる前と後で変わる。slug は、`ichy-mode` が作業を始めると決まり、完了のあとも残る。同じセッションで別の作業を始めると、その slug に替わる。

| 時点 | 形式 |
| --- | --- |
| slug が決まるまで | `<記号> <接頭辞> - <dir> · <skill> <model>` |
| slug が決まったあと | `<記号> <slug> · <skill> <model>` |

- 振り返りなど一部の依頼や、実行環境によっては slug が出ず、決まるまでの形式のままになる
- 作業を別の端末で引き継いでも、元の端末のタイトルには、次の作業を始めるまで同じ slug が残る

```text
● CC - pistack · ichy-mode anthropic/claude-opus-4-5 high   # 調整中。接頭辞は、pi では π、Claude Code と Cursor では CC
▶ login-review · ichy-execute sonnet                        # 自律走行中。動いているサブエージェントのスキル名とモデルが出る
✓ login-review · ichy-mode anthropic/claude-opus-4-5 high   # 完了
```

注意:

- `./scripts/link.sh` は、Claude Code 自身のタイトル表示を止める（ユーザ設定に `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` を入れる）。そのため、pistack のスキルを使わない Claude Code のセッションでは、タイトルが出なくなる。`--unlink` でこの設定は消えるが、自分で入れていた値には戻らない
- Claude Code / Cursor を tmux 3.3 以降で使うときは、tmux に `set -g allow-passthrough on` が要る
- IDE を端末から起動すると、その端末のタイトルが書き換わることがある。アプリの一覧や Dock から起動すれば避けられる
- タイトル表示だけをやめるには、pi では `rm ~/.pi/agent/extensions/pistack-title.ts` を実行する。Claude Code / Cursor での外し方と、表示の細かい動作は [docs/title.md](docs/title.md) にある

## スキル一覧

直接の入口は `ichy-mode` と `ichy-setup` である。ほかのスキルは `ichy-mode` が使うもので、直接は呼ばない。

### ichy-mode

依頼を分解し、サブエージェントに任せて、結果だけを返す。実装、レビュー、指摘の修正、振り返り、ADR へのまとめ、解決済みセッションの掃除は、どれも `ichy-mode` に依頼する。Pi は `/skill:ichy-mode`、Cursor は `/ichy-mode`、Claude Code は `/skill-ichy-mode`。

- 大きな要件: チャットでは分割案の確認とフェーズごとの ASK 作成まで行い、続きは端末の `ichy-durable` で全フェーズを queue に入れて進める。
- GitHub Issue: 依頼で番号を指定すると、コミットの件名の末尾に `(refs #65)` の形で付ける。その Issue が無ければ、作業を始める前に知らせて止まる。`gh` で確かめられないときは止まらず、報告に「未確認」と書く。番号はセッションの ASK に残るので、再開するときに言い直さなくてよい。
- 掃除: 解決済みのセッションは、同じタイトルの SPEC、REVIEW、ASK をまとめて削除する。`解決済みを掃除して` と依頼すると、実装せずに取りやめた ASK も、確認のうえで削除する（git から戻せないものと、フェーズに分けたものは残す）。

- 実績: サブエージェントの起動ごとに、モデル、時間、結果、レビュー指摘の件数を `stats.db` の `runs` 表に残す（テストリソースのロックの `locks.db` とは別の SQLite）。旧版の `locks.db` にあった `runs` 表は `stats.db` へ移行する。ホスト名も起動のときに残す（以前の行では空）。`ichy-stats` コマンドで表を出せる（`bash skills/ichy-mode/scripts/run-record.sh stats` でも同じ）。

詳しい手順は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) にある。

### ichy-setup

次の2つを設定する。Pi は `/skill:ichy-setup`、Cursor は `/ichy-setup`、Claude Code は `/skill-ichy-setup`。

- サブエージェントが使ってよいモデルの一覧（ハーネスごとに1本）。作業ごとに、この一覧から合うモデルが選ばれる。空なら、依頼したセッションと同じモデルを使う。旧形式 v1（`version=1` の行がある）とそれより古い形式の `models.conf` は読まれないので、ファイルを退避してから `ichy-setup` で作り直す。
- プロジェクトの ADR の言語と、翻訳版の言語・保存先（`.pistack/config`）。
- プロンプトの言語（`models.conf` の `pistack.language`。`ja` / `en`、未設定は `ja`）。
- エフォート上限（`models.conf` の `pistack.max_effort`。8段のいずれか、未設定は `high`）。
- ホスト名（`models.conf` の `pistack.machine-name`。未設定は `hostname`）。claim とロックの判定、保持者の表示（`dev-pc/claude`）、実績に使う。使える文字、名前を変えるときの注意、Cursor Cloud Agent での制約は [shared/hosts.md](shared/hosts.md) の「ホスト名」にある。

項目を指定せずに起動したときは、設定項目（モデル一覧・言語・エフォート上限・ADR 翻訳・ホスト名）を番号で選べる。

詳しい手順は [skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md) にある。

## セッションの流れ

`ichy-mode` に依頼すると、質問で要件を確かめたあと、図の順に作業が進む。例外は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) にある。振り返りの記録（RETRO）は掃除のあとも残り、`ADRにまとめる` と依頼すると、横断的な決定だけが `.pistack/adr` にまとまる。

```mermaid
flowchart LR
  fix("ichy-fix")
  start(( ))
  mode("ichy-mode（PdM）")
  gate("セッショントーク（PdM）")
  execute("ichy-execute")
  review1("ichy-review")
  review2("ichy-review")
  retro("ichy-retrospective")
  cleanup("ichy-cleanup")
  done((( )))
  start --> mode
  mode --> gate
  gate --> execute
  execute --> review1
  review1 --> fix
  fix ~~~ review1
  fix --> review2
  review2 --> retro
  retro --> cleanup
  cleanup --> done
```

## コマンド

### ichy-durable

`ichy-durable` は、複数の依頼を、利用上限の待機と再開をはさみながら無人で進めるコマンドである。スキルではないので、チャットからは呼び出せない。端末で `ichy-durable` を実行する。夜寝ている間に実行しておき、朝に結果を確認するといった使い方にお薦めである。タスクは `pi` で動く。

1. 先に対話が開く。依頼や未完了のタスクについて質問に答えると、実行の予定（queue、`.pistack/tmp/runs/<id>/queue`）ができる。フェーズに分けた依頼は全フェーズを番号順に queue へ入れる
2. 対話が終わると同じ `ichy-durable` がそのまま無人の実行に入り、タスクを順に進める
3. 結果は `.pistack/tmp/runs/<id>/summary.txt` で確かめる。タスクごとの状態、止まった理由、質問の文、続け方が載る

止めるときは、実行中の端末で `Ctrl-C` を押す（exit 130）か、別の端末から `kill <pid>` を送る（exit 143）。実行中の `pi` とその子孫プロセスを止め、後始末をして終わる。実行中のタスクは queue で `pending` に戻り、次に同じ queue を起動すると、そのタスクから再開する（タスクのセッションファイルがすでに消えているときは除く）。

主なオプション（全体は `ichy-durable --help`）:

- `--on-question stop|park`: タスクが質問や異常終了の繰り返しなどで止まったときの動作。既定の `park` は、そのタスクの変更を `git stash` に退避して次のタスクへ進み、残したタスクがあれば exit 8 で終わる。退避した変更は、次に同じ queue を起動したときに戻る。`stop` は全体を止める
- `--payg-after HH:MM`: その時刻まではサブスクの枠だけで待ち、過ぎたら従量課金のモデルも使う。`--deadline` より前の時刻を指定する。`--mode payg` とは同時に使えない
- `--no-progress`: 端末への進捗の表示を止める

`park` でも、変更を安全に退避できないときは全体が止まる（git の作業ツリーでない、始める前から変更があった、タスクがコミットした、ブランチが変わったなど）。macOS では、`pi` を起動したあとの `park` はできない。中断したタスクの変更が残っていて次の起動が止まったときは、そのタスクを先に対話の `ichy-mode` で完了させる。

### ichy-stats

`ichy-stats` は、プロジェクトの実績の表を出すコマンドである。スキルではないので、PdM を介さず端末から直接実行する。

```bash
ichy-stats
```

既定ではカレントディレクトリのプロジェクトを読む。`--cwd <dir>` で別のディレクトリのプロジェクトを指定できる。記録が無いときは `記録がありません` と表示する。`--save` を付けると、表を出す代わりに、そのプロジェクトの `.pistack/tmp/stats/<YYYY-MM-DD>.md` に保存し、ファイルの絶対パスだけを出す。同じ日に再実行すると上書きする。記録が無いときはファイルを作らず、`記録がありません` を標準エラーに出す。「サブエージェント起動数」はサブエージェントの起動1回ごとの件数（全 step）である。

## ライセンス

[MIT](LICENSE) を参照。
