---
genre: "サブエージェントの起動と利用上限時の代替モデル"
slug: "dispatch"
---

# サブエージェントの起動と利用上限時の代替モデル

## ADR-001 終端パターンは1ファイルだけが持ち、dispatch は fallback 設定時だけ exit 5 を返す

- id: ADR-001
- status: accepted
- source: 利用上限時の代替モデル D-001
- 背景: サブエージェントが利用上限で落ちても、別モデルへ切り替える手順が PdM に無かった。
- 決定: 大文字小文字を区別する部分文字列の一覧を `skills/ichy-mode/scripts/quota-fallback.sh` だけに置く。dispatch はそのロールの `fallback` が設定されていて、サブエージェントの終了が 0 でも 124 でもなく、stderr がパターンに一致するときだけ exit 5 と `dispatch: usage limit` を出す。未設定・読めないときは終了コードを変えない。
- 理由: 検出できる語を1か所に集めると、dispatch のテストと選出のテストが同じ定義を見る。未設定なら何も起きない、が既定として安全。
- 影響: rate limit / too many requests / 429 単体 / unknown model は対象外。サブエージェントの 2/3/4 はパターン一致で 5 に置き換わり得る。dispatch 自身の 2/3/4 の意味は変えない。

## ADR-002 利用上限の判定は exit 5 かつ dispatch: usage limit 行あり

- id: ADR-002
- status: accepted
- source: 利用上限時の代替モデル D-002
- 背景: サブエージェント自身が 5 で終了した場合もそのまま 5 になる。
- 決定: 終了コードだけでは判定しない。stderr に `dispatch: usage limit` があるときだけ利用上限とする。
- 理由: 終了コードを再利用するとサブエージェントの失敗と衝突する。行を条件にすれば、表を増やさずに区別できる。
- 影響: PdM の手順と HOSTS の終了コード表にこの条件を書く。テストは「サブエージェントの exit 5・行なし → 利用上限ではない」「サブエージェントの exit 5・行あり → 利用上限」を固定する。

## ADR-003 inherit の解決値は、明示指定なしの再起動で dispatch が実際に解決する値

- id: ADR-003
- status: superseded
- superseded-by: ADR-013
- source: 利用上限時の代替モデル D-003
- 背景: `--resolved-*` を親の `PI_PROVIDER` / `PI_MODEL` と定義したが、dispatch の解決順は「明示 env > ロール設定 > 親」である。ロール設定があると `inherit` の再起動はロール設定のモデルに戻る。
- 決定: `--resolved-*` は、明示の provider/model を付けずに再起動したときに dispatch が実際に解決する provider/model とする。ロールの model が具体値ならそれを使い、provider も具体値のときだけ使う（未設定または `inherit` なら空）。ロールの model が未設定または `inherit` なら親を使う。
- 理由: 「inherit = 親」という定義は、ロール設定がある構成で嘘になる。比較に使う値は実挙動でなければ、停止すべきケースで採用してしまう。
- 影響: HOSTS の定義、SKILL の手順、`select` の引数の意味を同じ定義に揃える。ロール設定のモデルが失敗モデルと同じなら exit 4 になる。

## ADR-004 --failed-* が空なら解決値を失敗モデルとして扱う

- id: ADR-004
- status: accepted
- source: 利用上限時の代替モデル D-004
- 背景: inherit 起動では PdM が `--failed-*` を空で渡す。空だと失敗モデルの価格が欠損扱いになり、具体候補が1件も選ばれず、同じ親モデルを再起動していた。
- 決定: スクリプト側で `--failed-*` が空のときは `--resolved-*` を失敗モデルとして使う。
- 理由: PdM に resolved を failed として渡させるより、スクリプト側の既定の方が事故が少ない。
- 影響: 既定の inherit 起動でも具体候補が選ばれる。`inherit` は失敗モデルと同じと判定されて exit 4 になる。空の入力をテストする。

