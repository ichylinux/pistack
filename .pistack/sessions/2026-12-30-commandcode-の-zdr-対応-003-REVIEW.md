---
title: "commandcode の ZDR 対応"
number: 003
date: 2026-12-30
reviewer: "agent"
target: ".pistack/sessions/2026-12-30-commandcode-の-zdr-対応-002-SPEC.md（status: implemented）と実装差分（skills/ichy-setup/scripts/ichy-models.sh、skills/ichy-setup/SKILL.md、shared/hosts.md、test/ichy-setup/test-ichy-models.sh、test/ichy-setup/test-candidates.sh、test/ichy-setup/test-pool-docs.sh）、および /home/ichy/.pi/agent/settings.json"
scope: "SPEC の FR-001〜FR-009 / NFR-001〜003 / AC-001〜008 と実装差分の全件、settings.json の更新"
severity: { critical: 0, high: 0, medium: 1 }
status: superseded
written: yes
supersedes: []
fix_model: "commandcode/deepseek/deepseek-v4.1-flash"
---

# REVIEW: commandcode の ZDR 対応

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-30-commandcode-の-zdr-対応-002-SPEC.md`、`skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-ichy-models.sh`、`test/ichy-setup/test-candidates.sh`、`test/ichy-setup/test-pool-docs.sh`、`/home/ichy/.pi/agent/settings.json`
- 範囲外: 並行セッション（`ichy-mode精度対策` の未完了 REVIEW: `.pistack/sessions/2026-12-29-ichy-mode精度対策-004-REVIEW.md`）、`.pistack/adr`、`~/.config/pistack/models.conf`（未変更を確認）、`pi-commandcode-provider` 本体
- 参照した根拠: SPEC、ASK（`.pistack/sessions/2026-12-30-commandcode-の-zdr-対応-001-ASK.md`）、`pi-commandcode-provider` の `src/zdr.ts`（`/home/ichy/.pi/agent/npm/node_modules/pi-commandcode-provider/src/zdr.ts`）と `index.ts`、実 `pi --list-models` の出力、`git diff` の実装差分

## 要約

ZDR 判定（env 優先・settings.json のリテラル true・BOM 許容・不正形は無効）は `resolveZdr` / `readZdrSetting` と一致し、判定表4件・除外の適用箇所（`list` / `get pool` / `candidates` 全モード / `set --check` 拒否）・保存値不変・slug 一覧への非適用も SPEC どおり実装されている。関連テストは AC を網羅し `./scripts/verify.sh test/ichy-setup test/tooling/test-skill-host-drift.sh` が成功。settings.json は既存9キーを保持したまま `commandcode.enableZDR: true` が入っている。指摘は、対象テストファイルに残る pistack の指摘 ID（`R-001`）コメント1件のみ（medium）。判定: OK（medium 1件は次の作業単位で対応）。

## 指摘事項

### R-001 [medium] テストのコメントに pistack の指摘 ID（R-001）が残っている
- 観点: consistency
- 場所: test/ichy-setup/test-ichy-models.sh:786
- 問題: コメントが `# R-001: a read error in the middle of the file ...` と pistack の REVIEW 指摘 ID を参照している。今回の差分が入れたものではない（`c1b54fb` で導入済み）が、対象ソースに `R-###` が残っている。
- 失敗シナリオ: `R-001` はどのレポートの指摘かを示す情報（セッション slug・番号）を持たない。セッションの REVIEW は ichy-cleanup で削除されうるため、参照先が消えるとこのコメントが何の回帰テストを表すか辿れなくなり、テストを変更・削除する判断の根拠が失われる。また別セッションの `R-001` と区別がつかず、後続のレビューアが誤ったレポートを根拠に読む。
- 根拠: test/ichy-setup/test-ichy-models.sh:786 のコメント行。ichy-review の規約（ソースへ ID を書き写さない）。
- 修正案: `R-001: ` のプレフィックスを外し、内容は何を検証する回帰テストかが自己完結する説明（例: 「読取エラーが EOF と区別されることの回帰テスト」）に書き換える。ID は書き写さない。
- 確認方法: `grep -n 'R-001' test/ichy-setup/test-ichy-models.sh` が0件になり、`./scripts/verify.sh test/ichy-setup/test-ichy-models.sh` が成功する。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 網羅。`test/ichy-setup/test-ichy-models.sh` が AC-002（env 2種・settings リテラル true・BOM・false・`1`・`"true"`・非オブジェクト・壊れた JSON・ファイル無し・env 優先）、AC-003（`list` / `get pool` で判定表だけ除外・pi 無しでも除外・保存値不変・全滅で exit 1・ZDR 無効時は除外なし）、AC-005（`set --check` が exit 2・`nothing was written`・未書込、ZDR 無効時受理、`--check` 無しは書込）、AC-006（`show` は保存値どおり）を検証。`test/ichy-setup/test-candidates.sh` が AC-004（モデル名・`--provider`・`--name`・`--annotate` の全モード、別 provider 残存、`claude-fable-5-2` 残存、settings ファイル由来の有効化、Cursor / Claude Code 不変）を検証。`test/ichy-setup/test-pool-docs.sh` が AC-007（文書記述）を検査。
- レビューで再実行: `./scripts/verify.sh test/ichy-setup test/tooling/test-skill-host-drift.sh` — 9件すべて OK。AC-001 は python3 で `/home/ichy/.pi/agent/settings.json` を再検査し、`enableZDR is True` と既存9トップレベルキーの保持を確認。
- 追加すべき自動テスト: なし（python3 不在パスは、`command -v python3` のガードを外しても python3 不在時の振る舞い（非ゼロ終了 → ZDR 無効扱い）が変わらず、すり抜けるバグのシナリオを示せないため指摘にしない）。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の手順: なし。
- 合格条件: 上記 verify と AC-001 の検査が成功すること（済）。

