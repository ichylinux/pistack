---
title: "ichy-mode origin fetch"
number: 008
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-mode-origin-fetch-007-SPEC.md（status: implemented）と、それに対応する未コミット差分"
scope: "skills/ichy-mode/scripts/fetch-origin.sh、skills/ichy-mode/SKILL.md の「origin の取得」、README.md の ### ichy-mode 節、test/ichy-mode/test-fetch-origin.sh の今回差分、SPEC 007"
severity: { critical: 0, high: 0, medium: 2, low: 2, info: 1 }
status: superseded
supersedes: []
---

# REVIEW: ichy-mode origin fetch

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`（status: implemented）と、それに対応する未コミット差分。ファイルは `skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-mode/SKILL.md` の「origin の取得」、`README.md` の `### ichy-mode` 節、`test/ichy-mode/test-fetch-origin.sh`。判断は `なし`（依頼の前提にある「先端と一致していれば dirty でも成功、作業ツリーも index も動かさない」を回答として扱う）。
- 範囲外: `2026-12-03-ichy-mode-origin-fetch-006-REVIEW.md` の R-001〜R-003（post-checkout 失敗の復旧、そのテスト不足、既定ブランチ上の `.pistack` 衝突）。直っていないので 006 は `open` のまま残し、この report でも `superseded` にしない。他セッション（`subagent-model-display`、`ichy-retrospective`、`ichy-setup-cross-host-write`）と別テーマの差分（`extensions/pistack-title.ts`、`shared/hosts.md`、`test/tooling/test-pistack-title.sh`、`skills/ichy-mode/scripts/dispatch.sh`、`test/ichy-mode/test-dispatch.sh`）。005 の SPEC は 007 により `superseded`。
- 参照した根拠: 上記5ファイルの現物と `git diff`、SPEC 007、006 の指摘本文。`bash test/ichy-mode/test-fetch-origin.sh` は 8 回連続 exit 0（`test-fetch-origin: OK`、git 2.47.3）。ローカルパスの origin を使った使い捨てリポジトリで、旧スクリプト（`git show HEAD:skills/ichy-mode/scripts/fetch-origin.sh`）と新スクリプトを同じ状態に対して実行して比べた。実リポジトリの作業ツリーは変更していない。

## 要約

判定順の移動そのものは SPEC どおりで、先端一致なら dirty でも exit 0 で何も動かさない（AC-001 は満たす）。要修正。文言検査が `pipefail` + `grep -q` の SIGPIPE でフレークし、sequencer + dirty のメッセージ変化と先端一致の派生ケースが未テスト。

## 指摘事項

### R-001 [medium] 文言検査が pipefail と grep -q の SIGPIPE でフレークする
- 観点: tests
- 場所: test/ichy-mode/test-fetch-origin.sh:131、test/ichy-mode/test-fetch-origin.sh:153（`set -euo pipefail` は test/ichy-mode/test-fetch-origin.sh:4）
- 問題: README の節を `printf '%s\n' "$mode_section" | grep -qF -- "$needle" || fail ...` で検査している。`$mode_section` は 8265 バイトで `PIPE_BUF`（4096）を超えるため、`grep -q` が最初の一致で読むのをやめて終了すると、`printf` の残りの write が EPIPE になり、`pipefail` によりパイプライン全体が 141 になる。grep は一致しているのに `fail` が走る。依頼の前提にある「1回だけ `README.md ichy-mode section should mention: fetch-origin.sh` で FAIL、直後の3回は exit 0」と同じ形の失敗である。この差分は `stop_needles` に3本足して（test/ichy-mode/test-fetch-origin.sh:149-151）、同じパイプの実行回数を増やしている。
- 根拠: 同じループを回して再現した。1500 反復 × 4 needle で 2 回、`iter 840 needle=fetch-origin.sh status=141` と `iter 1131 needle=未完了セッションの判定、序盤ゲート、子の起動より前 status=141`。200 反復 × 3 needle でも 1 回。`bash test/ichy-mode/test-fetch-origin.sh` 自体は 8 回連続 exit 0。原因は差分ではなく、前からあるパイプの書き方である（依頼の観測がこの SIGPIPE か、別セッションによる `README.md` の同時書き換えかは特定していない）。
- 修正案: パイプをやめてヒアストリングにする。`grep -qF -- "$needle" <<<"$mode_section" || fail ...`。同じ形の test/ichy-mode/test-fetch-origin.sh:134（`Q-001` の検査）も直す。もしくは `grep -F -- "$needle" >/dev/null` にして `-q` の早期終了を避ける。`lacks`（test/ichy-mode/test-fetch-origin.sh:42）は入力がファイルなので変更不要。
- 確認方法: 修正後、`for i in $(seq 1 2000); do bash test/ichy-mode/test-fetch-origin.sh || break; done` が全件 exit 0。修正前は上記のループで 141 が出る。
- 状態: fixed

