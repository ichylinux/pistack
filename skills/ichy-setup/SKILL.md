---
name: ichy-setup
description: Configure the list of models pistack may use, one list per harness. Roles have no model settings; ichy-mode picks one entry from the list for each child launch, narrowed by the role's fixed strength range relative to the PdM model. Also record a project's ADR canonical language, translation language, and translation directory in that project's .pistack/config, separate from the models file, and optionally set the host name that claims and locks use. Use when asked to set or inspect the models (モデルを設定, モデルの設定, 使えるモデル, モデル一覧, 使用モデルを確認, ハーネスのモデル slug) or ADR translation settings (翻訳の言語, 翻訳版の保存先, ADR の英語版) or the host name (ホスト名, マシンの名前).
---

# ichy-setup

ハーネスごとに**利用可能なモデルの一覧**を1本だけ設定する。値は設定ファイルに保存し、`ichy-mode` がサブエージェントを起動するたびに、この一覧から1件を選ぶ。スキル本体は対話で一覧を決め、決定論的な読み書きはスクリプトに任せる。

ハーネス差分（判定順、セクション名、フィールド名、モデル解決の優先順、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。この SKILL.md は一覧とコマンドの意味だけを持つ。

## ロールと一覧

ロールごとのモデル設定は無い。provider / model / effort / slug / 代替列 / 強さの幅を、ロール単位では保存しない。

| ロール | 使うスキル | 強さの幅（PdM 基準。固定） |
| --- | --- | --- |
| `implementer` | `ichy-execute` / `ichy-fix` | `weaker`〜`same` |
| `reviewer` | `ichy-review` | `same`〜`stronger` |
| `techlead` | `ichy-retrospective` / `ichy-execute`（複雑な要件の仕様のみ） | `same`〜`stronger` |
| `staff` | `ichy-cleanup` | `weaker`〜`same` |

- サブエージェントのロール差は、PdM（`ichy-mode` 本体）のモデルを基準にした強さの幅だけで表す。幅は既定値に固定で、設定しない。PdM はロールではなく、設定しない（基準は `ichy-mode` 開始時のスナップショット）。
- PdM はサブエージェントを起動するたびに、一覧をそのサブエージェントのロールの幅で絞り、難易度とサブスク優先で1件を選ぶ（判断が付かないときは `inherit`。PdM のモデルを継承する）。エフォートも起動ごとに PdM が判断する（判断が付かないときは PdM の開始時エフォート）。
- 一覧が空か未設定なら、サブエージェントは全員 PdM のモデルを継承する。
- 利用上限の代替も同じ一覧から選び直す（失敗したモデルを除き、最後は親の継承）。
- arena の候補は PdM が一覧を `implementer` の幅で絞った中から2〜3件を選んで `--pick` で渡す（幅の外で埋めない）。judge は PdM が `reviewer` の幅の中から親と別 provider の1件を選んで `--judge` で渡す。

選び方の詳細は `HOSTS.md` の「難易度で一覧から選ぶ」と「PdM 基準の強さの幅」に従う。

## 設定ファイル

```text
explicit:  ${ICHY_SETUP_CONFIG}
default:   ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
```

- ハーネス判定は `ichy-models.sh host`。判定順（上書きを含む）は `HOSTS.md` を見る。通常は質問せず、検出結果を使う。
- 1ファイルで、ハーネスごとのセクションに一覧が1本ずつある（セクションと CLI のフィールド名は `HOSTS.md` のモデル節を見る）。
- 書式はバージョン v2 で、git config 形式である。`pistack.version` は `2`、一覧はハーネスのセクションの `model` の複数値で、1行に1要素、`set` が書くファイルは一覧を LC_ALL=C の昇順で並べる（読み出しは並べ替えない）。コメントを書いてよい。次は形だけの例で、全ハーネスを並べた例は `HOSTS.md` のモデル節にある:
  ```text
  [pistack]
      version = 2
  [<ハーネスのセクション>]
      model = <要素>
      model = <要素>
  ```
