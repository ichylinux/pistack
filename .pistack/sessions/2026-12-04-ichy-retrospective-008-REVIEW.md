---
title: "ichy-retrospective"
number: 008
date: 2026-12-04
reviewer: "agent"
target: "2026-12-03-ichy-retrospective-007-REVIEW.md の R-001〜R-004 の解消確認と、その修正差分（SKILL.md・new-retro-file.sh・test 2本・SPEC 002）の回帰"
scope: "skills/ichy-retrospective（SKILL.md・scripts/new-retro-file.sh）、test/ichy-retrospective（test-new-retro-file.sh・test-skill-doc.sh）、SPEC 002 の FR-004 / 識別子 / AC-001 / AC-003 / §9 / §10。周辺の証拠として list-retro-targets.sh・cleanup-reviews.sh・new-review-file.sh・scripts/verify.sh を読んだ（変更はしていない）。007 の low 1件・info 1件は状態の引き継ぎのみ"
severity: { critical: 0, high: 2, medium: 2, low: 1, info: 0 }
status: superseded
supersedes: ["2026-12-03-ichy-retrospective-007-REVIEW.md"]
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: 007 の R-001〜R-004 の解消確認と、その修正で新たに入った差分（回帰を含む）。判断の正は ASK 001（Q-003、status: done）と SPEC 002（status: implemented）。ASK Q-003 / SPEC FR-004 / AC-003 を正とし、同 slug でも開始日が違えば別 RETRO にする、という決定はユーザ承認済みとして扱い、決め直しは求めない。
- 読んだ実体: 未コミット差分 6 ファイル（`git diff`）、`skills/ichy-retrospective/SKILL.md`（全 108 行）、`scripts/new-retro-file.sh`（全 470 行）、`test/ichy-retrospective/test-new-retro-file.sh`（全 609 行）、`test-skill-doc.sh`（全 88 行）、SPEC 002 の §4・§5・§6・§7・§9・§10、007 の全指摘と対応ログ。
- 周辺の根拠として読んだもの: `list-retro-targets.sh`（全 98 行）、`skills/ichy-cleanup/scripts/cleanup-reviews.sh:18`（セッション＝同じ slug の集合）、`skills/ichy-review/scripts/new-review-file.sh:7-9, 82-99`（NNN は同 slug の最大 + 1）、`scripts/verify.sh:180-186`（`test/*/test-*.sh` を全部実行）。
- 再現はすべて `/tmp` の使い捨てディレクトリ（`rt1`〜`rt7`）で行った。実リポジトリの `.pistack/sessions/` に検証用ファイルは作っていない。
- 範囲外: ichy-mode / ichy-cleanup / ichy-review のコード変更、RETRO 本文の蒸留品質、`.pistack/retrospecives/` の既存 RETRO 本文、bash 3.2 実機（docker）。

## 要約

- 007 の R-003（`title`）と R-004（復旧手順の追記）は入った。R-004 の文言は値が不正確（R-005）。R-001 と R-002 は**実装が追いついていない**。
- 中心: 同居する同 slug の後発セッションは、実運用の採番（NNN は同 slug の最大 + 1）では**必ず先発セッションに吸収される**。既定は `skip (exists)` で後発の RETRO が作れず、`--force` は先発の RETRO を上書きして手書きの蒸留を失う。現行テストは「後発の NNN が小さい」不自然な配置だけで、これを検出しない（R-001 / R-004）。
- 「同 slug・別開始日は別ファイル」は cleanup のセッション定義（slug 単位）とも噛み合っていない（R-001 / R-002）。
- 追加された doc テストがセッション配下の SPEC を必須にしたため、cleanup 後に `./scripts/verify.sh` が赤になる（R-003。前回 R-002 が警告した点）。
- 判定: 要修正（R-001 / R-003。規則の決定が必要）。

## 前回指摘（007）の確認

