---
title: "RETRO の開始日と cleanup の照合"
slug: "retro-の開始日と-cleanup-の照合"
number: 002
date: 2026-12-13
owner: "agent"
status: superseded
supersedes: []
---

# SPEC: RETRO の開始日と cleanup の照合

## 1. 目的と背景

- 解決する問題: `new-retro-file.sh` が RETRO に記録する「セッション開始日」と、`cleanup-reviews.sh` が照合する「セッション開始日」（その slug に現存する SPEC / REVIEW の最古日付）が、複数日にまたがるセッションでずれる。ずれると cleanup は `no RETRO for this session; run ichy-retrospective first` で KEEP し続け、セッションを削除できない。RETRO はあるのに「RETRO が無い」と言うので、原因にも気づけない。
- 起きる条件（再現済み）: 同じ slug に、前日の SPEC と、翌日の SPEC（改訂版）がある。`new-retro-file.sh` は「SPEC がある日付」をすべて開始日の候補にし、渡されたレポートの日付以下で最も新しい候補を開始日にする（`skills/ichy-retrospective/scripts/new-retro-file.sh:207-273`）。ichy-mode はループ出口の retro に最新の `*-REVIEW.md` を渡す（`docs/adr/ichy-mode.md` ADR-003）。そのため開始日は翌日になる。cleanup は SPEC / REVIEW の最古日付である前日と照合する（`docs/adr/cleanup.md` ADR-006、`skills/ichy-cleanup/scripts/cleanup-reviews.sh:396-463`）。SPEC が前日だけにあり、REVIEW だけが翌日にあるセッションでは、REVIEW は前日のセッションの続きなので、ずれは起きない（`/tmp` で確認した）。
- 実例: `セッション完了時のコミット`。2026-12-12 に ASK 001・SPEC 002・SPEC 003、2026-12-13 に REVIEW 004・SPEC 005・REVIEW 006・REVIEW 007 があった。RETRO は `session_date: 2026-12-13` で作られ、cleanup が削除できなかった。PdM が RETRO のフロントマター（`session_date` / `session_id` / `sessions`）と本文の「セッション開始日:」を手で 2026-12-12 に直して回避した。ループ出口の規則で retro は再起動できず、新しい RETRO を作ると重複する。
- なぜ今か: ichy-mode のセッションでは、レビュー指摘で SPEC を改訂すると日付をまたぐことが普通にある。そのたびに PdM の手作業が要る。
- 参照した根拠:
  - ASK: `.pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-001-ASK.md`（Q-001〜Q-003。すべて確定）
  - `skills/ichy-retrospective/scripts/new-retro-file.sh:16-66`（規則の説明）、`:207-318`（開始日・開始ファイル・材料の決定）、`:787-825`（追記）
  - `skills/ichy-retrospective/scripts/list-retro-targets.sh:12-16, 99-203`（開始日ごとの TARGET 列挙）
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh:396-465`（`session_start_date` / RETRO 索引 / `session_retro_matches`）、`:542-576, 609-620, 650-652`（KEEP 理由の分岐。RETRO ゲートは最後の `elif`）
  - `docs/adr/cleanup.md` ADR-003 / ADR-004 / ADR-005 / ADR-006 / ADR-007
  - `docs/adr/retrospective.md` ADR-003 / ADR-004 / ADR-006 / ADR-008 / ADR-014
  - `docs/adr/ichy-mode.md` ADR-003
  - `test/ichy-retrospective/test-new-retro-file.sh`、`test-list-retro-targets.sh`、`test-skill-doc.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`

## 2. ユーザーとユースケース

- 主な利用者: ichy-mode（PdM）、ichy-retrospective / ichy-cleanup の子、これらのスクリプトを直接叩く人。
- 代表的なユースケース:
  1. 前日に SPEC を書き、翌日に SPEC を改訂してレビューを閉じたセッションで、ループ出口の retro に最新 REVIEW を渡す。RETRO の開始日は前日になり、続く cleanup がそのまま削除する。
  2. 旧版の `new-retro-file.sh` が翌日の開始日で作った RETRO が残っている。cleanup のドライランが `RETRO date mismatch (retro=<翌日> session=<前日>)` で KEEP し、直すコマンドを出す。そのコマンドを叩くと RETRO の開始日が前日に直り、次の cleanup で削除できる。
  3. 直し終わった RETRO にもう一度直すコマンドを叩いても、何も変わらない。

## 3. スコープ

### やること

- `new-retro-file.sh` のセッション開始日の決定を、cleanup と同じ規則（その slug に現存する SPEC / REVIEW の最古日付）にする。渡されたレポートは、対象の slug と sessions ディレクトリを特定するためだけに使う。
- 同じ規則に合わせて、`list-retro-targets.sh` の TARGET を slug ごとに1行にする（`docs/adr/retrospective.md` ADR-008 の影響「TARGET 列挙・材料の収集・テストを同じ変更単位で揃える」に従う）。
- 既存 RETRO の開始日を直す専用スクリプト `skills/ichy-retrospective/scripts/fix-retro-start-date.sh` を足す（ichy-retrospective の成果物なので ichy-retrospective 側に置く）。
- `cleanup-reviews.sh` に、「slug の RETRO はあるが開始日が合わない」を `no RETRO` から分けた KEEP 理由と、直し方の行を足す。cleanup は RETRO を書き換えない。
- 3つのスクリプトの冒頭コメントと usage、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-cleanup/SKILL.md` を新しい規則に合わせる。
- 既存テストのうち、変わる規則を固定しているものを書き換え、新しい受け入れ基準のテストを足す。

