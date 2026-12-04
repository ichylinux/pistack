---
title: "cleanupの削除をgitにコミット"
slug: "cleanupの削除をgitにコミット"
session_date: 2026-12-05
date: 2026-12-05
session_id: "cleanupの削除をgitにコミット/2026-12-05/1"
status: draft
---

# RETRO: cleanupの削除をgitにコミット

## 対象セッション

- slug: cleanupの削除をgitにコミット
- セッション開始日: 2026-12-05

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 cleanup は `--apply` で消した追跡ファイルの削除だけを自分で1コミットにする

- 背景: `ichy-cleanup` が git 追跡下のセッションファイルを `rm` すると、未コミットの ` D` が残り、利用者が後始末のコミットをしていた。
- 決定: 削除条件は変えない（追跡の有無で KEEP しない。未追跡も従来どおり消す）。`--apply` で `rm` に成功した追跡ファイルだけを、削除後に1コミットへまとめる。メッセージは1行の `chore(cleanup): 完了した ichy セッションを削除`。0件ならコミットしない。ドライランでは git を呼ばない。`git rev-parse --show-toplevel` が失敗する場所ではコミットせず、エラーにもしない。新しいフラグは足さない。
- 理由: 削除の後始末を利用者に残さない。一方で「cleanup は git 管理下かどうかを削除条件にしない」という既存の正典は保つ。
- 影響: `cleanup-reviews.sh` の出力に、成功時だけ `committed N deletion(s) in <toplevel>` の1行が増える。それ以外の DELETE / KEEP / `deleted` / `dry run` / `nothing to delete` / `not found` の文言は変わらない。ichy-cleanup の SKILL.md から「` D` をユーザが後始末する」説明が消えた。

### D-002 コミットは pathspec 限定の `git commit -- <path>` で行い、`add -A` / `commit -a` / `git rm` を使わない

- 背景: 利用者の作業ツリーには、無関係なステージ済み・未ステージ・未追跡の変更がありうる。
- 決定: 削除に成功した追跡ファイルの toplevel 相対パスだけを `git --literal-pathspecs -C <toplevel> commit -m <msg> -- <paths>` に渡す。削除自体は `rm` のまま。
- 理由: `add -A` + `commit` は無関係な変更を巻き込む。`git rm` は「削除は `rm` のまま」という依頼に反する。`--literal-pathspecs` は、slug に残りうる `[` `]` がグロブとして解釈されるのを防ぐ。
- 影響: ステージ済みの無関係な変更はステージされたまま残る（テストで担保）。

### D-003 追跡判定は index ではなく HEAD 基準（`git cat-file -e HEAD:<rel>`）

- 背景: 初版は `git ls-files --error-unmatch`（index 基準）で判定し、`git add` しただけの未コミットファイルを消すと `git commit -- <path>` が `nothing to commit` で exit 1 になり、成功した削除を失敗として報告していた。
- 決定: HEAD にあるファイルだけを追跡済みとみなす。HEAD が無いリポジトリ（初回コミット前）は追跡なし扱い。
- 理由: コミットに差分が生まれるのは HEAD にあったファイルだけである。
- 影響: index にだけあるファイルは消えるがコミットされない（exit 0、`committed` 無し、HEAD 不変）。HEAD 側と index 側が混ざるときは HEAD 側だけがコミットに入る。

### D-004 コミット失敗時は削除を戻さず、stderr 1行と exit 1 で知らせる。フックと署名は上書きしない

- 背景: pre-commit フックや署名設定でコミットが失敗しうる。
- 決定: 失敗しても削除は戻さない。stdout に従来の `deleted ...` 行を出し、`committed` 行は出さない。stderr に `cleanup-reviews: commit failed: <git の文言を1行にしたもの>` を出して exit 1。`--no-verify` も `commit.gpgsign` / `user.*` の上書きもしない（前提 `現状維持`）。
- 理由: 利用者のフック・署名の方針を cleanup が迂回しない。
- 影響: ichy-mode 経由では cleanup 子の失敗として表に出る。

### D-005 cleanup の削除コミットは `commit-mode.sh` が `none` でも行う。全ロール共通の制約にも例外として明記する

