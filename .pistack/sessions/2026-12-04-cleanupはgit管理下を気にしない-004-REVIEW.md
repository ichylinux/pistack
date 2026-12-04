---
title: "cleanupはgit管理下を気にしない"
number: 004
date: 2026-12-04
reviewer: "agent"
target: "未コミット差分: skills/ichy-cleanup/scripts/cleanup-reviews.sh, skills/ichy-cleanup/SKILL.md, skills/ichy-review/SKILL.md, skills/ichy-execute/SKILL.md, skills/ichy-ask/SKILL.md, skills/ichy-fix/SKILL.md, skills/ichy-mode/SKILL.md, skills/ichy-retrospective/scripts/list-retro-targets.sh, docs/adr/cleanup.md, docs/adr/retrospective.md, test/ichy-cleanup/test-cleanup-reviews.sh, test/ichy-mode/test-session-cleanup.sh, test/ichy-retrospective/test-list-retro-targets.sh, test/tooling/test-docs-pistack.sh"
scope: "前回 003-REVIEW の R-001 / R-002 の解消確認と、本セッションの全変更（ASK Q-001 / Q-002、SPEC 002 の FR-001..FR-007 / AC-001..AC-008、修正で追加したテスト）の再確認"
severity: { critical: 0, high: 0, medium: 1, low: 3, info: 0 }
status: fixed
supersedes: ["2026-12-04-cleanupはgit管理下を気にしない-003-REVIEW.md"]
---

# REVIEW: cleanupはgit管理下を気にしない

## 対象と範囲

- 対象:
  - 判断: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-001-ASK.md`（Q-001 / Q-002 確定、status: done）
  - 仕様: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md`（status: implemented）
  - 前回レポート: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-003-REVIEW.md`（R-001 / R-002。依頼により本文と status は書き換えない）
  - 実装差分: `skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-review/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`docs/adr/cleanup.md`、`docs/adr/retrospective.md`
  - テスト差分: `test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/tooling/test-docs-pistack.sh`
