---
title: "READMEセッションワークフロー図"
number: 002
date: 2026-12-03
reviewer: "agent"
target: "README.md の未コミット差分、test/tooling/test-readme-session-flow.sh、.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md"
scope: "SPEC と実装差分。正本は skills/ichy-mode/SKILL.md の手順と標準パターン。図がそれと違うこと、受け入れ基準が手順を判定できないこと、範囲外の変更を見る。判断はなし。書いてない端は現状維持。"
severity: { critical: 0, high: 1, medium: 3, low: 0, info: 0 }
status: superseded
supersedes: []
---

# REVIEW: READMEセッションワークフロー図

## 対象と範囲

- 対象: `README.md` の未コミット差分（「## セッションの流れ」の追加）、`test/tooling/test-readme-session-flow.sh`、`.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md`（status: implementing）。
- 範囲外: 再開（resume / choose）、失敗時の表、ホスト差分、モデル選択、ターミナルタイトル。`extensions/pistack-title.ts` と `test/tooling/test-pistack-title.sh`。スキルの SKILL.md、`scripts/`、既存テストの期待値。この差分にそれらへの変更は無い。
- 参照した根拠: `skills/ichy-mode/SKILL.md` の「手順」「序盤ゲート」「標準パターン」。`skills/ichy-execute/SKILL.md` の原則、入力、Phase 1、Phase 2、引き継ぎ。`skills/ichy-cleanup/SKILL.md` の手順と判定。`skills/ichy-retrospective/SKILL.md` の冒頭。`scripts/verify.sh` のテスト実行順。`test/tooling/test-docs-pistack.sh` のスキル一覧の区切り。

## 要約

図は7種の依頼、序盤ゲートの有無、掃除とセッション完了時の retro / cleanup を標準パターンに合わせている。実装しての execute が初回実装を描かず、仕様だけ先にの続きが SPEC のパスを渡さない。受け入れは周回の戻りと、この差分の verify 成否を判定できない。判定: 要修正。

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium / low / info。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 場所: path/to/file:123
- 問題:
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

### R-001 [high] 実装しての execute が初回実装を含まない
- 観点: correctness
- 場所: README.md:189, README.md:191, .pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md:51
- 問題: 「実装して」と「セッション完了まで進める」の共有ノードは、ichy-execute が SPEC を書くことだけを述べ、そのあと review に進む。正本の標準パターンは、序盤ゲートのあと execute が仕様作成と初回実装を終えてから review に入る。仕様だけの枝と手順が同じに読める。
- 根拠: README.md:189 の exec は「SPEC を .pistack/sessions/ に書く。目的、スコープ、要件、受け入れ基準が実装の正」。README.md:190 がセッション完了まで進めるも同じノードへつなぐ。README.md:191 の implRev は「同タイトルで REVIEW を書く」だけで、変更差分に触れない。README.md:200 の仕様だけ先には「仕様だけの SPEC」とあり、実装する枝との差は役割の文言だけである。skills/ichy-mode/SKILL.md:192 は「序盤ゲート → execute → review → fix → review」で、「実装後は --must-fix が空なら終了する」。同:75 は新規実装を execute に渡し、仕様だけ先には「今回の範囲: 仕様のみ」と分ける。skills/ichy-execute/SKILL.md:8 と :28 は既定が「仕様作成 + 初回実装」で、仕様のみのときだけ Phase 1 で止まる。同:57 が Phase 2、同:106 はレビューへ SPEC のパスと変更差分を渡す。SPEC の FR-005（001-SPEC.md:51）も「SPEC を書いてから同じ周回に入る」と書き、初回実装が抜けている。
- 修正案: exec のラベルに、SPEC を書いたあと初回実装してから review に入る、と書く。implRev は、その SPEC と変更差分を同タイトルでレビューする、と書く。仕様だけのノードには初回実装を書かない。FR-005 を同じ内容に直す。
- 確認方法: integration。test-readme-session-flow.sh が exec ノードのラベルに「初回実装」を含み、specOnly ノードのラベルには含まないこと。implRev のラベルに、SPEC と変更差分をレビューする文言があること。欠けると exit 1。
- 状態: fixed

