---
genre: "セッション削除"
slug: "cleanup"
---

# セッション削除

## ADR-001 セッションファイルの削除は cleanup だけが行う。ASK も SPEC / REVIEW と一緒に削除する

- id: ADR-001
- status: accepted
- source: ichy-retrospective D-006 adr後にretroを消す D-001
- 背景: 削除の責務が2スキルに割れると、どちらが消したか追えなくなる。ASK は従来 cleanup の対象外で、セッション削除後に孤児として残っていた。
- 決定: retro は保存だけ行い、何も消さない。同じセッションの ASK は cleanup が SPEC / REVIEW と一緒に削除する。未解決セッションの ASK は `KEEP ... <- session unresolved` で残し、明示パスは従来どおり `not a report name` で拒否する。`--keep-latest` / `--keep-superseded` でも解決済みセッションの ASK は残さない。
- 理由: 削除の入口を1つに保てる。ASK の内容は RETRO に移っている前提を置けるので孤児を残さない。
- 影響: cleanup の ASK は残す仕様を反転させる。ASK の材料化は retrospective ジャンルの ADR に従う。RETRO の削除は cleanup ではなく ichy-adr が行う（ADR の運用 ADR-011）。

## ADR-002 3依頼の cleanup はそのセッションの SPEC か REVIEW の絶対パスを対象にする

- id: ADR-002
- status: accepted
- source: retro後のcleanup D-002
- 背景: cleanup へ渡す対象がセッションファイルに固定されておらず、引数なしの `cleanup-reviews.sh --apply` は `.pistack/sessions` 全体の解決済みセッションを消しうる。ループを空で抜けたあとの REVIEW は `review-open` に残らないので、対象はコード差分になりうる。
- 決定: 実装して・レビューして直して・セッション完了の cleanup --apply では、対象にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書く。入力レポートは n/a のまま。サブエージェントはそのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない。`--force` は書かない。テンプレートの対象にも同じパスを書く。cleanup のスクリプトは変えない。
- 理由: 前提は他タイトルを消さないこと。`cleanup-reviews.sh` は引数が空なら `$PWD/.pistack/sessions` を対象にし、ディレクトリモードでは slug で絞らない。明示の SPEC か REVIEW だけが同じ slug のセッション全体になる。
- 影響: `skills/ichy-mode/SKILL.md` の手順・タスク文・テンプレートの対象。`test-session-cleanup.sh` が絶対パス、引数なしでは実行しない、を固定する。

## ADR-003 振り返り済みは RETRO の slug と session_date または sessions の開始日の一致で判定し、RETRO の無いセッションは消さない

- id: ADR-003
- status: accepted
- source: cleanup-は-retro-の無いセッションを消さない D-001 同タイトルのretro統合 D-006
- 背景: cleanup は REVIEW の `status` と指摘の `状態` だけで削除を決め、RETRO を見ていなかった。RETRO を判定に使うキーが要る。同じタイトルの RETRO を1本にまとめると、前のセッションを cleanup した後に後続セッションを追記した RETRO では、`session_date` が古い日付のままなので後続セッションがいつまでも削除されない。
- 決定: `.pistack/retrospecives/` を非再帰で見て、frontmatter の `slug` が一致し、`session_date` または `sessions` の各値の日付部分が、その slug の最古日付と一致する `*-RETRO.md` が1つ以上あれば振り返り済みとする。ファイル名の日付や slug だけでは一致しない。振り返り済みでないセッションは `no RETRO for this session; run ichy-retrospective first` で KEEP する。
- 理由: `session_id` は開始ファイル（最小 NNN）が消えると値が動くので、そのまま一致キーにしない。`sessions` の日付を足すだけなら、変更前に日付ごとの RETRO が持っていた `session_date` と同じ集合になり、削除範囲は広がらない。代替案の「`session_date` 以前の RETRO があれば削除」は、後続セッションを蒸留前に消すので却下した。
- 影響: `session_id` を持たない旧 RETRO も2項目が一致すれば振り返り済みになる。cleanup の削除単位（slug 全体）は変えていない。 開始日がずれた RETRO があるときの KEEP 理由は、`no RETRO` と分けた（後の ADR を参照）。

