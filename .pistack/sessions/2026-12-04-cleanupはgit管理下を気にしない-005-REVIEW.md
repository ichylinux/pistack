---
title: "cleanupはgit管理下を気にしない"
number: 005
date: 2026-12-04
reviewer: "agent"
target: "未コミット差分: skills/ichy-cleanup/scripts/cleanup-reviews.sh, skills/ichy-cleanup/SKILL.md, skills/ichy-review/SKILL.md, skills/ichy-execute/SKILL.md, skills/ichy-ask/SKILL.md, skills/ichy-fix/SKILL.md, skills/ichy-mode/SKILL.md, skills/ichy-retrospective/SKILL.md, skills/ichy-retrospective/scripts/list-retro-targets.sh, docs/adr/cleanup.md, docs/adr/retrospective.md, test/ichy-cleanup/test-cleanup-reviews.sh, test/ichy-mode/test-session-cleanup.sh, test/ichy-mode/test-fetch-origin.sh, test/ichy-retrospective/test-list-retro-targets.sh, test/tooling/test-docs-pistack.sh"
scope: "前回 004-REVIEW の R-001〜R-004 の解消確認と、本セッションの変更（git 追跡判定の撤去、`--allow-tracked` の削除、ADR-004 / ichy-retrospective の対象条件）の再確認"
severity: { critical: 0, high: 0, medium: 2, low: 0, info: 0 }
status: fixed
supersedes: ["2026-12-04-cleanupはgit管理下を気にしない-004-REVIEW.md"]
---

# REVIEW: cleanupはgit管理下を気にしない

## 対象と範囲

- 対象:
  - 判断: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-001-ASK.md`（Q-001 / Q-002 確定、status: done）
  - 仕様: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md`（status: implemented）
  - 前回レポート: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-004-REVIEW.md`（R-001〜R-004 は `fixed`。依頼により本文も `status` も書き換えない）
  - 実装差分:
    - `skills/ichy-cleanup/scripts/cleanup-reviews.sh`（`is_tracked` と `--allow-tracked` の撤去、RETRO ゲートは先行セッション分）
    - `skills/ichy-cleanup/SKILL.md`（保存先の一文、` D` の帰結と後始末）
    - `skills/ichy-review/SKILL.md` / `skills/ichy-execute/SKILL.md` / `skills/ichy-ask/SKILL.md` / `skills/ichy-fix/SKILL.md` / `skills/ichy-mode/SKILL.md`（保存先の一文と `--allow-tracked` の除去）
    - `skills/ichy-retrospective/SKILL.md`（R-001 の対象条件）、`skills/ichy-retrospective/scripts/list-retro-targets.sh`（KEEP 分岐）
    - `docs/adr/cleanup.md`（ADR-002）、`docs/adr/retrospective.md`（ADR-004 の影響行）
  - テスト差分: `test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/ichy-mode/test-fetch-origin.sh`（R-003 の追加分）、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/tooling/test-docs-pistack.sh`