### R-002 [medium] 仕様だけ先にの続きが SPEC のパスを渡さない
- 観点: correctness
- 場所: README.md:202, .pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md:51
- 問題: 仕様だけ先にの終端は、別依頼で同じ ASK を渡し序盤ゲートをやり直さない、とだけ書く。正本は、そのあとの実装の execute にレビューした SPEC のパスも渡す。パスが無いときの execute は SPEC を新規に作る。
- 根拠: README.md:202。skills/ichy-mode/SKILL.md:194 のゲート列は「実装の execute は同じ ASK を判断: に渡す。序盤ゲートはやり直さない。SPEC のパスも引き継ぐ」。同:75 は、仕様を review してから実装に進み、あとの実装してが同じ ASK を使う。skills/ichy-execute/SKILL.md:29 は、既存 SPEC の指定が無ければ新規である。FR-005（001-SPEC.md:51）も SPEC のパス引き継ぎを書いていない。
- 修正案: specEnd に、別依頼の実装へ同じ ASK と、レビューした SPEC のパスを渡し、序盤ゲートはやり直さない、と書く。FR-005 を同じ内容にする。
- 確認方法: integration。specEnd のラベルに SPEC のパスを渡す文言があり、test-readme-session-flow.sh がそのラベル文字列の欠落で exit 1 になること。
- 状態: fixed

### R-003 [medium] テストケース不十分: 周回の戻りと初回実装を判定しない
- 観点: tests
- 場所: test/tooling/test-readme-session-flow.sh:94, .pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md:69
- 問題: AC-006 は入口の枝ラベルを部分文字列で見る。review から fix へ進んだあと review に戻る辺、execute から review へ進む辺、仕様だけの SPEC から review へ進む辺は受け入れに無い。AC-007 にも初回実装が無い。図から戻り辺を消しても、初回実装が無くても、現行テストは exit 0 のままである。
- 根拠: AC-006（001-SPEC.md:69）とテストの期待辺（test-readme-session-flow.sh:94-118）に `loopFix --> loopRev`、`implFix --> implRev`、`exec --> implRev`、`specOnly --> specRev` が無い。図自体には README.md:187、README.md:194、README.md:191、README.md:201 として存在する。このレビューで `bash test/tooling/test-readme-session-flow.sh` は exit 0（`test-readme-session-flow: OK`）だった。FR-003（001-SPEC.md:49）は execute / review / fix の周回を図の要件にしている。
- 修正案: AC-006 とテストに、少なくとも `loopFix --> loopRev`、`implFix --> implRev`、`exec --> implRev`、`specOnly --> specRev` を足す。R-001 の「初回実装」は exec のラベルだけを見て、ブロック全体の部分一致にしない。
- 確認方法: 上記の辺を図から1本消したコピーでテストが exit 1 になること。現行の図に R-001 の文言を足したあと、テストが exit 0 になること。
- 状態: fixed

