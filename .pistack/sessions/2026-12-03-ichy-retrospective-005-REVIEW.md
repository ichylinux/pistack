---
title: "ichy-retrospective"
number: 005
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-retrospective-004-REVIEW.md の R-001（must-fix）の解消確認と、対応後の未コミット差分全体（未追跡ファイルを含む）"
scope: "skills/ichy-retrospective（SKILL.md と scripts 2本）、test/ichy-retrospective、SPEC の session_id 記述。既存 low（004 の R-002 / R-003 / R-004）は状態の引き継ぎのみ"
severity: { critical: 0, high: 0, medium: 2, low: 4, info: 0 }
status: superseded
supersedes: ["2026-12-03-ichy-retrospective-004-REVIEW.md"]
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: 前回レポート `2026-12-03-ichy-retrospective-004-REVIEW.md` の R-001（`fingerprint` を `session_id` に置き換える修正）の解消確認と、その修正で新たに入った差分。判断の正は ASK `2026-12-03-ichy-retrospective-001-ASK.md`（Q-001〜Q-009、status: done）と SPEC `2026-12-03-ichy-retrospective-002-SPEC.md`（status: implemented）。
- 読んだ実体: `git status --short`、`git diff`（追跡15ファイル）、`git diff --cached`（空）、`git ls-files .pistack`、未追跡ファイル（`skills/ichy-retrospective/`、`test/ichy-retrospective/`、`agents/ichy-retrospective.md`、`.cursor/agents/ichy-retrospective.md`、`.pistack/sessions/` の4件）を直接読んだ。修正の当たりは mtime で確認し、`new-retro-file.sh`（10:59:59）、`test-new-retro-file.sh`（11:00:19）、SPEC（11:00:30）以外は 004 のレポート作成（11:02）より前に更新が止まっている（＝今回の修正はこの3ファイルのみ）。
- 再現はすべて `/tmp` の使い捨てディレクトリで行った。実リポジトリの `.pistack/` は変更していない（`git status --short .pistack` は未追跡4件のみで、レビュー前後で不変）。
- 範囲外: RETRO 本文の蒸留品質、ADR 生成、`./scripts/verify.sh` の全件実行（関連テストを個別に実行）、bash 3.2 実機（docker）、`.pistack/sessions/` の他セッション。

## 要約

- 004 R-001（must-fix）は解消。`session_id = <slug>/<開始日>/<最小NNN>` は内容編集と後続 NNN の追加で不変で、内容が同一でも開始番号が違う別セッションを `skip (other session)` / `--force` 拒否で弾く。テストも指摘の再現になっており（identity を潰す mutation で落ちる）、写経ではない。
- ただし「ファイルの追加では変わらない」という不変条件は最小 NNN のファイルが増減すると崩れる。同一セッションが別セッション扱いになり、`--force` が通らない／RETRO が二重にできる（R-001。medium）。
- 旧 RETRO 用の `sources` 交差フォールバックは、分岐ごと削除しても全テストが green のまま（R-002。medium）。修正で唯一テストされていない経路が移行経路になっている。
- 004 の low 3件（R-002 / R-003 / R-004）は未解消のまま。うち「編集後の再蒸留」テストは今回の修正で追加された。
- 判定: 要修正（medium 2件。R-001 は不変条件の記述と実装のどちらかを次の作業単位で合わせる）。

## 前回指摘（004）の確認

