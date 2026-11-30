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

## 設定ファイル

```text
${ICHY_SETUP_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack/models.conf}
```

- 形式は `role_field=value` の行（例: `reviewer_model=claude-sonnet-5`）。**source しない**。値は安全な文字種に限定して検証する。
- `provider` を設定するときは `model` も必須（pi は `--provider` に `--model` を要求する）。
- `cursor_model` は Cursor のモデル slug を1つ書く（例: `claude-opus-5-5-xhigh`）。空白や括弧付きのパラメータは不可。`--cursor-model` は provider と model を要求しない。Pi の model id は写さない。
- 空文字を渡すとそのキーを消す（例: `--provider "" --model ""`、`--cursor-model ""`）。ロール単位で消すなら `unset`。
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
   - `config:` のパス、ロールごとの表、PdM の起動コマンド、`cursor_model` が出る。
2. **対象ロールを確認する**
   - ユーザが指定していなければ1問だけ聞く（`pdm` / `implementer` / `reviewer`、複数可）。「全部」と言われたら3ロール。
3. **値を決める**
   - ホストを1つ決める。Task と subagent_type `ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-cleanup` があるなら `cursor_model` を書く。無ければ Pi の provider / model / thinking を書く。
   - ユーザが値を指定したらそれを使う。Pi の model id を `cursor_model` に写さない。slug を作らない。ユーザが slug を言っていなければ1回だけ聞く。
   - Pi で指定が無ければ `pi --list-models` を実行し、候補を数件に絞って提示する。全件を貼らない。
   - effort は `off` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`。指定が無ければ現状維持（未設定なら親を継承）。
   - 推測でモデル ID を作らない。`--check` は Pi の model だけを確認する。`cursor_model` は対象外。
4. **書き込む**
   Pi は次を実行する。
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
   - `--check` が pi 不在で exit 3 になったら、ユーザに一言断って `--check` なしで書き、`show` で結果を見せる（黙って飛ばさない）。`cursor_model` の確認には使わない。
5. **確認して伝える**
   - 再度 `show` を実行し、設定したロールの行が意図どおりか確認する。
   - Pi の子（実装者・レビューワ）は**次回の dispatch から**効く。Cursor の `cursor_model` は次の Task から効く。PdM は実行中に変えられないので、Pi は `show` の起動コマンド（または `/model`）、Cursor は `launch <role> --host cursor` を案内する。
   - `validate` で設定ファイル全体の整合を確認できる。

## スクリプト

```bash
bash <skill-dir>/scripts/ichy-models.sh <command>
```

| コマンド | 用途 |
| --- | --- |
| `show` | 設定パス、ロール表、PdM 起動コマンド、ロールごとの `cursor_model` を表示 |
| `path` | 設定ファイルのパスだけを表示 |
| `get <role> <field>` | 値を1つ表示（未設定は exit 1） |
| `set <role> [--provider P] [--model M] [--thinking L\|--effort L] [--cursor-model S] [--check]` | 値を書き込む。`--cursor-model` は provider と model を要求しない |
| `unset <role>` | そのロールのキーを消す（`cursor_model` を含む） |
| `launch <role> [--host pi\|cursor]` | `pi` は `pi` の起動コマンド。`cursor` は `cursor-model: <slug>`、未設定なら `cursor-model: inherit` |
| `validate` | 設定ファイル全体を検証（不正なら exit 2） |

フィールドは `provider` / `model` / `thinking` / `cursor_model`（`effort` は `thinking` の別名）。`--check` は Pi の model だけを見る。終了コード: `0` 成功 / `1` 未設定（`get`）/ `2` 引数・検証エラー / `3` `--check` 用の pi 不在。

## やらないこと

- `dispatch.sh` や他の SKILL.md を直接編集してモデルを埋め込む（設定はこのスキルに集約する）。
- ユーザの確認なしに `unset` や上書きをする。
- 存在しないモデル ID を `--check` なしで書き込む（pi 不在で確認できないときは、その旨を伝える）。
- Pi の model id を `cursor_model` に写す。ユーザが slug を言っていなければ作らず、1回だけ聞く。
- `--check` で `cursor_model` を確認したことにする。`cursor` や `agent` の CLI は呼ばない。
- 設定ファイルを `source` したり、シェル断片を値として書き込む（値はトークンとしてのみ扱う）。
