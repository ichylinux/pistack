# ADR 索引

ジャンルと ADR の一覧。状態と所在はこのディレクトリのファイルから作る。手で編集しない。

| ジャンル | ADR | 見出し | 状態 | 所在 |
| --- | --- | --- | --- | --- |
| ADR 正典の運用 | [ADR-001](adr.md#adr-001-正典はジャンルごとの1ファイルに複数の-adr-を集約する) | 正典はジャンルごとの1ファイルに複数の ADR を集約する | accepted | adr.md |
| ADR 正典の運用 | [ADR-002](adr.md#adr-002-ジャンルが濃くなったときの分割は、閾値を設けず実行時の判断にする) | ジャンルが濃くなったときの分割は、閾値を設けず実行時の判断にする | accepted | adr.md |
| ADR 正典の運用 | [ADR-003](adr.md#adr-003-ジャンル名は既存を最優先で再利用し、新規は最後の手段にする) | ジャンル名は既存を最優先で再利用し、新規は最後の手段にする | accepted | adr.md |
| ADR 正典の運用 | [ADR-004](adr.md#adr-004-索引-readmemd-を作り、ジャンル×adr-の一覧・状態・所在を自動更新する) | 索引 README.md を作り、ジャンル×ADR の一覧・状態・所在を自動更新する | accepted | adr.md |
| ADR 正典の運用 | [ADR-005](adr.md#adr-005-後の-retro-が決定を覆したら、該当-adr-をインプレースで書き換える) | 後の RETRO が決定を覆したら、該当 ADR をインプレースで書き換える | accepted | adr.md |
| ADR 正典の運用 | [ADR-006](adr.md#adr-006-ichy-mode-に新しい役割は足さず、乖離に気づいたら-cleanup-のあと-ichy-adr-を実行する) | ichy-mode に新しい役割は足さず、乖離に気づいたら cleanup のあと ichy-adr を実行する | accepted | adr.md |
| ADR 正典の運用 | [ADR-007](adr.md#adr-007-正典の書き込みは-fail-closed。書く前に検査し、失敗したら何も確定しない) | 正典の書き込みは fail-closed。書く前に検査し、失敗したら何も確定しない | accepted | adr.md |
| ADR 正典の運用 | [ADR-008](adr.md#adr-008-adr-列のフラグメントは-github-slugger-互換の規則で作る) | ADR 列のフラグメントは GitHub slugger 互換の規則で作る | accepted | adr.md |
| ADR 正典の運用 | [ADR-009](adr.md#adr-009-リンク宛先はパス部分だけ最小限にパーセントエンコードし、フラグメントはエンコードしない) | リンク宛先はパス部分だけ最小限にパーセントエンコードし、フラグメントはエンコードしない | accepted | adr.md |
| ADR 正典の運用 | [ADR-010](adr.md#adr-010-見出し走査の正規化を-adr-判定と-slug-消費で揃える) | 見出し走査の正規化を ADR 判定と slug 消費で揃える | accepted | adr.md |
| ADR 正典の運用 | [ADR-011](adr.md#adr-011-評価の終わった-retro-は-ichy-adr-が消す) | 評価の終わった RETRO は ichy-adr が消す | accepted | adr.md |
| ADR 正典の運用 | [ADR-012](adr.md#adr-012-明確な決定だけを正典に書き、評価の終わった-retro-は消す) | 明確な決定だけを正典に書き、評価の終わった RETRO は消す | accepted | adr.md |
| ADR 正典の運用 | [ADR-013](adr.md#adr-013-削除は-apply-の成功ごとではなく、評価の終わったあとの-delete-retrosh-で行う) | 削除は apply の成功ごとではなく、評価の終わったあとの delete-retro.sh で行う | accepted | adr.md |
| ADR 正典の運用 | [ADR-014](adr.md#adr-014-入力に入っていないファイルと、列挙に失敗したときは消さない) | 入力に入っていないファイルと、列挙に失敗したときは消さない | accepted | adr.md |
| ADR 正典の運用 | [ADR-015](adr.md#adr-015-今回の-apply-失敗が列挙に残るときは、引数なしの削除を使わない) | 今回の apply 失敗が列挙に残るときは、引数なしの削除を使わない | accepted | adr.md |
| ADR 正典の運用 | [ADR-016](adr.md#adr-016-retro-の削除は作業ツリーの-rm-であり、振り返りディレクトリは残す) | RETRO の削除は作業ツリーの rm であり、振り返りディレクトリは残す | accepted | adr.md |
| セッション削除 | [ADR-001](cleanup.md#adr-001-セッションファイルの削除は-cleanup-だけが行う。ask-も-spec--review-と一緒に削除する) | セッションファイルの削除は cleanup だけが行う。ASK も SPEC / REVIEW と一緒に削除する | accepted | cleanup.md |
| セッション削除 | [ADR-002](cleanup.md#adr-002-3依頼の-cleanup-はそのセッションの-spec-か-review-の絶対パスを対象にする) | 3依頼の cleanup はそのセッションの SPEC か REVIEW の絶対パスを対象にする | accepted | cleanup.md |
| セッション削除 | [ADR-003](cleanup.md#adr-003-振り返り済みは-retro-の-slug-と-session_date-または-sessions-の開始日の一致で判定し、retro-の無いセッションは消さない) | 振り返り済みは RETRO の slug と session_date または sessions の開始日の一致で判定し、RETRO の無いセッションは消さない | accepted | cleanup.md |
| セッション削除 | [ADR-004](cleanup.md#adr-004-retro-の無いセッションを消す逃げ道フラグは作らない) | RETRO の無いセッションを消す逃げ道フラグは作らない | accepted | cleanup.md |
| セッション削除 | [ADR-005](cleanup.md#adr-005-retro-の新しさは見ない) | RETRO の新しさは見ない | accepted | cleanup.md |
| セッション削除 | [ADR-006](cleanup.md#adr-006-session_date-は-spec--review-の最古日付。ask-だけのセッションは最古の-ask-日付) | session_date は SPEC / REVIEW の最古日付。ASK だけのセッションは最古の ASK 日付 | accepted | cleanup.md |
| セッション削除 | [ADR-007](cleanup.md#adr-007-retro-ゲートは削除理由が決まる最後の分岐に置き、既存の-keep-理由を優先する) | RETRO ゲートは削除理由が決まる最後の分岐に置き、既存の KEEP 理由を優先する | accepted | cleanup.md |
| セッション削除 | [ADR-008](cleanup.md#adr-008-retro-frontmatter-の-unescape-を書き込み側に合わせる) | RETRO frontmatter の unescape を書き込み側に合わせる | accepted | cleanup.md |
| セッション削除 | [ADR-009](cleanup.md#adr-009-削除判定に-git-追跡を使わない) | 削除判定に git 追跡を使わない | accepted | cleanup.md |
| セッション削除 | [ADR-010](cleanup.md#adr-010---allow-tracked-はオプションごと削除し、6-skill-の保存先の一文を揃える) | --allow-tracked はオプションごと削除し、6 SKILL の保存先の一文を揃える | accepted | cleanup.md |
| セッション削除 | [ADR-011](cleanup.md#adr-011-cleanup-は---apply-で消した追跡ファイルの削除だけを自分で1コミットにする) | cleanup は --apply で消した追跡ファイルの削除だけを自分で1コミットにする | accepted | cleanup.md |
| セッション削除 | [ADR-012](cleanup.md#adr-012-削除コミットは-pathspec-限定の-git-commit----path-で行い、add--a--commit--a--git-rm-を使わない) | 削除コミットは pathspec 限定の git commit -- <path> で行い、add -A / commit -a / git rm を使わない | accepted | cleanup.md |
| セッション削除 | [ADR-013](cleanup.md#adr-013-コミット対象の追跡判定は-index-ではなく-head-基準にする) | コミット対象の追跡判定は index ではなく HEAD 基準にする | accepted | cleanup.md |
| セッション削除 | [ADR-014](cleanup.md#adr-014-コミット失敗時は削除を戻さず、stderr-1行と-exit-1-で知らせる。フックと署名は上書きしない) | コミット失敗時は削除を戻さず、stderr 1行と exit 1 で知らせる。フックと署名は上書きしない | accepted | cleanup.md |
| README セッションの流れ図 | [ADR-001](diagram.md#adr-001-セッションの流れは-statediagram-v2-のサブエージェント遷移を1枚にする) | セッションの流れは stateDiagram-v2 のサブエージェント遷移を1枚にする | accepted | diagram.md |
| README セッションの流れ図 | [ADR-002](diagram.md#adr-002-ichy-review-は表示名が同じ状態を2つ置く) | ichy-review は表示名が同じ状態を2つ置く | accepted | diagram.md |
| README セッションの流れ図 | [ADR-003](diagram.md#adr-003-辺は9本。ラベル・戻り辺・単独起動の枝・途中終了は置かない) | 辺は9本。ラベル・戻り辺・単独起動の枝・途中終了は置かない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-004](diagram.md#adr-004-例外枝と、must-fix-が空で-fix-0回の-retro-経路は図に書かない) | 例外枝と、must-fix が空で fix 0回の retro 経路は図に書かない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-005](diagram.md#adr-005-受け入れは行集合テストの単体-exit-0。描画の目視とスイート全体は含めない) | 受け入れは行集合テストの単体 exit 0。描画の目視とスイート全体は含めない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-006](diagram.md#adr-006-前の図の-spec-は-supersede-せず、status-も変えない) | 前の図の SPEC は supersede せず、status も変えない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-007](diagram.md#adr-007-図の契約を変えるときは、同じ依頼で正典-diagram-と索引も揃える) | 図の契約を変えるときは、同じ依頼で正典 diagram と索引も揃える | accepted | diagram.md |
| 子の起動と利用上限時の代替モデル | [ADR-001](dispatch.md#adr-001-終端パターンは1ファイルだけが持ち、dispatch-は-fallback-設定時だけ-exit-5-を返す) | 終端パターンは1ファイルだけが持ち、dispatch は fallback 設定時だけ exit 5 を返す | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-002](dispatch.md#adr-002-利用上限の判定は-exit-5-かつ-dispatch-usage-limit-行あり) | 利用上限の判定は exit 5 かつ dispatch: usage limit 行あり | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-003](dispatch.md#adr-003-inherit-の解決値は、明示指定なしの再起動で-dispatch-が実際に解決する値) | inherit の解決値は、明示指定なしの再起動で dispatch が実際に解決する値 | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-004](dispatch.md#adr-004---failed--が空なら解決値を失敗モデルとして扱う) | --failed-* が空なら解決値を失敗モデルとして扱う | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-005](dispatch.md#adr-005-価格はローカル-json-の-costoutput-を読み、0-をコードに埋めない) | 価格はローカル JSON の cost.output を読み、0 をコードに埋めない | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-006](dispatch.md#adr-006-同じ-provider-の-base-id-が同じ候補は変種として飛ばす) | 同じ provider の base id が同じ候補は変種として飛ばす | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-007](dispatch.md#adr-007-dispatch-は起動時に自分をスナップショットして-exec-する) | dispatch は起動時に自分をスナップショットして exec する | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-008](dispatch.md#adr-008-v1-の利用上限検出と代替列は-pi-だけ) | v1 の利用上限検出と代替列は pi だけ | accepted | dispatch.md |
| 子の起動と利用上限時の代替モデル | [ADR-009](dispatch.md#adr-009-読めない-fallback-は、このプロセスの---r--が偽のとき子の終了コードを保つ) | 読めない fallback は、このプロセスの [[ -r ]] が偽のとき子の終了コードを保つ | accepted | dispatch.md |
| 子起動時のエフォート | [ADR-001](effort.md#adr-001-保存されたエフォートは子起動の既定であり、固定ではない) | 保存されたエフォートは子起動の既定であり、固定ではない | accepted | effort.md |
| 子起動時のエフォート | [ADR-002](effort.md#adr-002-判断は親、slug-の置換はスクリプトに分ける) | 判断は親、slug の置換はスクリプトに分ける | accepted | effort.md |
| 子起動時のエフォート | [ADR-003](effort.md#adr-003-level-は8語との完全一致だけを通す) | level は8語との完全一致だけを通す | accepted | effort.md |
| 子起動時のエフォート | [ADR-004](effort.md#adr-004-置換できないときは何もしない) | 置換できないときは何もしない | accepted | effort.md |
| 子起動時のエフォート | [ADR-005](effort.md#adr-005-親が選ぶエフォートの上限は-high) | 親が選ぶエフォートの上限は high | accepted | effort.md |
| 子起動時のエフォート | [ADR-006](effort.md#adr-006-子の起動ごとに、ロールのプールから難易度でモデルを選ぶ（3ホスト共通）) | 子の起動ごとに、ロールのプールから難易度でモデルを選ぶ（3ホスト共通） | accepted | effort.md |
| セッション進行と retro / cleanup | [ADR-001](ichy-mode.md#adr-001-ループを空で抜けたら-retro-を1回、retro-の実在を確認して-cleanup---apply) | ループを空で抜けたら retro を1回、RETRO の実在を確認して cleanup --apply | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-002](ichy-mode.md#adr-002-must-fix-残・question-残・ループに入らない経路では-retro-しない) | must-fix 残・question 残・ループに入らない経路では retro しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-003](ichy-mode.md#adr-003-retro-に渡すのはそのセッションの最新-review-の絶対パスだけ) | retro に渡すのはそのセッションの最新 REVIEW の絶対パスだけ | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-004](ichy-mode.md#adr-004-実装しては仕様作成と初回実装を終えてから-review-に入る) | 実装しては仕様作成と初回実装を終えてから review に入る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-005](ichy-mode.md#adr-005-席を外せる一言は意味だけをスキルに書き、文言は固定しない) | 席を外せる一言は意味だけをスキルに書き、文言は固定しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-006](ichy-mode.md#adr-006-席を外せる一言の判定は「そのセッションで最初に子を起動する直前の1回」に一本化する) | 席を外せる一言の判定は「そのセッションで最初に子を起動する直前の1回」に一本化する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-007](ichy-mode.md#adr-007-席を外せる一言を出さない経路は判定より優先する明示の例外とし、範囲を最初の子より後に限る) | 席を外せる一言を出さない経路は判定より優先する明示の例外とし、範囲を最初の子より後に限る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-008](ichy-mode.md#adr-008-席を外せる一言の条件の正は専用の節だけにし、ほかの箇所は節を指す) | 席を外せる一言の条件の正は専用の節だけにし、ほかの箇所は節を指す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-009](ichy-mode.md#adr-009-席を外せる一文は12行報告に足さず、報告テンプレートは行として固定する) | 席を外せる一文は12行報告に足さず、報告テンプレートは行として固定する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-010](ichy-mode.md#adr-010-起動直前のそのステップは、効率的なら確認せず-pdm-が自分でやってよい) | 起動直前のそのステップは、効率的なら確認せず PdM が自分でやってよい | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-011](ichy-mode.md#adr-011-自分でやるかの軽重の見方はエフォート判断と同じにし、段の表は作らない) | 自分でやるかの軽重の見方はエフォート判断と同じにし、段の表は作らない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-012](ichy-mode.md#adr-012-自分でやるときも子の成果物と完了条件に従い、序盤ゲート・代行禁止・ループ条件は動かさない) | 自分でやるときも子の成果物と完了条件に従い、序盤ゲート・代行禁止・ループ条件は動かさない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-013](ichy-mode.md#adr-013-成果物を書かない禁止は、序盤ゲートのあいだだけに掛ける) | 成果物を書かない禁止は、序盤ゲートのあいだだけに掛ける | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-014](ichy-mode.md#adr-014-自分でやるときもコミットせず、完了にコミットが含まれるステップは子に渡す) | 自分でやるときもコミットせず、完了にコミットが含まれるステップは子に渡す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-015](ichy-mode.md#adr-015-スキル説明の「各ステップは子」は現状のまま残す) | スキル説明の「各ステップは子」は現状のまま残す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-016](ichy-mode.md#adr-016-cleanup-の削除コミットは-commit-modesh-が-none-でも行い、子への制約に例外として明記する) | cleanup の削除コミットは commit-mode.sh が none でも行い、子への制約に例外として明記する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-017](ichy-mode.md#adr-017-別セッションの未コミット差分は範囲外とし、変更も評価もしない) | 別セッションの未コミット差分は範囲外とし、変更も評価もしない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-018](ichy-mode.md#adr-018-1周で解消するのは-must-fix-だけにし、low-と-info-は持ち越す) | 1周で解消するのは must-fix だけにし、low と info は持ち越す | accepted | ichy-mode.md |
| モデル表示 | [ADR-001](model-display.md#adr-001-モデルは-stderr-の1行と-pdm-の最終報告の両方に出し、pi-はタイトルにも出す) | モデルは stderr の1行と PdM の最終報告の両方に出し、pi はタイトルにも出す | accepted | model-display.md |
| モデル表示 | [ADR-002](model-display.md#adr-002-provider-と-model-の二重-vendor-表示は許容する) | provider と model の二重 vendor 表示は許容する | accepted | model-display.md |
| モデル表示 | [ADR-003](model-display.md#adr-003-子を起動するたびに、担当ロール・ステップ・providermodelエフォートを1文で伝える（3ホスト共通）) | 子を起動するたびに、担当ロール・ステップ・provider/model/エフォートを1文で伝える（3ホスト共通） | accepted | model-display.md |
| モデル表示 | [ADR-004](model-display.md#adr-004-委譲の一言は「席を外せる一言」と別の規則にし、席を外せる一言は変えない) | 委譲の一言は「席を外せる一言」と別の規則にし、席を外せる一言は変えない | accepted | model-display.md |
| モデル表示 | [ADR-005](model-display.md#adr-005-委譲の一言の値は、その起動に実際に渡す値。書式は報告のモデル行と同じ) | 委譲の一言の値は、その起動に実際に渡す値。書式は報告のモデル行と同じ | accepted | model-display.md |
| モデル表示 | [ADR-006](model-display.md#adr-006-値の取り方はホスト正本にだけ書き、pi-は既存の-dispatchsh---dry-run-を使う) | 値の取り方はホスト正本にだけ書き、pi は既存の dispatch.sh --dry-run を使う | accepted | model-display.md |
| 起動時の origin 同期 | [ADR-001](origin-sync.md#adr-001-起動時に-fetch-し、originhead-の既定ブランチへ作業ツリーを合わせる) | 起動時に fetch し、origin/HEAD の既定ブランチへ作業ツリーを合わせる | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-002](origin-sync.md#adr-002-取得に失敗したら止め、子を起動しない) | 取得に失敗したら止め、子を起動しない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-003](origin-sync.md#adr-003-合わせられないときは止め、作業ツリーを動かさない) | 合わせられないときは止め、作業ツリーを動かさない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-004](origin-sync.md#adr-004-未追跡の-pistack-だけは-dirty-判定から外す) | 未追跡の .pistack/ だけは dirty 判定から外す | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-005](origin-sync.md#adr-005-先端が-head-の祖先であるときは-dirty-でも止めない) | 先端が HEAD の祖先であるときは dirty でも止めない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-006](origin-sync.md#adr-006-無視ファイルを上書きしうるときは成功扱いにしない) | 無視ファイルを上書きしうるときは成功扱いにしない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-007](origin-sync.md#adr-007-ref-は-switch-が成功してから進め、失敗したら戻す) | ref は switch が成功してから進め、失敗したら戻す | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-008](origin-sync.md#adr-008-detached-で先端が祖先でないときは止める) | detached で先端が祖先でないときは止める | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-009](origin-sync.md#adr-009-エージェントセッションごとの-fetch-は初回だけ) | エージェントセッションごとの fetch は初回だけ | accepted | origin-sync.md |
| RETRO の保存と同一性 | [ADR-001](retrospective.md#adr-001-保存先は-pistackretrospecives（依頼の綴りのまま）) | 保存先は .pistack/retrospecives/（依頼の綴りのまま） | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-002](retrospective.md#adr-002-残す内容は5分類。決定は背景と理由が書けるものだけを-d-にする) | 残す内容は5分類。決定は背景と理由が書けるものだけを D にする | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-003](retrospective.md#adr-003-同じタイトル（同じ-slug）の-retro-は1本。後続セッションは既存-retro-に追記する) | 同じタイトル（同じ slug）の RETRO は1本。後続セッションは既存 RETRO に追記する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-004](retrospective.md#adr-004-単独起動の対象は-cleanup-の-delete-判定を再利用する) | 単独起動の対象は cleanup の DELETE 判定を再利用する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-005](retrospective.md#adr-005-ask-は-retro-の材料に含める) | ASK は RETRO の材料に含める | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-006](retrospective.md#adr-006-既存-retro-の同一セッションはスキップ。--force-は1セッションだけを記録した-retro-にだけ効く) | 既存 RETRO の同一セッションはスキップ。--force は1セッションだけを記録した RETRO にだけ効く | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-007](retrospective.md#adr-007-retro-にセッションファイルのパスもファイル名も書かない) | RETRO にセッションファイルのパスもファイル名も書かない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-008](retrospective.md#adr-008-セッション開始日は-spec-がある日付。別の日付の-spec-は別セッションとして同じ-slug-の-retro-に追記する) | セッション開始日は SPEC がある日付。別の日付の SPEC は別セッションとして同じ slug の RETRO に追記する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-009](retrospective.md#adr-009-旧-retro-の復旧値はスクリプトが今回作る-session_id-を書く) | 旧 RETRO の復旧値はスクリプトが今回作る session_id を書く | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-010](retrospective.md#adr-010-日付違いで分かれた同-slug-の-retro-は、次にそのタイトルで-retro-を作るとき最古の1本へ統合する) | 日付違いで分かれた同 slug の RETRO は、次にそのタイトルで RETRO を作るとき最古の1本へ統合する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-011](retrospective.md#adr-011-統合では本文を1行も黙って落とさない) | 統合では本文を1行も黙って落とさない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-012](retrospective.md#adr-012-追記・統合は既存の節の末尾に足し、別節を作らない) | 追記・統合は既存の節の末尾に足し、別節を作らない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-013](retrospective.md#adr-013-旧-sources-形式の-retro-で記録済みだったセッションは、追記・統合の後も記録済み（skip）のままにする) | 旧 sources 形式の RETRO で記録済みだったセッションは、追記・統合の後も記録済み（skip）のままにする | accepted | retrospective.md |
| レビューレポートの探索と旧形式 | [ADR-001](review-reports.md#adr-001-旧形式を新形式へ移す手順を消す) | 旧形式を新形式へ移す手順を消す | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-002](review-reports.md#adr-002-件数通知（legacy-reports-ignored）は残す) | 件数通知（legacy report(s) ignored）は残す | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-003](review-reports.md#adr-003-移行テストを「手順を実行しない」テストに変える) | 移行テストを「手順を実行しない」テストに変える | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-004](review-reports.md#adr-004-ソースのコメントにレビュー-id-を残さない) | ソースのコメントにレビュー ID を残さない | accepted | review-reports.md |
| セッション slug の上限 | [ADR-001](session-slug.md#adr-001-slug-の切り捨て上限は40文字) | slug の切り捨て上限は40文字 | accepted | session-slug.md |
| セッション slug の上限 | [ADR-002](session-slug.md#adr-002-切り捨てはロケールに依らず-utf-8-の符号点40文字で行う) | 切り捨てはロケールに依らず UTF-8 の符号点40文字で行う | accepted | session-slug.md |
| セッション slug の上限 | [ADR-003](session-slug.md#adr-003-上限を超える共有連番フィクスチャは、新しい上限内へ縮める) | 上限を超える共有連番フィクスチャは、新しい上限内へ縮める | accepted | session-slug.md |
| ichy-setup のホスト別設定 | [ADR-001](setup.md#adr-001-他ホストの-slug-フラグは-exit-2-で拒否する) | 他ホストの slug フラグは exit 2 で拒否する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-002](setup.md#adr-002-既存の他ホストの-slug-設定は残す) | 既存の他ホストの slug 設定は残す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-003](setup.md#adr-003-テストは-exit-2-の拒否だけを足し、--host-明示の通過ケースは足さない) | テストは exit 2 の拒否だけを足し、--host 明示の通過ケースは足さない | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-004](setup.md#adr-004-受理条件は-slug-フラグのセクションと選択したホストの一致) | 受理条件は slug フラグのセクションと選択したホストの一致 | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-005](setup.md#adr-005-汎用ロール-staff-を新設し、cleanup-を-staff-に移す) | 汎用ロール staff を新設し、cleanup を staff に移す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-006](setup.md#adr-006-staff-の入居条件は判断の所在であり、作業の軽重ではない) | staff の入居条件は判断の所在であり、作業の軽重ではない | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-007](setup.md#adr-007-ロールを足すときはモデル値も同時に決め、実投入は-pdm-に任せる) | ロールを足すときはモデル値も同時に決め、実投入は PdM に任せる | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-008](setup.md#adr-008-難易度選択のプールを持てるのは子の4ロールで、pdm-は外す) | 難易度選択のプールを持てるのは子の4ロールで、pdm は外す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-009](setup.md#adr-009-claude-code-のプールは難易度選択にだけ使い、arena-は起動しないまま) | Claude Code のプールは難易度選択にだけ使い、arena は起動しないまま | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-010](setup.md#adr-010-claude-code-のプールは-claude_pool-として-cursor_pool-と対称に作る) | Claude Code のプールは claude_pool として cursor_pool と対称に作る | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-011](setup.md#adr-011-プールがあるロールの単一値フィールドは、プールの先頭を返す) | プールがあるロールの単一値フィールドは、プールの先頭を返す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-012](setup.md#adr-012-ichy-setup-はロールごとの1問で候補を複数選べるようにする) | ichy-setup はロールごとの1問で候補を複数選べるようにする | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-013](setup.md#adr-013-launch-の既定ホストを検出したホストにする) | launch の既定ホストを検出したホストにする | accepted | setup.md |
| スキルの追加 | [ADR-001](skill-add.md#adr-001-スキルを追加する手順は-readme-に置かず、この決定に残す) | スキルを追加する手順は README に置かず、この決定に残す | accepted | skill-add.md |
| スキルの追加 | [ADR-002](skill-add.md#adr-002-readme-の英語版を同期する規則は-readme-に書かず、この決定に残す) | README の英語版を同期する規則は README に書かず、この決定に残す | accepted | skill-add.md |
| pistack タイトル拡張 | [ADR-001](title.md#adr-001-io-は-nodefs-の-default-export-のプロパティ経由で呼ぶ) | IO は node:fs の default export のプロパティ経由で呼ぶ | accepted | title.md |
| pistack タイトル拡張 | [ADR-002](title.md#adr-002-size-だけの変化は新規断言せず、mtime-と-size-をキャッシュキーにし続ける) | size だけの変化は新規断言せず、mtime と size をキャッシュキーにし続ける | accepted | title.md |
| pistack タイトル拡張 | [ADR-003](title.md#adr-003-子のタイトル値は状態ファイル経由にし、子の実行中だけ表示する) | 子のタイトル値は状態ファイル経由にし、子の実行中だけ表示する | accepted | title.md |
| pistack タイトル拡張 | [ADR-004](title.md#adr-004-key-はリポジトリ実パスと親セッション-id。拡張は-ctx-から-id-を取る) | key はリポジトリ実パスと親セッション id。拡張は ctx から id を取る | accepted | title.md |
| pistack タイトル拡張 | [ADR-005](title.md#adr-005-期限は固定値ではなく、起動ごとの-timeout--余裕にする) | 期限は固定値ではなく、起動ごとの timeout + 余裕にする | accepted | title.md |
| pistack タイトル拡張 | [ADR-006](title.md#adr-006-制御文字を落とし、所有者が自分でないファイルは読まない) | 制御文字を落とし、所有者が自分でないファイルは読まない | accepted | title.md |
| pistack タイトル拡張 | [ADR-007](title.md#adr-007-無関係な既存のテスト失敗は-wontfix-とし、この変更に混ぜない) | 無関係な既存のテスト失敗は wontfix とし、この変更に混ぜない | accepted | title.md |
| pistack タイトル拡張 | [ADR-008](title.md#adr-008-タイトルに出すモデルは、すべての-pistack-スキルで親の-ctx-から組む) | タイトルに出すモデルは、すべての pistack スキルで親の ctx から組む | accepted | title.md |
| pistack タイトル拡張 | [ADR-009](title.md#adr-009-タイトルのモデルは、子の-overlay-と同じ-providermodel-effort-で書く) | タイトルのモデルは、子の overlay と同じ provider/model effort で書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-010](title.md#adr-010-モデルは実行が落ち着いた後も直近の値を残す) | モデルは実行が落ち着いた後も直近の値を残す | accepted | title.md |
| pistack タイトル拡張 | [ADR-011](title.md#adr-011-model-と思考レベルの変更は、その場でタイトルへ反映する) | /model と思考レベルの変更は、その場でタイトルへ反映する | accepted | title.md |
| pistack タイトル拡張 | [ADR-012](title.md#adr-012-親タイトルでは、モデルが欠けたら-inherit-を出さずスキル名だけにする) | 親タイトルでは、モデルが欠けたら inherit を出さずスキル名だけにする | accepted | title.md |
| pistack タイトル拡張 | [ADR-013](title.md#adr-013-モデルは保存せず、描画のたびに-ctx-から読む) | モデルは保存せず、描画のたびに ctx から読む | accepted | title.md |
| pistack タイトル拡張 | [ADR-014](title.md#adr-014-タイトルの-sanitize-は-c0-と-del-を落とし、c1-と双方向制御は落とさない) | タイトルの sanitize は C0 と DEL を落とし、C1 と双方向制御は落とさない | accepted | title.md |
| pistack タイトル拡張 | [ADR-015](title.md#adr-015-スキル付きタイトルの先頭に-●（実行中）-✓（入力待ち）を置く) | スキル付きタイトルの先頭に ●（実行中）/ ✓（入力待ち）を置く | accepted | title.md |
| pistack タイトル拡張 | [ADR-016](title.md#adr-016-完了と入力待ちは分けず、settled-は一律-✓-にする) | 完了と入力待ちは分けず、settled は一律 ✓ にする | accepted | title.md |
| pistack タイトル拡張 | [ADR-017](title.md#adr-017-通知・ベル・osc-を足さず、タイトルだけで知らせる) | 通知・ベル・OSC を足さず、タイトルだけで知らせる | accepted | title.md |
| pistack タイトル拡張 | [ADR-018](title.md#adr-018-対象スキルの範囲は変えず、子の-overlay-にも-●-を付ける) | 対象スキルの範囲は変えず、子の overlay にも ● を付ける | accepted | title.md |
| pistack タイトル拡張 | [ADR-019](title.md#adr-019-tick-より先の-settle-は-●-子タイトルを1回書く方を正とし、要件と基準を実装に合わせる) | tick より先の settle は ● 子タイトルを1回書く方を正とし、要件と基準を実装に合わせる | accepted | title.md |
| 検証と文書契約 | [ADR-001](verify.md#adr-001-合格はローカルの-verifysh-とし、再実行できない-ci-を受け入れにしない) | 合格はローカルの verify.sh とし、再実行できない CI を受け入れにしない | accepted | verify.md |
| 検証と文書契約 | [ADR-002](verify.md#adr-002-手順・readme・spec-を実装の契約に追随させる) | 手順・README・SPEC を実装の契約に追随させる | accepted | verify.md |
| 検証と文書契約 | [ADR-003](verify.md#adr-003-判定語を-skill--usage--実装--テストで揃え、doc-テストで固定する) | 判定語を SKILL / usage / 実装 / テストで揃え、doc テストで固定する | accepted | verify.md |
| 検証と文書契約 | [ADR-004](verify.md#adr-004-恒久契約はセッション配下に置かず、verify-はセッション非依存で-green-にする) | 恒久契約はセッション配下に置かず、verify はセッション非依存で green にする | accepted | verify.md |
| 検証と文書契約 | [ADR-005](verify.md#adr-005-遷移の観測は文書の文言と-doc-テストで固定し、判定実装を足さない) | 遷移の観測は文書の文言と doc テストで固定し、判定実装を足さない | accepted | verify.md |
| 検証と文書契約 | [ADR-006](verify.md#adr-006-手順を消すときは-doc-テストの期待も一緒に直す) | 手順を消すときは doc テストの期待も一緒に直す | accepted | verify.md |
| 検証と文書契約 | [ADR-007](verify.md#adr-007-文書検査は、語の不在だけでなく肯定と否定を組にし、崩したコピーで落ちることを同じテストで確かめる) | 文書検査は、語の不在だけでなく肯定と否定を組にし、崩したコピーで落ちることを同じテストで確かめる | accepted | verify.md |
| 検証と文書契約 | [ADR-008](verify.md#adr-008-実行環境が無い要件の未検証は-open-のまま残し、resolved-にしない) | 実行環境が無い要件の未検証は open のまま残し、resolved にしない | accepted | verify.md |
| 検証と文書契約 | [ADR-009](verify.md#adr-009-完了の確認は契約テストだけにし、チャット発話の手動確認は残さない) | 完了の確認は契約テストだけにし、チャット発話の手動確認は残さない | accepted | verify.md |
| 検証と文書契約 | [ADR-010](verify.md#adr-010-検証コマンドは-cursor_agent-と-ichy_mode_subagent-を外して実行する) | 検証コマンドは CURSOR_AGENT と ICHY_MODE_SUBAGENT を外して実行する | accepted | verify.md |
| 検証と文書契約 | [ADR-011](verify.md#adr-011-verify-bash32-のコンテナに-python3-を入れる) | verify-bash32 のコンテナに python3 を入れる | accepted | verify.md |
| 検証と文書契約 | [ADR-012](verify.md#adr-012-ホスト固有の語は-sharedhostsmd-にだけ置き、skillmd-には書かない) | ホスト固有の語は shared/hosts.md にだけ置き、SKILL.md には書かない | accepted | verify.md |
| 検証と文書契約 | [ADR-013](verify.md#adr-013-ドキュメントの行番号を固定したテストは、内容の検査に直す) | ドキュメントの行番号を固定したテストは、内容の検査に直す | accepted | verify.md |
| 検証と文書契約 | [ADR-014](verify.md#adr-014-verifysh-は-readmeenmd-を必須ファイルとし、readmemd-と同じ検証をかける) | verify.sh は README.en.md を必須ファイルとし、README.md と同じ検証をかける | accepted | verify.md |
