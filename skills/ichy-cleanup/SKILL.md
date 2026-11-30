---
name: ichy-cleanup
description: Delete finished ichy-review sessions — a session (all reports sharing one title, 001..NNN) is deleted only after every report in it is resolved, and unresolved sessions are never touched. Use when asked to clean up or delete finished review reports (解決済みのレビュー結果を削除, レビュー結果を掃除, 古いレビューレポートを片付けて). Fixing findings is ichy-fix, not this skill.
---

# ichy-cleanup

`ichy-review` が作ったレポートのうち、**対応が終わったセッションだけ**を削除する（指摘が0件の未記入テンプレートも対象）。判定はレポートのフロントマター `status` と各指摘の `状態` のみ。本文を読んで推測しない。

**セッション単位で判定する。**同じタイトル（＝同じ slug）の 001〜NNN が1セッション。セッション内に未解決のレポートが1件でも残っている間は、そのセッションの 001 からの全レポートを残す（古いレポートだけ先に消さない）。全レポートが解決済みになって初めてまとめて削除対象になる。

## 手順

1. **対象を確定**
   - レポートはカレントの `tmp/pistack/` 配下の `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` のみ（無いときだけ `CLEANUP_REVIEWS_TMP_DIR`（既定 `/tmp`）配下の `pistack/`）。レビュー対象のプロジェクトルートで実行する（`cd` でスキルディレクトリへ移動しない）。削除対象は `*-REVIEW.md` のみで、同じディレクトリの `*-SPEC.md` は対象外。
   - `tmp` / `tmp/` / `./tmp` は同じ扱い。ディレクトリを再帰探索しない。旧 `tmp/` 直下のレポートは対象外。
   - 明示パスも `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` の形が必要。旧形式や非レポート名を渡すと `not a report name: ...` で exit 1（読み取り専用の `list-findings.sh` と非対称だが意図的）。
2. **ドライラン**
   ```bash
   bash <skill-dir>/scripts/cleanup-reviews.sh tmp
   ```
   `DELETE` / `KEEP` が1レポート1行で出る。`KEEP` の右側に残す理由が出る。
3. **一覧を確認**
   - `DELETE` 行だけが削除対象。`KEEP` 行は理由を読み、消すべきものが残っていないか確認する。
   - `session unresolved (see <report>)` は「同じタイトルの別レポートが未解決」の意味。そのセッションは `ichy-fix` で片付けるまで一切触らない。
   - `open` / `partial` でも指摘が0件なら削除対象（テンプレート・対応不要で終わったもの）。
4. **ユーザーに確認**
   - 削除は取り消せない（`tmp/` 配下は通常 git 管理外）。`DELETE` 件数と代表ファイル名を1〜3行で示し、削除してよいか確認する。
   - 依頼が「消して」と明確なら確認を飛ばしてよい。曖昧なら1問だけ聞く。
5. **削除**
   ```bash
   bash <skill-dir>/scripts/cleanup-reviews.sh tmp --apply
   ```
6. **報告** — 削除件数、残件数、残した理由の要点を5行以内で返す。

## 判定

「解決済み」の定義は、`ok` / `fixed` で未対応指摘が0件、指摘が0件、または `superseded`。

| レポートの状態 | 既定 | 意味 |
| --- | --- | --- |
| セッションに未解決が1件でもある | 残す | 001〜NNN すべて残す。未解決が解消するまで対象外 |
| 指摘0件（`status` が既知） | 削除 | 対応完了・対応不要・未記入テンプレート |
| `ok` | 削除 | 指摘なし |
| `fixed` | 削除 | open 指摘なし |
| `superseded` | 削除 | 新レポートに置換済み＝セッション終了。セッションが解決済みならファイルも消す（残すなら `--keep-superseded`） |
| `open` / `partial`（指摘あり） | 残す | 未対応あり |
| 不明・欠落 | 残す | 手で直す |

- 既定は「完了したセッションはすべて削除」（`superseded` も削除対象）。履歴を残したいときだけ `--keep-latest`（同じタイトルの最新1件を残す）、`superseded` のファイルだけ残したいときは `--keep-superseded`。
- `superseded` を消すと新レポートの `supersedes` は履歴参照として宙に浮く。これは既定で許容する（旧レポートの内容は新レポートと git 履歴に残る）。
- フロントマターが `fixed` でも `状態: open` の指摘が1件でもあれば、そのセッションは未解決として残す。
- git 管理下のファイルは既定で削除しない（`--allow-tracked` で許可）。誤コミットしたレポートを消すときに使う。

## やらないこと

- 指摘の修正（`ichy-fix`）、レポートの書き換え・採番・再レビュー（`ichy-review`）。
- レポート以外のファイルの削除、空ディレクトリの削除。
- `git rm` / コミット。削除は作業ツリーのファイルのみ。
