---
title: "ichy-retrospective"
number: 007
date: 2026-12-03
reviewer: "agent"
target: "2026-12-03-ichy-retrospective-006-REVIEW.md の R-001〜R-006 の解消確認と、その修正で新たに入った差分（回帰を含む）"
scope: "skills/ichy-retrospective（SKILL.md・scripts 2本）、test/ichy-retrospective（3本）、test/tooling/test-hosts-doc.sh、SPEC の FR-004/AC-003/§9・§10。006 の low 4件と info 1件は状態の引き継ぎのみ"
severity: { critical: 0, high: 0, medium: 2, low: 1, info: 1 }
status: superseded
supersedes: ["2026-12-03-ichy-retrospective-006-REVIEW.md"]
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: `2026-12-03-ichy-retrospective-006-REVIEW.md` の R-001〜R-006 の解消確認と、その修正で新たに入った差分（回帰を含む）。判断の正は ASK `2026-12-03-ichy-retrospective-001-ASK.md`（Q-001〜Q-009、status: done）と SPEC `2026-12-03-ichy-retrospective-002-SPEC.md`（status: implemented）。
- **作業ツリーがレビュー中に進んだ**。開始時は 006 の対応が未コミット（15ファイル変更＋未追跡）だったが、レビュー中にワークツリーが HEAD `8175280 fix(ichy-retrospective): do not cite session files from RETRO (#23)` に更新された（対象ファイルの mtime 01:18:22）。本レポートは**現在の HEAD の内容**を対象にしている。現在の `git status --short` は 006 の `status` 変更、本レポート、レビュー中に現れた未追跡の RETRO 7本（`.pistack/retrospecives/2026-12-03-*`。別セッションの蒸留で範囲外）だけである。006 当時の未コミット差分はすべてコミット済み（`#11` 旧 RETRO の ID、`#23` RETRO からファイル参照を外す、など）。
- 読んだ実体: `git log`、`git show --stat HEAD`、`skills/ichy-retrospective/SKILL.md`（108行）、`scripts/new-retro-file.sh`（376行）、`scripts/list-retro-targets.sh`（98行）、`test/ichy-retrospective/*.sh`（3本。主力は `test-new-retro-file.sh` 526行）、`test/tooling/test-hosts-doc.sh`、`shared/hosts.md`、`SPEC` §1〜§10、006 の全指摘と対応ログ。
- 再現はすべて `/tmp` の使い捨てディレクトリで行った。実リポジトリの `.pistack/sessions/` に検証用ファイルは作っていない。
- 範囲外: RETRO 本文の蒸留品質、ADR 生成、bash 3.2 実機（docker）、`.pistack/sessions/` の他セッション、`.pistack/retrospecives/` の既存 RETRO 本文、`ichy-cleanup` / `ichy-mode` の他機能。

## 要約

- 006 の指摘は**ほぼ解消**。R-001（文書と実装の逆転）は SKILL.md・usage・SPEC §9・doc テストが現在の挙動に揃い、R-002（旧 RETRO の ID と日付）は記録済み `session_date` から ID を作る形で直り、R-004（TARGET と開始点）・R-005（`retro` 行の doc テスト）も解消、R-003（SPEC の対応記録）も §9 の見出しと §10 が整った。R-006（`title`）は ASK 側だけ解消。
- 残るのは「同一 slug の別開始日セッションを1本の RETRO にまとめる」規則と、SPEC の FR-004 / AC-003 / テスト名が「開始日が違えば別ファイル」と言い続けている不整合（R-001。medium）。ASK Q-003 は「セッションごとに1ファイル」なので、どちらを正にするかを決める必要がある。
- その規則が同居ケースで実際にどう振る舞うかはテストされておらず、`--force` で先の RETRO が書き換わる（R-002。medium、テスト）。`title` の取得元には未解消分と新しい食い違いが残る（R-003。low）。
- 判定: 要修正（R-001 / R-002）。

## 前回指摘（006）の確認

