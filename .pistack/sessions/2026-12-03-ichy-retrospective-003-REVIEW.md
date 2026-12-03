---
title: "ichy-retrospective"
number: 003
date: 2026-12-03
reviewer: "agent"
target: "SPEC .pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md と未コミット差分（追跡外ファイルを含む）"
scope: "skills/ichy-retrospective、skills/ichy-cleanup、skills/ichy-mode、skills/ichy-ask、shared/hosts.md、README.md、agents、.cursor/agents、test/ichy-retrospective、test/ichy-cleanup、test/ichy-mode、test/tooling"
severity: { critical: 0, high: 1, medium: 3, low: 2, info: 0 }
status: fixed
supersedes: []
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: `2026-12-03-ichy-retrospective-002-SPEC.md`（status: implemented）と、`git status --short` / `git diff` / `git diff --cached` の未コミット差分。新規は `??` のファイルを直接読んだ。ASK `2026-12-03-ichy-retrospective-001-ASK.md`（Q-001〜Q-009、status: done）を判断の正とした。
- 範囲外: RETRO 本文の蒸留品質（生成テンプレートの節・必須項目だけを見た）。ADR 生成。`./scripts/verify.sh` の全件再実行（個別テストで独立に確認した）。bash 3.2 実機（docker）での実行。
- 参照した根拠: 上記 SPEC / ASK、差分全部、`skills/ichy-cleanup/scripts/session-classify.sh`、`skills/ichy-review/scripts/new-review-file.sh`、`test/tooling/test-session-layout.sh`、各新規テスト。再現は `/tmp` の使い捨てディレクトリで行った。

## 要約

- 主要な設計（5分類、`.pistack/retrospecives/`、削除しない、cleanup が ASK を同時削除、retro → cleanup）は ASK の確定事項と一致している。
- ただし差分に、SPEC と実装メモが説明しない追跡済み ASK の削除が混ざっている（R-001）。
- `new-retro-file.sh` のパス検証が既存 writer より弱く、symlink と `.pistack/` 外への書き込みを止めない（R-002 / R-003）。同日 slug 再利用時の `--force` 上書きも未防備（R-004）。
- 判定: 要修正（R-001 の確認・復元が必須。R-002〜R-004 は次の作業単位で修正）。

## 指摘事項

### R-001 [high] 追跡済み ASK の範囲外削除が差分に混ざっている
- 観点: consistency
- 場所: `.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md`（`git diff --cached` で 93 行削除）
- 問題: SPEC の「やらないこと」と実装メモの変更ファイル一覧のどちらにも無い削除が stage されている。削除されたのは ASK だけで SPEC / REVIEW を持たないセッションであり、新しい cleanup でも削除対象にならない（ASK だけの slug は探索しない）。作業ツリーからも実体が消えており、完了済みの知識が RETRO なしで失われる。
- 根拠: `git status --short` の `D `、`git diff --cached --stat`、SPEC §3「やらないこと（ASK のみのセッションの削除）」と §9 実装メモ、`skills/ichy-cleanup/scripts/cleanup-reviews.sh:209-233`（ASK は SPEC/REVIEW がある slug のときだけ拾う）、`skills/ichy-cleanup/SKILL.md` の「やらないこと」。
- 修正案: 意図した削除なら、この機能とは別コミットに分離し、削除理由を SPEC かセッションに残す。意図しないなら `git restore --staged --worktree .pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md` で復元する。
- 確認方法: `git diff --cached --stat` にこのファイルが出ない、または削除理由が記録されていること。
- 状態: fixed

