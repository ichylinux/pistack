---
genre: "サブエージェント起動時のエフォート"
slug: "effort"
---

# サブエージェント起動時のエフォート

## ADR-001 保存されたエフォートはサブエージェント起動の既定であり、固定ではない

- id: ADR-001
- status: superseded
- superseded-by: ADR-020
- source: 子のエフォートを難易度で選ぶ D-001
- 背景: セットアップで保存したエフォートが、そのままサブエージェントの起動に使われていた。保存値が高くても、その起動の中身が軽ければ下げたい。
- 決定: 親がそのサブエージェントの難易度を見て、エフォートだけをその起動に使う。モデルの族と provider は変えない（ロールにプールがあり、その列の中から選ぶ場合を除く。ADR-006）。`models.conf` も書き換えない。判断手順は `skills/ichy-mode/SKILL.md`、渡し方は `shared/hosts.md` に置く。
- 理由: 依頼は、レベル名ではなく、固定しないこと。保存値は普通の難易度のときの既定に留める。
- 影響: `shared/hosts.md` のモデル節に、保存値は既定であり固定ではない、の1文を足す。

## ADR-002 判断は親、slug の置換はスクリプトに分ける

- id: ADR-002
- status: accepted
- source: 子のエフォートを難易度で選ぶ D-002
- 背景: 難易度の判断は文脈依存で、自動テストできない。
- 決定: 難易度は親が選ぶ。`skills/ichy-mode/scripts/effort-slug.sh` は難易度を判断せず、slug のエフォート接尾辞だけを決定論的に替える。
- 理由: 判断をスクリプトに押し込むと、テストできない規則が増える。スクリプトは与えられた語を検証して置換するだけにする。
- 影響: `test/ichy-mode/test-effort-slug.sh` は実モデルを呼ばない。bash 3.2 でも検証できる。

## ADR-003 level は8語との完全一致だけを通す

- id: ADR-003
- status: accepted
- source: 子のエフォートを難易度で選ぶ D-003
- 背景: 最初の実装は `LEVELS` を空白区切りの1文字列にし、`case` で部分文字列を見ていた。`--effort "low medium"` が exit 0 で `model-low medium` を返した。
- 決定: 引数全体が8語（`off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`）のどれか1語と一致したときだけ成功。連結は exit 2 で stdout 空。
- 理由: 部分文字列判定は、集合の語を連結した値を1つの段として受け入れる。
- 影響: 不正値テストは、集合に含まれない語だけでなく、集合の語を連結した値も回す。

## ADR-004 置換できないときは何もしない

- id: ADR-004
- status: accepted
- source: 子のエフォートを難易度で選ぶ D-004
- 背景: 接尾辞の無いモデル名、`inherit`、未知の語が渡されうる。
- 決定: 同じエフォートなら元の slug を返す。接尾辞が無ければ族を推測して slug を作らず、そのまま起動する。level が8語の外、引数不正なら exit 2 で stdout に何も出さない。`off` / `none` は保存されていない限り親が選ばない。末尾の `fast` はエフォートではなく、その直前のトークンだけを替える。`--show --slug` は現在のエフォートトークンだけを出す（無ければ exit 2）。
- 理由: 推測で slug を作ると、存在しないモデル名になる。失敗は stdout 空で示し、呼び出し側は解決値のまま起動する。
- 影響: 呼び出し側は exit 2 でも解決した値のまま起動する。

## ADR-005 親が選ぶエフォートの上限は high

- id: ADR-005
- status: superseded
- superseded-by: ADR-026
- source: ichy-mode エフォート上限の依頼
- 背景: ADR-001 で親がサブエージェントのエフォートを起動ごとに選ぶようにした。重いサブエージェントを上げる上限が無いと、保存値や親の判断で xhigh や max が選ばれうる。
- 決定: 親が選ぶ段の上限は high とする。xhigh と max は選ばない。保存値が xhigh または max でも、その起動では high を選ぶ。判断手順は skills/ichy-mode/SKILL.md、渡し方は shared/hosts.md に書く。
- 理由: ユーザが、エフォート選択の上限を high までにし、xhigh 以上は選ばないよう明示した。親の難易度判断は自動テストできない（ADR-002）ので、上げる側の上限を規則で固定する。
- 影響: effort-slug.sh は保存値の検証のため8語を受け付けたままにする。上限は親の選択規則であり、スクリプトでは切り詰めない。

