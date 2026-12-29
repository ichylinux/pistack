---
title: "ichy-mode精度対策"
number: 002
date: 2026-12-29
reviewer: "agent"
target: /agent/repos/pistack/.pistack/sessions/2026-12-29-ichy-mode精度対策-001-SPEC.md と origin/main..HEAD
scope: 全件（SPEC、skills/ichy-mode/SKILL.md、文言を固定する test/**/test-*.sh）
severity: { critical: 0, high: 4, medium: 1 }
status: superseded
written: yes
supersedes: []
fix_model: "inherit"
---

# REVIEW: ichy-mode精度対策

## 対象と範囲

- 対象: SPEC `2026-12-29-ichy-mode精度対策-001-SPEC.md`（status: implemented）と、`origin/main..HEAD` の差分（`skills/ichy-mode/SKILL.md` と文言を固定する `test/**/test-*.sh`）。
- 範囲外: `.pistack/claims/ichy-mode精度対策.claim`（session-scope の `in` だが、制約によりコミットしない）。実装差分のパスは SKILL.md と test のみ（AC-010）。
- 参照した根拠: SPEC FR-003 / FR-004 / FR-012、origin/main の `skills/ichy-mode/SKILL.md`、`skills/ichy-fix/SKILL.md`、`skills/ichy-ask/scripts/new-ask-file.sh` と `finalize-ask.sh`、関連テスト 46 本の `./scripts/verify.sh` 結果。

## 要約

トークン上限と見出しと関連テストは満たすが、短縮で実行時の契約が落ちている。
`続き` の経路表、Issue 用 ASK の記録、回帰の再 fix の前提が origin と SPEC から欠ける。
判定: 要修正

## 指摘事項

### R-001 [high] `続き` の経路表が再開先の必要節を列挙していない
- 観点: correctness
- 場所: skills/ichy-mode/SKILL.md:278
- 問題: SPEC FR-003 は `続き` の追加節を「`## 未完了セッション`、再開先の状態が要求する節」とする。実装の経路表は `未完了セッション`、`spec-pending` 時の `仕様の委譲`、ループ時の回帰と arena だけである。同じ節の FR-004 文（L278）は、経路表に無い節の規則をその実行では適用しない、と書く。
- 失敗シナリオ: 題名の無い `続き` で `resume` が返り、同じ slug の ASK が `status: in-progress` で未回答が残る。PdM は経路表に無い `## セッショントーク` を適用せず、残りの質問を聞かずにサブエージェントを起動する。同じ経路でフェーズの ASK があるセッションが `next=retro` になっても、`## フェーズへの分割` を適用せず、SPEC が `implemented` でないまま retro と cleanup に進む。
- 根拠: SPEC `.pistack/sessions/2026-12-29-ichy-mode精度対策-001-SPEC.md:66` と `:71`。現行 `skills/ichy-mode/SKILL.md:278` と `:292`。`## 未完了セッション` は in-progress の ASK を続けると書く（L776）が、聞き方と閉じ方の正本は `## セッショントーク` である。`test/ichy-mode/test-skill-shape.sh:131-146` は節名が `## 依頼種別` のどこかにあればよく、`続き` 行の列挙は見ない。
- 修正案: `続き` 行に「再開先の状態が要求する節」を戻す。少なくとも、in-progress の ASK ならセッショントーク、起動するなら標準パターン・タスク文・モデルとホスト・席を外せる一言・委譲の一言、フェーズの ASK ならフェーズへの分割、Issue の読み出し、`resolved` ならセッション完了のコミットを、状態ごとに正とする。
- 確認方法: `## 依頼種別` の `続き` 行に、再開先が要求する節が読めること。`test-skill-shape.sh` がその行を機械判定すること。
- 状態: fixed

