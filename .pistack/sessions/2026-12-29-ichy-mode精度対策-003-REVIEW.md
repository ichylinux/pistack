---
title: "ichy-mode精度対策"
number: 003
date: 2026-12-29
reviewer: "agent"
target: /agent/repos/pistack/.pistack/sessions/2026-12-29-ichy-mode精度対策-001-SPEC.md と origin/main..HEAD
scope: 全件（SPEC、skills/ichy-mode/SKILL.md、文言を固定する test/**/test-*.sh、前回 R-001〜R-005 の解消確認）
severity: { critical: 0, high: 2, medium: 2 }
status: superseded
written: yes
supersedes: ["2026-12-29-ichy-mode精度対策-002-REVIEW.md"]
fix_model: "inherit"
---

# REVIEW: ichy-mode精度対策

## 対象と範囲

- 対象: SPEC `2026-12-29-ichy-mode精度対策-001-SPEC.md`（status: implemented）と、`origin/main..HEAD` の差分。前回 `2026-12-29-ichy-mode精度対策-002-REVIEW.md` の各 R-### の解消確認を含む。
- 見たパス: `skills/ichy-mode/SKILL.md`、差分に含まれる `test/**/test-*.sh`、SPEC、前回 REVIEW と対応ログ。実装差分のパスは SKILL.md と test のみ（AC-010）。セッションの SPEC / REVIEW は対象の文書である。
- 範囲外: `.pistack/claims/ichy-mode精度対策.claim`（session-scope の `in` だが、制約によりコミットしない）。他の未完了セッションは無い。
- 前回指摘の確認:
  - 前回 R-001: 解消。`skills/ichy-mode/SKILL.md:292` の `続き` 行が、再開先の要求節を列挙する。`test/ichy-mode/test-skill-shape.sh:148-168` がその行を機械判定する。
  - 前回 R-002: 解消。`skills/ichy-mode/SKILL.md:130` に `append-ask-answer.sh` と「対応内容のコミットに refs を付ける Issue」、ユーザには聞かない、がある。`test/ichy-mode/test-issue-refs.sh:269-272` が固定する。
  - 前回 R-003: 解消。`skills/ichy-mode/SKILL.md:858` が前回 REVIEW の絶対パスを `前提` に書く。`test/tooling/test-regression-docs.sh:44` が固定する。
  - 前回 R-004: 解消。`skills/ichy-mode/SKILL.md:854` が記録失敗時は条件を満たさないときと同じに扱う。`test/tooling/test-regression-docs.sh:45` が固定する。
  - 前回 R-005: 解消。上記3本の doc テストが R-001〜R-004 の契約を固定する。
- 参照した根拠: SPEC FR-003 / FR-007 / NFR-001〜004 / AC-001〜010、origin/main の `skills/ichy-mode/SKILL.md`、`skills/ichy-cleanup/scripts/cleanup-reviews.sh` の KEEP 理由、関連テスト 46 本の `./scripts/verify.sh` 結果、o200k 計測。

## 要約

前回 R-001〜R-005 は解消し、トークン上限と関連テストは満たす。
ASK 作成の `<ichy-ask-dir>` が未定義で、振り返りの残タスクも KEEP の理由で絞れていない。
判定: 要修正

## 指摘事項