## ADR-006 サブエージェントの起動ごとに、ロールのプールから難易度でモデルを選ぶ（3ホスト共通）

- id: ADR-006
- status: superseded
- superseded-by: ADR-008
- source: 難易度でプールからモデルを選ぶ D-001
- 背景: プールは arena の候補と judge のためだけにあり、Claude Code にはプールが無かった。PdM は起動ごとにエフォートだけを替え、モデルの族と provider は変えないという決定（ADR-001）があった。
- 決定: pi / Cursor / Claude Code のすべてで、PdM はサブエージェントを起動するたびにそのロールのプールから難易度で1件を選ぶ。そのうえでエフォートも従来どおり難易度で替える（上限 high）。プールの外のモデルは選ばない。判断が付かないとき・列を読めないときは先頭を使う。プールが無いロールは単一値を使う。
- 理由: 難しい起動に強いモデルを当てて、fix なしで通る率を上げるため。対象ホストとエフォート併用はユーザが確定で回答した。
- 影響: ADR-001 の「モデルの族と provider は変えない」は、プールの中から選ぶ場合に限って変わる。難易度の判断は親が行い、スクリプトは列を決定論的に出すだけ。実機のサブエージェント起動での選択は未確認。

## ADR-007 課金種別は推定してスクリプトが返し、サブスク優先の判断材料にする

- id: ADR-007
- status: accepted
- source: モデルプール選択のサブスク優先 D-001
- 背景: models.conf は課金種別を持たず、プールの入力順と難易度だけで選ぶため、サブスクと Pay as You Go が混在すると payg を不要に使っていた。
- 決定: provider 名から subscription / payg を返す skills/ichy-mode/scripts/model-billing.sh を置く。既知サブスク provider 表（pi の subscriptions 一覧＋ claude-code / cursor。commandcode は入れない）に載るものは subscription、表に無い provider は auth.json の type が oauth なら subscription、それ以外・エントリ無し・auth.json が無いときは payg とする。
- 理由: cursor や commandcode は api_key でもサブスクのプランがあり、type だけでは誤判定するため表で補正する。決定論的な部分はスクリプト、判断は親という分担を保つ。
- 影響: models.conf に課金種別フィールドは足さない。auth.json は type だけを読み、鍵は出さない。判定できないときは課金種別を使わず従来どおり選ぶ。

## ADR-008 プールの選択はサブスク優先とし、強さの比較は親の判断に残す（3ホスト共通）

- id: ADR-008
- status: accepted
- source: モデルプール選択のサブスク優先 D-002
- 背景: サブスクと payg が混在するプールで、入力順と難易度だけで選ぶと payg を不要に使う。常にサブスクに閉じると、重いセッションで強いモデルを使えない。
- 決定: PdM はプールから選ぶとき、同程度の強さならサブスクの要素を先に選ぶ。強さの順序表やスクリプトでの比較は作らず、比較は親の判断に残す。サブスク内に難易度に合う要素が無いとき、または重い認定のときは payg も候補にしてよい。判断が付かないとき、または課金種別を判定できないときは従来どおり先頭（保存値）を使う。3ホスト共通の規則とし、Cursor / Claude Code の slug プールは全要素が同じ課金種別なので実質は従来動作になる。
- 理由: 強さの表は自動テストできず、難易度判断を親に残す分担に反するため。サブスク優先を「同程度の強さなら」に留めれば、重いセッションで強い payg を選べる。
- 影響: shared/hosts.md と skills/ichy-mode/SKILL.md に規則を書き、課金種別は ADR-007 のスクリプトで決める。ADR-006 の「難易度で1件を選ぶ」はこの規則に置き換わる。

## ADR-009 arena の候補と利用上限の代替列にもサブスク優先を適用する

