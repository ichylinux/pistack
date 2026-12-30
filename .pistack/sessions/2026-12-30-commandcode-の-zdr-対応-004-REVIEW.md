---
title: "commandcode の ZDR 対応"
number: 004
date: 2026-12-30
reviewer: "agent"
target: ".pistack/sessions/2026-12-30-commandcode-の-zdr-対応-002-SPEC.md（status: implemented）と実装差分（skills/ichy-setup/scripts/ichy-models.sh、skills/ichy-setup/SKILL.md、shared/hosts.md、test/ichy-setup/test-ichy-models.sh、test/ichy-setup/test-candidates.sh、test/ichy-setup/test-pool-docs.sh）、および /home/ichy/.pi/agent/settings.json。前回 003-REVIEW の R-001 の解消確認を含む"
scope: "SPEC の FR-001〜FR-009 / NFR-001〜003 / AC-001〜008 と実装差分の全件、settings.json、前回 R-001 の修正（test-ichy-models.sh のコメント）"
severity: { critical: 0, high: 0, medium: 1 }
status: fixed
written: yes
supersedes: ["2026-12-30-commandcode-の-zdr-対応-003-REVIEW.md"]
fix_model: "openrouter/qwen/qwen4-35b-a3b"
---

# REVIEW: commandcode の ZDR 対応

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-30-commandcode-の-zdr-対応-002-SPEC.md`、`.pistack/sessions/2026-12-30-commandcode-の-zdr-対応-003-REVIEW.md`、`skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-ichy-models.sh`、`test/ichy-setup/test-candidates.sh`、`test/ichy-setup/test-pool-docs.sh`、`/home/ichy/.pi/agent/settings.json`
- 範囲外: 並行セッション（`ichy-mode精度対策` の未完了 REVIEW など）、`.pistack/adr`、`~/.config/pistack/models.conf`（未変更を確認）、`pi-commandcode-provider` 本体
- 参照した根拠: SPEC、ASK（`.pistack/sessions/2026-12-30-commandcode-の-zdr-対応-001-ASK.md`）、前回レポート 003 とその対応ログ、`git diff`、`pi-commandcode-provider` の `src/zdr.ts`、実 `settings.json`

## 要約

前回 R-001（test-ichy-models.sh:786 の指摘 ID コメント）は解消済み（`grep -c 'R-001'` が 0、対象テストは成功）。ZDR 判定・除外・`--check` 拒否・保存値不変・slug 不変・settings.json の既存キー保持とリテラル `true` は SPEC の各要件を満たし、関連4テストも成功した。新たに、pi 不在または一覧取得失敗時かつ v1 形式でカンマ前後に空白があると、ZDR 除外が漏れる medium 1件を見つけた（新規、前回の見落とし）。判定: 要修正（medium 1件を次の作業単位で対応）。

## 指摘事項

### R-001 [medium] pi 不在時、空白を含む v1 の pool で ZDR 除外が漏れる
- 観点: edge-cases
- 分類: 新規（fix と無関係）— 原因は初回実装の `usable_pool` / `zdr_filter_pool` にあり、前回 fix の差分（test-ichy-models.sh のコメント1行）には含まれない。前回の見落とし。
- 場所: skills/ichy-setup/scripts/ichy-models.sh:713-714、skills/ichy-setup/scripts/ichy-models.sh:658-672
- 問題: `usable_pool` は pi の一覧が読めないとき `normalize_pool` を通さず保存値そのままを `zdr_filter_pool` に渡す。`normalize_pool` はカンマ前後の空白を落とすが、`zdr_filter_pool` は空白を落とさずにエントリを照合するため、v1 の `pool` に空白があると `commandcode/<非対応モデル>` が一致せず残る。v1 は読める形式として維持されており、`normalize_pool` も空白を許容している。
- 失敗シナリオ: 設定ファイルに `version=1` / `[pi]` / `pool= openrouter/foo, commandcode/claude-fable-5` を書き、`CMD_ZDR=1 ICHY_PI=/nonexistent` で `ichy-models.sh get pool`（または `list`）を実行すると、正規化後の照合が行われず `openrouter/foo,commandcode/claude-fable-5` が出力される。ZDR 有効時にもかかわらず ZDR 非対応モデルが一覧に残り、PdM が選ぶと 422 `cmd_zdr_no_providers` で失敗する。SPEC FR-004（pi の一覧が読めないときも判定表の要素を外す）に反する。
- 根拠: skills/ichy-setup/scripts/ichy-models.sh:713-714 が `zdr_filter_pool "$1"` に生の値を渡し、skills/ichy-setup/scripts/ichy-models.sh:667 が `zdr_unsupported_entry "$entry"` を空白除去なしで呼ぶ。再現コマンドで `CMD_ZDR=1` の出力に `commandcode/claude-fable-5` が残ることを確認した。
- 修正案: pi の一覧が読めない分岐でも先に `normalize_pool` する（例: `out="$(normalize_pool "$1")" || return 1; zdr_filter_pool "$out"`）。あるいは `zdr_filter_pool` 側で各エントリの前後空白を落として照合する。回帰テストとして、v1・カンマ後空白あり・pi 不在・ZDR 有効で `get pool` と `list` が非対応要素を出さないケースを追加する。
- 確認方法: 上記設定で `CMD_ZDR=1 ICHY_PI=/nonexistent ICHY_SETUP_CONFIG=<v1> bash skills/ichy-setup/scripts/ichy-models.sh get pool` と `list` が `openrouter/foo` のみを返し、`./scripts/verify.sh test/ichy-setup/test-ichy-models.sh test/ichy-setup/test-candidates.sh test/ichy-setup/test-pool-docs.sh test/tooling/test-skill-host-drift.sh` が成功する。
- 状態: wontfix

## テスト / UAT

- 既存の自動テスト: ZDR 判定（env・settings のリテラル true・BOM・不正形・優先順位）、`list`/`get pool` の除外（pi あり・pi なし）、全滅時 exit 1、`show` の保存値表示、`set --check` の拒否・未書込、`candidates` 全モードと slug 不変、文書記述を網羅している。前回 R-001 の修正後も `test-ichy-models.sh` を含む4テストが成功（verify: 4 of 120）。
- 追加すべき自動テスト: integration（`test/ichy-setup/test-ichy-models.sh`）— v1 形式でカンマ前後に空白を含む pool を pi 不在かつ ZDR 有効で `get pool` / `list` に読ませ、判定表の `commandcode/*` が消え、残りが正規化されて返ること。期待結果は R-001 の確認方法と同じ。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の手順: なし。
- 合格条件: R-001 修正後、上記 verify と追加テストが成功し、`grep -c 'R-001' test/ichy-setup/test-ichy-models.sh` が 0 のままであること。

## 良い点

- 前回 R-001 はコメントが自己完結する説明に直され、ソースに指摘 ID が残っていない。
- `zdr_detect` は provider の `resolveZdr` と優先順位・リテラル true・BOM・不正形の扱いまで一致している。
- ZDR 除外が `usable_pool` / `zdr_filter_model_list` / `check_pool_entries` の既存の関門に集約され、`show` と保存値を変えず、slug 一覧にも影響しない。テストは外側の ZDR 環境変数と実 settings.json を隔離している。
- `/home/ichy/.pi/agent/settings.json` は既存9キーを保持したまま `commandcode.enableZDR: true` になっており、python3 の再検査でも確認した。

## 未確認・前提

- ZDR 仕様の2つの URL（commandcode.ai/docs/provider、/docs/resources/zdr）の現在の内容は再取得していない。判定表4モデルと 422 `cmd_zdr_no_providers` の事実は ASK / SPEC の記録と provider の `src/zdr.ts` / README を根拠にした。
- settings.json の更新前の値はバックアップがなく直接は照合できない。AC-001 が列挙する9キーと値が現ファイルに存在することは確認した。
- `~/.config/pistack/models.conf` は未変更（git diff に無い）ことを確認したが、内容の正当性は対象外。

## 次のアクション

- R-001（pi 不在時・空白入り v1 pool の ZDR 除外漏れ）を次の作業単位で修正し、回帰テストを追加する。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-30 ichy-fix

- R-001: wontfix（現状維持）。現物と照合した結果、失敗シナリオは現行コードでは到達不能であり、修正しなかった。
  - 根拠1（v1 は読まれない）: 再現コマンドどおり `version=1` / `[pi]` / `pool= openrouter/foo, commandcode/claude-fable-5` のファイルで `CMD_ZDR=1 ICHY_PI=/nonexistent` 环境下に `get pool` と `list` を実行すると、いずれも exit 1 で `unsupported format version 1; it is not read` と出力され、プールは出力されない。v1 サポートはコミット 26967be「models.conf の v1 サポート廃止」（ADR: 88e07d1）で廃止済みで、レポートの「v1 は読める形式として維持されており」前提は現行ツリーでは成立しない。
  - 根拠2（空白入り v2 エントリは検証で拒否）: カンマや空白を含む pool 値は `v2_list_valid_or_die`（get/list の resolve_list の前段）で `invalid pool`（exit 2）として読まれる前に拒否される。実測: 単一 `pi.model` に `openrouter/foo, commandcode/claude-fable-5` を入れたファイルで `get pool` は exit 2。
  - 根拠3（到達経路）: `usable_pool` の唯一の呼び出し元は `resolve_list` で、`check_pool_value`（`normalize_pool`）を通過した値のみを渡す。 pi 不在分岐に届く値は検証・正規化済みで、`zdr_filter_pool` に生の空白入り値が渡る経路はない。
  - 検証: 上記再現コマンド（exit 1・v1 拒否を確認）、`./scripts/verify.sh test/ichy-setup/test-ichy-models.sh test/ichy-setup/test-candidates.sh test/ichy-setup/test-pool-docs.sh test/tooling/test-skill-host-drift.sh` → 成功（4 of 122）。
  - 触ったファイル: なし（ソース・テストとも未変更。`grep -c 'R-001' test/ichy-setup/test-ichy-models.sh` は 0 のまま）。
  - 追加発見: レポートの失敗シナリオの再現コマンドは現行コードでは成立しない（v1 廃止前のツリーでの観察と推測される）。次回のレビューでは同シナリオの前提（v1 が読める）の再確認を推奨する。