| ID | 前回の指摘 | 確認結果 |
| --- | --- | --- |
| R-001 | `fingerprint`（最小 NNN 1本の内容ハッシュ）が同一セッション判定を両方向に誤る | 解消（内容編集・後続 NNN 追加の方向）。`new-retro-file.sh:175` の `session_id="$slug/$first_date/$first_seq"` は内容に依存せず、`:190-195` は `session_id` の一致だけを見る。`/tmp/sid`・`/tmp/sid2`・`/tmp/leg` で再現確認: (a) 最小 NNN を編集＋`002-REVIEW` 追加後の `--force` は exit 0 で `session_id` 不変、(b) 最小 NNN が同一内容で開始番号だけ違う別セッションは既定 `skip (other session)`・`--force` は exit 1 で RETRO 不変。残る穴（最小 NNN の増減）は R-001 として新規に出す。 |
| R-002 | TARGET と RETRO 名の「最小 NNN」の範囲が一致しない | 未解消（R-004 として引き継ぎ）。`/tmp/r2check` で再現: `2025-01-01-x-001-ASK.md` + `2025-02-02-x-002-SPEC.md` + `-003-REVIEW.md`(fixed) で TARGET は `…2025-02-02-x-002-SPEC.md`、生成物は `2025-01-01-x-RETRO.md` / `session_id: "x/2025-01-01/1"`。 |
| R-003 | `retro` 行の doc テストと、編集後の再蒸留が未テスト | 一部解消（R-005 として引き継ぎ）。編集後の再蒸留は `test/ichy-retrospective/test-new-retro-file.sh:233-247` で固定された。`shared/hosts.md:61` の `| retro | reviewer | ichy-retrospective |` は依然どのテストからも参照されていない（`grep -rn retro test/tooling/` は `test-claude-agents.sh` の stem 一覧のみ）。 |
| R-004 | `--force` の説明と `fingerprint` が SKILL / usage に無い | 未解消（R-006 として引き継ぎ）。名称が `fingerprint` から `session_id` に変わっただけで、`new-retro-file.sh:32` の usage と `skills/ichy-retrospective/SKILL.md` に記述が無い状態は同じ（`grep -rn session_id skills/ test/` は実装とテストのみ）。 |

## 指摘事項

