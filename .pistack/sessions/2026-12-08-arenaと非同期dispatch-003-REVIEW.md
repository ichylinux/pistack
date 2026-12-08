---
title: "arenaと非同期dispatch"
number: 003
date: 2026-12-08
reviewer: "agent"
target: 未コミットの変更（arena / 非同期 dispatch。.pistack を除く）
scope: 全件
severity: { critical: 0, high: 2, medium: 3, low: 1, info: 0 }
status: superseded
supersedes: []
---

# REVIEW: arenaと非同期dispatch

## 対象と範囲

- 対象: `git status` の未コミット変更（dispatch.sh / dispatch-await.sh / arena.sh / new-arena-file.sh / cleanup-reviews.sh / pistack-title.ts / ichy-models.sh / shared/hosts.md / 各 SKILL.md / 新規テスト）
- 範囲外: `test/tooling/test-skill-add-adr.sh` の HEAD からの失敗、`.pistack/`
- 参照した根拠: SPEC 002、ASK 001、RETRO「次回への申し送り」。arena 系5テストと pistack-title テストは実行して全部 exit 0

## 要約

判定: 要修正。pi の経路は SPEC どおりでテストも通る。Cursor の手順が SKILL.md に無く PdM が各段を回せない（R-001）、hosts.md に旧記述が残り矛盾する（R-002）。Claude Code を arena 対象外にする扱いは、別ベンダー judge の決定と整合するので現状維持。

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium / low / info。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
再レビューの指摘は分類（回帰（fix 由来） / 新規（fix と無関係））を書き、回帰は状態 regression にする。初回は分類を書かない。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 分類: （再レビューのみ: 回帰（fix 由来） / 新規（fix と無関係））
- 場所: path/to/file:123
- 問題:
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

### R-001 [high] Cursor で PdM が arena を回す手順が SKILL.md に無い
- 観点: consistency
- 場所: skills/ichy-mode/SKILL.md:339-361（arena の節）、skills/ichy-mode/scripts/arena.sh:151-160（require_pi_only）、shared/hosts.md:104-118
- 問題: SKILL.md の手順 3・4・6・7 は `arena.sh frame` / `fanout` / `judge` / `graft` だけを書く。Cursor ではこの4つが exit 1 になる。Cursor 用の `arena.sh tasks` / `task frame|judge|graft`、`pick-judge --parent`、候補の Task を `run_in_background: true` で起動して全部の戻りを待つこと、frame / judge / graft の Task の `model`（slug）は hosts.md の表1行にしかない。具体的な呼び出し順（task の出力を Task の prompt に渡す、候補ごとの worktree の渡し方、collect の前に全候補が戻ったことの確認）が無い。さらに Task ツールには cwd を渡す引数が無く、`c<n>.task` が「作業ディレクトリは候補用の worktree」と書くだけなので、候補が主作業ツリーを書き換えうる。
- 根拠: 申告の「Cursor で成立」は、テストでは prepare / tasks / finish だけ確認（test-arena.sh:140-150）で、frame / judge / graft の Task 経路と並列待ちは手順にも自動テストにも無い。
- 修正案: SKILL.md の arena の節に Cursor の手順を足す（`pick-judge --parent` を先に実行 → `tasks` の各行を Task `run_in_background: true` で起動し全部の戻りを待つ → `task frame|judge|graft` の出力を Task で起動）。worktree の絶対パスを prompt の先頭で作業ディレクトリとして固定し、終了後に主作業ツリーの `git status` が候補の変更を含まないことを PdM が確認する、までを書く。`test-arena-doc.sh` に Cursor 用の語（`tasks`、`run_in_background`、`pick-judge --parent`）の存在確認を足す。
- 確認方法: `ICHY_SETUP_HOST=cursor` で SKILL.md の手順だけを順に実行でき、`frame` 等を呼ばずに最後の `finish` まで行ける。
- 状態: fixed

### R-002 [high] hosts.md に旧記述が残り arena の節と矛盾する
- 観点: consistency
- 場所: shared/hosts.md:70 と shared/hosts.md:104-118
- 問題: 70 行目は「プールは pi のホストだけが持つ。Cursor / Claude Code にその列が無いときは arena を起動せず、人に返す」と書くが、同じファイルの arena の節（Cursor は `implementer_cursor_pool` で起動する）と矛盾する。`HOSTS.md` は全スキルの symlink なので、Cursor の PdM が読むと arena を起動しない結論になりうる。
- 根拠: 上記2か所。「3ホスト対応」の上流決定と SPEC の実装メモ（Cursor は成立）にも反する。
- 修正案: 70 行目を「候補の列はホストごとに違う（「arena」の節）。列が2件未満、または別ベンダーの judge が無いときは起動せず、人に返す」へ直す。
- 確認方法: `test-arena-doc.sh` に「pi のホストだけが持つ」が hosts.md に無いことの grep を足す。
- 状態: fixed

