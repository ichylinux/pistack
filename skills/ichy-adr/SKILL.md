---
name: ichy-adr
description: Distill RETRO decisions into canonical ADRs under .pistack/adr — one file per genre, rewritten in place, with an index of genre, status, and path. Only decisions that are both clear and cross-cutting become ADRs; local implementation choices stay in the RETRO and vanish with it. When a later decision overturns an earlier one, append a new ADR and mark the old one superseded by default; rewrite in place only for corrections. When the project config names a canonical language, a translation language, and a translation directory, translate only genre files whose canonical bytes changed and refresh that directory's index. Before a RETRO is deleted, the unfinished work in its handoff notes (次回への申し送り) is saved as task memos, one in-progress ASK per piece of work. A RETRO is deleted once it has been evaluated. Internal skill run inline by ichy-mode; it is not a direct entry point.
---

# ichy-adr

RETRO の決定を、将来参照する ADR にまとめ上げる。保存先は `.pistack/adr`。1ジャンル1ファイルに複数の ADR を置く。1つの RETRO が複数のジャンルに触れてよく、複数の RETRO が同じジャンルに触れてよい。

**ADR は累積するだけでは価値を失う。** 全件が `accepted` で並ぶ索引は「今の規範」を読めない。だから書く基準を絞り（横断的で後戻りの大きい決定だけ）、覆したものは消さずに `superseded` にする。索引の状態列を `accepted` で辿れば現行の規範だけが残る。

ホスト差分（呼び出し記法、サブエージェントの起動方法、モデル解決、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

このスキルは `ichy-mode` がインラインで実行する内部スキルであり、直接実行の入口ではない。

## 原則

- **ADR の置き場所は `.pistack/adr`。** 索引は `.pistack/adr/README.md`。スクリプトがジャンル、ADR、見出し、状態、所在を自動更新する。ADR 列は、その ADR の見出しアンカーへの Markdown リンクである。所在列は相対パスのままである。手で編集しない。
- **ジャンル名は既存を最優先で再利用する。** 新しいジャンルは最後の手段で、スクリプトには `--new-genre` を渡す。既存ジャンルへの追記に `--new-genre` は渡さない。
- **同じ規範を覆したら、新しい ADR を足して古いものを superseded にする。** 新 ADR に `--supersedes <旧 id>` を渡すと、旧 ADR の `- status:` が `superseded` になり、`- superseded-by: <新 id>` が付く。インプレース（同じ id の書き換え）は、誤記・訳語の修正・影響の補足だけに使う。判断が変わったらインプレースを使わない。
- **`--supersedes` は同じファイル内に限る。** 分割ジャンルの別 part にある id は `adr is in another part` で失敗する。
- **経緯は、二転三転が判断材料になるときだけ残す。** 残すときは `--history`。`--history` は `### 経緯` の全文置換である。過去の経緯も残すときは、既存の経緯を含めて渡す。後の書き換えで経緯フラグを省くと、既存の `### 経緯` は残る。消すときだけ `--clear-history`。
- **分割に閾値は設けない。** 1ファイルでは決定の単位が追えなくなったと実行時に判断したときだけ `split-genre.sh` を呼ぶ。スクリプトは件数や行数では分割しない。
- **明確な決定だけを書く。** 背景と理由が「なぜその対応をしたか」を説明している決定だけを ADR にする。背景か理由が空の決定、理由が決定の言い換えだけの決定は書かない。
- **横断的で後戻りの大きい決定だけを ADR にする。** 書く基準は `明確` かつ `横断`（手順の判定）であること。
- **局所の決定は ADR にしない。** 1関数・1テスト・1フィクスチャの値、作業順、コミットメッセージで足りる内容は `局所` と判定し、ADR に書かず `--skipped` に渡す。RETRO ごと消える。
- **根拠の無い決定を足さない。** RETRO の背景、決定、理由、影響を超えて補完しない。`明確` な決定でも、書けない項目は空のまま渡す。
- **消えるファイルを参照しない。** `--source` はパスにしない。RETRO の slug と `D-###` を空白区切りで書く。`source must not be a path` はスラッシュを拒否する。
- **評価の終わった RETRO は消す。** 明確が0件で丸ごと見送った RETRO も消す。評価が終わっていない RETRO は消さない。
- **未対応の作業は、RETRO を消す前にタスクメモへ移す。** 申し送りを全 RETRO から集めて分類し、作業ごとに1つの ASK を作る。ユーザに確認せず、移した項目と捨てた項目を報告する。
- **設定が無いときは ADR だけを更新する。** 翻訳版は作らず、ADR の索引に翻訳版へのリンクも足さない。
- **設定があるときは、記録と違うジャンルファイルだけを訳す。** 原本の sha256 が `<repo>/.pistack/adr-translation.state` と一致し、翻訳版の同名ファイルがあるものは訳さない。全ファイルを毎回訳さない。翻訳版の冒頭にも末尾にも、原本の注記は付けない。
- **実行の最後に、その実行で変更したパスだけを1コミットにする。** commit-mode（`none` / `resolved` / `pr`）にかかわらず常に行う（手順10）。対象は、その実行で更新・作成した `.pistack/adr` 配下（索引・ジャンル・part）、設定があるときの翻訳版ディレクトリの更新ファイルと翻訳状態ファイル（`.pistack/adr-translation.state`、この実行で更新したとき）、削除した `.pistack/retrospecives/` の RETRO、作成・更新したタスクメモ（`.pistack/sessions/` の ASK）、この実行で消す RETRO の申し送りを持つタスクメモのうち、未コミットのもの（前の実行で作ったものを含む）である。`pr` のときだけ、手順7のタスクメモと手順10のコミットを作業ブランチへプッシュし、作業ブランチのプルリクエストが無ければ作る。`resolved` と `none` ではプッシュせず、プルリクエストも作らない。

