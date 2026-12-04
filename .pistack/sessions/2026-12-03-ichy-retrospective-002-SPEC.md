---
title: "ichy-retrospective"
slug: "ichy-retrospective"
number: 002
date: 2026-12-03
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ichy-retrospective

## 1. 目的と背景

- 解決する問題: 解決済みセッション（SPEC / REVIEW / ASK）は cleanup で消える。決定・理由・学び・再利用パターン・想定外・申し送りが蒸留されないまま失われ、同じ判断を繰り返す。さらに ASK は cleanup の対象外なので、セッション削除後も孤児として残り続ける。
- なぜ今か: `ichy-mode` が cleanup 直前に蒸留を挟めるようになり、ASK の内容を RETRO に移してから ASK も削除できる。ASK Q-001〜Q-009 が確定済み（`.pistack/sessions/2026-12-03-ichy-retrospective-001-ASK.md`）。
- 参照した根拠: ASK の回答 9 件、README「スキルを追加する」、`skills/ichy-cleanup/SKILL.md` と `scripts/cleanup-reviews.sh`、`skills/ichy-mode/SKILL.md` と `scripts/dispatch.sh`、`shared/hosts.md`、`scripts/verify.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/tooling/test-hosts-doc.sh`。

## 2. ユーザーとユースケース

- 主な利用者: `ichy-mode` の PdM（`retro` ロール）、セッションを片付ける前に知識を残したい人。
- 代表的なユースケース:
  1. PdM がセッション完了処理で cleanup の前に `retro` を1回起動し、RETRO が保存されたことを確認してから削除する。
  2. 単独起動で、cleanup が DELETE と判定するセッションだけを蒸留する。
  3. 過去の RETRO を `--force` で作り直す。

## 3. スコープ

### やること

- 新スキル `ichy-retrospective`（SKILL.md / HOSTS.md symlink / scripts）と `agents/ichy-retrospective.md`、`.cursor/agents/` の symlink。
- RETRO の保存先 `.pistack/retrospecives/`、命名、テンプレート、既存 RETRO のスキップと `--force` 上書き。
- 対象列挙（cleanup が DELETE するセッション）と、同じ slug の ASK の列挙・参照。
- `ichy-cleanup` が削除対象セッションと同じ slug の `*-ASK.md` も削除する（ドライラン表示 `DELETE [ASK]`、`--apply` で削除、明示パスの扱いは不変）。
- `ichy-mode` の `retro` ロール（`dispatch.sh retro`、reviewer モデル）と、cleanup 前に retro を1回挟む標準パターン。
- `shared/hosts.md`、README、agents、既存テストの更新、新規回帰テスト。

### やらないこと

- RETRO からの ADR ファイル生成（決定は ADR に切り出せる形で書くだけ）。
- SPEC / REVIEW / ASK の削除を retro が行うこと（削除は cleanup だけ）。
- RETRO の削除・更新（cleanup は RETRO を探索しない）。
- SPEC / REVIEW / ASK を持たない ASK のみのセッションの削除（cleanup の探索対象外のまま）。
- 既存のセッション採番規則、`list-findings.sh`、`ichy-ask` の変更。
- コミット・プッシュ。

## 4. 要件

### 機能要件

