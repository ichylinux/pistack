---
title: "gitignore の自動コミットと park の head-moved を直す"
slug: "gitignore-の自動コミットと-park-の-head-moved-を直す"
session_date: 2026-12-28
date: 2026-12-28
session_id: "gitignore-の自動コミットと-park-の-head-moved-を直す/2026-12-28/2"
sessions:
  - "gitignore-の自動コミットと-park-の-head-moved-を直す/2026-12-28/2"
status: draft
---

# RETRO: gitignore の自動コミットと park の head-moved を直す

## 対象セッション

- slug: gitignore-の自動コミットと-park-の-head-moved-を直す
- セッション開始日: 2026-12-28

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 park の save は、起動時の .gitignore の自動コミット1つ分の HEAD の前進を許す

- 背景: `.pistack/.gitignore` の無いリポジトリで `ichy-durable --on-question park` を最初に使うと、baseline を取ったあとに ichy-mode の起動がそのファイルを自動コミットして HEAD が進み、park の `head-moved` 検査で全体が `stopped` になった。
- 決定: `park-worktree.sh save` の HEAD の検査で、HEAD が「自動コミット」で、その親が base_head か origin の既定ブランチに含まれる（クラウドの fast-forward の後）場合は退避する。自動コミットの作り方と `bin/ichy-durable` の base_head の取り方は変えない。
- 理由: durable が baseline の前に `.gitignore` を作る案は、作成処理の呼び出し元が増え、コミットを runner が行うことになる。baseline を取り直す案は、子プロセスの中で起きるコミットを runner が知れない。
- 影響: `park-worktree.sh`、`test/ichy-autonomous/`、park の停止条件を書いた README の日英・`docs/durable.md` と `docs/durable.en.md`・`shared/hosts.md`。退避・復元の終了コードと stdout の形は変わらない。クラウドで分岐を取り込んでマージコミットができる場合は `head-moved` のままである。

### D-002 「自動コミット」はコミットの中身で判定し、件名は見ない

- 背景: park が許すコミットを広く取ると、タスク自身のコミットまで退避してしまう。
- 決定: 親が1つで、差分が `<cwd>/.pistack/.gitignore` の追加1件だけで、内容が `tmp/` の1行のコミットに限る。
- 理由: 件名は commit-msg hook が書き換えうる。
- 影響: 別のコミットが上下にある、別ファイルを同じコミットにした、内容が違う、既存の `.gitignore` の変更、マージコミットは、これまでどおり `head-moved` で何も変えない。

## 学び・教訓

- 停止条件や検査の例外を変えるときは、README の日英だけでなく `docs/` の日英と `shared/` も同じ語で検索して直す。最初の実装は `docs/durable.md` と `docs/durable.en.md` を漏らした。
- 許可条件を並べた判定は、条件ごとに拒否のテストを持つ。「親が1つ」のケースが無く、その検査の行を消してもテストが通った。

## 再利用できるパターン

- 守りの条件がテストされているかは、作業用の複製でその行を消してテストを走らせて確かめる。追加したケースは、現行のコードで pass し、行を消すと fail することの両方を見る。
- 文書の例外の漏れは `grep -rn 'タスクがコミット\|made a commit' README* docs` のように停止条件の日英の言い回しで検索し、全行に例外があることを確かめる。

## 想定外だったこと

- 期待: 文書の更新は README の日英と `shared/hosts.md` で足りる。実際: `docs/durable.md` と `docs/durable.en.md` にも park の停止条件があった。次回の備え: 上の検索を実装時に行う。

## 次回への申し送り

- クラウドで分岐を取り込んでマージコミットができる場合と、自動コミットに失敗して `.gitignore` が未追跡で残った場合の扱いは、今回の範囲外で変えていない。
- `test-pistack-layout.sh` は sqlite3 の無い環境では途中で止まり、今回は未確認である。`test-claude-usage.sh` は keychain json のケースが HTTP 401 で失敗した。今回の差分はこのテストと対象のスクリプトに触れていないが、origin/main でも起きるかは確かめていない。
