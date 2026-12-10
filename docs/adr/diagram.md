---
genre: "README セッションの流れ図"
slug: "diagram"
---

# README セッションの流れ図

## ADR-001 セッションの流れは stateDiagram-v2 のサブエージェント遷移を1枚にする

- id: ADR-001
- status: accepted
- source: readmeセッションワークフロー図 D-001 readmeセッションワークフロー図 D-002 readme図を遷移図にする D-001 図にプロンプトを入れない D-003 readmeのセッションの流れをゴールデンルートに D-001 readmeのセッションの流れをゴールデンルートに D-002
- 背景: README は各スキルの役割を分けて書くが、1つのセッションが依頼から ASK / SPEC / REVIEW / RETRO を経て終わる流れを1枚で示していなかった。`## セッションの流れ` は `flowchart TD` で、ノードに手順の長文があり、依頼種別の例外枝まで含んでいた。読む範囲は、各サブエージェントの間の遷移で足りる。
- 決定: その節に mermaid の図を1枚置き、図種を `stateDiagram-v2` とする。リードは3文の1段落にする。述べる順は、図が説明であり手順の正本が `skills/ichy-mode/SKILL.md` であること、入口は `ichy-mode` で図中のワーカーは `ichy-mode` が1段だけ起動するサブエージェントであり序盤ゲートの ASK だけは `ichy-mode` が書くこと、例外は正本にあること、である。依頼の種類が入口で一度決まるという文と、利用者は個々のワーカーを直接呼ばないという文は置かない。状態 id は `mode`、`gate`、`execute`、`review1`、`review2`、`fix`、`retro`、`cleanup` の8つである。
- 理由: 手順の正本を図へ移さない。読者は図で流れを追い、詳細は正本を見る。flowchart のままノード文言だけ短くする案は、図種を `stateDiagram-v2` にする依頼に合わない。
- 影響: `scripts/verify.sh` の相対リンク検査は、図がコードフェンス内なのでリード文のリンクだけを見る。

### 経緯

初版は flowchart TD で、ノードに手順の長文と依頼種別の例外枝を置いていた。後の依頼で、サブエージェント間の遷移を示す stateDiagram-v2 の1枚に置き換えた。

## ADR-002 ichy-review は表示名が同じ状態を2つ置く

- id: ADR-002
- status: accepted
- source: readme図を遷移図にする D-002 図にプロンプトを入れない D-003 readmeのセッションの流れをゴールデンルートに D-001
- 背景: 列挙された遷移では `ichy-review` が2回到達し、1回目の出口と2回目の出口が違う。サブエージェントを1状態ずつにまとめると、1回目から `ichy-retrospective` へ直行する辺が列挙に無い。
- 決定: 状態 id は `mode`、`gate`、`execute`、`review1`、`review2`、`fix`、`retro`、`cleanup`。表示名は `ichy-mode（PdM）`、`序盤ゲート（PdM が ASK を書く）`、`ichy-execute`、`ichy-review`、`ichy-review`、`ichy-fix`、`ichy-retrospective`、`ichy-cleanup`。id は表示名ではない。`review1` が1回目、`review2` が2回目。ほかの id は1状態である。
- 理由: 1回目と2回目で出口が違うため、`ichy-review` を1状態にまとめない。表示名の種類は7つで、`ichy-review` の表示名はどちらも `ichy-review` である。
- 影響: 状態は8つ。状態宣言は遷移より前、字下げは2スペース。

## ADR-003 辺は9本。ラベル・戻り辺・単独起動の枝・途中終了は置かない

- id: ADR-003
- status: accepted
- source: readme図を遷移図にする D-003 retro後のcleanup D-003 図にプロンプトを入れない D-001 図にプロンプトを入れない D-002 readmeのセッションの流れをゴールデンルートに D-001
- 背景: 同じ始点と終点の辺を依頼種別のラベルで複数本に分けていた。ラベルを外すと同じ組の辺が見た目で重なる。依頼種別の手順は正本にあり、図の辺ラベルには置かない。
- 決定: 辺の依頼種別ラベルをすべて外し、遷移行は `:` を含まない。戻り辺、単独起動の枝、途中の `[*]` 終了は置かない。残る9本は `[*] --> mode`、`mode --> gate`、`gate --> execute`、`execute --> review1`、`review1 --> fix`、`fix --> review2`、`review2 --> retro`、`retro --> cleanup`、`cleanup --> [*]` である。終了は `[*]` であり、終了というノードは置かない。
- 理由: 着いた依頼の次が1つの出口ならラベルは要らない。同じ組を残すと図の意味が重複する。戻り辺、単独起動、途中終了を残すとゴールデンルートが1本で読めない。
- 影響: `test/tooling/test-readme-session-flow.sh` の期待する遷移は9本になる。行集合の一致は順序を見ない。状態宣言、図種、ノードの表示名と個数、リード、他の README 節はテストが固定する。

