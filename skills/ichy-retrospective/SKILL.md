---
name: ichy-retrospective
description: Distill a finished ichy session into a retrospective — decisions and reasons (ADR-ready), lessons, reusable patterns, surprises, and handoff notes — saved under .pistack/retrospecives/ before ichy-cleanup deletes the SPEC / REVIEW / ASK files. Internal skill started by ichy-mode; it is not a direct entry point. It never deletes session files; ichy-cleanup does.
---

# ichy-retrospective

セッション（その slug に現存する SPEC / REVIEW の最古の日付を開始日とし、現存するファイルは1セッションとして扱う）から、次の作業に効く知識だけを蒸留して **RETRO** に残す。**同じタイトル（同じ slug）の RETRO は1本**であり、後のセッションはその RETRO に追記する。決定は将来 ADR に切り出せる形（背景・決定・理由・影響）で書く。セッションのファイルの削除は `ichy-cleanup` の責務である。

ハーネス差分（呼び出し記法、サブエージェントの起動方法、モデル解決、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

このスキルは `ichy-mode` が起動する内部スキルであり、直接実行の入口ではない。

## 原則

- **蒸留に徹する。** セッション本文の要約を作らない。残すのは 決定と理由 / 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り の5分類だけ。
- **決定は ADR の材料にする。** 1決定1ブロックで「背景・決定・理由・影響」を埋める。ADR ファイル自体は作らない（範囲外）。
- **根拠の無いことを書かない。** SPEC / REVIEW / ASK に書かれていない理由・学びを推測で補わない。理由がセッションから書けない決定は `D-###` にしない。背景と影響が書けないときは空欄で残す。
- **消えるファイルを参照しない。** cleanup は蒸留のあと SPEC / REVIEW / ASK を消す。RETRO は残る。新しい RETRO にセッションのファイルパスもファイル名も書かない。本文は、それらのファイルが無くても読める文だけにする。採番（`NNN`）や「どのレポートの何番」で消えるファイルへ戻さない。
- **ASK を読む。** 同じ slug の `*-ASK.md` があれば `Q-###` の回答から決定と理由・学びを拾う。回答文を貼らない。パスは記録しない。
- **ARENA を読んでよい（任意）。** 同じ slug の `*-ARENA.md` は arena の統合ノート（base の理由、各 graft の出所、却下した部分と理由、ルーブリック）と候補差分の記録である。決定の理由を残すための根拠として読んでよい。ARENA の有無は対象条件にしない（SPEC / REVIEW / ASK の判定は変えない）。ARENA が無いセッションも通常どおり蒸留する。ARENA の中身（候補差分のパッチ全文）は RETRO に貼らない。
- **削除しない。** SPEC / REVIEW / ASK を消さない。削除は `ichy-cleanup` だけが行う。RETRO が消えるのは、日付違いで分かれた同タイトルの RETRO を `new-retro-file.sh` が最古の1本へ統合するときだけである。
- **1タイトル1ファイル。** 同じタイトルの後続セッションは既存 RETRO に追記する。前の決定・学びは消さない、上書きしない。記録済みのセッションはスキップする。作り直すときだけ `--force` を使う。
- **サブエージェントは非対話。** 判断があるときは question で止まらない。判断が無く、振る舞いが変わる不明点があるときだけ質問を1つ返す。
- コミットとプルリクエストは `scripts/commit-mode.sh` の結果に従う（条件は `HOSTS.md`）。`none` と `resolved` のときはコミットもプッシュもしない（依頼があったときだけ）。`resolved` では、残0件でセッションが完了したときに PdM（ichy-mode）が RETRO を含めて1コミットにする。`pr` のときは、今回保存または更新した RETRO があるとき、依頼が無くてもコミットし、プッシュし、プルリクエストを作る。差分が無いときは作らない。既存の文体・命名・テスト流儀に合わせる。

## 入力

