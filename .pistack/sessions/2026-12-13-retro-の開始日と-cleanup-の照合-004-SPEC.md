---
title: "RETRO の開始日と cleanup の照合"
slug: "retro-の開始日と-cleanup-の照合"
number: 004
date: 2026-12-13
owner: "agent"
status: implemented
supersedes: ["2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md"]
---

# SPEC: RETRO の開始日と cleanup の照合

## 1. 目的と背景

- 解決する問題: `new-retro-file.sh` が RETRO に記録する「セッション開始日」と、`cleanup-reviews.sh` が照合する「セッション開始日」（その slug に現存する SPEC / REVIEW の最古日付）が、複数日にまたがるセッションでずれる。ずれると cleanup は `no RETRO for this session; run ichy-retrospective first` で KEEP し続け、セッションを削除できない。RETRO はあるのに「RETRO が無い」と言うので、原因にも気づけない。
- 起きる条件（再現済み）: 同じ slug に、前日の SPEC と、翌日の SPEC（改訂版）がある。`new-retro-file.sh` は「SPEC がある日付」をすべて開始日の候補にし、渡されたレポートの日付以下で最も新しい候補を開始日にする（`skills/ichy-retrospective/scripts/new-retro-file.sh:207-273`）。ichy-mode はループ出口の retro に最新の `*-REVIEW.md` を渡す（`docs/adr/ichy-mode.md` ADR-003）。そのため開始日は翌日になる。cleanup は SPEC / REVIEW の最古日付である前日と照合する（`docs/adr/cleanup.md` ADR-006、`skills/ichy-cleanup/scripts/cleanup-reviews.sh:396-463`）。SPEC が前日だけにあり、REVIEW だけが翌日にあるセッションでは、REVIEW は前日のセッションの続きなので、ずれは起きない（`/tmp` で確認した）。
- 旧版の蒸留の範囲: 旧版の規則では、開始日 d のセッションの材料は d 以上・次の開始日未満のファイルだけである。d より前の日付の SPEC / REVIEW / ASK は別セッションとして材料から外れる（`new-retro-file.sh:280-302`、`skills/ichy-retrospective/SKILL.md:43`）。そのため、開始日がずれた RETRO は、日付がずれているだけでなく、S（正しい開始日）以上 d 未満のファイルを蒸留していない。日付だけを書き換えると、cleanup はそれらを蒸留しないまま消す（cleanup ADR-003 が却下した結果）。遡及修正は、その範囲の蒸留を済ませてから日付を書き換える。
- 実例: `セッション完了時のコミット`。2026-12-12 に ASK 001・SPEC 002・SPEC 003、2026-12-13 に REVIEW 004・SPEC 005・REVIEW 006・REVIEW 007 があった。RETRO は `session_date: 2026-12-13` で作られ、cleanup が削除できなかった。PdM が RETRO のフロントマター（`session_date` / `session_id` / `sessions`）と本文の「セッション開始日:」を手で 2026-12-12 に直して回避した。ループ出口の規則で retro は再起動できず、新しい RETRO を作ると重複する。
- なぜ今か: ichy-mode のセッションでは、レビュー指摘で SPEC を改訂すると日付をまたぐことが普通にある。そのたびに PdM の手作業が要る。
- 参照した根拠:
  - ASK: `.pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-001-ASK.md`（Q-001〜Q-003。すべて確定）
  - REVIEW: `.pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-003-REVIEW.md`（SPEC 002 への指摘 R-001〜R-005。この版で反映した）
  - `skills/ichy-retrospective/scripts/new-retro-file.sh:16-66`（規則の説明）、`:207-318`（開始日・開始ファイル・材料の決定）、`:420-466`（記録済みの判定）、`:468-518`（`rewrite_frontmatter` / `retro_body`。行の並べ替えと CR の除去）、`:739-826`（統合と追記）、`:972-975`（RETRO の `date` は作成日）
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
  2. 旧版の `new-retro-file.sh` が翌日の開始日で作った RETRO が残っている。cleanup のドライランが `RETRO date mismatch (retro=<翌日> session=<前日>)` で KEEP し、直すコマンドを出す。そのコマンドは RETRO を変えずに、旧版が蒸留していないファイルの件数と日付を報告する（exit 3）。ichy-retrospective がそのファイルを読んで既存 RETRO に蒸留を足し、`--distilled` を付けて叩き直すと、RETRO の開始日が前日に直る。次の cleanup で削除できる。
  3. 直し終わった RETRO にもう一度直すコマンドを叩いても、何も変わらない。
  4. 1日目に RETRO を作った後、同じタイトルで3日目に SPEC を改訂し REVIEW を閉じる。ループ出口の retro は、RETRO の作成日より後に足された分を後続セッションとして追記する。ichy-retrospective はその分だけを蒸留し、続く cleanup が削除する。

## 3. スコープ

### やること

