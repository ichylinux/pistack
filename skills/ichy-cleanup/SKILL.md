---
name: ichy-cleanup
description: Delete finished ichy-review / ichy-execute sessions — a session (all SPEC, REVIEW, and ASK files sharing one title, 001..NNN) is deleted only after every REVIEW in it is resolved and a RETRO with the same slug and session_date exists; unresolved sessions, sessions with no matching RETRO, and SPEC-only sessions that still need review are never touched, except that a SPEC-only session whose SPECs are all superseded is deleted once that RETRO exists. A slug with no SPEC and no REVIEW is a session only when every ASK is done; if abandoned ASKs are all that keeps it, a directory run without `--slug` deletes it without a RETRO unless git cannot restore it or it has a phase ASK, and a session with a SPEC or REVIEW is kept whole while any of its ASKs is not done. The ASK records of a deleted session are deleted with it. `--slug` limits a run to the named titles. Internal skill started by ichy-mode; it is not a direct entry point. Fixing findings is ichy-fix, not this skill.
---

# ichy-cleanup

`ichy-review` / `ichy-execute` が `<cwd>/.pistack/sessions/` に作ったセッションを、対応が終わったものだけ削除する。**セッション = 同じ slug の SPEC / REVIEW / ASK の集合**（`001`〜`NNN`）。セッションに REVIEW が1件以上あり、その REVIEW がすべて解決済みになり、かつそのセッションの RETRO が保存されているときだけ、セッションの SPEC / REVIEW / ASK をすべて削除する。REVIEW の解決判定はフロントマター `status` と各指摘の `状態` のみ。本文を読んで推測しない。**SPEC の `status` と SPEC 内の指摘は解決判定に使わない**（SPEC は指摘レポートではない）。ただし、解決判定とは別に、最新の SPEC が `ready` か `implementing`（未実装）のセッションは残す。ASK は、そのセッションを削除するときだけ一緒に削除する。

ハーネス差分（呼び出し記法、サブエージェントの起動方法、モデル解決、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

このスキルは `ichy-mode` が起動する内部スキルであり、直接実行の入口ではない。

**SPEC だけのセッションは、`superseded` 以外の SPEC を含む限り削除しない。** REVIEW が1件もない SPEC は未レビューの仕様として残す（`status` が `draft` / `implementing` / `blocked` / `implemented` のいずれでも同じ扱い）。ただし `--keep-latest` 指定時はこの限りではなく、セッション内の最新1件だけを残す。また、そのセッションの SPEC が**すべて `superseded`**（置換済み）なら、残しても次の cleanup で `spec only` として永久に残るだけなので削除対象にする。

**解決済み REVIEW の後に作られた SPEC も消さない。** セッションの最新ファイル（`NNN` の数値順 → 同一 `NNN` なら日付 → SPEC 優先）が `superseded` でない SPEC なら、その SPEC はまだレビューされていないのでセッションごと残す（`newer SPEC pending review`）。日付が逆転していても `NNN` が大きい SPEC を新しいとみなす。ただし `--keep-latest` 指定時は、最新1件（= その SPEC）だけを残す通常動作にする。

**解決済みでも、最新の SPEC（`superseded` を除く）が `ready` か `implementing` のセッションは、まだ実装が終わっていないので、SPEC / REVIEW / ASK / ARENA をすべて残す。** RETRO があっても、`--keep-latest` / `--keep-superseded` を付けても消さない。`implementing` は、実装の途中で止まった SPEC である。`draft` と `blocked` はこの条件に入れず、解決済みなら削除する。

**SPEC / REVIEW が1件も無い ASK だけの slug も、すべての ASK が `status: done` ならセッションとして扱う。** 開始日は最古の ASK ファイル名日付になり、RETRO の `session_date` と一致すれば削除する。`done` でない ASK が1件でも残る間は残す（理由は `ASK not done (status=...)`）。`ready`（ヒアリングを終え、実装を待つ ASK）も `done` ではないので、`ready` の ASK だけの slug は振り返りの対象にも削除の対象にもならない。明示パスに ASK は渡せない。