### R-002 [medium] new-retro-file.sh が symlink の .pistack / sessions を拒否しない
- 観点: security
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:73`, `:120-152`
- 問題: `session_dir` を `cd "$(dirname "$target")" && pwd`（論理パス）で決め、`.pistack` と `sessions` の symlink を検査しない。`.pistack` が symlink だと `.pistack/retrospecives/...` はリンク先に作られる。既存の書き込みスクリプト `new-review-file.sh:47-72` は両方を拒否しており、NFR-003「書き込みスクリプトは symlink を拒否する」と流儀に反する。テストも `retrospecives` の symlink しか見ていない。
- 根拠: 再現（`/tmp` で `.pistack -> /tmp/secret`、`secret/sessions/2025-01-01-leak-001-SPEC.md` を用意し `new-retro-file.sh .pistack/sessions/...` → `/tmp/secret/retrospecives/2025-01-01-leak-RETRO.md` が作られた）。`new-retro-file.sh:124-131` は `retro_dir` / `retro` の symlink だけを見る。`test/tooling/test-session-layout.sh:114-138` が既存 writer に要求している契約。
- 修正案: 書き込み前に `[[ -L "$session_parent" ]]` と `[[ -L "$session_dir" ]]` を検査して `refusing symlink: <path>` で exit 1 にする（`new-review-file.sh` と同じ文言）。`pwd -P` で実パスを解決してから `.pistack/sessions` 配下かを再確認する。
- 確認方法: `.pistack` symlink / `.pistack/sessions` symlink の両方で exit 1 になり、リンク先に RETRO ができないことを自動テストで固定する。
- 状態: fixed

### R-003 [medium] 任意のセッションパスで .pistack/ の外へ RETRO を書く
- 観点: security
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:120-122`
- 問題: `retro_dir` は「渡されたセッションファイルの親ディレクトリの兄弟 `retrospecives`」で、`.pistack/sessions` 配下かを検査しない。SKILL.md:54 は保存先を `<cwd>/.pistack/retrospecives/` と明記しており、実装はその宣言より広い場所へ書ける。`--force` なら `.pistack/` 外の同名 RETRO も上書きしうる。
- 根拠: 再現（`/tmp/rt3/sessions/2025-01-01-x-001-SPEC.md` → `/tmp/rt3/retrospecives/...`、`/tmp/rt3/other/2025-01-01-y-001-SPEC.md` → `/tmp/rt3/retrospecives/...`）。SKILL.md:54 と AC-002 の `<parent>/retrospecives` の読み方が一致していない。
- 修正案: `session_dir` の basename が `sessions`、その親の basename が `.pistack` でなければ exit 1（`not under .pistack/sessions`）。`--dir` のような明示指定を許すなら SKILL に書き、保存先の宣言と実装を一致させる。
- 確認方法: `.pistack/` 外のパスを渡すと exit 1 になり、その場所にディレクトリもファイルも作られないことを自動テストで固定する。
- 状態: fixed

### R-004 [medium] 同じ slug・同じ開始日の別セッションで RETRO が衝突し、--force が上書きする
- 観点: edge-cases
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:120-137`
- 問題: RETRO 名は `<session-date>-<slug>-RETRO.md` だけで、`NNN` を含まない。cleanup 後に同じ slug を同じ日に再利用すると同じパスになる。既定では既存 RETRO を skip するため新しいセッションの蒸留が保存されず、`--force` では前のセッションの RETRO を上書きする。FR-004 は「別の日付で始まった同 slug」だけを守ると書いているが、重点観点3は同一日付の衝突も問うている。
- 根拠: 再現（セッション A の RETRO を作成 → セッションファイルを削除 → 同日に同じ slug のセッション B を作成 → 既定は `skip (exists)`、`--force` で A の本文が B に置き換わり A の追記が消えた）。
- 修正案: 既存 RETRO の frontmatter `sources` と現在のセッションのファイル集合が交差しないときは、`--force` でも上書きを拒否して `skip (other session): <path>` を stderr に出す。または衝突時だけ `NNN` か連番を付ける。通常時の命名（AC-002）は変えない。
- 確認方法: 同日 slug 再利用の fixture で、既定 skip・`--force` 拒否（または別名保存）を自動テストで固定する。
- 状態: fixed

### R-005 [low] TARGET と new-retro-file の「最小 NNN」の範囲が一致しない
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:67-80` / `skills/ichy-retrospective/scripts/new-retro-file.sh:80-114`
- 問題: `list-retro-targets.sh` は SPEC / REVIEW だけで TARGET（最小 NNN）を選び、`new-retro-file.sh` は SPEC / REVIEW / ASK を含めて `session_date` と `title` を決める。序盤ゲートの ASK が 001、SPEC が 002 という通常ケースでは、TARGET は SPEC を指すのに RETRO は ASK の日付・title で命名される。`list-retro-targets.sh:8` の「the lowest NNN file of a deletable session」という説明と実際が食い違う。
- 根拠: 再現（ASK `2025-01-01-x-001-ASK.md`、SPEC `2025-02-02-x-002-SPEC.md`、REVIEW `2025-02-02-x-003-REVIEW.md` → TARGET は SPEC、`new-retro-file.sh` の出力は `2025-01-01-x-RETRO.md`、`title` は ASK のもの）。
- 修正案: 「セッション開始日」のファイル集合を両スクリプトで共有する。ASK を含めるなら `list-retro-targets.sh` の TARGET の選び方とコメントを合わせ、含めないなら `new-retro-file.sh` の `first` から ASK を外す（title は SPEC / REVIEW から取る）。
- 確認方法: ASK が最古 NNN の fixture で、TARGET の日付と RETRO 名の日付が一致する（または仕様どおりの差を明示する）ことをテストする。
- 状態: fixed