- `new-retro-file.sh` のセッション開始日の決定を、cleanup と同じ規則（その slug に現存する SPEC / REVIEW の最古日付）にする。渡されたレポートは、対象の slug と sessions ディレクトリを特定するためだけに使う。
- `new-retro-file.sh` に、RETRO を作った後に足された後日の SPEC / REVIEW を後続セッションとして追記する規則を足す（記録済みの開始日が一致しても、後日分を `skip (exists)` にしない）。
- 同じ規則に合わせて、`list-retro-targets.sh` の TARGET を slug ごとに1行にする（`docs/adr/retrospective.md` ADR-008 の影響「TARGET 列挙・材料の収集・テストを同じ変更単位で揃える」に従う）。
- 既存 RETRO の開始日を直す専用スクリプト `skills/ichy-retrospective/scripts/fix-retro-start-date.sh` を足す（ichy-retrospective の成果物なので ichy-retrospective 側に置く）。書き換えは、旧版が蒸留していないファイルの蒸留が済んだことを `--distilled` で示したときだけ行う。
- `cleanup-reviews.sh` に、「slug の RETRO はあるが開始日が合わない」を `no RETRO` から分けた KEEP 理由と、直し方の行を足す。cleanup は RETRO を書き換えない。
- 3つのスクリプトの冒頭コメントと usage、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-cleanup/SKILL.md` を新しい規則に合わせる。
- 既存テストのうち、変わる規則を固定しているものを書き換え、新しい受け入れ基準のテストを足す。

### やらないこと

- `docs/adr/` の更新（実装後のセッション終了時に `ichy-adr` が行う。どの ADR を supersede するかは 6 節に書く）。
- ichy-mode の変更。retro に最新 REVIEW を渡す規則（`docs/adr/ichy-mode.md` ADR-003）はそのまま残す。開始日が渡すレポートに依存しなくなるので、変える必要が無い。`RETRO date mismatch` を見た PdM が ichy-retrospective を名指しで起動する手順は、ichy-cleanup / ichy-retrospective の SKILL.md に書き、ichy-mode の SKILL.md は変えない。
- cleanup による RETRO の書き換え・作成・削除。照合を緩めて「どれかの日付が合えば削除」にすること。RETRO の無いセッションを消す逃げ道フラグ（`docs/adr/cleanup.md` ADR-004）。cleanup の新しいフラグ。cleanup が RETRO の `date` を読んで後日分を検出すること（6 節の代替案）。
- ASK だけのセッションの開始日の規則の変更（最古の ASK 日付と、その日の最小 NNN の ASK を開始点にする規則は変えない）。
- 新しいセッションの区切りを導入すること（例: 日付の空白で区切る）。現存するファイルは、RETRO の作成後に足された分を除いて1セッションとして扱う。
- 同 slug の RETRO が2本以上ずれているときの、修正スクリプトによる統合（拒否して、ichy-retrospective の SKILL.md の手順に任せる。FR-007）。
- セッションファイルがすでに消えた slug の RETRO の修正（正しい開始日を求められず、cleanup もその RETRO を必要としない）。
- 修正スクリプトが蒸留の中身を書くこと、蒸留が済んだかを中身から判定すること（蒸留は ichy-retrospective のエージェントが書き、`--distilled` で申告する）。
- RETRO 本文の決定・学びの書き直し、`date`（RETRO の作成日）・`title`・`status`・旧 `sources` の変更。

## 4. 要件

### 機能要件

- [x] FR-001: `new-retro-file.sh` のセッション開始日 S は、対象の slug に現存する SPEC / REVIEW のファイル名日付のうち最も古い日付とする。渡されたレポートの日付と種別は S に影響しない。開始ファイルは、S の日付の SPEC / REVIEW のうち最小 NNN のファイルとし、`session_id` は `<slug>/<S>/<その NNN>` とする。SPEC / REVIEW が1件も無い slug（ASK だけのセッション）は、従来どおり最古の ASK 日付と、その日の最小 NNN の ASK を開始点にする。SPEC / REVIEW がある slug で ASK を渡したときは、従来どおり exit 1（`an ASK does not start a session when SPEC or REVIEW exists`）。
- [x] FR-002: `new-retro-file.sh` は、対象の slug に現存する SPEC / REVIEW / ASK をすべて同じ1セッションとして扱う（FR-003 の後日分の追記を除く）。「別の日付の SPEC は別セッションの開始」という規則は廃止する。旧 RETRO の `sources` の交差判定と title の探索の範囲も、この1セッション全体とする（title の優先順位「`session_id` の開始ファイル → 同じ日付で title のある最小 NNN → セッション内で title のある最小 NNN → slug」は変えない）。
- [x] FR-003: `new-retro-file.sh` の記録済みの判定と追記。
  - 次の既存規則は変えない: 記録済みの判定（`sessions` / `session_id` の完全一致、同じ開始日でより小さい NNN が後から足され、記録済みの開始ファイルがまだ残っているとき、旧 RETRO の `sources` の交差）。記録されていないセッションは同じ slug の RETRO に追記する（`append: <path>`）。追記するセッションの開始日がより古ければ、RETRO の名前・`session_date`・`session_id` をその日付に移す。同 slug の RETRO が2本以上あるときの統合、`--force` の範囲（1セッションだけを記録した RETRO）、`--porcelain` の行、旧 RETRO の扱い、symlink と `.pistack/sessions` の外の拒否、ファイルのモード。
  - 後日分の追記（新規）: S が記録済みと判定されたとき、記録の上限日 B を「RETRO の `date`（作成日）と、`retro_recorded_ids` が返す記録済みの開始日のすべてのうち最大」とする。`date` が無いか `YYYY-MM-DD` でないときは、記録済みの開始日の最大を B とする。その slug に B より後の日付の SPEC / REVIEW があれば、そのうち最古の日付 L と、L の日付の SPEC / REVIEW の最小 NNN で作る `<slug>/<L>/<その NNN>` を後続セッションとして追記する。追記は既存の追記と同じ書き方（`sessions` の末尾に足し、`## 対象セッション` に `- 追記したセッションの開始日: <L>` を足す。L > S なので名前・`session_date`・`session_id` は動かない）で行い、stderr に `append: <path>`、`later-work: <slug>: <n> file(s) dated after <B> were added after the RETRO; distill only them`、`next-decision: D-###` を出す。n は B より後の日付の SPEC / REVIEW / ASK の件数である。`--porcelain` の `status` は `appended`。
  - B より後の SPEC / REVIEW が無ければ、従来どおり `skip (exists)`。同じ日の続き（B と同じ日付に足されたファイル）は追記しない（cleanup ADR-005 の既知の限界と同じ）。
  - `--force` で記録済みの RETRO を作り直すときは、後日分の追記をしない（作り直した RETRO は slug の全ファイルを材料にし、`date` は実行日になる）。
  - 結果として、別のセッションとして追記されるのは、前のセッションのファイルが cleanup で消えた後（`--keep-latest` で最古のファイルが消えた後を含む）、開始ファイルが消えた後、RETRO の作成後に後日の SPEC / REVIEW が足された後だけになる。
- [x] FR-004: `list-retro-targets.sh` は、対象の slug ごとに TARGET を1行だけ出す。TARGET のファイルは FR-001 の開始ファイル（S の日付の SPEC / REVIEW のうち最小 NNN。ASK だけのセッションは最古日付の最小 NNN の ASK）である。その直後に、その slug の ASK をすべて ASK 行として出す。TARGET を出す条件（cleanup のドライランの `DELETE` 行、`no RETRO for this session; run ichy-retrospective first` の KEEP 行、SPEC / REVIEW 行の `ASK not done (status=...)` の KEEP 行で選ばれた slug、かつその slug に REVIEW がある。ASK だけのセッションは従来どおり）は変えない。RETRO 作成後に後日分が足された slug は、cleanup が `DELETE` と判定するので従来どおり TARGET になり、`new-retro-file.sh` が FR-003 の後日分の追記を行う。FR-008 の `RETRO date mismatch` の KEEP 行は TARGET にしない（RETRO はすでにあり、必要なのは FR-011 の手順である）。
- [x] FR-005: 新しいスクリプト `skills/ichy-retrospective/scripts/fix-retro-start-date.sh [--distilled] <session file>` を足す。
  - 引数は `new-retro-file.sh` と同じ形のセッションファイル（`YYYY-MM-DD-<slug>-<NNN>-SPEC.md` / `-REVIEW.md`。SPEC / REVIEW が無い slug だけ `-ASK.md`）1つ。対象の slug と sessions ディレクトリの特定にだけ使う。オプションは `--distilled` と `-h` / `--help` だけ。未知のオプション・引数なし・余分な引数は exit 2。
  - 正しい開始日 S と開始 NNN は FR-001 と同じ規則で求める。E は、その slug に現存する SPEC / REVIEW のファイル名日付の最大とする（ASK の日付は E に入れない）。SPEC / REVIEW が無い slug だけ、ASK のファイル名日付の最大を E とする。
  - 対象の RETRO の候補は、隣の `retrospecives/` にある、ファイル名の slug が一致する `*-RETRO.md` である。
  - RETRO が記録している開始日は、`sessions` の各値の日付部分である。`sessions` が無ければ `session_id`、それも無い旧 RETRO は `session_date` を1件として扱う（`new-retro-file.sh` の `retro_recorded_ids` と同じ）。
  - ある RETRO がずれている、とは「S < d ≤ E を満たす記録済みの開始日 d が1つ以上ある」ことである。この d をすべて、その RETRO の「動かす日付」とする。d = E は動かす。d > E と d < S は動かさない。
- [x] FR-006: `fix-retro-start-date.sh --distilled` は、FR-007 で選んだ1本の RETRO を次のように書き換える。書き換えは行単位の置換で行い、`rewrite_frontmatter` は使わない。
  - `sessions`: 動かす日付を持つ値の行を取り除き、最初に取り除いた行の位置に `  - "<slug>/<S>/<開始 NNN>"` の1行を入れる。ほかの値の行（S より前の日付の、前のセッションの値と、E より後の日付の値）は順序と書き方ごと残す。
  - `session_date`: その行の値だけを、書き換え後の `sessions` の日付の最小値にする。
  - `session_id`: その行の値だけを、書き換え後の `sessions` のうち日付が最小の値（同じ日付が複数あれば先に並ぶ値）にする。値は `"<id>"` の形で書く。
  - `sessions` が無い RETRO では、`session_id` の行の直後（それも無ければ `session_date` の行の直後）に `sessions:` と上の値の行を入れる。`session_id` が無い RETRO では、`session_date` の行の直後に `session_id:` の行を入れる。
  - 改行コード: 置き換えた行は元の行の行末（CR の有無）を保つ。入れた行は、直前の行と同じ行末にする。
  - ファイル名: `<新しい session_date>-<slug>-RETRO.md`。元の名前と違うときは新しい名前で書き、元のファイルを消す。新しい名前のファイルか symlink がすでにあれば、何も変えずに exit 1（`refusing to overwrite: <path>`）。
  - 本文: `## 対象セッション` 節の中（コードフェンスの外）の `- セッション開始日: <d>` と `- 追記したセッションの開始日: <d>` で、d が動かす日付の行の値を S に置き換える。置き換えの結果、同じ節の中で開始日が同じになった行は、最初の1行だけを残す。
  - 上の行以外は、フロントマター（`title` / `slug` / `date` / `status` / 旧 `sources` など）も本文も、行の位置・内容・行末を1バイトも変えない。フロントマターのキーの並びも変えない。
  - 成功時は stdout に書き換え後の RETRO の絶対パスを1行出し、stderr に `fix: <slug>: <動かした日付をカンマ区切り> -> <S>: <path>` を出して exit 0。
