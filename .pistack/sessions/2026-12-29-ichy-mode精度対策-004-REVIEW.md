---
title: "ichy-mode精度対策"
number: 004
date: 2026-12-29
reviewer: "agent"
target: /agent/repos/pistack/.pistack/sessions/2026-12-29-ichy-mode精度対策-001-SPEC.md と origin/main..HEAD
scope: 全件（SPEC、skills/ichy-mode/SKILL.md、文言を固定する test/**/test-*.sh、前回 R-001〜R-004 の解消確認）
severity: { critical: 0, high: 4, medium: 2 }
status: open
written: yes
supersedes: ["2026-12-29-ichy-mode精度対策-003-REVIEW.md"]
---

# REVIEW: ichy-mode精度対策

## 対象と範囲

- 対象: SPEC `2026-12-29-ichy-mode精度対策-001-SPEC.md`（status: implemented）と、`origin/main..HEAD` の差分。前回 `2026-12-29-ichy-mode精度対策-003-REVIEW.md` の各 R-### の解消確認を含む。
- 見たパス: `skills/ichy-mode/SKILL.md`、差分に含まれる `test/**/test-*.sh`、SPEC、前回 REVIEW と対応ログ。実装差分のパスは SKILL.md と test のみ（AC-010）。セッションの SPEC / REVIEW は対象の文書である。
- 範囲外: `.pistack/claims/ichy-mode精度対策.claim`（session-scope の `in` だが、制約によりコミットしない）。他の未完了セッションは無い。
- 前回指摘の確認:
  - 前回 R-001: 解消。`skills/ichy-mode/SKILL.md:578` が `<ichy-ask-dir>` は `skills/ichy-ask` の絶対パス、と定義する。同じ節の `find-ask.sh` / `new-ask-file.sh` / `append-ask-answer.sh` / `finalize-ask.sh` は `bash <ichy-ask-dir>/scripts/...`。プレースホルダのままでは exit 127。定義した絶対パスでは一時ディレクトリに ASK を作れた。`test/ichy-mode/test-skill-shape.sh:269-274` が定義と呼び出しを固定する。
  - 前回 R-002: 解消。`skills/ichy-mode/SKILL.md:936` が `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended` を書き、`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パス、と定義する。残件は L469 の `skills/ichy-fix/scripts/list-findings.sh`。`retro-slugs.sh` は PATH に無く、リポジトリのスクリプトは存在する。`test-skill-shape.sh:275-277` が固定する。
  - 前回 R-003: 解消。`skills/ichy-mode/SKILL.md:517-518` が、cleanup のサブエージェントに `cleanup-reviews.sh --porcelain` の KEEP 行を返させ、理由が `ASK not done` の行の slug 列から取る、と書く。この作業ツリーの porcelain では KEEP 理由に `ASK not done (status=in-progress)` と `session unresolved` と `unresolved` が同時に出る。`test/ichy-mode/test-session-cleanup.sh:250-251` が固定する。
  - 前回 R-004: 解消。上記の doc テストが R-001〜R-003 の契約を固定する。
- 002 の指摘も、現行で解消したままである。`続き` 行 L292、Issue の `append-ask-answer.sh` と質問文 L130、前回 REVIEW のパス L859、記録失敗時の扱い L855。
- 参照した根拠: SPEC FR-003 / FR-007 / NFR-001〜004 / AC-001〜010、origin/main の `skills/ichy-mode/SKILL.md` と `test/ichy-mode/test-session-cleanup.sh`、関連テスト 46 本の `./scripts/verify.sh` 結果、o200k 計測。

## 要約

前回 R-001〜R-004 は解消し、トークン上限と関連テストは満たす。
セッション完了・一覧・ループ・arena の実行コマンドから origin の絶対パスが落ち、裸の名前は PATH に無い。
判定: 要修正

## 指摘事項

### R-001 [high] セッション完了の対象控えとコミットと Issue 番号の実行パスが落ちている
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:80
- 問題: origin は、対象の控えを `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>`、コミットを `bash <skill-dir>/scripts/session-commit.sh ...`、Issue の検証を `bash <skill-dir>/scripts/issue-refs.sh`、と書いていた。現行は `session-scope.sh --slug <slug>`（L80）、`session-commit.sh ...`（L101）、`issue-refs.sh check` / `record` / `show`（L120-133）だけで、`bash` の絶対パスが1つも無い。`<skill-dir>` と `<ichy-cleanup-dir>` の定義は残っている（L164、L733）。短縮コミット `68f5bba` の時点でパスが落ち、前回 R-001〜R-004 の fix はこの行を変えていない。SPEC は実行時の振る舞いを変えない。
- 失敗シナリオ: `resolved` でセッションを完了する。PdM は L80 どおり `session-scope.sh --slug <slug>` を実行する。この名前は PATH に無い。コマンドが見つからず exit 127。`in` / `out` が控えられない。続けて L101 の `session-commit.sh` も command not found。セッションの変更がコミットされない。Issue 番号がある依頼では、L122 の `issue-refs.sh check` も command not found。origin では定義済みの絶対パスで控えとコミットと番号確認ができた。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:50`、`:56`、`:64`。現行 L80、L83、L101、L120-133。`grep -cF 'bash <ichy-cleanup-dir>/scripts/session-scope.sh'` と `bash <skill-dir>/scripts/session-commit.sh` と `bash <skill-dir>/scripts/issue-refs.sh` はいずれも 0。手元で `session-scope.sh` / `session-commit.sh` / `issue-refs.sh` は PATH に無く、裸の実行は exit 127。`bash skills/ichy-cleanup/scripts/session-scope.sh --slug 'ichy-mode精度対策'` は `in` 行を出す。`68f5bba` の同ファイルでも当該 bash パスは 0。前回の fix 差分はこの3コマンドの呼び出しを変えていない。
- 修正案: origin と同じく、対象の控えは `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>`、コミットは `bash <skill-dir>/scripts/session-commit.sh`、Issue の検証・記録・読み出しは `bash <skill-dir>/scripts/issue-refs.sh`、と書く。プロジェクトルートで実行する、も残す。同じ節の後続の裸の名前も、origin が絶対パスで書いていた呼び出しは戻す。
- 確認方法: 「セッション完了のコミット」と「Issue の番号」に、上記の `bash <...>/scripts/...` があること。doc テストがその文字列を固定すること。
- 状態: open

