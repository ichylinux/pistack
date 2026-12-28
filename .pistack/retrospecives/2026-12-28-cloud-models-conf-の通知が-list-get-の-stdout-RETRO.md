---
title: "cloud-models-conf の通知が list / get の stdout に混ざるのを直す"
slug: "cloud-models-conf-の通知が-list-get-の-stdout"
session_date: 2026-12-28
date: 2026-12-28
session_id: "cloud-models-conf-の通知が-list-get-の-stdout/2026-12-28/2"
sessions:
  - "cloud-models-conf-の通知が-list-get-の-stdout/2026-12-28/2"
status: draft
---

# RETRO: cloud-models-conf の通知が list / get の stdout に混ざるのを直す

## 対象セッション

- slug: cloud-models-conf-の通知が-list-get-の-stdout
- セッション開始日: 2026-12-28

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 models.conf が古ければ v2 に変換してから、stdout 混入が残るか再評価する

- 背景: Cloud Agent でユーザストアに models.conf があるとき、list と get の stdout 先頭に pull 通知が混ざる問題は、models.conf を git config 形式の v2 にする前からあった。当初の範囲は申し送りから起こしており、ユーザが確かめていなかった。
- 決定: 範囲を変える。models.conf のバージョンが古ければ v2 に変換し、このクラウド環境で v2 を使う。変換が終わるまでこの実装は止め、変換後に再開する。変換後も stdout 混入が残っていれば当初の修正を進める。
- 理由: 古い版のまま直すと、変換後にこのタスクがまだ有効か分からない。変換は ichy-setup の作業で、このセッションでは変換しない。
- 影響: 変換後の再評価で models.conf は v2 であり、list と get cursor_pool の stdout には一覧の前に pull 通知が残っていたので、当初の修正を進めた。models.conf の再変換はこの作業の範囲外とした。

### D-002 pull 成功通知は stderr に出し、ichy-models.sh は変えない

- 背景: ユーザストアに models.conf があるとき、list と get の stdout の1行目に pull 成功通知が入り、2行目が一覧になっていた。呼び出し側は stdout を一覧として読む。pull の skip 通知は既に stderr だった。
- 決定: cloud-models-conf.sh の pull 成功通知を stdout から stderr へ移す。通知自体は出す。pull がストアから runtime へコピーする動作は維持する。ichy-models.sh は変更しない。
- 理由: list / get のときだけ pull の stdout を捨てると、直接の pull と show / set の前の pull は stdout のまま残り、同じ通知がコマンドごとに違う場所へ出る。通知を出さないと、起動ログからコピーの成否が見えなくなる。
- 影響: list と get の stdout は一覧1行だけになる。直接 pull したときの stdout は空で、成功通知は skip と同じ stderr に出る。show の stdout 先頭から pull 通知が消えるが、host: 以降の表示形式は変えない。list / get の終了コードは変えない。

### D-003 push 成功通知は stdout のままにする

- 背景: push の成功通知も stdout に出ており、set / unset / convert の stdout にもその行が出る。
- 決定: push 通知の扱いを変えない。
- 理由: 今回の範囲は list / get の stdout から pull 通知を外すことであり、push も stderr へ移す案は範囲外とした。
- 影響: push 成功時はこれまでどおり stdout に通知が出る。ストアが runtime の内容になる動作も変えない。

### D-004 受け入れは自動テストで判定し、get の stdout 全体を見る

- 背景: 既存の変換テストは pull が stdout に1行出す前提で、クラウド同期の get の最終行だけを見ていた。
- 決定: 受け入れは自動テストで判定する。クラウド同期の get は stdout 全体が一覧1行であることを見る。最終行だけを見る回避は残さない。
- 理由: 最終行だけを見ると、先頭に混ざった通知を見逃す。手動確認だけで完了にしない。
- 影響: 一時ストアと runtime を用意した list / get / pull / push / skip の検査を足し、変換テストのクラウド get を stdout 全体の検査に直した。

## 学び・教訓

- stdout をデータとして読むコマンドの前に走る同期は、通知を stdout に出さない。skip が既に stderr なら、成功時も同じ出し先に揃える。
- 「1行だけ」の契約は stdout 全体で見る。最終行だけを見るテストは、先頭の混入を見逃す。
- 既存問題を直す前に設定形式が古い可能性があるときは、形式を揃えてから問題が残るか再評価する。

## 再利用できるパターン

- 通知の混入は発生源の出し先を直し、呼び出し側で捨てない。skip と成功を同じストリームにする。
- クラウド同期の検査は、一時ディレクトリにストアと runtime を置き、設定ファイルの上書きを外し、ストアパスと pull 有効を指定して、list / get の stdout 全体と runtime の内容を見る。

## 想定外だったこと

- 期待: v2 に変換すれば stdout 混入も直るかもしれない。実際: 変換後も list と get cursor_pool の stdout 先頭に pull 通知が残っていた。備え: 変換後に再評価してから修正する。
- 期待: 既存テストが get の stdout を守っている。実際: 変換テストは最終行だけを見ていた。備え: 契約が1行なら stdout 全体を検査する。

## 次回への申し送り

- CI の全件は未実行。関連の ichy-setup テストは通った。
- 起動時 start スクリプトのログ収集方法はリポジトリに無く、pull 通知が stderr でも起動ログに残るかは見ていない。
- この環境では get pool と get claude_pool は未設定だった。一覧があるときの get pool は自動テストで確認した。get claude_pool の pull 有効の専用ケースは無いが、get は同じ経路で、pull はコマンド分岐の前に1回走る。
- push 通知は stdout のまま。show の表示形式は変えていない。
