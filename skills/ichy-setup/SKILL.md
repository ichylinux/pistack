---
name: ichy-setup
description: Configure the provider, model, and effort (thinking level) for each pistack role, plus the per-host model slug. Also record a project's ADR canonical language, translation language, and translation directory in that project's .pistack/config, separate from the models file. PdM is ichy-mode, implementer is ichy-execute / ichy-fix, reviewer is ichy-review, staff is ichy-cleanup, and techlead is ichy-retrospective. Use when asked to set or inspect role models (モデルを設定, モデルの設定, ロールごとのモデル, エフォートを変える, PdM のモデル, 実装者のモデル, レビューワのモデル, 使用モデルを確認, ホストのモデル slug) or ADR translation settings (翻訳の言語, 翻訳版の保存先, ADR の英語版).
---

# ichy-setup

ロールごとに **provider / model / effort** と、ホスト固有のモデル slug を設定する。値は設定ファイルに保存し、`ichy-mode` の子起動が読む。スキル本体は対話で値を決め、決定論的な読み書きはスクリプトに任せる。

ホスト差分（判定順、セクション名、フィールド名、モデル解決の優先順、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。この SKILL.md はロールとコマンドの意味だけを持つ。

## ロール

| ロール | 使うスキル | 適用方法 |
| --- | --- | --- |
| `pdm` | `ichy-mode` 本体（親） | 次に PdM を起動するときのモデル引数（実行中は `/model` で変える） |
| `implementer` | `ichy-execute` / `ichy-fix` | 子起動時の provider / model / effort、またはホスト固有のモデル slug |
| `reviewer` | `ichy-review` | 同左 |
| `techlead` | `ichy-retrospective` | 同左 |
| `staff` | `ichy-cleanup` | 同左。入居条件は、判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ。cleanup は不可逆削除と削除コミットを行うため、軽い作業ではなく、判断がスクリプト側にあるので staff に載せる。 |

5ロールとも、モデルの指定方法（provider / model / effort か、ホスト固有のモデル slug か）は `HOSTS.md` に従う。`pdm` は親、`implementer` は `ichy-execute` / `ichy-fix`、`reviewer` は `ichy-review`、`techlead` は `ichy-retrospective`、`staff` は `ichy-cleanup`。`fix` は実装作業なので `implementer` を使う。`retro` はレビューした本人の自己評価を避けるため `reviewer` と分ける。

設定は**1ファイル**。`show` の `host:` が今のホストで、書き込み先は `HOSTS.md` のモデル節に従う。

## 設定ファイル

```text
explicit:  ${ICHY_SETUP_CONFIG}
default:   ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
```

