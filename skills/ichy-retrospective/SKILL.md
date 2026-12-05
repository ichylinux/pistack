---
name: ichy-retrospective
description: Distill a finished ichy session into a retrospective — decisions and reasons (ADR-ready), lessons, reusable patterns, surprises, and handoff notes — saved under .pistack/retrospecives/ before ichy-cleanup deletes the SPEC / REVIEW / ASK files. Use before cleaning up a session, or when asked for a retrospective (振り返り, レトロスペクティブ, 学びを残して, 決定を残して). It never deletes session files; ichy-cleanup does.
---

# ichy-retrospective

セッション（SPEC がある日付を開始日とし、その日付に SPEC が無いより後の REVIEW を続きとする）から、次の作業に効く知識だけを蒸留して **RETRO** に残す。決定は将来 ADR に切り出せる形（背景・決定・理由・影響）で書く。削除はしない。削除は `ichy-cleanup` の責務。

ホスト差分（呼び出し記法、子の起動方法、モデル解決、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

## 原則

- **蒸留に徹する。** セッション本文の要約を作らない。残すのは 決定と理由 / 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り の5分類だけ。
- **決定は ADR の材料にする。** 1決定1ブロックで「背景・決定・理由・影響」を埋める。ADR ファイル自体は作らない（範囲外）。
- **根拠の無いことを書かない。** SPEC / REVIEW / ASK に書かれていない理由・学びを推測で補わない。理由がセッションから書けない決定は `D-###` にしない。背景と影響が書けないときは空欄で残す。
- **消えるファイルを参照しない。** cleanup は蒸留のあと SPEC / REVIEW / ASK を消す。RETRO は残る。新しい RETRO にセッションのファイルパスもファイル名も書かない。本文は、それらのファイルが無くても読める文だけにする。採番（`NNN`）や「どのレポートの何番」で消えるファイルへ戻さない。
- **ASK を読む。** 同じ slug の `*-ASK.md` があれば `Q-###` の回答から決定と理由・学びを拾う。回答文を貼らない。パスは記録しない。
- **削除しない。** SPEC / REVIEW / ASK / RETRO のどれも消さない。削除は `ichy-cleanup` だけが行う。
- **1セッション1ファイル。** 既存 RETRO はスキップする。作り直すときだけ `--force` を使う。
- **子は非対話。** 判断があるときは question で止まらない。判断が無く、振る舞いが変わる不明点があるときだけ質問を1つ返す。
- コミットとプルリクエストは `scripts/commit-mode.sh` の結果に従う（条件は `HOSTS.md`）。`none` のときはコミットもプッシュもしない（依頼があったときだけ）。`pr` のときは、今回保存または更新した RETRO があるとき、依頼が無くてもコミットし、プッシュし、プルリクエストを作る。差分が無いときは作らない。既存の文体・命名・テスト流儀に合わせる。

## 入力

- 対象のセッション。単独起動で名指しが無ければ、`ichy-cleanup` が DELETE と判定するセッション、および解決済みだが RETRO がまだ無いため KEEP になるセッション。未保存の RETRO は削除を止めるだけで、蒸留は止めない。SPEC / REVIEW が1件も無い slug は、すべての ASK が `status: done` のときだけセッションとして対象になる。
- 作業ディレクトリ（既定はカレント）。
- `--force`（同じセッションの RETRO の作り直し。別セッションの RETRO には効かない）。
- 判断があるときの ASK。回答を要件・受け入れ基準に反映済みなら、その範囲で蒸留する。

## 手順

1. **対象を確定する**
   - 引数にセッションのファイル（`YYYY-MM-DD-<slug>-<NNN>-SPEC.md` または `-REVIEW.md`、SPEC / REVIEW が無いセッションでは `-ASK.md`）があれば、そのセッションだけを対象にする。
   - 名指しが無ければ次を実行し、`TARGET` 行のセッションを対象にする。各 TARGET の直後の ASK 行だけを読む。別セッションの ASK は読まない。同じ slug の `TARGET` が複数あるときは、開始日ごとに別の RETRO を作る。
     ```bash
     bash <skill-dir>/scripts/list-retro-targets.sh
     ```
   - 対象が0件なら RETRO を作らず、`0 sessions` と報告して終わる。
   - 引数のパスが読めないときは、対象を推測せず止まる。