- 対象のセッション。単独起動で名指しが無ければ、`ichy-cleanup` が DELETE と判定するセッション、および解決済みだが RETRO がまだ無いため KEEP になるセッション。未保存の RETRO は削除を止めるだけで、蒸留は止めない。SPEC / REVIEW が解決済みで `done` でない ASK が残るため KEEP になるセッションも対象である（ASK は削除だけを止める）。ただし、最新の SPEC が `ready` か `implementing` のセッションは、まだ実装が終わっていないので、ASK の `status` を問わず対象外である（cleanup は `SPEC not implemented` で KEEP）。SPEC / REVIEW が1件も無い slug は、すべての ASK が `status: done` のときだけセッションとして対象になる。`ready`（ヒアリングを終え、実装を待つ ASK）は `done` ではないので、`ready` の ASK だけの slug は対象にならない。
- 作業ディレクトリ（既定はカレント）。
- `--force`（同じセッションの RETRO の作り直し。別セッションの RETRO には効かない）。
- 判断があるときの ASK。回答を要件・受け入れ基準に反映済みなら、その範囲で蒸留する。

## 手順

1. **対象を確定する**
   - 引数にセッションのファイル（`YYYY-MM-DD-<slug>-<NNN>-SPEC.md` または `-REVIEW.md`、SPEC / REVIEW が無いセッションでは `-ASK.md`）があれば、そのセッションだけを対象にする。名指しでも、最新の SPEC（`superseded` を除く）が `ready` か `implementing` なら RETRO を作らず、`0 sessions` と未実装であることを報告して終わる。
   - 名指しが無ければ次を実行し、`TARGET` 行のセッションを対象にする。TARGET は slug ごとに1行で、その直後の ASK 行（その slug の ASK すべて）を読む。
     ```bash
     bash <skill-dir>/scripts/list-retro-targets.sh
     ```
   - 対象が0件なら RETRO を作らず、`0 sessions` と報告して終わる。
   - 引数のパスが読めないときは、対象を推測せず止まる。
2. **材料を読む**
   - 対象セッションの SPEC / REVIEW と、そのセッションの ASK 行を読む。SPEC / REVIEW が無いセッションは ASK だけを読む。REVIEW は指摘の `状態` と `## 対応ログ`（何を直したか、検証結果）を見る。ASK は `Q-###` の 回答 / 確度 / 反映先 を見る。現存する同 slug のファイルはすべて同じセッションの材料である。
   - 読んだパスとファイル名は RETRO に写さない。「対象セッション」に残すのは slug とセッション開始日だけである。
3. **蒸留する**
   - 5分類に分ける。決定は `D-###` を振り、「背景・決定・理由・影響」を埋める。影響は差分・テスト・運用・互換への波及を書く。
   - 学びは「次に同じ状況でどうするか」が分かる形にする。再利用パターンは手順か判断の型にする。想定外は、期待と実際と次回の備えを書く。申し送りは次に担当する人が最初に読むことにする。
   - 理由が書けない決定（原則）は、学び・再利用パターン・申し送りのどれかに寄せる。決定文だけを並べても ADR の材料にならない。
   - セッションに無い決定・理由を足さない。1行で書けるものは1行にする。ASK の未確定（確度 `暫定` / `未回答`）は確定として書かない。