| ID | 前回の指摘 | 確認結果 |
| --- | --- | --- |
| R-001 | 同居する別開始日セッションを1本にまとめる挙動が FR-004 / AC-003 と逆 | **未解消**。`in_target_session`（`new-retro-file.sh:145-171`）は「同じ日付」か「(a) より小さい NNN がより前の日付」「(b) より大きい NNN がより後の日付」を同一とし、除外は「対象日付に同じか小さい NNN の SPEC / REVIEW があるとき」だけ。NNN は同 slug の最大 + 1 で採番される（`new-review-file.sh:7-9, 82-99`）ため、後発セッションの最初のファイルは常に最大 NNN になり、(a) で吸収される。実測は本レポート R-001。007 の対応ログと各指摘の `状態: fixed` は、この点では実装と合っていない。 |
| R-002 | 同居ケースのテストが無く、境界が検証されていない | **一部解消**。同居・`--force`・続き番号・REVIEW 開始点の `title` は追加された（`test-new-retro-file.sh:531-596`, `:597-608`）。ただし同居ケースは「後発の NNN が小さい」配置と「後発日付に小さい NNN の SPEC を置く」配置だけで、実運用の単調増加を試していない（本レポート R-004）。 |
| R-003 | `title` が開始ファイル固定で、REVIEW 開始点や吸収時に ID と食い違う | **解消（通常経路）**。`title` は `session_id` が指す開始ファイル → 同じ開始日で `title:` のある SPEC / REVIEW → `title:` のある最初の SPEC / REVIEW → slug の順に解決する（`new-retro-file.sh:371-434`）。`test-new-retro-file.sh:597-608`（REVIEW 開始点＋同日の titled SPEC）と `:483-484`, `:505-506`（開始点が動いても記録済み title を保つ）で固定。吸収時の ID とタイトルのずれは R-001 の再現2に含まれる（`title` と `session_id` が同じセッションを指すので、ここでの食い違いは解消）。 |
| R-004 | 旧 RETRO の復旧手順が SKILL.md に無い | **解消（ただし値が不正確）**。`SKILL.md:79` に追記され、`test-skill-doc.sh:56` が文言を固定。ただし「開始ファイルと残りの日付が違う」場合は示された値が一致せず、二重 RETRO になる（本レポート R-005）。 |

## 指摘事項