### R-003 [medium] judge の有無を候補の実装の前に確認する手順が無い
- 観点: errors
- 場所: skills/ichy-mode/SKILL.md:342-345（不発）と手順 2〜6、skills/ichy-mode/scripts/arena.sh:233-262（cmd_prepare）
- 問題: 「不発」は `pick-judge` の exit 3 を挙げるが、手順に `pick-judge` の呼び出しが無く、`prepare` も judge を確認しない。pi で別 provider の reviewer が無いと、frame・fanout（候補3件の実行）の後の手順 6 の `judge` で exit 3 になる。SPEC FR-015 は judge が無いときに arena を起動しないとしている。ARENA ファイルも手順 1 で先に作られ、`status: running` のまま残る。
- 根拠: cmd_prepare は pool しか見ない。cmd_judge だけが pick_judge を呼ぶ。
- 修正案: 手順 1 の前に `arena.sh pick-judge`（Cursor は `--parent` 付き）を置き、exit 3 なら ARENA も作らず従来どおり止める。または prepare の中で judge を確認する。
- 確認方法: judge 無しの設定で `prepare` が exit 3、worktree も run dir も残らない（test-arena.sh に追加）。
- 状態: fixed

### R-004 [medium] 失敗した候補を検出せずに judge・統合へ進む
- 観点: edge-cases
- 場所: skills/ichy-mode/scripts/arena.sh:340-345（cmd_fanout の await）、skills/ichy-mode/scripts/dispatch-await.sh:51
- 問題: dispatch-await は非0の status をそのまま出して exit 0 にする。fanout はその rc だけを返すので、候補の1件が失敗（status 非0）しても fanout は成功する。SKILL.md は status を確認する指示も、候補が揃わないとき（FR-015）に arena を止める指示も書いていない。壊れた候補（空パッチ）が judge と統合役に渡る。
- 根拠: arena.sh に status を判定する箇所が無い。test-arena.sh にも失敗候補のケースが無い。
- 修正案: fanout は status 非0の候補があれば、その行を stderr に出して非0で終える（または SKILL.md に「候補が揃わないときは finish して人に返す」と書く）。テスト: 1候補が exit 7 のスタブで fanout が非0。
- 確認方法: 上記のテスト。
- 状態: fixed

### R-005 [medium] collect / finish が HEAD との差分に依存し、候補のコミットを取りこぼす
- 観点: correctness
- 場所: skills/ichy-mode/scripts/arena.sh:370-372（cmd_collect）、arena.sh:489（finish の diff --stat）
- 問題: `git diff --cached HEAD` は worktree の現在の HEAD との比較。候補（ichy-execute）が自分のブランチにコミットすると HEAD が進み、パッチが空になる。候補タスク文（arena.sh:307-316）はコミット禁止を書いていない。commit-mode が `none` 以外のプロジェクトで起きうる。さらに push するモードでは `arena/<runid>/<n>` が外へ出る。
- 根拠: prepare はベース commit を記録していない（candidates.tsv に無い）。
- 修正案: prepare でベース commit を `run/base` に保存し、collect / finish はそれとの diff にする。候補タスク文に「コミットとプッシュをしない」を足す。
- 確認方法: 候補が worktree でコミットするスタブで、パッチに変更が入る。
- 状態: fixed

### R-006 [low] 失敗経路でスタブの ARENA が残る
- 観点: readability
- 場所: skills/ichy-mode/scripts/new-arena-file.sh:104-115、skills/ichy-mode/SKILL.md:351
- 問題: 不発や途中失敗の後、`status: running` の ARENA が残る。`finish` は途中失敗でも実行する指示だが、不発のとき（手順 1 の後で prepare が失敗）は finish する run が無いので、ARENA を `running` のまま放置する扱いが書かれていない。R-003 の修正で多くは解消する。
- 根拠: 手順 1 が最初。
- 修正案: 不発のとき ARENA を消す、または `status: skipped` にする指示を足す。
- 確認方法: 文言の確認。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。pi の経路と Cursor の prepare / tasks / finish はスタブで通る（実行済み）
- 追加すべき自動テスト: integration で judge 無しの prepare、失敗候補を含む fanout、候補がコミットした場合の collect、doc で Cursor 手順と hosts.md の旧記述の除去
- 自動化できない残余と理由: 実機の Cursor の Task 並列（ASK Q-006 により対象外）
- 手動で確認する場合の手順: （操作 → 期待結果。自動化できるものをここに書かない）
- 合格条件:

## 良い点