### R-002 [high] 依頼なし一覧とループ判定の実行パスが落ちている
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:318
- 問題: origin は、依頼が無いときの一覧を `bash <skill-dir>/scripts/request-menu.sh build --save <保存先>`、答えの解決を `bash <skill-dir>/scripts/request-menu.sh resolve --answer ... --from ...`、周の数と打ち切りを `bash <skill-dir>/scripts/loop-next.sh ...`、と書いていた。現行は `request-menu.sh build --save`（L318）、`request-menu.sh resolve`（L323）、`loop-next.sh --request ...`（L482）だけで、絶対パスが無い。FR-007 はこれらの stdout だけを見る。パスが無いとコマンド自体が実行できない。`68f5bba` の時点で落ち、前回の fix はこの行を変えていない。
- 失敗シナリオ: 依頼が無い。PdM は L318 どおり `request-menu.sh build --save <保存先>` を実行する。PATH に無いので exit 127。一覧が出ず、`依頼を文章で書いてください。` にも進めない。ループでは、`review` が戻るたびに L482 の `loop-next.sh` を実行する。command not found。`next=` が取れず、次の `fix` も retro も決められない。origin では絶対パスで一覧と `next=` が取れた。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:180`、`:342`。現行 L318、L323、L482。`bash <skill-dir>/scripts/request-menu.sh` と `bash <skill-dir>/scripts/loop-next.sh` の件数は 0。手元で裸の `request-menu.sh` / `loop-next.sh` は exit 127。`bash skills/ichy-mode/scripts/request-menu.sh build --save` は `state=resume` を出す。`test/ichy-mode/test-skill-shape.sh:231-235` と `test/ichy-mode/test-request-menu.sh:539-540` はコマンド名だけを見る。
- 修正案: origin と同じく `bash <skill-dir>/scripts/request-menu.sh build --save` と `resolve`、`bash <skill-dir>/scripts/loop-next.sh` を書く。同じ節の後続の裸の `request-menu.sh` / `loop-next.sh` も、実行する呼び出しは絶対パスに戻す。
- 確認方法: 「選択肢の提示」と手順の5に、上記の `bash <skill-dir>/scripts/...` があること。doc テストがその文字列を固定すること。
- 状態: open

### R-003 [high] 最新 REVIEW・フェーズ題名・再開 ASK の判定パスが落ちている
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:500
- 問題: origin は、最新 `*-REVIEW.md` を `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug>`、フェーズ題名の slug を `bash <ichy-cleanup-dir>/scripts/session-slug.sh`、題名の重なり確認を `bash <ichy-ask-dir>/scripts/find-ask.sh --slug` と `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh`、再開の ASK を `bash <ichy-ask-dir>/scripts/find-ask.sh --slug`、と書いていた。現行のループ出口 L500、フェーズ L621-622、題名指定の再開 L669、未完了セッション L752 と L777 は裸の名前である。`latest-session-file.sh` の絶対パスは「接続の中断」L978 に1件だけ残る。セッショントークの `find-ask.sh --title` は前回 fix で絶対パスに戻ったが、`--slug` の呼び出しは戻っていない。`68f5bba` の時点で落ち、前回の fix はセッショントーク以外を変えていない。
- 失敗シナリオ: ループを must-fix 空で抜ける。PdM は L500 どおり `latest-session-file.sh --slug <slug>` を実行する。PATH に無いので exit 127。最新 REVIEW の絶対パスが取れず、retro に渡せない。大きな要件をフェーズに分けるとき、L621 の `session-slug.sh` と L622 の `find-ask.sh --slug` / `latest-session-file.sh` も command not found。題名の衝突を確認できない。`resume` で ASK が `in-progress` のとき、L777 の `find-ask.sh --slug` も command not found。続ける ASK を決められない。origin では絶対パスで判定できた。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:346`、`:459`、`:584`、`:599`。現行 L500、L621-622、L669、L752、L777、L798。`bash <ichy-cleanup-dir>/scripts/latest-session-file.sh` は 1（L978 のみ）。`bash <ichy-cleanup-dir>/scripts/session-slug.sh` と `bash <ichy-ask-dir>/scripts/find-ask.sh --slug` は 0。手元で裸の `latest-session-file.sh` / `session-slug.sh` / `find-ask.sh` は exit 127。定義した絶対パスでは `latest-session-file.sh --slug 'ichy-mode精度対策'` が 004-REVIEW を返す。`test/ichy-cleanup/test-latest-session-file.sh:68` と `test/ichy-ask/test-find-ask.sh:57-60` はコマンド名だけを見る。
- 修正案: origin と同じく、最新ファイル・slug・`--slug` の ASK 検索を、それぞれのディレクトリの `bash <...>/scripts/...` に戻す。L978 に残っている接続の中断の呼び出しはそのまま使う。
- 確認方法: 手順の5、フェーズへの分割、未完了セッションに、上記の絶対パスがあること。doc テストがその文字列を固定すること。
- 状態: open

