---
title: "RETRO の開始日と cleanup の照合"
number: 003
date: 2026-12-13
reviewer: "agent"
target: ".pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md（仕様のみ）"
scope: "SPEC 002 と、その前提の ASK 001・引用先（new-retro-file.sh / list-retro-targets.sh / cleanup-reviews.sh / ichy-retrospective・ichy-cleanup の SKILL.md / docs/adr の cleanup・retrospective・ichy-mode / 既存テスト）"
severity: { critical: 0, high: 2, medium: 3 }
status: fixed
supersedes: []
---

# REVIEW: RETRO の開始日と cleanup の照合

## 対象と範囲

- 対象: `.pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md`（status: ready、仕様のみ）。前提の ASK `...-001-ASK.md`（Q-001〜Q-003、status: done）。
- 範囲外: 作業ツリーにある別セッション `adrの局所候補38件の遡及削除` の SPEC / REVIEW 4件（`session-scope.sh` で `out`）。別の未完了セッション `adrの累積を抑える書く基準とsuperseded既定`（spec-pending）。どちらもレビューしていない。
- 参照した根拠: `skills/ichy-retrospective/scripts/new-retro-file.sh`（全体）、`skills/ichy-retrospective/scripts/list-retro-targets.sh`（全体）、`skills/ichy-cleanup/scripts/cleanup-reviews.sh`（全体）、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-cleanup/SKILL.md`（RETRO ゲートの記述）、`docs/adr/cleanup.md`、`docs/adr/retrospective.md`、`docs/adr/ichy-mode.md` ADR-003、`test/ichy-retrospective/test-new-retro-file.sh`・`test-list-retro-targets.sh`・`test-skill-doc.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、`scripts/verify.sh`。

## 要約

SPEC の引用（行番号・ADR・既存テスト節）は実在し、範囲も「仕様のみ」を守っている。ただし、遡及修正が旧版で材料外だった日付のファイルを蒸留済み扱いにして cleanup に消させる道と、RETRO 作成後に足した後日の SPEC が skip されて未蒸留のまま消える道が残る（high 2件）。
判定: 要修正（high 2 / medium 3）

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium の3段だけ（low / info は書かない）。
指摘にするのは、入力や状態 → 誤った結果・クラッシュ・規約違反の具体的な失敗シナリオを示せるものだけ。
「こうした方が良い」だけのものは書かない。失敗シナリオは必須で、空にしない。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
再レビューの指摘は分類（回帰（fix 由来） / 新規（fix と無関係））を書き、回帰は状態 regression にする。初回は分類を書かない。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 分類: （再レビューのみ: 回帰（fix 由来） / 新規（fix と無関係））
- 前回: （再レビューのみ: 前回レポートで同じ欠陥の R-###。別の欠陥には書かない）
- 場所: path/to/file:123
- 問題:
- 失敗シナリオ: （入力や状態 → 誤った結果 / クラッシュ / 規約違反）
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