- 解析と編集は `git config` に任せる。`include` は追わず、リポジトリやユーザの git 設定の影響を受けない。構文エラーは未設定と区別し、設定を読むコマンドと `validate` は exit 2、`set` / `unset` も exit 2 で何も書かない。
- v1（最初のセクションより前に `version=1` の行がある、カンマ区切りの旧形式）は未対応で、未知のバージョンと同じ扱いである。読み取りは未設定として警告し、`set` / `unset` は exit 2 で何も書かず、`validate` は exit 2 になる。ファイルを別の名前に退避してから、一覧を v2 として作り直す。
- 互換性の方針: どの書式にも当てはまらない既存ファイルは、さらに古い形式（暗黙の v0）である。v0 は互換なし。v0 の内容（旧ロールのキー・`pdm_*`・旧い分割設定ファイル `models-*.conf`）は一覧として読まず、移行も変換も削除もせず、検査・報告もしない。
- v0 の扱い: 設定を読むコマンド（`show` / `list` / `get` / `set` / `unset`）は stderr に v0 の警告を1回出し、一覧は未設定として扱う。`validate` は v0 をパス付きで報告して exit 2、`set` は v0 の内容を捨てて指定した一覧だけの v2 ファイルで置き換える（一覧はこのスキルで作り直す）。`unset` は v0 のファイルを書き換えない。`convert` と `migrate` は廃止したままで、実行すると exit 2 で何も変えない。
- 未知のバージョンは未対応。読み取りは未設定として警告し、`set` / `unset` は exit 2 で何も書かず、`validate` は exit 2。
- 読み込みは I/O の成否を判定できる操作で全体を読み、途中の読取エラーを EOF や未設定と区別する。読取エラーは読み取りコマンドと `validate` で exit 2（診断にパス、`validate` は `ok:` を出さない）、`set` / `unset` は exit 2 で何も書かない（`mv` を呼ばず、一時ファイルも残さない）。
- CLI の一覧の入出力はカンマ区切りの1行で、`set` は渡された順によらず LC_ALL=C の昇順で保存する。並び順は優先順位ではない（サブエージェントのモデルは PdM が難易度で選ぶ）。使いたい順に書くよう求めない。並び順は選択に使われない（arena の候補と judge は PdM が難易度で選んで `--pick` / `--judge` で渡し、利用上限の代替は課金種別と単価で選ぶ）（ハーネス差は `HOSTS.md`）。要素の書式（`provider/model` か slug か）は `HOSTS.md` のモデル節に従う。具体値だけを書く（`inherit` は不可）。完全に同じ要素の重複は書き込み時に除く（先のものを残す）。
- `provider/model` の要素の `@` はモデル ID の一部である（例: `<provider>/<model>@300k`）。一覧は effort を持たない。一覧 CLI に無い要素は、一覧を返すときに外れる（保存値は書き換えない）。
- ZDR の on/off は `[pistack]` の `zdr`（`on` / `off`、未設定は `on`）。全ハーネス共通。`get zdr` が実効値を出し、`set --zdr on|off` で書き、`set --zdr ""` で既定に戻す。`unset` は ZDR を消さない。この値は pistack が ZDR 非対応の commandcode モデルを外すかどうかだけに使い、エージェント自身の ZDR 設定（環境変数や `settings.json`）は参照しない。
- `zdr` が `on` のときは、ZDR 非対応と分かっている commandcode モデル（`typesafe/jev`、`typesafe/jev-1.14.0`、`claude-fable-5`、`claude-fable-5-1`）を `list` / `get pool` / `candidates` から外し、`set --pool ... --check` はその要素を exit 2 で拒否する（何も書かない）。`--check` の判定は、同じ `set` に `--zdr` があればその値に従う。読み取りで保存値は書き換えず、`show` は保存値をそのまま表示する。適用する一覧のハーネス差は `HOSTS.md` のモデル節に従う。
- **source しない**。値は安全な文字種に限定して検証する。
- 空文字を渡すとその一覧を消す。`unset` は選択中ハーネスの一覧を消す。
- プロンプトの言語は `[pistack]` の `language`（`ja` / `en`、未設定は `ja`）。全ハーネス共通。`get language` が実効値を出し、`set --language ja|en` で書き、`set --language ""` で既定に戻す。`unset` は言語を消さない。
- エフォート上限は `[pistack]` の `max_effort`（8段のいずれか、未設定は `high`）。任意設定で、全ハーネス共通。`get max_effort` が実効値を出し、`set --max-effort <段>` で書き、`set --max-effort ""` で既定に戻す。`unset` は上限を消さない。
- ホスト名は `[pistack]` の `machine-name`（CLI の項目名は `machine_name`）。claim とロックが同じホストのものかの判定、保持者の表示、実績に使う。任意設定で、全ハーネス共通。使える文字は ASCII の英数字と `.` `_` `-`（1〜63文字、先頭は英数字）、未設定は OS 名（`hostname`）。`get machine_name` が実効値を出し、`set --machine-name <名前>` で書き、`set --machine-name ""` で OS 名に戻す。変える前の名前は旧名（`old-machine-name`）に残る。`unset` はどちらも消さない。判定と制約は `HOSTS.md` の「ホスト名」に従う。
- Cursor Cloud Agent で `models.conf` をユーザストアと同期する手順は `HOSTS.md` の「Cursor Cloud Agent と models.conf」に従う。