### R-002 [high] Issue 番号だけの ASK から回答の記録手順が落ちている
- 観点: correctness
- 場所: skills/ichy-mode/SKILL.md:130
- 問題: 質問一覧が空で Issue 番号だけを残すとき、origin は `append-ask-answer.sh` で「対応内容のコミットに refs を付ける Issue」を問い、指定番号を回答として1問記録してから閉じる、と書いていた。現行は「指定番号を1問記録し」だけである。スクリプト名も質問文も無い。
- 失敗シナリオ: `実装して #65` を受け、セッショントークの質問一覧が空になる。PdM は `new-ask-file.sh` のあと、空の Q-001 を残したまま `record` し、セッショントークの6で `finalize-ask.sh --status ready` する。`new-ask-file.sh` は未回答の Q-001 を置き、`finalize-ask.sh` は未回答が残ると ready / done を拒否する。ASK が閉じず、`判断:` に渡すパスが確定しない。手で Q-001 を埋めると、回答は `append-ask-answer.sh` で記録する契約から外れる。
- 根拠: origin/main の `skills/ichy-mode/SKILL.md:71`。現行 L130。`skills/ichy-ask/scripts/new-ask-file.sh:267-272`。`skills/ichy-ask/scripts/finalize-ask.sh:9-10` と `:158-159`。手元で新規 ASK に対し ready / done / `--check` はいずれも exit 1、unanswered Q-001。`test/ichy-mode/test-issue-refs.sh:140` はスクリプト試験で旧質問文を使うが、SKILL の文書契約（L258-269）はこの手順を見ていない。
- 修正案: origin と同じく、`append-ask-answer.sh` で質問文「対応内容のコミットに refs を付ける Issue」と指定番号を1問記録してから `record` し、閉じる、と書く。ユーザには聞かない、も残す。
- 確認方法: SKILL.md の「Issue の番号」に `append-ask-answer.sh` と質問文があること。doc テストがその2つを固定すること。
- 状態: fixed

### R-003 [high] 回帰の再 fix が前回 REVIEW のパスを前提に書かない
- 観点: correctness
- 場所: skills/ichy-mode/SKILL.md:855
- 問題: origin は回帰の再 fix のタスクで、`前提` に直前の `fix` の対応ログがある前回の REVIEW の絶対パスを書く、としていた。現行の手順2は対象、入力レポート、今回の範囲、regression の ID だけを書く。SKILL.md 全体に「前回の REVIEW」は無い。
- 失敗シナリオ: 再レビューで regression が出て `next=refix-regression` になる。PdM は最新 REVIEW だけを渡し、前回 REVIEW のパスを `前提` に書かない。`ichy-fix` は回帰の再 fix のとき、`前提` にある前回の REVIEW の対応ログを読んで前の fix が何を壊したかを確かめる。パスが無いと対応ログを読めず、前の fix が直した指摘を戻すか、回帰の原因を取り違える。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:640`。現行 L855-857。`skills/ichy-fix/SKILL.md:32`。`test/tooling/test-regression-docs.sh` は再 fix の他の文言を固定するが、この前提行は見ていない。
- 修正案: 手順2に、`前提` へ直前の `fix` の対応ログがある前回の REVIEW の絶対パスを書く、を戻す。
- 確認方法: `## 回帰の再 fix` にその前提の指示があること。doc テストが同じ意味で固定すること。
- 状態: fixed

### R-004 [high] 再 fix の記録が失敗したときの次手が落ちている
- 観点: errors
- 場所: skills/ichy-mode/SKILL.md:854
- 問題: origin は `fix-record.sh refix` が exit 0 でなければ再 fix をせず、条件を満たさないときと同じに扱う、と書いていた。現行は「exit 0 でなければ再 fix をしない」だけである。回帰の打ち切りの (2) は、`next=stop-regression` か、(1) の条件を満たさないときに arena を見る。
- 失敗シナリオ: `next=refix-regression` で見込みはあるが、`fix-record.sh refix` が exit 0 以外で終わる。条件は満たしているので (1) の「条件を満たさない」に当たらず、再 fix もしていないので `stop-regression` でもない。arena に進む指示が無く、origin では条件を満たさないときと同じく arena を見る周が、再 fix も arena もせず止まる。
- 根拠: origin/main `skills/ichy-mode/SKILL.md:639`。現行 L854。現行の回帰の打ち切り L490。
- 修正案: 記録が exit 0 以外のときは再 fix をせず、条件を満たさないときと同じに扱う、を戻す。
- 確認方法: `## 回帰の再 fix` の手順1に、記録失敗時の扱いがあること。
- 状態: fixed