**取りやめた ASK（`status: abandoned`）だけは、RETRO が無くても削除できる。** 決定を実装していないので、蒸留するものが無いためである。条件は次のすべてである。
- 同じ slug の SPEC も REVIEW も無く、ASK がすべて `done` か `abandoned` で、`abandoned` が1件以上ある。
- フェーズの ASK（`## 前提` に `- フェーズ:` の行がある）が1件も無い。ichy-mode の「前のフェーズの確認」がファイルの有無で完了を判断し、`abandoned` の ASK を開き直して使うためである。
- slug のすべての ASK が git の HEAD にあり、HEAD から未コミットの変更が無い（消しても内容を戻せる）。リポジトリ外のファイルと無視されたファイルは満たさない。
- `--slug` も明示パスも無いディレクトリ実行である。`実装して`、`レビューして直して`、セッション完了、`振り返り` の自動の cleanup は明示パスか `--slug` を使うので、取りやめた ASK を消さない。引数なしの `--apply` は、`解決済みを掃除して` でユーザが確認したあとだけ実行する。

`--apply` は、`rm` の直前に slug 単位で同じ条件と claim をもう一度確かめる。判定の後に変わった slug は丸ごと残し、先に出した `DELETE` の行の後に、理由が `changed during cleanup: ...` の `KEEP` の行（claim が取られていれば `SKIP`）を出す。削除件数とコミットには含めない。

**SPEC / REVIEW のあるセッションでも、同じ slug の ASK が1件でも `status: done` でなければ、そのセッションの SPEC / REVIEW / ASK / ARENA をすべて残す。** 理由は ASK だけのセッションと同じ `ASK not done (status=...)`（status が無い ASK は `unknown`）。対話が未完了のまま蒸留も削除もしない。この理由は、閉じていないフェンス、未解決の REVIEW、spec only、未レビューの新しい SPEC、未実装の SPEC より後で、`--keep-superseded`、`--keep-latest`、RETRO が無いことより前に見る。したがって `--keep-latest` / `--keep-superseded` を付けても、そのセッションのファイルは1件も消さない。

セッション内に未解決の REVIEW が1件でも残っている間は、そのセッションの SPEC / REVIEW / ASK を `001` からすべて残す（古いファイルだけ先に消さない）。

**振り返りが保存されていないセッションは削除しない。** 削除単位は slug 全体であり、日付では分割しない。その slug の `session_date` は、いま残っている SPEC / REVIEW のファイル名日付のうち最も古い日付である（SPEC / REVIEW が無い ASK だけのセッションでは最古の ASK 日付。SPEC / REVIEW があるとき ASK の日付は使わない。その回に削除するファイルだけからは求めない）。セッションディレクトリの隣の `.pistack/retrospecives/` を非再帰で見て、`*-RETRO.md` のフロントマター `slug` がその slug に一致し、`session_date` または `sessions` の各値（`<slug>/<開始日>/<NNN>`）の開始日が最古日付に一致するものが1つでもあれば振り返り済みとする。ファイル名だけでは一致しない。`session_id` は見ない。`session_id` の無い旧 RETRO も、`slug` と `session_date` が一致すれば振り返り済みである。RETRO の `date` やファイルの新しさは見ない。ディレクトリが無い、RETRO が1件も無い、別 slug、別 `session_date` のときは削除しない。より新しい日付だけが一致する RETRO では slug 全体を残す。最古日付が一致すれば、より新しい日付のファイルもまとめて削除する。同 slug に開始日が複数あるときは、最古日の RETRO 1本で slug 全体を削除する（開始日ごとではない）。`ichy-retrospective` は同じタイトルの RETRO を1本にまとめ、後続セッションを追記したとき、その開始日を `sessions` に足す。前のセッションを削除した後に残る後続セッション（最古日付が新しい）は、その開始日が同じ RETRO の `sessions` にあれば削除できる。まだ追記されていない後続セッションは、その開始日が無いので残る。逃げ道のフラグは無い。残す理由は `no RETRO for this session; run ichy-retrospective first`。ただし slug の RETRO が、最古日付 S より後で SPEC / REVIEW の最大日付 E 以下の開始日 d を記録しているときは、理由は `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` になる。未解決、spec only、未レビューの新しい SPEC、`--keep-latest` の最新1件、`--keep-superseded`、閉じていないフェンスは、これまでどおりそちらの理由を優先する。RETRO ファイル自体は削除しない。

## 手順