## ADR-004 RETRO の無いセッションを消す逃げ道フラグは作らない

- id: ADR-004
- status: accepted
- source: cleanup-は-retro-の無いセッションを消さない D-002
- 背景: RETRO を作れなかった古いセッションが永久に残る懸念があった。
- 決定: `--allow-no-retro` のようなフラグも `--force` の流用もしない。RETRO が無い限り常に KEEP とし、消すときは手で消す。
- 理由: 安全側の既定を1つに固定する。
- 影響: 誤ると「永久 KEEP」に落ちる方向の失敗しかない。KEEP 理由文は監査できる英語1文にし、テストで固定する。デッドロックを避けるため、KEEP を入力にする蒸留対象の列挙も同時に直す（RETRO の保存と同一性 ADR-004）。

## ADR-005 RETRO の新しさは見ない

- id: ADR-005
- status: accepted
- source: cleanup-は-retro-の無いセッションを消さない D-003
- 背景: 存在だけを見ると、振り返り後に続きをやったセッションも消せる。厳しくすると同日の続きも消せなくなる。
- 決定: RETRO の `date`、mtime、本文の新しさは判定に使わない。
- 理由: 厳密な新しさ比較は同日の続きを消せなくし、得るものが小さい。
- 影響: 既知の限界として受け入れる。同 slug に開始日が複数あるときは、最古日の RETRO 1本で slug 全体を削除する（開始日ごとではない）。この差は cleanup の SKILL に明記する。

## ADR-006 session_date は SPEC / REVIEW の最古日付。ASK だけのセッションは最古の ASK 日付

- id: ADR-006
- status: accepted
- source: cleanup-は-retro-の無いセッションを消さない D-004
- 背景: `session_date` をその回の削除候補だけから求めると、`--keep-latest` が残したファイルの日付とずれる。SPEC / REVIEW が1件も無い ASK だけのセッションは、この規則だけでは `session_date` を決められず削除できなかった。
- 決定: その slug に現存する SPEC / REVIEW のファイル名日付のうち最も古い日付1つを使う。SPEC / REVIEW が1件も無い ASK だけのセッションでは、現存する ASK のファイル名日付のうち最も古い日付を使う。SPEC / REVIEW があるセッションでは、ASK のファイル名日付を使わない。最古以外の日付だけが一致する RETRO では slug 全体を残す。
- 理由: 候補だけから求めると、既に一致している RETRO とずれて、消せるファイルまで残る。ASK だけのセッションに限って ASK の日付を使えば、そのセッションも同じ RETRO ゲートで削除できる。
- 影響: `--keep-latest` で最古のファイルを消すと `session_date` が動き、既存 RETRO と一致しなくなる。残りは `no RETRO` として残り、新しい開始日の RETRO を作ると削除できる。ASK だけのセッションは、すべての ASK が `done` のときだけ対象になり、`done` でない ASK が残る間は `ASK not done (status=...)` で残る。この旨を cleanup と ichy-retrospective の SKILL に書く。

## ADR-007 RETRO ゲートは削除理由が決まる最後の分岐に置き、既存の KEEP 理由を優先する

- id: ADR-007
- status: accepted
- source: cleanup-は-retro-の無いセッションを消さない D-006
- 背景: 未解決、spec only、newer SPEC pending review、`--keep-latest`、`--keep-superseded` などの既存 KEEP 理由がある。
- 決定: 新しいゲートは `reason` を決める最後の `elif` に足す。既存理由が付いたファイルには掛けない。
- 理由: 既存の優先順位を1つも変えずに済み、既存テストを書き換えずに緑を保てる。
- 影響: `--keep-latest` / `--keep-superseded` で残る ASK にも同じゲートが掛かる。RETRO を消さない・作らないは維持する。

## ADR-009 削除判定に git 追跡を使わない

