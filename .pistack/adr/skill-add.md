---
genre: "スキルの追加"
slug: "skill-add"
---

# スキルの追加

## ADR-001 スキルを追加する手順は README に置かず、この決定に残す

- id: ADR-001
- status: accepted
- 背景: README の「スキルを追加する」は、SKILL.md の形、scripts と test の置き方、link.sh 後の確認、README のスキル一覧への追記、verify.sh による確認という5項目の寄稿手順である。セッションの流れのあとにあり、ライセンスの前にある。この手順は README の節として置く内容ではなく、ADR に残す内容である。
- 決定: README から「スキルを追加する」節を削除する。置き換えの文も、ADR へのポインタも README に置かない。手順の所在はこの決定である。手順は次のとおり。
  
  1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
  2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す。テストの置き方は次のとおり（`./scripts/verify.sh` で機械検証する）。
     - 回帰テストは `test/<skill-name>/test-*.sh` に置き、`skills/` には含めない
     - `test/<skill-name>/` の名前は `skills/` のディレクトリ名と一致させる
     - リポジトリ全体のテストだけは予約名 `test/tooling/`（対応する `skills/tooling` は不要）
     - 実行対象は各ディレクトリ直下の `test-*.sh` のみ
     - fixtures は Markdown 等に留め、`test/` 配下に `test-*.sh` 以外の `.sh` や symlink（ファイル・ディレクトリとも）を置かない
     - 上記に違反すると `verify.sh` が FAIL する
  3. `./scripts/link.sh` のあと、Pi は `/reload` して `/skill:<skill-name>` で確認する。Cursor は `/<skill-name>`、Claude Code は `/skill-<skill-name>` で確認する
  4. この README のスキル一覧に追記
  5. `./scripts/verify.sh` で README 一覧・ignore・相対リンク・`test/` 内テストを確認（外部 URL は `--links`。週次は CI `verify-links`）
- 理由: README の節としては不要であり、ADR として文書化しておく内容だからである。節を消すときに手順の中身を落とすと、スキルを追加するときの契約が残らない。README に置き換えやポインタを置くと、節を削る依頼に合わない。
- 影響: README の見出しから「スキルを追加する」が消える。その見出しを期待する doc テストの期待も一緒に直す。他の README 節、スキルの実行時の振る舞い、link.sh、verify.sh の検査規則は変えない。

## ADR-002 README の英語版を同期する規則は README に書かず、この決定に残す

- id: ADR-002
- status: accepted
- source: readme英語版 D-001
- 背景: リポジトリ直下に英語版 README.en.md を置き、日本語版 README.md と並べて保守することになった。README.md を変えたとき英語版が遅れないよう、同期の規則をどこに書くかを決める必要があった。候補は README 自体、README に書いた上で見出し構成の検査を足す、担保しない、docs/adr、AGENTS.md の新設だった。
- 決定: 同期規則は「README.md を変えるときは、同じ変更で README.en.md も更新する」とする。この規則は外部向けの README.md / README.en.md には書かず、内部文書である .pistack/adr の ADR に残す。.pistack/adr への反映は RETRO から ichy-adr が行い、実装のサブエージェントは .pistack/adr を直接編集しない。
- 理由: 同期規則は保守者向けの内部の取り決めであり、外部の利用者が読む README に置く内容ではない（ユーザの指摘）。前例として、ADR-001 はスキル追加の寄稿手順を README から外して ADR に残しており、同じ扱いに揃える。
- 影響: README.md / README.en.md の本文に同期規則の文は入らない。ADR-001 の手順4「この README のスキル一覧に追記」は、README.md と README.en.md の両方のスキル一覧への追記を対象にする（英語版のスキル節の見出しは `## Skills`）。英語版の同期は規則と verify.sh のスキル一覧・相対リンク検査で担保し、両版の見出し構成の一致は機械検査しない。

## ADR-003 ユーザースキルディレクトリへリンクするスキルは入口の2つに限り、内部スキルは配布しない

- id: ADR-003
- status: superseded
- superseded-by: ADR-008
- source: 内部スキルをスラッシュ候補に出さない D-001
- 背景: `scripts/link.sh` が内部スキル7つも pi / Cursor / Claude Code のユーザースキルディレクトリへリンクしており、`/ichy-` のスラッシュ候補に直接の入口でない内部スキルが並んでいた。入口は `ichy-mode` と `ichy-setup` に一本化済みだった。
- 決定: スキルリンクの対象を `ichy-mode` と `ichy-setup` だけにし、内部スキルへは新しい symlink を作らない。3ホストで規則を同じにする。
- 理由: ASK で「2スキルを残す」「配布リンクを外して内部専用にする」が確定した。pi にスキル単位で候補を隠す設定が無く、Cursor / Claude Code でも同様の除外ができないため、リンク自体を外すのが3ホスト共通で一貫した方法である。
- 影響: サブエージェントはユーザースキルディレクトリ経由で内部スキルを読めなくなるので、親から渡すリポジトリ内の SKILL.md 絶対パスで読む契約を維持する必要がある。スキルを追加する手順（skill-add ADR-001）の link.sh 後のスラッシュ確認は、リンクされる入口スキル（ichy-mode / ichy-setup）に限られる。内部スキルは配布リンクされず、サブエージェントがリポジトリ内の SKILL.md を絶対パスで読む。

