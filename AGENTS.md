# AGENTS.md

## Git

- 常に `main` ブランチで作業し、コミットも `main` に積む。コミットの前にブランチを切らない。
- 例外は arena（ichy-mode が候補ごとに worktree とブランチを作り、`finish` で消す）と、クラウド環境（下記）である。
- プッシュは指示があるときだけ行う。

### クラウド環境

クラウド環境とは、Cursor Cloud Agent や Claude Code on the web などの、リモートのコンテナや VM を指す。

- 環境が指定した作業ブランチで作業し、コミットもそのブランチに積む。`main` には積まない。
- 作業が終わったら、指示を待たずにその作業ブランチへプッシュし、`main` 向けの PR が開いていなければ作る。実行環境は回収されると消えるため、プッシュしない変更は失われる。
- PR の見張り（CI やレビューの監視）は、既定では行わない。見張るかどうかも尋ねない。ユーザが指示したときだけ行う。

#### `models.conf`（ichy-setup / ichy-mode）

`ichy-models.sh` が読み書きするのは、どの環境でも `~/.config/pistack/models.conf` である。クラウド環境ではこのファイルも回収時に消える。残せるかどうかは環境で異なる。

| 環境 | 永続化 |
|---|---|
| Cursor Cloud Agent | ユーザストアの `/cursor/stores/user/pistack/models.conf` を正本とし、`scripts/cloud-models-conf.sh` で同期する |
| Claude Code on the web | ユーザストアが無いので同期はしない。環境設定（セットアップスクリプトなど）で `~/.config/pistack/models.conf` を用意すれば維持できる。セッション中の `set` / `unset` は環境設定に反映されないので、残す変更は環境設定にも書く |
| 手元（Cursor、Claude Code、pi） | 同期は不要。`~/.config` のファイルがそのまま残る |

Cursor Cloud Agent での同期は次のとおり。ユーザストアが無い他の環境では、`pull` も `push` も何もせずに終わる。

- **起動時**: Cursor の環境設定にある `start` スクリプト（Claude Code on the web のものではない）が `bash <repo>/scripts/cloud-models-conf.sh pull` を実行し、ユーザストアから `~/.config` へコピーする。
- **読み書きの前**: `ichy-models.sh` の `show` / `list` / `get` / `set` / `unset` / `candidates` と、`menu` の `values` / `models` / `entries` が、先に `pull` する。`start` はバックグラウンドで動き、完了前にエージェントが読むことがあるためである。
- **書き込みの後**: `ichy-models.sh` の `set` / `unset` が `push` し、ユーザストアへ反映する。
- `~/.config` のファイルを直接編集しても、次の `pull` で上書きされて消える。変更には `set` / `unset` を使う。
- ホスト名（`machine_name`）は設定しない。同期で複数のコンテナが同じ名前になり、claim とロックの判定を誤るおそれがある（`shared/hosts.md` の「ホスト名」）。
- `ICHY_SETUP_CONFIG` で別のファイルを指定したときは、`ichy-models.sh` は同期しない。

## テスト

- 全件のテストは CI（`.github/workflows/verify.yml`）が必ず実行する。手元の作業では、実装、レビュー、修正のどれでも、変更に関連するテストだけを実行すればよい。
- 関連テストは、おおまかに選ぶ。目安は、変更したスキルの `test/<スキル名>` と、`grep -l <変更したファイル名> test/*/test-*.sh` で見つかるテストである。
- 実行は `./scripts/verify.sh test/<name> test/<name>/test-<x>.sh ...` で行う。指定したテストと、構文や README などの軽い検査だけが動く。引数なしは全件である。
- テストは必ず非 root で動かす。root では権限のケースが成り立たないため、`verify.sh` は root だと失敗する。root で動くクラウド環境では、リポジトリに書き込める一般ユーザに切り替えて実行する。
- `test/ichy-mode/test-skill-shape.sh` は `python3` に `tiktoken` を要求する。手元の既定の `python3` に無いときは、Python 3.12 の venv を `PATH` の先頭に置いて実行する: `PATH="$HOME/.venvs/pistack/bin:$PATH" ./scripts/verify.sh test/ichy-mode/test-skill-shape.sh`。
  - venv が無ければ作る: `python3.12 -m venv ~/.venvs/pistack && ~/.venvs/pistack/bin/python3 -m pip install tiktoken`。リポジトリの中には作らない（`.gitignore` の対象外である）。

## 言語

- ユーザへのチャット応答は日本語で行う。クラウド環境（ユーザ単位の `~/.claude/CLAUDE.md` が無い環境）でも同じである。
- コード・コマンド・識別子・ファイルパスは英語のままでよい。
- pistack のセッションの言語は `models.conf` の `pistack.language`（`ja` / `en`、既定 `ja`）に従う。