- [x] FR-007: `fix-retro-start-date.sh` の判定の順序と失敗時の扱い。上から順に見て、最初に当てはまったものに従う。1〜5 と 7 では RETRO を何も変えない。
  1. 引数・パスの検査: 対象ファイルが無い、セッション名でない、`.pistack/sessions` の外、symlink（sessions ディレクトリ・`.pistack`・`retrospecives`・候補の RETRO のいずれか）、SPEC / REVIEW がある slug で ASK を渡した: `new-retro-file.sh` と同じ文言の方針で拒否して exit 1。
  2. 候補の RETRO が無い: stderr に `no RETRO for slug: <slug>; run new-retro-file.sh first`、exit 1。
  3. 候補のどれかが S を記録している: 何も書かず、stdout にその RETRO のパス（複数あればファイル名順の最初）、stderr に `ok (matches): <path>` を出して exit 0。`--distilled` の有無に関係しない。直した後にもう一度叩くと、この結果になる（RETRO はバイト単位で同じ）。
  4. ずれている候補が無い（記録済みの開始日がすべて S より前、または E より後）: stderr に `no recorded start date to move (session=<S>); run new-retro-file.sh for a new session`、exit 1。
  5. ずれている候補が2本以上ある: stderr に FR-011 の `undistilled:` 行（記録済みの開始日は全候補の和で数える）と、`multiple RETROs record a moved start date for slug: <slug>; run ichy-retrospective to merge them` を出して exit 1。文言に `new-retro-file.sh` を含めない。
  6. ずれている候補が1本だけ: それを対象にする。ずれていない候補（S より前だけ、または E より後だけを記録した RETRO）はバイト単位で変えない。対象の `date` が無いか `YYYY-MM-DD` でないときは、stderr に `no date in RETRO frontmatter: <path>; add its creation date as date: first`、exit 1。
  7. `--distilled` が無い: FR-011 に従って exit 3。
  8. `--distilled` がある: FR-006 に従って書き換える。
  - 書き込みは同じディレクトリの一時ファイルに書いてから `mv` で置き換え、モード 600 にする。途中で失敗したら一時ファイルを消し、元の RETRO は変えない。
  - 終了コード: 0（書き換えた / すでに一致）、1（拒否・失敗）、2（引数誤り）、3（蒸留待ち）。1・2・3 では RETRO は不変である。
  - git を呼ばない。RETRO が git 管理下か `.pistack/` の未追跡かで振る舞いを変えない。コミットは呼び出し側が `scripts/commit-mode.sh` の結果に従って行う（git 管理下の RETRO の改名は、作業ツリーでは元の名前の削除と新しい名前の追加に見える）。
  - セッションファイル（SPEC / REVIEW / ASK）を読むだけで、変えない・消さない。
- [x] FR-008: `cleanup-reviews.sh` は、RETRO ゲート（`session_retro_matches` が偽になる最後の `elif`）で、理由を次の2つに分ける。
  - その slug の RETRO（フロントマターの `slug` が一致する `*-RETRO.md`）が記録している開始日（`session_date` と `sessions` の各値の日付。既存の索引と同じ）に、セッション開始日 S（既存の `session_start_date`）が無く、S < d ≤ E（E は FR-005 と同じ。その slug に現存する SPEC / REVIEW の最大日付。ASK だけのセッションは ASK の最大日付）を満たす d が1つ以上ある: `RETRO date mismatch (retro=<そのような d の最小> session=<S>); run fix-retro-start-date.sh`
  - それ以外（RETRO が無い、別 slug、記録済みの開始日がすべて S より前、または E より後）: 従来どおり `no RETRO for this session; run ichy-retrospective first`
  - この分け方は SPEC / REVIEW 行、ASK / ARENA 行、ASK だけのセッションの行で同じにする。分岐の位置（既存のすべての KEEP 理由より後）は変えない。`--porcelain` の `KEEP` 行の第5列にこの理由がそのまま入る。DELETE の条件は変えない（S が記録されていれば従来どおり削除する）。
- [x] FR-009: `cleanup-reviews.sh` は、FR-008 の `RETRO date mismatch` で KEEP した行が1つ以上ある slug ごとに、直し方の行を1行出す。
  - 書式: `fix: <slug>: RETRO start date <retro の d> -> <S>: bash <fix-retro-start-date.sh の絶対パス> <開始ファイルの絶対パス>`
  - このコマンドは `--distilled` を含めない。叩くと RETRO を変えずに蒸留が要る範囲を報告する（FR-011。exit 3）。書き換えは ichy-retrospective が蒸留を足してから行う。
  - `fix-retro-start-date.sh` の絶対パスは、`cleanup-reviews.sh` のディレクトリから `../../ichy-retrospective/scripts/fix-retro-start-date.sh` を解決した値（`list-retro-targets.sh` が cleanup を参照するのと同じ、スキルディレクトリどうしの相対位置）。開始ファイルは FR-001 の開始ファイル。
  - 出す位置は、ファイルごとの行のあと、要約行（`nothing to delete ...` / `dry run: ...` / `deleted ...`）の前。`--porcelain` では要約行と同じく stderr に出し、stdout はファイルごとの行だけのままにする。ドライランと `--apply` の両方で出す。`--slug` で外した slug と、全ファイルが `SKIP [busy]` の slug には出さない。
  - 終了コードは変えない。
- [x] FR-010: 文書を新しい規則に合わせる。
  - `new-retro-file.sh` / `list-retro-targets.sh` / `cleanup-reviews.sh` の冒頭コメントと usage。`fix-retro-start-date.sh` の冒頭コメントと usage を書く（`--distilled` と exit 3 を含む）。
  - `skills/ichy-retrospective/SKILL.md`:
    - セッション開始日の規則（現存する SPEC / REVIEW の最古日付、全ファイルが1セッション）、TARGET は slug ごとに1行。「別の日付の SPEC は別セッションの開始」「同じ slug の TARGET が複数あるときは開始日の古い順に」の記述を消す。
    - `later-work:` 行が出た `append:` では、B より後の日付のファイルだけを読み、既存 RETRO の各節の末尾に足す。記録済みの分を書き直さない。
    - cleanup が `RETRO date mismatch` を出したときの手順: (1) `fix-retro-start-date.sh <開始ファイル>` を叩き、exit 3 の `undistilled:` 行と `next-decision:` 行を読む。(2) `undistilled:` の日付の SPEC / REVIEW / ASK を読み、既存 RETRO の各節の末尾に蒸留を足す（既存の行は消さない・書き換えない。決定は `next-decision:` の番号から振る）。(3) `fix-retro-start-date.sh --distilled <開始ファイル>` を叩く。(4) `new-retro-file.sh <開始ファイル> --porcelain` を叩き、`skipped` ならそのまま、`appended`（`later-work:`）なら後日分を蒸留する。retro を最初から再実行しない理由（記録済みの分の蒸留が二重になる）も書く。
    - `multiple RETROs record a moved start date` のときの手順: `new-retro-file.sh <開始ファイル>` は、統合（`merge:`）と同時に S のセッションを追記（`append:`）まで進める。このとき蒸留するのは、直前の `undistilled:` 行の日付のファイルだけで、記録済みの日付の分を二重に書かない。そのあと `fix-retro-start-date.sh <開始ファイル>` を叩き直し、`ok (matches)` を確かめる。
    - 要約には、`fix:` 行（stderr）をそのまま1行足す（全体で12行以内）。
  - `skills/ichy-cleanup/SKILL.md`: KEEP 理由の一覧と RETRO ゲートの説明に `RETRO date mismatch` と `fix:` 行を足す。直し方は「`fix:` 行のコマンドは RETRO を変えずに蒸留が要る範囲を報告する（exit 3）。開始ファイルを名指しして ichy-retrospective を起動し、蒸留と `--distilled` の書き換えを済ませてから cleanup をやり直す。cleanup は RETRO を書き換えない」とする。`--keep-latest` で最古のファイルを消した残りは従来どおり `no RETRO` になることを残す。
