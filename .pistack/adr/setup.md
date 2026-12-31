---
genre: "ichy-setup のホスト別設定"
slug: "setup"
---

# ichy-setup のホスト別設定

## ADR-001 他ホストの slug フラグは exit 2 で拒否する

- id: ADR-001
- status: superseded
- superseded-by: ADR-018
- source: ichy-setup-cross-host-write D-001
- 背景: `set <role> --cursor-model S` は、検出ホストに関係なく `[cursor]` へ書き、note を stderr に出すだけで exit 0 だった。SKILL.md と HOSTS.md に明記された意図的な仕様だったが、利用者は誤動作と見ていた。
- 決定: note を出して書き込む挙動をやめ、exit 2 で拒否する。stderr は `--host <そのホスト>` を付けるか、そのホスト上で設定するよう促す。`--cursor-model` / `--claude-model` の両方が対象。書き込み・読み込みより前に判定し、設定ファイルは作られも変更もされない。
- 理由: 書いた値が現在のホストでは読まれない。成功に見える書き込みは混乱を作る。
- 影響: 設定ファイルの受理条件は、slug のセクションと同じホストを `--host` で明示したときだけ書ける、である。

## ADR-002 既存の他ホストの slug 設定は残す

- id: ADR-002
- status: superseded
- superseded-by: ADR-018
- source: ichy-setup-cross-host-write D-002
- 背景: 拒否規則に変えても、既に書かれた他ホストの値は残る。Cursor 上では有効な設定である。
- 決定: 既存値を消さない。移行処理は書かない。`init` / `unset` の挙動も変えない。
- 理由: 拒否は今後の書き込みを止める規則であり、既存の有効な設定を破壊しない。
- 影響: 例として `[cursor] implementer_cursor_model` は残る。

## ADR-004 受理条件は slug フラグのセクションと選択したホストの一致

- id: ADR-004
- status: superseded
- superseded-by: ADR-018
- source: ichy-setup-cross-host-write D-004
- 背景: HOSTS.md は `--host <書き込み先>` を明示すれば書けると書いていたが、実装はフラグのセクションと `--host` が一致するときだけ通す。`--host pi` と `--cursor-model` は exit 2。
- 決定: 文言を、slug のセクションと同じホストを `--host` で明示したときだけ書ける（例: `--host cursor` と `--cursor-model`）。`--host` が別ホストなら exit 2、に直す。判定の言い方も検出ホストではなく、選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）にする。
- 理由: README は正確に書いており、正本の HOSTS.md と食い違っていた。読む人が受理条件を誤解する。
- 影響: 文言のみ。挙動は変えない。`test-hosts-doc.sh` は見出しと信号だけを見るので、テスト追加はしない。

## ADR-005 汎用ロール staff を新設し、cleanup を staff に移す

- id: ADR-005
- status: accepted
- source: cleanup用staffロール追加 D-001
- 背景: ロールは pdm / implementer / reviewer / techlead の4つで、review と cleanup が同じ reviewer に同居していた。cleanup だけ安いモデルに落とせない。
- 決定: staff を汎用ロールとして足し、ステップ対応を cleanup から staff へ変える。review は reviewer のまま。cleanup 専用ロール（名前も cleanup）は採らない。将来は軽い retro や軽い fix も載せ得る。
- 理由: 専用名にすると住人が1つのときに名が狭すぎ、あとから汎用化するときに設定キーと docs を二度直すことになる。
- 影響: ROLES、ステップからロールへの対応、dispatch.sh、quota-fallback.sh の --role、shared/hosts.md のステップ表とモデル解決・利用上限の節、ichy-mode のロール対応、ichy-setup の表と質問順に staff が入る。既存4ロールの設定キーと解決順は変えない。

## ADR-006 staff の入居条件は判断の所在であり、作業の軽重ではない

- id: ADR-006
- status: accepted
- source: cleanup用staffロール追加 D-002
- 背景: 汎用ロールの境界を決めないと、将来 fix や retro を staff に載せるかで判断が割れる。
- 決定: 入居条件を「判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ」の1行として ichy-setup に書く。作業の重さ（不可逆かどうか）は条件にしない。
- 理由: cleanup は不可逆削除と削除コミットを行うので「軽い作業」ではない。それでも安いモデルに載せられるのは、削除可否の判断が cleanup-reviews.sh に集約されていて、モデル側の仕事が出力の読み取りと報告だけだからである。
- 影響: ロールの選び方が「作業の軽重」ではなく「判断の所在」で説明できるようになる。重い判断をモデルに残す作業は staff に載せない。

## ADR-007 ロールを足すときはモデル値も同時に決め、実投入は PdM に任せる

