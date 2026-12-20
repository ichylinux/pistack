# ホスト差分（pi / Cursor / Claude Code）

pistack のスキルは3つのホストで動く。呼び出し記法・子の起動方法・モデル解決・ネスト禁止の担保がホストごとに違うので、差分はこのファイルにだけ書く。各 `SKILL.md` は同じディレクトリの `HOSTS.md`（このファイルへの symlink）を先に読む。SKILL.md へホスト差分を戻さない。

## ホスト判定（この順で1つに決める）

判定は次のコマンドの1行の出力（`pi` / `cursor` / `claude`）である。PdM は子を起動する前に1回だけ実行し、その値で分岐する。env を自分で読んで表を手で評価しない。`<ichy-setup-dir>` は `skills/ichy-setup` の絶対パスである。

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

PdM が子の起動先を決めるときは、検出したホストで分岐する。Tool の有無で pi を落とさない。

- `pi`: Task の有無に関係なく `dispatch.sh`（`bash <skill-dir>/scripts/dispatch.sh <review|fix|execute|retro|cleanup> --title "<タイトル>" --task "<タスク文>"`）。モデルは `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`、なければ `[pi]` の provider / model / thinking、なければ親の `PI_*`。エフォートだけは、その起動の判断で替える。渡し方は「子起動時のエフォート」。
- `cursor`: Task があり、`subagent_type` に `ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` が揃っているとき Task で起動する。モデルは `ICHY_MODE_CURSOR_MODEL` > `cursor_model` > 親の継承。エフォートだけは、その起動の判断で替える。渡し方は「子起動時のエフォート」。
- `claude`: Task（別名 `Agent`）があり、同じ5つのワーカー定義が揃っているとき `Agent` で起動する。モデルは `ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 親の継承。エフォートだけは、その起動の判断で替える。渡し方は「子起動時のエフォート」。
- `cursor` / `claude` で、対応するツール（Task / `Agent`）が無い、またはワーカー定義が揃わないときは、子の作業を代行せず環境不足として返す。この規則は `pi` には掛からない。

### セッション ID

origin 取得の初回判定に使うエージェントセッション ID は、`CURSOR_SESSION_ID`、次に `PI_SESSION_ID` の順に読む。どちらも無いときは ID なしとして扱い、毎回取得する。claim の `owner` も同じ順で読む。どちらも無いときは空である。

## 一覧

| 項目 | pi | Cursor | Claude Code |
| --- | --- | --- | --- |
| 呼び出し記法 | `/skill:<name> <依頼>` | `/<name> <依頼>` | `/skill-<name> <依頼>` |
| スキルのリンク先 | `~/.agents/skills/<name>`（`PI_SKILLS_DIR`） | `~/.cursor/skills/<name>`（`CURSOR_SKILLS_DIR`） | `~/.claude/skills/<name>`（`CLAUDE_SKILLS_DIR`） |
| エージェント定義のリンク先 | 使わない | `~/.cursor/agents/<stem>.md`（`CURSOR_AGENTS_DIR`、Cloud Agents はリポジトリ内 `.cursor/agents/`） | `~/.claude/agents/<stem>.md`（`CLAUDE_AGENTS_DIR`） |
| 子の起動方法 | `dispatch.sh <role>` で子 pi プロセスを起動 | in-process の Task ツール | in-process の `Agent` ツール（`Task` は 2.1.63 以降の別名） |
| `subagent_type` | 使わない（`dispatch.sh` の role） | `ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` | 同左（`agents/*.md` の `name`） |
| `run_in_background` | 使わない（`dispatch.sh --async` で並列） | `false`（arena の候補だけ `true`） | `false`（arena の候補だけ `true`。ただし claude は arena を起動しない） |
| Task 単位の `model` | 使わない（`pi --model`） | 渡せる。省略時は親を継承 | 渡せる。省略時は親を継承 |
| 子のツール集合 | `--tools read,bash,edit,write,grep,find,ls` に固定（`dispatch.sh`） | 定義なし。タスク文の指示だけに従う | 全ツール − `Agent`（`disallowedTools: Agent`） |
| ネスト禁止の担保 | `dispatch.sh` が `ICHY_MODE_SUBAGENT=1` を拒否（exit 4） | タスク文で「サブエージェントを起動しない」と渡す | `agents/*.md` の `disallowedTools: Agent` で機械的に禁止 |
| 子がユーザに質問できるか | できない（`pi -p`） | できない | できない |
| 既定の実行 | 逐次 | 逐次 | 逐次（arena の候補3件だけ並列） |

## 子の起動方法

### pi

`bash <skill-dir>/scripts/dispatch.sh <review|fix|execute|retro|cleanup> --title "<タイトル>" --task "<タスク文>"`。`--task` 省略時は stdin から読む。`--task-file` / `--cwd` / `--timeout` / `--dry-run` / `--keep-tmp` / `--verbose` も使える。`--title` は `review` / `fix` / `retro` で必須（無ければ exit 2）。`ask` は渡さない（序盤ゲートは PdM がインラインで実行する）。

`--async` を付けると、子を裏で起動して `dispatch-async: <out_dir>` を1行出して戻る（exit 0）。子の stdout / stderr は `<out_dir>/stdout` / `<out_dir>/stderr`、終了コードは `<out_dir>/status` に書く。完了は `dispatch-await.sh <out_dir>...` で待つ（`<out_dir> status=<n>` を出す。待ち時間の上限は `ICHY_AWAIT_TIMEOUT`、超えたら exit 124）。`--label <text>` は stderr の `dispatch: model` 行と title 表示に、モデル表示の代わりに使う（並列候補は `<pool名> #<n>`）。`--async` の title state は `<base>-<run id>` に書き、同時に動く子が衝突しない。`arena.sh` は `--async` を候補の並列起動だけに使う。

終了コード: `0` 成功 / `2` 引数誤り / `3` 前提不足（pi 不在 or 対象スキルの `SKILL.md` 不在）/ `4` ネスト起動 / `5` 利用上限（そのロールの `fallback` が設定されていて、子の stderr が終端パターンに一致したときだけ。stderr に `dispatch: usage limit` を出す。行が無い exit 5 は子の失敗。未設定なら終了コードは変えない。`0` と `124` はパターンがあっても変えない）/ `124` タイムアウト / それ以外は子の失敗。`3` はこのプロセスで代行しない。

`dispatch.sh` は子に `--tools read,bash,edit,write,grep,find,ls` を渡す。`grep` / `find` / `ls` は pi の組み込みだが既定では無効なので、明示指定で有効にする。この固定リストは子の能力の差（一覧の「子のツール集合」）でもある。

### Cursor / Claude Code

Task（Claude では `Agent`）で起動する。`dispatch.sh` は実行しない。プロンプトの先頭は `Read <absolute SKILL.md path> before anything else.` とし、続けて「サブエージェントへのタスク文」を置く。最後に「サブエージェントを起動しない」と1行書く。

| ステップ | ロール | `subagent_type` |
| --- | --- | --- |
| `execute` | `implementer` | `ichy-execute` |
| `review` | `reviewer` | `ichy-review` |
| `fix` | `implementer` | `ichy-fix` |
| `retro` | `techlead` | `ichy-retrospective` |
| `cleanup` | `staff` | `ichy-cleanup` |

`run_in_background` は既定 `false`。`.pistack/sessions/` の採番とレポートは共有なので、既定は逐次。例外は arena の候補（`ichy-mode` の SKILL.md「arena」）だけで、候補ごとの Task / `Agent` を `run_in_background: true` で起動し、全部が戻るまで待つ。候補は採番を使わず、新規の SPEC / REVIEW を作らない。候補の列は implementer のプールで、ホストごとに違う（pi は `[pi]` の `implementer_pool`、Cursor は `[cursor]` の `implementer_cursor_pool`。「arena」の節の表）。Claude Code には別ベンダーの judge が無いので、arena を起動せず人に返す。pi / Cursor で列が2件未満、または親と別ベンダーの judge が無いときも、arena を起動せず人に返す。独立したレビューを並列にするのは引き続き推奨しない。

`subagent_type` が揃っていないときは、子の作業をこのプロセスで代行しない。リンク先（この表）にワーカー定義が無いとユーザに伝える。pi の exit 3 と同じ扱い。

## モデル解決の優先順

### pi（`dispatch.sh`）

1. 明示 env: `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`
2. `models.conf` の `[pi]`（`ichy-models.sh get <role> provider|model|thinking`）。ロールに `<role>_pool` があれば、provider / model はその先頭エントリ（`provider/model`）から決まり、thinking は決まらない（プールは effort を持たない）。pool が無いロールは単一値を使う。PdM が列から選んだ1件は、この解決より前に明示 env（1）として渡す（「難易度でプールから選ぶ」）。
3. 親の `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL`

`provider` だけが決まって `model` が無い場合は、警告して `provider` を捨てる。`inherit` は未設定と同じ扱いで argv に入れない。

候補は `pi --list-models` で確認する。`ichy-models.sh set ... --check` は `pi --list-models` と突き合わせ、pi 不在なら exit 3 を返す。モデル名の一覧は `ichy-models.sh candidates` が同じ `pi --list-models` から作る。provider を外し、モデル名ごとに1行へまとめ、そのモデル名を提供する provider を同じ行に出す。`--provider` を1つ渡すと、その provider の実モデル ID を出す。`--name` を渡すと、そのモデル名の実候補（provider とモデル ID）を出す。`--annotate` を `--name` と一緒に渡すと、3列目に家族と種類を出す（`.`→`-`、先頭の `claude-` を除き、`:fast`/`:slow`/`@<n>k` を種類として分ける）。候補は減らない。pi 不在と `pi --list-models` の失敗は exit 3 である。pi には一覧 CLI（`pi --list-models`）がある。ichy-setup は pi で、`candidates` のモデル名を複数選び、選んだモデル名ごとに `--name` の実候補も複数選ぶ2段でプールを作る。同じモデル名を別の provider から選んでよい。

### Cursor

1. `ICHY_MODE_CURSOR_MODEL`
2. `models.conf` の `[cursor] <role>_cursor_pool` があれば、その先頭の slug。無ければ `[cursor] <role>_cursor_model`（pool の先頭が一次。「難易度でプールから選ぶ」）
3. `model` を省き、親のモデルを継承

PdM は子を起動するとき、`<role>_cursor_pool` の列から難易度で1件を選び、その slug を Task の `model` に渡す（この解決より前）。

Cursor には一覧 CLI が無い。`ichy-models.sh candidates` は一覧を出さず前提不足（exit 3）で止まる。slug は1件ずつユーザが確定する。推測で slug を作らない。

### Claude Code

1. `ICHY_MODE_CLAUDE_MODEL`
2. `models.conf` の `[claude] <role>_claude_pool` があれば、その先頭の slug。無ければ `[claude] <role>_claude_model`（pool の先頭が一次。「難易度でプールから選ぶ」）
3. `model` を省き、親のモデルを継承

PdM は子を起動するとき、`<role>_claude_pool` の列から難易度で1件を選び、その slug を `Agent` の `model` に渡す（この解決より前）。

Claude Code には一覧 CLI が無い。`ichy-models.sh candidates` は一覧を出さず前提不足（exit 3）で止まる。slug は1件ずつユーザが確定する。推測で slug を作らない。

`ichy-models.sh launch <role> --host <host>` は、`pi` なら起動コマンド、`cursor` なら `cursor-model: <slug>`、`claude` なら `claude-model: <slug>`、未設定なら `inherit` を出す。

検出ホストごとのフラグ: `pi` は `--provider` / `--model` / `--thinking`、`Cursor` は `--cursor-model`、`Claude Code` は `--claude-model`。1回の実行でフラグを1つだけ渡す（併記すると、選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）と違う slug は exit 2 になる）。

`models.conf` は1ファイルで、セクションは `[pi]` / `[cursor]` / `[claude]`。`[pi]` は `provider` / `model` / `thinking` / `pool`、`[cursor]` は `cursor_model` / `cursor_pool`、`[claude]` は `claude_model` / `claude_pool`。`ichy-setup` はフラグ省略時と `--inherit` では検出ホストのセクションの値だけを変える。明示フラグはフィールドのセクションへ書く。`provider` / `model` / `thinking` を他ホスト上で書いたときは note を出す。ホスト固有の slug（`--cursor-model` / `--claude-model`）が選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）と違うセクションを指すときは exit 2 で拒否する。slug のセクションと同じホストを `--host` で明示したときだけ書ける（例: `--host cursor` + `--cursor-model`）。`--host` が別ホストなら exit 2。プールのフラグ（`--pool` / `--cursor-pool` / `--claude-pool`）は検出ホストに関係なく書ける（拒否しない。`--pool` は pi 以外で note を出す。pdm には書けない）。`--inherit` は列を消さないので、親継承にするときは検出ホストのプールも `""` で空にする（ichy-setup 手順5）。`dispatch.sh` は `[pi]` だけを読む。読むロールはステップ対応表に従う。`execute` / `fix` は `implementer`、`review` は `reviewer`、`cleanup` は `staff`、`retro` は `techlead`。保存した値は、その子として普通の難易度のときの既定であり、その起動のエフォートを固定しない。

## 難易度でプールから選ぶ

ロールの候補の列（プール）から、子を起動するたびに難易度で1件を選ぶ。対象は `implementer` / `reviewer` / `techlead` / `staff`。PdM はロールではなく対象外（実行中に替えられない）。

| ホスト | 列のフィールド | 列の中身 | 渡し方 |
| --- | --- | --- | --- |
| pi | `<role>_pool` | `provider/model`（`@` はモデル ID の一部） | `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL`、エフォートは `ICHY_MODE_THINKING` |
| Cursor | `<role>_cursor_pool` | slug の列 | 選んだ slug を Task の `model` |
| Claude Code | `<role>_claude_pool` | slug の列 | 選んだ slug を `Agent` の `model` |

- 列の読み方: `ichy-models.sh get <role> pool`（pi）、`get <role> cursor_pool` / `get <role> claude_pool` が列を決定論的に出す（未設定は exit 1）。
- pi の列の要素: 要素は `provider/model` である。model は最初の `/` の後ろ全部で、`@` はモデル ID の一部である（例: `cursor/claude-opus-5.5@300k`）。プールは effort を持たない。既存の `x@high` のような要素も、`@high` まで含めてモデル ID として読む。`get <role> pool` と、プールから決まる `get <role> provider` / `model`、`launch` は、`pi --list-models` に無い要素を外して返す（順序は保つ。`set --check` は要素の実在で拒否しない）。pi が無い、または一覧が失敗するときは、保存された列をそのまま返す。1件も残らない列は、列が無いものとして扱う。列が無いロールは、今までどおり単一値（pi は `provider` / `model` / `thinking`、Cursor は `cursor_model`、Claude Code は `claude_model`）を使う。
- 一次: 列の先頭が一次（既定）である。`get <role> cursor_model` / `claude_model` は、列があるとき先頭を返す。
- 選び方: 難易度の判断は PdM が行う（スクリプトはしない）。列の中から1件を選ぶ。判断が付かないとき、または列を読めないときは先頭（保存値）。列の外のモデルは選ばない。判断の手順は ichy-mode の SKILL.md にある。
- サブスク優先（3ホスト共通）: 同程度の強さならサブスクの要素を選ぶ。強さの比較は PdM の判断であり、順序表は作らない。サブスク内に難易度に合う要素が無いとき、または重い認定のときは payg も候補にしてよい。課金種別は `bash <ichy-mode-dir>/scripts/model-billing.sh <provider> [--auth <path>]` が stdout に `subscription` か `payg` を1行で返す（`<ichy-mode-dir>` は `skills/ichy-mode` の絶対パス）。0 以外で終わったとき（2: 引数誤り、3: auth.json が読めない・壊れている・python3 が無い）は stdout に何も出さないので、課金種別を使わず従来どおり選ぶ。
- 課金種別の推定: 既知サブスク provider 表にある provider は、auth.json に関係なく `subscription`。表は pi の `docs/subscriptions.md` の一覧すべて（`openai` / `openai-codex` / `github-copilot` / `google-ai-ultra` / `kimi-coding` / `meta` / `xai` / `opencode-go` / `zai` / `zai-coding-cn` / `qwen-token-plan` / `qwen-token-plan-cn` / `qwen-token-plan-individual` / `qwen-token-plan-individual-cn` / `xiaomi-token-plan-ams` / `xiaomi-token-plan-sgp` / `xiaomi-token-plan-cn`）と `claude-code` / `cursor` である。`commandcode` は表に無いので、`api_key` なら payg である。表に無い provider は auth.json で決め、そのエントリの `type` が `oauth` なら `subscription`、それ以外・エントリ無し・auth.json が無いときは `payg`。auth.json は `--auth`、無ければ `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json`。読むのは `type` だけで、鍵は出さない。
- slug プール: Cursor / Claude Code の slug プールは、全要素が同じ課金種別とみなす。`model-billing.sh` を呼ばず、実質は従来の難易度だけの選択になる。
- エフォート: 選んだ1件のあと、「子起動時のエフォート」と同じく、その起動だけ難易度でエフォートを替える（上限 `high`）。
- 強さの幅: 下の「PdM 基準の強さの幅」で列を絞ってから、難易度とサブスク優先で選ぶ。
- ADR との関係: `docs/adr/effort.md` ADR-001 の「モデルの族と provider は変えない」は、列の中から選ぶ場合に限って変わる。列の外のモデルは選ばない。ADR の文言は PdM が `ichy-adr` で更新する。
- arena との関係: 強さの幅で絞った候補（「PdM 基準の強さの幅」）を起点にする。arena の候補は、従来どおり列の先頭3件（pi は `implementer_pool`、Cursor は `implementer_cursor_pool`）を既定とする。サブスク優先は候補にも当てはまる。列にサブスクと payg が混ざるときだけ、PdM は先頭3件の payg の要素を列の残りにある同程度の強さのサブスクの要素に入れ替え、`arena.sh prepare` / `candidates` に `--pick "<要素>,<要素>[,<要素>]"` で渡す。`--pick` の要素は列の中にあり、重複せず、件数は `min(3, 列の件数)` でなければならず、違反は exit 1（worktree もブランチも作らない）。judge の選び方は変えない（親と別 provider の制約が優先）。Claude Code は arena を起動しない。

## PdM 基準の強さの幅

PdM のモデルをセッションの基準点とし、子のロール（`implementer` / `reviewer` / `techlead` / `staff`）ごとに、基準から見た強さの下限と上限を決める。フロンティアか非フロンティアかで区分けしない。

- ラベル: `weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準。順序は `weaker` < `same` < `stronger`。強さの順序表は持たない。各要素にどのラベルを付けるかは PdM の判断である。
- 保存: `models.conf` の既定セクション `[pi]` の `<role>_strength_min` / `<role>_strength_max`。3ホスト共通の値で、どのホストでも `ichy-models.sh set <role> --strength-min <ラベル> --strength-max <ラベル>` で書ける（空文字で既定に戻す）。PdM はロールではないので `pdm` は書けない（不明なロールで exit 2）。下限が上限より上になる組は exit 2。
- 既定（未設定のとき）: `reviewer` と `techlead` は `same`〜`stronger`、`implementer` と `staff` は `weaker`〜`same`。`get <role> strength_min|strength_max` は保存値か既定を返す。
- 基準モデル: `ichy-models.sh range <role>` が `min=` / `max=` / `origin=` / `baseline=` / `baseline_effort=` / `source=` / `apply=` を出す。基準は ichy-mode 開始時に `bash <ichy-mode-dir>/scripts/pdm-baseline.sh capture` で取ったスナップショットだけを使う（`source=snapshot`）。実行中に `/model` 等で変わっても更新しない。`models.conf` の pdm 値は参照しない。capture が stdout に出す `snapshot=` の絶対パスを `<snapshot>` とし、読み取りは呼び出しごとに `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置して渡す（例: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>`、`ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/pdm-baseline.sh show`）。export には頼らず、前の呼び出しのシェル状態を持ち越さない。エージェントセッション ID（上の「セッション ID」）があるときは capture の出力を前置しなくても `$TMPDIR` の `pistack-pdm-baseline-<repo>_<id>` から読めるが、ID が無いホストでは capture が実行ごとに `mktemp` の別ファイルを作るので、必ずこの env を前置する。スナップショットが無い、または開始時に concrete なモデルが取れなければ `baseline=none` `source=none` `apply=no` で、幅を適用しない。スナップショットが無いときも、`ICHY_MODE_PDM_BASELINE` / `ICHY_MODE_PDM_BASELINE_EFFORT` の env は基準にもエフォートにも使わない（show / range / lookup のすべて）。PdM のエフォートは `baseline_effort=` に記録・表示するだけで、幅の判定はモデルの3水準のまま。

| ホスト | 開始時の取得（`capture`） |
| --- | --- |
| pi | `PI_MODEL`（`PI_PROVIDER` があれば `provider/model`）。エフォートは `PI_REASONING_LEVEL` |
| Cursor | `--slug` があればその slug。無ければ title hook（`hooks/pistack-title.mjs`）の状態ファイル `${TMPDIR:-/tmp}/pistack-hook-title-cursor-<`CURSOR_SESSION_ID` の `/` と `:` を `_` にしたもの>` の JSON の `model`。状態ファイルが無い・`model` が無い・`inherit` なら `baseline=none` `apply=no`。エフォートは slug の接尾辞 |
| Claude Code | `ANTHROPIC_MODEL` |

- 絞り方: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter --role <role> --entries "<列>" --label "<要素>=<ラベル>" ...` が、範囲内の要素（ラベルを付けなかった要素を含む）を列順で出す。範囲内が1件も無いときは、基準点に最も近い要素（`same` が距離 0、`weaker` / `stronger` が距離 1）へフォールバックして出す。stderr に `strength-range: mode=<off|in-range|nearest>`。`apply=no` なら列をそのまま出す。`--count <n>` は範囲内を先に、足りない分を基準点に近い順で足して `min(n, 件数)` 件を出す。列に無い要素へのラベル、不正なラベル、重複は exit 2、出す要素が無いときは exit 1。
- 子の起動時のプール選出: 列（`pool` / `cursor_pool` / `claude_pool`）を `filter` で絞り、その出力の中から難易度とサブスク優先で1件を選ぶ。判断が付かないときは出力の先頭。`filter` が 0 以外で終わったときは、幅を使わず従来どおり選ぶ。
- arena 候補: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range implementer` と `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter --role implementer --count 3 --entries "<列>" --label "<要素>=<ラベル>" ...` の出力をサブスク優先の入れ替えの起点にし、`arena.sh prepare` / `candidates` に `--pick` で渡す。`arena.sh` の `prepare` / `pick-judge` は `--parent` が無いときだけスナップショットを読む（Cursor では `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する。`candidates` は読まない）。出力が列の先頭3件と同じなら `--pick` を省いてよい。
- 利用上限の代替列（pi）: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/quota-fallback.sh select ...` に `--strength "<要素>=<ラベル>"` を要素ごとに付ける（`inherit` にも付けてよい）。範囲外の要素は先取りと列順の両方で飛ばす。範囲内で採れる候補が無いときは、範囲外の候補を基準点に近い順に試し、最後に暗黙の inherit を試す。`--strength` を付けないとき、または `apply=no` のときは従来どおり。

## arena

arena の候補の列、judge の選び方、子の起動の仕方はホストごとに違う。judge は親と別ベンダーの reviewer が1回行う（ASK の確定事項）。`arena.sh` は、ホストごとに次のとおり動く。

| ホスト | 候補の列 | judge の選び方 | 候補・子の起動 | arena |
| --- | --- | --- | --- | --- |
| pi | `[pi]` の `implementer_pool`（先頭3件。`--pick` で入れ替え） | `reviewer_pool` のうち `PI_PROVIDER` と違う provider の最初のエントリ | `arena.sh fanout` / `frame` / `judge` / `graft`（`dispatch.sh --async` と `dispatch.sh`） | 起動する |
| cursor | `[cursor]` の `implementer_cursor_pool`（slug の列、先頭3件） | `[cursor]` の `reviewer_cursor_pool` のうち、親の slug（`--parent`、無ければ開始時スナップショットの `baseline`。読めなければ exit 3）と vendor が違う最初の slug | `arena.sh tasks` / `task` で task 文を得て、候補は Task の `run_in_background: true`、frame / judge / graft は Task（`model` は slug） | 起動する |
| claude | なし | なし。Claude Code のモデルは全部 Anthropic なので、別ベンダーの judge が存在しない | — | 起動しない（exit 3） |

vendor は slug の接頭辞で決める（`claude*` → anthropic、`gpt*` / `o1*` / `o3*` / `o4*` / `codex*` → openai、`gemini*` → google、`grok*` → xai、それ以外は最初の区切りまで）。

- `arena.sh` は、起動しないホストの `candidates` / `pick-judge` / `prepare` を exit 3 で止める。`frame` / `fanout` / `judge` / `graft` は pi 以外で exit 1（Task で起動する手順へ誘導する）。
- Cursor の候補の並列は Task の `run_in_background: true` で行う。候補の列は slug で、`provider` は vendor として扱う。
- 表の `run_in_background` の行（Cursor / Claude の `true`）は、Cursor の arena の候補だけに当てはまる。

### Cursor の arena 手順

`ichy-mode` の SKILL.md の手順 0〜9 のうち、3〜7 を次に置き換える。0 と 2 は `--parent` を付け、1・8・9 は SKILL.md のとおり。親の slug は `--parent`、無ければ開始時スナップショットの `baseline`（`--parent` を付けない `pick-judge` と `prepare` は `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` を前置する）。`arena.sh` の `frame` / `fanout` / `judge` / `graft` は cursor では exit 1 になる。

- C0（手順 0）: `arena.sh pick-judge --parent <親 slug>`。出力の `model=` が judge の slug。exit 3 なら止める。
- C2（手順 2）: `arena.sh prepare --cwd <cwd> --parent <親 slug>`。slug プールは全要素が同じ課金種別なので、`--pick` は付けない（先頭3件）。
- C3（手順 3）: `arena.sh task frame --run <dir> --arena <ARENA> --title <タイトル> --review <REVIEW>` の出力を、Task（`subagent_type`: `ichy-retrospective`、`model`: `ichy-models.sh get techlead cursor_model` の値。未設定なら省く、`run_in_background`: `false`）の prompt にして起動し、戻りを待つ。prompt の先頭は `Read <ichy-retrospective の SKILL.md の絶対パス> before anything else.`。
- C4（手順 4）: `arena.sh tasks --run <dir> --arena <ARENA> --spec <SPEC> --judgement <なし または ASK の絶対パス>` が `c<n>|<slug>|<worktree>|<task file>` を1行ずつ出す。行ごとに Task を1件ずつ起動する（`subagent_type`: `ichy-execute`、`model`: その行の slug、`run_in_background`: `true`）。prompt は、先頭に `Read <ichy-execute の SKILL.md の絶対パス> before anything else.`、次に「作業ディレクトリはこの行の worktree（絶対パス）。主作業ツリーには触らない」、続けて `<task file>` の中身、最後に「サブエージェントを起動しない」。起動の前に `bash <skill-dir>/scripts/arena.sh snapshot --run <dir>` を実行し、主作業ツリーの状態を `<run>/main.snapshot` に控えさせる（`git status --porcelain` と `git diff HEAD | sha256sum` に当たる値と、未追跡ファイルの中身のハッシュ。すでに変更済みのファイルへの書き込みも検出するため）。PdM は自分で控えない。
- C5（手順 4 の判定と 5）: 全候補の Task が戻るまで待つ（全件の完了通知を受けるまで collect しない）。戻ったあと `bash <skill-dir>/scripts/arena.sh verify-main --run <dir>` を実行する。exit 0（`main=unchanged`）のときだけ先へ進む。exit 1（`main=changed` と変わった項目）なら候補が主作業ツリーに書いたので、`collect` と `finish` だけ行って回帰で人に返して止める。PdM は自分で比べない。失敗の戻りとは、Task がエラーで終わったとき、または戻りに最終要約が無いときである。1件でも失敗の戻りなら、SKILL.md の手順 4 のとおり 6 と 7 を行わず、`collect` と `finish` で止める。全部戻ったら `arena.sh collect --run <dir>`。
- C6（手順 6）: `arena.sh task judge --run <dir> --arena <ARENA> --title <タイトル>` の出力を、Task（`subagent_type`: `ichy-review`、`model`: C0 の `model=`、`run_in_background`: `false`）の prompt にする。prompt の先頭は `Read <ichy-review の SKILL.md の絶対パス> before anything else.`。
- C7（手順 7）: `arena.sh task graft --run <dir> --arena <ARENA> --spec <SPEC> --title <タイトル> --judgement <なし または ASK の絶対パス>` の出力を、Task（`subagent_type`: `ichy-execute`、`model`: `ichy-models.sh get implementer cursor_model` の値。未設定なら省く、`run_in_background`: `false`）の prompt にする。prompt の先頭は `Read <ichy-execute の SKILL.md の絶対パス> before anything else.`。作業ディレクトリは主作業ツリー。
- 候補・judge・graft の prompt には「サブエージェントを起動しない」と書く。`run_in_background: true` は候補の Task だけである。

## ネスト禁止

- pi: `dispatch.sh` が `ICHY_MODE_SUBAGENT=1` を拒否する（exit 4）。環境変数で機械的に止まる。
- Cursor: 子起動を止めるキーが無いので、タスク文に「サブエージェントを起動しない」と書く。子は Task を呼ばない。
- Claude Code: `agents/*.md` の `disallowedTools: Agent` で `Agent`（Task）を落とす。子は `Agent` を呼べない。
- 共有の `agents/*.md`: `disallowedTools: Agent` を1行で書く。`tools:` は1行カンマ区切りにしない。Cursor 3.32.10 の frontmatter パーサは各行の最初のコロン右側だけを読み、YAML 配列の `- Read` は捨てる。1行カンマ区切りの `tools:` は Cursor が実際に読んでツールを落としうる。`disallowedTools` は Cursor では未知キーとして捨てられる。
- 経緯: ASK Q-003 の回答は「Claude の agent 定義に `tools:` を書く（共有ファイル）」だったが、上の Cursor のパーサ都合で `disallowedTools: Agent` を採用した。ASK の回答欄は履歴として書き換えない。根拠は `tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md`。

## 子の質問

3ホストとも子はユーザに質問できない。`ichy-ask` は対話専用で、サブエージェントから起動しない。序盤ゲートは PdM がインラインで実行し、ASK ファイルだけを PdM が書く。`判断:` の行が無いときだけ、子は確認事項を最終メッセージに question として1つ返す。

## リンク先と配布

`scripts/link.sh` が次へリンクする。`--dry-run` は何も作らず、`--unlink` は symlink だけを外す。

| 種類 | pi | Cursor | Claude Code |
| --- | --- | --- | --- |
| skills | `~/.agents/skills/<name>` | `~/.cursor/skills/<name>` | `~/.claude/skills/<name>` |
| agents | — | `~/.cursor/agents/<stem>.md` | `~/.claude/agents/<stem>.md` |
| extensions | `~/.pi/agent/extensions/<file>` | — | — |
| hooks | — | `~/.cursor/hooks/pistack-title.mjs`（`~/.cursor/hooks.json` に登録） | `~/.claude/hooks/pistack-title.mjs`（`~/.claude/settings.json` の `hooks` に登録） |

スキルは `~/.agents/skills/<name>` などのユーザーディレクトリへ symlink で配る。共有ファイルは各スキルディレクトリの中に無いと相対参照できないため、`skills/<name>/HOSTS.md` は `../../shared/hosts.md` への symlink として置く。このリンクも `link.sh` のスキルリンクに含まれる。

## サブエージェントのモデル表示

PdM の最終報告の「モデル」行は、子が自分で書いたモデルを使わない。書式は `<provider>/<model> <effort>`。model が空なら `inherit`（effort があれば `inherit <effort>`）。provider が空で model があるときは `inherit/<model>`。effort が空なら付けない。

### pi

`dispatch.sh` は、`--dry-run` でないとき、子の起動前に stderr へ1行出す。値は dry-run の `provider` / `model` / `thinking` と同じ解決値である。

親がその1回だけ前置した `ICHY_MODE_THINKING` は明示 env としてこの解決に入る。報告に使うのはこの解決値であり、保存値そのものではない。

`dispatch: model <role> <skill> <label>`

`role` は `review` / `fix` / `execute` / `cleanup` / `retro`。`skill` は `ichy-review` / `ichy-fix` / `ichy-execute` / `ichy-cleanup` / `ichy-retrospective`。`retro` の skill は `ichy-retrospective`。

同じ skill と label を状態ファイルへ書く。パスは `ICHY_MODE_TITLE_STATE` が空でなければそのファイル。空なら `${TMPDIR:-/tmp}/pistack-subagent-title-<key>` で、`<key>` はリポジトリルートの実パスと、親セッションの id（空なら親の cwd の実パス）を `/` でつないだ文字列の `/` と `:` を `_` にしたもの。1行目が skill、2行目が label、3行目が期限（epoch 秒。`--timeout` + 60秒）。書けないときは警告を1行出して続行し、子は起動する。子の終了時（成功、失敗、タイムアウト、シグナル）に消す。`--dry-run` では行もファイルも出さない。

セッション id は両者で同じ値を使う。`dispatch.sh` は bash ツールが子に注入する `PI_SESSION_ID` を読む。pi は `PI_SESSION_ID` を bash / powershell ツールの子プロセスにだけ注入し、拡張の `process.env` には入れない。したがって拡張は環境変数ではなく、`ExtensionContext` の `ctx.sessionManager.getSessionId()` を key にする（環境変数は ctx から取れないときの上書きにだけ使う）。この一致は bash ツールが `PI_SESSION_ID` を子に注入する構成（pi の既定）が前提である。`exposeSessionEnvironment: false` で bash ツールを作り直す構成ではタイトルは出ない（stderr のモデル行と PdM の報告は影響を受けない）。

`extensions/pistack-title.ts` がこのファイルを読む。bash の出力は解析しない。ファイルがある間、タイトルは子の skill と label になる。消えたら直近の pistack スキル名に戻す。ichy-mode の実行中なら `ichy-mode` に戻る。子のスキル名は残さない。SIGKILL などで残ったファイルは、3行目の期限を過ぎると無視する。期限が無いファイル（旧 dispatch や手書き）は、更新から6時間を過ぎると無視する。タイトルに使う前に制御文字を落とし、所有者が自分でないファイルは読まない。

`--verbose` の argv はこの行とは別である。子の stderr を tail するのは `--verbose` か子の失敗のときだけである。

### Cursor / Claude Code

`dispatch.sh` と状態ファイルは使わない。報告の値は Task / `Agent` に渡した model slug である。省略したときは `inherit`。effort は付けない。渡す slug は、その起動でエフォート接尾辞を替えたあとである。保存した slug ではない。

ターミナルタイトルは `hooks/pistack-title.mjs` が出す。`Agent`（`Task`）の起動前の hook で `subagent_type` と `model`（省略は `inherit`）から子のタイトルを出し、同期の呼び出しは終了後の PostToolUse で、バックグラウンド起動（Claude Code は `tool_response` が `isAsync` / `async_launched`）は `SubagentStop` で `agent_id` が一致する子を消して親に戻す。値は報告と同じく、渡した slug である。`SubagentStop` も `scripts/link.sh` が登録する。

### 委譲の一言

子を起動する直前に PdM が出す一文（ichy-mode の SKILL.md「委譲の一言」）の値も、報告と同じ書式・同じ取り方に従う。その起動に実際に渡す値であり、保存値ではない。子が自分で書いたモデルは使わない。

- pi: 子を起動する前に、起動と同じ引数（`--title` / `--task` など）と、同じ前置の環境変数（`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`）で `dispatch.sh --dry-run` を1回実行し、出力の `provider=` / `model=` / `thinking=` を読む。`--dry-run` は子を起動せず、stderr の行も状態ファイルも作らない。値は報告の pi の書式で組む（model が空なら `inherit`、provider が空で model があれば `inherit/<model>`、thinking が空なら付けない）。その後、同じ前置で実際に起動する。
- Cursor / Claude Code: Task / `Agent` に渡す model slug（エフォートを替えたあとの値）をそのまま使う。省略したときは `inherit`。effort は付けない。

## 子起動時のエフォート

保存した値は、その子として普通の難易度のときの既定であり、その起動のエフォートを固定しない。親がその起動の中身で選んだエフォートだけを、その起動に使う。モデルをプールから選んだあとも同じである（「難易度でプールから選ぶ」）。列の中から選ぶ場合を除き、モデルの族と provider は変えない。`models.conf` は書き換えない。判断の手順は ichy-mode の SKILL.md にある。ここは渡し方だけを書く。

### pi

その1回の `dispatch.sh` だけ、選んだ値を `ICHY_MODE_THINKING` として命令の前置で付ける。後続の子へ export しない。優先順（明示 env > 設定 > 親の `PI_REASONING_LEVEL`）は変えない。選んだ値が、この優先順で付く値と同じときは前置しない。未設定で親の値も無いときは thinking を足さない。`off` と `none` は、保存されていない限り前置しない。

### Cursor / Claude Code

解決した slug のエフォート接尾辞だけを替えてから、Task / `Agent` の `model` に渡す。明示 env（`ICHY_MODE_CURSOR_MODEL` / `ICHY_MODE_CLAUDE_MODEL`）も基の slug であり、エフォートの固定ではない。設定の slug も同じである。

替え方は `bash <skill-dir>/scripts/effort-slug.sh --slug <slug> --effort <level>` である。stdout の1行が新しい slug である。難易度の判断はスクリプトがしない。同じエフォートなら元の slug が返る。接尾辞が無ければ、族を推測して slug を作らず、そのまま起動する。level が8語の外、引数が不正のときは exit 2 で、stdout に slug を出さない。そのときも族を推測して slug を作らず、解決した値のまま起動する。`inherit` と、接尾辞の無いモデル名も同じである。

末尾の `fast` はエフォートではない。エフォートは `fast` の直前のトークンであり、`fast` は残す。直前がエフォート語でなければ exit 2 とし、そのまま起動する。

使える段の語は `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max` である。`off` と `none` は、保存されていない限り親が選ばない。親が選ぶ段の上限は `high` である。`xhigh` と `max` は選ばない。保存値がその上でも、その起動では `high` を使う。

`--show --slug <slug>` は、今のエフォートトークンだけを stdout に出す。無ければ exit 2。

### 報告

報告のモデル行は、保存値ではなく、その起動に実際に渡した値である。子が自分で書いたモデルは使わない。pi は `dispatch.sh` が stderr に出した label である。前置した `ICHY_MODE_THINKING` は明示 env としてその label に入る。Cursor / Claude Code は Task / `Agent` に渡した slug だけである。effort を別に足さない。省略したときは `inherit`。

## コミットとプルリクエスト

main に入れる変更の扱いだけが環境で分かれる。判定はリポジトリの `scripts/commit-mode.sh` が stdout に `pr` / `resolved` / `none` のどれかを1行出す。

| 条件 | 結果 |
| --- | --- |
| `ICHY_COMMIT_MODE` が `pr` / `resolved` / `none` のどれか | その値。それ以外の値は exit 2 |
| 未設定で、`CURSOR_AGENT` があり `CURSOR_CONVERSATION_ID` が `bc-` で始まる | `pr`（Cursor Cloud Agent。main へ入れるにはプルリクエストが必要） |
| 未設定で、`CLAUDE_CODE_REMOTE` が `true` | `pr`（クラウドの Claude Code。main へ入れるにはプルリクエストが必要） |
| それ以外（pi、手元の Cursor、手元の Claude Code） | `resolved` |

- `resolved`: 残0件でセッションを完了したときだけ、`ichy-mode`（PdM）がそのセッションの変更を1コミットにする。プッシュもプルリクエストもしない。それ以外のコミットとプッシュは、依頼があったときだけ行う。ユーザが手元で使う開発環境の既定はこちらである。条件と対象は ichy-mode の SKILL.md「セッション完了のコミット」が正。
- `none`: コミットもプッシュもしない。依頼があったときだけ行う。`ICHY_COMMIT_MODE=none` を明示したときだけこの値になる。
- `pr`: 変更を残した作業が終わったら、依頼が無くてもコミットし、プッシュし、プルリクエストを作る。差分が無いときは作らない。ブランチ名と PR の作り方は、そのクラウド実行環境が定めるものに従う。

`ichy-retrospective` は、今回保存または更新した RETRO が差分にあるときだけ作る。対象が 0 件、またはすべて skip で差分が無いときは作らない。`ichy-execute` も実装の差分があるときだけ作る。`ichy-mode` 自身は、`resolved` のときのセッション完了の1コミットだけを行い、それ以外はコミットしない。`pr` と `none` ではコミットしない。子は `resolved` でもコミットもプッシュもしない（`ichy-cleanup` が仕様どおり行う削除コミットは除く）。`none` と `resolved` のとき、子へ渡す制約は「コミット・プッシュしない」。`pr` のときは「変更をプルリクエストにする」。

## 利用上限

再起動の回数、序盤ゲートの1回との分離、最大3周に数えないこと、席を外せる一言を出さないこと、モデル行は実際に渡した値であること、`残` の1行は ichy-mode の SKILL.md が正。ここは検出と、候補の渡し方だけを書く。

### pi

`dispatch.sh` は、そのロールの `[pi]` `<role>_fallback` が設定されていて、子の終了が 0 でも 124 でもなく、子の stderr が終端パターンに一致するときだけ exit 5 を返し、stderr に `dispatch: usage limit` を出す。未設定、または値が読めないときは終了コードを変えない。dispatch 自身の 2 / 3 / 4 の意味は変えない。子の終了コードは 0 と 124 以外なら 5 にし得る。`0` と `124` はパターンがあっても変えない。利用上限は exit 5 かつ stderr に `dispatch: usage limit` があるときだけである。行が無い exit 5 は子の失敗であり、再起動しない。

終端パターンは `skills/ichy-mode/scripts/quota-fallback.sh` だけが持つ。大文字小文字を区別する部分文字列である。`GoUsageLimitError` / `FreeUsageLimitError` / `Monthly usage limit reached` / `available balance` / `insufficient_quota` / `out of budget` / `quota exceeded` / `billing` / `subscription_sharing_usage_limit_exceeded` / `subscription_sharing_workplace_individual_usage_limit_exceeded` / `code 1308`。さらに、`match` に `--failed-provider` で subscription provider を渡したときだけ、サブスクのアカウント／プランのレート上限文言（例: `exceed your account's rate limit` / `Monthly Google AI Ultra allowance reached` / `is not available on the Google AI Ultra plan` / `reached your monthly` / `reached today's`）も終端とする。rate limit / too many requests / 429 単体は含めない。unknown model も含めない。dispatch は子 stderr の検出に失敗 provider を渡す。種別が subscription のレート上限のとき、stderr に `dispatch: subscription-rate-limit` を加える。

代替列は `models.conf` の `[pi]` `<role>_fallback`。カンマ区切りの `provider/model`。`inherit` も置ける。並びが探索順。`execute` / `fix` は `implementer`、`review` は `reviewer`、`cleanup` は `staff`、`retro` は `techlead`。未設定が既定で、未設定なら再起動は起きない。代替列でも、サブスクを先に採る（「難易度でプールから選ぶ」のサブスク優先と同じ。同程度の強さならサブスク）。強さの幅（「PdM 基準の強さの幅」）の範囲外は `--strength` で飛ばす。同程度かどうかは下の価格差の規則で決め、課金種別は `model-billing.sh`（auth.json の `type` と既知サブスク provider 表）で決める。どちらも `quota-fallback.sh` が判定し、PdM はしない。

設定例（実在のモデル ID ではない）:

```text
[pi]
implementer_fallback=<provider>/<model>,inherit
```

選出は PdM が次を実行し、価格も一覧も自分で判定しない。

```bash
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select --role <implementer|reviewer|staff|techlead> \
  --failed-provider "<失敗した起動の provider>" --failed-model "<失敗した起動の model>" \
  --resolved-provider "<親の provider>" --resolved-model "<親の model>" \
  --effort "<失敗した起動に渡した段>" \
  --state "<cwd>/.pistack/claims/fallback-<slug>-<ステップ>.state" \
  [--strength "<要素>=<weaker|same|stronger>"]... [--subscription-rate-limit]
```

stderr に `dispatch: subscription-rate-limit` があるときは、上のコマンドに `--subscription-rate-limit` を付ける。

`--failed-*` は失敗した起動に実際に渡した値である。空のときは、inherit の解決値を失敗モデルにする。`--resolved-*` は親（`PI_PROVIDER` / `PI_MODEL`）で、空なら空にする。inherit の解決値は、明示の provider と model を付けない再起動で実際に選ばれる provider と model である。ロールの model が具体値ならそれを使い、provider も具体値ならそれを使う（未設定または inherit なら空）。ロールの model が未設定または inherit なら `--resolved-*` を使う。解決した provider と model が失敗モデルと両方一致するなら停止する。`--effort` は失敗した起動に渡した段で、空なら空にする。`--state` は、その起動列ごとに1つのファイルである。起動列とは、1つのステップの子を最初に起動してから、その子が成功して戻るか止まるまでの再起動の列である。ループの周が変われば、同じ slug の `fix` でも別の起動列である。スクリプトが、失敗したモデルと、この起動列で既に選んだ代替（`inherit` を含む）をそのファイルに追記し、次の `select` で自動で除外する。PdM はこれまでの起動を覚えて `--exclude` に並べない（`--exclude` は互換のために残る）。stdout の最後の行 `attempt=<n>` が、その起動列で選んだ代替の数である。前の起動列の除外と `attempt` を持ち越さないため、PdM はステップの子を最初に起動する前に `bash <skill-dir>/scripts/quota-fallback.sh clear --state "<同じファイル>"` を実行し、そのステップを終えたら（成功、停止、失敗のどれでも）もう一度実行する。省かない。`clear` はファイルが無くても `state=cleared` で exit 0 である。

stdout が `provider=` / `model=` / `thinking=` の3行なら、その1回だけ `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` を命令の前置で付ける。後続の子へ export しない。`models.conf` は書き換えない。stdout が `inherit` のときは、provider と model の明示 env をその1回に付けない。thinking は、失敗した起動に渡した段を維持する。候補が対応しない段のときだけ、stdout の thinking は丸めた段である。難易度は選び直さない。

終了コード: `0` 採用 / `1` 代替列が未設定 / `2` 引数か値の誤り / `3` 前提不足（`pi --list-models` か python3）/ `4` 停止。0 以外は再起動しない。`4` は候補なしの停止、`1` / `2` / `3` は失敗として stderr を報告して止まる。

サブスクの先取り: 列の最初の `inherit` より前にある具体候補を一度見て、失敗モデルと同じ provider でなく、下の飛ばす規則（除外・一覧・同 base id・価格）に当たらず、`model-billing.sh` が `subscription` を返す最初の候補があれば、それを採用する。課金種別が判定できない候補は payg として扱う。失敗モデルの価格が判定不能なら先取りしない。`--auth <path>` は `model-billing.sh` に渡る。先取りで決まらなければ、次の規則で選ぶ。`--subscription-rate-limit` のときは、列順の採用でも失敗と同じ provider の具体候補は飛ばす（サブスクのレート上限は provider 単位で共有する）。

規則は列の上からである。inherit なら採用する。解決した provider と model の文字列が失敗モデルと両方一致するなら停止し、後ろの候補は見ない。`pi --list-models` に無い具体候補は飛ばす（1行目は見出し）。同じ provider で base id が同じ変種は飛ばす。base id は末尾の `@256k` / `@500k` / `@300k` / `@1m` / `-fast` / `:fast` / `:slow` / `:free` を繰り返し除いたものである。失敗モデルの output 単価が 0 か欠損なら、残りは判定不能で inherit に落ちる。価格ファイルに無い provider も欠損なので、その失敗では具体候補を選ばない。候補の output が 0 か欠損なら飛ばす。`|候補 - 失敗| / 失敗 >= 0.5` なら飛ばす。それ以外は採用する。全部飛んだら inherit。その inherit の解決が失敗モデルと同じ、または inherit を除外済みなら停止する。

output 単価は `~/.pi/agent/models-store.json` の provider → models[].cost.output（USD per million tokens）である。`pi --list-models` に価格列は無い。cost が無い、output が無い、provider がファイルに無い、は欠損である。0 をコードに埋め込まない。

エフォートの対応段は、provider が cursor のとき `~/.pi/agent/cursor-sdk-model-list.json` の parameters[].id == `reasoning_effort` の values である。それ以外は models-store.json の thinkingLevelMap で、値が null の段は非対応である。対応段の情報自体が無いモデルは、渡した段のままにする。同距離の段は `off none minimal low medium high xhigh max` の手前を採る。

### Cursor / Claude Code

v1 では検出しない。終了コードも子の再起動も変えない。provider が無く、ホスト固有の slug は単一値で、順序列の器が無い。代替列は読まない。
