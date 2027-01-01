---
genre: "夜間の無人実行（ichy-durable）"
slug: "autonomous"
---

# 夜間の無人実行（ichy-durable）

## ADR-001 夜間ランナーは試行ごとに新しい PdM のプロセスを起動し、再開の対象をパスで名指しする

- id: ADR-001
- status: accepted
- source: フェーズ1-ichy-durable最小構成 D-001
- 背景: `ichy-mode` は1セッション1タスクで、PdM のプロセスが落ちるか利用上限に当たると、朝まで止まったままだった。
- 決定: `bin/ichy-durable` は queue の順に1タスクずつ、試行ごとに別のプロセスで `ichy-mode` を起動する。再開のプロンプトには、題名と再開ファイルの絶対パスを書く。queue には slug と題名だけを持つ。
- 理由: 1つの長いセッションで全部を回すと、コンテキストが膨らみ、落ちると全部止まる。ランナーが `dispatch.sh` を直接呼ぶと、ループや掃除の判断を二重に持つ。題名の無い `続き` は、未完了が複数あると別のセッションに進みうる。パスは slug から引けるので、queue に持つと食い違う。
- 影響: claim はランナーではなく各 PdM が取る。残った子は `/proc` の走査で終わらせてから次へ進む。`/proc` が無い環境では警告だけになる。

## ADR-002 対話のスキル ichy-autonomous は差分だけを書く薄いものにし、ループの入口は ichy-durable にまとめる

- id: ADR-002
- status: accepted
- source: フェーズ1-ichy-durable最小構成 D-006
- 背景: 夜に流すには、複数タスクのセッショントークを先に済ませ、質問にまとめて答えておく必要がある。
- 決定: `ichy-autonomous` は `ichy-mode` の節名を挙げて従い、差分だけを書く。queue を作って案内を出したら終わり、サブエージェントもループも起動しない。`ichy-durable` は未完了の queue があれば再開し、無ければこの対話を開いて、終了後に無人のループへ入る。
- 理由: `ichy-mode` の手順を二重に管理しないためである。queue ができても対話を自動で終わらせないのは、利用者が読んでいる画面を消さないためである。
- 影響: `ichy-mode` の節名を変えると、参照の検査が落ちる。

## ADR-003 タスクの完了は「セッションのファイルが無く、PdM が 0 で終わった」ときだけとし、確認できなければ止める

- id: ADR-003
- status: accepted
- source: フェーズ1-ichy-durable最小構成 D-002
- 背景: `ichy-mode` は cleanup でファイルを消したあとに、ADR の処理と完了のコミットを行う。ファイルが無いことだけで完了とみなすと、コミットの前に落ちたタスクを飛ばし、未コミットの変更が次のタスクに混ざる。
- 決定: ファイルが無くても PdM が 0 以外で終わったとき、または起動し直したときに行が `running` でファイルが無いときは、`stopped`・exit 1 で止める。その次の起動では、利用者が確認したものとして進む。
- 理由: PdM の文章は当てにできないので、ファイルと終了コードで判定する。ファイルが消えたセッションは再開できず、人の確認が要る。
- 影響: コミットまで済んでいても、終了コードを受け取れなければ一度止まる。queue の `running` は「試行の結果を受け取っていない」という意味なので、安易に `pending` へ戻せない。

## ADR-004 利用上限は「当たった証拠」と「待つ時刻」を別の情報源から取る

- id: ADR-004
- status: superseded
- superseded-by: ADR-032
- source: フェーズ1-ichy-durable最小構成 D-003 フェーズ2-ichy-durable運用オプション D-006 フェーズ2-ichy-durable運用オプション D-007
- 背景: サブエージェントが上限に当たっても、PdM の終了コードにも stderr にも出ない。文言の時刻には日付が無く、形も変わりうる。7日枠は、短い待機を繰り返しても戻らない。
- 決定: 証拠は、`dispatch.sh` が残す記録、PdM の stderr の文言、usage API の使用率から取る。時刻は usage API の `resets_at` から取り、使えなければ 1800 秒待つ。7日枠は API の値を正とし、API が使えないときだけ文言で決めて exit 5 にする。上限の文言は `quota-fallback.sh` だけに置く。macOS では Keychain、認証ファイルの順に読み、Keychain の読み取りは10秒で打ち切る。期限切れのトークンは更新しない。
- 理由: 記録は PdM の報告文の解析より確実である。トークンの更新は Claude Code と競合し、ログアウトさせうる。Keychain の許可のダイアログで無人実行を止めないために、期限を付けた。
- 影響: usage API が使えない状態が続くと、待機が再開回数の上限で尽き、リセットの前に止まりうる。サブエージェントだけが上限に当たり API も使えないときは、枠の種類が分からない。Keychain のサービス名と形は第三者の情報による。