- 範囲外（前セッションの未コミット変更。タスクで明示）: `docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-mode/test-fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、`.pistack/retrospecives/` の RETRO。
  - 対象ファイル内でも RETRO ゲート（`session_retro_matches` / `retro_fm_field` / `session_start_date`、`test/ichy-cleanup/test-cleanup-reviews.sh` の RETRO 関連ケース）と `skills/ichy-mode/SKILL.md` の origin 取得の記述は先行セッション分である。本セッションの変更（追跡判定の撤去）との相互作用だけを確認した。
- 参照した根拠:
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh:2-12,44-58,64-77,384-390,419-425,441-452`
  - `skills/ichy-cleanup/SKILL.md:3,9,18,29-46,52-70,76-90`
  - `docs/adr/cleanup.md:24`、`docs/adr/retrospective.md:46`
  - `skills/ichy-retrospective/scripts/list-retro-targets.sh:16-22,54-62`、`skills/ichy-retrospective/SKILL.md:26,76`（範囲外の参照）
  - `skills/ichy-mode/scripts/fetch-origin.sh:181-217`（範囲外の参照。` D` の扱いの根拠）
  - `test/ichy-cleanup/test-cleanup-reviews.sh:697-782,879-884,1029-1048`、`test/ichy-mode/test-session-cleanup.sh:149,185`、`test/ichy-retrospective/test-list-retro-targets.sh:36-47,70-75,165-175,261-320`、`test/tooling/test-docs-pistack.sh:22-52`
  - 検証: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` → `verify: all checks passed`（本レビューでも再実行して確認）

## 要約

前回 R-001 は解消。SKILL の一文・`--apply` 後の ` D` と HEAD 不変の assert・`test-docs-pistack` の文面固定が入り、`verify.sh` も通る。R-002 は ADR-004 が実装に合ったが、同じ内容を持つ `skills/ichy-retrospective/SKILL.md` が未修正で文書同士が食い違い、SPEC の「やらないこと」とも食い違う。判定: 要修正（軽微4件）。

## 前回指摘の解消確認

- R-001 [medium] 追跡ファイル削除後の ` D` と次の origin 取得: **解消**。`skills/ichy-cleanup/SKILL.md:42` に未コミット ` D` が残ること、未追跡の `.pistack` だけが除外されること、先端が進むと止まること、後始末が削除のコミットであることが1文で書かれた。`test/ichy-cleanup/test-cleanup-reviews.sh:729-730` が `--apply` 後に `git status --porcelain` の ` D .pistack/sessions/2025-01-01-tracked-001-REVIEW.md` を、`:728` が HEAD 不変を assert する。`test/tooling/test-docs-pistack.sh:37` が同じ一文を固定する。`fetch-origin.sh:204-214` の条件（`??` の `.pistack` だけ除外、` D` は dirty）と一致する。
- R-002 [low] ADR-004 の影響文: **修正済みだが対応が不整合**。`docs/adr/retrospective.md:46` は「`DELETE` に加え、`no RETRO` の `KEEP` も蒸留対象として読む。git 追跡は削除条件ではない」となり、`list-retro-targets.sh:57-62` と一致する。一方で、同じ「git 追跡のため KEEP」を書く `skills/ichy-retrospective/SKILL.md:26,76` は未修正で、ADR-004 と矛盾する（新 R-001）。また `docs/adr/retrospective.md` は SPEC 002 の「やらないこと」に入っている（新 R-002）。

## 指摘事項

### R-001 [medium] ADR-004 を直したのに ichy-retrospective の SKILL が「git 追跡のため KEEP」のままで、文書同士が食い違う

- 観点: consistency
- 場所: skills/ichy-retrospective/SKILL.md:26、skills/ichy-retrospective/SKILL.md:76、docs/adr/retrospective.md:46
- 問題: 本セッションで追跡を KEEP 理由から外したため、`cleanup` は `tracked by git` を出さない。R-002 の対応は ADR-004 の影響文を「git 追跡は削除条件ではない」に直したが、`ichy-retrospective` の SKILL は入力と対象表の両方で「解決済みだが git 追跡のため KEEP になるセッション」を対象条件として残している。同じ事実について、ADR は「削除条件ではない」、SKILL は「追跡が削除を止める」と読める。実害は TARGET 判定が `no RETRO` の KEEP を読むため対象から外れない点で止まるが、読者は存在しない KEEP 理由を前提に読むことになる。
- 根拠: `skills/ichy-retrospective/SKILL.md:26`「解決済みだが git 追跡のため KEEP になるセッション、および解決済みだが RETRO がまだ無いため KEEP になるセッション。追跡と未保存の RETRO は削除を止めるだけで」、`:76` の対象表も同じ。`skills/ichy-retrospective/scripts/list-retro-targets.sh:16-22,57-62` は `no RETRO` の KEEP だけを読み、`tracked by git` を分岐に持たない（`test/ichy-retrospective/test-list-retro-targets.sh:272` が固定）。`docs/adr/retrospective.md:46` は追跡を削除条件でないと書く。
- 修正案: `skills/ichy-retrospective/SKILL.md:26` を「`ichy-cleanup` が DELETE と判定するセッション、および解決済みだが RETRO がまだ無いため KEEP になるセッション。未保存の RETRO は削除を止めるだけで、蒸留は止めない」に、`:76` の表も同じ条件に直す。振る舞いは変えない（列挙は既に `no RETRO` だけを見ている）。SPEC 002 の「やらないこと」がこのファイルを除外しているので、直すなら SPEC の範囲を1行広げる（新 R-002 と同じ扱い）。
- 確認方法: unit（docs 文面の固定）: `test/tooling/test-docs-pistack.sh` に `lacks skills/ichy-retrospective/SKILL.md 'git 追跡のため KEEP'` と、`no RETRO` の KEEP を対象に読む旨の `has` を足す。`test/ichy-retrospective/test-list-retro-targets.sh` の既存ケースで TARGET が変わらないことを確認する。自動化できない残余はなし。
- 状態: fixed

### R-002 [low] SPEC 002 の「やらないこと」と実装メモが、ADR-004 を直した実装と食い違う

- 観点: consistency
- 場所: .pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md:38、:103、docs/adr/retrospective.md:46
- 問題: SPEC 002 は「やらないこと」に `docs/adr/retrospective.md` を挙げ、実装メモの残課題でも「`docs/adr/retrospective.md` の git 追跡の記述は今回の範囲外」と書いている。しかし R-002 の fix は同ファイルの ADR-004 影響文を書き換えた。SPEC を読むと「触っていない」と読め、レビューや後続セッションが変更を見落とす。ASK Q-002 は `docs/adr/cleanup.md` の ADR-002 についての回答であり、ADR-004 の変更を ASK が認めたわけではない（前回 R-002 の修正案も「現状維持（本セッションでは触らない）」だった）。
- 根拠: `.pistack/sessions/...-002-SPEC.md:38`（やらないこと）、`:103`（残課題: 今回の範囲外）、`docs/adr/retrospective.md:46` の差分（`- 影響:` 行の書き換え）。`.pistack/sessions/...-003-REVIEW.md` の R-002 修正案は「現状維持」。
- 修正案: 変更を残すなら SPEC 002 の「やらないこと」から `docs/adr/retrospective.md` を外し、「変更履歴」に ADR-004 の影響1文を直したことを1行足す（残課題の文も現在の内容に合わせる）。変更を戻すなら ADR-004 を元に戻す。どちらでもよいが、SPEC と実装を一致させる。R-001 の修正と同時に行うと同じ単位で閉じる。
- 確認方法: unit（docs 文面の固定）: SPEC 002 の「やらないこと」に `docs/adr/retrospective.md` が残っていないこと、実装メモの残課題が現状と矛盾しないことを `test/tooling/test-docs-pistack.sh` ではなく、セッションの完了時チェック（`verify.sh` の外）で目視ではなく差分で確認する。自動テストで固定するなら SPEC 本文を assert するテストを新設する必要があり、層は unit（`test/tooling/`）。自動化できない残余: なし。
- 状態: fixed

### R-003 [low] テストケース不十分: SKILL に書いた「` D` で次の origin 取得が止まる」帰結が自動テストで固定されていない

- 観点: tests
- 場所: test/ichy-cleanup/test-cleanup-reviews.sh:728-730、skills/ichy-cleanup/SKILL.md:42、skills/ichy-mode/scripts/fetch-origin.sh:204-214
- 問題: R-001 の fix は「削除が ` D` として残る」ことまでを cleanup 側のテストで固定したが、SKILL が断定する「先端が進んでいるときに次の起動が `uncommitted changes` で止まる」は、`test/ichy-mode/test-fetch-origin.sh` に `.pistack` の追跡削除ケースが無いため、回帰時に検知できない。既存の `pistack-*` ケースは未追跡（`??`）・ステージ済み・未追跡＋他の変更だけで、追跡ファイルの ` D` は無い。SKILL の一文は「止まる」という利用者向けの約束なので、根拠側のテストが要る。
- 根拠: `test/ichy-cleanup/test-cleanup-reviews.sh:729-730` は `status --porcelain` の ` D` だけを見る。`test/ichy-mode/test-fetch-origin.sh` の `pair pistack-ff / pistack-al / pistack-staged / pistack-and-edit`（:754-800）に削除ケースが無い。`fetch-origin.sh:204-214` は `xy == "??"` のときだけ `.pistack` を飛ばす。
- 修正案: integration（`test/ichy-mode/test-fetch-origin.sh`）に、`.pistack/sessions/x.md` を commit した worktree で `rm` して ` D` を作り、origin を1つ進めてから `fetch-origin.sh` を実行するケースを足す。期待結果は exit 1、stderr `fetch-origin: uncommitted changes`、HEAD 不変、削除されたファイルが復活しないこと。`test-fetch-origin.sh` は先行セッションの範囲なので、本セッションで足すならタスクの範囲を1ファイル広げる（新 R-002 と同じ扱い）。自動化できない残余とその理由: なし（この経路は git のローカルリポジトリだけで再現できる）。手動で確認する場合の操作と合格条件: `.pistack` を追跡したリポジトリで `cleanup-reviews.sh --apply` のあと `git status --short` に ` D` が出ること、origin を進めて `bash skills/ichy-mode/scripts/fetch-origin.sh` が `uncommitted changes` で止まること。
- 状態: fixed

### R-004 [low] cleanup SKILL の一文の条件が実装より狭く、後始末の主体も書いていない

- 観点: consistency
- 場所: skills/ichy-cleanup/SKILL.md:42、skills/ichy-mode/SKILL.md:56、skills/ichy-mode/scripts/fetch-origin.sh:182-186、HOSTS.md「コミットとプルリクエスト」
- 問題: SKILL の一文は「先端が進んでいるときに次の起動が `uncommitted changes` で止まる」と書くが、実際に止まるのは「先端が HEAD の祖先でないとき」（分岐も含む）。ichy-mode の SKILL は同じ判定を「先端が HEAD の祖先でないとき」と書いており、同じ条件が2つの文書で違う言葉になっている。さらに「後始末は、その削除をコミットすることである」は主体と時機を書いておらず、`commit-mode.sh` が `none` の環境（本リポジトリの既定）では「依頼があったときだけコミットする」規則と並べたときに、誰がいつコミットするのかが読み取れない。
- 根拠: `skills/ichy-cleanup/SKILL.md:42`。`skills/ichy-mode/SKILL.md:56`「先端が HEAD の祖先でないときに未コミットがあるときは止める」。`fetch-origin.sh:182-186` は `merge-base --is-ancestor` で早期に `already-aligned` を返し、そのあと dirty を見る。`HOSTS.md` の「コミットとプルリクエスト」は `none` で「コミットもプッシュもしない。依頼があったときだけ行う」。
- 修正案: 一文を「追跡ファイルを消すと、その削除は作業ツリーの未コミット変更（` D`）として残る。ichy-mode の origin 取得は未追跡の `.pistack` だけを未コミットに数えないので、先端が HEAD の祖先でないときに次の起動が `uncommitted changes` で止まる。後始末は、ユーザが（または依頼があったときに）その削除をコミットすることである。」に直す。振る舞いは変えない。
- 確認方法: unit（docs 文面の固定）: `test/tooling/test-docs-pistack.sh:37` の `has` 文字列を新しい文に差し替える。自動化できない残余とその理由: なし。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: ほぼ網羅。追跡 REVIEW / SPEC / ASK の削除（AC-001 / AC-003）、`--allow-tracked` の未知オプション化と `--help`（AC-002）、追跡でも残る未解決・spec only・RETRO 無し（AC-004）、スクリプト本文の `--allow-tracked` / `is_tracked` / `git -C` 不在（AC-005）、6 SKILL の一文と `--allow-tracked` 不在（AC-006）、`list-retro-targets.sh` の `no RETRO` 分岐と TARGET 判定（AC-007）、ADR-002（AC-008）が `test-cleanup-reviews.sh` / `test-session-cleanup.sh` / `test-list-retro-targets.sh` / `test-docs-pistack.sh` にある。R-001 の追加分（`:728-730`）と ADR-004 の文面固定（`test-docs-pistack.sh:39-52`）も入り、`verify.sh` が通る。
- 追加すべき自動テスト: R-003 の fetch-origin integration（` D .pistack` で `uncommitted changes`、HEAD 不変）、R-001 の docs unit（`ichy-retrospective/SKILL.md` の `git 追跡のため KEEP` 不在）、R-004 の docs unit（一文の差し替え）。R-002 は SPEC 本文の整合なので自動化対象は任意（やるなら unit で SPEC の「やらないこと」を assert）。
- 自動化できない残余と理由: なし。本セッションの変更は git のローカルリポジトリとファイル文面だけで再現できる。
- 手動で確認する場合の手順: なし（上記はすべて自動化できる）。
- 合格条件: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` が `verify: all checks passed`。加えて、追跡判定の撤去後も `cleanup-reviews.sh --apply` が HEAD を動かさず、`.pistack/retrospecives/` の RETRO を消さないこと（既存テストで確認済み）。

