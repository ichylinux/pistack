---
title: "arenaと非同期dispatch"
number: 004
date: 2026-12-08
reviewer: "agent"
target: 未コミットの変更（arena / 非同期 dispatch。.pistack を除く）。再レビュー
scope: 全件
severity: { critical: 0, high: 0, medium: 0, low: 2, info: 0 }
status: partial
supersedes: [2026-12-08-arenaと非同期dispatch-003-REVIEW.md]
---

# REVIEW: arenaと非同期dispatch

## 対象と範囲

- 対象: 003 の R-001〜R-006 の解消確認と fix の差分（shared/hosts.md、skills/ichy-mode/SKILL.md、skills/ichy-mode/scripts/arena.sh、test/ichy-mode/test-arena.sh、test-arena-doc.sh）
- 範囲外: `test/tooling/test-skill-add-adr.sh` の HEAD からの失敗、`.pistack/`
- 参照した根拠: 003 のレポートと対応ログ、SPEC 002（FR-008 ほか）、ASK 001。arena 系5テスト、host-drift、hosts-doc は実行して全部 exit 0

## 要約

判定: ほぼ解消。R-001〜R-006 は全部解消を確認した。fix 由来の低い指摘が2件残る（どちらも Cursor 手順の書き漏れ）。Claude Code を arena 対象外（exit 3）にする扱いは現状維持で確定済みのため指摘しない。

## 003 の各指摘の確認

| ID | 結果 | 根拠 |
| --- | --- | --- |
| R-001 | 解消（置き場所は hosts.md で可） | shared/hosts.md:120-131 の C0〜C7 で、`pick-judge --parent` → `prepare --parent` → `task frame` → `tasks`（候補は `run_in_background: true`、全件の戻りを待つ）→ `collect` → `task judge` → `task graft` の順に、`frame` / `fanout` / `judge` / `graft` を呼ばずに回せる。SKILL.md:356 が HOSTS.md の arena の節へ誘導する。worktree の絶対パスは C4 の prompt で固定し、`git status --short` を前後で比べる。host-drift テストも通る |
| R-002 | 解消 | hosts.md:70 は「ホストごとに違う」に直り、「pi のホストだけが持つ」は無い |
| R-003 | 解消 | arena.sh:247-249 で prepare が judge を確認してから worktree を作る。SKILL.md:346 の手順 0 も先頭にある。test-arena.sh が judge 無しの exit 3 と何も作られないことを確認 |
| R-004 | 解消 | arena.sh:344-356 が status 非0の候補を stderr に出し非0で終わる。SKILL.md:350 が 6・7 を止める |
| R-005 | 解消 | arena.sh:250,257 が base を記録し、collect（:371）と finish（:488）が base との diff。候補タスクにコミット禁止（:314）。test-arena.sh にコミットするスタブのケース |
| R-006 | 解消 | SKILL.md:348 が prepare 失敗時の ARENA を `status: skipped` にする。judge 不在は手順 0 で ARENA を作る前に止まる |

## 指摘事項

### R-001 [low] Cursor の judge の Task prompt に Read 行の指定が無い
- 観点: consistency
- 分類: 回帰（fix 由来）
- 場所: shared/hosts.md:129（C6）、hosts.md:60（Task 起動の一般規則）
- 問題: C4 と C7 は prompt の先頭に `Read <SKILL.md の絶対パス> before anything else.` を置くと書くが、C6（judge、`ichy-review`）と C3（frame、`ichy-retrospective`）には無い。一般規則（hosts.md:60）が補うので PdM が読み落とさなければ動くが、C 手順だけを順に実行するとき、judge がスキルを読まずに ARENA の別の節を書く余地がある。
- 根拠: fix が足した C3 / C6 の行（hosts.md:126,129）。C4 と C7 だけが Read 行を明記している。
- 修正案: C3 / C6 の prompt に「先頭は一般規則の `Read` 行（それぞれ `ichy-retrospective` / `ichy-review` の SKILL.md）」と1句足す。`test-arena-doc.sh` で C 手順に Read の語が各 Task にあることを確認する。
- 確認方法: C3〜C7 の各行に Read 行の指示がある（doc test）。
- 状態: regression

### R-002 [low] Cursor の主作業ツリー確認が、すでに変更済みのファイルへの書き込みを検出できず、失敗の戻りの定義も無い
- 観点: edge-cases
- 分類: 回帰（fix 由来）
- 場所: shared/hosts.md:127-128（C4 / C5）
- 問題: arena は回帰の周で動くので、主作業ツリーはすでに未コミットの変更を持つ。`git status --short` の文字列比較は、すでに `M` のファイルを候補が書き換えても同じ出力になり、検出できない（Task に cwd を渡す引数が無いことへの唯一の担保が抜ける）。また C5 の「1件でも失敗の戻り」は、Task の戻りに終了コードが無いので、何を失敗とみなすかが書かれていない（pi は `status`）。
- 根拠: C4 は控えるものを `git status --short` だけにしている。003 R-001 の修正案は「候補の変更を含まないこと」の確認だった。
- 修正案: 控えを `git status --short` に加え `git diff | sha256sum`（未追跡は `git status --porcelain` 側）にする。失敗の戻りは「Task がエラーで終わった、または戻りに最終要約が無い」と書く。
- 確認方法: 文言の確認。自動化は不可（Task は実機の挙動で ASK Q-006 により対象外）。
- 状態: regression

## テスト / UAT

- 既存の自動テスト: arena 系5本と host-drift / hosts-doc は pass（実行済み）。pi の経路は judge 無し、失敗候補、候補のコミットまでスタブで通る
- 追加すべき自動テスト: doc で C3 / C6 の Read 行（R-001）
- 自動化できない残余と理由: Cursor の実機 Task 並列と cwd の遵守（ASK Q-006 により対象外）
- 手動で確認する場合の手順: なし
- 合格条件: なし

## 良い点

- R-003〜R-005 は arena.sh 側で機械的に止まり、テストが付いた。
- SKILL.md にホスト語を入れず、host-drift の規約を守ったまま Cursor の手順を hosts.md に置いた。

## 未確認・前提

- Cursor / Claude Code の実機は未確認（ASK Q-006）。
- 候補を HEAD から作るため、回帰の周の未コミットの変更が候補に無い点は SPEC FR-008 の確定事項として指摘しない。

## 次のアクション

- 回帰2件（どちらも low、hosts.md の文言）は人が判断する。直すなら C3 / C6 の Read 行と C4 / C5 の確認方法。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
