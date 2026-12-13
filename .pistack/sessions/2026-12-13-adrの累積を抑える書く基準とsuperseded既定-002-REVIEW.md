---
title: "ADRの累積を抑える書く基準とsuperseded既定"
number: 002
date: 2026-12-13
reviewer: "agent"
target: ".pistack/sessions/2026-12-10-adrの累積を抑える書く基準とsuperseded既定-001-SPEC.md が定義する変更一式（skills/ichy-adr/scripts/apply-adr.sh、skills/ichy-adr/SKILL.md、skills/ichy-adr/scripts/delete-retro.sh、README.md、README.en.md、test/ichy-adr/）"
scope: "SPEC のやること・受け入れ基準に対する実装とテストの全件レビュー（初回）"
severity: { critical: 0, high: 2, medium: 1 }
status: superseded
supersedes: []
---

# REVIEW: ADRの累積を抑える書く基準とsuperseded既定

## 対象と範囲

- 対象: SPEC `2026-12-10-adrの累積を抑える書く基準とsuperseded既定-001-SPEC.md`（status=implemented）と実装メモのパス。コミット例 `802ffca`。`apply-adr.sh` の `--supersedes`、SKILL.md の書く基準と supersede 既定、`delete-retro.sh` の `--skipped` 文言、README / README.en、`test-apply-adr.sh` / `test-skill-doc.sh`。
- 範囲外: 既存 ADR の遡及整理（別セッション）、`render-index.sh` の列追加、コミット／プッシュ手順、他セッション（`retro-の開始日と-cleanup-の照合`）の変更。
- 参照した根拠: SPEC FR-001〜006 / AC-001〜006、上記ソースと `bash test/ichy-adr/test-apply-adr.sh`・`test-skill-doc.sh`・`test-delete-retro.sh` の実行結果（いずれも OK）。

## 要約

`apply-adr.sh --supersedes` と統合テストは AC-001〜004・006 を満たす。一方 SKILL.md の「やらないこと」が superseded 既定と矛盾し、手順7の削除条件が `局所` 導入前の「明確がすべて ADR」のまま残る。要修正。

## 指摘事項

### R-001 [high] SKILL.md「やらないこと」が superseded 既定と矛盾する
- 観点: consistency
- 場所: skills/ichy-adr/SKILL.md:176
- 問題: 「やらないこと」に「superseded 連鎖を既定で作ること」が残っている。原則（同ファイル:18）と手順4（:82）は覆したとき `--supersedes` を既定にしている。FR-005 が求める「supersede とインプレースの使い分け」が同一文書内で打ち消し合う。
- 失敗シナリオ: 実行者が原則より「やらないこと」を優先し、覆した判断をインプレースで書き換える → 旧決定が `accepted` のまま残り、索引の状態列で現行規範を辿れない（本 SPEC が解く問題の再現）。
- 根拠: skills/ichy-adr/SKILL.md:18 は「新しい ADR を足して古いものを superseded にする」、:176 は「superseded 連鎖を既定で作ること」を禁止。旧原則「superseded 連鎖は既定にしない」の言い換えが未更新。AC-005 が拒否するのは旧文言「superseded 連鎖は既定にしない」だけで、:176 は残る。
- 修正案: 「やらないこと」から superseded 既定の禁止を外す。閾値分割の禁止だけ残すか、「判断を変えずに superseded 連鎖を増やすこと」など誤用に限定した禁止に書き換える。
- 確認方法: `rg -n 'superseded 連鎖を既定' skills/ichy-adr/SKILL.md` が原則・手順と矛盾する禁止を返さないこと。`bash test/ichy-adr/test-skill-doc.sh` が通ること。
- 状態: fixed

### R-002 [high] 手順7の削除条件が「明確がすべて ADR」のままで局所決定付き RETRO を消し損ねる
- 観点: correctness
- 場所: skills/ichy-adr/SKILL.md:104
- 問題: 削除の入口が「`明確` の決定がすべて ADR へ書けたとき」のまま。手順2（:64-:66）と `--skipped`（:106）では `明確` かつ `局所` は ADR に書かず `--skipped` に渡す。横断を apply したあとに局所が残る RETRO は、入口条件を文字どおり読むと削除対象にならない。
- 失敗シナリオ: RETRO に D-001（明確・横断、apply 済）と D-002（明確・局所）がある → 実行者が「明確がすべて ADR へ書けた」を満たさないと判断し `delete-retro.sh` を呼ばない、または D-002 を `--skipped` に入れずに呼ぶ → D-002 未カバーで `kept`、評価済み RETRO が残る（FR-006 / 「ADR に書かない決定があるファイルも評価が終われば消す」に反する）。
- 根拠: skills/ichy-adr/SKILL.md:104 の条件は `明確` のみ。:65・:106・判定表:158 は局所を `--skipped` 経由で消す。丸ごと見送り（:66）以外の混在ケースを入口文が拾わない。
- 修正案: 削除条件を「手順2の評価が終わり、`明確` かつ `横断` の決定がすべて ADR へ書け、`不明確` と `局所` は `--skipped` に渡せる」など、局所を ADR 必須から外した文に直す。
- 確認方法: 上記混在ケースの手順を SKILL どおりに辿り、`delete-retro.sh --skipped "D-002"` まで到達すること。必要なら `test-skill-doc.sh` に入口文の契約を足す。
- 状態: fixed

