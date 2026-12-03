---
title: "ichy-retrospective"
number: 006
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-retrospective-005-REVIEW.md の R-001〜R-006 の解消確認と、対応後の未コミット差分全体（未追跡ファイルを含む）"
scope: "skills/ichy-retrospective（SKILL.md と scripts 2本）、test/ichy-retrospective、SPEC の識別子要件とレビュー対応節。005 の low 4件は状態の引き継ぎのみ"
severity: { critical: 0, high: 0, medium: 1, low: 4, info: 1 }
status: superseded
supersedes: ["2026-12-03-ichy-retrospective-005-REVIEW.md"]
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: `2026-12-03-ichy-retrospective-005-REVIEW.md` の R-001〜R-006 の解消確認と、その修正で新たに入った差分（回帰を含む）。判断の正は ASK `2026-12-03-ichy-retrospective-001-ASK.md`（Q-001〜Q-009、status: done）と SPEC `2026-12-03-ichy-retrospective-002-SPEC.md`（status: implemented）。
- 読んだ実体: `git status --short`、`git diff`（追跡15ファイル）、`git diff --cached`（空）、未追跡（`skills/ichy-retrospective/`、`test/ichy-retrospective/`、`agents/`、`.cursor/agents/`、`.pistack/sessions/` 5件）を直接読んだ。修正の当たりは mtime で確認した。`new-retro-file.sh`（11:17:34）、`test-new-retro-file.sh`（11:18:41）、SPEC（11:18:52）以外に 11:05 以降の更新は無く、SKILL.md（10:51:24）と `list-retro-targets.sh`（10:23:41）は未変更。＝今回の修正は報告どおり2ファイル＋SPEC 1行。
- 再現はすべて `/tmp` の使い捨てディレクトリで行った。実リポジトリの `.pistack/` は変更していない（`git status --short .pistack` は本レポートを除き未追跡5件で、レビュー前後で不変）。
- 範囲外: RETRO 本文の蒸留品質、ADR 生成、bash 3.2 実機（docker）、`.pistack/sessions/` の他セッション、005 以前のレポート本文。

## 要約

- 005 の must-fix 2件は**解消**。R-001 は「既存 RETRO の `session_id` / `session_date` を正とし、開始点（最小 NNN）が後から増減しても同じ RETRO に寄せる」形になり、実測で RETRO 1本・ID 不変・`--force` 成功を確認した。R-002 も旧 RETRO の3ケースが入り、mutation で分岐が効くことを確認した。
- ただし修正で**同じセッションの開始日が動きうる**挙動になったのに、SKILL.md:72 は「RETRO の名前は開始日で決まる。開始日が違えば別の RETRO」のままで、SPEC:141 も旧挙動（`session_id` 不一致＝別セッション）のまま。運用文書が実装と逆を向いている（R-001。medium）。
- 旧 RETRO（`session_id` なし）で開始点が動くと、`session_id` の日付と `session_date`・ファイル名の日付が食い違う RETRO ができる（R-002。low）。
- 005 の low 4件のうち R-006 は今回の R-001 に統合。R-003（SPEC の対応記録）、R-004（TARGET と開始点の不一致）、R-005（`retro` 行の doc テスト）は未解消のまま。
- 判定: ほぼ解消。コードの不変条件は満たしている。次の作業単位は文書（R-001）と旧 RETRO の ID（R-002）。

## 前回指摘（005）の確認

