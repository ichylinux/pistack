---
title: "cleanup用staffロール追加"
number: 004
date: 2026-12-05
reviewer: "agent"
target: "REVIEW 003 の対応（R-001 / R-002）の差分"
scope: "前回 R-001 / R-002 の解消確認と、対応差分で入った新しい問題"
severity: { critical: 0, high: 0, medium: 1, low: 0, info: 0 }
status: superseded
supersedes: ["2026-12-05-cleanup用staffロール追加-003-REVIEW.md"]
---

# REVIEW: cleanup用staffロール追加

## 対象と範囲

- 対象: `skills/ichy-mode/SKILL.md:54`、`shared/hosts.md` の「### セッション ID」節、`test/ichy-mode/test-fetch-origin.sh`、`test/ichy-setup/test-ichy-models.sh` の対応差分
- 範囲外: 同じファイルにある別セッション（委譲時にモデルを伝える）の未コミット差分（「委譲の一言」関連）、その他の未コミット変更
- 参照した根拠: 前回 REVIEW 003、SPEC 002、ASK 001、`skills/ichy-mode/scripts/fetch-origin.sh:138-143`

## 要約

前回 R-001（drift テスト失敗）と R-002（CLAUDECODE=1 で失敗）は解消した。対象テストはすべて OK。
ただし R-001 の対応で足した「### セッション ID」節が、ホスト判定の導入文と pi / cursor / claude の分岐リストのあいだに入り、分岐リストがセッション ID 節の配下に見える。判定: 要修正

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium / low / info。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 場所: path/to/file:123
- 問題:
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

### R-001 [medium] セッション ID 節がホスト分岐リストを導入文から切り離している
- 観点: consistency
- 場所: shared/hosts.md:21
- 問題: 「PdM が子の起動先を決めるときは、検出したホストで分岐する。」の直後、`- pi:` / `- cursor:` / `- claude:` の分岐リストの手前に `### セッション ID` 見出しが入った。見出しの構造上、子の起動先の分岐リストがセッション ID 節に属するように読める。
- 根拠: 対応差分（`git diff -- shared/hosts.md` の最初の hunk）。分岐リストと、続く「`cursor` / `claude` で…」の行が見出しの配下に移っている。
- 修正案: `### セッション ID` 節を分岐リストと「`cursor` / `claude` で…環境不足として返す。」の段落のあと、`## 一覧` の直前へ移す。本文は変えない。
- 確認方法: `shared/hosts.md` で導入文の直後に `- \`pi\`:` が続き、`### セッション ID` が `## 一覧` の直前にあること。`test-hosts-doc.sh` / `test-fetch-origin.sh` / `test-skill-host-drift.sh` が OK。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`env -u CLAUDECODE bash test/tooling/test-skill-host-drift.sh` OK、`env -u CLAUDECODE bash test/ichy-mode/test-fetch-origin.sh` OK、`CLAUDECODE=1 bash test/ichy-setup/test-ichy-models.sh` OK、`env -u CLAUDECODE bash test/tooling/test-hosts-doc.sh` OK
- 追加すべき自動テスト: なし
- 自動化できない残余と理由: `bash scripts/verify.sh` 全体は、別セッションの未コミット差分が同じ作業ツリーにあるため、このセッションだけの結果として判定できない
- 手動で確認する場合の手順: 別セッションの差分が片付いてから `bash scripts/verify.sh` → exit 0
- 合格条件: 上の4本が OK で、R-001 が fixed

## 良い点

- ホスト固有の env 名を HOSTS.md へ移し、drift テストと fetch-origin テストの食い違いを解いた。記述順（CURSOR_SESSION_ID → PI_SESSION_ID）は `fetch-origin.sh` と一致する。
- R-002 はホストを `ICHY_SETUP_HOST=pi` で固定し、実行環境に依存しない形にした。

## 未確認・前提

- `verify.sh` 全体の exit 0（AC-008）は上記の理由で未確認。

## 次のアクション

- R-001 を修正し、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-05 / R-001 / `shared/hosts.md` の `### セッション ID` 節を、ホスト分岐リストと「`cursor` / `claude` で…」の段落のあと、`## 一覧` の直前へ移した。本文は変えていない。
  - 検証: `env -u CLAUDECODE bash test/tooling/test-hosts-doc.sh` → OK。`env -u CLAUDECODE bash test/ichy-mode/test-fetch-origin.sh` → OK。`env -u CLAUDECODE bash test/tooling/test-skill-host-drift.sh` → OK。`CLAUDECODE=1 bash test/ichy-setup/test-ichy-models.sh` → OK。`sed -n '17,34p' shared/hosts.md` で導入文の直後に `- \`pi\`:` が続くことを確認。
- 対応後の残 open: 0 件。