- id: ADR-009
- status: superseded
- superseded-by: ADR-021
- source: cleanupはgit管理下を気にしない D-001
- 背景: 自宅とオフィスの移動で WIP をコミットすることがあり、コミット済みの解決済みセッションが `tracked by git` で残っていた。
- 決定: git 管理下の SPEC / REVIEW / ASK も、他の削除条件を満たせばフラグなしの `--apply` で削除する。追跡の有無を理由に KEEP しない。削除は `rm` のみ。判定に git を呼ばない。
- 理由: 追跡の有無が削除を止めると、依頼どおり掃除できない。未解決、spec only、未レビューの新しい SPEC、一致する RETRO が無い、`--keep-latest`、`--keep-superseded`、閉じていないフェンスは今までどおり残す。
- 影響: `cleanup-reviews.sh` から `is_tracked` を除く。追跡 REVIEW / SPEC / ASK の削除を契約テストで固定する。削除後のコミットはセッション削除 ADR-011 に従う。

## ADR-010 --allow-tracked はオプションごと削除し、6 SKILL の保存先の一文を揃える

- id: ADR-010
- status: accepted
- source: cleanupはgit管理下を気にしない D-002 cleanupはgit管理下を気にしない D-006
- 背景: 判定を外すだけならフラグを残して無視する選択もあった。各技能文書の保存先の説明が追跡条件や `--allow-tracked` を含んでいた。
- 決定: `--allow-tracked` は受け付けない。渡すと未知オプションと同じく stderr に `unknown option: --allow-tracked` を出し exit 1 とし、ファイルは消さない。`--help` にも載せない。ichy-cleanup / ichy-review / ichy-execute / ichy-ask / ichy-fix / ichy-mode の6つが同じ一文で、git 管理下かどうかを削除条件にしない、と書く。
- 理由: 残して無視すると誤用に気づきにくい。挙動を一箇所の契約で揃え、再劣化を `test-docs-pistack.sh` で検出する。
- 影響: 6つの技能文書と手順から `--allow-tracked` を除く。`test-session-cleanup.sh` と doc テストで固定する。

## ADR-011 cleanup は --apply で消した追跡ファイルの削除だけを自分で1コミットにする

- id: ADR-011
- status: accepted
- source: cleanupはgit管理下を気にしない D-005 cleanupの削除をgitにコミット D-001
- 背景: `ichy-cleanup` が git 追跡下のセッションファイルを `rm` すると、未コミットの ` D` が残り、利用者が後始末のコミットをしていた。先端が HEAD の祖先でないとき、次の起動が `uncommitted changes` で止まる。
- 決定: 削除条件は変えない。`--apply` で `rm` に成功した追跡ファイルだけを、削除後に1コミットへまとめる。メッセージは1行の `chore(cleanup): 完了した ichy セッションを削除`。0件ならコミットしない。ドライランでは git を呼ばない。`git rev-parse --show-toplevel` が失敗する場所ではコミットせず、エラーにもしない。新しいフラグは足さない。
- 理由: 削除の後始末を利用者に残さない。一方で、git 管理下かどうかを削除条件にしない既存の決定は保つ。
- 影響: `cleanup-reviews.sh` の出力に、成功時だけ `committed N deletion(s) in <toplevel>` の1行が増える。他の出力文言は変わらない。ichy-cleanup の SKILL.md から「` D` をユーザが後始末する」説明が消えた。

### 経緯

先の決定は、追跡ファイルの削除を未コミットの ` D` として残し、後始末のコミットはユーザ（または依頼があったとき）が行うと技能文書に書いていた。後の依頼で、cleanup 自身が削除した追跡ファイルだけを1コミットにする形に改めた。

## ADR-012 削除コミットは pathspec 限定の git commit -- <path> で行い、add -A / commit -a / git rm を使わない