### R-001 [medium] 開始点（最小 NNN ファイル）が増減すると、同一セッションが「別セッション」になる
- 観点: correctness
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:18-19`, `:105-119`, `:175`, `:190-213` / `skills/ichy-retrospective/SPEC` 側は `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:56`
- 問題: `session_id` も RETRO 名（`<開始日>-<slug>-RETRO.md`）も「その slug の最小 NNN ファイル」から作る。最小 NNN のファイルが後から増える（または消える）と、開始日・最小 NNN が変わり、`session_id` も RETRO のパスも変わる。結果は2つ:
  1. 開始日が同じまま最小 NNN だけ下がる（例: `002-SPEC` で RETRO 作成後に `001-ASK` を追加）→ 同じ RETRO パスに対して `session_id` が `…/2` から `…/1` に変わるため、既存 RETRO が「別セッション」と判定され、既定は `skip (other session)`、`--force` は `refusing to overwrite another session` で exit 1。同じセッションを再蒸留できない（ASK Q-008 の「`--force` で上書き」が成立しない）。
  2. 開始日も変わる（例: `2025-09-09` の `002-SPEC` で RETRO 作成後に `2025-08-01` の `001-ASK` を追加）→ RETRO 名が `2025-08-01-<slug>-RETRO.md` に変わり、2本目の RETRO ができる。「1セッション1ファイル」（ASK Q-003 / SPEC FR-004）に反する。
  これは 004 R-001 と同じ種類の欠陥（識別子が「セッションの現在の姿」に依存する）が、内容から開始点へ移っただけである。`new-retro-file.sh:18-19` の「editing a source file or adding one keeps the session the same」と SPEC:56 の「ファイルの追加でも変わらず」は、追加が後続 NNN のときにしか成り立たない。
- 根拠: 再現1（`/tmp/sid`）: `2025-08-08-s-002-SPEC.md` で RETRO 作成（`session_id: "s/2025-08-08/2"`）→ 同ディレクトリに `2025-08-08-s-001-ASK.md` を追加 → `--force` で `refusing to overwrite another session: /tmp/sid/.pistack/retrospecives/2025-08-08-s-RETRO.md`、exit 1、既存 RETRO は不変。再現2（`/tmp/sid2`）: `2025-09-09-s-002-SPEC.md` で RETRO 作成 → `2025-08-01-s-001-ASK.md` を追加 → 再実行で `2025-08-01-s-RETRO.md` が新規作成され、`retrospecives/` に2本並んだ。追加テスト `test/ichy-retrospective/test-new-retro-file.sh:239-243` が足すのは `-002-REVIEW.md`（後続 NNN）だけなので、この方向は検出しない。
- 修正案: どちらかに寄せる。(a) 開始点を「セッションで最初に現れた NNN」ではなく、以後変わらない値（例: 既存 RETRO があるならその `session_id` を正とし、現セッションの最小 NNN と食い違っても同一 slug・同一開始日なら同一セッションとして扱う。もしくは ASK / SPEC のいずれか固定の種別から開始点を取る）にする、(b) 現行定義を維持するなら、`new-retro-file.sh:18-19` と SPEC:56 の不変条件を「後続 NNN の追加と内容編集では変わらない。最小 NNN のファイルを増減すると別セッションになる」に限定し、RETRO の `session_id` とパスが変わった場合に RETRO が二重にできることを SKILL.md の「判定」に明記する。(a) を選ぶなら、判定は `session_id` 完全一致ではなく「slug と開始日が一致し、最小 NNN が現セッション以下」で同一とみなす形が最小の変更になる。
- 確認方法: 自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）に2ケース追加する。(1) `002-SPEC` で RETRO 作成後に `001-ASK` を追加 → `--force` が exit 0 で上書きし `session_id` が変わらない、(2) 開始日の異なる `001-ASK` を後から追加 → RETRO が1本のままで、2本目ができない（または明示的に `skip` される）。どちらも現行実装で失敗することを先に確認してから直す。
- 状態: fixed

### R-002 [medium] テストケース不十分: 旧 RETRO（`session_id` なし）の `sources` 交差フォールバックが未テスト
- 観点: tests
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:186-206` / `test/ichy-retrospective/test-new-retro-file.sh:233-247`（追加されたのは編集・追加と開始番号違いの2ケースのみ）
- 問題: 修正で判定は「`session_id` があれば完全一致／無ければ `sources` の交差」の2経路になった。後者は、この修正より前に作られた RETRO（`fingerprint` のみ、または両方なし）だけが通る移行経路であり、`--force` の可否（上書きできる／`refusing to overwrite another session` で止まる）を左右する。ところが `session_id` を持たない RETRO を作るテストが1件も無く、分岐を丸ごと削っても全テストが green のままになる。移行経路が壊れても `./scripts/verify.sh` では検出できない。
- 根拠: mutation で確認した。`/tmp/mut3-skill` に複製し `:196` の `elif [[ -f "$retro" ]]; then` を `elif false; then` に変えて `sources` 交差フォールバックを無効化 → `test-new-retro-file.sh` は `test-new-retro-file: OK`（検出不能）。手動では `/tmp/leg` で (a) `session_id` なし・`sources` が現セッションを指す RETRO は `--force` で exit 0 上書き、(b) `fingerprint` のみで `sources` が他ディレクトリを指す RETRO は `--force` で exit 1、を確認した（実装は仕様どおり動く。テストが無いだけ）。対照的に、`session_id` 比較を `/${…%/*}` に緩めると `other session should say skip (other session)` で落ちる（`/tmp/mut2-skill`）ので、既存ケース自体は回帰を捕まえる。
- 追加する自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）:
  - `session_id` なし・`sources` に現セッションのファイルを列挙した RETRO を用意 → `--force` が exit 0、`MANUAL` 行が消え、新 `session_id` が書かれる。
  - `fingerprint`（64桁ハッシュ）のみ・`sources` が別ディレクトリを指す RETRO → 既定 `skip (other session)`、`--force` は exit 1 で RETRO 不変。
  - `session_id` も `sources` も無い RETRO → 別セッション扱いで `--force` 拒否（上書きしない側に倒れること）。
  - R-001 の2ケース（最小 NNN の増減）。