### R-004 [high] arena と回帰の再 fix 記録の実行パスが落ちている
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:853
- 問題: origin は、再 fix の記録を `bash <skill-dir>/scripts/fix-record.sh refix ...`、arena の各手順を `bash <skill-dir>/scripts/arena.sh ...` と `bash <skill-dir>/scripts/new-arena-file.sh ...`、と書いていた。現行の `fix-record.sh fix`（L477）と `fix-record.sh show`（L847）は絶対パスのまま残るが、`fix-record.sh refix`（L853）は裸の名前である。arena 節の `pick-judge` / `prepare` / `frame` / `fanout` / `collect` / `judge` / `graft` / `finish` と `new-arena-file.sh`（L877-895）も裸の名前で、`bash <skill-dir>/scripts/arena.sh` は 0 件である。`68f5bba` の時点で落ち、前回の fix はこの節を変えていない。
- 失敗シナリオ: 再レビューで regression が出て `next=refix-regression` になる。PdM は L853 どおり `fix-record.sh refix ...` を実行する。PATH に無いので exit 127。L855 は exit 0 でなければ再 fix をせず、条件を満たさないときと同じに扱う、と書くので、再 fix に入れない。arena に進む周では、L877 の `arena.sh pick-judge` と L878 の `new-arena-file.sh` も command not found。arena を始められない。origin では絶対パスで記録と arena が実行できた。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:639`、`:653-661`。現行 L853、L877-895。`bash <skill-dir>/scripts/fix-record.sh refix` と `bash <skill-dir>/scripts/arena.sh` と `bash <skill-dir>/scripts/new-arena-file.sh` は 0。手元で裸の `fix-record.sh` / `arena.sh` / `new-arena-file.sh` は exit 127。`bash skills/ichy-mode/scripts/fix-record.sh show --latest` は `refix=available` を返す。`test/tooling/test-regression-docs.sh:28` と `test/ichy-mode/test-arena-doc.sh:36-39` はコマンド名だけを見る。
- 修正案: origin と同じく、`bash <skill-dir>/scripts/fix-record.sh refix` と、arena 手順の `bash <skill-dir>/scripts/arena.sh` / `new-arena-file.sh` を戻す。既に絶対パスの `fix` / `show` はそのままにする。
- 確認方法: 「回帰の再 fix」と「arena」に、上記の `bash <skill-dir>/scripts/...` があること。doc テストがその文字列を固定すること。
- 状態: open

### R-005 [medium] 課金種別と実績記録と利用上限の選出の実行パスが落ちている
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:434
- 問題: origin は、課金種別を `bash <skill-dir>/scripts/model-billing.sh <provider>`、実績を `bash <skill-dir>/scripts/run-record.sh start/finish/stats`、手順の3の強さの幅を `bash <skill-dir>/scripts/strength-range.sh filter`、利用上限の選出を `bash <skill-dir>/scripts/quota-fallback.sh select`、と書いていた。現行の L434 は `model-billing.sh <provider>`、L535 は `run-record.sh start/finish`、L430 は `strength-range.sh filter`、L948 は `quota-fallback.sh select` で、いずれも裸の名前である。スナップショット節 L250-251 には `strength-range.sh` と `quota-fallback.sh` の絶対パスが残るが、手順の3と「利用上限」の実行行は裸のままである。`68f5bba` の時点で落ち、前回の fix はこの行を変えていない。
- 失敗シナリオ: 一覧からモデルを選ぶ。PdM は L434 どおり `model-billing.sh <provider>` を実行する。command not found は 0 以外なので、L435 により課金種別を使わず難易度だけで選ぶ。同程度の payg をサブスクより先に選ぶことがある。Cursor / Claude では L535 の `run-record.sh start` が command not found。記録の失敗でステップは止まらないが、実績が残らない。利用上限のあと L948 の `quota-fallback.sh select` が command not found。選出が 0 以外なので再起動しない。origin では絶対パスで課金種別と記録と代替候補が取れた。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:317-318`、`:368-374`、`:704`。現行 L430、L434、L535、L948。`bash <skill-dir>/scripts/model-billing.sh` と `bash <skill-dir>/scripts/run-record.sh` は 0。`bash <skill-dir>/scripts/quota-fallback.sh` は 1（スナップショット節のみ）。手元で裸の `model-billing.sh` / `run-record.sh` / `quota-fallback.sh` / `strength-range.sh` は exit 127。`bash skills/ichy-mode/scripts/model-billing.sh cursor` は `subscription` を返す。`test/ichy-mode/test-pool-billing.sh:312` と `test/ichy-mode/test-run-record.sh:430-434` はコマンド名だけを見る。
- 修正案: origin と同じく、課金・実績・手順の3の `strength-range.sh`・「利用上限」の `quota-fallback.sh select` を `bash <skill-dir>/scripts/...` に戻す。スナップショット節の既存の絶対パスはそのままにする。
- 確認方法: 手順の3、「実績の記録と統計」、「利用上限」に、上記の絶対パスがあること。doc テストがその文字列を固定すること。
- 状態: open

