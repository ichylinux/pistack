---
title: "ichy-mode origin fetch"
slug: "ichy-mode-origin-fetch"
number: 007
date: 2026-12-03
owner: "agent"
status: implemented
supersedes: ["2026-12-03-ichy-mode-origin-fetch-005-SPEC.md"]
---

# SPEC: ichy-mode origin fetch

## 1. 目的と背景

- 解決する問題: ichy-mode の起動時 origin 取得が、HEAD が origin/HEAD の先端と一致していても未コミットを理由に止まる。取り込むものが無いときに作業ツリーの汚れで止めると、進行中の未コミット差分があるだけで古いソースのまま子を起動できない。
- なぜ今か: 中央の最新を取り込んで古いソースで判断しないこと、後で non-fast-forward で詰まらないことが取得の意図である。HEAD が先端と一致するときは取り込むものが無く、作業ツリーに触らないので dirty でも止めない。
- 参照した根拠: `skills/ichy-mode/scripts/fetch-origin.sh` の現状順序（fetch、origin/HEAD、未コミット、HEAD、operation_in_progress、一致なら already-aligned）。`skills/ichy-mode/SKILL.md` の「origin の取得」。`README.md` の `### ichy-mode`。`test/ichy-mode/test-fetch-origin.sh`。`2026-12-03-ichy-mode-origin-fetch-005-SPEC.md`。

## 2. ユーザーとユースケース

- 主な利用者: ichy-mode を起動する人（PdM の親プロセス）。ワーカーは取得しない。
- 代表的なユースケース:
  1. HEAD がすでに先端と一致し、未ステージ・未追跡・ステージ済みがあるとき、exit 0 で `already-aligned` とし、作業ツリーも index も動かさない。
  2. 先端と一致しないときに未コミットがあるときは、従来どおり `uncommitted changes` で止め、作業ツリーを動かさない。

## 3. スコープ

### やること

- `fetch-origin.sh` の判定順だけを変える。未コミット判定より前に、operation_in_progress と `HEAD` が先端と一致するかの2つを出す。
- 一致していれば、ステージ済み・未ステージ・未追跡があっても成功とし、作業ツリーも index も動かさない。
- `skills/ichy-mode/SKILL.md` の「origin の取得」と `README.md` の `### ichy-mode` を同じ契約にする。
- `test/ichy-mode/test-fetch-origin.sh` に、先端一致かつ dirty の成功を足す。文言検査の needles を新しい契約に合わせる。先端が先行する既存の dirty ケースは、止まるままにする。

### やらないこと

- dirty の判定内容、未追跡の `.pistack` とその配下の例外、`ignored file would be overwritten` の判定、fast-forward と checkout のロジック、既存の stderr 文言は変えない。
- 006 の post-checkout 失敗の復旧、そのテスト不足、既定ブランチ上の `.pistack` 衝突を手順に書くこと、は直さない。
- `HOSTS.md`、`dispatch.sh`、他セッション、コミット、プッシュは変えない。

## 4. 要件

### 機能要件

- [x] FR-001: fetch と `origin/HEAD` の解決のあと、未コミット判定より前に operation_in_progress を見る。rebase / merge / cherry-pick の途中は、HEAD が先端と一致していても `checkout blocked` で止める。作業ツリーが dirty でも `uncommitted changes` ではなく `checkout blocked` を出す。ref も作業ツリーも動かさない。
- [x] FR-002: operation_in_progress で無いとき、HEAD のコミットが先端と一致するなら成功とする。stdout は `fetch-origin: already-aligned`。ステージ済み、未ステージ、未追跡があっても止めない。作業ツリー、現在ブランチ、ファイル内容、index は動かさない。別のブランチ名のまま一致していても動かさない。
- [x] FR-003: HEAD が先端と一致しないときの未コミット判定は従来どおりである。ステージ済み、追跡ファイルの変更、未追跡の `.pistack` とその配下以外の未追跡は `uncommitted changes` で止める。作業ツリーは動かさない。未追跡の `.pistack` とその配下だけは未コミットにしない。
- [x] FR-004: 先端と一致しないときの fast-forward、checkout、無視ファイルの上書き、他 worktree、detached、ネスト拒否、stderr の既存文言は変えない。

### 非機能要件