- [x] FR-011: `fix-retro-start-date.sh` の蒸留の前提。
  - 旧版の開始日は、その slug の SPEC がある日付と、それより前（同じ日付を含む）に SPEC が無い REVIEW の日付である。各 SPEC / REVIEW は、その日付以下で最も新しい旧版の開始日のセッションに属する。ASK も同じで、最初の旧版の開始日より前の ASK は最初の開始日のセッションに属する。SPEC / REVIEW が無い slug では、ASK はすべて最古の ASK 日付のセッションに属する。
  - 未蒸留のファイルは、日付が B 以下で、属するセッションの開始日がどの候補の RETRO にも記録されていない SPEC / REVIEW / ASK である。B は FR-003 と同じ考え方で、候補の RETRO すべての `date` と記録済みの開始日のうち最大とする（`YYYY-MM-DD` でない `date` は数えない）。B より後の日付のファイルは数えない（書き換えの後に `new-retro-file.sh` が FR-003 の後日分として扱う）。
  - ずれている RETRO では、S の日付のファイルが必ず未蒸留になる（S は旧版の開始日で、記録されていない）。そのため、書き換えには常に `--distilled` が要る。
  - `--distilled` が無いときは、何も書かず、stdout に対象の RETRO のパス、stderr に `undistilled: <slug>: <n> file(s) dated <日付を昇順・重複なしでカンマ区切り> are not distilled in the RETRO; distill them, then rerun with --distilled` と `next-decision: D-###`（`new-retro-file.sh` の `next_decision` と同じ数え方）を出して exit 3。行にファイルのパスも名前も出さない。
  - `--distilled` は、その範囲の蒸留を対象の RETRO に足し終えたという呼び出し側の申告である。スクリプトは RETRO の本文から蒸留の有無を判定しない。

### 非機能要件

- [x] NFR-001: bash 3.2 で動く（`scripts/verify-bash32.sh` の対象。連想配列・`mapfile`・`${var,,}` などを使わない）。
- [x] NFR-002: RETRO にセッションファイルのパスもファイル名も書かない（`docs/adr/retrospective.md` ADR-007）。`fix-retro-start-date.sh` も書き換えで新しく書かない。
- [x] NFR-003: cleanup の KEEP 理由は監査できる英語1文で、テストで文字列を固定する（`docs/adr/cleanup.md` ADR-004）。
- [x] NFR-004: cleanup の既存の出力文言・終了コード・porcelain の列は、FR-008 / FR-009 で足すもの以外は変えない。
- [x] NFR-005: ソースに pistack のセッションの中でしか辿れない根拠（`Q-###` / `R-###` / この SPEC の ID）を書かない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。フィクスチャの日付は実行日より前にする（`new-retro-file.sh` が書く RETRO の `date` は実行日である）。`fix-retro-start-date.sh` のフィクスチャの RETRO は、AC-008(d) を除いて `date:` を持ち、手書きの決定は記入済みの `### D-001` の1件とする。

- [x] AC-001: 複数日セッションで最古日付を記録する。`2026-12-12-x-001-ASK.md`（done）、`2026-12-12-x-002-SPEC.md`、`2026-12-12-x-003-SPEC.md`、`2026-12-13-x-004-REVIEW.md`、`2026-12-13-x-005-SPEC.md`、`2026-12-13-x-006-REVIEW.md` があり RETRO が無い状態で、`new-retro-file.sh <...-006-REVIEW.md>` を実行すると、`retrospecives/2026-12-12-x-RETRO.md` ができ、`session_date: 2026-12-12`、`session_id: "x/2026-12-12/2"`、`sessions` が `x/2026-12-12/2` の1件、本文に `- セッション開始日: 2026-12-12` がある。`2026-12-13-x-RETRO.md` はできない。
- [x] AC-002: 渡すレポートに依存しない。AC-001 と同じファイルで、`...-002-SPEC.md`・`...-005-SPEC.md`・`...-006-REVIEW.md` のどれを渡しても、同じ RETRO のパスと同じ `session_id` になる。2回目以降は `skip (exists)` で RETRO は変わらない（`date` が実行日で、B より後のファイルが無いため）。
- [x] AC-003: 追記規則。(a) 前のセッションのファイルを消した後の同 slug の新しいセッションは、同じ RETRO に追記され `sessions` に新しい開始日が足される。(b) RETRO を作った後に、より前の日付の SPEC を足して実行すると、追記されて RETRO の名前と `session_date` がその日付に移る。(c) 同じ日付でより小さい NNN が後から足されても、記録済みの開始ファイルが残っていれば同じセッションのままで `skip (exists)`。(d) 後日分の追記: `2025-01-01-x-001-SPEC.md` と `2025-01-01-x-002-REVIEW.md` で RETRO を作り、その `date:` を `2025-01-01` に書き換えてから、`2025-01-03-x-003-ASK.md`、`2025-01-03-x-004-SPEC.md`、`2025-01-03-x-005-REVIEW.md` を足して `new-retro-file.sh <...-005-REVIEW.md>` を実行すると、`append:` になり、`sessions` が `x/2025-01-01/1` と `x/2025-01-03/4` の順になり、本文に `- 追記したセッションの開始日: 2025-01-03` が足され、stderr に `later-work: x: 3 file(s) dated after 2025-01-01 were added after the RETRO; distill only them` と `next-decision:` がある。名前・`session_date`・`session_id` は 2025-01-01 のまま。同じコマンドをもう一度実行すると `skip (exists)`（B が 2025-01-03 になるため）で RETRO は変わらない。(e) (d) と同じファイルで `date:` を書き換えずに（実行日のまま）実行すると、`skip (exists)` で RETRO は変わらない。(f) (d) の状態から `--force` を付けて実行すると、2セッションを記録しているので従来どおり `refusing to overwrite a merged RETRO` で exit 1。
- [x] AC-004: TARGET は slug ごとに1行。AC-001 のファイルに cleanup が KEEP する理由が `no RETRO` だけの状態で、`list-retro-targets.sh` は `TARGET x <...-002-SPEC.md>` を1行だけ出し、その後に `ASK x <...-001-ASK.md>` を出す。同じ slug に前日と翌日の SPEC があり、ASK が両方の日付にあるときも、TARGET は1行で、ASK 行はその slug の ASK すべてになる。
- [x] AC-005: 遡及修正。AC-001 のファイルと、旧版が作った形の RETRO（`2026-12-13-x-RETRO.md`。フロントマターは `title` / `slug` / `session_date: 2026-12-13` / `date: 2026-12-13` / `session_id: "x/2026-12-13/4"` / `sessions` が `x/2026-12-13/4` の1件 / `status` の順。本文に `- セッション開始日: 2026-12-13` と手書きの決定ブロック）がある状態で:
  - (a) `fix-retro-start-date.sh <...-006-REVIEW.md>`（`--distilled` なし）は exit 3。stdout は `2026-12-13-x-RETRO.md` の絶対パス、stderr に `undistilled: x: 3 file(s) dated 2026-12-12 are not distilled in the RETRO; distill them, then rerun with --distilled` と `next-decision: D-002` がある（ASK 001・SPEC 002・SPEC 003）。`retrospecives/` の中身は実行前と同じ（ファイル名と `cmp`）。
  - (b) RETRO の各節の末尾に蒸留の行を足してから `fix-retro-start-date.sh --distilled <...-006-REVIEW.md>` を実行すると exit 0。`2026-12-12-x-RETRO.md` だけが残り（`2026-12-13-x-RETRO.md` は無い）、`session_date: 2026-12-12`、`session_id: "x/2026-12-12/2"`、`sessions` が `x/2026-12-12/2` の1件、本文の開始日が `2026-12-12` になる。stdout は新しいパス、stderr に `fix: x: 2026-12-13 -> 2026-12-12:` がある。モードは 600。
  - (c) (b) の前後で、`session_date:` / `session_id:` / `sessions:` とその値の行、`- セッション開始日:` / `- 追記したセッションの開始日:` の行を除いた全行が同じ（`diff` が空）。フロントマターのキーの並び（`grep -o '^[a-z_]*:'` の列）が同じ。(b) で足した蒸留の行と手書きの決定ブロックは残る。