- 自動化できない残余と理由: なし（フォールバックはファイル操作だけで完結し、外部サービス・見た目に依存しない）。
- 手動で確認する場合の操作と合格条件: 一時ディレクトリで上記3ケースを手実行し、exit code・stderr 文言・RETRO の不変性が期待どおりであること。ただし自動化できるので UAT には残さない。
- 状態: fixed

### R-003 [low] SPEC のレビュー対応記録が 003 と 004 で混在し、変更履歴に 004 対応の行が無い
- 観点: consistency
- 場所: `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:134-141`, `:143-147`
- 問題: §9 の見出しは「レビュー対応（2026-12-03、R-001〜R-004）」だが、同じ `R-001`〜`R-004` が 003 レポートと 004 レポートで別の指摘を指す。§9 の R-001〜R-003 は 003 の指摘（追跡 ASK の削除、symlink、`.pistack` 外）で、R-004 だけが 004 の指摘（`session_id`）になっている。どのレビューの番号かが本文から読めず、004 R-001（`fingerprint` 廃止）の対応記録は SPEC に無い（REVIEW の対応ログにのみ存在する）。§10 の変更履歴も `002 | 初回実装` で止まっており、今回の修正の行が無い。
- 根拠: 上記2箇所の記述と、`2026-12-03-ichy-retrospective-004-REVIEW.md` 「## 対応ログ / ### 2026-12-03 R-001」。SPEC の mtime（11:00:30）は修正時に更新されているが、差分は `:56` と `:141` の2行だけ。
- 修正案: §9 の見出しを「レビュー対応（003 の R-001〜R-004／004 の R-001）」のようにレポート番号つきにし、004 R-001 の対応（`fingerprint` → `session_id`、フォールバックの範囲）を1行足す。§10 に `| 2026-12-03 | 002 | 004 R-001 対応（同一セッション判定を session_id に変更） |` を追加する。
- 確認方法: SPEC §9 の各項目が、どのレポートのどの ID への対応か本文だけで辿れること。§10 の最終行が今回の修正を指していること。
- 状態: open

### R-004 [low] （004 R-002 を引き継ぎ）TARGET と RETRO 名の開始点の範囲が一致しない
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:8`, `:67` / `skills/ichy-retrospective/scripts/new-retro-file.sh:105`
- 問題: 004 の R-002 と同じ。`TARGET` は SPEC / REVIEW だけで最小 NNN を選び、`new-retro-file.sh` は ASK も含める。今回の修正で `session_id` も ASK を含む開始点から作るようになったため、ずれは `session_id` にも及ぶ（TARGET の日付と `session_id` の日付が食い違う）。指摘本文は 004 の R-002 を正とし、ここでは再指摘しない。
- 根拠: `/tmp/r2check` の再現（前掲「前回指摘（004）の確認」）。`list-retro-targets.sh:8` のコメント「the lowest NNN file of a deletable session」は実装（SPEC / REVIEW のみ）と一致しているが、`new-retro-file.sh` の開始点と一致していない。
- 修正案: 004 R-002 の修正案のとおり。両スクリプトで開始点のファイル集合（ASK を含めるか）を1か所に揃える。
- 確認方法: 004 R-002 と同じ。ASK 001 + SPEC 002 の fixture で TARGET の日付・`session_id` の日付・RETRO 名の日付が一致すること。
- 状態: open

### R-005 [low] （004 R-003 を引き継ぎ）`shared/hosts.md` の `retro` 行が doc テストで固定されていない
- 観点: tests
- 場所: `test/tooling/test-hosts-doc.sh` / `shared/hosts.md:61`
- 問題: 004 の R-003 のうち「編集後の再蒸留」は解消（`test-new-retro-file.sh:233-247`）。残る `retro` 行の doc テストは未対応で、`shared/hosts.md:61` の `| retro | reviewer | ichy-retrospective |` を消しても `./scripts/verify.sh` は green のままになる。指摘本文は 004 の R-003 を正とし、ここでは再指摘しない。
- 根拠: `grep -rn retro test/tooling/` が `test-claude-agents.sh` の stem 一覧にしか当たらないこと（今回も同じ）。
- 追加する自動テスト（integration）: `test/tooling/test-hosts-doc.sh` に、`shared/hosts.md` が `| \`retro\` | \`reviewer\` | \`ichy-retrospective\` |` を含むこと、`subagent_type` の行と子起動方法の段落に `ichy-retrospective` が含まれることの assert を足す。
- 自動化できない残余と理由: なし（文字列契約）。
- 手動で確認する場合の操作と合格条件: 不要（自動化できる）。
- 状態: open