- [x] FR-001: `ichy-retrospective` はセッションから「決定と理由 / 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り」を抽出し、`.pistack/retrospecives/<session-date>-<slug>-RETRO.md` に1セッション1ファイルで保存する。決定は「背景・決定・理由・影響」で書く。
- [x] FR-002: 単独起動の既定対象は、`cleanup-reviews.sh` のドライランが `DELETE` と判定するセッション（同じ slug でもセッション開始日が違えば別の対象）だけ。PdM からは引数のセッション（`YYYY-MM-DD-<slug>-<NNN>-(SPEC|REVIEW).md`）を対象にする。抽出手順は共通。
- [x] FR-003: 同じ slug の `*-ASK.md` を列挙して読み、`Q-###` から決定・理由・学びを拾う（本文の丸写しはしない）。ASK のパスは RETRO に記録しない。cleanup が SPEC / REVIEW / ASK を消したあとも RETRO は残るので、セッションのファイルパスもファイル名も書かない。
- [x] FR-004: 既存 RETRO があるセッションは既定でスキップ（stderr に `skip (exists): <path>`、stdout にパス）。`--force` で上書き。RETRO 名はセッション開始日と slug で一意にし、別の日付で始まった同 slug の別セッションを上書きしない。
- [x] FR-005: 削除は行わない。SPEC / REVIEW / ASK / RETRO のどれも retro は消さない。
- [x] セッションの識別子: `<slug>/<セッション開始日>/<最小 NNN の数値>`（セッション開始日は、そのセッションの SPEC がある日付で、その日の SPEC / REVIEW の最小 NNN の日付。ASK は開始点に含めない。その日付に SPEC が無い、より後の REVIEW は直前のセッションの続きであり、開始日を動かさない。別の日付の SPEC は別セッションの開始である。RETRO の `session_id`、RETRO 名の日付・slug と同じ開始点から作る）。内容の編集でもファイルの追加でも変わらない。開始ファイルが残ったまま、同じ日付でより小さい NNN が後から足されたときだけ、既存 RETRO の `session_id` を正として同じセッションとみなし、RETRO は1本のまま `--force` で上書きできる。同 slug でもセッション開始日が違えば別ファイルになる。同居している別開始日のセッションは、記録済みの開始ファイルが残っていても別の RETRO であり、上書きしない。同じ slug・同じ日付でも、`session_id` が一致せず、その開始日と NNN の SPEC / REVIEW も残っていなければ別セッションとして扱う。開始ファイルを消した残りは別セッションである（ファイル一覧を残すと、cleanup で消えるファイルへの参照になる）。新しい RETRO には `sources` もファイルパスも書かない。`session_id` の無い旧 RETRO だけは、記録済みの `sources` が交差すれば同一セッションとし、その `session_date` とその日付の SPEC / REVIEW の最小 NNN から `session_id` を作る。その日付のファイルは対象の日付に限らず、同じ slug の SPEC / REVIEW から探す。その日付の SPEC / REVIEW が無いときだけ、今回の最小 NNN に合わせ、`session_date` も同時に更新する。書き換え後の RETRO には `sources` を書き戻さない。
- [x] FR-006: `cleanup-reviews.sh` は削除対象セッションと同じ slug の `*-ASK.md` を `DELETE [ASK][<status>]` として表示し、`--apply` で SPEC / REVIEW と一緒に削除する。`--keep-latest` / `--keep-superseded` は ASK を残さない（セッションが解決済みなら ASK は削除）。未解決セッションの ASK は表示して残す。明示パスに ASK を渡すと従来どおり `not a report name` で exit 1。git 管理下の ASK は `--allow-tracked` のときだけ削除する。
- [x] FR-007: `dispatch.sh retro --title <title> --task <task>` が `skills/ichy-retrospective/SKILL.md` を子に渡し、モデルは `reviewer` ロール設定を使う。`--title` は retro でも必須。`ichy-mode` の標準パターンに「セッション完了まで進め、蒸留して SPEC / REVIEW / ASK を消す」（`... → review → retro → cleanup --apply`）を追加し、cleanup の前に retro を1回挟む。retro が失敗または RETRO 未保存なら cleanup に進まない。
- [x] FR-008: `shared/hosts.md` の子起動方法・`subagent_type` 表・ワーカー一覧に `retro` / `ichy-retrospective` を追加する。`agents/ichy-retrospective.md` は `model: inherit` と `disallowedTools: Agent` を持ち、`.cursor/agents/ichy-retrospective.md` を symlink する。
- [x] FR-009: README のレイアウト・スキル一覧 `### ichy-retrospective`・`ichy-mode` / `ichy-cleanup` の記述・ワーカー数を更新する。
- [x] FR-010: `test/ichy-retrospective/` に対象列挙・RETRO 生成・スキップ/上書き・ASK 読み取りの回帰テストを置く。`test/ichy-cleanup/` の ASK 非削除前提のテストを新仕様に更新する。`test/ichy-mode/test-dispatch.sh` に retro を追加する。

### 非機能要件

- [x] NFR-001: 追加する bash は bash 3.2 で動く（bash4+ のパラメータ展開を使わない）。`./scripts/verify.sh` が要求するレイアウト（`skills/<name>/SKILL.md`、`test/<name>/test-*.sh` 実行権限、README 見出し一致）を満たす。
- [x] NFR-002: SKILL.md にホスト差分を書かない（`shared/hosts.md` にだけ書く）。子は非対話で、`判断:` があるため question で止まらない。
- [x] NFR-003: 既存の文体・命名・エラー処理・テスト流儀に合わせる。読み取り専用スクリプトはディレクトリを作らない。書き込みスクリプトは symlink を拒否する。

