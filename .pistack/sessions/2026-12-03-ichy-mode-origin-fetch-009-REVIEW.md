---
title: "ichy-mode origin fetch"
number: 009
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-mode-origin-fetch-008-REVIEW.md の R-001〜R-005 の解消確認と、その修正で入った fetch-origin テーマの差分"
scope: "test/ichy-mode/test-fetch-origin.sh の今回差分、skills/ichy-mode/SKILL.md の「origin の取得」、README.md の ### ichy-mode 節の origin 取得の記述、skills/ichy-mode/scripts/fetch-origin.sh、2026-12-03-ichy-mode-origin-fetch-007-SPEC.md の追記"
severity: { critical: 0, high: 0, medium: 1, low: 1, info: 1 }
status: superseded
supersedes: ["2026-12-03-ichy-mode-origin-fetch-008-REVIEW.md"]
---

# REVIEW: ichy-mode origin fetch

## 対象と範囲

- 対象: `2026-12-03-ichy-mode-origin-fetch-008-REVIEW.md` の R-001〜R-005 の解消確認。今回の修正で変わった `test/ichy-mode/test-fetch-origin.sh`（先端一致 + dirty の3ケース、rebase + dirty、文言検査の herestring 化、`advance` の追加）、`skills/ichy-mode/scripts/fetch-origin.sh`（判定順）、`skills/ichy-mode/SKILL.md` の「origin の取得」、`README.md` の `### ichy-mode` の origin 取得の記述、`2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`（FR-001 と §6 の追記）。
- 範囲外: `2026-12-03-ichy-mode-origin-fetch-006-REVIEW.md` の R-001〜R-003（未対応のまま。006 は `open` のまま残す）。`subagent-model-display` セッションと、その差分（`extensions/pistack-title.ts`、`shared/hosts.md`、`skills/ichy-mode/scripts/dispatch.sh`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-pistack-title.sh`、`README.md` と `SKILL.md` のモデル表示の追記）。`ichy-retrospective`、`ichy-setup-cross-host-write` の各セッション。
- 参照した根拠: 上記ファイルの現物と `git diff`。判断は `なし`（依頼の前提にある「先端と一致していれば dirty でも成功し、作業ツリーも index も動かさない。sequencer は一致でも止める」を回答として扱う）。検証は `/tmp` に複製した作業ツリーで行い、実リポジトリの作業ツリーは変更していない。`bash test/ichy-mode/test-fetch-origin.sh` は 15 回連続 exit 0。herestring 化した needle 検査は `pipefail` 下で 2000 反復 × 4 needle がすべて一致。判定順を旧位置に戻す変異では、`rebase stopped and dirty` が `fetch-origin: uncommitted changes` で FAIL した。

## 要約

前回の R-001〜R-005 はすべて意図どおり解消している（R-005 は記録のみの `wontfix`）。新規はテストの穴が1件。先端と一致したまま sequencer が進行中の停止を、スイートが観測していない。

## 指摘事項

### R-001 [medium] テストケース不十分: 先端一致 + sequencer の停止を誰も観測しない
- 観点: tests
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:176-185、test/ichy-mode/test-fetch-origin.sh:796-836（rebase-stop と、その dirty 追加分）
- 問題: FR-001 と AC-003 は「rebase / merge / cherry-pick の途中は、HEAD が先端と一致していても `checkout blocked` で止める」を要求している。しかしスイートには、HEAD が先端と一致したまま sequencer が進行している状態が1件も無い。`rebase-stop` は `c1` で止まるので HEAD は先端と一致せず（test/ichy-mode/test-fetch-origin.sh:801-823）、追加された dirty ケースも同じ HEAD のままである（test/ichy-mode/test-fetch-origin.sh:825-836）。そのため、operation_in_progress と先端一致の順序を逆にしてもスイートが通る。`operation_in_progress` の `MERGE_HEAD` と `CHERRY_PICK_HEAD` の分岐も、rebase 以外はどのテストも通っていない。
- 根拠: 使い捨てコピーで先端一致の判定を operation_in_progress の前に移す変異を入れると、`bash test/ichy-mode/test-fetch-origin.sh` は exit 0 のまま（`test-fetch-origin: OK`）。同じ変異に、先端と一致した main で空コミットの `feature` を `git merge --no-ff --no-commit` した状態を渡すと、現行は exit 1 / `fetch-origin: checkout blocked`、変異版は exit 0 / `fetch-origin: already-aligned` になった（HEAD は先端と一致、`MERGE_HEAD` あり、porcelain 空）。
- 修正案: integration を2件足す。(1) `pair` のあと `feature` に空コミットを作り、main（HEAD == 先端）で `git merge --no-ff --no-commit feature` する。`git rev-parse HEAD` == 先端と `MERGE_HEAD` の存在を setup で確かめ、`run_at` の結果が exit 1、stdout 空、stderr が `fetch-origin: checkout blocked`、HEAD と `MERGE_HEAD` と porcelain が不変で、merge が進行したままであること。(2) 同じ配置で `git cherry-pick -n <空コミット>` にして `CHERRY_PICK_HEAD` を立て、同じ期待結果。自動化できない残余とその理由: なし（ローカルの一時リポジトリだけで完結する）。手動で確認する場合: なし。
- 確認方法: 追加後、先端一致の判定を operation_in_progress の前へ移す変異でスイートが FAIL する。現行コードでは exit 0。
- 状態: fixed

### R-002 [low] sequencer の停止文が同じ行で二重になっている
- 観点: readability
- 場所: skills/ichy-mode/SKILL.md:50、README.md:222
- 問題: R-004 の重複解消のあと、同じ行に「他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は止める。stderr は `checkout blocked`。rebase / merge / cherry-pick の途中は、先端と一致していても止める。」と、主語と述語の同じ文が続く。SKILL.md も :47 と :52 で「先端と一致していれば成功」「作業ツリーを動かさない」を2回書いている。R-004 が指摘した読みにくさが、必要な needle を残したまま別の形で戻っている。
- 根拠: skills/ichy-mode/SKILL.md:47、:50、:52、README.md:222 の現物。文言検査は test/ichy-mode/test-fetch-origin.sh:142、:149 でこれらの文をそのまま要求している。
- 修正案: SKILL.md:50 と README.md:222 を「他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は、先端と一致していても止める。stderr は `checkout blocked`。」にまとめる。needle `rebase / merge / cherry-pick の途中は、先端と一致していても止める。` は残るので、test/ichy-mode/test-fetch-origin.sh:142 の needle だけ「他 worktree が既定ブランチを checkout しているときと、」＋上記の文に合わせて直す。SKILL.md:52 は別ブランチと detached の説明に限定し、成功の再掲を落とす（needle `すでに先端と一致していれば成功とし、作業ツリーは動かさない。` を使う検査があれば、その needle も置き換える）。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。`README.md` と `SKILL.md` の「rebase / merge / cherry-pick の途中は」が各1回になる。
- 状態: fixed

### R-003 [info] SPEC の変更履歴に今回の追記が残っていない
- 観点: consistency
- 場所: .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md:45、:75-76、:109-113（§10 変更履歴）
- 問題: R-003 と R-005 の対応で FR-001 と §6 に文を足したが、§10 の変更履歴は初回実装と改版の2行のままで、追記の内容も日付も増えていない。本文と履歴を突き合わせると、FR-001 の「dirty でも `checkout blocked`」と §6 の「先端一致では `git status` を読まない」がいつ入ったか読めない。
- 根拠: SPEC 007 の §10 は 2 行のみ。FR-001 と §6 には追記済み。
- 修正案: §10 に「2026-12-03 | 007 | レビュー対応。sequencer + dirty の文言と、先端一致で status を読まない前提を追記。」を1行足す。実装は変えない。
- 確認方法: §10 の最終行と FR-001 / §6 の記述が対応していること。
- 状態: fixed

## 前回指摘の解消確認（008）

| ID | 前回の指摘 | 確認結果 | 状態 |
| --- | --- | --- | --- |
| R-001 | 文言検査が `pipefail` + `grep -q` の SIGPIPE でフレークする | `printf ... \| grep -qF` は herestring に置き換わり（test/ichy-mode/test-fetch-origin.sh:131、:134、:153）、`pipefail` 下の 2000 反復 × 4 needle がすべて一致。残るパイプは数十バイトの porcelain 検査（:353-355）だけ | fixed |
| R-002 | テストケース不十分: 先端一致の派生ケースと sequencer + dirty | `feature` 上（:369）、detached（:400）、rebase + dirty（:825）が追加され、HEAD・ブランチ・ファイル・index まで検査している。判定順を旧位置へ戻す変異で rebase + dirty が FAIL することを確認 | fixed（先端一致 + sequencer の穴は本レポート R-001） |
| R-003 | sequencer + dirty の文言変化を SPEC が書いていない | FR-001（:45）と §6（:75）に「dirty でも `checkout blocked`」を追記 | fixed |
| R-004 | SKILL.md の既存文が新契約と読み違えられる | SKILL.md:46 を「先端と一致しないときだけ合わせる。…」に書き換え。README.md:222 の重複した「先端と一致しないときに未コミット…」を削除。文言検査は維持 | fixed（新しい重複は本レポート R-002） |
| R-005 | 先端一致の早期成功で `git status` 失敗ガードが通らない | SPEC §6（:76）に「先端と一致する早期成功では `git status` を読まない」を記録。コードは現状維持 | wontfix（記録済み） |

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001（先端一致 + ステージ済み / 未ステージ / 未追跡）、AC-002（先端が先行する dirty）、AC-003 の rebase（クリーン / dirty）、AC-004（SKILL と README の文言）は integration で押さえている。先端一致 + merge / cherry-pick だけが無い。
- 追加すべき自動テスト: 本レポート R-001 の integration 2件（先端一致 + `MERGE_HEAD`、先端一致 + `CHERRY_PICK_HEAD`）。期待結果はどちらも exit 1 / stdout 空 / stderr `fetch-origin: checkout blocked` / HEAD と sequencer の状態が不変。
- 自動化できない残余と理由: なし。origin はローカルパス、sequencer は `--no-commit` / `-n` で再現でき、外部サービスも実機も要らない。
- 手動で確認する場合の手順: なし。
- 合格条件: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。判定順の変異（先端一致を operation_in_progress の前へ移す）でスイートが FAIL する。

## 良い点

- R-001 の修正が原因に合っている。大きな文字列をパイプに流す `grep -q` を herestring に変え、`pipefail` 下の SIGPIPE を構造的に消している。2000 反復でも再現しない。
- 新しいテストが「exit 0 と stdout」だけでなく、stderr 空、HEAD、ブランチ、3ファイルの内容、index の2エントリまで検査している。`feature` と detached も追加され、R-002 の要求を満たす。
- rebase + dirty のテストは、判定順を戻す変異で確実に落ちる。文言の優先順位がテストで固定された。
- 実装の差分は判定順の移動だけで、dirty の判定式、`.pistack` の例外、無視ファイル、fast-forward / checkout、既存の stderr 文言は据え置き。読む範囲が小さい。

## 未確認・前提

- `git status --porcelain` が失敗する具体状態（008 の R-005）は、今回も再現していない。SPEC §6 の記録だけを確認した。
- 実リポジトリでの `bash skills/ichy-mode/scripts/fetch-origin.sh` は、このレビューでは実行していない（依頼の前提にある PdM の実行結果を採用）。ネットワーク越しの fetch と、実リポジトリ固有の状態は未確認。
- 範囲外の差分と他セッションのレポートは読んでいない。`fetch-origin.sh` と SKILL.md の「origin の取得」に他テーマの追記が混ざっていないことだけ確認した。
- `.pistack/sessions/` 配下はレポートの出力先なので、範囲外のセッションファイルは対象にしていない。006 の R-001〜R-003 は未対応のまま。

## 次のアクション

- R-001 の integration 2件を `test/ichy-mode/test-fetch-origin.sh` に足す。
- R-002 の重複文をまとめ、needle を1本だけ直す。
- R-003 の変更履歴を1行足す。実装の変更は不要。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03

- R-001 [medium] fixed。`test/ichy-mode/test-fetch-origin.sh` に integration を2件足した。①`pair merge-stop` のあと `feature` に空コミットを作り、main（HEAD == `origin/HEAD`、porcelain 空）で `git merge --no-ff --no-commit feature` した状態。②`pair cherry-stop` で `feature` を `file.txt` 変更の1コミットにし、origin 側で同じ `file.txt` を変えて先端を進め、main を fast-forward したうえで `git cherry-pick feature` を衝突で止めた状態（HEAD == `origin/HEAD`、`CHERRY_PICK_HEAD` あり）。どちらも exit 1 / stdout 空 / stderr `fetch-origin: checkout blocked` / HEAD・main・ファイル内容が不変で、`MERGE_HEAD` と `CHERRY_PICK_HEAD` が残ることを検査する。修正案の `git cherry-pick -n <空コミット>` は git 2.47.3 で `CHERRY_PICK_HEAD` を作らなかった（`-n` の成功時は sequencer が残らない）ため、`CHERRY_PICK_HEAD` が確実に立つ衝突停止に置き換えた。setup では HEAD == `origin/HEAD` を assert している。
- R-002 [low] fixed。`skills/ichy-mode/SKILL.md` の sequencer 文を「他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は、先端と一致していても止める。stderr は `checkout blocked`。」にまとめ、:52 から成功の再掲を落として「現在ブランチが別の名前でも、先端と同じコミットなら動かさない。」だけを残した。`README.md` の `### ichy-mode` も同じ1文にまとめた。needle は、消えた `すでに先端と一致していれば成功とし、作業ツリーは動かさない。` を `現在ブランチが別の名前でも、先端と同じコミットなら動かさない。` に置き換え、`他 worktree ... 止める。` をまとめた文に合わせた。再発防止に「rebase / merge / cherry-pick の途中は」が SKILL.md と README.md の各1回であることを assert に足した。
- R-003 [info] fixed。`2026-12-03-ichy-mode-origin-fetch-007-SPEC.md` §10 の最終行に「2026-12-03 | 007 | レビュー対応。sequencer + dirty の文言と、先端一致で status を読まない前提を追記。」を足した。実装は変えていない。
- 検証: `bash test/ichy-mode/test-fetch-origin.sh` を10回連続で実行し、すべて exit 0（`test-fetch-origin: OK`）。判定順を旧位置に戻す変異（先端一致を `operation_in_progress` の前へ移す）を `/tmp` の複製に入れると `FAIL: merge stopped at the tip (expected [1], got [0])` で exit 1。merge ケースを外した複製でも `FAIL: cherry-pick stopped at the tip (expected [1], got [0])` で exit 1、現行コードでは exit 0。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は `verify: all checks passed`（exit 0）。`ICHY_MODE_SUBAGENT=1` のままでは `dispatch.sh` のネスト拒否（exit 4）で止まるため、検証時だけ外した。`grep -oF 'rebase / merge / cherry-pick の途中は'` は SKILL.md 1件、README.md 1件。
- 触ったファイル: `test/ichy-mode/test-fetch-origin.sh`、`skills/ichy-mode/SKILL.md`、`README.md`、`.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`、このレポート。