- id: ADR-007
- status: superseded
- superseded-by: ADR-018
- source: cleanup用staffロール追加 D-003
- 背景: ロールを足しても値が未設定なら親を継承したままになり、安いモデルに落とす目的が果たせない。
- 決定: ロール定義だけでなく、staff の provider / model / thinking と Cursor / Claude の slug も設定する。ただし実ファイル models.conf への投入は PdM の ichy-models.sh set に任せ、実装の差分には含めない。
- 理由: 設定値はユーザしか決められず、実装の受け入れ基準（テスト）とは別の作業だから。
- 影響: pi は commandcode/deepseek/deepseek-v4.1-flash と thinking medium、cursor は composer-2.5-fast、claude は haiku。staff_fallback も reviewer_fallback とは別に持つ。

## ADR-008 難易度選択のプールを持てるのはサブエージェントの4ロールで、pdm は外す

- id: ADR-008
- status: superseded
- superseded-by: ADR-017
- source: 難易度でプールからモデルを選ぶ D-002
- 背景: プールを持てるロールの範囲で、ichy-setup の質問と PdM の選択規則の範囲が変わる。
- 決定: サブエージェントの4ロール（implementer / reviewer / techlead / staff）だけがプールを持てる。pdm に `--pool` / `--cursor-pool` / `--claude-pool` を書くと（空文字でも）exit 2 で拒否する。ichy-setup でも pdm は単一選択にする。
- 理由: pdm は実行中に自分のモデルを替えられないため。
- 影響: ichy-setup の手順で、プールを空にする操作を pdm に対して実行しない旨を明記する。

## ADR-009 Claude Code のプールは難易度選択にだけ使い、arena は起動しないまま

- id: ADR-009
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-003
- 背景: judge は親と別（pi は provider、Cursor は vendor）という決定があり、Claude Code のモデルはすべて Anthropic である。
- 決定: Claude Code の arena は起動しない（exit 3 のまま）。pi と Cursor の judge の選び方と、arena の候補がプールの先頭3件であることも変えない。
- 理由: ユーザがベンダー（作った会社）とプロバイダ（呼び出し窓口）の違いを確認したうえで、別ベンダーの judge が取れない Claude Code では起動しないままにすると確定した。
- 影響: arena 系の挙動とテストは変更なし。

## ADR-010 Claude Code のプールは claude_pool として cursor_pool と対称に作る

- id: ADR-010
- status: superseded
- superseded-by: ADR-018
- source: 難易度でプールからモデルを選ぶ D-004
- 背景: `[claude]` には単一の `claude_model` しか無かった。
- 決定: `[claude]` に `<role>_claude_pool=<slug>,...` を足し、命名・フラグ・検証・unset・show を `cursor_pool` と対称にする。プールのフラグは検出ホストに関係なく書ける（拒否しない）。
- 理由: 対称にすれば既存の読み書きと検証を流用できる。`--cursor-pool` が全ホストで書けるので、`--claude-pool` も揃える。
- 影響: `unset` と `validate` は `cursor_pool` も扱うようになった（従来は見なかった）。

## ADR-011 プールがあるロールの単一値フィールドは、プールの先頭を返す

- id: ADR-011
- status: superseded
- superseded-by: ADR-018
- source: 難易度でプールからモデルを選ぶ D-005
- 背景: 一次（既定）のモデルをどこに置くかの選択があった。別の `*_primary` キーを作る案もあった。
- 決定: `get <role> claude_model` / `cursor_model` はプールがあればその先頭、無ければ単一値を返す。pi は既存どおりプールの先頭から provider / model / thinking が決まる。
- 理由: ichy-setup の「2件以上ならプール、1件なら単一値」という回答と、pi の既存規則に合わせるため。
- 影響: プールが残っていると単一値や親継承の書き込みが効かないので、1件選択や親継承のときは同じロールのプールを空にする手順を ichy-setup に置いた（pdm を除く）。graft が参照する `cursor_model` もプールの先頭になる。

## ADR-012 ichy-setup はロールごとの1問で候補を複数選べるようにする

- id: ADR-012
- status: superseded
- superseded-by: ADR-017
- source: 難易度でプールからモデルを選ぶ D-006
- 背景: 単一値とプールを別の質問にするか、同じ質問にするかの選択があった。
- 決定: 1問で複数選択を許し、2件以上ならプール、1件なら単一値として書く（そのロールのプールは空にする）。pdm は単一選択。
- 理由: ユーザが同じ質問で聞く形を確定で選んだ。
- 影響: 親継承は `--inherit` とプールを空にする指定を別の実行に分ける（pi では `--inherit` と `--pool` を1回に併記できないため）。

## ADR-013 launch の既定ホストを検出したホストにする

- id: ADR-013
- status: superseded
- superseded-by: ADR-018
- source: 難易度でプールからモデルを選ぶ D-007
- 背景: `launch <role>` の既定ホストが pi に固定されており、Claude Code 上でも `pi --provider ...` を返していた。
- 決定: `--host` 省略時は検出したホストで出力する。Claude Code では `claude-model: <slug>`（未設定なら `inherit`）を出す。
- 理由: Claude Code 上で誤った起動行が出るのを直すため。
- 影響: 既定ホストに依存していた既存テストは、ホストを pi に固定する export を足して挙動を保った。

