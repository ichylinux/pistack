---
name: ichy-setup
description: Configure the provider, model, and effort (thinking level) for each pistack role, and the Cursor slug cursor_model. PdM is ichy-mode, implementer is ichy-execute, and reviewer is ichy-review / ichy-fix / ichy-cleanup. Use when asked to set or inspect role models (モデルを設定, モデルの設定, ロールごとのモデル, エフォートを変える, PdM のモデル, 実装者のモデル, レビューワのモデル, 使用モデルを確認, cursor_model).
---

# ichy-setup

ロールごとに **provider / model / effort（pi の thinking level）** を設定する。値は設定ファイルに保存し、`ichy-mode` の `dispatch.sh` が子プロセス起動時に読む。Cursor では同じロールに `cursor_model`（Cursor のモデル slug）を保存する。`dispatch.sh` は `cursor_model` を読まない。スキル本体は対話で値を決め、決定論的な読み書きはスクリプトに任せる。

## ロール

| ロール | 使うスキル | 適用方法 |
| --- | --- | --- |
| `pdm` | `ichy-mode` 本体（親プロセス） | 次に PdM を起動するときの `pi` 引数（実行中は `/model` で変える） |
| `implementer` | `dispatch.sh execute` → `ichy-execute` | 子プロセスの `--provider` / `--model` / `--thinking` |
| `reviewer` | `dispatch.sh review` / `fix` / `cleanup` → `ichy-review` / `ichy-fix` / `ichy-cleanup` | 子プロセスの `--provider` / `--model` / `--thinking` |

Cursor では3ロールとも `cursor_model` を Task の `model` に使う。`pdm` は親、`implementer` は `ichy-execute`、`reviewer` は `ichy-review` / `ichy-fix` / `ichy-cleanup`。

設定は**1ファイル**。`show` の `host:`（`pi` / `cursor`）が今のホストで、そのホストのセクションの値だけを変える。

## 設定ファイル

```text
explicit:  ${ICHY_SETUP_CONFIG}
default:   ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
```

- ホスト判定は `ichy-models.sh host`（`ICHY_SETUP_HOST` > `PI_*` env > Cursor env > `pi`）。通常は質問せず、検出結果を使う。
- ファイルは `[pi]` と `[cursor]`。`provider` / `model` / `thinking` は `[pi]`。`cursor_model` は `[cursor]`。`get` と `set` はそのフィールドのセクションを読む。
- 旧 `models-pi.conf` と `models-cursor.conf` は初回に `models.conf` へ畳み、消す。見出しの無い行は、`*_cursor_model` を `[cursor]`、それ以外を `[pi]` として読む。
- 形式は `role_field=value` の行（例: `reviewer_model=claude-sonnet-5`）。**source しない**。値は安全な文字種に限定して検証する。
- `provider` を設定するときは `model` も必須（pi は `--provider` に `--model` を要求する）。ただし `provider=inherit` は model を要求しない。
- provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`。
- `cursor_model` は Cursor のモデル slug を1つ書く（例: `claude-opus-5-5-xhigh`）。空白や括弧付きのパラメータは不可。`--cursor-model` は provider と model を要求しない。Pi の model id は写さない。
- 空文字を渡すとそのキーを消す（例: `--provider "" --model ""`、`--cursor-model ""`）。ロール単位で消すなら `unset`。
- 親を継承する選択は、キーを消すだけでなく `inherit` として残す。`role_field=inherit` は「親セッションを使う」の記録で、`get` は未設定と同じ exit 1 を返し、`dispatch.sh` は親にフォールバックする。`show` はそのセルを `inherit`、`launch` は argv からその項目を落とす。
- `inherit` は予約値（同名の model / slug は設定できない）。
- Pi の設定がないロールは親セッションの `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL` を継承する。`cursor_model` が無いロールは Task の `model` を省き、親のモデルを継承する。

## 優先順位

`dispatch.sh` は次の順で1つだけ採用する。

1. 明示 env: `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`
2. このスキルのロール設定
3. 親の `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL`

`provider` だけが決まって `model` が無い場合は、警告して `provider` を捨てる（pi の制約）。

Cursor の Task `model` は `dispatch.sh` では解決しない。次の順で1つだけ使う。

1. `ICHY_MODE_CURSOR_MODEL`
2. ロールの `cursor_model`
3. 引数を省き、親のモデルを継承する

## 手順

1. **現状を見る**
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh show
   ```
   - 先頭に `host:`（検出ホスト）と `config:`（設定ファイル）が出る。表は `[pi]` と `[cursor]` の両方。
2. **ホストを確定する（質問しない）**
   - `show` の `host:` をそのまま使う。**今のホストのセクションの値だけを変える**。別セクションの値は読むだけで変えない。
   - 検出が実態と違うとユーザが言ったときだけ `--host pi|cursor` を付ける（この確認のために質問を増やさない）。