- id: ADR-012
- status: accepted
- source: cleanupの削除をgitにコミット D-002
- 背景: 利用者の作業ツリーには、無関係なステージ済み・未ステージ・未追跡の変更がありうる。
- 決定: 削除に成功した追跡ファイルの toplevel 相対パスだけを `git --literal-pathspecs -C <toplevel> commit -m <msg> -- <paths>` に渡す。削除自体は `rm` のまま。
- 理由: `add -A` + `commit` は無関係な変更を巻き込む。`git rm` は「削除は `rm` のまま」に反する。`--literal-pathspecs` は、slug に残りうる `[` `]` がグロブとして解釈されるのを防ぐ。
- 影響: ステージ済みの無関係な変更はステージされたまま残る（テストで担保）。

## ADR-013 コミット対象の追跡判定は index ではなく HEAD 基準にする

- id: ADR-013
- status: accepted
- source: cleanupの削除をgitにコミット D-003
- 背景: 初版は `git ls-files --error-unmatch`（index 基準）で判定し、`git add` しただけの未コミットファイルを消すと `git commit -- <path>` が `nothing to commit` で exit 1 になり、成功した削除を失敗として報告していた。
- 決定: `git cat-file -e HEAD:<rel>` で HEAD にあるファイルだけを追跡済みとみなす。HEAD が無いリポジトリ（初回コミット前）は追跡なし扱い。
- 理由: コミットに差分が生まれるのは HEAD にあったファイルだけである。
- 影響: index にだけあるファイルは消えるがコミットされない（exit 0、`committed` 無し、HEAD 不変）。HEAD 側と index 側が混ざるときは HEAD 側だけがコミットに入る。

## ADR-014 コミット失敗時は削除を戻さず、stderr 1行と exit 1 で知らせる。フックと署名は上書きしない

- id: ADR-014
- status: accepted
- source: cleanupの削除をgitにコミット D-004
- 背景: pre-commit フックや署名設定でコミットが失敗しうる。
- 決定: 失敗しても削除は戻さない。stdout に従来の `deleted ...` 行を出し、`committed` 行は出さない。stderr に `cleanup-reviews: commit failed: <git の文言を1行にしたもの>` を出して exit 1。`--no-verify` も `commit.gpgsign` / `user.*` の上書きもしない。
- 理由: 利用者のフック・署名の方針を cleanup が迂回しない。
- 影響: ichy-mode 経由では cleanup のサブエージェントの失敗として表に出る。

## ADR-015 SPEC / REVIEW があるセッションでも、同じ slug の ASK が1件でも `done` でなければ cleanup はセッション全体を残す

- id: ADR-015
- status: accepted
- source: 振り返りの自動クリーンアップ D-003
- 背景: cleanup は SPEC / REVIEW のあるセッションでは ASK の status を見ず、対話が未完了のセッションも消せた。ASK だけの slug は既に `done` でなければ残していた。
- 決定: その slug の SPEC / REVIEW / ASK / ARENA をすべて KEEP にし、理由は ASK だけのセッションと同じ `ASK not done (status=<最初に見つかった done でない status。空なら unknown>)` にする。理由の優先順位は、閉じていないフェンス・未解決の REVIEW・`spec only`・`newer SPEC pending review` より後、`--keep-superseded`・`--keep-latest`・`no RETRO` より前。ARENA は done 判定に使わない。
- 理由: ユーザ判断（ASK が1件でも done でないセッションは、SPEC / REVIEW があっても消さない）。文言は既存の ASK だけのセッションの理由を再利用して揃えた。`--keep-*` より前に置くのは、どのオプションでも1件も消さないため。
- 影響: セッション単位の理由（`SESSION_ASK_NOT_DONE`）を SPEC / REVIEW 行と ASK / ARENA 行で同じ順に見るので、理由がファイルごとにずれない。理由の文字列が変わるので、cleanup の出力を読む側（振り返り対象の判定）に波及した（D-005）。

## ADR-016 cleanup に、ディレクトリ実行の対象を slug で絞る `--slug <slug>`（繰り返し可）を足す

