# ADR 索引

ジャンルと ADR の一覧。状態と所在はこのディレクトリのファイルから作る。手で編集しない。

| ジャンル | ADR | 見出し | 状態 | 所在 |
| --- | --- | --- | --- | --- |
| ADR の運用 | [ADR-001](adr.md#adr-001-adr-はジャンルごとの1ファイルに複数の-adr-を集約する) | ADR はジャンルごとの1ファイルに複数の ADR を集約する | accepted | adr.md |
| ADR の運用 | [ADR-002](adr.md#adr-002-ジャンルが濃くなったときの分割は、閾値を設けず実行時の判断にする) | ジャンルが濃くなったときの分割は、閾値を設けず実行時の判断にする | accepted | adr.md |
| ADR の運用 | [ADR-003](adr.md#adr-003-ジャンル名は既存を最優先で再利用し、新規は最後の手段にする) | ジャンル名は既存を最優先で再利用し、新規は最後の手段にする | accepted | adr.md |
| ADR の運用 | [ADR-004](adr.md#adr-004-索引-readmemd-を作り、ジャンル×adr-の一覧・状態・所在を自動更新する) | 索引 README.md を作り、ジャンル×ADR の一覧・状態・所在を自動更新する | accepted | adr.md |
| ADR の運用 | [ADR-005](adr.md#adr-005-後の-retro-が決定を覆したら、該当-adr-をインプレースで書き換える) | 後の RETRO が決定を覆したら、該当 ADR をインプレースで書き換える | superseded | adr.md |
| ADR の運用 | [ADR-006](adr.md#adr-006-ichy-mode-に新しい役割は足さず、乖離に気づいたら-cleanup-のあと-ichy-adr-を実行する) | ichy-mode に新しい役割は足さず、乖離に気づいたら cleanup のあと ichy-adr を実行する | accepted | adr.md |
| ADR の運用 | [ADR-007](adr.md#adr-007-adr-の書き込みは-fail-closed。書く前に検査し、失敗したら何も確定しない) | ADR の書き込みは fail-closed。書く前に検査し、失敗したら何も確定しない | accepted | adr.md |
| ADR の運用 | [ADR-008](adr.md#adr-008-adr-列のフラグメントは-github-slugger-互換の規則で作る) | ADR 列のフラグメントは GitHub slugger 互換の規則で作る | accepted | adr.md |
| ADR の運用 | [ADR-009](adr.md#adr-009-リンク宛先はパス部分だけ最小限にパーセントエンコードし、フラグメントはエンコードしない) | リンク宛先はパス部分だけ最小限にパーセントエンコードし、フラグメントはエンコードしない | accepted | adr.md |
| ADR の運用 | [ADR-011](adr.md#adr-011-評価の終わった-retro-は-ichy-adr-が消す) | 評価の終わった RETRO は ichy-adr が消す | accepted | adr.md |
| ADR の運用 | [ADR-012](adr.md#adr-012-明確な決定だけを-adr-に書き、評価の終わった-retro-は消す) | 明確な決定だけを ADR に書き、評価の終わった RETRO は消す | superseded | adr.md |
| ADR の運用 | [ADR-013](adr.md#adr-013-削除は-apply-の成功ごとではなく、評価の終わったあとの-delete-retrosh-で行う) | 削除は apply の成功ごとではなく、評価の終わったあとの delete-retro.sh で行う | accepted | adr.md |
| ADR の運用 | [ADR-014](adr.md#adr-014-入力に入っていないファイルと、列挙に失敗したときは消さない) | 入力に入っていないファイルと、列挙に失敗したときは消さない | accepted | adr.md |
| ADR の運用 | [ADR-015](adr.md#adr-015-今回の-apply-失敗が列挙に残るときは、引数なしの削除を使わない) | 今回の apply 失敗が列挙に残るときは、引数なしの削除を使わない | accepted | adr.md |
| ADR の運用 | [ADR-016](adr.md#adr-016-retro-の削除は作業ツリーの-rm-であり、振り返りディレクトリは残す) | RETRO の削除は作業ツリーの rm であり、振り返りディレクトリは残す | accepted | adr.md |
| ADR の運用 | [ADR-017](adr.md#adr-017-adr-の翻訳設定はプロジェクトの-pistackconfig-に3キーで置き、グローバルな-modelsconf-には書かない) | ADR の翻訳設定はプロジェクトの `.pistack/config` に3キーで置き、グローバルな `models.conf` には書かない | accepted | adr.md |
| ADR の運用 | [ADR-018](adr.md#adr-018-翻訳版に原本である旨の注記を付けない) | 翻訳版に原本である旨の注記を付けない | accepted | adr.md |
| ADR の運用 | [ADR-019](adr.md#adr-019-翻訳するのは原本の内容が変わったジャンルファイルだけで、変更判定は別の状態ファイルの-sha256-で行う) | 翻訳するのは原本の内容が変わったジャンルファイルだけで、変更判定は別の状態ファイルの sha256 で行う | accepted | adr.md |
| ADR の運用 | [ADR-020](adr.md#adr-020-スクリプトは判定・設定・索引・リンクだけを行い、翻訳本文は-ichy-adr-の実行者が書く) | スクリプトは判定・設定・索引・リンクだけを行い、翻訳本文は `ichy-adr` の実行者が書く | accepted | adr.md |
| ADR の運用 | [ADR-021](adr.md#adr-021-翻訳版の保存先は-pistackadr-の直下1段だけを許し、原本と同じ翻訳言語を拒否する) | 翻訳版の保存先は `.pistack/adr` の直下1段だけを許し、原本と同じ翻訳言語を拒否する | accepted | adr.md |
| ADR の運用 | [ADR-022](adr.md#adr-022-adr-の索引は翻訳版ディレクトリをジャンルとして読まず、翻訳版索引へのリンクを1つ置く) | ADR の索引は翻訳版ディレクトリをジャンルとして読まず、翻訳版索引へのリンクを1つ置く | accepted | adr.md |
| ADR の運用 | [ADR-024](adr.md#adr-024-覆した決定は新しい-id-で足し、旧-adr-を-superseded-で残す) | 覆した決定は新しい id で足し、旧 ADR を superseded で残す | accepted | adr.md |
| ADR の運用 | [ADR-025](adr.md#adr-025-adr-に書くのは明確かつ横断の決定だけにし、局所の決定は書かない) | ADR に書くのは明確かつ横断の決定だけにし、局所の決定は書かない | accepted | adr.md |
| ADR の運用 | [ADR-026](adr.md#adr-026-旧基準で書かれた局所の-adr-は遡って削除し、id-は詰めない) | 旧基準で書かれた局所の ADR は遡って削除し、id は詰めない | accepted | adr.md |
| ADR の運用 | [ADR-027](adr.md#adr-027-retro-を消す前に、申し送りの未対応の作業をタスクメモへ移す) | RETRO を消す前に、申し送りの未対応の作業をタスクメモへ移す | accepted | adr.md |
| ADR の運用 | [ADR-028](adr.md#adr-028-申し送りの扱いがすべて決まるまで、削除スクリプトが-retro-を残す) | 申し送りの扱いがすべて決まるまで、削除スクリプトが RETRO を残す | accepted | adr.md |
| ADR の運用 | [ADR-029](adr.md#adr-029-pr-では、retro-を消す前にタスクメモだけをコミットしてプッシュする) | `pr` では、RETRO を消す前にタスクメモだけをコミットしてプッシュする | accepted | adr.md |
| ADR の運用 | [ADR-030](adr.md#adr-030-用語を改称しても-adr-の---source-行は変えない) | 用語を改称しても ADR の - source: 行は変えない | accepted | adr.md |
| ADR の運用 | [ADR-031](adr.md#adr-031-ichy-adr-は-commit-mode-によらず、自身の変更だけを最後に1コミットにする) | `ichy-adr` は commit-mode によらず、自身の変更だけを最後に1コミットにする | accepted | adr.md |
| ADR の運用 | [ADR-032](adr.md#adr-032-ichy-adr-のコミットには翻訳状態ファイルと前の実行の未コミットのメモを含め、git-が受け付けないパスを除く) | `ichy-adr` のコミットには翻訳状態ファイルと前の実行の未コミットのメモを含め、git が受け付けないパスを除く | accepted | adr.md |
| arena | [ADR-001](arena.md#adr-001-統合役（graft）は主作業ツリーで動かし、候補の-worktree-とブランチは常に消す) | 統合役（graft）は主作業ツリーで動かし、候補の worktree とブランチは常に消す | accepted | arena.md |
| arena | [ADR-002](arena.md#adr-002-arena-の-judge-は親と別ベンダーに限り、満たせないホスト（claude-code）では-arena-を起動しない) | arena の judge は親と別ベンダーに限り、満たせないホスト（Claude Code）では arena を起動しない | superseded | arena.md |
| arena | [ADR-003](arena.md#adr-003-frame（ルーブリック作成）を候補の実装より前に置く) | Frame（ルーブリック作成）を候補の実装より前に置く | accepted | arena.md |
| arena | [ADR-004](arena.md#adr-004-arena-は「始める前に止まる」「壊れた候補を先へ渡さない」「候補のコミットを取りこぼさない」を-arenash-側で機械的に守る) | arena は「始める前に止まる」「壊れた候補を先へ渡さない」「候補のコミットを取りこぼさない」を arena.sh 側で機械的に守る | superseded | arena.md |
| arena | [ADR-005](arena.md#adr-005-cursor-の-arena-手順は-skillmd-ではなく-hostsmd（sharedhostsmd）に置く) | Cursor の arena 手順は SKILL.md ではなく HOSTS.md（shared/hosts.md）に置く | accepted | arena.md |
| arena | [ADR-006](arena.md#adr-006-cursor-の候補が主作業ツリーを書き換えていないことを、状態の文字列だけでなく差分のハッシュでも確かめる) | Cursor の候補が主作業ツリーを書き換えていないことを、状態の文字列だけでなく差分のハッシュでも確かめる | accepted | arena.md |
| arena | [ADR-007](arena.md#adr-007-arena-の-cursor-judge-は-pdm-設定ではなく開始時スナップショットの-baseline-を親にする) | arena の Cursor judge は pdm 設定ではなく開始時スナップショットの baseline を親にする | accepted | arena.md |
| arena | [ADR-008](arena.md#adr-008-arena-の-judge-は---judge-で1件だけ渡し、スクリプトは検査だけをする) | arena の judge は `--judge` で1件だけ渡し、スクリプトは検査だけをする | accepted | arena.md |
| arena | [ADR-009](arena.md#adr-009-arena-は、使える候補が2件以上あれば、一部が失敗しても-judge-と統合に進む) | arena は、使える候補が2件以上あれば、一部が失敗しても judge と統合に進む | accepted | arena.md |
| arena | [ADR-010](arena.md#adr-010-候補の失敗は-status-と別のファイル-cnfailed-に記録し、一度書いたら読み直さない) | 候補の失敗は `status` と別のファイル `c<n>.failed` に記録し、一度書いたら読み直さない | accepted | arena.md |
| 夜間の無人実行（ichy-durable） | [ADR-001](autonomous.md#adr-001-夜間ランナーは試行ごとに新しい-pdm-のプロセスを起動し、再開の対象をパスで名指しする) | 夜間ランナーは試行ごとに新しい PdM のプロセスを起動し、再開の対象をパスで名指しする | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-002](autonomous.md#adr-002-対話のスキル-ichy-autonomous-は差分だけを書く薄いものにし、ループの入口は-ichy-durable-にまとめる) | 対話のスキル ichy-autonomous は差分だけを書く薄いものにし、ループの入口は ichy-durable にまとめる | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-003](autonomous.md#adr-003-タスクの完了は「セッションのファイルが無く、pdm-が-0-で終わった」ときだけとし、確認できなければ止める) | タスクの完了は「セッションのファイルが無く、PdM が 0 で終わった」ときだけとし、確認できなければ止める | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-004](autonomous.md#adr-004-利用上限は「当たった証拠」と「待つ時刻」を別の情報源から取る) | 利用上限は「当たった証拠」と「待つ時刻」を別の情報源から取る | superseded | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-005](autonomous.md#adr-005-従量課金には黙って移らず、移るのは利用者が指定した時刻より後の試行だけにする) | 従量課金には黙って移らず、移るのは利用者が指定した時刻より後の試行だけにする | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-006](autonomous.md#adr-006-質問で止まったタスクの変更は-stash-に退避し、作業ツリーが綺麗だと確かめられたときだけ次へ進む) | 質問で止まったタスクの変更は stash に退避し、作業ツリーが綺麗だと確かめられたときだけ次へ進む | superseded | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-007](autonomous.md#adr-007-退避した変更は、一時ディレクトリの試しが通ったときだけ戻し、失敗しても戻す処理をしない) | 退避した変更は、一時ディレクトリの試しが通ったときだけ戻し、失敗しても戻す処理をしない | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-008](autonomous.md#adr-008-起動し直したときは、最後に作業ツリーを使ったタスクを-runnerlog-から決め、別のタスクなら始めない) | 起動し直したときは、最後に作業ツリーを使ったタスクを runner.log から決め、別のタスクなら始めない | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-009](autonomous.md#adr-009-前のフェーズが-park-されたら後のフェーズを保留にし、park-か保留が残ったランは-exit-8-で終える) | 前のフェーズが park されたら後のフェーズを保留にし、park か保留が残ったランは exit 8 で終える | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-010](autonomous.md#adr-010-進捗はイベント行と実行中の1行更新の両方で見せる) | 進捗はイベント行と実行中の1行更新の両方で見せる | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-011](autonomous.md#adr-011-進捗は既定で表示し、--no-progress-で止める) | 進捗は既定で表示し、--no-progress で止める | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-012](autonomous.md#adr-012-表示の失敗ではランナーを止めない) | 表示の失敗ではランナーを止めない | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-013](autonomous.md#adr-013-状態行は題名だけを表示幅で切り、端末幅に収める) | 状態行は題名だけを表示幅で切り、端末幅に収める | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-014](autonomous.md#adr-014-総経過時間は進捗の各行・終了行・summarytxt-の-elapsed-行に出す) | 総経過時間は進捗の各行・終了行・summary.txt の elapsed: 行に出す | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-015](autonomous.md#adr-015-ichy-autonomous-で選び直したときは、そのタスクだけを対象から外す) | ichy-autonomous で選び直したときは、そのタスクだけを対象から外す | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-016](autonomous.md#adr-016-子の工程とモデルは、試行ごとのタイトル状態ファイルと-pdm-のスナップショットから読む) | 子の工程とモデルは、試行ごとのタイトル状態ファイルと PdM のスナップショットから読む | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-017](autonomous.md#adr-017-spec-工程は、dispatchsh-がタイトル状態ファイルの4行目に書く-role-で区別する) | `spec` 工程は、`dispatch.sh` がタイトル状態ファイルの4行目に書く role で区別する | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-018](autonomous.md#adr-018-待ちの方法を-bash-の版で分け、bash-4-以降は固定-fd-の-read--t、bash-32-は-python3-で待つ) | 待ちの方法を bash の版で分け、bash 4 以降は固定 fd の read -t、bash 3.2 は python3 で待つ | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-019](autonomous.md#adr-019-read--t-の間は信号を記録だけにし、read-を抜けてから処理する) | read -t の間は信号を記録だけにし、read を抜けてから処理する | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-020](autonomous.md#adr-020-pi-を待つ間に毎回通る処理では、bash-32-がシグナルを失う書き方を使わない) | pi を待つ間に毎回通る処理では、bash 3.2 がシグナルを失う書き方を使わない | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-021](autonomous.md#adr-021-途中で捨てられた終了処理は、待ちのループでやり直す) | 途中で捨てられた終了処理は、待ちのループでやり直す | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-022](autonomous.md#adr-022-bash-52-の-trap-の不具合は避けず、exit-trap-の異常終了の後始末で対処する) | bash 5.2 の trap の不具合は避けず、EXIT trap の異常終了の後始末で対処する | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-023](autonomous.md#adr-023-異常終了の終了コードは-130--143-に直さず、元の値を保つ) | 異常終了の終了コードは 130 / 143 に直さず、元の値を保つ | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-024](autonomous.md#adr-024-hup-と-pipe-は-exit-129--141-の-trap-を張り、記録する値を実際の終了コードに合わせる) | HUP と PIPE は exit 129 / 141 の trap を張り、記録する値を実際の終了コードに合わせる | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-025](autonomous.md#adr-025-park-の-save-は、起動時の-gitignore-の自動コミット1つ分の-head-の前進を許す) | park の save は、起動時の .gitignore の自動コミット1つ分の HEAD の前進を許す | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-026](autonomous.md#adr-026-「自動コミット」はコミットの中身で判定し、件名は見ない) | 「自動コミット」はコミットの中身で判定し、件名は見ない | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-027](autonomous.md#adr-027-queue-の準備は端末の対話だけが行い、全フェーズを-ready-にして番号順に入れる) | queue の準備は端末の対話だけが行い、全フェーズを `ready` にして番号順に入れる | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-028](autonomous.md#adr-028-ichy-autonomous-の差分は、ichy-mode-のどの項を置き換えるかを明示する) | `ichy-autonomous` の差分は、`ichy-mode` のどの項を置き換えるかを明示する | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-029](autonomous.md#adr-029-回帰で止まり再-fix-が使用済みのときは、再レビューから-queue-へ進む手順を案内する) | 回帰で止まり再 fix が使用済みのときは、再レビューから queue へ進む手順を案内する | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-030](autonomous.md#adr-030-残りのタスクを先に進める案内は、止まったタスクの変更を-park-worktreesh-save-で退避してから再開する形にする) | 残りのタスクを先に進める案内は、止まったタスクの変更を park-worktree.sh save で退避してから再開する形にする | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-031](autonomous.md#adr-031-止まったタスクは既定で退避して次へ進み、次のタスクも止まる原因のときだけ全体を止める) | 止まったタスクは既定で退避して次へ進み、次のタスクも止まる原因のときだけ全体を止める | accepted | autonomous.md |
| 夜間の無人実行（ichy-durable） | [ADR-032](autonomous.md#adr-032-利用上限は証拠と時刻を別の情報源から取り、時刻が分からなければ-900-秒から倍々、最大-7200-秒で待つ) | 利用上限は証拠と時刻を別の情報源から取り、時刻が分からなければ 900 秒から倍々、最大 7200 秒で待つ | accepted | autonomous.md |
| セッション削除 | [ADR-001](cleanup.md#adr-001-セッションファイルの削除は-cleanup-だけが行う。ask-も-spec--review-と一緒に削除する) | セッションファイルの削除は cleanup だけが行う。ASK も SPEC / REVIEW と一緒に削除する | accepted | cleanup.md |
| セッション削除 | [ADR-002](cleanup.md#adr-002-3依頼の-cleanup-はそのセッションの-spec-か-review-の絶対パスを対象にする) | 3依頼の cleanup はそのセッションの SPEC か REVIEW の絶対パスを対象にする | accepted | cleanup.md |
| セッション削除 | [ADR-003](cleanup.md#adr-003-振り返り済みは-retro-の-slug-と-session_date-または-sessions-の開始日の一致で判定し、retro-の無いセッションは消さない) | 振り返り済みは RETRO の slug と session_date または sessions の開始日の一致で判定し、RETRO の無いセッションは消さない | accepted | cleanup.md |
| セッション削除 | [ADR-004](cleanup.md#adr-004-retro-の無いセッションを消す逃げ道フラグは作らない) | RETRO の無いセッションを消す逃げ道フラグは作らない | accepted | cleanup.md |
| セッション削除 | [ADR-005](cleanup.md#adr-005-retro-の新しさは見ない) | RETRO の新しさは見ない | accepted | cleanup.md |
| セッション削除 | [ADR-006](cleanup.md#adr-006-session_date-は-spec--review-の最古日付。ask-だけのセッションは最古の-ask-日付) | session_date は SPEC / REVIEW の最古日付。ASK だけのセッションは最古の ASK 日付 | accepted | cleanup.md |
| セッション削除 | [ADR-007](cleanup.md#adr-007-retro-ゲートは削除理由が決まる最後の分岐に置き、既存の-keep-理由を優先する) | RETRO ゲートは削除理由が決まる最後の分岐に置き、既存の KEEP 理由を優先する | accepted | cleanup.md |
| セッション削除 | [ADR-009](cleanup.md#adr-009-削除判定に-git-追跡を使わない) | 削除判定に git 追跡を使わない | superseded | cleanup.md |
| セッション削除 | [ADR-010](cleanup.md#adr-010---allow-tracked-はオプションごと削除し、6-skill-の保存先の一文を揃える) | --allow-tracked はオプションごと削除し、6 SKILL の保存先の一文を揃える | accepted | cleanup.md |
| セッション削除 | [ADR-011](cleanup.md#adr-011-cleanup-は---apply-で消した追跡ファイルの削除だけを自分で1コミットにする) | cleanup は --apply で消した追跡ファイルの削除だけを自分で1コミットにする | accepted | cleanup.md |
| セッション削除 | [ADR-012](cleanup.md#adr-012-削除コミットは-pathspec-限定の-git-commit----path-で行い、add--a--commit--a--git-rm-を使わない) | 削除コミットは pathspec 限定の git commit -- <path> で行い、add -A / commit -a / git rm を使わない | accepted | cleanup.md |
| セッション削除 | [ADR-013](cleanup.md#adr-013-コミット対象の追跡判定は-index-ではなく-head-基準にする) | コミット対象の追跡判定は index ではなく HEAD 基準にする | accepted | cleanup.md |
| セッション削除 | [ADR-014](cleanup.md#adr-014-コミット失敗時は削除を戻さず、stderr-1行と-exit-1-で知らせる。フックと署名は上書きしない) | コミット失敗時は削除を戻さず、stderr 1行と exit 1 で知らせる。フックと署名は上書きしない | accepted | cleanup.md |
| セッション削除 | [ADR-015](cleanup.md#adr-015-spec--review-があるセッションでも、同じ-slug-の-ask-が1件でも-done-でなければ-cleanup-はセッション全体を残す) | SPEC / REVIEW があるセッションでも、同じ slug の ASK が1件でも `done` でなければ cleanup はセッション全体を残す | accepted | cleanup.md |
| セッション削除 | [ADR-016](cleanup.md#adr-016-cleanup-に、ディレクトリ実行の対象を-slug-で絞る---slug-slug（繰り返し可）を足す) | cleanup に、ディレクトリ実行の対象を slug で絞る `--slug <slug>`（繰り返し可）を足す | accepted | cleanup.md |
| セッション削除 | [ADR-017](cleanup.md#adr-017-abandoned-の-ask-を持つセッションも消さず、解除手段を-cleanup-の-skillmd-に書く) | `abandoned` の ASK を持つセッションも消さず、解除手段を cleanup の SKILL.md に書く | superseded | cleanup.md |
| セッション削除 | [ADR-018](cleanup.md#adr-018-引用として読むのはラベルつき項目の「変更ファイル」「触ったファイル」とラベルの無い行に限り、ラベルは空白と注記を許す) | 引用として読むのはラベルつき項目の「変更ファイル」「触ったファイル」とラベルの無い行に限り、ラベルは空白と注記を許す | accepted | cleanup.md |
| セッション削除 | [ADR-019](cleanup.md#adr-019-retro-の開始日がずれているときは-no-retro-と分けて残し、cleanup-は-retro-を書き換えない) | RETRO の開始日がずれているときは `no RETRO` と分けて残し、cleanup は RETRO を書き換えない | accepted | cleanup.md |
| セッション削除 | [ADR-020](cleanup.md#adr-020-done-でない-ask-を持つ-slug-は残し、spec-も-review-も無い取りやめた-ask-だけは-retro-なしで消す) | `done` でない ASK を持つ slug は残し、SPEC も REVIEW も無い取りやめた ASK だけは RETRO なしで消す | accepted | cleanup.md |
| セッション削除 | [ADR-021](cleanup.md#adr-021-削除判定に-git-追跡を使わない。ただし取りやめた-ask-は-head-と一致するときだけ消す) | 削除判定に git 追跡を使わない。ただし取りやめた ASK は HEAD と一致するときだけ消す | accepted | cleanup.md |
| セッション削除 | [ADR-022](cleanup.md#adr-022-依頼なしの一覧の-解決済みを掃除して-は、cleanup-のドライランの出力で出すかどうかを決める) | 依頼なしの一覧の `解決済みを掃除して` は、cleanup のドライランの出力で出すかどうかを決める | accepted | cleanup.md |
| セッション削除 | [ADR-023](cleanup.md#adr-023-最新の-spec-が-ready-のセッションは、cleanup-が丸ごと残す) | 最新の SPEC が `ready` のセッションは、cleanup が丸ごと残す | superseded | cleanup.md |
| セッション削除 | [ADR-024](cleanup.md#adr-024-最新の-spec-が-ready-か-implementing-のセッションは-cleanup-が丸ごと残す) | 最新の SPEC が `ready` か `implementing` のセッションは cleanup が丸ごと残す | accepted | cleanup.md |
| README セッションの流れ図 | [ADR-001](diagram.md#adr-001-セッションの流れは-flowchart-lr-のサブエージェント遷移を1枚にする) | セッションの流れは flowchart LR のサブエージェント遷移を1枚にする | accepted | diagram.md |
| README セッションの流れ図 | [ADR-002](diagram.md#adr-002-ichy-review-は表示名が同じ状態を2つ置く) | ichy-review は表示名が同じ状態を2つ置く | accepted | diagram.md |
| README セッションの流れ図 | [ADR-004](diagram.md#adr-004-例外枝と、must-fix-が空で-fix-0回の-retro-経路は図に書かない) | 例外枝と、must-fix が空で fix 0回の retro 経路は図に書かない | accepted | diagram.md |
| README セッションの流れ図 | [ADR-007](diagram.md#adr-007-図の契約を変えるときは、同じ依頼で-adr-の-diagram-と索引も揃える) | 図の契約を変えるときは、同じ依頼で ADR の diagram と索引も揃える | accepted | diagram.md |
| README セッションの流れ図 | [ADR-008](diagram.md#adr-008-状態の表示名は閲覧側のラベル幅上限190に収まる長さにする) | 状態の表示名は閲覧側のラベル幅上限190に収まる長さにする | accepted | diagram.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-001](dispatch.md#adr-001-終端パターンは1ファイルだけが持ち、dispatch-は-fallback-設定時だけ-exit-5-を返す) | 終端パターンは1ファイルだけが持ち、dispatch は fallback 設定時だけ exit 5 を返す | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-002](dispatch.md#adr-002-利用上限の判定は-exit-5-かつ-dispatch-usage-limit-行あり) | 利用上限の判定は exit 5 かつ dispatch: usage limit 行あり | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-003](dispatch.md#adr-003-inherit-の解決値は、明示指定なしの再起動で-dispatch-が実際に解決する値) | inherit の解決値は、明示指定なしの再起動で dispatch が実際に解決する値 | superseded | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-004](dispatch.md#adr-004---failed--が空なら解決値を失敗モデルとして扱う) | --failed-* が空なら解決値を失敗モデルとして扱う | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-005](dispatch.md#adr-005-価格はローカル-json-の-costoutput-を読み、0-をコードに埋めない) | 価格はローカル JSON の cost.output を読み、0 をコードに埋めない | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-006](dispatch.md#adr-006-同じ-provider-の-base-id-が同じ候補は変種として飛ばす) | 同じ provider の base id が同じ候補は変種として飛ばす | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-007](dispatch.md#adr-007-dispatch-は起動時に自分をスナップショットして-exec-する) | dispatch は起動時に自分をスナップショットして exec する | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-008](dispatch.md#adr-008-v1-の利用上限検出と代替列は-pi-だけ) | v1 の利用上限検出と代替列は pi だけ | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-010](dispatch.md#adr-010-非同期のサブエージェント起動は-arena-専用にせず-dispatchsh-の---async-として持つ) | 非同期のサブエージェント起動は arena 専用にせず dispatch.sh の `--async` として持つ | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-011](dispatch.md#adr-011-サブスクのレート上限は-failed-provider-が-subscription-のときだけ終端) | サブスクのレート上限は failed provider が subscription のときだけ終端 | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-012](dispatch.md#adr-012-agentsmd-は内部ワーカーとし、skillmd-は親が渡すリポジトリ内の絶対パスだけを読む) | agents/*.md は内部ワーカーとし、SKILL.md は親が渡すリポジトリ内の絶対パスだけを読む | superseded | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-013](dispatch.md#adr-013-利用上限の代替は同じ一覧から失敗したモデルを除いて選び直し、最後に親を継承する) | 利用上限の代替は同じ一覧から失敗したモデルを除いて選び直し、最後に親を継承する | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-014](dispatch.md#adr-014-利用上限の状態ファイルは起動列の単位で扱い、開始前と終了後に必ず消す) | 利用上限の状態ファイルは起動列の単位で扱い、開始前と終了後に必ず消す | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-015](dispatch.md#adr-015-接続の中断と一時的なレート制限を-exit-6-で返し、他のプロバイダで続行する) | 接続の中断と一時的なレート制限を exit 6 で返し、他のプロバイダで続行する | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-016](dispatch.md#adr-016-中断後の選出は、失敗したプロバイダを外し、価格を比べない) | 中断後の選出は、失敗したプロバイダを外し、価格を比べない | superseded | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-017](dispatch.md#adr-017-途中の変更は取り消さず、次のサブエージェントが続きから進める) | 途中の変更は取り消さず、次のサブエージェントが続きから進める | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-018](dispatch.md#adr-018-サブエージェント定義は配布せず、組み込みの汎用の種別に-skillmd-の絶対パスを読ませて起動する) | サブエージェント定義は配布せず、組み込みの汎用の種別に SKILL.md の絶対パスを読ませて起動する | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-019](dispatch.md#adr-019-claude-code-のネスト禁止は、タスク文の指示だけで担保する) | Claude Code のネスト禁止は、タスク文の指示だけで担保する | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-020](dispatch.md#adr-020-タイトル状態ファイルの書き込み中の-intterm-は記録だけにし、登録後に後始末して-143-で終わる) | タイトル状態ファイルの書き込み中の INT/TERM は記録だけにし、登録後に後始末して 143 で終わる | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-021](dispatch.md#adr-021-タイトル状態の一時パスに何かあれば開かず、警告して続ける) | タイトル状態の一時パスに何かあれば開かず、警告して続ける | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-022](dispatch.md#adr-022-代替は、条件を満たす候補を集めてから、課金種別と単価で選ぶ) | 代替は、条件を満たす候補を集めてから、課金種別と単価で選ぶ | accepted | dispatch.md |
| サブエージェントの起動と利用上限時の代替モデル | [ADR-023](dispatch.md#adr-023-接続中断の代替では、単価の無い候補を外さず、単価のある候補の後に置く) | 接続中断の代替では、単価の無い候補を外さず、単価のある候補の後に置く | accepted | dispatch.md |
| サブエージェント起動時のエフォート | [ADR-001](effort.md#adr-001-保存されたエフォートはサブエージェント起動の既定であり、固定ではない) | 保存されたエフォートはサブエージェント起動の既定であり、固定ではない | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-002](effort.md#adr-002-判断は親、slug-の置換はスクリプトに分ける) | 判断は親、slug の置換はスクリプトに分ける | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-003](effort.md#adr-003-level-は8語との完全一致だけを通す) | level は8語との完全一致だけを通す | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-004](effort.md#adr-004-置換できないときは何もしない) | 置換できないときは何もしない | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-005](effort.md#adr-005-親が選ぶエフォートの上限は-high) | 親が選ぶエフォートの上限は high | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-006](effort.md#adr-006-サブエージェントの起動ごとに、ロールのプールから難易度でモデルを選ぶ（3ホスト共通）) | サブエージェントの起動ごとに、ロールのプールから難易度でモデルを選ぶ（3ホスト共通） | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-007](effort.md#adr-007-課金種別は推定してスクリプトが返し、サブスク優先の判断材料にする) | 課金種別は推定してスクリプトが返し、サブスク優先の判断材料にする | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-008](effort.md#adr-008-プールの選択はサブスク優先とし、強さの比較は親の判断に残す（3ホスト共通）) | プールの選択はサブスク優先とし、強さの比較は親の判断に残す（3ホスト共通） | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-009](effort.md#adr-009-arena-の候補と利用上限の代替列にもサブスク優先を適用する) | arena の候補と利用上限の代替列にもサブスク優先を適用する | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-010](effort.md#adr-010-強さは3水準の相対ラベルを-pdm-が起動ごとに付け、順序表を持たない) | 強さは3水準の相対ラベルを PdM が起動ごとに付け、順序表を持たない | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-011](effort.md#adr-011-強さの幅は-pi-のロール別-minmax-2フィールドに保存する) | 強さの幅は [pi] のロール別 min/max 2フィールドに保存する | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-012](effort.md#adr-012-強さの幅は-arena-では補助スクリプトの出力を---pick-に渡す) | 強さの幅は arena では補助スクリプトの出力を --pick に渡す | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-013](effort.md#adr-013-範囲内で採れる候補が無ければ基準点に最も近い範囲外の候補で起動を続ける) | 範囲内で採れる候補が無ければ基準点に最も近い範囲外の候補で起動を続ける | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-014](effort.md#adr-014-基準モデルは実行中のセッションモデル、設定の-pdm-値、適用しないの順で取る) | 基準モデルは実行中のセッションモデル、設定の pdm 値、適用しないの順で取る | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-015](effort.md#adr-015-pdm-基準は-ichy-mode-の実行ごとに開始時のモデルとエフォートを-capture-して固定する) | PdM 基準は ichy-mode の実行ごとに開始時のモデルとエフォートを capture して固定する | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-016](effort.md#adr-016-pdm-のエフォートは基準点として記録・表示するだけで、幅の判定に使わない) | PdM のエフォートは基準点として記録・表示するだけで、幅の判定に使わない | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-017](effort.md#adr-017-基準の取得に-modelsconf-の-pdm-値や実行中の-env-を使わず、スナップショットが無ければ-applyno) | 基準の取得に models.conf の pdm 値や実行中の env を使わず、スナップショットが無ければ apply=no | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-018](effort.md#adr-018-セッション-id-の無いホストでは-snapshot-のパスを呼び出しごとに-ichy_mode_pdm_baseline_file-で前置する) | セッション ID の無いホストでは snapshot のパスを呼び出しごとに ICHY_MODE_PDM_BASELINE_FILE で前置する | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-019](effort.md#adr-019-cursor-の-capture-は-title-hook-の状態ファイルの-model-を基準にする) | Cursor の capture は title hook の状態ファイルの model を基準にする | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-020](effort.md#adr-020-強さの幅はロールごとに固定し、サブエージェントのエフォートの既定は-pdm-の開始時エフォートにする) | 強さの幅はロールごとに固定し、サブエージェントのエフォートの既定は PdM の開始時エフォートにする | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-021](effort.md#adr-021-arena-の候補は-implementer-の幅の内側だけにし、足りなければ起動しない) | arena の候補は implementer の幅の内側だけにし、足りなければ起動しない | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-022](effort.md#adr-022-回帰の再-fix-に限り-implementer-の強さの幅を使わず、pdm-より強いモデルも選べる) | 回帰の再 fix に限り implementer の強さの幅を使わず、PdM より強いモデルも選べる | superseded | effort.md |
| サブエージェント起動時のエフォート | [ADR-023](effort.md#adr-023-回帰の再-fix-のモデルは通常-implementer-の幅で選び、強いと判断するときだけ幅を外す) | 回帰の再 fix のモデルは通常 implementer の幅で選び、強いと判断するときだけ幅を外す | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-024](effort.md#adr-024-spec--execute--review-のモデルとエフォートは、初回レビューで-must-fix-が空になることを目指して選ぶ) | `spec` / `execute` / `review` のモデルとエフォートは、初回レビューで must-fix が空になることを目指して選ぶ | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-025](effort.md#adr-025-一覧の並び順を、優先順位にも探索順にも使わない) | 一覧の並び順を、優先順位にも探索順にも使わない | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-026](effort.md#adr-026-エフォート上限は-modelsconf-の-max_effort-で設定し、既定は-high) | エフォート上限は models.conf の max_effort で設定し、既定は high | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-027](effort.md#adr-027-エフォート上限はサブエージェント起動と継承値にだけ適用し、pdm-自身のエフォートには適用しない) | エフォート上限はサブエージェント起動と継承値にだけ適用し、PdM 自身のエフォートには適用しない | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-028](effort.md#adr-028-不正な-max_effort-は-get-が-exit-2-で表面化し、起動スクリプトは-high-で継続する) | 不正な max_effort は get が exit 2 で表面化し、起動スクリプトは high で継続する | accepted | effort.md |
| サブエージェント起動時のエフォート | [ADR-029](effort.md#adr-029-上限の切り詰めは由来を問わず最終値に1回適用し、off-と-none-は段を渡さない) | 上限の切り詰めは由来を問わず最終値に1回適用し、off と none は段を渡さない | accepted | effort.md |
| セッション進行と retro / cleanup | [ADR-001](ichy-mode.md#adr-001-ループを空で抜けたら-retro-を1回、retro-の実在を確認して-cleanup---apply) | ループを空で抜けたら retro を1回、RETRO の実在を確認して cleanup --apply | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-002](ichy-mode.md#adr-002-must-fix-残・question-残・ループに入らない経路では-retro-しない) | must-fix 残・question 残・ループに入らない経路では retro しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-003](ichy-mode.md#adr-003-retro-に渡すのはそのセッションの最新-review-の絶対パスだけ) | retro に渡すのはそのセッションの最新 REVIEW の絶対パスだけ | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-004](ichy-mode.md#adr-004-実装しては仕様作成と初回実装を終えてから-review-に入る) | 実装しては仕様作成と初回実装を終えてから review に入る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-005](ichy-mode.md#adr-005-席を外せる一言は意味だけをスキルに書き、文言は固定しない) | 席を外せる一言は意味だけをスキルに書き、文言は固定しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-006](ichy-mode.md#adr-006-席を外せる一言の判定は「そのセッションで最初にサブエージェントを起動する直前の1回」に一本化する) | 席を外せる一言の判定は「そのセッションで最初にサブエージェントを起動する直前の1回」に一本化する | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-007](ichy-mode.md#adr-007-席を外せる一言を出さない経路は判定より優先する明示の例外とし、範囲を最初のサブエージェントより後に限る) | 席を外せる一言を出さない経路は判定より優先する明示の例外とし、範囲を最初のサブエージェントより後に限る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-008](ichy-mode.md#adr-008-席を外せる一言の条件の正は専用の節だけにし、ほかの箇所は節を指す) | 席を外せる一言の条件の正は専用の節だけにし、ほかの箇所は節を指す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-009](ichy-mode.md#adr-009-席を外せる一文は12行報告に足さず、報告テンプレートは行として固定する) | 席を外せる一文は12行報告に足さず、報告テンプレートは行として固定する | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-010](ichy-mode.md#adr-010-起動直前のそのステップは、効率的なら確認せず-pdm-が自分でやってよい) | 起動直前のそのステップは、効率的なら確認せず PdM が自分でやってよい | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-011](ichy-mode.md#adr-011-自分でやるかの軽重の見方はエフォート判断と同じにし、段の表は作らない) | 自分でやるかの軽重の見方はエフォート判断と同じにし、段の表は作らない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-012](ichy-mode.md#adr-012-自分でやるときもサブエージェントの成果物と完了条件に従い、セッショントーク・代行禁止・ループ条件は動かさない) | 自分でやるときもサブエージェントの成果物と完了条件に従い、セッショントーク・代行禁止・ループ条件は動かさない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-013](ichy-mode.md#adr-013-成果物を書かない禁止は、セッショントークのあいだだけに掛ける) | 成果物を書かない禁止は、セッショントークのあいだだけに掛ける | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-014](ichy-mode.md#adr-014-自分でやるときもコミットせず、完了にコミットが含まれるステップはサブエージェントに渡す) | 自分でやるときもコミットせず、完了にコミットが含まれるステップはサブエージェントに渡す | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-016](ichy-mode.md#adr-016-cleanup-の削除コミットは-commit-modesh-が-none-でも行い、サブエージェントへの制約に例外として明記する) | cleanup の削除コミットは commit-mode.sh が none でも行い、サブエージェントへの制約に例外として明記する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-017](ichy-mode.md#adr-017-別セッションの未コミット差分は範囲外とし、変更も評価もしない) | 別セッションの未コミット差分は範囲外とし、変更も評価もしない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-018](ichy-mode.md#adr-018-1周で解消するのは-must-fix-だけにし、low-と-info-は持ち越す) | 1周で解消するのは must-fix だけにし、low と info は持ち越す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-019](ichy-mode.md#adr-019-依頼なし起動の一覧に足す選択肢の名前は-振り返り-とし、掃除は名前に書かずに実行する) | 依頼なし起動の一覧に足す選択肢の名前は `振り返り` とし、掃除は名前に書かずに実行する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-020](ichy-mode.md#adr-020-振り返り-は振り返り対象が1件以上あるときだけ、各一覧の末尾に既存番号の続きで出す) | `振り返り` は振り返り対象が1件以上あるときだけ、各一覧の末尾に既存番号の続きで出す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-021](ichy-mode.md#adr-021-対象判定に新しいフラグやスクリプトを足さず、既存の-list-retro-targetssh-の出力だけを使う) | 対象判定に新しいフラグやスクリプトを足さず、既存の `list-retro-targets.sh` の出力だけを使う | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-022](ichy-mode.md#adr-022-振り返り-は-retro-の保存を確認したら、ユーザに確認せず-cleanup---apply-まで進める) | `振り返り` は RETRO の保存を確認したら、ユーザに確認せず `cleanup --apply` まで進める | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-023](ichy-mode.md#adr-023-busy-と-choose-でも、振り返り-を選んだときだけ「サブエージェントを起動しない」規則の例外としてサブエージェントを起動する) | `busy` と `choose` でも、`振り返り` を選んだときだけ「サブエージェントを起動しない」規則の例外としてサブエージェントを起動する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-024](ichy-mode.md#adr-024-振り返り-の-retro-に渡すタイトルは-振り返り-で固定し、slug-は取得しない) | `振り返り` の retro に渡すタイトルは `振り返り` で固定し、slug は取得しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-025](ichy-mode.md#adr-025-振り返り-の削除範囲は、今回-retro-を作成（created）または追記（appended）したタイトルだけにし、--slug-で渡す) | `振り返り` の削除範囲は、今回 RETRO を作成（created）または追記（appended）したタイトルだけにし、`--slug` で渡す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-026](ichy-mode.md#adr-026-振り返り-では席を外せる一言を出さない) | `振り返り` では席を外せる一言を出さない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-027](ichy-mode.md#adr-027-choose-で自由記述が-振り返り-と完全一致するときは、行の再選択より依頼を優先する) | `choose` で自由記述が `振り返り` と完全一致するときは、行の再選択より依頼を優先する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-028](ichy-mode.md#adr-028-番号付きの選択肢は、pdm-がユーザに選択肢付きで聞く場面すべてに適用する) | 番号付きの選択肢は、PdM がユーザに選択肢付きで聞く場面すべてに適用する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-029](ichy-mode.md#adr-029-回答は番号を基本にし、自由記述も受ける。依頼が無いときの自由記述はユーザの新しい依頼として受ける) | 回答は番号を基本にし、自由記述も受ける。依頼が無いときの自由記述はユーザの新しい依頼として受ける | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-030](ichy-mode.md#adr-030-依頼が無いときの一覧はセッションの状態で出し分け、no-open-session-では定型の選択肢を出さない) | 依頼が無いときの一覧はセッションの状態で出し分け、`no open session` では定型の選択肢を出さない | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-031](ichy-mode.md#adr-031-表示は3ホスト共通のテキストの番号付き箇条書きとし、ホスト差分にしない) | 表示は3ホスト共通のテキストの番号付き箇条書きとし、ホスト差分にしない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-032](ichy-mode.md#adr-032-ichy-mode-の周回の打ち切りを原因ベースにし、fix-由来の回帰を検出した周で止めて人へ返す) | ichy-mode の周回の打ち切りを原因ベースにし、fix 由来の回帰を検出した周で止めて人へ返す | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-033](ichy-mode.md#adr-033-実装を2段階に分け、第1段（プール、regression-分類、打ち切り）を先に閉じる) | 実装を2段階に分け、第1段（プール、regression 分類、打ち切り）を先に閉じる | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-034](ichy-mode.md#adr-034-in-progress-の-ask-の列挙は専用スクリプトに分け、セッション一覧のスクリプトには混ぜない) | in-progress の ASK の列挙は専用スクリプトに分け、セッション一覧のスクリプトには混ぜない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-035](ichy-mode.md#adr-035-ask-の行を選んだときは、どの状態でもその-slug-の-claim-を取得する) | ASK の行を選んだときは、どの状態でもその slug の claim を取得する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-036](ichy-mode.md#adr-036-ask-の行は番号でだけ選ぶ。同じ-slug-の行はまとめない) | ASK の行は番号でだけ選ぶ。同じ slug の行はまとめない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-037](ichy-mode.md#adr-037-回答済みのタスクメモを選んだら、その-ask-を-done-にして-判断-に渡す) | 回答済みのタスクメモを選んだら、その ASK を done にして `判断:` に渡す | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-038](ichy-mode.md#adr-038-振り返り-で-skipped-になったタイトルと-ask-not-done-で残ったタイトルは消さず、報告の残タスクに挙げる) | `振り返り` で skipped になったタイトルと `ASK not done` で残ったタイトルは消さず、報告の残タスクに挙げる | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-039](ichy-mode.md#adr-039-依頼なし一覧の-resume-は未完了セッション全件を並べ、定型の-実装して--仕様だけ先に-を出さない) | 依頼なし一覧の `resume` は未完了セッション全件を並べ、定型の `実装して` / `仕様だけ先に` を出さない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-040](ichy-mode.md#adr-040-一覧の-dirty--clean-は-pick-resume-sessionsh-と同じ規則を共有ライブラリで付ける) | 一覧の dirty / clean は `pick-resume-session.sh` と同じ規則を共有ライブラリで付ける | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-041](ichy-mode.md#adr-041-コミットモードに-resolved-を足し、残0件のセッション完了でコミットする) | コミットモードに `resolved` を足し、残0件のセッション完了でコミットする | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-042](ichy-mode.md#adr-042-残0件のセッション完了のコミットは-pdm-自身が1回だけ行う) | 残0件のセッション完了のコミットは PdM 自身が1回だけ行う | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-043](ichy-mode.md#adr-043-完了コミットの対象は、セッションが引用する-in-と-retro-と-adr-に限り、実装が無いときはコミットしない) | 完了コミットの対象は、セッションが引用する `in` と RETRO と ADR に限り、実装が無いときはコミットしない | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-044](ichy-mode.md#adr-044-完了コミットの対象に、別セッションへ引き継ぐ-ask（タスクメモと残りのフェーズ）を加える) | 完了コミットの対象に、別セッションへ引き継ぐ ASK（タスクメモと残りのフェーズ）を加える | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-045](ichy-mode.md#adr-045-席を外せる一言の判定は「そのセッションで最初に自律走行に入る直前の1回」にする) | 席を外せる一言の判定は「そのセッションで最初に自律走行に入る直前の1回」にする | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-046](ichy-mode.md#adr-046-決定的に決まる判断は、文章ではなくスクリプトの機械可読な出力を正本にする) | 決定的に決まる判断は、文章ではなくスクリプトの機械可読な出力を正本にする | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-047](ichy-mode.md#adr-047-依頼なし一覧の行と番号は-request-menush-だけが持ち、回答は提示した時点の一覧で解決する) | 依頼なし一覧の行と番号は `request-menu.sh` だけが持ち、回答は提示した時点の一覧で解決する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-048](ichy-mode.md#adr-048-依頼なし一覧の-adrにまとめる-は、pdm-が-ichy-adr-をインラインで実行し、ワーカーの役割を増やさない) | 依頼なし一覧の `ADRにまとめる` は、PdM が `ichy-adr` をインラインで実行し、ワーカーの役割を増やさない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-049](ichy-mode.md#adr-049-ヒアリングを終えて実装を待つ-ask-は-ready-とし、spec-を作った時点で-done-にする) | ヒアリングを終えて実装を待つ ASK は `ready` とし、SPEC を作った時点で `done` にする | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-050](ichy-mode.md#adr-050-skillmd-の規則は、正本の節を1つ決めて全文を書き、ほかの箇所はその節を指す) | SKILL.md の規則は、正本の節を1つ決めて全文を書き、ほかの箇所はその節を指す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-051](ichy-mode.md#adr-051-大きな要件は、フェーズごとに別の題名の-ask-に分け、1セッションで1フェーズだけを進める) | 大きな要件は、フェーズごとに別の題名の ASK に分け、1セッションで1フェーズだけを進める | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-052](ichy-mode.md#adr-052-フェーズのセッションは、最新の-spec-が-implemented-でなければ蒸留と掃除に進まない) | フェーズのセッションは、最新の SPEC が `implemented` でなければ蒸留と掃除に進まない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-053](ichy-mode.md#adr-053-pr-では、最初のサブエージェントが着手の前に全フェーズの-ask-をプッシュし、リモートの同じ内容で確かめる) | `pr` では、最初のサブエージェントが着手の前に全フェーズの ASK をプッシュし、リモートの同じ内容で確かめる | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-054](ichy-mode.md#adr-054-refs-は対応内容のコミットの件名の末尾にだけ付け、番号は-ask-の前提に残す) | refs は対応内容のコミットの件名の末尾にだけ付け、番号は ASK の前提に残す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-055](ichy-mode.md#adr-055-issue-の実在は依頼を受けた時点で確かめ、確かめられないときは「未確認」として続ける) | Issue の実在は依頼を受けた時点で確かめ、確かめられないときは「未確認」として続ける | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-056](ichy-mode.md#adr-056-消した対象の位置を範囲外のものが占めるときだけ、一時-index-で完了コミットを作る) | 消した対象の位置を範囲外のものが占めるときだけ、一時 index で完了コミットを作る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-057](ichy-mode.md#adr-057-並行する他のセッションやユーザの作業は、報告で問題として扱わない) | 並行する他のセッションやユーザの作業は、報告で問題として扱わない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-058](ichy-mode.md#adr-058-fix-由来の回帰では、直前の-fix-より強いモデルの再-fix-を1回試し、残れば-arena、それでも残れば人へ返す) | fix 由来の回帰では、直前の fix より強いモデルの再 fix を1回試し、残れば arena、それでも残れば人へ返す | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-059](ichy-mode.md#adr-059-fix-のモデルと再-fix-の使用済みは-review-のフロントマターに残し、再-fix-は起動前に記録する) | fix のモデルと再 fix の使用済みは REVIEW のフロントマターに残し、再 fix は起動前に記録する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-060](ichy-mode.md#adr-060-再-fix-の1回はループごとに数え、fix-の最大3周には数えない) | 再 fix の1回はループごとに数え、fix の最大3周には数えない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-061](ichy-mode.md#adr-061-タスクメモの質問に「別のタスクを選び直す」を足し、打ち切らずにタスク選択へ戻す) | タスクメモの質問に「別のタスクを選び直す」を足し、打ち切らずにタスク選択へ戻す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-062](ichy-mode.md#adr-062-完了コミットに自動で入れる-claim-の変更は削除だけにする) | 完了コミットに自動で入れる claim の変更は削除だけにする | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-063](ichy-mode.md#adr-063-完了報告のコミットの有無を独立した-コミット-の行にし、報告テンプレートを10行で固定する) | 完了報告のコミットの有無を独立した `コミット` の行にし、報告テンプレートを10行で固定する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-064](ichy-mode.md#adr-064-書き終えていない-review-を未完了として扱い、再開は既存の規則に合流させる) | 書き終えていない REVIEW を未完了として扱い、再開は既存の規則に合流させる | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-065](ichy-mode.md#adr-065-review-を書き終えたかは-written-で表し、印の無いものは従来の条件で判定する) | REVIEW を書き終えたかは `written` で表し、印の無いものは従来の条件で判定する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-066](ichy-mode.md#adr-066-written-yes-は-finish-reviewsh-だけが書く) | `written: yes` は `finish-review.sh` だけが書く | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-067](ichy-mode.md#adr-067-席を外せる一言は、開始の合図を実行してから、そのセッションで最初に自律走行に入る直前に1回出す) | 席を外せる一言は、開始の合図を実行してから、そのセッションで最初に自律走行に入る直前に1回出す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-068](ichy-mode.md#adr-068-完了コミットの対象から-ichy-adr-の成果物を外し、残りのフェーズの-ask-は含める) | 完了コミットの対象から `ichy-adr` の成果物を外し、残りのフェーズの ASK は含める | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-069](ichy-mode.md#adr-069-フェーズの-ask-が無いセッションでも、最新の-spec-が-ready-なら蒸留と掃除に進まない) | フェーズの ASK が無いセッションでも、最新の SPEC が `ready` なら蒸留と掃除に進まない | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-070](ichy-mode.md#adr-070-残った-ready-の-spec-には、題名を指定した-実装して-から戻る) | 残った `ready` の SPEC には、題名を指定した `実装して` から戻る | superseded | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-071](ichy-mode.md#adr-071-fix-由来の回帰の再-fix-は強いモデルを必須にせず、直せる見込みがあれば1回試す) | fix 由来の回帰の再 fix は強いモデルを必須にせず、直せる見込みがあれば1回試す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-072](ichy-mode.md#adr-072-解決済みの-implementing-の-spec-は、題名指定の実装してから実装のみで続け、蒸留と掃除に進まない) | 解決済みの `implementing` の SPEC は、題名指定の実装してから実装のみで続け、蒸留と掃除に進まない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-073](ichy-mode.md#adr-073-作業の要約を添える規則の正本は-ichy-mode-のセッショントーク手順5に置く) | 作業の要約を添える規則の正本は ichy-mode のセッショントーク手順5に置く | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-074](ichy-mode.md#adr-074-要約は質問文を生成するスクリプトではなく、質問を出すときに-pdm-が作る) | 要約は質問文を生成するスクリプトではなく、質問を出すときに PdM が作る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-075](ichy-mode.md#adr-075-要約を添える条件は-ask-の---作業-の行の有無だけにする) | 要約を添える条件は ASK の - 作業: の行の有無だけにする | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-076](ichy-mode.md#adr-076-依頼が無いときの一覧で複数を選んだ答えは指示エラーにし、ichy-durable-を案内する) | 依頼が無いときの一覧で複数を選んだ答えは指示エラーにし、ichy-durable を案内する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-077](ichy-mode.md#adr-077-複数番号の判定は-request-menush-resolve-が行い、専用の結果-multiple-を返す) | 複数番号の判定は request-menu.sh resolve が行い、専用の結果 multiple を返す | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-078](ichy-mode.md#adr-078-進行の発言では、修正が続くことを既定の続きとして予告しない) | 進行の発言では、修正が続くことを既定の続きとして予告しない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-079](ichy-mode.md#adr-079-一覧の種別の絞り込みは、行を追加する箇所で行う) | 一覧の種別の絞り込みは、行を追加する箇所で行う | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-080](ichy-mode.md#adr-080-ホストの-hook-ではなくスクリプトで実績を記録する) | ホストの hook ではなくスクリプトで実績を記録する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-081](ichy-mode.md#adr-081-ichy-mode-の-skillmd-は分割せず短く保ち、依頼種別の経路表で適用する節を絞る) | `ichy-mode` の SKILL.md は分割せず短く保ち、依頼種別の経路表で適用する節を絞る | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-082](ichy-mode.md#adr-082-依頼種別と分岐の判定に新しいスクリプトを作らない) | 依頼種別と分岐の判定に新しいスクリプトを作らない | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-083](ichy-mode.md#adr-083-skillmd-の呼び出しは-bash-dirscripts-の形で書き、節とサブコマンドごとの出現数をテストで固定する) | SKILL.md の呼び出しは `bash <dir>/scripts/...` の形で書き、節とサブコマンドごとの出現数をテストで固定する | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-084](ichy-mode.md#adr-084-チャットのフェーズ分割は質問せず、全フェーズの-ask-を作って止まる) | チャットのフェーズ分割は質問せず、全フェーズの ASK を作って止まる | accepted | ichy-mode.md |
| セッション進行と retro / cleanup | [ADR-085](ichy-mode.md#adr-085-スクリプトが自分で保証する動作は、skillmd-ではなくスクリプトのコメントを正本にする) | スクリプトが自分で保証する動作は、SKILL.md ではなくスクリプトのコメントを正本にする | accepted | ichy-mode.md |
| 言語設定 | [ADR-001](language.md#adr-001-プロンプトと応答の言語は-modelsconf-の-pistack-language（jaen、既定-ja）で切り替える) | プロンプトと応答の言語は models.conf の [pistack] language（ja/en、既定 ja）で切り替える | accepted | language.md |
| 言語設定 | [ADR-002](language.md#adr-002-言語切替はスキル本文を言語別ファイル-skilllangmd--hostslangmd-で選び、無ければ日本語版にフォールバックする) | 言語切替はスキル本文を言語別ファイル SKILL.<lang>.md / HOSTS.<lang>.md で選び、無ければ日本語版にフォールバックする | accepted | language.md |
| 言語設定 | [ADR-003](language.md#adr-003-言語は-ichy-modelssh-get-language-が-en-のときだけ-en、それ以外は-ja-に解決する) | 言語は ichy-models.sh get language が en のときだけ en、それ以外は ja に解決する | accepted | language.md |
| 言語設定 | [ADR-004](language.md#adr-004-レポート骨格テンプレートとスクリプトのメッセージ・hook・extension-は日本語のまま維持する) | レポート骨格テンプレートとスクリプトのメッセージ・hook・extension は日本語のまま維持する | accepted | language.md |
| 言語設定 | [ADR-005](language.md#adr-005-重複した-pistacklanguage-は全値を検査し、書き込みは---replace-all----unset-all-で正規化する) | 重複した pistack.language は全値を検査し、書き込みは --replace-all / --unset-all で正規化する | accepted | language.md |
| 言語設定 | [ADR-006](language.md#adr-006-arena-の英語版タスクは日本語版と同じ-判断--なし-形式を使い、タイトル-hook-は-skillenmd-も認識する) | arena の英語版タスクは日本語版と同じ 判断: / なし 形式を使い、タイトル hook は SKILL.en.md も認識する | accepted | language.md |
| モデル表示 | [ADR-001](model-display.md#adr-001-モデルは-stderr-の1行と-pdm-の最終報告の両方に出し、pi-はタイトルにも出す) | モデルは stderr の1行と PdM の最終報告の両方に出し、pi はタイトルにも出す | accepted | model-display.md |
| モデル表示 | [ADR-002](model-display.md#adr-002-provider-と-model-の二重-vendor-表示は許容する) | provider と model の二重 vendor 表示は許容する | accepted | model-display.md |
| モデル表示 | [ADR-003](model-display.md#adr-003-サブエージェントを起動するたびに、担当ロール・ステップ・providermodelエフォートを1文で伝える（3ホスト共通）) | サブエージェントを起動するたびに、担当ロール・ステップ・provider/model/エフォートを1文で伝える（3ホスト共通） | accepted | model-display.md |
| モデル表示 | [ADR-004](model-display.md#adr-004-委譲の一言は「席を外せる一言」と別の規則にし、席を外せる一言は変えない) | 委譲の一言は「席を外せる一言」と別の規則にし、席を外せる一言は変えない | accepted | model-display.md |
| モデル表示 | [ADR-005](model-display.md#adr-005-委譲の一言の値は、その起動に実際に渡す値。書式は報告のモデル行と同じ) | 委譲の一言の値は、その起動に実際に渡す値。書式は報告のモデル行と同じ | accepted | model-display.md |
| モデル表示 | [ADR-006](model-display.md#adr-006-値の取り方はホスト正本にだけ書き、pi-は既存の-dispatchsh---dry-run-を使う) | 値の取り方はホスト正本にだけ書き、pi は既存の dispatch.sh --dry-run を使う | accepted | model-display.md |
| 起動時の origin 同期 | [ADR-001](origin-sync.md#adr-001-起動時に-fetch-し、originhead-の既定ブランチへ作業ツリーを合わせる) | 起動時に fetch し、origin/HEAD の既定ブランチへ作業ツリーを合わせる | superseded | origin-sync.md |
| 起動時の origin 同期 | [ADR-002](origin-sync.md#adr-002-取得に失敗したら止め、サブエージェントを起動しない) | 取得に失敗したら止め、サブエージェントを起動しない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-003](origin-sync.md#adr-003-合わせられないときは止め、作業ツリーを動かさない) | 合わせられないときは止め、作業ツリーを動かさない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-004](origin-sync.md#adr-004-未追跡の-pistack-だけは-dirty-判定から外す) | 未追跡の .pistack/ だけは dirty 判定から外す | superseded | origin-sync.md |
| 起動時の origin 同期 | [ADR-005](origin-sync.md#adr-005-先端が-head-の祖先であるときは-dirty-でも止めない) | 先端が HEAD の祖先であるときは dirty でも止めない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-006](origin-sync.md#adr-006-無視ファイルを上書きしうるときは成功扱いにしない) | 無視ファイルを上書きしうるときは成功扱いにしない | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-007](origin-sync.md#adr-007-ref-は-switch-が成功してから進め、失敗したら戻す) | ref は switch が成功してから進め、失敗したら戻す | superseded | origin-sync.md |
| 起動時の origin 同期 | [ADR-008](origin-sync.md#adr-008-detached-で先端が祖先でないときは止める) | detached で先端が祖先でないときは止める | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-009](origin-sync.md#adr-009-エージェントセッションごとの-fetch-は初回だけ) | エージェントセッションごとの fetch は初回だけ | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-010](origin-sync.md#adr-010-クラウド環境では作業ブランチに留まり、既定ブランチを取り込む) | クラウド環境では作業ブランチに留まり、既定ブランチを取り込む | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-011](origin-sync.md#adr-011-dirty-判定から外すのは、未追跡の-pistack-と、resolved-での追跡された-ask-の未ステージの変更だけにする) | dirty 判定から外すのは、未追跡の .pistack/ と、`resolved` での追跡された ASK の未ステージの変更だけにする | superseded | origin-sync.md |
| 起動時の origin 同期 | [ADR-012](origin-sync.md#adr-012-originhead-が欠落しているときだけ-git-remote-set-head-origin--a-で設定して続ける) | origin/HEAD が欠落しているときだけ `git remote set-head origin -a` で設定して続ける | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-013](origin-sync.md#adr-013-pistack-の追跡は-pistack-側の-pistackgitignore-で制御し、起動時に作ってコミットする) | .pistack/ の追跡は pistack 側の .pistack/.gitignore で制御し、起動時に作ってコミットする | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-014](origin-sync.md#adr-014-origin-に合わせる前に追跡された-claim-を退避し、合わせた後に手元を優先して戻す) | origin に合わせる前に追跡された claim を退避し、合わせた後に手元を優先して戻す | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-015](origin-sync.md#adr-015-origin-の取得と作業ツリーの合わせ込みはクラウド環境だけで行う) | origin の取得と作業ツリーの合わせ込みはクラウド環境だけで行う | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-016](origin-sync.md#adr-016-手元だけが使っていた取り込みの経路は削除する) | 手元だけが使っていた取り込みの経路は削除する | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-017](origin-sync.md#adr-017-起動時に環境を判定し、fetch-originsh-はクラウド環境だけで呼ぶ) | 起動時に環境を判定し、`fetch-origin.sh` はクラウド環境だけで呼ぶ | accepted | origin-sync.md |
| 起動時の origin 同期 | [ADR-018](origin-sync.md#adr-018-レイアウトの後始末を-pistack-layoutsh-に分け、手元でも起動時に呼ぶ) | レイアウトの後始末を `pistack-layout.sh` に分け、手元でも起動時に呼ぶ | accepted | origin-sync.md |
| テストリソースのロック | [ADR-001](resource-lock.md#adr-001-テストリソースのロックは再入させず、取得ごとのトークンで持つ) | テストリソースのロックは再入させず、取得ごとのトークンで持つ | accepted | resource-lock.md |
| テストリソースのロック | [ADR-002](resource-lock.md#adr-002-ロックの持ち主は---pid-で手順のシェルにできるようにする) | ロックの持ち主は --pid で手順のシェルにできるようにする | accepted | resource-lock.md |
| テストリソースのロック | [ADR-003](resource-lock.md#adr-003-db-全体を握らず、短いトランザクションで行を管理する) | DB 全体を握らず、短いトランザクションで行を管理する | accepted | resource-lock.md |
| テストリソースのロック | [ADR-004](resource-lock.md#adr-004-linked-worktree-は主作業ツリーの-db-を共有する) | linked worktree は主作業ツリーの DB を共有する | accepted | resource-lock.md |
| テストリソースのロック | [ADR-005](resource-lock.md#adr-005-主作業ツリーに作るプロジェクトのディレクトリは呼び出し元の-umask-で作る) | 主作業ツリーに作るプロジェクトのディレクトリは呼び出し元の umask で作る | accepted | resource-lock.md |
| テストリソースのロック | [ADR-006](resource-lock.md#adr-006-db-はプロジェクトごとに置き、pistackdb-にまとめる) | DB はプロジェクトごとに置き、.pistack/db/ にまとめる | superseded | resource-lock.md |
| テストリソースのロック | [ADR-007](resource-lock.md#adr-007-db-は-pistacktmpdb-に置く) | DB は .pistack/tmp/db に置く | accepted | resource-lock.md |
| テストリソースのロック | [ADR-008](resource-lock.md#adr-008-実績はロックと同じ-db-の新しい表に置く) | 実績はロックと同じ DB の新しい表に置く | superseded | resource-lock.md |
| テストリソースのロック | [ADR-009](resource-lock.md#adr-009-db-は-wal-にしない) | DB は WAL にしない | accepted | resource-lock.md |
| テストリソースのロック | [ADR-010](resource-lock.md#adr-010-起動1回につき1行を、開始時に作り終了時に更新する) | 起動1回につき1行を、開始時に作り終了時に更新する | accepted | resource-lock.md |
| テストリソースのロック | [ADR-011](resource-lock.md#adr-011-トークン数と料金は記録しない) | トークン数と料金は記録しない | accepted | resource-lock.md |
| テストリソースのロック | [ADR-012](resource-lock.md#adr-012-ロックは-locksdb、実行実績は-statsdb-に分ける) | ロックは locks.db、実行実績は stats.db に分ける | accepted | resource-lock.md |
| テストリソースのロック | [ADR-013](resource-lock.md#adr-013-旧-locksdb-の-runs-表は、通常の操作の入口で自動で-statsdb-へ移して削除する) | 旧 locks.db の runs 表は、通常の操作の入口で自動で stats.db へ移して削除する | accepted | resource-lock.md |
| RETRO の保存と同一性 | [ADR-001](retrospective.md#adr-001-保存先は-pistackretrospecives（依頼の綴りのまま）) | 保存先は .pistack/retrospecives/（依頼の綴りのまま） | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-002](retrospective.md#adr-002-残す内容は5分類。決定は背景と理由が書けるものだけを-d-にする) | 残す内容は5分類。決定は背景と理由が書けるものだけを D にする | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-003](retrospective.md#adr-003-同じタイトル（同じ-slug）の-retro-は1本。後続セッションは既存-retro-に追記する) | 同じタイトル（同じ slug）の RETRO は1本。後続セッションは既存 RETRO に追記する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-004](retrospective.md#adr-004-単独起動の対象は-cleanup-の-delete-判定を再利用する) | 単独起動の対象は cleanup の DELETE 判定を再利用する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-005](retrospective.md#adr-005-ask-は-retro-の材料に含める) | ASK は RETRO の材料に含める | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-006](retrospective.md#adr-006-既存-retro-の同一セッションはスキップ。--force-は1セッションだけを記録した-retro-にだけ効く) | 既存 RETRO の同一セッションはスキップ。--force は1セッションだけを記録した RETRO にだけ効く | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-007](retrospective.md#adr-007-retro-にセッションファイルのパスもファイル名も書かない) | RETRO にセッションファイルのパスもファイル名も書かない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-008](retrospective.md#adr-008-セッション開始日は-spec-がある日付。別の日付の-spec-は別セッションとして同じ-slug-の-retro-に追記する) | セッション開始日は SPEC がある日付。別の日付の SPEC は別セッションとして同じ slug の RETRO に追記する | superseded | retrospective.md |
| RETRO の保存と同一性 | [ADR-010](retrospective.md#adr-010-日付違いで分かれた同-slug-の-retro-は、次にそのタイトルで-retro-を作るとき最古の1本へ統合する) | 日付違いで分かれた同 slug の RETRO は、次にそのタイトルで RETRO を作るとき最古の1本へ統合する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-011](retrospective.md#adr-011-統合では本文を1行も黙って落とさない) | 統合では本文を1行も黙って落とさない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-012](retrospective.md#adr-012-追記・統合は既存の節の末尾に足し、別節を作らない) | 追記・統合は既存の節の末尾に足し、別節を作らない | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-014](retrospective.md#adr-014-振り返り対象の集合は変更前のまま保ち、spec--review-が解決済みで-done-でない-ask-が残るセッションも対象に数える) | 振り返り対象の集合は変更前のまま保ち、SPEC / REVIEW が解決済みで `done` でない ASK が残るセッションも対象に数える | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-015](retrospective.md#adr-015-セッション開始日は現存する-spec--review-の最古の日付とし、現存するファイルは1セッションとして扱う) | セッション開始日は現存する SPEC / REVIEW の最古の日付とし、現存するファイルは1セッションとして扱う | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-016](retrospective.md#adr-016-retro-のあとに足された後日の-spec--review-は、後続セッションとして追記する) | RETRO のあとに足された後日の SPEC / REVIEW は、後続セッションとして追記する | accepted | retrospective.md |
| RETRO の保存と同一性 | [ADR-017](retrospective.md#adr-017-ずれた開始日の遡及修正は、未蒸留の範囲を蒸留して---distilled-を申告してからだけ書き換える) | ずれた開始日の遡及修正は、未蒸留の範囲を蒸留して `--distilled` を申告してからだけ書き換える | accepted | retrospective.md |
| レビューレポートの探索と旧形式 | [ADR-002](review-reports.md#adr-002-件数通知（legacy-reports-ignored）は残す) | 件数通知（legacy report(s) ignored）は残す | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-004](review-reports.md#adr-004-ソースのコメントにレビュー-id-を残さない) | ソースのコメントにレビュー ID を残さない | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-005](review-reports.md#adr-005-回帰か新規かはレビュアーが分類し、回帰を-状態-regression-と書く) | 回帰か新規かはレビュアーが分類し、回帰を `状態: regression` と書く | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-006](review-reports.md#adr-006-regression-は数の対象外の打ち切りマーカーとし、片付け側では未解決として扱う) | regression は数の対象外の打ち切りマーカーとし、片付け側では未解決として扱う | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-007](review-reports.md#adr-007-重要度を-critical--high--medium-の3段にし、low--info-を新しいレポートに書かない) | 重要度を critical / high / medium の3段にし、low / info を新しいレポートに書かない | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-008](review-reports.md#adr-008-指摘には具体的な失敗シナリオを必須にする) | 指摘には具体的な失敗シナリオを必須にする | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-009](review-reports.md#adr-009-テスト観点の「必ず1件以上出す」をやめ、シナリオ基準に揃える) | テスト観点の「必ず1件以上出す」をやめ、シナリオ基準に揃える | accepted | review-reports.md |
| レビューレポートの探索と旧形式 | [ADR-010](review-reports.md#adr-010-読み取り側スクリプトの判定は変えず、旧レポートの-low--info-を後方互換で読む) | 読み取り側スクリプトの判定は変えず、旧レポートの low / info を後方互換で読む | accepted | review-reports.md |
| スキルのスクリプトの構成 | [ADR-001](scripts.md#adr-001-大きいスクリプトは-bash-のまま-source-する--libsh-に逐語で分け、入口は変えない) | 大きいスクリプトは bash のまま `source` する `*-lib.sh` に逐語で分け、入口は変えない | accepted | scripts.md |
| スキルのスクリプトの構成 | [ADR-002](scripts.md#adr-002-front-matter-の読み書きは-frontmatter-libsh-に集め、yaml_escape-は改行とタブを空白にする版へ統一する) | front matter の読み書きは `frontmatter-lib.sh` に集め、`yaml_escape` は改行とタブを空白にする版へ統一する | accepted | scripts.md |
| スキルのスクリプトの構成 | [ADR-003](scripts.md#adr-003-rust-などの-cli-化は見送り、bash-のまま進める) | Rust などの CLI 化は見送り、bash のまま進める | accepted | scripts.md |
| セッションの排他（claim） | [ADR-001](session-claim.md#adr-001-並列対策の範囲は「再開先の選択・採番の衝突防止・排他」のすべてとする) | 並列対策の範囲は「再開先の選択・採番の衝突防止・排他」のすべてとする | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-002](session-claim.md#adr-002-生存判定は-pid-を近道に、heartbeat-ttl-30分を基本にし、サブエージェントの実行中は失効しても自動で奪わない) | 生存判定は pid を近道に、heartbeat TTL 30分を基本にし、サブエージェントの実行中は失効しても自動で奪わない | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-003](session-claim.md#adr-003-未完了がすべて他端末に握られているときは-busy-で止まり、サブエージェントを起動しない) | 未完了がすべて他端末に握られているときは busy で止まり、サブエージェントを起動しない | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-004](session-claim.md#adr-004-名指しの明示指定でも-held-なら止め、奪うには---steal-か-ichy_session_steal1-を要求する) | 名指しの明示指定でも held なら止め、奪うには `--steal` か `ICHY_SESSION_STEAL=1` を要求する | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-005](session-claim.md#adr-005-所有者の表示は-pick-resume-sessionsh-だけで出し、list-open-sessionssh-の3列契約は変えない) | 所有者の表示は `pick-resume-session.sh` だけで出し、`list-open-sessions.sh` の3列契約は変えない | superseded | session-claim.md |
| セッションの排他（claim） | [ADR-007](session-claim.md#adr-007-cleanup-は親の-claim-を他人のまま扱い、pdm-が-cleanup-を渡す直前に-release-する) | cleanup は親の claim を他人のまま扱い、PdM が cleanup を渡す直前に release する | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-008](session-claim.md#adr-008-待ち時間・ttl-の環境変数が不正値のときは既定に戻して1行警告する) | 待ち時間・TTL の環境変数が不正値のときは既定に戻して1行警告する | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-009](session-claim.md#adr-009-死んだロックの奪取は-lockdirsteal-の-mkdir-守りの下でだけ行い、meta-は動かさない) | 死んだロックの奪取は `<lockdir>.steal` の mkdir 守りの下でだけ行い、meta は動かさない | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-010](session-claim.md#adr-010-session-claimsh-run-は、シグナルの-trap-を-claim-の取得より前に設定し、書き込みの直前に取得済みの印を付ける) | `session-claim.sh run` は、シグナルの trap を claim の取得より前に設定し、書き込みの直前に取得済みの印を付ける | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-011](session-claim.md#adr-011-run-自身はシグナルを終了コードとして記録し続け、claim-の削除はシグナルを無視するサブシェルで行う) | `run` 自身はシグナルを終了コードとして記録し続け、claim の削除はシグナルを無視するサブシェルで行う | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-012](session-claim.md#adr-012-busy-の一覧では保持中セッションを見せ、番号で選んだときだけ---steal-で引き継ぐ) | busy の一覧では保持中セッションを見せ、番号で選んだときだけ `--steal` で引き継ぐ | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-013](session-claim.md#adr-013-死んだロックの奪取は、pid-の死亡を確かめたあとに-meta-を読み直し、同じ持ち主のときだけ消す) | 死んだロックの奪取は、pid の死亡を確かめたあとに meta を読み直し、同じ持ち主のときだけ消す | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-014](session-claim.md#adr-014-claim-は-git-追跡にし、実行データは-pistacktmp-に置く) | claim は Git 追跡にし、実行データは .pistack/tmp/ に置く | accepted | session-claim.md |
| セッションの排他（claim） | [ADR-015](session-claim.md#adr-015-依頼なし一覧では、保持中の-ask-行にも保持元を表示し、選んでも奪わない) | 依頼なし一覧では、保持中の ASK 行にも保持元を表示し、選んでも奪わない | accepted | session-claim.md |
| セッション slug の上限 | [ADR-001](session-slug.md#adr-001-slug-の切り捨て上限は40文字) | slug の切り捨て上限は40文字 | accepted | session-slug.md |
| セッション slug の上限 | [ADR-002](session-slug.md#adr-002-切り捨てはロケールに依らず-utf-8-の符号点40文字で行う) | 切り捨てはロケールに依らず UTF-8 の符号点40文字で行う | superseded | session-slug.md |
| セッション slug の上限 | [ADR-003](session-slug.md#adr-003-slug-を作る処理は-slug-libsh-の1か所に置き、utf-8-の符号点40文字で切る) | slug を作る処理は `slug-lib.sh` の1か所に置き、UTF-8 の符号点40文字で切る | accepted | session-slug.md |
| ichy-setup のホスト別設定 | [ADR-001](setup.md#adr-001-他ホストの-slug-フラグは-exit-2-で拒否する) | 他ホストの slug フラグは exit 2 で拒否する | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-002](setup.md#adr-002-既存の他ホストの-slug-設定は残す) | 既存の他ホストの slug 設定は残す | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-004](setup.md#adr-004-受理条件は-slug-フラグのセクションと選択したホストの一致) | 受理条件は slug フラグのセクションと選択したホストの一致 | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-005](setup.md#adr-005-汎用ロール-staff-を新設し、cleanup-を-staff-に移す) | 汎用ロール staff を新設し、cleanup を staff に移す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-006](setup.md#adr-006-staff-の入居条件は判断の所在であり、作業の軽重ではない) | staff の入居条件は判断の所在であり、作業の軽重ではない | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-007](setup.md#adr-007-ロールを足すときはモデル値も同時に決め、実投入は-pdm-に任せる) | ロールを足すときはモデル値も同時に決め、実投入は PdM に任せる | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-008](setup.md#adr-008-難易度選択のプールを持てるのはサブエージェントの4ロールで、pdm-は外す) | 難易度選択のプールを持てるのはサブエージェントの4ロールで、pdm は外す | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-009](setup.md#adr-009-claude-code-のプールは難易度選択にだけ使い、arena-は起動しないまま) | Claude Code のプールは難易度選択にだけ使い、arena は起動しないまま | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-010](setup.md#adr-010-claude-code-のプールは-claude_pool-として-cursor_pool-と対称に作る) | Claude Code のプールは claude_pool として cursor_pool と対称に作る | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-011](setup.md#adr-011-プールがあるロールの単一値フィールドは、プールの先頭を返す) | プールがあるロールの単一値フィールドは、プールの先頭を返す | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-012](setup.md#adr-012-ichy-setup-はロールごとの1問で候補を複数選べるようにする) | ichy-setup はロールごとの1問で候補を複数選べるようにする | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-013](setup.md#adr-013-launch-の既定ホストを検出したホストにする) | launch の既定ホストを検出したホストにする | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-014](setup.md#adr-014-modelsconf-のモデル候補はロールごとのプール-role_pool-に統一し、一次モデルは先頭エントリで決める（要素は-providermodel-だけ）) | models.conf のモデル候補はロールごとのプール `<role>_pool` に統一し、一次モデルは先頭エントリで決める（要素は provider/model だけ） | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-015](setup.md#adr-015-実在しないプール要素は、保存時に拒否せず、列を返す時点で外す) | 実在しないプール要素は、保存時に拒否せず、列を返す時点で外す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-016](setup.md#adr-016-使える要素が1件も残らないプールは、プールが無いものとして単一値から解決する) | 使える要素が1件も残らないプールは、プールが無いものとして単一値から解決する | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-017](setup.md#adr-017-modelsconf-の-pdm_-を移行で削除し、ichy-setup-から-pdm-ロールを外す) | models.conf の pdm_* を移行で削除し、ichy-setup から pdm ロールを外す | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-018](setup.md#adr-018-モデル設定はホストごとの一覧1本だけにし、ロールごとの設定を全廃する) | モデル設定はホストごとの一覧1本だけにし、ロールごとの設定を全廃する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-019](setup.md#adr-019-modelsconf-に書式バージョン-v1-を入れ、旧形式は互換なしで読まず、移行もしない) | models.conf に書式バージョン v1 を入れ、旧形式は互換なしで読まず、移行もしない | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-020](setup.md#adr-020-設定の読取失敗は未設定と区別して-exit-2-にし、書き込みは1回の-mv-で置き換える) | 設定の読取失敗は未設定と区別して exit 2 にし、書き込みは1回の mv で置き換える | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-021](setup.md#adr-021-モデルの候補は、candidates-が出せたホストでは2段の番号で選び、出せなければ-slug-を書いてもらう) | モデルの候補は、`candidates` が出せたホストでは2段の番号で選び、出せなければ slug を書いてもらう | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-022](setup.md#adr-022-modelsconf-の書式を-git-config-形式の-v2-にする) | models.conf の書式を git config 形式の v2 にする | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-023](setup.md#adr-023-modelsconf-の-v1-は読めるが書けない) | models.conf の v1 は読めるが書けない | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-024](setup.md#adr-024-modelsconf-の-v1-から-v2-への変換は明示の-convert-だけにし、バックアップは作らない) | models.conf の v1 から v2 への変換は明示の `convert` だけにし、バックアップは作らない | superseded | setup.md |
| ichy-setup のホスト別設定 | [ADR-025](setup.md#adr-025-modelsconf-の解析と編集は-git-に任せ、読み終えた全文を-stdin-で渡す) | models.conf の解析と編集は git に任せ、読み終えた全文を stdin で渡す | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-026](setup.md#adr-026-壊れた-v2-の-modelsconf-は構文エラーの-exit-2-とし、v0-にも未設定にもしない) | 壊れた v2 の models.conf は構文エラーの exit 2 とし、v0 にも未設定にもしない | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-027](setup.md#adr-027-未対応バージョンの-modelsconf-は書かないまま、復旧は確認してから案内の手順で行う) | 未対応バージョンの models.conf は書かないまま、復旧は確認してから案内の手順で行う | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-028](setup.md#adr-028-modelsconf-の一覧は、書き込むときだけ昇順に並べる) | models.conf の一覧は、書き込むときだけ昇順に並べる | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-029](setup.md#adr-029-pull-成功通知は-stderr-に出し、ichy-modelssh-は変えない) | pull 成功通知は stderr に出し、ichy-models.sh は変えない | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-030](setup.md#adr-030-push-成功通知は-stdout-のままにする) | push 成功通知は stdout のままにする | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-031](setup.md#adr-031-v1-形式の読み取りと-convert-コマンドを廃止する) | v1 形式の読み取りと `convert` コマンドを廃止する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-032](setup.md#adr-032-既存の-v1-ファイルは未知バージョンと同じ扱いにする) | 既存の v1 ファイルは未知バージョンと同じ扱いにする | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-033](setup.md#adr-033-zdr-が有効なとき、非対応の-commandcode-モデルを一覧と候補から外し、--check-で拒否する) | ZDR が有効なとき、非対応の commandcode モデルを一覧と候補から外し、`--check` で拒否する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-034](setup.md#adr-034-zdr-の有効判定は-modelsconf-の-pistackzdr-だけを使い、未設定は有効にする) | ZDR の有効判定は models.conf の `pistack.zdr` だけを使い、未設定は有効にする | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-035](setup.md#adr-035-不正な-pistackzdr-では、zdr-の除外を有効のままにする) | 不正な `pistack.zdr` では、ZDR の除外を有効のままにする | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-036](setup.md#adr-036-candidates-も、読み込む前にクラウドの-modelsconf-を-pull-する) | `candidates` も、読み込む前にクラウドの models.conf を pull する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-037](setup.md#adr-037-設定項目と値の番号メニューは-ichy-modelssh-menu-に置き、保存した一覧で番号を解決する) | 設定項目と値の番号メニューは `ichy-models.sh menu` に置き、保存した一覧で番号を解決する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-038](setup.md#adr-038-モデル一覧の2段選択も-ichy-modelssh-menu-が採番し、保存した一覧に対して解決する) | モデル一覧の2段選択も `ichy-models.sh menu` が採番し、保存した一覧に対して解決する | accepted | setup.md |
| ichy-setup のホスト別設定 | [ADR-039](setup.md#adr-039-menu-models--menu-entries-の保存の失敗は-exit-2-とし、exit-3-は候補を出せないときだけに使う) | `menu models` / `menu entries` の保存の失敗は exit 2 とし、exit 3 は候補を出せないときだけに使う | accepted | setup.md |
| スキルの追加 | [ADR-001](skill-add.md#adr-001-スキルを追加する手順は-readme-に置かず、この決定に残す) | スキルを追加する手順は README に置かず、この決定に残す | accepted | skill-add.md |
| スキルの追加 | [ADR-002](skill-add.md#adr-002-readme-の英語版を同期する規則は-readme-に書かず、この決定に残す) | README の英語版を同期する規則は README に書かず、この決定に残す | accepted | skill-add.md |
| スキルの追加 | [ADR-003](skill-add.md#adr-003-ユーザースキルディレクトリへリンクするスキルは入口の2つに限り、内部スキルは配布しない) | ユーザースキルディレクトリへリンクするスキルは入口の2つに限り、内部スキルは配布しない | superseded | skill-add.md |
| スキルの追加 | [ADR-004](skill-add.md#adr-004-旧-linksh-が作った内部スキルの-symlink-は、リポジトリ所有のものだけ-linksh-と---unlink-で掃除する) | 旧 link.sh が作った内部スキルの symlink は、リポジトリ所有のものだけ link.sh と --unlink で掃除する | accepted | skill-add.md |
| スキルの追加 | [ADR-005](skill-add.md#adr-005-readme-のスキル一覧には直接の入口だけを載せ、verifysh-もそれだけを突き合わせる) | README のスキル一覧には直接の入口だけを載せ、verify.sh もそれだけを突き合わせる | accepted | skill-add.md |
| スキルの追加 | [ADR-006](skill-add.md#adr-006-応答の言語は配布スキルに書かず、このリポジトリの-agentsmd-にだけ書く) | 応答の言語は配布スキルに書かず、このリポジトリの AGENTS.md にだけ書く | superseded | skill-add.md |
| スキルの追加 | [ADR-007](skill-add.md#adr-007-利用者向け-readme-のセットアップ節に開発者向けの手順を置かない) | 利用者向け README のセットアップ節に開発者向けの手順を置かない | accepted | skill-add.md |
| スキルの追加 | [ADR-008](skill-add.md#adr-008-直接の入口は-ichy-mode、ichy-setup、ichy-autonomous-の3つにし、入口だけをリンクする) | 直接の入口は ichy-mode、ichy-setup、ichy-autonomous の3つにし、入口だけをリンクする | superseded | skill-add.md |
| スキルの追加 | [ADR-009](skill-add.md#adr-009-配布する入口スキルを-ichy-mode-と-ichy-setup-の2つにし、ichy-autonomous-は-ichy-durable-が---skill-で読み込む内部スキルにする) | 配布する入口スキルを ichy-mode と ichy-setup の2つにし、ichy-autonomous は ichy-durable が --skill で読み込む内部スキルにする | accepted | skill-add.md |
| スキルの追加 | [ADR-010](skill-add.md#adr-010-旧サブエージェント定義のリンクは自リポジトリを指すものだけ外し、ほかは残しても失敗にしない) | 旧サブエージェント定義のリンクは自リポジトリを指すものだけ外し、ほかは残しても失敗にしない | accepted | skill-add.md |
| スキルの追加 | [ADR-011](skill-add.md#adr-011-応答の言語は-modelsconf-の-pistacklanguage-に従い、配布スキルにも言語の規則と英語版を置く) | 応答の言語は models.conf の pistack.language に従い、配布スキルにも言語の規則と英語版を置く | accepted | skill-add.md |
| pistack タイトル拡張 | [ADR-003](title.md#adr-003-サブエージェントのタイトル値は状態ファイル経由にし、サブエージェントの実行中だけ表示する) | サブエージェントのタイトル値は状態ファイル経由にし、サブエージェントの実行中だけ表示する | accepted | title.md |
| pistack タイトル拡張 | [ADR-006](title.md#adr-006-制御文字を落とし、所有者が自分でないファイルは読まない) | 制御文字を落とし、所有者が自分でないファイルは読まない | accepted | title.md |
| pistack タイトル拡張 | [ADR-008](title.md#adr-008-タイトルに出すモデルは、すべての-pistack-スキルで親の-ctx-から組む) | タイトルに出すモデルは、すべての pistack スキルで親の ctx から組む | accepted | title.md |
| pistack タイトル拡張 | [ADR-009](title.md#adr-009-タイトルのモデルは、サブエージェントの-overlay-と同じ-providermodel-effort-で書く) | タイトルのモデルは、サブエージェントの overlay と同じ provider/model effort で書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-010](title.md#adr-010-モデルは実行が落ち着いた後も直近の値を残す) | モデルは実行が落ち着いた後も直近の値を残す | accepted | title.md |
| pistack タイトル拡張 | [ADR-011](title.md#adr-011-model-と思考レベルの変更は、その場でタイトルへ反映する) | /model と思考レベルの変更は、その場でタイトルへ反映する | accepted | title.md |
| pistack タイトル拡張 | [ADR-012](title.md#adr-012-親タイトルでは、モデルが欠けたら-inherit-を出さずスキル名だけにする) | 親タイトルでは、モデルが欠けたら inherit を出さずスキル名だけにする | accepted | title.md |
| pistack タイトル拡張 | [ADR-013](title.md#adr-013-モデルは保存せず、描画のたびに-ctx-から読む) | モデルは保存せず、描画のたびに ctx から読む | accepted | title.md |
| pistack タイトル拡張 | [ADR-014](title.md#adr-014-タイトルの-sanitize-は-c0-と-del-を落とし、c1-と双方向制御は落とさない) | タイトルの sanitize は C0 と DEL を落とし、C1 と双方向制御は落とさない | accepted | title.md |
| pistack タイトル拡張 | [ADR-015](title.md#adr-015-スキル付きタイトルの先頭に-●（実行中）-✓（入力待ち）を置く) | スキル付きタイトルの先頭に ●（実行中）/ ✓（入力待ち）を置く | accepted | title.md |
| pistack タイトル拡張 | [ADR-016](title.md#adr-016-完了と入力待ちは分けず、settled-は一律-✓-にする) | 完了と入力待ちは分けず、settled は一律 ✓ にする | superseded | title.md |
| pistack タイトル拡張 | [ADR-017](title.md#adr-017-通知・ベル・osc-を足さず、タイトルだけで知らせる) | 通知・ベル・OSC を足さず、タイトルだけで知らせる | accepted | title.md |
| pistack タイトル拡張 | [ADR-020](title.md#adr-020-終了時は「pi-起動前のタイトル」へ戻す（端末のタイトルスタックを-push--pop-する）) | 終了時は「pi 起動前のタイトル」へ戻す（端末のタイトルスタックを push / pop する） | accepted | title.md |
| pistack タイトル拡張 | [ADR-021](title.md#adr-021-タイトルスタック非対応の端末では何もしない) | タイトルスタック非対応の端末では何もしない | accepted | title.md |
| pistack タイトル拡張 | [ADR-022](title.md#adr-022-制御シーケンスは-settitle-に混ぜず-processstdoutwrite-へ単独で書く) | 制御シーケンスは `setTitle` に混ぜず `process.stdout.write` へ単独で書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-024](title.md#adr-024-pop-は-reason-が-quit-のときだけ、既定タイトルの-settitle-のあとに1回) | pop は reason が `quit` のときだけ、既定タイトルの `setTitle` のあとに1回 | superseded | title.md |
| pistack タイトル拡張 | [ADR-025](title.md#adr-025-ui-があり-stdout-が-tty-のときだけシーケンスを書く) | UI があり stdout が TTY のときだけシーケンスを書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-026](title.md#adr-026-claude-code--cursor-のタイトルは-hooks-から-devtty-へ-osc-0-で書く) | Claude Code / Cursor のタイトルは hooks から /dev/tty へ OSC 0 で書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-027](title.md#adr-027-接頭辞はホストを問わず-cc、形式は-pi-と同じ) | 接頭辞はホストを問わず `CC`、形式は pi と同じ | superseded | title.md |
| pistack タイトル拡張 | [ADR-028](title.md#adr-028-サブエージェント実行中は、そのスキル名とモデルを-overlay-で出す) | サブエージェント実行中は、そのスキル名とモデルを overlay で出す | superseded | title.md |
| pistack タイトル拡張 | [ADR-029](title.md#adr-029-依存は-node-だけにし、配布は-linksh-の経路に乗せる) | 依存は node だけにし、配布は link.sh の経路に乗せる | accepted | title.md |
| pistack タイトル拡張 | [ADR-030](title.md#adr-030-質問待ちは-、完了は-✓-と分ける) | 質問待ちは `?`、完了は `✓` と分ける | accepted | title.md |
| pistack タイトル拡張 | [ADR-031](title.md#adr-031-質問で終わったかは最後の応答の本文で判定し、ichy-mode-の質問の終え方を固定する) | 質問で終わったかは最後の応答の本文で判定し、ichy-mode の質問の終え方を固定する | accepted | title.md |
| pistack タイトル拡張 | [ADR-032](title.md#adr-032-シェルだけが裏に残る質問は-、ほかの裏のタスクが残る-stop-は-●-にする) | シェルだけが裏に残る質問は `?`、ほかの裏のタスクが残る Stop は `●` にする | accepted | title.md |
| pistack タイトル拡張 | [ADR-033](title.md#adr-033-cursor-の許可確認と質問ダイアログは検知しない) | Cursor の許可確認と質問ダイアログは検知しない | accepted | title.md |
| pistack タイトル拡張 | [ADR-034](title.md#adr-034-質問の判定は-hook-と-pi-拡張に1つずつ置き、共通のケースで一致を保つ) | 質問の判定は hook と pi 拡張に1つずつ置き、共通のケースで一致を保つ | accepted | title.md |
| pistack タイトル拡張 | [ADR-035](title.md#adr-035-自律走行中の実行の記号を-▶-にし、●-はサブエージェントを起動していない実行中に絞る) | 自律走行中の実行の記号を `▶` にし、`●` はサブエージェントを起動していない実行中に絞る | superseded | title.md |
| pistack タイトル拡張 | [ADR-036](title.md#adr-036-claude-code-の自動の再開は、userpromptsubmit-の本文の先頭で見分けて自律走行を続ける) | Claude Code の自動の再開は、UserPromptSubmit の本文の先頭で見分けて自律走行を続ける | accepted | title.md |
| pistack タイトル拡張 | [ADR-037](title.md#adr-037-pi-の自律走行は、既存の-tick-がサブエージェントの状態ファイルを見つけたときに始める) | pi の自律走行は、既存の tick がサブエージェントの状態ファイルを見つけたときに始める | superseded | title.md |
| pistack タイトル拡張 | [ADR-038](title.md#adr-038-自律走行-▶-は、最初のサブエージェントの起動か、pdm-が自分でやるステップの開始の合図から始める) | 自律走行 `▶` は、最初のサブエージェントの起動か、PdM が自分でやるステップの開始の合図から始める | superseded | title.md |
| pistack タイトル拡張 | [ADR-039](title.md#adr-039-pi-の自律走行は、tick-がサブエージェントの状態ファイルを見つけたときか、合図のコマンドの実行で始める) | pi の自律走行は、tick がサブエージェントの状態ファイルを見つけたときか、合図のコマンドの実行で始める | accepted | title.md |
| pistack タイトル拡張 | [ADR-040](title.md#adr-040-開始の合図は、コマンド全体がこのリポジトリの実スクリプトの実行であるときだけ認める) | 開始の合図は、コマンド全体がこのリポジトリの実スクリプトの実行であるときだけ認める | accepted | title.md |
| pistack タイトル拡張 | [ADR-041](title.md#adr-041-自律走行-▶-は、最初のサブエージェントの起動か、pdm-が自分でやるステップか-adr-のまとめの開始の合図から始める) | 自律走行 `▶` は、最初のサブエージェントの起動か、PdM が自分でやるステップか ADR のまとめの開始の合図から始める | superseded | title.md |
| pistack タイトル拡張 | [ADR-042](title.md#adr-042-claude-code-自身のタイトル書き込みは、linksh-が-settingsjson-の-env-で止める) | Claude Code 自身のタイトル書き込みは、link.sh が settings.json の env で止める | accepted | title.md |
| pistack タイトル拡張 | [ADR-043](title.md#adr-043-devtty-を開けない-hook-は、端末を持つ最初の祖先の、自分が所有する端末だけに書く) | /dev/tty を開けない hook は、端末を持つ最初の祖先の、自分が所有する端末だけに書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-044](title.md#adr-044-claude-code-の-api-エラーで終わったターンは、stopfailure-の-hook-で--にする) | Claude Code の API エラーで終わったターンは、StopFailure の hook で `?` にする | accepted | title.md |
| pistack タイトル拡張 | [ADR-045](title.md#adr-045-claude-code-の親のターンの状態は、親の-hook-だけが書く) | Claude Code の親のターンの状態は、親の hook だけが書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-046](title.md#adr-046-非対話の-claude-code-の-hook-は端末に触らず、sessionend-の-hook-には-timeout-を付ける) | 非対話の Claude Code の hook は端末に触らず、SessionEnd の hook には timeout を付ける | accepted | title.md |
| pistack タイトル拡張 | [ADR-047](title.md#adr-047-一時ディレクトリの候補探索に-fswatch-とキャッシュと1000msの定期再列挙を採用する) | 一時ディレクトリの候補探索に fs.watch とキャッシュと1000msの定期再列挙を採用する | accepted | title.md |
| pistack タイトル拡張 | [ADR-048](title.md#adr-048-明示的な-apply-ではキャッシュを使わず即座にディレクトリを再列挙する) | 明示的な apply ではキャッシュを使わず即座にディレクトリを再列挙する | accepted | title.md |
| pistack タイトル拡張 | [ADR-049](title.md#adr-049-pop-は-reason-が-quit-のときだけ予約し、プロセスの-exit-で1回書く) | pop は reason が `quit` のときだけ予約し、プロセスの `exit` で1回書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-050](title.md#adr-050-slug-が決まったら、タイトルの接頭辞と-dir-を-slug-に替える) | slug が決まったら、タイトルの接頭辞と dir を slug に替える | accepted | title.md |
| pistack タイトル拡張 | [ADR-051](title.md#adr-051-slug-は完了後も残し、別の-claim-の取得か-heartbeat-で差し替える) | slug は完了後も残し、別の claim の取得か heartbeat で差し替える | accepted | title.md |
| pistack タイトル拡張 | [ADR-052](title.md#adr-052-slug-は-session-claimsh-がセッション-id-ごとのファイルに書き、表示側は自分の-id-の分だけを読む) | slug は session-claim.sh がセッション ID ごとのファイルに書き、表示側は自分の ID の分だけを読む | accepted | title.md |
| pistack タイトル拡張 | [ADR-053](title.md#adr-053-slug-ファイルは一時ディレクトリでなく、claim-を取った-pwd-の-pistacktmptitles-に置く) | slug ファイルは一時ディレクトリでなく、claim を取った $PWD の .pistack/tmp/titles/ に置く | accepted | title.md |
| pistack タイトル拡張 | [ADR-054](title.md#adr-054-ホストのセッションを1つに決められないときは、slug-を書かない) | ホストのセッションを1つに決められないときは、slug を書かない | accepted | title.md |
| pistack タイトル拡張 | [ADR-055](title.md#adr-055-slug-ファイルが複数見つかったら、mtime-が一番新しいものを使う) | slug ファイルが複数見つかったら、mtime が一番新しいものを使う | accepted | title.md |
| pistack タイトル拡張 | [ADR-056](title.md#adr-056-強制終了で残ったタイトルを、持ち主の死んだ-push-の記録の数だけ-pop-してから-push-する) | 強制終了で残ったタイトルを、持ち主の死んだ push の記録の数だけ pop してから push する | accepted | title.md |
| pistack タイトル拡張 | [ADR-057](title.md#adr-057-端末へのタイトル問い合わせ、無条件の-pop、見張りプロセスは採らない) | 端末へのタイトル問い合わせ、無条件の pop、見張りプロセスは採らない | accepted | title.md |
| pistack タイトル拡張 | [ADR-058](title.md#adr-058-記録の鍵は端末デバイスとホストのプロセスにし、session-id-と-devtty-を使わない) | 記録の鍵は端末デバイスとホストのプロセスにし、session id と /dev/tty を使わない | accepted | title.md |
| pistack タイトル拡張 | [ADR-059](title.md#adr-059-サブエージェントの役割は、汎用の種別ではプロンプト先頭の-skillmd-の行から読んで-overlay-に出す) | サブエージェントの役割は、汎用の種別ではプロンプト先頭の SKILL.md の行から読んで overlay に出す | accepted | title.md |
| pistack タイトル拡張 | [ADR-060](title.md#adr-060-自律走行-▶-は、最初のサブエージェントの起動か、席を外せる一言、pdm-が自分でやるステップ、adr-のまとめの前の開始の合図から始める) | 自律走行 `▶` は、最初のサブエージェントの起動か、席を外せる一言、PdM が自分でやるステップ、ADR のまとめの前の開始の合図から始める | accepted | title.md |
| pistack タイトル拡張 | [ADR-061](title.md#adr-061-祖先の端末は-o_nonblock-で開いて-fstat-で検査し、通った-fd-にだけ書く) | 祖先の端末は `O_NONBLOCK` で開いて fstat で検査し、通った fd にだけ書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-062](title.md#adr-062-ide-を起動した端末のタイトルが書き換わることは、制限として受け入れて文書に書く) | IDE を起動した端末のタイトルが書き換わることは、制限として受け入れて文書に書く | accepted | title.md |
| pistack タイトル拡張 | [ADR-063](title.md#adr-063-タイトルは状態行より短い内容にする) | タイトルは状態行より短い内容にする | accepted | title.md |
| pistack タイトル拡張 | [ADR-064](title.md#adr-064-終了時は起動前のタイトルに戻す) | 終了時は起動前のタイトルに戻す | accepted | title.md |
| pistack タイトル拡張 | [ADR-065](title.md#adr-065---no-progress-ではタイトルも変えない) | --no-progress ではタイトルも変えない | accepted | title.md |
| 検証と文書契約 | [ADR-001](verify.md#adr-001-合格はローカルの-verifysh-とし、再実行できない-ci-を受け入れにしない) | 合格はローカルの verify.sh とし、再実行できない CI を受け入れにしない | superseded | verify.md |
| 検証と文書契約 | [ADR-002](verify.md#adr-002-手順・readme・spec-を実装の契約に追随させる) | 手順・README・SPEC を実装の契約に追随させる | accepted | verify.md |
| 検証と文書契約 | [ADR-003](verify.md#adr-003-判定語を-skill--usage--実装--テストで揃え、doc-テストで固定する) | 判定語を SKILL / usage / 実装 / テストで揃え、doc テストで固定する | accepted | verify.md |
| 検証と文書契約 | [ADR-004](verify.md#adr-004-恒久契約はセッション配下に置かず、verify-はセッション非依存で-green-にする) | 恒久契約はセッション配下に置かず、verify はセッション非依存で green にする | accepted | verify.md |
| 検証と文書契約 | [ADR-005](verify.md#adr-005-遷移の観測は文書の文言と-doc-テストで固定し、判定実装を足さない) | 遷移の観測は文書の文言と doc テストで固定し、判定実装を足さない | accepted | verify.md |
| 検証と文書契約 | [ADR-006](verify.md#adr-006-手順を消すときは-doc-テストの期待も一緒に直す) | 手順を消すときは doc テストの期待も一緒に直す | accepted | verify.md |
| 検証と文書契約 | [ADR-007](verify.md#adr-007-文書検査は、語の不在だけでなく肯定と否定を組にし、崩したコピーで落ちることを同じテストで確かめる) | 文書検査は、語の不在だけでなく肯定と否定を組にし、崩したコピーで落ちることを同じテストで確かめる | accepted | verify.md |
| 検証と文書契約 | [ADR-008](verify.md#adr-008-実行環境が無い要件の未検証は-open-のまま残し、resolved-にしない) | 実行環境が無い要件の未検証は open のまま残し、resolved にしない | accepted | verify.md |
| 検証と文書契約 | [ADR-009](verify.md#adr-009-完了の確認は契約テストだけにし、チャット発話の手動確認は残さない) | 完了の確認は契約テストだけにし、チャット発話の手動確認は残さない | accepted | verify.md |
| 検証と文書契約 | [ADR-012](verify.md#adr-012-ホスト固有の語は-sharedhostsmd-にだけ置き、skillmd-には書かない) | ホスト固有の語は shared/hosts.md にだけ置き、SKILL.md には書かない | accepted | verify.md |
| 検証と文書契約 | [ADR-013](verify.md#adr-013-ドキュメントの行番号を固定したテストは、内容の検査に直す) | ドキュメントの行番号を固定したテストは、内容の検査に直す | accepted | verify.md |
| 検証と文書契約 | [ADR-014](verify.md#adr-014-verifysh-は-readmeenmd-を必須ファイルとし、readmemd-と同じ検証をかける) | verify.sh は README.en.md を必須ファイルとし、README.md と同じ検証をかける | accepted | verify.md |
| 検証と文書契約 | [ADR-020](verify.md#adr-020-linksh-を呼ぶテストは-home-と-hook-系-env-を-tmp-に向け、それを検査するテストを置く) | link.sh を呼ぶテストは HOME と hook 系 env を tmp に向け、それを検査するテストを置く | accepted | verify.md |
| 検証と文書契約 | [ADR-021](verify.md#adr-021-テストの時刻付け・時間計測・pid-取得は-node-と-posix-sh-に寄せる) | テストの時刻付け・時間計測・pid 取得は node と POSIX sh に寄せる | accepted | verify.md |
| 検証と文書契約 | [ADR-022](verify.md#adr-022-テストでは-printf-の出力を-grep--q-にパイプで渡さず、grep--q--text-を使い、検査器で固定する) | テストでは `printf` の出力を `grep -q` にパイプで渡さず、`grep -q ... <<<"$text"` を使い、検査器で固定する | superseded | verify.md |
| 検証と文書契約 | [ADR-023](verify.md#adr-023-文書を検査するテストは、結果がロケールで変わらない書き方にする) | 文書を検査するテストは、結果がロケールで変わらない書き方にする | accepted | verify.md |
| 検証と文書契約 | [ADR-024](verify.md#adr-024-待ちの回数と期限の検査は仮想の時計で行い、実時間は下限だけを確かめる) | 待ちの回数と期限の検査は仮想の時計で行い、実時間は下限だけを確かめる | accepted | verify.md |
| 検証と文書契約 | [ADR-025](verify.md#adr-025-verifysh-はテストを並列に実行し、本数は-verify_jobs-で変える) | verify.sh はテストを並列に実行し、本数は VERIFY_JOBS で変える | accepted | verify.md |
| 検証と文書契約 | [ADR-026](verify.md#adr-026-並列の取り合いは-noclobber（o_excl）で決め、mkdir-の成否に頼らない) | 並列の取り合いは noclobber（O_EXCL）で決め、mkdir の成否に頼らない | accepted | verify.md |
| 検証と文書契約 | [ADR-027](verify.md#adr-027-テストと-skills・scripts-のスクリプトでは、コマンドの出力を-grep--q-にパイプで渡さず、grep--q--text-を使い、検査器で固定する) | テストと `skills/`・`scripts/` のスクリプトでは、コマンドの出力を `grep -q` にパイプで渡さず、`grep -q ... <<<"$text"` を使い、検査器で固定する | accepted | verify.md |
| 検証と文書契約 | [ADR-028](verify.md#adr-028-手元の作業は関連テストだけで確認し、全件は-ci-に任せる) | 手元の作業は関連テストだけで確認し、全件は CI に任せる | accepted | verify.md |
| 検証と文書契約 | [ADR-029](verify.md#adr-029-awk-の正規表現では、マルチバイト文字を角括弧に入れず、選択で書く) | awk の正規表現では、マルチバイト文字を角括弧に入れず、選択で書く | accepted | verify.md |
| 検証と文書契約 | [ADR-030](verify.md#adr-030-ロックの待ちの合否は、実時間ではなく-sleep-で要求した秒数の合計で決める) | ロックの待ちの合否は、実時間ではなく `sleep` で要求した秒数の合計で決める | accepted | verify.md |
| 検証と文書契約 | [ADR-031](verify.md#adr-031-検査の失敗確認は、実データの写しではなくテスト内で作る固定の-adr-で行う) | 検査の失敗確認は、実データの写しではなくテスト内で作る固定の ADR で行う | accepted | verify.md |
| 検証と文書契約 | [ADR-032](verify.md#adr-032-採番ロックのまれな失敗は、追加修正もテストの再試行も入れず、既存の回帰テストで検出する) | 採番ロックのまれな失敗は、追加修正もテストの再試行も入れず、既存の回帰テストで検出する | accepted | verify.md |
| 検証と文書契約 | [ADR-033](verify.md#adr-033-改称するのは当該の段を指す表示だけにする) | 改称するのは当該の段を指す表示だけにする | accepted | verify.md |
| 検証と文書契約 | [ADR-034](verify.md#adr-034-サブエージェントの呼び方は「サブエージェント」に統一し、規則を-ichy-mode-に置いてテストで検査する) | サブエージェントの呼び方は「サブエージェント」に統一し、規則を ichy-mode に置いてテストで検査する | accepted | verify.md |
| 検証と文書契約 | [ADR-035](verify.md#adr-035-タイトル-hook-の実物を起動するテストは-pistack_title_tty-で書き込み先を渡し、hook-の側では打ち消さない) | タイトル hook の実物を起動するテストは `PISTACK_TITLE_TTY` で書き込み先を渡し、hook の側では打ち消さない | accepted | verify.md |
| 検証と文書契約 | [ADR-036](verify.md#adr-036-検証コンテナに-procps-版の-ps-を入れ、busybox-の-ps-には対応しない) | 検証コンテナに procps 版の ps を入れ、BusyBox の ps には対応しない | accepted | verify.md |
| 検証と文書契約 | [ADR-037](verify.md#adr-037-github-actions-の-action-参照はメジャータグ-v7-にし、node-version-22-は維持する) | GitHub Actions の action 参照はメジャータグ @v7 にし、node-version: 22 は維持する | accepted | verify.md |
| 検証と文書契約 | [ADR-038](verify.md#adr-038-verify-のテスト1本ごとに時間の上限を入れる) | verify のテスト1本ごとに時間の上限を入れる | accepted | verify.md |
| 検証と文書契約 | [ADR-039](verify.md#adr-039-上限の監視は-verifysh-内の-python3-スクリプトで行う) | 上限の監視は verify.sh 内の python3 スクリプトで行う | accepted | verify.md |
| 検証と文書契約 | [ADR-040](verify.md#adr-040-まれなシグナル取りこぼしの回帰は、動作ではなく書き方の検査で防ぐ) | まれなシグナル取りこぼしの回帰は、動作ではなく書き方の検査で防ぐ | accepted | verify.md |
| 検証と文書契約 | [ADR-041](verify.md#adr-041-利用者向けの停止手順は-readme-に書く) | 利用者向けの停止手順は README に書く | accepted | verify.md |
| 検証と文書契約 | [ADR-042](verify.md#adr-042-確率的な不具合の多数回テストは常設せず、環境変数で指定する手動の確認にする) | 確率的な不具合の多数回テストは常設せず、環境変数で指定する手動の確認にする | accepted | verify.md |
| 検証と文書契約 | [ADR-043](verify.md#adr-043-受け入れは自動テストで判定し、get-の-stdout-全体を見る) | 受け入れは自動テストで判定し、get の stdout 全体を見る | accepted | verify.md |
