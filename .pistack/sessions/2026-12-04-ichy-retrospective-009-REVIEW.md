---
title: "ichy-retrospective"
number: 009
date: 2026-12-04
reviewer: "agent"
target: "2026-12-04-ichy-retrospective-008-REVIEW.md の R-001〜R-005 の解消確認と、その修正差分（skills/ichy-retrospective の SKILL.md と scripts 2本、test/ichy-retrospective 3本、test/tooling/test-verify-session-free.sh、SPEC 002）の回帰"
scope: "008 の R-001〜R-005 の確認、未コミット差分（skills/ichy-retrospective/SKILL.md、scripts/new-retro-file.sh、scripts/list-retro-targets.sh、test/ichy-retrospective/test-new-retro-file.sh・test-list-retro-targets.sh・test-skill-doc.sh、test/tooling/test-verify-session-free.sh、SPEC 002）。周辺の根拠として cleanup-reviews.sh・new-review-file.sh・scripts/verify.sh を読んだ（変更はしていない）"
severity: { critical: 0, high: 2, medium: 2, low: 1, info: 0 }
status: fixed
supersedes: ["2026-12-04-ichy-retrospective-008-REVIEW.md"]
---

# REVIEW: ichy-retrospective

## 対象と範囲

- 対象: 008 の R-001〜R-005 の解消確認と、その修正で新たに入った差分（回帰を含む）。判断の正は ASK 001（Q-003、status: done）と SPEC 002（status: implemented）。「セッションごとに1ファイル、同 slug でも開始日が違えば別ファイル」は前周までに決めた前提として尊重し、決定の是非は問わない。問うているのは、その規則が実装・TARGET 列挙・テストで同じ意味になっているかである。
- 読んだ実体: 未コミット差分のうち対象ファイル（`git diff`）、`skills/ichy-retrospective/SKILL.md`（全 109 行）、`scripts/new-retro-file.sh`（全 451 行）、`scripts/list-retro-targets.sh`（全 96 行）、`test/ichy-retrospective/test-new-retro-file.sh`（全 700 行）、`test-list-retro-targets.sh`（全 221 行）、`test-skill-doc.sh`（全 85 行）、`test/tooling/test-verify-session-free.sh`（全 47 行）、SPEC 002 の全体。
- 再現はすべて `/tmp` の使い捨てディレクトリ（`rv1`〜`rv4`）で行った。実リポジトリの `.pistack/sessions/` に検証用ファイルは作っていない。
- 範囲外: `shared/hosts.md`、`skills/ichy-mode/*`、`skills/ichy-setup/*`、`test/ichy-mode/*`、`test/ichy-setup/*`、`test/tooling/test-hosts-doc.sh`、`.pistack/sessions/2026-12-04-ichy-adr-001-ASK.md` の未コミット変更。これらは本セッションと無関係で、レビュー対象にも変更対象にもしていない。

## 要約

- 008 の R-003（doc テストのセッション依存）と R-004（単調増加の同居）は入った。R-001（同居の吸収）は後発セッションの吸収を止めたが、**同じセッションが複数日にまたがると日付ごとに分割される回帰**を新たに入れた（R-001）。
- その帰結として `list-retro-targets.sh` が SPEC しか無い日付を TARGET に出す（R-002）。旧 RETRO の復旧手順（R-005）も、記録済み日付にファイルが残る場合に実装と食い違う（R-003）。
- 追加テストは「同居する別セッション」に偏り、通常の「SPEC が先の日、REVIEW が後の日」を試していない（R-004）。
- 判定: 要修正（R-001 / R-002。セッションの同一性をどう決めるかの実装判断が要る）。

## 前回指摘（008）の確認

