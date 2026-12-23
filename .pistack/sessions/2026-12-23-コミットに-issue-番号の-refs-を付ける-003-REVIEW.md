---
title: "コミットに Issue 番号の refs を付ける"
number: 003
date: 2026-12-23
reviewer: "agent"
target: "bc82f66..1c7d58d"
scope: "全件（SPEC 002 と ASK 001 に対する実装。35be2fe を含む）"
severity: { critical: 0, high: 0, medium: 1 }
status: superseded
supersedes: []
---

# REVIEW: コミットに Issue 番号の refs を付ける

## 対象と範囲

- 対象: `bc82f66..1c7d58d`（35be2fe, 84a0ea1, 597baf9, 1c7d58d）の `skills/ichy-mode/scripts/issue-refs.sh`、`skills/ichy-mode/scripts/session-commit.sh`、`skills/ichy-mode/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-fix/SKILL.md`、`shared/hosts.md`、README の日英、`test/ichy-mode/test-issue-refs.sh`、`test/ichy-mode/test-session-cleanup.sh`。
- 範囲外: 差分に無いファイルの既存の問題（見つけた2件は「未確認・前提」に書く）。
- 参照した根拠: ASK 001（Q-001〜Q-003）、SPEC 002（FR / NFR / AC）、`find-ask.sh`、`session-scope.sh`、`loop-next.sh`、一時リポジトリでの手元実行。

## 要約

判定: 修正が必要（medium 1件）。ASK の3つの回答（件名の末尾、対応内容のコミットだけ、確かめられるときだけ確かめる）と SPEC の規則は、R-001 の場合を除いて実装どおりに動いた。
R-001 は、`git rm` 済みの削除だけが実装の変更のとき、RETRO だけのコミットに refs が付く問題である。

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium の3段だけ（low / info は書かない）。
指摘にするのは、入力や状態 → 誤った結果・クラッシュ・規約違反の具体的な失敗シナリオを示せるものだけ。
「こうした方が良い」だけのものは書かない。失敗シナリオは必須で、空にしない。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
再レビューの指摘は分類（回帰（fix 由来） / 新規（fix と無関係））を書き、回帰は状態 regression にする。初回は分類を書かない。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 分類: （再レビューのみ: 回帰（fix 由来） / 新規（fix と無関係））
- 前回: （再レビューのみ: 前回レポートで同じ欠陥の R-###。別の欠陥には書かない）
- 場所: path/to/file:123
- 問題:
- 失敗シナリオ: （入力や状態 → 誤った結果 / クラッシュ / 規約違反）
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

### R-001 [medium] 実装の変更が入らないコミットに refs が付く（`git rm` 済みの削除）
- 観点: correctness
- 場所: skills/ichy-mode/scripts/session-commit.sh:176
- 問題: refs を付けるかの判定が、実際にコミットする `targets` ではなく `impl` のステージ済み差分を見る。`impl` にあって `targets` に無いパスがあると、コミットに入らない変更を根拠に refs を付ける。
- 失敗シナリオ: セッションの実装が `git rm src/a.ts`（削除がステージ済み）で、SPEC の変更ファイルに `src/a.ts` がある。`session-commit.sh --scope <控え> --subject 'fix: a を削除' --issue 65 --add <RETRO>` を実行すると、`src/a.ts` は作業ツリーにも index にも無いので `targets` から外れ、コミットには RETRO だけが入る。それでも件名は `fix: a を削除 (refs #65)` になる。Issue の画面に、対応内容を含まないコミットが並ぶ。FR-007、AC-008、ASK の Q-002（対応内容のコミットだけ）に反する。
- 根拠: `skills/ichy-mode/scripts/session-commit.sh:158-161` が、存在せず `ls-files` にも出ないパスを `targets` から外す。同 `:176-179` は `"${impl[@]}"` で差分を調べる。一時リポジトリで再現した: 控えは `in src/a.ts`、出力は `commit=2083a4d fix: a を削除 (refs #65)`、`git show --name-status` は `A .pistack/retrospecives/r.md` だけだった。
- 修正案: `targets` のうち `.pistack/` の外のパスだけを集め、その差分があるときだけ `refs_subject` を使う。`--issue` が無いときの挙動は変えない。削除がコミットから落ちること自体は変更前からの問題なので、この指摘では現状維持とする（「未確認・前提」）。
- 確認方法: `test/ichy-mode/test-issue-refs.sh` に integration のケースを足す。`git rm` した `in` のパスと RETRO を渡し、コミットに `.pistack/` の外の変更が無いなら件名に refs が無いことを確かめる。修正前は失敗する。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`test-issue-refs.sh` は AC-001〜AC-010 を覆う。スクリプトを5か所わざと壊すと、5件とも失敗した（PR の扱い、ASK の順序、abandoned の除外、RETRO だけのコミットの判定、不正な番号の exit 2）。
- 追加すべき自動テスト: integration で R-001 のケース（ステージ済みの削除と RETRO → 件名に refs が無い）。
- 自動化できない残余と理由: 実際の GitHub での `found` / `not-found`（テストはネットワークに出ない制約がある）。PdM と子が文書の手順どおりにスクリプトを呼ぶこと（LLM の判断である）。
- 手動で確認する場合の手順: ログイン済みの環境のプロジェクトルートで `bash skills/ichy-mode/scripts/issue-refs.sh check <実在する Issue> <PR の番号> <無い番号>` を実行する。
- 合格条件: 順に `found`、`not-found`（`pull-request`）、`not-found`（`no such issue`）が出て、exit 1 になる。