## 入力

- RETRO。既定は `<cwd>/.pistack/retrospecives/` の `YYYY-MM-DD-<slug>-RETRO.md`。パスを渡されたときはそのファイルだけ。
- ADR ディレクトリ。既定は `<cwd>/.pistack/adr`。テストや試し書きは、このパスを一時ディレクトリにする。
- 判断があるときの ASK。回答はジャンルの再利用、インプレース、経緯、分割のしかたに既に反映されている。聞き直さない。

## 手順

1. **材料を列挙する**
   - RETRO のパスを渡されたときも `list-genres.sh` を実行する。パスの有無にかかわらず、手順3の前に既存ジャンルを列挙する。
   ```bash
   bash <skill-dir>/scripts/list-genres.sh --docs <cwd>/.pistack/adr
   ```
   - RETRO のパスを渡されたときは、`list-retros.sh` を呼ばない。そのパスだけを手順2の `parse-retro.sh` に渡す。他の RETRO は処理しない。
   - パスが無いときは、次で RETRO の全件を列挙する。
   ```bash
   bash <skill-dir>/scripts/list-retros.sh
   ```
   - ADR ディレクトリが無いときはジャンルは0件。ディレクトリは作らない。
   - RETRO が0件なら ADR を作らず、`0 retros` と報告して終わる。