| ID | 前回の指摘 | 確認結果 |
| --- | --- | --- |
| R-001 | 同居する同 slug の後発セッションが実運用の採番で先発に吸収され、`--force` で先発の蒸留が失われる | **一部解消（回帰あり）**。後発の NNN が大きい同居（`proj-mono`、`proj-mono3`）と逆順（`proj-rev`）は別 RETRO になり、`--force` で先発が不変なことをテストで固定した（`test-new-retro-file.sh:604-700`, `:274-300`）。一方、同一セッションが複数日にまたがる通常経路は、対象日を開始日にする変更（`new-retro-file.sh:109`, `:151-159`）で日付ごとに分割され、材料と title を失う（本レポート R-001）。007 までの「slug 全体で1本」から後退した回帰である。 |
| R-002 | TARGET 列挙と SPEC の AC-001 が slug 単位のままで、「同 slug・別開始日は別 RETRO」と矛盾する | **一部解消**。`list-retro-targets.sh:77-88` は開始日ごとに1行を出すようになり、同居ケースのテストも追加された（`test-list-retro-targets.sh:172-190`）。ただし SPEC しか無い日付も TARGET にし、AC-001 の「SPEC のみ…を出さない」と矛盾する（本レポート R-002）。 |
| R-003 | `test-skill-doc.sh` がセッション配下の SPEC を必須にし、cleanup 後に verify が赤になる | **解消**。SPEC 依存の block は削除され、恒久契約は SKILL.md と usage だけを読む。`.pistack` を持たない複製で verify を丸ごと走らせる `test/tooling/test-verify-session-free.sh` が入り、実測で OK（`verify: all checks passed`）。 |
| R-004 | 同居ケースが実運用の採番（後発ほど NNN が大きい）を検証していない | **解消（ただし通常経路のケースが不足）**。A=001@08-01 → B=002/003@09-09 の単調増加、`--force`、逆順、3ファイル構成が追加された（`:604-700`）。ただし SPEC と REVIEW が別日の1セッションは未検証（本レポート R-004）。 |
| R-005 | 復旧手順の `session_id` 値が、開始ファイルと残りの日付が違う場合に一致しない | **一部解消**。SKILL.md:79 の文言と `test-skill-doc.sh` の語、`proj-recover` の一致テストは入った。ただし記録済み `session_date` の日付にファイルが残り、対象が別日付のとき、実装は対象日付へ ID と日付を移す（本レポート R-003）。 |

## 指摘事項

### R-001 [high] 複数日にまたがる同一セッションが日付ごとに分割され、材料と title を失う（007 までの1本に戻らない）
- 観点: correctness
- 場所: `skills/ichy-retrospective/scripts/new-retro-file.sh:109`, `:151-159`, `:196-200`, `:268-278`, `:377-412` / `skills/ichy-retrospective/SKILL.md:57`, `:76` / `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:51`（FR-001）, `:54`（FR-004）
- 問題: `target_date` をそのままセッション開始日 `first_date` にし（`:109`, `:159`）、材料 `sources` を「対象と同じ日付」のファイルだけに限定した（`:151-152`）。既存 RETRO の同一判定も `id_date == first_date` を要求する（`:273`）。そのため、SPEC が 12-03、REVIEW が 12-04 のように普通に日をまたぐ1セッションは、後者の日付を TARGET にすると開始日が 12-04 になり、12-03 の SPEC / REVIEW / ASK を材料から外す。RETRO 名と `session_id` も 12-04 になり、`title` は同日に title が無いため slug に落ちる（`:411-412`）。これは FR-001 の「1セッション1ファイル」と、ASK Q-003 / FR-004 の「同じセッションは1ファイル、開始日が違う別セッションだけ別ファイル」に反する。008 の対応ログも「複数日にまたがると日付ごとに別 RETRO」を追加発見として認めている。
- 根拠: `/tmp/rv4`（`git show HEAD:...new-retro-file.sh` を実行）では 12-03 SPEC + 12-04 REVIEW で `2026-12-03-multi-RETRO.md` 1本、`title: "Multi Day"`、`session_id: multi/2026-12-03/2`。現行 `/tmp/rv1` では TARGET 12-04 で `2026-12-04-multi-RETRO.md`、`title: "multi"`、`session_id: multi/2026-12-04/3` となり、12-03 の SPEC / ASK / REVIEW が材料から落ちる。12-03 も TARGET にすると2本できる（`/tmp/rv1`）。`test-new-retro-file.sh:274-300` は「開始日が前のファイルは別の記録」を期待しており、この分割を固定している。
- 修正案: セッション開始日を「対象ファイルの日付」ではなく、セッションの識別子から独立に決める。
  1. ASK / SPEC / REVIEW の frontmatter にセッション開始日（またはセッション ID）を書き、`new-retro-file.sh` はそれを優先する。
  2. PdM / SKILL から `--session-start <path>`（または `--session-id`）を渡し、TARGET 列挙も開始日単位ではなくセッション単位にする。
  3. 少なくとも、明示指定が無いときは slug の最小日付を開始日として1本に戻し、別セッションを分けたいときだけ明示指定を要求する。
  いずれも `list-retro-targets.sh` と SPEC（FR-001 / FR-002 / AC-001 / 識別子 / §7）とテストを同じ規則に揃える。