### R-006 [medium] テストケース不十分: 落ちた絶対パスを doc テストが固定せず、origin のパス検査を緩めている
- 観点: tests
- 分類: 新規（fix と無関係）
- 場所: test/ichy-mode/test-session-cleanup.sh:205
- 問題: AC-008 の関連テスト 46 本は成功する。ただし R-001〜R-005 の実行パスは、同じ意味で固定する検査が無い。origin の `test-session-cleanup.sh` は `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` と `bash <skill-dir>/scripts/session-commit.sh` を固定していた。現行は裸の `session-scope.sh --slug <slug>` と `session-commit.sh` に緩めている。AC-009 は期待値を緩めて通す変更はしない、と書く。`test-skill-shape.sh` の AC-006 もコマンド名だけである。前回 R-004 で足した検査は、ASK と retro-slugs のパスだけを見る。
- 失敗シナリオ: 実装が `session-scope.sh` と `session-commit.sh` と `request-menu.sh` と `loop-next.sh` と arena の絶対パスを落としたまま、関連テストがすべて成功する。今回の欠落がそのまま通った。前回までの再レビューで、同じ種類の欠落がパス検査の緩みによって残った。
- 根拠: `./scripts/verify.sh` に関連 46 本を渡して成功。origin/main `test/ichy-mode/test-session-cleanup.sh:215`、`:220`。現行 `test/ichy-mode/test-session-cleanup.sh:205`、`:210`。`test-skill-shape.sh:229-244`。SKILL.md を上記の bash パスで検索しても、R-001〜R-005 の呼び出しは 0 件（`latest-session-file.sh` は接続の中断の1件、`quota-fallback.sh` はスナップショット節の1件を除く）。
- 修正案: 追加する自動テスト（unit）: `test-session-cleanup.sh` が origin と同じく、セッション完了の `bash <ichy-cleanup-dir>/scripts/session-scope.sh` と `bash <skill-dir>/scripts/session-commit.sh` を固定する。`test-skill-shape.sh` または同じ層の doc テストが、`bash <skill-dir>/scripts/request-menu.sh`、`loop-next.sh`、`issue-refs.sh`、`arena.sh`、`new-arena-file.sh`、`fix-record.sh refix`、`model-billing.sh`、`run-record.sh`、および `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh` と `session-slug.sh`、`bash <ichy-ask-dir>/scripts/find-ask.sh --slug` を固定する。期待結果は、欠けるとテストが失敗すること。
- 確認方法: 上記の絶対パス文字列を SKILL から一時的に外すと、対応するテストが失敗すること。自動化できない残余: ホストが経路表どおりに節を落とさないか、PdM が実際に絶対パスへ置き換えるかは、このリポジトリの自動テストでは観測しない（SPEC の残余と同じ）。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 部分的。AC-008 の関連 46 本は `./scripts/verify.sh` で成功。o200k は 44996。`description:` 以外の行は 220 トークン以下。description 行は origin と同じ。見出しは残っている。前回 R-001〜R-004 の契約は doc テストで固定されている。R-001〜R-005 の絶対パスは固定されておらず、origin が固定していたセッション完了のパス検査は緩められている。
- 追加すべき自動テスト: R-006 に書いた unit の doc テスト。
- 自動化できない残余と理由: ホストが SKILL.md をどう読むか、PdM が経路表どおりに例外を落とさないかは、自動テストでは観測しない。
- 手動で確認する場合の手順: なし。受け入れは自動テストとトークン計測。
- 合格条件: R-001〜R-005 を直したあと、追加した doc テストと関連テストが成功すること。