| ID | 前回の指摘 | 確認結果 |
| --- | --- | --- |
| R-001 | 開始点（最小 NNN）が増減すると同一セッションが別セッションになる | **解消**。`new-retro-file.sh:199-231` が (1) `session_id` 完全一致 → (2) `sources` 交差、の順で既存 RETRO を探し、見つかった RETRO の ID/日付を正として `retro` を差し替える。`/tmp` で再現: `2025-08-08` の `002-SPEC` で作成後に `001-ASK` を追加 → `--force` は exit 0、パス・`session_id`（`/2`）・`session_date` 不変。`2025-09-09` の `002-SPEC` の後に `2025-08-01` の `001-ASK` → 既定 `skip (exists)`、`--force` 後も RETRO は1本。旧挙動（別セッション判定で exit 1／2本目の生成）は再現しない。 |
| R-002 | 旧 RETRO の `sources` 交差フォールバックが未テスト | **解消**。`test-new-retro-file.sh:299-352` に (a) 旧 RETRO（`sources` 交差）で `--force` 成功・`session_id` 書き込み、(b) `fingerprint` のみ・非交差で `skip (other session)` / `--force` exit 1、(c) `session_id` も `sources` も無い RETRO は拒否、の3ケース。mutation（`if retro_sources_intersect "$cand"` → `if false`）で `a session that gained an earlier NNN must be overwritable with --force (expected 0, got 1)` として落ちる。005 の「分岐を消しても green」は再現しない。 |
| R-003 | SPEC のレビュー対応記録が 003/004 で混在し、履歴に 004 対応が無い | **未解消**（本レポート R-003 に引き継ぎ）。§9 の見出しは `:134` のままで、§10（`:147-148`）は2行で止まっている。今回の SPEC の変更は `:56` の1行のみ。 |
| R-004 | TARGET と RETRO 名の開始点の範囲が一致しない | **未解消**（本レポート R-004 に引き継ぎ）。`list-retro-targets.sh:67` は SPEC / REVIEW のみ、`new-retro-file.sh:109` は ASK も含む。今回 ASK を含む開始点が `session_id` の正になったぶん、ずれの影響範囲は広がった。 |
| R-005 | `shared/hosts.md` の `retro` 行が doc テストで固定されていない | **未解消**（本レポート R-005 に引き継ぎ）。`grep -rn retro test/tooling/` は `test-claude-agents.sh` / `test-link.sh` の stem 一覧のみ。 |
| R-006 | `--force` の説明と `session_id` が usage / SKILL.md に無い | **未解消**。ただし今回の修正で「開始点が動いても同じ RETRO に寄る」という新しい意味が加わったため、本レポート R-001（medium）に統合して扱う（usage の文言も R-001 の修正案に含めた）。 |

## 指摘事項

### R-001 [medium] 開始点が増減したときの同一セッション判定が、SKILL.md / usage / SPEC の記述と逆を向いている
- 観点: consistency
- 場所: `skills/ichy-retrospective/SKILL.md:72-73`, `:52-53`, `:67-68` / `skills/ichy-retrospective/scripts/new-retro-file.sh:32-40`, `:18-25` / `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:141`
- 問題: 実装は「既存 RETRO があればその `session_id` と `session_date` を正とし、開始点が後から増減しても同じ RETRO を上書きする」に変わった（`new-retro-file.sh:199-231`）が、運用文書は3箇所とも旧挙動のまま:
  1. `SKILL.md:72`「RETRO の名前はセッション開始日（最小 NNN のファイルの日付）と slug で決まる。同じ slug でも開始日が違えば別の RETRO になる」— 開始点が前に動いたセッションは名前も開始日も動かず、2本目もできない。記述と逆。
  2. `SKILL.md:52-53` と判定表 `:67-68`、usage `:32-40` は `session_id` に触れず、「同一セッション」と「別セッション」を分ける条件（`session_id` の一致、または `sources` の交差）をどこにも書いていない。`--force` の説明も「overwrite an existing RETRO」のままで、別セッションなら拒否することを示さない。
  3. `SPEC:141`（§9 の R-004 対応記録）は「既存 RETRO の session_id が違うときは別セッションとして ... 拒否する」と書いており、今回の修正（不一致でも `sources` が交差すれば同一セッション）と矛盾する。`SPEC:56` の識別子要件だけが新しい。
  SKILL.md は子エージェントの操作手順なので、このままだと「開始日が動いた同一セッション」を別セッションと誤認して `skipped` と報告する、または2本目ができると誤って説明する。修正者自身も 005 の対応ログで「SKILL.md の『判定』表 ... が挙動を書いていない（R-006 と同種の文書側の穴。次のレビューで扱う）」と残している。
