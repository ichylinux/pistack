# ハーネス差分（pi / Cursor / Claude Code）

pistack のスキルは3つのハーネスで動く。呼び出し記法・サブエージェントの起動方法・モデル解決・ネスト禁止の担保がハーネスごとに違うので、差分はこのファイルにだけ書く。各 `SKILL.md` は同じディレクトリの `HOSTS.md`（このファイルへの symlink）を先に読む。SKILL.md へハーネス差分を戻さない。

## 用語

- **ハーネス**（harness）: エージェントの実行環境。`pi` / `cursor` / `claude` の3つ。
- **ホスト**（host）: マシン。claim、ロック、実績の `host` は、`models.conf` で設定したホスト名、無ければ `hostname` で取った名前（OS 名）である（「ホスト名」）。

名前には、ハーネスの意味の host が残る。このファイルの名前（`HOSTS.md`、`shared/hosts.md`）、`ichy-models.sh` の `--host` とサブコマンド `host`、`ICHY_SETUP_HOST`、`menu build` の `host=` などである。変えると既存の呼び出しと設定が壊れるので、そのまま使う。文章と人に見せる表示では、上の2語を使い分ける。

## プロンプトの言語

pistack のセッションの言語は `models.conf` の `pistack.language` である。値は `ja` / `en` の2値で、未設定は `ja`。全ハーネス共通の1キーである。

解決は次のコマンドの1行の出力である。出力が `en` のときだけ `en`。それ以外（`ja`、スクリプト不在、非0終了、空出力）は `ja`。PdM はセッションで1回だけ解決する。`<ichy-setup-dir>` は `skills/ichy-setup` の絶対パスである。

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh get language
```

選択規則: 実効言語が `en` で `SKILL.en.md`（`HOSTS.en.md`）があればそれを使い、無ければ `SKILL.md`（`HOSTS.md`）にフォールバックする。`ja` は常に日本語版。エラーにしない。各 `skills/<name>/HOSTS.en.md` は `../../shared/hosts.en.md` への symlink である。

`en` のとき、PdM は `skills/ichy-mode/SKILL.en.md` と `HOSTS.en.md` を読み直し、以後それに従う。サブエージェントへのタスク文・要約・ユーザへのチャット応答はその言語で書く。Cursor / Claude Code でプロンプト先頭に渡すパスもこの選択結果にする（`Read <path> before anything else.` の行の形は変えない）。`en` のときは `shared/hosts.en.md` の英語の「共通の規則」ブロックをそのまま貼る。

## エフォート上限

サブエージェントに渡す段の上限は `models.conf` の `pistack.max_effort` である。値は `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max` の8段で、未設定は `high`。全ハーネス共通の1キーである。

解決は次のコマンドの1行の出力である。出力が8段のいずれかならそれ。それ以外（スクリプト不在、非0終了、空出力）は `high`。PdM はセッションで1回だけ解決する。`<ichy-setup-dir>` は `skills/ichy-setup` の絶対パスである。

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh get max_effort
```

上限の意味は、その起動で決まった段と上限のうち低い方に切り詰めることである。段の順序は `off` = `none` < `minimal` < `low` < `medium` < `high` < `xhigh` < `max`。切り詰めは下げるだけで、決まった段を上限まで引き上げない。上限または決まった段が `off` / `none` のときは段を渡さない。`dispatch.sh` と `arena.sh` は、上限が読めない・非0・空・8段以外なら既定の `high` で継続する。PdM 自身の開始時エフォート（`range` の `baseline_effort=`）には適用しない。

## ハーネス判定（この順で1つに決める）

判定は次のコマンドの1行の出力（`pi` / `cursor` / `claude`）である。PdM はサブエージェントを起動する前に1回だけ実行し、その値で分岐する。env を自分で読んで表を手で評価しない。`<ichy-setup-dir>` は `skills/ichy-setup` の絶対パスである。

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh host
```

下の表は、このコマンド（内部の `detect_host`）が見る順序の説明である。上から見て最初に一致したものが出る。

| 順序 | 信号 | 結果 |
| --- | --- | --- |
| 1 | `ICHY_SETUP_HOST` | その値（`pi` / `cursor` / `claude` の上書き） |
| 2 | `PI_CODING_AGENT` / `PI_SESSION_ID` / `PI_MODEL` のいずれか | `pi` |
| 3 | `CLAUDECODE` | `claude` |
| 4 | `TERM_PROGRAM` が `Cursor*`（大小文字を問わない）、または `CURSOR_TRACE_ID` / `CURSOR_AGENT` / `CURSOR_SESSION_ID` のいずれか | `cursor` |
| 5 | どれでもない | `pi` |

`CLAUDECODE` を Cursor の env より先に見る。Claude も Task + `subagent_type` を持つため、順序を逆にすると Claude を Cursor と誤認する。判定に迷ったら推測で動かさず、ユーザに1行で確認する。

PdM がサブエージェントの起動先を決めるときは、検出したハーネスで分岐する。Tool の有無で pi を落とさない。

- `pi`: Task の有無に関係なく `dispatch.sh`（`bash <skill-dir>/scripts/dispatch.sh <review|fix|spec|execute|retro|cleanup> --title "<タイトル>" --task "<タスク文>"`）。モデルは `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`（PdM が `[pi] pool` から選んだ1件）、なければ親の `PI_*`。エフォートは、その起動の判断で決める。渡し方は「サブエージェント起動時のエフォート」。
- `cursor`: Task があり、`subagent_type` に組み込みの `generalPurpose` があるとき Task で起動する。役割（`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup`）は、プロンプトの先頭で渡す SKILL.md の絶対パスで決まる。モデルは `ICHY_MODE_CURSOR_MODEL` > PdM が `cursor_pool` から選んだ slug > 親の継承。エフォートは、その起動の判断で決める。渡し方は「サブエージェント起動時のエフォート」。
- `claude`: Task（別名 `Agent`）があり、`subagent_type` に組み込みの `general-purpose` があるとき `Agent` で起動する。役割の決め方は `cursor` と同じである。モデルは `ICHY_MODE_CLAUDE_MODEL` > PdM が `claude_pool` から選んだ slug > 親の継承。エフォートは、その起動の判断で決める。渡し方は「サブエージェント起動時のエフォート」。
- `cursor` / `claude` で、対応するツール（Task / `Agent`）が無い、または組み込みの汎用の種別が無いときは、サブエージェントの作業を代行せず環境不足として返す。この規則は `pi` には掛からない。

### セッション ID

クラウド環境（commit-mode が `pr`）で、origin 取得の初回判定に使うエージェントセッション ID は、`CURSOR_SESSION_ID`、次に `PI_SESSION_ID` の順に読む。どちらも無いときは ID なしとして扱い、毎回取得する。手元の開発環境では origin を取得しない。claim の `owner` も同じ順で読む。どちらも無いときは空である。

ターミナルタイトルの slug を書くときのセッション ID は、これとは別の規則で `session-claim.sh` が決める。`CURSOR_SESSION_ID`、`PI_SESSION_ID`、`CLAUDE_CODE_SESSION_ID` のうち1つだけがあればそれを使う。pi と Claude Code の両方があるときは `AI_AGENT`（`pi` か、`claude-code` で始まる値）のハーネスの ID を使う。1つに決められないとき、`ICHY_MODE_SUBAGENT=1` のとき、非対話の Claude Code のときは書かない。別の端末のタイトルを替えないためである。

## 一覧

| 項目 | pi | Cursor | Claude Code |
| --- | --- | --- | --- |
| 呼び出し記法 | `/skill:<name> <依頼>` | `/<name> <依頼>` | `/skill-<name> <依頼>` |
| スキルのリンク先 | `~/.agents/skills/<name>`（`PI_SKILLS_DIR`） | `~/.cursor/skills/<name>`（`CURSOR_SKILLS_DIR`） | `~/.claude/skills/<name>`（`CLAUDE_SKILLS_DIR`） |
| サブエージェント定義 | 使わない | 配布しない（旧版のリンクは `link.sh` が `~/.cursor/agents` から外す。`CURSOR_AGENTS_DIR`） | 配布しない（旧版のリンクは `link.sh` が `~/.claude/agents` から外す。`CLAUDE_AGENTS_DIR`） |
| サブエージェントの起動方法 | `dispatch.sh <role>` でサブエージェントの pi プロセスを起動 | in-process の Task ツール | in-process の `Agent` ツール（`Task` は 2.1.63 以降の別名） |
| `subagent_type` | 使わない（`dispatch.sh` の role） | 組み込みの `generalPurpose`。役割はプロンプトの先頭の SKILL.md で渡す | 組み込みの `general-purpose`。役割の渡し方は同左 |
| `run_in_background` | 使わない（`dispatch.sh --async` で並列） | `false`（arena の候補だけ `true`） | `false`（arena の候補だけ `true`。ただし claude は arena を起動しない） |
| Task 単位の `model` | 使わない（`pi --model`） | 渡せる。省略時は親を継承 | 渡せる。省略時は親を継承 |
| サブエージェントのツール集合 | `--tools read,bash,edit,write,grep,find,ls` に固定（`dispatch.sh`） | 組み込みの汎用の種別のまま。制限はタスク文の指示だけ | 同左 |
| ネスト禁止の担保 | `dispatch.sh` が `ICHY_MODE_SUBAGENT=1` を拒否（exit 4） | タスク文（「共通の規則」）で「サブエージェントを起動しない」と渡す | 同左（機械的な禁止は無い） |
| サブエージェントがユーザに質問できるか | できない（`pi -p`） | できない | できない |
| 既定の実行 | 逐次 | 逐次 | 逐次（arena の候補3件だけ並列） |

## サブエージェントの起動方法

### pi

`bash <skill-dir>/scripts/dispatch.sh <review|fix|spec|execute|retro|cleanup> --title "<タイトル>" --task "<タスク文>"`。`--task` 省略時は stdin から読む。`--task-file` / `--cwd` / `--timeout` / `--dry-run` / `--keep-tmp` / `--verbose` も使える。`--title` は `review` / `fix` / `retro` / `spec` で必須（無ければ exit 2）。`spec` は `ichy-execute` を techlead として起動し、サブエージェントの指示に `今回の範囲: 仕様のみ` を足す。`ask` は渡さない（セッショントークは PdM がインラインで実行する）。

`--async` を付けると、サブエージェントを裏で起動して `dispatch-async: <out_dir>` を1行出して戻る（exit 0）。サブエージェントの stdout / stderr は `<out_dir>/stdout` / `<out_dir>/stderr`、終了コードは `<out_dir>/status` に書く。完了は `dispatch-await.sh <out_dir>...` で待つ（`<out_dir> status=<n>` を出す。待ち時間の上限は `ICHY_AWAIT_TIMEOUT`、超えたら exit 124）。`--label <text>` は stderr の `dispatch: model` 行と title 表示に、モデル表示の代わりに使う（並列候補は `<pool名> #<n>`）。`--async` の title state は `<base>-<run id>` に書き、同時に動くサブエージェントが衝突しない。`arena.sh` は `--async` を候補の並列起動だけに使う。

終了コード: `0` 成功 / `2` 引数誤り / `3` 前提不足（pi 不在 or 対象スキルの `SKILL.md` 不在）/ `4` ネスト起動 / `5` 利用上限（`[pi] pool` が設定されていて、サブエージェントの stderr が終端パターンに一致したときだけ。stderr に `dispatch: usage limit` を出す。行が無い exit 5 はサブエージェントの失敗。未設定なら終了コードは変えない。`0` と `124` はパターンがあっても変えない）/ `6` 接続の中断（同じ条件で、利用上限ではなく、stderr の末尾が接続の中断か一時的なレート制限のとき。stderr に `dispatch: provider interrupted (<connection|rate_limit>)` を出す。行が無い exit 6 はサブエージェントの失敗）/ `124` タイムアウト / それ以外はサブエージェントの失敗。`3` はこのプロセスで代行しない。

