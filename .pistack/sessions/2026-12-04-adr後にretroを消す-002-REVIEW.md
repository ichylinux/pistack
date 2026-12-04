---
title: "adr後にRETROを消す"
number: 002
date: 2026-12-04
reviewer: "agent"
target: ".pistack/sessions/2026-12-04-adr後にretroを消す-001-SPEC.md と origin/main...HEAD"
scope: "全件"
severity: { critical: 0, high: 0, medium: 0, low: 0, info: 0 }
status: ok
supersedes: []
---

# REVIEW: adr後にRETROを消す

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-04-adr後にretroを消す-001-SPEC.md` の受け入れ基準（AC-001〜AC-004）と、`origin/main...HEAD` の差分。差分は `README.md`、`skills/ichy-adr/SKILL.md`、`skills/ichy-adr/scripts/common.sh`、`skills/ichy-adr/scripts/delete-retro.sh`、`test/ichy-adr/test-delete-retro.sh`、`test/ichy-adr/test-skill-doc.sh`、この SPEC。
- 範囲外: 差分に無いファイル。他の未完了セッションは対象にしない。`review-open` `cleanupはgit管理下を気にしない`。`spec-pending` `readmeのセッションの流れをゴールデンルートに`、`ask後に席を外せる一言`、`読めないfallbackは子の終了を保つ`、`readmeのスキル追加をadrへ`。
- 参照した根拠: SPEC の受け入れ基準、上記差分、`skills/ichy-adr/scripts/list-retros.sh`、`skills/ichy-adr/scripts/list-genres.sh`、`skills/ichy-adr/scripts/parse-retro.sh`、`skills/ichy-adr/scripts/common.sh` のパス検査、`scripts/verify.sh` のテスト発見。

## 要約

判定: OK。AC-001〜AC-004 は差分の実装と一致する。指摘は無い。

## 指摘事項

なし

## テスト / UAT

- 既存の自動テスト: 網羅。AC-001 と AC-002 は `test/ichy-adr/test-delete-retro.sh`。AC-003 は `test/ichy-adr/test-skill-doc.sh`。AC-004 は `scripts/verify.sh` が `test/*/test-*.sh` を実行する。
- 追加すべき自動テスト: なし。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の手順: なし。
- 合格条件: `bash test/ichy-adr/test-delete-retro.sh` が exit 0。`bash test/ichy-adr/test-skill-doc.sh` が exit 0。`env -u CURSOR_AGENT ./scripts/verify.sh` が exit 0。このレビューで3つとも exit 0 だった。`verify: all checks passed`。`test-delete-retro: OK`。`test-skill-doc: OK`。

## 良い点

- AC-001: パス指定は `delete-retro.sh` のそのファイルだけを判定し、source がジャンルの分割 part を含めて揃ったときだけ `rm` する（`skills/ichy-adr/scripts/delete-retro.sh:104-127`, `skills/ichy-adr/scripts/delete-retro.sh:166-185`, `skills/ichy-adr/scripts/delete-retro.sh:209-213`）。隣の RETRO は引数に無いので消えない。テストは `test/ichy-adr/test-delete-retro.sh:80-106`。
- AC-002: parse 失敗、symlink、決定 0 件、slug 無し、source 欠落、索引だけ、slug 違い、列挙パターン外、別ディレクトリ、列挙が symlink で失敗したときの成功候補、`0 retros` は残る。列挙失敗は削除ループの前に exit 1 する（`skills/ichy-adr/scripts/delete-retro.sh:220-226`）。追跡ファイルは `rm` だけで、テストが未ステージ削除かつ `git diff --cached` が空であることを見る（`test/ichy-adr/test-delete-retro.sh:264-282`）。`delete-retro.sh` に `git` は無い。
- AC-003: 手順 7 が写し終えた RETRO だけを `delete-retro.sh` で消す呼び方を書き、旧文は残っていない（`skills/ichy-adr/SKILL.md:79-95`, `skills/ichy-adr/SKILL.md:145`）。README の `### ichy-adr` に削除の1文がある（`README.md:111`）。
- AC-004: `CURSOR_AGENT` を外した `./scripts/verify.sh` は exit 0。このプロセスでは `CURSOR_AGENT` が設定されている。
- 差分のファイルは SPEC の変更対象に収まる。`ichy-mode`、`ichy-cleanup`、`ichy-retrospective`、`dispatch.sh`、`agents`、`shared/hosts.md`、`link.sh`、`docs/adr` は `origin/main...HEAD` に無い。

## 未確認・前提

- `CURSOR_AGENT` を付けたままの `./scripts/verify.sh` は再実行していない。SPEC の AC-004 は、そのとき範囲外の `test/ichy-setup/test-ichy-models.sh` が落ちうるため `env -u CURSOR_AGENT` を認め、実装メモもその結果を書いている。外した実行は exit 0 だった。
- 判定は受け入れ基準と差分の一致。受け入れ基準に無い振る舞いの追加は求めていない。

## 次のアクション

なし

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