- id: ADR-009
- status: superseded
- superseded-by: ADR-025
- source: モデルプール選択のサブスク優先 D-003
- 背景: プールから選ぶ箇所はサブエージェントの起動だけではない。arena は implementer プールの先頭3件を候補にし、利用上限の代替列は価格差で同程度の候補を選ぶ。judge は親と別 provider という制約が優先する。
- 決定: arena.sh に --pick を足し、PdM が先頭3件の payg を同程度の強さのサブスクの要素に入れ替えて渡す。--pick の要素は列の中にあり、重複せず、件数は min(3, 列の件数) でなければならない。quota-fallback.sh select は、最初の inherit より前で従来の採用条件（価格差など）を満たすサブスクの候補を列順で先に採る。失敗モデルと同じ provider の候補は先取りから外す。judge の選び方は変えない。
- 理由: arena をスクリプトで並べ替えると強さを見ずに弱いサブスクが強い payg を押し出し、強さの比較を親に残す分担に反する。代替列を PdM が --exclude で操作すると state と attempt の数え方が崩れるため、価格差で「同程度」を判定している内側で先取りする。
- 影響: arena.sh と quota-fallback.sh が課金種別を読む。inherit より後ろは先取りしない。同じ provider の候補を先取りすると同じ上限で再び失敗するため除く。

## ADR-010 強さは3水準の相対ラベルを PdM が起動ごとに付け、順序表を持たない

- id: ADR-010
- status: accepted
- source: pdm基準のモデル強度幅 D-001
- 背景: ロールごとの上下限で候補を絞るには強さの比較が要る。ADR-008 は順序表を持たず強さの比較を親の判断に残すと決めていた。
- 決定: ラベルは weaker / same / stronger の3水準（基準点は same）。PdM がプールの各要素にラベルを付けて渡し、strength-range.sh はラベルと幅の比較だけを行う。モデル名からの推定はしない。
- 理由: ADR-008 の「比較は親の判断」を保つため（ユーザ確定）。
- 影響: ラベルの妥当性は自動テストできない残余になる。ラベルの無い要素は範囲内として残し、--strength を一切渡さなければ従来動作になる。

## ADR-011 強さの幅は [pi] のロール別 min/max 2フィールドに保存する

- id: ADR-011
- status: superseded
- superseded-by: ADR-020
- source: pdm基準のモデル強度幅 D-002
- 背景: 上下限をどこで設定・上書きできるようにするかで実装範囲が変わる。
- 決定: <role>_strength_min / <role>_strength_max を既定セクション [pi] に置くホスト共通フィールドとし、ichy-models.sh set --strength-min / --strength-max で設定する。ichy-setup の対話手順は変えない。pdm には設定できない。未設定時は既定値を返すので get の「未設定は exit 1」の契約は幅フィールドだけ例外にする。
- 理由: fallback と同じホスト共通フィールドの既存パターンに合わせる。<role>_strength=weaker..same の1フィールド案は、片側だけの設定・解除がしにくいので却下した。
- 影響: set / get / unset / validate / show と新コマンド range が増えた。set --inherit と --strength-* の併用は exit 2 にする。

## ADR-012 強さの幅は arena では補助スクリプトの出力を --pick に渡す

- id: ADR-012
- status: superseded
- superseded-by: ADR-021
- source: pdm基準のモデル強度幅 D-003
- 背景: 上下限はサブエージェントの起動・arena 候補・利用上限の代替列のすべてに適用する（ユーザ確定）。
- 決定: arena.sh に幅を内蔵せず、strength-range.sh filter --count N の出力を arena.sh candidates --pick に渡す。範囲内を列順で先に、足りない分を基準点に近い順で足す。
- 理由: arena.sh に幅を内蔵すると、ラベルを arena.sh に渡す新しい契約が増えるため。
- 影響: arena.sh は変更なし。PdM の手順（SKILL.md）に組み立て方を書く。

## ADR-013 範囲内で採れる候補が無ければ基準点に最も近い範囲外の候補で起動を続ける

- id: ADR-013
- status: accepted
- source: pdm基準のモデル強度幅 D-004
- 背景: 初回実装では、利用上限の代替列で「範囲内」を除外だけで判定していた。一覧に無い・同じ variant・価格差が大きいなどで後段が飛ばす候補も範囲内に数え、範囲外を全部落として停止（exit 4）していた。
- 決定: 代替列の選出を段に分ける。範囲内の候補を通常の規則で試し、採れなければ範囲外を基準点に近い順（同距離は列順）に同じ規則で1件ずつ試し、暗黙の inherit は最後に試す。すべて尽きたときだけ停止する。
- 理由: ユーザ確定の「範囲内に候補が無いときは基準点に最も近い候補へフォールバックする（範囲外でも選んで起動を続ける）」を代替列でも満たすため。
- 影響: quota-fallback.sh select --strength E=L が増えた。--strength なし、または基準が取れず apply=no のときは従来と同じ結果。

