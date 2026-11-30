# pistack

ichy の pi (Pi coding agent) 用スキルスタック。スキル本体はこのリポジトリで管理し、`~/.agents/skills/` へシンボリックリンクして使う。

## 由来

[poteto](https://github.com/poteto)（Lauren Tan）さんの [pstack](https://github.com/cursor/plugins/tree/main/pstack)（Cursor plugins リポジトリ内）にインスパイアされて始めたもの。

pstack はスキルを1ディレクトリに集積し、エージェントプラグイン（`/add-plugin pstack` 等）として配布する構成である。pistack は pi にプラグイン機構がないため、リポジトリ内のスキルを `~/.agents/skills/` へシンボリックリンクして配る形を採用している。

本リポジトリのコードは独自実装である。上流から文面・設計を参考にした箇所は、当該ファイル冒頭に出典（リポジトリ URL と MIT 表示）を書く。上流 pstack のスキルや設計思想は参考にさせてもらうが、上流のコピーではない。

## レイアウト

```
pistack/
├── scripts/
│   ├── link.sh                 # skills/* を ~/.agents/skills へリンク
│   └── verify.sh               # README 一覧・ignore・リンク・test/*/test-*.sh の機械検証
├── test/
│   ├── <skill-name>/           # スキル脚本の回帰テスト（test-*.sh はこの直下のみ）
│   └── tooling/                # 予約名: リポジトリ機械（verify 等）のテスト
├── tmp/
│   └── pistack/                # レビューレポート出力先（git 管理外）
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        └── scripts/            # 任意（テストは test/ へ）
```

## セットアップ

```bash
./scripts/link.sh --dry-run   # 確認
./scripts/link.sh             # リンク
./scripts/link.sh --unlink    # 解除
./scripts/verify.sh           # 機械検証（外部 URL は --links）
```

- スキル: `~/.agents/skills/<name>`（`PI_SKILLS_DIR` で変更可）→ `/skill:<name>` として登録される（`enableSkillCommands` 既定 true）
- 反映には `/reload`（または再起動）が必要。エディタで `/skill:` まで打つと候補に出る。
- `scripts/verify.sh` は bash 3.2（macOS 既定）でも動く必要がある（bash 4+ 構文は `verify.sh` が FAIL させる。空配列の `"${arr[@]}"` は `set -u` 下で 3.2 ではエラー）。手元で確かめるには:

  ```bash
  ./scripts/verify-bash32.sh   # docker 必須。コンテナ内で verify.sh を実行する
  ```

## スキル一覧

### ichy-review

コード / diff / 文書 / 設計をレビューし、**詳細は Markdown レポートに保存、チャットには要約のみ**を返す。エージェント間のレビュー受け渡しはレポートファイルで行う。

- 呼び出し: `/skill:ichy-review [対象] [タイトル]`（`/skill:ichy` で補完候補に出る）、または「レビューして」系の依頼で自動選択。引数はスキルへの要求として渡される
- 既定の対象: 未コミットの変更（`git status --short` / `git diff` / `git diff --cached` / 未追跡ファイル）
- レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/pistack/`、なければ `$NEW_REVIEW_TMP_DIR`（既定 `/tmp`）配下の `pistack/`。ディレクトリは自動作成
- ファイル名: `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md`
  - 例: `2026-11-29-レビュー内容のタイトル-001-REVIEW.md`
  - 旧形式 `YYYY-MM-DD-REVIEW-<slug>-<NNN>.md` は探索されない（後方互換なし）。旧レポートを残すなら、次のようにリネームする:
    ```bash
    pdir=tmp/pistack
    [[ -d "$pdir" ]] || pdir="${NEW_REVIEW_TMP_DIR:-/tmp}/pistack"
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
    - 対象は保存先と同じ規則で決める（`tmp/pistack/` があればそこ、無ければ `$NEW_REVIEW_TMP_DIR`（既定 `/tmp`）配下の `pistack/`）。`tmp/` を持たないプロジェクトでも旧レポートが探索される。
    - 移動先の新形式が既にある場合は上書きせず `skip (exists)` を出して残す（どちらが現行かは日付と内容で判断する）。移行対象が 0 件のときは `移行対象の旧形式レポートはありません: <dir>`、1 件も移行できなかったときは `移行したレポートはありません（すべて移動先が存在）: <dir>` を stderr に出して終了する（無言で終わらせない）。
  - `NNN` は**タイトルごとの連番**（001, 002, ...）。同タイトル＝1つのレビュー/修正セッションで、再レビューは同じタイトルのまま加番。別タイトルになったら 001 に戻る。採番は保存先の `pistack/` 内だけで数える
  - 生成は `skills/ichy-review/scripts/new-review-file.sh "<タイトル>"` を使う（手で組み立てない）
- 観点に **テストと UAT** を含む。手動 UAT を前提にせず、自動化可能な検証は自動テスト（unit / integration / e2e）で担保することを要求。自動化できない残余だけ UAT に残す（理由・手順・合格条件を書かせる）
- レポートはフロントマター付き（`number`, `status`, `severity`, `supersedes`）で、他エージェントが状態を追記・更新できる

### ichy-fix

`ichy-review` のレポートを読み、`状態: open` の指摘を実際に直す。指摘ごとに修正 → 検証 → レポートへの記録まで行う。

- 呼び出し: `/skill:ichy-fix [レポート]`、または「レビュー対応して」「指摘を直して」系の依頼
- 既定の対象: カレントの `tmp/pistack/`（無ければ `$LIST_FINDINGS_TMP_DIR`、既定 `/tmp` の `pistack/`）で最新の `*-REVIEW.md`。`tmp` を渡すと同じ場所を指す。旧 `tmp/` 直下は見ない
- 指摘の一覧: `skills/ichy-fix/scripts/list-findings.sh <report.md|dir> [--open|--all] [--strict] [--include-closed]`（TSV で `ID / 重要度 / 状態 / タイトル`）。`--strict` は場所・問題・状態の欠落/空値を警告（`--open` 時は open のみ）。ディレクトリ指定時は superseded を除き mtime 最新を自動選択（`fixed` / `ok` は残りうる。`--open` が空なら対応不要）
- レポートは**指摘本文を書き換えない**。更新するのは各指摘の `状態`、`## 対応ログ`、フロントマターの `status` のみ
- 検証はレポートの `確認方法` / `合格条件` をそのまま実行。テスト指摘は自動テストを足すまで `fixed` にしない
- `wontfix` は理由必須。判断が要るものは `question` で返す。コミットは依頼があったときだけ（指摘1件=1コミット、メッセージに `R-###`）

### ichy-cleanup

`ichy-review` のレポートをセッション（同じタイトルの `001`〜`NNN`）単位で判定し、解決済みのセッションだけを削除する。未解決のレポートが1件でも残るセッションは `001` から一切消さない。

- 呼び出し: `/skill:ichy-cleanup`、または「レビュー結果を掃除して」「解決済みのレビューを削除」系の依頼
- 既定の対象: カレントの `tmp/pistack/` 配下（無いときだけ `$CLEANUP_REVIEWS_TMP_DIR`、既定 `/tmp` の `pistack/`）。非再帰探索。旧 `tmp/` 直下は対象外
- 明示パスも `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` の形が必要。旧形式や非レポート名を渡すと `not a report name: ...` で exit 1（読み取り専用の `list-findings.sh` と非対称だが意図的）
- 既定はドライラン。`skills/ichy-cleanup/scripts/cleanup-reviews.sh tmp` が `DELETE` / `KEEP`（残す理由付き）を一覧し、`--apply` で削除する
- 解決済みの定義: `ok` / `fixed` で未対応指摘0件、指摘0件（未記入テンプレート含む）、または `superseded`。`superseded` はセッション終了として扱い、セッションが解決済みならファイルも既定で削除する
- 残すもの: セッション内に未解決が残るレポート（`session unresolved (see <report>)` と表示）、`status` 欠落・不明、`--keep-superseded` 指定時の `superseded`
- 安全弁: `fixed` でも `状態: open` が1件でもあればそのセッションは未解決扱い。git 管理下のファイル（`--allow-tracked`）も既定で残す
- `--keep-latest` で同じタイトルの最新レポートを1件だけ残せる（履歴を残したいとき）。`--keep-superseded` は `superseded` のファイルだけ残す
- 判定はフロントマターの `status` と各指摘の `状態` のみ。本文を読んで推測しない

### ichy-execute

依頼を仕様（SPEC）に落とし、その仕様から初回実装する。PdM フェーズ（要件・スコープ・受け入れ基準・未解決質問）とエンジニアフェーズ（最小実装・自動テスト・検証）を分けて進める。

- 呼び出し: `/skill:ichy-execute <依頼>`、または「実装して」「新機能を作って」系の依頼。主に `ichy-mode` の `execute` ロールとして起動する
- 仕様ファイル: `skills/ichy-execute/scripts/new-spec-file.sh "<タイトル>"` が `docs/specs/YYYY-MM-DD-<slug>.md` を作る（`specs/` があればそこ、`--dir` / `SPEC_DIR` で変更可）。同日同タイトルは `-002` で改版し、`number` / `supersedes` を記録、旧版の `status` は `superseded` になる（`--no-touch-old` で旧版を保持）
- フロントマター `status`: `draft` → `implementing` → `implemented`。blocking な質問ありは `blocked`、仕様のみ完了は `ready`
- Phase 1 ではコードを書かない。blocking な未解決質問があれば実装せず、質問を最大3件返す
- Phase 2 は SPEC の `AC-###` を満たす最小実装 + 自動テスト。リポジトリの検証コマンドを実行し、結果を SPEC の「実装メモ」に書く
- 完了後は `ichy-review` に SPEC のパスと差分を渡す。指摘修正は `ichy-fix`

### ichy-mode

プロダクトマネージャー役。ユーザの依頼を分解し、`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-cleanup` を**サブエージェント（別プロセスの pi）**として起動して、結果だけを集約して返す。PdM 自身はコード編集・レビュー・レポート作成をしない。

- 呼び出し: `/skill:ichy-mode <依頼>`、または「実装して」「レビューして直して」「指摘を全部片付けて」系の依頼
- 標準フロー: 新規実装は `execute` → `review` → `fix` → 同タイトルで再レビュー（最大3周）。既存の指摘対応は `fix` → `review`。レビュータイトルは途中で変えない（同タイトル＝1セッション）
- 起動: `skills/ichy-mode/scripts/dispatch.sh <review|fix|execute|cleanup> --title "<タイトル>" --task "<自己完結したタスク文>"`
  - `--title` は `review` / `fix` で必須（無いと exit 2）。`execute` / `cleanup` では任意
  - 主なオプション: `--task` / `--task-file`（stdin も可）/ `--cwd`（子の作業ディレクトリ）/ `--timeout`（既定 1800 秒）/ `--dry-run` / `--keep-tmp`（一時ファイルを残す）/ `--verbose`（argv を stderr に出す）
  - `--cwd` を PdM のカレントと変えると、子のレポートはそのディレクトリの `tmp/pistack/` に出る。PdM も同じ `--cwd` で残件を探す
  - 子は `--mode text -p --no-session --no-mcp --no-approve --no-skills --tools read,bash,edit,write,grep,find,ls` で起動し、対象スキルの `SKILL.md` を system prompt に追加する（`<skill-dir>` は実パスに解決）。`grep` / `find` / `ls` は pi の組み込みだが既定では無効なので、明示指定で有効にする
  - 親の `PI_PROVIDER` / `PI_MODEL` / `PI_REASONING_LEVEL` を子へ引き継ぐ。`provider` だけ指定しても `--model` が無ければ警告して無視する（pi の制約）。`ICHY_MODE_PI_ARGS` で追加 argv、`ICHY_PI` で pi のパスを上書きできる
  - ディスパッチは**1段のみ**。子には `ICHY_MODE_SUBAGENT=1` が渡り、`dispatch.sh` はネスト起動を exit 4 で拒否する。タイムアウト時は `setsid` があれば子のプロセスグループごと止める
  - 終了コード: `0` 成功 / `2` 引数誤り / `3` 前提不足（pi 不在 or 対象スキルの `SKILL.md` 不在）/ `4` ネスト / `124` タイムアウト / それ以外は子の終了コード
- 受け渡しは `ichy-review` のレポートファイル。PdM は全文を貼らず、`list-findings.sh <report> --open` で残件だけ数える
- コミット・プッシュはしない。`cleanup --apply` はドライラン結果をユーザに確認してからサブエージェントに渡す

## スキルを追加する

1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す。テストの置き方は次のとおり（`./scripts/verify.sh` で機械検証する）。
   - 回帰テストは `test/<skill-name>/test-*.sh` に置き、`skills/` には含めない
   - `test/<skill-name>/` の名前は `skills/` のディレクトリ名と一致させる
   - リポジトリ全体のテストだけは予約名 `test/tooling/`（対応する `skills/tooling` は不要）
   - 実行対象は各ディレクトリ直下の `test-*.sh` のみ
   - fixtures は Markdown 等に留め、`test/` 配下に `test-*.sh` 以外の `.sh` や symlink（ファイル・ディレクトリとも）を置かない
   - 上記に違反すると `verify.sh` が FAIL する
3. `./scripts/link.sh` → `/reload` → `/skill:<skill-name>` で確認
4. この README のスキル一覧に追記
5. `./scripts/verify.sh` で README 一覧・ignore・相対リンク・`test/` 内テストを確認（外部 URL は `--links`。週次は CI `verify-links`）

## ライセンス

[MIT](LICENSE) を参照。
