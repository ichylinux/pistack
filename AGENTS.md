# AGENTS.md

## Git

- 常に `main` ブランチで作業し、コミットも `main` に積む。コミットの前にブランチを切らない。
- 例外は arena（ichy-mode が候補ごとに worktree とブランチを作り、`finish` で消す）と、クラウド環境（下記）である。
- プッシュは指示があるときだけ行う。

### クラウド環境

- クラウド環境（Claude Code on the web などのリモートのコンテナ）では、環境が指定した作業ブランチで作業し、コミットもそのブランチに積む。`main` には積まない。
- 作業が終わったら、指示を待たずにその作業ブランチへプッシュし、`main` 向けの PR が開いていなければ作る。コンテナは回収されると消えるため、プッシュしない変更は失われる。

#### `models.conf`（ichy-setup / ichy-mode）

- **永続の正本**はユーザストアの `/cursor/stores/user/pistack/models.conf` である。VM のディスクは回収されるので、ここに無い変更は次の Agent 起動で消える。
- **実行時に `ichy-models.sh` が読むファイル**は、通常どおり `~/.config/pistack/models.conf`（`ICHY_SETUP_CONFIG` で上書き可）である。
- Cloud Agent 環境の **`start` スクリプト**は起動のたびに `bash <repo>/scripts/cloud-models-conf.sh pull` を実行し、ユーザストアから `~/.config` へコピーする（`start` はバックグラウンドのため、エージェントは `ichy-models.sh` の先頭でもう一度 `pull` する）。
- **`ichy-models.sh` の `set` / `unset`** は書き込み後に `cloud-models-conf.sh push` を呼び、ユーザストアへ反映する。`show` / `list` / `get` / `set` / `unset` の前には `pull` する。
- 手元の Cursor ではユーザストアは無いので、`cloud-models-conf.sh` はスキップされ、従来どおり `~/.config` だけが使われる。

## 言語

- ユーザへのチャット応答は日本語で行う。クラウド環境（ユーザ単位の `~/.claude/CLAUDE.md` が無い環境）でも同じである。
- コード・コマンド・識別子・ファイルパスは英語のままでよい。
