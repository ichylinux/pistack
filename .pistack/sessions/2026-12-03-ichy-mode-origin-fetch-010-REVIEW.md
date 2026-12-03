---
title: "ichy-mode origin fetch"
number: 010
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-mode-origin-fetch-009-REVIEW.md の R-001〜R-003 の解消確認と、その修正で入った fetch-origin テーマの差分"
scope: "test/ichy-mode/test-fetch-origin.sh の差分（先端一致 + merge / cherry-pick の停止、sequencer 文の回数検査、aligned dirty 系）、skills/ichy-mode/scripts/fetch-origin.sh の判定順、skills/ichy-mode/SKILL.md の「origin の取得」、README.md の ### ichy-mode 節、2026-12-03-ichy-mode-origin-fetch-007-SPEC.md の §10 追記"
severity: { critical: 0, high: 0, medium: 1, low: 1, info: 1 }
status: fixed
supersedes: ["2026-12-03-ichy-mode-origin-fetch-009-REVIEW.md"]
---

# REVIEW: ichy-mode origin fetch

## 対象と範囲

- 対象: `2026-12-03-ichy-mode-origin-fetch-009-REVIEW.md` の R-001〜R-003 の解消確認。今回の修正で変わった `test/ichy-mode/test-fetch-origin.sh`（`pair merge-stop` :846、`pair cherry-stop` :874、sequencer 文の回数検査 :156-162、`pair aligned-dirty` :341 / `-feature` :376 / `-detached` :407）、`skills/ichy-mode/scripts/fetch-origin.sh` の判定順（:172-186）、`skills/ichy-mode/SKILL.md` の「origin の取得」（:45-53）、`README.md` の `### ichy-mode`（:222）、`2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`（§10 の追記）。
- 範囲外: `2026-12-03-ichy-mode-origin-fetch-006-REVIEW.md` の R-001〜R-003（未対応のまま。006 は `open` で残す）。`subagent-model-display` セッションとその差分（`extensions/pistack-title.ts`、`shared/hosts.md`、`skills/ichy-mode/scripts/dispatch.sh`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`、`README.md` と `SKILL.md` のモデル表示の追記）。`ichy-retrospective`、`ichy-setup-cross-host-write` の各セッション。
- 参照した根拠: 上記ファイルの現物と `git diff`。判断は `なし`（依頼の前提にある「origin の先端と一致していれば未コミットがあっても成功し、作業ツリーも index も動かさない。rebase / merge / cherry-pick の途中は一致でも止める」を回答として扱う）。検証は `/tmp/rv010` に複製した作業ツリーと、`/tmp` の使い捨てリポジトリで行い、実リポジトリの作業ツリーは変更していない。

## 要約

009 の R-001〜R-003 はすべて意図どおり解消している。判定順を戻す変異と、`MERGE_HEAD` / `CHERRY_PICK_HEAD` の検出を落とす変異は、いずれもスイートが FAIL する。
残る穴は `rebase-apply`（`git rebase --apply` / `git am`）の停止だけ。この分岐を消してもスイートは exit 0 で、先端一致の rebase-apply 停止では `already-aligned` を返す変異になる。
他は SPEC §7 のテスト計画が追記に追随していない点と、`git revert` の停止を対象外にしている点。

## 指摘事項

### R-001 [medium] テストケース不十分: rebase-apply の停止をスイートが観測しない
- 観点: tests
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:40、test/ichy-mode/test-fetch-origin.sh:803-871
- 問題: `operation_in_progress` は `rebase-merge` と `rebase-apply` の両方を見るが、スイートが作る rebase は `git rebase -i`（`rebase-merge`）だけである（:803-820）。`rebase-apply` は `git rebase --apply` と `git am` が使う別バックエンドで、`git rebase --apply` は既定ブランチでも衝突で止まりうる。その分岐を消してもスイートが通るため、009 の R-001 と同じ「先端一致 + sequencer の停止が観測されない」穴が、このバックエンドに残っている。
- 根拠: `/tmp/rv010` の複製で `skills/ichy-mode/scripts/fetch-origin.sh:40` を `for name in rebase-merge; do` に変えると `bash test/ichy-mode/test-fetch-origin.sh` は exit 0（`test-fetch-origin: OK`）。同じ変異に、`origin/main` を `--apply` で rebase して衝突停止した状態（`HEAD` == `origin/HEAD`、`rebase-apply` あり、`git status --porcelain` は `UU file.txt`）を渡すと、現行は exit 1 / `fetch-origin: checkout blocked`、変異版は exit 0 / `fetch-origin: already-aligned` になった。衝突した rebase を抱えたまま成功を返すため、PdM はそのまま次の工程へ進む。
- 修正案: integration を1件足す。`pair rebase-apply-stop` で `feature` に `file.txt` を変更するコミットを作り、`advance` で origin 側の同じ `file.txt` を変え、`feature` 上で `git rebase --apply origin/main` を衝突で止める。setup で `git rev-parse --path-format=absolute --git-path rebase-apply` がディレクトリであること、`HEAD` == `origin/HEAD`、`porcelain` が `UU file.txt` を含むことを確かめる。`run_at` の結果は exit 1、stdout 空、stderr が `fetch-origin: checkout blocked`、HEAD・`main`・`feature`・`file.txt` が不変で、`rebase-apply` が残ること。`git am` を使う変種は同じ分岐なので1件で足りる。自動化できない残余とその理由: なし（ローカルの一時リポジトリだけで完結する）。手動で確認する場合: なし。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。`for name in rebase-merge; do` に変えると `FAIL: rebase-apply stopped at the tip` で exit 1。
- 状態: fixed

### R-002 [low] SPEC §7 のテスト計画が merge / cherry-pick の追加テストを反映していない
- 観点: consistency
- 場所: .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md:85（§7）、:61（AC-003）
- 問題: AC-003 は「rebase / merge / cherry-pick の途中は exit 1」を要求し、009 の R-001 対応で merge と cherry-pick の integration が追加された。しかし §7 の AC-003 行は「rebase の途中」のままで、merge / cherry-pick と「先端と一致していても止める」ことがテスト計画から読めない。テスト計画だけを読むと、追加された2件が AC-003 のどこを担保するのか分からない。
- 根拠: SPEC §7 の表は4行（AC-001〜AC-004）で、AC-003 のケース欄は `rebase の途中` のみ。`test/ichy-mode/test-fetch-origin.sh:846` と `:874` に merge / cherry-pick のケースがある。
- 修正案: §7 の AC-003 行を `rebase（`rebase-merge` / `rebase-apply`）/ merge / cherry-pick の途中（先端と一致したままの停止を含む）` に直し、期待結果へ「先端一致でも `checkout blocked`。stdout を書かない」を足す。実装は変えない。
- 確認方法: §7 の AC-003 行と、FR-001 / AC-003 と、`test/ichy-mode/test-fetch-origin.sh` の sequencer ケースが1対1で対応すること。
- 状態: fixed

### R-003 [info] `git revert` の途中は operation_in_progress が見ない（AC の対象外）
- 観点: edge-cases
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:40-51（`rebase-apply` / `MERGE_HEAD` / `CHERRY_PICK_HEAD` のみ）、:182-186（先端一致の早期成功）
- 問題: `git revert` が衝突で止まると `REVERT_HEAD` ができるが、`operation_in_progress` はこれを見ない。先端と一致したまま revert が止まっていると、merge / cherry-pick とは逆に `already-aligned` で exit 0 になる。FR-001 / AC-003 は rebase / merge / cherry-pick だけを対象にしているので仕様違反ではないが、同じ sequencer の中で扱いが分かれる。
- 根拠: `/tmp/rv010d` の使い捨てリポジトリで `git revert` を衝突停止させると `REVERT_HEAD` があり、`HEAD` == `origin/HEAD`、`git status --porcelain` は `UD file.txt`。現行の `fetch-origin.sh` は `fetch-origin: already-aligned` で exit 0 を返した（作業ツリーも ref も動かさないので実害は小さい）。
- 修正案: 現状維持。仕様の対象を広げるかは PdM の判断なので、ここでは変更を求めない。記録するなら SPEC §3「やらないこと」か §6 の前提に「`git revert` の途中は対象外。先端と一致していれば `already-aligned` を返す」を1行足す。
- 確認方法: 仕様に追記した場合、`git revert` 衝突 + 先端一致で `already-aligned` / exit 0、ref と作業ツリーが不変であること。
- 状態: wontfix

## 前回指摘の解消確認（009）

| ID | 前回の指摘 | 確認結果 | 状態 |
| --- | --- | --- | --- |
| R-001 | 先端一致 + sequencer の停止をスイートが観測しない | `pair merge-stop`（:846）が空コミットの `--no-ff --no-commit` で `MERGE_HEAD` を立て、setup で HEAD == `origin/HEAD` と porcelain 空を assert したうえで exit 1 / stdout 空 / `checkout blocked` / HEAD・main・file.txt・`MERGE_HEAD` を検査する。`pair cherry-stop`（:874）も同様に `CHERRY_PICK_HEAD` で検査する。`/tmp` の複製で判定順を先端一致優先に戻すと `FAIL: merge stopped at the tip (expected [1], got [0])`、`MERGE_HEAD` の検出を落とすと同 FAIL、`CHERRY_PICK_HEAD` の検出を落とすと `FAIL: cherry-pick stopped at the tip (expected [1], got [0])`。依頼の前提にある「integration 2件と sequencer 文の各1回の assert」が実際に入っている | fixed（rebase-apply の残りは本レポート R-001） |
| R-002 | sequencer の停止文が同じ行で二重になっている | `skills/ichy-mode/SKILL.md:50` と `README.md:222` が「他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は、先端と一致していても止める。stderr は `checkout blocked`。」の1文にまとまり、SKILL.md:52 から成功の再掲が落ちた。needle は `現在ブランチが別の名前でも、先端と同じコミットなら動かさない。` に置き換わり、`test/ichy-mode/test-fetch-origin.sh:156-162` が SKILL.md と README 節の各1回を assert する。`grep -oF` の回数は SKILL.md 1、README 節 1 | fixed |
| R-003 | SPEC の変更履歴に今回の追記が残っていない | `2026-12-03-ichy-mode-origin-fetch-007-SPEC.md` §10 の最終行に「2026-12-03 \| 007 \| レビュー対応。sequencer + dirty の文言と、先端一致で status を読まない前提を追記。」が入り、FR-001（:45）と §6（:76）の追記内容と対応する | fixed（§7 の追随は本レポート R-002） |

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001（先端一致 + ステージ済み / 未ステージ / 未追跡、既定ブランチ・別ブランチ・detached の3変種）、AC-002（先端が先行する dirty 各種）、AC-003（`rebase-merge` の停止と dirty、先端一致の merge / cherry-pick 停止）、AC-004（SKILL と README の文言、sequencer 文の回数）を integration で押さえている。`rebase-apply` だけが無い。
- 追加すべき自動テスト: 本レポート R-001 の integration 1件（`git rebase --apply` を衝突で止め、HEAD == `origin/HEAD` のまま `checkout blocked`、stdout 空、ref と作業ツリーと `rebase-apply` が不変）。層は integration、既存の `pair` / `advance` / `run_at` をそのまま使える。
- 自動化できない残余と理由: なし。origin はローカルパス、sequencer は `--apply` / `--no-commit` / 衝突で再現でき、外部サービスも実機も要らない。
- 手動で確認する場合の手順: なし。
- 合格条件: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0 で、判定順の変異（先端一致を `operation_in_progress` の前へ移す）、`MERGE_HEAD` / `CHERRY_PICK_HEAD` / `rebase-apply` の各検出を落とす変異のすべてで FAIL する。

## 良い点

- 009 の R-001 が原因に合っている。merge は空コミットの `--no-ff --no-commit`、cherry-pick は衝突停止で `CHERRY_PICK_HEAD` を確実に立てており、setup で HEAD == `origin/HEAD` を assert しているので「先端一致のまま停止」という条件がテスト自身で固定されている。`-n` が sequencer を残さないという実測に合わせて修正案を置き換えた判断も正しい。
- 停止の検査が exit 1 だけでなく、stdout 空、stderr の1行、HEAD・ブランチ・ファイル内容、sequencer の残存まで見ている。変異4種のうち3種が確実に落ちる。
- 判定順のコメント（`fetch-origin.sh:172-173`）が「なぜ一致を未コミットより先に置くか」を残している。SPEC §6 の「先端一致では `git status` を読まない」とも一致する。
- ドキュメントの重複が減り、needle を消すのではなく新しい1文へ付け替えている。回数 assert で同じ重複が戻らないようにした点は、R-002 の再発防止として妥当。

## 未確認・前提

- 実リポジトリでの `bash skills/ichy-mode/scripts/fetch-origin.sh` は、このレビューでは実行していない（依頼の前提にある PdM の実行結果 `fetch-origin: already-aligned` / exit 0 を採用）。ネットワーク越しの fetch と実リポジトリ固有の状態は未確認。
- `./scripts/verify.sh` は実行していない。指摘の判定には不要と判断した。
- `git status --porcelain` が失敗する具体状態（008 の R-005、009 でも未再現）は、今回も再現していない。SPEC §6 の記録だけを確認した。
- 006 の R-001〜R-003（post-checkout 失敗の復旧など）は範囲外で、未対応のまま。`2026-12-03-ichy-mode-origin-fetch-006-REVIEW.md` は `open` で残す。
- 範囲外の差分（`extensions/pistack-title.ts`、`shared/hosts.md`、`skills/ichy-mode/scripts/dispatch.sh`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`）は読んでいない。`fetch-origin.sh`、SKILL.md の「origin の取得」、README.md の `### ichy-mode` に他テーマの追記が混ざっていないことだけ確認した。
- 他の未完了セッション: `ichy-mode origin fetch`（006 の REVIEW が open）、`ichy-setup-cross-host-write`（002 の REVIEW）、`subagent-model-display`（ASK / SPEC / REVIEW が進行中）。いずれも対象にしていない。