### R-001 [high] 遡及修正が、旧版では材料外だった開始日 S〜d 前日のファイルを「振り返り済み」にし、cleanup が未蒸留のまま消す
- 観点: correctness
- 場所: .pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md:72（FR-005）, :78（FR-006）, :126（AC-005）, :131（AC-010）
- 問題: `fix-retro-start-date.sh` は RETRO の日付（`sessions` / `session_id` / `session_date` / 本文の開始日）だけを d から S に書き換える。しかし旧版の RETRO は、開始日 d のセッションの材料しか蒸留していない。旧版では「別の日付の SPEC は別セッション」なので、S 以上 d 未満の日付の SPEC / REVIEW / ASK は材料に入っていない。書き換え後は cleanup が S の一致で slug 全体を消すので、その範囲の決定（とくに ASK の回答）は RETRO にも ADR にも残らない。SPEC はこの範囲を扱っていない。
- 失敗シナリオ: SPEC の実例と同じ形を考える。12-12 に ASK 001・SPEC 002・SPEC 003、12-13 に REVIEW 004・SPEC 005・REVIEW 006・REVIEW 007 がある。旧版の `new-retro-file.sh` に REVIEW 007 を渡すと開始日は 12-13 で、材料は 12-13 の4件だけになる。ASK 001 は日付が開始日より前で、開始日が最初の開始日でもないため材料から外れる。ichy-retrospective の手順でも「別の日付の SPEC は別セッションの開始であり、その材料も ASK も読まない」ので、蒸留はその4件だけから書かれる。ここで AC-005 のとおり `fix-retro-start-date.sh` を実行し、AC-010 のとおり `fix:` 行のあとに `cleanup-reviews.sh --apply` を実行する。すると ASK 001・SPEC 002・SPEC 003 は一度も蒸留されないまま削除され、ASK の Q-### の決定と理由が失われる。cleanup ADR-003 が「後続セッションを蒸留前に消す」として却下した結果が、遡及修正の経路で起きる。
- 根拠: skills/ichy-retrospective/scripts/new-retro-file.sh:258-264（渡された日付以下で最新の開始日）, :280-302（材料は session_start〜next_start の範囲だけ。開始日より前の ASK は session_start == first_start のときだけ入る）; skills/ichy-retrospective/SKILL.md:43（別の日付の SPEC の材料も ASK も読まない）; skills/ichy-cleanup/scripts/cleanup-reviews.sh:452-463（S が記録されていれば slug 全体を削除する）; docs/adr/cleanup.md:35（代替案の却下理由）
- 修正案: FR-006 と FR-010 に、材料外だった範囲の扱いを足す。たとえば次の形にする。`fix-retro-start-date.sh` は書き換えたとき、S 以上 d 未満の日付の SPEC / REVIEW / ASK の件数を stderr に1行で出す（例: `unreviewed: <slug>: <n> file(s) dated <S>..<d の前日> were outside the old distillation`。パスもファイル名も RETRO には書かない）。ichy-retrospective の SKILL.md には「その行が出たら、cleanup の前にその範囲のファイルを読み、既存 RETRO の各節の末尾に蒸留を足す。`new-retro-file.sh` は叩かない」と書く。cleanup の `fix:` 行とその案内文も、修正のあとにこの確認が要ることを示す。ASK の回答（Q-002）は「書き換える」ことだけを決めており、材料の範囲には答えていない。そのため、日付の書き換えだけで済ませる変更にはしない。
- 確認方法: `test-fix-retro-start-date.sh` に統合テストを足す。AC-005 の構成では、stderr に件数3（ASK 001・SPEC 002・SPEC 003）の行が出る。d の前日以前にファイルが無い構成では、その行は出ない。test-skill-doc.sh で SKILL.md の手順の文言を固定する。
- 状態: fixed

### R-002 [high] RETRO 作成後に足した後日の SPEC が `skip (exists)` になり、未蒸留のまま cleanup に消される（AC-003(d)）
- 観点: correctness
- 場所: .pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md:66-70（FR-003）, :124（AC-003(d)）
- 問題: 新しい規則では、slug に残るファイルをすべて1セッションとして扱う。そのため、RETRO を作ったあとに後日の SPEC / REVIEW が足されても、記録済みの S と一致して `skip (exists)` になる。ichy-retrospective は skip のセッションを飛ばすので、後から足した仕事は蒸留されない。一方で cleanup は S が一致するので slug 全体を消す。旧規則では後日の SPEC は別セッションとして追記され、蒸留された。SPEC はこれを「意図した変更」としているが、蒸留が失われることには触れていない。ASK もこの変更を決めていない。
- 失敗シナリオ: 1日目に SPEC 001 と REVIEW 002 が解決し、ループ出口の retro が RETRO（`x/D1/1`）を作る。同じ slug の ASK が in-progress なので、cleanup は `ASK not done` で全件を残す（cleanup ADR-015 の想定どおり）。3日目に同じタイトルで作業を再開し、ASK を done にして、SPEC 004 を改訂し、REVIEW 005 を解決する。ループ出口の retro に REVIEW 005 を渡すと、S は D1 で記録済みなので `skip (exists)` になり、蒸留されない。続く `cleanup --apply` は S=D1 が一致するので SPEC 004 と REVIEW 005 も削除し、3日目の決定は残らない。同じ形は、SKILL.md の「セッションを残したまま RETRO だけ先に作りたいとき」の経路でも起きる。
- 根拠: skills/ichy-retrospective/scripts/new-retro-file.sh:788-826（旧規則では未記録の後続セッションを追記する）; skills/ichy-retrospective/SKILL.md:57（skip ならそのセッションを飛ばす）, :133（先に RETRO だけ作る経路）; skills/ichy-cleanup/scripts/cleanup-reviews.sh:567-569（ASK not done で残る）, :452-463; docs/adr/cleanup.md:35; test/ichy-retrospective/test-new-retro-file.sh:579-603（旧規則で追記を固定している節）
- 修正案: FR-003 に、RETRO 作成後に足された仕事を後続セッションとして追記する規則を足す。例: 開始日 S を記録した RETRO があり、その RETRO の `date`（作成日）より後の日付の SPEC が slug にあるとき、その SPEC の最古の日付とその日の最小 NNN を後続セッションとして追記する。cleanup は S の一致で判定するので、この追記で mismatch は生まれない。AC-003(d) はこの形に書き換え、作成日と同じ日の再実行は従来どおり skip（AC-002）であることも固定する。同じ日の続きは、cleanup ADR-005 の既知の限界として残す。
- 確認方法: `test-new-retro-file.sh` に統合テストを足す。RETRO の `date:` を過去日に手で書き換え、その日より後の日付の SPEC を足して実行すると `append:` になり、`sessions` にその日付が足される。`date:` が当日のままなら `skip (exists)` になる。
- 状態: fixed