### R-004 [medium] テストケース不十分: AC-008 がこの差分の成否を判定できない
- 観点: tests
- 場所: .pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md:71, scripts/verify.sh:166
- 問題: AC-008 は `./scripts/verify.sh` の exit 0 である。スイートはソート順でテストを実行し、失敗で止まる。`test-pistack-title.sh` は `test-readme-session-flow.sh` より前にあり、この実行ではそこで exit 1 になり、新しいテストに届かなかった。当該2ファイルはこの差分に無く、やらないことは既存テストの期待値を変えないことである。全体の exit 0 は、この図の合否と既存失敗を分けて判定できない。
- 根拠: 001-SPEC.md:36 は既存テストの期待値を変えない。同:71 が AC-008。同:117-118 は test-pistack-title.sh の失敗でスイートが終わり、`extensions/pistack-title.ts` と `test/tooling/test-pistack-title.sh` はこの差分に無い、と記録する。git status はこのレビュー時点で README.md の変更と、SPEC、新規テスト、この REVIEW だけである。scripts/verify.sh:3 の `set -euo pipefail` と、同:166-184 の `find ... | sort` による `test/*/test-*.sh` の順実行のため、途中の失敗で以降は走らない。この環境で `./scripts/verify.sh` は `ticks stat the state path`、`the first mtime change is read once`、`the next mtime change is read once` のあと `verify_exit=1` で終わり、`test-readme-session-flow.sh` の OK 行は出なかった。
- 修正案: `extensions/pistack-title.ts` と `test/tooling/test-pistack-title.sh` は現状維持。AC-008 を、新規テストが実行可能で単体 exit 0 であり、verify.sh の `test/*/test-*.sh` 探索に含まれること、に変える。スイート全体の exit 0 は、この SPEC の受け入れから外す。
- 確認方法: integration。テストが自分のパスが `test/tooling/test-*.sh` の形で実行ビットを持つことを見て exit 0 になること。verify.sh 全体の exit 0 は、この受け入れの合格条件にしない。
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的。`test/tooling/test-readme-session-flow.sh` は mermaid が1つであること、見出し順、スキル一覧の ###、リード文、AC-006 の入口の枝、AC-007 の役割文言を見る。周回の戻り辺と初回実装は見ない。このレビューで単体は exit 0。`./scripts/verify.sh` は `test/tooling/test-pistack-title.sh` で exit 1 となり、新規テストまで届かない。
- 追加すべき自動テスト: integration。exec ラベルに「初回実装」があり specOnly ラベルには無いこと。implRev が SPEC と変更差分をレビューすること。specEnd が SPEC のパスを渡すこと。`loopFix --> loopRev`、`implFix --> implRev`、`exec --> implRev`、`specOnly --> specRev` がブロックにあり、1本消すと exit 1 になること。新規テストファイルが実行可能で `test/tooling/test-*.sh` に一致すること。
- 自動化できない残余と理由: なし。図の描画の見た目は SPEC が受け入れにしない。手順の差はノードと辺の文字列で判定できる。
- 手動で確認する場合の手順: なし。
- 合格条件: 上記の integration が exit 0 になり、辺を1本消したときに exit 1 になること。`./scripts/verify.sh` 全体の exit 0 は、この SPEC の合格条件にしない。

## 良い点

- 「## セッションの流れ」は「## スキル一覧」と「## スキルを追加する」の間に1つだけで、既存の `## ` 見出しの文言は維持されている。スキル一覧の ### は8件のままである。
- mermaid は `flowchart TD` が1つで、`style` と `classDef` は無い。リード文は図が説明であること、正本が `skills/ichy-mode/SKILL.md` であること、依頼の種類は入口で一度決まることを書いている。
- origin の取得失敗で子を起動しない。レビューしてと解決済みを掃除してには序盤ゲートが無い。質問が無いときは ASK を作らず、質問があるときは done まで子を起動しない。ichy-ask は子にしない。
- 指摘に対応しては REVIEW を特定して fix を1回で終わし、周回しない。レビューして直してと実装しての must-fix が空のあとはファイルを残す。セッション完了は RETRO の保存後だけ cleanup し、保存失敗では cleanup しない。解決済みを掃除してはドライランのあと承認があり、PdM は直接削除しない。RETRO のディレクトリ名はレイアウト節と同じ `retrospecives` である。
- 仕様だけ先には fix の周回が無い。これは標準パターンの「execute（仕様のみ）→ review」と同じである。
- 差分は README の節追加、新規テスト、この SPEC に閉じている。

## 未確認・前提

