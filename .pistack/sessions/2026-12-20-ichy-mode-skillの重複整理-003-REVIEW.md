---
title: "ichy-mode SKILLの重複整理"
number: 003
date: 2026-12-20
reviewer: "agent"
target: "git diff main...HEAD（913e606）: skills/ichy-*/SKILL.md、test/ichy-mode/*.sh、test/ichy-setup/test-pool-docs.sh、SPEC 002"
scope: "全件（振る舞い互換、契約文の残存、ゆるめたテストの要点、verify.sh の環境要因の主張）"
severity: { critical: 0, high: 0, medium: 1 }
status: superseded
supersedes: []
---

# REVIEW: ichy-mode SKILLの重複整理

## 対象と範囲

- 対象: `git diff main...HEAD` の `skills/ichy-{mode,adr,cleanup,retrospective,review,setup}/SKILL.md`、`test/ichy-mode/test-{leave-seat,numbered-choices,pdm-self-step,session-cleanup}.sh`、`test/ichy-setup/test-pool-docs.sh`、SPEC `2026-12-20-ichy-mode-skillの重複整理-002-SPEC.md`
- 範囲外: なし（ASK 001 の更新はセッションの記録）
- 参照した根拠: ASK 001（Q-001〜Q-004）、`docs/adr/ichy-mode.md` ADR-008 / ADR-010、`shared/hosts.md`「難易度でプールから選ぶ」、`scripts/verify.sh`、`test/ichy-setup/test-quota-fallback.sh:495-507`

## 要約

削った文・寄せた文は、文単位の機械照合（旧版にあって新版に無い文を全件列挙）と目視で、すべて正本の節（手順の1/3/5、「ADR」、「席を外せる一言」、「未完了セッション」、「サブエージェントへのタスク文」、`HOSTS.md`、各スキルの原則・手順2）に同じ規則として残ることを確認した。スクリプト契約文も残る。
指摘は SPEC の FR-001 が実装と違う正本の位置を書いている1件（medium）だけ。
判定: 要修正（軽微。SPEC の記述修正のみ）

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
- 状態: open
-->

### R-001 [medium] SPEC FR-001 の正本の位置が実装と食い違う
- 観点: consistency
- 場所: .pistack/sessions/2026-12-20-ichy-mode-skillの重複整理-002-SPEC.md:44
- 問題: FR-001 は `振り返り` の例外（子を起動し、序盤ゲートは始めず、claim は取得しない）を「未完了セッション」の `choose` にだけ全文で書く、と定め `[x]` にしている。実装は全文を手順の1（skills/ichy-mode/SKILL.md:236）に置き、「未完了セッション」の `choose`（:412）と `busy`（:425）は「`振り返り` の例外は手順の1に従う」と指す。同じ SPEC の実装メモ（:89）と test/ichy-mode/test-numbered-choices.sh:204 は手順の1を正本としており、SPEC の中で要件と実装メモが矛盾する。
- 失敗シナリオ: このセッションを ichy-retrospective が蒸留すると、SPEC の要件（FR-001）を決定として「正本は未完了セッションの choose」と RETRO / ADR に記録しうる。後の保守者がその記録に従って例外の全文を `choose` に戻し手順の1を指す形に直すと、test-numbered-choices.sh の `require_same_line "$steps" 'busy\` でも子を起動せず'`（手順1の行に全文を要求）が落ちる。あるいは両方に全文が残り、ADR-008 が避けたドリフト源が再発する。
- 根拠: SPEC:44（FR-001）と SPEC:89（実装メモ「`振り返り` の例外の全文は手順の1」）、skills/ichy-mode/SKILL.md:236 / :412 / :425、test/ichy-mode/test-numbered-choices.sh:204-225。
- 修正案: SPEC の FR-001 を実装に合わせ、「全文は手順の1（未完了セッションを実行する項目）にだけ書き、『未完了セッション』の `choose` と `busy` は手順の1を指す」に直す。SKILL.md とテストは現状維持。
- 確認方法: SPEC の FR-001 と実装メモの正本の位置が一致すること。`LC_ALL=C.UTF-8 bash test/ichy-mode/test-numbered-choices.sh` が pass のままであること。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（doc テストは要点の語と正本の節を固定する。正本の節にある規則は has_text で残り、手順の席節参照は `require_count` 1件、原則の例の再列挙は `lacks_text` で固定）。ゆるめた箇所は、外したアサーションの文がすべて正本側（手順の3 / 5、タスク文、`HOSTS.md`）の has_text で引き続き固定されていることを確認した（例: `子はそのパスを cleanup-reviews.sh --apply に渡し、引数なしでは実行しない`、`返った RETRO の絶対パスが実在することを PdM が確認してから成功とする`、`get <role> claude_pool` は hosts.md 側）。
- 追加すべき自動テスト: なし（重複再発のテストは Q-003 で却下済み）
- 自動化できない残余と理由: 振る舞い互換（規則を消していないこと）は文の意味の照合であり、レビューで見た。
- 手動で確認する場合の手順: なし
- 合格条件: 変更した5テストと test/tooling/test-docs-pistack.sh が pass。`test-quota-fallback.sh` 以外の `test/*/test-*.sh` 85件が pass。