- [x] AC-006: 冪等性。AC-005(b) の後に、`--distilled` の有無と渡すセッションファイルを変えて2回実行すると、どちらも exit 0、stderr に `ok (matches):`、RETRO はバイト単位で同じ（`cmp` で判定）。
- [x] AC-007: `sessions` が複数ある RETRO（すべて `--distilled` で実行する）。
  - (a) `sessions` が `x/2026-11-01/1`（前のセッション。ファイルは消えている）と `x/2026-12-13/4`、`session_id: "x/2026-11-01/1"`、`session_date: 2026-11-01`、本文に `- セッション開始日: 2026-11-01` と `- 追記したセッションの開始日: 2026-12-13` がある RETRO（`2026-11-01-x-RETRO.md`）に対して修正すると、`sessions` は `x/2026-11-01/1` と `x/2026-12-12/2` の順、`session_id` と `session_date` とファイル名は 2026-11-01 のまま、追記行は `- 追記したセッションの開始日: 2026-12-12` になる。
  - (b) `sessions` に `x/2026-12-13/4` と `x/2026-12-13/5` のように動かす日付の値が2つあるときは、`x/2026-12-12/2` の1つにまとまり、同じ開始日になった追記行は1行だけ残る。
  - (c) 混在: `sessions` が `x/2026-11-01/1`、`x/2026-12-13/4`、`x/2026-12-20/9` の順（12-20 は E より後）の RETRO では、`sessions` は `x/2026-11-01/1`、`x/2026-12-12/2`、`x/2026-12-20/9` の順になる。
- [x] AC-008: 修正の失敗では何も変えない。(a) RETRO が無い、(b) 記録済みの開始日がすべて S より前（例: `--keep-latest` で最古のファイルが消えた残り）、(c) 改名先がすでにある（`--distilled` で実行）、(d) 対象の RETRO に `date:` が無い、のそれぞれで exit 1、FR-007 の文言が stderr にあり、`retrospecives/` の中身（ファイル名と内容）が実行前と同じで、一時ファイルが残らない。引数なしと未知のオプションは exit 2。`.pistack/sessions` の外と symlink は exit 1。
- [x] AC-009: cleanup が `RETRO date mismatch` で KEEP する。AC-001 のファイル（REVIEW はすべて解決済み、ASK は done）と AC-005 の修正前の RETRO がある状態で、`cleanup-reviews.sh --apply` は1件も消さず、SPEC / REVIEW / ASK のすべての行が `RETRO date mismatch (retro=2026-12-13 session=2026-12-12); run fix-retro-start-date.sh` で KEEP し、`no RETRO for this session` を含まない。`fix: x: RETRO start date 2026-12-13 -> 2026-12-12: bash <絶対パス>/fix-retro-start-date.sh <絶対パス>/2026-12-12-x-002-SPEC.md` の行が1行だけ出て、その行に `--distilled` が無い。`--porcelain` では stdout の各 `KEEP` 行の第5列がその理由に一致し、`fix:` 行は stdout に無く stderr にある。
- [x] AC-010: 蒸留と修正の後に削除できる。AC-009 の状態で、`fix:` 行のコマンドをそのまま実行し（exit 3）、RETRO に蒸留の行を足し、`--distilled` を付けて実行してから `cleanup-reviews.sh --apply` を実行すると、その slug の SPEC / REVIEW / ASK がすべて消え、RETRO は残る。retro → cleanup の流れでも、新しい `new-retro-file.sh` で作った RETRO（AC-001）なら、修正なしで1回目の cleanup が削除する。
- [x] AC-011: 既存の KEEP 理由の優先順位を壊さない。AC-009 の状態に次を1つずつ足すと、理由はそれぞれ従来の理由になり `RETRO date mismatch` にならない: 未解決の REVIEW（`unresolved ...` / `session unresolved ...`）、done でない ASK（`ASK not done (status=...)`）、最新が未レビューの SPEC（`newer SPEC pending review` 系）、`--keep-latest` の最新1件、`--keep-superseded` の superseded。
- [x] AC-012: `no RETRO` のままのケース。(a) RETRO が無い、(b) 別 slug の RETRO だけ、(c) 記録済みの開始日がすべて S より前（後続セッション、`--keep-latest` の残り）、(d) 記録済みの開始日が E より後だけ（既存テストの「別 session_date」）、(e) 記録済みの開始日が SPEC / REVIEW の最大日付より後で、同じ日付に ASK だけがある（ASK の日付は E に入らない）では、理由は従来どおり `no RETRO for this session; run ichy-retrospective first` で、`fix:` 行は出ない。
- [x] AC-013: `list-retro-targets.sh` は `RETRO date mismatch` の KEEP 行の slug を TARGET にしない。同じディレクトリの `no RETRO` の slug と DELETE の slug は従来どおり TARGET になる。
- [x] AC-014: 既存の `docs/adr` の規則と矛盾しない（下の既存テストが、6 節の書き換え対象を除いてそのまま緑）。cleanup ADR-003（slug と `session_date` / `sessions` の日付の一致で削除）・ADR-006（SPEC / REVIEW の最古日付、ASK だけは最古の ASK）・ADR-007（理由の優先順位）、ichy-mode ADR-003（retro には最新 REVIEW を渡す。AC-001 / AC-002 が最新 REVIEW を渡して最古日付になることを固定する）、retrospective ADR-003（同じ slug は1本、後続は追記。AC-003）。
- [x] AC-015: 文書の契約。`skills/ichy-retrospective/SKILL.md` に `fix-retro-start-date.sh`、`--distilled`、`undistilled:`、`later-work:`、`RETRO date mismatch`、`multiple RETROs record a moved start date` があり、「別の日付の SPEC は別セッションの開始」と「開始日の古い順に1つずつ処理し」が無い。`skills/ichy-cleanup/SKILL.md` に `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` と `fix-retro-start-date.sh` と `--distilled` がある。3つのスクリプトの usage（`-h`）が新しい規則を説明している（`fix-retro-start-date.sh -h` は exit 0 で、`--distilled` と exit 3 を説明する）。
- [ ] AC-016: `./scripts/verify.sh` が通る。docker がある環境では `./scripts/verify-bash32.sh` も通る。
- [x] AC-017: 未蒸留の前日分が残るあいだは消えない。AC-009 の状態で `fix:` 行のコマンドをそのまま実行し（exit 3、RETRO は不変）、続けて `cleanup-reviews.sh --apply` を実行すると、1件も消えず、すべての行が `RETRO date mismatch` で KEEP する。`fix-retro-start-date.sh` を `--distilled` なしで何度叩いても、この結果は変わらない。
- [x] AC-018: 上限 E の境界（`fix-retro-start-date.sh` は `--distilled` で実行）。ファイルが `2025-01-01-y-001-SPEC.md`、`2025-01-02-y-002-SPEC.md`、`2025-01-03-y-003-SPEC.md`、`2025-01-03-y-004-REVIEW.md`（S=2025-01-01、E=2025-01-03。旧版の開始日は 3日とも）で、RETRO の `date` が `2025-01-02` の slug で:
  - (a) RETRO の記録が `y/2025-01-04/9` だけ（d > E）: exit 1、stderr に `no recorded start date to move (session=2025-01-01)`、`retrospecives/` は不変。cleanup は `no RETRO for this session; run ichy-retrospective first` で KEEP し、`fix:` 行を出さない。
  - (b) RETRO の記録が `y/2025-01-02/2` だけ（S < d < E）: `--distilled` なしは exit 3 で `undistilled: y: 1 file(s) dated 2025-01-01`（2025-01-03 の2件は B=2025-01-02 より後なので数えない）。`--distilled` で `sessions` が `y/2025-01-01/1` になる。修正前の cleanup は `RETRO date mismatch (retro=2025-01-02 session=2025-01-01)` で KEEP する。
  - (c) RETRO の記録が `y/2025-01-03/3` だけ（d = E）: 書き換える。修正前の cleanup は `retro=2025-01-03` の mismatch で KEEP する。
  - (d) `sessions` が `y/2024-12-01/1`、`y/2025-01-02/2`、`y/2025-01-03/3`、`y/2025-01-04/9` の順: `--distilled` で `y/2024-12-01/1`、`y/2025-01-01/1`、`y/2025-01-04/9` の順になる。修正前の cleanup は `retro=2025-01-02`（(S, E] の最小）の mismatch で KEEP する。