### R-006 [low] テストケース不十分: FR-008 の内容とパス安全・同日衝突が未テスト
- 観点: tests
- 場所: `test/tooling/test-hosts-doc.sh:137-152`、`test/ichy-retrospective/test-new-retro-file.sh:91-140`、`test/ichy-retrospective/test-list-retro-targets.sh:37-53`
- 問題: AC-008 は `shared/hosts.md` の `retro` 行と `ichy-retrospective` ワーカーを要求するが、テストはスキル数 8 しか見ておらず、行を消しても通る。`new-retro-file.sh` は `retrospecives` の symlink だけを検査し、`.pistack` / `sessions` の symlink、`.pistack/` 外のパス、同日 slug 再利用の `--force`、ASK が最古 NNN のケースが未テスト。実装の写経ではなく異常系が抜けている。
- 根拠: 上記テストの assertion 範囲。R-002〜R-005 の再現ケースはすべて自動化できる。
- 追加する自動テスト:
  - integration `test/tooling/test-hosts-doc.sh`: `shared/hosts.md` に `| `retro` | `reviewer` | `ichy-retrospective` |` と subagent_type 表の `ichy-retrospective` が含まれることを assert。
  - integration `test/ichy-retrospective/test-new-retro-file.sh`: `.pistack` symlink → exit 1、`.pistack/sessions` symlink → exit 1、`.pistack/` 外パス → exit 1、同日 slug 再利用 → 既定 skip / `--force` で前 RETRO が不変。
  - integration `test/ichy-retrospective/test-list-retro-targets.sh`: ASK 001 + SPEC 002 の fixture で TARGET と RETRO 名の日付の関係を固定。
- 自動化できない残余と理由: RETRO 本文の蒸留品質（何を決定・学びとして拾うか）は主観で、テンプレートの節と必須項目の存在しか機械判定できない。
- 手動で確認する場合の手順: 実際の 1 セッションで RETRO を読み、各 `D-###` が「背景・決定・理由・影響」で ADR に切り出せるか、ASK の Q&A と矛盾しないかを目視する。合否は「セッションに無い理由を足していない」「未確定（暫定 / 未回答）を確定として書いていない」。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`test/ichy-retrospective/` の 2 本、`test/ichy-cleanup/test-cleanup-reviews.sh` の ASK 追加分、`test/ichy-mode/test-dispatch.sh` / `test-session-cleanup.sh`、`test/tooling/test-hosts-doc.sh` を実行し、すべて OK。cleanup の ASK 異常系（未解決・SPEC のみ・keep フラグ・tracked・misnamed・ASK-only・明示パス）は十分。
- 追加すべき自動テスト: R-006 の 3 層（すべて integration / unit、対象はスクリプトと docs）。特にパス検証（symlink / 外部パス）と同日 slug 衝突は今回の実装で未防備なので、修正と同時に追加する。
- 自動化できない残余と理由: 蒸留の取捨（決定として拾うか、学びの粒度）は主観で、RETRO 本文の品質は自動判定できない。テンプレートの節・必須項目の存在だけを機械検証する。
- 手動で確認する場合の手順: 生成した RETRO を 1 件読み、`D-###` が ADR に切り出せる形か、ASK の未確定を確定として書いていないかを確認する（上記「合格条件」）。
- 合格条件: R-006 の追加テストが green、`./scripts/verify.sh` が green、RETRO に 5 分類と必須項目が入り、セッションに無い理由が無いこと。