- 確認方法: 追加する自動テスト（integration、`test/ichy-retrospective/test-new-retro-file.sh`）: SPEC 12-03（title あり）+ REVIEW 12-04（title なし）で 12-04 を TARGET。期待: RETRO が1本、`session_date: 2026-12-03`、`session_id: .../2026-12-03/...`、`title` が SPEC のもの、開始日が 12-03。`--force` でも1本。`test-list-retro-targets.sh` も同じ fixture で1行。修正後 `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が green。
- 状態: fixed

### R-002 [high] `list-retro-targets.sh` が SPEC しか無い日付を TARGET として出す（AC-001 違反、部分的な RETRO を作る）
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:77-88` / `.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md:71`（AC-001）, `:101`（テスト計画）
- 問題: 新実装は cleanup の DELETE になった slug について、その slug の全 SPEC / REVIEW を日付ごとに1行にする（`:77-88`）。日付単位の「未解決 / SPEC のみ / 未レビュー SPEC」の判定をしないため、SPEC が 12-03、REVIEW が 12-04 だけの普通のセッションでは、12-03（SPEC のみ）と 12-04 の2行を出す。AC-001 は「未解決・SPEC のみ・未レビュー SPEC のあるセッションを出さない」と明記しており、矛盾する。TARGET 行はそのまま RETRO 生成に使われるので、REVIEW を材料にしない SPEC だけの RETRO が増える。
- 根拠: `/tmp/rv2`（SPEC 12-03 implemented + ASK + REVIEW 12-04 fixed）で cleanup は3ファイル DELETE、`list-retro-targets.sh` の出力は `TARGET multi 2026-12-03-multi-002-SPEC.md` と `TARGET multi 2026-12-04-multi-003-REVIEW.md` の2行。前者の日付には REVIEW が無い。`test-list-retro-targets.sh:172-190` の同居ケースは両日付に REVIEW を置くため、この配置を検出しない。
- 修正案: セッション単位（R-001 の修正方針）に戻すのが本筋。日付単位を残すなら、各日付について「その日付だけを見て未解決 / SPEC のみ / 未レビュー SPEC」を判定し、SPEC のみの日付は TARGET にしない。少なくとも AC-001 の「SPEC のみを出さない」を維持し、複数日付のセッションでどの日付を TARGET にするかを SPEC / SKILL に明記する。
- 確認方法: 追加する自動テスト（integration、`test-list-retro-targets.sh`）: SPEC 12-03 + REVIEW 12-04 の fixture で TARGET 行が1行（開始日 12-03）であること。日付単位を採るなら SPEC のみの日付が出ないこと。`new-retro-file.sh` と併せて RETRO が1本であること。`./scripts/verify.sh` green。
- 状態: fixed

