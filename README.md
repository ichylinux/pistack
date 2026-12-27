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
- Pi では、リンクのあとに `/reload`（または再起動）が必要。ほかのホストでも、反映されないときは開いているセッションを再起動する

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
- IDE を端末から起動すると、起動元の端末のタイトルが書き換わることがある。避けるには、アプリの一覧や Dock から起動するか、Linux では `setsid -f cursor . </dev/null >/dev/null 2>&1` のように端末から切り離して起動する
- 不要なら `./scripts/link.sh --unlink` で外す。Claude Code では `CLAUDE_CODE_DISABLE_TERMINAL_TITLE` も外れる。自分で入れた `"1"` も外れる。入れるときは既存の値（`"0"` など）も `"1"` で上書きし、外しても元の値には戻らない

## スキル一覧

直接の入口は `ichy-mode` と `ichy-setup` である。ほかのスキルは `ichy-mode` が使うもので、直接は呼ばない。

### ichy-mode

依頼を分解し、サブエージェントに任せて、結果だけを返す。実装、レビュー、指摘の修正、振り返り、ADR へのまとめ、解決済みセッションの掃除は、どれも `ichy-mode` に依頼する。Pi は `/skill:ichy-mode`、Cursor は `/ichy-mode`、Claude Code は `/skill-ichy-mode`。

- 大きな要件: 一つのセッションで終わらないときは、分割案を確認してからフェーズに分ける。そのセッションでは最初のフェーズだけを進め、残りは次のセッションで続ける。
- GitHub Issue: 依頼で番号を指定すると、コミットの件名の末尾に `(refs #65)` の形で付ける。その Issue が無ければ、作業を始める前に知らせて止まる。`gh` で確かめられないときは止まらず、報告に「未確認」と書く。番号はセッションの ASK に残るので、再開するときに言い直さなくてよい。
- 掃除: 解決済みのセッションは、同じタイトルの SPEC、REVIEW、ASK をまとめて削除する。`解決済みを掃除して` と依頼すると、実装せずに取りやめた ASK も、確認のうえで削除する（git から戻せないものと、フェーズに分けたものは残す）。

詳しい手順は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) にある。

### ichy-setup

次の2つを設定する。Pi は `/skill:ichy-setup`、Cursor は `/ichy-setup`、Claude Code は `/skill-ichy-setup`。

- サブエージェントが使ってよいモデルの一覧（ホストごとに1本）。作業ごとに、この一覧から合うモデルが選ばれる。空なら、依頼したセッションと同じモデルを使う。旧形式の `models.conf` は読まれないので、`ichy-setup` で作り直す。
- プロジェクトの ADR の言語と、翻訳版の言語・保存先（`.pistack/config`）。

詳しい手順は [skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md) にある。

## 夜間実行（ichy-durable）

複数の依頼を、利用上限の待機と再開をはさみながら無人で進める。チャットからではなく、端末で `ichy-durable` を実行する。タスクは `pi` で動く。

1. 先に対話が開く。依頼や未完了のタスクについて質問に答えると、実行の予定（queue、`.pistack/tmp/runs/<id>/queue`）ができる
2. 対話が終わると同じ `ichy-durable` がそのまま無人の実行に入り、タスクを順に進める
3. 結果は `.pistack/tmp/runs/<id>/summary.txt` で確かめる。タスクごとの状態、止まった理由、質問の文、続け方が載る

止めるときは、実行中の端末で `Ctrl-C` を押す。次に同じ queue を起動すると、止めたタスクから再開する。

主なオプション（全体は `ichy-durable --help`）:

- `--on-question stop|park`: タスクが質問などで止まったときの動作。既定の `stop` は全体を止める。`park` は、そのタスクの変更を `git stash` に退避して次のタスクへ進み、残したタスクがあれば exit 8 で終わる。退避した変更は、次に同じ queue を起動したときに戻る
- `--payg-after HH:MM`: その時刻まではサブスクの枠だけで待ち、過ぎたら従量課金のモデルも使う。`--deadline` より前の時刻を指定する。`--mode payg` とは同時に使えない
- `--no-progress`: 端末への進捗の表示を止める

`park` でも、変更を安全に退避できないときは全体が止まる（始める前から変更があった、タスクがコミットした、ブランチが変わったなど）。macOS では、`pi` を起動したあとの `park` はできない。中断したタスクの変更が残っていて次の起動が止まったときは、そのタスクを先に対話の `ichy-mode` で完了させる。

## セッションの流れ

`ichy-mode` に依頼すると、質問で要件を確かめたあと、図の順に作業が進む。例外は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) にある。振り返りの記録（RETRO）は掃除のあとも残り、`ADRにまとめる` と依頼すると、横断的な決定だけが `.pistack/adr` にまとまる。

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
