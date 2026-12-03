---
title: "README図を遷移図にする"
slug: "readme図を遷移図にする"
session_date: 2026-12-03
date: 2026-12-03
sources:
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-readme図を遷移図にする-001-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-readme図を遷移図にする-002-REVIEW.md"
session_id: "readme図を遷移図にする/2026-12-03/1"
status: draft
---

# RETRO: README図を遷移図にする

## 対象セッション

- slug: readme図を遷移図にする
- セッション開始日: 2026-12-03
- ファイル:
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-readme図を遷移図にする-001-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-readme図を遷移図にする-002-REVIEW.md

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 セッションの流れは stateDiagram-v2 のサブエージェント遷移を1枚にする

- 背景: `README.md` の「## セッションの流れ」は `flowchart TD` で、ノードに手順の長文があり、依頼種別の例外枝まで含んでいた。読む範囲は、各サブエージェントの間の遷移で足りる。
- 決定: その節のリード文と mermaid を、この SPEC の図に置き換える。図は1枚のままその節に置く。図種は `stateDiagram-v2`。手順の正本は `skills/ichy-mode/SKILL.md` のままにし、図は説明に留める。リードは、図が説明であること、正本がその SKILL であること、依頼の種類は入口で一度決まり序盤ゲートのあとも同じ依頼の続きであること、図がサブエージェント間の遷移であり例外は正本にあること、をこの順で述べる1段落にする。
- 理由: 手順を図へ移さない。flowchart のままノード文言だけ短くする案は、図種を `stateDiagram-v2` にする依頼に合わない。依頼ごとに図を分ける案は、図を1枚にする依頼に合わない。
- 影響: 変えるのは `README.md` のこの節、`test/tooling/test-readme-session-flow.sh`、この SPEC。`skills/`、`scripts/`、`extensions/`、他のテスト、他の README 節は変えない。図はコードフェンス内なので、`scripts/verify.sh` の相対リンク検査の対象はリード文のリンクだけである。

### D-002 ichy-review は表示名が同じ状態を2つ置く

- 背景: 列挙された遷移では `ichy-review` が2回到達し、1回目の出口と2回目の出口が違う。サブエージェントを1状態ずつにまとめると、1回目から `ichy-retrospective` へ直行する辺が列挙に無い。
- 決定: 状態 id は `execute`、`review1`、`review2`、`fix`、`retro`、`cleanup`。表示名は `ichy-execute`、`ichy-review`、`ichy-review`、`ichy-fix`、`ichy-retrospective`、`ichy-cleanup`。id は表示名ではない。`review1` が1回目、`review2` が2回目。他は1状態。`ichy-ask`、序盤ゲート、PdM、ファイル役割、パス、ASK の有無はノードにしない。
- 理由: SPEC の設計方針が1状態案を却下し、前提が2状態と id を閉じている。レビューは、1回目と2回目で出口が違うため1状態にまとめない理由が、その設計方針と一致すると確認した。
- 影響: 状態は6つ。表示名の種類は5つ。`ichy-review` の表示名はどちらも `ichy-review` である。

### D-003 辺ラベルは依頼種別だけにし、次が1つの出口は無ラベルにする

- 背景: 同じ状態から出口が1つで、その状態に着く依頼がみな同じ次へ進む辺がある。終了を別ノードにすると、開始と同じ `[*]` という前提から外れる。
- 決定: 終了は `[*]` であり、終了というノードは置かない。`execute --> review1`、`review2 --> retro`、`cleanup --> [*]` はラベルを付けない。分かれる出口は依頼種別をラベルにする。辺は FR-005 の遷移だけである。
- 理由: FR-004 と前提。レビューは、`execute` に着く3依頼がみな最初の review へ、`review2` に着く3依頼がみな retro へ、`cleanup` に着く2依頼がみな終了へ進むと確認した。
- 影響: mermaid 12.4.1 の状態モデルは、状態6つと遷移22本を保持し、行の過不足は無かった。

### D-004 例外枝と、must-fix が空で fix 0回の retro 経路は図に書かない

- 背景: 標準パターンの「動かす順序」は fix を含む1列である。初回レビューの must-fix が空で fix を0回にして retro へ進む成功経路は `skills/ichy-mode/SKILL.md` の手順にある。
- 決定: 序盤ゲートの中身、must-fix が残った打切、RETRO の保存失敗、ドライランと承認、最大3周は図に書かない。must-fix が空で fix を0回にして retro へ進む成功経路も図に書かない。`仕様だけ先に` の終端は、別依頼への ASK と SPEC のパスの引き継ぎをノードにしない。
- 理由: SPEC のやらないことと前提。レビューは、この省略が例外枝を図に書かない依頼に沿い、手順の正本は変えていない、と閉じた。パスと ASK の有無をノードにしないのも、そのやらないことである。
- 影響: 図の7依頼は、ラベルを依頼種別として辿ると「動かす順序」と一致する。省略した成功経路は手順を変えない。手順は正本を見る。

