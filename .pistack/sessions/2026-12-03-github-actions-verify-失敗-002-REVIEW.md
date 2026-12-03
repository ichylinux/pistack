---
title: "GitHub Actions verify 失敗"
number: 002
date: 2026-12-03
reviewer: "agent"
target: "extensions/pistack-title.ts（未コミット、HEAD 19d2be5ba52f0cf1de08428e2629198171f6b4b2 との差分 20 行）と .pistack/sessions/2026-12-03-github-actions-verify-失敗-001-SPEC.md"
scope: "SPEC の受け入れと、差分が IO 契約を守って CI の 3 断言を直すか。テストファイルは未変更であることの確認だけを含み、断言の削除や弱体化は範囲外"
severity: { critical: 0, high: 0, medium: 0, low: 0, info: 0 }
status: ok
supersedes: []
---

# REVIEW: GitHub Actions verify 失敗

## 対象と範囲

- 対象: `extensions/pistack-title.ts` の未コミット差分（`git diff --stat` は 11 行追加、9 行削除）と SPEC `2026-12-03-github-actions-verify-失敗-001-SPEC.md`（`status: implemented`）。
- 範囲外: `test/tooling/test-pistack-title.sh` は作業ツリーで変更されていない。ワークフロー、他スキル、コミット、プッシュは触っていない。他の未コミット差分は無い。
- 参照した根拠:
  - CI: https://github.com/ichylinux/pistack/actions/runs/47092002956 （`verify` と `verify-bash32` が failure。ログはどちらも `ticks stat the state path` が actual false、`the first mtime change is read once` が actual 0、`the next mtime change is read once` が actual 0。`pistack-title: 3 failed, 6 passed`）
  - 差分: `import { readFileSync, realpathSync, statSync } from "node:fs"` を `import fs from "node:fs"` に替え、呼び出しを `fs.statSync` / `fs.readFileSync` / `fs.realpathSync` にしただけ。分岐、キャッシュ、tick 間隔は動いていない。
  - node v22.23.5 で `mock.method(fs, "statSync", ...)` のあと、`fs.statSync` は 1 回数え、名前付き `statSync` と `import * as` の `statSync` は 0 のまま。SPEC §1 と §6 の前提と一致する。

## 要約

- 判定: OK。差分は `node:fs` の default export のプロパティ経由に変えただけで、IO 契約を守っている。
- CI の 3 断言は、同じハーネスをこのレビューで再実行すると通る。SPEC §9 の自己宣言は使っていない。
- テストファイルは未変更で、失敗断言の削除は無い。

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium / low / info。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 場所: path/to/file:123
- 問題:
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

なし

## テスト / UAT

- 既存の自動テスト: 網羅。変わった観測面は「ハーネスの `mock.method` が tick の `statSync` / `readFileSync` / `realpathSync` を数える」ことであり、既存の `PISTACK_TITLE_IO_COUNT=1` がそのままその契約を固定している。テストファイルは更新していない。更新しないことが SPEC §3 と §6 の要求である。
- 追加すべき自動テスト: なし。size だけの変化を新しく断言しないことは SPEC §6 の現状維持で閉じている。拡張は mtime と size の両方をキャッシュキーにしたままである（`extensions/pistack-title.ts:153-163`）。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の手順: なし。
- 合格条件: AC-001 と AC-002。このレビューで再実行し、どちらも exit 0。
  - `bash test/tooling/test-pistack-title.sh` → `pistack-title: 9 assertions passed (io count)`、`76 assertions passed`、dispatch integration 2 件、`test-pistack-title: OK`。
  - `./scripts/verify.sh` → `verify: all checks passed`。node は v22.23.5。
- 9 断言は `test/tooling/test-pistack-title.sh:216-239` の次を含む。`ticks stat the state path` は true。`a tick does not call realpathSync` は 0。`a missing state file is not read` は 0。`the first mtime change is read once` は 1。`an unchanged mtime is not read again`。`later ticks still do not call realpathSync`。`the next mtime change is read once` は 1。書いたあとのタイトルは skill と label になる。

## 良い点

- tick は `refreshOverlay` → `readOverlay` で、状態パスを `fs.statSync(file, { throwIfNoEntry: false })` する（`extensions/pistack-title.ts:140`、`:268-271`）。stat が無いときは `readFileSync` の前に戻る（`:145-147`）。mtime と size が同じならキャッシュした行を使い、違うときだけ 1 回読む（`:153-163`）。
- `realpathSync` は `repoSkillsDir` / `repoRoot` / `realpathOrNull` にあり、tick の中には無い（`:47`、`:57`、`:71`）。セッション key は `sessionKeyCache` が空のときだけ解決する（`:199-210`）。CI ではカウンタが 0 のままでも realpath 断言は通っていた（呼び出しが見えていなかった）が、今は default のプロパティがカウンタに入る経路で、その断言が 0 のままである。
- 間隔 50ms（`:271`）と初期待ち 250ms（`test/tooling/test-pistack-title.sh:215`）は差分に含まれない。ハーネスは `import fs from "node:fs"` へ `mock.method` を掛けたままである（`:32-64`）。
- SPEC のやらないこと（断言の削除、ワークフロー変更、size だけの新規断言、`mock.module` への切り替え）は差分に現れていない。

## 未確認・前提

- GitHub Actions は再実行していない。SPEC §7 がローカルの `./scripts/verify.sh` を受け入れにしている。
- `./scripts/verify-bash32.sh` のコンテナ全体は再実行していない。`bash:3.2.57` イメージで `apk add nodejs` した node は v22.23.5 で、`--experimental-strip-types` は使える。CI の bash32 失敗は同じ 3 断言で、それらは node ハーネス側である。同じ node のローカルハーネスは exit 0。
- 判断は `なし`。分かれた選択（size だけの新規断言、ハーネスの mock 方式）は SPEC §6 の現状維持のまま見た。

## 次のアクション

なし。指摘は無い。コミットとプッシュはこのレビューの範囲外。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
