---
title: "ichy-retrospective"
number: 004
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-retrospective-003-REVIEW.md の R-001〜R-006 と、対応後の未コミット差分全体（追跡外ファイルを含む）"
scope: "skills/ichy-retrospective、skills/ichy-cleanup、skills/ichy-mode、skills/ichy-ask、shared/hosts.md、README.md、agents、.cursor/agents、test/ichy-retrospective、test/ichy-cleanup、test/ichy-mode、test/tooling"
severity: { critical: 0, high: 0, medium: 1, low: 3, info: 0 }
status: partial
supersedes: ["2026-12-03-ichy-retrospective-003-REVIEW.md"]
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: 前回レポート `2026-12-03-ichy-retrospective-003-REVIEW.md` の R-001〜R-006 の解消確認と、対応後の未コミット差分。SPEC `2026-12-03-ichy-retrospective-002-SPEC.md`（status: implemented、§9 にレビュー対応の追記あり）、ASK `2026-12-03-ichy-retrospective-001-ASK.md`（Q-001〜Q-009、status: done）を判断の正とした。差分は `git status --short` / `git diff` / `git diff --cached`（空）/ `git ls-files --others --exclude-standard` の全件を読み、新規ディレクトリ `skills/ichy-retrospective/` と `test/ichy-retrospective/` は追跡外なのでファイルを直接読んだ。
- 範囲外: RETRO 本文の蒸留品質（節と必須項目の存在だけを見た）。ADR 生成。`./scripts/verify.sh` の全件実行（個別テストと bash -n で独立に確認した）。bash 3.2 実機（docker）での実行。`.pistack/sessions/` の他のセッション（`2026-12-02-ichy-setup-cross-host-write-001-ASK.md` は R-001 の確認対象として読んだのみ）。
- 参照した根拠: 上記3ファイル、差分の全 15 変更ファイル + 12 追跡外ファイル、`skills/ichy-cleanup/scripts/session-classify.sh`、`test/tooling/test-session-layout.sh`。再現はすべて `/tmp` の使い捨てディレクトリで行った（実 `.pistack/` は操作していない）。

## 要約

- 前回 R-001〜R-004 の修正は差分として成立している。追跡済み ASK の削除は復元され、index の削除も残っていない。symlink / `.pistack` 外の拒否、同日 slug の `--force` 拒否も再現テスト付きで入っている。
- R-005 / R-006 は未解消（前回の fix が範囲外としたまま）。今回の修正でも埋まっていない。
- 修正で `fingerprint` による同一セッション判定が入ったが、判定材料が「最小 NNN ファイル1本の内容ハッシュ」だけで、両方向に誤判定する（R-001）。
- 判定: 要修正（R-001 は medium。次に `new-retro-file.sh` を触る作業単位で直す）。

## 前回指摘（003）の確認

| ID | 前回の指摘 | 確認結果 |
| --- | --- | --- |
| R-001 | 追跡済み ASK の削除が差分に混ざる | 解消。`git status --short .pistack` は未追跡3件のみ、`git diff --cached --stat` は空、`git ls-files .pistack` に当該 ASK が残り、`git diff HEAD -- .pistack` も空（内容の書き換えなし）。SPEC §9 に原因（推定）と再発防止（テストは `mktemp -d` のみ、実 `.pistack/` で `--apply` しない）が記録されている。`test/` 配下に実 `.pistack/` を対象にするテストが無いことを grep で確認した。 |
| R-002 | `.pistack` / `.pistack/sessions` の symlink を拒否しない | 解消。`new-retro-file.sh:84-100` が `-L` を先に見て `refusing symlink` で exit 1。論理パスと `pwd -P` の basename の両方で `/…/.pistack/sessions` を要求する。テストは `.pistack` / `sessions` / `retrospecives` の3ケースを持ち、リンク先に RETRO ができていないことまで assert している。 |
| R-003 | `.pistack/` の外へ書ける | 解消。`--dir` のような逃げ道は無く、外は `not under .pistack/sessions` で exit 1、`retrospecives` も作らない（テストで確認）。 |
| R-004 | 同日・同 slug の別セッションを `--force` が上書きする | 一部解消。別内容なら既定で `skip (other session)`、`--force` で `refusing to overwrite another session`。ただし判定が `fingerprint` 単体のため、内容が一致する別セッションでは今も上書きされる（R-001 を参照）。 |
| R-005 | TARGET と RETRO 名の「最小 NNN」が不一致 | 未解消。`list-retro-targets.sh:67` は SPEC / REVIEW だけ、`new-retro-file.sh:103` は ASK も含む（R-002）。 |
| R-006 | テストケース不十分 | 一部解消。パス安全・同日衝突の異常系は追加された。`shared/hosts.md` の `retro` 行を assert するテストは追加されていない（R-003）。 |