### R-003 [medium] 旧 RETRO の復旧手順（008 R-005）が、記録済み `session_date` にファイルが残る場合に実装と一致しない
- 観点: consistency
- 場所: `skills/ichy-retrospective/SKILL.md:79` / `skills/ichy-retrospective/scripts/new-retro-file.sh:148-152`, `:293-313` / `test/ichy-retrospective/test-new-retro-file.sh:407-433`
- 問題: SKILL は「記録済みの `session_date` の日付に SPEC / REVIEW が残っているなら、その日付とその日付の最小 NNN を使う」と書くが、実装の旧 RETRO 経路は `$sources`（対象と同じ日付だけ）から `recorded_date` のファイルを探す（`:297-305`）。対象が別の日付だと `recorded_date` のファイルを見つけられず、`session_id` / `session_date` を対象日付へ移す（`:309-313`）。既存 RETRO のパスは残るため、ファイル名の日付（旧）と `session_id` の日付（新）が食い違い、SPEC §7 の「TARGET の日付と RETRO 名の日付は一致する」も崩れる。`title` も同日に title が無いため slug に落ちる。008 の R-005 は文言とテストを足したが、この経路は未解消。
- 根拠: `/tmp/rv3`。旧 RETRO `2025-01-01-leg-RETRO.md`（`session_date: 2025-01-01`、`sources` に 01-01 SPEC と 01-05 REVIEW）、01-01 SPEC と 01-05 REVIEW が残る状態で 01-05 を `--force` → 出力は `2025-01-01-leg-RETRO.md` のまま、中身は `session_date: 2025-01-05` / `session_id: leg/2025-01-05/2` / `title: "leg"`。SKILL の値なら `leg/2025-01-01/1` / `session_date: 2025-01-01`。既存テスト `proj-recover` は RETRO 名の日付と `session_date` が最初から食い違う fixture で、この経路を通らない。
- 修正案: 旧 RETRO の `recorded_date` のファイルを探すときは、対象日付に限定せず slug 全体の `catalog`（`start_file_present` と同じ材料）を使う。`sources` 交差の判定は対象日付で行ってよいが、`dated_seq` の計算と `title` の解決は `catalog` 全体に広げる。または SKILL の文言を実装に合わせて「対象と同じ日付に残っているファイルの最小 NNN」に直し、ファイル名と `session_id` の不一致を許容する理由を書く。
- 確認方法: 追加する自動テスト（integration、`test-new-retro-file.sh`）: 旧 RETRO（`session_id` なし）の `session_date` の日付に SPEC が残り、対象が別日付の REVIEW である fixture で `--force`。期待: `session_id` が記録済み日付とその日の最小 NNN、`session_date` が記録済み日付、RETRO は1本、`title` が記録済み日付の SPEC のもの。`test-skill-doc.sh` の文言も同じ規則に揃える。
- 状態: fixed

### R-004 [medium] テストケース不十分: 複数日にまたがる1セッション（SPEC と REVIEW が別日）と SPEC のみの日付が未検証
- 観点: tests
- 場所: `test/ichy-retrospective/test-new-retro-file.sh:274-300`, `:538-633` / `test/ichy-retrospective/test-list-retro-targets.sh:172-190`
- 問題: 追加された同居テストは (i) 両日付に REVIEW がある同居、(ii) 後発の NNN が大きい同居、(iii) 開始日が前のファイルを足す `proj-early`（2本を期待）だけで、SPEC が先の日、REVIEW が後の日という通常の1セッションを試していない。`proj-early` は旧挙動（1本）を「別の記録」に反転させたもので、今回の回帰（R-001）を固定してしまっている。`test-list-retro-targets.sh` も両日付に REVIEW を置くため、SPEC のみの日付が TARGET になる R-002 を検出しない。変更された振る舞い（日付ごとの分割、TARGET の複数行化）に対して、境界と通常経路のテストが足りない。
- 根拠: R-001 の `/tmp/rv1` と R-002 の `/tmp/rv2` は現行テストが green のまま落ちる。`test-new-retro-file.sh:274-300` は「開始日が前のファイルは別の記録」を期待し、`test-list-retro-targets.sh:172-190` は両日付に REVIEW を置いている。
- 修正案:
  - 追加する自動テスト（integration、`test-new-retro-file.sh`）: SPEC 12-03（title あり）+ REVIEW 12-04（title なし）で、12-04 を TARGET。期待（R-001 の修正後）: RETRO 1本、開始日 12-03、`title` は SPEC、`--force` でも1本。
  - 追加する自動テスト（integration、`test-list-retro-targets.sh`）: 同 fixture で TARGET 行が1行（または SPEC のみの日付を出さない）。
  - 既存の `proj-early` は、期待を「別の記録」にするなら、それが「別セッション」であることを示す材料（同じ slug の別セッションである根拠）を fixture に持たせる。単なる日付違いの継続と区別できないなら、1本を期待する側に戻す。
  - 自動化できない残余と理由: RETRO 本文の蒸留品質だけ（主観評価）。日付と材料の選択は自動化できる。
  - 手動で確認する場合: 不要。