## ADR-014 基準モデルは実行中のセッションモデル、設定の pdm 値、適用しないの順で取る

- id: ADR-014
- status: superseded
- superseded-by: ADR-015
- source: pdm基準のモデル強度幅 D-006
- 背景: 実行中の PdM モデルを取れるかはホストで違う。
- 決定: pi は PI_MODEL（PI_PROVIDER があれば provider/model）、Claude Code は ANTHROPIC_MODEL、取れなければホスト別の pdm 設定値。それも未設定か inherit なら apply=no で幅を適用しない。Cursor は実行中モデルの env が無いので設定値（pdm_cursor_model）を使う。
- 理由: ユーザ確定（実モデルが取れればそれ、取れなければ設定値、inherit なら適用しない）。Cursor はこの規則の「取れなければ設定値」に当たる。
- 影響: ichy-models.sh range <role> が baseline= / source=session|config|none / apply= を出す。Claude Code で ANTHROPIC_MODEL が実際に入るかは実機未確認（入らなければ設定値へ落ちる）。

## ADR-015 PdM 基準は ichy-mode の実行ごとに開始時のモデルとエフォートを capture して固定する

- id: ADR-015
- status: accepted
- source: pdm基準の開始時スナップショット D-001
- 背景: 強さの幅の基準が、実行中のモデル（/model で変わる）や models.conf の pdm 値へのフォールバックで揺れていた。同じセッションを再開したときの扱いも決まっていなかった。
- 決定: スナップショットは slug 単位で保存しない。ichy-mode の実行ごとに、開始時（origin 取得の直後）の PdM のモデルとエフォートを pdm-baseline.sh capture で取り、その実行の間は /model の変更に追従しない。再開は新しい実行として取り直す。
- 理由: ユーザが確定で選んだ（基準は開始時のモデルとエフォートで確定し、実行中に変わっても動かさない）。slug 単位で保存し使い回す案と、再開時に更新する案は選ばなかった。
- 影響: ichy-models.sh range は source=snapshot だけを使う。models.conf には保存しない。サブエージェント（ICHY_MODE_SUBAGENT=1）の capture は拒否する。

## ADR-016 PdM のエフォートは基準点として記録・表示するだけで、幅の判定に使わない

- id: ADR-016
- status: superseded
- superseded-by: ADR-020
- source: pdm基準の開始時スナップショット D-002
- 背景: 基準にエフォートを含めるとき、サブエージェントのエフォート選択や上下限の判定にどう効かせるかが未定だった。
- 決定: baseline_effort= として記録・表示するだけにする。上下限の判定はモデルの3水準のまま、サブエージェントの effort は従来どおり起動ごとの難易度判断（上限 high）。
- 理由: ユーザの確定回答。サブエージェントのエフォートも PdM 基準で縛る案は設定が増えるため選ばれなかった。
- 影響: strength-range.sh の判定は変わらない。range の出力と skills/ichy-setup/SKILL.md の出力行に baseline_effort= が増えた。

## ADR-017 基準の取得に models.conf の pdm 値や実行中の env を使わず、スナップショットが無ければ apply=no

- id: ADR-017
- status: accepted
- source: pdm基準の開始時スナップショット D-003
- 背景: 旧実装は実行中モデル（source=session）→ models.conf の pdm（source=config）→ inherit なら apply=no の順で基準を決めていた。
- 決定: pdm 値も実行中の env も参照しない。スナップショットが無い、または baseline=none なら apply=no。
- 理由: ユーザ合意でフォールバックは不要とされた。基準が揺れる原因を除くため。
- 影響: models.conf の pdm フィールドは削除され、pdm ロールも ichy-setup から外れた（setup の ADR-017）。スナップショットが無いときは env も参照せず、show / range / lookup は baseline=none / source=none / apply=no を返す。

## ADR-018 セッション ID の無いホストでは snapshot のパスを呼び出しごとに ICHY_MODE_PDM_BASELINE_FILE で前置する