2. **材料を読む**
   - 対象セッションの SPEC / REVIEW と、そのセッションの ASK 行を読む。SPEC / REVIEW が無いセッションは ASK だけを読む。REVIEW は指摘の `状態` と `## 対応ログ`（何を直したか、検証結果）を見る。ASK は `Q-###` の 回答 / 確度 / 反映先 を見る。その日付に SPEC が無い、より後の REVIEW は直前のセッションの続きであり、材料に含める。別の日付の SPEC は別セッションの開始であり、その材料も ASK も読まない。
   - 読んだパスとファイル名は RETRO に写さない。「対象セッション」に残すのは slug とセッション開始日だけである。
3. **蒸留する**
   - 5分類に分ける。決定は `D-###` を振り、「背景・決定・理由・影響」を埋める。影響は差分・テスト・運用・互換への波及を書く。
   - 学びは「次に同じ状況でどうするか」が分かる形にする。再利用パターンは手順か判断の型にする。想定外は、期待と実際と次回の備えを書く。申し送りは次に担当する人が最初に読むことにする。
   - 理由がセッションから書けない決定は `D-###` にしない。決定文だけを並べても ADR の材料にならない。そういう決定は学び・再利用パターン・申し送りのどれかに寄せる。
   - セッションに無い決定・理由を足さない。1行で書けるものは1行にする。ASK の未確定（確度 `暫定` / `未回答`）は確定として書かない。
   - 本文にセッションのファイルパスとファイル名を書かない。消えたファイルを開かないと意味が通らない文にしない。
4. **保存する**
   ```bash
   bash <skill-dir>/scripts/new-retro-file.sh "<セッションのファイル>" [--force]
   ```
   - stdout が RETRO の絶対パス。テンプレートを蒸留結果で埋める（雛形の見出しは残す）。
   - `skip (exists): <path>` が stderr に出たら、既存 RETRO を残してそのセッションを飛ばす。`--force` は依頼があったときだけ使う。
   - `skip (other session): <path>` は、同じ日・同じ slug の別セッションが既存 RETRO を使っている印。上書きせず（`--force` でも `refusing to overwrite another session` で失敗）、そのセッションを skipped として報告する。
   - 同一セッションかどうかは、既存 RETRO の `session_id`（`<slug>/<開始日>/<最小 NNN>`）が一致するか、同じ開始日でより小さい NNN の SPEC / REVIEW がまだ残っているかで決める（SPEC / REVIEW が無いセッションでは ASK）。`session_id` の無い旧 RETRO では `sources` が交差するかで決める。どちらも成り立たないときだけ別セッションとして扱う。新しい RETRO に `sources` は書かない。
   - セッション開始日は、そのセッションの SPEC がある日付（その日の SPEC / REVIEW の最小 NNN の日付）である。ASK は開始日を決めない。その日付に SPEC が無い、より後の REVIEW は直前のセッションの続きであり、RETRO は1本のまま開始日は SPEC の日付である。別の日付の SPEC は別セッションの開始であり、別ファイルになる。同 slug でもセッション開始日が違えば別ファイルになる。別の日付で始まった同 slug の別セッションを上書きしない。ファイルが同居していても先の RETRO は `--force` では書き換わらない。同じ日付でより小さい NNN が後から足されたときだけ、記録済みの開始ファイルが残っている限り同じ RETRO のままである。SPEC / REVIEW が1件も無いセッションだけは、最古の ASK の日付を開始日とし、その日の最小 NNN の ASK を開始ファイルにする。その ASK の `title` が RETRO のタイトルになる。
   - 保存に失敗したら、そのセッションを成功として報告しない。PdM 経由なら cleanup に進ませない（要約の状態を `failed` にする）。
   - 保存先は `<cwd>/.pistack/retrospecives/<session-date>-<slug>-RETRO.md`。セッションは `<...>/.pistack/sessions` の実ディレクトリに限る（symlink と外のパスは拒否）。ディレクトリはスクリプトが作る。スキルは git add も .gitignore も書かない。