- 範囲外（タスクで明示された前セッションの未コミット変更）: `docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、`.pistack/retrospecives/` の RETRO。
  - 対象ファイル内でも、RETRO ゲート（`session_retro_matches` / `retro_fm_field` / `session_start_date` と `test-cleanup-reviews.sh` の RETRO ケース）と `test-fetch-origin.sh` の `already-aligned` 系ケースは先行セッション分である。本セッションの変更（追跡判定の撤去、R-001〜R-004 の fix）との相互作用だけを見た。
- 参照した根拠:
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh:2-12,45-60,64-78,161-171,232-297,384-394,419-428`
  - `skills/ichy-cleanup/SKILL.md:3,9,18,38-46,55-62,76-90`
  - `skills/ichy-retrospective/SKILL.md:26,76`、`skills/ichy-retrospective/scripts/list-retro-targets.sh:16-25,54-62`
  - `skills/ichy-mode/SKILL.md:111,243,271`、`skills/ichy-review/SKILL.md:25`、`skills/ichy-execute/SKILL.md:36`、`skills/ichy-ask/SKILL.md:34`、`skills/ichy-fix/SKILL.md:22`
  - `docs/adr/cleanup.md:24`、`docs/adr/retrospective.md:40-46`
  - `test/ichy-cleanup/test-cleanup-reviews.sh:697-782,881-885,1032-1053`、`test/ichy-mode/test-fetch-origin.sh:802-818`、`test/ichy-mode/test-session-cleanup.sh:149,185`、`test/ichy-retrospective/test-list-retro-targets.sh:268-320`、`test/tooling/test-docs-pistack.sh:22-57`
  - 検証: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` → `verify: all checks passed`（3回連続で再実行して確認）

## 要約

R-001 / R-003 / R-004 は解消。R-002 は名指しの2ファイルを「やらないこと」から外したが、`ADR-002 の当該語以外` という残り文が ADR-004 の変更と矛盾し、やること・設計方針にも対象ファイルが無い。ADR-004 は影響行だけを直したため、決定行（`DELETE` 行だけを読む）と影響行（`no RETRO` の `KEEP` も読む）が食い違う。判定: 要修正（medium 2件）。

## 前回指摘の解消確認

- R-001 [medium] ichy-retrospective の「git 追跡のため KEEP」: **解消**。`skills/ichy-retrospective/SKILL.md:26` が「解決済みだが RETRO がまだ無いため KEEP になるセッション。未保存の RETRO は削除を止めるだけで、蒸留は止めない」になり、`:76` の表も同じ条件に揃った。`test/tooling/test-docs-pistack.sh:57-58` が旧語の `lacks` と新文の `has` を固定する。`skills/ichy-retrospective/scripts/list-retro-targets.sh:54-62` の分岐（`no RETRO` の KEEP だけを読む）とも一致する。
- R-002 [low] SPEC 002 の「やらないこと」と実装メモ: **未解消（部分的）**。`docs/adr/retrospective.md` と `skills/ichy-retrospective/SKILL.md` の名前は「やらないこと」から外れたが、`:38` の「ADR-002 の当該語以外」が残り、`:31` の「やること」と `:83` の「変更するファイル」に対象ファイルが無い。詳細は新 R-002。
- R-003 [low] ` D` で次の origin 取得が止まる帰結のテスト: **解消**。`test/ichy-mode/test-fetch-origin.sh:802-818` が、追跡した `.pistack/sessions/x.md` を commit → `rm` で ` D` → origin を1つ進める、を作り、exit 1、stderr `fetch-origin: uncommitted changes`、HEAD 不変、削除ファイルが復活しない、を assert する。`fetch-origin.sh` は変更されていない。
- R-004 [low] cleanup SKILL の一文の条件と後始末の主体: **解消**。`skills/ichy-cleanup/SKILL.md:42` が「先端が HEAD の祖先でないとき」と「後始末は、ユーザが（または依頼があったときに）その削除をコミットすること」を書く。`test/tooling/test-docs-pistack.sh:37` が同じ一文を `has` で固定する。`fetch-origin.sh` の早期 return（祖先なら `already-aligned`）とも一致する。

## 指摘事項

### R-001 [medium] ADR-004 の決定行が「DELETE 行だけを読む」のままで、影響行と実装（`no RETRO` の KEEP も読む）に追いついていない

- 観点: consistency
- 場所: docs/adr/retrospective.md:45、docs/adr/retrospective.md:46、skills/ichy-retrospective/scripts/list-retro-targets.sh:54-62
- 問題: R-002 の fix は ADR-004 の影響行だけを「`DELETE` に加え、`no RETRO` の `KEEP` も蒸留対象として読む」に直した。しかし同じ ADR の決定行は「単独起動の既定対象は cleanup のドライランが `DELETE` と判定したセッション。…列挙はドライラン出力の `DELETE` 行を読むだけにする。」のままである。実装は `no RETRO for this session; run ichy-retrospective first` の KEEP 行も読み、テストもその分岐を固定している。ADR は正典なので、決定行だけを読んだ人は「RETRO が無い解決済みセッションは蒸留対象外」と理解し、影響行と矛盾する。`test/tooling/test-docs-pistack.sh:39-54` は影響行だけを検査するため、この食い違いを検出できない。
- 根拠: `docs/adr/retrospective.md:45`「列挙はドライラン出力の `DELETE` 行を読むだけにする」、`:46`「`DELETE` に加え、`no RETRO` の `KEEP` も蒸留対象として読む」。`skills/ichy-retrospective/scripts/list-retro-targets.sh:57` が `*'<- no RETRO for this session; run ichy-retrospective first')` で slug を拾う。`test/ichy-retrospective/test-list-retro-targets.sh:272-273` が両分岐（旧語なし・`no RETRO` あり）を固定する。`skills/ichy-retrospective/SKILL.md:26,76` も `no RETRO` の KEEP を対象と書く。
- 修正案: `docs/adr/retrospective.md:45` の決定を「単独起動の既定対象は、cleanup のドライランが `DELETE` と判定したセッション、および解決済みだが `no RETRO` で `KEEP` になるセッション。…列挙はドライラン出力の `DELETE` 行と `no RETRO` の `KEEP` 行を読む。」に直す。振る舞いは変えない（実装は既にその形）。
- 確認方法: unit（docs 文面の固定）: `test/tooling/test-docs-pistack.sh` の ADR-004 検査に、`決定:` 行を同じ `awk` で抽出して `no RETRO` の `KEEP` を読む旨を `has` し、`DELETE` 行だけ、を `lacks` する assert を足す。`test/ichy-retrospective/test-list-retro-targets.sh` の既存ケースで TARGET が変わらないことを確認する。自動化できない残余とその理由: なし。
- 状態: fixed

### R-002 [medium] SPEC 002 が ADR-004 と ichy-retrospective の変更を範囲に取り込んでおらず、「ADR-002 の当該語以外」が変更履歴と矛盾する

- 観点: consistency
- 場所: .pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md:31、:38、:83、:101、:103、:111
- 問題: R-002 の fix は「やらないこと」から2ファイルの名前を外し、変更履歴に ADR-004 の影響文を直した1行を足した。しかし残した `ADR-002 の当該語以外` が「ADR-004 は触らない」と読め、変更履歴・実装メモ（変更ファイルと残課題）が「ADR-004 を直した」と書く内容と正面から食い違う。さらに「やること」と「設計方針」の変更ファイル一覧には `docs/adr/retrospective.md` と `skills/ichy-retrospective/SKILL.md` が入っておらず、FR / AC にもこの2ファイルを判定する項目が無い（AC-006 / AC-007 は SKILL の一文と `list-retro-targets.sh` だけ）。SPEC を読んだ後続セッションは、この2ファイルの変更を範囲外と誤認する。
- 根拠: `...-002-SPEC.md:38`「RETRO 本文。ADR-002 の当該語以外。」、`:31`（やること: `docs/adr/cleanup.md` ADR-002 の当該語まで）、`:83`（設計方針の変更ファイル一覧に retrospective の2ファイルが無い）、`:101`（実装メモの変更ファイルには2ファイルがある）、`:103`（残課題: ADR-004 の影響文を直した）、`:111`（変更履歴: ADR-004 と SKILL の対象条件を直した）。
- 修正案: 「やらないこと」を「RETRO 本文。ADR-002 の当該語と ADR-004 の影響文以外。」に直し（または当該行から `ADR-002 の当該語以外` を削る）、「やること」に「`skills/ichy-retrospective/SKILL.md` の対象条件と `docs/adr/retrospective.md` ADR-004 の影響文を、追跡を削除条件にしない形に合わせる」を1行足し、`検証` の FR / AC に docs 文面の固定（`test/tooling/test-docs-pistack.sh`）を1項目足す。設計方針の変更ファイル一覧にも2ファイルを加える。振る舞いは変えない。
- 確認方法: unit（docs 文面の固定）: `test/tooling/test-docs-pistack.sh` に、SPEC 002 の「やらないこと」節を抽出して `ADR-002 の当該語以外` が単独で残っていないこと（または ADR-004 の影響文が除外に含まれること）を assert する検査を足す。層は unit（`test/tooling/`）。自動化できない残余とその理由: なし。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 本セッションの変更は網羅に近い。追跡 REVIEW / SPEC / ASK のフラグなし削除と `--allow-tracked` の未知オプション化（`test-cleanup-reviews.sh:703-782,1032-1053`）、HEAD 不変と ` D` の残存（`:728-731`）、未解決 / spec only / RETRO 無しが追跡でも残ること（`:707-782`）、スクリプト本文に `--allow-tracked` / `is_tracked` / `git -C` が無いこと（`:698-700`）、ADR-002 の語（`:701-702`）、`--help` にフラグが無いこと（`:884`）、6 SKILL の同一文と `--allow-tracked` 不在（`test-docs-pistack.sh:22-34`）、`ichy-mode` の手順・タスク文（`test-session-cleanup.sh:149,185`）、`list-retro-targets.sh` の分岐と TARGET 判定（`test-list-retro-targets.sh:268-320`）、` D` で origin 取得が止まること（`test-fetch-origin.sh:802-818`）。
- 追加すべき自動テスト: R-001 の ADR-004 決定行の固定と R-002 の SPEC 範囲の固定（どちらも unit、`test/tooling/test-docs-pistack.sh`）。変更された振る舞い自体（削除・KEEP・停止）は既存の integration で足りており、追加の層は要らない。
- 自動化できない残余と理由: なし。本セッションの変更は git のローカルリポジトリとファイル文面だけで再現できる。
- 手動で確認する場合の手順: なし。
- 合格条件: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` が `verify: all checks passed`。加えて、追跡したセッションの `--apply` 後に `git rev-parse HEAD` が変わらず、`git status --porcelain` に ` D` が残ること。