### R-003 [medium] RETRO が2本以上あるときの拒否文言が、SPEC 自身が「残るリスク」とした `new-retro-file.sh` の直接実行へ誘導する
- 観点: consistency
- 場所: .pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md:90（FR-007）, :96（FR-008）, :168（残るリスク）, :129（AC-008(b)）
- 問題: cleanup（FR-008）は、slug が一致する RETRO が何本あっても mismatch を判定し、`fix:` 行を出す。一方で `fix-retro-start-date.sh` は、RETRO が2本以上なら `run new-retro-file.sh to merge them first` で拒否する。`new-retro-file.sh` は、統合したあと続けて記録済みかを判定する。統合後の RETRO には S が無いので、そのまま追記と改名まで進む。これは 6 節が「同じセッションの蒸留が二重になりうる」とした操作そのものである。
- 失敗シナリオ: 旧版が日付ごとに分けた同じ slug の RETRO が2本あり、片方が `x/2026-12-13/4` を記録している（S=12-12、E=12-13）。cleanup は `RETRO date mismatch` と `fix:` 行を出す。`fix:` 行のとおり実行すると exit 1 で `run new-retro-file.sh to merge them first` が出る。案内どおり `new-retro-file.sh <開始ファイル>` を叩くと、`merge:` のあとに `append:` と `next-decision:` が出る。RETRO は 12-12 に改名され、`sessions` には `x/2026-12-13/4` と `x/2026-12-12/2` が並ぶ。ichy-retrospective がこれを実行すると、手順どおり同じセッションをもう一度蒸留して追記する。AC-008(b) は exit 1 を見るだけなので、この経路はテストに出ない。
- 根拠: skills/ichy-retrospective/scripts/new-retro-file.sh:739-786（統合）, :788-826（統合後の追記と改名）, :438-466（記録済みの判定。S の id は無い）; skills/ichy-retrospective/SKILL.md:58（append では今回のセッションを追記する）
- 修正案: FR-007 の2本以上の扱いを決め直す。例: S < d ≤ E の d を記録する RETRO が1本だけなら、その1本だけを直してほかの RETRO は変えない（改名先の衝突は従来どおり拒否する）。2本以上がずれているときだけ拒否し、文言では `new-retro-file.sh` を案内しない。そのときの手順は SKILL.md に書く（`new-retro-file.sh` は統合と同時に追記まで進むこと、統合後に `fix-retro-start-date.sh` を叩き直すこと）。AC-008(b) は2つに分ける。
- 確認方法: `test-fix-retro-start-date.sh` に統合テストを足す。ずれた RETRO 1本と、ずれていない RETRO 1本では、ずれた方だけが直り、もう1本はバイト単位で変わらない。2本ともずれているときは exit 1 で、stderr に `new-retro-file.sh` を含まない。
- 状態: fixed