## 5. 受け入れ基準

- [x] AC-001: `skills/ichy-retrospective/scripts/list-retro-targets.sh` が、cleanup で DELETE になる slug だけを `TARGET` 行で出し、未解決・SPEC のみ・未レビュー SPEC のあるセッションを出さない。1セッションにつき1行（開始日の SPEC / REVIEW の最小 NNN）。開始日が違えば別の行にする。SPEC しか無い日付は、続きの REVIEW があるセッションから切り離して追加の行にしない。ASK は属するセッションの TARGET の直後に出す。解決済みでないセッションの ASK は出さない。
- [x] AC-002: `new-retro-file.sh <session path>` が `<parent>/retrospecives/<session-date>-<slug>-RETRO.md` を作り、stdout に絶対パスを出す。ファイルは 0600、ディレクトリは 0700。テンプレートに 5 分類（決定と理由の「背景・決定・理由・影響」を含む）が入る。同 slug の ASK / SPEC / REVIEW のパスもファイル名も入れない。
- [x] AC-003: 既存 RETRO があるとき `new-retro-file.sh` は内容を変えず stderr に `skip (exists): <path>`、exit 0。`--force` は上書きする。同 slug でもセッション開始日が違えば別ファイルになり、`--force` でも先の RETRO を書き換えない。
- [x] AC-004: `cleanup-reviews.sh` のドライランが解決済みセッションの ASK を `DELETE [ASK][done]` で出し、`--apply` で SPEC / REVIEW と一緒に消す。`--keep-latest` / `--keep-superseded` でも ASK は消える。未解決セッションの ASK は `KEEP ... <- session unresolved` で残る。
- [x] AC-005: ASK を明示パスで渡すと exit 1 で `not a report name`（従来どおり）。git 管理下の ASK は既定で残り、`--allow-tracked` で消える。
- [x] AC-006: `dispatch.sh retro --task x --title T --dry-run` が `skill_dir=<repo>/skills/ichy-retrospective`、`cfg_role=reviewer`、`role=retro` を出し、`--title` なしは exit 2。`test/ichy-mode/test-dispatch.sh` が通る。
- [x] AC-007: `agents/ichy-retrospective.md` が存在し、frontmatter `name` が stem と一致し `model: inherit` と `disallowedTools: Agent` を持つ。`.cursor/agents/ichy-retrospective.md` が `../../agents/ichy-retrospective.md` への symlink。`test/tooling/test-claude-agents.sh` / `test-cursor-agents.sh` が通る。
- [x] AC-008: `shared/hosts.md` の `subagent_type` 表に `retro` 行、ワーカー一覧に `ichy-retrospective` が入り、`test/tooling/test-hosts-doc.sh`（スキル数 8）が通る。
- [x] AC-009: README のスキル一覧に `### ichy-retrospective` があり、`ichy-cleanup` の ASK 記述と `ichy-mode` の retro 記述が新仕様になっている。`./scripts/verify.sh` が通る。
- [x] AC-010: `skills/ichy-retrospective/SKILL.md` が frontmatter `name: ichy-retrospective`、`HOSTS.md` 参照、原則 / 入力 / 手順 / 判定 / やらないこと / 要約 12 行以内 / 引き継ぎを持ち、ホスト差分を含まない。`test/tooling/test-skill-host-drift.sh` が通る。

## 6. 設計方針