2. **決定を読む**
   ```bash
   bash <skill-dir>/scripts/parse-retro.sh <RETRO>
   ```
   - `## 決定と理由` の `### D-###` だけを読む。各ブロックの背景、決定、理由、影響を使う。
   - 節が無い、id が重複、symlink は失敗。その RETRO を成功として報告しない。
   - 各 `D-###` を、まず `明確` か `不明確` かに分ける。判断は背景と理由の2項目だけを見る。
     - `明確`: 理由が、制約、代替案、観測（テスト・レビュー・仕様・実測）のいずれかに触れて、なぜその対応をしたかを説明している。
     - `不明確`: 背景か理由が空。理由が決定の言い換えだけ。理由が「〜のため」だけで、なぜそうしたかが読めない。学びや影響だけが書かれていて、なぜその決定にしたかが読めない。
   - `明確` の決定を、さらに `横断` か `局所` かに分ける。
     - `横断`: 複数のスクリプト・スキル・ホストに波及する。外部仕様・互換・データの形を決める。後から変えると過去の成果物や利用者の手順が壊れる。代替案を意識的に捨てた。いずれかに当たる。
     - `局所`: 1関数・1テスト・1フィクスチャの値、作業順、その場の文言。コミットメッセージで足りる。
   - ADR に書くのは `明確` かつ `横断` の決定だけである。`不明確` と `局所` は手順4で書かない。原則のとおり補完もしない。
   - `不明確` と `局所` は、手順8で `--skipped` に渡す。ADR に書かない決定があるファイルも、評価が終われば消す。
   - その RETRO の決定がすべて `不明確` または `局所` なら、`apply-adr.sh` を呼ばずに手順7へ進む。丸ごと見送りである。申し送りは、丸ごと見送りの RETRO でも手順7で扱う。
3. **ジャンルを決める**
   - 手順1で列挙した `list-genres.sh` の slug を最優先で再利用する。パスを渡されたときも、その列挙を省かない。意味が既存のどれにも乗らないときだけ新しい slug を作り、`--new-genre` を付ける。
   - 既存が無いのに `--new-genre` を省くと `refusing new genre` で失敗する。既存への `--new-genre` は `genre already exists` で失敗する。
4. **ADR を書く**
   ```bash
   bash <skill-dir>/scripts/apply-adr.sh --docs <cwd>/.pistack/adr \
     --genre <slug> --adr <next | ADR-00N> --heading "<見出し>" \
     --background "<背景>" --decision "<決定>" --reason "<理由>" --impact "<影響>" \
     [--title "<ジャンルの表示名>"] [--status accepted] [--source "<slug> D-00N"] \
     [--history "<経緯>"] [--new-genre] [--part <part>] [--replace] \
     [--supersedes "ADR-001 ADR-002"]
   bash <skill-dir>/scripts/list-genres.sh --docs <cwd>/.pistack/adr --ids <slug>   # ADR-NNN<TAB>見出し<TAB>part（フラットは -）
   ```
   - 渡すのは手順2で `明確` かつ `横断` と判定した決定だけである。`不明確` と `局所` の決定は渡さない。
   - 新しい規範は `--adr next` で書く。番号は手で数えない。スクリプトが、そのジャンルの全 part をまたいだ最大番号の次を `ADR-` と3桁以上で付け、stdout に `adr=ADR-0NN` TAB `<ジャンルファイル>` を出す。同じ規範は既存の id を再利用し、`--replace` を付ける。再利用がインプレース書き換えである。インプレースの対象は `list-genres.sh --ids <slug>` の id と見出しから選ぶ。`--replace` の無い既存 id は `adr already exists` で失敗し、ファイルを変えない。`--replace` で無い id を渡すと `adr not found` で失敗する。
   - 過去の ADR の判断を覆すときは、`--adr next` で新しい id を振り、`--supersedes` に旧 id を渡す。インプレースで判断を差し替えない。
   - `--replace` によるインプレース書き換えは、誤記・訳語の修正・影響の補足だけに使う。既存 id の再利用は、規範そのものを変えない場合に限る。
   - `--supersedes` は同じファイル内の id だけを取る。別 part の id は `adr is in another part`、存在しない id は `superseded adr not in file`、`- status:` の無い節は `superseded adr has no status` で失敗し、何も書かない。`--new-genre` と同時には渡さない。`--adr` と同じ id は渡さない。
   - 同じ `--supersedes` を2回実行しても、`- superseded-by:` は増えない。状態は `superseded` のまま。
   - `--status` を省いた更新は、今の状態を保つ。新規の既定は `accepted`。
   - `--source` を省いた更新は、今の source を保つ。値に `/` を入れない。
   - ファイルとディレクトリが同じ slug で同居しているときは `ambiguous genre path` で止まり、手で解消するまで書かない。`apply-adr.sh` と `split-genre.sh` は書く前に検査し、索引の更新に失敗したときはジャンルファイルも索引も変えない。同居を手で解消したあと、`render-index.sh` を再実行する。