## ADR-014 models.conf のモデル候補はロールごとのプール `<role>_pool` に統一し、一次モデルは先頭エントリで決める（要素は provider/model だけ）

- id: ADR-014
- status: superseded
- superseded-by: ADR-018
- source: fixの収束 D-004 プール要素の@付きモデルid D-001
- 背景: 第2段の並列実行に向けて、ロールごとに複数のモデル候補を持てる設定が要る。当初は arena 専用の行を足す案だったが、ロールごとのプールと重なった。その後、要素を `provider/model[@effort]` と読む規則では、`pi --list-models` にある `cursor/claude-opus-5.5@300k` のような `@` を含む実モデル ID を保存できないことが分かった（`300k` が effort 語でないので exit 2）。
- 決定: `[pi]` に `<role>_pool=<provider>/<model>, ...` を置ける（`inherit` 不可）。要素は最初の `/` で provider と model に分け、model は残り全部（`@` を含んでよい）とする。effort はプールに持たせず、effort 語の検証もしない。プールがあるロールは先頭の要素が provider / model を決め、thinking は決めない（`get <role> thinking` は exit 1）。無いロールは従来の単一値を使う。arena 専用のキーは作らない。既存の単一値と、`x@high` のような旧書式の要素は読み続け、書き換えも自動変換もしない。`arena.sh` の要素分解も同じ規則にそろえる。
- 理由: ロールごとのプールに統一すると models.conf が素直になる。単一値と pool を相互に書き換える案は二重管理になるため却下した。自動変換は利用者の設定を書き換えるため却下した。effort は起動ごとに PdM が判断するとユーザが確定したので、プールに持たせない。最後の `@` の後ろが effort 語のときだけ effort とみなす案は、この決定と合わないので採らなかった。
- 影響: `ichy-models.sh` に `set --pool` / `get pool` / `unset` / `show` / `validate` / `set --check` の対応が入った。`normalize_pool` / `pool_primary` / arena の要素分解が1つの規則にそろった。`dispatch.sh` はプールの先頭から provider / model を解決し、thinking を付けない。単一値だけの設定の出力は変わらない。旧版の読み手は pool を無視する。

### 経緯

当初は要素を `provider/model[@effort]` とし、先頭の要素が thinking も決めていた。`@` を含むモデル ID を保存できないため、effort をプールから外し、`@` をモデル ID の一部として読むよう改めた。

## ADR-015 実在しないプール要素は、保存時に拒否せず、列を返す時点で外す

- id: ADR-015
- status: accepted
- source: プール要素の@付きモデルid D-002
- 背景: `@` をモデル ID として読むと、旧書式の `alpha/alpha-model@high` などは実在しないモデル ID になる。それをどこで扱うかが未定だった。
- 決定: `get <role> pool`、プールから決まる `get <role> provider|model|thinking`、`launch`、それを使う `dispatch.sh` / `arena.sh` は、`pi --list-models` の一覧に組が無い要素を外して返す。順序は保つ。`set --check` はプール要素の実在を確認しない。保存値は書き換えない。
- 理由: ユーザが、モデルを検出できない要素はエラーで止めず不明なモデルとして無視し、外すのは `ichy-models.sh` が列を返す時点にすると確定した。保存時に拒否すると、旧書式の要素を持つ既存の設定が書き換えを迫られるためである。
- 影響: プールがあるロールは、起動ごとに一覧を読む。1プロセスで一覧を読むのは高々1回で、`cmd_get` / `cmd_launch` / `cmd_show` の前読みで守る。

## ADR-016 使える要素が1件も残らないプールは、プールが無いものとして単一値から解決する

- id: ADR-016
- status: superseded
- superseded-by: ADR-018
- source: プール要素の@付きモデルid D-004
- 背景: 実在しない要素を外す（ADR-015）と、プールの全要素が外れる場合がある。ユーザの回答はこの場合を扱っていなかった。
- 決定: `get <role> pool` は exit 1 とし、provider / model / thinking は単一値（無ければ親の継承）から解決する。
- 理由: 既存の「列が無いロールは単一値を使う」規則にそろえ、空の列という3つ目の状態を作らないためである。
- 影響: 一覧が exit 0 でヘッダだけを返すときも確認できた扱いになり、全要素が外れて警告なしに単一値または親へ落ちる。この振る舞いはテストで固定した。
## ADR-017 models.conf の pdm_* を移行で削除し、ichy-setup から pdm ロールを外す

