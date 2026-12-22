---
title: "verifyの並列化と待ち時間の短縮"
number: 002
date: 2026-12-22
reviewer: "agent"
target: "git diff origin/main...HEAD (2d71c73)"
scope: "scripts/verify.sh の並列化と、テスト4本の変更。全件"
severity: { critical: 0, high: 0, medium: 4 }
status: superseded
supersedes: []
---

# REVIEW: verifyの並列化と待ち時間の短縮

## 対象と範囲

- 対象: `scripts/verify.sh`、`test/tooling/test-verify.sh`、`test/ichy-mode/test-dispatch.sh`、`test/ichy-mode/test-dispatch-async.sh`、`test/ichy-mode/test-session-claim.sh`
- 範囲外: 案 C（プロセス起動の削減）、スキルのスクリプト、CI の構成
- 参照した根拠: `2026-12-22-verifyの並列化と待ち時間の短縮-001-SPEC.md`、`.pistack/adr/verify.md` ADR-021 / ADR-024、最小リポジトリでの再現（bash 5.2.21、Linux、4コア）

## 要約

判定: 要修正（critical / high は無し、medium 4件）。
失敗や未実行のテストを合格と報告する経路は見つからなかった。待ちの短縮で検査の内容は減っていない。
残る欠陥は、中断と切断のときの振る舞い（R-001、R-002）、大きい出力の混在（R-003）、INT のテスト不足（R-004）である。

## 指摘事項

### R-001 [medium] 端末を閉じる（SIGHUP）と、動いているテストが残る
- 観点: errors
- 場所: scripts/verify.sh:235-237
- 問題: `set -m` でワーカーが verify とは別のプロセスグループになった。端末の切断で届く SIGHUP はワーカーに届かず、trap は INT と TERM だけなので、verify だけが終わる。
- 失敗シナリオ: 端末で `./scripts/verify.sh` を実行中に、端末や SSH の接続を閉じる。verify は消えるが、動いていたテスト（最大で並列数分）と子は終わるまで動き続ける。止まらないテストなら残り続ける。変更前はテストが verify と同じフォアグラウンドのグループにいたので、カーネルの SIGHUP が届く位置にあった。
- 根拠: `sleep 61.5` を実行するテスト1本のリポジトリで、pty の master を閉じた1秒後に `sleep 61.5` が残っていた。`kill -HUP <verify>` でも verify は 129 で終わり、テストと `sleep` が残った。新しいテストは始まらない（作業ディレクトリが消えて `mkdir` が失敗するため）。
- 修正案: HUP の trap を足し、`stop_workers` のあと exit 129 にする。3つの trap の中で無視するシグナルにも HUP を加える。
- 確認方法: `case_term_stops_tests` を HUP でも実行し、exit 129、子が残らないこと、一時ディレクトリが残らないことを見る。
- 状態: fixed

### R-002 [medium] 失敗のあとに中断すると、失敗したテストの名前も出力も失われる
- 観点: errors
- 場所: scripts/verify.sh:236-237, scripts/verify.sh:269-285
- 問題: 失敗の名前と出力は、全ワーカーが終わったあとにだけ出る。INT / TERM の trap は何も出さずに終わり、EXIT trap がログを消す。
- 失敗シナリオ: テスト A が失敗し、同時に動くテスト B が止まらない。画面には失敗の表示が何も出ない。利用者が Ctrl-C で止める、または実行側の時間制限が TERM を送ると、A の失敗も、止まっていた B の名前と途中の出力も出ないまま消える。FR-002（失敗したテストはすべて名前・終了コード・出力を出す）を満たさない。変更前は出力が逐次に流れ、失敗はその場で見えた。
- 根拠: `test-a.sh` が `reason of a` を出して exit 1、`test-b.sh` が `b progress` を出して `sleep 60` するリポジトリで `VERIFY_JOBS=2 timeout 3 ./scripts/verify.sh` を実行した。最後の行は `verify: OK: bash -n test/*/test-*.sh` で、`reason of a`、`b progress`、どちらのテスト名も出なかった。
- 修正案: 結果の集計（失敗の名前・終了コード・出力）を関数にし、中断の trap でも `stop_workers` のあと、作業ディレクトリを消す前に呼ぶ。終了コードの記録が無いテストは「中断時に実行中」として名前と途中の出力を出す。
- 確認方法: 上の2本のリポジトリで、A の失敗後に TERM を送る。exit 143 で、`reason of a`、`test-a.sh (exit 1)`、`test-b.sh` が出力にあることを見る。
- 状態: fixed