`dispatch.sh` はサブエージェントに `--tools read,bash,edit,write,grep,find,ls` を渡す。`grep` / `find` / `ls` は pi の組み込みだが既定では無効なので、明示指定で有効にする。この固定リストはサブエージェントの能力の差（一覧の「サブエージェントのツール集合」）でもある。

### Cursor / Claude Code

Task（Claude では `Agent`）で起動する。`dispatch.sh` は実行しない。プロンプトの先頭は `Read <absolute SKILL.md path> before anything else.` とし、続けて「サブエージェントへのタスク文」を置く。最後に、下の「共通の規則」のブロックを置く。

`subagent_type` は、どのステップでも組み込みの汎用の種別である。Cursor は `generalPurpose`、Claude Code は `general-purpose` を明示して渡す。ステップの違いは、プロンプトの先頭で渡す SKILL.md だけで表す。先頭の行は `Read` から `before anything else.` まで形を変えない（タイトルの hook もこの行から役割を読む）。

| ステップ | ロール（強さの幅） | 先頭で渡す `skills/<name>/SKILL.md` または `SKILL.en.md` |
| --- | --- | --- |
| `spec` | `techlead` | `ichy-execute`（タスク文は `今回の範囲: 仕様のみ`） |
| `execute` | `implementer` | `ichy-execute` |
| `review` | `reviewer` | `ichy-review` |
| `fix` | `implementer` | `ichy-fix` |
| `retro` | `techlead` | `ichy-retrospective` |
| `cleanup` | `staff` | `ichy-cleanup` |

`run_in_background` は既定 `false`。`.pistack/sessions/` の採番とレポートは共有なので、既定は逐次。例外は arena の候補（`ichy-mode` の SKILL.md「arena」）だけで、候補ごとの Task / `Agent` を `run_in_background: true` で起動し、全部が戻るまで待つ。候補は採番を使わず、新規の SPEC / REVIEW を作らない。候補はハーネスの一覧を implementer の幅で絞った最大3件（幅の外で埋めない）で、一覧はハーネスごとに違う（pi は `[pi]` の `pool`、Cursor は `[cursor]` の `cursor_pool`。「arena」の節の表）。Claude Code には別ベンダーの judge が無いので、arena を起動せず人に返す。pi / Cursor で一覧が2件未満、または親と別ベンダーの judge が無いときも、arena を起動せず人に返す。独立したレビューを並列にするのは引き続き推奨しない。

Task / `Agent` が無い、または `subagent_type` に汎用の種別が無いときは、サブエージェントの作業をこのプロセスで代行しない。足りないものをユーザに伝える。pi の exit 3 と同じ扱い。

### 共通の規則

サブエージェント定義を配布しないので、どのサブエージェントにも要る規則は、プロンプトの最後に次のブロックをそのまま書いて渡す。省略も言い換えもしない。arena の prompt でも同じである。pi では `dispatch.sh` がサブエージェントへの指示を付けるので、このブロックは要らない。

```text
共通の規則:
- 先頭の行の SKILL.md を、他の作業より先に読む。絶対パスが無い、または読めないときは、作業を始めず、最終メッセージでそのことを返す。ホームのスキルディレクトリは探さない。
- 親の会話は見えない。足りない事実を作らない。
- `判断:` の行があるときは質問で止めない。行が無いときだけ、最終メッセージに質問を1つ返す。
- 返すのは SKILL.md が定める要約だけ。レポートは貼らない。
- サブエージェントを起動しない。
```

## モデル解決の優先順

`models.conf` はハーネスごとに「利用可能なモデルの一覧」を1本だけ持つ。ロールごとの設定（provider / model / effort / slug / 代替列 / 強さの幅）は持たない。サブエージェントのロール差は「PdM 基準の強さの幅」（既定値に固定）だけで表す。

| ハーネス | 一覧（セクションと CLI のフィールド名） | 要素 |
| --- | --- | --- |
| pi | `[pi]` の `pool` | `provider/model`（`@` はモデル ID の一部） |
| Cursor | `[cursor]` の `cursor_pool` | slug |
| Claude Code | `[claude]` の `claude_pool` | slug |

フィールド名は CLI と診断だけで使う。ファイルのキーは、`pool` が `pi.model`、`cursor_pool` が `cursor.model`、`claude_pool` が `claude.model` である。

- CLI は一覧をカンマ区切りの1行で受け取り、出す。並びは LC_ALL=C の昇順である（`set` が書く。渡した順は保存されない）。`inherit` は要素にしない。
- 読み方: `ichy-models.sh list` が選択中ハーネスの一覧を1行で出す（未設定は exit 1）。`get pool` / `get cursor_pool` / `get claude_pool` はハーネスを問わずその一覧を出す。
- 一覧が空か未設定なら、サブエージェントは全員 PdM（親）のモデルを継承する。
- PdM はサブエージェントを起動するたびに、一覧を「PdM 基準の強さの幅」で絞り、難易度とサブスク優先で1件を選んで、その起動に渡す（「難易度で一覧から選ぶ」）。選ばないとき、または一覧が無いときは親を継承する。

### pi（`dispatch.sh`）

1. 明示 env: `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`（PdM が一覧から選んだ1件と、その起動のエフォート）
2. 親の `PI_PROVIDER` / `PI_MODEL`。エフォートは、開始時エフォート（スナップショットの `effort=`。`range` の `baseline_effort=`。上限 `max_effort`（未設定は `high`）を超える段はその上限にし、`off` / `none` は段を渡さない）、それが記録されていないときだけ親の `PI_REASONING_LEVEL`

`dispatch.sh` は `models.conf` からモデルもエフォートも解決しない（一覧の先頭を既定にしない）。ステップのロール（強さの幅を選ぶためだけに使う）は、`execute` / `fix` は `implementer`、`review` は `reviewer`、`cleanup` は `staff`、`retro` / `spec` は `techlead`（`dispatch.sh --dry-run` の `cfg_role=`）。`provider` だけが決まって `model` が無い場合は、警告して `provider` を捨てる。

`get pool` と `list` は、`pi --list-models` に無い要素を外して返す（順序は保つ）。pi が無い、または一覧が失敗するときは、保存された列をそのまま返す。1件も残らない列は未設定として扱う。`zdr` が `on` のときは、pi が無い・一覧が失敗するときも、保存された列から ZDR 非対応の commandcode モデルを外す。

候補は `pi --list-models` で確認する。`ichy-models.sh set --pool ... --check` は各要素を `pi --list-models` と突き合わせ、pi 不在なら exit 3 を返す。モデル名の一覧は `ichy-models.sh candidates` が同じ `pi --list-models` から作る。provider を外し、モデル名ごとに1行へまとめ、そのモデル名を提供する provider を同じ行に出す。`--provider` を1つ渡すと、その provider の実モデル ID を出す。`--name` を渡すと、そのモデル名の実候補（provider とモデル ID）を出す。`--annotate` を `--name` と一緒に渡すと、3列目に家族と種類を出す（`.`→`-`、先頭の `claude-` を除き、`:fast`/`:slow`/`@<n>k` を種類として分ける）。候補は減らない。pi 不在と `pi --list-models` の失敗は exit 3 である。pi には一覧 CLI（`pi --list-models`）がある。ichy-setup は pi で、`candidates` のモデル名を複数選び、選んだモデル名ごとに `--name` の実候補も複数選ぶ2段を1回だけ行い、選んだ要素で一覧を作る（保存順は `set` が昇順にする）。同じモデル名を別の provider から選んでよい。

commandcode の ZDR の on/off は `models.conf` の `[pistack]` の `zdr`（`on` / `off`、未設定は `on`）で、全ハーネス共通である。`ichy-models.sh get zdr` が実効値を出し、`set --zdr on|off` で書き、`set --zdr ""` で既定に戻す（`unset` は消さない）。保存値が `on` / `off` 以外のとき `get zdr` と `validate` は exit 2 で、除外は `on` として扱う。この値は pistack が除外と拒否をするかどうかだけに使い、環境変数 `CMD_ZDR` / `COMMANDCODE_ZDR` や pi の `settings.json` の `commandcode.enableZDR` は参照しない（pi 自身の ZDR の判定は provider の設定に従う）。`zdr` が `on` のときは、ZDR 非対応と分かっている commandcode モデル（`typesafe/jev`、`typesafe/jev-1.14.0`、`claude-fable-5`、`claude-fable-5-1`）を `list` / `get pool` / `candidates` から外し、`set --pool ... --check` はその要素を exit 2 で拒否して何も書かない（同じ `set` に `--zdr` があればその値で判定する）。読み取りは保存値を書き換えず、`show` は保存値をそのまま表示する。この除外は pi の commandcode の一覧だけで、Cursor / Claude Code の slug 一覧には適用しない。

### Cursor

1. `ICHY_MODE_CURSOR_MODEL`
2. PdM が `[cursor] cursor_pool` から選んだ slug（Task の `model`）
3. `model` を省き、親のモデルを継承

Cursor の一覧 CLI は `agent --list-models` である（PATH の `agent`、無ければ `cursor-agent`。`ICHY_CURSOR_AGENT` で上書きできる）。`ichy-models.sh candidates` は、この一覧の slug をモデル名ごとに1行へまとめて出す（provider 列は無い。`--provider` は exit 2）。`--name` を渡すと、そのモデル名の実 slug を全件出す（Fast 付きも減らさない）。`--annotate` を `--name` と一緒に渡すと、2列目に家族と種類を出す。

- 一覧が出せたとき、ichy-setup は pi と同じ2段の番号選択を1回だけ行う。選んだ slug がそのまま一覧の要素になる。
- CLI が無い、失敗した、または slug が0件のとき、`candidates` は何も出さず exit 3 で終わる。そのときは2段にせず、slug はユーザがカンマ区切りで書く。
- 推測で slug を作らない。pi の `cursor` provider のモデル ID（例: `grok-4.7@256k`）は Cursor の slug（例: `grok-4.7-high`）と形式が違うので、slug に写さない。

### Claude Code

1. `ICHY_MODE_CLAUDE_MODEL`
2. PdM が `[claude] claude_pool` から選んだ slug（`Agent` の `model`）
3. `model` を省き、親のモデルを継承

`ichy-models.sh candidates` は `claude --list-models` を試す（`ICHY_CLAUDE` で実行ファイルを上書きできる）。このオプションを受け付けない版では失敗する。

- slug を1件以上出せたときだけ、Cursor と同じ形で候補を出し、ichy-setup は同じ2段の番号選択をする。
- 出せないとき、`candidates` は何も出さず exit 3 で終わる。そのときは2段にせず、slug はユーザがカンマ区切りで書く。
- 推測で slug を作らない。