## 次のアクション

- R-001 の `rebase-apply` の integration 1件を `test/ichy-mode/test-fetch-origin.sh` に足す。
- R-002 の §7 AC-003 行を、追加済みの merge / cherry-pick と `rebase-apply` に合わせて直す。
- R-003 は現状維持。仕様に「revert は対象外」を1行足すかは PdM の判断。
- 006 の R-001〜R-003 は別セッションとして未対応のまま。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 / R-001 / fixed

- 何をしたか: `test/ichy-mode/test-fetch-origin.sh` に `pair rebase-apply-stop` を追加した。`feature` の `file.txt` を変更したコミットと `advance` した origin 側を衝突させ、`git rebase --apply origin/main` を止める。setup で `rebase-apply` ディレクトリ、HEAD == `origin/HEAD`、porcelain の `UU file.txt` を assert する。実行結果は exit 1、stdout 空、stderr `fetch-origin: checkout blocked`、HEAD・ブランチ・`file.txt` 不変、`rebase-apply` 残存を検査する。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` を5回連続で実行し、すべて exit 0（`test-fetch-origin: OK`）。`skills/ichy-mode/scripts/fetch-origin.sh:40` を `for name in rebase-merge; do` に変えると exit 1、`test-fetch-origin: FAIL: rebase --apply stopped at the tip (expected [1], got [0])`。変異は元に戻した（`cmp` で一致を確認）。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。
- 触ったファイル: `test/ichy-mode/test-fetch-origin.sh`

### 2026-12-03 / R-002 / fixed

- 何をしたか: SPEC §7 の AC-003 行を `rebase（`rebase-merge` / `rebase-apply`）/ merge / cherry-pick の途中（先端と一致したままの停止を含む）` に直し、期待結果へ「先端一致でも `checkout blocked`。stdout を書かない。ref と作業ツリーは不変」を足した。§10 に変更履歴を1行追加した。実装は変えていない。
- 検証: §7 の AC-003 行が FR-001 / AC-003 と、`test/ichy-mode/test-fetch-origin.sh` の `pair rebase-stop` / `pair rebase-apply-stop` / `pair merge-stop` / `pair cherry-stop` に1対1で対応することを目視で確認。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0。
- 触ったファイル: `.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`

### 2026-12-03 / R-003 / wontfix

- 何をしたか: 現状維持。`git revert` の途中は FR-001 / AC-003 の対象外のままにし、コードもテストも変えていない。SPEC §6 の前提に「`git revert` の途中は対象外。先端と一致していれば `already-aligned` を返す」を1行記録した。
- 理由: `現状維持`。仕様の対象を広げるかは PdM の判断であり、この作業単位では変更しない。
- 検証: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0。`fetch-origin.sh` と revert の挙動は変えていない。
- 触ったファイル: `.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`
