---
title: "ichy-setup-cross-host-write"
number: 002
date: 2026-12-03
reviewer: "agent"
target: "HEAD be2807a: skills/ichy-setup/scripts/ichy-models.sh, skills/ichy-setup/SKILL.md, shared/hosts.md, test/ichy-setup/test-ichy-models.sh"
scope: "ichy-setup の set で、検出ホストと違うセクションを指す slug フラグ（--cursor-model / --claude-model）を exit 2 で拒否する変更（ASK 001 / SPEC 002）"
severity: { critical: 0, high: 0, medium: 0, low: 2, info: 0 }
status: fixed
supersedes: []
---

# REVIEW: ichy-setup-cross-host-write

## 対象と範囲

- 対象: `skills/ichy-setup/scripts/ichy-models.sh`（`cmd_set` の拒否検証と note 削除）、`skills/ichy-setup/SKILL.md`、`shared/hosts.md`、`test/ichy-setup/test-ichy-models.sh`。依頼文の未コミット差分はレビュー開始後に commit `1073367`（2026-12-02 17:59, "wip"）へ取り込まれ、その後の commit で更新されているため、HEAD `be2807a` の該当箇所を対象にした。
- 範囲外: `unset` / `get` / `show` / `launch` / `validate` の挙動、provider / model / thinking を他ホスト上で書く note、`~/.config/pistack/models.conf`、`.pistack/` 配下。依頼どおり現状維持を前提に確認だけした。
- 参照した根拠: `.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md`、依頼時に読んだ SPEC 002 の内容、`git diff 842bc60 HEAD`、`bash test/ichy-setup/test-ichy-models.sh`（OK）、`bash scripts/verify.sh`（`ICHY_MODE_SUBAGENT=1` の dispatch テストのみ exit 4）、`bash test/tooling/test-hosts-doc.sh`（OK）、`bash test/tooling/test-skill-host-drift.sh`（OK）。

## 要約

- 拒否の実装とドキュメントは ASK の決定（exit 2、cursor_model / claude_model の両方、既存値は残す）に沿っており、AC-001〜AC-006 はテストで満たされている。
- 低重要度の指摘が2件。ASK Q-004 が禁じた `--host` 明示の通過ケースがテストに1件追加されている点と、HOSTS.md の `--host` の説明が実際の条件より広い点。
- 判定: 要修正（挙動は妥当。指摘はテスト方針と文言のみ）

## 指摘事項

### R-001 [low] ASK Q-004 で対象外とした --host 明示の通過ケースをテストに追加している
- 観点: tests
- 場所: test/ichy-setup/test-ichy-models.sh:604-611
- 問題: `set implementer --cursor-model "" --host cursor` が exit 0 になり、`[cursor]` のキーだけが消えることを assert している。ASK Q-004 の回答 B は「exit 2 のテストだけ足す（`--host` 明示の通過ケースはテストしない）」であり、SPEC の「やらないこと」も同じ通過ケースの自動テスト追加を除外している。exit 2 の拒否ケース（同 597-603）は ASK に沿うが、604-611 は追加の通過ケースに当たる。
- 根拠: ASK Q-004 の回答と選択肢（`.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md` Q-004）、依頼文の前提「テストは exit 2 のケースのみ追加し --host 明示の通過ケースはテストしない」、test/ichy-setup/test-ichy-models.sh:604-611。
- 修正案: 604-611 の通過 assert を削除し、拒否ケース（597-603）だけを残す。通過経路は既存テストに `--host` を補った箇所（例: 261, 535）が踏む。残す判断にするなら ASK の回答欄は履歴として書き換えず、新しい質問を追記して「削除の通過ケースは固定する」と記録する。
- 確認方法: `bash test/ichy-setup/test-ichy-models.sh` が OK のままであること。`grep -n 'assert_status 0.*--host cursor' test/ichy-setup/test-ichy-models.sh` が空になること（残す判断なら ASK に追記があること）。
- 状態: fixed

### R-002 [low] HOSTS.md の --host の説明が実際の受理条件より広い
- 観点: consistency
- 場所: shared/hosts.md:96（関連: shared/hosts.md:94）
- 問題: 「`--host <書き込み先>` を明示すれば書ける」は条件が不足している。実装は slug フラグのセクションと `--host` が一致するときだけ通す（`--host pi` + `--cursor-model` は exit 2）。また :94 は「検出ホストと違う slug は exit 2」と書くが、実装の判定は `--host` / `ICHY_SETUP_HOST` で上書きされた後の選択ホスト。同じ内容を README.md:259 は「そのホスト上か `--host <そのホスト>` を明示したときだけ書ける」と正確に書いており、正本の HOSTS.md と食い違う。
- 根拠: skills/ichy-setup/scripts/ichy-models.sh:651-658（`HOST` とフラグのセクションを比較）、README.md:259、`ICHY_SETUP_HOST=claude ... --host pi ... --cursor-model` が exit 2 になることを手元で確認。
- 修正案: :96 を「slug のセクションと同じホストを `--host` で明示したときだけ書ける（例: `--host cursor` + `--cursor-model`）。`--host` が別ホストなら exit 2。」に、:94 の「検出ホスト」を「選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）」に直す。docs の文言なので自動テストは不要（`test/tooling/test-hosts-doc.sh` は見出しと信号だけを見る）。
- 確認方法: 文言レビュー。必要なら README.md:259 と同じ条件文が HOSTS.md に含まれるかを `test-hosts-doc.sh` に追加する。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001〜AC-004 の拒否4通り、既存ファイル不変、空文字削除の拒否、provider/model/thinking の note 回帰、全スイートを unit テストで固定している。`bash test/ichy-setup/test-ichy-models.sh` は OK。
- 追加すべき自動テスト: なし。R-001 のとおり ASK Q-004 が `--host` 明示の通過ケースを対象外にしている。R-002 は文言のみで、自動テストで固定するほどの挙動差ではない。
- 自動化できない残余と理由: なし（exit code、stderr、設定ファイルの内容で判定できる）。bash 3.2 実機と macOS の `cmp` は CI / 開発環境依存で、今回の環境では未確認。
- 手動で確認する場合の手順: 不要。参考として `ICHY_SETUP_HOST=pi ... set implementer --cursor-model x --host cursor` が exit 0 で `[cursor]` に書くことは確認済みだが、ASK Q-004 により自動テストの対象外。
- 合格条件: `bash test/ichy-setup/test-ichy-models.sh` が OK、`bash test/tooling/test-hosts-doc.sh` と `bash test/tooling/test-skill-host-drift.sh` が OK、`bash scripts/verify.sh` は `ICHY_MODE_SUBAGENT=1` の dispatch テスト以外が OK。