## 良い点

- 追跡判定の撤去が `is_tracked` の定義削除と `command -v git` の消滅まで一貫し、`--allow-tracked` を無視する互換分岐を残していない（ASK Q-001 どおり）。`test-cleanup-reviews.sh:698-700` が旧語の不在を静的に固定する。
- R-001 の fix が、SKILL の文面・ADR-004 の影響行・`test-docs-pistack.sh` の `lacks` / `has` を同じ単位で揃え、`list-retro-targets.sh` の分岐とも一致させている。旧語の再混入は docs テストで検出できる。
- R-003 の追加テストが、` D` の作成・origin の前進・HEAD 不変・ファイル非復活まで assert し、SKILL の利用者向けの約束を根拠側で固定している。
- `test-cleanup-reviews.sh` の `seed_retro` / `note_session_retro` により、既存ケースの削除期待が RETRO ゲート導入後も意味を保ち、`drop_retros` で「RETRO 無し」を明示的に作れている。

## 未確認・前提

- 前回レポート `...-004-REVIEW.md` は依頼どおり書き換えていない。したがって旧レポートの `status` は `fixed` のままで、SKILL が求める「旧 → `superseded`」への更新はしていない（`supersedes` は新レポート側にだけ書いた）。cleanup の「REVIEW がすべて解決済み」判定には影響しない。
- 最初の `verify.sh` 実行は `test-session-cleanup` と `test-verify-session-free` が FAIL したが、直後の単体実行と `verify.sh` 3回連続では green。fix セッションの書き込みと重なった可能性があり、再現しなかった。再現性のある失敗としては扱っていない。
- 範囲外の変更（`docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、RETRO）と、対象ファイル内の先行セッション分（RETRO ゲート、`already-aligned` の意味変更）は内容をレビューしていない。R-001 / R-003 の根拠として現在の挙動だけを参照した。
- RETRO の `session_date`（SPEC のある最古日付）と cleanup の `session_date`（SPEC / REVIEW の最古日付）が一致しない構成（SPEC より前の日付に REVIEW だけがあるセッション）では、RETRO があっても `no RETRO` で残り続ける可能性がある。RETRO ゲートは先行セッションの範囲なので、本レポートの指摘にはしていない。
- `docs/adr/cleanup.md` ADR-002 の「cleanup のスクリプトは変えない」は、この ADR の決定がスクリプトを変えないという意味で残っている。同じ PR でスクリプトを変えたこととの関係は README / ADR の他の記述と突き合わせていない。
- 実行環境は bash（Linux）。bash 3.2 実機での実行はしていない。

## 次のアクション

- R-001: `docs/adr/retrospective.md:45` の決定行を、`DELETE` 行に加えて `no RETRO` の `KEEP` 行も読む形に直し、`test-docs-pistack.sh` で決定行も固定する。
- R-002: SPEC 002 の「やらないこと」の `ADR-002 の当該語以外` を実態に合わせ、「やること」・設計方針の変更ファイル・FR / AC に retrospective の2ファイルを足す。
- 範囲外の変更（`docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、RETRO）は別セッションのレビュー対象。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-05 / R-001 / ADR-004 の決定行を、`DELETE` 行と `no RETRO` の `KEEP` 行の両方を列挙対象と書く形に直した。`test/tooling/test-docs-pistack.sh` で決定行を固定し、`DELETE 行を読むだけ` を lacks した。 / `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-docs-pistack.sh` → OK。`env -u ICHY_MODE_SUBAGENT bash test/ichy-retrospective/test-list-retro-targets.sh` → OK。`env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` → verify: all checks passed。 / `docs/adr/retrospective.md`、`test/tooling/test-docs-pistack.sh`
- 2026-12-05 / R-002 / SPEC 002 のやること・やらないこと・設計方針・FR-008 / AC-009・変更履歴を ADR-004 と ichy-retrospective の範囲に合わせた。`test-docs-pistack.sh` で「やらないこと」の ADR-004 除外を固定した。 / 同じ verify.sh → pass。 / `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md`、`test/tooling/test-docs-pistack.sh`