## ADR-005 従量課金には黙って移らず、移るのは利用者が指定した時刻より後の試行だけにする

- id: ADR-005
- status: accepted
- source: フェーズ1-ichy-durable最小構成 D-004 フェーズ2-ichy-durable運用オプション D-005
- 背景: 通常の一覧にはサブスクと従量課金が混ざり、上限のときに既存のフォールバックが従量課金の候補へ移る。「しばらく待ち、間に合わなければ従量課金を使う」もできなかった。
- 決定: 既定の `wait` は、課金種別が `subscription` の要素だけを書いた一時の models.conf を `ICHY_SETUP_CONFIG` で渡して動かす。1件も無ければ exit 2 とする。`--payg-after HH:MM` があれば、その時刻より後の試行だけを1回だけ `payg` に切り替え、再開回数を 0 に戻す。
- 理由: 利用者が時刻を指定したことを、その時刻からの許可とみなす。7日枠で常に切り替える案は、指定より前に従量課金を使うので退けた。
- 影響: 通常の models.conf は変わらない。親の継承は最後の候補に残るので、PdM のモデルが従量課金なら従量課金に戻りうる（許容済み）。実行中の試行は打ち切らない。

## ADR-006 質問で止まったタスクの変更は stash に退避し、作業ツリーが綺麗だと確かめられたときだけ次へ進む

- id: ADR-006
- status: superseded
- superseded-by: ADR-031
- source: フェーズ2-ichy-durable運用オプション D-001
- 背景: 1つのタスクが質問で止まると、残りのタスクを始めなかった。未コミットの変更が残った作業ツリーで次のタスクを始めないためである。
- 決定: `--on-question park` を足す（既定は `stop`）。始める時点で作業ツリーが綺麗だったタスクの変更だけを、1つの stash entry に退避し、綺麗だと確かめてから `parked` にして進む。確かめられなければ、全体を止める。セッションファイル、claim、ランの記録は退避しない。
- 理由: タスクごとの worktree は、`ichy-mode` の前提と合わず作り直しになる。WIP コミットは、次のタスクの土台に未完成の変更を入れる。変更が無いときだけ park する案は、ほぼ使えない。
- 影響: 完了を確認できない停止とクラッシュの繰り返しは park しない。`/proc` の無い macOS では、PdM の起動後の park ができない。`parked` を含む queue を旧版に渡すと exit 2 になる。

## ADR-007 退避した変更は、一時ディレクトリの試しが通ったときだけ戻し、失敗しても戻す処理をしない

- id: ADR-007
- status: accepted
- source: フェーズ2-ichy-durable運用オプション D-002
- 背景: apply に失敗したあとに元へ戻す処理から、戻し残しか、他人の変更を消す経路が、レビューのたびに見つかった。
- 決定: 一時ディレクトリの作業ツリーと別の index で同じ apply を試し、失敗したら本物の apply をせずに `conflict` とする。書くパスに git が追跡していないものがあるときも同じにする。直前に、綺麗かどうかと HEAD をもう一度見る。それでも失敗したら、何も戻さず、何も消さない。
- 理由: git が断ったあとに残った変更は、ほかのプロセスのものと区別できない。戻す処理を無くせば、消す経路もまとめて無くなる。git は無視されたファイルを黙って上書きするので、事前に確かめるしかない。
- 影響: 安全側に倒れるので、競合しない entry も `conflict` になりうるが、entry は残る。復元の処理を変えるときも「確かめられなければ apply をしない」「失敗したら何も消さない」の2つは崩さない。

## ADR-008 起動し直したときは、最後に作業ツリーを使ったタスクを runner.log から決め、別のタスクなら始めない

- id: ADR-008
- status: accepted
- source: フェーズ2-ichy-durable運用オプション D-003
- 背景: park が入ると、中断したタスクより前に park 済みのタスクが残る。起動し直すと、後のタスクの未コミットの変更が残った作業ツリーで、前のタスクが始まった。
- 決定: タスクの最初の試行の前に、`runner.log` の記録の順から作業ツリーの持ち主を決める。別の未完了のタスクが持ち主で、綺麗だと確かめられなければ、`other-task-changes`・exit 1 で止める。復元の前に `begin` の行を書く。
- 理由: queue の行は起動のたびに `pending` に戻るので、行から決めると、中断したタスク自身の続きまで止まる。`begin` があれば、復元の途中で落ちても持ち主が分かる。
- 影響: 利用者が自分で戻した変更は、中断したままのタスクの変更と区別できず、安全側に止まる。別の queue の中断が残した変更は検査しない。