5. **濃さで分ける**
   - 閾値は設けない。分けると判断したときだけ、すべての ADR id を2つ以上の part に一度で割り当てる。
   ```bash
   bash <skill-dir>/scripts/split-genre.sh --docs <cwd>/.pistack/adr --genre <slug> --map <map>
   ```
   - map の1行は `<part> ADR-001 ADR-002`。漏れた id は `unassigned adr` で失敗し、元のファイルは残る。
   - 分けたあとの更新は `--part <part>`。同じ ADR id が別の part にあるときは `adr is in another part` で失敗し、所有している part を更新する。ファイルのままのジャンルに `--part` を渡すと `genre is a file` で失敗する。新しい part の表示名は、兄弟 part の表示名を使う。
   - `--new-genre` と `--part` は同時に渡さない。同時だと失敗し、ファイルは作らない。新規ジャンルはフラットファイルで作り、分割は `split-genre.sh` だけが行う。
   - 分割したジャンルで `--title` を渡すと、全部の part の表示名をその値に揃える。索引のジャンル列もその名前になる。
6. **索引を確認する**
   - `apply-adr.sh` と `split-genre.sh` が `render-index.sh` を呼ぶ。索引だけ直すときは次を実行する。
   ```bash
   bash <skill-dir>/scripts/render-index.sh --docs <cwd>/.pistack/adr
   ```
7. **申し送りをタスクメモへ移す**
   - RETRO を1件も消さないうちに行う。対象は、この実行で消す予定の RETRO（手順8の条件を満たすもの）のすべてである。消さない RETRO の申し送りは、次に評価するときに扱う。
   - プロジェクトルートで、対象の RETRO ごとに項目を列挙する。各行は `H-###` TAB `<その項目を既に持つタスクメモのパス、または ->` TAB `<本文>` である。申し送りの節が無い、雛形のまま、`なし` だけのときは0行で、することは無い。見出しだけの項目も1項目として出る。閉じていないコメントやフェンス、`## 次回への申し送り` と違う書き方の見出しは失敗する。失敗したら、その RETRO は消さず、`未解決` に書く。
   ```bash
   bash <skill-dir>/scripts/parse-handoff.sh <RETRO>
   ```
   - 全 RETRO の項目を集めてから分類する。RETRO ごとに閉じて分類しない。ユーザに確認しない。
     - 移す: 未対応の作業。直っていない不具合、やり残し、足りないテストや検査である。
     - 捨てる: 未確認の検証（実機で見ていない、など）、注意書き、確定事項の記録、解消済みのもの。
   - 解消済みかどうかは、RETRO の文ではなく、現在のコード、テスト、ADR、`git log` で確かめる。確かめられないときは移し、確かめられなかったことを `--state` に書く。
   - 同じ作業は、RETRO をまたいで1つのメモにまとめる。1つの項目に別々の作業が入っているときは、作業ごとにメモを分け、同じ項目を `--source` に渡す。
   - 作る前に、既にある同じ作業を探す。`bash <skill-dir>/../ichy-cleanup/scripts/list-in-progress-asks.sh` の一覧と、`.pistack/sessions/` の SPEC / REVIEW を見る。あれば新しく作らず、相手のファイルも書き換えず、その項目を捨てる側に入れ、理由に相手の題名を書く。`parse-handoff.sh` の2列目にパスがある項目は、前の実行で移してある。そのメモを読み、足りない作業があるときだけ作る。前の実行で作って未コミットのまま残ったメモも、手順10のコミットに含める。
   - 作業1つにつき、次を1回実行する。
   ```bash
   bash <skill-dir>/scripts/new-handoff-memo.sh --title "<作業の題名>" \
     --work "<何をするか。範囲と、終わったと言える状態>" \
     --background "<なぜ残っているか>" \
     --state "<現在のコードで確かめた事実。path:line>" \
     --source <RETRO> <H-001> [--source <RETRO> <H-002> ...]
   ```
   - メモは `status: in-progress` の ASK で、依頼が無いときの ichy-mode の一覧に出る。別のセッションの PdM は、RETRO もこの会話も見られない。メモだけで始められるように書き、RETRO や、消えるセッションファイルを参照しない。申し送りの原文は、スクリプトが写す。
   - `slug already used` で失敗したら、題名を変えて実行し直す。slug は題名の先頭40文字なので、違いは前の方に書く。ほかの理由で作れなかったら、その項目を持つ RETRO は消さず、`未解決` に書く。
   - `<skill-dir>/../../scripts/commit-mode.sh` が `pr` のときは、コンテナが消えるとメモも失われる。RETRO を消す前に、作ったメモだけをコミットして（前の実行で作り、まだ届いていないメモも含む。`git --literal-pathspecs add -- <メモ>` と `git --literal-pathspecs commit -m "<件名>" -- <メモ>`）、作業ブランチへプッシュする。メモごとに `git cat-file -e "origin/<作業ブランチ>:<リポジトリ相対パス>"` が exit 0 になることを確かめる。このコミットとプッシュは、依頼が無くても行う。作業ブランチのプルリクエストが無ければ作る。届かなかったメモの元の RETRO は消さず、`未解決` に書く。`resolved` と `none` では、ここではコミットせず、手順10の1コミットに含める。