## 良い点

- 拒否判定を書き込み・読み込みより前に置き、`die`（exit 2）で止めているため、NFR-001（ファイルを作らない・変更しない）を満たす。
- `--cursor-model` / `--claude-model` の両方と同じメッセージ形式で拒否し、`--host <そのホスト>` という復旧手段を stderr で示している。
- 既存テストの `--cursor-model` / `--claude-model` 呼び出しに `--host` を補い、note テストを拒否テストに置き換えている。既存ファイルが不変であることも `cmp` で確認している。
- SKILL.md / HOSTS.md / README.md の記述を新しい挙動に合わせ、`show` / `launch` の案内に矛盾がない。
- bash 3.2 互換の書き方（配列・連想配列なし）を保っている。

## 未確認・前提

- 依頼文の「未コミット差分」は現存しない。レビュー開始時（2026-12-02 17:58）の変更は commit `1073367`（"wip", 17:59）に取り込まれ、その後の `2724225` / `be2807a` などで更新済み。本レビューは HEAD `be2807a` の該当箇所を対象にした（`git status --short` は clean）。
- 依頼文の SPEC パス `.pistack/2026-12-02-ichy-setup-cross-host-write-002-SPEC.md` は現存しない。`2724225` で `.pistack/sessions/` へ移動され、その後削除されている。SPEC の内容は依頼時に読んだものと依頼文に基づく。ASK は `.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md` に残っている。
- `~/.config/pistack/models.conf` は読んだだけで変更していない。`[cursor] implementer_cursor_model=composer-2.5` は残っており ASK Q-003 と整合する。ただし mtime は 2026-12-03 16:14 で、レビュー中に別プロセスが更新している可能性がある。
- bash 3.2 実機での再検証はしていない（SPEC の「検証コマンドと結果」をそのまま採用）。`bash scripts/verify.sh` の dispatch テストは `ICHY_MODE_SUBAGENT=1` により exit 4 で、SPEC の記載どおり差分とは無関係。
- `shared/hosts.md:104` の `ASK Q-003` は別セッション（ネスト禁止の tools）の履歴で、今回の変更外。pistack の ID が doc に残る形だが、経緯の記録として意図されているため指摘しない。
- `unset` が pi ホストからも他ホストの slug を消す点は、依頼の範囲外（現状維持が正）として指摘しない。

## 次のアクション

- R-001: 604-611 を削除する。残す場合は ASK Q-004 に判断の更新を追記する。
- R-002: `shared/hosts.md` の :94 と :96 を、`--host` が slug のセクションと一致するときだけ書ける旨に直す。
- SPEC 002 が削除されているため、このセッションの記録は ASK への追記で残す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 / R-001 / fixed

- 何をしたか: ASK Q-004（exit 2 のテストだけ足す。`--host` 明示の通過ケースはテストしない）に従い、空文字削除の `--host cursor` 通過 assert を削除した。拒否（既存ファイル不変、空文字は exit 2）は残した。通過経路は既存の `--host` 付き呼び出しのまま。
- 検証: `bash test/ichy-setup/test-ichy-models.sh` は `test-ichy-models: OK`。`grep -n 'assert_status 0.*--host cursor' test/ichy-setup/test-ichy-models.sh` は空。
- 触ったファイル: `test/ichy-setup/test-ichy-models.sh`

### 2026-12-03 / R-002 / fixed

- 何をしたか: `shared/hosts.md` の exit 2 の条件を、検出ホストではなく選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）に直した。書けるのは slug のセクションと同じホストを `--host` で明示したときだけ（例: `--host cursor` + `--cursor-model`）。`--host` が別ホストなら exit 2。行数は変えていない（:104 の履歴引用は元の行）。
- 検証: 文言を目視。`bash test/tooling/test-hosts-doc.sh` は `test-hosts-doc: OK`。`bash test/tooling/test-skill-host-drift.sh` は `test-skill-host-drift: OK`。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`）。このプロセスは `ICHY_MODE_SUBAGENT=1` のため、付けたままだと dispatch のネスト拒否（exit 4）でスイートが止まる。確認方法の3スクリプトは変数を付けたまま exit 0。
- 触ったファイル: `shared/hosts.md`（各スキルの `HOSTS.md` はこれへの symlink）

### 2026-12-03 追加発見

- `skills/ichy-setup/SKILL.md` は exit 2 の条件をまだ「検出ホスト」と書く（明示の仕方は HOSTS.md に委譲）。今回の指摘箇所ではないので未変更。次のレビューに回す。