## ADR-005 価格はローカル JSON の cost.output を読み、0 をコードに埋めない

- id: ADR-005
- status: accepted
- source: 利用上限時の代替モデル D-005
- 背景: 代替候補を「近い価格」で選ぶには単価が要る。`pi --list-models` に価格列は無い。
- 決定: `~/.pi/agent/models-store.json` の provider → models[].cost.output を使う。provider が無い、cost が無い、output が無い、はすべて欠損。欠損なら具体候補を選ばず `inherit` に落ちる。
- 理由: 価格 0 の provider 名をコードに書くと、ファイルの cost を読む前提に反する。0 は欠損と同じ扱いにする。
- 影響: `models-store.json` に無い provider では具体候補が選ばれず inherit になる。これは仕様であり、警告を出すかは残課題。

## ADR-006 同じ provider の base id が同じ候補は変種として飛ばす

- id: ADR-006
- status: accepted
- source: 利用上限時の代替モデル D-006
- 背景: 実カタログの変種は `@1m` / `@300k` / `:fast` / `:slow` / `:free` だったが、実装は `@256k` / `@500k` / `-fast` しか剥がしていなかった。
- 決定: 末尾の `@256k` / `@500k` / `@300k` / `@1m` / `-fast` / `:fast` / `:slow` / `:free` を繰り返し除いたものを base id とし、同じ provider で base id が同じなら飛ばす。別 provider では飛ばさない。
- 理由: 同じモデルの容量違い・速度違いを別候補として数えると、代替を尽くす前に同じモデルを何度も再起動する。
- 影響: テストのフィクスチャは実カタログの接尾辞を持つ。接尾辞の追加は実データを見て決める。

## ADR-007 dispatch は起動時に自分をスナップショットして exec する

- id: ADR-007
- status: accepted
- source: 利用上限時の代替モデル D-007
- 背景: bash はスクリプトを逐次読みながら実行する。サブエージェント（execute / fix）は実行中の `dispatch.sh` を同じパスに上書きでき、オフセットずれの構文エラーで親が落ちた。
- 決定: 起動時に一時ファイルへコピーし、そのスナップショットを `exec bash` する（元の `script_dir` は環境変数で渡す）。
- 理由: 実行中の in-place 書き換えを禁止しても、サブエージェントは `mv` で置換できる。実行側がスナップショットを持てば、書き換えのタイミングに依存しない。
- 影響: `mktemp` / `cp` の失敗を終了コード表に入れるのは残課題。回帰テストはスキルツリーのコピーと、fake pi による遅延書き換えで作る。

## ADR-008 v1 の利用上限検出と代替列は pi だけ

- id: ADR-008
- status: accepted
- source: 利用上限時の代替モデル D-008
- 背景: Cursor / Claude Code には provider が無く、ホスト固有の slug は単一値で、順序列の器が無い。
- 決定: Cursor / Claude Code では検出しない。終了コードもサブエージェントの再起動も変えない。代替列は読まない。
- 理由: 順序列を持てない環境で「次を試す」を実装すると、状態をどこかに持つ必要が出る。
- 影響: HOSTS に「v1 では pi 以外は検出しない」と明記する。設定例に実在のモデル ID や価格を書かない。

## ADR-011 サブスクのレート上限は failed provider が subscription のときだけ終端

- id: ADR-011
- status: accepted
- source: サブスクレート制限時のプロバイダ切替 D-001
- 背景: claude-code 等のサブスクは HTTP 429 でもアカウントのレート上限文言を返す。汎用 `429` / `rate limit` を終端に含めると payg の一時スロットルまでフォールバックしてしまう。
- 決定: サブスク向けの部分文字列は `quota-fallback.sh` に置き、`match` は `--failed-provider` が subscription のときだけそれらで終端とする。dispatch は失敗 provider を渡し、該当時は `dispatch: subscription-rate-limit` を stderr に足す。`select --subscription-rate-limit` は列順でも同一 provider を飛ばす。
- 理由: 一時スロットルとアカウント上限を分け、同一サブスク provider への即再試行を避ける。
- 影響: ADR-001 の「パターンは1ファイル」のまま。HOSTS と SKILL に新行と `select` フラグを書く。