### R-001 [high] ASK 作成コマンドの `<ichy-ask-dir>` が定義されていない
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:578
- 問題: セッショントークの5は `bash <ichy-ask-dir>/scripts/new-ask-file.sh "<レビュータイトル>"` を実行し、失敗したら質問を始めない、と書く。現行 SKILL.md に `<ichy-ask-dir>` の定義は無い。origin は同じ呼び出しの直前で `<ichy-ask-dir>` を `skills/ichy-ask` の絶対パスと定義し、プロジェクトルートで実行し、`ichy-ask` のディレクトリへ移動しない、と書いていた。短縮コミット `68f5bba` の時点で定義だけが落ち、呼び出しのプレースホルダが残った。前回の R-001〜R-005 の fix はこの行を変えていない。
- 失敗シナリオ: `実装して` を受け、セッショントークの質問一覧が空でない。PdM は L578 のコマンドを文字どおり実行する。シェルは `ichy-ask-dir: No such file or directory` で exit 1 になる。同じ項目が「失敗したら質問を始めない」と書くので、ASK を作れず質問も始めない。ホームのスキルディレクトリを探すと、このリポジトリが定める絶対パス解決から外れる。origin では定義済みの絶対パスで ASK を作り、質問を始められた。
- 根拠: 現行 `skills/ichy-mode/SKILL.md:578`。ファイル全体を `ichy-ask-dir` で検索すると、この1行だけである。origin/main の `skills/ichy-mode/SKILL.md:416-417`。`68f5bba` の同ファイル L578 に同じ未定義の呼び出しがある。手元で `bash <ichy-ask-dir>/scripts/new-ask-file.sh "demo"` は exit 1。`skills/ichy-ask/scripts/new-ask-file.sh` 自体は存在する。`<skill-dir>`、`<ichy-setup-dir>`、`<ichy-cleanup-dir>` は現行でも定義されている（L164、L422、L732）。
- 修正案: origin と同じく、`<ichy-ask-dir>` は `skills/ichy-ask` の絶対パスである、とセッショントークに書く。プロジェクトルートで実行し、`ichy-ask` のディレクトリへ移動しない、も戻す。同じ節の `find-ask.sh` / `append-ask-answer.sh` / `finalize-ask.sh` も、origin と同じ `bash <ichy-ask-dir>/scripts/...` に戻す。
- 確認方法: SKILL.md に `<ichy-ask-dir>` の定義があり、L578 のコマンドがその定義で解決できること。doc テストが定義文を固定すること。
- 状態: fixed

### R-002 [high] `振り返り` の cleanup 対象 slug を取る `retro-slugs.sh` のパスが落ちている
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:935
- 問題: origin は `RETRO:` 行を stdin に渡し、`bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended` を実行し、`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パス、と書いていた。現行は `retro-slugs.sh --status created,appended` だけで、ディレクトリ定義も `bash` の絶対パスも無い。FR-007 は cleanup 対象 slug をこのコマンドの stdout だけから取る。同じ短縮で、残件を数える `list-findings.sh` も origin の `skills/ichy-fix/scripts/list-findings.sh` から裸の名前になった（L469）。
- 失敗シナリオ: `振り返り` で `retro` が `RETRO:` 行を返す。PdM は L935 どおり `retro-slugs.sh --status created,appended` を実行する。この名前は PATH に無い。コマンドが見つからず、created / appended の slug が取れない。L935 は exit 1 なら cleanup しない、と書くので、今回 RETRO を作ったタイトルの cleanup が起動しない。ファイル名から slug を切ると、同じ項目の「この slug は手で読まない」に反する。origin では絶対パスで stdout の slug だけを使えた。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:698`。現行 L935。手元で `command -v retro-slugs.sh` は見つからない。`skills/ichy-retrospective/scripts/retro-slugs.sh` は存在する。`test/ichy-mode/test-skill-shape.sh:240` はコマンド名の存在だけを見る。前回の fix 差分はこの行を変えていない。
- 修正案: origin と同じく `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended` を書き、`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パス、と定義する。残件の `list-findings.sh` も origin と同じ `skills/ichy-fix/scripts/list-findings.sh` に戻す。
- 確認方法: `## サブエージェントへのタスク文（テンプレート）` に絶対パスの呼び出しとディレクトリ定義があること。doc テストがその定義を固定すること。
- 状態: fixed