1. **対象を確定**
   - `<cwd>/.pistack/sessions/` 配下の `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` と `YYYY-MM-DD-<slug>-<NNN>-SPEC.md`。引数なし、`.pistack`、`.pistack/`、`./.pistack` は同じディレクトリを指す。ディレクトリが無いときは `not found` で終わり、ディレクトリは作らない。レビュー対象のプロジェクトルートで実行する（`cd` でスキルディレクトリへ移動しない）。保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。`.pistack/.gitignore` は ichy-mode の起動時にだけ作る。ほかでは git add も .gitignore も書かない。cleanup は git 管理下かどうかを削除条件にしない。
   - ディレクトリを再帰探索しない。`tmp` は `tmp` というディレクトリで、保存先ではない。
   - 名前検証は新形式のみ。旧形式（例: `YYYY-MM-DD-REVIEW-<slug>-<NNN>.md`）や新形式でない `*-REVIEW.md` / `*-SPEC.md` は探索・削除しない。名前が合わない `*-REVIEW.md` / `*-SPEC.md` は `ignoring ...` を stderr に出す。
   - **ASK ファイル（`*-ASK.md`）は、そのセッションを削除するときだけ対象になる。** 同じ slug の `YYYY-MM-DD-<slug>-<NNN>-ASK.md` をセッションの一部として扱い、SPEC / REVIEW と一緒に削除する。
   - **ARENA ファイル（`*-ARENA.md`）も ASK と同じ扱いにする。** 同じ slug の SPEC / REVIEW / ASK があるセッションの一部として、そのセッションの削除と同じ条件で削除する。ARENA だけの slug（同じ slug の SPEC / REVIEW / ASK が無い）は触らない（削除も KEEP の行も出さない）。ARENA は arena（`ichy-mode` の SKILL.md「arena」）が作る統合ノートと候補差分の記録である。ASK だけの slug（SPEC / REVIEW が無い）は、すべての ASK が `status: done` のときだけセッションとして扱う（開始日は最古の ASK ファイル名日付。取りやめた ASK を含む slug は上の条件で扱う）。名前が新形式でない `*-ASK.md` は無視する。ASK を明示パスで渡すと `not a report name: ...` で exit 1（ASK からセッションを特定させない）。
   - `--slug <slug>`（繰り返し可）は、ディレクトリ実行（引数なしを含む）の対象を、その slug の SPEC / REVIEW / ASK / ARENA だけに絞る。ASK だけのセッションも絞れる。指定外の slug のファイルは `DELETE` / `KEEP` / `SKIP` のどの行にも出さず、削除もしない。明示パスと併用すると exit 1。値が無い、空、または `-` で始まる（`--slug --apply` のように別のオプションを取り込む）`--slug` も exit 1。1件も一致しないときは `no session for --slug <slug,...> in <dir>` を出して exit 0（何も消さない）。複数タイトルのうち決まったタイトルだけを消すとき（ichy-mode の `振り返り`）に使う。
   - `--porcelain` を付けると、各ファイルを `DELETE` / `KEEP` / `SKIP` TAB `<slug>` TAB `<kind>` TAB `<絶対パス>` TAB `<理由>` の1行で出す（`DELETE` の理由は空、`SKIP` の理由は `host:owner`）。要約行は stderr に出る。呼び出し元が slug を列で読むとき（ichy-mode の `振り返り` の `ASK not done` の報告）に使う。ファイル名から slug を切り出させない。
   - 明示パスは `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md` か `YYYY-MM-DD-<slug>-<NNN>-SPEC.md` の形が必要。**渡したファイルの同じディレクトリ・同じ slug のセッション全体**を対象にする（そのファイルだけではない）。SPEC を渡しても REVIEW を渡しても同じ。旧形式や非新形式名を渡すと `not a report name: ...` で exit 1（読み取り専用の `list-findings.sh` と非対称だが意図的）。