## 良い点

- 寄せた規則の条件は落ちていない。主な照合: 自分でやるかの判断（原則・やらないこと → 手順の3。例、ロール名、確認にしない、成果物と完了条件、代行禁止まで手順の3に残る）、ADR 乖離時の `ichy-adr`（手順5・標準パターン・やらないこと → 「ADR」の節に全条件）、ループ出口の retro / cleanup / コミット（標準パターン・未完了セッション・タスク文 → 手順の5と「セッション完了のコミット」。`振り返り` のコミットと「それ以外ではコミットしない」も残る）、retro のタスク文の「承認済みとは書かない」「`--force` は書かない」はタスク文の節に残る、席の例外は節末尾の1回に集約され「最初の子より後に起動する」の限定も保たれる、プールの列の読み方・`@` の扱い・ホストごとの渡し方は `shared/hosts.md` に全文がある。
- 他スキル: ichy-adr の横断基準は手順2（:61-62）、ichy-retrospective の禁止事項と commit-mode の `none` / `resolved` は原則（:15-23）、ichy-setup の provider / inherit 規則は1行に統合、ichy-cleanup / ichy-review の削除文は同じ節に同文が残る。

## 未確認・前提

- `scripts/verify.sh` 全体（LC_ALL=C.UTF-8）は HEAD でも main（worktree で再現）でも `test-quota-fallback: FAIL: a missing python3 exits 3 (expected 3, got 127)` で止まる。原因を確認した: テストは最小 PATH に `bash mktemp sed rm awk dirname` の symlink だけを置く（test-quota-fallback.sh:495-499）が、この環境の `rm` は `#!/bin/sh` のガードスクリプト（/root/.claude/rm-guard/.../rm）で、`sh` が PATH に無いため 127 になる。実装者の主張は妥当で、この差分とは無関係。
- verify.sh の通しの pass（AC-001）は、`rm` が実バイナリの環境での再確認が残る。

## 次のアクション

- ichy-fix で R-001（SPEC FR-001 の記述修正）。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-20 / R-001 / SPEC の FR-001 を実装に合わせ、`振り返り` の例外の全文は手順の1（未完了セッションを実行する項目）にだけ書き、「未完了セッション」の `choose` と `busy` は手順の1を指す、に直した。実装メモ（手順の1）と一致する。SKILL.md とテストは現状維持（ASK 001 に該当する Q は無く、前提どおり）。
  - 検証: `LC_ALL=C.UTF-8 bash test/ichy-mode/test-numbered-choices.sh` — `test-numbered-choices: OK`（exit 0）。
  - 触ったファイル: `.pistack/sessions/2026-12-20-ichy-mode-skillの重複整理-002-SPEC.md`