## 良い点

- 判定を `cleanup-reviews.sh` の `session_block` に集約し、`list-retro-targets.sh` は dry-run の `DELETE` 行を読むだけで、削除条件を二重実装していない。
- ASK の扱いが安全側: 未解決セッションでは `KEEP [ASK]`、ASK だけの slug は探索しない、明示パスは従来どおり `not a report name`、git 管理下は `--allow-tracked` のときだけ削除。
- `--keep-latest` / `--keep-superseded` で ASK を残さない判断と、その理由（ASK だけ孤児にしない）がコメント・SKILL・README で一貫している。
- `dispatch.sh` の `retro` → `ichy-retrospective` / `reviewer`、`--title` 必須、ネスト拒否が既存の仕組みのまま動く。`test/ichy-mode/test-dispatch.sh` に retro の dry-run と title なし exit 2 が追加されている。
- `shared/hosts.md` / `agents/ichy-retrospective.md` / `.cursor/agents` / README / スキル数の更新が同時に行われ、`test-hosts-doc.sh` / `test-claude-agents.sh` / `test-link.sh` / `test-skill-host-drift.sh` の期待値も追随している。
- SKILL.md が ASK の Q-001〜Q-009（保存先の綴り、5分類、ADR に切り出せる決定、対象の決め方、スキップと `--force`、削除しない）に対応している。

## 未確認・前提

- `./scripts/verify.sh` の全件は再実行していない。個別に `test/ichy-retrospective/*`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-dispatch.sh`（`ICHY_MODE_SUBAGENT` を外して実行）、`test/ichy-mode/test-session-cleanup.sh`、`test/tooling/test-hosts-doc.sh` を実行し OK を確認した。
- bash 3.2 実機（`verify-bash32.sh` の docker）は未実行。`bash -n` と構文目視で、bash 4+ のパラメータ展開・連想配列・`mapfile` が無いことは確認した。
- RETRO 本文の蒸留品質は未評価（テンプレートの生成まで）。
- `.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md` の削除意図は不明（R-001）。
- `git diff --cached` の変更はこの削除 1 件だけで、他は未ステージであることを確認した。

## 次のアクション

1. R-001: 追跡済み ASK の削除を復元するか、意図した削除として別コミットに分離し理由を残す。
2. R-002 / R-003: `new-retro-file.sh` に `.pistack` / `sessions` の symlink 拒否と `.pistack/sessions` 配下チェックを追加する。
3. R-004: 既存 RETRO の `sources` を見て別セッションの `--force` 上書きを拒否する。
4. R-005: セッション開始日のファイル集合を両スクリプトで揃える。
5. R-006: 上記の異常系テストを追加し、`./scripts/verify.sh` を通す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001

- 何をしたか: `git checkout HEAD -- .pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md` で作業ツリーと index を復元した。削除の原因（推定）と再発防止を SPEC §9「レビュー対応」に記録した。
- 検証: `git status --short .pistack` から `D ` が消え、`git diff --cached --stat` が空。`./scripts/verify.sh` の実行前後で `git status --short .pistack` が同一（未追跡の本セッション 3 件のみ）。
- 触ったファイル: `.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md`（復元）、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`（§9 追記）

### 2026-12-03 R-002