- 確認方法: 追加テストが現行実装で赤くなることを先に確認し、R-001 / R-002 の修正後に `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` が green。
- 状態: fixed

### R-005 [low] 複数 TARGET のとき ASK 行が1行しか出ず、各 RETRO が同じ ASK を材料にしうる
- 観点: consistency
- 場所: `skills/ichy-retrospective/scripts/list-retro-targets.sh:89-95` / `skills/ichy-retrospective/SKILL.md:42`
- 問題: TARGET が日付ごとに複数出る一方、ASK は slug ごとに1回だけ出力する（`:89-95`）。SKILL は各 TARGET について「同じ slug の ASK を読む」と指示するため、同じ ASK が複数の RETRO に重複して蒸留される。ASK がどの日付の記録に属するかも決まっていない。
- 根拠: `/tmp/rv2` で TARGET 2行に対し ASK 1行。`SKILL.md:42` は日付を限定せず同じ slug の ASK を読むと書く。
- 修正案: セッション単位に戻す（R-001）なら解消。日付単位を残すなら、ASK 行に日付を出して TARGET と同じ日付の記録だけに結びつける、または ASK は最も早い開始日の記録にだけ含めると SKILL に明記する。
- 確認方法: `test-list-retro-targets.sh` で TARGET 2行と ASK の対応を assert。`test-skill-doc.sh` の文言も更新。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`test/ichy-retrospective/*` の3本と `test/tooling/test-verify-session-free.sh` は OK。`env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` は実測で `verify: all checks passed`（exit 0）。ただし通常の複数日セッション（R-001 / R-002 / R-004）と旧 RETRO の復旧（R-003）が抜けている。
- 追加すべき自動テスト: R-001 / R-002 の fixture（SPEC 12-03 + REVIEW 12-04）を `test-new-retro-file.sh` と `test-list-retro-targets.sh` に integration で追加。R-003 の旧 RETRO 復旧を `test-new-retro-file.sh` に追加。すべてスクリプトの入出力で判定できる。
- 自動化できない残余と理由: RETRO 本文の蒸留品質（何を決定・学びとして拾うか、ASK の未回答を確定として書いていないか）だけ。主観評価で自動判定できない。
- 手動で確認する場合の手順: 蒸留品質のみ。生成された RETRO を読み、(a) セッションに無い理由を足していない、(b) `確度: 暫定` / `未回答` を確定として書いていない、(c) 各 `D-###` が背景・決定・理由・影響で ADR に切り出せる、(d) セッションのファイルパス・ファイル名が書かれていない、を確認する。
- 合格条件: `./scripts/verify.sh` が green で、1セッション（同じ開始日）が1 RETRO にまとまり、同 slug の別開始日だけが別 RETRO になり、TARGET 列挙と SKILL / SPEC / テストが同じ規則で一致していること。

## 良い点

- 後発セッションの吸収を止める方向は正しく、実運用の採番（A=001 → B=002/003）と逆順を integration で固定した（`test-new-retro-file.sh:604-700`）。`--force` で先発の `MANUAL` が残る assert も入った。
- `test/tooling/test-verify-session-free.sh` は、`.pistack` を持たない複製で verify を丸ごと走らせる形で、R-003 の再発を機械的に止めている。実測でも green。
- `title` の解決を `session_id` の開始ファイル優先にしたこと（`new-retro-file.sh:351-414`）と、同日の titled SPEC で title を補うテスト（`:690-700`）は前進。
- 旧 RETRO の復旧値を「スクリプトが今回作る値」に揃えたことで、`proj-recover` の一致テストが入った（`:407-433`）。文言をテストで固定する方針は維持されている。

## 未確認・前提