5. **反映する**
   - リポジトリルート（`scripts/verify.sh` があるディレクトリ）で次を実行する。
     ```bash
     bash scripts/commit-mode.sh
     ```
   - stdout が `none` のときは、コミットもプッシュもしない。依頼があったときだけ行う。
   - stdout が `pr` のときは、今回保存または `--force` で更新した RETRO だけをコミットし、プッシュし、既定ブランチ向けのプルリクエストを作る。main へ入れるにはプルリクエストが必要である。対象が 0 件、またはすべて skip で差分が無いときは作らない。ブランチ名と PR の作り方は、その実行環境が定めるものに従う。
   - 保存に失敗したセッションのファイルは含めない。保存できた分はプルリクエストに含めてよい。要約では失敗を成功にしない。
6. **報告する**（12行以内）
   - 各セッションの RETRO パスと状態（`created` / `skipped` / `failed`）、決定数、未解決を返す。
   - `pr` でプルリクエストを作ったときは、要約に `PR:` 行を1行足す。全体で12行以内。

## 判定

| セッションの状態 | 既定の対象 | 理由 |
| --- | --- | --- |
| `ichy-cleanup` が DELETE と判定する、または解決済みだが RETRO がまだ無いため KEEP になる | 対象 | 削除前に知識を残す。未保存の RETRO は削除だけを止める。low と info だけの open は解決済みで、RETRO の未解決に残す |
| 未解決の REVIEW が残る（must-fix の open、または `question`） | 対象外 | 決定が変わりうるので、蒸留が古くなる |
| REVIEW が無く SPEC だけ | 対象外 | 仕様が未確定で、片付ける段階ではない |
| SPEC / REVIEW が無く、すべての ASK が `status: done` | 対象 | PdM がインラインで終えた小さな依頼も蒸留する。開始日は最古の ASK ファイル名日付 |
| SPEC / REVIEW が無く、`done` でない ASK が残る | 対象外 | 未完了の対話を蒸留すると古くなる |
| 解決済み REVIEW の後に未レビュー SPEC がある | 対象外 | 仕様がまだ動く |
| 既存 RETRO が同じセッションのもの（`session_id` が一致する、同じ開始日で記録済みの開始 SPEC / REVIEW が残っている、または旧 RETRO の `sources` が交差する） | スキップ（`--force` で作り直す） | 過去の蒸留を黙って失わない |
| 既存 RETRO が別セッションのもの（`session_id` が一致せず、開始ファイルも残っておらず、旧 RETRO の `sources` も交差しない） | スキップ（`--force` でも上書きしない） | 別セッションの蒸留を失わない |
| ASK が `status: done` | 材料に含める | 決定の理由が ASK に残る |
| ASK が `status: abandoned` / `in-progress` | 材料に含める（確度を書く） | 未確定の決定を確定として書かない |