## ADR-009 前のフェーズが park されたら後のフェーズを保留にし、park か保留が残ったランは exit 8 で終える

- id: ADR-009
- status: accepted
- source: フェーズ2-ichy-durable運用オプション D-004
- 背景: queue には、フェーズに分けた依存のあるタスクと、無関係なタスクが並ぶ。
- 決定: タスクメモのフェーズの行から前のフェーズを引き、この起動で park か保留になったものがあれば、起動せず `pending` のまま次へ進む。一覧が欠けていて分からないときも、park か保留があれば保留にする。最後まで進んで park か保留が残れば exit 8 とする。
- 理由: 土台の無いまま後のフェーズを実装させないためである。exit 1 では途中で止まったことと、exit 0 では全件完了と区別できない。
- 影響: フェーズ以外の依存は見ない。途中で全体を止めたときは、止めた理由の終了コードを返す。

## ADR-010 進捗はイベント行と実行中の1行更新の両方で見せる

- id: ADR-010
- status: accepted
- source: ichy-durable-が実行中の進捗を端末に表示する D-001
- 背景: `ichy-durable` は実行中に端末へ何も出さず、動いているか分からないため、夜間実行の試行が SIGINT で中断された。進捗はログと summary にしか無かった。
- 決定: タスクの開始・完了・待機・退避・停止などをイベント行で出し、端末では現在の状態を1行で書き換える。
- 理由: 無出力では動作中かどうかを利用者が判断できないため。両方を出すことはユーザの確定した指定である。
- 影響: stdout が非 TTY のときは制御文字を出さない。`summary.txt` の書式と stderr の `summary:` 行は変えない。状態行の表示と消去は pty のテストで確かめる。

## ADR-011 進捗は既定で表示し、--no-progress で止める

- id: ADR-011
- status: accepted
- source: ichy-durable-が実行中の進捗を端末に表示する D-002
- 背景: 既定で出すか、フラグを付けたときだけ出すかで、リダイレクトやログ取りの使い方の結果が分かれる。
- 決定: 既定で表示し、不要なときは `--no-progress` で止める。
- 理由: 無出力が問題の発端であり、ユーザは表示が不要な時に止める手段を指定した。
- 影響: 表示を前提にしない既存テストは `--no-progress` を付ける。表示の行を確かめるテストは付けずに走らせる。

## ADR-012 表示の失敗ではランナーを止めない

- id: ADR-012
- status: accepted
- source: ichy-durable-が実行中の進捗を端末に表示する D-003
- 背景: 実行中の stdout への書き込みを足したことで、`| head` や `| tee` の読み手の終了、端末の切断、`LC_ALL=C` での整形の失敗が、`set -e` や SIGPIPE でランナーを途中終了させた。
- 決定: 進捗の出力は1つの関数にまとめ、書けなければ進捗だけを止めて続行する。SIGPIPE は書き込みの間だけ `trap ':' PIPE` で受ける。整形が失敗したら状態行を空にする。
- 理由: 表示は補助であり、途中終了すると `summary.txt` が `running` のまま残って後続タスクが実行されず、ロック解放後に子 `pi` が残ることもある。`trap '' PIPE` は無視が子 `pi` に引き継がれるので使わない。
- 影響: パイプの早期終了、pty の切断、`LC_ALL=C` の各ケースを統合テストに持つ。

## ADR-013 状態行は題名だけを表示幅で切り、端末幅に収める

- id: ADR-013
- status: accepted
- source: ichy-durable-が実行中の進捗を端末に表示する D-005
- 背景: 題名を文字数で切るだけでは、全角の題名が端末幅を超えて折り返した。
- 決定: 端末の桁数（取れなければ80）を読み、接頭辞と接尾辞は残して題名だけを表示幅で切る。
- 理由: `\r\033[K` は折り返し後の行しか消さず、折り返すと更新のたびに行が増える。
- 影響: 60桁の pty と全角の長い題名のテストを持つ。桁数は試行や待機の開始時に1回だけ読む。

## ADR-014 総経過時間は進捗の各行・終了行・summary.txt の elapsed: 行に出す