- id: ADR-017
- status: superseded
- superseded-by: ADR-019
- source: pdm基準の取得とpdm設定の整理 D-001
- 背景: PdM の強さの基準は ichy-mode 開始時のスナップショットから決まり、models.conf の pdm_* は基準に使われないのに設定できた。
- 決定: 既存の pdm_* キーを読み込み時の移行で削除し、ichy-setup は pdm を聞かず書き込まない。show の PdM 起動コマンド・PdM slug 行と launch pdm も無くす。set|get|unset|launch|validate|range pdm は unknown role: pdm で exit 2。
- 理由: キーを消すだけでは ichy-setup が pdm を聞いて書き戻す。残して無視する案・unset の案内だけ出す案はユーザ判断で却下（確定）。
- 影響: 移行は config_path から呼ぶ（ICHY_SETUP_CONFIG 指定時も）。変更があるときだけ mktemp + mv で原子的に書き換え、他の行とコメントは保ち、stderr に1行通知する（既存の split file 移行と同じ流儀）。2回目は書き換えない。pdm をロールとして受けていた quota-fallback.sh も unknown role: pdm で拒否するよう揃えた。

## ADR-018 モデル設定はホストごとの一覧1本だけにし、ロールごとの設定を全廃する

- id: ADR-018
- status: accepted
- source: ichy-setup-をモデル一覧だけにする D-001 ichy-setup-をモデル一覧だけにする D-002
- 背景: models.conf がロールごとに単一値、pool、fallback、強さの幅を持ち、設定と解決の経路が多かった。PdM は開始時の基準に対する強さの幅でサブエージェントのモデルを選ぶので、ロールごとの設定は重複していた。
- 決定: キーは `[pi] pool`、`[cursor] cursor_pool`、`[claude] claude_pool` の3本だけにする（`inherit` は要素にしない）。`launch` とロール引数は廃止し、`list` を足す。一覧が空か未設定なら、サブエージェントは全員 PdM のモデルを継承する。`dispatch.sh` は models.conf からモデルもエフォートも解決せず、明示の env、無ければ親を使う。
- 理由: 利用者が、未設定なら全員継承すると決めた。dispatch が一覧の先頭を既定に使う案は、ロールの強さの幅を無視するので却下し、PdM が選んだ1件を env で渡す形にした。
- 影響: 他ホストの slug フラグ、ロールごとのプールと単一値、`launch` に関する決定は無くなる。要素の `@` 以降をモデル ID の一部として読むこと、一覧に effort を持たせないことは変わらない。ADR-015 の「プール」はこの一覧を指す。ロール（ADR-005、ADR-006）は強さの幅を選ぶためだけに残る。

## ADR-019 models.conf に書式バージョン v1 を入れ、旧形式は互換なしで読まず、移行もしない

- id: ADR-019
- status: superseded
- superseded-by: ADR-022
- source: ichy-setup-をモデル一覧だけにする D-005 ichy-setup-をモデル一覧だけにする D-006
- 背景: 旧いロール別設定の移行は、読み込み時の自動移行、ロック、`migrate` と設計を変えるたびに回帰が出た。読めない設定の上書きや、並行する書き込みの巻き戻しの原因にもなった。
- 決定: 自動移行、ロック、`migrate` を廃止する。v1 は最初のセクションより前に `version=1` を1つ持つ。`version=` の無いファイル（v0）は警告して未設定として扱い、`validate` は exit 2、`set` は指定した一覧だけの v1 ファイルに置き換え、`unset` は触らない。未知のバージョンと重複した `version=` では、`set` と `unset` が exit 2 で何も書かない。
- 理由: 利用者が、移行を直し続けるより、`ichy-setup` で一覧を作り直す設計を選んだ。v0 への `set` を拒否して手で消させる案は、やり直すだけで復旧できる利点を損なうので却下した。
- 影響: 旧ロールキー、`pdm_*`、旧分割ファイルは、読まず、検査も報告もしない。`pdm` がロールでないことは変わらない。並行する書き込みは後勝ちになる。

## ADR-020 設定の読取失敗は未設定と区別して exit 2 にし、書き込みは1回の mv で置き換える

- id: ADR-020
- status: accepted
- source: ichy-setup-をモデル一覧だけにする D-007 ichy-setup-をモデル一覧だけにする D-008
- 背景: 読み取り途中の I/O エラーを見逃した `set` が、設定を切り詰めて置き換える経路があった。複数ホストの `set` が、一部だけ書いたあとに「何も書かなかった」と報告する経路もあった。
- 決定: 設定は、終了値で成否が分かる操作で全体を読む。読取失敗は読み取りコマンドでも `set` と `unset` でも exit 2 とし、書き込みは行わない。`set` はすべての一覧を一時ファイルに書き、1回の `mv` で置き換える。失敗したときは元のファイルを1バイトも変えない。
- 理由: 読取失敗を未設定とみなすと、利用者の設定を無言で失う。全部入るか何も入らないかにすれば、失敗後の状態を誤って報告しない。
- 影響: 存在しない設定の `validate` は exit 0、存在するが読めない設定は exit 2 になる。通常のファイル以外には書かない。

## ADR-021 モデルの候補は、`candidates` が出せたホストでは2段の番号で選び、出せなければ slug を書いてもらう