- id: ADR-016
- status: accepted
- source: 振り返りの自動クリーンアップ D-004
- 背景: D-002 の削除範囲を cleanup に渡す手段が無かった。明示パスは SPEC / REVIEW しか受け付けない。
- 決定: `--slug` で SPEC / REVIEW / ASK / ARENA と ASK だけのセッションを絞り、指定外の slug は DELETE / KEEP / SKIP（`SKIP [busy]` を含む）のどの行にも出さない。明示パスとの併用、値なし、空値、`-` で始まる値は exit 1。1件も一致しないときは `no session for --slug <slug,...> in <dir>` を出して exit 0。
- 理由: 明示パスで ASK を受け付けるのは「ASK からセッションを特定させない」既存の規則に反するため。`-` 始まりの拒否と一致なしの文言は、`--slug --apply` が apply せず成功に見え、一致なしが「SPEC / REVIEW が無い」と同じ見た目になると、非対話の cleanup のサブエージェントでは slug の取り違えが成功と区別できないため。slug は作成時に先頭の `-` が除かれるので、正当な slug を拒否しない。
- 影響: CLI にオプションが1つ増えた。既存の引数の意味は変えていない。

## ADR-017 `abandoned` の ASK を持つセッションも消さず、解除手段を cleanup の SKILL.md に書く

- id: ADR-017
- status: superseded
- superseded-by: ADR-020
- source: 振り返りの自動クリーンアップ D-006
- 背景: セッショントークを打ち切ると ASK は `abandoned` になり、同じタイトルで依頼し直すと新しい ASK でそのまま SPEC / REVIEW まで進む。そのセッションは D-003 でどの cleanup でも消えず、タスクメモにも未完了セッションにも出なかった。`finalize-ask.sh --status done` は未回答があると拒否する。
- 決定: 削除しない振る舞いは変えない。`abandoned` / `in-progress` / status なしはどれも done ではないこと、解除は `finalize-ask.sh <ask> --status in-progress` で開き直して回答を終えるか、人が ASK を整理することを書く。
- 理由: ユーザ判断（done でない ASK のセッションは消さない）を保ったまま、どの一覧にも出ず永久に残る状態に出口を示すため。
- 影響: 文書と、abandoned のケースの振る舞いテスト・文書契約が増えた。
## ADR-018 引用として読むのはラベルつき項目の「変更ファイル」「触ったファイル」とラベルの無い行に限り、ラベルは空白と注記を許す

- id: ADR-018
- status: accepted
- source: セッション完了時のコミット D-004
- 背景: `in` は SPEC / REVIEW の `- 場所:` 行と実装メモのトークンだけから決まり、トークンは空白と半角カンマでしか区切らなかった。ichy-execute の SPEC 雛形は実装メモの `- 変更ファイル:` にバッククォートと読点で列挙し、ichy-fix が触ったファイルは REVIEW の `## 対応ログ` にしか書かないので、実装ファイルが1件も `in` に入らなかった。
- 決定: `session-scope-lib.sh` は、バッククォートを外し、読点・句点・全角コンマ・括弧・鉤括弧・コロン（URL 以外）でも区切る。ラベルは `- ` の後ろから最初の `:` / `：` までで、空白や注記を含んでよく、バッククォートと `/` と `.` を含まない。実装メモではラベルが `変更ファイル` / `触ったファイル` で始まる項目とラベルの無い行を読み、ほかのラベルの項目は続きの行ごと読まない。対応ログではラベルが `触ったファイル` で始まる項目だけを読み、説明文中の語では読まない。項目は、空でなく字下げが項目の行以下の行で終わり、空行では終わらない。
- 理由: 書き手の書式を読めないと、完了コミットに実装が1件も入らない（初回レビューで実測）。一方、読む範囲を語の位置や全行に広げた修正は、説明文の `.pistack/` や検証コマンド・残課題のパスまで `in` にし、別セッションのファイルや `.pistack/tmp/` がコミットに入る回帰を起こした（再レビューで実測）。過去の SPEC には注記つきのラベルや空行を挟んだ箇条書きが実際にあり、空白を許さないラベルでは検証コマンドのパスが残った（git の履歴で確認）。
- 影響: 共有ライブラリなので `pick-resume-session.sh` の dirty 判定も同じ規則で変わる（意図した変更）。ラベルの無い自由書式の実装メモは従来どおり読む。SPEC 雛形と対応ログの書式を変えるときは、解析の規則とテストの固定値を合わせて直す。全角コロンは多バイトなのでブラケット式に入れず、文字列の切り出しで判定する。

