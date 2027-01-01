# セットアップの詳細

`scripts/link.sh` のリンク先と、ハーネスごとの仕組み。内部の設計であり、利用者向けの README には置かない。

- コマンド: `~/.local/bin/<name>`（`PISTACK_BIN_DIR` で変更可）へ `bin/ichy-durable` をリンクする
- Pi スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>` として登録される。リンクされるのは `ichy-mode`、`ichy-setup` の2つだけで、内部スキルは配布されない
- Pi 拡張: `~/.pi/agent/extensions/<file>.ts`（`PI_EXTENSIONS_DIR` で変更可）。`link.sh` が `extensions/*.ts` / `*.js` を 1 ファイル 1 拡張としてリンクする
- Cursor スキル: `~/.cursor/skills/<name>`（`CURSOR_SKILLS_DIR` で変更可）。リンクされるのは `ichy-mode`、`ichy-setup` の2つだけで、内部スキルは配布されない
- Claude Code スキル: `~/.claude/skills/<name>`（`CLAUDE_SKILLS_DIR` で変更可）→ `/skill-<name>` として解決される。リンクされるのは `ichy-mode`、`ichy-setup` の2つだけで、内部スキルは配布されない
- サブエージェント定義は、Cursor にも Claude Code にも配布しない。Cursor の `/` の候補は `~/.cursor/agents` と `~/.claude/agents` の定義を全件載せ、定義の側では隠せないためである。旧版が `~/.cursor/agents`（`CURSOR_AGENTS_DIR` で変更可）と `~/.claude/agents`（`CLAUDE_AGENTS_DIR` で変更可）に作ったワーカー5つの `.md` のリンクは、`./scripts/link.sh`（または `./scripts/link.sh --unlink`）で外れる。外すのはこのリポジトリの `agents/<name>.md` を指すリンクだけで、実体や別の場所を指すリンク、ほかの定義には触らない。5つの名前の位置に実体や別の場所を指すリンクが残っていても、`link.sh` は失敗しない（通常実行と `--dry-run` は `skip:` を出すだけである）
- 配布リンクされるのは `ichy-mode`、`ichy-setup` の2つだけである。内部スキル8つ（`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`）は3ハーネスともリンクされず、スラッシュ候補に出ない。旧版が作った古い内部スキルのリンクは `./scripts/link.sh`（または `./scripts/link.sh --unlink`）で外れる。サブエージェントはリポジトリの `skills/<name>/SKILL.md` を絶対パスで読む
- タイトルの hook（Claude Code）: `~/.claude/hooks/pistack-title.mjs`（`CLAUDE_HOOKS_DIR` で変更可）へリンクし、`~/.claude/settings.json`（`CLAUDE_SETTINGS_FILE` で変更可）の `hooks` に登録する
- タイトルの hook（Cursor）: `~/.cursor/hooks/pistack-title.mjs`（`CURSOR_HOOKS_DIR` で変更可）へリンクし、`~/.cursor/hooks.json`（`CURSOR_HOOKS_FILE` で変更可）に登録する
- hook の登録は node で行う。node が無いときは登録を飛ばして警告を出す。登録は何度実行しても1件ずつで、他の hook と設定キーは残す。`--unlink` は自分の登録だけを外す。設定ファイルが JSON として読めないときは書き換えず exit 1
- ハーネス差分（呼び出し記法、サブエージェントの起動方法、Task のパラメータ、モデル解決、ネスト禁止、リンク先）は `shared/hosts.md` が正本。各スキルは同じディレクトリの `HOSTS.md`（symlink）を読む
- Pi への反映には `/reload`（または再起動）が必要。エディタで `/skill:` まで打つと候補に出る。

## Cursor 向けの補足

- `.cursor-plugin` としては配布しない。`link.sh` のユーザーディレクトリリンクだけを配る
- リポジトリ内に `.cursor/skills` と `.cursor/agents` を置かない（clone 先に効かない複製を増やさない）。`link.sh` 後、スキルは `~/.cursor/skills` と `~/.agents/skills` のリンクから読まれる
- Cloud Agents では、Cursor の環境設定で対応する。`models.conf` の同期は `shared/hosts.md` の「Cursor Cloud Agent と models.conf」に従う。同期で複数のコンテナが同じ名前になるので、ホスト名（`machine_name`）は設定しない（`shared/hosts.md` の「ホスト名」）
- Cursor は `~/.agents/skills` も読む。両方へリンクするとローカルのスキルメニューに同じ名前が 2 回出ることがある。呼び出しは各スキル見出しの通り（Pi は `/skill:<name>`、Cursor は `/ichy-*`）

## Claude Code 向けの補足

- スキルは `~/.claude/skills/<name>` から `/skill-<name>` で呼ぶ（`claude --help` の `--bare` 説明にあるとおり、`/skill-<name>` 形式で解決される）
- ハーネス検出は `CLAUDECODE` env で行う。Task + `subagent_type` を持つため、`CLAUDECODE` を見ずに Cursor と判定すると誤認する（順序は `shared/hosts.md`）
- サブエージェントの起動は `Agent` ツール（`Task` は 2.1.63 以降の別名）。`subagent_type` は組み込みの `general-purpose` で、役割はプロンプトの先頭で渡す SKILL.md の絶対パスで決まる（Cursor は `generalPurpose`）
- ネスト禁止は、タスク文の「サブエージェントを起動しない」だけで担保する。機械的な禁止は無い
- Task 呼び出し単位で `model` を渡せる。優先順は `ICHY_MODE_CLAUDE_MODEL` > PdM が `ichy-setup` の `[claude]` の一覧（`claude_pool`）から選んだ slug > 親の継承
- 実機確認済み（2.1.332）: `claude -p` から `Agent` に `model: haiku` を付けて1回呼び、Task 単位の `model` 指定は受理された