2. **ドライラン**
   ```bash
   bash <skill-dir>/scripts/cleanup-reviews.sh
   ```
   `DELETE` / `KEEP` が1ファイル1行で出る。先頭の `[REVIEW]` / `[SPEC]` / `[ASK]` で種別が分かる。REVIEW 行は `open <未対応>/<総数>`、SPEC / ASK 行は指摘数を出さない。`KEEP` の右側に残す理由が出る。他の実行が保持しているセッションは削除しない。ドライランも `--apply` も、そのファイルを `SKIP [busy] <path>  <- host:owner` と出す。`host` は claim のホスト名、`owner` はセッション ID である。claim にハーネスがあれば `host/harness:owner` と出す（`--porcelain` は `host:owner` のまま）。保持の意味は ichy-mode の「未完了セッション」と同じで、TTL は既定 1800 秒、`ICHY_CLAIM_TTL_SECONDS` で上書きできる。`child_running` が `1` のあいだ、別ホストからは自動では奪わない。奪うのは ichy-mode の `--steal` または `ICHY_SESSION_STEAL=1` だけであり、cleanup は奪らない。`<cwd>/.pistack/claims/` と `*.claim` は削除しない。呼び出し元が同じ実行の claim を持っていると自分のセッションもスキップされる。呼び出し元は release してから渡す。
3. **一覧を確認**
   - `DELETE` 行だけが削除対象。`KEEP` 行は理由を読み、消すべきものが残っていないか確認する。
   - `session unresolved (see <report>)` は「同じセッションの REVIEW が未解決」の意味。SPEC / ASK も一緒に残る。そのセッションは `ichy-fix` で片付けるまで一切触らない。
   - `spec only; no REVIEW in session` は「SPEC だけでレビューされていないセッション」。未レビューの仕様を守るため残す。
   - `SPEC not implemented (status=<status>; see <spec>)` は「最新の SPEC が `ready` か `implementing` で、実装が終わっていないセッション」。`<status>` はその SPEC の `status` である。ASK の `status` と RETRO の有無を問わず、丸ごと残す。解除するには、実装する（`実装して` で `implemented` になる。`implementing` は同じ SPEC の続きを実装する）か、実装しないと決めたら人が SPEC の `status` を `superseded` にする。cleanup は SPEC を書き換えない。
   - `ASK not done (status=<status>)` は「`done` でない ASK が残るセッション」。SPEC / REVIEW があってもなくても同じ。対話が未完了なので、そのセッションの SPEC / REVIEW / ASK / ARENA をすべて残す。
     - `abandoned`（セッショントークを打ち切った ASK）も `in-progress` も `ready`（ヒアリングを終え、実装を待つ ASK）も、status の無い ASK も `done` ではない。このセッションは cleanup のどの実行でも消えず、フラグでも消せない。例外は、上の条件を満たす、SPEC も REVIEW も無い取りやめた ASK だけである。SPEC か REVIEW がある slug の `abandoned` は、理由が `ASK not done (status=abandoned; the slug has a SPEC or REVIEW)` になる。`abandoned` はタスクメモ（`list-in-progress-asks.sh`）にも出ない。SPEC の無い `ready` はタスクメモに出る。
     - `ready` の ASK は、`ichy-execute` がその ASK から SPEC を作ったときに `done` になる。
     - 同じ slug の SPEC がある `ready` の ASK は、その ASK から SPEC を作った `ichy-execute`、または利用者が `finalize-ask.sh <ask> --status done` で `done` にする（開き直してタスクメモから進めない）。閉じる前に、その SPEC がこの ASK から作られたものかを確かめる。
     - 解除するには、`finalize-ask.sh <ask> --status in-progress` で開き直してタスクメモから回答を終える（`--status done` は未回答の `Q-###` が残る間は拒否される）か、人が ASK を整理する（回答を記録して `done` にする、不要な ASK を消す）。cleanup は ASK の status を書き換えない。
   - `abandoned, but a phase ASK is kept (see <ask>)` は「取りやめた ASK だけの slug だが、フェーズの ASK がある」。フェーズの作業がすべて終わり、要らないと分かっているときだけ、人が消す。
   - `abandoned, but cannot be restored from git: <理由> (see <ask>)` は「取りやめた ASK だけの slug だが、消すと内容を戻せない ASK がある」。`<理由>` は `not in a git repository`、`not in git HEAD`、`uncommitted changes` のどれかである。その ASK をコミットすれば次の掃除で消える。cleanup は ASK をコミットしない。
   - `newer SPEC pending review` / `session has newer SPEC pending review (see <spec>)` は「解決済み REVIEW の後に作られた未レビューの SPEC がある」。その SPEC がレビューされるまで（より大きい `NNN` の REVIEW ができるまで）セッションごと残す。
   - `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` は「slug の RETRO はあるが、開始日が S < d <= E でずれている」。slug ごとに `fix: <slug>: RETRO start date <d> -> <S>: bash <fix-retro-start-date.sh> <開始ファイル>` の行を要約行の前に出す。このコマンドは RETRO を変えず、蒸留が要る範囲を報告する（exit 3）。開始ファイルを名指しして `ichy-retrospective` を起動し、蒸留と `--distilled` の書き換えを済ませてから cleanup をやり直す。cleanup は RETRO を書き換えない。
   - `no RETRO for this session; run ichy-retrospective first` は「削除条件は満たしたが、slug が一致し、`session_date` か `sessions` の開始日が一致する RETRO が無い」。`ichy-retrospective` で保存してから再度掃除する。フラグでは消せない。
   - REVIEW が `open` / `partial` でも指摘が0件なら削除対象（対応不要で終わったもの）。書き終えていない REVIEW は残す（「判定」）。