- RETRO の名前と `session_id` は最初の実行時のセッション開始日（そのセッションの SPEC がある日付で、その日の SPEC / REVIEW のうち最小 `NNN` のファイルの日付。ASK は材料であり、開始日・タイトル・NNN を決めない。SPEC / REVIEW が1件も無いセッションだけ、最古の ASK 日付とその日の最小 NNN の ASK で開始点を決める）と slug で決まり、以後変わらない。同 slug でもセッション開始日が違えば別ファイルになる。別の日付で始まった同 slug の別セッションを上書きしない。その日付に SPEC が無い、より後の REVIEW は直前のセッションの続きであり、開始日を動かさない。別の日付の SPEC は別セッションの開始であり、別ファイルになる。開始ファイルが残ったまま開始点が下がっても、同じ日付でより小さい NNN が後から足されたときだけ、既存 RETRO の `session_id` を正として同じセッションとみなし、同じ RETRO を `--force` で上書きする（`session_date` も初回の値のまま）。開始ファイルを消した残りは別セッションである。ファイル一覧を残すと、cleanup で消えるファイルへの参照になる。
- 新しい RETRO にセッションのファイルパスもファイル名も書かない。`sources` も書かない。
- 既存 RETRO を上書きするのは `--force` を明示したときだけである。`--force` は同じセッションの再蒸留にだけ効き、`session_id` が一致せず、同じ開始日の開始ファイルも残っておらず、旧 RETRO の `sources` も交差しない RETRO は拒否する。
- `session_id` の無い旧 RETRO の `sources` 交差は、「同一セッション」と「同名ファイルを作り直した別セッション」を区別できない（既知の限界）。迷ったら上書きせず skipped として報告する。新しい RETRO はこの交差を使わない。旧 RETRO の開始ファイルが消えている場合は、RETRO の frontmatter に `session_id` を手で足してから `--force` する。足す値は、残っている SPEC / REVIEW のうち最小 NNN の日付と NNN で作る `<slug>/<その日付>/<その NNN>`（スクリプトが今回作る値）で、`session_date` も同じ日付に揃える。記録済みの `session_date` の日付に SPEC / REVIEW が残っているなら、その日付とその日付の最小 NNN を使う。そのファイルは対象の日付に限らず、同じ slug の SPEC / REVIEW から探す。
- 削除は行わない。ASK も SPEC / REVIEW も RETRO も残す。
- 決定は、理由が書けるものだけを `D-###` にする。理由が書けないまま `D-###` を立てない。背景と影響が空の `D-###` は残してよい。

## やらないこと

- SPEC / REVIEW / ASK / RETRO の削除（`ichy-cleanup` の責務）。
- セッションファイル（SPEC / REVIEW / ASK）のパスとファイル名を RETRO に書くこと。cleanup がそれらを消す。
- ADR ファイルの作成、RETRO の採番し直し、セッション本文のコピー。
- レビュー・修正・実装（`ichy-review` / `ichy-fix` / `ichy-execute`）。
- 根拠の無い決定・理由・学びの補完。理由が書けない決定を `D-###` にすること。`none` のときの依頼なしのコミット・プッシュ。`pr` のときに、差分があるのにプルリクエストを作らないこと。

## 要約（12行以内）

```text
RETRO: /abs/path/to/retrospecives/YYYY-MM-DD-<slug>-RETRO.md
状態: created | skipped | failed | 0 sessions
対象: <slug>（SPEC n / REVIEW n / ASK n）
決定: D-### n
学び: n / 再利用: n / 想定外: n / 申し送り: n
未解決: なし / <残したこと>
次: ichy-cleanup で SPEC / REVIEW / ASK を削除（RETRO の保存を確認してから）
PR: <url>（`pr` で作ったときだけ）
```

- 複数セッションを蒸留したときは、`RETRO:` 行をセッションごとに繰り返す（全体で12行以内）。
- RETRO 本文やセッション本文を貼らない。求められたときだけ該当節を出す。

## 引き継ぎ

- PdM 経由では、RETRO の保存を確認してから `ichy-cleanup --apply` に進む。retro が失敗したら cleanup に進まない。
- RETRO から ADR を作るのは別作業。決定は `D-###` 単位で切り出せる。
- 正典へ上げるのは `ichy-adr`。渡す単位は RETRO の `D-###` である。`ichy-adr` は `明確` な決定だけを正典に書き、評価の終わった RETRO を消す。理由の書けない `D-###` は、正典に載らないままこの工程で落ちる。
- セッションを残したまま RETRO だけ先に作りたいときは、引数でセッションを指定する。削除は別実行の `ichy-cleanup` に任せる。
