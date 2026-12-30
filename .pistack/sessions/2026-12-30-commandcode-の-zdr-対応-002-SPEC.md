---
title: "commandcode の ZDR 対応"
slug: "commandcode-の-zdr-対応"
number: 002
date: 2026-12-30
owner: "agent"
status: implemented
supersedes: []
---
# SPEC: commandcode の ZDR 対応

## 1. 目的と背景

- 解決する問題: このマシンの pi で commandcode の ZDR を有効にすると、ZDR 非対応の commandcode モデルは 422 `cmd_zdr_no_providers` で失敗する。pistack は一覧や候補からそれらを外し、`--check` で拒否する必要がある。
- なぜ今か: ASK で対象が「このマシンの pi の設定」と「pistack の ichy-setup の対応」の両方に確定した。
- 参照した根拠: `.pistack/sessions/2026-12-30-commandcode-の-zdr-対応-001-ASK.md`、https://commandcode.ai/docs/provider#zero-data-retention-zdr 、https://commandcode.ai/docs/resources/zdr 、`pi-commandcode-provider` の `src/zdr.ts`、`skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`。

## 2. ユーザーとユースケース

- 主な利用者: このマシンで pi と ichy-mode を使うユーザ、および ichy-setup でモデル一覧を設定するユーザ。
- 代表的なユースケース:
  1. pi を再起動すると、本マシンの commandcode リクエストに `x-cmd-zdr: 1` が付き、ZDR が有効になる。
  2. ユーザが ichy-setup で候補を見ると、ZDR 有効時は ZDR 非対応の commandcode モデルが出ず、`set --check` もそれらを拒否する。
  3. PdM が `ichy-models.sh list` / `get pool` で一覧を読むと、ZDR 非対応の commandcode モデルは選ばれない。

## 3. スコープ

### やること

- このマシンの `~/.pi/agent/settings.json` に既存キーを残したまま `"commandcode": {"enableZDR": true}` を足す。
- `skills/ichy-setup/scripts/ichy-models.sh` に ZDR 有効判定と commandcode ZDR 非対応モデルの判定表を入れる。
- ZDR 有効時に `list` / `get pool` / `candidates` から非対応モデルを外し、`set --pool ... --check` で拒否する。読み取りで保存値は書き換えない。
- `skills/ichy-setup/SKILL.md` と `shared/hosts.md` を新しい契約に合わせる。
- 関連テスト（`test/ichy-setup/test-ichy-models.sh`、`test/ichy-setup/test-candidates.sh`、`test/ichy-setup/test-pool-docs.sh`）を更新し、AC に対応する自動テストを足す。

### やらないこと

- 422 の自動フォールバックや再起動の追加。
- Cursor / Claude Code の slug 一覧への ZDR 判定の適用。
- `~/.config/pistack/models.conf` の書き換え、`show` の表示変更。
- `.pistack/adr`、並行セッション（`ichy-mode精度対策`）の変更、コミット・プッシュ。
- provider 実装（`pi-commandcode-provider`）の変更。
- 文書に非対応の記載がない `claude-fable-5-2` などを判定表に入れること。

## 4. 要件

### 機能要件