| ID | 前回の指摘 | 確認結果 |
| --- | --- | --- |
| R-001 | 開始点が増減したときの同一セッション判定が SKILL.md / usage / SPEC と逆を向いている | **解消**。`SKILL.md:56` が同一セッションの条件（`session_id` 一致／記録済みの開始 SPEC・REVIEW が残っている／旧 RETRO は `sources` 交差）を書き、`:70-71` の判定表と `:75-78` の説明、`new-retro-file.sh:50-57` の usage が実装（`:222-241` の `recorded_start_still_present`、`:243-273` の探索順）と一致する。`SPEC:56` と §9（`:134-145`）、§10（`:147-157`）も追随。`test-skill-doc.sh:31-48` が判定語を固定し、`:51-53` で SKILL.md が引用する stderr 文言の実在も見る。**ただし SPEC の FR-004 / AC-003 は旧記述のまま**（R-001 に分離）。 |
| R-002 | 旧 RETRO（`session_id` なし）で開始点が動くと `session_id` の日付と `session_date`・ファイル名の日付が食い違う | **解消**。`new-retro-file.sh:282-302` が記録済み `session_date` を正にし、その日付の SPEC / REVIEW の最小 NNN から ID を作る。該当日付のファイルが無いときは `session_date` と ID を組で現在の最小 NNN に移す（`:296-301`）。`/tmp` で再現: `2025-09-09-leg-002-SPEC` の RETRO から `session_id` 行を削除 → `2025-08-01-leg-001-ASK` を追加 → `--force` 後 `session_date: 2025-09-09` / `session_id: "leg/2025-09-09/2"`（一致）。テストは `test-new-retro-file.sh:335-368`（日付が動く旧 RETRO）と `:370-391`（記録日付のファイルが消えた旧 RETRO）。 |
| R-003 | SPEC のレビュー対応記録が 003/004 で混在し、§10 に履歴が無い | **解消**。§9 の見出しが「003 の R-001〜R-005／004 の R-001／005 の R-001・R-002」（`SPEC:134`）になり、004 R-001 が独立項目（`:142`）、その後の変更が `:145`、§10 に 005・006・ASK 開始点・`sources` 廃止の履歴（`:152-157`）。細部: §9 の見出しに 006 の ID は無い（本文の「その後」と §10 で辿れる）。 |
| R-004 | TARGET と RETRO 名・`session_id` の開始点の範囲が一致しない | **解消**。`list-retro-targets.sh:8-11` と `:77-88` が開始点を SPEC / REVIEW の最小 NNN に限定し、ASK は TARGET にしない。`new-retro-file.sh:126-141` も ASK を開始点から外す（`:134`）。`/tmp` で再現: `2025-01-01-mix-001-ASK` + `2025-02-02-mix-002-SPEC` + `-003-REVIEW` で TARGET は `2025-02-02-mix-002-SPEC.md`、RETRO は `2025-02-02-mix-RETRO.md`、`session_id: "mix/2025-02-02/2"`（一致）。`SPEC:145` に記録あり。 |
| R-005 | `shared/hosts.md` の `retro` 行が doc テストで固定されていない | **解消**。`test/tooling/test-hosts-doc.sh:53` が `\| retro \| reviewer \| ichy-retrospective \|` を `need` し、`:55-61` が `subagent_type` 行と子起動方法の段落に `ichy-retrospective` があることを assert する。`shared/hosts.md:61` が実体。 |
| R-006 | `title:` を持たない ASK / REVIEW が開始点になると `title` が slug に落ちる | **一部解消**。ASK を開始点から外したため（`new-retro-file.sh:134`）ASK 側は解消。**REVIEW 側は未解消**（本レポート R-003）。 |

## 指摘事項