## ADR-019 RETRO の開始日がずれているときは `no RETRO` と分けて残し、cleanup は RETRO を書き換えない

- id: ADR-019
- status: accepted
- source: retro-の開始日と-cleanup-の照合 D-003
- 背景: 旧版が作った、開始日のずれた RETRO が残っていると、cleanup は `no RETRO` と言うので、RETRO があるのに原因に気づけなかった。
- 決定: RETRO の記録日 d が S < d ≤ E（S は SPEC / REVIEW の最古の日付、E は最大の日付）のときだけ、`RETRO date mismatch` で残し、直すコマンドを `fix:` の行で示す。d < S と d > E は `no RETRO` のままにする。この理由の slug は振り返りの対象にしない。
- 理由: cleanup は他のスキルの成果物を書き換えず、不可逆な削除の前に人へ返すとユーザが決めた。照合を緩めると、未蒸留の後続セッションを消しうる。
- 影響: ADR-003 の KEEP 理由のうち、この範囲だけが変わる。既存の KEEP 理由の優先順位は変わらない。ずれた RETRO は、振り返りのやり直しではなく修正の手順で扱う。

## ADR-020 `done` でない ASK を持つ slug は残し、SPEC も REVIEW も無い取りやめた ASK だけは RETRO なしで消す

- id: ADR-020
- status: accepted
- source: 取りやめた-ask-を掃除の対象にする D-001
- 背景: `abandoned` の ASK は cleanup のどの実行でも消えず、タスクメモにも出なかった。別の作業と一緒に直したために取りやめた ASK が残り、ユーザが状況を確認して手で消すことになった。
- 決定: SPEC も REVIEW も無く、ASK がすべて `done` か `abandoned` で、`abandoned` が1件以上ある slug は、RETRO なしで削除する。行うのは `--slug` も明示パスも無いディレクトリ実行だけである。SPEC か REVIEW がある slug、フェーズの ASK がある slug、`in-progress` か `ready` が混ざる slug はこれまでどおり残し、KEEP の行に理由を出す。他の実行が claim を保持する slug は SKIP する。
- 理由: 気づかれないまま残り続けるファイルを、人が見つけて確認する手間を無くすため（ユーザの要望と承認）。
- 影響: 自動の cleanup（明示パスまたは `--slug`）は取りやめた ASK を消さない。RETRO の無いセッションを消さない規範（ADR-003）と、ASK が `done` でなければ残す規範（ADR-015）は、この種類の slug 以外では変わらない。`--porcelain` の列と、`DELETE` の理由が空である契約は変わらない。

## ADR-021 削除判定に git 追跡を使わない。ただし取りやめた ASK は HEAD と一致するときだけ消す

- id: ADR-021
- status: accepted
- source: 取りやめた-ask-を掃除の対象にする D-002
- 背景: 取りやめた ASK は RETRO を作らずに消すので、内容が RETRO に残らない。ほかのセッションでは、追跡の有無が削除を止めると依頼どおり掃除できないので、判定に git を使っていなかった。
- 決定: 取りやめた ASK だけの slug は、HEAD に無い、または未コミットの変更がある ASK が1件でもあれば、理由を出して残す。リポジトリ外と無視ファイルも同じ。判定は `git status` に加えて HEAD の blob との比較でも行い、`rm` の直前に slug 単位で見直す。ほかの種類のセッションは、これまでどおり追跡の有無を理由に残さず、判定に git を使わない。
- 理由: コミットされていない内容は、消すと git から戻せない。`git status` だけでは、assume-unchanged で隠れた変更を見落とす。
- 影響: コミットされていない取りやめた ASK は残り続け、依頼なしの一覧には出ない。見直しから `rm` までのごく短い間の書き換えは防げない。`--apply` では、先に出た `DELETE` の行の後に、同じ slug の `KEEP` / `SKIP` の行が出ることがある。