## ADR-004 旧 link.sh が作った内部スキルの symlink は、リポジトリ所有のものだけ link.sh と --unlink で掃除する

- id: ADR-004
- status: accepted
- source: 内部スキルをスラッシュ候補に出さない D-002
- 背景: 既存環境では旧版が作った内部スキルの symlink が残り、リンク対象を絞るだけでは候補から内部スキルが消えない。手動削除を求めると古い候補が残り続ける。
- 決定: 3つのユーザースキルディレクトリの内部スキル名のパスのうち、リンク先をリンクの置かれたディレクトリ基準で字句的に絶対パスへ正規化した値が `<repo-root>/skills/<name>`（`<repo-root>` は実パス）と一致する symlink だけを削除対象にする。実体や別ターゲットの symlink は変更せず、通常実行と `--dry-run` は `skip: <path>` を出して exit 1（無変更）、`--unlink` は残して exit 0 にする。`--dry-run` は削除を `would unlink` で予告するだけにする。リンク先の実在は問わない。
- 理由: リンク先文字列の末尾だけで判定すると他リポジトリや別ツールのスキルを誤削除しうる。既存の `link_one` の衝突契約（`skip:` + exit 1、unlink は黙って残す、dry-run は無変更）に合わせると実装もテストも共有できる。
- 影響: `repo_root` は `pwd -P` 相当の実パスにする必要がある。再実行しても2スキルだけが残る冪等性を保つ。

## ADR-005 README のスキル一覧には直接の入口だけを載せ、verify.sh もそれだけを突き合わせる

- id: ADR-005
- status: accepted
- source: readme-から内部スキルの説明を外す D-001
- 背景: 内部スキル7つは配布とスラッシュ候補から外したのに、README のスキル一覧には説明の節が残っていた。verify.sh が skills/ 直下の全ディレクトリと一覧の `###` 見出しの一致を求めていたので、節を消すと検査が落ちる状態だった。
- 決定: README.md と README.en.md のスキル一覧には、直接の入口（ichy-autonomous / ichy-mode / ichy-setup）だけを載せ、内部スキルの節も名前も書かない。verify.sh は、SKILL.md の description に `not a direct entry point` と書いたスキルを内部スキルとみなし、入口の載せ忘れと内部スキルの記載のどちらも FAIL にする。
- 理由: 利用者が呼べないスキルの説明を README に置くと、入口が一本化されたことと食い違う（ユーザの指摘）。入口の名前を verify.sh に直書きする案は、link.sh の一覧と二重になるので採らなかった。印の無いスキルを入口として扱えば、新しいスキルの載せ忘れは検出され続ける。
- 影響: 内部スキルを足すときは README に書かず、description に印を付ける。入口のスキルを足すときは両 README に節を足す。内部スキルが担う依頼の種類と、掃除で消えるファイルは ichy-mode の節に短く書く。README の内部スキルの節を期待していた doc テストは期待を直した。 ADR-001 の手順4と ADR-002 の「スキル一覧への追記」は入口のスキルだけに適用する。verify のジャンルの ADR-014 にある「skills/ 直下との一致」も、入口のスキルとの一致に読み替える。README.en.md を必須とし両版を検査することは変えない。

## ADR-006 応答の言語は配布スキルに書かず、このリポジトリの AGENTS.md にだけ書く

- id: ADR-006
- status: superseded
- superseded-by: ADR-011
- source: クラウド環境で日本語で応答する D-001
- 背景: クラウド環境にはユーザ単位の設定が無く、AGENTS.md にも言語の指定が無かったので、エージェントが英語で応答していた。
- 決定: AGENTS.md に、ユーザへのチャット応答を日本語で行う規則を書く。`skills/`、`agents/`、`hooks/` は変えない。
- 理由: 配布する `ichy-*` スキルは他の言語の利用者も使うので、言語の固定はこのリポジトリの規約に留めるとユーザが決めた。
- 影響: 配布スキルの振る舞いは変わらない。実際に日本語で応答するかはモデルの挙動であり、自動テストでは保証できない。

## ADR-007 利用者向け README のセットアップ節に開発者向けの手順を置かない

- id: ADR-007
- status: accepted
- source: readmeセットアップの開発情報削除 D-001
- 背景: セットアップ節に、`verify.sh` の実行と bash 3.2 対応の手順が、利用者向けの手順と混ざっていた。
- 決定: README.md と README.en.md のセットアップ節から、`verify.sh` の行と bash 3.2 の説明を外す。レイアウト節の `verify.sh` の説明は残す。
- 理由: 利用者がリンクの手順だけで完了できるように、利用者向けの手順と開発の情報を分ける。
- 影響: bash 3.2 の検証が組み込まれていることは、README ではなく CI のワークフローの検査で保証する。

## ADR-008 直接の入口は ichy-mode、ichy-setup、ichy-autonomous の3つにし、入口だけをリンクする