## 良い点

- R-001 の対応が、SKILL の一文と、その一文が依拠する ` D` / HEAD 不変の assert を同じ変更単位で揃えている。`test-docs-pistack.sh` の文面固定で文言の再劣化も検出できる。
- 追跡判定の撤去が `is_tracked` の削除と `command -v git` の消滅まで一貫し、`--allow-tracked` を残す互換分岐を足していない（ASK Q-001 どおり）。`test-cleanup-reviews.sh:698-700` がスクリプト本文に旧語が無いことを静的に固定している。
- `list-retro-targets.sh` の KEEP 分岐を `no RETRO` に差し替え、`pair_clean` / `tracked_clean` / `shipped_clean` で cleanup の出力と列挙の整合を両方向から確認している。
- `test-docs-pistack.sh` の ADR-004 検査が、影響行の抽出（`awk`）と3つの部分一致（旧語なし・新語あり・追跡は削除条件でない）で、文面の再劣化を検出できる形になっている。

## 未確認・前提

- 前回レポート `...-003-REVIEW.md` は依頼どおり書き換えていない。したがって `status: fixed` は前回のままで、`supersedes` の逆向きリンク（旧 → 新）は無い。
- RETRO ゲート（`session_retro_matches`、`retro_fm_field`、`session_start_date`）と `skills/ichy-mode/SKILL.md` の origin 取得の記述、`fetch-origin.sh`、`test-fetch-origin.sh` は先行セッションの未コミット分で、内容はレビューしていない。R-001 / R-003 の根拠として現在の作業ツリーの挙動だけを参照した。
- `skills/ichy-retrospective/SKILL.md` は範囲外だが、本セッションの変更で意味が変わった箇所（`:26,76`）だけを R-001 の根拠として読んだ。RETRO 本文と先行セッションの SPEC / REVIEW は読んでいない。
- `docs/adr/cleanup.md` ADR-001 は「ASK は SPEC / REVIEW と一緒に削除する」のままで、RETRO 一致が前提であることに触れていない（前回レビューの残課題。SPEC 002 の範囲外なので指摘にしていない）。
- 実行環境は bash（Linux）。bash 3.2 実機での実行はしていない（本セッションの差分は削除と文面が中心で、既存テストの方針どおり）。