## 設定項目の選択

依頼で設定項目が特定されていないときだけ、この節の番号付き一覧を出す（`ichy-mode` の「選択肢の提示」と同様、番号で答えられること。自由記述で設定項目を書いたときは番号に当てはめない）。項目が依頼ですでに分かっているとき（例: モデル一覧だけ、言語だけ、ADR 翻訳だけ）は一覧を出さず、その手順へ進む。

1. **現状を見る**（下の手順1）のあと、`show` の `harness:` と `config:` をそのまま見せる。ハーネスは検出結果の表示だけで、選択肢には入れない。
2. **設定項目を番号で選ぶ**
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh menu build --save <保存先>
   ```
   - 保存先は `mktemp` などで1回だけ作る。出す行は次の5件だけ（ハーネスは含めない）。
     1. モデル一覧（このハーネス）
     2. プロンプトの言語
     3. エフォート上限
     4. ADR の翻訳設定
     5. ホスト名
   - ユーザの答えは次で解釈する（`--from` を省かない）。
     ```bash
     bash <skill-dir>/scripts/ichy-models.sh menu resolve --answer "<答え>" --from <保存先>
     ```
   - 出力の `item=` に従う。`pool` / `cursor_pool` / `claude_pool` は手順3〜6（一覧）。`language` / `max_effort` は下の「値の番号選択」。`adr` は「ADR の翻訳設定」の手順（3キーは自由記述）。`machine_name` は下の「ホスト名」。
3. **値の番号選択**（`language` と `max_effort`）
   - `menu values <language|max_effort> --save <保存先>` を実行し、番号付きで出す。いまの実効値の行には `*` を付ける（スクリプトが付ける）。
   - `language` は `ja` / `en` / 既定に戻す（`set --language ""`）。`max_effort` は8段（`off` … `max`）/ 既定に戻す（`set --max-effort ""`）。
   - 答えは `menu resolve-value --answer "<答え>" --from <保存先>`。`reset=yes` なら空文字で `set`、`value=` ならその値で `set` する。
   - ADR の3キー（`adr_canonical_lang` / `adr_translation_lang` / `adr_translation_dir`）は番号にせず、従来どおり自由記述で聞く。
4. **ホスト名**（`machine_name`）
   - `show` の `machine_name:` の行を見せ、名前を自由記述で聞く。使える文字と、空文字で解除して OS 名に戻ることを質問に書く。依頼で名前が指定されていれば聞かない。
   - 名前は勝手に作らない。ユーザストアと同期する環境では、設定しないことを勧める（理由は `HOSTS.md` の「ホスト名」）。
   - 書く前に、このマシンで pistack の実行（ほかの端末のセッション、`ichy-durable`）が動いていないかをユーザに確かめる。動いていれば、終わってから変える。
   - `bash <skill-dir>/scripts/ichy-models.sh set --machine-name "<名前>"` で書く。exit 2 なら何も書かれていないので、stderr の理由を伝えて聞き直す。`machine name changed:` の行は知らせであり、失敗ではない。書いたら `show` で見せる。

## 手順

1. **現状を見る**
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh show
   ```
   - 先頭に `harness:`（検出ハーネス）と `config:`（設定ファイル）が出る。続けて `language:`（設定値、未設定なら既定の `ja`）と `max_effort:`（設定値、未設定なら既定の `high`）、`zdr:`（設定値、未設定なら既定の `on`）、`machine_name:`（ホスト名、未設定なら OS 名）、旧名があるときだけ `old machine names:`、このハーネスの一覧（番号付き）、他ハーネスの一覧、ロールごとの強さの幅（固定）が出る。
   - stderr に v0（旧形式）の警告が出たら、その設定は読まれていないことと、一覧はこのあと手順3で v2 として作り直すことを伝える。v0 のファイルは `set` が指定した一覧だけの v2 に置き換える（旧い内容は残らない）。旧い分割ファイルには触れない。
   - stderr に未対応バージョンの警告が出たら、その設定は読まれていないことと、`set` も書けない（exit 2）ことを伝え、`set` に進む前に、次のどちらで直すかをユーザに確認する。v1（`version=1` の旧形式）も同じ未対応バージョンとして扱う。
     - `[pistack]` の `version = 2` を直す（行が無ければ足す）。直したら、もう一度 `show` で読めることを確かめる。
     - ファイルを別の名前に退避してから、手順3で一覧を作り直す。
     - 承諾なしにファイルを書き換えない、退避しない、消さない。断られたら、設定を変えずに終える。
     - ユーザストアと同期する環境（`HOSTS.md`）では、対処する場所が変わる。
       - 版の行を直すときは、ストアの側のファイルを直す（手元は次の `pull` でストアの内容になる）。ストアにファイルが無ければ手元を直す。
       - 退避するときは、ストアの側と手元の両方のファイルを退避する（ストアにファイルが無いと `pull` は何もせず、手元のファイルが残る）。