### R-002 [medium] テストケース不十分: 先端一致の派生ケースと sequencer + dirty の優先順位
- 観点: tests
- 場所: test/ichy-mode/test-fetch-origin.sh:332-367（新しい aligned-dirty ブロック）、test/ichy-mode/test-fetch-origin.sh:748-775（rebase-stop）
- 問題: FR-002 は「別のブランチ名のまま一致していても動かさない」を含むが、足した統合テストは `main` 上だけで、`feature` 上で HEAD が先端と一致して dirty のケースと、detached で先端と一致して dirty のケースが無い。FR-001 の「sequencer の途中は先端と一致していても止める」も、rebase-stop がツリーの綺麗な状態でしか回していない（test/ichy-mode/test-fetch-origin.sh:766 が porcelain 空を前提にしている）。そのため、rebase / merge / cherry-pick の途中で dirty のときに出す1行が `uncommitted changes` から `checkout blocked` に変わったことをスイートが観測しない。
- 根拠: 使い捨てリポジトリで実測。rebase 停止のうえ `feat.txt` に未ステージ変更を置くと、新スクリプトは exit 1 / `fetch-origin: checkout blocked`、旧スクリプト（`HEAD:` の版）は exit 1 / `fetch-origin: uncommitted changes`。`feature` 上で HEAD == 先端、ステージ済み + 未ステージ + 未追跡を置くと新スクリプトは exit 0 / `fetch-origin: already-aligned`、ブランチは `feature` のまま、HEAD 不変（期待どおり）。detached で先端 + 未ステージも exit 0 / `already-aligned`、DETACHED のまま（期待どおり）。どちらもスイートには無い。
- 修正案: 追加する自動テストは integration の3件。(1) `feature` 上で HEAD == 先端、未ステージ + 未追跡 + ステージ済みのとき、exit 0、stdout は `fetch-origin: already-aligned`、stderr 空、ブランチは `feature`、HEAD と各ファイルと index は不変。(2) detached で先端、未ステージのとき、exit 0、`already-aligned`、DETACHED のまま、HEAD 不変。(3) rebase 停止のうえ追跡ファイルに未ステージ変更があるとき、exit 1、stderr は `fetch-origin: checkout blocked`、rebase の ref とファイルは不変（メッセージの優先順位を固定する）。自動化できない残余とその理由: なし（ローカルパスの origin と一時リポジトリのフックで完結する）。手動で確認する場合: なし。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。修正案の (3) を旧順序に戻すと落ちる。
- 状態: fixed