`models.conf` は1ファイルで、書式はバージョン v2（git config 形式）である。`pistack.version` は `2`、一覧は `pi.model` / `cursor.model` / `claude.model` の複数値で、1つの値が1要素、`set` が書く一覧は LC_ALL=C の昇順で並ぶ（読み出しは並べ替えない。`set` で指定した一覧だけを並べ、指定しなかった一覧は並べ替えない）。`set` が作るファイルは、ヘッダーのコメントに続けて `[pistack]` と `version = 2` を書く。一覧のフラグ（`--pool` / `--cursor-pool` / `--claude-pool`）は検出ハーネスに関係なく書ける（フィールドがセクションを決める）。空文字はその一覧を消す。`unset` は選択中ハーネス（`--host` / `ICHY_SETUP_HOST` で上書き可）の一覧を消す。ロールの引数と、廃止したフラグ（`--provider` / `--model` / `--thinking` / `--effort` / `--cursor-model` / `--claude-model` / `--fallback` / `--strength-min` / `--strength-max` / `--inherit`）は exit 2 である。`launch` は廃止した。

例（実在のモデル ID ではない）:

```text
[pistack]
	version = 2
[pi]
	model = <provider>/<model>
	model = <provider>/<model>
[cursor]
	model = <slug>
[claude]
	model = <slug>
	model = <slug>
```

書式の互換性:

- v1（最初のセクションより前に `version=1` の行がある旧形式）は未対応で、未知のバージョンと同じ扱いである。読み取りは未設定として警告し、`set` / `unset` は exit 2 で何も書かず、`validate` は exit 2 である。ファイルを別の名前に退避してから、一覧を v2 として作り直す。
- どの書式にも当てはまらない既存ファイルは、さらに古い形式（暗黙の v0）で、v0 は互換なしである。v0 の内容（旧版のロール別の設定行、`pdm_*` の行、設定ディレクトリの旧い分割設定ファイル `models-pi.conf` / `models-cursor.conf`）は一覧として読まず、移行も変換も削除もせず、検査・報告もしない。設定を読むコマンド（`show` / `list` / `get` / `set` / `unset`）は stderr に v0 の警告を1回出し、一覧は未設定として扱う。`validate` は v0 をパス付きで報告して exit 2、`set` は v0 の内容を捨てて指定した一覧だけの新しい v2 ファイルで置き換え、`unset` は v0 のファイルを書き換えない。一覧は ichy-setup で v2 として作り直す。`ichy-models.sh convert` と `migrate` は廃止したままで、実行すると exit 2 で何も変えない。
- 未知のバージョンは未対応で、読み取りは未設定として警告し、`set` / `unset` は exit 2 で何も書かず、`validate` は exit 2 である。
- git config の構文エラーは、未設定と区別する。設定を読むコマンドと `validate` は exit 2、`set` / `unset` も exit 2 で、何も書かない。

`set` は一時ファイルからの1回の `mv` で全部の一覧を置き換え、コメントと一覧以外の行は残す。読み込みは全体を読み切って I/O の成否を判定し、途中の読取エラーを EOF や未設定と区別する。読取エラーは読み取りコマンドと `validate` で exit 2（`validate` は `ok:` を出さない）、`set` / `unset` は exit 2 で何も書かず、`mv` を呼ばず一時ファイルも残さない。解析と編集は `git config` で行い、`include` は追わず、リポジトリやユーザの git 設定の影響を受けない。`git` が無いと、v2 の読み取りと書き込みは exit 3 である。ロックは取らない。

### ホスト名

ホスト名は `[pistack]` の `machine-name` に保存する。全ハーネス共通の1キーで、値はマシンごとに1つである。未設定は OS 名（`hostname`、無ければ `uname -n`）を使う。

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh get machine_name
bash <ichy-setup-dir>/scripts/ichy-models.sh set --machine-name dev-pc
bash <ichy-setup-dir>/scripts/ichy-models.sh set --machine-name ""
```

- 使える文字は、ASCII の英数字と `.` `_` `-` で、1〜63文字、先頭は英数字である。大文字と小文字は区別する。空文字で OS 名に戻る。`unset` はホスト名を消さない。
- **判定はホスト名だけで行う。** claim、採番ロック、テストリソースのロックは、同じホスト名なら、ハーネスが違っても同じホストとして扱う。設定したあとも、OS 名の記録は同じホストのものとして扱う。
- **表示は `<ホスト名>/<ハーネス>:<セッション ID>`** である（例: `dev-pc/claude:<id>`）。claim の `harness` と `locks` 表の `harness` から出し、分からないときは `<ホスト名>:<セッション ID>` にする。`busy` 行と `--porcelain` など、スクリプトが読む出力はいつも `host:owner` である。実績は `runs` 表の `host` と `client` の2列で見分ける。
- **旧名**: `set` で名前を変えるか消すと、前の名前を `old-machine-name`（複数値）に残す。旧名の記録は、pid が生きていれば保持中とする。pid が死んでいても、別ホストがその名前を使っているかもしれないので、すぐには失効とせず TTL（既定 1800 秒）で決める。ただし claim は、`child_running` が `1` のあいだは TTL を過ぎても自動では失効しない。その実行がもう無いと確かめたうえで、引き継ぎ（一覧の「引き継ぐ」、または `session-claim.sh acquire --slug <slug> --steal`）で外す。旧名は自動では消えない。その名前の記録がどのプロジェクトにも残っていなければ、手で消してよい。
- 設定が読めない、または値が不正のとき、claim とロックの取得と更新は何も書かずに失敗する。OS 名で続けると、設定した名前のロックが見えず、二重に取るためである。一覧や掃除など判定だけの操作は、判断できない記録を保持中の側に倒して続ける。実績は OS 名で残す。

制約:

- ホスト名はマシンごとに変える。別ホストの OS 名、いまの名前、旧名を使わない。
- ホスト名は、そのマシンで pistack の実行が無いときに変える。動いている実行が古い設定を読み終えていると、新しい名前のロックが見えないことがある。
- `models.conf` の直接編集と、同期による置き換えでは、旧名が残らない。変更には `set` を使う。
- Cursor Cloud Agent ではホスト名を設定しないことを勧める。`models.conf` が同期されるので、複数のコンテナが同じ名前になる。`.pistack` を共有していると、別のコンテナを同じホストと判定し、生きている実行の claim やロックを失効とみなすおそれがある。

### Cursor Cloud Agent と models.conf

Cursor Cloud Agent の VM は回収されるので、`models.conf` はユーザストアの `/cursor/stores/user/pistack/models.conf` を正本とする。同期は pistack リポジトリの `scripts/cloud-models-conf.sh` が行う。

- `ichy-models.sh` が自動で同期する。`show` / `list` / `get` / `set` / `unset` / `candidates` と、`menu` の `values` / `models` / `entries` の前にユーザストアから取り込み、`set` / `unset` の後に書き戻す。手作業の同期は要らない。
- `set` で v2 にする前に、同じユーザストアを使う全環境の pistack を更新する。古い pistack は v2 を v0 とみなし、一覧を未設定として扱い、`set` すると中身を捨てる。
- 設定ファイルを直接編集すると、次の取り込みで上書きされて消える。変更には `set` / `unset` を使う。
- `ICHY_SETUP_CONFIG` を指定したとき、または `scripts/cloud-models-conf.sh` が無いときは同期しない。ユーザストアが無い環境（手元、Claude Code on the web など）では何も起きない。

## 難易度で一覧から選ぶ

サブエージェントを起動するたびに、ハーネスの一覧から難易度で1件を選ぶ。PdM は対象外（実行中に替えられない）。

| ハーネス | 一覧 | 渡し方 |
| --- | --- | --- |
| pi | `[pi] pool` | `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL`、エフォートは `ICHY_MODE_THINKING` |
| Cursor | `[cursor] cursor_pool` | 選んだ slug を Task の `model` |
| Claude Code | `[claude] claude_pool` | 選んだ slug を `Agent` の `model` |

- 一覧の読み方: `ichy-models.sh list`（選択中ハーネス）が一覧を決定論的に出す（未設定は exit 1）。
- pi の要素: 要素は `provider/model` である。model は最初の `/` の後ろ全部で、`@` はモデル ID の一部である（例: `cursor/claude-opus-5.5@300k`）。一覧は effort を持たない。`list` は `pi --list-models` に無い要素を外して返す（`set --check` を付けたときだけ書き込み時に要素の実在で拒否する）。
- 選び方: 一覧を下の「PdM 基準の強さの幅」で、そのサブエージェントのロールの幅に絞る。その中から難易度とサブスク優先で1件を選ぶ。難易度の判断は PdM が行う（スクリプトはしない）。`spec` / `execute` / `review` では、初回レビューで must-fix が空になることを目指して選ぶ。判断が付かないときは `inherit`（モデルを渡さず親を継承する。親が一覧に無くてもよい）。一覧の並び順は優先順位ではなく、並び順では選ばない。一覧の外のモデルは選ばない（この継承だけが例外）。一覧が無い、または読めないときは親を継承する。判断の手順は ichy-mode の SKILL.md にある。
- サブスク優先（3ハーネス共通）: 同程度の強さならサブスクの要素を選ぶ。強さの比較は PdM の判断であり、順序表は作らない。サブスク内に難易度に合う要素が無いとき、または重い認定のときは payg も候補にしてよい。課金種別は `bash <ichy-mode-dir>/scripts/model-billing.sh <provider> [--auth <path>]` が stdout に `subscription` か `payg` を1行で返す（`<ichy-mode-dir>` は `skills/ichy-mode` の絶対パス）。0 以外で終わったとき（2: 引数誤り、3: auth.json が読めない・壊れている・python3 が無い）は stdout に何も出さないので、課金種別を使わず従来どおり選ぶ。
- 課金種別の推定: 既知サブスク provider 表にある provider は、auth.json に関係なく `subscription`。表は pi の `docs/subscriptions.md` の一覧すべて（`openai` / `openai-codex` / `github-copilot` / `google-ai-ultra` / `kimi-coding` / `meta` / `xai` / `opencode-go` / `zai` / `zai-coding-cn` / `qwen-token-plan` / `qwen-token-plan-cn` / `qwen-token-plan-individual` / `qwen-token-plan-individual-cn` / `xiaomi-token-plan-ams` / `xiaomi-token-plan-sgp` / `xiaomi-token-plan-cn`）と `claude-code` / `cursor` である。`commandcode` は表に無いので、`api_key` なら payg である。表に無い provider は auth.json で決め、そのエントリの `type` が `oauth` なら `subscription`、それ以外・エントリ無し・auth.json が無いときは `payg`。auth.json は `--auth`、無ければ `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json`。読むのは `type` だけで、鍵は出さない。
- slug プール: Cursor / Claude Code の slug の一覧は、全要素が同じ課金種別とみなす。`model-billing.sh` を呼ばず、実質は難易度だけの選択になる。
- エフォート: 選んだ1件のあと、「サブエージェント起動時のエフォート」のとおり、その起動ごとに PdM が判断する。`spec` / `execute` / `review` では、初回レビューで must-fix が空になることを目指して段を選ぶ。判断が付かないときは PdM の開始時エフォート（スナップショットの `effort=`。`range` の `baseline_effort=`）。上限は `max_effort`（未設定は `high`。「エフォート上限」）。
- ADR との関係: `.pistack/adr/effort.md` ADR-001 の「モデルの族と provider は変えない」は、一覧の中から選ぶ場合に限って変わる。一覧の外のモデルは選ばない。ADR の文言は PdM が `ichy-adr` で更新する。
- 回帰の再 fix との関係: 3ハーネスとも行う。モデルは通常どおり一覧を `implementer` の幅で絞って選ぶ。直前の `fix` より強いモデルを使った方が直せると判断するときだけ、`implementer` の幅に絞らずに一覧から強い要素を選ぶ（PdM より強くてもよい。一覧の外と `inherit` は選ばない）。強いモデルが一覧に無いことだけを理由に止めない。渡し方は上の表と同じである。`fix-record.sh --model` には、pi は `provider/model`、Cursor と Claude Code は渡した slug（継承したときは親のモデル。通常の `fix` と回帰の再 fix のどちらでも、親のモデルも分からなければ `-`）を書く。条件と手順は ichy-mode の SKILL.md の「回帰の再 fix」が正。
- arena との関係: 候補は PdM が一覧を implementer の幅で絞った中から、難易度とサブスク優先で2〜3件を選び、`--pick "<要素>,<要素>[,<要素>]"` で必ず渡す（`candidates` と `prepare` は `--pick` が無いと exit 1）。一覧の並び順では選ばない。幅の外の要素で件数を埋めない。`--pick` の要素は一覧の中にあり、重複せず、件数は2件以上 `min(3, 一覧の件数)` 以下でなければならず、違反は exit 1（worktree もブランチも作らない）。空の `--pick ""` も exit 1。judge は PdM が reviewer の幅で絞った中から、親と別 provider の1件を選び、`--judge "<要素>"` で渡す（親と別 provider の制約が優先）。`--judge` を省くと exit 1、空の `--judge ""` は exit 3 で、別の要素には戻らない。Claude Code は arena を起動しない。

## PdM 基準の強さの幅

PdM のモデルをセッションの基準点とし、サブエージェントのロール（`implementer` / `reviewer` / `techlead` / `staff`）ごとに、基準から見た強さの下限と上限を決める。フロンティアか非フロンティアかで区分けしない。

- ラベル: `weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準。順序は `weaker` < `same` < `stronger`。強さの順序表は持たない。各要素にどのラベルを付けるかは PdM の判断である。
- 幅は既定値に固定で、設定しない（`models.conf` に保存しない。旧版の強さの行は読まず、書き換えもしない）: `reviewer` と `techlead` は `same`〜`stronger`、`implementer` と `staff` は `weaker`〜`same`。回帰の再 fix の1回は、通常は `implementer` の幅を使い、直前の `fix` より強いモデルを使った方が直せると判断するときだけ `implementer` の幅を使わない（ichy-mode の SKILL.md の「回帰の再 fix」）。PdM はロールではないので `pdm` の幅は無い（不明なロールで exit 2）。
- 基準モデル: `ichy-models.sh range <role>` が `min=` / `max=` / `baseline=` / `baseline_effort=` / `source=` / `apply=` を出す。基準は ichy-mode 開始時に `bash <ichy-mode-dir>/scripts/pdm-baseline.sh capture` で取ったスナップショットだけを使う（`source=snapshot`）。実行中に `/model` 等で変わっても更新しない。`models.conf` の pdm 値は参照しない。capture が stdout に出す `snapshot=` の絶対パスを `<snapshot>` とし、読み取りは呼び出しごとに `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置して渡す（例: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>`、`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/pdm-baseline.sh show`）。export には頼らず、前の呼び出しのシェル状態を持ち越さない。エージェントセッション ID（上の「セッション ID」）があるときは capture の出力を前置しなくても `$TMPDIR` の `pistack-pdm-baseline-<repo>_<id>` から読めるが、ID が無いハーネスでは capture が実行ごとに `mktemp` の別ファイルを作るので、必ずこの env を前置する。スナップショットが無い、または開始時に concrete なモデルが取れなければ `baseline=none` `source=none` `apply=no` で、幅を適用しない。スナップショットが無いときも、`ICHY_MODE_PDM_BASELINE` / `ICHY_MODE_PDM_BASELINE_EFFORT` の env は基準にもエフォートにも使わない（show / range / lookup のすべて）。PdM のエフォートは `baseline_effort=` に記録・表示し、サブエージェントのエフォートの判断が付かないときの既定に使う。幅の判定はモデルの3水準のまま。