## 次のアクション

- R-001: `skills/ichy-retrospective/SKILL.md:26,76` の「git 追跡のため KEEP」を `no RETRO` の KEEP に合わせる（SPEC 002 の範囲を1行広げる）。
- R-002: SPEC 002 の「やらないこと」と実装メモを、ADR-004 を直した事実に合わせる（または ADR-004 を戻す）。
- R-003: `test/ichy-mode/test-fetch-origin.sh` に `.pistack` の追跡削除（` D`）ケースを足す。
- R-004: `skills/ichy-cleanup/SKILL.md:42` の条件を「先端が HEAD の祖先でないとき」にし、コミットの主体を書く。`test-docs-pistack.sh:37` の文字列も差し替える。
- 範囲外の変更（`docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-retrospective/SKILL.md` の RETRO ゲート部分、`test/ichy-mode/test-fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、RETRO）は別セッションのレビュー対象。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-04 / R-001 / `skills/ichy-retrospective/SKILL.md` の入力と対象表から「git 追跡のため KEEP」を外し、`DELETE` と、解決済みだが RETRO がまだ無い KEEP だけを蒸留対象と書いた。未保存の RETRO は削除を止め、蒸留は止めない、は残した。既存の「RETRO がまだ無いため KEEP」の追記は残した。振る舞いは変えていない。`test-docs-pistack.sh` に旧語の `lacks` と、RETRO が無い KEEP を対象に読む文の `has` を足した。`test-list-retro-targets.sh` は既存のまま pass。検証: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` → `verify: all checks passed`。触ったファイル: `skills/ichy-retrospective/SKILL.md`, `test/tooling/test-docs-pistack.sh`, `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md`
- 2026-12-04 / R-002 / SPEC 002 の「やらないこと」から `skills/ichy-retrospective/SKILL.md` と `docs/adr/retrospective.md` を外した。変更履歴に ADR-004 の影響文を直した1行を足し、実装メモの変更ファイルと残課題を、ADR-004 と対象条件を実装に合わせた内容にした。ADR 本文は触っていない。確認: SPEC の「やらないこと」に `docs/adr/retrospective.md` が無く、残課題が「範囲外」ではない。検証: 同上 → `verify: all checks passed`。触ったファイル: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md`
- 2026-12-04 / R-003 / `test-fetch-origin.sh` に、追跡した `.pistack/sessions/x.md` を commit して `rm` し ` D` を作ったあと origin を1つ進め、`fetch-origin.sh` が exit 1、stderr `fetch-origin: uncommitted changes`、HEAD 不変、削除ファイルが復活しない、を足した。`fetch-origin.sh` は変えていない。検証: `bash test/ichy-mode/test-fetch-origin.sh` → `test-fetch-origin: OK`。同上 verify.sh → `verify: all checks passed`。触ったファイル: `test/ichy-mode/test-fetch-origin.sh`
- 2026-12-04 / R-004 / `skills/ichy-cleanup/SKILL.md` の一文を、先端が HEAD の祖先でないときに `uncommitted changes` で止まり、後始末はユーザが（または依頼があったときに）削除をコミットする、に直した。`test-docs-pistack.sh` の `has` を同じ文に差し替えた。振る舞いは変えていない。検証: `bash test/tooling/test-docs-pistack.sh` → `test-docs-pistack: OK`。同上 verify.sh → `verify: all checks passed`。触ったファイル: `skills/ichy-cleanup/SKILL.md`, `test/tooling/test-docs-pistack.sh`