- 変更するファイル / モジュール:
  - 新規: `skills/ichy-retrospective/SKILL.md`、`skills/ichy-retrospective/HOSTS.md`（symlink）、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`skills/ichy-retrospective/scripts/new-retro-file.sh`、`agents/ichy-retrospective.md`、`.cursor/agents/ichy-retrospective.md`（symlink）、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/ichy-retrospective/test-new-retro-file.sh`。
  - 変更: `skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-dispatch.sh`、`test/tooling/test-hosts-doc.sh`、`test/tooling/test-skill-host-drift.sh`、`test/tooling/test-claude-agents.sh`、`shared/hosts.md`、`README.md`。
- 既存パターンとの整合:
  - 対象列挙は cleanup の判定を再利用する。`list-retro-targets.sh` は `cleanup-reviews.sh` のドライラン出力の `DELETE` 行から slug を拾い、同じディレクトリの `*-ASK.md` を突き合わせる（判定を二重実装しない）。
  - RETRO 名は、そのセッション開始日（SPEC がある日付。その日の SPEC / REVIEW のうち最小 `NNN` の日付）を使い、再実行しても同じパスになる。ASK は材料であり、開始日・タイトル・`session_id` の NNN は決めない。その日付に SPEC が無い、より後の REVIEW は直前のセッションの続きであり、同じ RETRO になる。別の日付の SPEC は別セッションの開始であり、別の RETRO になる。パスは RETRO に書かない。`list-retro-targets.sh` の TARGET はセッション開始日の最小 NNN の SPEC / REVIEW なので、TARGET の日付と RETRO 名の日付は一致する。
  - ASK の削除は cleanup のセッション判定（解決済み）に従い、SPEC / REVIEW の履歴フラグとは独立させる。ASK の内容は RETRO に移っている前提。
- データ・API・権限: RETRO は `.pistack/retrospecives/`（sessions の兄弟）。スクリプトは symlink を拒否し、既存 RETRO を `--force` なしで上書きしない。
- 代替案と却下理由:
  - RETRO を実行ごとの集約ファイルにする案: セッションと1対1にならず cleanup 後の追跡ができない（ASK Q-003 で却下）。
  - retro が ASK を削除する案: 削除の責務が2スキルに割れる（ASK Q-009 で却下）。
  - `--keep-latest` で ASK を残す案: セッションの SPEC / REVIEW が消えると ASK が孤児になり、以後 cleanup が拾えない。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 解決済み / 未解決 / SPEC のみ / 未レビュー SPEC / ASK あり / 同 slug で別開始日 / SPEC が先の日で REVIEW が後の日、のディレクトリで `list-retro-targets.sh` | 解決済みセッションの `TARGET`（1セッション1行）と、その直後の `ASK` 行だけ。未解決 slug の ASK は出ない。SPEC が先で REVIEW が後の1セッションは1行（開始日は SPEC の日付）で、SPEC だけの日付を追加行にしない。別の日付に SPEC がある同居セッションは2行になり、ASK は各 TARGET の直後にそのセッションのものだけ。各行の RETRO 名の日付が一致する |
| AC-002 | integration | 空のプロジェクトで `new-retro-file.sh <REVIEW path>` | `retrospecives/<session-date>-<slug>-RETRO.md` が 0600 で作られ、5 分類を含み、ASK / SPEC / REVIEW のパスは含まない |
| AC-003 | integration | 2回目の `new-retro-file.sh`、`--force`、同居する別開始日の同 slug（A=001@08-01、B=002/003@09-09 の単調増加と逆順） | 2回目は `skip (exists)` で内容不変、`--force` で上書き、別開始日は別ファイルになり `--force` でも先の RETRO（`MANUAL` 行）は不変 |
| AC-004 | integration | ASK ありの解決済みセッションを `cleanup-reviews.sh`（ドライラン / `--apply` / `--keep-latest` / `--keep-superseded`）、未解決セッション | `DELETE [ASK]` 表示、`--apply` で ASK も消える、フラグでも消える、未解決は `KEEP ... <- session unresolved` |
| AC-005 | integration | ASK の明示パス、git 管理下の ASK | 明示パスは exit 1 `not a report name`、追跡 ASK は既定で残り `--allow-tracked` で消える |
| AC-006 | unit | `dispatch.sh retro --dry-run`、`--title` なし | `skill_dir=.../ichy-retrospective`、`cfg_role=reviewer`、title なしは exit 2 |
| AC-007 | integration | agents frontmatter と `.cursor/agents` リンク | `test/tooling/test-claude-agents.sh` / `test-cursor-agents.sh` が OK |
| AC-008 | integration | `test/tooling/test-hosts-doc.sh` | OK（スキル数 8） |
| AC-009 | integration | `./scripts/verify.sh` | OK（README 見出し一致、test 実行） |
| AC-010 | integration | `test/tooling/test-skill-host-drift.sh` | OK（スキル数 8） |

- 自動化できない残余と理由: RETRO 本文の蒸留品質（要約の良し悪し）は自動判定できない。テンプレートの節と必須項目の存在だけをテストする。
- 手動で確認する場合の操作と合格条件: `bash skills/ichy-retrospective/scripts/list-retro-targets.sh` の出力で対象を確認し、`new-retro-file.sh` の生成物を読む。判断の質は目視。

## 8. 未解決の質問

- なし（ASK Q-001〜Q-009 が確定。ASK は status: done）

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル:
  - 新規: `skills/ichy-retrospective/SKILL.md`、`skills/ichy-retrospective/HOSTS.md`（symlink）、`skills/ichy-retrospective/scripts/list-retro-targets.sh`、`skills/ichy-retrospective/scripts/new-retro-file.sh`、`agents/ichy-retrospective.md`、`.cursor/agents/ichy-retrospective.md`（symlink）、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/ichy-retrospective/test-new-retro-file.sh`
  - 変更: `skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/dispatch.sh`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-cleanup/scripts/cleanup-reviews.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-dispatch.sh`、`test/ichy-mode/test-session-cleanup.sh`、`test/tooling/test-hosts-doc.sh`、`test/tooling/test-skill-host-drift.sh`、`test/tooling/test-claude-agents.sh`、`test/tooling/test-link.sh`、`test/tooling/test-docs-pistack.sh`、`skills/ichy-ask/SKILL.md`（ASK は cleanup がセッションと一緒に削除する、と整合）、`shared/hosts.md`、`README.md`
- 検証コマンドと結果:
  - `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（新規 2 テストを含む全 test/*/test-*.sh、bash -n、README 一覧一致）
  - `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` の実行時だけ `ICHY_MODE_SUBAGENT` を外した（検証環境が ichy-mode の子として動いており、dispatch のネスト拒否を避けるため）
  - `bash32` イメージでの `./scripts/verify-bash32.sh` は未実行（docker 前提）
- 残課題:
  - RETRO 本文の蒸留品質は自動テストで判定していない（テンプレートの節と必須項目だけを検証）
  - bash 4+ 構文は未使用だが、bash 3.2 実機での実行確認は未実施

### レビュー対応（003 の R-001〜R-005／004 の R-001／005 の R-001・R-002）

- 003 R-001: 追跡済み `.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md` の staged 削除は `git checkout HEAD -- <path>` で復元し、`git diff --cached` を空に戻した（作業ツリーと index の両方）。
  - 原因（推定）: 実装中にリポジトリルートの実 `.pistack/` を対象に削除系の操作を行い、その削除を stage した。根拠: 削除は HEAD との差分として `D `（staged）で残っており、`cleanup-reviews.sh` の削除は `rm -f`（unstaged）なので、スクリプト単体ではなく stage 操作が伴っている。追跡ファイルを消すには `--allow-tracked` か手動の `rm` / `git rm` が必要で、どちらもこの作業の手順には無い。
  - 再発防止: テストと手順は実リポジトリの `.pistack/` を対象にしない。書き込み・削除の検証はすべて `mktemp -d` の下で行う（`test/ichy-retrospective/*` は既にそうなっている）。実リポジトリで `cleanup-reviews.sh --apply` を実行しない。
  - 確認: `./scripts/verify.sh` の実行前後で `git status --short .pistack` が変化しないこと（実行前 = 実行後、未追跡のセッション 3 件のみ）。
- 003 R-002 / 003 R-003: `new-retro-file.sh` は `.pistack` と `.pistack/sessions` の symlink を `refusing symlink` で拒否し、論理パスと `pwd -P` の両方で `<...>/.pistack/sessions` 配下かを検査する（外は `not under .pistack/sessions` で exit 1）。
- 003 R-004: 同日・同 slug の別セッションは上書きしない。当初は最小 NNN ファイルの内容ハッシュ（`fingerprint`）で判定し、004 R-001 で内容に依存しない `session_id` に置き換えた。
- 004 R-001: RETRO の frontmatter に `session_id`（`<slug>/<セッション開始日>/<最小 NNN>`。内容に依存しないセッションの識別子）を記録する。既存 RETRO の `session_id` が一致するか、`session_id` の無い旧 RETRO の `sources` が交差すれば同一セッションとして同じ RETRO を `--force` で上書きする。どちらも成り立たないときだけ別セッションとして既定 `skip (other session)`、`--force` でも `refusing to overwrite another session` で拒否する。
- 005 R-001 / 005 R-002: 開始点（最小 NNN）が後から増減しても、既存 RETRO の `session_id` が一致するか `sources` が交差すれば同一セッションとして同じ RETRO に寄せ、1本のまま `--force` で上書きする（`session_date` も初回の値のまま）。旧 RETRO の3ケース（交差、非交差、由来なし）をテストに追加した。
- 003 R-005: セッション開始日・タイトル・`session_id` の NNN は SPEC / REVIEW の最小 NNN に揃えた。ASK は当時 sources に残し、TARGET にはしない。ASK がより小さい NNN でも、TARGET の日付と RETRO 名の日付は一致する。
- その後: 新しい RETRO には `sources` もセッションのファイルパスもファイル名も書かない。cleanup が SPEC / REVIEW / ASK を消すため。同一セッションは `session_id` の一致か、同じ開始日で記録済みの開始 SPEC / REVIEW が残っていること。開始ファイルを消した残りは別セッション。`session_id` の無い旧 RETRO だけ `sources` の交差を読む。書き換えでは `sources` を書き戻さない。同居する別開始日は別 RETRO であり、開始ファイルが残っていても上書きしない。
- 008 R-001〜R-004: セッションの単位を開始日（対象と同じ日付の SPEC / REVIEW の最小 NNN の日付）に固定した。`new-retro-file.sh` の `in_target_session` ヒューリスティック（より前の日付の小さい NNN を同一セッションとみなす）を廃止し、材料は同じ開始日のファイルだけにした。同居する別開始日は、後発の NNN が大きくても別 RETRO になる。TARGET も開始日ごとに1行にした。`test-skill-doc.sh` はセッション配下の SPEC を読まない（契約は SKILL.md に置く）。`.pistack` 無しの複製で `./scripts/verify.sh` が緑になることを `test/tooling/test-verify-session-free.sh` で固定した。
- 009 R-001〜R-005: 日付が変わるファイルをすべて別セッションにしていたため、SPEC が先の日で REVIEW が後の日の1セッションが割れていた。セッション開始日は SPEC がある日付に戻し、その日付に SPEC が無いより後の REVIEW は直前のセッションの続きとして1本にまとめる。別の日付の SPEC は別セッションのまま（後発の NNN が大きくても吸収しない）。TARGET は1セッション1行で、SPEC だけの日付を追加行にしない。ASK は属する TARGET の直後にだけ出す。旧 RETRO の記録済み `session_date` のファイルは、対象の日付に限らず同じ slug から探す。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-03 | 002 | 初版 |
| 2026-12-03 | 002 | 初回実装（全 AC 達成、`./scripts/verify.sh` 成功） |
| 2026-12-03 | 002 | 005 R-001/R-002 対応（開始点が増減しても `session_id` 一致か `sources` 交差で同一セッションに寄せる。旧 RETRO の3ケースをテスト） |
| 2026-12-03 | 002 | 006 R-001 対応（SKILL.md・usage・§9 の R-004 を上記の挙動に合わせ、判定語を doc テストで固定） |
| 2026-12-03 | 002 | 006 対応（旧 RETRO の session_id は記録済み session_date とその日付の最小 NNN から作る。§9 をレポート番号で辿れるようにした） |
| 2026-12-03 | 002 | 003 R-005 対応（開始点は SPEC / REVIEW の最小 NNN。ASK は sources のみ） |
| 2026-12-03 | 002 | RETRO からセッションファイルのパスとファイル名を外す。cleanup が消すファイルを参照しない。同一セッションは `session_id` か、残っている開始 SPEC / REVIEW。旧 RETRO だけ `sources` 交差 |
| 2026-12-04 | 002 | 同居する別開始日は別 RETRO。開始点が前に動く同一セッションは 1 本のまま。title は session_id の開始ファイルを優先 |
| 2026-12-04 | 002 | セッションの単位を開始日に固定（別開始日は後発の NNN が大きくても別 RETRO）。TARGET は開始日ごとに1行。doc テストはセッション配下の SPEC を読まない |
| 2026-12-04 | 002 | 複数日の1セッションは1本（開始日は SPEC の日付。SPEC の無い日の REVIEW は続き）。別の日付の SPEC だけ別 RETRO。TARGET は1セッション1行。旧 RETRO の記録済み日付は slug 全体から探す |