- id: ADR-014
- status: accepted
- source: ichy-durable-の総経過時間表示 D-001
- 背景: ichy-durable は進捗行に時刻を、summary.txt に開始・終了の ISO 時刻を出すが、起動からの総経過時間は分からなかった。
- 決定: 進捗イベント行（終了行を含む）を `[HH:MM:SS +<累計経過>]` にし、summary.txt の `ended:` の直後に `elapsed:` 行を足す。
- 理由: ichy-durable の起動からの合計を常に分かるようにするため。
- 影響: README.md と進捗・summary のテストを更新した。`--no-progress` の stdout は空のままで、summary.txt には `elapsed:` が入る。runner.log、端末の状態行、終了コード、待機・再開・park の挙動は変えていない。

## ADR-015 ichy-autonomous で選び直したときは、そのタスクだけを対象から外す

- id: ADR-015
- status: accepted
- source: タスクメモの質問に別のタスクを選び直す選択肢を足す D-002
- 背景: `ichy-autonomous` は同じセッショントークを使い、複数のタスクを順に聞いて全部の ASK を `ready` にしてから queue を作る。1件の依頼を前提にした記述では、残りのタスクの扱いが決まらなかった。
- 決定: そのタスクだけを外し（ASK は `in-progress` のまま、claim は解放）、確定済みと未着手のタスクは残す。出し直した一覧で選んだタスクは差し替えとして追加し、外した slug は `run-queue.sh create` に渡さない。
- 理由: 出し直した一覧の答えを依頼全体とみなすと、確定済みのタスクが queue から漏れて無人実行されない。外したタスクを残すと、`in-progress` の ASK を理由に `run-queue.sh create` が exit 1 になり、queue 全体が作れない。
- 影響: `skills/ichy-autonomous/SKILL.md` と `test/ichy-autonomous/test-skill-doc.sh`（記述の確認と、記述を消すと落ちる否定検査）を変えた。

## ADR-016 子の工程とモデルは、試行ごとのタイトル状態ファイルと PdM のスナップショットから読む

- id: ADR-016
- status: accepted
- source: ichy-durable-の進捗に工程とモデルを表示する D-001
- 背景: `ichy-durable` は、今どの工程をどのモデルで処理しているかを表示・記録する。`dispatch.sh` の stderr の `dispatch: model ...` 行は、pi の bash ツールの出力なので pi の stderr に出ない。
- 決定: 各試行の pi に `ICHY_MODE_TITLE_STATE` と `ICHY_MODE_PDM_BASELINE_FILE` を `<実行ディレクトリ>/stages/<attempt>/` 配下のパスで渡し、そのファイルを読む。`dispatch.sh` の stderr は解析しない。
- 理由: stderr は `ichy-durable` から読めない。状態ファイルのパスは環境として子の bash へ引き継がれるので、試行ごとに既知のパスを渡せば PdM のセッション ID を知らなくても読める。
- 影響: 呼び出し元の値は使わず、試行用のパスに差し替わる。`--async` の子が使う `title-<run id>` も読み、期限切れ・symlink・ディレクトリは無視する。

## ADR-017 `spec` 工程は、`dispatch.sh` がタイトル状態ファイルの4行目に書く role で区別する

- id: ADR-017
- status: accepted
- source: ichy-durable-の進捗に工程とモデルを表示する D-003
- 背景: `dispatch.sh spec` は skill を `ichy-execute` として書くので、skill だけでは仕様と実装がどちらも `execute` になる。ユーザが確定した工程名には `spec` がある。
- 決定: `dispatch.sh` が状態ファイルの4行目に role を書き、`ichy-durable` は role が `spec` なら工程を `spec` にする。
- 理由: 残課題として記録するだけでは確定した回答と食い違い、ユーザの合意も無い。既存の読み手は1〜3行目だけを読むので、4行目の追加は壊さない。
- 影響: 状態ファイルは4行になった。

## ADR-018 待ちの方法を bash の版で分け、bash 4 以降は固定 fd の read -t、bash 3.2 は python3 で待つ

- id: ADR-018
- status: accepted
- source: ichy-durable-の-exec-{fd}-を-bash-3.2-で動く書 D-001
- 背景: bin/ichy-durable の wait_current_pi は exec {wait_fd}<> <(...) と小数の read -t を使っていた。bash 3.2（macOS 既定）はどちらも受け付けず、pi の起動直後に止まっていた。CI の verify-bash32 も test-durable-park.sh と test-durable-progress.sh で失敗していた。
- 決定: bash 4 以降は fd 8 を固定で開き、read -r -t <小数> -u 8 で待つ。bash 3.2 では、INT を無視したサブシェルの中の python3 で同じ間隔だけ待つ。
- 理由: bash 3.2 で read -t 1 を使うと、待ちが最長1秒になり、工程の変化を取りこぼす。すべての bash で python3 を使うと、新しい bash でも 0.1 秒ごとにプロセスが増える。python3 での待ちは wait_pi_exit に前例がある。
- 影響: 待ちの間隔（0.1 秒、端末では 0.5 秒）、sleep コマンドを使わないこと、待ちの子が INT を受けないことは変わらない。fd 8 はこの待ちが使う（fd 9 は端末用）。bash 3.2 では待つたびにプロセスが1つ増える。test-durable-signal.sh の 1a が、pi の実行中の INT を検査する。