## 指摘事項

### R-001 [medium] fingerprint が単一ファイルの内容ハッシュで、同一セッション判定が両方向に誤る
- 観点: correctness
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:145-171`, `:182`, `:196-219`
- 問題: 同一セッションか別セッションかの判定に、セッションの最小 NNN ファイル1本の内容ハッシュ（`fingerprint`）だけを使っている。セッションは複数ファイル（ASK / SPEC / REVIEW）の集合なので、1本の内容は同一性の十分条件でも必要条件でもない。
  1. 同一セッションでも、最初の RETRO を作った後にそのファイルが編集されると（SPEC の `status` 更新、REVIEW の `状態` / 対応ログ追記など）ハッシュが変わり、`--force` の再蒸留が `refusing to overwrite another session` で exit 1 になる。SKILL.md:73 が約束する「同じセッションの再蒸留は `--force` で上書きできる」が、通常の編集を挟むと成立しない。
  2. 別セッションでも、最小 NNN のファイルの内容が同じなら同一セッションと判定され、`--force` が前のセッションの RETRO を黙って置き換える。これはまさに R-004 が防ぎたかった事故で、判定が最小 NNN 1本に縮んだぶんだけ残っている。
- 根拠: 再現1（`/tmp/fp`）: `.pistack/sessions/2025-05-05-fp-001-SPEC.md` で RETRO 作成 → 同ファイルに `status: implemented` を追記 → `--force` で `refusing to overwrite another session: …/2025-05-05-fp-RETRO.md`、exit 1。同じセッションなのに上書きできない。再現2（`/tmp/fp2`）: セッション A（ASK 001 = `ASK BODY`、SPEC 002 = `SPEC A`）で RETRO を作り `MANUAL-A` を追記 → A を削除し、同じ slug・同じ日付で ASK 001 を同一内容 `ASK BODY`、SPEC 002 を `SPEC B DIFFERENT` にしたセッション B を作成 → `--force` で exit 0、`MANUAL-A` が消えた（`grep -c MANUAL-A` が 0）。`:202` が `fingerprint` の一致だけで `same_session=1` にし、`:211-219` の拒否を通らないため。テスト側も `test/ichy-retrospective/test-new-retro-file.sh:189-206` が「別セッションは 001 の内容を変える」fixture だけを持ち、001 が同一で 002 以降が違うケースを持たない。
- 修正案: 判定材料をセッション全体に広げる。`fingerprint` を「slug + `sources` 各ファイルの basename と内容ハッシュの組（ソート済み）」のハッシュに変え、既存 RETRO の `sources` に記録された各パスの現在のハッシュと突き合わせて「現存するどれか1本でも一致すれば同一セッション」とする（編集された1本があっても他のファイルで同一と分かり、全ファイルが入れ替わった再利用は別セッションと判定できる）。互換のため、`fingerprint` が旧形式（64桁の単一ハッシュ）や無い RETRO は現行の `sources` 交差フォールバックを維持する。RETRO の frontmatter に `sources_hash`（1行1組）を足すなら、既存の `sources` と同じ書き方に揃える。
- 確認方法: (a) RETRO 作成後に最小 NNN ファイルを1行編集 → `--force` が exit 0 で上書きする、(b) 最小 NNN を同一内容のまま SPEC 以降だけ差し替えた別セッション → 既定 `skip (other session)`、`--force` は exit 1、既存 RETRO が不変、を自動テストで固定する。
- 状態: fixed

### R-002 [low] 前回 R-005 未解消: TARGET と RETRO 名の「最小 NNN」の範囲が一致しない
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:8`, `:67-80` / `skills/ichy-retrospective/scripts/new-retro-file.sh:98-119`
- 問題: `list-retro-targets.sh` の `TARGET` は SPEC / REVIEW だけで最小 NNN を選び、コメントは「the lowest NNN file of a deletable session」と書く。`new-retro-file.sh` は ASK も含めて最小 NNN を選び、そこから RETRO 名の日付と `title` を取る。序盤ゲートの ASK が 001 の通常ケースでは、PdM が渡す TARGET（SPEC）と実際にできる RETRO の日付・title がずれる。コメントと実装のどちらかが誤りで、`ASK` 行を別に持つ設計意図も読み取れない。
- 根拠: 再現（`/tmp/r5`）: `2025-01-01-x-001-ASK.md`（title `Old Ask Title`）+ `2025-02-02-x-002-SPEC.md`（title `Spec Title`）+ `2025-02-02-x-003-REVIEW.md`（fixed）で `TARGET x /…/2025-02-02-x-002-SPEC.md` を出力。そのパスを `new-retro-file.sh` に渡すと `…/retrospecives/2025-01-01-x-RETRO.md`、`title: "Old Ask Title"`、`session_date: 2025-01-01` が生成された。SKILL.md:71 は「セッション開始日（最小 `NNN` のファイルの日付）」と書くので実装側が正で、`list-retro-targets.sh:8` の説明と `TARGET` の選び方が仕様から外れている。
- 修正案: 開始日のファイル集合（SPEC / REVIEW / ASK）を両スクリプトで共有する。`list-retro-targets.sh` の `TARGET` 選択ループに `*-ASK.md` を加え、`:8` の説明を「the lowest NNN file of the session（ASK を含む）」に直す。ASK を TARGET にしない方針なら、`new-retro-file.sh` の `first` から ASK を外し、SKILL.md:71 の「セッション開始日」の定義も合わせて直す。テストは `test/ichy-retrospective/test-list-retro-targets.sh` に ASK 001 + SPEC 002 の fixture を足し、`TARGET` の日付と RETRO 名の日付が一致することを assert する。
- 確認方法: 上記 fixture で `TARGET` が `…001-ASK.md` を指し、`new-retro-file.sh` の出力名・`session_date`・`title` がその ASK と一致すること。
- 状態: open