### やらないこと

- `docs/adr/` の更新（実装後のセッション終了時に `ichy-adr` が行う。どの ADR を supersede するかは 6 節に書く）。
- ichy-mode の変更。retro に最新 REVIEW を渡す規則（`docs/adr/ichy-mode.md` ADR-003）はそのまま残す。開始日が渡すレポートに依存しなくなるので、変える必要が無い。
- cleanup による RETRO の書き換え・作成・削除。照合を緩めて「どれかの日付が合えば削除」にすること。RETRO の無いセッションを消す逃げ道フラグ（`docs/adr/cleanup.md` ADR-004）。cleanup の新しいフラグ。
- ASK だけのセッションの開始日の規則の変更（最古の ASK 日付と、その日の最小 NNN の ASK を開始点にする規則は変えない）。
- 新しいセッションの区切りを導入すること（例: 日付の空白で区切る）。現存するファイルはすべて1セッションとして扱い、セッションが分かれるのは cleanup が前のファイルを消した後か、開始ファイルが消えた後だけにする（cleanup の削除単位と同じ）。
- 同 slug の RETRO が2本以上あるときの統合（`new-retro-file.sh` の既存の統合に任せる。修正スクリプトは2本以上なら拒否する）。
- セッションファイルがすでに消えた slug の RETRO の修正（正しい開始日を求められず、cleanup もその RETRO を必要としない）。
- 開始日がずれた RETRO に対して `new-retro-file.sh` を直接叩いたときの重複の防止（下の「残るリスク」を参照）。
- RETRO 本文の決定・学びの書き直し、`date`（RETRO の作成日）・`title`・`status`・旧 `sources` の変更。

## 4. 要件

### 機能要件

- [ ] FR-001: `new-retro-file.sh` のセッション開始日 S は、対象の slug に現存する SPEC / REVIEW のファイル名日付のうち最も古い日付とする。渡されたレポートの日付と種別は S に影響しない。開始ファイルは、S の日付の SPEC / REVIEW のうち最小 NNN のファイルとし、`session_id` は `<slug>/<S>/<その NNN>` とする。SPEC / REVIEW が1件も無い slug（ASK だけのセッション）は、従来どおり最古の ASK 日付と、その日の最小 NNN の ASK を開始点にする。SPEC / REVIEW がある slug で ASK を渡したときは、従来どおり exit 1（`an ASK does not start a session when SPEC or REVIEW exists`）。
- [ ] FR-002: `new-retro-file.sh` は、対象の slug に現存する SPEC / REVIEW / ASK をすべて同じ1セッションとして扱う。「別の日付の SPEC は別セッションの開始」という規則は廃止する。旧 RETRO の `sources` の交差判定と title の探索の範囲も、この1セッション全体とする（title の優先順位「`session_id` の開始ファイル → 同じ日付で title のある最小 NNN → セッション内で title のある最小 NNN → slug」は変えない）。
- [ ] FR-003: `new-retro-file.sh` の次の既存規則は変えない。
  - 記録済みの判定（`sessions` / `session_id` の完全一致、同じ開始日でより小さい NNN が後から足され、記録済みの開始ファイルがまだ残っているとき、旧 RETRO の `sources` の交差）。
  - 記録されていないセッションは同じ slug の RETRO に追記する（`append: <path>`）。追記するセッションの開始日がより古ければ、RETRO の名前・`session_date`・`session_id` をその日付に移す。
  - 同 slug の RETRO が2本以上あるときの統合、`skip (exists)`、`--force` の範囲（1セッションだけを記録した RETRO）、`--porcelain` の行、旧 RETRO の扱い、symlink と `.pistack/sessions` の外の拒否、ファイルのモード。
  - 結果として、別のセッションとして追記されるのは、前のセッションのファイルが cleanup で消えた後（`--keep-latest` で最古のファイルが消えた後を含む）と、開始ファイルが消えた後だけになる。