- id: ADR-018
- status: accepted
- source: pdm基準の開始時スナップショット D-004
- 背景: 当初の鍵は $TMPDIR のリポジトリ（＋セッション ID）単位で、セッション ID の無いホストでは同じリポジトリの並行実行が上書きし合った。mktemp と export で直すと、Bash 呼び出しごとにシェルが別プロセスになるホストでは export が後続の range / filter に届かず、幅が一度も適用されない回帰になった。
- 決定: capture はセッション ID が無いとき mktemp の別ファイルに書き、PdM は range / strength-range.sh filter / quota-fallback.sh select / arena の各呼び出しに ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" を前置する。shared/hosts.md と skills/ichy-mode/SKILL.md に同じ内容で一本化した。
- 理由: 前置はシェル状態の持ち越しに依存しないので、ホスト実機の挙動に関係なく別プロセスで apply=yes になる。並行実行もファイルが別なので混ざらない。
- 影響: PdM の手順が増える（呼び出しごとの前置）。テストは ICHY_MODE_PDM_BASELINE_FILE を外した別プロセス経路と A/B の並行 capture を assert する。

## ADR-019 Cursor の capture は title hook の状態ファイルの model を基準にする

- id: ADR-019
- status: accepted
- source: pdm基準の取得とpdm設定の整理 D-003
- 背景: Cursor では --slug 無しに基準を取れなかった。
- 決定: --slug を優先し、無ければ ${TMPDIR:-/tmp}/pistack-hook-title-cursor-<CURSOR_SESSION_ID の / と : を _ に> の JSON の model を使う。無い・空・inherit なら baseline=none apply=no。エフォートは slug 接尾辞から。
- 理由: hook が既に現在モデルを状態ファイルに残しており、hook 側を変えずに Cursor でも基準を取れる。
- 影響: ファイル名の作り方と JSON から model を抜く sed が hook の実装に依存する。実 hook に状態ファイルを書かせて capture で読む integration テスト（overlay の model を拾わない確認込み、node が無ければ skip）で固定した。

## ADR-020 強さの幅はロールごとに固定し、サブエージェントのエフォートの既定は PdM の開始時エフォートにする

- id: ADR-020
- status: accepted
- source: ichy-setup-をモデル一覧だけにする D-001 ichy-setup-をモデル一覧だけにする D-002
- 背景: ロールごとの設定を全廃したので、保存した強さの幅と、保存したエフォートを既定にする規則が成り立たなくなった。
- 決定: 強さの幅は、reviewer と techlead を `same`〜`stronger`、implementer と staff を `weaker`〜`same` に固定し、保存しない。サブエージェントのエフォートは、これまでどおり起動ごとに親が難易度で選ぶ。`dispatch.sh` の解決順は、明示の env、PdM の開始時エフォート（上限 high。`off` なら段を渡さない）、開始時が未記録のときだけ親の現在値とする。
- 理由: PdM は開始時のスナップショットを基準に選ぶので、ロールごとの保存値は重複していた。既定を開始時エフォートにすることは利用者が決めた。
- 影響: 開始時エフォートは記録と表示だけでなく、サブエージェントの既定にも使う。強さの幅の判定には使わない。開始時が `off` なら、現在が `xhigh` でも段は渡らない。

## ADR-021 arena の候補は implementer の幅の内側だけにし、足りなければ起動しない

- id: ADR-021
- status: superseded
- superseded-by: ADR-025
- source: ichy-setup-をモデル一覧だけにする D-004
- 背景: ロールごとのプールが無くなり、一覧から候補と judge を選ぶ必要があった。ADR-012 は、足りない分を幅の外から足すとしていた。
- 決定: 候補は、一覧を implementer の幅で絞った先頭3件にする。`--pick` は2件以上 `min(3, 件数)` 件以下とし、範囲内が2件未満なら exit 1 で不発にする。judge は、reviewer の幅で絞った中から親と別の provider を選ぶ。
- 理由: 件数を埋めるために幅の外のモデルを起動すると、強さの幅という選択基準を破る（レビューで指摘された）。
- 影響: ADR-009 の `--pick` の件数の条件もこの範囲に変わる。`--pick` を省けるのは、基準が無い（`apply=no`）ときと、先頭3件と完全に一致するときだけである。

## ADR-022 回帰の再 fix に限り implementer の強さの幅を使わず、PdM より強いモデルも選べる