- `./scripts/verify-bash32.sh`（docker 上の bash 3.2）は実行していない。新規テストに `${var,,}` は無く、この環境の `verify.sh` は `bash -n test/*/test-*.sh` を通過してから title テストで止まった。
- mermaid の描画結果は見ていない。SPEC が目視を受け入れにしない。
- `skills/ichy-fix/SKILL.md` の全文は読んでいない。fix の回数と周回は `skills/ichy-mode/SKILL.md` の手順と標準パターンで照合した。
- 周回上限で同じ指摘が残る枝、削除件数の文言、旧レポートの `superseded` 確認は、SPEC §6 が枝を増やさないと閉じている。図の既存の枝が正本と逆にはなっていないため、指摘にはしていない。
- `bash skills/ichy-cleanup/scripts/list-open-sessions.sh` は、この REVIEW を指摘なしの雛形のまま実行した時点では `no open session` だった。他セッションの frontmatter に `open` や `partial` が残っていても、分類上の未完了には出ていない。

## 次のアクション

- R-001 の exec と implRev、FR-005 に初回実装と、SPEC と変更差分のレビューを書く。
- R-002 の specEnd と FR-005 に、レビューした SPEC のパスを渡すことを書く。
- R-003 の戻り辺と、ノード単位の文言検査をテストに足す。
- R-004 は pistack-title を現状維持し、AC-008 を新規テストの単体成功と verify の探索対象であることに変える。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-03 R-001

- 何をしたか: exec のラベルに、SPEC を書いたあと初回実装してから review に入る、と書いた。implRev は、その SPEC と変更差分を同タイトルでレビューする、と書いた。specOnly には初回実装を書いていない。FR-005 と §6 の共有枝を同じ内容にした。
- 検証: `bash test/tooling/test-readme-session-flow.sh` は exit 0（`test-readme-session-flow: OK`）。exec のラベルから「初回実装」を外し別ノードにだけ残すと exit 1（`exec label missing 初回実装`）。specOnly に「初回実装」を足すと exit 1。implRev から「SPEC と変更差分をレビュー」を外すと exit 1。いずれも README を戻し、再実行は exit 0。
- 触ったファイル: `README.md`、`.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md`、`test/tooling/test-readme-session-flow.sh`

### 2026-12-03 R-002

- 何をしたか: specEnd に、別依頼の実装へ同じ ASK と、レビューした SPEC のパスを渡し、序盤ゲートはやり直さない、と書いた。FR-005 を同じ内容にした。
- 検証: 同じ単体テストは exit 0。specEnd から「SPEC のパスを渡し」を外すと exit 1（`specEnd label missing SPEC path handoff`）。README を戻し、再実行は exit 0。
- 触ったファイル: `README.md`、`.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md`、`test/tooling/test-readme-session-flow.sh`

### 2026-12-03 R-003

- 何をしたか: AC-006 とテストに `loopFix --> loopRev`、`implFix --> implRev`、`exec --> implRev`、`specOnly --> specRev` を足した。「初回実装」は exec のラベルだけを見て、ブロック全体の部分一致では判定しない。AC-009 にノード単位の文言を書いた。
- 検証: 現行の図で `bash test/tooling/test-readme-session-flow.sh` は exit 0。上の辺を1本ずつ消したコピーは、いずれも exit 1（`missing edge`）。README を戻し、再実行は exit 0。
- 触ったファイル: `test/tooling/test-readme-session-flow.sh`、`.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md`

### 2026-12-03 R-004

- 何をしたか: `extensions/pistack-title.ts` と `test/tooling/test-pistack-title.sh` は現状維持。AC-008 を、新規テストが実行可能で単体 exit 0 であり、`verify.sh` の `test/*/test-*.sh` 探索に含まれること、に変えた。スイート全体の exit 0 は受け入れから外した。テストは自分のパスが `test/tooling/test-*.sh` で実行ビットを持つことを見る。
- 検証: `bash test/tooling/test-readme-session-flow.sh` は exit 0。実行ビットを外すと exit 1（`not executable`）。755 に戻した再実行は exit 0。`bash -n test/tooling/test-readme-session-flow.sh` は exit 0。`./scripts/verify.sh` は exit 1。`test-pistack-title.sh` の `ticks stat the state path`、`the first mtime change is read once`、`the next mtime change is read once` で止まり、新規テストには届かない。この失敗は受け入れの合格条件にしない。
- 触ったファイル: `test/tooling/test-readme-session-flow.sh`、`.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md`