- [ ] FR-004: `list-retro-targets.sh` は、対象の slug ごとに TARGET を1行だけ出す。TARGET のファイルは FR-001 の開始ファイル（S の日付の SPEC / REVIEW のうち最小 NNN。ASK だけのセッションは最古日付の最小 NNN の ASK）である。その直後に、その slug の ASK をすべて ASK 行として出す。TARGET を出す条件（cleanup のドライランの `DELETE` 行、`no RETRO for this session; run ichy-retrospective first` の KEEP 行、SPEC / REVIEW 行の `ASK not done (status=...)` の KEEP 行で選ばれた slug、かつその slug に REVIEW がある。ASK だけのセッションは従来どおり）は変えない。FR-008 の `RETRO date mismatch` の KEEP 行は TARGET にしない（RETRO はすでにあり、必要なのは蒸留ではなく開始日の修正である）。
- [ ] FR-005: 新しいスクリプト `skills/ichy-retrospective/scripts/fix-retro-start-date.sh <session file>` を足す。
  - 引数は `new-retro-file.sh` と同じ形のセッションファイル（`YYYY-MM-DD-<slug>-<NNN>-SPEC.md` / `-REVIEW.md`。SPEC / REVIEW が無い slug だけ `-ASK.md`）1つ。対象の slug と sessions ディレクトリの特定にだけ使う。オプションは `-h` / `--help` だけ。未知のオプション・引数なし・余分な引数は exit 2。
  - 正しい開始日 S と開始 NNN は FR-001 と同じ規則で求める。E は、その slug に現存する SPEC / REVIEW のファイル名日付の最大（ASK だけのセッションは ASK の最大）とする。
  - 対象の RETRO は、隣の `retrospecives/` にある、ファイル名の slug が一致する `*-RETRO.md` である。
  - RETRO が記録している開始日は、`sessions` の各値の日付部分である。`sessions` が無ければ `session_id`、それも無い旧 RETRO は `session_date` を1件として扱う（`new-retro-file.sh` の `retro_recorded_ids` と同じ）。
  - ずれている、とは「記録している開始日に S が無く、S < d ≤ E を満たす記録済みの開始日 d が1つ以上ある」ことである。この d をすべて「動かす日付」とする。
- [ ] FR-006: `fix-retro-start-date.sh` は、ずれているとき、その RETRO を次のように書き換える。
  - `sessions`: 動かす日付を持つ値を取り除き、最初に取り除いた位置に `<slug>/<S>/<開始 NNN>` を1つ入れる。ほかの値（S より前の日付の、前のセッションの値と、E より後の日付の値）は順序ごと残す。`sessions` が無かった RETRO にも、この結果を `sessions` として書く。
  - `session_date`: 書き換え後の `sessions` の日付の最小値。
  - `session_id`: 書き換え後の `sessions` のうち、日付が最小の値（同じ日付が複数あれば先に並ぶ値）。
  - ファイル名: `<新しい session_date>-<slug>-RETRO.md`。元の名前と違うときは新しい名前で書き、元のファイルを消す。新しい名前のファイルか symlink がすでにあれば、何も変えずに exit 1（`refusing to overwrite: <path>`）。
  - 本文: `## 対象セッション` 節の中（コードフェンスの外）の `- セッション開始日: <d>` と `- 追記したセッションの開始日: <d>` で、d が動かす日付のものを S に置き換える。置き換えの結果、同じ節の中で開始日が同じになった行は、最初の1行だけを残す。
  - フロントマターの上の3項目以外（`title` / `slug` / `date` / `status` / 旧 `sources` など）と、本文のほかの行は1バイトも変えない。
  - 成功時は stdout に書き換え後の RETRO の絶対パスを1行出し、stderr に `fix: <slug>: <動かした日付をカンマ区切り> -> <S>: <path>` を出して exit 0。
- [ ] FR-007: `fix-retro-start-date.sh` の冪等性と失敗時の扱い。
  - 記録している開始日に S がすでにあるときは、何も書かず、stdout に RETRO のパス、stderr に `ok (matches): <path>` を出して exit 0。直した後にもう一度叩くと、この結果になる（RETRO はバイト単位で同じ）。
  - 次のときは RETRO を変えず、stderr に1行出して exit 1。
    - slug の RETRO が無い: `no RETRO for slug: <slug>; run new-retro-file.sh first`
    - slug の RETRO が2本以上ある: `multiple RETROs for slug: <slug>; run new-retro-file.sh to merge them first`
    - ずれていない（記録済みの開始日がすべて S より前、または E より後）: `no recorded start date to move (session=<S>); run new-retro-file.sh for a new session`
    - 対象ファイルが無い、セッション名でない、`.pistack/sessions` の外、symlink（sessions ディレクトリ・`.pistack`・`retrospecives`・RETRO のいずれか）、SPEC / REVIEW がある slug で ASK を渡した: `new-retro-file.sh` と同じ文言の方針で拒否する。
  - 書き込みは同じディレクトリの一時ファイルに書いてから `mv` で置き換え、モード 600 にする。途中で失敗したら一時ファイルを消し、元の RETRO は変えない。
  - git を呼ばない。RETRO が git 管理下か `.pistack/` の未追跡かで振る舞いを変えない。コミットは呼び出し側が `scripts/commit-mode.sh` の結果に従って行う（git 管理下の RETRO の改名は、作業ツリーでは元の名前の削除と新しい名前の追加に見える）。
  - セッションファイル（SPEC / REVIEW / ASK）を読むだけで、変えない・消さない。
- [ ] FR-008: `cleanup-reviews.sh` は、RETRO ゲート（`session_retro_matches` が偽になる最後の `elif`）で、理由を次の2つに分ける。
  - その slug の RETRO（フロントマターの `slug` が一致する `*-RETRO.md`）が記録している開始日（`session_date` と `sessions` の各値の日付。既存の索引と同じ）に、セッション開始日 S（既存の `session_start_date`）が無く、S < d ≤ E（E はその slug に現存する SPEC / REVIEW の最大日付。ASK だけのセッションは ASK の最大日付）を満たす d が1つ以上ある: `RETRO date mismatch (retro=<そのような d の最小> session=<S>); run fix-retro-start-date.sh`
  - それ以外（RETRO が無い、別 slug、記録済みの開始日がすべて S より前、または E より後）: 従来どおり `no RETRO for this session; run ichy-retrospective first`
  - この分け方は SPEC / REVIEW 行、ASK / ARENA 行、ASK だけのセッションの行で同じにする。分岐の位置（既存のすべての KEEP 理由より後）は変えない。`--porcelain` の `KEEP` 行の第5列にこの理由がそのまま入る。DELETE の条件は変えない（S が記録されていれば従来どおり削除する）。
