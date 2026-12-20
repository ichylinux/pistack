---
title: "RETRO の開始日と cleanup の照合"
slug: "retro-の開始日と-cleanup-の照合"
session_date: 2026-12-13
date: 2026-12-20
session_id: "retro-の開始日と-cleanup-の照合/2026-12-13/2"
sessions:
  - "retro-の開始日と-cleanup-の照合/2026-12-13/2"
status: draft
---

# RETRO: RETRO の開始日と cleanup の照合

## 対象セッション

- slug: retro-の開始日と-cleanup-の照合
- セッション開始日: 2026-12-13

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 セッション開始日は slug に現存する SPEC / REVIEW の最古日付とし、現存するファイルは1セッションとして扱う

- 背景: `new-retro-file.sh` は SPEC のある日付をすべて開始日の候補にし、渡されたレポートの日付以下で最も新しい候補を開始日にしていた。ichy-mode はループ出口の retro に最新 REVIEW を渡すので、SPEC を翌日に改訂した複数日セッションでは開始日が翌日になり、SPEC / REVIEW の最古日付と照合する cleanup が `no RETRO for this session` で KEEP し続けた。実例では PdM が RETRO のフロントマターと本文の開始日を手で直して回避した。
- 決定: `new-retro-file.sh` の開始日を cleanup の `session_start_date` と同じ規則にする。渡されたレポートは slug と sessions ディレクトリの特定にだけ使う。「別の日付の SPEC は別セッション」は廃止し、`list-retro-targets.sh` の TARGET も slug ごとに1行にする。ASK だけのセッションの規則（最古の ASK 日付と最小 NNN）は変えない。retrospective ADR-008 を supersede する。
- 理由: ASK の回答で「retro 側を直す」と「cleanup 側の検出」の併用に決まった。ichy-mode が最古の SPEC を渡す案は ichy-mode ADR-003 を覆し、単独起動や人の直接実行では直らない。cleanup の削除単位は slug 全体なので、開始日ごとに照合する案は削除単位と合わない。
- 影響: ichy-mode は変えない（最新 REVIEW を渡したままで正しい開始日になる）。開始日を揃える変更は TARGET 列挙・材料収集・テストと同じ変更単位で行った。

### D-002 RETRO 作成後に足された後日の SPEC / REVIEW は後続セッションとして追記する

- 背景: 現存するファイルを1セッションにすると、RETRO 作成後に後日の SPEC / REVIEW が足されても記録済みの開始日と一致して `skip (exists)` になり、cleanup は開始日の一致で slug 全体を消す。後日の仕事が蒸留されずに消える（レビューの high 指摘）。
- 決定: 記録済みと判定したとき、上限日 B（RETRO の `date` と記録済みの開始日の最大）より後の SPEC / REVIEW があれば、その最古の日付 L とその日の最小 NNN を後続セッションとして追記し、stderr に `later-work: <slug>: <n> file(s) dated after <B> ...` を出す。B と同じ日の続きは追記しない。`--force` のときは後日分の追記をしない。
- 理由: cleanup が RETRO の `date` を読んで KEEP する案は、開始日の一致で削除する契約（cleanup ADR-003）と既存テストのフィクスチャを広く変える。retro → cleanup の順と、cleanup の DELETE 行を TARGET にする列挙で、後日分は `new-retro-file.sh` に届く。
- 影響: 同じ日の続きは追記されない（cleanup ADR-005 の既知の限界と同じ）。B より後に ASK だけが足されたときも追記しない。`date` の無い手作りの RETRO では記録済みの分を後日分として追記しうる。

### D-003 cleanup は「RETRO はあるが開始日がずれている」を `no RETRO` と分けて KEEP し、直すコマンドを示すが RETRO は書き換えない