2. **ハーネスを確定する（質問しない）**
   - `show` の `harness:` をそのまま使う。書き込み先は `HOSTS.md` のモデル節に従う。
   - 検出が実態と違うとユーザが言ったときだけハーネスの上書きを付ける（値は `HOSTS.md` を見る。この確認のために質問を増やさない）。
3. **一覧を1回だけ聞く**
   - ロール単位では聞かない。このハーネスの一覧を1回だけ作る。
   - 候補の行はコードブロック（```` ```text ````）に入れる。裸で書くとマークダウンの番号付きリストとして描画され、番号が振り直されて `*` の行が崩れる。番号は**縦に1行1件**（例: `*2. ` / ` 3. `）。1行に2件以上並べない。「変更しない」とは書かない（いまの設定を変えない、と読めて紛らわしいため）。
   - 番号と `*` はスクリプトが付ける。出力の番号と `*` を変えずに見せ、自分で数えない、付け直さない。いまの一覧にある候補には、番号の前に `*` が付く。付かない行は桁を揃えるため空白1つで始まる。第1段では、一覧の各要素のモデル名が一致する行に `*` を付ける（`*` は複数ありうる）。一覧が未設定なら `一覧なし` の行に `*` を付ける。
   - effort は聞かない。一覧の要素に `@<effort>` を付けない（要素の `@` はモデル ID の一部として読まれる）。
   - 第1段（モデル名）も第2段（実候補）も番号をカンマで並べて複数選べる（一覧の保存順は選んだ順と無関係で、`set` が昇順に並べる）。質問の本文にその旨を書く。
   - 一覧の要素になる値（`provider/モデルID` か slug）は、選んだものだけである。どちらになるかと、どのハーネスで一覧が出せるかは `HOSTS.md` のモデル節に従う。
   - 先に `menu models --save <保存先>` を実行する（保存先は `mktemp` などで作る）。成功（exit 0）したら、2段で確定する。モデル名は `candidates` と同じ規則でスクリプトが作り、スキルは作り直さない。
     ```bash
     bash <skill-dir>/scripts/ichy-models.sh menu models --save <第1段の保存先>
     bash <skill-dir>/scripts/ichy-models.sh menu entries --name "<選んだモデル名>" --save <第2段の保存先>
     bash <skill-dir>/scripts/ichy-models.sh menu resolve-list --answer "<答え>" --from <その段の保存先>
     ```
     先頭行の `kind=` は見せない。答えはどちらの段も `menu resolve-list` で解釈し、番号を自分で読み替えない（`--from` を省かない）。exit 1（`reprompt`）なら、同じ一覧でもう一度聞く。
     1. 第1段は `menu models` のモデル名を全件、番号付きで出す。最後の番号は `一覧なし`（サブエージェントは全員 PdM のモデルを継承する）である。番号をカンマで並べて複数選べる（例: `25, 46, 9`）。保存順は選んだ順と無関係で、`set` が昇順に並べる。解決結果は、選んだ順の `name=<モデル名>`（1行1件）か `none=yes`（`一覧なし`）である。`一覧なし` と他の番号を一緒に選んだ答えは `reprompt` になる。
     2. `name=` の行ごとに、出た順に第2段を出す。`menu entries --name "<選んだモデル名>"` の実候補を全件、同じ番号の形で出す。最後の列（家族と種類）は注記として `composer-2.5:slow  [composer-2-5, slow]` のように同じ行に添える。候補は減らさない（別表記·:fast·:slow·@300k もすべて出す）。この段も番号をカンマで並べて複数選べる（例: ` 1, 5`）。解決結果の `entry=` の値（`provider/モデルID`。候補が slug のハーネスでは slug）がそのまま一覧の要素になる。第2段に `一覧なし` は無い。`*` は、いまの一覧の要素と同じ provider とモデル ID の組（slug のハーネスでは同じ slug）に付く。同じモデル ID を別の provider から選んでよい（例: provider A の `opus` と provider B の `opus`）。完全に同じ `provider/モデルID` の重複だけを取り除く（先に選んだものを残す。slug も同じ。同じ段の中は `resolve-list`、段をまたぐ重複は `set` が除く）。
     3. 同じモデル名を第1段で複数回選んでもよい（`name=` がその回数だけ出るので、その回数だけ第2段を出し、異なる provider を拾える）。全モデル名の第2段が終わったところで、確定した要素を一覧として書き込む。第1段が `none=yes` なら、一覧を空にして終わる（第2段を出さない）。
     4. 第2段の `menu entries` が exit 3 なら、第1段のあとで候補が変わったか、一覧 CLI が失敗している。理由を伝えて第1段からやり直す。
   - `menu models` / `menu entries` が exit 2 なら、設定が読めない、一覧に不正な要素がある、または保存先に書けない。stderr の内容を伝え、未設定として進めない。直してからやり直す（設定の書き換えや `unset` は、ユーザの承諾を得てから行う）。
   - 一覧が出せないとき（`menu models` が exit 3。一覧 CLI の不在、失敗、モデル名が0件）は2段にしない。`menu models` の exit 3 を理由に設定を止めない。slug を推測して並べない。1メッセージで slug をカンマ区切りで書いてもらう（書いた順は保存されない。`set` が昇順に並べる）。いまの一覧があれば、それをコードブロックで見せる。`一覧なし` と答えたら一覧を空にする。要素が `provider/model` のハーネスでは、slug の代わりにその形で書いてもらう。
4. **値を決める（質問の中で）**
   - ユーザが値を指定したらそれを使う。推測でモデル ID や slug を作らない。
   - 一覧が出せたときの候補は `menu models` と `menu entries` の出力を全件使う。数件に絞らない。全件を出す。モデル名の作り直しはしない。
   - 一覧が出せないときは、ユーザが書いた slug をそのまま使う。候補は並べない。
5. **書き込む**
   渡す順は問わず、検出ハーネスの一覧のフラグ（`HOSTS.md` のモデル節）で1回書く。`set` が一覧を LC_ALL=C の昇順に並べて保存する。1件でも一覧として書く。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --<一覧のフラグ> "<要素>, <要素>"
   ```
   `一覧なし` を選んだら、一覧を空にする（サブエージェントは全員 PdM のモデルを継承する）。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --<一覧のフラグ> ""
   ```
   - 要素の実在を確かめたいときは `--check` を付ける（`provider/model` の一覧だけ。slug の一覧は確認できない）。`--check` が確認対象の不在で exit 3 になったら、ユーザに一言断って `--check` なしで書き、`show` で結果を見せる（黙って飛ばさない）。
6. **確認して伝える**
   - 再度 `show` を実行し、選んだ要素がすべてあり、LC_ALL=C の昇順で並んでいることを確認する。
   - 一覧は次回のサブエージェント起動から効く。PdM のモデルは設定項目ではない（実行中は `/model` で変える）。
   - `validate` で3セクションの整合を確認できる。
   - プロンプトの言語を変えるときは、「設定項目の選択」の `menu values language` で番号付きに聞き、解決結果で書く（依頼で値が指定されていればそれを使い、番号選択は省略してよい）。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --language en
   ```
   - エフォート上限を変えるときは、任意設定であることを伝え、「設定項目の選択」の `menu values max_effort` で番号付きに聞き、解決結果で書く（依頼で段が指定されていればそれを使い、番号選択は省略してよい）。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --max-effort medium
   ```

## スクリプト

```bash
bash <skill-dir>/scripts/ichy-models.sh <command>
```

| コマンド | 用途 |
| --- | --- |
| `show [--host H]` | 検出したハーネス、設定パス、言語、エフォート上限、ホスト名、このハーネスの一覧（番号付き）、他ハーネスの一覧、ロールごとの強さの幅と基準を表示 |
| `host` | 検出したハーネス id だけを表示 |
| `path [--host H]` | 設定ファイルのパスだけを表示 |
| `list` | 選択中ハーネスの一覧をカンマ区切りで1行表示（未設定は exit 1。PdM がサブエージェントを起動するたびに選ぶ元）。`zdr` が `on` のときは ZDR 非対応の commandcode モデルを外す |
| `get <pool\|cursor_pool\|claude_pool\|language\|max_effort\|zdr\|machine_name> [--host H]` | 指定した一覧を1行表示（未設定は exit 1）。`get language` は実効値 `ja` または `en` を出す（未設定は `ja`、exit 0）。`get max_effort` は実効値（8段のいずれか、未設定は `high`、exit 0）。`get zdr` は実効値 `on` または `off` を出す（未設定は `on`、exit 0）。`get machine_name` は実効値のホスト名を出す（未設定は OS 名、exit 0。不正な値は exit 2）。ロールやロールのフィールドは exit 2。`get pool` は `zdr` が `on` のときに ZDR 非対応の commandcode モデルを外す |
| `set [--pool LIST] [--cursor-pool LIST] [--claude-pool LIST] [--language ja\|en] [--max-effort LEVEL] [--zdr on\|off] [--machine-name NAME] [--check] [--host H]` | 一覧を書く（空文字で消す）。`--language` は `ja` / `en` を書き、空文字でキーを消す。`--max-effort` は8段のいずれかを書き、空文字でキーを消す。`--zdr` は `on` / `off` を書き、空文字でキーを消す。`--machine-name` はホスト名を書き、空文字でキーを消す（前の名前は旧名に残す）。ロールの引数と廃止したフラグ（`--provider` / `--model` / `--thinking` / `--effort` / ハーネス固有の slug / `--fallback` / `--strength-min` / `--strength-max` / `--inherit`）は exit 2。`--check` は `provider/model` の一覧の各要素を一覧 CLI と突き合わせ、ZDR が `on` のときは ZDR 非対応の commandcode モデルを拒否する（同じ `set` の `--zdr` を優先） |
| `unset [--host H]` | 選択中ハーネスの一覧を消す |
| `range <role>` | ロールの強さの幅（固定）と基準を表示する（`min=` / `max=` / `baseline=` / `baseline_effort=` / `source=` / `apply=`。基準は ichy-mode 開始時スナップショットのみ。`HOSTS.md` を見る） |
| `validate [--host H]` | 設定ファイルの書式バージョンと全セクションを検証（v0・未知のバージョン・git config の構文エラー・読めない設定・不正な一覧・不正なホスト名は exit 2。存在しない設定は `no config` で exit 0） |
| `candidates [--name N] [--provider P] [--annotate]` | モデル名の一覧を出す（引数なし。同じモデル名は1行、provider があれば同じ行）。`--provider` はその provider の実モデル ID（候補が slug のハーネスでは exit 2）。`--name` はそのモデル名の実候補（provider とモデル ID、または slug）。`--annotate` は `--name` と一緒に使い、最後の列に家族と種類を出す（`composer-2.5:slow` → `composer-2-5, slow`）。`zdr` が `on` のときは ZDR 非対応の commandcode モデルを外す。一覧コマンドの不在、失敗、slug が0件のときは exit 3。出どころは `HOSTS.md` のモデル節に従う |
| `menu build [--save <file>]` | 設定項目メニューを出す（先頭行 `host=` は表示専用。続く5行が選択肢） |
| `menu resolve --answer "<答え>" --from <file>` | 保存した設定項目メニューで番号を解釈し `item=` / `label=` を1行で出す |
| `menu values <language\|max_effort> [--save <file>]` | 言語またはエフォート上限の番号付き値一覧（実効値に `*`） |
| `menu resolve-value --answer "<答え>" --from <file>` | 保存した値一覧で番号を解釈し `value=` または `reset=yes` を出す |
| `menu models [--save <file>]` | モデル一覧の第1段。`candidates` の全モデル名を番号付きで出し（先頭行 `kind=models` は表示しない。provider 列があるハーネスでは3列目に出る）、最後の行を `一覧なし`（2列目は `-`）にする。いまの一覧の要素とモデル名が一致する行に `*`（未設定なら `一覧なし` に `*`） |
| `menu entries --name <モデル名> [--save <file>]` | モデル一覧の第2段。そのモデル名の実候補（`provider/モデルID` か slug）を、番号と `[家族, 種類]` の注記付きで出す（先頭行 `kind=entries` は表示しない）。いまの一覧にある要素に `*` |
| `menu resolve-list --answer "<答え>" --from <file>` | 保存した第1段か第2段の一覧で、カンマなどで区切った1件以上の番号を解釈する。答えの順に1行1件で `name=`（繰り返しを残す）か `entry=`（重複を除く）を出す。`一覧なし` だけなら `none=yes`。番号以外、範囲外、`一覧なし` との混在は `reprompt` で exit 1 |

終了コード: `0` 成功 / `1` 未設定（`get` / `list`）、または `menu` の答えを解決できない / `2` 引数・検証エラー（`validate` の v0・未知バージョン・読取不可を含む）、設定の読取失敗と構文エラー、未対応バージョンへの `set` / `unset`、廃止した `convert` / `migrate`、または書き込みの失敗（設定のパスが通常のファイル以外のときを含む。何も書かない）、`menu models` / `menu entries` の保存先に書けないとき / `3` 前提不足（`--check` の確認対象不在、または `candidates` の一覧コマンド不在・失敗・slug 0件、`menu models` / `menu entries` の候補が出せないとき、`menu build` / `menu values` の保存先に書けないとき。v2 の読み取りと書き込みに要る `git` の不在）。

## ADR の翻訳設定

モデル設定とは別である。プロジェクトの `<repo>/.pistack/config` に書き、`models.conf` には書かない。グローバルなモデル設定ファイルは変えない。

キーは `adr_canonical_lang`、`adr_translation_lang`、`adr_translation_dir` の3つである。3つ揃ったときだけ翻訳設定がある。ファイルが無い、または3キーがすべて無いときは `absent` である。

一覧の質問の途中では聞かない。翻訳設定を頼まれたときだけ、次を実行する。

```bash
bash <skill-dir>/scripts/adr-config.sh set --root <repo> \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en
bash <skill-dir>/scripts/adr-config.sh show --root <repo>
```

- 言語コードは空でなく、英小文字の短いトークンである。原本と翻訳で同じ言語は拒否する。`ja` と `en` がいま使う値である。
- 保存先は ADR ディレクトリ `.pistack/adr` の直下にある別ディレクトリだけである。`.pistack/adr/en` は許す。絶対パス、`..`、空、`.pistack/adr` そのもの、その祖先（`.pistack` を含む）、より深いパス、`.pistack/adr` の外、`.git` の配下は拒否する。
- `set` は3つを同時に渡す。`unset` は3キーだけ消し、他の行は残す。
- `path` は設定ファイルのパスを出す。ファイルが無くても作らない。
- `get` のフィールドは `canonical_lang`、`translation_lang`、`translation_dir` である。未設定は exit 1。
- ファイルは source しない。symlink の `.pistack` や設定ファイルには書かない。

## やらないこと

- サブエージェント起動スクリプトや他の SKILL.md を直接編集してモデルを埋め込む（設定はこのスキルに集約する）。
- ロールごとにモデルを聞く・書き込むこと（一覧はハーネスごとに1本。ロール差は固定の強さの幅だけ）。
- 強さの幅やエフォートを設定として聞く・書き込むこと（幅は固定、エフォートは PdM が起動ごとに決める）。
- PdM（`pdm`）を設定対象として聞く・書き込むこと（PdM はロールではない）。
- ユーザの確認なしに `unset` や上書きをする。
- 複数選べることを伝えずに第1段で1件だけ聞くこと。第2段でも複数選べることを伝えること。
- 同じモデル名の第2段で、別の provider の候補を選ぶことを禁じること（同じモデルを2つの provider から選ぶ等）。同じ `provider/モデルID` の重複だけを取り除く。
- 候補を数件に絞ること。一覧が出せたときは `menu models` / `menu entries` の全件を出す。
- effort を聞くこと。一覧の要素に `@<effort>` を付けること。
- 一覧が出せないときに、slug を推測して並べること。または設定を止めること。
- いまの一覧に `*` を付けずに候補を並べる（どれが現在値か分からなくなる）。
- `--check` の確認対象が無いときに、存在しないモデル ID を書き込む（確認できないときは、その旨を伝える）。
- ハーネス間で model id を写す。ユーザが slug を言っていなければ作らない。同じ要素について聞き直すのは1回だけである。
- 設定ファイルを `source` したり、シェル断片を値として書き込む（値はトークンとしてのみ扱う）。
- 翻訳設定を `models.conf` に書くこと。一覧の質問の途中で翻訳設定を聞くこと。