### R-003 [medium] パイプへの出力では、大きいテスト出力どうしが行の途中で混ざる
- 観点: correctness
- 場所: scripts/verify.sh:251
- 問題: 通ったテストのログを、各ワーカーが排他なしに `cat` で同じ stdout に書く。パイプへの書き込みは `PIPE_BUF`（Linux で 4096 バイト）を超えると不可分ではない。
- 失敗シナリオ: 4096 バイトを超えるログを出すテスト2本がほぼ同時に通り、verify の stdout がパイプ（CI、`| tee`、エージェントの実行環境）である。2本の出力が行の途中で混ざる。FR-003 を満たさない。
- 根拠: 約 360KB を出す2本を `VERIFY_JOBS=2` で動かし、読み手を1秒遅らせたパイプに流した。`b line of output from a line of output from test` のような行が出て、出力元の切り替わりは6回だった（混ざらなければ1回）。今の88本では通ったテストの出力は最大 1870 バイトなので、現時点では起きない。`case_parallel` の出力は1行ずつで、この欠陥を検出しない。
- 修正案: `cat` を排他する（作業ディレクトリ内の `mkdir` によるロックなど、bash 3.2 と BusyBox で動く方法）。ワーカーがロックを持ったまま異常終了しても、他のワーカーが待ち続けないようにする。
- 確認方法: `case_parallel` に、4096 バイトを大きく超える出力の2本を、遅い読み手のパイプで受ける検査を足す。それぞれの出力が連続していることを見る。
- 状態: fixed

### R-004 [medium] テストケース不十分: verify を SIGINT で止める経路が検査されていない
- 観点: tests
- 場所: test/tooling/test-verify.sh:660-694, scripts/verify.sh:236
- 問題: FR-004 は INT と TERM の両方を求めるが、`case_term_stops_tests` は TERM だけを送る。`case_sigint_not_ignored` はテスト側の trap の検査で、verify の中断は見ない。
- 失敗シナリオ: 変更で `scripts/verify.sh:236` の INT の trap が消える、または壊れる。別グループのワーカーには端末の Ctrl-C が届かないので、Ctrl-C のたびにテストが残る。それでも `test-verify.sh` は通る。
- 根拠: 複製から INT の trap の行を消すと、`test-verify.sh` は `all passed` で exit 0 だった。同じ複製の verify を pty で動かして Ctrl-C を送ると、`sleep 61.5` が残った。現在のコードでは残らず、exit 130 である。
- 修正案: 追加する自動テスト（integration）: `case_term_stops_tests` をシグナルと期待値の組（`TERM:143`、`INT:130`、R-001 の対応後は `HUP:129`）で回す。`&` で起動した verify は SIGINT を無視した状態になるので、`set -m` のサブシェルから起動する（`test-session-claim.sh` の `run_signal` と同じ方法）。自動化できない残余は無い。
- 確認方法: INT の trap を消した複製で、新しいケースが失敗することを見る。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（並列、失敗の伝播、本数の検証、TERM は網羅。INT、HUP、中断時の報告、大きい出力は無い）
- 追加すべき自動テスト: R-001 から R-004 の確認方法のとおり。どれも integration
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: `./scripts/verify.sh` と `./scripts/verify-bash32.sh` が exit 0

## 良い点

- 合格には「失敗の印が無い」「通った本数が全本数と一致する」の両方が要る。ワーカーの異常終了や `mkdir` の失敗は失敗になる。
- 待ちをファイルの出現に置き換え、「子の終了を待たずに戻る」検査は経過秒数に依存しなくなった。
- 実行した確認: verify 全体は88本が通り52.9秒。起動直後から時刻をずらして TERM を60回送り、すべて exit 143 で、残存プロセスと一時ディレクトリは0件。CPU を使い切る処理12本の負荷で、変更した3本のテストは各5回すべて通過。同32本の負荷で `test-dispatch.sh` は4回すべて通過。
- 対話シェルで `&` を付けて verify を起動しても、`set -m` による停止は起きない。

## 未確認・前提

- bash 3.2 / Alpine / macOS では実行していない。bash 3.2 は構文を読んだだけで、実行の確認は PdM の docker 検証に任せる。
- macOS の `test-dispatch.sh` と、`setsid` の無い環境での動作は未確認。
- 負荷の比較で、変更前の `test-session-claim.sh` は時間切れで測れていない。

## 次のアクション

- ichy-fix で R-001 から R-004 に対応する。R-001、R-002、R-004 は同じ trap とテストケースに触るので、まとめて直せる。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-22 / R-001 / HUP の trap を足した（exit 129）。EXIT でもワーカーを止めるので、出力先が閉じた場合も残らない / `case_interrupt HUP 129` pass。trap を消した複製では失敗 / `scripts/verify.sh`、`test/tooling/test-verify.sh`
- 2026-12-22 / R-002 / 失敗は起きた時点で名前と出力を出す。中断時は、動いていたテストを `(did not finish)` と途中の出力つきで出す / `case_interrupt` 3件 pass / 同上
- 2026-12-22 / R-003 / 表示を親プロセスだけが行う形に変えた。排他は不要になった / `case_parallel_large_output`（遅い読み手のパイプ、2本×6000行）pass / 同上
- 2026-12-22 / R-004 / 中断の検査を TERM / INT / HUP で回す。INT の trap を消した複製で失敗することを確認 / 同上
- 2026-12-22 / 追加発見（CI）/ bash 3.2 の CI で `test-findings-summary.sh` が1回失敗した。`fm … | grep -q` の書き手が SIGPIPE になる競合で、並列の負荷で現れた。同じ形の13か所をパイプなしに直し、`test-no-printf-grep-pipe.sh` の検査を printf 以外にも広げた / 対象テスト pass
- 2026-12-22 / 全体検証 / `./scripts/verify.sh` pass（88本）。bash 3.2 はプッシュ後の CI で確認する（ローカルはイメージを取得できず未確認）
