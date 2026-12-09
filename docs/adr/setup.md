---
genre: "ichy-setup のホスト別設定"
slug: "setup"
---

# ichy-setup のホスト別設定

## ADR-001 他ホストの slug フラグは exit 2 で拒否する

- id: ADR-001
- status: accepted
- source: ichy-setup-cross-host-write D-001
- 背景: `set <role> --cursor-model S` は、検出ホストに関係なく `[cursor]` へ書き、note を stderr に出すだけで exit 0 だった。SKILL.md と HOSTS.md に明記された意図的な仕様だったが、利用者は誤動作と見ていた。
- 決定: note を出して書き込む挙動をやめ、exit 2 で拒否する。stderr は `--host <そのホスト>` を付けるか、そのホスト上で設定するよう促す。`--cursor-model` / `--claude-model` の両方が対象。書き込み・読み込みより前に判定し、設定ファイルは作られも変更もされない。
- 理由: 書いた値が現在のホストでは読まれない。成功に見える書き込みは混乱を作る。
- 影響: 設定ファイルの受理条件は、slug のセクションと同じホストを `--host` で明示したときだけ書ける、である。

## ADR-002 既存の他ホストの slug 設定は残す

- id: ADR-002
- status: accepted
- source: ichy-setup-cross-host-write D-002
- 背景: 拒否規則に変えても、既に書かれた他ホストの値は残る。Cursor 上では有効な設定である。
- 決定: 既存値を消さない。移行処理は書かない。`init` / `unset` の挙動も変えない。
- 理由: 拒否は今後の書き込みを止める規則であり、既存の有効な設定を破壊しない。
- 影響: 例として `[cursor] implementer_cursor_model` は残る。

## ADR-003 テストは exit 2 の拒否だけを足し、--host 明示の通過ケースは足さない

- id: ADR-003
- status: accepted
- source: ichy-setup-cross-host-write D-003
- 背景: 拒否に変えると、note を固定していた既存テスト4件が成立しなくなる。
- 決定: 既存の note テストを拒否テストに置き換える。`--host` 明示の通過ケースは新規テストとして足さない。通過経路は既存の `--host` 付き呼び出しが踏む。
- 理由: 追加の通過 assert は決定の範囲外の固定を増やす。
- 影響: 実装者がついでに足した通過 assert はレビューで削除された。テストの追加範囲は ASK の回答で決める。

## ADR-004 受理条件は slug フラグのセクションと選択したホストの一致

- id: ADR-004
- status: accepted
- source: ichy-setup-cross-host-write D-004
- 背景: HOSTS.md は `--host <書き込み先>` を明示すれば書けると書いていたが、実装はフラグのセクションと `--host` が一致するときだけ通す。`--host pi` と `--cursor-model` は exit 2。
- 決定: 文言を、slug のセクションと同じホストを `--host` で明示したときだけ書ける（例: `--host cursor` と `--cursor-model`）。`--host` が別ホストなら exit 2、に直す。判定の言い方も検出ホストではなく、選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）にする。
- 理由: README は正確に書いており、正本の HOSTS.md と食い違っていた。読む人が受理条件を誤解する。
- 影響: 文言のみ。挙動は変えない。`test-hosts-doc.sh` は見出しと信号だけを見るので、テスト追加はしない。

## ADR-005 汎用ロール staff を新設し、cleanup を staff に移す

- id: ADR-005
- status: accepted
- source: cleanup用staffロール追加 D-001
- 背景: ロールは pdm / implementer / reviewer / techlead の4つで、review と cleanup が同じ reviewer に同居していた。cleanup だけ安いモデルに落とせない。
- 決定: staff を汎用ロールとして足し、ステップ対応を cleanup から staff へ変える。review は reviewer のまま。cleanup 専用ロール（名前も cleanup）は採らない。将来は軽い retro や軽い fix も載せ得る。
- 理由: 専用名にすると住人が1つのときに名が狭すぎ、あとから汎用化するときに設定キーと docs を二度直すことになる。
- 影響: ROLES、ステップからロールへの対応、dispatch.sh、quota-fallback.sh の --role、shared/hosts.md のステップ表とモデル解決・利用上限の節、ichy-mode のロール対応、ichy-setup の表と質問順に staff が入る。既存4ロールの設定キーと解決順は変えない。

## ADR-006 staff の入居条件は判断の所在であり、作業の軽重ではない

- id: ADR-006
- status: accepted
- source: cleanup用staffロール追加 D-002
- 背景: 汎用ロールの境界を決めないと、将来 fix や retro を staff に載せるかで判断が割れる。
- 決定: 入居条件を「判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ」の1行として ichy-setup に書く。作業の重さ（不可逆かどうか）は条件にしない。
- 理由: cleanup は不可逆削除と削除コミットを行うので「軽い作業」ではない。それでも安いモデルに載せられるのは、削除可否の判断が cleanup-reviews.sh に集約されていて、モデル側の仕事が出力の読み取りと報告だけだからである。
- 影響: ロールの選び方が「作業の軽重」ではなく「判断の所在」で説明できるようになる。重い判断をモデルに残す作業は staff に載せない。

## ADR-007 ロールを足すときはモデル値も同時に決め、実投入は PdM に任せる

- id: ADR-007
- status: accepted
- source: cleanup用staffロール追加 D-003
- 背景: ロールを足しても値が未設定なら親を継承したままになり、安いモデルに落とす目的が果たせない。
- 決定: ロール定義だけでなく、staff の provider / model / thinking と Cursor / Claude の slug も設定する。ただし実ファイル models.conf への投入は PdM の ichy-models.sh set に任せ、実装の差分には含めない。
- 理由: 設定値はユーザしか決められず、実装の受け入れ基準（テスト）とは別の作業だから。
- 影響: pi は commandcode/deepseek/deepseek-v4.1-flash と thinking medium、cursor は composer-2.5-fast、claude は haiku。staff_fallback も reviewer_fallback とは別に持つ。