- 何をしたか: `new-retro-file.sh` に `.pistack` / `.pistack/sessions` の symlink 検査を追加（`refusing symlink: <path>`、exit 1）。論理パスと `pwd -P` の両方で `.pistack/sessions` 配下を確認。SKILL.md の保存先の記述も合わせた。
- 検証: `bash test/ichy-retrospective/test-new-retro-file.sh` に `.pistack` symlink / `sessions` symlink のケースを追加し OK。リンク先に RETRO ができないことも assert。`./scripts/verify.sh` OK。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`

### 2026-12-03 R-003

- 何をしたか: `new-retro-file.sh` がセッションの親の basename `.pistack` と session dir の basename `sessions` を要求し、外は `not under .pistack/sessions` で exit 1。書き込みもディレクトリ作成もしない。
- 検証: `.pistack/` 外のパスを渡すテストを追加し、exit 1・`retrospecives` が作られないことを assert して OK。`./scripts/verify.sh` OK。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`

### 2026-12-03 R-004

- 何をしたか: RETRO の frontmatter に `fingerprint`（セッション最小 NNN ファイルの内容ハッシュ）を追加。既存 RETRO の fingerprint と違うときは別セッションとして既定 `skip (other session): <path>`、`--force` でも `refusing to overwrite another session: <path>` で exit 1。fingerprint の無い既存 RETRO は `sources` の交差で判定する。同じセッションの再蒸留では従来どおり `skip (exists)` / `--force` 上書き。
- 検証: 同日・同 slug で同じ採番を再利用する fixture（A の内容と B の内容を差し替え）で、既定 skip が A を残し、`--force` が exit 1 で A を残すことを assert。同じ content の再蒸留は `--force` で上書きできることも assert。`bash test/ichy-retrospective/test-new-retro-file.sh` OK、`./scripts/verify.sh` OK。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`

### 2026-12-03 追加発見

- R-004 で RETRO の frontmatter に `fingerprint` を追加した（テンプレートの変更）。AC-002 の命名は変えていない。R-005（TARGET と RETRO 名の NNN の範囲）は範囲外のまま open。

### 2026-12-03 R-005

- 何をしたか: セッション開始日・タイトル・`session_id` の NNN を SPEC / REVIEW の最小 NNN に揃えた。ASK は sources に残し、TARGET にはしない。ASK がより小さい NNN でも TARGET の日付と RETRO 名の日付が一致する。判断は ASK Q-007（ASK は材料に含める）に合わせ、開始点のファイル集合は new-retro-file が受け取れる SPEC / REVIEW とした（現状維持の範囲で、TARGET を ASK パスにはしない）。
- 検証: `bash test/ichy-retrospective/test-list-retro-targets.sh` OK（ASK 001 / SPEC 002 で TARGET 日付と RETRO 名が 2025-02-02 で一致、タイトルは SPEC、ASK は source）。`bash test/ichy-retrospective/test-new-retro-file.sh` OK。`bash test/ichy-retrospective/test-skill-doc.sh` OK。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（`ICHY_MODE_SUBAGENT=1` を外した。子のネスト拒否を避けるため）。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-list-retro-targets.sh`、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`

### 2026-12-03 R-006

- 何をしたか: 指摘の自動テストを確認し、欠けていた関係の固定を追加した。`test-hosts-doc.sh` の retro 行と `subagent_type` の `ichy-retrospective`、`test-new-retro-file.sh` の `.pistack` / `sessions` symlink・`.pistack/` 外パス・同日 slug 再利用（既定 skip と `--force` で前 RETRO 不変）は差分時点で既にあった。ASK が最古 NNN のとき TARGET 日付と RETRO 名が一致することは `test-list-retro-targets.sh` に追加した。
- 検証: `bash test/tooling/test-hosts-doc.sh` OK、`bash test/ichy-retrospective/test-new-retro-file.sh` OK、`bash test/ichy-retrospective/test-list-retro-targets.sh` OK。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`。RETRO 本文の蒸留品質は自動判定せず、未確認のまま（指摘の残余どおり）。
- 触ったファイル: `test/ichy-retrospective/test-list-retro-targets.sh`（他のテストファイルは既存の断言を確認しただけ）

### 2026-12-03 追加発見

- README の ichy-retrospective は、ファイル名の日付を「最小 NNN のファイルの日付」とだけ書いており、ASK を開始点から外すことを述べていない。README は別セッションの未コミット差分を含むため、今回は変更していない。
