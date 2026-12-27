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
- 影響: 報告のモデル行は、サブエージェントが自分で書いた値ではなく、その起動に実際に渡した解決値（`<provider>/<model> <effort>`）を使う。

## ADR-002 provider と model の二重 vendor 表示は許容する

- id: ADR-002
- status: accepted
- source: subagent-model-display D-006
- 背景: `provider=commandcode`、`model=deepseek/deepseek-v4.1-flash` のとき `commandcode/deepseek/deepseek-v4.1-flash high` となり、vendor が二重に見える。
- 決定: 表記を変えない。wontfix とする。
- 理由: provider と model をそのまま並べる決定どおりで、実害が無い。
- 影響: 見た目の不格好さは残る。モデル解決の規則は変えない。

## ADR-003 サブエージェントを起動するたびに、担当ロール・ステップ・provider/model/エフォートを1文で伝える（3ホスト共通）

- id: ADR-003
- status: accepted
- source: 委譲時にモデルを伝える D-001
- 背景: ichy-mode（PdM）がサブエージェントに委譲するときの一言には、サブエージェントの provider・model・エフォートが無かった。pi はターミナルタイトルにサブエージェントのモデルが出るが、Cursor / Claude Code にはその仕組みが無く、ユーザはサブエージェントがどのモデルで動いているか分からなかった。
- 決定: 3ホストすべてで、サブエージェントを起動するたび（execute / review / fix / retro / cleanup、セッショントークの1回の再起動、利用上限の再起動の直前ごと）に、担当ロール名（implementer / reviewer / techlead / staff）、ステップ名、その起動の provider/model/エフォートを含む1文をチャットに出す。PdM が自分でやるステップでは出さない。文言は固定しない。12行の最終報告には含めず、報告の項目数も増やさない。
- 理由: 対象は3ホストすべて、時期はサブエージェントを起動するたびと確定した。ホストごとに見えるものが違うため、ユーザが必ず見る場所（チャット）に揃える。
- 影響: ichy-mode の SKILL.md に「委譲の一言」節を足し、手順・利用上限・セッショントークの再起動・やらないことから参照する。README の ichy-mode 説明に1行。規則検査のテストを新設した。

## ADR-004 委譲の一言は「席を外せる一言」と別の規則にし、席を外せる一言は変えない

- id: ADR-004
- status: accepted
- source: 委譲時にモデルを伝える D-002
- 背景: 既存の「席を外せる一言」は、そのセッションで最初のサブエージェントの直前に1回だけ出す規則である。
- 決定: 委譲の一言は別の節にする。席を外せる一言の回数・条件・出さない経路・文言は変えない。最初のサブエージェントの直前だけは両方が出る。
- 理由: 回数と出す条件が違う（席は1回、委譲は起動ごと）ため、統合案は却下した。
- 影響: 席を外せる一言の既存テストはそのまま通る。両者を混同した変更はテストで検出される。

## ADR-005 委譲の一言の値は、その起動に実際に渡す値。書式は報告のモデル行と同じ

- id: ADR-005
- status: accepted
- source: 委譲時にモデルを伝える D-003
- 背景: 表示するモデルが保存値なのか、起動時に替えた値なのかで食い違いうる。
- 決定: 書式は <provider>/<model> <effort>。model が空なら inherit、provider が空で model があれば inherit/<model>、effort が空なら付けない。保存値ではなく、その起動で替えたエフォートのあとの値を使う。サブエージェントが自分で書いたモデルは使わない。
- 理由: 最終報告のモデル行と同じ規則にすれば、一言と報告が食い違わない。
- 影響: 書式規則の記述が SKILL.md の複数箇所とホスト正本に分かれる。委譲の一言の節には inherit/<model> の細則が欠けたまま残った（未解決 low）。

## ADR-006 値の取り方はホスト正本にだけ書き、pi は既存の dispatch.sh --dry-run を使う

- id: ADR-006
- status: accepted
- source: 委譲時にモデルを伝える D-004
- 背景: ホストごとに値の取り方が違う。SKILL.md にはホスト差分を書かない規則がある。
- 決定: shared/hosts.md の「サブエージェントのモデル表示」に「委譲の一言」小節を置く。pi は起動前に同じ引数・同じ前置の環境変数で dispatch.sh --dry-run を1回実行し、provider= / model= / thinking= から作る。Cursor / Claude Code は Task / Agent に渡す model slug（エフォート替え後）を使い、省略時は inherit、effort は付けない。
- 理由: dry-run はサブエージェントを起動せず、stderr の行も状態ファイルも作らないので、既存スクリプトを変えずに実際の値が取れる。dispatch.sh に label= 行を足す案は既存スクリプトの変更になるため却下した。
- 影響: スクリプトは無変更。SKILL.md はホスト語を増やさず、既存のホスト差分検査を通る。dry-run がサブエージェントを起動しないことは fake pi を置いた統合テストで検査する。