4. **保存する**
   ```bash
   bash <skill-dir>/scripts/new-retro-file.sh "<セッションのファイル>" --porcelain [--force]
   ```
   - `--porcelain` を付けると、stdout は `status=<created|appended|skipped>` TAB `slug=<slug>` TAB `path=<RETRO の絶対パス>` TAB `next_decision=D-###` の1行である。状態は stderr から推論せず、この `status=` を使う。この1行は、要約の `RETRO:` 行にそのまま写す（下の「要約」）。
   - `path=` が RETRO の絶対パス（`--porcelain` が無ければ stdout がそのパス）。テンプレートを蒸留結果で埋める（雛形の見出しは残す）。
   - `skip (exists): <path>` が stderr に出たら、このセッションは既に記録済みである。既存 RETRO を残してそのセッションを飛ばす。`--force` は依頼があったときだけ使う。
   - `append: <path>` が stderr に出たら、同じタイトルの既存 RETRO に今回のセッションを追記する。既存の行は消さない、書き換えない。各節の末尾に今回のセッションの分を足す。決定は `## 決定と理由` の末尾に、既存の最大の `D-###` の次の番号から振る（`ichy-adr` は番号の重複を拒否する）。その番号は手で数えず、stderr の `next-decision: D-###`（`--porcelain` では `next_decision=`）を使う。スクリプトは `## 決定と理由` のコードフェンスとコメントの外の `### D-###` だけを数える。スクリプトは `sessions` と「対象セッション」の `- 追記したセッションの開始日:` を書く。
   - `later-work: <slug>: <n> file(s) dated after <B> were added after the RETRO; distill only them` が `append:` と一緒に出たら、RETRO の作成後に足された後日の SPEC / REVIEW である。B より後の日付のファイルだけを読み、既存 RETRO の各節の末尾に足す。記録済みの分を書き直さない。
   - `merge: <from> -> <into>` が stderr に出たら、日付違いで分かれていた同タイトルの RETRO を、スクリプトが最古の1本へ統合した印である。節ごとに古い順で本文をつなぎ、後ろの決定の番号を振り直し（同じファイルの `決定と理由` の中の `D-###` の参照も振り直す。雛形のままの決定は持ち込まない）、他のファイルを消している。後ろのファイルの節の外の本文と、節の無いファイルの本文は、統合先の節の外の末尾に残す。コードフェンスの中は見出しとして扱わず、そのまま残す。統合後は上の `skip (exists)` か `append` に従う。
   - `--force` は、RETRO が記録しているセッションがこのセッション1つだけのときに限り作り直す。2セッション以上を記録した RETRO は `refusing to overwrite a merged RETRO` で失敗し、内容は変わらない。前のセッションの蒸留を失わないためである。分割した RETRO があるときは統合してから拒否する（統合の結果は残る）。
   - 記録済みかどうかは、既存 RETRO の `sessions`（無ければ `session_id`。値は `<slug>/<開始日>/<最小 NNN>`）が一致するか、同じ開始日でより小さい NNN の SPEC / REVIEW がまだ残っているかで決める（SPEC / REVIEW が無いセッションでは ASK）。`session_id` の無い旧 RETRO では `sources` が交差するかで決める。どちらも成り立たないときは同じタイトルの後続セッションとして追記する。新しい RETRO に `sources` は書かない。
   - セッション開始日は、その slug に現存する SPEC / REVIEW のファイル名日付のうち最も古い日付で、その日の SPEC / REVIEW の最小 NNN が開始ファイルである（渡したレポートの日付に依存しない）。現存するファイルは、RETRO の作成後に足された後日分を除いて1セッションである。ASK は開始日を決めない。同じ日付でより小さい NNN が後から足されたときは、記録済みの開始ファイルが残っている限り同じセッションのままである。SPEC / REVIEW が1件も無いセッションだけは、最古の ASK の日付を開始日とし、その日の最小 NNN の ASK を開始ファイルにする。その ASK の `title` が新しく作る RETRO のタイトルになる。
   - cleanup が `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` で KEEP し、`fix:` 行を出したとき（旧版の RETRO が開始日を後ろにずらして記録している）は、retro を最初から再実行しない（記録済みの分の蒸留が二重になる）。次の手順で直す。
     1. `bash <skill-dir>/scripts/fix-retro-start-date.sh <開始ファイル>` を叩く。RETRO は変わらず exit 3 で、stderr の `undistilled:` 行と `next-decision:` 行を読む。
     2. `undistilled:` の日付の SPEC / REVIEW / ASK を読み、既存 RETRO の各節の末尾に蒸留を足す（既存の行は消さない・書き換えない。決定は `next-decision:` の番号から振る）。
     3. `bash <skill-dir>/scripts/fix-retro-start-date.sh --distilled <開始ファイル>` を叩く。RETRO の開始日（`session_date` / `session_id` / `sessions` / ファイル名 / 本文の開始日）が正しい日付に直る。
     4. `new-retro-file.sh <開始ファイル> --porcelain` を叩く。`skipped` ならそのまま、`appended`（`later-work:`）なら後日分を蒸留する。
   - `multiple RETROs record a moved start date` で止まったとき（同 slug の RETRO が2本以上ずれている）は、`new-retro-file.sh <開始ファイル>` を叩く。統合（`merge:`）と同時に S のセッションの追記（`append:`）まで進む。このとき蒸留するのは、直前の `undistilled:` 行の日付のファイルだけで、記録済みの日付の分を二重に書かない。そのあと `fix-retro-start-date.sh <開始ファイル>` を叩き直し、`ok (matches)` を確かめる。
   - 保存に失敗したら、そのセッションを成功として報告しない。PdM 経由なら cleanup に進ませない（要約の状態を `failed` にする）。
   - 保存先は `<cwd>/.pistack/retrospecives/<最初のセッション開始日>-<slug>-RETRO.md`。より古い開始日のセッションを追記したときは、スクリプトがその日付の名前へ変え、`session_date` もその日付にする。stdout のパスを使う。セッションは `<...>/.pistack/sessions` の実ディレクトリに限る（symlink と外のパスは拒否）。ディレクトリはスクリプトが作る。`.pistack/.gitignore` は ichy-mode の起動時にだけ作る。ほかでは git add も .gitignore も書かない。
