# pistack

ichy の Pi / Cursor / Claude Code 用スキルスタック。スキル本体はこのリポジトリで管理する。Pi では `~/.agents/skills/` へシンボリックリンクして使う。

## 由来

[poteto](https://github.com/poteto)（Lauren Tan）さんの [pstack](https://github.com/cursor/plugins/tree/main/pstack)（Cursor plugins リポジトリ内）にインスパイアされて始めたもの。

pstack はスキルを1ディレクトリに集積し、エージェントプラグイン（`/add-plugin pstack` 等）として配布する構成である。pistack は pi にプラグイン機構がないため、リポジトリ内のスキルを `~/.agents/skills/` へシンボリックリンクして配る形を採用している。

本リポジトリのコードは独自実装である。上流から文面・設計を参考にした箇所は、当該ファイル冒頭に出典（リポジトリ URL と MIT 表示）を書く。上流 pstack のスキルや設計思想は参考にさせてもらうが、上流のコピーではない。

## レイアウト

```
pistack/
├── .cursor/
│   └── agents/                 # ../../agents/<worker>.md へのリンク（ワーカー5つ、Cloud Agents 用）
├── agents/
│   ├── ichy-execute.md
│   ├── ichy-review.md
│   ├── ichy-fix.md
│   ├── ichy-retrospective.md
│   └── ichy-cleanup.md
├── shared/
│   └── hosts.md                # ホスト差分の正本（pi / Cursor / Claude Code）
├── scripts/
│   ├── link.sh                 # skills を3ホストへ、agents を Cursor と Claude Code へ、extensions を pi へリンク
│   └── verify.sh               # README 一覧・ignore・リンク・test/*/test-*.sh の機械検証
├── extensions/
│   └── pistack-title.ts        # 直近の pistack スキルをターミナルタイトルに出す（Pi 専用）
├── test/
│   ├── <skill-name>/           # スキル脚本の回帰テスト（test-*.sh はこの直下のみ）
│   └── tooling/                # 予約名: リポジトリ機械（verify 等）のテスト
├── .pistack/                   # 名前空間の根
│   ├── sessions/               # REVIEW / SPEC / ASK
│   └── retrospecives/          # RETRO（ichy-retrospective）
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        ├── HOSTS.md            # ../../shared/hosts.md への symlink
        └── scripts/            # 任意（テストは test/ へ）
```

セッションファイルは `sessions/` に置き、RETRO はその兄弟の `retrospecives/` に置く。名前空間の根を他の pistack ディレクトリと共有しない。

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
./scripts/verify.sh           # 機械検証（外部 URL は --links）
```

- スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>` として登録される（`enableSkillCommands` 既定 true）
- 拡張: `~/.pi/agent/extensions/<file>.ts`（`PI_EXTENSIONS_DIR` で変更可）。`link.sh` は `extensions/*.ts` / `*.js` を 1 ファイル 1 拡張としてリンクする
- Cursor スキル: `~/.cursor/skills/<name>`（`CURSOR_SKILLS_DIR` で変更可）
- Cursor エージェント: `~/.cursor/agents/<stem>.md`（`CURSOR_AGENTS_DIR` で変更可）。`link.sh` がワーカー5つの `.md` をリンクする
- Claude Code スキル: `~/.claude/skills/<name>`（`CLAUDE_SKILLS_DIR` で変更可）→ `/skill-<name>` として解決される
- Claude Code エージェント: `~/.claude/agents/<stem>.md`（`CLAUDE_AGENTS_DIR` で変更可）。`link.sh` がワーカー5つの `.md` をリンクする
- ホスト差分（呼び出し記法、子の起動方法、Task のパラメータ、モデル解決、ネスト禁止、リンク先）は `shared/hosts.md` が正本。各スキルは同じディレクトリの `HOSTS.md`（symlink）を読む
- Pi への反映には `/reload`（または再起動）が必要。エディタで `/skill:` まで打つと候補に出る。
- `scripts/verify.sh` は bash 3.2（macOS 既定）でも動く必要がある（bash 4+ 構文は `verify.sh` が FAIL させる。空配列の `"${arr[@]}"` は `set -u` 下で 3.2 ではエラー）。拡張の回帰テストは node 22.6+（TypeScript stripping）を要求する。手元で確かめるには:

  ```bash
  ./scripts/verify-bash32.sh   # docker 必須。コンテナ内で verify.sh を実行する
  ```

Cursor 向けの補足:

- `.cursor-plugin` としては配布しない。`link.sh` のユーザーディレクトリリンクと、リポジトリ内 `.cursor/agents/` のシンボリックリンクだけを配る
- スキルはリポジトリ内に `.cursor/skills` を置かない（clone 先に効かない複製を増やさない）。`link.sh` 後は `~/.cursor/skills` と `~/.agents/skills` のリンクから読まれる
- Cloud Agents は `~/.cursor/agents` を読まない。ワーカー用 `.md` はプロジェクトの `.cursor/agents/` リンクが必要（上記 `CURSOR_AGENTS_DIR` へのリンクはローカルエディタ向け）
- Cursor は `~/.agents/skills` も読む。両方へリンクするとローカルのスキルメニューに同じ名前が 2 回出ることがある。呼び出しは各スキル見出しの通り（Pi は `/skill:<name>`、Cursor は `/ichy-*`）

Claude Code 向けの補足:

- スキルは `~/.claude/skills/<name>` から `/skill-<name>` で呼ぶ（`claude --help` の `--bare` 説明にあるとおり、`/skill-<name>` 形式で解決される）
- ホスト検出は `CLAUDECODE` env で行う。Task + `subagent_type` を持つため、`CLAUDECODE` を見ずに Cursor と判定すると誤認する（順序は `shared/hosts.md`）
- 子の起動は `Agent` ツール（`Task` は 2.1.63 以降の別名）。`subagent_type` は `agents/*.md` の `name`
- ネスト禁止は `agents/*.md` の `disallowedTools: Agent` で機械的に担保する。Cursor はこの未知キーを捨てるので、共有ファイルのままでよい
- Task 呼び出し単位で `model` を渡せる。優先順は `ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 親の継承。設定は `ichy-setup` の `[claude]` セクションを使う
- 実機確認済み（2.1.332）: `claude -p` から `Agent` を `subagent_type: ichy-review` / `model: haiku` で1回呼び、子は `NO_NEST`（`Agent` / `Task` を持たず `Read` のみ）を返した。Task 単位の `model` 指定は受理され、`disallowedTools: Agent` は効いている

## pistack スキルの表示

`extensions/pistack-title.ts` は、直近に実行した pistack スキルをターミナルのウィンドウタイトルに出す。実行が終わっても戻さない。例外は ichy-mode が子を動かしている間だけで、その間は子のスキル名とモデルに差し替え、子が終わると ichy-mode に戻す。

```text
π - pistack                    # スキル未実行（pi の既定タイトル。拡張は触らない）
π - pistack · ichy-review      # ichy-review の実行中 / 実行後
π - pistack · ichy-execute cursor/grok-4.7@500k high  # ichy-mode の子の実行中だけ
```

- 対象はこのリポジトリの `skills/` 配下にロードされたスキルだけ（`gsd-*` など他のスキルは出さない）。スキルがリンクされていないセッションでは出ない
- pi が展開する `/skill:<name>` を送ったとき（run が始まってから出すので、認証エラーなどで実行されなかった入力では出ない）と、モデルがその `SKILL.md` の read に成功したとき（暗黙起動）に出す。失敗した read では出ない
- エージェントが落ち着いても（`agent_settled`）タイトルは戻さず、直近のスキル名を出したままにする。複数ターミナルで review と fix を交互に回っても、どのターミナルがどの段階だったかを見分けられる。run を開始するたびに直近のスキル名を書き直す（tmux の `rename-window` など外部がタイトルを変えても次の run で戻る）。別の pistack スキルが始まるか、`/reload` / セッション切替で拡張が作り直されるまで残る。pi を終了すると pi の既定タイトルに戻る
- `/name` はその場で（`session_info_changed`）付け直す。セッション切替・`/reload` は新しい拡張インスタンスになるので付け直し不要
- 「実行中」は `/skill:` 起動と `SKILL.md` の read による近似なので、モデルが説明のために `SKILL.md` を読んだだけでも出て、そのまま残る
- スキル名を付けるときの接頭辞は pi の既定タイトルを複製している（`π - <session> - <dir>`）。リブランド配布（`piConfig.name` あり）では接頭辞が pi と異なり、スキル実行中のタイトルだけ `π - ...` になる
- `ichy-mode` が起動する子 pi は `--mode text`（UI なし）でタイトルを触らない。親は、子の実行中だけタイトルを子のスキル名とモデルに差し替え、子が終わると `ichy-mode` に戻す。値は状態ファイル経由で、子の終了時にそのファイルは消える。強制終了で残ったファイルは、dispatch が書いた期限（`--timeout` + 60秒）を過ぎると無視する（期限の無いファイルは更新から6時間）。直近のスキル名を残す方針は、この差し替えには使わない
- 不要なら `~/.pi/agent/extensions/pistack-title.ts` のリンクを外す（`./scripts/link.sh --unlink` はスキルも外すので `rm ~/.pi/agent/extensions/pistack-title.ts`）

## スキル一覧

### ichy-review

コード / diff / 文書 / 設計をレビューし、**詳細は Markdown レポートに保存、チャットには要約のみ**を返す。エージェント間のレビュー受け渡しはレポートファイルで行う。

- 呼び出し: Pi は `/skill:ichy-review [対象] [タイトル]`（`/skill:ichy` で補完候補に出る）、Cursor は `/ichy-review`、Claude Code は `/skill-ichy-review`。または「レビューして」系の依頼で自動選択。引数はスキルへの要求として渡される
- 既定の対象: 名指しが無ければ `skills/ichy-cleanup/scripts/pick-resume-session.sh`。未完了が1件なら `resume` で、コミット済みでも作業ツリーが綺麗でも再開する。複数で未コミットの差分が1セッションだけのときも、そのセッションを `resume` する。より新しい綺麗なセッションには切り替えない。`no open session` のときだけ未コミットの変更（`git status --short` / `git diff` / `git diff --cached` / 未追跡ファイル）。`.pistack/` はその戻り先に含めない。パス、PR、ファイル名、別の題名は明示で、セッションより優先する。`choose` は止める。最新行も `clean` も既定にしない。`判断:` が無いときだけ、続く行（状態、slug、`dirty` または `clean`、パス）を1つの質問の選択肢にする。選んだ行は `resume` と同じ続きに入る。`判断:` があるときは尋ねず、行を返して終わる。他の未完了は要約に名前を書き、起動しない
- 保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。スキルは git add も .gitignore も書かない。追跡したファイルは cleanup が既定で消さない（`--allow-tracked` で削除できる）。
- ファイル名: `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md`
  - `slug` はタイトルの正規化で、**最大60文字（超過分は切り捨て）**。SPEC / REVIEW / ASK で同じ上限・同じ規則
  - 例: `2026-11-29-レビュー内容のタイトル-001-REVIEW.md`
  - 旧形式 `YYYY-MM-DD-REVIEW-<slug>-<NNN>.md` は探索されない（後方互換なし）。旧レポートを残すなら、次のようにリネームする:
    ```bash
    pdir=.pistack/sessions
    seen=0
    migrated=0
    for f in "$pdir"/*-REVIEW-*.md; do
      [[ -e "$f" ]] || continue
      b=${f##*/}
      new=$(printf '%s\n' "$b" | sed -E 's/^([0-9]{4}-[0-9]{2}-[0-9]{2})-REVIEW-(.+)-([0-9]+)\.md$/\1-\2-\3-REVIEW.md/')
      [[ "$new" != "$b" ]] || continue
      seen=$((seen + 1))
      if [[ -e "$pdir/$new" ]]; then
        printf 'skip (exists): %s -> %s\n' "$b" "$new" >&2
        printf '  新旧どちらも現行に見えます。日付と内容を比べて、不要な方を削除してください: %s\n' "$pdir/$new" >&2
        continue
      fi
      mv -- "$f" "$pdir/$new"
      migrated=$((migrated + 1))
    done
    if [[ "$seen" -eq 0 ]]; then
      printf '移行対象の旧形式レポートはありません: %s\n' "$pdir" >&2
    elif [[ "$migrated" -eq 0 ]]; then
      printf '移行したレポートはありません（すべて移動先が存在）: %s\n' "$pdir" >&2
    fi
    ```
    - `tmp/pistack` に残したファイルは読まれず、`mv tmp/pistack/* .pistack/sessions/` で連番は維持される。
    - 移動先の新形式が既にある場合は上書きせず `skip (exists)` を出して残す（どちらが現行かは日付と内容で判断する）。移行対象が 0 件のときは `移行対象の旧形式レポートはありません: <dir>`、1 件も移行できなかったときは `移行したレポートはありません（すべて移動先が存在）: <dir>` を stderr に出して終了する（無言で終わらせない）。
  - `NNN` は**タイトルごとの連番**（001, 002, ...）で、3桁ゼロ埋め（1000 以上は4桁）。同タイトル＝1つのレビュー/修正セッションで、再レビューは同じタイトルのまま加番。別タイトルになったら 001 に戻る。採番は保存先の `.pistack/sessions/` 内だけで数える。SPEC と ASK も同じ連番を共有する（`001-SPEC` の後の REVIEW は `002-REVIEW`）
  - 生成は `skills/ichy-review/scripts/new-review-file.sh "<タイトル>"` を使う（手で組み立てない）
- 観点に **テストと UAT** を含む。手動 UAT を前提にせず、自動化可能な検証は自動テスト（unit / integration / e2e）で担保することを要求。自動化できない残余だけ UAT に残す（理由・手順・合格条件を書かせる）
- レポートはフロントマター付き（`number`, `status`, `severity`, `supersedes`）で、他エージェントが状態を追記・更新できる

### ichy-fix

`ichy-review` のレポートを読み、`状態: open` の指摘を実際に直す。指摘ごとに修正 → 検証 → レポートへの記録まで行う。

- 呼び出し: Pi は `/skill:ichy-fix [レポート]`、Cursor は `/ichy-fix`、Claude Code は `/skill-ichy-fix`。または「レビュー対応して」「指摘を直して」系の依頼
- 既定の対象: `<cwd>/.pistack/sessions/` で最新の `*-REVIEW.md`。引数なし、`.pistack`、`.pistack/`、`./.pistack` は同じディレクトリを指す。ディレクトリが無いときは `not found` で終わり、ディレクトリは作らない。`tmp` は `tmp` というディレクトリである
- 指摘の一覧: `skills/ichy-fix/scripts/list-findings.sh <report.md|dir> [--open|--all] [--strict] [--include-closed]`（TSV で `ID / 重要度 / 状態 / タイトル`）。`--strict` は場所・問題・状態の欠落/空値を警告（`--open` 時は open のみ）。ディレクトリ指定時は superseded を除き mtime 最新を自動選択（`fixed` / `ok` は残りうる。`--open` が空なら対応不要）
- レポートは**指摘本文を書き換えない**。更新するのは各指摘の `状態`、`## 対応ログ`、フロントマターの `status` のみ
- 検証はレポートの `確認方法` / `合格条件` をそのまま実行。テスト指摘は自動テストを足すまで `fixed` にしない
- `wontfix` は理由必須。`判断:` が無いときだけ、判断が要るものを `question` で返す。コミットは依頼があったときだけ（指摘1件=1コミット、メッセージに `R-###`）

### ichy-cleanup

`ichy-review` / `ichy-execute` のセッション（同じタイトルの SPEC / REVIEW / ASK、`001`〜`NNN`）を単位に判定し、REVIEW がすべて解決済みになったセッションだけを削除する。未解決の REVIEW が1件でも残るセッションは SPEC を含め `001` から一切消さない。SPEC だけのセッションは未レビューの仕様として残す（ただし SPEC がすべて `superseded` なら置換済みとして削除対象）。解決済み REVIEW の後に作られた未レビューの SPEC も残す。

- 呼び出し: Pi は `/skill:ichy-cleanup`、Cursor は `/ichy-cleanup`、Claude Code は `/skill-ichy-cleanup`。または「レビュー結果を掃除して」「解決済みのレビューを削除」系の依頼
- 既定の対象: `<cwd>/.pistack/sessions/`。引数なし、`.pistack`、`.pistack/`、`./.pistack` は同じディレクトリを指す。非再帰探索。ディレクトリが無いときは `not found` で終わる。ディレクトリは作らない
- 探索・削除の対象: 同じディレクトリの `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` と `YYYY-MM-DD-<slug>-<NNN>-SPEC.md`。名前検証は新形式のみで、旧形式や新形式でない名前は対象外。名前が合わない `*-REVIEW.md` / `*-SPEC.md` は `ignoring <name> (not ...)` を stderr に出して無視する。同じ slug の `YYYY-MM-DD-<slug>-<NNN>-ASK.md` は、そのセッションを削除するときに一緒に扱う（ASK だけの slug は探索しない。明示パスで ASK を渡すと `not a report name: ...` で exit 1）
- 削除条件: セッションに REVIEW が1件以上あり、その REVIEW がすべて解決済みであること。削除時はセッションの SPEC / REVIEW / ASK をすべて削除する（ASK の内容は `ichy-retrospective` の RETRO に移っている前提）。REVIEW が1件もなく SPEC がすべて `superseded` のセッションも削除する。REVIEW が1件もないセッションは、SPEC に `superseded` 以外が残るなら削除しない（`spec only; no REVIEW in session`。`--keep-latest` 指定時は最新1件だけ残す）。SPEC の `status` と SPEC 内の指摘は解決判定に使わない（`superseded` かどうかの判定と表示にだけ使う）
- ASK はセッションが解決済みなら SPEC / REVIEW と一緒に削除する。`--keep-latest` / `--keep-superseded` は SPEC / REVIEW の履歴用で、ASK はどちらのフラグでも残さない（ASK だけが孤児にならないようにする）。未解決セッションの ASK は `KEEP [ASK] ... <- session unresolved` で残す。git 管理下の ASK は `--allow-tracked` のときだけ削除する
- 解決済み REVIEW の後に作られた未レビューの SPEC があるセッションは、レビューされるまで（より大きい `NNN` の REVIEW ができるまで）セッションごと残す（`newer SPEC pending review` / `session has newer SPEC pending review (see <spec>)`）。`--keep-latest` 指定時は最新1件（= その SPEC）だけを残す
- 明示パスは `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` か `YYYY-MM-DD-<slug>-<NNN>-SPEC.md` の形が必要。渡したファイルの**同じディレクトリ・同じ slug のセッション全体**が対象（そのファイルだけではない）。SPEC を渡しても REVIEW を渡しても同じ。旧形式や非レポート名を渡すと `not a report name: ...` で exit 1（読み取り専用の `list-findings.sh` と非対称だが意図的）
- 既定はドライラン。`skills/ichy-cleanup/scripts/cleanup-reviews.sh` が `DELETE [REVIEW][status]` / `DELETE [SPEC][status]` / `DELETE [ASK][status]` / `KEEP ...`（残す理由付き）を一覧し、`--apply` で削除する。REVIEW 行だけ `open <未対応>/<総数>` を出し、SPEC / ASK 行は指摘数を出さない。集計は SPEC / ASK を含む `deleted N file(s); M left in <dir>`（明示パス時は対象セッション内のファイル数）、削除対象が無いときは `nothing to delete (N file(s) checked)`。
- 解決済みの定義（REVIEW のみ）: `ok` / `fixed` / `open` / `partial` で must-fix の未対応が0件、指摘0件（未記入テンプレート含む）、または `superseded`。must-fix は重要度が low / info 以外の open（空・不明の状態を含む）。low と info の open は解決済みを妨げない。`question` は重要度に関係なく未解決。`superseded` はセッション終了として扱い、セッションが解決済みならファイルも既定で削除する
- 残すもの: セッション内に未解決の REVIEW が残るファイル（`session unresolved (see <report>)` と表示）、未レビューの SPEC（`superseded` 以外。SPEC のみのセッション、または解決済み REVIEW の後に作られた SPEC）、未解決セッションの ASK、REVIEW の `status` 欠落・不明、`--keep-superseded` 指定時の `superseded`
- 安全弁: must-fix の未対応、または `question` が1件でもあれば、`status` が `fixed` でもそのセッションは未解決扱い。low と info の open だけでは未解決にしない。表示の `open <未対応>/<総数>` は low と info を含む。git 管理下のファイルは SPEC / REVIEW とも既定で残す（`--allow-tracked` で許可）
- 最新判定は `NNN` の数値順を第一キーにし、同一 `NNN` では日付（文字列）→ SPEC 優先（`999` より `1000` が新しい。日付が逆転していても `NNN` が大きい SPEC を未レビューとして扱う）
- `--keep-latest` でセッション内の最新1件（上記の順序）だけ残せる（SPEC / REVIEW を問わず、REVIEW が1件もない SPEC のみのセッションでも同じ。履歴を残したいとき）。`--keep-superseded` は SPEC / REVIEW の `superseded` を残す。どちらかで `superseded` の SPEC だけが残ったセッションは、次のフラグなし cleanup で削除できる（SPEC がすべて `superseded` のため）
- 判定は REVIEW のフロントマターの `status` と各指摘の `状態` のみ。SPEC の status や本文を読んで推測しない

### ichy-retrospective

セッション（同じ slug の SPEC / REVIEW / ASK）から、決定と理由・学び・再利用パターン・想定外・申し送りを蒸留し、**RETRO** として `.pistack/retrospecives/` に残す。削除はしない。削除は `ichy-cleanup` が行う。

- 呼び出し: Pi は `/skill:ichy-retrospective [セッション] [--force]`、Cursor は `/ichy-retrospective`、Claude Code は `/skill-ichy-retrospective`。または「振り返りを残して」「学びを残して」系の依頼。主に `ichy-mode` の `retro` ロールとして、cleanup の直前に起動する
- 既定の対象: 名指しが無ければ `skills/ichy-retrospective/scripts/list-retro-targets.sh` が出す `TARGET` 行。`ichy-cleanup` が DELETE と判定するセッションと、解決済みだが git 追跡のため KEEP になるセッション。追跡は削除を止めるだけで、蒸留は止めない。must-fix が残る REVIEW、SPEC だけのセッション、解決済み REVIEW の後の未レビュー SPEC は対象外。low と info だけの open は解決済みなので対象になる。残った指摘は RETRO の未解決に書く。同じ slug の `*-ASK.md` は `ASK` 行に出て、`Q-###` から決定と理由・学びを拾う（本文は写さない）
- 保存先: `.pistack/retrospecives/`（`sessions` の兄弟）。ファイル名は `YYYY-MM-DD-<slug>-RETRO.md` で、日付はセッション開始日（最小 `NNN` のファイルの日付）。1セッション1ファイルで、同じ slug でも開始日が違えば別ファイルになる。生成は `skills/ichy-retrospective/scripts/new-retro-file.sh "<セッションのファイル>" [--force]`
- 内容: 決定と理由（`D-###`、背景・決定・理由・影響）/ 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り。決定は将来 ADR に切り出せる形にする（ADR 生成は範囲外）
- 既存 RETRO は既定でスキップ（`skip (exists): <path>`）。`--force` で上書きする
- 削除しない: SPEC / REVIEW / ASK / RETRO のどれも消さない。削除は `ichy-cleanup`。PdM は RETRO の保存を確認してから cleanup に進み、retro が失敗したら cleanup しない

### ichy-ask

質問をして回答を集めるだけのスキル。聞いたことと答えを **ASK ファイル**に残し、チャットには要約だけを返す。実装・レビュー・修正はしない。

- 呼び出し: Pi は `/skill:ichy-ask [話題]`、Cursor は `/ichy-ask`、Claude Code は `/skill-ichy-ask`。または「質問して」「要件を聞き出して」「インタビューして」系の依頼
- 対話専用: `ichy-mode` のサブエージェントとしては起動しない（子プロセスはユーザに質問できない）。依頼がエージェント経由なら、ASK を書いて質問を返す
- ファイル: `skills/ichy-ask/scripts/new-ask-file.sh "<タイトル>"` が `<cwd>/.pistack/sessions/YYYY-MM-DD-<slug>-<NNN>-ASK.md` を作る（`--dir`、空でない `$ASK_DIR`、`<cwd>/.pistack/sessions` の順）。`NNN` は SPEC / REVIEW / ASK の**共有連番**、`slug` は**最大60文字（超過分は切り捨て）**
- 記録: `## 目的` / `## 前提` / `## 質問と回答`（`Q-###` ブロック: なぜ聞くか・選択肢・回答・確度・反映先・備考）/ `## わかったこと` / `## 未解決・追加で聞きたいこと` / `## 次のアクション`。1問答えるごとに追記する
- 先にファイル: 最初の質問より前に `new-ask-file.sh` を実行する。失敗したら質問を始めない（記録できないインタビューをしない）。ディレクトリはスクリプトが作る
- 追記: `skills/ichy-ask/scripts/append-ask-answer.sh <ASK パス> --question "..." --answer "..." [--why ...] [--options ...] [--confidence 確定|暫定|未回答] [--target ...] [--notes ...]` が、空いている `Q-###`（テンプレートの `Q-001`）を穴埋めし、埋まっていれば次の番号を `## わかったこと` の前に追加する。追記した `Q-###` を stdout に出す
- 確定: `skills/ichy-ask/scripts/finalize-ask.sh <ASK パス> --status done|abandoned|in-progress` がフロントマターを更新する（`done` は未回答 0 件のときだけ。閉じた記録への追記は拒否し、`in-progress` で再開できる）。`--check` は status と件数を表示し、未回答があれば exit 1
- フロントマター `status`: `in-progress` → `done` / `abandoned`。未回答は未回答のまま残す（確度 `確定` / `暫定` / `未回答`）。回答を捏造しない
- 1問ずつ聞く。読めば分かることは聞かない（README / コード / 既存 SPEC を先に読む）
- `ichy-cleanup` はセッションを削除するとき、同じ slug の ASK も一緒に削除する（ASK の内容は RETRO に移っている前提）。ASK だけのセッションは cleanup の対象外。SPEC 化は `ichy-execute`、レビュー判断への反映は `ichy-review` に ASK のパスを渡す

### ichy-execute

依頼を仕様（SPEC）に落とし、その仕様から初回実装する。PdM フェーズ（要件・スコープ・受け入れ基準・未解決質問）とエンジニアフェーズ（最小実装・自動テスト・検証）を分けて進める。

- 呼び出し: Pi は `/skill:ichy-execute <依頼>`、Cursor は `/ichy-execute`、Claude Code は `/skill-ichy-execute`。または「実装して」「新機能を作って」系の依頼。主に `ichy-mode` の `execute` ロールとして起動する
- 仕様ファイル: `skills/ichy-execute/scripts/new-spec-file.sh "<タイトル>"` が `<cwd>/.pistack/sessions/YYYY-MM-DD-<slug>-<NNN>-SPEC.md` を作る（`--dir`、空でない `$SPEC_DIR`、`<cwd>/.pistack/sessions` の順）。`NNN` は SPEC / REVIEW / ASK の**共有連番**（同 slug の SPEC/REVIEW/ASK の最大 + 1、001 始まり、3桁ゼロ埋めで 1000 以上は4桁）。`slug` は**最大60文字（超過分は切り捨て）**で、REVIEW / ASK と同じ上限・同じ規則。採番は保存先ディレクトリ内で閉じるので、`--dir` / `SPEC_DIR` を既定と変えると REVIEW とは別系列になる。同 slug の直前 SPEC があれば `supersedes` に記録し、旧版の `status` は `superseded` になる（`--no-touch-old` で旧版を保持。REVIEW の `status` は変えない）
- 旧既定 `docs/specs/` の SPEC は**自動移行されない**（`<cwd>/.pistack/sessions/` は `docs/specs/` を探索しない）。系列を揃えるには、`mv docs/specs/<date>-<slug>.md .pistack/sessions/<date>-<slug>-001-SPEC.md` のように手で移す。移さずに旧系列へ置き続けるときは `new-spec-file.sh "<タイトル>" --dir docs/specs` を指定する（採番は保存先内で閉じる。移行しないまま新既定を使うと同じタイトルでも 001 から振り直される）
- フロントマター `status`: `draft` → `implementing` → `implemented`。blocking な質問ありは `blocked`、仕様のみ完了は `ready`
- Phase 1 ではコードを書かない。blocking な未解決質問があれば実装せず、質問を最大3件返す
- Phase 2 は SPEC の `AC-###` を満たす最小実装 + 自動テスト。リポジトリの検証コマンドを実行し、結果を SPEC の「実装メモ」に書く
- 完了後は `ichy-review` に SPEC のパスと差分を渡す。指摘修正は `ichy-fix`

### ichy-mode

プロダクトマネージャー役。ユーザの依頼を分解し、`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` を**サブエージェント**として起動して、結果だけを集約して返す。PdM 自身はコード編集・レビュー・レポート作成をしない。序盤ゲートの ASK ファイルだけは PdM が書く。

- 呼び出し: Pi は `/skill:ichy-mode <依頼>`、Cursor は `/ichy-mode`、Claude Code は `/skill-ichy-mode`。または「実装して」「レビューして直して」「指摘を全部片付けて」系の依頼。ホスト判定と子の起動方法は `shared/hosts.md` に従う（Cursor と Claude Code は in-process の Task / `Agent`、Pi は `dispatch.sh`）。
- 起動直後、再開でも新規でも、未完了セッションの判定、序盤ゲート、子の起動より前に `skills/ichy-mode/scripts/fetch-origin.sh` を実行する。`git fetch origin` のあと、作業ツリーを既定ブランチ `origin/HEAD` の先端に合わせる。先端と一致しているときは、未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし、作業ツリーも index も動かさない。先端と一致しないときに未コミットがあるときは止める。origin が無いとき、git リポジトリでないとき、fetch が失敗したとき、現在ブランチが既定ブランチで、先行または分岐のため fast-forward できないときは止める。子は起動しない。作業ツリーは動かさない。既定ブランチ以外は、そのコミットを残して作業ツリーを先端に合わせる。先端が追跡されていない無視ファイルと同じパスを持つときは止める。stderr は `ignored file would be overwritten`。衝突しない無視ファイルは止めない。未追跡の `.pistack` とその配下だけは未コミットにしない。現在ブランチが既定ブランチで、そのコミットが先端の祖先であり、未追跡の `.pistack` またはその配下が先端の同じパスを持つときは、作業ツリーも ref も動かさず `untracked file would be overwritten` で止める。他 worktree が既定ブランチを checkout しているときと、rebase / merge / cherry-pick の途中は、先端と一致していても止める。stderr は `checkout blocked`。detached で先端と一致しないときは止める。stderr は `detached HEAD`。一致するときは `already-aligned` のまま。ワーカーは取得しない。ホスト差分にはしない。
- 既定の対象: 名指しが無ければ `skills/ichy-cleanup/scripts/pick-resume-session.sh`。`resume` の絶対パスが作業である。未完了が1件なら、コミット済みでも作業ツリーが綺麗でも再開する。複数なら、未コミットの差分を持つセッションが1件だけのときにそのセッションを再開する。より新しい綺麗なセッションには切り替えない。`no open session` のときだけ未コミットの変更。`.pistack/` は戻り先に含めない。明示のパス、PR、ファイル名、別題名は優先する。`choose` では子を起動せず、序盤ゲートも始めない。最新行も `clean` も選ばない。続く行を1つの質問の選択肢にし、答えのパスを対象にする。選んだ行は `resume` と同じ続きに入る。他の未完了は要約に名前だけ書き、並列にしない
- 標準フローの前に序盤ゲートを1回置く。位置は execute の前、および review と fix の周の前である。対象は `実装して`、`仕様だけ先に`、`レビューして直して`、`指摘に対応して` で、`レビューして` 単独と cleanup では走らない。`choose` のときは置かない。
- 新規実装は序盤ゲートのあと `execute` → `review` → `fix` → 同タイトルで再レビュー（最大3周）。次の `fix` は `list-findings.sh --must-fix` が1行以上のときだけ起動する。low と info だけでは周を重ねない。その REVIEW は解決済みになり、`review-open` に残らない。残った low と info は `ichy-retrospective` が未解決として蒸留する。既存の指摘対応は `fix` を1回で終える。レビュータイトルは途中で変えない（同タイトル＝1セッション）
- 実装完了を依頼されたときだけ、セッション完了後に掃除へ進む。実装完了とは、同じ依頼がセッション完了まで進めることと SPEC / REVIEW / ASK の削除を言うことである。最新 REVIEW の `list-findings.sh --must-fix` が空なら、そのタイトルのセッションだけを `retro` で蒸留し、RETRO の保存を確認してから `cleanup --apply` する。件数は再確認しない。must-fix が残るときは cleanup しない。retro が失敗したときも cleanup しない。普通の「実装して」はファイルを残して終わる。タスク文に「ユーザは削除を承認済み」と、そのセッションの最新 `*-REVIEW.md` の絶対パスを書く。子に渡す対象は、その絶対パスだけにする。PdM が直接削除しない。未解決のセッション、他タイトルは消さない
- 起動: `skills/ichy-mode/scripts/dispatch.sh <review|fix|execute|retro|cleanup> --title "<タイトル>" --task "<自己完結したタスク文>"`
  - `--title` は `review` / `fix` / `retro` で必須（無いと exit 2）。`execute` / `cleanup` では任意
  - 主なオプション: `--task` / `--task-file`（stdin も可）/ `--cwd`（子の作業ディレクトリ）/ `--timeout`（既定 1800 秒）/ `--dry-run` / `--keep-tmp`（一時ファイルを残す）/ `--verbose`（argv を stderr に出す）
  - `--cwd` を PdM のカレントと変えると、子のレポートはそのディレクトリの `.pistack/sessions/` に出る。PdM も同じ `--cwd` で残件を探す
  - 子は `--mode text -p --no-session --no-mcp --no-approve --no-skills --tools read,bash,edit,write,grep,find,ls` で起動し、対象スキルの `SKILL.md` を system prompt に追加する（`<skill-dir>` は実パスに解決）。`grep` / `find` / `ls` は pi の組み込みだが既定では無効なので、明示指定で有効にする
  - 子のモデルは `ichy-setup` のロール設定（`execute`/`fix`→`implementer`、`review`/`cleanup`/`retro`→`reviewer`）→ 親の `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL` の順で解決する。明示の `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` が最優先。`provider` だけ指定しても `--model` が無ければ警告して無視する（pi の制約）。`ICHY_MODE_PI_ARGS` で追加 argv、`ICHY_PI` で pi のパスを上書きできる。Cursor の `model` は `ICHY_MODE_CURSOR_MODEL` > `cursor_model` > 省略（親を継承）、Claude Code の `model` は `ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 省略（親を継承）の順で、どちらも `shared/hosts.md` のモデル節が正。`dispatch.sh` には入れない
  - ディスパッチは**1段のみ**。子には `ICHY_MODE_SUBAGENT=1` が渡り、`dispatch.sh` はネスト起動を exit 4 で拒否する。タイムアウト時は `setsid` があれば子のプロセスグループごと止める
  - 通常実行でも、解決したモデルを stderr に1行出す。最終報告には専用の「モデル」行を置く。子が自分で書いたモデルは使わない。値の取り方と、pi のターミナルタイトルは `shared/hosts.md` の「サブエージェントのモデル表示」
  - 終了コード: `0` 成功 / `2` 引数誤り / `3` 前提不足（pi 不在 or 対象スキルの `SKILL.md` 不在）/ `4` ネスト / `124` タイムアウト / それ以外は子の終了コード
- 受け渡しは `ichy-review` のレポートファイル。PdM は全文を貼らず、`list-findings.sh <report> --open` で残件を数え、`--must-fix` が空なら周回を止める。残件は `*-REVIEW.md` で数える（同じセッションの `*-SPEC.md` は数えない）
- コミット・プッシュはしない。「解決済みを掃除して」は、ドライランのあと削除件数をユーザに確認してから `cleanup --apply` をサブエージェントに渡す

### ichy-setup

PdM / 実装者 / レビューワの各ロールが使う **provider / model / effort（pi の thinking level）** と、Cursor / Claude Code のモデル slug を設定する。値は設定ファイルに保存し、`ichy-mode` の子起動が読む。

- 呼び出し: Pi は `/skill:ichy-setup`、Cursor は `/ichy-setup`、Claude Code は `/skill-ichy-setup`。または「ロールごとのモデルを設定して」「エフォートを変えたい」系の依頼
- 設定ファイル: `${ICHY_SETUP_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack/models.conf}`。`[pi]` に provider / model / thinking、`[cursor]` に `cursor_model`、`[claude]` に `claude_model`。`source` せず、`role_field=value` の行として読む。親を継承する選択は `role_field=inherit` として記録する。ホスト判定順は `shared/hosts.md`（`ICHY_SETUP_HOST` > `PI_*` > `CLAUDECODE` > Cursor env > `pi`）
- ロールと対応:

  | ロール | 使うスキル | Pi での適用方法 | Cursor / Claude Code での適用方法 |
  | --- | --- | --- | --- |
  | `pdm` | `ichy-mode` 本体（親プロセス） | 次に PdM を起動するときの `pi` 引数（実行中は `/model`） | 次に PdM を起動するときのモデル選択（実行中はホストの `/model`） |
  | `implementer` | `dispatch.sh execute` / `fix` → `ichy-execute` / `ichy-fix` | 子プロセスの `--provider` / `--model` / `--thinking` | Task の `model` に `cursor_model` / `claude_model` |
  | `reviewer` | `dispatch.sh review` / `retro` / `cleanup` → `ichy-review` / `ichy-retrospective` / `ichy-cleanup` | 子プロセスの `--provider` / `--model` / `--thinking` | Task の `model` に `cursor_model` / `claude_model` |

  優先順は Cursor が `ICHY_MODE_CURSOR_MODEL` > `cursor_model` > 親の継承、Claude Code が `ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 親の継承（`shared/hosts.md` のモデル節が正）。

- 操作: `skills/ichy-setup/scripts/ichy-models.sh show | path | get <role> <field> | set <role> [--provider P] [--model M] [--thinking L] [--cursor-model S] [--claude-model S] [--inherit] [--check] [--host pi|cursor|claude] | unset <role> | launch <role> [--host pi|cursor|claude] | validate`
  - effort は `--thinking`（別名 `--effort`）で指定する。値は `off` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`
  - `--check` は `pi --list-models` と突き合わせて provider / model の実在を確認する（pi 不在なら exit 3）
  - `provider` を設定するときは `model` も必要（pi の制約）。空文字を渡すとそのキーを消す。provider を具体値にするなら model も具体値。provider を継承するなら `--provider inherit`
  - 親継承は `inherit` として設定ファイルに残す。`set <role> --inherit` は検出ホストのセクションだけを書き（`pi` は provider / model / thinking、`cursor` は `cursor_model`、`claude` は `claude_model`）、項目単位なら `--thinking inherit` のように値で渡す。`role_field=inherit` の `get` は未設定と同じ exit 1 を返すので、`dispatch.sh` は従来どおり親の `PI_*` にフォールバックする。`unset` は従来どおりキーを消す
  - `show` はロール表と PdM の起動コマンド（`pi --provider ... --model ... --thinking ...`）を表示する。継承の記録は `inherit` と出し（未設定は `-`）、`pdm_model=inherit` のときは起動コマンドの代わりに親継承であることを出す。続けて `[cursor]` の `cursor_model`（優先順位 `ICHY_MODE_CURSOR_MODEL` > `cursor_model` > 親の継承）と `[claude]` の `claude_model`（`ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 親の継承）を出す
  - `cursor_model` / `claude_model` は各ホストのモデル slug。ホスト固有の slug は、そのホスト上か `--host <そのホスト>` を明示したときだけ書ける（違えば exit 2）。空文字でのキー削除も同じ規則。`--check` は pi の model だけを見る
  - `launch <role> --host cursor|claude` は `cursor-model: <slug>` / `claude-model: <slug>`、未設定なら `inherit` を出す。`--host pi` と引数なしは従来の `pi` コマンド
- 優先順位: `dispatch.sh` 呼び出し時の `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` > ロール設定 > 親の `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL`。Cursor は `ICHY_MODE_CURSOR_MODEL` > `cursor_model` > 親の継承、Claude Code は `ICHY_MODE_CLAUDE_MODEL` > `claude_model` > 親の継承
- PdM は実行中のプロセスなので、`pdm` の設定は**次に PdM を起動するとき**に効く。実行中のセッションは `/model` / `/thinking` で変える
- 設定はユーザー単位（プロジェクト単位ではない）。プロジェクトごとに分けたいときは `ICHY_SETUP_CONFIG` を切り替える

## スキルを追加する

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

## ライセンス

[MIT](LICENSE) を参照。