### R-006 [low] （004 R-004 を引き継ぎ）`session_id` と `--force` の新仕様が usage / SKILL.md に無い
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:32` / `skills/ichy-retrospective/SKILL.md:67-76`
- 問題: 004 の R-004 と同じで、対象のフィールド名だけが `fingerprint` から `session_id` に変わった。usage は `--force  overwrite an existing RETRO (default: skip it)` のままで別セッションを上書きしないことを説明せず、SKILL.md の「判定」表の後にも `session_id`（由来セッションの識別子。無い RETRO は `sources` の交差で判定）の記述が無い。RETRO を読む側・手で直す側は、このフィールドの意味と消したときの挙動を知らないまま編集しうる。指摘本文は 004 の R-004 を正とし、ここでは再指摘しない。
- 根拠: `grep -rn session_id skills/ test/ README.md shared/ agents/ .cursor/agents/` が `new-retro-file.sh` と `test-new-retro-file.sh` にしか当たらない。
- 修正案: 004 R-004 の修正案のとおり（usage の文言を「同一セッションだけ上書き」に直し、SKILL.md の「判定」に `session_id` の1行を足す）。
- 確認方法: `new-retro-file.sh --help` に別セッションを上書きしない旨が出ること、SKILL.md に `session_id` の記述があること。
- 状態: open

## テスト / UAT

- 実行した自動テスト（すべて OK）: `test/ichy-retrospective/test-new-retro-file.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`test/ichy-mode/test-dispatch.sh`（`ICHY_MODE_SUBAGENT` を外して実行）、`test/ichy-mode/test-session-cleanup.sh`、`test/tooling/test-hosts-doc.sh`、`test/tooling/test-link.sh`、`test/tooling/test-docs-pistack.sh`、`test/tooling/test-skill-host-drift.sh`、`test/tooling/test-claude-agents.sh`。`bash -n` で両スクリプトを確認し、bash 4+ 構文（`mapfile` / 連想配列 / `${x^^}` / `readarray`）が無いことを grep で確認した。
- 自動テストの質（mutation で確認）: (1) `session_id` の比較を slug+日付だけに緩める → `other session should say skip (other session)` で落ちる（追加ケースは identity の消失を捕まえる）。(2) `session_id` から最小 NNN を落とす → 即座に失敗（契約の assert も効いている）。(3) 旧 RETRO の `sources` 交差フォールバックを無効化 → 全テスト green のまま（R-002 の根拠）。追加ケースは実装の写経ではなく、指摘の再現になっている。
- 自動化する範囲: 生成・スキップ・拒否の全分岐（同一セッション／別セッション／旧 RETRO／開始点の増減）、TARGET と RETRO 名・`session_id` の一致、`shared/hosts.md` の `retro` 行。層は integration（スクリプトと doc の契約）。
- UAT に残す範囲: RETRO 本文の蒸留品質（何を決定・学びとして拾うか、ASK の未確定を確定として書いていないか）だけ。理由は主観評価で自動判定できないため。合格条件は「セッションに無い理由を足していない」「未確定を確定として書いていない」「各 `D-###` が背景・決定・理由・影響で ADR に切り出せる」。
- 実 `.pistack/` を対象にしたテストが増えていないこと: `test/ichy-retrospective/*` は `mktemp -d` のみを使い、実 `.pistack/` を対象にしていない（grep で確認）。レビュー前後で `git status --short .pistack` は不変。