### R-003 [medium] テストケース不十分: 「やらないこと」の旧 supersede 禁止が AC-005 をすり抜ける
- 観点: tests
- 場所: test/ichy-adr/test-skill-doc.sh:40-45
- 問題: AC-005 は旧文言「superseded 連鎖は既定にしない」の拒否と新基準の要求を書く。実装の grep はその旧句だけを見ており、同趣旨の「やらないこと」行（R-001）を検出しない。原則だけ更新して禁止が残ってもテストは緑のままになる。
- 失敗シナリオ: SKILL 原則を supersede 既定に更新し、`やらないこと` に旧禁止を残したまま push する → `test-skill-doc.sh` が OK → R-001 の矛盾が CI を通り、実行者がインプレースへ戻る欠陥が検知されない（本レビュー対象コミットで実際に起きた経路）。
- 根拠: test/ichy-adr/test-skill-doc.sh:40-42 は `superseded 連鎖は既定にしない` のみ fail。`skills/ichy-adr/SKILL.md:176` の `superseded 連鎖を既定で作ること` は未検査。AC-005 の「superseded 既定と書く基準の記述を要求」を文書全体で担保していない。
- 修正案: 追加する自動テスト（static / `test-skill-doc.sh`）: (1) `やらないこと` 節に「superseded 連鎖を既定で作ること」が無いこと、または supersede 既定と両立する文言だけを許すこと (2) 既存の旧句拒否は維持。期待結果: R-001 相当の残存で FAIL。自動化できない残余: なし。
- 確認方法: 意図的に旧「やらないこと」行を戻して `bash test/ichy-adr/test-skill-doc.sh` が FAIL すること。修正後は OK。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`test-apply-adr.sh` の `--supersedes` ブロックは AC-001〜004・006 をカバー（新規+状態/`superseded-by`、再実行で1行、同 id / `--new-genre` で exit 2、不明 id・status 無し・別 part で exit 1・差分無し、インプレースで superseded 非出現）。`test-skill-doc.sh` は横断・局所・`--supersedes` 文言と旧原則句の拒否を見るが、R-001/R-002 の残存矛盾は未検知（R-003）。
- 追加すべき自動テスト: R-003 のとおり static で「やらないこと」の旧 supersede 禁止を拒否。R-002 は可能なら入口文（`明確` かつ `横断` / `--skipped` と削除）の契約 grep。
- 自動化できない残余と理由: なし（エージェント手順の解釈ずれは SKILL 文言と static 契約で潰せる）。
- 手動で確認する場合の手順: なし（SPEC §7 の索引目視は本変更の受け入れに必須ではない）。
- 合格条件: 指摘 R-001〜R-003 を直し、`bash test/ichy-adr/test-apply-adr.sh` と `test-skill-doc.sh` が OK。

## 良い点

- `apply-adr.sh` の `--supersedes` は同一ファイル制約、同 id / `--new-genre` 拒否、status 欠如・別 part の fail-closed、再実行で `superseded-by` 非重複まで実装とテストが揃っている。
- README / README.en と `delete-retro.sh` ヘルプの「unclear or local」更新は SPEC のやることと一致する。
- インプレース経路で `superseded` が出ない既存検査が残っており、AC-006 を回帰から守っている。

## 未確認・前提

- 実リポジトリの `docs/adr` 全件に対する `--supersedes` の運用は未実施（SPEC はやらないことに移行を含む）。
- bash 3.2 実機での追加手動実行は未実施（既存 verify / テスト前提に従う）。

## 次のアクション

1. R-001: SKILL.md「やらないこと」を supersede 既定と矛盾しない文言へ直す。
2. R-002: 手順7の削除条件を `局所` / `--skipped` と整合させる。
3. R-003: `test-skill-doc.sh` に旧禁止残存の検出を足す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-13
- R-001: 「やらないこと」の「superseded 連鎖を既定で作ること」を「判断を変えずに superseded 連鎖を増やすこと」に書き換え、原則・手順4の supersede 既定と矛盾しない文言にした。触ったファイル: `skills/ichy-adr/SKILL.md`。検証: `rg -n 'superseded 連鎖を既定' skills/ichy-adr/SKILL.md` は一致なし（exit 1）。`bash test/ichy-adr/test-skill-doc.sh` → OK。
- R-002: 手順7の削除入口を「`明確` かつ `横断` がすべて ADR へ書け、`不明確` と `局所` は `--skipped` に渡せるとき」に直し、局所混在 RETRO でも削除へ到達できるようにした。触ったファイル: `skills/ichy-adr/SKILL.md`。検証: `bash test/ichy-adr/test-skill-doc.sh`（入口文の契約 grep 追加含む）→ OK。`bash test/ichy-adr/test-delete-retro.sh` → OK。
- R-003: `test-skill-doc.sh` に「superseded 連鎖を既定で作ること」残存で FAIL する検査と、R-002 入口文の `need` を追加。触ったファイル: `test/ichy-adr/test-skill-doc.sh`。検証: 旧禁止行を一時復帰 → FAIL、復元後 → OK。`bash test/ichy-adr/test-apply-adr.sh` → OK。`./scripts/verify.sh` → all checks passed。