## ADR-010 非同期のサブエージェント起動は arena 専用にせず dispatch.sh の `--async` として持つ

- id: ADR-010
- status: accepted
- source: arenaと非同期dispatch D-001
- 背景: arena は候補3件を並列に実装させる。並列の起動経路が必要になった。
- 決定: `dispatch.sh --async`（`--out-dir` / `--label`）でサブエージェントを裏で起動して即座に戻り、`dispatch-await.sh` で `status` が揃うのを待つ。非同期の title state は `<base>-<run id>` に書き、サブエージェントは終了時に自分のファイルだけ消す。
- 理由: 非同期を `arena.sh` の中に閉じると、dispatch.sh を使う他の役割（review の並列など）で使えない。既存の argv・tmp・title state・終了コードの経路を「同じ dispatch を裏で呼ぶ」だけで再利用できる。
- 影響: 同期の dispatch の挙動・終了コード・stderr の形は変えない。title 表示の拡張は `<base>-*` のうち期限内で mtime が最新のものを読む。テストは遅いスタブ pi で即時復帰と `status` を確認する。
## ADR-012 agents/*.md は内部ワーカーとし、SKILL.md は親が渡すリポジトリ内の絶対パスだけを読む

- id: ADR-012
- status: superseded
- superseded-by: ADR-018
- source: 内部スキルをスラッシュ候補に出さない D-003
- 背景: `agents/*.md` の description に「a person invokes the ichy-... skill directly for the top-level entry」が残り、入口一本化の方針と矛盾していた。手順2の `../skills/<name>/SKILL.md` を読むフォールバックは、ユーザースキルディレクトリのリンクが無くなると成立しない。
- 決定: 5つの `agents/*.md` の description を「`ichy-mode` が起動する内部ワーカーで直接の入口ではない」に統一する。手順1（親が渡した SKILL.md の絶対パスを最初に読む）は維持し、手順2を「絶対パスが無ければ作業を始めず最終メッセージで返す。ホームのスキルディレクトリは探さない」に置き換える。symlink 解決コマンドでリポジトリへ誘導する案はホスト差と道具名の持ち込みがあるため採らない。
- 理由: ASK で description も直すことが確定した。親から必ず絶対パスを渡す契約を維持すれば、ホスト固有の道具に依存せずに読み込み経路を1本にできる。
- 影響: `README.md` / `README.en.md` / `shared/hosts.md` と関連テスト（link / hosts-doc / entry-points / claude-agents / cursor-agents）を新しい契約に合わせる必要がある。

## ADR-013 利用上限の代替は同じ一覧から失敗したモデルを除いて選び直し、最後に親を継承する

- id: ADR-013
- status: accepted
- source: ichy-setup-をモデル一覧だけにする D-003 ichy-setup-をモデル一覧だけにする D-002
- 背景: ロールごとの `fallback` が無くなり、代替の候補元と `inherit` の解決先が変わった。
- 決定: `quota-fallback.sh select` は、`[pi] pool` と末尾の暗黙の `inherit` から、強さの幅とサブスク優先で次を選ぶ。`inherit` の解決値は常に親とする。一覧が無ければ exit 1、親も失敗済みなら exit 4。dispatch が利用上限を検出して exit 5 を返すのは、一覧が読めるときだけにする。
- 理由: 利用者が「同じ一覧から選び直す」を選んだ。全体で1本の代替列を別に持つ案と、機能を廃止する案は選ばれなかった。
- 影響: ADR-001 の「fallback 設定時だけ」は「一覧が読めるときだけ」と読み替える。`inherit` は具体的な候補をすべて試したあとにだけ現れ、強さのラベルで先に選ばれない。