### D-005 前の flowchart SPEC は supersede せず、status も変えない

- 背景: `.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md` は flowchart を要求し、status: implemented である。この依頼は新しい作業である。
- 決定: この SPEC の `supersedes` は空。前の SPEC は改訂せず、status も変えない。ファイルも変えない。
- 理由: SPEC の参照根拠とやらないこと。レビューはそのファイルを読み、今回の差分は触っていないと確認した。
- 影響: flowchart を要求する implemented の SPEC と、`stateDiagram-v2` を要求する implemented の SPEC が併存する。現行の README の図の契約は今回の SPEC である。

### D-006 受け入れは行集合。既存テストを更新し、描画とスイート全体は含めない

- 背景: 更新前の `test/tooling/test-readme-session-flow.sh` は、詳細な枝と長文の存在を要求している。描画の目視を受け入れにすると、行集合で足りるという前提から外れる。
- 決定: 判定テストは既存のそのファイルを更新する。新しいテストファイルは作らない。古い詳細枝（`fetch -->|失敗| halt`、`loopMust -->|残ったまま打切| loopStop`、`confirm -->|承認| apply` を含む）と長文（`初回実装`、`序盤ゲート`、`ドライラン`）の存在は要求しない。見出し順とスキル一覧の `### ` の期待値は、更新前のテストと同じ文字列のままにする。合格は単体 exit 0。スイート全体の exit 0 は受け入れに含めない。描画の目視は受け入れにしない。
- 理由: NFR-002、NFR-003、前提、AC-006。リードは FR-002 の1段落に置き換え、図から外したファイル役割の文は残さない。
- 影響: 実ツリーのそのテストは exit 0。終了辺を消す、ノードに `初回実装` を足す、先頭を `flowchart TD` にする、リードを変える、`style` 行を足す、実行ビットを外す、はいずれも exit 1。実装メモでは `bash test/tooling/test-docs-pistack.sh` と `./scripts/verify.sh` も exit 0。レビューはそれらを再実行していない。図のあとの追加段落は AC-005 が mermaid より前だけを見るので、このテストは見ない。現行の節にはその段落は無い。

## 学び・教訓

- 1回目と2回目で出口が違うサブエージェントは、表示名を重ねて状態を分ける。1状態にまとめると、列挙された遷移に無い直行辺が要る。
- 出口が1つで、着いた依頼の次がみな同じ辺にはラベルを付けない。分かれる出口だけ、依頼種別をラベルにする。
- 図に無い成功経路を、標準パターンの1列へ足して埋めない。例外枝を書かない依頼では、must-fix が空で fix を0回にして retro へ進む経路も図の外に残し、手順は正本を見る。

## 再利用できるパターン

- README の図契約は、既存の `test/tooling/test-readme-session-flow.sh` が、フェンス1つ、図種、見出し区間、見出し順、スキル一覧、リード1段落、指定行の集合、自分のパスと実行ビットを固定する。新しいテストファイルは作らない。崩したコピーは exit 1、実ツリーは exit 0。
- 依頼種別を辺ラベルにして辿り、`skills/ichy-mode/SKILL.md` の「動かす順序」と一致するかを確認する。無ラベル辺は、その状態に着く依頼の次が1つかで確認する。

## 想定外だったこと

- 

## 次回への申し送り

- 指摘は無し。severity は全0。status は ok。fix は0回。対応ログは空。次のアクションはなし。残課題はなし。未解決の質問はなし。判断はなし。ASK は無い。
- 前の SPEC `.pistack/sessions/2026-12-03-readmeセッションワークフロー図-001-SPEC.md` は flowchart を要求したまま status: implemented。今回は supersede していない。現行の図の契約は今回の SPEC。
- 初回レビューの must-fix が空で fix を0回にして retro へ進む経路は図に無い。手順の正本は `skills/ichy-mode/SKILL.md`。
- レビューは `./scripts/verify.sh` と `bash test/tooling/test-docs-pistack.sh` を再実行していない。実装メモではどちらも exit 0。NFR-002 はスイート全体の exit 0 を受け入れに含めない。再確認する合格は `bash test/tooling/test-readme-session-flow.sh` の exit 0。
- mermaid 12.4.1 はブロックを文法として受理した。Node 上では描画前の DOMPurify で止まった。描画の目視はしていない。受け入れには含まない。
- 図のあとの追加段落は、AC-005 が mermaid より前だけを見るのでテストは見ない。現行の節にはその段落は無い。
