---
name: ichy-cleanup
description: Delete finished ichy-review / ichy-execute sessions — a session (all SPEC, REVIEW, and ASK files sharing one title, 001..NNN) is deleted only after every REVIEW in it is resolved; unresolved sessions and SPEC-only sessions that still need review are never touched, except that a SPEC-only session whose SPECs are all superseded is deleted. The ASK records of a deleted session are deleted with it. Use when asked to clean up or delete finished review reports and their specs (解決済みのレビュー結果を削除, レビュー結果を掃除, 古いレビューレポートを片付けて). Fixing findings is ichy-fix, not this skill.
---

# ichy-cleanup

`ichy-review` / `ichy-execute` が `<cwd>/.pistack/sessions/` に作ったセッションを、対応が終わったものだけ削除する。**セッション = 同じ slug の SPEC / REVIEW / ASK の集合**（`001`〜`NNN`）。セッションに REVIEW が1件以上あり、その REVIEW がすべて解決済みになったときだけ、セッションの SPEC / REVIEW / ASK をすべて削除する。判定は REVIEW のフロントマター `status` と各指摘の `状態` のみ。本文を読んで推測しない。**SPEC の `status` と SPEC 内の指摘は解決判定に使わない**（SPEC は指摘レポートではない）。ASK の内容は `ichy-retrospective` の RETRO に移っている前提で、セッションと一緒に削除する。

ホスト差分（呼び出し記法、子の起動方法、モデル解決、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

**SPEC だけのセッションは、`superseded` 以外の SPEC を含む限り削除しない。** REVIEW が1件もない SPEC は未レビューの仕様として残す（`status` が `draft` / `implementing` / `blocked` / `implemented` のいずれでも同じ扱い）。ただし `--keep-latest` 指定時はこの限りではなく、セッション内の最新1件だけを残す。また、そのセッションの SPEC が**すべて `superseded`**（置換済み）なら、残しても次の cleanup で `spec only` として永久に残るだけなので削除対象にする。

**解決済み REVIEW の後に作られた SPEC も消さない。** セッションの最新ファイル（`NNN` の数値順 → 同一 `NNN` なら日付 → SPEC 優先）が `superseded` でない SPEC なら、その SPEC はまだレビューされていないのでセッションごと残す（`newer SPEC pending review`）。日付が逆転していても `NNN` が大きい SPEC を新しいとみなす。ただし `--keep-latest` 指定時は、最新1件（= その SPEC）だけを残す通常動作にする。

セッション内に未解決の REVIEW が1件でも残っている間は、そのセッションの SPEC / REVIEW / ASK を `001` からすべて残す（古いファイルだけ先に消さない）。

## 手順

1. **対象を確定**
   - `<cwd>/.pistack/sessions/` 配下の `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` と `YYYY-MM-DD-<slug>-<NNN>-SPEC.md`。引数なし、`.pistack`、`.pistack/`、`./.pistack` は同じディレクトリを指す。ディレクトリが無いときは `not found` で終わり、ディレクトリは作らない。レビュー対象のプロジェクトルートで実行する（`cd` でスキルディレクトリへ移動しない）。保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。スキルは git add も .gitignore も書かない。追跡したファイルは cleanup が既定で消さない（`--allow-tracked` で削除できる）。
   - ディレクトリを再帰探索しない。`tmp` は `tmp` というディレクトリで、保存先ではない。
   - 名前検証は新形式のみ。旧形式（例: `YYYY-MM-DD-REVIEW-<slug>-<NNN>.md`）や新形式でない `*-REVIEW.md` / `*-SPEC.md` は探索・削除しない。名前が合わない `*-REVIEW.md` / `*-SPEC.md` は `ignoring ...` を stderr に出す。
   - **ASK ファイル（`*-ASK.md`）は、そのセッションを削除するときだけ対象になる。** 同じ slug の `YYYY-MM-DD-<slug>-<NNN>-ASK.md` をセッションの一部として扱い、SPEC / REVIEW と一緒に削除する。ASK だけの slug（SPEC / REVIEW が無い）は探索しない。名前が新形式でない `*-ASK.md` は無視する。ASK を明示パスで渡すと `not a report name: ...` で exit 1（ASK からセッションを特定させない）。
   - 明示パスは `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` か `YYYY-MM-DD-<slug>-<NNN>-SPEC.md` の形が必要。**渡したファイルの同じディレクトリ・同じ slug のセッション全体**を対象にする（そのファイルだけではない）。SPEC を渡しても REVIEW を渡しても同じ。旧形式や非新形式名を渡すと `not a report name: ...` で exit 1（読み取り専用の `list-findings.sh` と非対称だが意図的）。
2. **ドライラン**
   ```bash
   bash <skill-dir>/scripts/cleanup-reviews.sh
   ```
   `DELETE` / `KEEP` が1ファイル1行で出る。先頭の `[REVIEW]` / `[SPEC]` / `[ASK]` で種別が分かる。REVIEW 行は `open <未対応>/<総数>`、SPEC / ASK 行は指摘数を出さない。`KEEP` の右側に残す理由が出る。
3. **一覧を確認**
   - `DELETE` 行だけが削除対象。`KEEP` 行は理由を読み、消すべきものが残っていないか確認する。
   - `session unresolved (see <report>)` は「同じセッションの REVIEW が未解決」の意味。SPEC / ASK も一緒に残る。そのセッションは `ichy-fix` で片付けるまで一切触らない。
   - `spec only; no REVIEW in session` は「SPEC だけでレビューされていないセッション」。未レビューの仕様を守るため残す。
   - `newer SPEC pending review` / `session has newer SPEC pending review (see <spec>)` は「解決済み REVIEW の後に作られた未レビューの SPEC がある」。その SPEC がレビューされるまで（より大きい `NNN` の REVIEW ができるまで）セッションごと残す。
   - REVIEW が `open` / `partial` でも指摘が0件なら削除対象（テンプレート・対応不要で終わったもの）。