- [x] FR-001: このマシンの `~/.pi/agent/settings.json` は、更新前のすべてのトップレベルキーと値を保持し、`commandcode.enableZDR` が JSON のリテラル `true` になっている。`commandcode` セクションが無ければ追加する。
- [x] FR-002: `ichy-models.sh` の ZDR 有効判定は `pi-commandcode-provider` の `resolveZdr` と同じ結果になる。環境変数 `CMD_ZDR=1` または `COMMANDCODE_ZDR=1` は設定ファイルより優先して有効。どちらも無いときは `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/settings.json` を読み、トップレベルがオブジェクトで、`commandcode` がオブジェクトで、`enableZDR` がリテラル `true`（`1` や `"true"` ではない）のときだけ有効。先頭の UTF-8 BOM を許容し、ファイルが無い・読めない・JSON 不正・形が違うときは無効。python3 が無いときは無効として扱い、既存コマンドの終了コードを変えない。
- [x] FR-003: ZDR 非対応の判定表は provider `commandcode` のモデル ID `typesafe/jev`、`typesafe/jev-1.14.0`、`claude-fable-5`、`claude-fable-5-1` の4件だけを持つ。ほかの provider の同じモデル ID や `claude-fable-5-2` は対象にしない。
- [x] FR-004: ZDR 有効時の `list` と `get pool`（`--host` を問わない pi の `pool`）は、判定表にある `commandcode/<model>` 要素を返さない。順序は保ち、保存値は書き換えない。残りが0件なら未設定として exit 1。ZDR 無効時は従来どおり。pi の一覧が読めないときも保存された一覧から判定表の要素は外す。不正な保存値の扱いは従来どおり exit 2。
- [x] FR-005: ZDR 有効時の `candidates`（pi）は、判定表の `commandcode` 行をすべての出力モード（モデル名、`--provider`、`--name`、`--annotate`）から外す。同じモデル名を別 provider が提供する場合はその provider だけ残す。Cursor / Claude Code の `candidates` は変わらない。
- [x] FR-006: ZDR 有効時の `set --pool ... --check` は判定表の要素を exit 2 で拒否し、ファイルを書かない（`nothing was written` を含む）。ZDR 無効時の `--check` は判定表の要素も `pi --list-models` に存在すれば受け付ける。`--check` 無しの `set` は ZDR の有無で拒否しない。
- [x] FR-007: `show` は保存値をそのまま表示する（ZDR 除外を適用しない）。
- [x] FR-008: `skills/ichy-setup/SKILL.md` と `shared/hosts.md` に、ZDR 有効判定（環境変数と設定ファイル）、判定表の4モデル、ZDR 有効時の `list` / `get pool` / `candidates` の除外、保存値不変、`set --check` の拒否、対象が commandcode の pi 一覧だけで slug 一覧には適用しないことを書く。
- [x] FR-009: 関連テストを更新し、`test/ichy-setup/test-ichy-models.sh` と `test/ichy-setup/test-candidates.sh` に FR-002〜FR-006 の自動テスト、`test/ichy-setup/test-pool-docs.sh` に FR-008 の文書検査を足す。

### 非機能要件

