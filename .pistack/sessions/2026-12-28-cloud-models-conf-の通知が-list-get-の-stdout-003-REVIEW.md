---
title: "cloud-models-conf の通知が list / get の stdout に混ざるのを直す"
number: 003
date: 2026-12-28
reviewer: "agent"
target: ".pistack/sessions/2026-12-28-cloud-models-conf-の通知が-list-get-の-stdout-002-SPEC.md と scripts/cloud-models-conf.sh, test/ichy-setup/test-cloud-models-conf.sh, test/ichy-setup/test-convert.sh（origin/main からの実装差分）"
scope: "全件。SPEC implemented と実装メモの変更、ASK、origin/main からの差分。session-scope の未コミットは claims のみでレビュー対象外"
severity: { critical: 0, high: 0, medium: 0 }
status: ok
written: yes
supersedes: []
---

# REVIEW: cloud-models-conf の通知が list / get の stdout に混ざるのを直す

## 対象と範囲

- 対象:
  - SPEC `.pistack/sessions/2026-12-28-cloud-models-conf-の通知が-list-get-の-stdout-002-SPEC.md`（status: implemented）
  - ASK `.pistack/sessions/2026-12-28-cloud-models-conf-の通知が-list-get-の-stdout-001-ASK.md`（判断）
  - 実装メモの変更: `scripts/cloud-models-conf.sh`、`test/ichy-setup/test-cloud-models-conf.sh`、`test/ichy-setup/test-convert.sh`
  - `skills/ichy-setup/scripts/ichy-models.sh` は未変更であることを差分で確認した
  - 作業ブランチ `cursor/cloud-models-conf-stdout-3ba4` の `origin/main` からの差分（ASK / SPEC を含む）
- 範囲外:
  - `bash skills/ichy-cleanup/scripts/session-scope.sh --slug cloud-models-conf-の通知が-list-get-の-stdout` の未コミットは `in	.pistack/claims/cloud-models-conf-の通知が-list-get-の-stdout.claim` のみ。依頼どおり `.pistack/claims/` はレビュー対象にしない
  - セッションが引用しない変更は、`origin/main...HEAD` には無い
- 参照した根拠:
  - ASK Q-001〜Q-004 と変換後の再評価（stdout 混入が残っていたので当初の修正を進める）
  - SPEC FR-001〜FR-005、NFR-001〜NFR-003、AC-001〜AC-006
  - `scripts/cloud-models-conf.sh:50-73`
  - `skills/ichy-setup/scripts/ichy-models.sh:157-174`、`1733-1753`、`950-979`
  - 呼び出し側 `skills/ichy-mode/scripts/arena.sh:70-77`、`skills/ichy-mode/scripts/dispatch.sh:259-267`、`skills/ichy-mode/scripts/quota-fallback.sh:813-823`、`bin/ichy-durable:1081`
  - `shared/hosts.md` の「`ichy-models.sh list` が選択中ホストの一覧を1行で出す」

## 要約

pull 成功通知を stderr へ移した実装は SPEC と ASK に沿い、`list` / `get` の stdout は一覧だけになる。関連テストとこの VM の実行で AC を確認した。判定: OK

## 指摘事項

指摘事項: なし

## テスト / UAT

- 既存の自動テスト: 網羅。AC-001〜AC-005 は `test/ichy-setup/test-cloud-models-conf.sh`、AC-006 は `test/ichy-setup/test-convert.sh`。最終行だけを見る回避は残っていない（`test/ichy-setup/test-convert.sh:337-341`）
- 追加すべき自動テスト: なし。`get claude_pool` は pull 有効の専用ケースが無いが、`cmd_get` は `pool` / `cursor_pool` / `claude_pool` で同じ経路であり（`skills/ichy-setup/scripts/ichy-models.sh:964-979`）、pull はコマンド分岐の前に1回走る（同 `1733-1736`）。`get cursor_pool` と `get pool` が stdout 1行を見ているので、通知が stdout に戻る変更はそこで落ちる
- 自動化できない残余と理由: なし
- 手動で確認する場合の手順: 自動テストで足りる
- 合格条件: 下記コマンドが成功し、`list` / `get cursor_pool` の stdout が一覧1行、pull 通知が stderr にあること
- 実行結果:
  - `./scripts/verify.sh test/ichy-setup` — pass（8 tests）
  - `./scripts/verify.sh test/ichy-setup/test-cloud-models-conf.sh test/ichy-setup/test-ichy-models.sh test/ichy-setup/test-convert.sh` — pass
  - この VM で `ichy-models.sh list` と `get cursor_pool` は exit 0、stdout は一覧1行、stderr に `cloud-models-conf: pull ...`。直接 `cloud-models-conf.sh pull` は stdout 空、stderr に成功通知。`show` の stdout 先頭は `host:` で、pull 通知は stderr

## 良い点

- 原因箇所の `cmd_pull` 成功通知だけを stdout から stderr へ移し、skip 通知と同じ出し先にした（`scripts/cloud-models-conf.sh:59`）。`ichy-models.sh` は変えていない
- push 成功通知は stdout のまま（`scripts/cloud-models-conf.sh:73`、`test/ichy-setup/test-cloud-models-conf.sh:38-39`）
- 呼び出し側は `get` の stdout だけを読む（`arena.sh` は `2>/dev/null`、`dispatch.sh` も stderr を捨て、`quota-fallback.sh` は stderr を別ファイルへ）。stdout が1行になれば一覧解釈が戻る

## 未確認・前提

- CI の全件（117 tests）は未実行。リポジトリ方針どおり関連の `test/ichy-setup` を実行した
- この VM のユーザストアでは `get pool` と `get claude_pool` は未設定で exit 1。stdout は空で pull 通知は混ざらない。一覧があるときの `get pool` は自動テストで確認した
- 起動時 `start` スクリプトのログ収集方法はリポジトリに無く、pull 通知が stderr でも起動ログに残るかは見ていない。SPEC は通知の出し先を stderr と定めている

## 次のアクション

- 指摘なし。fix は不要

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