5. **反映する**
   - リポジトリルート（`scripts/verify.sh` があるディレクトリ）で次を実行する。
     ```bash
     bash scripts/commit-mode.sh
     ```
   - stdout が `none` または `resolved` のときは、原則のとおりコミットもプッシュもしない。
   - stdout が `pr` のときは、今回保存または `--force` で更新した RETRO だけをコミットし、プッシュし、既定ブランチ向けのプルリクエストを作る。main へ入れるにはプルリクエストが必要である。対象が 0 件、またはすべて skip で差分が無いときは作らない。ブランチ名と PR の作り方は、その実行環境が定めるものに従う。
   - 保存に失敗したセッションのファイルは含めない。保存できた分はプルリクエストに含めてよい。要約では失敗を成功にしない。
6. **報告する**（12行以内）
   - 各セッションの RETRO パスと状態（`created` / `appended` / `skipped` / `failed`）、決定数、未解決を返す。統合（`merge:`）があったときは、その件数も返す。
   - `pr` でプルリクエストを作ったときは、要約に `PR:` 行を1行足す。全体で12行以内。

## 判定

| セッションの状態 | 既定の対象 | 理由 |
| --- | --- | --- |
| `ichy-cleanup` が DELETE と判定する、または解決済みだが RETRO がまだ無いため KEEP になる | 対象 | 削除前に知識を残す。未保存の RETRO は削除だけを止める。low と info だけの open は解決済みで、RETRO の未解決に残す（low と info は旧レポートにだけ現れる） |
| 未解決の REVIEW が残る（書き終えていない REVIEW、must-fix の open、`question`、または `regression`） | 対象外 | 決定が変わりうるので、蒸留が古くなる。`regression` は fix 由来の回帰で、人が判断するまで止まっている |
| REVIEW が無く SPEC だけ | 対象外 | 仕様が未確定で、片付ける段階ではない |
| SPEC / REVIEW が無く、すべての ASK が `status: done` | 対象 | PdM がインラインで終えた小さな依頼も蒸留する。開始日は最古の ASK ファイル名日付 |
| SPEC / REVIEW が無く、`done` でない ASK が残る（`ready` を含む） | 対象外 | 未完了の対話を蒸留すると古くなる。`ready` の ASK はまだ実装していない |
| SPEC / REVIEW が解決済みで、最新の SPEC が `ready` か `implementing`（cleanup は `SPEC not implemented` で KEEP。ASK の `status` は問わない） | 対象外 | まだ実装が終わっていない。決定は実装で変わりうる |
| SPEC / REVIEW が解決済みで、最新の SPEC が `ready` でも `implementing` でもなく、`done` でない ASK が残る（cleanup は `ASK not done` で KEEP） | 対象 | 削除を止めるのは ASK だけで、蒸留は止めない。ASK は確度を書いて材料に含める |
| 解決済み REVIEW の後に未レビュー SPEC がある | 対象外 | 仕様がまだ動く |
| 同じタイトルの既存 RETRO がこのセッションを記録している（`sessions` / `session_id` が一致する、同じ開始日で記録済みの開始 SPEC / REVIEW が残っている、または旧 RETRO の `sources` が交差する） | スキップ（1セッションだけの RETRO は `--force` で作り直す。2セッション以上は `--force` でも作り直さない） | 過去の蒸留を黙って失わない |
| 同じタイトルの既存 RETRO があり、このセッションを記録していない | 追記 | 同じタイトルの決定と学びを1本に集める。前のセッションの分は消さない |
| 同じタイトルの RETRO が日付違いで2本以上ある | 最古の1本へ統合してから処理 | 旧版の分割を1本にする。統合後は他のファイルを残さない |
| 同じタイトルの RETRO が無い（`ichy-adr` が評価して消した後を含む） | 新規作成 | そのセッションの開始日で作る |
| ASK が `status: done` | 材料に含める | 決定の理由が ASK に残る |
| ASK が `status: abandoned` / `in-progress` / `ready` | 材料に含める（確度を書く） | 未確定の決定を確定として書かない |