### R-001 [high] 同居する同 slug の後発セッションが、実運用の採番では先発の RETRO に吸収され、`--force` で先発の蒸留が失われる
- 観点: correctness
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:145-171`, `:224`, `:251-299` / `skills/ichy-retrospective/SKILL.md:57`, `:76` / `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:56`, `:73`, `:103` / `test/ichy-retrospective/test-new-retro-file.sh:531-596`
- 問題: 同一セッション判定は「同じ日付」を無条件に同一とし、日付が違うものは (a) より小さい NNN がより前の日付、(b) より大きい NNN がより後の日付、の2方向だけ同一にする（`:145-171`）。除外条件は「対象日付に、その候補の NNN 以下（(b) では `target_nnn` 以下）の SPEC / REVIEW があること」だが、後発セッションの最初のファイルは常に最大 NNN（`new-review-file.sh:7-9, 82-99` の max + 1）なので、この除外は実運用では成立しない。結果、後発セッション B を TARGET にすると先発 A の開始ファイルが同一セッションとして `sources` に入り、`first` が A の開始ファイルになって `retro` の計算パス（`:224`）も A の RETRO になる。既定は `skip (exists)` で B の RETRO が作れず、`--force` は A の RETRO を B の材料で書き直す。逆方向（A の RETRO が無く B の RETRO だけがある状態で A を処理）では、`sources` に B の開始ファイルが入るため `recorded_start_still_present`（`:251-268`）が B を同一と判定し、A が B の RETRO を上書きする。SKILL.md:57/76 の「同 slug でも開始日が違えば別ファイル」「同居していても先の RETRO は `--force` では書き換わらない」は、この状態では成り立たない。
- 根拠: `/tmp` の再現（`mktemp -d`。実 `.pistack/` は不使用）。
  - 再現1（`/tmp/rt1`）: `2025-08-01-two-001-SPEC.md`（`title: "Sess A"`）で RETRO 作成 → `MANUAL-A` 追記 → 同 slug の後発 `2025-09-09-two-003-SPEC.md`（`title: "Sess B"`）を追加 → B で実行すると `skip (exists): .../2025-08-01-two-RETRO.md`、exit 0、B の RETRO はできない。`--force` で exit 0、ファイルは1本のまま `MANUAL-A` が消え、`title: "Sess A"` / `session_id: "two/2025-08-01/1"` のまま（B のタイトルも入らない）。
  - 再現2（`/tmp/rt3`）: A `2025-08-01-two-001-SPEC.md`、B `2025-09-09-two-002-SPEC.md`、B の RETRO だけがある状態で A を実行 → `skip (exists): .../2025-09-09-two-RETRO.md`、`--force` で B の RETRO が A で上書きされ `MANUAL-B` が消える。
  - 003 セッション（001@08-01 / 002@08-20 / 003@09-09）でも同じで、どれを TARGET にしても1本に寄る。
  - 現行テストの同居配置は A=002・B=001（`:561`, `:565`）と、後発日付に小さい NNN の SPEC を置く（`:583-584`）ものだけなので、上記は green のまま検出されない。
  - 付随: `sources` には「より前の日付の小さい NNN」の ASK も入るため、ASK も別セッションの材料として混ざりうる（`:148-157` は種別を見ない）。
  - パイプラインとの不整合: cleanup のセッション定義も「同じ slug の SPEC / REVIEW の集合」（`cleanup-reviews.sh:18`）であり、「同 slug・別開始日＝別セッション」は他の工程と一致していない。
- 修正案: 規則を1つに決め、コード・SPEC・SKILL・TARGET 列挙・テストを同じ規則にする（ASK/FR-004 の決定自体は変えない前提で、実現可能な形に落とす）。
  1. 現行パイプライン（slug 単位）に合わせる（最小変更）: SKILL.md:57/76 と SPEC:56、AC-003（`:73`）、テスト計画（`:103`）から「同 slug でも開始日が違えば別ファイル」の文を削り、「開始ファイルが残っている間は同 slug の系列を1本にまとめる。開始ファイルを消したあとの残りだけ別 RETRO」に戻す。`test-new-retro-file.sh:531-596` の同居テストは削除する。FR-004 の「別の日付で始まった同 slug の別セッションを上書きしない」は「開始ファイルが消えたあとの別セッション」に限定した文に直す。
  2. 開始日でセッションを分ける: `new-retro-file.sh` に `--session-start <path>`（TARGET を明示）を足す、または ASK / SPEC / REVIEW の frontmatter にセッション開始の印を書く。cleanup・`list-retro-targets.sh`・採番も開始日単位に変える必要がある（R-002）。`in_target_session` の暗黙ヒューリスティックだけでは判定できない。
  3. どちらでも、`in_target_session` の (a)(b) 判定と例外条件を文書化し、テストで固定する。
- 確認方法: 再現1・2を integration テスト（`test/ichy-retrospective/test-new-retro-file.sh`）にする。A=001@08-01 → B=002（または 003）@09-09 の単調増加で、`--force` 後の A 本文の `MANUAL-A` 存否、ファイル数、B の `session_id` / `title` を assert。逆順（A の RETRO が無い状態）も1件。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が green。
- 状態: fixed

### R-002 [medium] TARGET 列挙と SPEC の AC-001 が slug 単位のままで、「同 slug・別開始日は別 RETRO」と矛盾する
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:71-88` / `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:71`, `:89`, `:101`
- 問題: `list-retro-targets.sh` は slug ごとに最小 NNN の1ファイルだけを TARGET にする（`:75-88`）。同居する後発セッションは TARGET にならないため、既定の流れ（targets → retro → cleanup）では2本目の RETRO は作られない。SPEC AC-001 は「同じ slug は1行にまとめる」と明記しており、AC-003 の「別ファイル」と両立しない。設計方針（`:89`）も「TARGET の日付と RETRO 名の日付は一致する」のままで、007 は AC-003 / FR-004 / 識別子 / §9 / §10 だけを更新した。
- 根拠: `/tmp/rt1`（A=08-01/001、B=09-09/003）で `list-retro-targets.sh` を実行すると TARGET は `2025-08-01-two-001-SPEC.md` の1行だけで、`2025-09-09-two-003-SPEC.md` は出ない（cleanup の DELETE 行は slug 単位のため）。`grep -n '同じ slug は1行' SPEC` が `:71`。
- 修正案: R-001 で 1（slug 単位）を選ぶなら AC-001 はそのままでよく、AC-003 / FR-004 / SKILL の「別ファイル」を戻す。R-001 で 2（開始日単位）を選ぶなら `list-retro-targets.sh` を開始日単位にし、AC-001 の「同じ slug は1行にまとめる」を「同じ開始日は1行」に直し、`test/ichy-retrospective/test-list-retro-targets.sh` に同居ケースを足す。
- 確認方法: integration。同居ディレクトリ（A=001@08-01、B=002@09-09）で TARGET 行数を assert（選んだ規則どおり 1 行 or 2 行）。SPEC を消した複製でも verify が green（R-003 と併せて）。
- 状態: fixed