- id: ADR-021
- status: accepted
- source: モデル候補の提示と複数選択 D-001 モデル候補の提示と複数選択 D-002 モデル候補の提示と複数選択 D-003 cursorのモデル一覧を番号で選ぶ D-001 cursorのモデル一覧を番号で選ぶ D-002
- 背景: 候補を数件に絞って出していたので、狙ったモデルが一覧に無かった。「Cursor / Claude Code には一覧 CLI が無い」と固定していたが、Cursor の `agent --list-models` は slug の一覧を出す。
- 決定: `candidates` が候補を1件以上出せたら、第1段でモデル名の全件、第2段でそのモデル名の実候補の全件を番号で出す。CLI の不在、失敗、0件のときは exit 3 とし、slug をカンマ区切りで書いてもらう。どちらになるかはホスト名で固定しない。候補は減らさず、CLI が出した値だけを使う。pi のモデル ID、対話の画面、設定ファイルから slug を推測しない。effort は聞かない。
- 理由: provider にこだわらずモデル名で選び、次に実候補を選ぶ、とユーザが決めた。その場の成否で決めれば、CLI の対応が変わっても対話の手順を変えずに済む。effort は起動ごとに PdM が判断する。
- 影響: `candidates` はホストごとに分岐し、`ICHY_CURSOR_AGENT` と `ICHY_CLAUDE` で CLI を差し替えられる。Cursor と Claude Code での `--provider` は exit 2。どのホストがどちらの聞き方かは `shared/hosts.md` に書く。

## ADR-022 models.conf の書式を git config 形式の v2 にする

- id: ADR-022
- status: accepted
- source: models.conf-の-git-config-形式化 D-001
- 背景: v1 は独自の INI 風の書式で、読み書きの規則がこのリポジトリにしか無く、一覧がカンマ区切りの長い1行で読みにくく差分も見にくかった。ユーザが標準の書式を求めた。
- 決定: `pistack.version = 2` とし、一覧は `pi.model` / `cursor.model` / `claude.model` の複数値（1値1要素、出現順が一覧順）にする。CLI のフィールド名とカンマ区切りの入出力は変えない。
- 理由: git は必須の依存なので、依存を増やさず（jq / python / yq に頼らず）読める。1行1モデルになり、コメントが書ける。
- 影響: `ichy-models.sh`、SKILL.md 2本、`shared/hosts.md`、AGENTS.md、README、テストを更新した。一覧を読む呼び出し元のコードは変えていない。古い pistack は v2 を v0 とみなし、`set` で中身を捨てる。

## ADR-023 models.conf の v1 は読めるが書けない

- id: ADR-023
- status: superseded
- superseded-by: ADR-031
- source: models.conf-の-git-config-形式化 D-002
- 背景: 変換前のファイルを持つ環境でも、サブエージェントの起動は一覧を使う。
- 決定: `show` / `list` / `get` は v1 を読んで案内を出し、`set` / `unset` は exit 2 で書かずに変換を案内する。
- 理由: 呼び出し元は stderr を捨てるので、v1 を未設定にすると一覧が黙って消え、全サブエージェントが PdM のモデルを継承する。書き込みを断るのは、`set` がほかのホストの一覧を失う経路を作らないためである。変換に読み取りは必要なので、残す手間は案内の1行だけである。
- 影響: v1 の利用者は一覧を変える前に変換が要る。v1 を読める期間は決めていない。

## ADR-024 models.conf の v1 から v2 への変換は明示の `convert` だけにし、バックアップは作らない

- id: ADR-024
- status: superseded
- superseded-by: ADR-031
- source: models.conf-の-git-config-形式化 D-003
- 背景: 以前の自動移行と `migrate` は廃止済みで、読み込み時の書き換えとロックが回帰の原因だった。
- 決定: 有効な v1 だけを入力にする `convert` を足す。読み取りや `set` からは変換しない。`migrate` の名前は再利用せず、v0 は変換しない。`ichy-setup` は1回聞き、承諾されたときだけ変換する。
- 理由: 暗黙の移行に戻さないため。`migrate` を使わないのは v0 の移行と混同させないため。バックアップは、変換が情報を捨てず、置き換える前に一覧の一致を確かめ、失敗時は元のファイルに触れないので要らない。
- 影響: 読み込み時の自動移行をしない決定への例外が1つ増えた。読まれていない行は `# v1: <元の行>` のコメントとして残る（キー名の `_` は git config の構文エラーになる）。

## ADR-025 models.conf の解析と編集は git に任せ、読み終えた全文を stdin で渡す

- id: ADR-025
- status: accepted
- source: models.conf-の-git-config-形式化 D-004
- 背景: `git config -f <file>` は、読めないファイルや存在しないファイルでも未設定と同じ exit 1 を返し、外側の git の設定や環境変数の影響も受ける。
- 決定: ファイルは `cat` で1回読み、git には `-f -` で全文を渡す。`GIT_DIR` などの環境を切り離し、`--no-includes` を付ける。書き込みは一時ファイルに `git config` で行い、1回の `mv` で置き換える。
- 理由: 引用符、継続行、分かれたセクションを git と二重に実装しない。読取エラーと未設定を区別でき、ADR-020 の「1回の操作で全体を読む」も保てる。
- 影響: git が PATH に無いと、git が要る処理は exit 3。v1 / v0 の読み取りは git を使わない。