### R-003 [medium] `振り返り` の残タスクが KEEP 行の理由で `ASK not done` に絞れていない
- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: skills/ichy-mode/SKILL.md:518
- 問題: origin は、cleanup のサブエージェントに `cleanup-reviews.sh --porcelain` の KEEP 行を返させ、理由が `ASK not done` の行の slug 列からタイトルを取る、と書いていた。現行は「`ASK not done` は `cleanup-reviews.sh --porcelain` の `KEEP` 行」とだけ書き、サブエージェントに返させることと、理由が `ASK not done` の行に限ることを落としている。KEEP の理由は `ASK not done` 以外にもある。SPEC は報告の中身を変えない。
- 失敗シナリオ: `振り返り` の cleanup のあと、porcelain の KEEP に `ASK not done (status=in-progress)` と `session unresolved` と `no RETRO for this session` が混ざる。PdM は KEEP の slug をすべて `ASK not done` の残タスクに書く。ユーザは ASK を `done` にすれば消えると読む。実際には未解決の REVIEW や RETRO 待ちのセッションも混ざり、案内が origin と違う。サブエージェントに KEEP 行を返させないと、PdM は porcelain を実行せず、`ASK not done` のタイトルを `残` から落とす。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:357`。現行 L517-519。`skills/ichy-cleanup/scripts/cleanup-reviews.sh:495`、`:508`、`:791`、`:795`、`:810`。この作業ツリーで `cleanup-reviews.sh --porcelain` を実行すると、KEEP の理由に `ASK not done (status=in-progress)` と `session unresolved` と `unresolved` が同時に出る。`test/ichy-mode/test-session-cleanup.sh:249` は残タスクに挙げる文だけを見て、理由の絞り込みは見ない。
- 修正案: origin と同じく、cleanup のサブエージェントに KEEP 行を返させ、理由が `ASK not done` の行の slug 列から取る、と書く。ファイル名から slug を切らない、は残す。
- 確認方法: 手順の6に、KEEP 行を返させることと、理由が `ASK not done` の行に限ることが読めること。doc テストがその意味で固定すること。
- 状態: fixed

### R-004 [medium] テストケース不十分: 残った実行契約を doc テストが固定していない
- 観点: tests
- 分類: 新規（fix と無関係）
- 場所: test/ichy-mode/test-skill-shape.sh:242
- 問題: AC-008 の関連テスト 46 本は成功する。ただし R-001〜R-003 の契約は、同じ意味で固定する検査が無い。`test-skill-shape.sh` は `find-ask.sh` と `retro-slugs.sh --status created,appended` の名前だけを見る。`<ichy-ask-dir>` の定義、`<ichy-retrospective-dir>` の定義、KEEP 行の理由絞り込みは見ていない。`test-find-ask.sh` もコマンド名だけである。
- 失敗シナリオ: 実装が `<ichy-ask-dir>` の定義を落としたまま、`retro-slugs.sh` を裸の名前のまま、KEEP の理由絞り込みを落としたまま、関連テストがすべて成功する。今回の欠落がそのまま通った。前回 R-005 を直したあとも、同じ種類の欠落が残る。
- 根拠: `./scripts/verify.sh` に関連 46 本を渡して成功。`test-skill-shape.sh:229-244`。`test/ichy-ask/test-find-ask.sh:57-60`。`test-session-cleanup.sh:249-250`。SKILL.md を `ichy-ask-dir` で検索しても定義は無い。
- 修正案: 追加する自動テスト（unit）: `test-skill-shape.sh` またはセッショントークを見る doc テストが、`<ichy-ask-dir>` は `skills/ichy-ask` の絶対パス、という定義を固定する。同じ層で `<ichy-retrospective-dir>` の定義と `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh` を固定する。`test-session-cleanup.sh` が、理由が `ASK not done` の KEEP 行から slug を取る文を固定する。期待結果は、欠けるとテストが失敗すること。
- 確認方法: 上記の定義文または理由絞り込みの文を SKILL から一時的に外すと、対応するテストが失敗すること。自動化できない残余: ホストが経路表どおりに節を落とさないか、PdM が実際に絶対パスへ置き換えるかは、このリポジトリの自動テストでは観測しない（SPEC の残余と同じ）。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。AC-008 の関連 46 本は `./scripts/verify.sh` で成功。o200k は 44994。`description:` 以外の行は 220 トークン以下。description 行は origin と同じ。見出しは残っている。前回 R-001〜R-004 の契約は doc テストで固定されている。R-001〜R-003 の契約は固定されていない。
- 追加すべき自動テスト: R-004 に書いた unit の doc テスト。
- 自動化できない残余と理由: ホストが SKILL.md をどう読むか、PdM が経路表どおりに例外を落とさないかは、自動テストでは観測しない。
- 手動で確認する場合の手順: なし。受け入れは自動テストとトークン計測。
- 合格条件: R-001〜R-003 を直したあと、追加した doc テストと関連テストが成功すること。

## 良い点

- 前回 R-001〜R-005 の契約は SKILL.md に戻り、対応する doc テストが同じ意味で固定している。
- `## 依頼種別` は origin の取得とスナップショットのあと、選択肢の提示の前にある。
- 残すと書いた `##` 見出しは欠けていない。description は変えていない。
- トークンは 56029 未満かつ 45000 以下。行長上限も満たす。
- ループ出口の正本は手順の5にあり、標準パターンと未完了セッションは参照にしている。
- 変更ファイルは SKILL.md と test に収まっている。