4. **ユーザーに確認**
   - 削除は取り消せない。git 管理下かどうかは問わない。`DELETE` 件数と代表ファイル名を1〜3行で示し、削除してよいか確認する。SPEC と ASK も消えることを伝える。取りやめた ASK（`DELETE [ASK][abandoned ]`）があれば、その件数も伝える。
   - `--apply` で削除に成功した追跡ファイルは、cleanup が `chore(cleanup): 完了した ichy セッションを削除` として1コミットにまとめる。未追跡の削除はコミットしない。`git rev-parse --show-toplevel` が失敗する（リポジトリ外）ときはコミットせず、エラーにもしない。ドライランでは HEAD も index も動かさない。
   - 依頼が「消して」と明確なら確認を飛ばしてよい。ただし、取りやめた ASK が `DELETE` にあり、承認済みと渡されていなければ、確認を飛ばさない。曖昧なら1問だけ聞く。
5. **削除**
   ```bash
   bash <skill-dir>/scripts/cleanup-reviews.sh --apply
   ```
   集計は `deleted N file(s); M left in <dir>`、ドライランは `dry run: N file(s) would be deleted`、削除対象が無いときは `nothing to delete (N file(s) checked)`。件数は SPEC / ASK を含むファイル数（明示パス時は対象セッション内のファイル数）。
   `--apply` では、削除に成功したファイルのうち git で追跡されているもの（HEAD にあるもの。`git add` しただけのファイルは含めない）だけを、その後 `git commit -- <pathspec>` で1コミットにする。他のステージ済み・未ステージ・未追跡の変更は含めない。`git add -A` と `git commit -a` は使わない。追跡ファイルが1件も消えていなければコミットしない。コミットに成功したときだけ、集計の次の行に `committed N deletion(s) in <toplevel>` を出す。N はコミットした追跡ファイル数、`<toplevel>` は `git rev-parse --show-toplevel` のパスである。コミットが失敗しても削除は戻さない。stderr に `cleanup-reviews: commit failed: ...` を1行出し、exit 1。削除件数の stdout は失敗時も出す。
6. **報告** — 削除件数、残件数、残した理由の要点を5行以内で返す。追跡ファイルをコミットしたときは、その件数と toplevel も返す。

## 判定

「REVIEW が解決済み」の定義は、`ok` / `fixed` / `open` / `partial` で must-fix の未対応が0件、指摘が0件、または `superseded`。ただし、書き終えていない REVIEW は、指摘の有無にかかわらず未解決とする。書き終えていないとは、フロントマターの `written` が `yes` でないことである。`written` 行の無い古い REVIEW では、`status: open` で指摘が0件、かつ雛形の記入欄（`target` / `scope` の `TBD`、または要約の案内文）が残ることである（同じ slug のより新しい REVIEW があるときは、この理由では未解決にしない）。must-fix は重要度が low / info 以外の open（空・不明の状態を含む）。low と info の open は未対応の表示には残るが、解決済みを妨げない。low と info は旧レポートにだけ現れる重要度で（ichy-review は今は critical / high / medium だけを書く）、この読み取りは後方互換のために残す。`question` と `regression` は重要度に関係なく未解決。`regression` は fix 由来の回帰の印で、open の件数には入らないが、解決済みを妨げる。