### R-004 [medium] テストケース不十分: 修正スクリプトの上限 E（E より後の d を動かさない）、S < d < E、混在の `sessions` が受け入れ基準に無い
- 観点: tests
- 場所: .pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md:77（FR-005 のずれの定義）, :79（FR-006 の残す値）, :126-129（AC-005〜AC-008）, :133（AC-012(d)）
- 問題: 修正スクリプトの AC は、どれも d=E（2026-12-13）か d<S（AC-008(c)）だけである。d > E の拒否、E より前の中間日 d の書き換え、S より前・ずれ・E より後が混ざった `sessions` の保存は、どれも固定されていない。E より後を残すことは cleanup 側の AC-012(d) だけが見ている。
- 失敗シナリオ: 実装が上限を落とし、「S < d」だけで判定したとする。それでも AC-005〜AC-008 はすべて通る。その実装に、ファイルが 2025-01-01 だけの slug と、`session_date: 2025-02-02` の RETRO（既存テストの retro-other-date の形。このセッションの記録ではない）を与えると、`fix-retro-start-date.sh` は 2025-02-02 を 2025-01-01 に書き換える。次の cleanup は S が一致するので、蒸留されていない 2025-01-01 のセッションを削除する。混在の `sessions` で E より後の値を落とす実装も、AC-007 は通してしまう。
- 根拠: test/ichy-cleanup/test-cleanup-reviews.sh:1380-1388（E より後の RETRO の既存の形）; skills/ichy-cleanup/scripts/cleanup-reviews.sh:452-463
- 修正案: 受け入れ基準と `test-fix-retro-start-date.sh` に次を足す。(1) 記録が E より後だけ → exit 1 `no recorded start date to move (session=<S>)`、`retrospecives/` は不変。(2) S < d < E（d が中間の日付）→ 書き換える。(3) `sessions` に S より前・(S, E]・E より後が混ざる → (S, E] の値だけが S の1件にまとまり、ほかの値は順序ごと残る。(4) cleanup 側にも (2) と (3) で `RETRO date mismatch` になり、`retro=` が (S, E] の最小になることを足す。
- 確認方法: 上の4ケースを integration で実行し、終了コード・stderr の文言・`cmp`（不変のケース）・`sessions` の並びを判定する。
- 状態: fixed