- RETRO の名前と `session_date` は、その RETRO が記録したセッションのうち最古の開始日（現存する SPEC / REVIEW の最古の日付と、その日の SPEC / REVIEW のうち最小 `NNN`。ASK は材料であり、開始日・タイトル・NNN を決めない。SPEC / REVIEW が1件も無いセッションだけ、最古の ASK 日付とその日の最小 NNN の ASK で開始点を決める）と slug で決まる。`session_id` はその最古のセッションの値で、`sessions` は記録した全セッションの値である。同 slug でセッション開始日が違っても同じ RETRO に追記する。別の日付で始まった同 slug のセッションを上書きしない。RETRO の作成後に後日の SPEC / REVIEW が足されたときは、その分を後続セッションとして追記する（`later-work:`）。開始ファイルが残ったまま開始点が下がっても、同じ日付でより小さい NNN が後から足されたときだけ、記録済みの `session_id` を正として同じセッションとみなす（`session_date` も初回の値のまま）。開始ファイルを消した残りは別セッションであり、追記になる。ファイル一覧を残すと、cleanup で消えるファイルへの参照になる。
- 新しい RETRO に `sources` を書かない（ファイルパスとファイル名は原則のとおり書かない）。
- 既存 RETRO を上書きするのは `--force` を明示したときだけである。`--force` は、そのセッションだけを記録した RETRO の再蒸留にだけ効く。2セッション以上を記録した RETRO は `refusing to overwrite a merged RETRO` で拒否する。記録していないセッションには `--force` は効かず、追記になる。
- `session_id` の無い旧 RETRO の `sources` 交差は、「同一セッション」と「同名ファイルを作り直した別セッション」を区別できない（既知の限界）。迷ったら上書きせず skipped として報告する。`sessions` も `session_id` も無い旧 RETRO を統合・追記するときは、`<slug>/<その session_date>/0`（開始ファイル不明の印）として `sessions` に記録する。統合では、統合する旧 RETRO すべての `sources` の和集合を残す。`sources` が残っていれば、元のセッションはその後も `sources` の交差で記録済みと判定する（再実行で二重に追記しない）。新しい RETRO はこの交差を使わない。旧 RETRO の開始ファイルが消えている場合は、RETRO の frontmatter に `session_id` を手で足してから `--force` する。足す値は、残っている SPEC / REVIEW のうち最小 NNN の日付と NNN で作る `<slug>/<その日付>/<その NNN>`（スクリプトが今回作る値）で、`session_date` も同じ日付に揃える。記録済みの `session_date` の日付に SPEC / REVIEW が残っているなら、その日付とその日付の最小 NNN を使う。そのファイルは対象の日付に限らず、同じ slug の SPEC / REVIEW から探す。
- セッションのファイルは削除しない。ASK も SPEC / REVIEW も残す。RETRO は、分割された同タイトルの RETRO を統合したときの統合元だけが消える。
- 決定は、理由が書けるものだけを `D-###` にする。理由が書けないまま `D-###` を立てない。背景と影響が空の `D-###` は残してよい。