## ADR-022 依頼なしの一覧の `解決済みを掃除して` は、cleanup のドライランの出力で出すかどうかを決める

- id: ADR-022
- status: accepted
- source: 取りやめた-ask-を掃除の対象にする D-004
- 背景: 消せる取りやめた ASK があることを、ユーザが一覧から知る手段が無かった。
- 決定: `request-menu.sh` は cleanup のドライランを読み、取りやめた ASK の `DELETE` の行があるときだけ、一覧の最後に1行足す。`resolve` は `kind=cleanup` を返す。専用のフラグや一覧スクリプトは足さない。
- 理由: 既存の出力で足り、削除の条件を二重に持たずに済む。
- 影響: ドライランの行の書式（`DELETE [ASK][abandoned ]`）を変えるときは、`request-menu.sh` も合わせて直す。

## ADR-023 最新の SPEC が `ready` のセッションは、cleanup が丸ごと残す

- id: ADR-023
- status: superseded
- superseded-by: ADR-024
- source: 未実装の-ready-の-spec-が振り返りと-cleanup-で消えないよう D-001 未実装の-ready-の-spec-が振り返りと-cleanup-で消えないよう D-002
- 背景: `仕様だけ先に` で止まり、仕様のレビューが解決したセッションは、実装前でも振り返りの対象になり、RETRO ができると cleanup で消えた。保護する規則は、フェーズの ASK を持つセッションにしか無かった。
- 決定: REVIEW がすべて解決済みで、`superseded` でない最新の SPEC が `ready` なら、SPEC / REVIEW / ASK / ARENA をすべて `SPEC not implemented` の理由で残す。RETRO の有無、`--apply`、明示パス、履歴のフラグでは外れない。対象は `ready` だけとする。判定は `cleanup-reviews.sh` の1か所に置き、理由の順序は「未レビューの新しい SPEC」の次、`ASK not done` の前とする。
- 理由: 実装の元になる仕様が、実装前に失われるため。`implemented` 以外をすべて残す案は、`draft` を削除する既存の契約を変え、確定した範囲を超える。振り返りの対象の一覧にも判定を書くと2か所に分かれ、`ASK not done` を先にすると未実装のセッションが対象に出る。
- 影響: 解除するには、実装して `implemented` にするか、実装しないと決めた人が SPEC を `superseded` にする。`list-retro-targets.sh` は知らない理由の `KEEP` 行を読み飛ばすので、自動的に対象から外れる。既存の理由の文言、porcelain の列、終了コードは変わらない。

## ADR-024 最新の SPEC が `ready` か `implementing` のセッションは cleanup が丸ごと残す

- id: ADR-024
- status: accepted
- source: 実装の途中で落ちて-implementing-で残った-spec-を-clean D-001 実装の途中で落ちて-implementing-で残った-spec-を-clean D-002
- 背景: 実装のみの実行が途中で落ちると SPEC が implementing で残る。仕様のレビューが解決済みなら振り返りの対象になり、RETRO ができると cleanup で消えた。従来の保護は ready だけだった。
- 決定: REVIEW がすべて解決済みで、superseded でない最新の SPEC が ready または implementing なら、SPEC / REVIEW / ASK / ARENA を `SPEC not implemented (status=<status>; see <spec>)` で残す。RETRO の有無、--apply、--slug、明示パス、履歴フラグでは外れない。draft と blocked の解決済みセッションは従来どおり削除する。
- 理由: 実装が終わっていない SPEC を残し、同じ SPEC の続きを実装できる状態を保つため。draft は実装を始めていない書きかけ、blocked は範囲外で、ADR-023 の draft 契約は変えない。
- 影響: ADR-023 の ready だけの保護を削除を避ける側に広げる。判定は cleanup-reviews.sh の session_block 1か所で、振り返りの対象一覧は KEEP 行を読むので追従する。理由の順序、porcelain の列、終了コードは変えない。