## ADR-019 read -t の間は信号を記録だけにし、read を抜けてから処理する

- id: ADR-019
- status: accepted
- source: ichy-durable-の-exec-{fd}-を-bash-3.2-で動く書 D-002
- 背景: bash 5.2 と 5.3 では、read -t の実行中に trap が動くと、read の期限切れが trap の残りを捨てて次の行へ戻る。そのため、pi の実行中の Ctrl-C や TERM で ichy-durable が終了せず、2回目の試行を始めていた。INT と TERM は無視に変わったままなので、もう一度送っても止まらなかった。bash 3.2 への対応より前からある不具合である。
- 決定: read の直前に HOLD_SIGNALS=1 を置き、直後の release_signals で記録した信号を処理する。
- 理由: 既にある保留の仕組みで済み、プロセスも待ちの間隔も増えない。read の外で処理すれば、期限切れに打ち切られない。
- 影響: 信号の処理は、read を抜けるまで最長で待ちの間隔だけ遅れる。wait_current_pi の呼び出しは、保留を解いた状態で行う必要がある（入れ子にしない）。bash 3.2 の経路は変わらない。

## ADR-020 pi を待つ間に毎回通る処理では、bash 3.2 がシグナルを失う書き方を使わない

- id: ADR-020
- status: accepted
- source: ichy-durable-の停止シグナルの取りこぼしを直す D-001
- 背景: bash 3.2 で動く ichy-durable は、pi の実行中に届いた INT / TERM をまれに失い、止まらずに続けた。CI の verify-bash32 では test-durable-park.sh が exit 8, expected 130（または 143）で失敗した。原因は2つある。(1) continue / break の処理中に trap が実行されると、中のコマンドがすべて飛ばされ、シグナルは処理済みになる（INT と TERM）。(2) 前景のコマンドやコマンド置換の子を回収する間に届いた INT は、記録だけされて trap が動かない（INT だけ）。待ちのループは 0.1 秒ごとに両方を通っていた。
- 決定: wait_current_pi が毎回通る処理から continue / break、前景のコマンド、コマンド置換を除く。間隔はバックグラウンドの python3 と wait で待ち、その pid を WAIT_SLEEP_PID に入れる。関数の結果は REPLY で返し、bash 4.2 より古いときの現在時刻は CLOCK_BASE + SECONDS で求める。例外は stage_apply のコマンド置換で、工程が変わったときだけ通るので残す。
- 理由: trap の中のコマンドが1つも実行されないので、on_signal の中を直しても効かない。前景の待ちを wait にするだけ、continue を除くだけの版は、計測でどちらもシグナルを失った。テストの再試行や期待値の緩和は、利用者の環境でも起きる不具合を隠す。
- 影響: bin/ichy-durable の stage_find_title_file、stage_from_skill、stage_poll、wait_current_pi が変わった。待ちのジョブは、既存の stop_for_signal が WAIT_SLEEP_PID で片付ける。タイトル状態ファイルの選び方、終了コード、進捗の表示は変えない。待つ間に毎回は通らない continue / break は対象外で、そこでは今も失われうる。

## ADR-021 途中で捨てられた終了処理は、待ちのループでやり直す

- id: ADR-021
- status: accepted
- source: test-durable-park.sh-がまれに終わらない原因を直す D-001
- 背景: ichy-durable は INT / TERM を届いていても止まらないことがあった。read -t の間に trap が動き、その途中で期限が切れると、bash は trap の残りを捨てる。先頭で INT / TERM を無視にしているため、以後は KILL が要る。直接の原因の read -t は先に消えていたが、捨てられた場合に止まらない分岐は残っていた。
- 決定: 終了処理の開始を STOPPING_SIGNAL に記録し、resume_stop を待ちのループ（pi の実行中と再開待ち）で呼んで続きをやり直す。新しい試行も wait の記録もせず、行は pending に戻し、INT は 130、TERM は 143 で終わる。
- 理由: テストの時間上限だけではランナーの弱点が残る。on_signal を記録だけにして処理をすべてループへ移すと、待ち以外で受けた停止が遅れ、変更が大きい。先の待ち方の修正に頼るだけでは、捨てられたときに止まらない。
- 影響: bin/ichy-durable の on_signal が stop_for_signal と分かれた。やり直しに備え、queue の行は running だけでなく pending でも書き直す。待ち以外の場所（残プロセスの掃除など）で捨てられた場合は、次の待ちに入るまで止まらない（そこで捨てられる例は未確認）。終了コードと行の状態の仕様は変えない。