## ADR-014 利用上限の状態ファイルは起動列の単位で扱い、開始前と終了後に必ず消す

- id: ADR-014
- status: accepted
- source: 決定的判断のツール化レビュー D-005
- 背景: `select --state` は成功した代替も除外に足す。状態ファイルが周をまたいで残り、1周目に成功した代替が2周目で除外されて、使える代替があるのに打ち切られた。
- 決定: 起動列を「1つのステップのサブエージェントを最初に起動してから、成功して戻るか止まるまで」とし、周が変われば別の起動列とする。最初の起動の前と終了後（成功、停止、失敗のどれでも）に `quota-fallback.sh clear --state <file>` を実行する。`clear` は何度実行してもよい。
- 理由: 除外の累積は、同じ起動列の中での無限ループを防ぐためのものである。周をまたいで持ち越すと、正常な代替まで捨てる。
- 影響: `shared/hosts.md` の再起動の手順に `clear` が入る。PdM が手順どおり実行することに依存する。

## ADR-015 接続の中断と一時的なレート制限を exit 6 で返し、他のプロバイダで続行する

- id: ADR-015
- status: accepted
- source: 子の接続中断時に他のプロバイダで続行する D-001
- 背景: ADR-001 と ADR-011 は、一時的なレート制限（`429` / `rate limit` / `too many requests`）を利用上限の検出から外している。自動で再起動するのは利用上限（exit 5）だけだったので、review が Cursor SDK の中断で失敗すると、他のプロバイダに候補があっても止まっていた。
- 決定: pi の一覧が読めて、サブエージェントの終了が 0 でも 124 でもなく、利用上限に一致せず、stderr の末尾が接続の中断か一時的なレート制限なら、dispatch は exit 6 と `dispatch: provider interrupted (connection|rate_limit)` を返す。PdM は両方がそろったときだけ、他のプロバイダのモデルで同じステップを続ける。どのプロバイダの中断でも、`spec` / `execute` / `review` / `fix` / `retro` / `cleanup` のすべてで扱う。両方の文言があれば利用上限を優先する。
- 理由: pi は一時的な失敗を既定で3回再試行するので、サブエージェントが終了した時点で再試行では直っていない。`match` の種別に足す案は、`ichy-durable` が `match` を利用上限の証拠に使うので採らない。終了コードを変えず stderr の行だけ足す案は、`--async` の `status` で区別できないので採らない。
- 影響: ADR-011 のうち変わるのは、一時的なレート制限では他のモデルへ切り替えないという範囲だけである。`match` がサブスクのレート上限の文言を、失敗した provider が subscription のときだけ終端とする決定と、`--subscription-rate-limit` は変わらない。一時的なレート制限は今も利用上限（exit 5）ではなく、別の経路（exit 6）で扱う。ADR-001 の「対象外」も exit 5 については有効で、文言を `quota-fallback.sh` だけに置く方針も変わらない。検出が pi だけである点（ADR-008）も同じである。中断は `ICHY_USAGE_LIMIT_LOG` に書かない。一覧が未設定ならサブエージェントの終了コードのままである。

## ADR-016 中断後の選出は、失敗したプロバイダを外し、価格を比べない

- id: ADR-016
- status: superseded
- superseded-by: ADR-023
- source: 子の接続中断時に他のプロバイダで続行する D-002
- 背景: `quota-fallback.sh select` は、失敗したモデルの価格が無いと具体候補を選ばない。cursor の主なモデルの価格はローカルの `models-store.json` に見つからず、そのままでは cursor の失敗から他へ移れなかった。
- 決定: `select --other-provider` を足す。失敗したプロバイダと、同じ起動列で先に失敗したプロバイダを外し、強さの幅とサブスクの先取りだけで選ぶ。外したプロバイダは state に `blocked` として残す。`inherit` は、親のプロバイダが分かっていて、外したものと別のときだけ採る。候補が無ければ exit 4 で止まる。
- 理由: 価格を条件に残すと、価格の無いプロバイダの中断から切り替えられない。state に残すのは、同じ起動列で利用上限と中断が混ざっても、失敗したプロバイダへ戻らないためである。
- 影響: `--other-provider` を付けず、state に `blocked` が無いときの選出は変わらず、価格を使う（ADR-005）。state は利用上限と共有し、起動列の単位で消す（ADR-014）。候補が尽きたら、同じプロバイダでは起動し直さず、途中の変更を残して報告する。