- id: ADR-022
- status: superseded
- superseded-by: ADR-023
- source: fix-由来の回帰をより強いモデルの-fix-で1回だけ直し直す D-002
- 背景: implementer の幅の上限は PdM と同等である。
- 決定: 再 fix に限り幅を使わず、直前の fix より強い要素を一覧から選ぶ。PdM より強くてもよい。一覧の外のモデルと inherit は選ばない。
- 理由: 上限を PdM と同等のままにすると、直前の fix が PdM と同等のモデルだったときに再挑戦できない。
- 影響: 幅の既定値と、通常の fix のモデル選択は変わらない。強さと見込みの判断は PdM（モデル）が行うので、自動テストでは判定できない。

## ADR-023 回帰の再 fix のモデルは通常 implementer の幅で選び、強いと判断するときだけ幅を外す

- id: ADR-023
- status: accepted
- source: 回帰の再-fix-で強いモデルの使用を任意にする D-002
- 背景: ADR-022 は回帰の再 fix に限り常に implementer の幅を外し、直前の fix より強い要素を選ぶとしていた。強いモデルの使用が任意になり、選び方を決め直す必要があった。
- 決定: 再 fix のモデルは通常どおり implementer の幅で選ぶ。直前の fix より強いモデルの方が直せると判断するときだけ、implementer の幅（上限 same）を使わず一覧から強い要素を選ぶ（PdM より強くてもよい。一覧の外と inherit は選ばない）。直前の fix のモデルが不明なら通常の幅で選ぶ。利用上限の再起動の候補も同じ区別に合わせる。
- 理由: 強いモデルの使用を廃止すると「使ってもよい」という依頼に反する。常に強いモデルを探す案は、同じモデルで直せる回帰まで幅を外すことになる。
- 影響: 強さの幅の例外は、強いモデルを使うと判断した再 fix だけになる。fix-record.sh が記録するモデルも、そのとき選んだ要素になる。

## ADR-024 `spec` / `execute` / `review` のモデルとエフォートは、初回レビューで must-fix が空になることを目指して選ぶ

- id: ADR-024
- status: accepted
- source: pdmの発言とモデル選択を初回通過前提にする D-002
- 背景: PdM が `spec` / `execute` / `review` のモデルとエフォートを、初回通過を目指さずに選んでいた。ユーザは、fix なしでいけるモデル選択を求めた。
- 決定: `spec` / `execute` / `review` を起動するとき、PdM は強さの幅の中で、初回レビューの must-fix が空になることを目指してモデルとエフォートを選ぶ。判断は親が行い、順序表は作らない。`spec` / 初回の `execute` / 初回の `review` を軽いとみなして下げてよい、とは書かない。既存の重い例（新規の仕様と実装、広い差分のレビュー）は残す。
- 理由: 依頼が求めたのは、初回通過を目指すモデル選択である。／ 順序表で初回通過用のモデルを固定すると、ADR-008 / ADR-010 に反する。難易度判断は親が行う。／ 軽い例で対象ステップを下げてよい、と書くことは仕様が禁じている。
- 影響: `skills/ichy-mode/SKILL.md` の「モデルとホスト」と手順の3、および `shared/hosts.md` の選び方とエフォートに、同じ目指しが入る。文書契約テストが、その文の欠落で失敗する。実際に選ばれたモデルと、初回レビューの must-fix が空になったかは、親の判断であり自動テストの対象外である。

## ADR-025 一覧の並び順を、優先順位にも探索順にも使わない

- id: ADR-025
- status: accepted
- source: models.conf-の一覧をアルファベット順にする D-002
- 背景: 並び順は、arena の候補（先頭3件）と judge、利用上限・接続中断の代替の探索順に使われていた。
- 決定: arena の候補と judge は PdM が難易度で選んで明示する。`arena.sh` の `candidates` / `prepare` は `--pick` を必須にし、省略は exit 1 にする。代替は課金種別と価格の規則で決める。強さの幅の段は残す。
- 理由: アルファベット順で保存した一覧を探索順に使うと、名前の順がモデルの選択を左右する。省略時に価格などで自動選択する案は、候補を PdM が明示的に選ぶという決定に反するので採らなかった。強さの段の優先は並び順に依存しないので残した。
- 影響: `--pick` を省く既存の呼び出しは失敗する。effort の ADR-009 と ADR-021（先頭3件、列順の先取り、`--pick` の省略）が実装と合わなくなる。