### 経緯

当初は同じ始点と終点を依頼種別のラベルで複数本に分けていた。次にラベルを外し、同じ組の複数本を1本にまとめた。

## ADR-004 例外枝と、must-fix が空で fix 0回の retro 経路は図に書かない

- id: ADR-004
- status: accepted
- source: readme図を遷移図にする D-004 readmeのセッションの流れをゴールデンルートに D-006
- 背景: 標準パターンの動かす順序は fix を含む1列である。初回レビューの must-fix が空で fix を0回にして retro へ進む成功経路は `skills/ichy-mode/SKILL.md` の手順にある。
- 決定: 序盤ゲートの中身、must-fix が残った打切、RETRO の保存失敗、ドライランと承認、最大3周は図に書かない。must-fix が空で fix を0回にして retro へ進む成功経路も図に書かない。仕様だけ先にの終端は、別依頼への ASK と SPEC のパスの引き継ぎをノードにしない。
- 理由: 図は説明であり、例外は正本にある。省略しても手順は変えない。
- 影響: 図はゴールデンルートの9本の辺だけを示し、例外枝は正本にある。

## ADR-005 受け入れは行集合テストの単体 exit 0。描画の目視とスイート全体は含めない

- id: ADR-005
- status: accepted
- source: readmeセッションワークフロー図 D-004 readmeセッションワークフロー図 D-005 readme図を遷移図にする D-006 図にプロンプトを入れない D-004 readmeのセッションの流れをゴールデンルートに D-004 readmeのセッションの流れをゴールデンルートに D-005
- 背景: 初版の AC は `./scripts/verify.sh` の exit 0 だった。スイートはソート順で実行して失敗で止まるため、無関係な既存失敗で新しいテストに届かなかった。入口ラベルの部分一致だけを見るテストは、戻り辺を消しても初回実装が無くても緑になっていた。
- 決定: 合格は `test/tooling/test-readme-session-flow.sh` の単体 exit 0 とし、期待する行集合（`stateDiagram-v2`、状態宣言8行、遷移9行、`:` 無し）の一致で判定する。リードは3文の1段落で、非空行は1行である。状態宣言の最後は最初の遷移より前である。フェンス、図種、節の位置、見出し、スキル一覧、リード、実行ビットの判定は残す。既存のテストファイルを更新し、新しいテストファイルは作らない。描画の目視とスイート全体の exit 0 は受け入れに含めない。
- 理由: 全体の exit 0 はこの図の合否と既存失敗を分けて判定できない。単体テストはこの差分だけで判定できる。部分文字列は否定文や無関係な一致でも通る。
- 影響: ラベル、重複、欠落、リード、段落、並び、図種、実行ビットを崩したコピーは exit 1 になる。

## ADR-006 前の図の SPEC は supersede せず、status も変えない

- id: ADR-006
- status: accepted
- source: readme図を遷移図にする D-005
- 背景: 前の依頼は flowchart を要求し、status は implemented である。後の依頼は新しい作業である。
- 決定: 後の SPEC の `supersedes` は空とし、前の SPEC は改訂も status 変更もしない。ファイルも変えない。
- 理由: 前の SPEC はその依頼の記録であり、後の依頼は別の作業である。
- 影響: flowchart を要求する implemented の SPEC と、`stateDiagram-v2` を要求する implemented の SPEC が併存する。現行の README の図の契約は後の SPEC である。

## ADR-007 図の契約を変えるときは、同じ依頼で ADR の diagram と索引も揃える

- id: ADR-007
- status: accepted
- source: readmeのセッションの流れをゴールデンルートに D-003
- 背景: `docs/adr/diagram.md` は accepted の ADR だが、現行 README と既に乖離していた。`scripts/dispatch.sh` は5役割しか起動できず、adr の子を起動する口が無い。
- 決定: 図の契約を変える依頼の中で、diagram の ADR と索引をインプレースで現行図に合わせる。`ichy-adr` は PdM がインラインで実行し、子の1段原則の外に置く。`scripts/dispatch.sh` に adr 役割は足さない。
- 理由: 図の契約を変えるなら accepted の ADR を同時に揃えないと、ADR と README が食い違ったまま残る。役割を1つ足すと dispatch の契約とテストが広く変わる。
- 影響: 変更ファイルは README、テスト、`docs/adr/diagram.md`、`docs/adr/README.md`、SPEC になる。ADR の決定本文は変えず、状態数・辺数・リード文・影響行を数え直す。インラインの ichy-adr を実行する時点は「ADR の運用」ADR-006 に従う。