- ホスト判定は `ichy-models.sh host`。
- 判定順（`ICHY_SETUP_HOST` の上書きを含む）は `HOSTS.md` を見る。
- 通常は質問せず、検出結果を使う。
- セクションとフィールド名は `HOSTS.md` のモデル節を見る。`get` と `set` はそのフィールドのセクションを読む。
- 旧い分割設定ファイル（`models-*.conf`）は初回に `models.conf` へ畳み、消す。見出しの無い行は、モデル slug をそのセクション、それ以外を既定セクションとして読む。
- 形式は `role_field=value` の行（例: `reviewer_model=<model>`）。**source しない**。値は安全な文字種に限定して検証する。
- `provider` を設定するときは `model` も必須（ホストの制約。詳細は `HOSTS.md`）。ただし `provider=inherit` は model を要求しない。
- provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`。
- ホスト固有のモデル slug は1つ書く（例は `HOSTS.md` のモデル表を見る）。空白や括弧付きのパラメータは不可。ホスト固有のモデル slug 用フラグは provider と model を要求しない。ホスト間で model id を写さない。
- 空文字を渡すとそのキーを消す（例: `--provider "" --model ""`、ホスト固有のモデル slug を空にする）。ロール単位で消すなら `unset`。
- 親を継承する選択は、キーを消すだけでなく `inherit` として残す。`role_field=inherit` は「親セッションを使う」の記録で、`get` は未設定と同じ exit 1 を返し、子起動は親にフォールバックする。`show` はそのセルを `inherit`、`launch` は argv からその項目を落とす。
- `fallback` は利用上限の代替列である。カンマ区切りの `<provider>/<model>` と `inherit` を、探索順に書く。未設定が既定で、未設定なら子の起動は現状のまま何もしない。値 `inherit` は列の1件なので、`get` は exit 0 で `inherit` を返す。空文字はそのキーを消す。`launch` の argv には入れない。置き場所と選出は HOSTS.md を見る。
- 設定例（実在のモデル ID ではない）: `implementer_fallback=<provider>/<model>,inherit`
- `pool` / `cursor_pool` / `claude_pool` は、ロールごとの候補の列である（対象は `implementer` / `reviewer` / `techlead` / `staff`。`pdm` は持てない）。要素の書式（`provider/model` か slug か）は、ホストごとに HOSTS.md のモデル節に従う。具体値だけを書く（`inherit` は不可）。先頭が一次（既定）になり、子を起動するたびに PdM が難易度でこの列から1件を選ぶ。列の無いロールは単一値をそのまま使う。列があるときは、単一値も先頭から決まる。`provider/model` の要素の `@` はモデル ID の一部である（例: `cursor/claude-opus-5.5@300k`）。プールは effort を持たない（列があるロールの thinking は未設定で、起動ごとに PdM が決める）。`pi --list-models` に無い要素は、列を返すときに外れる（保存値は書き換えない）。空文字と `unset` は列を消す。置き場所、arena での使い方（候補は列の先頭3件）、judge の選び方、選出は HOSTS.md を見る。
- 設定例（実在のモデル ID ではない）: `implementer_pool=<provider>/<model>, <provider>/<model>`、`implementer_claude_pool=<slug>, <slug>`
- `strength_min` / `strength_max` は、PdM のモデルを基準にした子のロールの強さの下限と上限である（対象は `implementer` / `reviewer` / `techlead` / `staff`。`pdm` は基準なので持てない）。値は `weaker`（基準より弱い）/ `same`（同等）/ `stronger`（基準より強い）の3水準で、`inherit` は不可。下限が上限より上になる組は拒否する。全ホスト共通の値で、`set <role> --strength-min <ラベル> --strength-max <ラベル>` で書き、空文字で既定に戻す。未設定のときの既定は `reviewer` と `techlead` が `same`〜`stronger`、`implementer` と `staff` が `weaker`〜`same` で、`get` は保存値か既定を exit 0 で返す。対話の手順（下の「手順」）では聞かない。頼まれたときだけ `set` で書く。置き場所と基準モデルの取り方は HOSTS.md を見る。
- 設定例: `reviewer_strength_min=same`、`reviewer_strength_max=stronger`
- `inherit` は予約値（同名の model / slug は設定できない）。
- 設定がないロールは親セッションを継承する（解決順は `HOSTS.md`）。`techlead` も同じで、未設定なら `reviewer` にフォールバックせず親を継承する。ホスト固有のモデル slug が無いロールは `model` を省き、親のモデルを継承する。

## 優先順位

子起動時のモデル解決の優先順（明示 env > ロール設定 > 親の継承）と、ホストごとの env / フィールド名は `HOSTS.md` を見る。`provider` だけが決まって `model` が無いときの扱いも同じ節に従う。

## 手順

1. **現状を見る**
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh show
   ```
   - 先頭に `host:`（検出ホスト）と `config:`（設定ファイル）が出る。表は3セクションを出す。
2. **ホストを確定する（質問しない）**
   - `show` の `host:` をそのまま使う。書き込み先は `HOSTS.md` のモデル節に従う。明示フラグの扱いも同じ節に従う。
   - 検出が実態と違うとユーザが言ったときだけホストの上書きを付ける（値は `HOSTS.md` を見る。この確認のために質問を増やさない）。