### R-003 [low] sequencer 途中かつ dirty の stderr が変わることを SPEC が書いていない
- 観点: consistency
- 場所: .pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md:36、同 :71、skills/ichy-mode/scripts/fetch-origin.sh:174-182
- 問題: 判定順の移動で、rebase / merge / cherry-pick の途中でツリーが汚れているときの1行が `uncommitted changes` から `checkout blocked` に変わった。文字列そのものは増減していないが、どの場面でどちらを出すかが変わる。SPEC §3 の「既存の stderr 文言は変えない」と §6 の前提は、メッセージの割り当ても現状維持と読めるので実装と食い違う。依頼の前提（sequencer は一致していても `checkout blocked`）とは整合する。
- 根拠: 上記 R-002 の実測（新: `checkout blocked` / 旧: `uncommitted changes`）。SKILL.md:50 と README.md:222 も、重なった場面の優先順位は書いていない。
- 修正案: SPEC の §4 FR-001 か §6 の前提に「sequencer の途中は、dirty でも `uncommitted changes` ではなく `checkout blocked` を出す」と1文足す。手順文に足すなら文言検査の needle も1本足す。スクリプトは変えない。
- 確認方法: SPEC の記述と実装の一致を確認し、R-002 の (3) が振る舞いを固定する。
- 状態: fixed

### R-004 [low] SKILL.md の既存文が新契約と読み違えられる
- 観点: readability
- 場所: skills/ichy-mode/SKILL.md:46、README.md:222
- 問題: SKILL.md は「合わせるのは、未コミットの変更が無く、fast-forward かクリーンな checkout で先端と一致するときだけである。」の直後に「先端と一致しているときは、未コミット（…）があっても成功とし」を置く。合わせる／成功の区別を読み解かないと矛盾に見える。新しい契約は「一致していれば取り込むものが無いので成功」なので、先頭の文をその前提で書き直すほうが読みやすい。README.md:222 は1つの長い行の中で「先端と一致しないときに未コミット…」を2回、「先端と一致…」を2回書いている。
- 根拠: skills/ichy-mode/SKILL.md:46-47 と :52、README.md:222 の現物。
- 修正案: SKILL.md:46 を「先端と一致しないときだけ合わせる。合わせるのは…先端と一致するときだけである」に置き換える。README.md:222 の重複した文を削る。文言検査が要求する文（`未コミットにはステージ済みと未追跡を含む。` など）は残す。
- 確認方法: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0。
- 状態: fixed

### R-005 [info] 先端一致の早期成功で `git status` 失敗ガードが通らなくなる
- 観点: edge-cases
- 場所: skills/ichy-mode/scripts/fetch-origin.sh:184-186
- 問題: `git status --porcelain` 自体が失敗したら `uncommitted changes` で止める保険が、先端一致の経路では走らなくなった。index や作業ツリーを読めない状態でも exit 0 になる。取り込むものが無い以上ユーザの判断とは整合するが、この保険が先端一致で意味を失ったことは SPEC に書かれていない。
- 根拠: 差分での移動（`git diff`）。status が失敗する具体状態は再現していない。
- 修正案: 現状維持。記録するなら SPEC §6 に「先端一致では status を読まない」と1文。
- 確認方法: 不要（判断の記録のみ）。
- 状態: wontfix

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001〜AC-004 の主経路（先端一致 + dirty、先端が先行する dirty、rebase 停止、SKILL/README の文言）は integration で押さえている。
- 追加すべき自動テスト: R-002 の3件（`feature` 上で先端一致 + dirty、detached で先端一致 + dirty、rebase 停止 + dirty の `checkout blocked`）。R-001 の修正後、スイートを 2000 回連続で回して exit 0 を確認する。
- 自動化できない残余と理由: なし。origin はローカルパス、sequencer は `GIT_SEQUENCE_EDITOR` で再現でき、外部サービスも実機も要らない。
- 手動で確認する場合の手順: なし。
- 合格条件: `bash test/ichy-mode/test-fetch-origin.sh` が exit 0 で、連続実行してもフレークしない。

## 良い点

- 動かしたのは順序だけで、dirty の判定式、`.pistack` の例外、`ignored file would be overwritten`、fast-forward と checkout、`stderr` の文字列は据え置き。差分が小さく、レビューしやすい。
- 新しい aligned-dirty テストが、exit 0 と `already-aligned` だけでなく stderr 空、HEAD、ブランチ、3つのファイル内容、2つの index エントリまで検査している。`setup:` の前提も porcelain で確かめている。
- 既存の dirty ケースを `advance` で「先端が先行」の配置に直し、止まるままであることを保った（dirty-unstaged、pistack-and-edit）。
- SPEC は AC を自動テストの形で書き、自動化できない残余を「なし」と明示している。

