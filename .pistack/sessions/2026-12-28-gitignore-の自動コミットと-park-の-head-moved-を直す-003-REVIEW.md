---
title: "gitignore の自動コミットと park の head-moved を直す"
number: 003
date: 2026-12-28
reviewer: "agent"
target: "PR #93 / git diff origin/main...HEAD (6498908)"
scope: "全件（仕様書 002-SPEC、park-worktree.sh、テスト、README、shared/hosts.md、001-ASK）"
severity: { critical: 0, high: 0, medium: 2 }
status: superseded
written: yes
supersedes: []
fix_model: "-"
---

# REVIEW: gitignore の自動コミットと park の head-moved を直す

## 対象と範囲

- 対象: PR #93 の `git diff origin/main...HEAD`（コミット 6498908）と仕様書 `.pistack/sessions/2026-12-28-gitignore-の自動コミットと-park-の-head-moved-を直す-002-SPEC.md`
- 範囲外: 未追跡の `.pistack/claims/`
- 参照した根拠: `2026-12-26-...-001-ASK.md` の Q-001（`2026-12-28` の日付の ASK は無い）、`park-worktree.sh` 全体、`pistack-layout-lib.sh`、`bin/ichy-durable` の baseline / park / restore の経路、`docs/durable.md`

## 要約

完了の状態（`.gitignore` の無いリポジトリで自動コミットのあとも park が通る）は実装されており、実物の `pistack-layout.sh` を使う統合テストが pass した。`park-worktree.sh` の判定に正しさの欠陥は見つからなかった。文書の更新漏れとテストの不足が1件ずつある。判定: 要修正（medium 2件）。

## 指摘事項

### R-001 [medium] park の停止条件を書いた docs/durable の日英が更新されていない
- 観点: consistency
- 場所: docs/durable.md:10, docs/durable.en.md:10
- 問題: どちらも「タスクがコミットした」ときは全体が止まるとだけ書き、起動時の `.pistack/.gitignore` の自動コミットを除く例外が無い。
- 失敗シナリオ: `.gitignore` の無いリポジトリで `park` を使う人や次の実装者がこの詳細文書を読むと、起動時の自動コミットで全体が止まると判断する。実際の動作、README.md:130、shared/hosts.md:457 と食い違う。
- 根拠: 002-SPEC の「やること」は「park の停止条件を書いた文書の更新」。差分は README の日英と shared/hosts.md だけを直している。
- 修正案: docs/durable.md:10 と docs/durable.en.md:10 の「タスクがコミットした」に、README と同じ除外の括弧書きを足す。
- 確認方法: `grep -rn 'タスクがコミット\|made a commit' README* docs` の全行に例外があること。
- 状態: fixed

### R-002 [medium] テストケース不十分: 親が2つのコミット（マージ）を許さない条件が未テスト
- 観点: tests
- 場所: skills/ichy-autonomous/scripts/park-worktree.sh:108, test/ichy-autonomous/test-park-worktree.sh:251
- 問題: FR-003 の「親が1つ」を確かめるケースが無い。`HEAD^2` の検査の行を消しても `test-park-worktree.sh` は OK になる。
- 失敗シナリオ: この行が将来の整理で落ちると、baseline のあとにタスクが作ったマージコミット（第1親が base_head で、第1親との差分が `.pistack/.gitignore` の追加だけのもの。例: その1ファイルを足した枝の `git merge --no-ff`）を「起動時の自動コミット」と認めて退避する。FR-004 では `head-moved` で止まるべきで、テストは検出しない。
- 根拠: スクラッチの複製で `/HEAD^2/d` を適用して `test-park-worktree.sh` を実行すると `test-park-worktree: OK`、exit 0。
- 修正案: unit のケースを足す。baseline のあとに、枝で `commit_gitignore` し、元のブランチへ `git merge --no-ff` してから `make_changes`、`expect_save_blocked head-moved`。
- 確認方法: 追加したケースが現行のコードで pass し、`HEAD^2` の行を消すと fail すること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（AC-001〜AC-004 はあり。マージコミットの拒否は R-002）
- 追加すべき自動テスト: R-002 の unit ケース
- 実行結果: `./scripts/verify.sh` に `test/ichy-autonomous` と個別のテストを指定した。`test-park-worktree`、`test-durable-park`、軽い検査は pass。失敗は `test-claude-usage.sh`（keychain json のケースで HTTP 401）の1件で、差分はこのテストと対象のスクリプトに触れていない。
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: なし
- 合格条件: 関連テストが pass すること

## 良い点

- 許す条件が狭い（追加1件、内容一致、親が1つ、親が base_head か origin 上）。件名に依存しない。
- 統合テストは実物の `pistack-layout.sh` を通し、park と次の起動の復元まで確かめている。

## 未確認・前提

- `test-pistack-layout.sh` は実行していない（sqlite3 が無い。差分はレイアウトの処理に触れていない）。
- `test-claude-usage.sh` の失敗が origin/main でも起きるかは確かめていない。
- クラウドで分岐を取り込んでマージコミットができる場合は、仕様の「やらないこと」のとおり `head-moved` のままである。

## 次のアクション

- R-001 と R-002 を直す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-28 / R-001 / docs/durable.md:10 と docs/durable.en.md:10 の「タスクがコミットした」に、起動時の `.pistack/.gitignore` の自動コミットを除く括弧書きを足した。`grep -rn 'タスクがコミット\|made a commit' README* docs` の4行すべてに例外があることを確認した。触ったファイル: docs/durable.md、docs/durable.en.md
- 2026-12-28 / R-002 / unit ケース「gitignore commit is a merge」を足した。現行のコードで `test-park-worktree` は pass。`park-worktree.sh` の `HEAD^2` の行を一時的に消すと同ケースで fail（save exited 0、期待は 1）することを確認し、元に戻した。触ったファイル: test/ichy-autonomous/test-park-worktree.sh
- 2026-12-28 / 検証 / `./scripts/verify.sh` に `test-park-worktree.sh` `test-durable-park.sh` `test-skill-doc.sh`（ichy-autonomous）を指定し、3件と軽い検査が pass（全 117 件のうち関連分だけ。README のリンク先の取得は省略）。