- 背景: ichy-mode の子へのタスク文の雛形は「`commit-mode.sh` が `none` ならコミット・プッシュしない」で、「やらないこと」にも同じ禁止があった。cleanup 子だけに例外を足すと、同じタスク文の中で「コミットしない」と「コミットする」が衝突した。
- 決定: 雛形の制約と「やらないこと」の両方に「（cleanup 子が ichy-cleanup の仕様どおり行う削除コミットは除く）」を書き足す。PdM 自身はコミットしない、という原則は残す。
- 理由: 子がどちらを優先すべきかを文面で一意にする。
- 影響: `test/ichy-mode/test-session-cleanup.sh` が例外文の存在と矛盾文の不在を検査する。

## 学び・教訓

- 例外を1か所に足すときは、同じ禁止を書いている全箇所（共通雛形・「やらないこと」）を grep して同時に直す。片方だけだと子が矛盾した指示を受け取る。
- 「追跡済み」の判定は、何をしたいか（コミットに差分が出るか）で基準を選ぶ。`ls-files` は index 基準なので、コミット対象の判定には HEAD 基準（`cat-file -e HEAD:<path>`）を使う。
- テストで、消える一時ファイル（セッションの SPEC）や git 履歴を読まない。CI の `actions/checkout@v4` は既定で depth 1 なので、履歴をたどるフォールバックは浅いクローンで落ちる。不変条件は正典側で検証するか、アサーションを消す。
- git を使う integration テストは、冒頭で `GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1` を export して利用者のグローバル設定（`core.hooksPath`、`commit.gpgsign`）から隔離する。
- 禁止コマンドの静的 grep は、`git -C <dir> <sub>` のように間にオプションが挟まる呼び方を見逃す。`git` と副コマンドのあいだのオプションを許すパターンにするか、振る舞いテストを正にする。

## 再利用できるパターン

- 外部ツールの副作用を足すときの型: ドライランの早期 return より前では呼ばない → 本処理に成功したものだけを集める → 対象を pathspec で限定して1回で反映 → 0件なら何もしない → 失敗は本処理を戻さず stderr 1行 + 非0。
- 浅いクローンでの再現確認: `git clone --depth 1 file://$PWD` したクローンに作業ツリー版の変更ファイルを置いてテストを走らせる。
- 防御的な変更が今の環境で振る舞いに差を出さないときは、振る舞いテストに加えて静的アサーションで固定し、外すと落ちることを確かめる。

## 想定外だったこと

- 期待: 初回実装と同時に SPEC が更新される。実際: 最初のレビュー時点で SPEC が `implementing` のまま実装メモも空で、再レビューまでに直ったのは SPEC だけ（コードの指摘は1周空振りした）。備え: 実装の完了条件に SPEC の status・実装メモ・FR/AC チェックの更新を含める。
- 期待: `--literal-pathspecs` を外すとグロブ解釈の不具合が再現する。実際: git 2.43.7 では index の完全一致がグロブより優先され、`[ab]` / `a*` / `a?` でも再現しなかった。備え: 古い git や完全一致しないケースへの防御として残し、静的アサーションで固定する。
- 期待: 既存の docs テストの履歴フォールバックは安全。実際: その版が既に main にあり、ebdb951 以降の CI（浅いクローン）は落ちている可能性が高かった（Actions の結果は未確認）。

## 次回への申し送り

- 範囲外として残った既存の失敗が4件ある。`test-render-index`（`docs/adr/README.md` の索引が ADR 本文とずれている）、`test-ichy-models`、`test-skill-host-drift`（ichy-mode の SKILL.md にある `CURSOR_SESSION_ID` / `PI_SESSION_ID` の記述を拒否）、`test-verify-session-free`（`test-render-index` に連鎖）。いずれも未変更の HEAD でも同じ失敗をする。`scripts/verify.sh` はこのため ec=1。
- `scripts/verify-bash32.sh`（bash 3.2）での実行は未確認。
- マージ中・リベース中のリポジトリで部分コミットが失敗した場合の扱い（D-004 の失敗経路に入ると推定）は、テストしていない。
- GitHub Actions 上での実行結果は確認していない。