- [x] NFR-001: 既存の `pi --list-models` による除外、`models.conf` の読み書き契約、終了コード（0 / 1 / 2 / 3）を壊さない。
- [x] NFR-002: ZDR 判定はモデル一覧の読み取りと同じく保存値を書き換えず、設定ファイルや `~/.pi/agent/settings.json` を読むだけである。
- [x] NFR-003: `./scripts/verify.sh` で関連テストと軽い検査がすべて成功する。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: python3 で `/home/ichy/.pi/agent/settings.json` を読み、`commandcode.enableZDR is True` で、更新前に存在したトップレベルキー（`hideThinkingBlock`、`lastChangelogVersion`、`theme`、`defaultProvider`、`defaultModel`、`packages`、`extensionChangelogVersions`、`tuiMode`、`defaultThinkingLevel`）と値がすべて残っていることを確認できる。
- [x] AC-002: `test/ichy-setup/test-ichy-models.sh` が、一時ディレクトリの設定ファイルで `CMD_ZDR=1`、`COMMANDCODE_ZDR=1`、`settings.json` のリテラル `true`、BOM 付きファイル、`1`/`"true"`/配列/壊れた JSON/存在しないファイル/環境変数とファイルの優先順位を検証する。
- [x] AC-003: `test/ichy-setup/test-ichy-models.sh` が、ZDR 有効時に `list` と `get pool` が4つの判定表要素だけを外し、別 provider の同じモデル ID と `claude-fable-5-2` を残し、保存値が変わらず、全部外れて exit 1 になること、ZDR 無効時は外さないことを検証する。
- [x] AC-004: `test/ichy-setup/test-candidates.sh` が、ZDR 有効時にモデル名・`--provider commandcode`・`--name`・`--annotate` から判定表の commandcode 行が消え、同じモデル名の別 provider は残り、`claude-fable-5-2` と ZDR 無効時は残り、Cursor / Claude Code では変化しないことを検証する。
- [x] AC-005: `test/ichy-setup/test-ichy-models.sh` が、ZDR 有効時の `set --pool ... --check` が判定表の要素を exit 2 で拒否して何も書かず、ZDR 無効時は同じ要素を受理し、`--check` 無しの `set` は ZDR 有効でも書き込むことを検証する。
- [x] AC-006: `test/ichy-setup/test-ichy-models.sh` が、`show` が ZDR 有効時も保存された判定表要素を表示することを検証する。
- [x] AC-007: `test/ichy-setup/test-pool-docs.sh` が、`skills/ichy-setup/SKILL.md` と `shared/hosts.md` に ZDR 有効判定、4モデル、除外・保存値不変・`--check` 拒否・slug 非適用の記述があることを検査する。
- [x] AC-008: `./scripts/verify.sh test/ichy-setup` が成功する。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、関連テスト、`~/.pi/agent/settings.json`。
- 既存パターンとの整合: 一覧の読み取りフィルタは `usable_pool` に集約し、`candidates` は `pi --list-models` の出力行を ZDR 判定表で絞ってから既存の awk に渡す。`set --check` は `check_pool_entries` の要素検査に判定表チェックを足す。ZDR 判定は `MODEL_LIST` と同じくプロセス内で1回だけ解決してキャッシュする。
- データ・API・権限: 判定表はスクリプト内の固定リスト。設定は `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/settings.json` を読むだけで書かない。settings.json の更新はこのタスクで1回だけ行い、既存キーを保持する。
- 代替案と却下理由: 422 を受けての自動フォールバックは ASK で却下。provider 側の変更は範囲外。slug 一覧への適用は commandcode と無関係なので却下。`~/.config/pistack/models.conf` の書き換えは保存値不変の契約に反するので却下。
- 実装の順序: スクリプトに判定と除外を入れ、単体テストを足し、文書と doc テストを更新し、最後に settings.json を更新して検証する。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 本マシンの settings.json を python3 で検査 | `commandcode.enableZDR` が true、既存キー保持 |
| AC-002 | unit | ZDR 判定の env / settings / BOM / 不正 JSON / 優先順位 | `resolveZdr` と同じ有効・無効 |
| AC-003 | integration | ZDR 有効・無効で `list` / `get pool` | 判定表だけ除外、保存値不変、全滅で exit 1 |
| AC-004 | integration | ZDR 有効・無効で pi の `candidates` 各モード、slug ホスト | commandcode の判定表だけ除外 |
| AC-005 | integration | ZDR 有効・無効で `set --check` と `--check` 無し | 有効時 exit 2・未書込、無効時受理 |
| AC-006 | integration | ZDR 有効で `show` | 保存値どおり表示 |
| AC-007 | doc | SKILL.md / hosts.md の記述検査 | 契約文が存在 |
| AC-008 | integration | `./scripts/verify.sh test/ichy-setup` | 全成功 |

- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: `skills/ichy-setup/scripts/ichy-models.sh`、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-ichy-models.sh`、`test/ichy-setup/test-candidates.sh`、`test/ichy-setup/test-pool-docs.sh`、`/home/ichy/.pi/agent/settings.json`
- 検証コマンドと結果:
  - `./scripts/verify.sh test/ichy-setup test/tooling/test-skill-host-drift.sh` — pass（9 of 120 tests、軽い検査すべて OK）
  - `./scripts/verify.sh test/tooling/test-hosts-doc.sh test/tooling/test-docs-pistack.sh test/tooling/test-skill-host-drift.sh test/ichy-mode/test-pool-billing.sh test/ichy-mode/test-quota-fallback.sh test/ichy-mode/test-arena-doc.sh test/ichy-autonomous/test-skill-doc.sh` — `test-skill-host-drift.sh` の指摘を SKILL.md で解消したあと、関連 doc / model テストは pass（最終的に上記の再実行で skill-host-drift も OK）
  - AC-001: python3 で `/home/ichy/.pi/agent/settings.json` を検査し、`commandcode.enableZDR is True` と更新前の9トップレベルキーの値保持を確認
- 残課題: なし

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-30 | 002 | 初版 |