- [x] NFR-001: 手順の変更は `skills/ichy-mode/SKILL.md` の「origin の取得」と `README.md` の `### ichy-mode` に書き、`HOSTS.md` には書かない。
- [x] NFR-002: 新しい契約は `test/ichy-mode/test-fetch-origin.sh` で判定する。手動確認を残さない。成否はローカルパスの origin だけで完結する。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: HEAD が先端と一致し、同じ作業ツリーに未ステージの変更と未追跡ファイルとステージ済みの変更があるとき、`fetch-origin.sh` は exit 0、stdout が `fetch-origin: already-aligned` の1行、stderr は空。HEAD、現在ブランチ、各ファイルの内容、index は実行前と同じ。
- [x] AC-002: origin が先行し、未ステージの変更、ステージ済みの変更、未追跡ファイル、ステージ済みの `.pistack`、未追跡の `.pistack` に追跡ファイルの変更を足したもの、のそれぞれは exit 1、stderr が `fetch-origin: uncommitted changes` の1行。HEAD、ブランチ、その変更の内容は実行前と同じ。
- [x] AC-003: rebase / merge / cherry-pick の途中は exit 1、stderr が `fetch-origin: checkout blocked`。先端と一致していても止める。ref も作業ツリーも動かさない。
- [x] AC-004: `skills/ichy-mode/SKILL.md` と `README.md` の `### ichy-mode` 節に、先端と一致しているときは未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし作業ツリーも index も動かさないこと、先端と一致しないときに未コミットがあるときは止めること、rebase / merge / cherry-pick の途中は先端と一致していても止めること、が書かれている。既存の停止の文（無視ファイル、`.pistack` の未追跡例外、他 worktree と sequencer、detached、`already-aligned`）は残る。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md` の「origin の取得」、`README.md` の `### ichy-mode`、`test/ichy-mode/test-fetch-origin.sh`、この SPEC。
- 既存パターンとの整合: 未コミットの検出式、`.pistack` の例外、無視ファイルと fast-forward と checkout の分岐、stderr の文字列はそのまま動かす。動かすのは呼び出し順だけである。
- データ・API・権限: 変えない。fetch は `origin` だけ。`GIT_TERMINAL_PROMPT=0`。
- 代替案と却下理由: dirty 判定そのものを緩める案は、先端と一致しないときの停止が変わるので採用しない。一致していても sequencer の途中を通す案は、ref と作業ツリーを動かしうるので採用しない。

前提（現状維持。書いてない端はこう閉じる）:

- dirty の判定内容、未追跡の `.pistack` とその配下の例外、`ignored file would be overwritten`、fast-forward と checkout、既存の stderr 文言は現状維持。
- 006 の post-checkout 失敗の復旧、そのテスト、既定ブランチ上の `.pistack` 衝突の手順文は現状維持。今回の順序変更と衝突しない範囲で残す。
- sequencer の途中は、ツリーが dirty でも `uncommitted changes` ではなく `checkout blocked` を出す。未コミット判定より先に operation_in_progress を見るためである。
- 先端と一致する早期成功では `git status` を読まない。status が失敗する状態でも一致していれば成功とする。取り込むものが無いため、このガードは先端一致の経路では使わない。
- `git revert` の途中は対象外。先端と一致していれば `already-aligned` を返す。
- 成功時の stderr は空。stdout は成功の1行。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | HEAD == tip。未ステージ + 未追跡 + ステージ済み | exit 0 `already-aligned`。HEAD、ブランチ、ファイル、index は不変 |
| AC-002 | integration | origin が先行。未ステージ、ステージ済み、未追跡、pistack staged、pistack plus edit | exit 1 `uncommitted changes`。内容不変 |
| AC-003 | integration | rebase（`rebase-merge` / `rebase-apply`）/ merge / cherry-pick の途中（先端と一致したままの停止を含む） | exit 1 `checkout blocked`。先端一致でも止め、stdout を書かない。ref と作業ツリーは不変 |
| AC-004 | integration | SKILL と README の文言 | 新しい契約の文があり、既存の停止の文が残る |

- 自動化できない残余と理由: なし
- 手動で確認する場合の操作と合格条件: なし

## 8. 未解決の質問

- なし。判断は `なし`。書いてない端は §6 の前提（現状維持）で閉じた。

## 9. 実装メモ

- 変更ファイル: `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md` の「origin の取得」、`README.md` の `### ichy-mode`、`test/ichy-mode/test-fetch-origin.sh`、この SPEC。旧 SPEC `2026-12-03-ichy-mode-origin-fetch-005-SPEC.md` は `status: superseded`。
- 検証コマンドと結果: `bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`）。このプロセスは `ICHY_MODE_SUBAGENT=1` のため `./scripts/verify.sh` は exit 4（`dispatch: refusing nested dispatch`）。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。
- 残課題: なし
- 実装: fetch と `origin/HEAD` の解決のあと、未コミット判定より前に HEAD の取得、operation_in_progress、先端一致を置く。一致なら `already-aligned` で出る。dirty の判定内容、`.pistack` の例外、無視ファイル、fast-forward と checkout、stderr の文言は動かしていない。origin が先行する dirty の既存ケースは `advance` で先端が先行する配置にし、止まるままにした。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-03 | 007 | 改版（2026-12-03-ichy-mode-origin-fetch-005-SPEC.md を置換）。先端と一致していれば未コミットがあっても成功にする。判定順だけを変える。 |
| 2026-12-03 | 007 | 初回実装。判定順を変え、先端一致かつ dirty のテストと文言検査を足した。 |
| 2026-12-03 | 007 | レビュー対応。sequencer + dirty の文言と、先端一致で status を読まない前提を追記。 |
| 2026-12-03 | 007 | レビュー対応。§7 の AC-003 を rebase（`rebase-merge` / `rebase-apply`）/ merge / cherry-pick に合わせ、`git revert` は対象外と記録。 |