- pi の経路は SPEC の FR / AC どおりで、スタブのテストが通る。cleanup の ARENA は単独を触らない。
- Claude Code を arena 対象外（exit 3）にした判断は、別ベンダー judge の決定と整合し、hosts.md に理由がある。

## 未確認・前提

- Cursor / Claude Code の実機は未確認（ASK Q-006）。ichy-models.sh と dispatch.sh の差分は arena から呼ばれる範囲だけ読んだ。

## 次のアクション

- R-001 / R-002 を先に直し、R-003〜R-005 を同じ周で直す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-08 ichy-fix（R-001〜R-006）

- R-001（Cursor の手順）: `shared/hosts.md` の「arena」の節に「Cursor の arena 手順」（C0〜C7）を追加。候補は `tasks` の各行を Task（`run_in_background: true`）で起動し、全件の戻りを待ってから `collect`。主作業ツリーの `git status --short` を起動前後で比べる。judge / graft / frame の model は slug。SKILL.md には Cursor の語を入れていない（`test-skill-host-drift` が SKILL.md のホスト語を禁止するため。REVIEW の修正案の置き場所 SKILL.md から変えた理由）。`test/ichy-mode/test-arena-doc.sh` に `tasks`、`run_in_background`、`pick-judge --parent`、`task judge/graft` の存在確認を足した（対象は hosts.md）。
- R-002（hosts.md の旧記述）: `shared/hosts.md` の「候補の列」の文を、ホストごとの列（pi は `implementer_pool`、Cursor は `implementer_cursor_pool`）に直した。「pi のホストだけが持つ」は消え、doc test で不在を確認。
- R-003（judge の確認）: `arena.sh prepare` が候補の列を確かめた後、worktree を作る前に `pick-judge`（`--parent` 対応）を実行し、無ければ exit 3 で何も作らない。SKILL.md の手順 0 に `pick-judge` を置いた（ARENA を作る前）。テスト: judge 無しで prepare が exit 3、worktree・branch・run dir が増えない。
- R-004（失敗候補）: `arena.sh fanout` は `dispatch-await` の後、各 `c<n>.out/status` を見る。1件でも非0なら `did not succeed` を stderr に出し、最初の非0 status で終了。SKILL.md の手順 4 に「1件でも非0なら 6・7 を行わず collect と finish で回帰で止める」を追記。テスト: `STUB_FAIL_MODEL` で候補2が exit 7 → fanout が 7、`c2.out status=7` を表示、finish 後にブランチ 0。
- R-005（コミットの取りこぼし）: `prepare` がベース commit を `run/base` に記録。`collect` と `finish` の diff を `HEAD` から `base` に変えた。候補のタスク文に「コミット、ブランチ作成・切替、プッシュをしない」を追加。テスト: `STUB_COMMIT=1` で候補が commit → patch に変更が入り、主 HEAD が動かない、finish 後にブランチ 0。
- R-006（ARENA が running のまま残る）: SKILL.md の手順 2 に「prepare が exit 1 なら ARENA の `status: running` を `status: skipped` に書き換えて止める」。手順 0 の pick-judge が先なので judge 不在では ARENA を作らない。テストは doc（`status: skipped`）。

追加発見: なし。ASK 001（Q-001〜Q-006）の確定事項だけに従い、質問は出していない。Claude Code の arena 対象外（exit 3）は現状維持で、変えていない。

検証:
- 対象テスト（前景で実行）: `bash test/ichy-mode/test-arena.sh` → OK。`bash test/ichy-mode/test-arena-doc.sh` → OK。`bash test/tooling/test-skill-host-drift.sh` / `test-hosts-doc.sh` / `test/ichy-retrospective/test-skill-doc.sh` / `test/ichy-adr/test-skill-doc.sh` → すべて OK。
- 全テスト（修正前のベースライン）: `test/tooling/test-skill-add-adr.sh` を除く 55 本すべて PASS。
- 全件の verify: `scripts/verify.sh` は `test/tooling/test-skill-add-adr.sh` で止まるため、同じ除外（その1行だけ `continue` で飛ばす。ROOT は固定）を入れたコピーを作って実行。`verify: all checks passed`（OK 88 行、SKIP 1 行: test-skill-add-adr.sh）。コピーは作業用の scratchpad にあり、リポジトリの `scripts/verify.sh` は変えていない。
- `test/tooling/test-skill-add-adr.sh` は単体でも `FAIL: expected one ADR`（範囲外・既存）。
- 実 pi / 実モデルは呼んでいない（テストは ICHY_PI のスタブ）。Cursor の実機 Task 並列は ASK Q-006 により対象外。

残 open: 0（R-001〜R-006 すべて fixed）。コミット・プッシュはしていない。