3. **ロールごとに1問ずつ聞く**
   - 順序は `pdm` → `implementer` → `reviewer` → `techlead` → `staff`。**1メッセージで1ロールだけ**聞き、回答が返ってから次を聞く（5ロールをまとめて聞かない）。
   - 質問の本文は3行以内: (a) そのロールが何をするか（`pdm`=ichy-mode 本体 / `implementer`=ichy-execute・ichy-fix / `reviewer`=ichy-review / `techlead`=ichy-retrospective / `staff`=ichy-cleanup）、(b) 現在値。
   - 候補の行はコードブロック（```` ```text ````）に入れる。裸で書くとマークダウンの番号付きリストとして描画され、番号が振り直されて `*` の行が崩れる。番号は**縦に1行1件**（例: `*2. ` / ` 3. `）。1行に2件以上並べない。「変更しない」とは書かない（いまの設定を変えない、と読めて紛らわしいため）。
   - いまの設定と同じ候補には、番号の前に `*` を付ける。付かない行は桁を揃えるため空白1つで始める。現在値が未設定か `inherit` なら、`親継承` の行に `*` を付ける。プールがあるときは、現在のプールの各要素のモデル名が一致する行に `*` を付ける（要素の数だけ `*` がありうる）。
   - そのロールで聞く項目は `HOSTS.md` のモデル節で決まる。フィールド名も同じ節を見る。ホスト間で model id を写さない。
   - effort は聞かない。プールの要素に `@<effort>` を付けない（要素の `@` はモデル ID の一部として読まれる）。単一値は、ユーザが確定する値に `@<effort>` を書いたときだけ `--thinking` に渡す。
   - プールを持てるロール（`implementer` / `reviewer` / `techlead` / `staff`）は、第1段（モデル名）も第2段（実候補）も番号をカンマで並べて複数選べる（選んだ順がプールの順）。質問の本文にその旨を書く。`pdm` はプールを持てないので1件で終わる。
   - 選択は番号をカンマで並べて行う。プールの要素になる値（`provider/モデルID` か slug）は、選んだものだけである。どちらの聞き方かは `HOSTS.md` のモデル節に従う。
   - 一覧 CLI があるホストでは2段で確定する。モデル名は `candidates` が作り、スキルは作り直さない。
     1. 第1段は `candidates` のモデル名を全件、番号付きで出す。最後の番号を `親継承` にする。プールを持てるロールでは、番号をカンマで並べて複数選べる（例: `25, 46, 9`）。選んだ順がプールの順である。`pdm` は1件だけ選ぶ。現在のプール（無ければ単一値）の各要素のモデル名を含む行に `*` を付ける。
     2. 選ばれたモデル名ごとに、選んだ順に第2段を出す。`candidates --name "<選んだモデル名>" --annotate` の実候補を全件、同じ番号の形で出す。3列目（家族と種類）は注記として `composer-2.5:slow  [composer-2-5, slow]` のように同じ行に添える。候補は減らさない（別表記·:fast·:slow·@300k もすべて出す）。プールを持てるロールでは、この段も番号をカンマで並べて複数選べる（例: ` 1, 5`）。選ばれた `provider/モデルID` がそのままプールの要素になる。`pdm` は1件だけ選ぶ。第2段に `親継承` は置かない。`*` は、現在のプールの要素と同じ provider とモデル ID の組に付ける。同じモデル ID を別の provider から選んでよい（例: provider A の `opus` と provider B の `opus`）。完全に同じ `provider/モデルID` の重複だけを取り除く（先に選んだものを残す）。
     3. 同じモデル名を第1段で複数回選んでもよい（その回数だけ第2段を出し、異なる provider を拾える）。`pdm` は単一選択のまま、1件確定したところで終わる。それ以外は、全モデル名の第2段が終わったところで、確定した順にプールとして書き込む。第1段で `親継承` を選んだら、そのロールは親継承で終わる（第2段を出さない）。
   - 一覧 CLI が無いホストは2段にしない。`candidates` は使わない（コマンドは前提不足で止まる）。slug を推測して並べない。1メッセージで slug を書いてもらう。プールを持てるロールでは、slug をカンマ区切りで複数書ける（書いた順がプールの順）。`pdm` は1件だけ書いてもらう。最初の質問の番号は `親継承` だけである。
   - ユーザが「おまかせ」「残りも同じで」と言ったら、以降のロールは同じ値で埋めて質問を打ち切る。
4. **値を決める（質問の中で）**
   - ユーザが値を指定したらそれを使う。推測でモデル ID や slug を作らない。
   - 一覧 CLI があるホストの候補は `candidates` の出力を全件使う。数件に絞らない。全件を出す。モデル名の作り直しはしない。
   - 一覧 CLI が無いホストでは、ユーザが書いた slug をそのまま使う。一覧は出さない。
   - どのホストに一覧 CLI があるかは `HOSTS.md` のモデル節に従う。
   - effort は聞かない。プールの要素には `@<effort>` を付けない。単一値は、ユーザが確定する値に `@<effort>` を明示したときだけ `--thinking` に渡す。明示が無ければ `--thinking` を付けない。明示された段は、設定節が許す段だけを付ける。
   - `--check` は provider / model の実在確認だけを行う。ホスト固有のモデル slug は対象外。
5. **書き込む**（各ロールの回答直後でよい）
   `親継承` を選んだら（`*` が付いていても選び直しとして同じ扱い）、継承したことを設定ファイルに残し、同じロールのプールも空にする（プールが残ると先頭が一次として読まれ、親継承にならないため）。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> --inherit
   bash <skill-dir>/scripts/ichy-models.sh set <role> --<プールのフラグ> ""
   ```
   - 2つは別々に実行する（`--inherit` とプールのフラグは1回に併記できないため）。プールが無いロールでも2つ目は何もしないので、そのまま実行する。`pdm` では実行しない（プールを持てない）。
   - `--inherit` は選択中のホストのセクションに親継承を記録する（フィールドは `HOSTS.md` のモデル節を見る）。値の指定（`--provider` など）とは併用できない。
   - `unset` は従来どおりキーを消す。継承の記録を残すのは `--inherit` だけ。
   候補を2件以上確定したら、確定した順にプール（列）として書く。どのフラグを使うかは、検出ホストのモデル節（HOSTS.md）に従う。1件なら単一値として書き、同じロールのプールを空にする（プールが残ると先頭が一次として読まれるため）。空にする指定と単一値の指定は、1回の実行にまとめる。空にする指定は `pdm` では実行しない（プールを持てない）。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> --<プールのフラグ> "<要素>, <要素>"
   bash <skill-dir>/scripts/ichy-models.sh set <role> --<プールのフラグ> "" --<単一値のフラグ> "<値>"
   ```
   値を決めたとき、provider / model は次を実行する。`--thinking` は、ユーザが `@<effort>` を明示したときだけ付ける。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> \
     --provider "<provider>" --model "<model>" --check
   ```
   利用上限の代替列を書くときは、次を実行する。実在しないモデル ID は推測で書かない。プールの要素に `@<effort>` は付けない。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> --fallback "<provider>/<model>,inherit"
   bash <skill-dir>/scripts/ichy-models.sh set <role> --pool "<provider>/<model>, <provider>/<model>"
   ```
   ホスト固有のモデル slug を設定するときは、検出ホストのフラグ**1つだけ**で1回実行する。フラグ名は `HOSTS.md` のモデル節に従う。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> --<slug フラグ> "<slug>"
   ```
   - 1回の実行でフラグを1つだけ渡す。他ホストの slug フラグは検出ホストと違うセクションを指すと exit 2 になる（書き込み先を意図するときは `HOSTS.md` のモデル節に従って明示する）。
   - `--thinking` は `--effort` でもよい。
   - provider が不要（`provider/model` 形式の model を使う等）なら `--provider` を省く。
   - 項目単位で継承する（model は決め打ち、effort だけ親）なら、その項目に `inherit` を渡す（例: `--thinking inherit`）。
   - provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`。
   - `--check` が確認対象の不在で exit 3 になったら、ユーザに一言断って `--check` なしで書き、`show` で結果を見せる（黙って飛ばさない）。ホスト固有のモデル slug の確認には使わない。`inherit` は検証対象が無いので `--check` を付けない。
6. **確認して伝える**
   - 再度 `show` を実行し、設定したロールの行が意図どおりか確認する。
   - 設定は次回の子起動から効く。PdM は実行中に変えられないので、`show` の起動コマンド（または `/model`）を案内する。
   - ホストごとの反映先と `launch` の使い方は `HOSTS.md` を見る。
   - `validate` で3セクションの整合を確認できる。

## スクリプト

```bash
bash <skill-dir>/scripts/ichy-models.sh <command>
```

| コマンド | 用途 |
| --- | --- |
| `show [--host H]` | 検出したホスト、設定パス、ロール表、PdM 起動コマンド、各セクションのモデル slug を表示 |
| `host` | 検出したホスト id だけを表示 |
| `path [--host H]` | 設定ファイルのパスだけを表示（ホストはパスを変えない） |
| `get <role> <field> [--host H]` | 値を1つ表示（未設定は exit 1。`inherit` も未設定と同じ exit 1。`fallback` の `inherit` だけは exit 0 で `inherit` を返す）。プール系のフィールド（`pool` と、ホスト固有の列）は列をそのまま返す（PdM が難易度で選ぶ元）。ホスト固有の単一値は、列があるとき列の先頭を返す |
| `set <role> [--provider P] [--model M] [--thinking L\|--effort L] [--cursor-model S] [--cursor-pool LIST] [--claude-model S] [--claude-pool LIST] [--fallback LIST] [--pool LIST] [--strength-min L] [--strength-max L] [--inherit] [--check] [--host H]` | 値を書き込む。`--strength-min` / `--strength-max` は強さの幅（`weaker` / `same` / `stronger`。空文字で既定。`pdm` と逆転は exit 2）。プール系のフラグは候補の列（空文字で解除。`pdm` には exit 2 で拒否）。ホスト固有のモデル slug は provider と model を要求しない。slug フラグが検出ホストと違うセクションを指すときは exit 2（書き込み先は `HOSTS.md` のモデル節に従って明示する）。`--inherit` は選択中のホストのセクションに親継承を記録する（値オプションとは併用不可）。`--fallback` は代替列で、空文字はそのキーを消す |
| `unset <role> [--host H]` | そのロールのキーを消す（ホスト固有のモデル slug と、`pool` / `cursor_pool` / `claude_pool`、`strength_min` / `strength_max` を含む） |
| `range <role>` | 強さの幅と基準を表示する（`min=` / `max=` / `origin=` / `baseline=` / `baseline_effort=` / `source=` / `apply=`。`pdm` は exit 2。基準は ichy-mode 開始時スナップショットのみ。`HOSTS.md` を見る） |
| `launch <role> [--host H]` | そのホスト向けのモデル指定を表示（未設定なら `inherit`。詳細は `HOSTS.md`） |
| `validate [--host H]` | 設定ファイルの全セクションを検証（不正なら exit 2） |
| `candidates [--name N] [--provider P] [--annotate]` | モデル名の一覧を出す（引数なし。同じモデル名は1行、provider は同じ行）。`--provider` はその provider の実モデル ID。`--name` はそのモデル名の実候補（provider とモデル ID）。`--annotate` は `--name` と一緒に使い、3列目に家族と種類を出す（`composer-2.5:slow` → `composer-2-5, slow`）。一覧 CLI が無いホスト、一覧コマンドの不在、一覧コマンドの失敗は exit 3。出どころは `HOSTS.md` のモデル節に従う |

フィールドは `provider` / `model` / `thinking` / `fallback` / `pool` / `cursor_pool` / `claude_pool` / `strength_min` / `strength_max` と、ホスト固有のモデル slug（`effort` は `thinking` の別名。名前は `HOSTS.md` のモデル表）。`strength_min` / `strength_max` 以外のどのフィールドも値 `inherit` を取れる。provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`。`--check` は provider / model と、`fallback` の具体エントリの実在確認を見る（`inherit` は検証しない。`pool` の要素は検証しない）。ホスト指定は検出の上書きで、省略時は環境から自動判定する。終了コード: `0` 成功 / `1` 未設定（`get`）/ `2` 引数・検証エラー / `3` 前提不足（`--check` の確認対象不在、または `candidates` の一覧コマンド不在・失敗・一覧 CLI の無いホスト）。