### R-003 [low] 前回 R-006 未解消: `retro` 行の doc テストと、編集後の再蒸留が未テスト
- 観点: tests
- 場所: `test/tooling/test-hosts-doc.sh:152` / `test/ichy-retrospective/test-new-retro-file.sh:208-214`
- 問題: AC-008 は `shared/hosts.md` の `subagent_type` 表の `retro` 行とワーカー一覧の `ichy-retrospective` を要求するが、`test/tooling/test-hosts-doc.sh` の差分はスキル数 7→8 だけで、`retro` / `ichy-retrospective` の文字列は1か所も assert していない（`grep -rn retro test/tooling/` が `test-claude-agents.sh` の stem 一覧にしか当たらない）。表の行を消しても `./scripts/verify.sh` は green のままになる。加えて、R-004 の「同じセッションの再蒸留」テスト（`:208-214`）は最小 NNN ファイルの内容を完全一致で書き戻しており、`fingerprint` 仕様に適合する fixture なので、編集後の再蒸留（R-001 の失敗ケース）を検証していない。
- 根拠: 上記テストの assertion 範囲。`test/tooling/test-hosts-doc.sh` の差分は `@@ -134,7 +134,7 @@` と `@@ -149,7 +149,7 @@` の2ハンクのみ。`shared/hosts.md:61` の `| retro | reviewer | ichy-retrospective |` はどのテストからも参照されていない。
- 追加する自動テスト（integration）:
  - `test/tooling/test-hosts-doc.sh`: `shared/hosts.md` に `| \`retro\` | \`reviewer\` | \`ichy-retrospective\` |` が含まれること、`subagent_type` 行と子起動方法の段落に `ichy-retrospective` が含まれることを assert する。
  - `test/ichy-retrospective/test-new-retro-file.sh`: (a) 最小 NNN ファイルを編集した後の `--force` が上書きできる、(b) 最小 NNN は同一内容で SPEC 以降だけ差し替えた別セッションは `--force` でも不変、(c) 最小 NNN が ASK のセッションで RETRO 名の日付が ASK の日付になる、の3ケース。
- 自動化できない残余と理由: RETRO 本文の蒸留品質（何を決定・学びとして拾うか）は主観で、節と必須項目の存在しか機械判定できない。
- 手動で確認する場合の操作と合格条件: 実セッション1件で RETRO を読み、各 `D-###` が「背景・決定・理由・影響」で ADR に切り出せるか、ASK の未確定（暫定 / 未回答）を確定として書いていないかを目視する。合格は「セッションに無い理由を足していない」「未確定を確定として書いていない」。
- 状態: open