8. **評価の終わった RETRO を消す**
   - 手順2で全決定を評価し終え、`明確` かつ `横断` の決定がすべて ADR へ書け、`不明確` と `局所` は `--skipped` に渡せるとき、そのファイルを消す。apply が1つも要らなかった丸ごと見送りも、parse と slug が通っていれば消す。
   - 各決定の `--source` は、RETRO の slug と `D-###` を空白区切りで渡す。`delete-retro.sh` は、ジャンルファイル（フラットファイルと分割後の part）の `- source:` が `<slug> <id>` を含むか、`--skipped` に渡した id であるときだけ消す。索引の行は根拠にしない。
   - `--skipped` には、手順2で `不明確` または `局所` と判定した `D-###` を空白区切りで渡す。該当が無いときは渡さない。ADR に書かない決定は RETRO ごと片付ける。
   - parse 失敗、symlink、id 重複、slug が無い、決定が0件、今回の `apply-adr.sh` の失敗、`--skipped` に RETRO へ無い id があるときは消さない。
   - 今回の `apply-adr.sh` が1つでも失敗したファイルは成功ではない。そのファイルは `delete-retro.sh` に渡さない。失敗で source が欠けたファイルは、渡しても消えない。
   - 入力に入っていない RETRO は消さない。
   - パスを渡された実行は、そのファイルが成功したときだけそのファイルを消す。
   ```bash
   bash <skill-dir>/scripts/delete-retro.sh --docs <cwd>/.pistack/adr [--skipped "D-002 D-005"] [--dropped "H-001 H-003"] <RETRO>
   ```
   - `--dropped` には、手順7で捨てると決めた `H-###` を空白区切りで渡す。スクリプトは、どの項目も、タスクメモが持つか `--dropped` にあるときだけ消す。`handoff item not settled` で残ったら、手順7に戻る。確かめずに `--dropped` へ足さない。プロジェクトルートで実行する。
   - パスが無い実行でも、削除は1ファイルずつパスを渡して行う。`不明確` と `局所` の id はファイルごとに違うので、`--skipped` を伴う削除に引数なしの形は使わない。`--dropped` も同じである。列挙が失敗したときは何も消さない。
   - `retrospecives` ディレクトリ自体は消さない。`git rm` はしない。