### R-005 [medium] FR-006 の「ほかの行は1バイトも変えない」と、設計の `rewrite_frontmatter` 相当の流用が両立しない（行の並べ替えと CR の除去）
- 観点: consistency
- 場所: .pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-002-SPEC.md:84（FR-006）, :144（6 節の fix-retro-start-date.sh）, :126（AC-005）
- 問題: 設計は「フロントマターの書き換えは `rewrite_frontmatter` 相当」とする。しかし `rewrite_frontmatter` は `slug` / `session_date` / `session_id` / `sessions` をいったん消し、`title:` の直後にまとめて出し直す。行末の CR も落とす。`retro_body` も CR を落とす。FR-006 は、3項目以外の frontmatter と本文を1バイトも変えないと求めている。AC-005 は値だけを見るので、どちらで実装しても通る。
- 失敗シナリオ: `new-retro-file.sh` が作る並び（title / slug / session_date / date / session_id / sessions / status）の RETRO を、設計どおり `rewrite_frontmatter` 相当で直すとする。すると `session_id` と `sessions` が `date` の前へ移る。cleanup が読める CRLF の RETRO は、全行が LF になる。どちらも FR-006 に反するが、受け入れ基準は通る。逆に FR-006 を守って行単位の置換で実装すると、設計と食い違う。実装レビューでどちらが正かが割れ、再レビューの周を空費する。
- 根拠: skills/ichy-retrospective/scripts/new-retro-file.sh:471-508（項目を消して title の後に出し直す。`sub(/\r$/, "", line)`）, :511-518（本文の CR 除去）; test/ichy-cleanup/test-cleanup-reviews.sh:1494-1504（CRLF の RETRO を cleanup が受け付ける）
- 修正案: どちらか一方に決める。(a) FR-006 を「3項目の値だけを変え、行の位置・ほかの行・改行コードは変えない」とし、設計から `rewrite_frontmatter` 相当を外して行単位の置換にする。AC-005 には、3項目の行と本文の開始日の行を除いた全行が実行前と同じであること（diff で判定）と、CRLF のフィクスチャを足す。(b) 並べ替えと LF 化を許すなら、FR-006 の文言をそれに合わせ、並びを AC で固定する。
- 確認方法: `test-fix-retro-start-date.sh` で、書き換える行を除いた diff が空であることと、CRLF の RETRO の CR が残る（または LF に揃う）ことを、決めた側で判定する。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。7 節の計画は既存の流儀（`mktemp -d` の中の `.pistack/sessions`、`fail` / `assert_contains`）に沿っている。新しいテストファイルは1本で、`scripts/verify.sh:199` が `test/<name>/test-*.sh` を自動で拾う。書き換え対象として挙げた既存テストの節は、すべて実在する（`test-new-retro-file.sh:579/612/630/645/665/680`、`test-list-retro-targets.sh:196/248`、`test-skill-doc.sh:43/70`、`test-cleanup-reviews.sh:1424`）。`test-new-retro-file.sh:304` の節は一覧に無いが、新しい規則でも AC-003(b) と同じ結果になるので通る見込みである。cleanup テストの RETRO の自動生成（`seed_slug_retro`）は最古日付で作るので、FR-008 で既存の期待は変わらない。
- 追加すべき自動テスト: R-001（材料外の範囲の stderr 行）、R-002（RETRO 作成後の後日 SPEC の追記と、作成日当日の再実行の skip）、R-003（ずれた RETRO が1本だけのときと、2本ともずれているときの文言）、R-004（E より後の d・中間の d・混在の `sessions`）、R-005（書き換えない行の diff と CRLF）。どれも integration（bash の一時ディレクトリ）で自動化できる。
- 自動化できない残余と理由: なし。対象はすべてファイルの入出力と終了コードで判定できる。
- 手動で確認する場合の手順: なし。
- 合格条件: SPEC の AC-001〜AC-016 に、上の追加を AC として足し、`scripts/verify.sh` が通ること。

## 良い点

- 開始日の定義を cleanup の `session_start_date` に揃える方針と、cleanup は RETRO を書き換えずコマンドを示すだけにする分担が、ASK Q-001 / Q-003 と cleanup ADR-001 / ADR-003 / ADR-004 / ADR-007 に沿っている。新しい理由を既存の RETRO ゲートの `elif` で分けるだけなので、既存の KEEP 理由の優先順位は変わらない（cleanup-reviews.sh:547-576, :610-620, :650-652）。
- `fix:` 行を porcelain では `exec 3>&1 1>&2` の後に出す設計は、stdout の列の形を変えない（cleanup-reviews.sh:679-682）。`list-retro-targets.sh` の `case` は `fix:` 行にも新しい理由にも一致しないので、読み取り側を変えずに対象外にできる（list-retro-targets.sh:52-77）。
- mismatch を S < d ≤ E に限り、d < S（`--keep-latest` の残り・後続セッション）を従来の `no RETRO` に残しているので、cleanup ADR-006 の影響に書かれた既存の流れを壊さない。
- 範囲: 作業ツリーにあるこのセッションの差分は ASK 001 と SPEC 002 だけで（`session-scope.sh` の `in`）、コード・テスト・`docs/adr` に変更は無い。ASK は `status: done`、SPEC は `status: ready` である。

## 未確認・前提

- 実例の `セッション完了時のコミット` の RETRO 本文は、すでに `.pistack/retrospecives/` にも git の履歴にも無い。そのため R-001 の「材料外の ASK の決定が RETRO に無い」が実例で起きたかは確認していない。R-001 は、スクリプトと SKILL.md の規則から導いた経路である。
- `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_PROVIDER -u ICHY_MODE_MODEL -u ICHY_MODE_THINKING bash scripts/verify.sh` は exit 0（`verify: all checks passed`、FAIL 0件）。そのほかのテストは、仕様のみのため個別に実行していない。
- ichy-mode 側の報告（line 262 の残タスクの拾い方）が `RETRO date mismatch` のタイトルを残に出すかは、SPEC の範囲外（ichy-mode は変えない）なので見ていない。

## 次のアクション