### R-004 [low] `--force` の説明が新仕様に追随しておらず、`fingerprint` が SKILL に無い
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:30`, `skills/ichy-retrospective/SKILL.md:52-73`
- 問題: usage は `--force  overwrite an existing RETRO (default: skip it)` のままで、別セッションの RETRO を上書きしない新仕様（`:212-219`）を説明していない。同様に、RETRO の frontmatter に `fingerprint` が増えたことが SKILL.md に書かれておらず、SKILL の「判定」表も `skip (other session)` の判定材料（何をもって別セッションとするか）を書いていない。RETRO を読む側・手で直す側は、このフィールドの意味（消すと `sources` 交差にフォールバックする）を知らないまま編集しうる。
- 根拠: 上記2箇所の記述。SPEC §9「レビュー対応」には `fingerprint` の説明があるが、SKILL.md と usage には無い。
- 修正案: usage を `--force  overwrite the same session's RETRO (default: skip; another session's RETRO is never overwritten)` にする。SKILL.md の「判定」表の直後に、`fingerprint`（由来セッションの識別子。無い RETRO は `sources` の交差で判定）を1行足す。
- 確認方法: `new-retro-file.sh --help` に別セッションを上書きしない旨が出ること、SKILL.md に `fingerprint` の記述があること。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 部分的。`test/ichy-retrospective/` の2本、`test/ichy-cleanup/test-cleanup-reviews.sh`（ASK 追加分を含む）、`test/ichy-mode/test-dispatch.sh` / `test-session-cleanup.sh`、`test/tooling/test-hosts-doc.sh` / `test-claude-agents.sh` / `test-link.sh` / `test-skill-host-drift.sh` / `test-docs-pistack.sh` / `test-session-layout.sh` を個別に実行し、すべて OK（`test-dispatch.sh` は `ICHY_MODE_SUBAGENT` を外して実行）。新規スクリプトは `bash -n` と bash 4+ 構文の grep で確認した。パス安全のテストは実装の写経ではないことを確かめるため、`/tmp/mut` に複製して `:84-100` の検査を削ると `a symlinked .pistack should be refused` で失敗し、`/tmp/mut2` で `same_session=1` を強制すると `other session should say skip (other session)` で失敗することを確認した（テストは実際に回帰を捕まえる）。
- 追加すべき自動テスト: R-001 の両方向（編集後の `--force` 成功 / 内容一致の別セッションで `--force` 拒否）、R-002 の TARGET と RETRO 名の一致、R-003 の `shared/hosts.md` の `retro` 行。層はすべて integration（スクリプト／doc の契約）。
- 自動化できない残余と理由: RETRO 本文の蒸留品質と、`D-###` が ADR に切り出せるかの判断は主観で、自動判定できない。テンプレートの節・必須項目・生成パスのみ機械検証する。
- 手動で確認する場合の手順: 手順は R-003 に書いた目視確認だけ。生成・スキップ・拒否の挙動は自動テストで担保するので UAT に残さない。
- 合格条件: R-001〜R-003 の追加テストが green、`./scripts/verify.sh` が green、実 `.pistack/` を対象にしたテストが増えていないこと（`git status --short .pistack` が検証前後で不変）。

## 良い点

- R-001 の復元が作業ツリーと index の両方で完了しており、`git diff HEAD -- .pistack` が空。原因（推定）と再発防止（テストは `mktemp -d` のみ、実 `.pistack/` で `--apply` しない）が SPEC §9 に残っている。
- パス検証が「論理パスでの basename」と「`pwd -P` での basename」の二重チェックになっており、`.pistack` を挟んだ symlink 経由のパス（`/tmp/link/sessions/...`）も弾ける。`refusing symlink` の文言が `new-review-file.sh` と揃っている。
- 拒否は書き込み前（`mkdir` 前）に行われ、テストが「リンク先に RETRO ができていない」ところまで assert している。異常系が実装の写経でないことを mutation で確認できた。
- cleanup の `session_block` 集約により、SPEC / REVIEW / ASK の削除理由が1か所で決まる。`--keep-latest` の「最新1件」は `newest[]` を使い続けており、ASK の追加で既存の判定が変わっていない（既存 cleanup テストが green）。
- ASK の扱いが安全側: ASK だけの slug は探索しない、未解決セッションは `KEEP [ASK] ... <- session unresolved`、明示パスは `not a report name`、git 管理下は `--allow-tracked` のときだけ。テストも「数えない・消さない・理由を出す」を個別に固定している。
- `dispatch.sh retro` / `shared/hosts.md` / `agents/ichy-retrospective.md` / `.cursor/agents` / README の更新が同時に行われ、`test-dispatch.sh`（retro の dry-run と title なし exit 2）と `test-session-cleanup.sh`（ichy-mode の retro 記述）が追随している。
- bash 3.2 互換: 追加コードに `mapfile` / 連想配列 / `${x^^}` は無く、空配列は `${#asks[@]}` とインデックスループで扱っている（`set -u` 下の `"${arr[@]}"` を避ける既存流儀どおり）。

