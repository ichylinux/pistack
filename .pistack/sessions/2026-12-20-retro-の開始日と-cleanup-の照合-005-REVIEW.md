---
title: "RETRO の開始日と cleanup の照合"
number: 005
date: 2026-12-20
reviewer: "agent"
target: "SPEC 004 と実装差分（skills/ichy-retrospective・skills/ichy-cleanup・対応テスト）"
scope: "SPEC 004 の FR / NFR / AC に対する実装の検証（new-retro-file.sh / list-retro-targets.sh / fix-retro-start-date.sh / cleanup-reviews.sh / 両 SKILL.md / 5 テスト）"
severity: { critical: 0, high: 0, medium: 3 }
status: superseded
supersedes: []
---

# REVIEW: RETRO の開始日と cleanup の照合

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-004-SPEC.md`（status: implemented）と、`skills/ichy-retrospective/{SKILL.md,scripts/new-retro-file.sh,scripts/list-retro-targets.sh,scripts/fix-retro-start-date.sh}`、`skills/ichy-cleanup/{SKILL.md,scripts/cleanup-reviews.sh}`、`test/ichy-retrospective/{test-new-retro-file.sh,test-list-retro-targets.sh,test-skill-doc.sh,test-fix-retro-start-date.sh}`、`test/ichy-cleanup/test-cleanup-reviews.sh` の差分。
- 範囲外: 別セッション `pdm基準の開始時スナップショット` の未コミット変更（`shared/hosts.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/pdm-baseline.sh`、`skills/ichy-setup/*`、`test/ichy-mode/*`、`test/ichy-setup/*`、`.pistack/sessions/2026-12-20-pdm基準の開始時スナップショット-*`、同 RETRO）。レビューしていない。
- 参照した根拠: 上の差分の全体、`fix-retro-start-date.sh` の全文、`cleanup-reviews.sh:240-330, 380-545, 600-780`、`claim.sh` の `claim_classify`、REVIEW 003 の対応ログ。
- 実行した検証: `test/ichy-retrospective/test-*.sh` と `test/ichy-cleanup/test-*.sh` を個別実行（全 OK）。`env -u ICHY_MODE_* bash scripts/verify.sh` → exit 0（`verify: all checks passed`）。`env -u ICHY_MODE_* bash scripts/verify-bash32.sh`（docker）→ exit 0。AC-016 は満たされる（実装メモの「未確認」は子エージェントの環境変数が原因だった）。/tmp で境界の再現実験（下の各指摘の確認方法）。

## 要約

判定: 要修正（medium 3件）。FR / AC の大半は実装・テスト済みで、verify.sh / verify-bash32.sh も通る。
残るのは、FR-009 の busy 除外が ASK だけのセッションで効かないこと、FR-006 の本文の重複除去が種類をまたがないこと、AC-011 などのテストが欠けていること。

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium の3段だけ（low / info は書かない）。
指摘にするのは、入力や状態 → 誤った結果・クラッシュ・規約違反の具体的な失敗シナリオを示せるものだけ。
「こうした方が良い」だけのものは書かない。失敗シナリオは必須で、空にしない。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
再レビューの指摘は分類（回帰（fix 由来） / 新規（fix と無関係））を書き、回帰は状態 regression にする。初回は分類を書かない。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 分類: （再レビューのみ: 回帰（fix 由来） / 新規（fix と無関係））
- 前回: （再レビューのみ: 前回レポートで同じ欠陥の R-###。別の欠陥には書かない）
- 場所: path/to/file:123
- 問題:
- 失敗シナリオ: （入力や状態 → 誤った結果 / クラッシュ / 規約違反）
- 根拠:
- 修正案:
- 確認方法:
- 状態: fixed
-->

### R-001 [medium] FR-006: 開始日が同じになった「セッション開始日」と「追記したセッションの開始日」の行が両方残る
- 観点: correctness
- 場所: skills/ichy-retrospective/scripts/fix-retro-start-date.sh:485-494
- 問題: 本文の重複除去のキーが `kind SUBSEP 日付` で、`- セッション開始日:`（kind a）と `- 追記したセッションの開始日:`（kind b）を別のものとして数える。FR-006 は「置き換えの結果、同じ節の中で開始日が同じになった行は、最初の1行だけを残す」で、種類を区別しない。
- 失敗シナリオ: `sessions` が `x/2026-12-13/4` と `x/2026-12-13/5`（開始ファイル 004 を消した後に追記された旧 RETRO）で、本文に `- セッション開始日: 2026-12-13` と `- 追記したセッションの開始日: 2026-12-13` がある RETRO を `--distilled` で直すと、`sessions` は `x/2026-12-12/2` の1件になるのに、本文は `- セッション開始日: 2026-12-12` と `- 追記したセッションの開始日: 2026-12-12` の2行が残る。RETRO は「同じ日に始まった別セッションを追記した」と記録し、`sessions`（1件）と食い違う。/tmp で再現した（`fix: x: 2026-12-13 -> 2026-12-12` の後に2行とも残る）。
- 根拠: fix-retro-start-date.sh:486 `kind = (t ~ /^- セッション開始日/) ? "a" : "b"`、:491-492 `if ((kind SUBSEP S) in seenk) continue`。SPEC FR-006「本文」の項、AC-007(b)。テストの AC-007 は追記行どうしの重複（kind b どうし）しか見ていない（test-fix-retro-start-date.sh:163-194）。
- 修正案: 重複のキーを日付だけにする（`seen[S]`）。置き換えた行の日付がすでに同じ節の中で出ていれば落とす。動かさない行も `seen[d] = 1` に入れる。
- 確認方法: test-fix-retro-start-date.sh に、上の形の RETRO（`sessions` が 12-13/4 と 12-13/5、本文に開始日と追記行が 12-13）を足し、修正後の本文に `- セッション開始日: 2026-12-12` が1行あり、`追記したセッションの開始日: 2026-12-12` が0行であることを確かめる。
- 状態: fixed

### R-002 [medium] FR-009: 全ファイルが SKIP [busy] の ASK だけのセッションにも `fix:` 行を出す
- 観点: correctness
- 場所: skills/ichy-cleanup/scripts/cleanup-reviews.sh:732-746
- 問題: ASK だけのセッションでは、`retro_gate` を ASK ごとの `skip_if_held` より前に slug 単位で呼ぶ。`retro_gate` は mismatch のときに `mismatch_info` に slug を登録するので、すべての ASK が `SKIP [busy]` になっても `fix:` 行が出る。SPEC / REVIEW のセッションでは、`skip_if_held` が先に `continue` するので出ない。
- 失敗シナリオ: `2025-03-01-aa-001-ASK.md`・`2025-03-05-aa-002-ASK.md`（done）、RETRO `session_date: 2025-03-05`、別ホストの生きた claim `aa.claim` がある状態で `cleanup-reviews.sh` を実行すると、2行とも `SKIP [busy]` なのに `fix: aa: RETRO start date 2025-03-05 -> 2025-03-01: bash .../fix-retro-start-date.sh .../2025-03-01-aa-001-ASK.md` が出る。FR-009「全ファイルが `SKIP [busy]` の slug には出さない」に反し、PdM が他の実行が保持中のセッションの RETRO を直しに行く（retro 側は claim を見ない）。/tmp で再現した。
- 根拠: cleanup-reviews.sh:733-736（`retro_gate "$ask_only_slug"` が先）、:744（`skip_if_held` が後）、:523-545（`retro_gate` が `mismatch_info` に足す）。SPEC FR-009 の「出す位置」の項。
- 修正案: ASK だけのセッションでも、slug が held なら（`claim_classify` が held、または全 ASK が SKIP）`retro_gate` を呼ばないか、mismatch の登録を「KEEP 行を実際に出した」ときに限る（例: `retro_gate` は理由だけを返し、KEEP 行を出す箇所で `mismatch_info` に足す）。
- 確認方法: test-cleanup-reviews.sh に、上の ASK だけの mismatch と別ホストの claim の節を足し、`fix:` 行が出ないこと（SPEC / REVIEW のセッションの同じ形も）を確かめる。
- 状態: fixed

### R-003 [medium] テストケース不十分: AC-011（既存の KEEP 理由の優先）、AC-009 の porcelain 第5列、AC-008 の symlink、AC-012(e) が自動テストに無い
- 観点: tests
- 場所: test/ichy-retrospective/test-fix-retro-start-date.sh:129-161, 196-227、test/ichy-cleanup/test-cleanup-reviews.sh
- 問題: SPEC 7 節のテスト計画にある次のケースが、どのテストにも無い。(1) AC-011: mismatch の状態に未解決 REVIEW / done でない ASK / 未レビューの新しい SPEC / `--keep-latest` / `--keep-superseded` を足したとき従来の理由になること。(2) AC-009: `--porcelain` の stdout の各 `KEEP` 行の第5列が mismatch の理由に一致すること（現状は stdout に `fix:` が無いことだけを見る）。(3) AC-008: symlink（`retrospecives`・候補の RETRO）で exit 1 かつ不変。(4) AC-012(e): SPEC / REVIEW の最大日付より後に ASK だけがある日付を記録した RETRO で `no RETRO` のまま `fix:` 行が出ないこと。(5) FR-009 の busy の除外（R-002）。
- 失敗シナリオ: `retro_gate` の呼び出しを `ASK not done` の判定より前へ動かす変更をすると、`ASK not done` で KEEP していた slug が mismatch の理由になり、`list-retro-targets.sh` の TARGET（`ASK not done` は TARGET の条件）から黙って外れるが、どのテストも落ちない。同様に、`slug_span` が ASK の日付を E に入れる変更（AC-012(e) が固定する境界）や、symlink 検査の削除も検出されない。現状の実装は /tmp で (3)(4) とも正しく動くことを確かめたが、回帰を止めるテストが無い。
- 根拠: `grep -n "AC-011\|keep-latest\|keep-superseded\|ln -s" test/ichy-retrospective/test-fix-retro-start-date.sh` が0件。test-cleanup-reviews.sh の mismatch は :1263, :1432 の2か所の文言の書き換えだけ。SPEC 7 節の AC-008 / AC-009 / AC-011 / AC-012 の行。
- 修正案: 追加する自動テスト（integration）: (1) test-fix-retro-start-date.sh の AC-009 の状態を基に、5種の既存理由を1つずつ足し、各行の理由が従来の文字列で `RETRO date mismatch` を含まないこと。(2) `--porcelain` の stdout を TAB で切り、KEEP 行の第5列が `RETRO date mismatch (retro=2026-12-13 session=2026-12-12); run fix-retro-start-date.sh` に一致すること。(3) `retrospecives` を symlink にした場合と、候補の RETRO を symlink にした場合で exit 1・`refusing symlink`・`snap` 不変。(4) SPEC/REVIEW 2025-01-01、ASK 2025-01-02、RETRO `session_date: 2025-01-02` で、理由が `no RETRO ...` で `fix:` 行が無いこと。(5) R-002 の節。自動化できない残余: なし。
- 確認方法: 追加したテストが現実装で緑、上の失敗シナリオの改変（`retro_gate` の前倒し、symlink 検査の削除）で赤になること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。AC-001〜007 / 008(a)(c)(d) / 009 / 010 / 013 / 015 / 017〜020 は integration テストで固定されている。
- 追加すべき自動テスト: R-001（本文の種類をまたぐ重複）、R-002（busy の ASK だけのセッション）、R-003 の (1)〜(4)。すべて integration。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の手順: なし。
- 合格条件: `./scripts/verify.sh` と `./scripts/verify-bash32.sh` が通り、上の追加テストが緑。

## 良い点

- `fix-retro-start-date.sh` は判定の順序（FR-007）をコメントとコードで同じ順に書き、失敗時は一時ファイルを trap で消す。`--distilled` が無ければ RETRO を変えない設計がテストで固定されている（AC-005(a), AC-017）。
- cleanup の分岐は既存の最後の `elif` を `retro_gate` に置き換えるだけで、既存の理由の優先順位を構造上保っている。

## 未確認・前提

- macOS（BSD userland）での実行は確かめていない。`fix-retro-start-date.sh:507` の `truncate` は GNU coreutils のコマンドで、最終行に改行の無い RETRO のときだけ呼ばれる。テストの `sed -i`（test-new-retro-file.sh:26）と `stat -c` も GNU 前提。verify-bash32.sh（Alpine/BusyBox）では通った。
- ADR の更新は SPEC どおり範囲外（ichy-adr が行う）。

## 次のアクション

- ichy-fix で R-001〜R-003 を直し、再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-20 / R-001 / fix-retro-start-date.sh の本文重複キーを日付だけにした（種類をまたいで1行）。test-fix-retro-start-date.sh に種類またぎのケースを追加。検証: 同テスト OK。ファイル: skills/ichy-retrospective/scripts/fix-retro-start-date.sh, test/ichy-retrospective/test-fix-retro-start-date.sh
- 2026-12-20 / R-002 / ASK だけの slug で全ファイルが SKIP [busy] のとき、retro_gate が足した mismatch_info を戻すようにした（ASK 001 の回答に従う）。test-cleanup-reviews.sh に ASK / SPEC 形の busy 節を追加。検証: 同テスト OK。ファイル: skills/ichy-cleanup/scripts/cleanup-reviews.sh, test/ichy-cleanup/test-cleanup-reviews.sh
- 2026-12-20 / R-003 / AC-011（5種の既存理由）、AC-009 porcelain 第5列、AC-008 symlink（retrospecives・候補 RETRO）、AC-012(e) のテストを追加。R-002 は上記。検証: ICHY_MODE_* を外した `scripts/verify.sh` exit 0。`verify-bash32.sh`（docker）は未実行（未確認）。ファイル: test/ichy-retrospective/test-fix-retro-start-date.sh, test/ichy-cleanup/test-cleanup-reviews.sh