- 根拠: `/tmp` の再現で、`2025-09-09` の `002-SPEC` から RETRO を作成し、後から `2025-08-01` の `001-ASK` を追加して `--force` → 出力は `.../2025-09-09-early-RETRO.md`、`session_date: 2025-09-09`、`session_id: "early/2025-09-09/2"`、RETRO は1本のみ。`SKILL.md:72` の記述どおりなら `2025-08-01-early-RETRO.md` が別にできるはず。`grep -rn session_id skills/ test/` は実装とテストにしか当たらない（SKILL.md / usage / shared / README は0件）。SKILL.md の mtime は 10:51:24 で今回の修正（11:17〜11:18）より前。
- 修正案:
  1. `SKILL.md:72` を「RETRO の名前と `session_id` は最初の実行時のセッション開始日（最小 NNN のファイルの日付）と slug で決まり、以後変わらない。開始点が後から増減しても、既存 RETRO の `session_id` が一致するか `sources` が交差すれば同一セッションとみなし、同じ RETRO を `--force` で上書きする（`session_date` も初回の値のまま）」に直す。
  2. `SKILL.md:52-53` と判定表に「別セッション」＝「`session_id` が一致せず `sources` も交差しない」を1行足す。`SKILL.md:27` の `--force` の説明も「同じセッションの再蒸留だけ」に直す。
  3. `new-retro-file.sh:36` の usage を「overwrite the existing RETRO of the same session (another session's RETRO is skipped, and rejected even with --force)」にし、`session_id` の意味（由来セッション。無い旧 RETRO は `sources` で判定）を1行足す。
  4. `SPEC:141` を新挙動に直し、§10 に今回の修正の履歴を足す（R-003 とまとめてよい）。
  5. 旧 RETRO の `sources` 交差は「同一セッション」と「同名ファイルを作り直した別セッション」を区別できない既知の限界なので、その旨を SKILL.md の「判定」に1行書く。
- 確認方法: ドキュメントは文字列契約なので自動テストで固定できる（`test/tooling/test-skill-host-drift.sh` と同じ `grep -qF` 方式、または `test/ichy-retrospective/` に SKILL.md の判定語を assert する integration）。加えて、開始点が増減した同一セッション（skip (exists) / `--force` 成功）、別セッション（skip (other session) / `--force` exit 1）、旧 RETRO 3種の出力と SKILL.md の記述が一致することを確認する。自動化できない残余はなし。
- 状態: fixed

### R-002 [low] 旧 RETRO（`session_id` なし）で開始点が動くと、`session_id` の日付と `session_date`・ファイル名の日付が食い違う
- 観点: correctness
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:226-230`, `:283`
- 問題: `sources` 交差で同一セッションと判定した旧 RETRO に `session_id` が無い場合、`session_id` は今回の最小 NNN から作り直す（`:178` の値が残る）一方、`session_date` は RETRO に記録された値を使う（`:228-230`）。開始点が動いていると、`session_id` の日付が `session_date` とファイル名の日付からずれた RETRO ができる。SPEC:56 の「識別子は内容・追加で変わらない」は旧 RETRO では成り立たず、`session_id` を由来の手掛かりとして読めなくなる。
- 根拠: `/tmp` の再現: `2025-09-09-leg-002-SPEC.md` から RETRO を作成し `session_id` 行だけ削除 → `2025-08-01-leg-001-ASK.md` を追加 → `--force` 後の frontmatter が `session_date: 2025-09-09` / `session_id: "leg/2025-08-01/1"`。`test-new-retro-file.sh:299-352` の旧 RETRO ケースは開始点を動かさないため検出しない。
- 修正案: 旧 RETRO で `session_id` が無いときは、記録済み `session_date` を正として ID を作る（`<slug>/<recorded session_date>/<その日付のファイルの最小 NNN>`）。該当日付のファイルが無いときだけ今回の最小 NNN を使い、その場合は `session_date` も同時に更新して食い違いを残さない（`:228-230` の `|| recorded_date="$first_date"` を、ID と日付を組で決める形にする）。
- 確認方法: 自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）に「`session_id` なし・`session_date` ありの RETRO に、より前の日付の NNN を追加して `--force`」を足し、`session_id` の日付と `session_date` が一致することを assert する。現行実装で落ちることを先に確認してから直す。自動化できない残余はなし。
- 状態: fixed

### R-003 [low] （005 R-003 を引き継ぎ）SPEC のレビュー対応記録が 003 と 004 で混在し、変更履歴に 004・今回の対応が無い
- 観点: consistency
- 場所: `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:134-148`
- 問題: 005 R-003 と同じ。§9 の見出しは「R-001〜R-004」だが、§9 の R-001〜R-003 は 003 の指摘、R-004 だけが 004 の指摘で、どのレポートの番号かが本文から読めない。004 R-001 の対応記録と今回の対応記録も §9 に無く（§9 の R-004 の記述は今回の修正で実装と食い違った）、§10 は初回実装の2行で止まっている。指摘本文は 005 R-003 を正とし、ここでは再指摘しない（`SPEC:141` の内容の修正は R-001 に含めた）。
- 根拠: `:134` の見出し、`:147-148` の履歴2行。今回の SPEC の変更は `:56` の1行のみ（mtime 11:18:52、他の節は不変）。
- 修正案: §9 の見出しを「レビュー対応（003 の R-001〜R-004／004 の R-001／005 の R-001・R-002）」のようにレポート番号つきにし、004 R-001 と今回の対応（開始点が増減しても同じ RETRO に寄せる）を1行ずつ足す。§10 に `| 2026-12-03 | 002 | 005 R-001/R-002 対応（開始点の増減を同一セッションに寄せる、旧 RETRO のテスト追加） |` を足す。
- 確認方法: SPEC §9 の各項目がどのレポートのどの ID への対応か本文だけで辿れること。§10 の最終行が今回の修正を指していること。
- 状態: fixed

### R-004 [low] （005 R-004 を引き継ぎ）TARGET と RETRO 名・`session_id` の開始点の範囲が一致しない
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:8`, `:67` / `skills/ichy-retrospective/scripts/new-retro-file.sh:109`
- 問題: 005 R-004（＝004 R-002）と同じ。`TARGET` は SPEC / REVIEW だけで最小 NNN を選び、`new-retro-file.sh` は ASK も含める。今回 ASK を含む開始点が `session_id`・`session_date` の正になったため、TARGET が示すファイルの日付と RETRO 名・`session_id` の日付が食い違いうる範囲が広がった（例: `001-ASK` + `002-SPEC` では TARGET は `002-SPEC`、RETRO 名と `session_id` は 001 側の日付）。
- 根拠: `list-retro-targets.sh:8` のコメント「the lowest NNN file of a deletable session」と `:67` の glob（SPEC / REVIEW のみ）に対し、`new-retro-file.sh:109` は `*-ASK.md` を含む。今回の修正でどちらも変更されていない（mtime 10:23:41 / 11:17:34 の差は ASK の扱い以外）。
- 修正案: 005 R-004 の修正案のとおり、両スクリプトで開始点のファイル集合（ASK を含めるか）を揃える。揃えないなら、`list-retro-targets.sh:8` のコメントに「開始点は SPEC / REVIEW のみ」と明記し、`new-retro-file.sh` 側の開始点と異なることを書く。
- 確認方法: 自動テスト（integration、`test/ichy-retrospective/test-list-retro-targets.sh`）に ASK 001 + SPEC 002 の fixture を足し、TARGET の日付・`session_id` の日付・RETRO 名の日付が一致することを assert する。自動化できない残余はなし。
- 状態: wontfix

### R-005 [low] （005 R-005 を引き継ぎ）`shared/hosts.md` の `retro` 行が doc テストで固定されていない
- 観点: tests
- 場所: `test/tooling/test-hosts-doc.sh:31-51` / `shared/hosts.md:61`
- 問題: 005 R-005（＝004 R-003 の残り）と同じ。`shared/hosts.md:61` の `| retro | reviewer | ichy-retrospective |` を消しても `./scripts/verify.sh` は green のまま。retro の起動先の契約が回帰テストで守られていない。
- 根拠: `test/tooling/test-hosts-doc.sh` の `need` 群（`:31-51`）に `retro` / `ichy-retrospective` が無い。`grep -rn retro test/tooling/` は `test-claude-agents.sh:58,65` と `test-link.sh:40,50,62` の stem 一覧にしか当たらない。
- 修正案: 005 の修正案のとおり、`need '| `retro` | `reviewer` | `ichy-retrospective` |'` と、`subagent_type` の行・子起動方法の段落に `ichy-retrospective` が含まれることの assert を `test-hosts-doc.sh` に足す。
- 確認方法: 上記 assert を足した状態で `shared/hosts.md` の `retro` 行を削ると `test-hosts-doc.sh` が落ちること（mutation で確認）。手動確認は不要（文字列契約）。自動化できない残余はなし。
- 状態: fixed

### R-006 [info] RETRO の `title` は開始点のファイルから取るため、`title:` を持たない ASK / REVIEW が開始点になると slug に落ちる
- 観点: correctness（軽微）
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:130-145`
- 問題: `title` は最小 NNN ファイルの frontmatter から取り、無ければ slug を使う。開始点が後から下がったセッションを `--force` で再生成できるようになったため、「`title:` を持たない ASK / REVIEW が開始点」の状態で RETRO の `title` と見出しが slug に落ちる経路が実際に踏めるようになった（以前はこの経路自体が別セッション拒否で到達しなかった）。蒸留結果そのものは作業者が書くので実害は小さいが、`title` を手で直した RETRO が再生成で失われる。
- 根拠: `/tmp` の再現: `2025-08-08-a-002-SPEC.md`（`title: "Feature A"`）で RETRO を作成 → `title:` の無い `001-ASK` を追加 → `--force` 後の RETRO が `title: "a"` / `# RETRO: a`。`test-new-retro-file.sh:249-269`（開始点が下がるケース）と `:270-298`（開始日が前にずれるケース）はどちらも `title` を assert していない。
- 修正案: `title` の取得元を「slug のファイルのうち `title:` を持つもの（SPEC → REVIEW → ASK の順で最初のもの）」に変える。または、既存 RETRO を `--force` で上書きするときは既存の `title`（と見出し）を引き継ぐ。どちらでもよいが、前者のほうが初回生成と再生成で同じ結果になる。
- 確認方法: 自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）に「`title:` 無しの ASK が開始点になった状態で `--force` → `title` が slug に落ちない」を足す。現行実装で落ちることを先に確認する。自動化できない残余はなし。
- 状態: wontfix

## テスト / UAT

- 実行した自動テスト: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（全 `test/*/test-*.sh`、README 見出し一致、`bash -n` を含む）。個別に `test/ichy-retrospective/test-new-retro-file.sh` / `test-list-retro-targets.sh` も OK。新コードに bash 4+ 構文（`mapfile` / `readarray` / `${x^^}` / `${x[@]}`）が無いことを grep で確認（`bash -n` も OK）。
- 自動テストの質（mutation で確認）: `new-retro-file.sh:215` の `if retro_sources_intersect "$cand"` を `if false` に変えると `test-new-retro-file.sh` が `a session that gained an earlier NNN must be overwritable with --force (expected 0, got 1)` で落ちる（005 R-002 の「分岐を消しても green」は解消）。追加ケースは実装の写経ではなく、指摘の再現になっている。
- 自動化する範囲: 生成・スキップ・拒否の全分岐（同一セッションの開始点増減、別セッションの再利用、旧 RETRO 3種）、TARGET と RETRO 名・`session_id` の一致、`shared/hosts.md` の `retro` 行、SKILL.md の判定語。層は integration（スクリプトと doc の契約）。
- 未テストで追加が必要なもの（各指摘の「確認方法」に記載）: 開始点の増減 × 旧 RETRO（R-002）、`title:` 無しファイルが開始点（R-006）、ASK 001 + SPEC 002 の TARGET 一致（R-004）、`retro` 行の doc assert（R-005）。
- UAT に残す範囲: RETRO 本文の蒸留品質（何を決定・学びとして拾うか、ASK の未確定を確定として書いていないか）だけ。理由は主観評価で自動判定できないため。合格条件は「セッションに無い理由を足していない」「未確定を確定として書いていない」「各 `D-###` が背景・決定・理由・影響で ADR に切り出せる」。
- 実 `.pistack/` を対象にしたテストが増えていないこと: `test/ichy-retrospective/*` は `mktemp -d` のみを使う（grep で確認）。レビュー前後で `git status --short .pistack` は不変。

## 良い点

- R-001 の修正が「RETRO のパスを計算し直す」のではなく「既存 RETRO を先に見つけて、その ID と日付を正にする」形になっており、開始点が動いてもパス・ID・1本性が保たれる（`/tmp` で実測）。開始日が前にずれるケースも同じ経路で吸収している。
- 判定ロジックが `retro_sources_intersect`（`:186-197`）に1か所だけになり、旧 RETRO の移行経路と開始点の増減が同じ関数を通る。二重実装になっていない。
- R-002 の追加テストが「安全側に倒れる」ことを3方向で固定している（交差すれば上書き、非交差なら skip、由来なしなら拒否）。mutation で実際に赤くなることを確認した。
- 修正範囲が `new-retro-file.sh` と `test-new-retro-file.sh`、SPEC 1行に限定され、SKILL.md・`list-retro-targets.sh`・cleanup・dispatch の既存挙動に触れていない（mtime と差分で確認）。`./scripts/verify.sh` は green。
- bash 3.2 互換を維持している（`local` / `<<<"$(...)"` / `grep -qxF --` のみ、配列の空展開・bash4 構文なし）。

## 未確認・前提

- `./scripts/verify.sh` は実行した（`env -u ICHY_MODE_SUBAGENT` で exit 0）。bash 3.2 実機（docker）は未実行で、構文目視と grep のみ。
- 005 のレポート本文は書き換えていない（`status` のみ `superseded` に更新）。004 以前も未変更。
- 検証はすべて `/tmp` の使い捨てディレクトリで行い、実リポジトリの `.pistack/sessions/` に検証用ファイルを作っていない。
- `sources` の交差を「同一セッション」の証拠に使うため、「セッションを削除して同名ファイルで別セッションを作り直した」場合は区別できない（既知の限界）。旧実装も同名再作成では同一判定だったため、今回の修正でこの限界は広がっていない（同名 001 の再利用を `/tmp` で確認）。
- 同日・同 slug・同じ最小 NNN で番号が振り直されたセッションは `session_id` でも区別できない（005 の未確認と同じ。設計上、内容が同じなら同一とみなす）。
- RETRO 本文の蒸留品質は未評価（テンプレート生成と frontmatter の確認まで）。

## 次のアクション

1. R-001: SKILL.md（`:27`, `:52-53`, `:67-68`, `:72-73`）、`new-retro-file.sh:36` の usage、`SPEC:141` を新挙動（`session_id` / `sources` 交差 / 開始点が動いても1本）に合わせる。§10 の履歴も同時に足す（R-003）。
2. R-002: 旧 RETRO（`session_id` なし）の ID と `session_date` を組で決め、食い違わないようにする。テストを1ケース追加。
3. R-004: `list-retro-targets.sh` と `new-retro-file.sh` の開始点のファイル集合を揃える（または差分をコメントで明記）。
4. R-005: `test-hosts-doc.sh` に `retro` 行の assert を足す。
5. R-006: 任意。`title` の取得元を「`title:` を持つファイル」に変えるか、既存 RETRO の `title` を引き継ぐ。
6. 上記のあと `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` を green にし、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001 [medium] fixed

- 何をしたか: 実装（`session_id` 一致 → `sources` 交差の順で同一セッションを探し、既存 RETRO の ID・日付を正とする）に合わせて文書を直した。
  - `SKILL.md`: 入力の `--force` を「同じセッションの RETRO の作り直し」に直した。`skip (exists)` / `skip (other session)` の直後に同一セッションの条件（`session_id` 一致、`session_id` の無い旧 RETRO は `sources` 交差、どちらも成り立たなければ別セッション）を足した。判定表を「同じセッション」「別セッション」の2行に分け、名前と `session_id` は初回で固定され開始点の増減で変わらないこと、`--force` の範囲、旧 RETRO の `sources` 交差の既知の限界を書いた。旧記述「同じ slug でも開始日が違えば別の RETRO」は削除した。
  - `new-retro-file.sh`: usage の `--force` を「同じセッションの既存 RETRO の上書き（別セッションは skip、`--force` でも拒否）」に変え、`session_id` の意味（由来セッション。無い旧 RETRO は `sources` で判定）を足した。冒頭コメントも同じ範囲で整合させた。
  - `SPEC` §9 の R-004 を新挙動（一致または交差で同一、どちらも無ければ別）に直し、§10 に 005 の実装と本対応の履歴を足した。
  - `test/ichy-retrospective/test-skill-doc.sh`（新規）: SKILL.md と usage の判定語を `grep -qF` で固定し、SKILL.md が引用する stderr 文言がスクリプトに実在することも assert した。
- 検証:
  - `test/ichy-retrospective/test-skill-doc.sh` → `test-skill-doc: OK`。
  - mutation: SKILL.md の同一セッション条件の行を削除 → `FAIL: SKILL.md is missing the identifier match rule`（復元後 OK）。usage を旧文言に戻す → `FAIL: usage is missing the --force scope`（復元後 OK）。
  - `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（既存 `test-new-retro-file.sh` の開始点増減・別セッション・旧 RETRO 3種も green）。
- 触ったファイル: `skills/ichy-retrospective/SKILL.md`、`skills/ichy-retrospective/scripts/new-retro-file.sh`、`test/ichy-retrospective/test-skill-doc.sh`（新規）、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`

### 2026-12-03 R-002 [low] fixed

- 何をしたか: `session_id` の無い旧 RETRO は、記録済み `session_date` とその日付のファイルの最小 NNN から `session_id` を作るようにした。その日付のファイルが残っていないときだけ、今回の最小 NNN と `session_date` を組で更新する。既存の `session_id` がある RETRO は、記録済みの ID と日付を正とする（Q-003。1セッション1ファイルで、日付と識別子をずらさない）。
- 検証: テスト追加前の現行実装は `a legacy session id uses the recorded date and that date's lowest NNN` で失敗。修正後 `bash test/ichy-retrospective/test-new-retro-file.sh` → `test-new-retro-file: OK`。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`test/ichy-retrospective/test-new-retro-file.sh`、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`（識別子の1文）

### 2026-12-03 R-003 [low] fixed

- 何をしたか: §9 の見出しを「003 の R-001〜R-004／004 の R-001／005 の R-001・R-002」にし、各項目にレポート番号を付けた。004 R-001（`fingerprint` から `session_id`）と 005 R-001/R-002（開始点が増減しても同じ RETRO）を1項目ずつ足した。§10 の 005 の行は既存。最終行に今回の対応を足した。
- 検証: SPEC §9 の 003 R-001、003 R-002 / 003 R-003、003 R-004、004 R-001、005 R-001 / 005 R-002 を本文で確認。§10 の最終行は今回の修正。
- 触ったファイル: `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`

### 2026-12-03 R-004 [low] wontfix

- 何をしたか: コードは変えていない。開始点のファイル集合に ASK を含めるかは ASK が答えていない。Q-007 は RETRO の材料に ASK を含めること、Q-004 は削除可能なセッションを対象にすることまでで、TARGET と RETRO 名の最小 NNN の範囲は選んでいない。現状維持。
- 検証: なし（未変更）。
- 触ったファイル: なし

### 2026-12-03 R-005 [low] fixed

- 何をしたか: `test-hosts-doc.sh` に、`| `retro` | `reviewer` | `ichy-retrospective` |` の行、`subagent_type` の行、子の起動方法の段落、PdM の起動先の段落が `ichy-retrospective` を含むことの assert を足した（Q-005。retro ワーカーは確定済みの契約）。
- 検証: `bash test/tooling/test-hosts-doc.sh` → `test-hosts-doc: OK`。`shared/hosts.md` の retro 行を削ると `shared/hosts.md is missing the retro worker row` で exit 1（復元後、行は元の位置に戻っている）。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`。
- 触ったファイル: `test/tooling/test-hosts-doc.sh`

### 2026-12-03 R-006 [info] wontfix

- 何をしたか: コードは変えていない。`title` の取得元（`title:` を持つファイルを順に見るか、既存 RETRO の title を引き継ぐか）は ASK が答えていない。Q-002 は残す5分類、Q-003 はファイル名までで、title の選び方は選んでいない。現状維持。
- 検証: なし（未変更）。
- 触ったファイル: なし