## ADR-008 難易度選択のプールを持てるのは子の4ロールで、pdm は外す

- id: ADR-008
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-002
- 背景: プールを持てるロールの範囲で、ichy-setup の質問と PdM の選択規則の範囲が変わる。
- 決定: 子の4ロール（implementer / reviewer / techlead / staff）だけがプールを持てる。pdm に `--pool` / `--cursor-pool` / `--claude-pool` を書くと（空文字でも）exit 2 で拒否する。ichy-setup でも pdm は単一選択にする。
- 理由: pdm は実行中に自分のモデルを替えられないため。
- 影響: ichy-setup の手順で、プールを空にする操作を pdm に対して実行しない旨を明記する。

## ADR-009 Claude Code のプールは難易度選択にだけ使い、arena は起動しないまま

- id: ADR-009
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-003
- 背景: judge は親と別（pi は provider、Cursor は vendor）という決定があり、Claude Code のモデルはすべて Anthropic である。
- 決定: Claude Code の arena は起動しない（exit 3 のまま）。pi と Cursor の judge の選び方と、arena の候補がプールの先頭3件であることも変えない。
- 理由: ユーザがベンダー（作った会社）とプロバイダ（呼び出し窓口）の違いを確認したうえで、別ベンダーの judge が取れない Claude Code では起動しないままにすると確定した。
- 影響: arena 系の挙動とテストは変更なし。

## ADR-010 Claude Code のプールは claude_pool として cursor_pool と対称に作る

- id: ADR-010
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-004
- 背景: `[claude]` には単一の `claude_model` しか無かった。
- 決定: `[claude]` に `<role>_claude_pool=<slug>,...` を足し、命名・フラグ・検証・unset・show を `cursor_pool` と対称にする。プールのフラグは検出ホストに関係なく書ける（拒否しない）。
- 理由: 対称にすれば既存の読み書きと検証を流用できる。`--cursor-pool` が全ホストで書けるので、`--claude-pool` も揃える。
- 影響: `unset` と `validate` は `cursor_pool` も扱うようになった（従来は見なかった）。

## ADR-011 プールがあるロールの単一値フィールドは、プールの先頭を返す

- id: ADR-011
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-005
- 背景: 一次（既定）のモデルをどこに置くかの選択があった。別の `*_primary` キーを作る案もあった。
- 決定: `get <role> claude_model` / `cursor_model` はプールがあればその先頭、無ければ単一値を返す。pi は既存どおりプールの先頭から provider / model / thinking が決まる。
- 理由: ichy-setup の「2件以上ならプール、1件なら単一値」という回答と、pi の既存規則に合わせるため。
- 影響: プールが残っていると単一値や親継承の書き込みが効かないので、1件選択や親継承のときは同じロールのプールを空にする手順を ichy-setup に置いた（pdm を除く）。graft が参照する `cursor_model` もプールの先頭になる。

## ADR-012 ichy-setup はロールごとの1問で候補を複数選べるようにする

- id: ADR-012
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-006
- 背景: 単一値とプールを別の質問にするか、同じ質問にするかの選択があった。
- 決定: 1問で複数選択を許し、2件以上ならプール、1件なら単一値として書く（そのロールのプールは空にする）。pdm は単一選択。
- 理由: ユーザが同じ質問で聞く形を確定で選んだ。
- 影響: 親継承は `--inherit` とプールを空にする指定を別の実行に分ける（pi では `--inherit` と `--pool` を1回に併記できないため）。

## ADR-013 launch の既定ホストを検出したホストにする

- id: ADR-013
- status: accepted
- source: 難易度でプールからモデルを選ぶ D-007
- 背景: `launch <role>` の既定ホストが pi に固定されており、Claude Code 上でも `pi --provider ...` を返していた。
- 決定: `--host` 省略時は検出したホストで出力する。Claude Code では `claude-model: <slug>`（未設定なら `inherit`）を出す。
- 理由: Claude Code 上で誤った起動行が出るのを直すため。
- 影響: 既定ホストに依存していた既存テストは、ホストを pi に固定する export を足して挙動を保った。

## ADR-014 models.conf のモデル候補はロールごとのプール `<role>_pool` に統一し、一次モデルは先頭エントリで決める

- id: ADR-014
- status: accepted
- source: fixの収束 D-004
- 背景: 第2段の並列実行に向けて、ロールごとに provider＋model＋effort を複数持てる設定が要る。当初は arena 専用の行を足す案だったが、ロールごとのプールと重なった。
- 決定: `[pi]` に `<role>_pool=<provider>/<model>[@<effort>], ...` を置ける（`inherit` 不可、effort は既存の段）。プールがあるロールは先頭エントリが provider / model / thinking を決め、無いロールは従来の単一値を使う。arena 専用のキーは作らない。既存の単一値は読み続け、自動変換しない。
- 理由: ロールごとのプールに統一すると models.conf が素直になる。単一値と pool を相互に書き換える案は二重管理になるため却下した。単一値の自動変換は利用者の設定を書き換えるため却下した。
- 影響: `ichy-models.sh` に `set --pool` / `get pool` / `unset` / `show` / `validate` / `set --check` の対応が入った。`dispatch.sh` は `ichy-models.sh get` の結果を使うためロジックは据え置き。単一値だけの設定の出力は変更前と同じ（後方互換）。旧版の読み手は pool を無視する。`set` の `updated` 行は provider / model / effort に一次値を出さない（`pool=` の併記で読めるとして現状維持）。