## ADR-022 bash 5.2 の trap の不具合は避けず、EXIT trap の異常終了の後始末で対処する

- id: ADR-022
- status: accepted
- source: bash5.2のコマンド置換中の信号を調べる D-001
- 背景: bash 5.2 では `$(...)` の解釈中に届いた INT / TERM の trap が構文解析に失敗し、`set -e` の `ichy-durable` が exit 2 で終わる。行は `running` のまま残り、`pi` が生き残ったままロックが外れうる。
- 決定: 対処する。`on_exit` が `pi` と子孫を止め、行を `pending` に戻し（状態を読めなければ `running` のまま）、summary と `runner.log` に `abnormal exit` を残してロックを解放する。後始末は停止の経路と `teardown_attempt` で共有する。
- 理由: 現状維持は `pi` が残る経路が残る。コマンド置換の除去は40か所を超え、再発もする。待ちの経路だけの除去は確率が下がるだけである。trap の文字列の工夫では避けられず、bash 5.2 の拒否は主要な配布版が使えなくなる。
- 影響: `bin/ichy-durable` の EXIT trap、`docs/durable*.md`、durable のテスト。正常終了と停止の経路の出力は変えない。queue と summary の形式は変えない。

## ADR-023 異常終了の終了コードは 130 / 143 に直さず、元の値を保つ

- id: ADR-023
- status: accepted
- source: bash5.2のコマンド置換中の信号を調べる D-002
- 背景: trap が実行されないので、どの信号が届いたかが分からない。
- 決定: 元の終了コードのまま後始末する。停止の処理の途中で終わったとき（`STOPPING_SIGNAL` あり）だけは 130 / 143 にし、通常の停止の結果を表示する。
- 理由: 信号が分からないまま停止のコードに直すことはできない。
- 影響: bash 5.2 では TERM の停止がまれに exit 2 になる。テスト 2b は、解析失敗の stderr、`abnormal exit (status 2)`、`result: 2 abnormal exit` がそろう場合だけ exit 2 も合格にする。

## ADR-024 HUP と PIPE は exit 129 / 141 の trap を張り、記録する値を実際の終了コードに合わせる

- id: ADR-024
- status: accepted
- source: bash5.2のコマンド置換中の信号を調べる D-003
- 背景: trap の無い信号で終わるとき、EXIT trap が見る `$?` は直前のコマンドの値で、summary と `runner.log` に `0 abnormal exit` が残った。
- 決定: HUP と PIPE に終了コードを指定する trap を張る。後始末と完了の案内の出力中は両方の影響を受けないように無視する（HUP は停止の処理中も無視する）。
- 理由: 0 は成功の値なので原因を取り違える。途中で終わること自体は変えず、記録だけを合わせる。
- 影響: `progress_write` は `trap - PIPE` ではなく同じ trap を戻す。ヘッダの終了コードに 129 を足した。

## ADR-025 park の save は、起動時の .gitignore の自動コミット1つ分の HEAD の前進を許す

- id: ADR-025
- status: accepted
- source: gitignore-の自動コミットと-park-の-head-moved-を直す D-001
- 背景: `.pistack/.gitignore` の無いリポジトリで `ichy-durable --on-question park` を最初に使うと、baseline を取ったあとに ichy-mode の起動がそのファイルを自動コミットして HEAD が進み、park の `head-moved` 検査で全体が `stopped` になった。
- 決定: `park-worktree.sh save` の HEAD の検査で、HEAD が「自動コミット」で、その親が base_head か origin の既定ブランチに含まれる（クラウドの fast-forward の後）場合は退避する。自動コミットの作り方と `bin/ichy-durable` の base_head の取り方は変えない。
- 理由: durable が baseline の前に `.gitignore` を作る案は、作成処理の呼び出し元が増え、コミットを runner が行うことになる。baseline を取り直す案は、子プロセスの中で起きるコミットを runner が知れない。
- 影響: `park-worktree.sh`、`test/ichy-autonomous/`、park の停止条件を書いた README の日英・`docs/durable.md` と `docs/durable.en.md`・`shared/hosts.md`。退避・復元の終了コードと stdout の形は変わらない。クラウドで分岐を取り込んでマージコミットができる場合は `head-moved` のままである。