## ADR の翻訳設定

モデル設定とは別である。プロジェクトの `<repo>/.pistack/config` に書き、`models.conf` には書かない。グローバルなモデル設定ファイルは変えない。

キーは `adr_canonical_lang`、`adr_translation_lang`、`adr_translation_dir` の3つである。3つ揃ったときだけ翻訳設定がある。ファイルが無い、または3キーがすべて無いときは `absent` である。

ロールの質問の途中では聞かない。翻訳設定を頼まれたときだけ、次を実行する。

```bash
bash <skill-dir>/scripts/adr-config.sh set --root <repo> \
  --canonical-lang ja --translation-lang en --translation-dir docs/adr/en
bash <skill-dir>/scripts/adr-config.sh show --root <repo>
```

- 言語コードは空でなく、英小文字の短いトークンである。原本と翻訳で同じ言語は拒否する。`ja` と `en` がいま使う値である。
- 保存先は ADR ディレクトリ `docs/adr` の直下にある別ディレクトリだけである。`docs/adr/en` は許す。絶対パス、`..`、空、`docs/adr` そのもの、その祖先、より深いパス、`docs/adr` の外、`.git` と `.pistack` の配下は拒否する。
- `set` は3つを同時に渡す。`unset` は3キーだけ消し、他の行は残す。
- `path` は設定ファイルのパスを出す。ファイルが無くても作らない。
- `get` のフィールドは `canonical_lang`、`translation_lang`、`translation_dir` である。未設定は exit 1。
- ファイルは source しない。symlink の `.pistack` や設定ファイルには書かない。

