---
title: "verifyの並列化と待ち時間の短縮"
number: 003
date: 2026-12-22
reviewer: "agent"
target: "git diff 2d71c73..HEAD -- scripts test (0e20006) と scripts/verify.sh 全体"
scope: "前回 R-001〜R-004 の解消確認と、修正分の全件"
severity: { critical: 0, high: 1, medium: 2 }
status: superseded
supersedes: ["2026-12-22-verifyの並列化と待ち時間の短縮-002-REVIEW.md"]
---

# REVIEW: verifyの並列化と待ち時間の短縮

## 対象と範囲

- 対象: `scripts/verify.sh` 全体、`test/tooling/test-verify.sh`、`test/tooling/test-no-printf-grep-pipe.sh`、`| grep -q` を除いたテスト6本
- 範囲外: 案 C（プロセス起動の削減）、スキルのスクリプト、CI の構成
- 参照した根拠: 001-SPEC、002-REVIEW と対応ログ、`.pistack/adr/verify.md` ADR-022 / ADR-024、HEAD の GitHub Actions のログ（run 51048118577、51048127794）、最小リポジトリでの再現（bash 5.2.21、Linux、4コア）

## 要約

判定: 要修正。前回の R-001〜R-004 は、記録された失敗シナリオがどれも再現しなくなった。
HEAD の CI は2回とも `verify` ジョブが失敗している。`mkdir` でテストを取り合う処理が、ランナーの `mkdir` で排他にならないことが原因と考えられる（R-001）。
修正で入った欠陥は1件で、中断の時刻によって失敗したテストの名前が消える（R-002、回帰）。

### 前回の指摘の確認

| 前回 | 結果 | 確認したこと |
| --- | --- | --- |
| R-001 | 解消 | pty の master を閉じると exit 129。`sleep 61.5` も一時ディレクトリも残らない。HUP の trap を消した複製では `case_interrupt HUP 129` が失敗する |
| R-002 | 解消（狭い時間だけ残る欠陥は今回の R-002） | TERM で、先に失敗したテストの出力と名前、実行中のテストの名前と途中の出力が出る |
| R-003 | 解消 | 表示は親プロセスだけが行う。`case_parallel_large_output`（遅い読み手、2本×6000行）が通る |
| R-004 | 解消 | pty の Ctrl-C で exit 130、残存なし。INT の trap を消した複製では `case_interrupt INT 130` が失敗する |

## 指摘事項

### R-001 [high] `mkdir` の取り合いが uutils で排他にならず、CI の verify が落ちる
- 観点: correctness
- 分類: 新規（fix と無関係）。該当行は 2d71c73 で入り、fix の差分では変わっていない
- 場所: scripts/verify.sh:244
- 問題: ワーカーは「`mkdir` が成功したら自分のテスト」とみなす。uutils coreutils 0.8.0 の `mkdir` は、存在確認のあとの作成が競合で失敗しても、ディレクトリがあれば成功を返す。2つのワーカーが同じテストを取れる。
- 失敗シナリオ: `mkdir` が uutils の環境（CI の `ubuntu-latest`、現在は ubuntu-26.04）で verify を実行し、2つのワーカーが同時に同じ番号の `mkdir` を呼ぶ。同じテストが2つ同時に動き、同じ `log` と `rc.tmp` に書く。後の `mv` は `rc.tmp` が無くて失敗し、`set -e` でワーカーが落ちる。全テストが通っていても verify は exit 1 になる。
- 根拠:
  - HEAD（0e20006）の CI は2回とも `verify` ジョブが失敗した。run 51048118577 は `(TERM) the test did not start`、run 51048127794 は `(large) verify should pass`。前者では2本のうち `test-bad.sh` だけが始まり、10秒たっても `test-long.sh` が始まっていない。両方のワーカーが `test-bad.sh` を取ったときの形である。
  - uutils 0.8.0 の `src/uu/mkdir/src/mkdir.rs:353` は `Err(_) if path.is_dir()` を成功にする。main では `config.recursive` の条件が付き、直っている。
  - 同じ判定順の自作スタブを `mkdir` に使うと、通るだけの2本で `run a` が2回記録され、`mv: cannot stat '.../1/rc.tmp'` と `verify: FAIL: only 2 of 2 tests finished` で落ちた。`case_interrupt TERM 143` も CI と同じ `interrupted: test/ichy-fix/test-bad.sh (did not finish)` になった。
  - GNU の `mkdir` では、同時の2回が両方成功したのは1500回中0回だった。
- 修正案: 外部の `mkdir` の終了コードに排他を頼らない。例: bash の noclobber（サブシェルの `set -C` と `: >"$work/$i.claim"`、O_EXCL で作る）で取り、取れたワーカーだけが `mkdir "$work/$i"` をする。bash 3.2 でも使える。
- 確認方法: 上のスタブ（存在確認、短い待ち、作成、既存なら成功）を PATH の先頭に置き、`VERIFY_JOBS=2` で2本を動かす integration テストを `test-verify.sh` に足す。各テストが1回だけ動き、exit 0 になることを見る。プッシュ後に CI の `verify` ジョブが通ることも見る。
- 状態: fixed