- 背景: 旧版の RETRO が残っていると cleanup は `no RETRO` と言うので、RETRO があるのに原因に気づけなかった。
- 決定: RETRO の記録日 d が S < d ≤ E（S は SPEC / REVIEW の最古日付、E は最大日付。ASK の日付は E に入れない）のときだけ `RETRO date mismatch (retro=<d> session=<S>); run fix-retro-start-date.sh` で KEEP し、要約の直前に slug ごとの `fix:` 行を出す（porcelain では stderr）。d < S と d > E は従来どおり `no RETRO`。既存の KEEP 理由の優先順位は変えない。この理由の slug は retro の TARGET にしない。全ファイルが `SKIP [busy]` の slug には `fix:` 行を出さない。cleanup ADR-003 の KEEP 理由の部分を supersede する。
- 理由: ASK の回答で、cleanup は他スキルの成果物を書き換えず、不可逆な削除の前に人へ返すと決まった。照合を緩めると未蒸留の後続セッションを消しうる。d < S は前のセッションだけの記録で必要なのは追記、d > E はこのセッションの記録ではないので、S < d ≤ E だけを「開始日を後ろにずらした記録」とした。
- 影響: 旧版では `no RETRO` として retro の対象だった「ずれた RETRO を持つセッション」は対象から外れ、修正手順で扱う（retro の再実行による蒸留の重複を避けるため）。retrospective ADR-004 / ADR-014 の影響への追記は `ichy-adr` の判断。

### D-004 既存 RETRO の開始日の遡及修正は、未蒸留の範囲を蒸留して `--distilled` を申告してからだけ書き換える

- 背景: ASK で、ずれた既存 RETRO は遡って直すと決まった。ただし旧版は開始日 d 以上のファイルしか蒸留していないので、日付だけを S に書き換えると、cleanup が S 以上 d 未満のファイル（ASK の回答を含む）を未蒸留のまま消す（レビューの high 指摘）。
- 決定: `skills/ichy-retrospective/scripts/fix-retro-start-date.sh [--distilled] <session file>` を足す。`--distilled` が無ければ RETRO を変えず、旧版の規則で未蒸留のファイルの件数と日付を `undistilled:` 行で出し、`next-decision:` を添えて exit 3。蒸留を足した後に `--distilled` で叩くと `session_date` / `session_id` / `sessions` / ファイル名 / 本文の開始日を S に直す。cleanup の `fix:` 行は `--distilled` を含めない。ずれた RETRO が1本だけならそれだけを直し、2本以上なら `multiple RETROs record a moved start date` で exit 1 とし、`new-retro-file.sh` を案内しない。`date` の無い RETRO は拒否する。
- 理由: 日付だけを書き換えて未蒸留の範囲を stderr で知らせるだけでは、知らせを読まずに cleanup へ進むと消える。書き換えを `--distilled` まで遅らせれば、既存の mismatch の KEEP がそのまま守りになり、「蒸留待ち」の新しいフロントマター項目も要らない。`new-retro-file.sh --force` は雛形で作り直して蒸留を失い、retro の再実行は記録済みの分を二重にする。統合は `new-retro-file.sh` に既にあり、2か所に持たない。2本以上で `new-retro-file.sh` を案内すると、統合と同時に追記まで進み、同じセッションを二重に蒸留させる。
- 影響: `--distilled` は申告であり、スクリプトは蒸留の中身を確かめない。ichy-retrospective / ichy-cleanup の SKILL.md に修正の4段の手順と、2本以上のときの手順を書いた。

### D-005 遡及修正の書き換えは行単位の置換にし、ほかの行・行の位置・行末の CR を保つ

- 背景: `rewrite_frontmatter` は対象キーを `title:` の直後へ並べ替え、行末の CR を落とすので、「3項目以外の行は1バイトも変えない」要件と両立しなかった（レビューの medium 指摘）。
- 決定: `fix-retro-start-date.sh` は awk で1行ずつ写しながら対象の行だけを置き換える・取り除く・入れる。`rewrite_frontmatter` は流用しない。置き換えで同じ節の中で開始日が同じになった行は、種類（「セッション開始日」と「追記したセッションの開始日」）を問わず最初の1行だけ残す。
- 理由: 値だけを替えて行の位置・キーの並び・改行コードを保たないと、要件と設計が食い違い、実装レビューで正がどちらか割れる。重複除去を種類別にすると、`sessions` が1件になっても本文に2行残り、別セッションを追記したと読める。
- 影響: 共通化のライブラリは切り出さず、`new-retro-file.sh` との重複を許した。CRLF と `sessions` / `session_id` の無い旧 RETRO をテストで固定した。