## ADR-017 途中の変更は取り消さず、次のサブエージェントが続きから進める

- id: ADR-017
- status: accepted
- source: 子の接続中断時に他のプロバイダで続行する D-003
- 背景: `execute` / `fix` は変更を途中まで書いて中断することがある。Cursor SDK の中断の文言も、作業が済んでいる可能性を示す。
- 決定: 途中の変更を残し、再起動するタスク文の `前提` に、前のサブエージェントが中断したこと、作業ツリーの変更と書きかけのレポートを確かめて続きから進めることを足す。
- 理由: 自動で取り消すと、他の未コミットの変更を消すおそれがある。
- 影響: 続きから進めるかどうかは、PdM とサブエージェントが手順に従うことに依存する。

## ADR-018 サブエージェント定義は配布せず、組み込みの汎用の種別に SKILL.md の絶対パスを読ませて起動する

- id: ADR-018
- status: accepted
- source: cursor-でワーカーを候補に出さない D-001
- 背景: Cursor のチャット欄の `/` 候補に、内部ワーカー5件がサブエージェント定義の説明文で出ていた。Cursor はサブエージェント定義を全件載せ、定義の側で隠すキーは見当たらなかった。Cursor は設定が既定なら `~/.claude/agents` も読む。
- 決定: Cursor と Claude Code の両方で定義の配布をやめ、`agents/` を削除する。起動は組み込みの汎用サブエージェント（Cursor は `generalPurpose`、Claude Code は `general-purpose`）に SKILL.md の絶対パスを読ませる形にする。定義が持っていた共通の規則は、`shared/hosts.md` の固定ブロックをプロンプトの最後に置いて渡す。SKILL.md は親が渡すリポジトリ内の絶対パスだけを読み、ホームのスキルディレクトリは探さない（ADR-012 から引き継ぐ）。
- 理由: ユーザが両ホストで配布をやめると決めた。Cursor だけやめても、Cursor が `~/.claude/agents` を読むので候補が消えない。定義をリポジトリに残すと、使わない定義と二重の規則が残る。
- 影響: pi の起動方法は変わらない。`ichy-*` を種別として渡す記述は無くした。定義を読み込んだまま動くセッションのため、タイトルの hook はスキル名の `subagent_type` も引き続き認める。

## ADR-019 Claude Code のネスト禁止は、タスク文の指示だけで担保する

- id: ADR-019
- status: accepted
- source: cursor-でワーカーを候補に出さない D-004
- 背景: ネスト禁止は定義の `disallowedTools: Agent` で機械的に担保していた。定義を配布しないと使えない。
- 決定: 共通の規則の「サブエージェントを起動しない」だけで担保する。別の機械的な方法は作らない。
- 理由: 定義の配布をやめることを優先し、担保がタスク文だけになることをユーザが了承した。Cursor はもともとタスク文だけである。
- 影響: Claude Code でサブエージェントが入れ子に起動することを、機械的には止められない。pi は `dispatch.sh` が引き続き拒否する。

## ADR-020 タイトル状態ファイルの書き込み中の INT/TERM は記録だけにし、登録後に後始末して 143 で終わる