| ハーネス | 開始時の取得（`capture`） |
| --- | --- |
| pi | `PI_MODEL`（`PI_PROVIDER` があれば `provider/model`）。エフォートは `PI_REASONING_LEVEL` |
| Cursor | `--slug` があればその slug。無ければ title hook（`hooks/pistack-title.mjs`）の状態ファイル `${TMPDIR:-/tmp}/pistack-hook-title-cursor-<`CURSOR_SESSION_ID` の `/` と `:` を `_` にしたもの>` の JSON の `model`。状態ファイルが無い・`model` が無い・`inherit` なら `baseline=none` `apply=no`。エフォートは slug の接尾辞 |
| Claude Code | `ANTHROPIC_MODEL`。エフォートは `CLAUDE_CODE_EFFORT_LEVEL`。無ければ PdM が自分の開始時の段を `capture --effort <段>` で渡す。どちらも無ければ `effort=` は空（モデル名から段を補わない） |

`capture --effort <段>` は3ハーネスとも、env や slug より優先して開始時エフォートにする。モデルが取れないとき（`baseline=none` / `apply=no`）も、渡した段は記録する（モデルは推測しない）。

- 絞り方: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter --role <role> --entries "<一覧>" --label "<要素>=<ラベル>" ...` が、範囲内の要素（ラベルを付けなかった要素を含む）を一覧の順で出す。範囲内が1件も無いときは、基準点に最も近い要素（`same` が距離 0、`weaker` / `stronger` が距離 1）へフォールバックして出す。stderr に `strength-range: mode=<off|in-range|nearest>`。`apply=no` なら一覧をそのまま出す。`--count <n>` は範囲内を先に、足りない分を基準点に近い順で足して `min(n, 件数)` 件を出す。一覧に無い要素へのラベル、不正なラベル、重複は exit 2、出す要素が無いときは exit 1。
- サブエージェントの起動時の選出: 一覧（`list`）を `filter` でサブエージェントのロールの幅に絞り、その出力の中から難易度とサブスク優先で1件を選ぶ。判断が付かないときは `inherit`（モデルを渡さず親を継承する）。`filter` が 0 以外で終わったときは、幅を使わず一覧から選ぶ。
- arena 候補: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range implementer` と `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter --role implementer --entries "<一覧>" --label "<要素>=<ラベル>" ...`（`--count` は付けない）を実行し、stderr が `mode=in-range` のときだけ、その出力から PdM が難易度とサブスク優先で2〜3件を選んで `arena.sh candidates` / `prepare` に `--pick` で渡す（出力の並びでは選ばない）。`apply=no` のときは一覧全体から同じ規則で選ぶ。候補が1件だけなら、その1件を `--pick` に渡す。0件、`mode=nearest`、0 以外の終了、または2件以上を選ぶ判断が付かないときは `--pick ""`（exit 1 で不発）を渡す。judge の元は `strength-range.sh filter --role reviewer --entries "<一覧>" ...` の出力のうち親と別 provider のものから、PdM が難易度とサブスク優先で1件を選び、`arena.sh prepare` / `pick-judge` に `--judge "<要素>"` で渡す。該当が無い、`mode=nearest`、0 以外の終了、または判断が付かないときは `--judge ""`（exit 3 で不発）を渡す。`arena.sh` の `prepare` / `pick-judge` は `--parent` が無いときだけスナップショットを読む（Cursor では `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。`candidates` は読まない）。強さの判断が付かない要素はラベルを付けずに絞り（範囲内として残る）、課金種別の判断が付かないときは難易度だけで選ぶ。
- 利用上限（pi）: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/quota-fallback.sh select ...` に `--strength "<要素>=<ラベル>"` を要素ごとに付ける（`inherit` にも付けてよい）。範囲外の要素は飛ばす。範囲内で採れる候補が無いときは、範囲外の候補を基準点からの距離が同じものごとにまとめ、近い組から試す（組の中では下の選出順で採る）。具体候補をすべて試し終えてから、暗黙の inherit を1回だけ試す（`inherit` のラベルに関係なく最後。解決が失敗モデルと同じ、inherit を除外済み、または解決した親の組を除外済みなら停止）。失敗モデルの価格が判定不能なときも、具体候補を比べずに同じ最後の判定へ進む。ラベルは `inherit` を含めて、選出と state の更新の前に検証する。不正なラベル、一覧に無い要素、同じ要素への重複は exit 2。`--strength` を付けないとき、または `apply=no` のときは幅を使わない。回帰の再 fix で通常の `implementer` の幅で選ぶときは、ほかの起動と同じく `--strength` を付ける。強いモデルを使うと判断したときだけ `--strength` を付けず、強いと判断しなかった要素と `inherit` を `--exclude` で外す。

## arena

arena の候補の列、judge の選び方、サブエージェントの起動の仕方はハーネスごとに違う。judge は親と別ベンダーの reviewer が1回行う（ASK の確定事項）。`arena.sh` は、ハーネスごとに次のとおり動く。

| ハーネス | 候補の列 | judge の選び方 | 候補・サブエージェントの起動 | arena |
| --- | --- | --- | --- | --- |
| pi | `[pi]` の `pool` から PdM が implementer の幅で選んだ2〜3件（`--pick` が必須。一覧の先頭からは取らない） | `--judge` で PdM が reviewer の幅から選んだ1件（`PI_PROVIDER` と違う provider。一覧の順では選ばない） | `arena.sh fanout` / `frame` / `judge` / `graft`（`dispatch.sh --async` と `dispatch.sh`） | 起動する |
| cursor | `[cursor]` の `cursor_pool` から PdM が implementer の幅で選んだ2〜3件（slug。`--pick` が必須） | `--judge` で PdM が reviewer の幅から選んだ1件（親の slug（`--parent`、無ければ開始時スナップショットの `baseline`。読めなければ exit 3）と vendor が違うもの。一覧の順では選ばない） | `arena.sh tasks` / `task` で task 文を得て、候補は Task の `run_in_background: true`、frame / judge / graft は Task（`model` は slug） | 起動する |
| claude | なし | なし。Claude Code のモデルは全部 Anthropic なので、別ベンダーの judge が存在しない | — | 起動しない（exit 3） |

vendor は slug の接頭辞で決める（`claude*` → anthropic、`gpt*` / `o1*` / `o3*` / `o4*` / `codex*` → openai、`gemini*` → google、`grok*` → xai、それ以外は最初の区切りまで）。

- `arena.sh` は、起動しないハーネスの `candidates` / `pick-judge` / `prepare` を exit 3 で止める。`frame` / `fanout` / `judge` / `graft` は pi 以外で exit 1（Task で起動する手順へ誘導する）。
- Cursor の候補の並列は Task の `run_in_background: true` で行う。候補の列は slug で、`provider` は vendor として扱う。
- 表の `run_in_background` の行（Cursor / Claude の `true`）は、Cursor の arena の候補だけに当てはまる。
- `prepare` は選んだ judge を run dir の `judge` に残す。pi の `judge` はそれを使い、Cursor は `arena.sh show-judge --run <dir>` の `model=` を使う。`--judge ""`（空）は exit 3 で、別の要素には戻らない。`--judge` を省くと exit 1。`<run>/judge` が無い `judge` は exit 1 で、起動しない。
- pi のサブエージェントのモデルとエフォート: `frame` / `graft` は、PdM がその起動のロールの幅で一覧から選んだ1件を `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` としてその1回だけ前置する（例: `ICHY_MODE_PROVIDER=<p> ICHY_MODE_MODEL=<m> ICHY_MODE_THINKING=<段> ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh frame ...`）（一覧が無ければ前置しない）。`judge` のモデルは `prepare` の記録。段は、前置した `ICHY_MODE_THINKING`（`frame` / `judge` / `graft`）、`fanout --efforts "<段>,..."`（候補の順。空は既定）で渡す。渡さない起動は開始時エフォート（`range` の `baseline_effort=`）を使う。どちらも上限 `max_effort`（未設定は `high`）を超える段はその上限にし、`off` / `none` は渡さない。読めないときは `high` で継続する。

