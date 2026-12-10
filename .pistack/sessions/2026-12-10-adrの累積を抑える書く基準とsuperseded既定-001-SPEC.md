---
title: "ADRの累積を抑える書く基準とsuperseded既定"
slug: "adrの累積を抑える書く基準とsuperseded既定"
number: 001
date: 2026-12-10
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ADRの累積を抑える書く基準とsuperseded既定

## 1. 目的と背景

- 解決する問題: `docs/adr` が 6日で 62 → 234 件に増え、索引 README.md だけで 240 行・65KB になった。全 234 件が `- status: accepted` で、`superseded` は 1 件も無い。覆された決定は `apply-adr.sh` が同じ ADR id をインプレースで上書きするため履歴として残らず、かつ全部 accepted なので「現在有効な決定」の一覧としても使えない。さらに、1 スクリプト内のフィクスチャ長変更のような局所的な実装判断まで ADR になり、作業ログの要約が累積している。
- なぜ今か: この速度が続くと1年で1万件規模になり、`ichy-mode` の PdM が依頼の判断に ADR を参照できなくなる。
- 参照した根拠: ユーザ発話「A + B だけど、RETROから削除する仕様は残したい」。実測は `docs/adr/README.md` の行数・`- status:` の集計・`docs/adr/*.md` の `## ADR-` 件数。

## 2. ユーザーとユースケース

- 主な利用者: `ichy-adr` を実行する人と、ADR を読む `ichy-mode` の PdM。
- 代表的なユースケース:
  1. セッション終了後、`ichy-adr` が RETRO を評価し、横断的で取り返しのつかない決定だけを ADR にする。局所的な決定は ADR にせず、RETRO ごと消す。
  2. 後の RETRO が過去の決定を覆したとき、新しい ADR を追加し、旧 ADR を `superseded` にする。索引の状態列で `accepted` を辿れば現行の規範だけが読める。
  3. 誤記の修正や補足は同じ ADR id のインプレース書き換えで行う。

## 3. スコープ

### やること

- `ichy-adr` の書く基準に「波及と後戻りの大きさ」を足す。`明確` かつ横断的な決定だけを ADR にする。`局所` の決定は ADR に書かない。
- `apply-adr.sh` に `--supersedes <ADR-id>...` を足す。新 ADR を追記し、対象 ADR の status を `superseded` に、`- superseded-by:` を足す。
- `ichy-adr` の既定を、覆したときの supersede に変える。インプレースは誤記・補足だけに限る。
- ADR に書かなかった決定（`不明確` と `局所`）は `--skipped` に渡し、評価の終わった RETRO はこれまでどおり消す。
- SKILL.md・README.md・README.en.md・テストを追随させる。

### やらないこと

- 既存 234 件の ADR を削ったり書き直したりすること（移行はしない）。
- 索引の列を増やすこと（状態列で絞れる）。
- 局所決定を別ファイルに退避すること。RETRO とともに消える。
- `--supersedes` で分割ジャンルの part を跨ぐこと（同一ファイル内に限る）。
- 閾値による自動分割・自動 supersede。
- コミットとプッシュ。

## 4. 要件

### 機能要件

- [x] FR-001: `apply-adr.sh` は `--supersedes "ADR-001 ADR-002"` を受け付け、新 ADR を追記し、各対象 ADR の `- status:` を `superseded` にし、その直後に `- superseded-by: <新 id>` を置く。
- [x] FR-002: `--supersedes` は `--adr` と同じ id を含んではならない。`--new-genre` と併用できない。対象 ADR が target ファイルに無いとき、または `- status:` 行が無いときは何も書かずに失敗する。
- [x] FR-003: 再実行しても `- superseded-by:` は重複せず、status は `superseded` のまま。
- [x] FR-004: `render-index.sh` は supersede された ADR の状態列に `superseded` を出し、行の並びと列構成は変えない。
- [x] FR-005: `ichy-adr` の SKILL.md は、ADR にする基準（横断・後戻り大・代替案あり）と、しない基準（局所）、supersede とインプレースの使い分け、`--skipped` に `不明確` と `局所` を渡すことを書く。
- [x] FR-006: `delete-retro.sh` は挙動を変えない。`--skipped` の意味の記述だけを「不明確または局所と判定して ADR に書かなかった決定」に更新する。

### 非機能要件

