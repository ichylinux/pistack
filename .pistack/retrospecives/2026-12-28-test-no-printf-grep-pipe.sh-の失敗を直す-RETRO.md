---
title: "test-no-printf-grep-pipe.sh の失敗を直す"
slug: "test-no-printf-grep-pipe.sh-の失敗を直す"
session_date: 2026-12-28
date: 2026-12-28
session_id: "test-no-printf-grep-pipe.sh-の失敗を直す/2026-12-28/2"
sessions:
  - "test-no-printf-grep-pipe.sh-の失敗を直す/2026-12-28/2"
status: draft
---

# RETRO: test-no-printf-grep-pipe.sh の失敗を直す

## 対象セッション

- slug: test-no-printf-grep-pipe.sh-の失敗を直す
- セッション開始日: 2026-12-28

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 検査器は緩めず、呼び出し側の grep -q パイプを直す

- 背景: `test/tooling/test-no-printf-grep-pipe.sh` が、`test/ichy-mode/test-fetch-origin-claims.sh` の `git status` を `grep -q` へパイプする行を検出して失敗した。
- 決定: 呼び出し側を `grep -qE '...' <<<"$(git ...)"` の形にし、検査器の正規表現は変えない。
- 理由: 検査器を緩めると、SIGPIPE を避ける規約が実質的に弱くなる。
- 影響: テスト1行の書き方だけの変更（コミット 7d737b1）。テストと検査器の挙動は変えない。関連テスト2本は成功した。

## 学び・教訓

- 範囲外として持ち越した作業は、着手する前に現状を確認する。今回は別のコミットで修正済みで、実装差分は不要だった。

## 再利用できるパターン

- 対象がすでに直っていたら、差分を作らず、修正済みのコミットと関連テストの結果（`./scripts/verify.sh` に対象テストを指定）を SPEC に記録して完了にする。

## 想定外だったこと

- 期待: テストの行を直す必要がある（2026-12-26 の確認では検査が失敗していた）。実際: コミット 7d737b1（2026-12-27）で修正済みだった。次回の備え: 持ち越し作業は `git log` と対象行を先に見る。

## 次回への申し送り

- この件の残作業は無い。確認は関連テストだけで、全件は実行していない。