### Cursor の arena 手順

`ichy-mode` の SKILL.md の手順 0〜9 のうち、3〜7 を次に置き換える。0 と 2 は `--parent` を付け、1・8・9 は SKILL.md のとおり。親の slug は `--parent`、無ければ開始時スナップショットの `baseline`（`--parent` を付けない `pick-judge` と `prepare` は `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する）。`arena.sh` の `frame` / `fanout` / `judge` / `graft` は cursor では exit 1 になる。

- C0（手順 0）: `arena.sh pick-judge --parent <親 slug> --judge "<reviewer の幅から選んだ1件>"`。不発の事前判定だけに使い、ここの `model=` は起動に使わない。exit 3 なら止める。`--judge` の選び方と、`mode=nearest` のときの `--judge ""` は SKILL.md の手順 0 と同じ。
- C2（手順 2）: `arena.sh prepare --cwd <cwd> --parent <親 slug> --judge "<C0 と同じ要素>" --pick "<implementer の幅から選んだ2〜3件>"`。`--judge` と `--pick` は必ず付ける（省くと exit 1）。slug の一覧は全要素が同じ課金種別なので、サブスク優先の入れ替えはしない。
- エフォート（C3〜C7 の候補・judge・graft すべて）: Task の `model` に渡す slug は、通常の起動と同じく「サブエージェント起動時のエフォート」で接尾辞を替えてから渡す。その起動ごとに判断した段、付かなければ開始時エフォート（`baseline_effort=`）を `effort-slug.sh --slug <slug> --effort <段>` に渡し、stdout の slug を使う。上限は `max_effort`（未設定は `high`。`…-xhigh` の slug も、上限が `high` ならそのままにせず `high` にする）。報告のモデル行は実際に渡した slug である。
- C3（手順 3）: `arena.sh task frame --run <dir> --arena <ARENA> --title <タイトル> --review <REVIEW>` の出力を、Task（`subagent_type`: `generalPurpose`、`model`: `cursor_pool` を techlead の幅で絞って選んだ slug の接尾辞を調整した値。一覧が無ければ省く、`run_in_background`: `false`）の prompt にして起動し、戻りを待つ。prompt の先頭は `Read <ichy-retrospective の SKILL.md または SKILL.en.md の絶対パス（言語の選択規則）> before anything else.`。
- C4（手順 4）: `arena.sh tasks --run <dir> --arena <ARENA> --spec <SPEC> --judgement <なし または ASK の絶対パス>` が `c<n>|<slug>|<worktree>|<task file>` を1行ずつ出す。行ごとに Task を1件ずつ起動する（`subagent_type`: `generalPurpose`、`model`: その行の slug の接尾辞を調整した値、`run_in_background`: `true`）。prompt は、先頭に `Read <ichy-execute の SKILL.md または SKILL.en.md の絶対パス（言語の選択規則）> before anything else.`、次に「作業ディレクトリはこの行の worktree（絶対パス）。主作業ツリーには触らない」、続けて `<task file>` の中身、最後に「共通の規則」のブロック。起動の前に `bash <skill-dir>/scripts/arena.sh snapshot --run <dir>` を実行し、主作業ツリーの状態を `<run>/main.snapshot` に控えさせる（`git status --porcelain` と `git diff HEAD | sha256sum` に当たる値と、未追跡ファイルの中身のハッシュ。すでに変更済みのファイルへの書き込みも検出するため）。PdM は自分で控えない。
- C5（手順 4 の判定と 5）: 全候補の Task が戻るまで待つ（全件の完了通知を受けるまで collect しない）。戻ったあと `bash <skill-dir>/scripts/arena.sh verify-main --run <dir>` を実行する。exit 0（`main=unchanged`）のときだけ先へ進む。exit 1（`main=changed` と変わった項目）なら候補が主作業ツリーに書いたので、`collect` と `finish` だけ行って回帰で人に返して止める。PdM は自分で比べない。失敗の戻りとは、Task がエラーで終わったとき、または戻りに最終要約が無いときである。失敗の戻りごとに、`bash <skill-dir>/scripts/arena.sh mark-failed --run <dir> --candidate c<n> --reason "<理由を短く>"` を実行する（失敗した候補を起動し直さない）。そのあと、失敗の有無によらず `arena.sh collect --run <dir>` を実行し、SKILL.md の手順 5 のとおり `next=` に従う。`next=judge`（使える候補が2件以上）なら C6 へ進み、`next=finish` なら C6 と C7 を行わず、`finish` だけ行って回帰で人に返して止める。
- C6（手順 6）: `arena.sh task judge --run <dir> --arena <ARENA> --title <タイトル>` の出力を、Task（`subagent_type`: `generalPurpose`、`model`: `arena.sh show-judge --run <dir>` の `model=`（`prepare` が保存した judge。C0 の値ではない）の接尾辞を調整した値、`run_in_background`: `false`）の prompt にする。prompt の先頭は `Read <ichy-review の SKILL.md または SKILL.en.md の絶対パス（言語の選択規則）> before anything else.`。
- C7（手順 7）: `arena.sh task graft --run <dir> --arena <ARENA> --spec <SPEC> --title <タイトル> --judgement <なし または ASK の絶対パス>` の出力を、Task（`subagent_type`: `generalPurpose`、`model`: `cursor_pool` を implementer の幅で絞って選んだ slug の接尾辞を調整した値。一覧が無ければ省く、`run_in_background`: `false`）の prompt にする。prompt の先頭は `Read <ichy-execute の SKILL.md または SKILL.en.md の絶対パス（言語の選択規則）> before anything else.`。作業ディレクトリは主作業ツリー。
- frame・候補・judge・graft の prompt の最後には「共通の規則」のブロックを書く。`run_in_background: true` は候補の Task だけである。

## ネスト禁止

- pi: `dispatch.sh` が `ICHY_MODE_SUBAGENT=1` を拒否する（exit 4）。環境変数で機械的に止まる。
- Cursor / Claude Code: タスク文の「共通の規則」に「サブエージェントを起動しない」と書く。サブエージェントは Task / `Agent` を呼ばない。機械的な禁止は無い。
- 経緯: 以前はワーカーごとのサブエージェント定義を配布し、Claude Code のネスト禁止を `disallowedTools: Agent` で機械的に担保していた。当初の判断は「Claude の agent 定義に `tools:` を書く（共有ファイル）」だったが、1行カンマ区切りの `tools:` を実際に読む Cursor のパーサ都合で `disallowedTools: Agent` を採用した。その根拠は `tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md`。その後、Cursor の `/` の候補が `~/.cursor/agents` と `~/.claude/agents` の定義を全件載せ、定義の側では隠せないため、両ハーネスで配布をやめた。Claude Code の担保がタスク文だけになることは、ユーザが了承している。

## サブエージェントの質問

3ハーネスともサブエージェントはユーザに質問できない。`ichy-ask` は対話専用で、サブエージェントから起動しない。セッショントークは PdM がインラインで実行し、ASK ファイルだけを PdM が書く。`判断:` の行が無いときだけ、サブエージェントは確認事項を最終メッセージに question として1つ返す。

## リンク先と配布

`scripts/link.sh` が次へリンクする。ユーザースキルディレクトリへリンクするスキルは `ichy-mode`、`ichy-setup` の2つだけで、3ハーネスとも同じ規則である。内部スキル8つ（`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`）は3ハーネスとも配布しない（ユーザースキルディレクトリへリンクせず、スラッシュ候補に出ない）。`--dry-run` は何も作らず削除もしない（削除対象があれば `would unlink <path>`、リンク対象なら `would link <path> -> <src>` を出す）。`--unlink` は symlink だけを外す。

| 種類 | pi | Cursor | Claude Code |
| --- | --- | --- | --- |
| bin | `~/.local/bin/<name>`（`PISTACK_BIN_DIR`） | — | — |
| skills | `~/.agents/skills/<name>`（`ichy-mode` / `ichy-setup` のみ） | `~/.cursor/skills/<name>`（`ichy-mode` / `ichy-setup` のみ） | `~/.claude/skills/<name>`（`ichy-mode` / `ichy-setup` のみ） |
| extensions | `~/.pi/agent/extensions/<file>` | — | — |
| hooks | — | `~/.cursor/hooks/pistack-title.mjs`（`~/.cursor/hooks.json` に登録） | `~/.claude/hooks/pistack-title.mjs`（`~/.claude/settings.json` の `hooks` に登録） |

- 旧版の `link.sh` が作った古い内部スキルのリンクは、通常のリンク実行と `--unlink` が3つのユーザースキルディレクトリから掃除する。対象は、内部スキル名の位置にある symlink で、リンク先をリンクの置かれたディレクトリ基準で絶対パスにし `.` / `..` を字句的に畳んだときにリポジトリの `skills/<name>` と一致するものだけである（リンク先の実在は問わない）。
- 内部スキル名の位置に、symlink でない実体や別の場所を指す symlink があるときは削除・上書きしない。通常実行は `skip:` を stderr に出して exit 1、`--unlink` はそれを残して exit 0 にする。`--dry-run` は衝突があれば `skip:` を出して exit 1 になり、何も変更しない。
- サブエージェント定義は、どのハーネスにも配布しない。旧版の `link.sh` が `~/.cursor/agents` と `~/.claude/agents` に作った5つのリンク（`ichy-cleanup.md` / `ichy-execute.md` / `ichy-fix.md` / `ichy-retrospective.md` / `ichy-review.md`）は、通常のリンク実行と `--unlink` が外す。判定は上の内部スキルのリンクと同じで、比べる先はリポジトリの `agents/<name>.md`（今は無い）である。この5つの名前の位置に、symlink でない実体や別の場所を指す symlink があるときも削除・上書きしないが、そこには何も置かないので衝突とは扱わない。通常実行と `--dry-run` は `skip:` を stderr に出すだけで終了コードは変えず、`--unlink` は残す。ほかの定義には触らない。
- `skills/<name>/HOSTS.md` は `../../shared/hosts.md` への symlink として置く（10スキルすべて）。配布リンクされる `ichy-mode` / `ichy-setup` からも、リポジトリ内の絶対パスからも読める。
- サブエージェントは3ハーネスともユーザースキルディレクトリを見ず、リポジトリの `skills/<name>/SKILL.md` または `SKILL.en.md` の絶対パスを読む（「サブエージェントの起動方法」の絶対パス指定。言語の選択規則）。

## サブエージェントのモデル表示

PdM の最終報告の「モデル」行は、サブエージェントが自分で書いたモデルを使わない。書式は `<provider>/<model> <effort>`。model が空なら `inherit`（effort があれば `inherit <effort>`）。provider が空で model があるときは `inherit/<model>`。effort が空なら付けない。

### pi

`dispatch.sh` は、`--dry-run` でないとき、サブエージェントの起動前に stderr へ1行出す。値は dry-run の `provider` / `model` / `thinking` と同じ解決値である。

親がその1回だけ前置した `ICHY_MODE_THINKING` は明示 env としてこの解決に入る。報告に使うのはこの解決値であり、一覧の値そのものではない。

`dispatch: model <role> <skill> <label>`

`role` は `review` / `fix` / `spec` / `execute` / `cleanup` / `retro`。`skill` は `ichy-review` / `ichy-fix` / `ichy-execute` / `ichy-cleanup` / `ichy-retrospective`。`retro` の skill は `ichy-retrospective`、`spec` の skill は `ichy-execute`。

同じ skill と label と role を状態ファイルへ書く。パスは `ICHY_MODE_TITLE_STATE` が空でなければそのファイル。空なら `${TMPDIR:-/tmp}/pistack-subagent-title-<key>` で、`<key>` はリポジトリルートの実パスと、親セッションの id（空なら親の cwd の実パス）を `/` でつないだ文字列の `/` と `:` を `_` にしたもの。1行目が skill、2行目が label、3行目が期限（epoch 秒。`--timeout` + 60秒）、4行目が role。`bin/ichy-durable` は、4行目の role が `spec` なら skill が `ichy-execute` でも工程を `spec` にする。書けないときは警告を1行出して続行し、サブエージェントは起動する。サブエージェントの終了時（成功、失敗、タイムアウト、シグナル）に消す。`--dry-run` では行もファイルも出さない。

セッション id は両者で同じ値を使う。`dispatch.sh` は bash ツールが子に注入する `PI_SESSION_ID` を読む。pi は `PI_SESSION_ID` を bash / powershell ツールの子プロセスにだけ注入し、拡張の `process.env` には入れない。したがって拡張は環境変数ではなく、`ExtensionContext` の `ctx.sessionManager.getSessionId()` を key にする（環境変数は ctx から取れないときの上書きにだけ使う）。この一致は bash ツールが `PI_SESSION_ID` を子に注入する構成（pi の既定）が前提である。`exposeSessionEnvironment: false` で bash ツールを作り直す構成ではタイトルは出ない（stderr のモデル行と PdM の報告は影響を受けない）。

`extensions/pistack-title.ts` がこのファイルを読む。bash の出力は解析しない。コマンドは、自分でやるステップの開始の合図（下の「自分でやるステップの開始の合図」）の実行だけを見る。ファイルがある間、タイトルはサブエージェントの skill と label になり、先頭の記号は `▶` になる。ダイアログの表示中は `?`、中断の前から残っているファイルのサブエージェントは、次の run でも `●` である（新しいサブエージェントが起動すれば `▶`）。消えたら直近の pistack スキル名に戻す。ichy-mode の実行中なら `ichy-mode` に戻る。サブエージェントのスキル名は残さない。SIGKILL などで残ったファイルは、3行目の期限を過ぎると無視する。期限が無いファイル（旧 dispatch や手書き）は、更新から6時間を過ぎると無視する。タイトルに使う前に制御文字を落とし、所有者が自分でないファイルは読まない。

セッションの slug が決まると、親とサブエージェントのどちらの表示でも、`π - <dir>` の代わりに slug を出す。`session-claim.sh` は、`acquire` と `run` の取得、`heartbeat` が成功したとき、実行したディレクトリの `.pistack/tmp/titles/pi-<id>` に slug を1行で書く。`<id>` はセッション ID の `/` と `:` を `_` にしたもの。書けないときは警告を1行出して続行する。`release` では触らない。拡張は `ctx.cwd` から上へ、自分のセッション ID のファイルだけを探し、複数見つかれば一番新しいものを使う。通常ファイルで所有者が自分のものだけを読み、使えない値のときは今の slug を保つ。読むのは、タイトルを書き直すとき、サブエージェントの表示を始めるとき、bash の結果が来たときだけである。`session_shutdown` の reason が `quit` なら、見つかった自分のファイルをすべて消す。

`--verbose` の argv はこの行とは別である。サブエージェントの stderr を tail するのは `--verbose` かサブエージェントの失敗のときだけである。

### Cursor / Claude Code

`dispatch.sh` と、`dispatch.sh` が書く状態ファイルは使わない。報告の値は Task / `Agent` に渡した model slug である。省略したときは `inherit`。effort は付けない。渡す slug は、その起動でエフォート接尾辞を替えたあとである。一覧の slug そのものではない。

ターミナルタイトルは `hooks/pistack-title.mjs` が出す。`Agent`（`Task`）の起動前の hook で、プロンプトの先頭の `Read <SKILL.md の絶対パス> before anything else.` が指すスキルと `model`（省略は `inherit`）からサブエージェントのタイトルを出し、同期の呼び出しは終了後の PostToolUse で、バックグラウンド起動（Claude Code は `tool_response` が `isAsync` / `async_launched`）は `SubagentStop` で `agent_id` が一致するサブエージェントを消して親に戻す。値は報告と同じく、渡した slug である。`SubagentStop` も `scripts/link.sh` が登録する。

セッションの slug が決まると、親とサブエージェントのどちらの表示でも、`CC - <dir>` の代わりにセッションの slug を出す。書く側は pi と同じ `session-claim.sh` で、ファイルは `.pistack/tmp/titles/claude-<id>` か `.pistack/tmp/titles/cursor-<id>` である。hook は入力の `session_id`（Cursor は `conversation_id`）のファイルだけを、入力の作業ディレクトリ、次に `CLAUDE_PROJECT_DIR` から上へ探す。読む条件は pi と同じである。取り込み済みのものより古いファイルは使わない。`agent_id` がある hook は読まない。読んだ slug は hook の状態ファイルに残すので、見つからないときも前の slug を出す。`SessionEnd` で自分のファイルを消す。

先頭の記号は、実行中が `●`、最初のサブエージェントの起動か、PdM が自分でやるステップの開始の合図からターンが完了、質問、中断、API エラーのどれかで終わるまで（自律走行）が `▶`、完了が `✓` である。質問で終わったターンと、答えを待つ許可確認やダイアログの表示中に `?` になる。Claude Code で API エラーにより終わったターンも、`StopFailure` で `?` になる（裏のサブエージェントが残る間は、その表示の記号が先である。実機では未確認）。質問かどうかは最後の応答の末尾の文からの近似で、Claude Code は `Stop` の `last_assistant_message`、Cursor は `afterAgentResponse` の `text` を見る。Claude Code で裏のタスクが残る `Stop` は、残りがシェルだけの質問なら `?`、それ以外は実行中の記号（自律走行中なら `▶`）である。裏のサブエージェントが終わったあとの自動の再開では `▶` を続け、`UserPromptSubmit` の `prompt` の先頭（`<task-notification>` か `<agent-message>`）でユーザの入力と見分ける。許可確認とダイアログは Claude Code だけで、`PermissionRequest`、`PostToolBatch`、`Notification`（`permission_prompt`）、`Elicitation`、`ElicitationResult`、`Interrupt` を使う。API エラーには `StopFailure` を使う。Cursor には表示を知らせる hook が無いので検知できない。どれも `scripts/link.sh` が登録する。記号の優先順と制約は `docs/title-marks.md` の「記号の決まり方」にある。タイトルを書く仕組みは `docs/title.md` にある。

### 委譲の一言

サブエージェントを起動する直前に PdM が出す一文（ichy-mode の SKILL.md「委譲の一言」）の値も、報告と同じ書式・同じ取り方に従う。その起動に実際に渡す値であり、一覧の値ではない。サブエージェントが自分で書いたモデルは使わない。

- pi: サブエージェントを起動する前に、起動と同じ引数（`--title` / `--task` など）と、同じ前置の環境変数（`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`）で `dispatch.sh --dry-run` を1回実行し、出力の `provider=` / `model=` / `thinking=` を読む。`--dry-run` はサブエージェントを起動せず、stderr の行も状態ファイルも作らない。値は報告の pi の書式で組む（model が空なら `inherit`、provider が空で model があれば `inherit/<model>`、thinking が空なら付けない）。その後、同じ前置で実際に起動する。
- Cursor / Claude Code: Task / `Agent` に渡す model slug（エフォートを替えたあとの値）をそのまま使う。省略したときは `inherit`。effort は付けない。

### 自分でやるステップの開始の合図

PdM が自分でやるステップの前と、「席を外せる一言」の前に `bash <skill-dir>/scripts/self-step-start.sh`（`<skill-dir>` は `skills/ichy-mode` の絶対パス）を単独で実行すると、タイトルの記号が `▶` になる。いつ実行するかは ichy-mode の SKILL.md の手順の3と「席を外せる一言」が正である。ここは検知だけを書く。

- Claude Code / Cursor: hook が `PreToolUse`（`preToolUse`）の `Bash` / `Shell` の `command` を見る。`agent_id` のある呼び出し（サブエージェントの中）は見ない。
- pi: 拡張が `tool_execution_start` の `bash` の `command` を、run 中だけ見る。
- 一致は、コマンド全体がこのスクリプトの実行（`bash <パス>` か `<パス>`）で、実パスがこのリポジトリのスクリプトのときだけである。引数、連結、リダイレクトがあれば一致しない。
- スクリプトは何も変えず、何も出力しない。hook が無い環境でも exit 0 である。`ICHY_MODE_SUBAGENT=1` では exit 3 で拒否する。

## サブエージェント起動時のエフォート

エフォートは設定に保存しない。親がその起動の中身で選んだエフォートだけを、その起動に使う。判断が付かないときは、PdM の開始時エフォート（スナップショットの `effort=`。`range` の `baseline_effort=`）を使う。モデルを一覧から選んだあとも同じである（「難易度で一覧から選ぶ」）。一覧の中から選ぶ場合を除き、モデルの族と provider は変えない。`models.conf` は書き換えない。判断の手順は ichy-mode の SKILL.md にある。ここは渡し方だけを書く。

### pi

その1回の `dispatch.sh` だけ、選んだ値を `ICHY_MODE_THINKING` として命令の前置で付ける。後続のサブエージェントへ export しない。優先順は、明示 env > 開始時エフォート > 親の `PI_REASONING_LEVEL` である。`dispatch.sh` は前置が無いとき、開始時エフォートを `range` の `baseline_effort=` から読み、上限 `max_effort`（未設定は `high`）を超える段はその上限にして渡し、`off` / `none` なら段を渡さない（実行中に変わった `PI_REASONING_LEVEL` も渡さない）。上限が読めないときは `high` で継続する。親の `PI_REASONING_LEVEL` を使うのは、開始時エフォートが記録されていないときだけである。判断が付かずに開始時エフォートを使う起動は、前置しない。選んだ値が、この優先順で付く値と同じときも前置しない。選んだ値も開始時エフォートも親の値も無いときは thinking を足さない。`off` と `none` は前置しない。

### Cursor / Claude Code

解決した slug のエフォート接尾辞だけを替えてから、Task / `Agent` の `model` に渡す。明示 env（`ICHY_MODE_CURSOR_MODEL` / `ICHY_MODE_CLAUDE_MODEL`）も基の slug であり、エフォートの固定ではない。一覧の slug も同じである。

替え方は `bash <skill-dir>/scripts/effort-slug.sh --slug <slug> --effort <level>` である。stdout の1行が新しい slug である。難易度の判断はスクリプトがしない。同じエフォートなら元の slug が返る。接尾辞が無ければ、族を推測して slug を作らず、そのまま起動する。level が8語の外、引数が不正のときは exit 2 で、stdout に slug を出さない。そのときも族を推測して slug を作らず、解決した値のまま起動する。`inherit` と、接尾辞の無いモデル名も同じである。

末尾の `fast` はエフォートではない。エフォートは `fast` の直前のトークンであり、`fast` は残す。直前がエフォート語でなければ exit 2 とし、そのまま起動する。

使える段の語は `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max` である。`off` と `none` は親が選ばない。親が選ぶ段の上限は `max_effort`（未設定は `high`）である。上限より上の段は選ばない。開始時エフォートや slug の段がその上でも、その起動では上限の段を使う。

`--show --slug <slug>` は、今のエフォートトークンだけを stdout に出す。無ければ exit 2。

### 報告

報告のモデル行は、一覧の値ではなく、その起動に実際に渡した値である。サブエージェントが自分で書いたモデルは使わない。pi は `dispatch.sh` が stderr に出した label である。前置した `ICHY_MODE_THINKING` は明示 env としてその label に入る。Cursor / Claude Code は Task / `Agent` に渡した slug だけである。effort を別に足さない。省略したときは `inherit`。

## 実績の記録

- pi: `dispatch.sh` が起動ごとに自動で記録する（step は `ICHY_RUN_STEP`、なければ role。slug は `ICHY_RUN_SLUG`、なければ `--title`）。PdM は `start` / `finish` を呼ばない（二重になる）。slug があるステップには `execute` と `cleanup` でも `--title` を渡す。
- Cursor / Claude Code: PdM が、Task / `Agent` の起動（再起動と arena を含む）の直前に、そのセッションの作業ディレクトリで `bash <skill-dir>/scripts/run-record.sh start --step <step> --client <cursor|claude> --slug <slug> --model <実際に渡した slug（省略は inherit）> --cwd <作業ディレクトリ>` を実行し、出力の ID を控える。戻った直後に `bash <skill-dir>/scripts/run-record.sh finish --id <ID> --outcome <outcome> --exit <終了コード> --cwd <作業ディレクトリ>` を実行する。`<outcome>` は `ok` / `fail` / `usage-limit` / `interrupted` / `timeout` / `canceled` のどれか。対応は、正常に戻ったら `ok`、エラーで終わったら `fail`、利用上限は `usage-limit`、接続の中断は `interrupted`、時間切れは `timeout`、中止は `canceled`。終了コードが無いとき（Task / `Agent` は返さない）は `--exit` を省く。
- 記録は `<project>/.pistack/tmp/db/stats.db` の `runs` 表である（旧版の `locks.db` の `runs` 表は移行する）。`ICHY_RUN_RECORD=0` で止められる。記録の失敗でステップを止めない。

## コミットとプルリクエスト

main に入れる変更の扱いだけが環境で分かれる。判定はリポジトリの `scripts/commit-mode.sh` が stdout に `pr` / `resolved` / `none` のどれかを1行出す。

| 条件 | 結果 |
| --- | --- |
| `ICHY_COMMIT_MODE` が `pr` / `resolved` / `none` のどれか | その値。それ以外の値は exit 2 |
| 未設定で、`CURSOR_AGENT` があり `CURSOR_CONVERSATION_ID` が `bc-` で始まる | `pr`（Cursor Cloud Agent。main へ入れるにはプルリクエストが必要） |
| 未設定で、`CLAUDE_CODE_REMOTE` が `true` | `pr`（クラウドの Claude Code。main へ入れるにはプルリクエストが必要） |
| それ以外（pi、手元の Cursor、手元の Claude Code） | `resolved` |

- `resolved`: 残0件でセッションを完了したときだけ、`ichy-mode`（PdM）がそのセッションの変更を1コミットにする。プッシュもプルリクエストもしない。例外は `ichy-adr` で、commit-mode にかかわらず実行の最後に自身の変更だけを1コミットする（プッシュしない）。ichy-mode の起動時のレイアウトの後始末も（手元では origin を取得しない）、`.pistack/.gitignore` が無ければ作成し、無視されていなければ commit-mode にかかわらずその1ファイルだけを1コミットする（プッシュしない）。それ以外のコミットとプッシュは、依頼があったときだけ行う。ユーザが手元で使う開発環境の既定はこちらである。条件と対象は ichy-mode の SKILL.md「セッション完了のコミット」が正。
- `none`: PdM とサブエージェントはコミットもプッシュもしない。依頼があったときだけ行う。`ICHY_COMMIT_MODE=none` を明示したときだけこの値になる。例外は `ichy-adr` で、commit-mode にかかわらず実行の最後に自身の変更だけを1コミットする（プッシュしない）。ichy-mode の起動時のレイアウトの後始末による `.pistack/.gitignore` の1コミットも例外である（プッシュしない）。
- `pr`: 変更を残した作業が終わったら、依頼が無くてもコミットし、プッシュし、プルリクエストを作る。差分が無いときは作らない。ブランチ名と PR の作り方は、そのクラウド実行環境が定めるものに従う。サブエージェントのコミットには `.pistack/claims/` を含めない。`ichy-adr` は commit-mode にかかわらず実行の最後に自身の変更だけを1コミットし、`pr` ではそのコミットもプッシュし、作業ブランチにプルリクエストが無ければ作る。ichy-mode の起動時のレイアウトの後始末による `.pistack/.gitignore` の1コミットはプッシュしない。
- Issue の番号: サブエージェント（`ichy-execute` / `ichy-fix`）は、タスクに `Issue:` の行があり、自分がコミットするときだけ、実装・修正のコミットの件名を `bash <ichy-mode-dir>/scripts/issue-refs.sh subject --subject "<件名>" <番号> ...` の出力にする。件名の末尾に `(refs #65)` が付く（`<ichy-mode-dir>` は `skills/ichy-mode` の絶対パス。各スキルのディレクトリから見て `../ichy-mode`）。`.pistack/` だけのコミット（着手の前の ASK、レビュー結果、RETRO など）と cleanup の削除コミットには付けない。行が無ければ付けず、番号を聞かず、推測もしない。Issue を閉じるキーワード（closes / fixes など）は使わない。`resolved` の完了の1コミットには、PdM が `session-commit.sh --issue` で付ける。番号の確認と記録は ichy-mode の SKILL.md「Issue の番号」が正。

`ichy-retrospective` は、今回保存または更新した RETRO が差分にあるときだけ作る。対象が 0 件、またはすべて skip で差分が無いときは作らない。`ichy-execute` も実装の差分があるときだけ作る。例外として、`pr` で `制約` にコミットする ASK のパスが書かれているときは、着手の前にその ASK をコミットしてプッシュする（ichy-mode の SKILL.md「フェーズへの分割」）。`ichy-mode` 自身は、`resolved` のときのセッション完了の1コミットだけを行い、それ以外はコミットしない。`pr` と `none` ではコミットしない（`ichy-adr` をインラインで実行したときの `ichy-adr` 自身のコミットと、ichy-mode の起動時のレイアウトの後始末による `.pistack/.gitignore` の1コミットを除く）。`ichy-adr` は commit-mode にかかわらず、実行の最後にその実行で変更したパス（`.pistack/adr` 配下、設定があるときの翻訳版と翻訳状態ファイル、削除した RETRO、作ったタスクメモ）だけを1コミットする。`pr` では、ichy-adr が RETRO を消す前に作ったメモだけをコミットしてプッシュし（ichy-adr の SKILL.md の手順7）、最後の1コミットもプッシュして、作業ブランチにプルリクエストが無ければ作る。`none` と `resolved` ではプッシュしない。サブエージェントは `resolved` でもコミットもプッシュもしない（`ichy-cleanup` が仕様どおり行う削除コミットは除く）。サブエージェントがコミットするときも `.pistack/claims/` は含めない。`none` と `resolved` のとき、サブエージェントへ渡す制約は「コミット・プッシュしない」。`pr` のときは「変更をプルリクエストにする」。

## 利用上限

再起動の回数、セッショントークの1回との分離、最大3周に数えないこと、席を外せる一言を出さないこと、モデル行は実際に渡した値であること、`残` の1行は ichy-mode の SKILL.md が正。ここは検出と、候補の渡し方だけを書く。

### pi

`dispatch.sh` は、`[pi]` の `pool`（一覧）が設定されていて、サブエージェントの終了が 0 でも 124 でもなく、サブエージェントの stderr が終端パターンに一致するときだけ exit 5 を返し、stderr に `dispatch: usage limit` を出す。未設定、または値が読めないときは終了コードを変えない。dispatch 自身の 2 / 3 / 4 の意味は変えない。サブエージェントの終了コードは 0 と 124 以外なら 5 にし得る。`0` と `124` はパターンがあっても変えない。利用上限は exit 5 かつ stderr に `dispatch: usage limit` があるときだけである。行が無い exit 5 はサブエージェントの失敗であり、再起動しない。

終端パターンは `skills/ichy-mode/scripts/quota-fallback.sh` だけが持つ。大文字小文字を区別する部分文字列である。`GoUsageLimitError` / `FreeUsageLimitError` / `Monthly usage limit reached` / `available balance` / `insufficient_quota` / `out of budget` / `quota exceeded` / `billing` / `subscription_sharing_usage_limit_exceeded` / `subscription_sharing_workplace_individual_usage_limit_exceeded` / `code 1308`。さらに、`match` に `--failed-provider` で subscription provider を渡したときだけ、サブスクのアカウント／プランのレート上限文言（例: `exceed your account's rate limit` / `Monthly Google AI Ultra allowance reached` / `is not available on the Google AI Ultra plan` / `reached your monthly` / `reached today's` / `hit your 5-hour limit` / `hit your session limit` / `hit your weekly limit`）も終端とする。rate limit / too many requests / 429 単体は含めない（「接続の中断」で扱う）。unknown model も含めない。dispatch はサブエージェントの stderr の検出に失敗 provider を渡す。種別が subscription のレート上限のとき、stderr に `dispatch: subscription-rate-limit` を加える。

代替の候補は同じ一覧（`[pi]` の `pool`）で、末尾に暗黙の `inherit` がある。並びは探索順ではない。代替は下の選出順（課金種別、単価の有無、単価の安い順、provider/model の順）で選ぶ。ロール別の代替列は無い。`--role` は強さの幅を選ぶだけで、`execute` / `fix` は `implementer`、`review` は `reviewer`、`cleanup` は `staff`、`retro` / `spec` は `techlead`。一覧が未設定なら再起動は起きない。失敗したモデルは除く。代替でも、サブスクを先に採る（「難易度で一覧から選ぶ」のサブスク優先と同じ。同程度の強さならサブスク）。強さの幅（「PdM 基準の強さの幅」）の範囲外は `--strength` で飛ばす。同程度かどうかは下の価格差の規則で決め、課金種別は `model-billing.sh`（auth.json の `type` と既知サブスク provider 表）で決める。どちらも `quota-fallback.sh` が判定し、PdM はしない。

設定例（実在のモデル ID ではない）:

```text
[pi]
	model = <provider>/<model>
	model = <provider>/<model>
```

選出は PdM が次を実行し、価格も一覧も自分で判定しない。

```bash
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select --role <implementer|reviewer|staff|techlead> \
  --failed-provider "<失敗した起動の provider>" --failed-model "<失敗した起動の model>" \
  --resolved-provider "<親の provider>" --resolved-model "<親の model>" \
  --effort "<失敗した起動に渡した段>" \
  --state "<cwd>/.pistack/tmp/state/fallback-<slug>-<ステップ>.state" \
  [--strength "<要素>=<weaker|same|stronger>"]... [--subscription-rate-limit]
```

stderr に `dispatch: subscription-rate-limit` があるときは、上のコマンドに `--subscription-rate-limit` を付ける。

`--failed-*` は失敗した起動に実際に渡した値である。空のときは、inherit の解決値を失敗モデルにする。`--resolved-*` は親（`PI_PROVIDER` / `PI_MODEL`）で、空なら空にする。inherit の解決値は、明示の provider と model を付けない再起動で実際に選ばれる provider と model であり、常に `--resolved-*`（親）である（`models.conf` にロールのモデルは無い）。解決した provider と model が失敗モデルと両方一致するなら停止する。解決した組が state の行（失敗・選択）か `--exclude` で除外済みのときも停止する（親が既に失敗した起動列で、親を再実行しない）。`--effort` は失敗した起動に渡した段で、空なら空にする。`--state` は、その起動列ごとに1つのファイルである。起動列とは、1つのステップのサブエージェントを最初に起動してから、そのサブエージェントが成功して戻るか止まるまでの再起動の列である。ループの周が変われば、同じ slug の `fix` でも別の起動列である。スクリプトが、失敗したモデルと、この起動列で既に選んだ代替（`inherit` を含む）をそのファイルに追記し、次の `select` で自動で除外する。PdM はこれまでの起動を覚えて `--exclude` に並べない（`--exclude` は互換のために残る）。stdout の最後の行 `attempt=<n>` が、その起動列で選んだ代替の数である。前の起動列の除外と `attempt` を持ち越さないため、PdM はステップのサブエージェントを最初に起動する前に `bash <skill-dir>/scripts/quota-fallback.sh clear --state "<同じファイル>"` を実行し、そのステップを終えたら（成功、停止、失敗のどれでも）もう一度実行する。省かない。`clear` はファイルが無くても `state=cleared` で exit 0 である。

stdout が `provider=` / `model=` / `thinking=` の3行なら、その1回だけ `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` を命令の前置で付ける。後続のサブエージェントへ export しない。`models.conf` は書き換えない。stdout が `inherit` のときは、provider と model の明示 env をその1回に付けない。thinking は、失敗した起動に渡した段を維持する。候補が対応しない段のときだけ、stdout の thinking は丸めた段である。難易度は選び直さない。

終了コード: `0` 採用 / `1` 一覧が未設定 / `2` 引数か値の誤り / `3` 前提不足（`pi --list-models` か python3）/ `4` 停止。0 以外は再起動しない。`4` は候補なしの停止、`1` / `2` / `3` は失敗として stderr を報告して止まる。

選出順: 一覧の具体候補のうち、飛ばす規則（除外・一覧・同 base id・価格。失敗モデルの価格が判定不能なら具体候補は選ばない）に当たらないものを集め、次の順で最初の1件を採る（一覧の並びは使わない）。1. `model-billing.sh` が `subscription` で、失敗モデルと provider が違う候補。2. 単価が正の候補（単価が 0 か無い候補は後）。3. 単価の安い順（数値で比べる）。4. `provider/model` の `LC_ALL=C` の昇順。課金種別が判定できない候補は payg として扱う。`--auth <path>` は `model-billing.sh` に渡る。`--subscription-rate-limit` のときは、失敗と同じ provider の具体候補は初めから飛ばす（サブスクのレート上限は provider 単位で共有する）。

飛ばす規則は次のとおりで、残った候補を上の選出順で選ぶ。最後に暗黙の inherit を試す。`pi --list-models` に無い具体候補は飛ばす（1行目は見出し）。同じ provider で base id が同じ変種は飛ばす。base id は末尾の `@256k` / `@500k` / `@300k` / `@1m` / `-fast` / `:fast` / `:slow` / `:free` を繰り返し除いたものである。失敗モデルの output 単価が 0 か欠損なら、残りは判定不能なので探索を打ち切り、最後の inherit の判定に進む。価格ファイルに無い provider も欠損なので、その失敗では具体候補を選ばない。候補の output が 0 か欠損なら飛ばす。`|候補 - 失敗| / 失敗 >= 0.5` なら飛ばす。それ以外は候補に残す。全部飛んだら inherit。その inherit の解決が失敗モデルと同じ、inherit を除外済み、または解決した組を除外済みなら停止する。

output 単価は `~/.pi/agent/models-store.json` の provider → models[].cost.output（USD per million tokens）である。`pi --list-models` に価格列は無い。cost が無い、output が無い、provider がファイルに無い、は欠損である。0 をコードに埋め込まない。

エフォートの対応段は、provider が cursor のとき `~/.pi/agent/cursor-sdk-model-list.json` の parameters[].id == `reasoning_effort` の values である。それ以外は models-store.json の thinkingLevelMap で、値が null の段は非対応である。対応段の情報自体が無いモデルは、渡した段のままにする。同距離の段は `off none minimal low medium high xhigh max` の手前を採る。

### Cursor / Claude Code

v1 では検出しない。終了コードもサブエージェントの再起動も変えない。slug に provider が無く、価格と一覧の照合ができない。

## 接続の中断

続け方、タスク文に足す行、止まり方は ichy-mode の SKILL.md の「接続の中断」が正。ここは検出と、候補の渡し方だけを書く。

### pi

`dispatch.sh` は、利用上限と同じ条件（一覧が読める、サブエージェントの終了が 0 でも 124 でもない）で、利用上限に一致しなかった stderr を `quota-fallback.sh interrupted` に渡す。一致したら exit 6 を返し、stderr に `dispatch: provider interrupted (connection)`（接続の中断）か `dispatch: provider interrupted (rate_limit)`（一時的なレート制限）を出す。利用上限の文言が両方にあるときは利用上限を優先する。`ICHY_USAGE_LIMIT_LOG` には書かないので、夜間実行の利用上限の待機は起きない。

パターンは `quota-fallback.sh` だけが持つ。pi は一時的な失敗を自分で再試行し、直らなかった最後のエラーを stderr の最後に出す。そのため、次の行を除いた末尾 20 行だけを見る: 時刻付きの SDK のログ行（Cursor SDK は、実行に影響しない同期の失敗も `NGHTTP2_INTERNAL_ERROR` として WARN で出す）、`Extension error (`、`Warning: `、`[pi-cursor-sdk:`。`Cancelled: ...` と `... aborted` があるときは中断としない。接続と関係のないサーバエラー（`500` / `503` / overloaded）は対象外である。

選出は「利用上限」の `select` に `--other-provider` を足す。ほかの引数と `--state` のファイルは同じである。違いは次だけである。

- 失敗した provider と、state に失敗として残る provider の候補をすべて外す。外した provider は state に `blocked` として残り、同じ起動列の後の `select` は `--other-provider` が無くても戻らない。
- 価格で候補を外さない。失敗モデルや候補の価格が無くても、離れていても選ぶ。単価のある候補は、単価の無い候補より先に選ぶ。強さの幅（`--strength`）と選出順は使う。
- `inherit` は、親の provider が分かっていて、外した provider でないときだけ、具体候補をすべて試したあとに採る。
- 失敗した provider が分からないとき、または候補が無いときは exit 4 で止まる。

### Cursor / Claude Code

検出しない。「利用上限」と同じ理由である。

## 夜間実行

- 対話で queue（`.pistack/tmp/runs/<id>/queue`）を作る `ichy-autonomous` は内部スキルで、ユーザースキルディレクトリへ配布しない。起動は `bin/ichy-durable` だけが行い、チャットからは起動しない。
- 無人ループのランナー `bin/ichy-durable`（`~/.local/bin/ichy-durable`）は、queue が無い対話の起動（`pi --skill <repo>/skills/ichy-autonomous "/skill:ichy-autonomous"`）も、queue の各タスクの実行（`pi -p --no-skills --skill <repo>/skills/ichy-mode "<プロンプト>"`）も、常に `pi` を起動する。Cursor や Claude Code の CLI は起動しない。
- `dispatch.sh` は、`ICHY_USAGE_LIMIT_LOG` が空でなく、`dispatch: usage limit` を出すときだけ、そのファイルに `<epoch>` TAB `<role>` TAB `<provider。空なら ->` TAB `<terminal|subscription_rate>` を追記する。書き込めないときは stderr に警告だけ出して終了コード 5 を保つ。`ICHY_USAGE_LIMIT_LOG` が未設定または空のときの出力と終了コードは変えず、起動する子プロセスには引き継がない。
- `ichy-durable` は既定（`--on-question park`）で、質問などで止まったタスクと、異常終了の繰り返しで再開回数の上限（`--max-resumes`）に達したタスクの変更を `skills/ichy-autonomous/scripts/park-worktree.sh` で1つの stash entry に退避し、作業ツリーが綺麗なことを確かめてから次のタスクへ進む。entry のメッセージは `ichy-durable-parked:<run_id>/<nn> <slug>`（`<nn>` は queue の行番号）で、これが唯一の記録である。`.pistack/sessions`、`.pistack/claims`、`.pistack/tmp`（および旧版から残りうる `.pistack/runs`、`.pistack/db`）と、無視されたファイルは退避しない。この5つのディレクトリは、無視されていても追跡されていてもよい。次の起動では、そのタスクの最初の試行の前に戻し、成功した entry だけを消す。ステージ済みのセッションファイルがあっても戻し、そのステージは変えない。
- 次のときは park せず、`stopped`・exit 1 で全体を止める: git の作業ツリーでない、タスクを始める時点で変更があった、HEAD が origin の既定ブランチの外へ動いた（起動時のレイアウトの後始末が `.pistack/.gitignore` だけを足した1コミット分は、動いたと数えない）、ブランチが変わった、rebase・merge・cherry-pick の途中、上の5つのディレクトリにステージ済みの変更がある、退避に失敗したか退避しても変更が残る、残プロセスを走査できない（`/proc` の無い macOS で、`pi` を起動したあと）。完了のコミットを確認できない停止と、利用上限で再開回数の上限に達した停止も park しない。`--on-question stop` では、どの停止でも park せず全体を止める。
- 復元は、先に一時ディレクトリの作業ツリーで同じ適用を試し、通ったときだけ本物の作業ツリーに適用する。次のときは、適用せずに競合（`restore-conflict`）として扱う: 試しの適用が競合するか、ほかの理由で失敗した。書くパスにあるもの、その上の階層、そのパスにあるディレクトリの中に、無視されたファイル、展開されたサブモジュール、別のリポジトリがある。`.pistack/sessions` などのセッションファイルが動く。試しの間にほかのプロセスが書いた変更があれば `restore-dirty`、適用の直前に書かれて git が断り、変更が残ったときは `restore-undo-failed` で全体を止める。どちらも、作業ツリーの変更は消さない。
- タスクの最初の試行の前に、作業ツリーが綺麗でなく、最後に作業ツリーを使った未完了のタスク（`runner.log` の `attempt`・`restore`・`park`・`done` から決める）が別のタスクなら、`--on-question` の値によらず `other-task-changes`・exit 1 で止める。中断したタスク自身の続きは止めない。
- park したタスクより後のフェーズは、ASK の `- フェーズ:` の行と題名の一覧から判断して始めず、`pending` のまま残す。park か保留が残れば exit 8 で終わる。
- `--payg-after HH:MM` は、その時刻を過ぎて始める試行から `wait` を `payg` に切り替える。利用上限の待機はこの時刻で打ち切り、7 日枠に達していても止めずに待つ。
- 結果は `.pistack/tmp/runs/<id>/summary.txt` に書く。起動ごとに上書きし、過去の経過は `runner.log` に残る。
- usage API のトークンは、macOS では Keychain（`security find-generic-password -s "Claude Code-credentials" -w`、10秒まで）、`~/.claude/.credentials.json` の順に読む。ほかの OS ではファイルだけを読む。どちらも読めなければ、リセット時刻が分からないものとして待つ。
- 利用上限の待機は、リセット時刻が未来ならその時刻まで、分からないか過ぎていれば 900 秒から倍々（最大 7200 秒）で延ばす。異常終了をはさむか、次のタスクに移るか、`payg` に切り替わると 900 秒に戻る。