## 良い点

- 判定材料を内容ハッシュから名前に移したことで、ASK / SPEC / REVIEW の通常の編集（`status` 更新、対応ログ追記）で `--force` が壊れなくなった。004 R-001 の再現1（編集後の `--force` 失敗）は再現しなくなっている。
- 識別子の組み立てを RETRO 名と同じ `first` / `first_date` / `first_seq` から行っており（`new-retro-file.sh:175`）、名前と `session_id` が食い違わない。`session_id` は生成ブロックでも frontmatter に書かれ、テストが形式まで固定している。
- 別セッションの拒否が「既定 skip（exit 0、パスは stdout）」と「`--force` は exit 1」に分かれており、ASK Q-008 の意味（同一セッションの再蒸留だけ上書き）と一致する。`--force` でも他セッションの RETRO が不変であることをテストが `MANUAL-A` / `MANUAL-D` の残存で assert している。
- 旧 RETRO（`session_id` なし）のフォールバックは安全側に倒れており、`sources` が交差しなければ別セッションとして拒否する（手動確認）。退行した場合に既存 RETRO を黙って壊す方向には倒れない。
- 修正の範囲が3ファイルに限定され、cleanup（ASK 削除）、`dispatch.sh retro`、`shared/hosts.md`、`agents` の既存挙動に触れていない（mtime と diff で確認）。関連テストはすべて green のまま。
- bash 3.2 互換を維持している（`<<<"$(...)"` と `while read` のみ、配列の空展開なし、`grep -qxF --` の `--` 付き）。

## 未確認・前提

- `./scripts/verify.sh` の全件は再実行していない。関連テストの個別実行と `bash -n`、bash 4+ 構文の grep で確認した。
- bash 3.2 実機（docker）は未実行。構文目視と grep のみ。
- 同日・同 slug・同じ最小 NNN で番号が振り直されたセッションは、`session_id` でも区別できない（修正の対応ログに既知の限界として記載済み。内容が全く同じなら同一セッションとみなす設計）。この限界自体は今回の指摘に含めていない。
- RETRO 本文の蒸留品質は未評価（テンプレート生成の確認まで）。
- 004 のレポートは依頼どおり書き換えていない（`status: partial` のまま）。`supersedes` はこのレポート側にだけ記録した。

## 次のアクション

1. R-001: 開始点の不変条件をどちらに寄せるか決める（①既存 RETRO の `session_id` を正として最小 NNN の増減を許容する、②「後続 NNN の追加と内容編集だけ不変」に仕様とコメントを限定する）。①なら判定を「slug と開始日が一致し、最小 NNN が現セッション以下」に変える。
2. R-002: 旧 RETRO の `sources` 交差フォールバックと R-001 の2ケースを自動テストで固定する（現行実装で落ちることを先に確認する）。
3. R-004（004 R-002）: `list-retro-targets.sh` と `new-retro-file.sh` の開始点のファイル集合を揃える。`session_id` の開始点も同時に揃う。
4. R-005（004 R-003）: `shared/hosts.md` の `retro` 行を `test/tooling/test-hosts-doc.sh` で固定する。
5. R-006（004 R-004）: usage と SKILL.md に `session_id` と `--force` の新仕様を書く（R-001 の決着後に文言を確定する）。
6. R-003: SPEC §9 の見出しにレポート番号を付け、§10 に修正の履歴を足す。
7. 上記のあと `./scripts/verify.sh` を green にし、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001