3. **ロールごとに1問ずつ聞く**
   - 順序は `pdm` → `implementer` → `reviewer`。**1メッセージで1ロールだけ**聞き、回答が返ってから次を聞く（3ロールをまとめて聞かない）。
   - 各質問は3行以内: (a) そのロールが何をするか（`pdm`=ichy-mode 本体 / `implementer`=ichy-execute / `reviewer`=ichy-review・ichy-fix・ichy-cleanup）、(b) 現在値、(c) 候補2〜4件と「変更しない（親継承）」。
   - そのロールで聞く項目はホストで決まる。
     - `host: pi` … provider / model / effort。
     - `host: cursor` … `cursor_model`（Cursor の slug）。slug を知らなければ1回だけ聞く。Pi の model id を写さない。
   - ユーザが「おまかせ」「残りも同じで」と言ったら、以降のロールは同じ値で埋めて質問を打ち切る。
4. **値を決める（質問の中で）**
   - ユーザが値を指定したらそれを使う。推測でモデル ID や slug を作らない。
   - Pi で指定が無ければ `pi --list-models` を実行し、候補を数件に絞って提示する。全件を貼らない。
   - effort は `off` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`。指定が無ければ現状維持（未設定なら親を継承）。
   - `--check` は Pi の model だけを確認する。`cursor_model` は対象外。
5. **書き込む**（各ロールの回答直後でよい）
   「変更しない（親継承）」を選んだら、継承したことを設定ファイルに残す。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> --inherit
   ```
   - `--inherit` は検出ホストのセクションだけを書く（`pi` は provider / model / thinking、`cursor` は `cursor_model`）。値の指定（`--provider` など）とは併用できない。
   - `unset` は従来どおりキーを消す。継承の記録を残すのは `--inherit` だけ。
   値を決めたとき、Pi は次を実行する。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> \
     --provider "<provider>" --model "<model>" --thinking "<level>" --check
   ```
   Cursor は次を実行する。
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set <role> --cursor-model "<slug>"
   ```
   - `--thinking` は `--effort` でもよい。
   - provider が不要（`provider/model` 形式の model を使う等）なら `--provider` を省く。
   - 項目単位で継承する（model は決め打ち、effort だけ親）なら、その項目に `inherit` を渡す（例: `--thinking inherit`）。
   - provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`。
   - `--check` が pi 不在で exit 3 になったら、ユーザに一言断って `--check` なしで書き、`show` で結果を見せる（黙って飛ばさない）。`cursor_model` の確認には使わない。`inherit` は検証対象が無いので `--check` を付けない。
6. **確認して伝える**
   - 再度 `show` を実行し、設定したロールの行が意図どおりか確認する。
   - Pi の子（実装者・レビューワ）は**次回の dispatch から**効く。Cursor の `cursor_model` は次の Task から効く。PdM は実行中に変えられないので、Pi は `show` の起動コマンド（または `/model`）、Cursor は `launch <role>` を案内する。
   - `validate` で `[pi]` と `[cursor]` の整合を確認できる。

## スクリプト

```bash
bash <skill-dir>/scripts/ichy-models.sh <command>
```

| コマンド | 用途 |
| --- | --- |
| `show [--host H]` | 検出ホスト、今のホストの設定パス、ロール表、PdM 起動コマンド、`cursor_model` を表示 |
| `host` | 検出したホスト（`pi` / `cursor`）だけを表示 |
| `path [--host H]` | 設定ファイルのパスだけを表示（ホストはパスを変えない） |
| `get <role> <field> [--host H]` | 値を1つ表示（未設定は exit 1。`inherit` も未設定と同じ exit 1） |
| `set <role> [--provider P] [--model M] [--thinking L\|--effort L] [--cursor-model S] [--inherit] [--check] [--host H]` | 値を書き込む。`--cursor-model` は provider と model を要求しない。`--inherit` は選択中のホストのセクションに親継承を記録する（値オプションとは併用不可） |
| `unset <role> [--host H]` | そのロールのキーを消す（`cursor_model` を含む） |
| `launch <role> [--host pi\|cursor]` | `pi` は `pi` の起動コマンド。`cursor` は `cursor-model: <slug>`、未設定なら `cursor-model: inherit` |
| `validate [--host H]` | 設定ファイルの両方のセクションを検証（不正なら exit 2） |

フィールドは `provider` / `model` / `thinking` / `cursor_model`（`effort` は `thinking` の別名）。どのフィールドも値 `inherit` を取れる。provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`。`--check` は Pi の model だけを見る（`inherit` は検証しない）。`--host` は検出の上書きで、省略時は環境から自動判定する。終了コード: `0` 成功 / `1` 未設定（`get`）/ `2` 引数・検証エラー / `3` `--check` 用の pi 不在。

## やらないこと

- `dispatch.sh` や他の SKILL.md を直接編集してモデルを埋め込む（設定はこのスキルに集約する）。
- ユーザの確認なしに `unset` や上書きをする。
- 親継承を選んだときにキーを消すだけにする（`--inherit` で `inherit` を記録し、意思をファイルに残す）。
- 別ホストのセクションの値を変える（`host: pi` の実行で `[cursor]` の値を変えない。逆も同じ）。
- 1メッセージで複数ロールをまとめて聞く（1問1ロールで進める）。
- 存在しないモデル ID を `--check` なしで書き込む（pi 不在で確認できないときは、その旨を伝える）。
- Pi の model id を `cursor_model` に写す。ユーザが slug を言っていなければ作らず、1回だけ聞く。
- `--check` で `cursor_model` を確認したことにする。`cursor` や `agent` の CLI は呼ばない。
- 設定ファイルを `source` したり、シェル断片を値として書き込む（値はトークンとしてのみ扱う）。