- id: ADR-020
- status: accepted
- source: dispatch.sh-が-sigterm-で状態ファイルを残す競合を直す D-001
- 背景: write_title_state の実行中に dispatch が SIGTERM を受けると、状態ファイルまたは一時ファイルが残った。申し送りの案は mv の前に title_state を設定することだった。ユーザは範囲の変更なしで、この競合を直すと確定した。
- 決定: 書き込みの間は INT / TERM の trap で受信を記録するだけにし、登録の後で exit 143 する。書き込みは INT / TERM を無視するサブシェルにまとめ、終了コード 0 を「自分が置いた」と同じ意味にする。一時ファイルはサブシェルが自分で作ったときだけ消す。
- 理由: mv の前に title_state を設定するだけでは、置いた直後の SIGTERM では残らなくなるが足りない。mv が失敗する場合に登録の取り消しの前に受けると、他人の状態ファイルを消す。一時ファイルを作ってから登録するまでの隙間も残る。trap の無い SIGTERM では bash が前景の mv の終了を待たずに EXIT trap を走らせるので、後始末の rm と mv の順序しだいで残りうる。
- 影響: 書き込みの開始から登録までに SIGTERM / SIGINT を受けたら、子は起動せず 143 で終わる。mv が失敗したら警告して続け、自分の一時ファイルだけを消し、既にある状態ファイルは消さない。143 は既存の on_signal と同じ。警告の文言は変えない。状態ファイルのパス・形式・期限、拡張、async の外側は変えない。

## ADR-021 タイトル状態の一時パスに何かあれば開かず、警告して続ける

- id: ADR-021
- status: accepted
- source: dispatch.sh-が-sigterm-で状態ファイルを残す競合を直す D-004
- 背景: noclobber が拒むのは既存の通常ファイルだけで、FIFO やデバイス（それを指す symlink を含む）は開く。FIFO なら exec 3>"$tmp" が読み手を待って止まる。書き込み中はサブシェルが TERM を無視し、親は記録するだけになったので、SIGTERM が効かなくなった。--timeout の監視もまだ始まっていない。デバイスへの symlink なら書き込みが成功し、他人の symlink を mv で動かしたうえ、後始末で消す。要件「書かず、消さず、警告して続ける」に反する。
- 決定: 一時パスに何かあれば（壊れた symlink を含む）開かずに、警告して続ける。
- 理由: 写しで、FIFO と /dev/null への symlink の両方が残り、警告して子が動き、テストも成功した。
- 影響: 検査と open の間の隙間は残る。FIFO の検査は待ちに上限を付け、超えたら KILL して失敗にする。

## ADR-022 代替は、条件を満たす候補を集めてから、課金種別と単価で選ぶ

- id: ADR-022
- status: accepted
- source: models.conf-の一覧をアルファベット順にする D-004
- 背景: `quota-fallback.sh select` は一覧を上から走査していた。並び順を使わない選出規則が必要になった。
- 決定: 飛ばす規則を通った候補を集め、失敗と別 provider のサブスク、output 単価が正のもの、単価の安い順、`provider/model` の昇順で最初の1件を採る。強さの幅を使うときは、段ごとにこの順を当てる。
- 理由: 一覧の並びに関係なく同じ代替を選ぶため。最も安いものを採るのはユーザの選択で、失敗モデルに最も近い価格を採る案は選ばれなかった（安さを選んだ理由の記録は無い）。
- 影響: 一覧で後ろにあっても安い候補が先に選ばれる。価格差 0.5 の条件、除外、state の書式、終了コードは変わらない。

## ADR-023 接続中断の代替では、単価の無い候補を外さず、単価のある候補の後に置く

- id: ADR-023
- status: accepted
- source: models.conf-の一覧をアルファベット順にする D-005
- 背景: `--other-provider` は価格で候補を外さないので、単価の安い順に並べるとき、単価の無い候補の位置を決める必要があった。
- 決定: 課金種別が同じなら、単価が正の候補を先、0 か欠損の候補を後にする。サブスクは単価が無くても先に採る。
- 理由: 単価の無い候補を外すと、価格の無い provider へ移れなくなる。
- 影響: dispatch の ADR-016（中断後の選出で価格を比べない）が実装と合わなくなる。

