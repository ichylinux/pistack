---
title: "cleanupはgit管理下を気にしない"
number: 003
date: 2026-12-04
reviewer: "agent"
target: "未コミット差分: skills/ichy-cleanup/scripts/cleanup-reviews.sh, skills/ichy-cleanup/SKILL.md, skills/ichy-review/SKILL.md, skills/ichy-execute/SKILL.md, skills/ichy-ask/SKILL.md, skills/ichy-fix/SKILL.md, skills/ichy-mode/SKILL.md, skills/ichy-retrospective/scripts/list-retro-targets.sh, docs/adr/cleanup.md, test/ichy-cleanup/test-cleanup-reviews.sh, test/ichy-mode/test-session-cleanup.sh, test/ichy-retrospective/test-list-retro-targets.sh, test/tooling/test-docs-pistack.sh"
scope: "ASK Q-001 / Q-002 と SPEC 002 の FR-001..FR-007、AC-001..AC-008 の全件"
severity: { critical: 0, high: 0, medium: 1, low: 1, info: 0 }
status: fixed
supersedes: []
---

# REVIEW: cleanupはgit管理下を気にしない

## 対象と範囲

- 対象:
  - 仕様: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-002-SPEC.md`（status: implemented）
  - 判断: `.pistack/sessions/2026-12-04-cleanupはgit管理下を気にしない-001-ASK.md`（Q-001 / Q-002 確定、status: done）
  - 実装差分: `skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-review/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-ask/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`docs/adr/cleanup.md`
  - テスト差分: `test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/tooling/test-docs-pistack.sh`