## 学び・教訓

- 開始日やセッションの区切りを変えるときは、「旧版で材料外だった範囲」と「新しい規則で skip になる範囲」が cleanup に未蒸留のまま消されないかを、ファイルの日付の並びを書き出して確かめる。high 2件はどちらもこの経路だった。
- 不可逆な削除の手前で書き換えを伴う修正は、申告フラグが無い既定の実行を「報告だけで変えない（exit 3）」にする。示すコマンドをそのまま叩いても削除が進まない形にする。
- 拒否メッセージで別のコマンドを案内するときは、そのコマンドが続けて何をするか（統合のあと追記まで進む等）を辿ってから書く。
- 「ほかの行を変えない」を要件にするなら、既存のヘルパーが並べ替えや CR の除去をしないかを設計時に確かめ、diff と CRLF のフィクスチャで受け入れ基準を固定する。
- ASK だけのセッションのように、ゲートを claim 判定より前に slug 単位で呼ぶ経路では、副作用（`fix:` 行の登録）が busy の除外をすり抜ける。副作用は「行を実際に出した」ときに限る。
- 子エージェント内では `scripts/verify.sh` が `refusing nested dispatch` で exit 4 になる。`ICHY_MODE_*` を外して実行する。

## 再利用できるパターン

- 境界の判定はレンジで書き、外側をテストで固定する: S < d ≤ E のとき、d < S、d = S、S < d < E、d = E、d > E、混在の `sessions` を両側（修正スクリプトと cleanup）で確かめる。
- 「スクリプトが記録し、エージェントが蒸留を足す」分担: スクリプトは範囲（日付・件数）と `next-decision:` を出し、蒸留の中身は判定しない。書き換えはエージェントの申告（`--distilled`）の後に行う。
- 新しい KEEP 理由は既存ゲートの位置で分けるだけにし、既存の理由（未解決 REVIEW / done でない ASK / 未レビューの新しい SPEC / `--keep-latest` / `--keep-superseded`）が優先されることを1つずつテストする。

## 想定外だったこと

- 期待: 遡及修正は日付の書き換えだけで済む。実際: 旧版は開始日より前の日付を材料から外していたので、書き換えると未蒸留の範囲が消える。次回: 規則の変更前後で「どのファイルがどの RETRO に蒸留済みか」を表にして比べる。
- 期待: 1セッションにまとめれば単純になる。実際: RETRO 作成後に足した後日分が skip されて消える経路が生まれた。次回: 「まとめる」変更では、記録の後に足されるファイルの行き先を必ず決める。
- 期待: busy の除外は claim 判定で効く。実際: ASK だけの slug では retro ゲートが先に走り、全件 `SKIP [busy]` でも `fix:` 行が出た。

## 次回への申し送り

- AC-016（`scripts/verify.sh` 全体と `scripts/verify-bash32.sh`）は未確認。`ICHY_MODE_*` を外した verify は exit 0 だが、`verify-bash32.sh`（docker）は未実行。
- `docs/adr` の更新は未実施。supersede 対象は retrospective ADR-008 と cleanup ADR-003 の KEEP 理由の部分。遡及修正の `--distilled` は新しい決定。retrospective ADR-004 / ADR-014 の影響に TARGET から外れる理由を書き足すかは `ichy-adr` が判断する。
- 残るリスク: `--distilled` を蒸留せずに叩くと未蒸留の範囲が消える。ずれた RETRO に `new-retro-file.sh` を直接叩くと、セッション全体を蒸留し直して二重になりうる。新しい版で作った RETRO がずれる珍しい形では未蒸留の範囲を過大に報告しうる（二重になるが消えない）。