## ADR-026 壊れた v2 の models.conf は構文エラーの exit 2 とし、v0 にも未設定にもしない

- id: ADR-026
- status: accepted
- source: models.conf-の-git-config-形式化 D-005
- 背景: v0 への `set` は中身を捨てる。git は構文エラーの前に読めた値を stdout に出す。
- 決定: git config 系と分類したファイルの解析失敗は、全コマンドで `cannot parse` の exit 2 にする。
- 理由: 壊れた v2 を v0 に分類すると、次の `set` で一覧を失う。未設定（exit 1）と混同させない。
- 影響: 終了コードを確かめるまで git の出力を使わない。呼び出し元が stderr を捨てる箇所では、構文エラーが一覧不足に見えうる。

## ADR-027 未対応バージョンの models.conf は書かないまま、復旧は確認してから案内の手順で行う

- id: ADR-027
- status: accepted
- source: models.conf-の-git-config-形式化 D-006
- 背景: 警告は `ichy-setup` で作り直すと案内していたが、`set` は未対応バージョンに書かないので、案内どおりでは先へ進めなかった。版の行の欠落や誤記でこの状態になる。
- 決定: 書かない動作は変えない。版の行を直すか、退避して作り直すかを示し、承諾なしに書き換え・退避・削除しない。ストア同期の環境では、版の行を直すときはストアの側（ストアに無ければ手元）を直し、退避するときはストアと手元の両方を退避する。
- 理由: ストアだけを退避すると `pull` は何もせず、手元の未対応ファイルが残って `set` が失敗する。
- 影響: 警告、`show` の `status:`、`validate`、`ichy-setup` の SKILL.md の文面を直し、退避の経路のテストを足した。

## ADR-028 models.conf の一覧は、書き込むときだけ昇順に並べる

- id: ADR-028
- status: accepted
- source: models.conf-の一覧をアルファベット順にする D-001
- 背景: 一覧は選んだ順で保存されていた。アルファベット順にする依頼があり、書き込み時だけか、読み出しでも並べるかを決める必要があった。
- 決定: `ichy-models.sh` の `set` と v1 からの `convert` が、要素の文字列全体を `LC_ALL=C` の昇順に並べて書く。`set` で指定しなかった一覧、読み出し（`show` / `list` / `get`）、`unset`、v2 への `convert` は並べ替えない。`convert` は重複を残し、件数を変えない。
- 理由: 並べる時点と比較基準はユーザが選んだ。`set` は渡された一覧だけを置き換える契約なので、ほかの一覧には触れない。
- 影響: 選んだ順や渡した順は保存されない。手で書いた一覧は、その一覧を `set` で書き直すまで残る。順序を前提にした `test/ichy-setup` の期待値を直した。

## ADR-029 pull 成功通知は stderr に出し、ichy-models.sh は変えない

- id: ADR-029
- status: accepted
- source: cloud-models-conf-の通知が-list-get-の-stdout D-002
- 背景: ユーザストアに models.conf があるとき、list と get の stdout の1行目に pull 成功通知が入り、2行目が一覧になっていた。呼び出し側は stdout を一覧として読む。pull の skip 通知は既に stderr だった。
- 決定: cloud-models-conf.sh の pull 成功通知を stdout から stderr へ移す。通知自体は出す。pull がストアから runtime へコピーする動作は維持する。ichy-models.sh は変更しない。
- 理由: list / get のときだけ pull の stdout を捨てると、直接の pull と show / set の前の pull は stdout のまま残り、同じ通知がコマンドごとに違う場所へ出る。通知を出さないと、起動ログからコピーの成否が見えなくなる。
- 影響: list と get の stdout は一覧1行だけになる。直接 pull したときの stdout は空で、成功通知は skip と同じ stderr に出る。show の stdout 先頭から pull 通知が消えるが、host: 以降の表示形式は変えない。list / get の終了コードは変えない。

## ADR-030 push 成功通知は stdout のままにする

- id: ADR-030
- status: accepted
- source: cloud-models-conf-の通知が-list-get-の-stdout D-003
- 背景: push の成功通知も stdout に出ており、set / unset / convert の stdout にもその行が出る。
- 決定: push 通知の扱いを変えない。
- 理由: 今回の範囲は list / get の stdout から pull 通知を外すことであり、push も stderr へ移す案は範囲外とした。
- 影響: push 成功時はこれまでどおり stdout に通知が出る。ストアが runtime の内容になる動作も変えない。

## ADR-031 v1 形式の読み取りと `convert` コマンドを廃止する