## 未確認・前提

- ホストが実際に SKILL.md をどう読むかは見ていない。
- 実装メモが挙げた 46 本以外の実行時スクリプト試験は、スクリプト差分が無いので回していない。
- 仕様の委譲の複雑な例が origin より短い点は、判断規則「要件が複雑なとき」と「判断が付かないときは複雑としない」が残っているので、指摘にしていない。
- `find-ask.sh` など他の裸のスクリプト名は、`<ichy-ask-dir>` の定義が戻れば同じディレクトリから解決できる、とは限らない。修正時に origin の絶対パスへ戻す対象として R-001 の修正案に含めた。

## 次のアクション

- R-001〜R-003 を SKILL.md に戻し、R-004 の doc テストを足す。
- 直したあと、同じタイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-29 / R-001 / セッショントークに `<ichy-ask-dir>` は `skills/ichy-ask` の絶対パス、プロジェクトルートで実行し `ichy-ask` のディレクトリへ移動しない、を戻した。同じ節の `find-ask.sh` / `new-ask-file.sh` / `append-ask-answer.sh` / `finalize-ask.sh` を `bash <ichy-ask-dir>/scripts/...` に戻した。トークン上限のため、判断に使わない説明を短くした。検証: 定義した絶対パスで `new-ask-file.sh` が ASK を作れること、プレースホルダのままでは exit 1 になることを確認。`test-ready-status-doc.sh` を同じ意味の絶対パス文言に更新。関連 46 本は `./scripts/verify.sh` で成功。o200k は 44996。触ったファイル: `skills/ichy-mode/SKILL.md`、`test/ichy-ask/test-ready-status-doc.sh`
- 2026-12-29 / R-002 / `振り返り` の cleanup 対象 slug を `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended` で取るよう戻し、`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パスと書いた。残件の数え方は `skills/ichy-fix/scripts/list-findings.sh` に戻した。検証: `command -v retro-slugs.sh` は PATH に無く、定義した絶対パスのスクリプトは存在する。`test-retro-porcelain.sh` と `test-skill-shape.sh` は成功。関連 46 本は成功。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-29 / R-003 / 手順の6で、cleanup のサブエージェントに `cleanup-reviews.sh --porcelain` の KEEP 行を返させ、理由が `ASK not done` の行の slug 列から取る、と戻した。ファイル名から slug を切らない、は残した。検証: この作業ツリーの porcelain では KEEP 理由に `ASK not done (status=in-progress)` と `session unresolved` と `unresolved` が同時に出る。関連 46 本は成功。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-29 / R-004 / `test-skill-shape.sh` が `<ichy-ask-dir>` と `<ichy-retrospective-dir>` の定義、`bash <ichy-ask-dir>/scripts/` の呼び出し、`bash <ichy-retrospective-dir>/scripts/retro-slugs.sh`、残件の `skills/ichy-fix/scripts/list-findings.sh` を固定する。`test-session-cleanup.sh` が KEEP 行を返させることと、理由が `ASK not done` の行に限ることを固定する。検証: 定義文または理由絞り込みの文を SKILL から一時的に外すと、対応するテストが失敗することを確認。関連 46 本（`grep -l 'ichy-mode/SKILL.md' test/*/test-*.sh`）を `./scripts/verify.sh` で実行し成功。触ったファイル: `test/ichy-mode/test-skill-shape.sh`、`test/ichy-mode/test-session-cleanup.sh`