## 良い点

- `zdr_detect` が provider の `resolveZdr` と優先順・リテラル true 判定・BOM 許容・不正形の扱いまで一致しており、`src/zdr.ts` の `readZdrSetting` / `zdrEnvVar` と突き合わせて齟齬がない。
- 除外が `usable_pool` / `zdr_filter_model_list` / `check_pool_entries` の既存の関門に集約されていて、`show`・保存値・終了コードの契約（NFR-001/002）を壊していない。実 `pi --list-models` が ZDR 有効時も `claude-fable-5` 等を列挙することを実機で確認し、pistack 側フィルタの必要性と実装位置が正しいことを裏付けた。
- テストが外側の `CMD_ZDR` / `COMMANDCODE_ZDR` / 実 `settings.json` を `PI_CODING_AGENT_DIR` の差し替えで隔離しており、環境依存で落ちない。

## 未確認・前提

- ZDR 仕様の2つの URL（commandcode.ai/docs/provider、/docs/resources/zdr）の現在の内容は再取得していない。判定表4モデルと 422 `cmd_zdr_no_providers` の事実は ASK / SPEC の記録と provider の `src/zdr.ts` / README を根拠にした。
- settings.json の「更新前の値」はバックアップがなく直接は照合できない。AC-001 が列挙する9キーと値が現ファイルに存在することは確認した。
- `~/.config/pistack/models.conf` は未変更であること（diff に無いこと）を確認したが、内容の正当性は対象外。

## 次のアクション

- R-001（test-ichy-models.sh:786 の ID コメント除去）に次の作業単位で対応する。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-30 / R-001 / `test/ichy-setup/test-ichy-models.sh` のコメント先頭から指摘 ID のプレフィックスを外し、読取エラーが EOF と区別されることの回帰テストであることが自己完結する説明に書き換えた。検証: `grep -c 'R-001' test/ichy-setup/test-ichy-models.sh` が 0、`./scripts/verify.sh test/ichy-setup/test-ichy-models.sh` が成功（1 of 120）。触ったファイル: `test/ichy-setup/test-ichy-models.sh`