- 範囲外:
  - 前セッションの未コミット変更（タスクで明示）: `docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-mode/test-fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、`.pistack/retrospecives/` の RETRO。
  - 対象ファイル内でも、RETRO ゲート（`session_retro_matches` ほか）と `skills/ichy-mode/SKILL.md` の origin 取得の記述は先行セッション「cleanup-は-retro-の無いセッションを消さない」「fetch-originゲートの緩和」の未コミット分である。本セッションの変更（追跡判定の撤去）との相互作用だけを確認した。
- 参照した根拠:
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh:33,44-49,64-78,229-300,383-424`
  - `skills/ichy-cleanup/SKILL.md:1-10,16-18,23,36-44,55-84`
  - `docs/adr/cleanup.md:18-27`
  - `skills/ichy-retrospective/scripts/list-retro-targets.sh:14-22,49-62`
  - `skills/ichy-mode/scripts/fetch-origin.sh:186-217`（範囲外だが相互作用の根拠）
  - `test/ichy-cleanup/test-cleanup-reviews.sh:697-782,879-883,1029-1048`
  - `test/ichy-retrospective/test-list-retro-targets.sh:264-320`
  - `test/tooling/test-docs-pistack.sh:22-33`
  - 検証: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` → `verify: all checks passed`（`test-cleanup-reviews` / `test-session-cleanup` / `test-list-retro-targets` / `test-docs-pistack` はいずれも OK）

## 要約

追跡判定の撤去、`--allow-tracked` の削除、ADR-002 の当該語の修正、6 SKILL の一文、`list-retro-targets.sh` の分岐差し替え、対応テストの更新は ASK / SPEC と一致し、verify も通る。判定: 要修正（軽微2件）。

## 指摘事項

### R-001 [medium] 追跡ファイル削除後の未コミット削除が次の origin 取得を止めることを cleanup の SKILL が書いていない

- 観点: consistency
- 場所: skills/ichy-cleanup/SKILL.md:41（および 79）、skills/ichy-mode/scripts/fetch-origin.sh:204-214、skills/ichy-mode/SKILL.md:54
- 問題: 追跡判定を外した結果、cleanup は git 管理下のセッションも `rm` で消す。追跡ファイルを消すと作業ツリーには ` D .pistack/sessions/...` が残る。ichy-mode の origin 取得は未コミットを止めるが、`.pistack` を未コミットに数えないのは未追跡（`??`）のときだけである（`fetch-origin.sh:208-213`）。したがって、セッション完了で自動的に `cleanup --apply` した直後の次の起動は、先端が HEAD の祖先でない（origin が進んでいる）ときに `uncommitted changes` で止まる。cleanup の SKILL は「git 管理下かどうかは問わない」とだけ書き、この帰結と後始末（削除をコミットする）を書いていない。ASK の動機（自宅とオフィスで WIP コミットするリポジトリ）では `.pistack` が追跡されている前提なので、まさにこの経路を通る。
- 根拠: `skills/ichy-mode/scripts/fetch-origin.sh:204-214` は `xy == "??"` のときだけ `.pistack` を飛ばし、` D` は `dirty=1` にする。`skills/ichy-cleanup/SKILL.md:41` は git 管理下を問わないとだけ書く。`skills/ichy-mode/SKILL.md:54` も同じ除外条件を書く。`test/ichy-cleanup/test-cleanup-reviews.sh:717-728` は `rm` 後に `git rev-parse HEAD` が変わらないことだけを見て、未コミットの削除が残ることは見ていない。
- 修正案: `skills/ichy-cleanup/SKILL.md` の手順 4（ユーザーに確認）に1文足す。例: 「追跡ファイルを消すと、その削除は作業ツリーの未コミット変更として残る。ichy-mode の origin 取得は未追跡の `.pistack` だけを未コミットに数えないので、先端が進んでいるときはコミットするまで止まる。」振る舞いは変えない（fetch-origin 側で `.pistack` の削除も除外するのは本セッションの範囲外）。
- 確認方法: integration（`test/ichy-cleanup/test-cleanup-reviews.sh` の git ブロック）: 追跡した `2025-01-01-tracked-001-REVIEW.md` を RETRO 一致で `--apply` 削除したあと、`git -C "$d" status --porcelain` に ` D .pistack/sessions/2025-01-01-tracked-001-REVIEW.md` が出ること、`git -C "$d" rev-parse HEAD` が変わらないことを assert する。SKILL の一文は `test-docs-pistack.sh` か `test-session-cleanup.sh` の `has_text` で固定する。手動で確かめる場合は、`.pistack` を追跡したリポジトリで cleanup `--apply` のあと `git status` に削除が残ること、先端が進んだ状態で `bash skills/ichy-mode/scripts/fetch-origin.sh` が `uncommitted changes` で止まること。
- 状態: fixed

### R-002 [low] docs/adr/retrospective.md ADR-004 の「git 追跡の KEEP」が実装と食い違う

- 観点: consistency
- 場所: docs/adr/retrospective.md:46、skills/ichy-retrospective/scripts/list-retro-targets.sh:57-62、skills/ichy-cleanup/scripts/cleanup-reviews.sh:422-423
- 問題: ADR-004 の影響は「`KEEP`（git 追跡）は削除を止めるだけで、蒸留は止めない」のままである。実装は git 追跡を KEEP 理由に持たず、蒸留対象として読む KEEP は `no RETRO for this session; run ichy-retrospective first` に変わった。正典を読むと、追跡中の解決済みセッションは TARGET になると読めてしまう（実際は RETRO の有無だけで決まる）。SPEC 3 の「やらないこと」が `docs/adr/retrospective.md` を範囲外としているため、本セッションの成果物としては未修正である。
- 根拠: `docs/adr/retrospective.md:46`。`skills/ichy-retrospective/scripts/list-retro-targets.sh:54-62` は `no RETRO` の KEEP だけを読む。`skills/ichy-cleanup/scripts/cleanup-reviews.sh:383-386,422` から `tracked by git` の理由は消えた（`test/ichy-cleanup/test-cleanup-reviews.sh:698-700` が固定）。
- 修正案: 現状維持（本セッションでは触らない）。別セッションで ADR-004 の影響1文だけを「`DELETE` に加え、`no RETRO` の `KEEP` も蒸留対象として読む。git 追跡は削除条件ではない」に直す。
- 確認方法: unit（docs 文面の固定）: `test-docs-pistack.sh` などで `docs/adr/retrospective.md` に `KEEP`（git 追跡）が残っていないこと、`no RETRO` を蒸留対象として読む旨があることを assert する。現状は範囲外なので、次の ichy-adr のセッションで同じ assert を足す。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 網羅。追跡 REVIEW / SPEC / ASK の削除（AC-001 / AC-003）、`--allow-tracked` の未知オプション化と `--help`（AC-002）、追跡でも残る未解決・spec only・RETRO 無し（AC-004）、スクリプト本文の `--allow-tracked` / `is_tracked` / `git -C` 不在（AC-005）、6 SKILL の一文と `--allow-tracked` 不在（AC-006）、`list-retro-targets.sh` の `no RETRO` 分岐と TARGET 判定（AC-007）、ADR-002（AC-008）が `test-cleanup-reviews.sh` / `test-session-cleanup.sh` / `test-list-retro-targets.sh` / `test-docs-pistack.sh` にあり、`verify.sh` で通る。
- 追加すべき自動テスト: R-001 の integration（削除後の `git status`）、R-002 の docs unit。追跡ファイル削除が未コミットの削除を残すこと自体は現状未検証。
- 自動化できない残余と理由: なし。R-001 の「次の起動が止まる」も fetch-origin のテストで再現できる。
- 手動で確認する場合の手順: なし（上記は自動化できる）。
- 合格条件: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` が `verify: all checks passed`。