- id: ADR-031
- status: accepted
- source: models.conf-の-v1-サポート廃止 D-001
- 背景: モデル一覧は v2（git config 形式）に一本化済みで、`ichy-models.sh` が v1 の読み取りと `convert`、v1 変換の案内を残していた。
- 決定: v1 の読み取り・`convert` 実装・v1 固有の警告や表示・案内を削除する。`convert` は設定をロードする前の廃止コマンド（`migrate` と同じ retired）とし、引数やファイルの有無によらず exit 2 で何も読まず書かない。`migrate` のメッセージからも v1 の `convert` 案内を除く。文書・テストも新しい契約に合わせる。
- 理由: 一覧の書式は v2 に一本化されており、v1 の読み取りと変換を残す保守コストと誤案内をなくすため。`convert` を設定ロード前に `die` させることで「何も変えない」を機械的に満たす。
- 影響: v1 フィクスチャに対する `list` / `get` は exit 1、`validate` は exit 2、`convert` は引数によらず exit 2 になる。v2 / v0 / 補完・未知バージョン・構文エラー・読取エラー・ZDR の既存契約は変えない。関連テスト（`test-convert.sh` の置き換えと v1 フィクスチャ更新）と文書6件および同期スクリプトの記述を更新する。

## ADR-032 既存の v1 ファイルは未知バージョンと同じ扱いにする

- id: ADR-032
- status: accepted
- source: models.conf-の-v1-サポート廃止 D-002
- 背景: v1 を読めなくした後、既存の v1 ファイルを `set` で黙って置き換えてよいか（v0 と同じ扱い）か、書き換えを拒否するか（未知バージョンと同じ扱い）を決める必要があった。
- 決定: v1 を未知バージョンと同じ `unsupported` として扱う。読み取りは未設定として警告し、`set` / `unset` は exit 2 で何も書かず、`validate` は exit 2 でパス付きで報告する。利用者はファイルを別名に退避してから `ichy-setup` で v2 として作り直す。
- 理由: ユーザの回答（ASK Q-001、確定）が v0 と同じ置き換えではなく、未知バージョンと同じく書き換えを拒否して退避・再作成を促す案だったため。既存の未知バージョン経路に載せることで警告文・終了コード・復旧案内を完全に一致させられる。
- 影響: v1 のファイル内容は読み取りでも書き込みでもバイト単位で不変（`mv` を呼ばず一時ファイルも残さない）。`classify_config` は `version_of_contents` を持つファイルを常に `unsupported` にし、v1 形式判定と専用分岐を消す。`pistack.version = 1` を持つ v2 ヘッダー形式も引き続き unsupported version 1 になる。

## ADR-033 ZDR が有効なとき、非対応の commandcode モデルを一覧と候補から外し、`--check` で拒否する

- id: ADR-033
- status: accepted
- source: commandcode-の-zdr-対応 D-002 commandcode-の-zdr-対応 D-004
- 背景: ZDR を有効にすると、非対応の commandcode モデルが 422 `cmd_zdr_no_providers` で失敗する。
- 決定: `ichy-models.sh` に固定の判定表（`typesafe/jev`、`typesafe/jev-1.14.0`、`claude-fable-5`、`claude-fable-5-1`）を持ち、`list` / `get pool` / `candidates` から外し、`set --pool ... --check` は exit 2 で何も書かない。除外は既存の関門（`usable_pool`、`candidates` のフィルタ、`check_pool_entries`）に集約し、保存値は書き換えない。422 を受けた自動フォールバックはしない。
- 理由: 候補や一覧から外すことをユーザが選び、自動フォールバックは却下した。判定表は、文書に非対応と書かれた4件に限る。保存値を書き換えると、`models.conf` の読み書きの契約と `show` の表示を壊す。
- 影響: pi の commandcode の一覧だけに適用し、Cursor と Claude Code の slug の一覧には適用しない。`show` は保存値をそのまま出す。`--check` 無しの `set` と終了コードの契約は変えない。

## ADR-034 ZDR の有効判定は models.conf の `pistack.zdr` だけを使い、未設定は有効にする

- id: ADR-034
- status: accepted
- source: zdrのon-offをmodels.confで管理 D-001 zdrのon-offをmodels.confで管理 D-002 zdrのon-offをmodels.confで管理 D-003 commandcode-の-zdr-対応 D-003
- 背景: 判定が pistack の設定の外にあり、`models.conf` で読み書きも表示もできなかった。
- 決定: 値は `on` / `off` とし、`off` のときだけ無効にする。環境変数と pi の `settings.json` は、フォールバックにも使わない。`unset` は `zdr` を消さず、既定に戻すのは `set --zdr ""` とする。pi 自身の判定は変えない。
- 理由: ユーザが、`models.conf` の値だけを使い未設定は有効、と確定した。`on` / `off` は既存の語の値と揃い、`show` で読める。`unset` は選択中のホストの一覧を消すコマンドで、`language` と `max_effort` も消さない。
- 影響: 未設定でも非対応のモデルが外れる。pi 側の設定とは自動で揃わないので、利用者が同じ向きに合わせる。

