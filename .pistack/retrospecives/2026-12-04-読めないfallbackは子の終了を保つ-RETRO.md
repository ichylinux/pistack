---
title: "読めないfallbackは子の終了を保つ"
slug: "読めないfallbackは子の終了を保つ"
session_date: 2026-12-04
date: 2026-12-04
session_id: "読めないfallbackは子の終了を保つ/2026-12-04/1"
status: draft
---

# RETRO: 読めないfallbackは子の終了を保つ

## 対象セッション

- slug: 読めないfallbackは子の終了を保つ
- セッション開始日: 2026-12-04

## 決定と理由

### D-001 読めない fallback は、このプロセスの `[[ -r ]]` が偽のとき子の終了コードを保つ

- 背景: 「an unreadable fallback keeps the child status」が、root で動く `scripts/verify-bash32.sh` だけ失敗する。期待は子の終了コード 9、実際は 5。通常の verify は uid 1000 で成功し、verify-bash32（bash 3.2.57、uid 0）だけが落ちる。Linux では root が mode 000 のファイルを読める。uid 1000 では chmod 000 は not readable だが、同じファイルを bash 3.2.57（uid 0）で見ると readable で、`cat` も成功する。
- 決定: フィクスチャは自分自身を指す symlink にする。`[[ -r ]]` は uid 0 でも uid 1000 でも偽になる。このプロセスから `[[ -r ]]` が真なら、表明の前に失敗させる。`FAKE_PI_EXIT=9` かつ stderr が `GoUsageLimitError` のとき、`dispatch.sh review` は終了コード 9 で、`dispatch: usage limit` を出さない。`dispatch.sh` と `ichy-models.sh` は変えない。`read_value` の可読判定は `[[ -r ]]` のまま、exit 5 の条件も変えない。
- 理由: 可読性は `read_value` の `[[ -r ]]` と一致させる。プロセスが実際に読める設定を読めない扱いにしない。root のとき表明をスキップする案は、契約を検証しないため却下した。chmod 000 のままにする案は、root では読めるので「読めない」の代用にならないため却下した。mode ビットを見て root の mode 000 を読めなくする案は、プロセスが実際に読める設定を読めない扱いにするため却下した。
- 影響: 変更は `test/ichy-mode/test-dispatch.sh`。利用上限で 5 にする条件は、読める fallback と終端パターンがあり、子の終了が 0 と 124 以外のときだけ。0 と 124 は書き換えない。読める fallback の exit 5 と、未設定のときの子の終了コードの表明はそのまま成功する。symlink に `chmod` を残すとループへ chmod して `set -e` で落ちるので残さない。uid 1000 と bash 3.2.57 の uid 0 の両方で `test-dispatch: OK`。

### D-002 mode 000 が root で読めるときの追加表明は足さない

- 背景: mode 000 は同じ uid 0 で `[[ -r ]]` が真かつ `cat` が成功する。そのとき exit 5 になる別表明を足すかが分かれる選択だった。
- 決定: 足さない。現状維持で閉じ、question にはしない。
- 理由: 契約の分岐は `[[ -r ]]` である。偽側はこのフィクスチャ、真側は既存の読める設定で固定されている。
- 影響: 自動テストの追加はなし。mode 000 を「読めない」の代用にしない、という D-001 と対になる。

### D-003 verify-bash32 のコンテナに python3 を入れる

- 背景: 同じイメージ（`bash:3.2.57`、digest `sha256:2556c2da19c32c1614d318645c73a7bf64d38be21cf69e98e3ca51f053983719`）では `apk add git nodejs` のあと python3 が無い。dispatch の次の `test-quota-fallback.sh` が `python3 is required` で落ちる。dispatch が先に落ちていたため、失敗ランでは見えていなかった。
- 決定: `scripts/verify-bash32.sh` のコンテナに python3 を入れる。
- 理由: quota-fallback のテストが python3 を要求する。nodejs には含まれない。
- 影響: 入れた状態で `test-quota-fallback.sh` は `python3 is required` で終わらない。`./scripts/verify-bash32.sh` は `verify: all checks passed`（`test-dispatch: OK`、`test-quota-fallback: OK`）。入れる前の同じスクリプトは、dispatch の次で `test-quota-fallback: FAIL: python3 is required` だった。確認では `apk add python3` のあと Python 3.12.16 で `test-quota-fallback: OK`。

## 学び・教訓

- chmod 000 を「このプロセスから読めない」の代用にしない。Linux の root は mode 000 を読め、`[[ -r ]]` も真になる。読めないことの判定は、本番の `read_value` と同じ `[[ -r ]]` にする。
- root だからという理由で契約の表明を外すと、落ちている環境で契約を検証しなくなる。
- 先に落ちるテストがあると、その次の依存不足は失敗ランに出ない。最初の失敗を直したあと、同じスクリプトの続きを見る。

## 再利用できるパターン

- このプロセスから読めないフィクスチャは、自分自身への symlink にする。`[[ -r ]]` が真なら表明の前に失敗させ、uid 0 とそれ以外で同じ期待にする。
- symlink ループに `chmod` を残さない。残すと `set -e` で落ちる。
- コンテナの依存は、そのイメージで次に走るテストが要求するものを入れる。nodejs は python3 を含まない。

## 想定外だったこと

- 期待: chmod 000 は読めないので、unreadable fallback は子の終了コード 9 を保つ。実際: bash 3.2.57 の uid 0 では `[[ -r ]]` が真で `cat` も成功し、終了コードは 5 になった。次回の備え: 「読めない」は mode ビットではなく、判定に使う `[[ -r ]]` で作る。
- 期待: dispatch のフィクスチャを直すと verify-bash32 が通る。実際: 同じイメージで次の `test-quota-fallback.sh` が `python3 is required` で落ちた。dispatch が先に落ちていた間は見えなかった。次回の備え: 先の失敗を直したあと、同じコンテナの続きを実行する。

## 次回への申し送り

- 指摘は 0 件。must-fix は空。次のアクションはなし。本番の終了コードは変えていない。
- macOS 実機の bash 3.2 は未確認。代替は docker の bash 3.2.57（uid 0、Alpine 3.22.8、上記 digest）。失敗原因は Linux の root が mode 000 を読めることであり、同じイメージで確認した。
- ホストに `CURSOR_*` を残した `./scripts/verify.sh` は、この差分の外で既存の `test/ichy-setup/test-ichy-models.sh` が cursor ホストの `--inherit` で落ちるため走らせていない。判定変数を外して実行した `./scripts/verify.sh` は `verify: all checks passed`。