## ADR-026 「自動コミット」はコミットの中身で判定し、件名は見ない

- id: ADR-026
- status: accepted
- source: gitignore-の自動コミットと-park-の-head-moved-を直す D-002
- 背景: park が許すコミットを広く取ると、タスク自身のコミットまで退避してしまう。
- 決定: 親が1つで、差分が `<cwd>/.pistack/.gitignore` の追加1件だけで、内容が `tmp/` の1行のコミットに限る。
- 理由: 件名は commit-msg hook が書き換えうる。
- 影響: 別のコミットが上下にある、別ファイルを同じコミットにした、内容が違う、既存の `.gitignore` の変更、マージコミットは、これまでどおり `head-moved` で何も変えない。

## ADR-027 queue の準備は端末の対話だけが行い、全フェーズを `ready` にして番号順に入れる

- id: ADR-027
- status: accepted
- source: フェーズ分割時のキュー準備 D-002
- 背景: 夜間実行の queue は端末の `ichy-durable` が開く対話だけが作る。従来の `ichy-autonomous` は、選んだフェーズだけを queue に入れて残りを残していた。
- 決定: 対話でフェーズに分けたら、全体の未決の論点を1回だけ先に聞いて全 ASK に記録し、全フェーズ固有の質問を番号順に聞いて全 ASK を `ready` にし、番号順に queue へ入れる。チャットで分割されて `in-progress` で残った ASK は、一覧から番号でまとめて選び、順に質問して `ready` にしてから入れる。
- 理由: queue を用意する場所を端末の対話に限るためである。全フェーズを先に聞けば、無人実行の途中で次のフェーズの質問に止まらない。
- 影響: 選んだフェーズだけを queue へ入れる規則は廃止した。`run-queue.sh create` が `in-progress` の ASK を拒む振る舞いは変えない。

## ADR-028 `ichy-autonomous` の差分は、`ichy-mode` のどの項を置き換えるかを明示する

- id: ADR-028
- status: accepted
- source: フェーズ分割時のキュー準備 D-004
- 背景: `ichy-autonomous` は `ichy-mode` の節にそのまま従い、差分だけを書く。上書きの範囲を書かなかった差分は、引き継いだ節の「質問はしない」「`in-progress` のまま残す」「端末を案内する」と衝突した。
- 決定: 差分には、置き換える節と項（「フェーズへの分割」の「質問」「閉じ方」「進める範囲」「報告」）と、置き換えたあとの振る舞いを書く。
- 理由: 範囲を書かないと、エージェントが引き継いだ節に従って ASK を `in-progress` のまま残し、`run-queue.sh create` が拒んで対話を終えられない。
- 影響: 衝突しないことを文言のテストで検査する。

## ADR-029 回帰で止まり再 fix が使用済みのときは、再レビューから queue へ進む手順を案内する

- id: ADR-029
- status: accepted
- source: arena-の候補の一部が失敗しても続ける D-003
- 背景: ichy-durable は、再開しても同じ所で止まる場合にも「続ける: `ichy-durable --queue <id>`」とだけ案内していた。「続き」も、コードを直しただけでは `next=stop-regression` で止まる。
- 決定: `loop-next.sh --request resume` が `next=stop-regression` を返したときだけ、summary と stderr に、(1) 人が回帰の扱いを決めて直す、(2) 対象のパスを名指しして同じタイトルで再レビューを頼む、(3) `ichy-durable --queue <id>` で完了まで進める、の順で出す。ほかの停止理由と、判定に失敗したときの案内は変えない。
- 理由: 再開の判定は REVIEW の状態だけを見て、コードの変更を見ない。題名の無い依頼や題名だけの依頼は再開と見なされるので、パスで対象を明示する必要がある。指摘が無くなったセッションは未完了の一覧に出ないので、「続き」ではなく queue を使う。
- 影響: SPEC の無いセッションでは、再レビューのあと queue が `stuck` になり進まない。queue のタスクは通常 SPEC を作るので、起きにくい。

## ADR-030 残りのタスクを先に進める案内は、止まったタスクの変更を park-worktree.sh save で退避してから再開する形にする