- [x] AC-019: 行単位の置換（`fix-retro-start-date.sh --distilled`）。(a) 全行が CRLF の AC-005 の形の RETRO を修正すると、書き換え後も全行の行末に CR があり、書き換えた3項目と本文の開始日の行以外は実行前とバイト単位で同じ。(b) `sessions` も `session_id` も無い旧 RETRO（`session_date: 2026-12-13`）を修正すると、`session_date` の行の直後に `session_id: "x/2026-12-12/2"` が、その直後に `sessions:` と `  - "x/2026-12-12/2"` が入り、ほかの行の順序と内容は変わらない。
- [x] AC-020: 同 slug の RETRO が2本以上ある。
  - (a) AC-001 のファイルで、ずれた RETRO（`2026-12-13-x-RETRO.md`、`x/2026-12-13/4`）と、前のセッションだけを記録した RETRO（`2026-11-01-x-RETRO.md`、`x/2026-11-01/1`）: `--distilled` なしは exit 3 で、`undistilled:` の件数は AC-005(a) と同じ。`--distilled` でずれた方だけが `2026-12-12-x-RETRO.md` に直り、`2026-11-01-x-RETRO.md` はバイト単位で変わらない。
  - (b) AC-018 のファイルで、旧版が日付ごとに分けた2本がともにずれている（`2025-01-02-y-RETRO.md` が `y/2025-01-02/2`、`2025-01-03-y-RETRO.md` が `y/2025-01-03/3` を記録）: `--distilled` の有無に関係なく exit 1。stderr に `undistilled: y: 1 file(s) dated 2025-01-01` と `multiple RETROs record a moved start date for slug: y; run ichy-retrospective to merge them` があり、`new-retro-file.sh` を含まない。`retrospecives/` は不変。
  - (c) AC-001 のファイルで、`2026-12-12-x-RETRO.md` が S（`x/2026-12-12/2`）を記録し、`2026-12-13-x-RETRO.md` がずれている: exit 0、stdout は `2026-12-12-x-RETRO.md` のパス、stderr に `ok (matches):`、`retrospecives/` は不変。

## 6. 設計方針