### R-001 [medium] 同一 slug の別開始日セッションを1本の RETRO にまとめる規則が、SPEC の FR-004 / AC-003 と ASK Q-003 に書かれた「1セッション1ファイル」と食い違う
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:6-9`, `:22-31`, `:222-241`, `:255-271` / `skills/ichy-retrospective/SKILL.md:70`, `:75` / `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:54`, `:73`, `:103` / `test/ichy-retrospective/test-new-retro-file.sh:95-107`
- 問題: 現在の実装は「既存 RETRO の `session_id` が一致するか、**その開始日と NNN の SPEC / REVIEW がまだディレクトリに残っている**なら同一セッション」と判定する（`:222-241`, `:255-271`）。`sources` は slug 単位で全ファイルを集めるため（`:126-141`）、別の日付から始まった同 slug のセッションが同居していると、先の RETRO の開始ファイルが残っている限り**必ず同一セッション**になる。
  1. 開始日が違う同 slug のセッションを渡しても新しい RETRO は作られず、既定は `skip (exists)`（`:320-324`）、`--force` は先の RETRO を書き直す（`:344-373`）。
  2. これは SPEC FR-004「別の日付で始まった同 slug の別セッションを上書きしない」（`SPEC:54`）、AC-003「同 slug でもセッション開始日が違えば別ファイルになる」（`SPEC:73`）、テスト計画の同じ行（`SPEC:103`）と逆。スクリプトのヘッダも「The date keeps the record 1:1 with the session even when a later session reuses the same slug」（`new-retro-file.sh:8-9`）と、実装が保証しない 1:1 を書いている。
  3. ASK Q-003 の回答は「セッションごとに1ファイル（`YYYY-MM-DD-<slug>-RETRO.md`）」。同居する2セッションを1ファイルにまとめる挙動は、この回答の前提（1セッション＝1ファイル）と衝突する。ASK には「同居したときどちらを正にするか」の回答は無い。
  4. テスト側の「同じ slug でもセッション開始日が違えば別の RETRO になる」（`test-new-retro-file.sh:95`）は、直前に旧セッションのファイルを消す（`:96`）ため通っている。同居したままの検証は無く、AC-003 の文言を裏づけていない。
  5. 実害: 同居状態で `--force` を使うと先のセッションの RETRO 本文（手で書いた蒸留）が失われる。既定でも後のセッション専用の RETRO はできないため、「セッションごとに残す」という利用目的から外れる。
- 根拠: `/tmp` の再現（`mktemp -d`。実 `.pistack/` は不使用）。
  - 再現1: `2025-08-01-two-001-SPEC.md`（`title: "Sess A"`）で RETRO 作成 → RETRO に `MANUAL-A` を追記 → `2025-09-09-two-001-SPEC.md`（`title: "Sess B"`）を**消さずに**追加 → `<B>` で実行すると `skip (exists): .../2025-08-01-two-RETRO.md`、exit 0。`--force` で exit 0、`2025-08-01-two-RETRO.md` の `MANUAL-A` は消え（`grep -c` が 0）、RETRO は1本のまま。`session_date: 2025-08-01` / `session_id: "two/2025-08-01/1"`。
  - 再現2: `2025-08-01-two-002-SPEC.md` で RETRO 作成 → `MANUAL-A2` 追記 → `2025-09-09-two-001-SPEC.md` を追加 → `<B>` に `--force` で exit 0。RETRO は `title: "Sess B2"` になったが `session_date: 2025-08-01` / `session_id: "two/2025-08-01/2"` のまま（先のセッションの ID・日付に後のセッションのタイトルが載る。R-003 も参照）。
- 修正案: どちらを正にするかを決め、コード・SPEC・テストを同じ規則にする。
  1. 文書を実装に合わせる（最小変更）: `SPEC:54` と `:73`、`:103`、`new-retro-file.sh:6-9` を「同じ slug では、記録済みの開始 SPEC / REVIEW が残っている間は1本の RETRO にまとめる。開始ファイルを消したあとに同じ slug で始めたセッションは別の RETRO になる」に直し、ASK Q-003 の「1セッション1ファイル」との関係（同一 slug の同居は1つの蒸留単位として扱う）を1行書く。テスト名（`test-new-retro-file.sh:95`）も実際の条件（旧ファイルを消したあと）に合わせる。
  2. 実装を FR-004 / AC-003 / Q-003 に合わせる: `:255-271` の第2パスで、記録済み `session_date` が今回の開始日（`first_date`）と違う候補は同一セッションにしない。開始点が前に動く同一セッション（`test-new-retro-file.sh:485-503`）は、日付が動くケースとして別扱いにするか、`session_date` の一致を条件から外す代わりに RETRO 側の開始ファイルの存在だけを見る、など規則を明文化する。この場合、旧 RETRO の移行（`:266`）と `sources` 交差の扱いも同時に見直す。
  3. どちらを選ぶにせよ、`SPEC` の FR-004・AC-003・テスト計画と `SKILL.md:70-78`・usage・`test-skill-doc.sh` の語を一致させる。
- 確認方法: 同居ケースの integration テスト（R-002）で、決めた規則どおりのパス・ID・本文（`MANUAL` 行の存否）を assert する。`./scripts/verify.sh` と `test/ichy-retrospective/*` が green。自動化できない残余はなし。
- 状態: fixed

### R-002 [medium] テストケース不十分: 同一 slug・別開始日のセッションが同居するケースが無く、別セッション／同一セッションの境界が実質検証されていない
- 観点: tests
- 場所: `test/ichy-retrospective/test-new-retro-file.sh:95-107`, `:189-210`, `:212-234`, `:464-503` / `test/ichy-retrospective/test-skill-doc.sh:45-48`
- 問題: 別セッション判定のテストは、いずれも直前に旧セッションのファイルを消してから新しいセッションを作る（`test-new-retro-file.sh:96`, `:198`, `:222`, `:513`）。この形だと `sources` も開始ファイルも空になるため「別セッション」になり、**同居したまま**の経路（retro は cleanup の前に走るので現実に起こる）が1件も無い。R-001 の同居時の挙動（新しい RETRO ができず `--force` が先の RETRO を書き換える）は、`./scripts/verify.sh` が green のまま検出できない。あわせて、doc テストは SKILL.md の文言だけを見て SPEC を見ないため、`SPEC:73`（AC-003）と SKILL.md の規則が食い違っていても green になる（実際に食い違っている）。「同じ slug でもセッション開始日が違えば別の RETRO になる」というテスト名（`:95`）は、実際には旧ファイルを消したあとの挙動しか試していない。
- 根拠: `test-new-retro-file.sh` の別セッション系の各節が `rm -f` で旧ファイルを消してから作成している（`:96`, `:198`, `:222`, `:513`）。同居のまま実行するテストは `grep -n 'coexist\|残したまま\|両方' test/ichy-retrospective/*.sh` で0件。`test-skill-doc.sh` は `SKILL` だけを対象に `grep -qF` する（`:9`, `:17-25`）。R-001 の再現手順を追加すると現行実装で落ちることを `/tmp` で確認済み。
- 修正案:
  - 追加する自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）:
    1. 開始日 A のセッションで RETRO を作成して `MANUAL-A` を追記 → **ファイルを消さずに**開始日 B・同 slug のセッションを追加 → `<B>` で実行。期待（R-001 で規則を決めたあと）: (a) 1本にまとめる規則なら、出力は A の RETRO、stderr は `skip (exists)`、RETRO は1本、`--force` 後の `title`・`session_date`・`session_id` が同じセッションの値で揃う、(b) 別 RETRO の規則なら、出力は `.../<B の日付>-<slug>-RETRO.md`、A の RETRO は `--force` でも不変（`MANUAL-A` が残る）。
    2. 同じ同居状態で `<B>` に `--force`。期待: 選んだ規則どおり（(a) なら A の RETRO が再生成され、本文が A+B の材料から作られる。(b) なら B の RETRO が作られ、A の RETRO は不変）。
    3. 開始ファイルを消したあとの同 slug セッション（`test-new-retro-file.sh:504-525` の既存ケース）が、規則どおり別 RETRO になること。
    4. 開始点が前に動く（より前の日付の SPEC を追加する）ケース（`:485-503`）で、規則に沿った `session_date`・`session_id`・`title` を assert する（現在は RETRO が1本になることだけを見ている）。
    5. `test-skill-doc.sh` に `SPEC` の FR-004 / AC-003 の語と SKILL.md の規則が一致することの assert を1件足す（`ROOT/.pistack/sessions/...002-SPEC.md` を読むか、README/SPEC の語を固定する。SPEC はセッション削除対象なので、恒久的な契約は README か SKILL.md に置くのが望ましい）。
  - 自動化できない残余と理由: RETRO 本文の蒸留品質だけ（主観評価で自動判定できない）。
  - 手動で確認する場合: 不要（上記はすべて自動化できる）。
- 確認方法: 追加テストが現行実装で赤くなることを先に確認してから R-001 を直す。修正後 `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が green。
- 状態: fixed

### R-003 [low] （006 R-006 の残り）`title` の取得元が開始ファイル固定で、REVIEW が開始点だと slug に落ち、吸収したセッションでは ID・日付とタイトルが食い違う
- 観点: correctness
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:149-163`, `:243-303`
- 問題: `title` は「SPEC / REVIEW の最小 NNN のファイル」（`:121-141` の `first`）の frontmatter からだけ取る。006 R-006 は ASK を開始点から外したことで ASK 側だけ直り、**REVIEW 側は未解消**。REVIEW は `title:` を持たないことが多く（テストの REVIEW fixture も `status:` だけ）、開始点が REVIEW だと `title` が slug に落ちる。さらに R-001 の再現2のとおり、既存 RETRO を「記録済み開始ファイルが残っている」ことで同一と判定した場合、`title` は現在の `first`（後の日付のファイル）から取り、`session_id`・`session_date`・パスは既存 RETRO の値を使うため、1つの RETRO の中でタイトルと識別子が別セッションを指す。
- 根拠: `/tmp` の再現: `2025-01-01-r-001-REVIEW.md`（`title:` 無し）+ `2025-01-01-r-002-SPEC.md`（`title: "Real Title"`）→ RETRO は `title: "r"` / `# RETRO: r` / `session_id: "r/2025-01-01/1"`。R-001 の再現2でも `title: "Sess B2"` に対し `session_id: "two/2025-08-01/2"`。
- 修正案: `title` の取得元を「`session_id` が指す開始ファイル（なければ開始日と同じ日付の SPEC / REVIEW、それでも無ければ `title:` を持つ最初の SPEC / REVIEW）」にし、`--force` の再生成でもタイトルが識別子と同じセッションを指すようにする。REVIEW しか無いセッションのためのフォールバック（slug）は残してよいが、その場合も `title:` を持つファイルがあればそちらを優先する。
- 確認方法: integration テストに (a) REVIEW が開始点（`title:` 無し）で `title:` を持つ SPEC があるケース、(b) 後のセッションを吸収した `--force` で `title` と `session_id` の日付が一致するケース、を足す。現行実装で落ちることを先に確認する。
- 状態: fixed

### R-004 [info] 旧 RETRO は開始ファイルが消えると書き直せず、復旧手順が SKILL.md に無い
- 観点: errors
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:210-219`, `:255-271`, `:310-325` / `skills/ichy-retrospective/SKILL.md:78`
- 問題: `session_id` の無い旧 RETRO は `sources` の交差だけで同一判定する。`sources` は現存ファイルとの交差なので、開始ファイルが消えていると交差せず、計算上の RETRO パスが既存 RETRO と一致する場合は `skip (other session)` / `--force` で `refusing to overwrite another session`（exit 1）になる。SKILL.md は `sources` 交差の限界（`:78`）を書くが、「開始ファイルが消えた旧 RETRO を書き直したいときは RETRO に `session_id` を手で足す」という復旧手順が無い。
- 根拠: `/tmp` の再現: `2025-01-01-l-001-SPEC` + `-002-REVIEW` で RETRO 作成 → `session_id` を落として `sources` に `001-SPEC` を書く → `001-SPEC` を削除 → `002-REVIEW` で `--force` → `refusing to overwrite another session: .../2025-01-01-l-RETRO.md`、exit 1。既存 RETRO は不変（安全側）。
- 修正案: SKILL.md の「判定」に復旧手順を1行足す（「旧 RETRO の開始ファイルが消えている場合は、RETRO の frontmatter に `session_id` を手で足してから `--force` する」）。実装変更は不要。
- 確認方法: 文言の追加のみ。doc テストに1語追加して固定してよい。自動テストで挙動を変えない。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（重要な分岐はほぼ覆われている）。生成・スキップ・`--force`・旧 RETRO 3種＋日付移動・開始点の増減・セッション削除後の別セッション・TARGET 列挙・KEEP（git 追跡）・symlink 拒否・RETRO にパスを書かないこと・SKILL.md/usage の語を integration/文字列契約で固定している。同居する別開始日セッションだけが抜けている。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は `verify: all checks passed`、`test/ichy-retrospective/*` も3本 OK（実測）。
- 追加すべき自動テスト: R-002 に記載（integration、同居・`--force`・開始ファイル削除後・開始点が前に動くケース・SPEC と SKILL の語の一致）。層は integration（スクリプトと doc の契約）で足りる。
- 自動化できない残余と理由: RETRO 本文の蒸留品質（何を決定・学びとして拾うか、ASK の未確定を確定として書いていないか）だけ。主観評価で自動判定できない。
- 手動で確認する場合の手順: 蒸留品質のみ。生成された RETRO を読み、セッションに無い理由を足していないこと、`確度: 暫定` / `未回答` を確定として書いていないこと、各 `D-###` が背景・決定・理由・影響で ADR に切り出せること、セッションのファイルパス・ファイル名が書かれていないことを確認する。
- 合格条件: `./scripts/verify.sh` が green、R-001 の規則が SPEC・SKILL.md・テストで一致、同居ケースの期待値が固定されている。

## 良い点

- RETRO からセッションファイルのパスとファイル名を外した（`new-retro-file.sh:14-15`, `SKILL.md:17`, `:43`, `:76`）のは、cleanup がファイルを消す設計と整合する。旧 RETRO の `sources` を書き戻さない判断（`test-new-retro-file.sh:70`, `:332`, `:404` と、`new-retro-file.sh:344-373` が `sources` を書かないこと）も一貫している。
- 旧 RETRO の ID と `session_date` を組で決める形（`:282-302`）は、006 R-002 の指摘を「ID を記録日付に合わせる」で解き、日付のファイルが消えたときだけ両方動かす条件を明示している。テスト（`test-new-retro-file.sh:335-368`, `:370-405`, `:407-439`）が3方向を固定している。
- 同一セッション判定が `recorded_start_still_present`（`:222-241`）に集約され、`session_id` の文字列操作（`/` 区切り）を1か所で検証している。`test-skill-doc.sh` が SKILL.md の引用する stderr 文言をスクリプトと突き合わせるので、SKILL.md だけが先に変わる drift を検出できる。
- 開始点を SPEC / REVIEW に揃えた（`list-retro-targets.sh:8-11`, `new-retro-file.sh:134`）ことで、TARGET の日付・RETRO 名・`session_id` が一致する。ASK だけのセッションで値がずれる経路が消えた。
- テストが 526 行に増え、旧 RETRO・KEEP・symlink・パス非記載まで含めて回帰を固定している。`./scripts/verify.sh` は green。

## 未確認・前提

- **レビュー中に対象が変わった**。開始時は 006 対応の未コミット差分（15ファイル変更＋未追跡）を読んだが、その途中でワークツリーが HEAD `8175280` に更新された（mtime 01:18:22）。本レポートは更新後の内容で再検証している。006 の対応ログが主張する検証結果（mutation など）は 006 当時のコードに対するもので、現在のコードでは再実行していない（現在の `test-skill-doc.sh` の mutation は R-002 の追加テストで代替する想定）。
- 006 のフロントマター `status` は HEAD では `fixed` だった。再レビューの規則に従い、本レポートの作成時に `superseded` へ変更した（006 本文は未変更）。これは本レポート以外で唯一変更したファイルである。
- `./scripts/verify.sh` は `env -u ICHY_MODE_SUBAGENT` で実行し exit 0。bash 3.2 実機（docker）は未実行で、構文目視と grep（`mapfile` / `readarray` / `${x^^}` なし）のみ。
- 実リポジトリの `.pistack/sessions/` には本レポート以外を追加していない。再現はすべて `mktemp -d` の下。
- 同居ケースの「どちらを正にするか」は ASK に回答が無い（Q-003 は1セッション1ファイル、Q-008 はスキップ/`--force` までで、同居時の同一性は未定義）。R-001 の修正案 1 と 2 のどちらを採るかは仕様判断で、ここでは決めていない。
- RETRO 本文の蒸留品質は未評価（テンプレート生成と frontmatter、テストの検証範囲まで）。`.pistack/retrospecives/` の既存 RETRO 3本の本文も読んでいない。
- 他に未完了セッションは無い（`pick-resume-session.sh` は本セッションのみを返した）。

## 次のアクション

1. R-001: 同居時の同一性の規則を決める（1本にまとめる／別 RETRO にする）。決めた規則を `SPEC` FR-004・AC-003・テスト計画、`new-retro-file.sh:6-9`、`SKILL.md:70-78`、`test-skill-doc.sh`、テスト名に一致させる。
2. R-002: 同居ケース・開始ファイル削除後・開始点が前に動くケースの integration テストを追加し、現行実装で赤くなることを確認してから R-001 を直す。
3. R-003: `title` を `session_id` の開始ファイル優先にし、REVIEW 開始点と吸収ケースのテストを足す。
4. R-004: SKILL.md の「判定」に旧 RETRO の復旧手順を1行足す。
5. 上記のあと `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` を green にし、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-04

- R-001: fixed。判断は ASK Q-003 と SPEC FR-004 / AC-003（同 slug でも開始日が違えば別ファイル）。実装を合わせた。対象ファイルと同じセッションだけを材料にし、別開始日の同居は別 RETRO にする。より小さい NNN が同じ日付かより前の日付で足され、記録済みの開始ファイルが残っているときは、今までどおり 1 本のまま（`session_id` と `session_date` は初回の値）。SKILL.md・usage・SPEC の識別子の文と §9 / §10 を同じ規則に揃えた。
- R-002: fixed。同居（同じ NNN の別開始日、より小さい NNN がより後の日付、後のセッションに続き番号がある場合）、`--force` でも先の RETRO が不変なこと、開始点が前に動くときの `title` を integration で固定した。開始ファイル削除後の別セッションは既存ケースのまま。`test-skill-doc.sh` が SPEC の FR-004 / AC-003 の語と SKILL.md の一致を見る。修正前に `bash test/ichy-retrospective/test-new-retro-file.sh` が `the title stays on the file the session id names` で落ちることを確認してから直した。
- R-003: fixed。`title` は `session_id` が指す開始ファイル、無ければ同じ開始日で `title` のある SPEC / REVIEW、それでも無ければ `title` のある最初の SPEC / REVIEW、無ければ slug。REVIEW 開始点で SPEC に title があるケースと、開始点が前に動いた `--force` で title が識別子側に残るケースをテストした。
- R-004: fixed。SKILL.md の判定に、旧 RETRO の開始ファイルが消えているときは frontmatter へ `session_id` を手で足してから `--force` する、と 1 行足した。挙動は変えていない。doc テストでその文を固定した。
- 検証: 修正前 `bash test/ichy-retrospective/test-new-retro-file.sh` は失敗。修正後 `bash test/ichy-retrospective/test-new-retro-file.sh`、`test-skill-doc.sh`、`test-list-retro-targets.sh` は OK。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は `verify: all checks passed`（exit 0）。途中 `test-dispatch.sh` の timeout watcher（`sleep 1800`）が 1 回止まり、その sleep を止めたあとテストは OK になり、スイートは完走した。
- 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`、`test/ichy-retrospective/test-skill-doc.sh`、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`、本レポート。
- 追加発見: `ichy-mode` の `dispatch.sh` が、子の終了後に timeout watcher の `wait` から戻らないことがある（今回は `FAKE_PI_EXIT=7` の経路で `sleep 1800` が残った）。対象外のため未修正。次のレビューへ。
- 残 open: 0