下表の『削除』は、いずれも slug が一致し、`session_date` または `sessions` の開始日が最古日付と一致する RETRO があることが前提（取りやめた ASK だけの slug を除く）。

| セッション / ファイルの状態 | 既定 | 意味 |
| --- | --- | --- |
| セッションに未解決の REVIEW が1件でもある | 残す | セッションの SPEC / REVIEW / ASK をすべて残す。未解決が解消するまで対象外 |
| セッションに REVIEW が1件もない（SPEC のみ・`superseded` 以外を含む） | 残す | 未レビューの仕様を消さない。`status` は問わない（`--keep-latest` 時は最新1件だけ残す） |
| セッションに REVIEW が1件もなく、SPEC がすべて `superseded` | 削除 | 置換済みのみ。残すと永久に `spec only` で残るため削除する（`--keep-superseded` で残せる） |
| セッションの最新ファイルが `superseded` でない SPEC | 残す | 解決済み REVIEW の後に作られた未レビューの SPEC。レビューされるまでセッションごと残す（`--keep-latest` 時は最新1件だけ残す） |
| セッションが解決済みで、最新の SPEC が `ready` か `implementing` | 残す | まだ実装していない。理由は `SPEC not implemented (...)`。`ASK not done`、履歴のフラグ、RETRO より先に見る |
| セッションが解決済みで、一致する RETRO があり、同じ slug の ASK がすべて `done` | 削除 | `--keep-latest` / `--keep-superseded` でも ASK は残さない |
| セッションが削除条件を満たすが、RETRO はあり開始日がずれている（S < d <= E） | 残す | 理由は `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh`。`fix:` 行の `fix-retro-start-date.sh` は `--distilled` なしでは RETRO を変えない。蒸留して `--distilled` を付けてから再度掃除する |
| セッションが削除条件を満たすが、一致する RETRO が無い | 残す | SPEC / REVIEW / ASK を残す。理由は `no RETRO for this session; run ichy-retrospective first`。ディレクトリが無い・RETRO が0件・別 slug・別 session_date も同じ。逃げ道フラグは無い |
| セッションが未解決で、同じ slug の ASK がある | 残す | `KEEP [ASK] ... <- session unresolved` など。ASK だけ孤児にしない（ARENA も同じ。`KEEP [ARENA] ...`） |
| セッションが削除条件を満たし、同じ slug の ARENA がある | 削除 | `DELETE [ARENA] ...`。ARENA は ASK と同じ扱い。同じ slug の SPEC / REVIEW / ASK が無い ARENA は対象外 |
| SPEC / REVIEW が無く、すべての ASK が `done` で、一致する RETRO がある | 削除 | ASK だけのセッションも同じ RETRO ゲートを通る。開始日は最古の ASK 日付 |
| SPEC / REVIEW が無く、ASK がすべて `done` か `abandoned`（`abandoned` が1件以上）で、フェーズの ASK が無く、全件が HEAD から戻せる | 削除 | RETRO は要らない。`--slug` の無いディレクトリ実行だけ。`--slug` では `ASK not done (status=abandoned)` で残す |
| 同じく取りやめた ASK だけだが、フェーズの ASK があるか、HEAD から戻せない ASK がある | 残す | 理由は `abandoned, but ...` |
| SPEC / REVIEW が無く、`done` でも `abandoned` でもない ASK が残る | 残す | 理由は `ASK not done (status=...)`。対話が未完了のまま蒸留しない |
| SPEC / REVIEW があり、同じ slug に `done` でない ASK が残る | 残す | SPEC / REVIEW / ASK / ARENA をすべて残す。理由は `ASK not done (status=...)`。未解決・spec only・未レビューの新しい SPEC の理由が先。`--keep-latest` / `--keep-superseded` でも消さない |
| REVIEW が書き終えていない（`written` が `yes` でない、など。上の定義） | 残す | レビューの途中で止まった。指摘が既にあっても、対応済みでも残す |
| REVIEW の指摘0件（`status` が既知で、書き終えている） | 削除 | 対応完了・対応不要 |
| REVIEW が `ok` | 削除 | 指摘なし |
| REVIEW が `fixed` | 削除 | must-fix の open も `question` も `regression` もなし。low / info の open は残ってよい |
| REVIEW が `superseded` | 削除 | 新レポートに置換済み＝セッション終了（残すなら `--keep-superseded`） |
| REVIEW が `open` / `partial`（must-fix、`question`、または `regression` あり） | 残す | 周回する指摘、未回答の質問、または fix 由来の回帰が残る |
| REVIEW が `open` / `partial`（must-fix 0件。low / info の open は残ってよい） | 削除 | low と info だけではセッションを終わらせる。残件は RETRO の未解決に残す |
| REVIEW の status が不明・欠落 | 残す | 手で直す |
| SPEC の `status` / 指摘 | 解決判定には使わない | `--keep-superseded` の `superseded` 判定と表示には使う。REVIEW が解決済みなら SPEC も一緒に削除する。例外として、最新の SPEC が `ready` か `implementing` なら残す |