## やらないこと

- 子起動スクリプトや他の SKILL.md を直接編集してモデルを埋め込む（設定はこのスキルに集約する）。
- ユーザの確認なしに `unset` や上書きをする。
- 親継承を選んだときにキーを消すだけにする（`--inherit` で `inherit` を記録し、意思をファイルに残す）。
- 別ホストのセクションの値を暗黙に変える（slug フラグが検出ホストと違うセクションを指すと exit 2。書き込み先を意図するときは `HOSTS.md` のモデル節に従って明示する）。
- 1メッセージで複数ロールをまとめて聞く（1問1ロールで進める）。
- 候補を数件に絞ること。一覧 CLI があるホストでは `candidates` の全件を出す。
- effort を聞くこと。プールの要素に `@<effort>` を付けること。
- 一覧 CLI が無いホストの slug を推測して並べること。
- `pdm` で番号をカンマで並べて複数選ぶこと（`pdm` はプールを持てないので1件だけ）。
- プールを持てるロール（`implementer` / `reviewer` / `techlead` / `staff`）で、複数選べることを伝えずに第1段で1件だけ聞くこと。第2段でも複数選べることを伝えること。
- 同じモデル名の第2段で、別の provider の候補を選ぶことを禁じること（同じモデルを2つの provider から選ぶ等）。同じ `provider/モデルID` の重複だけを取り除く。
- いまの設定に `*` を付けずに候補を並べる（どれが現在値か分からなくなる）。
- `--check` の確認対象が無いときに、存在しないモデル ID を書き込む（確認できないときは、その旨を伝える）。
- ホスト間で model id を写す。ユーザが slug を言っていなければ作らない。同じ要素について聞き直すのは1回だけである。
- `--check` でホスト固有のモデル slug を確認したことにする。slug の確認に CLI が無い場合は、確認していないと伝える。
- 設定ファイルを `source` したり、シェル断片を値として書き込む（値はトークンとしてのみ扱う）。
- 翻訳設定を `models.conf` に書くこと。ロールの質問の途中で翻訳設定を聞くこと。
