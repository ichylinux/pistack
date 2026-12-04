---
genre: "モデル表示"
slug: "model-display"
---

# モデル表示

## ADR-001 モデルは stderr の1行と PdM の最終報告の両方に出し、pi はタイトルにも出す

- id: ADR-001
- status: accepted
- source: subagent-model-display D-001
- 背景: サブエージェントが解決済みのどのモデルで動いているかが見えなかった。
- 決定: `dispatch.sh` が通常実行でも stderr に `dispatch: model <role> <skill> <label>` を出し、PdM の最終報告にモデル1行をまとめる。pi ではターミナルタイトルにも出す。
- 理由: 実行中の観測（stderr・タイトル）と、あとから読む記録（最終報告）の両方が要る。
- 影響: 報告のモデル行は、子が自分で書いた値ではなく、その起動に実際に渡した解決値（`<provider>/<model> <effort>`）を使う。

## ADR-002 provider と model の二重 vendor 表示は許容する

- id: ADR-002
- status: accepted
- source: subagent-model-display D-006
- 背景: `provider=commandcode`、`model=deepseek/deepseek-v4.1-flash` のとき `commandcode/deepseek/deepseek-v4.1-flash high` となり、vendor が二重に見える。
- 決定: 表記を変えない。wontfix とする。
- 理由: provider と model をそのまま並べる決定どおりで、実害が無い。
- 影響: 見た目の不格好さは残る。モデル解決の規則は変えない。