## 未確認・前提

- `./scripts/verify.sh` の全件は再実行していない。個別テストと `bash -n`、bash 4+ 構文の grep で確認した。
- bash 3.2 実機（`verify-bash32.sh` の docker）は未実行。構文目視と grep のみ。
- RETRO 本文の蒸留品質は未評価（テンプレート生成まで）。
- R-001 の再現2件は `/tmp/fp` / `/tmp/fp2` で行い、実リポジトリの `.pistack/` は変更していない（`git status --short .pistack` は未追跡3件 + 今回の新規レポートのみ）。
- 前回レポート `…-003-REVIEW.md` は依頼どおり書き換えていない（`status: partial` のまま）。`supersedes` はこのレポート側にだけ記録した。

## 次のアクション

1. R-001: `fingerprint` をセッション全体（`sources` の各ファイルのハッシュ）に広げ、同一／別セッションの両方向のテストを足す。
2. R-002: `list-retro-targets.sh` の `TARGET` に ASK を含める（または `new-retro-file.sh` から ASK を外す）かを決め、コメント・SKILL の定義と実装を一致させる。
3. R-003: `shared/hosts.md` の `retro` 行をテストで固定し、編集後の再蒸留ケースを追加する。
4. R-004: usage と SKILL に `--force` の新仕様と `fingerprint` を書く。
5. 上記のあと `./scripts/verify.sh` を green にし、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001

- 何をしたか: `new-retro-file.sh` の同一セッション判定を、最小 NNN ファイルの内容ハッシュから、内容に依存しない識別子 `<slug>/<セッション開始日>/<最小 NNN の数値>`（RETRO frontmatter の `session_id`）に置き換えた。判定は `session_id` の一致だけを見る。`session_id` を持たない既存 RETRO（旧 `fingerprint` のみ・両方なし）は従来どおり `sources` の交差で判定する。識別子は RETRO 名（`<開始日>-<slug>-RETRO.md`）と同じ開始点（`first` / `first_date` / `first_seq`）から作るので、名前と識別子は常に対応する。`TARGET`（`list-retro-targets.sh`）の NNN の扱いは変えていない（TARGET の開始点の範囲は R-002 の範囲）。
- 検証: `test/ichy-retrospective/test-new-retro-file.sh` に (a) 最小 NNN ファイルを編集し、さらに `-002-REVIEW.md` を追加した後の `--force` が exit 0 で上書きし `session_id` が変わらないこと、(b) 最小 NNN の内容が同一でも開始番号が違う別セッションは既定 `skip (other session)`・`--force` は exit 1 で RETRO 不変、を追加（既存の「同日・同 slug の別セッション」ケースは開始番号だけを変える形に更新）。旧 `fingerprint` だけを持つ RETRO は `sources` 交差で同一／別を判定することを `/tmp` の使い捨てディレクトリで手動確認。`./scripts/verify.sh` は exit 0（`verify: all checks passed`。`ICHY_MODE_SUBAGENT=1` を外して実行。付けたままだと `dispatch` のネスト拒否で exit 4 になるのは既存の前提どおり）。実行前後で `git status --short .pistack` は不変（未追跡4件のみ）。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`test/ichy-retrospective/test-new-retro-file.sh`、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`（要件に識別子の定義を1行追加、§9 の R-004 記述を `session_id` に更新）。
- 判断との差: 判断（ASK の無いタスク文の `判断:`）に従い内容ハッシュを捨てたため、指摘の確認方法 (b) のうち「最小 NNN が同一で内容だけ差し替わった別セッション」は同じセッションと判定される（同一セッションを後から編集した場合と区別できない）。確認方法 (b) は判断が定めた形（開始番号が違えば別セッション）で実行した。
- 追加発見: 同日・同 slug・同じ開始番号で番号が振り直された別セッションは、識別子でも内容でも区別できない。区別が要るなら、セッション開始時に不変の ID をファイル名か frontmatter に持たせる必要がある（次のレビューで扱う）。
