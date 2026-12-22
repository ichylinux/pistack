---
title: "verifyの並列化と待ち時間の短縮"
number: 004
date: 2026-12-22
reviewer: "agent"
target: "git diff 9b076e7..HEAD -- scripts test (8460ac8) と scripts/verify.sh のテスト実行部分"
scope: "前回 R-001〜R-003 の解消確認と、修正分の全件"
severity: { critical: 0, high: 0, medium: 1 }
status: superseded
supersedes: ["2026-12-22-verifyの並列化と待ち時間の短縮-003-REVIEW.md"]
---

# REVIEW: verifyの並列化と待ち時間の短縮

## 対象と範囲

- 対象: `scripts/verify.sh`、`test/tooling/test-verify.sh`、`test/tooling/test-no-printf-grep-pipe.sh` の修正分と、`scripts/verify.sh` のテスト実行部分
- 範囲外: 案 C（プロセス起動の削減）、スキルのスクリプト、CI の構成
- 参照した根拠: 001-SPEC、003-REVIEW と対応ログ、HEAD（8460ac8）の GitHub Actions のログ（run 51051235661、51051245181）、最小リポジトリでの再現（Linux、4コア）

## 要約

判定: 要修正。前回の R-001〜R-003 は解消し、修正で入った欠陥は見つからなかった。
HEAD の CI は2回のうち1回、`verify` ジョブが失敗した。原因は verify.sh ではなく、`test-pistack-title.sh` の待ち方にある（R-001、新規）。

### 前回の指摘の確認

| 前回 | 結果 | 確認したこと |
| --- | --- | --- |
| R-001 | 解消 | `case_claim_without_mkdir` は HEAD で通り、修正前の verify.sh では前回と同じ `mv: cannot stat .../rc.tmp` で落ちる。40本を `VERIFY_JOBS=8` で6回動かし、毎回すべて1回ずつ動いた。ubuntu-26.04 の CI で `test-verify.sh` が2回とも通った |
| R-002 | 解消 | `rc` の読み取りを遅らせた `case_interrupt TERM 143` は HEAD で通り、修正前では `names the failed test` で落ちる。失敗の表示から 0〜9 ミリ秒後に TERM / INT / HUP を送る試行で、HEAD は120回中0回、修正前は60回中1回、名前が欠けた。HEAD では終了コードの誤り、一時ディレクトリの残り、二重表示も0回 |
| R-003 | 解消 | `scripts/verify.sh:180` は `<<<` になった。広げた検査器は修正前の行を検出し、HEAD では通る |

## 指摘事項

### R-001 [medium] `test-pistack-title.sh` がモデル行の出力を待たずに調べ、CI の verify が落ちる
- 観点: tests
- 分類: 新規（fix と無関係）。該当のテストと `dispatch.sh` は、修正の差分でもこのセッションの差分でも変わっていない
- 場所: test/tooling/test-pistack-title.sh:1477-1481
- 問題: テストは状態ファイルができるのを待ち、直後に stderr のモデル行を1回だけ `grep` する。`skills/ichy-mode/scripts/dispatch.sh` は状態ファイルを書いた（526行）あとで、モデル行を出す（527行）。その間に `grep` が走ると、正しい dispatch でも失敗になる。
- 失敗シナリオ: 負荷のある環境で verify を実行し、`dispatch.sh` が526行と527行の間で待たされる。テストは空の stderr を調べて `did not print the model line` で exit 1 になり、verify 全体も exit 1 になる。製品の欠陥が無くても CI が落ちる。
- 根拠:
  - HEAD の CI run 51051235661 の `verify` ジョブが `test-pistack-title: FAIL: dispatch (cwd) did not print the model line: dispatch: model execute ichy-execute cursor/grok-4.7@500k high` で失敗した。探していた行が失敗メッセージの中に出ているので、`grep` の直後に行が書かれている。同じコミットの run 51051245181 は成功した。
  - 状態ファイルを置く `mv` のあとだけ 0.5 秒待つスタブを PATH に置くと、`dispatch (session) did not print the model line:` で落ちた（再現1回）。スタブなしでは通った。
  - 並列化で負荷が増え、起きやすくなった可能性がある。頻度の比較はしていない。
- 修正案: モデル行が `$dir/err` に出るまで、`wait_for_e2e_state` と同じように上限付きで待ってから判定する。`dispatch.sh` の順序と検査の内容は変えない。
- 確認方法: 上の `mv` のスタブを使って `test-pistack-title.sh` が通ること。モデル行を出さない `dispatch.sh` の複製では、上限のあとに失敗すること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 修正した振る舞いは網羅（取り合いの競合、報告中の中断、`scripts/` の走査）。追加された2ケースは、修正前の verify.sh でそれぞれ失敗する
- 追加すべき自動テスト: なし。R-001 は既存テストの待ち方の修正である
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: `./scripts/verify.sh` が exit 0、CI の `verify` と `verify-bash32` が成功
- 補足（指摘ではない）: HEAD の `report_results` は `rc` を `cat` で読まないので、`slow_cat_dir` の待ちは HEAD では働かない。`shown` を先に付けて名前の記録を印に頼る形へ戻した複製も `test-verify.sh` を通った。ただし、その複製でも中断の試行60回で名前は欠けず、実害は示せなかった

## 良い点

- 完了と未完了を1回の走査で判定し、件数と名前を毎回数え直すので、表示の途中の中断に依存しない。
- ワーカーが SIGKILL で消えても、そのテストを `did not finish` と名指しして exit 1 になる。stdout を途中で閉じても、テストと一時ディレクトリは残らない。

## 未確認・前提

- 全体の `./scripts/verify.sh` は再実行していない（PdM の88本 pass を前提とする）。
- macOS は未確認。bash 3.2 は HEAD の CI の `verify-bash32` が2回とも成功したことで確認した。
- uutils の実バイナリは手元で動かしていない。CI の成功とスタブで代えた。
- R-001 と同じ形の待ち方が他のテストにあるかは調べていない。
- 確認用の作業ファイルを1回 `rm -rf` しようとして権限の検査で拒否された。削除はせず、新しいディレクトリで確認した。scratchpad の `rv/` に作業ファイルが残っている。

## 次のアクション

- R-001 を直し、プッシュ後に CI の `verify` を確認する。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-22 / R-001 / モデル行が出るまで上限5秒で待つ `wait_for_model_line` を足した / `mv` を遅らせるスタブで pass、モデル行を出さない複製では失敗。`./scripts/verify.sh` pass（88本） / `test/tooling/test-pistack-title.sh`