### R-003 [high] テストケース不十分・環境依存: `test-skill-doc.sh` がセッション配下の SPEC を必須にしたため、cleanup 後に `./scripts/verify.sh` が赤になる
- 観点: tests
- 場所: `test/ichy-retrospective/test-skill-doc.sh:45-56`
- 問題: 文字列契約のためだけに `$ROOT/.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md` を必須（`:47-48`）にし、そのファイルの中身を grep する（`:53-54`）。この SPEC はセッションが解決したら cleanup の削除対象で、リポジトリは解決済みセッションを削除してコミットしている（`932819e chore(session): delete resolved sessions that have a RETRO`）。削除後に `./scripts/verify.sh` は `test-skill-doc: FAIL: missing ...002-SPEC.md` で止まる。007 R-002 の修正案も「SPEC はセッション削除対象なので、恒久的な契約は README か SKILL.md に置くのが望ましい」と警告していた。リポジトリ内で `.pistack/sessions` を読むテストはこれが初めて（他は fixture を `mktemp` に作る）。
- 根拠: 実測。リポジトリの複製（`/tmp/vt`）から SPEC を消して `bash test/ichy-retrospective/test-skill-doc.sh` → `FAIL: missing /tmp/vt/.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`、exit 1。`scripts/verify.sh:180-186` は `test/*/test-*.sh` を全部実行する。現 HEAD では green。
- 修正案: SPEC への grep をやめ、規則は SKILL.md（必要なら README）にだけ固定する。SPEC との一致を見たいなら、規則を恒久ファイル（README か SKILL.md）へ移し、テストはそれだけを読む。セッションを fixture にするなら `mktemp` の下に作る。
- 確認方法: 追加する自動テスト（integration、`test/tooling/test-verify-session-free.sh` か `test-skill-doc.sh` 内）: `.pistack/sessions` を空にした複製で `./scripts/verify.sh` が green になること。自動化できない残余はなし。
- 状態: fixed