### R-005 [medium] テストケース不十分: 落ちた実行契約を doc テストが固定していない
- 観点: tests
- 場所: test/ichy-mode/test-skill-shape.sh:131
- 問題: AC-008 の関連テスト 46 本は成功する。ただし R-001〜R-004 の契約は、短縮後の文言を同じ意味で固定する検査が無い。`test-skill-shape.sh` は `続き` 行の節一覧を見ない。`test-issue-refs.sh` は Issue 用 ASK の `append-ask-answer.sh` を SKILL から見ない。`test-regression-docs.sh` は前回 REVIEW の前提と、記録失敗時の扱いを見ない。
- 失敗シナリオ: 実装が `続き` 行からセッショントークを外したまま、Issue の記録手順と再 fix の前提を落としたまま、関連テストがすべて成功する。今回の欠落がそのまま通った。
- 根拠: `./scripts/verify.sh` に関連 46 本を渡して成功。`test-skill-shape.sh:131-146` は節名の存在だけ。`test-issue-refs.sh:258-269` と `test-regression-docs.sh:24-47` に当該契約は無い。
- 修正案: 追加する自動テスト（unit）: `test-skill-shape.sh` が `続き` 行に再開先の要求節があること。`test-issue-refs.sh` が SKILL に `append-ask-answer.sh` と「対応内容のコミットに refs を付ける Issue」があること。`test-regression-docs.sh` が前回 REVIEW の前提と、記録失敗時は条件を満たさないときと同じに扱うこと。期待結果は、欠けるとテストが失敗すること。
- 確認方法: 上記の文字列を SKILL から一時的に外すと、対応するテストが失敗すること。自動化できない残余: ホストが経路表どおりに節を落とさないかは、このリポジトリの自動テストでは観測しない（SPEC の残余と同じ）。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。AC-008 の関連 46 本は `./scripts/verify.sh` で成功。o200k は 44999。`description:` 以外の行は 220 トークン以下。description 行は origin と同じ。見出しは残っている。実行時に落ちた契約（R-001〜R-004）は固定されていない。
- 追加すべき自動テスト: R-005 に書いた unit の doc テスト。
- 自動化できない残余と理由: ホストが SKILL.md をどう読むか、PdM が経路表どおりに例外を落とさないかは、自動テストでは観測しない。
- 手動で確認する場合の手順: なし。受け入れは自動テストとトークン計測。
- 合格条件: R-001〜R-004 を直したあと、追加した doc テストと関連テストが成功すること。

## 良い点

- `## 依頼種別` は origin の取得とスナップショットのあと、選択肢の提示の前にある。
- 残すと書いた `##` 見出しは欠けていない。description は変えていない。
- トークンは 56029 未満かつ 45000 以下。行長上限も満たす。
- ループ出口の正本を手順の5へ寄せ、標準パターンと未完了セッションは参照にしている。関連テストはその意味で更新されている。
- 変更ファイルは SKILL.md と test に収まっている。

## 未確認・前提

- ホストが実際に SKILL.md をどう読むかは見ていない。
- 実装メモが挙げた 46 本以外の実行時スクリプト試験は、スクリプト差分が無いので回していない。
- arena の `frame` / `fanout` / `judge` / `graft` からスナップショット前置の例が消えた点は、`## PdM 基準のスナップショット` が「スナップショットを読むすべての呼び出しに前置する」と残しているので、指摘にしていない。

## 次のアクション

- R-001〜R-004 を SKILL.md に戻し、R-005 の doc テストを足す。
- 直したあと、同じタイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-29 / R-001 / `続き` 行に再開先の状態が要求する節を戻した。in-progress の ASK はセッショントーク、起動するときは標準パターン・タスク文・モデルとホスト・席を外せる一言・委譲の一言、フェーズの ASK はフェーズへの分割、Issue の読み出し、`resolved` ならセッション完了のコミット。トークン上限のため、判断用の例示と件名の例を短くした。検証: `./scripts/verify.sh` に関連 46 本を渡し成功。`test-skill-shape.sh` は `続き` 行を機械判定し、当該句を外すと失敗することを確認。o200k は 44994。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-29 / R-002 / Issue 番号だけの ASK で、`append-ask-answer.sh` と質問文「対応内容のコミットに refs を付ける Issue」、ユーザには聞かない、を戻した。検証: `test-issue-refs.sh` が `## Issue の番号` でその2つを固定し、外すと失敗することを確認。関連 46 本は成功。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-29 / R-003 / 回帰の再 fix の手順2に、`前提` へ直前の `fix` の対応ログがある前回の REVIEW の絶対パスを書く、を戻した。検証: `test-regression-docs.sh` が同じ意味で固定し、外すと失敗することを確認。関連 46 本は成功。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-29 / R-004 / `fix-record.sh refix` が exit 0 以外のとき、再 fix をせず条件を満たさないときと同じに扱う、を戻した。検証: `test-regression-docs.sh` が固定し、外すと失敗することを確認。関連 46 本は成功。触ったファイル: `skills/ichy-mode/SKILL.md`
- 2026-12-29 / R-005 / R-001〜R-004 の契約を doc テストで固定した。`test-skill-shape.sh` が `続き` 行の要求節、`test-issue-refs.sh` が Issue 節の `append-ask-answer.sh` と質問文、`test-regression-docs.sh` が前回 REVIEW の前提と記録失敗時の扱い。検証: 上記3本と関連 46 本を `./scripts/verify.sh` で実行し成功。各契約文を一時的に外すと対応テストが失敗することを確認。触ったファイル: `test/ichy-mode/test-skill-shape.sh`、`test/ichy-mode/test-issue-refs.sh`、`test/tooling/test-regression-docs.sh`