9. **翻訳版を同期する**
   - 設定が無いときは、この手順を行わない。ADR の更新と索引は従来どおりである。
   - ADR ディレクトリが無いときも、この手順を行わない。
   - 設定の読み取りは兄弟スキル `ichy-setup` の `adr-config.sh` に依存する。`<skill-dir>/../ichy-setup` が無い配布では翻訳設定は読めない。
   - 設定の有無は次で読む。出力が `absent` なら設定が無い。3行は `canonical_lang`、`translation_lang`、`translation_dir` である。
   ```bash
   bash <skill-dir>/../ichy-setup/scripts/adr-config.sh show --root <cwd>
   ```
   - 対象一覧にあるファイルだけを訳す。各行は `.pistack/adr` からの相対パスである。空ならジャンルファイルは訳さない。
   ```bash
   bash <skill-dir>/scripts/list-translation-targets.sh --docs <cwd>/.pistack/adr --root <cwd>
   ```
   - 訳すのはこのスキルの実行者である。スクリプトは本文を翻訳しない。
   - 原本のファイルを読み、`translation_dir` の同じ相対パスへ書く。親ディレクトリが無ければ `0755` で作る。ファイルは `0644` にする。symlink には書かない。
   - ADR id、`- id:`、`- status:` の値、`- source:`、`slug:`、見出しの段は変えない。ジャンルの表示名、`#` の題、見出しの文言、背景・決定・理由・影響・経緯の本文は `translation_lang` にする。フィールド名の「背景」「決定」「理由」「影響」「経緯」は訳してよい。
   - 原本の注記は付けない。冒頭にも末尾にも書かない。
   - 1ファイル書き終えるたびに、その相対パスを記録する。翻訳版ファイルが無いパスは記録しない。
   ```bash
   bash <skill-dir>/scripts/record-translation.sh --docs <cwd>/.pistack/adr --root <cwd> --file <相対パス>
   ```
   - 保存先ディレクトリがあるときは、翻訳版索引を英語の定型文で再生成する。対象が0件で保存先がまだ無いときは作らない。
   ```bash
   bash <skill-dir>/scripts/render-index.sh --docs <cwd>/<translation_dir> --root <cwd> --labels en
   ```
   - そのあと ADR の索引を再生成し、翻訳版 README へのリンクを残す。
   ```bash
   bash <skill-dir>/scripts/render-index.sh --docs <cwd>/.pistack/adr --root <cwd>
   ```
10. **変更をコミットする**
   - commit-mode（`none` / `resolved` / `pr`）にかかわらず、実行の最後に、この実行で変更したパスだけを1コミットにする。`0 retros` のときや差分が無いときはコミットしない。
   - 対象は、この実行で更新または作成した `.pistack/adr` 配下のファイル（索引・ジャンル・part）、設定があるときの翻訳版ディレクトリの更新ファイルと翻訳状態ファイル（`.pistack/adr-translation.state`、この実行で更新したとき）、この実行で削除した `.pistack/retrospecives/` の RETRO、この実行で作成または更新したタスクメモ（`.pistack/sessions/` の ASK）、この実行で消す RETRO の申し送りを持つタスクメモのうち、未コミットのもの（前の実行で作ったものを含む）である。削除した RETRO もコミットに含める。
   - 他の未コミットの変更を巻き込まないため、パスを限定する。対象パスはプロジェクトルートからの相対パスで並べる。
   - 対象パスのうち、作業ツリーにも index にも HEAD にも無いパス（未追跡のまま削除した RETRO など）は除く。index と作業ツリーに無く HEAD にあるパス（ステージ済みの削除）は `git add` に渡さず、`git commit` にだけ渡す。
   - 追跡されていないパスで `git check-ignore -q -- <パス>` が exit 0 のものは、ignore されていてコミットできないので対象から外し、そのことを `未解決` に書く。
   ```bash
   git --literal-pathspecs add -A -- <対象パス...>
   git --literal-pathspecs commit -m "<件名>" -- <対象パス...>
   ```
   - `add` のあと、対象パスごとに `git --literal-pathspecs diff --cached --quiet -- <対象の1件>` で差分を調べ、exit 0（差分なし）の対象を外す。差分のある対象が1件も無ければコミットしない。あるときは差分のある対象だけを `commit` に渡す。
   - 対象パスを付けない `git add -A` や `git commit -a` は使わない。`--no-verify` は使わない。
   - 件名は既存の規約に合わせる（例: `docs(adr): ...`）。Issue の refs は付けない。
   - `pr` のときは、コミットしたあと作業ブランチへプッシュし、作業ブランチのプルリクエストが無ければ作る。コミットしなかったときはプッシュもプルリクエストもしない。`resolved` と `none` ではプッシュせず、プルリクエストも作らない。
   - コミットが失敗したとき（フックの失敗を含む）は成功として報告せず、`未解決` に書く。