- 既定は「完了したセッションはすべて削除」（`superseded` の SPEC / REVIEW も削除対象）。履歴を残したいときだけ `--keep-latest`（**セッション内で `NNN` の数値順 → 同一 `NNN` なら日付 → SPEC 優先の最新1件**を残す。SPEC / REVIEW を問わず、SPEC のみのセッションにも効く）、`superseded` のファイルだけ残したいときは `--keep-superseded`（SPEC / REVIEW の両方に効く）。
- `--keep-latest` で最古日付のファイルを消すと、残っている SPEC / REVIEW の最古日付が新しい `session_date` になる。既存 RETRO の `session_date` は元の日付のままなので、残りは `no RETRO for this session; run ichy-retrospective first` で残る。`ichy-retrospective` は開始ファイルを消した残りを別セッションとして扱い、同じ RETRO に追記して、その開始日を `sessions` に足す。すると次の cleanup で削除できる。`session_date` は残っている SPEC / REVIEW 全体の最古日付であり、その回の削除候補だけからは求めない。
- `--keep-latest` / `--keep-superseded` で `superseded` の SPEC だけが残ったセッションは、残ったファイルの日付が `session_date` のままなら、次の cleanup（フラグなし）で削除できる（SPEC がすべて `superseded` のため）。
- `superseded` を消すと新レポートの `supersedes` は履歴参照として宙に浮く。これは既定で許容する（旧ファイルの内容は新ファイルと git 履歴に残る）。
- フロントマターが `fixed` / `ok` / `open` / `partial` でも、must-fix（low / info 以外。重要度が空・未知の値も含む）の未対応、または `question` か `regression` が1件でもあれば、そのセッションは未解決として残す。low と info の open だけでは残さない。表示の `open <未対応>/<総数>` は重要度を分けず、low と info も含む。
- 取りやめた ASK だけの slug を除き、git 管理下かどうかは SPEC / REVIEW / ASK の削除条件にしない。未追跡ファイルも、他の削除条件を満たせば削除する。
- `--apply` で削除に成功した追跡ファイルは、セッションディレクトリを含むリポジトリで1コミットにまとめる。コミットに含めるパスは、その成功した追跡ファイルだけである。ドライランは git の HEAD も index も動かさない。リポジトリ外ではコミットしない。

## やらないこと

- 最新の SPEC が `ready` か `implementing` の未実装のセッションの削除。
- 指摘の修正（`ichy-fix`）、レポート / SPEC の書き換え・採番・再レビュー（`ichy-review` / `ichy-execute`）。
- `done` でない ASK が残るセッションの削除（SPEC / REVIEW があってもなくても）。例外は、条件を満たす取りやめた ASK だけの slug である。
- RETRO（`.pistack/retrospecives/`）の削除・作成・書き換え。読むのは、削除してよいかを slug と `session_date` / `sessions` で決めるときだけである。
- セッションに属さないファイル、空ディレクトリの削除。
- `list-findings.sh` の変更（SPEC を指摘レポートとして扱わない）。
- `git add -A`、`git commit -a`、`git checkout`、`git rm`。削除そのものは `rm`。`--apply` で削除に成功した追跡ファイルだけを `git commit -- <pathspec>` で1コミットにまとめることはする。ドライランでは git の状態を動かさない（取りやめた ASK の判定で読むだけ）。