- bash 3.2 実機（docker / macOS）は未実行。追加コードは `mapfile` / `readarray` / `${x^^}` / 連想配列を使っていないことを grep で確認しただけ。
- `./scripts/verify.sh` は1回だけ実行し、green（`verify: all checks passed`）。実行時間は測っていない。`test-verify-session-free.sh` が内側で verify をもう1回走らせるため、verify の所要時間は増えている。
- 実リポジトリの `.pistack/sessions/` には本レポート以外を追加していない。再現はすべて `mktemp -d` の下（`/tmp/rv1`〜`/tmp/rv4`）。
- 「セッションごとに1ファイル、同 slug でも開始日が違えば別ファイル」という決定（ASK Q-003 / SPEC FR-004 / AC-003）は前提として尊重し、決定の是非は問うていない。問うているのは、開始日を対象ファイルの日付から導く実装が「1セッション1ファイル」を満たすかである。
- 008 の各指摘の `状態` は書き換えていない（008 のフロントマター `status` だけを `superseded` にした）。
- 007 以前の low / info と、ASK の全回答は再確認していない。
- RETRO 本文の蒸留品質と `.pistack/retrospecives/` の既存本文は評価していない。

## 次のアクション

1. R-001 の修正方針を決める。セッション開始日を対象日付から導くのをやめ、frontmatter の印か `--session-start` / `--session-id` で明示する。明示が無いときの既定（slug の最小日付で1本）も決める。
2. R-002 を R-001 と同じ規則に揃える。`list-retro-targets.sh` はセッション単位に戻すか、日付単位なら SPEC のみの日付を除外する。
3. R-003 の旧 RETRO 経路を `catalog` 全体で判定するか、SKILL の文言を実装に合わせる。
4. R-004 の integration（SPEC 12-03 + REVIEW 12-04、SPEC のみの日付、旧 RETRO 復旧）を追加し、現行実装で赤くなることを先に確認する。
5. 上記のあと `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` を green にし、同タイトルで再レビューする。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-04 R-001 fixed: セッション開始日を対象ファイルの日付ではなく、SPEC がある日付にした。その日付に SPEC が無いより後の REVIEW は直前のセッションの続き（1本、`session_date` と `title` は SPEC 側）。別の日付の SPEC は別セッションのまま。判断は ASK 001 Q-003（セッションごとに1ファイル）と現状維持（別開始日は別ファイル）。修正前の追加テストは赤（RETRO が `2026-12-04-span-RETRO.md` になった）。修正後 `bash test/ichy-retrospective/test-new-retro-file.sh` OK。触ったファイル: `skills/ichy-retrospective/scripts/new-retro-file.sh`、`skills/ichy-retrospective/SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`、`.pistack/sessions/2026-12-03-ichy-retrospective-002-SPEC.md`
- 2026-12-04 R-002 fixed: `list-retro-targets.sh` を1セッション1行にし、SPEC だけの日付を続きの REVIEW から切り離して TARGET にしない。修正前の追加テストは赤（12-03 と 12-04 の2行）。修正後 `bash test/ichy-retrospective/test-list-retro-targets.sh` OK。触ったファイル: `skills/ichy-retrospective/scripts/list-retro-targets.sh`、`test/ichy-retrospective/test-list-retro-targets.sh`、SPEC 002
- 2026-12-04 R-003 fixed: 旧 RETRO の記録済み `session_date` の最小 NNN と title を、対象日付ではなく同じ slug の catalog 全体から決める。記録済み日付にファイルが残るときは ID と日付を移さない。`bash test/ichy-retrospective/test-new-retro-file.sh` と `test-skill-doc.sh` OK。触ったファイル: `new-retro-file.sh`、`SKILL.md`、`test/ichy-retrospective/test-new-retro-file.sh`、`test/ichy-retrospective/test-skill-doc.sh`
- 2026-12-04 R-004 fixed: SPEC 12-03 + REVIEW 12-04 の integration を `test-new-retro-file.sh` と `test-list-retro-targets.sh` に追加。`proj-early` は2本のまま。根拠は日付差ではなく、後から足したファイル自身が別の SPEC（別セッションの開始）であること。現状維持。追加テストは修正前に赤、修正後に緑。
- 2026-12-04 R-005 fixed: ASK は slug 全体ではなく、属する TARGET の直後にだけ出す。同居2セッションの並びを `test-list-retro-targets.sh` で固定し、SKILL もその読み方に合わせた。`test-list-retro-targets.sh` と `test-skill-doc.sh` OK。
- 2026-12-04 検証: `env -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` → `verify: all checks passed`（exit 0）。bash 3.2 実機は未確認。