4. **ユーザーに確認**
   - 削除は取り消せない。追跡したファイルは既定で残る（`--allow-tracked` で削除できる）。`DELETE` 件数と代表ファイル名を1〜3行で示し、削除してよいか確認する。SPEC と ASK も消えることを伝える。
   - 依頼が「消して」と明確なら確認を飛ばしてよい。曖昧なら1問だけ聞く。
5. **削除**
   ```bash
   bash <skill-dir>/scripts/cleanup-reviews.sh --apply
   ```
   集計は `deleted N file(s); M left in <dir>`、ドライランは `dry run: N file(s) would be deleted`、削除対象が無いときは `nothing to delete (N file(s) checked)`。件数は SPEC / ASK を含むファイル数（明示パス時は対象セッション内のファイル数）。
6. **報告** — 削除件数、残件数、残した理由の要点を5行以内で返す。

## 判定

「REVIEW が解決済み」の定義は、`ok` / `fixed` / `open` / `partial` で must-fix の未対応が0件、指摘が0件、または `superseded`。must-fix は重要度が low / info 以外の open（空・不明の状態を含む）。low と info の open は未対応の表示には残るが、解決済みを妨げない。`question` は重要度に関係なく未解決。

| セッション / ファイルの状態 | 既定 | 意味 |
| --- | --- | --- |
| セッションに未解決の REVIEW が1件でもある | 残す | セッションの SPEC / REVIEW / ASK をすべて残す。未解決が解消するまで対象外 |
| セッションに REVIEW が1件もない（SPEC のみ・`superseded` 以外を含む） | 残す | 未レビューの仕様を消さない。`status` は問わない（`--keep-latest` 時は最新1件だけ残す） |
| セッションに REVIEW が1件もなく、SPEC がすべて `superseded` | 削除 | 置換済みのみ。残すと永久に `spec only` で残るため削除する（`--keep-superseded` で残せる） |
| セッションの最新ファイルが `superseded` でない SPEC | 残す | 解決済み REVIEW の後に作られた未レビューの SPEC。レビューされるまでセッションごと残す（`--keep-latest` 時は最新1件だけ残す） |
| セッションが解決済みで、同じ slug の ASK がある | 削除 | ASK の内容は RETRO に移っている前提。`--keep-latest` / `--keep-superseded` でも ASK は残さない |
| セッションが未解決で、同じ slug の ASK がある | 残す | `KEEP [ASK] ... <- session unresolved` など。ASK だけ孤児にしない |
| REVIEW の指摘0件（`status` が既知） | 削除 | 対応完了・対応不要・未記入テンプレート |
| REVIEW が `ok` | 削除 | 指摘なし |
| REVIEW が `fixed` | 削除 | must-fix の open も `question` もなし。low / info の open は残ってよい |
| REVIEW が `superseded` | 削除 | 新レポートに置換済み＝セッション終了（残すなら `--keep-superseded`） |
| REVIEW が `open` / `partial`（must-fix または `question` あり） | 残す | 周回する指摘、または未回答の質問が残る |
| REVIEW が `open` / `partial`（must-fix 0件。low / info の open は残ってよい） | 削除 | low と info だけではセッションを終わらせる。残件は RETRO の未解決に残す |
| REVIEW の status が不明・欠落 | 残す | 手で直す |
| SPEC の `status` / 指摘 | 解決判定には使わない | `--keep-superseded` の `superseded` 判定と表示には使う。REVIEW が解決済みなら SPEC も一緒に削除する |

- 既定は「完了したセッションはすべて削除」（`superseded` の SPEC / REVIEW も削除対象）。履歴を残したいときだけ `--keep-latest`（**セッション内で `NNN` の数値順 → 同一 `NNN` なら日付 → SPEC 優先の最新1件**を残す。SPEC / REVIEW を問わず、SPEC のみのセッションにも効く）、`superseded` のファイルだけ残したいときは `--keep-superseded`（SPEC / REVIEW の両方に効く）。
- `--keep-latest` / `--keep-superseded` で `superseded` の SPEC だけが残ったセッションは、次の cleanup（フラグなし）で削除できる（SPEC がすべて `superseded` のため）。
- `superseded` を消すと新レポートの `supersedes` は履歴参照として宙に浮く。これは既定で許容する（旧ファイルの内容は新ファイルと git 履歴に残る）。
- フロントマターが `fixed` / `ok` / `open` / `partial` でも、must-fix（low / info 以外。重要度が空・未知の値も含む）の未対応、または `question` が1件でもあれば、そのセッションは未解決として残す。low と info の open だけでは残さない。表示の `open <未対応>/<総数>` は重要度を分けず、low と info も含む。
- git 管理下のファイルは SPEC / REVIEW / ASK とも既定で削除しない（`--allow-tracked` で許可）。誤コミットしたレポートや SPEC を消すときに使う。

## やらないこと

- 指摘の修正（`ichy-fix`）、レポート / SPEC の書き換え・採番・再レビュー（`ichy-review` / `ichy-execute`）。
- セッションに SPEC / REVIEW が無い ASK だけのファイルの削除（探索対象外。消すときはユーザに確認して手で消す）。
- RETRO（`.pistack/retrospecives/`）の探索・削除（`ichy-retrospective` が作る知識であり、セッションの作業レポートではない）。
- セッションに属さないファイル、空ディレクトリの削除。
- `list-findings.sh` の変更（SPEC を指摘レポートとして扱わない）。
- `git rm` / コミット。削除は作業ツリーのファイルのみ。