- [ ] FR-009: `cleanup-reviews.sh` は、FR-008 の `RETRO date mismatch` で KEEP した行が1つ以上ある slug ごとに、直し方の行を1行出す。
  - 書式: `fix: <slug>: RETRO start date <retro の d> -> <S>: bash <fix-retro-start-date.sh の絶対パス> <開始ファイルの絶対パス>`
  - `fix-retro-start-date.sh` の絶対パスは、`cleanup-reviews.sh` のディレクトリから `../../ichy-retrospective/scripts/fix-retro-start-date.sh` を解決した値（`list-retro-targets.sh` が cleanup を参照するのと同じ、スキルディレクトリどうしの相対位置）。開始ファイルは FR-001 の開始ファイル。
  - 出す位置は、ファイルごとの行のあと、要約行（`nothing to delete ...` / `dry run: ...` / `deleted ...`）の前。`--porcelain` では要約行と同じく stderr に出し、stdout はファイルごとの行だけのままにする。ドライランと `--apply` の両方で出す。`--slug` で外した slug と、全ファイルが `SKIP [busy]` の slug には出さない。
  - 終了コードは変えない。
- [ ] FR-010: 文書を新しい規則に合わせる。
  - `new-retro-file.sh` / `list-retro-targets.sh` / `cleanup-reviews.sh` の冒頭コメントと usage。`fix-retro-start-date.sh` の冒頭コメントと usage を書く。
  - `skills/ichy-retrospective/SKILL.md`: セッション開始日の規則（現存する SPEC / REVIEW の最古日付、全ファイルが1セッション）、TARGET は slug ごとに1行、`fix-retro-start-date.sh` の使いどころ（cleanup が `RETRO date mismatch` を出したとき。retro を再実行しない理由）と結果の読み方。「別の日付の SPEC は別セッションの開始」「同じ slug の TARGET が複数あるときは開始日の古い順に」の記述を消す。
  - `skills/ichy-cleanup/SKILL.md`: KEEP 理由の一覧と RETRO ゲートの説明に `RETRO date mismatch` と `fix:` 行、直し方（`fix-retro-start-date.sh` を叩いてから cleanup をやり直す。cleanup は RETRO を書き換えない）を足す。`--keep-latest` で最古のファイルを消した残りは従来どおり `no RETRO` になることを残す。

### 非機能要件