### R-004 [medium] テストケース不十分: 同居ケースが実運用の採番（後発ほど NNN が大きい）を検証しておらず、規則の裏づけになっていない
- 観点: tests
- 場所: `test/ichy-retrospective/test-new-retro-file.sh:531-596`
- 問題: 追加された同居テストは (i) A=002@08-01・B=001@09-09（`:561`, `:565`）、(ii) A=002・B=001＋後発日付に 001-SPEC（`:583-584`）の2配置だけで、どちらも「後発セッションの開始 NNN が先発より小さい」という、採番规则（`new-review-file.sh` の max + 1）では起こらない並びになっている。(ii) は後発日付に小さい NNN のファイルを置くことで初めて除外条件（`new-retro-file.sh:158-168`）が働く。実運用の並び（A=001 → B=002/003）では条件が働かず、R-001 の吸収が起きる。テスト名（`:90` の改名）も「開始ファイルを消したあと」に直しただけで、同居の境界は固定できていない。
- 根拠: `new-retro-file.sh:145-171` の条件と、`new-review-file.sh:82-99` の採番（max + 1）。R-001 の再現1・2 は現行テストが green のまま落ちる。
- 修正案:
  - 追加する自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）:
    1. A=001@08-01（`title: "Sess A"`）で RETRO 作成＋`MANUAL-A` → ファイルを消さずに B=002@09-09（`title: "Sess B"`）を追加 → B で実行。期待（決めた規則で）: 別ファイルなら `2025-09-09-two-RETRO.md` が返り、A は不変。1本にまとめる規則なら `2025-08-01-two-RETRO.md` が返り、`session_id` / `title` が A のまま。
    2. 同じ状態で B に `--force`。期待: A の `MANUAL-A` が残る（別ファイル）／A の RETRO が B の材料を含めて再生成される（1本）。
    3. さらに B=003@09-09 を追加した3ファイル構成でも同じ期待（続き番号で吸収されないこと）。
    4. A の RETRO が無く B の RETRO だけがある状態で A を `--force`。期待: B の RETRO が不変（A 用の RETRO が作られるか、`refusing`/`skip (other session)` で止まる）。
    5. 開始ファイルの有無で例外条件（`:148-171`）が切り替わることの1件（`session_id` が一致するケースは既存で可）。
  - 自動化できない残余と理由: RETRO 本文の蒸留品質だけ（主観評価で自動判定できない）。
  - 手動で確認する場合: 不要（上記はすべて自動化できる）。