11. **報告する**（12行以内）
   - 移した項目と捨てた項目を、要約の下に1項目1行で全件書く（「要約」）。

## 判定

| 状況 | 扱い |
| --- | --- |
| 既存 slug に意味が乗る | その slug を再利用する。`--new-genre` は付けない |
| どの既存 slug にも乗らない | `--new-genre`。最後の手段 |
| 過去の ADR の判断を覆す RETRO | 新しい ADR-id を振り、`--supersedes` に旧 id を渡す。旧 ADR は `superseded` で残す |
| 誤記・訳語・影響の補足だけ | 同じ ADR id でインプレース。規範そのものは変えない |
| 決定が二転三転し、経緯が判断材料になる | `--history` で `### 経緯` を全文置換する。過去の経緯も残すときは既存の文を含めて渡す |
| 経緯が判断材料にならない | 経緯節を足さない。既にある経緯は、消す指示が無い限り残す |
| 背景と理由が、なぜその対応をしたかを説明している | `明確`。次の `横断` か `局所` で分ける |
| 複数のファイル・スキルに波及する、外部仕様・互換・データの形を決める、後戻りが大きい、代替案を捨てた | `横断`。ADR に書く |
| 1関数・1テスト・1フィクスチャの値、作業順、その場の文言 | `局所`。ADR に書かず `--skipped`。RETRO とともに消す |
| 背景か理由が空、または決定の言い換えで、なぜかが読めない | `不明確`。書かない。補完しない |
| `明確` かつ `横断` が0件 | 丸ごと見送る。`apply-adr.sh` を呼ばない。RETRO は消す |
| 申し送りが、直っていない不具合、やり残し、足りないテストや検査 | タスクメモへ移す。同じ作業は RETRO をまたいで1つ |
| 申し送りが、未確認の検証、注意書き、確定事項の記録、解消済み、または既にタスクメモか未完了セッションがある作業 | 移さない。`--dropped` に渡し、理由を報告する |
| 申し送りの節が無い、雛形のまま、`なし` だけ | メモを作らない。`--dropped` も渡さない |
| 1ファイルでは単位が追えない | `split-genre.sh`。件数と行数では決めない |
| RETRO が0件 | ADR を作らない。何も消さない |
| 評価の終わった RETRO（丸ごと見送りを含む） | そのファイルだけを消す |
| parse 失敗、symlink、id 重複、apply 失敗、決定が0件、slug が無い、`--skipped` か `--dropped` に RETRO へ無い id、メモを保存できない | そのファイルは消さない |
| 設定が無い | 翻訳しない。ADR の索引に翻訳版リンクを足さない |
| 設定があり、ハッシュが一致し翻訳版がある | そのファイルは訳さない |
| 設定があり、翻訳版が無い、または原本のバイト列が記録と違う | そのファイルだけ訳す |
| 翻訳版の本文 | 実行者が訳す。原本の注記は付けない |