- [x] NFR-001: bash 3.2 で動く。新しい外部依存を足さない。
- [x] NFR-002: 失敗時はジャンルファイルも索引も変えない（既存の fail-closed を保つ）。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `apply-adr.sh --genre g --adr ADR-002 --supersedes ADR-001` の後、`g.md` に `## ADR-002` が1件、`## ADR-001` の `- status: superseded` と `- superseded-by: ADR-002` が1件ずつあり、索引の ADR-001 の状態が `superseded`。
- [x] AC-002: 同じ `--supersedes` を2回実行しても `- superseded-by:` は1行。
- [x] AC-003: `--adr` と `--supersedes` に同じ id を渡すと exit 2、`--new-genre` と併用すると exit 2。どちらもファイルを作らない。
- [x] AC-004: 存在しない id、`- status:` の無い節、別 part にある id を `--supersedes` に渡すと exit 1 で、ファイルと索引は前後で同一。
- [x] AC-005: `test-skill-doc.sh` が `superseded` 既定と書く基準の記述を要求し、旧文言「superseded 連鎖は既定にしない」を拒否する。
- [x] AC-006: 既存の `test-apply-adr.sh` のインプレース検査（同じ id の書き換えで `superseded` が現れない）が通り続ける。

## 6. 設計方針

- 変更するファイル / モジュール:
  - `skills/ichy-adr/scripts/apply-adr.sh`（`--supersedes`）
  - `skills/ichy-adr/SKILL.md`（基準・手順・判定表・要約）
  - `skills/ichy-adr/scripts/delete-retro.sh`（ヘルプ文言のみ）
  - `README.md` / `README.en.md`（`### ichy-adr` の説明）
  - `skills/ichy-adr/scripts/delete-retro.sh`（`--skipped` の説明文のみ。挙動は不変）
  - `test/ichy-adr/test-apply-adr.sh` / `test/ichy-adr/test-skill-doc.sh`
- 既存パターンとの整合: 引数解析は既存の while/case。失敗時は既存の `bak` / `restore_apply` に乗せる。索引は `render-index.sh` をそのまま呼ぶ。
- データ・API・権限: 新しいフィールドは `- superseded-by:` のみ。`render-index.sh` は未知フィールドを無視するので列構成は変わらない。
- 代替案と却下理由:
  - 索引に「現行のみ表示」フラグを足す案 → 索引はファイルから機械生成する契約なので、フィルタ状態を持つと再生成で消える。状態列で絞れるので不要。
  - 局所決定用の別ディレクトリ → ユーザの「RETRO からは削除する」に反する。RETRO ごと消す。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 新 ADR + `--supersedes` | 状態と `superseded-by`、索引の状態 |
| AC-002 | integration | `--supersedes` の2回実行 | `superseded-by` が1行 |
| AC-003 | integration | `--adr` と同 id / `--new-genre` 併用 | exit 2、ファイル無し |
| AC-004 | integration | 不明 id / status 無し / 別 part | exit 1、差分無し |
| AC-005 | static | `test-skill-doc.sh` | SKILL.md の記述 |
| AC-006 | integration | 既存のインプレース検査 | superseded が出ない |

- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: `docs/adr/README.md` を状態列で絞り、`accepted` だけで現行規範が読めることを目視する。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル:
  - `skills/ichy-adr/scripts/apply-adr.sh`（`--supersedes`、`mark_superseded`、`superseded_by` の検査）
  - `skills/ichy-adr/SKILL.md`（書く基準、`--supersedes` の手順、`--skipped` の意味、判定表、要約）
  - `test/ichy-adr/test-apply-adr.sh`（`--supersedes` の統合テスト 111 行）
  - `test/ichy-adr/test-skill-doc.sh`（新文言の要求と旧文言の拒否）
  - `README.md` / `README.en.md`（`### ichy-adr` の説明）
  - `skills/ichy-adr/scripts/delete-retro.sh`（`--skipped` の説明文のみ。挙動は不変）
- 検証コマンドと結果:
  - `bash scripts/verify.sh` — all checks passed（66 個の OK。`test/ichy-adr/*` 6 本を含む）
  - `bash test/ichy-adr/test-apply-adr.sh` — OK
  - `bash test/ichy-adr/test-delete-retro.sh` — OK（RETRO 削除の仕様は無変更）
- 残課題:
  - 既存 234 件の ADR は移行しない。全部 `accepted` のままで、`局所` 相当も残る。遡って整理するかは別の判断。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-10 | 001 | 初版 |
| 2026-12-10 | 001 | 実装完了（`--supersedes`、書く基準、テスト、README） |