## 前回指摘の引き継ぎ（006、範囲外・未対応）

| ID | 重要度 | 内容 | 状態 |
| --- | --- | --- | --- |
| R-001 | high | post-checkout の失敗で ref だけ戻り、再実行できなくなる | open（006 のまま） |
| R-002 | medium | テストケース不十分: post-checkout 失敗後の復旧 | open（006 のまま） |
| R-003 | low | 既定ブランチ上の `.pistack` 衝突が手順に無い | open（006 のまま） |

## 未確認・前提

- 依頼の観測（1回だけ FAIL、直後3回は exit 0）の原因は、SIGPIPE のフレークか、別セッションによる `README.md` の同時書き換えか、特定していない。SIGPIPE 側は再現済み（R-001）。
- `git status --porcelain` が失敗する具体状態（R-005）は再現していない。
- 範囲外の差分（`extensions/pistack-title.ts`、`shared/hosts.md`、`dispatch.sh`、`test-dispatch.sh`、`test-pistack-title.sh`）と他セッションのレポートは読んでいない。今回の変更との衝突は見つからなかった（`fetch-origin.sh` と `SKILL.md` の「origin の取得」に他テーマの追記は無い）。
- `.pistack/sessions/` 配下はレポートの出力先なので、範囲外のセッションファイルは対象にしていない。

## 対応ログ

- 2026-12-03 / R-001 / `printf ... | grep -qF` を `grep -qF -- "$needle" <<<"$mode_section"` に置き換えた（README の 2 ループと `Q-001` の検査）。`pipefail` 下の SIGPIPE を避ける。検証: needle ループ 2000 回 × 21 needle で `needle-loop ok=1`、`bash test/ichy-mode/test-fetch-origin.sh` 10 回連続 exit 0、`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` exit 0。触ったファイル: `test/ichy-mode/test-fetch-origin.sh`
- 2026-12-03 / R-002 / integration を3件足した。(1) `feature` 上で HEAD == 先端、ステージ済み + 未ステージ + 未追跡 → exit 0 / `already-aligned` / stderr 空 / branch・HEAD・ファイル・index 不変。(2) detached で先端、未ステージ → exit 0 / `already-aligned` / DETACHED のまま / HEAD・ファイル・index 不変。(3) rebase 停止 + 追跡ファイルの未ステージ変更 → exit 1 / `checkout blocked` / HEAD・feature・ファイル・rebase ディレクトリ不変。検証: スイート exit 0。旧順序（operation_in_progress を dirty 判定の後ろへ移動）に一時的に戻すと (3) が `got [fetch-origin: uncommitted changes]` で FAIL することを確認し、スクリプトは元に戻した（`cmp` 一致）。触ったファイル: `test/ichy-mode/test-fetch-origin.sh`
- 2026-12-03 / R-003 / SPEC 007 の FR-001 に「作業ツリーが dirty でも `uncommitted changes` ではなく `checkout blocked` を出す」を、§6 の前提に同じ1文を足した。実装は変えていない。検証: R-002 の (3) が振る舞いを固定。触ったファイル: `.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`
- 2026-12-03 / R-004 / SKILL.md の「合わせるのは…」を「先端と一致しないときだけ合わせる。合わせるのは…先端に一致するときだけである。」に直し、README.md の `### ichy-mode` から重複した「先端と一致しないときに未コミット（…）があるとき」と「すでに先端と一致していれば成功とし…」を削った。文言検査の needle は残した。検証: スイート exit 0。触ったファイル: `skills/ichy-mode/SKILL.md`、`README.md`
- 2026-12-03 / R-005 / 現状維持。コードは変えず、SPEC 007 §6 の前提に「先端と一致する早期成功では `git status` を読まない」と記録した。検証: 不要（判断の記録のみ）。触ったファイル: `.pistack/sessions/2026-12-03-ichy-mode-origin-fetch-007-SPEC.md`