- [ ] NFR-001: bash 3.2 で動く（`scripts/verify-bash32.sh` の対象。連想配列・`mapfile`・`${var,,}` などを使わない）。
- [ ] NFR-002: RETRO にセッションファイルのパスもファイル名も書かない（`docs/adr/retrospective.md` ADR-007）。`fix-retro-start-date.sh` も書き換えで新しく書かない。
- [ ] NFR-003: cleanup の KEEP 理由は監査できる英語1文で、テストで文字列を固定する（`docs/adr/cleanup.md` ADR-004）。
- [ ] NFR-004: cleanup の既存の出力文言・終了コード・porcelain の列は、FR-008 / FR-009 で足すもの以外は変えない。
- [ ] NFR-005: ソースに pistack のセッションの中でしか辿れない根拠（`Q-###` / `R-###` / この SPEC の ID）を書かない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [ ] AC-001: 複数日セッションで最古日付を記録する。`2026-12-12-x-001-ASK.md`（done）、`2026-12-12-x-002-SPEC.md`、`2026-12-12-x-003-SPEC.md`、`2026-12-13-x-004-REVIEW.md`、`2026-12-13-x-005-SPEC.md`、`2026-12-13-x-006-REVIEW.md` があり RETRO が無い状態で、`new-retro-file.sh <...-006-REVIEW.md>` を実行すると、`retrospecives/2026-12-12-x-RETRO.md` ができ、`session_date: 2026-12-12`、`session_id: "x/2026-12-12/2"`、`sessions` が `x/2026-12-12/2` の1件、本文に `- セッション開始日: 2026-12-12` がある。`2026-12-13-x-RETRO.md` はできない。
- [ ] AC-002: 渡すレポートに依存しない。AC-001 と同じファイルで、`...-002-SPEC.md`・`...-005-SPEC.md`・`...-006-REVIEW.md` のどれを渡しても、同じ RETRO のパスと同じ `session_id` になる。2回目以降は `skip (exists)` で RETRO は変わらない。
- [ ] AC-003: 既存の追記規則を保つ。(a) 前のセッションのファイルを消した後の同 slug の新しいセッションは、同じ RETRO に追記され `sessions` に新しい開始日が足される。(b) RETRO を作った後に、より前の日付の SPEC を足して実行すると、追記されて RETRO の名前と `session_date` がその日付に移る。(c) 同じ日付でより小さい NNN が後から足されても、記録済みの開始ファイルが残っていれば同じセッションのまま。(d) 前の日付のファイルが残ったまま、後の日付の SPEC を足して後の日付のファイルを渡すと、追記されず `skip (exists)` になる（旧規則では追記だった。意図した変更）。
- [ ] AC-004: TARGET は slug ごとに1行。AC-001 のファイルに cleanup が KEEP する理由が `no RETRO` だけの状態で、`list-retro-targets.sh` は `TARGET x <...-002-SPEC.md>` を1行だけ出し、その後に `ASK x <...-001-ASK.md>` を出す。同じ slug に前日と翌日の SPEC があり、ASK が両方の日付にあるときも、TARGET は1行で、ASK 行はその slug の ASK すべてになる。
- [ ] AC-005: 遡及修正。AC-001 のファイルと、旧版が作った形の RETRO（`2026-12-13-x-RETRO.md`、`session_date: 2026-12-13`、`session_id: "x/2026-12-13/4"`、`sessions` が `x/2026-12-13/4` の1件、本文に `- セッション開始日: 2026-12-13`、ほかに手書きの決定ブロックと `date` / `title` / `status`）がある状態で、`fix-retro-start-date.sh <...-006-REVIEW.md>` を実行すると exit 0。`2026-12-12-x-RETRO.md` だけが残り（`2026-12-13-x-RETRO.md` は無い）、`session_date: 2026-12-12`、`session_id: "x/2026-12-12/2"`、`sessions` が `x/2026-12-12/2` の1件、本文の開始日が `2026-12-12` になる。stdout は新しいパス、stderr に `fix: x: 2026-12-13 -> 2026-12-12:` がある。手書きの決定ブロックと `date` / `title` / `status` は変わらない。モードは 600。
- [ ] AC-006: 冪等性。AC-005 の後に同じコマンドをもう一度実行すると exit 0、stderr に `ok (matches):`、RETRO はバイト単位で同じ（`cmp` で判定）。どのセッションファイルを渡しても同じ。
- [ ] AC-007: `sessions` が複数ある RETRO。`sessions` が `x/2026-11-01/1`（前のセッション。ファイルは消えている）と `x/2026-12-13/4`、`session_id: "x/2026-11-01/1"`、`session_date: 2026-11-01`、本文に `- セッション開始日: 2026-11-01` と `- 追記したセッションの開始日: 2026-12-13` がある RETRO（`2026-11-01-x-RETRO.md`）に対して修正すると、`sessions` は `x/2026-11-01/1` と `x/2026-12-12/2` の順、`session_id` と `session_date` とファイル名は 2026-11-01 のまま、追記行は `- 追記したセッションの開始日: 2026-12-12` になる。`sessions` に `x/2026-12-13/4` と `x/2026-12-13/5` のように動かす日付の値が2つあるときは、`x/2026-12-12/2` の1つにまとまり、同じ開始日になった追記行は1行だけ残る。
- [ ] AC-008: 修正の失敗では何も変えない。(a) RETRO が無い、(b) slug の RETRO が2本ある、(c) 記録済みの開始日がすべて S より前（例: `--keep-latest` で最古のファイルが消えた残り）、(d) 改名先がすでにある、のそれぞれで exit 1、FR-007 の文言が stderr にあり、`retrospecives/` の中身（ファイル名と内容）が実行前と同じで、一時ファイルが残らない。引数なしと未知のオプションは exit 2。`.pistack/sessions` の外と symlink は exit 1。
- [ ] AC-009: cleanup が `RETRO date mismatch` で KEEP する。AC-001 のファイル（REVIEW はすべて解決済み、ASK は done）と AC-005 の修正前の RETRO がある状態で、`cleanup-reviews.sh --apply` は1件も消さず、SPEC / REVIEW / ASK のすべての行が `RETRO date mismatch (retro=2026-12-13 session=2026-12-12); run fix-retro-start-date.sh` で KEEP し、`no RETRO for this session` を含まない。`fix: x: RETRO start date 2026-12-13 -> 2026-12-12: bash <絶対パス>/fix-retro-start-date.sh <絶対パス>/2026-12-12-x-002-SPEC.md` の行が1行だけ出る。`--porcelain` では stdout の各 `KEEP` 行の第5列がその理由に一致し、`fix:` 行は stdout に無く stderr にある。
- [ ] AC-010: 修正後に削除できる。AC-009 の状態で、`fix:` 行のコマンドを実行してから `cleanup-reviews.sh --apply` を実行すると、その slug の SPEC / REVIEW / ASK がすべて消え、RETRO は残る。retro → cleanup の流れでも、新しい `new-retro-file.sh` で作った RETRO（AC-001）なら、修正なしで1回目の cleanup が削除する。
- [ ] AC-011: 既存の KEEP 理由の優先順位を壊さない。AC-009 の状態に次を1つずつ足すと、理由はそれぞれ従来の理由になり `RETRO date mismatch` にならない: 未解決の REVIEW（`unresolved ...` / `session unresolved ...`）、done でない ASK（`ASK not done (status=...)`）、最新が未レビューの SPEC（`newer SPEC pending review` 系）、`--keep-latest` の最新1件、`--keep-superseded` の superseded。
- [ ] AC-012: `no RETRO` のままのケース。(a) RETRO が無い、(b) 別 slug の RETRO だけ、(c) 記録済みの開始日がすべて S より前（後続セッション、`--keep-latest` の残り）、(d) 記録済みの開始日が E より後だけ（既存テストの「別 session_date」）では、理由は従来どおり `no RETRO for this session; run ichy-retrospective first` で、`fix:` 行は出ない。
- [ ] AC-013: `list-retro-targets.sh` は `RETRO date mismatch` の KEEP 行の slug を TARGET にしない。同じディレクトリの `no RETRO` の slug と DELETE の slug は従来どおり TARGET になる。
- [ ] AC-014: 既存の `docs/adr` の規則と矛盾しない（下の既存テストが、6 節の書き換え対象を除いてそのまま緑）。cleanup ADR-003（slug と `session_date` / `sessions` の日付の一致で削除）・ADR-006（SPEC / REVIEW の最古日付、ASK だけは最古の ASK）・ADR-007（理由の優先順位）、ichy-mode ADR-003（retro には最新 REVIEW を渡す。AC-001 / AC-002 が最新 REVIEW を渡して最古日付になることを固定する）、retrospective ADR-003（同じ slug は1本、後続は追記。AC-003）。
- [ ] AC-015: 文書の契約。`skills/ichy-retrospective/SKILL.md` に `fix-retro-start-date.sh` と `RETRO date mismatch` があり、「別の日付の SPEC は別セッションの開始」と「開始日の古い順に1つずつ処理し」が無い。`skills/ichy-cleanup/SKILL.md` に `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` と `fix-retro-start-date.sh` がある。3つのスクリプトの usage（`-h`）が新しい規則を説明している（`fix-retro-start-date.sh -h` は exit 0）。
- [ ] AC-016: `./scripts/verify.sh` が通る。docker がある環境では `./scripts/verify-bash32.sh` も通る。