- id: ADR-030
- status: accepted
- source: arena-の候補の一部が失敗しても続ける D-004
- 背景: `--on-question stop` などで全体が止まると、止まったタスクの変更は作業ツリーに残る。`--on-question park` は開始時に綺麗でない作業ツリーを退避しないので、それだけでは進まない。
- 決定: ランナーと同じキーで `park-worktree.sh save` を実行してから再開するコマンドを案内する。実際に進む条件（ほかに未完了のタスクがある、git の作業ツリー、退避の entry が無い、残プロセスを調べられる）のときだけ出す。
- 理由: 次の起動が退避を戻して再試行し、止まれば退避して次へ進むので、変更を失わない。手動の `git stash` は、タスクが変更の無いまま再試行され、戻す手間も残るので却下した。queue の行を飛ばす新しいオプションは範囲外とした。
- 影響: 止まったタスクはもう一度試される。案内のコマンドを summary から取り出して実行するテスト（test-durable-park.sh）がある。

## ADR-031 止まったタスクは既定で退避して次へ進み、次のタスクも止まる原因のときだけ全体を止める

- id: ADR-031
- status: accepted
- source: ichy-durable-で1つのタスクが止まっても既定で次へ進む D-001 ichy-durable-で1つのタスクが止まっても既定で次へ進む D-002
- 背景: `--on-question` の既定は `stop` で、queue のタスクが1つ止まると残りのタスクが始まらなかった。クラッシュの繰り返しは `park` を指定しても全体を止めていた。
- 決定: `--on-question` の既定を `park` にし、全体を止めたいときだけ `stop` を指定する。質問や回帰での停止に加え、クラッシュで max-resumes に達したタスクも park の対象にする。利用上限で max-resumes に達したときは park せず、`stopped`・exit 1 で全体を止める。原因は上限に達した時点の最後の試行で決める。退避の条件は変えない。始める時点で作業ツリーが綺麗だったタスクの変更だけを1つの stash entry に退避し、綺麗だと確かめてから `parked` にして進み、確かめられなければ全体を止める。セッションファイル、claim、ランの記録は退避しない。
- 理由: 無人実行で、1つの停止が残りのタスクを巻き込まないようにするためである。クラッシュはそのタスクに閉じた問題でありうるが、利用上限は次のタスクも同じ上限に当たる。タスクごとの worktree は `ichy-mode` の前提と合わず作り直しになり、WIP コミットは次のタスクの土台に未完成の変更を入れるので、退避は stash で行う。
- 影響: 止まったタスクが残ったランは exit 8 で終わる。完了を確認できない停止と state-error は全体を止めたままである。環境が原因のクラッシュでは、残りのタスクも1件ずつ上限まで失敗する。git の作業ツリーでない場所と、`/proc` の無い macOS での PdM の起動後は park できず、止まれば exit 1 になる。クラッシュで park したタスクの summary は、質問への回答ではなくログの確認を案内する。`parked` を含む queue を旧版に渡すと exit 2 になる。

## ADR-032 利用上限は証拠と時刻を別の情報源から取り、時刻が分からなければ 900 秒から倍々、最大 7200 秒で待つ

- id: ADR-032
- status: accepted
- source: ichy-durable-で1つのタスクが止まっても既定で次へ進む D-003
- 背景: サブエージェントが上限に当たっても、PdM の終了コードにも stderr にも出ない。文言の時刻には日付が無く、形も変わりうる。時刻が取れないときは 1800 秒の固定で待ち、リセット時刻が過ぎていればすぐ起動し直していた。利用上限は、長く待てば復旧する見込みがある。
- 決定: 証拠は、`dispatch.sh` が残す記録、PdM の stderr の文言、usage API の使用率から取る。時刻は usage API の `resets_at` から取り、未来ならその時刻（+60 秒）まで待つ。分からないか過ぎているときは、900、1800、3600、7200、7200 秒と延ばす。段は、クラッシュ、次のタスク、従量課金への切り替えで 900 秒に戻し、リセット時刻まで待った回は進めない。利用上限の再開も max-resumes に数える。7日枠は API の値を正とし、API が使えないときだけ文言で決めて exit 5 にする。上限の文言は `quota-fallback.sh` だけに置く。macOS では Keychain、認証ファイルの順に読み、Keychain の読み取りは10秒で打ち切る。期限切れのトークンは更新しない。
- 理由: 記録は PdM の報告文の解析より確実である。利用上限は時間がたてば復旧しうるので、間隔を延ばしてリトライする。1800 秒から最大 18000 秒（合計約12.5時間）の案は、長すぎるとして退けた。トークンの更新は Claude Code と競合し、ログアウトさせうる。Keychain の許可のダイアログで無人実行を止めないために、期限を付けた。
- 影響: 既定の max-resumes 5 では、時刻の分からない待ちの合計は5時間45分で、使い切ると全体が止まる。usage API が使えない状態が続くと、リセットの前に止まりうる。サブエージェントだけが上限に当たり API も使えないときは、枠の種類が分からない。Keychain のサービス名と形は第三者の情報による。