### R-002 [medium] 失敗を表示した直後に中断すると、失敗したテストの名前と終了コードが出ない
- 観点: errors
- 分類: 回帰（fix 由来）。fix が足した `report_finished` の `scripts/verify.sh:262` が原因
- 場所: scripts/verify.sh:261-269
- 問題: `shown` の印を付けたあとで、`rc` を読み、名前を `failed_tests` に足して表示する。この間にシグナルが届くと、trap の `report_finished` は `shown` を見て飛ばし、`report_unfinished` も `rc` があるので飛ばす。
- 失敗シナリオ: テスト A が失敗して出力が画面に出た直後に、TERM / INT / HUP が届く。`verify: FAIL: interrupted:` の行に A が無く、`(exit 1)` の行も出ない。FR-002 を満たさない。`case_interrupt` はこの出力を待ってすぐシグナルを送るので、負荷があると `test-verify.sh` 自体が偽の失敗になる。
- 根拠: 変更の無い `test-verify.sh` を4コアで12本同時に動かすと、3本が `names the failed test` で落ちた（TERM、INT、HUP が各1回）。出力の確認の間隔を 0〜9 ミリ秒にした複製では、320回中97回で名前が欠けた。間隔 50 ミリ秒で4本同時なら、320回中0回だった。
- 修正案: `shown` の印を、名前の記録と表示が終わったあとに付ける。中断と重なっても、同じ失敗が二度出るだけになる。中断の経路では、`report_finished` と `report_unfinished` の間に終わったテストも両方から漏れるので（コードを読んで確認、再現はしていない）、`stop_workers` の前に1回の走査で両方を判定する。
- 確認方法: `*/rc` を読むときだけ1秒待つ `cat` のスタブを PATH に置き、`reason of bad` の表示の 0.3 秒後に TERM を送る。`test/ichy-fix/test-bad.sh (exit 1)` が出ることを見る。現在は出ない（再現済み）。
- 状態: regression

### R-003 [medium] verify 自身の `printf | grep -q` が SIGPIPE で落ち、正しい test/ を不正と報告する
- 観点: correctness
- 分類: 新規（fix と無関係）。もともとあった行。fix が広げた検査器の走査対象は `test/*/*.sh` だけで、この行を見ない
- 場所: scripts/verify.sh:180
- 問題: `pipefail` のもとで `printf '%s\n' "$skill_dirs" | grep -qxF "$td"` を使う。`grep -q` が先に一致して終わると `printf` が SIGPIPE になり、一致していても失敗になる。ADR-022 がテストで禁じた形である。
- 失敗シナリオ: 負荷のある環境で verify を実行する。`skills/ichy-adr` があるのに `test/ichy-adr has no matching skills/ichy-adr` で exit 1 になり、テストは1本も動かない。
- 根拠: このリポジトリの `skills/` の一覧と同じ式を8本同時に3000回ずつ動かすと、24000回中12回失敗した。単独の3000回では0回。verify は1回の実行でこの式を9回評価する。
- 修正案: `grep -qxF "$td" <<<"$skill_dirs"` にする。`test-no-printf-grep-pipe.sh` の走査対象に `scripts/*.sh` を足す。
- 確認方法: 走査対象を広げた検査器が現在の行を検出し、直したあとに通ることを見る。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（TERM / INT / HUP の中断、大きい出力、失敗の伝播は網羅。`mkdir` の競合と、表示の途中の中断は無い）
- 追加すべき自動テスト: R-001 から R-003 の確認方法のとおり。どれも integration
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: `./scripts/verify.sh` が exit 0、CI の `verify` と `verify-bash32` が成功

## 良い点

- 表示を親だけが行う形になり、排他なしで出力の混在が無くなった。
- EXIT でもワーカーを止めるので、stdout を途中で閉じても（`| head -1`）テストと一時ディレクトリが残らない。
- `| grep -q` を除いたテストは検査の内容が変わっていない。HEAD の CI で `verify-bash32` は2回とも成功した。

## 未確認・前提

- uutils の実バイナリでは再現していない。ダウンロードと実行が実行環境の権限で拒否されたため、ソースの確認と自作スタブで代えた。ランナーの uutils の版も直接は確かめていない。run 51048127794 の内側の verify の出力はログに無く、原因は推定である。
- 全体の `./scripts/verify.sh` は再実行していない（PdM の88本 pass を前提とする）。macOS は未確認。
- 範囲外: `skills/ichy-cleanup/scripts/claim.sh:578` などの claim のロックも `mkdir` の成否に排他を頼る。同じ `mkdir` では排他が破れる可能性がある。今回は検証していない。

## 次のアクション

- R-001 を先に直す。R-002 は回帰なので、進め方は PdM が決める。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-22 / R-001 / テストの取り合いを bash の noclobber（O_EXCL）に替えた / `case_claim_without_mkdir`（uutils 0.8 の判定順のスタブ）pass、旧コードでは失敗 / `scripts/verify.sh`、`test/tooling/test-verify.sh`
- 2026-12-22 / R-002 / ユーザが修正を指示した（回帰の打ち切り後の判断）。件数と名前を `shown` の印に頼らず数え直し、完了と未完了を1回の走査で判定する / `rc` の読み取りを遅らせた `case_interrupt TERM 143` pass、旧コードでは失敗。`test-verify.sh` 8本同時で失敗0。状態は規則により `regression` のまま残し、解消は次のレビューが判定する / 同上
- 2026-12-22 / R-003 / `<<<` に替え、`test-no-printf-grep-pipe.sh` の走査対象に `scripts/*.sh` を足した / pass、旧コードでは検出 / `scripts/verify.sh`、`test/tooling/test-no-printf-grep-pipe.sh`
- 2026-12-22 / 全体検証 / `./scripts/verify.sh` pass（88本、2回）。所要は92秒と87秒。同じ時点で単体テストも最初の計測の約1.7倍かかっており、環境の揺れと判断した