- 変更するファイル / モジュール:
  - `skills/ichy-retrospective/scripts/new-retro-file.sh`: `start_dates` / `session_start` / `next_start` / `first_start` の算出を、「SPEC / REVIEW があれば、その最古日付を唯一の開始日にする。無ければ最古の ASK 日付」に置き換える。材料（`sources`）と title 探索の `in_session` は slug の全ファイルにする。記録済みと判定した後（`existing_retro` が決まり、`--force` でないとき）に、FR-003 の後日分の判定を足し、当てはまれば既存の追記の処理（`rewrite_frontmatter` + `append_session_line` + `install_retro`）で `<slug>/<L>/<NNN>` を足す。統合・skip・`--force` の処理には触らない。冒頭コメントと usage を直す。
  - `skills/ichy-retrospective/scripts/list-retro-targets.sh`: slug ごとの開始日ループを1回にする（開始日は上と同じ規則）。ASK 行はその slug の ASK すべて。`RETRO date mismatch` 行は既存の `case` のどのパターンにも一致しないので、読み取り側は変えずに対象外になる（テストで固定する）。冒頭コメントを直す。
  - `skills/ichy-retrospective/scripts/fix-retro-start-date.sh`（新規）: FR-005〜FR-007、FR-011。フロントマターの読み取りは `retro_frontmatter_field` 相当、`next_decision` 相当、`install_retro`（一時ファイル + `mv` + 600）、symlink と `.pistack/sessions` の検査は `new-retro-file.sh` と同じ書き方にする。書き換えは `rewrite_frontmatter` を使わず、awk で1行ずつ写しながら対象の行だけを置き換える・取り除く・入れる（行末の CR を保つ）。共通化のためのライブラリ切り出しは、テスト可能にする最小の範囲を超えるのでしない（重複は許す）。
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh`: RETRO 索引の作り方は変えない。`session_retro_matches` が偽のとき、slug の最大日付 E と索引の日付から mismatch を判定する関数（例: `session_retro_mismatch <slug>`。`<d>` を出す）を足し、3か所の `reason="$retro_keep_reason"` をその結果で分ける。mismatch の slug・d・S・開始ファイルを覚えておき、要約行の直前に `fix:` 行を出す（porcelain では `exec 3>&1 1>&2` の後なので stderr に出る）。冒頭コメントと usage に1段落足す。RETRO の `date` は読まない。
  - `skills/ichy-retrospective/SKILL.md`、`skills/ichy-cleanup/SKILL.md`: FR-010。
  - テスト: 7 節。
- 既存パターンとの整合:
  - セッション開始日の定義は cleanup の `session_start_date` と同じになる。「現存するファイルが1セッション」は cleanup の削除単位（slug 全体、日付で分割しない。cleanup ADR-005 の影響）と同じである。
  - 「スクリプトが記録し、エージェントが蒸留を足す」は `new-retro-file.sh` の `append:` と同じ分担である。後日分の追記も、遡及修正の `--distilled` も、記録（または書き換え）を蒸留の申告として扱う。スクリプトは蒸留の中身を判定しない。
  - cleanup は RETRO を読むだけで書かない（cleanup ADR-001 / ADR-003）。修正は ichy-retrospective のスクリプトとエージェントが行い、cleanup はコマンドを示すだけにする。示すコマンドは `--distilled` を含まないので、そのまま叩いても RETRO は変わらず、未蒸留のまま削除が進むことは無い。
  - cleanup の新しい理由は既存の RETRO ゲートの位置で分けるだけなので、既存の KEEP 理由の優先順位（cleanup ADR-007 / ADR-015）は変わらない。
  - mismatch を「S < d ≤ E」に限るのは、`no RETRO` の既存の意味を保つためである。d < S は前のセッションだけを記録した RETRO（後続セッションや `--keep-latest` の残り。cleanup ADR-006 の影響）で、必要なのは蒸留（追記）である。d > E は現存するファイルより後の日付で、このセッションの記録ではない。S < d ≤ E だけが「このセッションを記録したが開始日を後ろにずらした」形である。
- ADR との関係（ADR の更新はこの実装では行わない。実装後のセッション終了時に `ichy-adr` が行う）:
  - supersede する: `docs/adr/retrospective.md` ADR-008（セッション開始日は SPEC がある日付。別の日付の SPEC は別セッション。TARGET も1セッション1行）。新しい決定は「開始日はその slug に現存する SPEC / REVIEW の最古日付で、現存するファイルは1セッション。RETRO の作成日（と記録済みの開始日）より後に足された SPEC / REVIEW は後続セッションとして追記する。TARGET は slug ごとに1行」。ASK だけのセッションの部分と「同じ日付でより小さい NNN」の部分は引き継ぐ。
  - supersede する: `docs/adr/cleanup.md` ADR-003 の KEEP 理由の部分（振り返り済みでないセッションは一律 `no RETRO ...`）。一致の判定（slug と `session_date` / `sessions` の日付）はそのまま引き継ぎ、「RETRO はあるが開始日が S < d ≤ E でずれている」を `RETRO date mismatch ...` と `fix:` 行に分ける決定を足す。
  - 新しい決定（retrospective）: 遡及修正は、旧版が蒸留していないファイルの蒸留を `--distilled` で申告してからだけ日付を書き換える。
  - 変えない（矛盾しない）: cleanup ADR-004（逃げ道フラグなし。修正スクリプトは削除せず、RETRO があることが前提）、ADR-005、ADR-006（新しい retro がこの定義に揃う）、ADR-007（ゲートの位置は同じ）、ichy-mode ADR-003（最新 REVIEW を渡す規則のままで正しい開始日になる）、retrospective ADR-003（1本に追記）・ADR-006（`--force` の範囲）・ADR-007（パスを書かない）。retrospective ADR-004 / ADR-014（対象は DELETE 行・`no RETRO` の KEEP 行・`ASK not done` の KEEP 行）は文言どおりに保たれる。ただし、旧版では `no RETRO` として対象になっていた「開始日がずれた RETRO を持つセッション」は、新しい理由になるので対象から外れ、FR-010 の手順で扱う。これは retro の再実行による重複を避けるための意図した変更であり、`ichy-adr` が ADR-004 / ADR-014 の影響に書き足すかを判断する。
- データ・API・権限:
  - 新しい CLI: `fix-retro-start-date.sh [--distilled] <session file>`。終了コード 0（修正した / すでに一致）、1（拒否・失敗。RETRO は不変）、2（引数誤り）、3（蒸留待ち。RETRO は不変）。
  - `new-retro-file.sh` の新しい stderr 行: `later-work: ...`（後日分の追記のときだけ）。stdout と `--porcelain` の列は変えない。
  - cleanup の新しい出力: KEEP 理由 `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` と、slug ごとの `fix: ...` 行。
  - RETRO のフロントマターの形（`session_date` / `session_id` / `sessions`）は変えない。
- 代替案と却下理由:
  - ichy-mode が retro に最古の SPEC を渡す: ichy-mode ADR-003 を supersede することになり、ほかの起動経路（単独起動・人の直接実行）では直らない。ASK の回答で却下（Q-001）。
  - cleanup が開始日のずれを許して削除する: 照合を緩めると未蒸留の後続セッションを消しうる。ASK の回答で却下（Q-001 / Q-003）。
  - cleanup が RETRO を自動で直してから削除する: 他スキルの成果物を cleanup が書き換え、不可逆な削除の前に人へ返さない。ASK の回答で却下（Q-003）。
  - 遡及修正を `new-retro-file.sh --force` や retro の再実行で行う: `--force` は1セッションの RETRO を雛形で作り直して蒸留を失う。再実行は追記になり、記録済みの分の蒸留が重複する。
  - 遡及修正は日付だけを書き換え、未蒸留の範囲は stderr で知らせるだけにする: 書き換えた直後に cleanup が S の一致で削除できるので、知らせを読まずに cleanup へ進むと未蒸留のまま消える。`--distilled` が無ければ書き換えない形にして、削除の前に蒸留を挟む。
  - RETRO に「蒸留待ち」の印（新しいフロントマターの項目）を書き、cleanup がそれを見て KEEP する: cleanup の索引と RETRO の形を広げ、印を消す操作も要る。書き換えを `--distilled` まで遅らせれば、既存の mismatch の KEEP がそのまま守りになる。
  - 旧規則（SPEC の日付ごとのセッション）を残し、cleanup 側を開始日ごとに照合する: cleanup の削除単位は slug 全体なので、開始日ごとの照合は削除単位と合わない。cleanup ADR-005 / ADR-006 を広く覆すことになる。
  - RETRO 作成後の後日分を、cleanup が RETRO の `date` を読んで KEEP する（`newer SPEC pending review` 相当）: cleanup の削除判定に RETRO の作成日を足すことになり、S の一致で削除する契約（cleanup ADR-003）と既存テストの RETRO のフィクスチャを広く変える。後日分の蒸留は、retro → cleanup の順（ichy-mode ADR-003、ichy-cleanup の手順）と、cleanup の DELETE 行を TARGET にする列挙（FR-004）で `new-retro-file.sh` に届く。
  - 修正スクリプトが RETRO を2本以上でも統合して直す: 統合は `new-retro-file.sh` の既存の処理と重複し、節ごとの結合と決定の振り直しをもう1か所に持つことになる。1本だけずれているときだけ直し、2本以上は ichy-retrospective の手順に返す。
  - 修正の書き換えに `rewrite_frontmatter` を流用する: 項目の行を `title` の直後へ並べ替え、行末の CR を落とすので、「ほかの行を変えない」と両立しない。行単位の置換にする。
- 残るリスク（非ブロッキング）:
  - `--distilled` は申告であり、スクリプトは蒸留の中身を確かめない。蒸留を足さずに `--distilled` を叩くと、cleanup は未蒸留の範囲を消す。既定の経路（cleanup の `fix:` 行、FR-010 の手順）は `--distilled` を含まない。
  - 開始日がずれた RETRO に、`fix-retro-start-date.sh` ではなく `new-retro-file.sh` を直接叩くと、S のセッションとして追記され（RETRO は S の名前へ改名される）、cleanup は通る。手順どおりなら蒸留するのは未蒸留の範囲だけだが、エージェントがセッション全体を蒸留し直すと、記録済みの分が二重になりうる。既定の対象列挙（FR-004）はこのセッションを出さないので、通常の経路では起きない。
  - 後日分の判定は日付だけを見るので、RETRO の作成日と同じ日に足されたファイルは後日分にならない（cleanup ADR-005 の既知の限界と同じ）。B より後に ASK だけが足され、SPEC / REVIEW が足されていないときも追記しない（ASK はセッションを始めない）。その ASK が done なら cleanup は消す。
  - `date` の無い RETRO では、`new-retro-file.sh` は記録済みの開始日の最大を B にするので、記録済みの分を後日分として追記しうる。`new-retro-file.sh` は常に `date` を書くので、手で作った RETRO だけの問題である。`fix-retro-start-date.sh` は `date` の無い RETRO を拒否する。
  - 未蒸留の判定は旧版の規則で数えるので、新しい版で作った RETRO がずれる珍しい形（RETRO の作成後に、より前の日付の SPEC を手で足したとき）では、新しい版がすでに蒸留した範囲も未蒸留として報告しうる。その場合は蒸留が二重になりうるが、消えはしない。
  - S < d ≤ E の判定は日付だけを見るので、同じ日付範囲に別の正当な記録がある珍しい形は区別できない。その場合も修正スクリプトは `sessions` の該当値を S に寄せるだけで、本文の決定は消さない。

## 7. テスト計画

既存の流儀に合わせる。`test/ichy-retrospective/test-*.sh` と `test/ichy-cleanup/test-*.sh` は、`mktemp -d` の中に `.pistack/sessions` を作り、`fail` / `assert_contains` / `assert_status` で判定する bash スクリプトである。新しいテストファイルは `test/ichy-retrospective/test-fix-retro-start-date.sh` の1本だけにする（`scripts/verify.sh` は `test/<name>/test-*.sh` を自動で拾う）。

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | `test-new-retro-file.sh` に「複数日・SPEC 改訂あり」の節を足し、最新 REVIEW を渡す | 最古日付の RETRO、`session_id` は最古日付の最小 NNN |
| AC-002 | integration | 同じ節で SPEC / 改訂 SPEC / REVIEW を順に渡す | 同じパス・同じ id、2回目以降は `skip (exists)` |
| AC-003 | integration | 既存の追記・改名・小さい NNN の節を残し、「ファイルを残したまま別開始日」の節を後日分の追記（`date:` を過去日に書き換え）・当日の skip・`--force` の拒否に書き換える | (a)〜(c) は従来どおり、(d) は `append:` と `later-work:`、再実行は skip、(e) は skip、(f) は `refusing to overwrite a merged RETRO` |
| AC-004 | integration | `test-list-retro-targets.sh` の同居・ASK 振り分けの節を書き換える | slug ごとに TARGET 1行、ASK はその slug のすべて |
| AC-005 | integration | `test-fix-retro-start-date.sh`: 旧版の形の RETRO を手で置き、`--distilled` なし → 蒸留の行を足す → `--distilled` | exit 3 と不変、次に改名・3項目・本文の開始日、対象外の行の `diff` が空、キーの並びが同じ、600 |
| AC-006 | integration | 同上の後に再実行（`--distilled` の有無と渡すファイルを変えて2回） | `ok (matches)`、`cmp` で同一 |
| AC-007 | integration | `sessions` 複数（前のセッション + ずれ1件 / ずれ2件 / S より前・ずれ・E より後の混在） | 該当値だけ S に寄せる、順序とほかの値を保つ、追記行の重複を落とす |
| AC-008 | integration | 失敗ケース4種と引数誤り・外部パス・symlink | exit 1 / 2、`retrospecives/` の一覧と内容が不変、一時ファイルなし |
| AC-009 | integration | `test-cleanup-reviews.sh` に mismatch の節を足す（通常出力と `--porcelain`） | 全行が mismatch 理由で KEEP、`fix:` 行1行で `--distilled` なし、porcelain の stdout に `fix:` なし |
| AC-010 | integration | 同じ節で `fix:` 行のコマンド → 蒸留の行を足す → `--distilled` → `--apply`。retro → cleanup の流れの節も足す | slug のファイルが全削除、RETRO は残る |
| AC-011 | integration | mismatch の状態に既存の KEEP 理由を1つずつ足す | 既存の理由が優先される |
| AC-012 | integration | 既存の `retro-missing` / `retro-other-slug` / `retro-other-date` / `retro-sessions` / `--keep-latest` の残りの節と、E より後に ASK だけがある節 | 従来どおり `no RETRO`、`fix:` 行なし |
| AC-013 | integration | `test-list-retro-targets.sh` に mismatch の slug と `no RETRO` の slug を並べる節を足す | mismatch の slug は TARGET に出ない |
| AC-014 | integration | 既存テスト全体（書き換え対象を除く） | 緑のまま |
| AC-015 | unit | `test-skill-doc.sh` の need / forbid を更新。ichy-cleanup の文書契約（`test-cleanup-reviews.sh` か既存の doc テスト）に新しい理由と `--distilled` を足す | 文言が揃う |
| AC-016 | e2e | `./scripts/verify.sh`（docker があれば `./scripts/verify-bash32.sh`） | 通る |
| AC-017 | integration | `test-cleanup-reviews.sh` の mismatch の節で、`fix:` 行のコマンド（exit 3）の直後に `--apply` | 1件も消えない、全行が mismatch で KEEP |
| AC-018 | integration | `test-fix-retro-start-date.sh` と `test-cleanup-reviews.sh` に E の境界の4ケース | d > E は拒否と `no RETRO`、S < d < E と d = E は書き換えと mismatch、混在は (S, E] だけを寄せ `retro=` は (S, E] の最小 |
| AC-019 | integration | `test-fix-retro-start-date.sh` に CRLF の RETRO と、`sessions` / `session_id` の無い旧 RETRO | CR が残り対象外の行はバイト単位で同じ、入れた行の位置が決まっている |
| AC-020 | integration | `test-fix-retro-start-date.sh` に同 slug の RETRO 2本の3ケース | ずれた1本だけ直す、2本ともずれたら exit 1 で `new-retro-file.sh` を含まない、S を記録した1本があれば `ok (matches)` |

- 書き換える既存テスト（旧規則を固定しているため。ADR-008 の supersede に伴う意図した変更）:
  - `test/ichy-retrospective/test-new-retro-file.sh`: 「ファイルを残したまま、別開始日の同 slug セッションは同じ RETRO に追記する」「より小さい NNN がより後の日付にある同居セッションも、同じ RETRO に追記する」「後のセッション側の続き番号（REVIEW）を対象にしても、その開始日で追記する」「実運用の採番（後発ほど NNN が大きい）で同居する同 slug も1本」「3 ファイル構成（A=001@08-01、B=002/003@09-09）でも1本」「逆順: B の RETRO だけがあり A を蒸留すると、A の開始日へ改名して追記する」の各節。ほかの節も、実装時に落ちたものは旧規則を固定していないかを確かめてから直す。RETRO の `date` は実行日なので、2025 年のフィクスチャを使う既存の節は後日分の追記に当たらない。
  - `test/ichy-retrospective/test-list-retro-targets.sh`: 「同居する同 slug は、開始日ごとに1行」と「同居する2セッションでは、ASK はそれぞれの TARGET にだけ付く」の節。
  - `test/ichy-retrospective/test-skill-doc.sh`: 「別の日付の SPEC は別セッションの開始だが、…」と「開始日の古い順に1つずつ処理し、同じ RETRO に追記する」の need を、新しい規則の文言の need と旧文言の forbid に替える。
  - `test/ichy-cleanup/test-cleanup-reviews.sh`: 「session_date は最古の SPEC / REVIEW 日付。slug は分割しない」の節（REVIEW 01-01 と 01-02、RETRO 01-02）。前半の期待理由が `no RETRO` から `RETRO date mismatch (retro=2025-01-02 session=2025-01-01); run fix-retro-start-date.sh` に変わる（削除しないこと、後半の削除は同じ）。
- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし（自動テストで判定する）。

## 8. 未解決の質問

- なし（判断は ASK の Q-001〜Q-003 で確定。SPEC で決めた細部は次の前提で置いた）
- [x] Q-001 [non-blocking] 修正スクリプトの名前と置き場所（置いた前提: `skills/ichy-retrospective/scripts/fix-retro-start-date.sh`。RETRO は ichy-retrospective の成果物なので、ichy-retrospective 側に置く）
- [x] Q-002 [non-blocking] cleanup の理由の文言（置いた前提: 例示の `RETRO date mismatch (retro=<date> session=<date>)` に `; run fix-retro-start-date.sh` を足した英語1文。完全なコマンドは slug ごとの `fix:` 行に出す）
- [x] Q-003 [non-blocking] 「ずれ」の範囲（置いた前提: S < d ≤ E だけを mismatch にし、d < S と d > E は従来の `no RETRO` のまま。`no RETRO` の既存の意味と対象列挙を保つため。E は SPEC / REVIEW の最大日付で、ASK の日付は入れない）
- [x] Q-004 [non-blocking] TARGET の列挙を変えるか（置いた前提: 変える。開始日の規則を揃える変更は TARGET 列挙と同じ単位で行う、という retrospective ADR-008 の影響に従う）
- [x] Q-005 [non-blocking] 遡及修正で、旧版が蒸留していない範囲をどう扱うか（ASK の Q-002 は「日付を書き換える」ことだけを決めており、材料の範囲には答えていない。置いた前提: 範囲を報告して exit 3 で止め、蒸留を足した後の `--distilled` でだけ書き換える。cleanup の `fix:` 行は `--distilled` を含めない）
- [x] Q-006 [non-blocking] RETRO 作成後に足した後日分の扱い（置いた前提: `new-retro-file.sh` が後続セッションとして追記し、エージェントは後日分だけを蒸留する。境界 B は RETRO の `date` と記録済みの開始日の最大。cleanup は変えない）
- [x] Q-007 [non-blocking] 同 slug の RETRO が2本以上あるときの修正（置いた前提: ずれた1本だけなら直し、ほかは変えない。2本以上ずれていれば拒否し、文言は ichy-retrospective へ返す。統合の手順は SKILL.md に書く）
- [x] Q-008 [non-blocking] RETRO の書き換え方（置いた前提: 行単位の置換。行の位置・ほかの行・行末の CR を保つ。`rewrite_frontmatter` は使わない）
- [x] Q-009 [non-blocking] `date` の無い RETRO の修正（置いた前提: 拒否する。後日分の境界 B が記録済みの開始日に縮み、書き換えの後に記録済みの分を後日分として二重に追記しうるため）

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル: skills/ichy-retrospective/scripts/{new-retro-file,list-retro-targets,fix-retro-start-date(新規)}.sh, skills/ichy-retrospective/SKILL.md, skills/ichy-cleanup/scripts/cleanup-reviews.sh, skills/ichy-cleanup/SKILL.md, test/ichy-retrospective/{test-new-retro-file,test-list-retro-targets,test-skill-doc,test-fix-retro-start-date(新規)}.sh, test/ichy-cleanup/test-cleanup-reviews.sh
- 検証コマンドと結果: test/ichy-retrospective/test-*.sh と test/ichy-cleanup/test-*.sh を個別実行 — すべて OK。`./scripts/verify.sh` は retrospective / cleanup 系は OK だが、子エージェント内のため `refusing nested dispatch` で exit 4、別セッション(strength-range)由来の test-dispatch が FAIL（本変更の範囲外）。`./scripts/verify-bash32.sh` も同じ test-dispatch で exit 1。AC-016 は未確認。
- 残課題: AC-016（verify.sh 全体と verify-bash32.sh）は test-dispatch の失敗が解消した環境で再実行が必要。ADR 更新は ichy-adr が行う。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-13 | 002 | 初版（仕様のみ。status: ready） |
| 2026-12-13 | 004 | REVIEW 003 の R-001〜R-005 を反映（仕様のみ。status: ready）。遡及修正に蒸留の前提（`--distilled`、exit 3、FR-011）を足し、cleanup の `fix:` 行は `--distilled` を含めない。`new-retro-file.sh` に RETRO 作成後の後日分の追記を足し、AC-003(d) を書き換えた。RETRO が2本以上のときの扱いと文言を直した（FR-007）。上限 E の定義と境界を AC-018 に足した。書き換えを行単位の置換に決め、AC-005(c) と AC-019 で固定した。AC-017 / AC-020 を足した |
| 2026-12-20 | 004 | 実装完了（status: implemented） |