- ichy-fix（または SPEC の改訂）で R-001〜R-005 を SPEC 002 に反映する。対象は FR-003 / FR-006 / FR-007 / FR-010 と AC-003(d) / AC-005 / AC-008。そのあと同じタイトルで再レビューする。実装は、SPEC が直ってから別セッションで行う。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-13 ichy-fix（仕様のみ。SPEC 004 に反映）

- 方法: `new-spec-file.sh "RETRO の開始日と cleanup の照合"` で SPEC 004 を作り（002 は `status: superseded`、004 は `supersedes` に 002）、002 の本文を引き継いで改訂した。004 は `status: ready`。コード・テスト・`docs/adr`・ASK 001 は変更していない。判断: なし（細部は SPEC 004 の 8 節 Q-005〜Q-009 に non-blocking の前提として置いた）。
- R-001: fixed。遡及修正に蒸留の前提を足した（FR-011 新設、FR-005〜FR-007 / FR-009 / FR-010 改訂）。`fix-retro-start-date.sh` は `--distilled` が無ければ RETRO を変えず、旧版の規則で未蒸留のファイル（属する旧版の開始日がどの RETRO にも記録されていない、B 以下の日付のファイル）の件数と日付を `undistilled:` 行で出して exit 3。ずれた RETRO では S の日付のファイルが必ず未蒸留なので、書き換えには常に `--distilled` が要る。cleanup の `fix:` 行は `--distilled` を含めない。AC-005 を2段（exit 3 → 蒸留 → `--distilled`）に書き換え、AC-010 を更新し、AC-017（`fix:` 行のコマンドを叩いた直後の cleanup が1件も消さない）を足した。
- R-002: fixed。FR-003 に後日分の追記を足した。S が記録済みでも、B（RETRO の `date` と記録済みの開始日の最大）より後の SPEC / REVIEW があれば、最古の日付 L とその日の最小 NNN を後続セッションとして追記し、`later-work:` 行を出す。cleanup は変えない（6 節の代替案に却下理由）。AC-003(d) を後日分の追記に書き換え、再実行の skip・当日の skip（(e)）・`--force` の拒否（(f)）を足した。
- R-003: fixed。FR-007 を判定の順序つきで書き直した。S を記録した RETRO が1本でもあれば `ok (matches)`、ずれた RETRO が1本だけならそれだけを直してほかはバイト単位で変えない、2本以上なら `undistilled:` 行と `multiple RETROs record a moved start date for slug: <slug>; run ichy-retrospective to merge them` で exit 1（`new-retro-file.sh` を含めない）。統合の手順（蒸留は `undistilled:` の範囲だけ）は FR-010 で SKILL.md に書く。AC-008(b) を AC-020 の3ケースに分けた。
- R-004: fixed。E を「SPEC / REVIEW のファイル名日付の最大（ASK は入れない。ASK だけの slug は ASK の最大）」と明記した（FR-005）。AC-018 に d > E の拒否と `no RETRO`、S < d < E、d = E、S より前・(S, E]・E より後の混在の4ケースを、修正スクリプトと cleanup の両側で足した。AC-007(c) と AC-012(e) も足した。
- R-005: fixed。設計を (a) に決めた。FR-006 を行単位の置換（値の行だけを替え、行の位置・ほかの行・行末の CR とキーの並びを保つ。入れる行の位置と行末も規定）にし、6 節から `rewrite_frontmatter` の流用を外した（代替案に却下理由）。AC-005(c)（対象外の行の `diff` が空、キーの並びが同じ）と AC-019（CRLF、`sessions` / `session_id` の無い旧 RETRO）を足した。
- 検証: `env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_PROVIDER -u ICHY_MODE_MODEL -u ICHY_MODE_THINKING bash scripts/verify.sh` → exit 0（`verify: all checks passed`）。仕様のみのため、AC の自動テストは未実装で未実行（実装セッションで確認する）。
- 触ったファイル: `.pistack/sessions/2026-12-13-retro-の開始日と-cleanup-の照合-004-SPEC.md`（新規）、`...-002-SPEC.md`（`status: superseded` のみ。`new-spec-file.sh` による）、このレポート（状態・対応ログ・フロントマター）。
- 追加発見: なし。