- id: ADR-008
- status: superseded
- superseded-by: ADR-009
- source: ichy-modeを唯一の入口にする D-001 ichy-modeを唯一の入口にする D-002 ichy-modeを唯一の入口にする D-003 フェーズ1-ichy-durable最小構成 D-006
- 背景: 内部スキルの description と README に直接起動のトリガーが残り、`ichy-mode` 以外の入口を選べた。ADR-003 はリンクする入口を2つとしていたが、夜間実行の queue を作る `ichy-autonomous` が加わった。
- 決定: 依頼の入口は `ichy-mode`、設定の入口は `ichy-setup`、夜間実行の準備の入口は `ichy-autonomous` とし、この3つだけを3ホストのスキルディレクトリへリンクする。ほかは内部スキルとし、description に起動のトリガーを書かず、直接の入口ではないと書く。外したトリガー語は `ichy-mode` の description に集約する。入口の方針は各 SKILL.md と README に書き、`shared/hosts.md` には書かない。
- 理由: トリガーが残ると別の入口が選ばれる。語がどの description にも無いと、従来の言い方の依頼でスキルが選ばれない。`shared/hosts.md` はホスト差分の正本であり、入口の方針はホストに依存しない。`ichy-autonomous` の配布先を3ホストとすることはユーザが選んだ。
- 影響: `ichy-ask` は単独の質問を受け付けない。`ichy-ask` の4語と「指摘を全部片付けて」は、廃止した語なので `ichy-mode` に戻さない。`test/tooling/test-entry-points.sh` が語と入口を検査する。内部スキルは、親が渡す SKILL.md の絶対パスで読む。

## ADR-009 配布する入口スキルを ichy-mode と ichy-setup の2つにし、ichy-autonomous は ichy-durable が --skill で読み込む内部スキルにする

- id: ADR-009
- status: accepted
- source: ichy-autonomous-を内部スキルにする D-002
- 背景: `ichy-autonomous` は3ホストのユーザースキルディレクトリへ配布する直接の入口だったが、ユーザが直接呼ぶ場面は無かった。queue が無いとき、`ichy-durable` は `pi "/skill:ichy-autonomous"` を起動していた。
- 決定: `scripts/link.sh` の配布対象を `ichy-mode` と `ichy-setup` だけにする。対話起動は `pi --skill <repo>/skills/ichy-autonomous "/skill:ichy-autonomous"` にする。
- 理由: ユーザが直接呼ぶ場面が無い。起動は、タスク実行のループが `ichy-mode` を `--skill` で読むのと同じ形にできる。
- 影響: 旧版の symlink は、既存の掃除の仕組みにより `scripts/link.sh` の通常実行か `--unlink` で外れる。`skills/ichy-autonomous/scripts/` のパス、queue・待機・退避のロジックは変えていない。

## ADR-010 旧サブエージェント定義のリンクは自リポジトリを指すものだけ外し、ほかは残しても失敗にしない

- id: ADR-010
- status: accepted
- source: cursor-でワーカーを候補に出さない D-002
- 背景: 旧版の `link.sh` が Cursor と Claude Code の agents ディレクトリに作った5件のリンクが残る。内部スキルの掃除（ADR-004）と同じ契約だと、同じ名前の実体や別の場所を指すリンクがあるとき exit 1 になる。
- 決定: リンク先が `<repo>/agents/<name>.md` のものだけを外す。実体と別の場所を指すリンクは残し、通常実行と `--dry-run` は `skip:` を出すだけで終了コードを変えない。内部スキルの掃除の衝突時 exit 1（ADR-004）は変えない。
- 理由: その位置にはもう何も配布しないので、残っても配布の妨げにならない。失敗にすると、リポジトリを移動した環境などで手で消すまで `link.sh` が失敗し続け、後続の処理が止まる。
- 影響: 別の場所を指す旧リンクが残る環境では、リンク先が実在する限り候補にも残る。`skip:` の行で場所が分かる。

## ADR-011 応答の言語は models.conf の pistack.language に従い、配布スキルにも言語の規則と英語版を置く

- id: ADR-011
- status: accepted
- source: models.conf-のプロンプト言語設定 D-001 D-003
- 背景: ADR-006 は応答の言語を配布スキルに書かず、このリポジトリの AGENTS.md にだけ書くと決めた。その後、プロンプト・スキル本文・レポート・ユーザ応答を ja / en で切り替える言語設定を models.conf に追加した。
- 決定: 言語は models.conf の pistack.language に従い、配布スキルにも言語選択の規則を持たせ、英語版 SKILL.en.md / HOSTS.en.md を用意する。AGENTS.md にも設定に従うことを書く。
- 理由: 英語で作業する利用者がスキル本文・プロンプト・レポート・応答を切り替えられるようにするため。配布スキルにも規則を置かないと、サブエージェントと PdM が同じ言語解決を共有できない。
- 影響: 配布スキル（ichy-mode / ichy-setup）と shared/hosts.md に言語解決の規則が入り、英語版ファイルが増える。AGENTS.md の応答言語の記述は設定に従う形に広がる。