## 良い点

- ASK Q-001（オプションごと削除）と Q-002（ADR-002 の当該語だけ）に実装が一致し、`--allow-tracked` を残す互換分岐を足していない。
- 削除判定から git 呼び出しを完全に外し（`is_tracked` の撤去、`command -v git` も残らない）、NFR-002 を静的にテストで固定している。
- `list-retro-targets.sh` の KEEP 分岐を「追跡」から「no RETRO」へ差し替え、RETRO ゲート導入で蒸留対象が消えるデッドロックを避けている。`pair_clean` / `tracked_clean` / `shipped_clean` で cleanup の出力と列挙の整合を両方向から確認している。
- 6 SKILL の一文と ADR-002 を同じテスト（`canonical`、awk で ADR-002 抜粋）で固定し、`lacks` で旧語の再来も検出する。
- `--keep-latest` で `session_date` が動く場合の扱いが SKILL とテスト（`keep-latest-retro-date`）で一致している。

## 未確認・前提

- RETRO ゲートの実装（`session_retro_matches`、`retro_fm_field`）は先行セッションの未コミット分であり、本レビューの指摘対象ではない。本セッションの変更（追跡撤去、`list-retro-targets.sh` の分岐差し替え）との整合だけを確認した。
- `skills/ichy-mode/SKILL.md` の origin 取得の記述と `fetch-origin.sh` は先行セッションの未コミット分で、内容はレビューしていない。R-001 の根拠として現在の作業ツリーの挙動だけを参照した。
- `docs/adr/cleanup.md` ADR-001 は「ASK は SPEC / REVIEW と一緒に削除する」のままで、RETRO 一致が前提であることに触れていない。SPEC 3 の「ADR-002 の当該語以外は変えない」に従い、指摘にはしていない（残課題）。
- `.pistack/retrospecives/` の RETRO 本文（先行セッション分）は読んでいない。先行セッションの SPEC / REVIEW も読んでいない。
- 実行環境は bash（Linux）。bash 3.2 実機での実行はしていない（NFR-001 は本セッションの差分が削除のみであることと既存テストの方針で判断）。

## 次のアクション

- R-001: `skills/ichy-cleanup/SKILL.md` の手順 4 に1文足し、`test-cleanup-reviews.sh` の git ブロックで削除後の `git status` を assert する。
- R-002: 本セッションでは現状維持。次の ichy-adr のセッションで ADR-004 の影響1文を直す。
- 範囲外の変更（`docs/adr/README.md`、`docs/adr/origin-sync.md`、`skills/ichy-mode/scripts/fetch-origin.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-mode/test-fetch-origin.sh`、`test/tooling/test-legacy-migrate.sh`、RETRO）は別セッションのレビュー対象。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-04 / R-001 / `skills/ichy-cleanup/SKILL.md` 手順 4 に、追跡ファイル削除が未コミットの ` D` として残り、先端が進んでいると origin 取得が `uncommitted changes` で止まること、後始末は削除のコミットであることを1文足した。振る舞いは変えていない。`test-cleanup-reviews.sh` の git ブロックで、追跡 REVIEW を `--apply` したあと `git status --porcelain` に ` D .pistack/sessions/2025-01-01-tracked-001-REVIEW.md` が残り HEAD が変わらないことを assert した。SKILL の一文は `test-docs-pistack.sh` の `has` で固定した。検証: `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh` → `verify: all checks passed`。触ったファイル: `skills/ichy-cleanup/SKILL.md`, `test/ichy-cleanup/test-cleanup-reviews.sh`, `test/tooling/test-docs-pistack.sh`
- 2026-12-04 / R-002 / `docs/adr/retrospective.md` ADR-004 の影響文だけを、`DELETE` に加え `no RETRO` の `KEEP` も蒸留対象として読む、git 追跡は削除条件ではない、に合わせた。他の ADR は触っていない。判断は Q-002（当該語を直す）に沿い、修正案の「現状維持」は採らなかった。文面は `test-docs-pistack.sh` で ADR-004 の影響行を抜いて固定し、`KEEP`（git 追跡）がファイルに残らないことも見た。検証: 同上 → `verify: all checks passed`。触ったファイル: `docs/adr/retrospective.md`, `test/tooling/test-docs-pistack.sh`