## 6. 設計方針

- 変更するファイル / モジュール:
  - `skills/ichy-retrospective/scripts/new-retro-file.sh`: `start_dates` / `session_start` / `next_start` / `first_start` の算出を、「SPEC / REVIEW があれば、その最古日付を唯一の開始日にする。無ければ最古の ASK 日付」に置き換える。材料（`sources`）と title 探索の `in_session` は slug の全ファイルにする。追記・統合・skip・`--force` の処理には触らない。冒頭コメントと usage を直す。
  - `skills/ichy-retrospective/scripts/list-retro-targets.sh`: slug ごとの開始日ループを1回にする（開始日は上と同じ規則）。ASK 行はその slug の ASK すべて。`RETRO date mismatch` 行は既存の `case` のどのパターンにも一致しないので、読み取り側は変えずに対象外になる（テストで固定する）。冒頭コメントを直す。
  - `skills/ichy-retrospective/scripts/fix-retro-start-date.sh`（新規）: FR-005〜FR-007。フロントマターの読み取り（`retro_frontmatter_field` 相当）と書き換え（`rewrite_frontmatter` 相当）、`install_retro`（一時ファイル + `mv` + 600）、symlink と `.pistack/sessions` の検査は `new-retro-file.sh` と同じ書き方にする。共通化のためのライブラリ切り出しは、テスト可能にする最小の範囲を超えるのでしない（重複は許す）。
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh`: RETRO 索引の作り方は変えない。`session_retro_matches` が偽のとき、slug の最大日付 E と索引の日付から mismatch を判定する関数（例: `session_retro_mismatch <slug>`。`<d>` を出す）を足し、3か所の `reason="$retro_keep_reason"` をその結果で分ける。mismatch の slug・d・S・開始ファイルを覚えておき、要約行の直前に `fix:` 行を出す（porcelain では `exec 3>&1 1>&2` の後なので stderr に出る）。冒頭コメントと usage に1段落足す。
  - `skills/ichy-retrospective/SKILL.md`、`skills/ichy-cleanup/SKILL.md`: FR-010。
  - テスト: 7 節。
- 既存パターンとの整合:
  - セッション開始日の定義は cleanup の `session_start_date` と同じになる。「現存するファイルが1セッション」は cleanup の削除単位（slug 全体、日付で分割しない。cleanup ADR-005 の影響）と同じである。
  - cleanup は RETRO を読むだけで書かない（cleanup ADR-001 / ADR-003）。修正は ichy-retrospective のスクリプトが行い、cleanup はコマンドを示すだけにする。
  - cleanup の新しい理由は既存の RETRO ゲートの位置で分けるだけなので、既存の KEEP 理由の優先順位（cleanup ADR-007 / ADR-015）は変わらない。
  - mismatch を「S < d ≤ E」に限るのは、`no RETRO` の既存の意味を保つためである。d < S は前のセッションだけを記録した RETRO（後続セッションや `--keep-latest` の残り。cleanup ADR-006 の影響）で、必要なのは蒸留（追記）である。d > E は現存するファイルより後の日付で、このセッションの記録ではない。S < d ≤ E だけが「このセッションを記録したが開始日を後ろにずらした」形である。
- ADR との関係（ADR の更新はこの実装では行わない。実装後のセッション終了時に `ichy-adr` が行う）:
  - supersede する: `docs/adr/retrospective.md` ADR-008（セッション開始日は SPEC がある日付。別の日付の SPEC は別セッション。TARGET も1セッション1行）。新しい決定は「開始日はその slug に現存する SPEC / REVIEW の最古日付で、現存するファイルはすべて1セッション。TARGET は slug ごとに1行」。ASK だけのセッションの部分と「同じ日付でより小さい NNN」の部分は引き継ぐ。
  - supersede する: `docs/adr/cleanup.md` ADR-003 の KEEP 理由の部分（振り返り済みでないセッションは一律 `no RETRO ...`）。一致の判定（slug と `session_date` / `sessions` の日付）はそのまま引き継ぎ、「RETRO はあるが開始日が S < d ≤ E でずれている」を `RETRO date mismatch ...` と `fix:` 行に分ける決定を足す。
  - 変えない（矛盾しない）: cleanup ADR-004（逃げ道フラグなし。修正スクリプトは削除せず、RETRO があることが前提）、ADR-005、ADR-006（新しい retro がこの定義に揃う）、ADR-007（ゲートの位置は同じ）、ichy-mode ADR-003（最新 REVIEW を渡す規則のままで正しい開始日になる）、retrospective ADR-003（1本に追記）・ADR-006（`--force` の範囲）・ADR-007（パスを書かない）。retrospective ADR-004 / ADR-014（対象は DELETE 行・`no RETRO` の KEEP 行・`ASK not done` の KEEP 行）は文言どおりに保たれる。ただし、旧版では `no RETRO` として対象になっていた「開始日がずれた RETRO を持つセッション」は、新しい理由になるので対象から外れる。これは retro の再実行による重複を避けるための意図した変更であり、`ichy-adr` が ADR-004 / ADR-014 の影響に書き足すかを判断する。
- データ・API・権限:
  - 新しい CLI: `fix-retro-start-date.sh <session file>`。終了コード 0（修正した / すでに一致）、1（拒否・失敗。RETRO は不変）、2（引数誤り）。
  - cleanup の新しい出力: KEEP 理由 `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` と、slug ごとの `fix: ...` 行。
  - RETRO のフロントマターの形（`session_date` / `session_id` / `sessions`）は変えない。
- 代替案と却下理由:
  - ichy-mode が retro に最古の SPEC を渡す: ichy-mode ADR-003 を supersede することになり、ほかの起動経路（単独起動・人の直接実行）では直らない。ASK の回答で却下（Q-001）。
  - cleanup が開始日のずれを許して削除する: 照合を緩めると未蒸留の後続セッションを消しうる。ASK の回答で却下（Q-001 / Q-003）。
  - cleanup が RETRO を自動で直してから削除する: 他スキルの成果物を cleanup が書き換え、不可逆な削除の前に人へ返さない。ASK の回答で却下（Q-003）。
  - 遡及修正を `new-retro-file.sh --force` や retro の再実行で行う: `--force` は1セッションの RETRO を雛形で作り直して蒸留を失う。再実行は追記になり、同じセッションの蒸留が重複する。
  - 旧規則（SPEC の日付ごとのセッション）を残し、cleanup 側を開始日ごとに照合する: cleanup の削除単位は slug 全体なので、開始日ごとの照合は削除単位と合わない。cleanup ADR-005 / ADR-006 を広く覆すことになる。
- 残るリスク（非ブロッキング）:
  - 開始日がずれた RETRO に、`fix-retro-start-date.sh` ではなく `new-retro-file.sh` を直接叩くと、新しい開始日のセッションとして追記され（RETRO は古い日付へ改名される）、cleanup は通るが同じセッションの蒸留が二重になりうる。既定の対象列挙（FR-004）はこのセッションを出さないので、通常の経路では起きない。
  - S < d ≤ E の判定は日付だけを見るので、同じ日付範囲に別の正当な記録がある珍しい形は区別できない。その場合も修正スクリプトは `sessions` の該当値を S に寄せるだけで、本文の決定は消さない。

## 7. テスト計画

既存の流儀に合わせる。`test/ichy-retrospective/test-*.sh` と `test/ichy-cleanup/test-*.sh` は、`mktemp -d` の中に `.pistack/sessions` を作り、`fail` / `assert_contains` / `assert_status` で判定する bash スクリプトである。新しいテストファイルは `test/ichy-retrospective/test-fix-retro-start-date.sh` の1本だけにする（`scripts/verify.sh` は `test/<name>/test-*.sh` を自動で拾う）。

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | `test-new-retro-file.sh` に「複数日・SPEC 改訂あり」の節を足し、最新 REVIEW を渡す | 最古日付の RETRO、`session_id` は最古日付の最小 NNN |
| AC-002 | integration | 同じ節で SPEC / 改訂 SPEC / REVIEW を順に渡す | 同じパス・同じ id、2回目以降は `skip (exists)` |
| AC-003 | integration | 既存の追記・改名・小さい NNN の節を残し、「ファイルを残したまま別開始日」の節を skip に書き換える | (a)〜(c) は従来どおり、(d) は `skip (exists)` |
| AC-004 | integration | `test-list-retro-targets.sh` の同居・ASK 振り分けの節を書き換える | slug ごとに TARGET 1行、ASK はその slug のすべて |
| AC-005 | integration | `test-fix-retro-start-date.sh`: 旧版の形の RETRO を手で置いて修正 | 改名・3項目・本文の開始日、ほかの行は不変、600 |
| AC-006 | integration | 同上の後に再実行（渡すファイルを変えて2回） | `ok (matches)`、`cmp` で同一 |
| AC-007 | integration | `sessions` 複数（前のセッション + ずれ1件 / ずれ2件） | 該当値だけ S に寄せる、順序と前の値を保つ、追記行の重複を落とす |
| AC-008 | integration | 失敗ケース4種と引数誤り・外部パス・symlink | exit 1 / 2、`retrospecives/` の一覧と内容が不変、一時ファイルなし |
| AC-009 | integration | `test-cleanup-reviews.sh` に mismatch の節を足す（通常出力と `--porcelain`） | 全行が mismatch 理由で KEEP、`fix:` 行1行、porcelain の stdout に `fix:` なし |
| AC-010 | integration | 同じ節で `fix:` 行のコマンドを実行して `--apply`。retro → cleanup の流れの節も足す | slug のファイルが全削除、RETRO は残る |
| AC-011 | integration | mismatch の状態に既存の KEEP 理由を1つずつ足す | 既存の理由が優先される |
| AC-012 | integration | 既存の `retro-missing` / `retro-other-slug` / `retro-other-date` / `retro-sessions` / `--keep-latest` の残りの節 | 従来どおり `no RETRO`、`fix:` 行なし |
| AC-013 | integration | `test-list-retro-targets.sh` に mismatch の slug と `no RETRO` の slug を並べる節を足す | mismatch の slug は TARGET に出ない |
| AC-014 | integration | 既存テスト全体（書き換え対象を除く） | 緑のまま |
| AC-015 | unit | `test-skill-doc.sh` の need / forbid を更新。ichy-cleanup の文書契約（`test-cleanup-reviews.sh` か既存の doc テスト）に新しい理由を足す | 文言が揃う |
| AC-016 | e2e | `./scripts/verify.sh`（docker があれば `./scripts/verify-bash32.sh`） | 通る |

- 書き換える既存テスト（旧規則を固定しているため。ADR-008 の supersede に伴う意図した変更）:
  - `test/ichy-retrospective/test-new-retro-file.sh`: 「ファイルを残したまま、別開始日の同 slug セッションは同じ RETRO に追記する」「より小さい NNN がより後の日付にある同居セッションも、同じ RETRO に追記する」「後のセッション側の続き番号（REVIEW）を対象にしても、その開始日で追記する」「実運用の採番（後発ほど NNN が大きい）で同居する同 slug も1本」「3 ファイル構成（A=001@08-01、B=002/003@09-09）でも1本」「逆順: B の RETRO だけがあり A を蒸留すると、A の開始日へ改名して追記する」の各節。ほかの節も、実装時に落ちたものは旧規則を固定していないかを確かめてから直す。
  - `test/ichy-retrospective/test-list-retro-targets.sh`: 「同居する同 slug は、開始日ごとに1行」と「同居する2セッションでは、ASK はそれぞれの TARGET にだけ付く」の節。
  - `test/ichy-retrospective/test-skill-doc.sh`: 「別の日付の SPEC は別セッションの開始だが、…」と「開始日の古い順に1つずつ処理し、同じ RETRO に追記する」の need を、新しい規則の文言の need と旧文言の forbid に替える。
  - `test/ichy-cleanup/test-cleanup-reviews.sh`: 「session_date は最古の SPEC / REVIEW 日付。slug は分割しない」の節（REVIEW 01-01 と 01-02、RETRO 01-02）。前半の期待理由が `no RETRO` から `RETRO date mismatch (retro=2025-01-02 session=2025-01-01); run fix-retro-start-date.sh` に変わる（削除しないこと、後半の削除は同じ）。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし（自動テストで判定する）。

## 8. 未解決の質問

- なし（判断は ASK の Q-001〜Q-003 で確定。SPEC で決めた細部は次の前提で置いた）
- [x] Q-001 [non-blocking] 修正スクリプトの名前と置き場所（置いた前提: `skills/ichy-retrospective/scripts/fix-retro-start-date.sh`。RETRO は ichy-retrospective の成果物なので、ichy-retrospective 側に置く）
- [x] Q-002 [non-blocking] cleanup の理由の文言（置いた前提: 例示の `RETRO date mismatch (retro=<date> session=<date>)` に `; run fix-retro-start-date.sh` を足した英語1文。完全なコマンドは slug ごとの `fix:` 行に出す）
- [x] Q-003 [non-blocking] 「ずれ」の範囲（置いた前提: S < d ≤ E だけを mismatch にし、d < S と d > E は従来の `no RETRO` のまま。`no RETRO` の既存の意味と対象列挙を保つため）
- [x] Q-004 [non-blocking] TARGET の列挙を変えるか（置いた前提: 変える。開始日の規則を揃える変更は TARGET 列挙と同じ単位で行う、という retrospective ADR-008 の影響に従う）

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル:
- 検証コマンドと結果:
- 残課題:

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-13 | 002 | 初版（仕様のみ。status: ready） |