### 経緯

最初は、provider と判定がずれて除外が空振りしないように、provider の `resolveZdr` と同じ結果（`CMD_ZDR` / `COMMANDCODE_ZDR` を優先し、無ければ `settings.json` の `commandcode.enableZDR` がリテラル `true` のときだけ有効）にした。直後に、ZDR を `models.conf` で管理する方針に変えた。

## ADR-035 不正な `pistack.zdr` では、ZDR の除外を有効のままにする

- id: ADR-035
- status: accepted
- source: zdrのon-offをmodels.confで管理 D-005
- 背景: 値の無いキーや、不正な値と `off` の重複で、`validate` / `get zdr` と除外の結果が食い違った。
- 決定: すべての保存値が `on` / `off` で、最後が `off` のときだけ無効にする。値の無いキーも不正として扱う。
- 理由: 設定の書き間違いで、ZDR 非対応のモデルが選ばれないようにする。
- 影響: 不正な値では、`validate` と `get zdr` は exit 2、`show` は `(invalid)` を出し、除外と `--check` の拒否は有効のままになる。

## ADR-036 `candidates` も、読み込む前にクラウドの models.conf を pull する

- id: ADR-036
- status: accepted
- source: zdrのon-offをmodels.confで管理 D-006
- 背景: `candidates` の結果が `zdr` に依存するようになったのに、同期前の値を読んでいた。
- 決定: `show` / `list` / `get` / `set` / `unset` と同じく、pull の対象にする。
- 理由: クラウドの起動時の同期はバックグラウンドで動き、完了前に読まれうる。同期前だと `list` と `candidates` の結果が食い違う。
- 影響: 通知は stderr だけで、stdout は変わらない。

## ADR-037 設定項目と値の番号メニューは `ichy-models.sh menu` に置き、保存した一覧で番号を解決する

- id: ADR-037
- status: accepted
- source: ichy-setupの番号選択 D-004 ichy-setupの番号選択 D-005
- 背景: 番号付きメニューを決定的に出す処理の置き場所が要った。当初の `menu values` は設定の読取エラーや不正値を検査せず、既定値の一覧を exit 0 で返していた。
- 決定: 別のスクリプトは作らず、`menu`（`build` / `resolve` / `values` / `resolve-value`）として実装する。一覧は保存ファイルに書き、番号は保存ファイルに対して解決する。`menu values` は `get` と同じ検証をし、読取エラー、構文エラー、不正値は exit 2 にする。
- 理由: `request-menu.sh` の build / resolve の方式と整合する。検証が `get` とずれると、エージェントが未設定と誤認して既定値を案内する。
- 影響: 表示のあとに設定が変わっても、番号の意味は変わらない。呼び出しごとに、保存先の書き込みの失敗を扱う。

## ADR-038 モデル一覧の2段選択も `ichy-models.sh menu` が採番し、保存した一覧に対して解決する

- id: ADR-038
- status: accepted
- source: ichy-setup-のモデル一覧の2段選択をスクリプトで解決する D-001
- 背景: 設定項目と値の番号選択はスクリプト化済みだったが、モデル一覧の2段選択は、エージェントが `candidates` の出力に番号と `*` を付け、答えも自分で解釈していた。
- 決定: `menu models`（第1段、モデル名）、`menu entries --name`（第2段、実候補）、`menu resolve-list`（複数番号の解決）を足す。候補とモデル名の規則は `candidates` の実装を内部で呼んで使う。既存の `resolve-value` を複数対応にする案と、`candidates` の出力に番号を付ける案は採らない。
- 理由: 候補が数十件あると、番号のずれ、`*` の付け忘れ、解釈の誤りが起こりうる。`resolve-value` の拡張は1件だけを受け付ける契約を変え、`candidates` への採番はその出力を読む側を壊す。
- 影響: `candidates`、`set`、既存の `menu` サブコマンドの出力は変わらない。表示のあとに設定や CLI の出力が変わっても、番号の意味は変わらない。一覧の書き込みと、第2段を複数回行った結果の連結は、従来どおりエージェントが `set` に渡す。

## ADR-039 `menu models` / `menu entries` の保存の失敗は exit 2 とし、exit 3 は候補を出せないときだけに使う

- id: ADR-039
- status: accepted
- source: ichy-setup-のモデル一覧の2段選択をスクリプトで解決する D-003
- 背景: 既存の `menu` は保存の失敗を exit 3 にしている。2段選択では、exit 3 が自由記述へ切り替える合図になる。
- 決定: 一覧 CLI の不在、失敗、候補0件は exit 3、設定の誤りと保存の失敗は exit 2 にする。どちらも stdout に何も出さない。
- 理由: 候補を出せない場合と保存の失敗では続きの手順が違い、区別が要るため。
- 影響: 保存の失敗の終了コードは、既存の `menu` サブコマンドと新しい2つで異なる。SKILL.md の日英に、それぞれの続きを書いた。