## 良い点

- 前回 R-001〜R-004 の契約は SKILL.md に戻り、対応する doc テストが同じ意味で固定している。
- 002 の `続き` 行、Issue の記録手順、回帰の再 fix の前提と記録失敗時の扱いも残っている。
- `## 依頼種別` は origin の取得とスナップショットのあと、選択肢の提示の前にある。
- 残すと書いた `##` 見出しは欠けていない。description は変えていない。
- トークンは 56029 未満かつ 45000 以下。行長上限も満たす。
- ループ出口の正本は手順の5にあり、標準パターンと未完了セッションは参照にしている。
- 変更ファイルは SKILL.md と test に収まっている。
- セッショントークの ASK 操作、claim の acquire、review-state、retro-slugs、接続の中断の latest-session-file は、絶対パスのまま残っている。

## 未確認・前提

- ホストが実際に SKILL.md をどう読むかは見ていない。
- 実装メモが挙げた 46 本以外の実行時スクリプト試験は、スクリプト差分が無いので回していない。
- Issue 節 L130 とフェーズ節 L626 の裸の `new-ask-file.sh` / `append-ask-answer.sh` は、origin も同じ裸の名前だったので、今回の指摘にしていない。
- `session-claim.sh` の heartbeat / release が裸の名前なのも、origin と同じなので指摘にしていない。acquire は絶対パスのままである。
- 仕様の委譲の複雑な例が origin より短い点は、判断規則「要件が複雑なとき」と「判断が付かないときは複雑としない」が残っているので、指摘にしていない。

## 次のアクション

- R-001〜R-005 の実行パスを origin と同じ絶対パスに戻し、R-006 の doc テストを足す。緩めた `test-session-cleanup.sh` の期待も origin のパス検査に戻す。
- 直したあと、同じタイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