## ADR-026 エフォート上限は models.conf の max_effort で設定し、既定は high

- id: ADR-026
- status: accepted
- source: models.conf-のエフォート上限設定 D-001
- 背景: サブエージェント起動時のエフォート上限が high にハードコードされ、利用者がコストや速度に合わせて上限を下げることも xhigh まで許すこともできなかった。
- 決定: models.conf の [pistack] に max_effort（git config キー pistack.max_effort）を1キー追加する。値は off / none / minimal / low / medium / high / xhigh / max の8段で、未設定時の実効値は high。language と同じく全ホスト共通の1キーとする。
- 理由: language と同じ形にすることでホスト判定を要さず既存の読み書きの契約に揃えられ、未設定環境は従来どおり high で後方互換になる（ユーザ確定回答）。
- 影響: ichy-models.sh に get max_effort / set --max-effort / show / validate を追加。unset では消さず set --max-effort で削除する。dispatch.sh / arena.sh と文書・テストが上限を参照する。旧来の上限 high 固定は superseded。

## ADR-027 エフォート上限はサブエージェント起動と継承値にだけ適用し、PdM 自身のエフォートには適用しない

- id: ADR-027
- status: accepted
- source: models.conf-のエフォート上限設定 D-002
- 背景: 上限を PdM 自身の開始時エフォートやその記録値にも掛けるかで、変更範囲が変わる。
- 決定: PdM がサブエージェントに渡すエフォート、継承した開始時エフォート、arena の候補と各起動だけに上限を適用する。PdM 自身のエフォートと pdm-baseline.sh / range の baseline_effort= の記録・表示は切り詰めない。切り詰めは渡す側で行い、下げるだけで上限まで引き上げない。
- 理由: 現状の high 上限が効いている箇所と同じ範囲に揃え、記録値を生のまま残せば後から上限を変えても開始時エフォートの事実は失われない（ユーザ確定回答）。
- 影響: 上限が off / none のときは段を渡さず、arena では no_current と同じく -u PI_REASONING_LEVEL を付ける。effort-slug.sh は変更しない。

## ADR-028 不正な max_effort は get が exit 2 で表面化し、起動スクリプトは high で継続する

- id: ADR-028
- status: accepted
- source: models.conf-のエフォート上限設定 D-003
- 背景: 設定ファイルに不正値や構文エラーがあるとき、エラーにするか既定値に落とすかを揃える必要があった。
- 決定: get max_effort は保存値が8段以外なら stderr に ichy-models: invalid max_effort: <値> in <パス> を出して exit 2。validate も同じ不正値を exit 2 で報告する。dispatch.sh / arena.sh は get max_effort が非0・空・8段以外なら high で継続し、起動を止めない。show は保存値を (invalid) 付きで表示して exit 0 を維持する。
- 理由: 設定ミスは CLI で気付けるようにしつつ、サブエージェント起動を止めずに現行と同じ振る舞いへフォールバックさせる分担にした（ユーザ確定回答）。
- 影響: ichy-models.sh のエラー形式は language と同じ構造。スクリプト側は 2>/dev/null || true で high に落とす。

## ADR-029 上限の切り詰めは由来を問わず最終値に1回適用し、off と none は段を渡さない

- id: ADR-029
- status: accepted
- source: models.conf-のエフォート上限設定 D-005
- 背景: 初回実装は上限が high（未設定を含む）のとき明示 env と親の PI_REASONING_LEVEL フォールバックに切り詰めを掛けておらず、同じ明示 env の扱いが設定値によって変わっていた。
- 決定: dispatch.sh は明示 env・開始時エフォート・親の PI_REASONING_LEVEL のどの由来でも最終の段に上限の切り詰めを適用し、結果が off / none なら --thinking を渡さない。arena.sh の cap_effort も解決した上限で切り詰め、上限が off / none のときは -u PI_REASONING_LEVEL を付ける。
- 理由: 由来別の条件分岐を残すと上限を超える max が素通りし、段を渡さない契約にも反する。由来を問わず1回適用すれば漏れない。
- 影響: 未設定環境でも明示 env の max は high に切られ、off / none は渡されない。実実行の argv を検査する統合テストと親フォールバックのテストを追加した。