- 確認方法: 追加テストが現行実装で赤くなることを先に確認してから R-001 を直す。修正後 `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が green。
- 状態: fixed

### R-005 [low] 復旧手順の `session_id` 値が、開始ファイルと残りの日付が違う場合に一致せず、二重 RETRO を作る
- 観点: errors
- 場所: `skills/ichy-retrospective/SKILL.md:79` / `test/ichy-retrospective/test-skill-doc.sh:56`
- 問題: 「足す値は `<slug>/<記録済みのセッション開始日>/<その日付の最小 NNN>`」とあるが、開始ファイルが消えたあと「その日付」に SPEC / REVIEW が残っていないと最小 NNN が定義できない。実際に一致するのはスクリプトが計算する `<slug>/<残っている最小 NNN の日付>/<NNN>`（`new-retro-file.sh:210-215`）。誤った値を足すと、`sources` の交差で1本に寄っていた旧 RETRO が id 判定に切り替わり（`:289-297`）、別パスに2本目ができる。
- 根拠: `/tmp/rt7`。`2025-01-05-l-002-REVIEW.md` と、`session_date: 2025-01-01`・`sources` にその REVIEW を持つ旧 RETRO（`2025-01-01-l-RETRO.md`）で、id を足さなければ 01-01 の RETRO が上書きされる（`MANUAL-L` は消える）。SKILL の指示どおり `session_id: "l/2025-01-01/1"` を足すと `2025-01-05-l-RETRO.md` が新規作成され、01-01 は `MANUAL-L` のまま孤児になる。`/tmp/rt5` の同日内（`l/2025-01-01/2`）では期待どおり動く。
- 修正案: 文言を「残っている SPEC / REVIEW のうち最小 NNN の日付と NNN（スクリプトが計算する `session_id`）を書く。開始ファイルが残っている場合はそのファイルの日付と NNN」に直す。または、`session_id` の無い旧 RETRO は RETRO のファイル名の日付を `session_date` とみなして同一判定し、手で足さなくて済むようにする（`recorded_start_still_present` の代替経路を旧 RETRO にも適用）。
- 確認方法: 文言のみの修正なら `test-skill-doc.sh:56` の語を更新。`/tmp/rt7` の2ケースを integration にするなら、`--force` 後に RETRO が1本であることを assert。自動化できない残余はなし。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`test/ichy-retrospective/*` 3本は OK、`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は `verify: all checks passed`（実測、exit 0）。ただし同居の実運用ケース（R-001 / R-004）と、セッション削除後（R-003）が抜けている。doc テストは SKILL.md の文言を固定するが、SPEC の語をセッションファイル経由で読むため恒久性がない。
- 自動化する範囲（追加）: R-001 の再現2件、R-002 の TARGET 行数、R-003 の「`.pistack/sessions` を空にした複製で verify が green」、R-004 の5ケース、R-005 の2ケース。すべて integration（スクリプトと doc の契約）で足りる。
- 自動化できない残余と理由: RETRO 本文の蒸留品質（何を決定・学びとして拾うか、ASK の未回答を確定として書いていないか）だけ。主観評価で自動判定できない。
- 手動で確認する場合の手順: 蒸留品質のみ。生成された RETRO を読み、(a) セッションに無い理由を足していない、(b) `確度: 暫定` / `未回答` を確定として書いていない、(c) 各 `D-###` が背景・決定・理由・影響で ADR に切り出せる、(d) セッションのファイルパス・ファイル名が書かれていない、を確認する。
- 合格条件: `./scripts/verify.sh` が green で、R-001 の規則（slug 単位 or 開始日単位）が SPEC・SKILL.md・TARGET 列挙・テストで一致し、同居の単調増加ケースとセッション削除後の verify が自動テストで固定されている。

## 良い点

- `title` の解決を `session_id` 基準にした（`new-retro-file.sh:371-434`）のは前進。REVIEW 開始点で同日の SPEC に `title:` があるケースが `2025-01-01-r-RETRO.md` で「Real Title」になることを固定した（`test-new-retro-file.sh:597-608`）。開始点が前に動いても記録済み title を保つ assert（`:483-484`, `:505-506`）も入った。
- 同一セッション判定を `in_target_session` に集約し、旧 RETRO の手動復旧手順を SKILL.md に書いた（文言の誤りは R-005）。「既知の限界」を明示する方針は維持されている。
- 同居時に `--force` で先発 RETRO を守る assert（`MANUAL-A` の存否）をテストに入れた。配置は現実と違うが、検証の型は正しい。
- `in_target_session` の分岐にコメントで規則を書き、usage・README 相当の説明（`:52-66`）と SKILL.md の語を揃えようとしている。`test-skill-doc.sh` が stderr 文言の実在も見るので、SKILL だけが先に変わる drift は検出できる。

## 未確認・前提

- `./scripts/verify.sh`（`env -u ICHY_MODE_SUBAGENT`）は1回だけ `test/ichy-mode/test-dispatch.sh: FAIL: retro cfg role` で止まり、再実行で `verify: all checks passed`。対象外（ichy-mode）で、再現していない。007 の対応ログにも dispatch の timeout watcher の報告がある。対象差分との因果は確認していない。
- bash 3.2 実機（docker）は未実行。新コードの目視と grep（`mapfile` / `readarray` / `${x^^}` なし）のみ。
- 実リポジトリの `.pistack/sessions/` には本レポート以外を追加していない。再現はすべて `mktemp -d` の下。
- 「同 slug・別開始日は別ファイル」を正とする決定（ASK Q-003 / SPEC FR-004 / AC-003）は前提として尊重し、決定の是非は問うていない。問うているのは、その規則が現行の採番・TARGET 列挙・cleanup のセッション定義（slug 単位）と矛盾したまま実装されている点（R-001 / R-002）。
- RETRO 本文の蒸留品質は未評価。`.pistack/retrospecives/` の既存 RETRO 本文は読んでいない。
- 007 の各指摘の `状態` は書き換えていない（R-001 の `fixed` は実装が伴っていないが、履歴として残す）。007 のフロントマター `status` だけを `superseded` にした。
- 005 以前の指摘・ASK の全回答（Q-001〜Q-009）は今回の範囲では再確認していない。

## 次のアクション

1. R-001: セッションの単位を決める（slug 単位＝現行パイプラインに合わせて文書を戻す / 開始日単位＝明示入力と TARGET・cleanup も変える）。決めた規則を `in_target_session`、SPEC（FR-004 / AC-001 / AC-003 / §9）、SKILL.md、usage、`list-retro-targets.sh`、テストに一致させる。
2. R-002: 選んだ規則に合わせて AC-001 と TARGET 列挙を直す（slug 単位なら AC-003 を戻す）。
3. R-003: `test-skill-doc.sh` の SPEC 依存を外し、セッションを消した複製で verify が green になることを固定する。
4. R-004: 同居の単調増加ケース（A=001@08-01 → B=002/003@09-09）と逆順を integration で固定し、現行実装で赤くなることを先に確認する。
5. R-005: 復旧手順の `session_id` の値を直す（現存する最小 NNN を基準にする、または旧 RETRO をファイル名の日付で判定する）。
6. 上記のあと `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` を green にし、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-04 R-001〜R-005（must-fix 4件 + low 1件）

規則: セッションの単位を開始日（対象と同じ日付の SPEC / REVIEW のうち最小 NNN の日付）に固定した。ASK Q-003 / SPEC FR-004 / AC-003 の「セッションごとに1ファイル、同 slug でも開始日が違えば別ファイル」を、実装・TARGET 列挙・usage・SKILL.md・テスト・SPEC で同じ語に揃えた。日付だけからは同一セッションの複数日にまたがる継続と、後発セッションの開始を区別できないため、日付が変われば別の記録として扱う（SKILL / SPEC に明記）。

- R-001 [high] 修正。`new-retro-file.sh` の `in_target_session`（(a)(b) の暗黙ヒューリスティック）を削除し、材料（`sources`）と開始点を「対象と同じ日付のファイル」に限定した。既存 RETRO との同一判定は、`session_id` の完全一致か、「同じ開始日で、より小さい NNN の開始ファイルがまだ残っている」場合だけにした（`session_id_parts` / `start_file_present`）。これで A=001@08-01 / B=002（003）@09-09 の単調増加でも B は `2025-09-09-...-RETRO.md` を作り、`--force` は A の RETRO を書き換えない。逆順（B の RETRO だけがある状態で A を処理）も A が自分の RETRO を作り、B は不変。
  - 実装前の再現: `git show HEAD:.../new-retro-file.sh` を `/tmp` で実行し、A の RETRO に `MANUAL-A` を足したあと B を TARGET にすると `skip (exists)`、`--force` で `MANUAL-A` が消えて RETRO は1本のまま（R-001 の再現1と一致）。
  - 影響: 開始日が前のファイル（例: 開始 09-09 のあとに 08-01 の SPEC）は、以前は1本に寄せていたが、規則どおり別の記録になる。旧テスト `proj-early-spec`（1本を期待）を削除し、`proj-early` を「別の記録になる」期待に書き換えた。同じ日付でより小さい NNN が後から足された場合は従来どおり1本（`proj-lower` / `proj-same-date`）。
  - 触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`、`test/ichy-retrospective/test-skill-doc.sh`、SPEC 002。
- R-002 [medium] 修正。`list-retro-targets.sh` の TARGET を開始日ごとの最小 NNN に変えた（`sort` + `awk '!seen[$1]++'`。bash 3.2 で動く形）。同じ slug で開始日が違えば2行になる。SPEC の FR-002 / AC-001 / 識別子 / §6 / §7 を同じ規則に直した。
  - 確認: `/tmp` の同居ディレクトリ（A=001@08-01 + 002-REVIEW、B=003@09-09 + 004-REVIEW）で TARGET 2行、各行の RETRO 名の日付が一致することを `test-list-retro-targets.sh` に追加して assert。
  - 触ったファイル: `skills/ichy-retrospective/scripts/list-retro-targets.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、`skills/ichy-retrospective/SKILL.md`、SPEC 002。
- R-003 [high] 修正。`test-skill-doc.sh` からセッション配下の SPEC を読む block を削除し、恒久的な契約は SKILL.md（と usage）だけを読むようにした。あわせて `.pistack` を持たない複製で `./scripts/verify.sh` を丸ごと実行する `test/tooling/test-verify-session-free.sh` を追加（再帰は `ICHY_VERIFY_SESSION_FREE=1` で止める。複製は `tar` で `.git` / `.pistack` / `tmp` を除外し、`git init` してから verify）。
  - 確認: `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-verify-session-free.sh` → OK（実測 約59秒、内側の verify は `verify: all checks passed`）。
  - 触ったファイル: `test/ichy-retrospective/test-skill-doc.sh`、`test/tooling/test-verify-session-free.sh`（新規）、SPEC 002 §9。
- R-004 [medium] 修正（テスト追加）。`test-new-retro-file.sh` に、実運用の採番（後発ほど NNN が大きい）のケースを追加した。
  1. A=001@08-01（`Sess A`）+ RETRO + `MANUAL-A` → B=002@09-09（`Sess B`）を追加して B で実行: B の RETRO ができ、A は不変、`skip (` を出さない、2本。
  2. 同じ状態で B に `--force`: A の `MANUAL-A` / `title: "Sess A"` / `session_id: "mono/2025-08-01/1"` が残り、B の title / `session_date` / `session_id` が B のものになる。
  3. A=001@08-01 + B=002@09-09 SPEC + 003-REVIEW の3ファイル構成で 003 を TARGET: B の RETRO は `session_id: "mono3/2025-09-09/2"`、A は不変。
  4. 逆順（A の RETRO なし、B の RETRO + `MANUAL-REV-B`）で A を `--force`: A の RETRO ができ、B は不変。
  5. 開始ファイルの有無で判定が切り替わること: 既存の `proj-start-gone`（開始ファイル削除 → 別セッション）と、追加した `proj-same-date`（同じ日付の小さい NNN → 1本のまま）。
  - 触ったファイル: `test/ichy-retrospective/test-new-retro-file.sh`。
- R-005 [low] 修正。SKILL.md の復旧手順の `session_id` の値を「残っている SPEC / REVIEW のうち最小 NNN の日付と NNN（スクリプトが今回作る値）で、`session_date` も同じ日付に揃える。記録済みの `session_date` の日付にファイルが残っているならその日付と最小 NNN」に直した。`test-skill-doc.sh` で語を固定し、その値で実際に既存 RETRO に一致する（2本目を作らない）ことを `test-new-retro-file.sh`（`proj-recover`）で assert した。
  - 確認（`/tmp`）: 旧文言の値 `l/2025-01-01/1` を足すと `2025-01-05-l-RETRO.md` が新規作成され `MANUAL-L` が 01-01 に孤児として残る。新文言の値 `l/2025-01-05/2` + `session_date: 2025-01-05` なら既存 RETRO に `skip (exists)` で当たり、`--force` 後も1本。
  - 触ったファイル: `skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-skill-doc.sh`、`test/ichy-retrospective/test-new-retro-file.sh`。

検証:

- `bash test/ichy-retrospective/test-new-retro-file.sh` → OK
- `bash test/ichy-retrospective/test-list-retro-targets.sh` → OK
- `bash test/ichy-retrospective/test-skill-doc.sh` → OK
- `env -u ICHY_MODE_SUBAGENT bash test/tooling/test-verify-session-free.sh` → OK（`.pistack` 無しの複製で内側の verify が `verify: all checks passed`）
- `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（実測 1m58s。新規テストを含む）
- bash 3.2 実機（docker）は未実行。追加コードは `mapfile` / `readarray` / `${x^^}` / 連想配列を使っていない（`sort` + `awk` のみ）。

追加発見（次のレビューに回す）:

- 同じ slug のセッションが複数日にまたがると、日付ごとに別の RETRO になる（今回決めた規則の帰結）。1本にまとめたい場合は開始ファイルを明示する引数（例: `--session-start`）か frontmatter の印が要る。今回は追加していない。
- `test/tooling/test-verify-session-free.sh` は verify をもう1回走らせるため、verify の所要時間が約2倍（実測 61s → 118s）になる。CI 時間が問題になったら、複製で走らせる対象を狭めるか、静的な「テストは `$ROOT/.pistack` を読まない」ガードに置き換える。