## 良い点

- 不正な番号は、ステージより前に exit 2 で止まる（`skills/ichy-mode/scripts/session-commit.sh:77-82`）。
- 「リポジトリを解決できない」を `not-found` と取り違えない（`skills/ichy-mode/scripts/issue-refs.sh:92`）。

## 未確認・前提

- `./scripts/verify.sh` は2回実行し、1回目は exit 1、2回目は exit 0 だった。1回目に落ちたのは `test/ichy-mode/test-loop-next.sh`（`a renumbered carried finding stops`）だけである。このテストも `loop-next.sh` も差分に無いので、指摘にしない。
  - 原因の推定: `skills/ichy-mode/scripts/loop-next.sh:175-176` の `printf | grep -q` が `pipefail` の下にあり、`grep` が先に終わると `printf` が SIGPIPE で失敗し、一致が不一致になる。同じ形だけを取り出して16並列で各3000回実行すると、まれに（計7回）不一致になった。変更前の版のテストを10並列で120回実行したときは失敗しなかったので、変更前の版での再現は確かめていない。
  - 影響: テストだけでなく、同じ指摘が残っているのに `next=fix` を返すことがありうる。別の作業で直す候補である。
- 変更前からの問題: `git rm` 済みの削除は、`session-commit.sh:158-161` で対象から外れ、完了のコミットに入らない。該当行は差分に無いので、指摘にしない。別の作業で直す候補である。
- 実際の GitHub での `found` / `not-found` は未確認。この環境の `check 65 99999` は GraphQL の 403 で、どちらも `unverified` / exit 0 になった。
- bash 3.2 は手元で実行していない。GitHub の check-runs では、597baf9 と 1c7d58d の `verify` と `verify-bash32` が success だった。

## 次のアクション

- `fix` で R-001 を直し、再レビューする。
- 「未確認・前提」の `loop-next.sh` と、削除がコミットから落ちる問題は、別の作業にするかを PdM が決める。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-23 R-001 fixed

- 対応: refs を付けるかを、コミットする `targets` のうち `.pistack/` の外のパスの差分で決めるようにした（870f65b）。根拠は ASK の Q-002（対応内容のコミットだけ）。`--issue` が無いときの挙動は変えていない。
- テスト: `git rm` 済みの `in` のパスと RETRO を渡し、コミットに `.pistack/` の外の変更が無いなら件名に refs が無いことを確かめるケースを足した。
- 検証:
  - `bash test/ichy-mode/test-issue-refs.sh`: 修正前のスクリプトでは exit 1（件名が `fix(x): a を削除 (refs #65)`）、修正後は OK
  - `bash test/ichy-mode/test-session-commit.sh`、`bash test/ichy-mode/test-session-cleanup.sh`: OK
  - `./scripts/verify.sh`: 1回実行し exit 0（all checks passed）
- 未確認: bash 3.2 での実行（手元では実行していない）。
- 触ったファイル: `skills/ichy-mode/scripts/session-commit.sh`、`test/ichy-mode/test-issue-refs.sh`
- 現状維持: `git rm` 済みの削除がコミットから落ちる問題と、`loop-next.sh` の `pipefail` の問題は、範囲外なので直していない。
