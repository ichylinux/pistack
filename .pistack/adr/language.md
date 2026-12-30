---
genre: "言語設定"
slug: "language"
---

# 言語設定

## ADR-001 プロンプトと応答の言語は models.conf の [pistack] language（ja/en、既定 ja）で切り替える

- id: ADR-001
- status: accepted
- source: models.conf-のプロンプト言語設定 D-001
- 背景: pistack のスキル本文・プロンプト・レポート・ユーザ応答が日本語に固定されており、英語で作業したい利用者が切り替えられなかった。models.conf は v2（git config 形式）で、[pistack] にバージョンだけを持つ状態だった。
- 決定: pistack.language を [pistack] に1キーで持ち、値は ja / en の2値、未設定時の実効値は ja とする。ホストごとのセクションには分けない。
- 理由: プロンプトの言語は実行ホストに依存しないため1キーで足りる。値を2値に限定すると検証が単純で、既存のコマンド体系（get / set / show / validate）に素直に載る。
- 影響: ichy-models.sh の get language / set --language / show / validate とヘッダコメント、ichy-setup の案内、AGENTS.md / README の記述が増える。未設定時は既存の出力・プロンプトを変えない。

## ADR-002 言語切替はスキル本文を言語別ファイル SKILL.<lang>.md / HOSTS.<lang>.md で選び、無ければ日本語版にフォールバックする

- id: ADR-002
- status: accepted
- source: models.conf-のプロンプト言語設定 D-002
- 背景: 切り替え対象をどこまでにするかで実装範囲が変わり、スキル本文の他言語版の持ち方も未決だった。
- 決定: サブエージェントへのプロンプト、スキル本文、サブエージェントが書くレポート・要約・ASK、PdM のユーザ向け応答をすべて対象にする。スキル本文は言語別ファイル（SKILL.en.md / HOSTS.en.md）を用意し、設定言語のものを渡す。実在する全スキルと shared/hosts.md の英語版を作り、無いファイルは日本語版にフォールバックする。
- 理由: 本文を翻訳して渡す方式は、日本語本文に「設定言語で書け」と指示する案より振る舞いが明確で、スキルの手順自体も翻訳できる。フォールバックにより未翻訳スキルが追加されても起動を壊さない。
- 影響: 全スキルの SKILL.en.md、shared/hosts.en.md、各スキルの HOSTS.en.md symlink が増える。dispatch.sh と arena.sh が言語に応じて読むファイルとプロンプトを切り替える。選択規則は shared/hosts.md に定義する。

## ADR-003 言語は ichy-models.sh get language が en のときだけ en、それ以外は ja に解決する

- id: ADR-003
- status: accepted
- source: models.conf-のプロンプト言語設定 D-003
- 背景: スキル・スクリプト・PdM の複数箇所で言語を判断すると、設定不備やスクリプト不在時に挙動がばらつく。
- 決定: ichy-models.sh get language の出力が en のときだけ en とし、ja・空出力・非0終了・スクリプト不在はすべて ja に丸める。PdM はセッション開始時に1回だけ解決し、en なら自分も SKILL.en.md / HOSTS.en.md を読み直して従う。
- 理由: 解決規則を1コマンドに集約すると、全経路で同じ結果になり、設定破損時も安全側（既存の日本語）に倒れる。PdM は日本語版から起動されるため、英語版を読む切り替えを日本語版に置く必要がある。
- 影響: shared/hosts.md / hosts.en.md、dispatch.sh、arena.sh、ichy-mode スキルの規則追記に波及する。言語用の環境変数や上書きは追加しない。

## ADR-004 レポート骨格テンプレートとスクリプトのメッセージ・hook・extension は日本語のまま維持する

- id: ADR-004
- status: accepted
- source: models.conf-のプロンプト言語設定 D-004
- 背景: 対象を広げるとスクリプト群・テンプレート・周辺ツールの翻訳が必要になり、変更が大きくなる。
- 決定: new-*-file.sh が作る骨格、スクリプトの stderr、PdM 向け出力、bin/ / hooks/ / extensions/ は翻訳せず、骨格内の本文だけを設定言語で書く。ADR の翻訳設定とは統合しない。
- 理由: 確定した切り替え対象の範囲に含まれず、既存テストや利用者の手順を広く壊すリスクを避けるため。
- 影響: 英語設定でもレポートの見出し枠は日本語のまま残る。翻訳対象は4分類の文面に限定される。

## ADR-005 重複した pistack.language は全値を検査し、書き込みは --replace-all / --unset-all で正規化する

- id: ADR-005
- status: accepted
- source: models.conf-のプロンプト言語設定 D-005
- 背景: git config は同じキーに複数値を持てる。手編集やマージで language が重複すると、git config key value と --unset は失敗し、最後の1値だけを見る実装は不正値を隠した。
- 決定: get / validate / show は pistack.language の全値を検査し、不正値が1つでもあればその値と不正である旨を出す。set --language は --replace-all、set --language "" は --unset-all を使い、exit 5 はキーが存在しない場合のみ許容する。
- 理由: 重複状態でも管理コマンドで正規化でき、表示（show）と実効値（get / dispatch）の食い違いを防げる。
- 影響: ichy-models.sh の言語読み書きと検証、test-ichy-models.sh の重複ケースに波及する。一覧系フィールドの扱いは変えない。

## ADR-006 arena の英語版タスクは日本語版と同じ 判断: / なし 形式を使い、タイトル hook は SKILL.en.md も認識する

- id: ADR-006
- status: accepted
- source: models.conf-のプロンプト言語設定 D-006
- 背景: 英語版ワーカーは 判断: 行を判断の合図として読む。英語版 arena が独自に Judgement: none を出すと、ASK の回答が適用されず停止・誤実装になる。またタイトル hook は起動プロンプト先頭の Read <path> からスキル名を読むため、SKILL.en.md を認識しないとタイトル表示が壊れる。
- 決定: arena の英語分岐の candidate / graft task も - 判断: <値|なし> を出力し、hook の CHILD_PROMPT と skillFromReadPath は SKILL.md / SKILL.en.md の両方を受け付ける。文書中の「ワーカーは SKILL.md」という無条件記述も選択規則に合わせて更新する。
- 理由: 言語設定はファイル名・プロンプト形式・パス参照の複数箇所にまたがるため、1箇所でも日本語版前提が残ると英語設定の経路が壊れる。
- 影響: arena.sh、hooks/pistack-title.mjs、SKILL.md / SKILL.en.md、shared/hosts.md / hosts.en.md と各テストに波及する。