## やらないこと

- SPEC / REVIEW / ASK の削除（`ichy-cleanup` の責務）。統合元以外の RETRO の削除。
- セッションファイル（SPEC / REVIEW / ASK）のパスとファイル名を RETRO に書くこと。cleanup がそれらを消す。
- ADR ファイルの作成、エージェントが既存の `D-###` を振り直すこと（統合時にスクリプトが行う振り直しを除く）、セッション本文のコピー。
- レビュー・修正・実装（`ichy-review` / `ichy-fix` / `ichy-execute`）。
- 追記のときに、既存 RETRO の行を消すこと・書き換えること。
- 根拠の無い決定・理由・学びの補完。理由が書けない決定を `D-###` にすること。`none` と `resolved` のときの依頼なしのコミット・プッシュ。`pr` のときに、差分があるのにプルリクエストを作らないこと。

## 要約（12行以内）

```text
RETRO: status=<created|appended|skipped> TAB slug=<slug> TAB path=/abs/path/to/retrospecives/YYYY-MM-DD-<slug>-RETRO.md TAB next_decision=D-###
状態: created | appended | skipped | failed | 0 sessions
対象: <slug>（SPEC n / REVIEW n / ASK n）
決定: D-### n
学び: n / 再利用: n / 想定外: n / 申し送り: n
未解決: なし / <残したこと>
次: ichy-cleanup で SPEC / REVIEW / ASK を削除（RETRO の保存を確認してから）
fix: <cleanup の `fix:` 行（stderr）をそのまま。直したときだけ>
PR: <url>（`pr` で作ったときだけ）
```

- `RETRO:` 行の `RETRO: ` の後ろは、`new-retro-file.sh --porcelain` の stdout の1行をそのまま写す（タブも残す。書き換えない）。保存に失敗したセッションは `RETRO: status=failed` TAB `slug=<slug>` とする。
- 複数セッションを蒸留したときは、`RETRO:` 行をセッションごとに繰り返す（全体で12行以内）。同じタイトルのセッションは同じパスになる。
- RETRO 本文やセッション本文を貼らない。求められたときだけ該当節を出す。

## 引き継ぎ

- PdM 経由では、RETRO の保存を確認してから `ichy-cleanup --apply` に進む。retro が失敗したら cleanup に進まない。
- RETRO から ADR を作るのは別作業。決定は `D-###` 単位で切り出せる。
- ADR へ上げるのは `ichy-adr`。渡す単位は RETRO の `D-###` である。`ichy-adr` は `明確` な決定だけを ADR に書き、評価の終わった RETRO を消す。理由の書けない `D-###` は、ADR に載らないままこの工程で落ちる。
- セッションを残したまま RETRO だけ先に作りたいときは、引数でセッションを指定する。削除は別実行の `ichy-cleanup` に任せる。