- ジャンルの並びは slug のバイト順、同じジャンル内は ADR 番号順。
- 新規ディレクトリは `0755`、書いたファイルは `0644`。既存ディレクトリのモードは変えない。
- symlink の ADR ディレクトリ、ジャンル、RETRO は `refusing symlink` で拒否する。

## やらないこと

- 判断を変えずに superseded 連鎖を増やすこと。件数や行数の閾値で分割すること。
- SPEC / REVIEW / ASK の削除。成功していない RETRO の削除。`retrospecives` ディレクトリ自体の削除。`git rm`。セッションファイルのパスを ADR に書くこと。
- `ichy-cleanup` に `.pistack/retrospecives/` の探索や削除を足すこと。
- ichy-mode の役割を増やすこと。起動手順、ワーカー定義、ホスト差分の正本、配布リンクは変えない。
- 根拠の無い決定の補完。この実行の変更を手順10でコミットしないこと。手順10の1コミットに、この実行で変更したパス以外の未コミットの変更を巻き込むこと。`pr` 以外でのプッシュ。`--no-verify` を使うこと。
- 申し送りの扱いをユーザに聞くこと。タスクメモを保存する前に RETRO を消すこと。既にある ASK を書き換えること。移した作業をこのスキルで始めること。
- この作業の試し書きで、リポジトリの `.pistack/adr` に実データの ADR を置くこと。
- 設定が無いときの翻訳。翻訳版への原本の注記。内容が変わっていないジャンルファイルの再翻訳。
- 翻訳本文をスクリプトで作ること。原本から消えたジャンルの翻訳版ファイルを削除すること。

## 要約（12行以内）

```text
ADR: /abs/path/to/.pistack/adr/README.md
状態: updated | unchanged | 0 retros
入力: RETRO n / 決定 n（明確 n / 不明確 n）
ジャンル: n（新規 n / 再利用 n）
ADR: 追加 n / 書き換え n
分割: なし / <genre>
翻訳: なし | <n>
申し送り: 移動 n（メモ n） / 破棄 n
未解決: なし
次: 索引を読んで ADR を確認
```

- 設定が無いとき、または ADR を作らないときは `翻訳: なし`。設定があるときは、この実行で訳して記録したファイル数を `<n>` にする。

- 申し送りが1件以上あるときは、要約の下に全項目を1行ずつ書く。この一覧は12行の数に入れない。ichy-mode がインラインで実行したときも、PdM の報告の下に同じ一覧を置く。

```text
移した: <RETRO の slug> H-001 → 「<メモの題名>」 /abs/path/to/ASK.md
捨てた: <RETRO の slug> H-002 <本文の要点> — <未確認の検証 | 注意書き | 確定事項 | 解消済み（根拠） | 既存（題名）>
```

- ADR 本文は貼らない。求められたときだけ該当節を出す。
- 入力が0件のときは `ADR:` を書かず、状態を `0 retros` にする。

## 引き継ぎ

- ADR を読むのは、依頼の判断に要るときだけにする。報告のためだけに読み直さない。
- セッション終了時の RETRO が、PdM の既に見ている ADR と矛盾または乖離するとき、ichy-mode の PdM は、そのセッションの `cleanup --apply` が成功したあと、その RETRO の絶対パスだけを対象にこのスキルをインラインで実行する。ユーザへの乖離の報告はしない。乖離に気づいていないときは実行しない。cleanup に進まないとき、または `cleanup --apply` が失敗したときは実行しない。このスキルは ADR を更新する側である。
- タスクメモは、依頼が無いときの ichy-mode の一覧から選んで始める。形式と閉じ方は `ichy-ask` に従う。
- 決定の材料は `ichy-retrospective` の RETRO である。評価の終わった RETRO を消すのはこのスキルである。`ichy-cleanup` は `.pistack/retrospecives/` を探索も削除もしない。セッションファイル（SPEC / REVIEW / ASK）を消すのは `ichy-cleanup` のままである。
