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
| セッション削除 | [ADR-001](cleanup.md#adr-001-削除は-cleanup-だけが行う。ask-も-spec--review-と一緒に削除する) | 削除は cleanup だけが行う。ASK も SPEC / REVIEW と一緒に削除する | accepted | cleanup.md |
| セッション削除 | [ADR-002](cleanup.md#adr-002-3依頼の-cleanup-はそのセッションの-spec-か-review-の絶対パスを対象にする) | 3依頼の cleanup はそのセッションの SPEC か REVIEW の絶対パスを対象にする | accepted | cleanup.md |
| README セッションの流れ図 | [ADR-001](diagram.md#adr-001-セッションの流れは-statediagram-v2-のサブエージェント遷移を1枚にする) | セッションの流れは stateDiagram-v2 のサブエージェント遷移を1枚にする | accepted | diagram.md |
| README セッションの流れ図 | [ADR-002](diagram.md#adr-002-ichy-review-は表示名が同じ状態を2つ置く) | ichy-review は表示名が同じ状態を2つ置く | accepted | diagram.md |
| README セッションの流れ図 | [ADR-003](diagram.md#adr-003-辺は9本。ラベル・戻り辺・単独起動の枝・途中終了は置かない) | 辺は9本。ラベル・戻り辺・単独起動の枝・途中終了は置かない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-004](diagram.md#adr-004-例外枝と、must-fix-が空で-fix-0回の-retro-経路は図に書かない) | 例外枝と、must-fix が空で fix 0回の retro 経路は図に書かない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-005](diagram.md#adr-005-受け入れは行集合テストの単体-exit-0。描画の目視とスイート全体は含めない) | 受け入れは行集合テストの単体 exit 0。描画の目視とスイート全体は含めない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-006](diagram.md#adr-006-前の図の-spec-は-supersede-せず、status-も変えない) | 前の図の SPEC は supersede せず、status も変えない | accepted | diagram.md |
| 子起動時のエフォート | [ADR-001](effort.md#adr-001-保存されたエフォートは子起動の既定であり、固定ではない) | 保存されたエフォートは子起動の既定であり、固定ではない | accepted | effort.md |
| 子起動時のエフォート | [ADR-002](effort.md#adr-002-判断は親、slug-の置換はスクリプトに分ける) | 判断は親、slug の置換はスクリプトに分ける | accepted | effort.md |
| 子起動時のエフォート | [ADR-003](effort.md#adr-003-level-は8語との完全一致だけを通す) | level は8語との完全一致だけを通す | accepted | effort.md |
| 子起動時のエフォート | [ADR-004](effort.md#adr-004-置換できないときは何もしない) | 置換できないときは何もしない | accepted | effort.md |
| セッション進行と retro / cleanup | [ADR-001](ichy-mode.md#adr-001-ループを空で抜けたら-retro-を1回、retro-の実在を確認して-cleanup---apply) | ループを空で抜けたら retro を1回、RETRO の実在を確認して cleanup --apply | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-002](ichy-mode.md#adr-002-must-fix-残・question-残・ループに入らない経路では-retro-しない) | must-fix 残・question 残・ループに入らない経路では retro しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-003](ichy-mode.md#adr-003-retro-に渡すのはそのセッションの最新-review-の絶対パスだけ) | retro に渡すのはそのセッションの最新 REVIEW の絶対パスだけ | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-004](ichy-mode.md#adr-004-実装しては仕様作成と初回実装を終えてから-review-に入る) | 実装しては仕様作成と初回実装を終えてから review に入る | accepted | ichy-mode.md |
| モデル表示 | [ADR-001](model-display.md#adr-001-モデルは-stderr-の1行と-pdm-の最終報告の両方に出し、pi-はタイトルにも出す) | モデルは stderr の1行と PdM の最終報告の両方に出し、pi はタイトルにも出す | accepted | model-display.md |
| モデル表示 | [ADR-002](model-display.md#adr-002-provider-と-model-の二重-vendor-表示は許容する) | provider と model の二重 vendor 表示は許容する | accepted | model-display.md |
| 起動時の origin 同期 | [ADR-001](origin-sync.md#adr-001-起動時に-fetch-し、originhead-の既定ブランチへ作業ツリーを合わせる) | エージェントセッションごとに初回だけ fetch し、origin/HEAD の既定ブランチへ作業ツリーを合わせる | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-002](origin-sync.md#adr-002-取得に失敗したら止め、子を起動しない) | 取得に失敗したら止め、子を起動しない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-003](origin-sync.md#adr-003-合わせられないときは止め、作業ツリーを動かさない) | 合わせられないときは止め、作業ツリーを動かさない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-004](origin-sync.md#adr-004-未追跡の-pistack-だけは-dirty-判定から外す) | 未追跡の .pistack/ だけは dirty 判定から外す | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-005](origin-sync.md#adr-005-先端が-head-の祖先であるときは-dirty-でも止めない) | 先端が HEAD の祖先であるときは dirty でも止めない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-006](origin-sync.md#adr-006-無視ファイルを上書きしうるときは成功扱いにしない) | 無視ファイルを上書きしうるときは成功扱いにしない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-007](origin-sync.md#adr-007-ref-は-switch-が成功してから進め、失敗したら戻す) | ref は switch が成功してから進め、失敗したら戻す | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-008](origin-sync.md#adr-008-detached-で先端が祖先でないときは止める) | detached で先端が祖先でないときは止める | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-009](origin-sync.md#adr-009-エージェントセッションごとの-fetch-は初回だけ) | エージェントセッションごとの fetch は初回だけ | accepted | origin-sync.md |
| RETRO の保存と同一性 | [ADR-001](retrospective.md#adr-001-保存先は-pistackretrospecives（依頼の綴りのまま）) | 保存先は .pistack/retrospecives/（依頼の綴りのまま） | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-002](retrospective.md#adr-002-残す内容は5分類。決定は-adr-に切り出せる4項目で書く) | 残す内容は5分類。決定は ADR に切り出せる4項目で書く | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-003](retrospective.md#adr-003-1セッション1ファイル。名前は開始日と-slug-だけで決める) | 1セッション1ファイル。名前は開始日と slug だけで決める | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-004](retrospective.md#adr-004-単独起動の対象は-cleanup-の-delete-判定を再利用する) | 単独起動の対象は cleanup の DELETE 判定を再利用する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-005](retrospective.md#adr-005-ask-は-retro-の材料に含める) | ASK は RETRO の材料に含める | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-006](retrospective.md#adr-006-既存-retro-はスキップ。--force-は同一セッションにだけ効く) | 既存 RETRO はスキップ。--force は同一セッションにだけ効く | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-007](retrospective.md#adr-007-retro-にセッションファイルのパスもファイル名も書かない) | RETRO にセッションファイルのパスもファイル名も書かない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-008](retrospective.md#adr-008-セッション開始日は-spec-がある日付。複数日にまたがる1セッションは1本) | セッション開始日は SPEC がある日付。複数日にまたがる1セッションは1本 | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-009](retrospective.md#adr-009-旧-retro-の復旧値はスクリプトが今回作る-session_id-を書く) | 旧 RETRO の復旧値はスクリプトが今回作る session_id を書く | accepted | retrospective.md |
| レビューレポートの探索と旧形式 | [ADR-001](review-reports.md#adr-001-旧形式を新形式へ移す手順を消す) | 旧形式を新形式へ移す手順を消す | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-002](review-reports.md#adr-002-件数通知（legacy-reports-ignored）は残す) | 件数通知（legacy report(s) ignored）は残す | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-003](review-reports.md#adr-003-移行テストを「手順を実行しない」テストに変える) | 移行テストを「手順を実行しない」テストに変える | accepted | review-reports.md |
| ichy-setup のホスト別設定 | [ADR-001](setup.md#adr-001-他ホストの-slug-フラグは-exit-2-で拒否する) | 他ホストの slug フラグは exit 2 で拒否する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-002](setup.md#adr-002-既存の他ホストの-slug-設定は残す) | 既存の他ホストの slug 設定は残す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-003](setup.md#adr-003-テストは-exit-2-の拒否だけを足し、--host-明示の通過ケースは足さない) | テストは exit 2 の拒否だけを足し、--host 明示の通過ケースは足さない | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-004](setup.md#adr-004-受理条件は-slug-フラグのセクションと選択したホストの一致) | 受理条件は slug フラグのセクションと選択したホストの一致 | accepted | setup.md |
| スキルの追加 | [ADR-001](skill-add.md#adr-001-スキルを追加する手順は-readme-に置かず、この決定に残す) | スキルを追加する手順は README に置かず、この決定に残す | accepted | skill-add.md |
| pistack タイトル拡張 | [ADR-001](title.md#adr-001-io-は-nodefs-の-default-export-のプロパティ経由で呼ぶ) | IO は node:fs の default export のプロパティ経由で呼ぶ | accepted | title.md |
| pistack タイトル拡張 | [ADR-002](title.md#adr-002-size-だけの変化は新規断言せず、mtime-と-size-をキャッシュキーにし続ける) | size だけの変化は新規断言せず、mtime と size をキャッシュキーにし続ける | accepted | title.md |
| pistack タイトル拡張 | [ADR-003](title.md#adr-003-タイトル用の値は状態ファイル経由にし、子の実行中だけ表示する) | タイトル用の値は状態ファイル経由にし、子の実行中だけ表示する | accepted | title.md |
| pistack タイトル拡張 | [ADR-004](title.md#adr-004-key-はリポジトリ実パスと親セッション-id。拡張は-ctx-から-id-を取る) | key はリポジトリ実パスと親セッション id。拡張は ctx から id を取る | accepted | title.md |
| pistack タイトル拡張 | [ADR-005](title.md#adr-005-期限は固定値ではなく、起動ごとの-timeout--余裕にする) | 期限は固定値ではなく、起動ごとの timeout + 余裕にする | accepted | title.md |
| pistack タイトル拡張 | [ADR-006](title.md#adr-006-制御文字を落とし、所有者が自分でないファイルは読まない) | 制御文字を落とし、所有者が自分でないファイルは読まない | accepted | title.md |
| pistack タイトル拡張 | [ADR-007](title.md#adr-007-無関係な既存のテスト失敗は-wontfix-とし、この変更に混ぜない) | 無関係な既存のテスト失敗は wontfix とし、この変更に混ぜない | accepted | title.md |
| 検証と文書契約 | [ADR-001](verify.md#adr-001-合格はローカルの-verifysh-とし、再実行できない-ci-を受け入れにしない) | 合格はローカルの verify.sh とし、再実行できない CI を受け入れにしない | accepted | verify.md |
| 検証と文書契約 | [ADR-002](verify.md#adr-002-手順・readme・spec-を実装の契約に追随させる) | 手順・README・SPEC を実装の契約に追随させる | accepted | verify.md |
| 検証と文書契約 | [ADR-003](verify.md#adr-003-判定語を-skill--usage--実装--テストで揃え、doc-テストで固定する) | 判定語を SKILL / usage / 実装 / テストで揃え、doc テストで固定する | accepted | verify.md |
| 検証と文書契約 | [ADR-004](verify.md#adr-004-恒久契約はセッション配下に置かず、verify-はセッション非依存で-green-にする) | 恒久契約はセッション配下に置かず、verify はセッション非依存で green にする | accepted | verify.md |
| 検証と文書契約 | [ADR-005](verify.md#adr-005-遷移の観測は文書の文言と-doc-テストで固定し、判定実装を足さない) | 遷移の観測は文書の文言と doc テストで固定し、判定実装を足さない | accepted | verify.md |
| 検証と文書契約 | [ADR-006](verify.md#adr-006-手順を消すときは-doc-テストの期待も一緒に直す) | 手順を消すときは doc テストの期待も一緒に直す | accepted | verify.md |
