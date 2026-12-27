---
genre: "README セッションの流れ図"
slug: "diagram"
---

# README セッションの流れ図

## ADR-001 セッションの流れは flowchart LR のサブエージェント遷移を1枚にする

- id: ADR-001
- status: accepted
- source: readmeセッションワークフロー図 D-001 readmeセッションワークフロー図 D-002 readme図を遷移図にする D-001 図にプロンプトを入れない D-003 readmeのセッションの流れをゴールデンルートに D-001 readmeのセッションの流れをゴールデンルートに D-002
- 背景: README は各スキルの役割を分けて書くが、1つのセッションが依頼から ASK / SPEC / REVIEW / RETRO を経て終わる流れを1枚で示していなかった。`## セッションの流れ` は `flowchart TD` で、ノードに手順の長文があり、依頼種別の例外枝まで含んでいた。読む範囲は、各サブエージェントの間の遷移で足りる。
- 決定: その節に mermaid の図を1枚置き、図種を `flowchart LR` とする。`ichy-fix` は1回目の `ichy-review` から左下へ折り返して `ichy-execute` の真下に、2回目の `ichy-review` は1回目の真下に置く。リードは3文の1段落にする。述べる順は、`ichy-mode` に依頼すると質問で要件を確かめたあと図の順に作業が進むこと、例外は `skills/ichy-mode/SKILL.md` にあること、RETRO は掃除のあとも残り `ADRにまとめる` の依頼で横断的な決定だけが `.pistack/adr` にまとまること、である。`ichy-adr` は毎回は通らないので、図の状態と遷移には入れない。図が説明であり手順の正本が `skills/ichy-mode/SKILL.md` であるという文、依頼の種類が入口で一度決まるという文、利用者は個々のワーカーを直接呼ばないという文は置かない。状態 id は `mode`、`gate`、`execute`、`review1`、`review2`、`fix`、`retro`、`cleanup` の8つで、ほかに開始 `start` と終了 `done` の丸を置く。
- 理由: 手順の正本を図へ移さない。読者は図で流れを追い、詳細は正本を見る。`stateDiagram-v2` には位置を指定する構文が無く、2段に分けても縦が揃わないので、折り返しの配置には使えない。
- 影響: `scripts/verify.sh` の相対リンク検査は、図がコードフェンス内なのでリード文のリンクだけを見る。折り返しは、`fix` を最初に宣言し、見えない線 `fix ~~~ review1` を足して作る。行の順も配置に効くので、テストは順序ごと照合し、README の日英両方で揃える。markdown-folder-viewer の簡易な flowchart 描画は折り返しを再現しない。

### 経緯

初版は flowchart TD で、ノードに手順の長文と依頼種別の例外枝を置いていた。後の依頼で、サブエージェント間の遷移を示す stateDiagram-v2 の1枚に置き換えた。さらに後の依頼で、2段に折り返して縦を揃えるため `flowchart LR` にした。

## ADR-002 ichy-review は表示名が同じ状態を2つ置く

- id: ADR-002
- status: accepted
- source: readme図を遷移図にする D-002 図にプロンプトを入れない D-003 readmeのセッションの流れをゴールデンルートに D-001
- 背景: 列挙された遷移では `ichy-review` が2回到達し、1回目の出口と2回目の出口が違う。サブエージェントを1状態ずつにまとめると、1回目から `ichy-retrospective` へ直行する辺が列挙に無い。
- 決定: 状態 id は `mode`、`gate`、`execute`、`review1`、`review2`、`fix`、`retro`、`cleanup`。表示名は `ichy-mode（PdM）`、`セッショントーク（PdM）`、`ichy-execute`、`ichy-review`、`ichy-review`、`ichy-fix`、`ichy-retrospective`、`ichy-cleanup`。id は表示名ではない。`review1` が1回目、`review2` が2回目。ほかの id は1状態である。
- 理由: 1回目と2回目で出口が違うため、`ichy-review` を1状態にまとめない。表示名の種類は7つで、`ichy-review` の表示名はどちらも `ichy-review` である。
- 影響: 状態は8つ。ノードの宣言は遷移より前、字下げは2スペース。

## ADR-004 例外枝と、must-fix が空で fix 0回の retro 経路は図に書かない

- id: ADR-004
- status: accepted
- source: readme図を遷移図にする D-004 readmeのセッションの流れをゴールデンルートに D-006
- 背景: 標準パターンの動かす順序は fix を含む1列である。初回レビューの must-fix が空で fix を0回にして retro へ進む成功経路は `skills/ichy-mode/SKILL.md` の手順にある。
- 決定: セッショントークの中身、must-fix が残った打切、RETRO の保存失敗、ドライランと承認、最大3周は図に書かない。must-fix が空で fix を0回にして retro へ進む成功経路も図に書かない。仕様だけ先にの終端は、別依頼への ASK と SPEC のパスの引き継ぎをノードにしない。
- 理由: 図は説明であり、例外は正本にある。省略しても手順は変えない。
- 影響: 図はゴールデンルートの9本の辺だけを示し、例外枝は正本にある。

## ADR-007 図の契約を変えるときは、同じ依頼で ADR の diagram と索引も揃える

- id: ADR-007
- status: accepted
- source: readmeのセッションの流れをゴールデンルートに D-003
- 背景: `docs/adr/diagram.md` は accepted の ADR だが、現行 README と既に乖離していた。`scripts/dispatch.sh` は5役割しか起動できず、adr のサブエージェントを起動する口が無い。
- 決定: 図の契約を変える依頼の中で、diagram の ADR と索引をインプレースで現行図に合わせる。`ichy-adr` は PdM がインラインで実行し、サブエージェントの1段原則の外に置く。`scripts/dispatch.sh` に adr 役割は足さない。
- 理由: 図の契約を変えるなら accepted の ADR を同時に揃えないと、ADR と README が食い違ったまま残る。役割を1つ足すと dispatch の契約とテストが広く変わる。
- 影響: 変更ファイルは README、テスト、`docs/adr/diagram.md`、`docs/adr/README.md`、SPEC になる。ADR の決定本文は変えず、状態数・辺数・リード文・影響行を数え直す。インラインの ichy-adr を実行する時点は「ADR の運用」ADR-006 に従う。

## ADR-008 状態の表示名は閲覧側のラベル幅上限190に収まる長さにする

- id: ADR-008
- status: accepted
- source: readme-のセッションの流れ図の見切れを直す D-001 readme-のセッションの流れ図の見切れを直す D-002
- 背景: markdown-folder-viewer は state ラベルを textWidth（全角14・ASCII7、+8）が190を超えると `…` で切る。`セッショントーク（PdM が ASK を書く）` は267、`Session talk (PdM writes the ASK)` は239 で、どちらも閲覧時に切れていた。
- 決定: 図の状態の表示名は textWidth が190以下になる長さにする。gate の表示名は日本語版を `セッショントーク（PdM）`、英語版を `Session talk (PdM)` とする。
- 理由: 閲覧側の描画を変えずに、ラベルを省略なしで読めるようにするため。
- 影響: 表示名を変えるときは README の図、テスト、この ADR と索引を同じ依頼で揃える。`test-readme-session-flow.sh` が全ノードの表示名を検査し、gate の旧長ラベルを負例で拒否する。状態 id と遷移は変えない。