- 何をしたか: セッションの識別子を「初回作成時に確定する値」にした。`new-retro-file.sh` は、まず同じ slug の既存 RETRO を `session_id` の完全一致で探し、見つからなければ `sources` の交差で探す（2段目は旧 RETRO の移行経路と、開始点が後から増減した同一セッションの両方を拾う）。見つかった RETRO の `session_id` と `session_date` を正として `--force` で上書きするので、最小 NNN のファイルを増減しても開始点・ID・パスが動かず、2本目の RETRO もできない。開始日が後から前にずれた場合も既存 RETRO のパスに寄せる。既存 RETRO の `sources` が現セッションと交差しない場合は従来どおり別セッション（既定 `skip (other session)` / `--force` は `refusing to overwrite another session` で exit 1）。判定ロジックは1か所（`retro_sources_intersect`）にまとめた。
- 検証: `test/ichy-retrospective/test-new-retro-file.sh` に 2 ケース追加。(1) `002-SPEC` で作成後に `001-ASK` を追加 → `--force` が exit 0、パス・`session_id` 不変、`MANUAL` 行が消え、追加した ASK が source に入る。(2) `2025-09-09` の `002-SPEC` で作成後に `2025-08-01` の `001-ASK` を追加 → 既定は `skip (exists)`、`--force` 後も RETRO は1本のまま・`session_id`/`session_date` 不変。修正を外した状態（`/tmp` に複製し `sources` 交差の探索を無効化）でこの2ケースが落ちることを先に確認した（`a session that gained an earlier NNN must be overwritable with --force (expected 0, got 1)`）。既存の「同日・同 slug で開始番号が違う別セッション」ケースは引き続き通る（開始点ファイルが消えて `sources` も交差しないため）。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`。`ICHY_MODE_SUBAGENT=1` のままだと `dispatch` のネスト拒否で exit 4）。実行前後で `git status --short .pistack` は不変（未追跡5件のみ）。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`test/ichy-retrospective/test-new-retro-file.sh`、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`（識別子の要件1行を、開始点の増減で変わらないことと別セッションの条件に合わせて更新）。
- 判断との差: 判断（ASK 001 の Q-003 / Q-008）は「1セッション1ファイル」「同一セッションだけ `--force` で上書き」なので、修正案 (a)（既存 RETRO の識別子を正とする）を選んだ。ASK には開始点の増減を別セッションとして扱う指示が無いため、判定を緩める側に倒した。`list-retro-targets.sh` の開始点の範囲（ASK を含めるか）は R-004 の範囲なので触っていない。
- 追加発見: SKILL.md の「判定」表と `skip (other session)` の説明は「同日・同 slug の再利用」だけを説明しており、開始日がずれた同一セッションが既存 RETRO に寄る挙動を書いていない（R-006 と同種の文書側の穴。次のレビューで扱う）。

### 2026-12-03 R-002

- 何をしたか: 旧 RETRO（`session_id` なし）の `sources` 交差フォールバックを自動テストで固定した。`test/ichy-retrospective/test-new-retro-file.sh` に 3 ケース追加。(a) `session_id` 行を落とした RETRO（`sources` が現セッションを指す）は `--force` で exit 0・`MANUAL` 行が消え・`session_id` が書き込まれる、(b) `fingerprint`（64桁）のみで `sources` が別ディレクトリを指す RETRO は既定 `skip (other session)`・`--force` は exit 1 で RETRO 不変、(c) `session_id` も `sources` も無い RETRO は別セッション扱いで `--force` 拒否・RETRO 不変（上書きしない側に倒れる）。R-001 の 2 ケースも同じテストファイルに入れた。
- 検証: `test/ichy-retrospective/test-new-retro-file.sh` は OK。mutation で効き目を確認: `sources` 交差の探索（2段目）を無効化すると `a session that gained an earlier NNN must be overwritable with --force (expected 0, got 1)`、`retro_sources_intersect` を常に不一致にすると同じケースで落ちる（旧実装相当では追加ケースが赤になる）。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は exit 0。
- 触ったファイル: `test/ichy-retrospective/test-new-retro-file.sh`（実装の変更は R-001 の1本のみ。フォールバックの意味づけが「旧 RETRO の移行経路」から「旧 RETRO と開始点が動いた同一セッションの共通経路」に広がった点だけ R-001 側に書いた）。
- 判断との差: なし（ASK 001 に判断があるため question は使わず fixed で閉じた）。
- 追加発見: なし。
