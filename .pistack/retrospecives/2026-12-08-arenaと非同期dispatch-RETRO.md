---
title: "arenaと非同期dispatch"
slug: "arenaと非同期dispatch"
session_date: 2026-12-08
date: 2026-12-08
session_id: "arenaと非同期dispatch/2026-12-08/2"
sessions:
  - "arenaと非同期dispatch/2026-12-08/2"
status: draft
---

# RETRO: arenaと非同期dispatch

## 対象セッション

- slug: arenaと非同期dispatch
- セッション開始日: 2026-12-08

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 非同期の子起動は arena 専用にせず dispatch.sh の `--async` として持つ

- 背景: arena は候補3件を並列に実装させる。並列の起動経路が必要になった。
- 決定: `dispatch.sh --async`（`--out-dir` / `--label`）で子を裏で起動して即座に戻り、`dispatch-await.sh` で `status` が揃うのを待つ。非同期の title state は `<base>-<run id>` に書き、子は終了時に自分のファイルだけ消す。
- 理由: 非同期を `arena.sh` の中に閉じると、dispatch.sh を使う他の役割（review の並列など）で使えない。既存の argv・tmp・title state・終了コードの経路を「同じ dispatch を裏で呼ぶ」だけで再利用できる。
- 影響: 同期の dispatch の挙動・終了コード・stderr の形は変えない。title 表示の拡張は `<base>-*` のうち期限内で mtime が最新のものを読む。テストは遅いスタブ pi で即時復帰と `status` を確認する。

### D-002 統合役（graft）は主作業ツリーで動かし、候補の worktree とブランチは常に消す

- 背景: 候補は各自の worktree とブランチで実装する。良い部分を1本にまとめた結果をどこに置くかを決める必要があった。
- 決定: 統合役は主作業ツリーで、候補のパッチを入力にして未コミットの変更として残す。`finish` は各候補の diff stat とパッチ全文を ARENA ファイルに記録してから、worktree とブランチを常に削除する。
- 理由: 統合役を専用の worktree で動かすと、結果を主作業ツリーへ戻す手順が増え、「候補の worktree は常に消し、必要な差分は ARENA に記録する」というユーザの確定と衝突する。
- 影響: arena の途中ではコミットもプッシュもしない。ARENA はセッションの採番に入り、同 slug の SPEC / REVIEW / ASK があるときだけ cleanup がセッションと一緒に消す。

### D-003 arena の judge は親と別ベンダーに限り、満たせないホスト（Claude Code）では arena を起動しない

- 背景: judge は候補を採点する。親と同じ provider で採点するのは、ユーザが確定した前提（親と別 provider）に反する。
- 決定: judge は reviewer のプールのうち親と provider（Cursor は vendor）が違う最初のエントリ。該当が無ければ exit 3 で arena を起動せず、回帰で人に返す。Claude Code は全モデルが Anthropic で別ベンダーの judge を満たせないため、arena を起動しない。Cursor は1ホストで複数ベンダーの slug を選べるので、`[cursor]` のプールで成立する。
- 理由: 別ベンダーの judge という確定事項を、ホストの制約に合わせて機械的に守るため。
- 影響: `arena.sh` の candidates / pick-judge / prepare は Claude Code で exit 3。frame / fanout / judge / graft は pi 専用で、Cursor は Task 経由の別手順になる（D-006）。

### D-004 Frame（ルーブリック作成）を候補の実装より前に置く

- 背景: SPEC の当初の順序では Frame の位置が明示されていなかった。
- 決定: 順序は prepare → frame → fanout → collect → judge → graft → finish → 再レビュー。
- 理由: 候補がルーブリックを読んでから実装できるようにする（参考元 arena の Frame → Fan out の順に合わせた）。
- 影響: ルーブリックは techlead を1回起動して作る。

### D-005 arena は「始める前に止まる」「壊れた候補を先へ渡さない」「候補のコミットを取りこぼさない」を arena.sh 側で機械的に守る

- 背景: 初回レビューで、judge 不在が候補3件の実行後に判明する、失敗した候補が judge と統合へ流れる、候補がコミットするとパッチが空になる、が見つかった。
- 決定: `prepare` は worktree を作る前に judge を確認し、無ければ何も作らず exit 3。PdM の手順でも judge の確認を ARENA 作成より前に置く。`fanout` は候補の `status` が1件でも非0なら非0で終わり、judge・統合を行わない。`prepare` がベース commit を記録し、`collect` / `finish` はそのベースとの差分を取る。候補のタスク文でコミット・ブランチ操作・プッシュを禁じる。`prepare` が失敗したら ARENA を `status: skipped` にする。
- 理由: judge が無いなら arena を起動しないのが要件であり、後で気づくと候補の実行が無駄になり ARENA が `running` のまま残る。dispatch-await は非0でも exit 0 なので、判定しないと空のパッチが judge に渡る。HEAD との差分は候補のコミットで HEAD が進むと空になる。
- 影響: test-arena.sh に judge 無しの prepare、失敗候補を含む fanout、候補がコミットする collect のケースがある。

### D-006 Cursor の arena 手順は SKILL.md ではなく HOSTS.md（shared/hosts.md）に置く

- 背景: Cursor では pi 専用の frame / fanout / judge / graft が使えず、`pick-judge --parent` → `prepare --parent` → `task frame` → `tasks`（候補は Task の `run_in_background: true`）→ `collect` → `task judge` → `task graft` の順で回す。
- 決定: この手順（C0〜C7）を HOSTS.md の arena の節に書き、SKILL.md からは誘導だけにする。各 Task の prompt の先頭に `Read <SKILL.md の絶対パス> before anything else.` を置く。
- 理由: SKILL.md にホスト固有の語を入れることは host-drift のテストが禁じている。ホスト差分は HOSTS.md にだけ書く規約に合わせた。
- 影響: doc テストの対象は hosts.md。Read 行は C3 / C4 / C6 / C7 の各行に行単位で確認している。

### D-007 Cursor の候補が主作業ツリーを書き換えていないことを、状態の文字列だけでなく差分のハッシュでも確かめる

- 背景: Task には cwd を渡す引数が無く、候補が worktree ではなく主作業ツリーを書き換えうる。arena は回帰の周で動くので、主作業ツリーはすでに未コミットの変更を持つ。
- 決定: 候補の起動前後に `git status --porcelain` と `git diff HEAD | sha256sum` を控えて比べる。Task の「失敗の戻り」は、Task がエラーで終わったとき、または戻りに最終要約が無いときとする。
- 理由: `git status --short` の比較だけでは、すでに変更済みのファイルへの書き込みが同じ出力になり検出できない。Task の戻りには終了コードが無いので、失敗の定義を書かないと判定できない。
- 影響: 未追跡ファイルへの書き込みは、まだ検出できない（申し送り参照）。実機の Task 挙動はスタブ以外で確認しない。

## 学び・教訓

- 同期の手順を書いた後で別ホストの成立が分かったら、そのホストで手順だけを順に実行して最後まで行けるかを確かめる。pi の手順だけが SKILL.md にあり、Cursor の PdM が各段を回せなかった。
- 共有ドキュメント（全スキルの symlink の HOSTS.md）に仕様変更前の記述が残ると、別ホストの PdM が逆の結論を出す。仕様を変えたら同じファイル内の旧記述を grep し、doc テストで不在を確認する。
- 待ち合わせのスクリプトが子の失敗を exit 0 で返す設計なら、呼び出し側が `status` を判定する箇所を必ず持つ。
- 差分の採取は「今の HEAD」ではなく「作った時点のベース」と比べる。子がコミットすると HEAD が動く。
- 主作業ツリーの変化検出は、追跡済み・変更済み・未追跡のそれぞれで穴がある。`status` の文字列比較だけで足りると思わない。
- doc テストでファイル全体の部分一致を使うと、別の行の文言で満たされて担保にならない。手順の行を取り出して行単位で確かめる。
- fix の置き場所をレビューの修正案から変えるときは、理由（ここでは host-drift テスト）を対応ログに書くと、再レビューが置き場所を可として判定できる。
- verify が範囲外の既存失敗で止まるときは、HEAD の一時 worktree で同じ失敗を確かめてから、その1件だけ除外したコピーで全件を確かめる。リポジトリの verify.sh は変えない。

## 再利用できるパターン

- 並列の子: 「同じ dispatch を裏で呼ぶ」`--async` + out_dir に stdout / stderr / status（一時ファイルから rename）+ await で `<out_dir> status=<n>`、上限超過は exit 124。状態ファイルは run id 付きにして、自分の分だけ消す。
- 後片付けが必須の多段処理: 「消す前に記録する」（diff stat とパッチ全文を ARENA に書いてから worktree / ブランチを消す）。自分が作った worktree / ブランチ / 状態ファイルだけを消す。
- 起動前の前提確認: 高価な段（候補の実装）より前に、後段で必要な前提（judge）を確かめ、無ければ何も作らずに止める。
- ホスト差分の置き方: SKILL.md はホスト中立に保ち、ホスト固有の手順は HOSTS.md に書いて SKILL.md から誘導する。
- 回帰の low を直すかは人が判断する。ユーザが regression を open に戻したら、通常の fix として直す。

## 想定外だったこと

- 期待: arena は pi のプールでだけ成り立つ。実際: Cursor は1ホストで複数ベンダーの slug を選べるので成り立ち、Claude Code は別ベンダーの judge を満たせず成り立たない。次回: 並列・クロスベンダーの機能はホストごとに成立条件を先に表にする。
- 期待: verify が通る前提で受け入れ基準を置いた。実際: 範囲外の既存テスト（ADR の件数を期待する doc テスト）が別コミットの ADR 追加で HEAD から失敗し、受け入れ基準の「verify が通る」を満たせなかった。次回: SPEC を書く前に HEAD で verify を1回回す。
- 期待: HEAD のテストは全部通る。実際: host-drift と effort-slug のテストが HEAD で失敗しており、今回の変更で直った。
- 期待: verify は安定する。実際: `has_text` が `set -o pipefail` 下で `printf | grep -qF` を使い、grep -q の早期終了で printf が SIGPIPE になり、PdM 系の doc テストが交互にフレークした。次回: 連続で2回通ることを確かめ、フレークは範囲外として別件に回す。
- 期待: fix の文言修正で回帰は出ない。実際: Cursor 手順を足した fix から、Read 行の書き漏れと主作業ツリー確認の穴という low の回帰が2件出て周が止まった。

## 次回への申し送り

- 未解決（low 2件、open）: Cursor の主作業ツリー確認（C4 / C5）が、既存の未追跡ファイルへの書き込みと未追跡ディレクトリ内の新規ファイルを検出しない。修正案は `git status --porcelain --untracked-files=all` と、`git ls-files -o --exclude-standard -z | xargs -0 -r sha256sum | sha256sum` の控え。もう1件は doc テストが C5 の比較（ハッシュの比較と「失敗の戻りとは」）を行単位で確かめていないこと。C5 の行を取り出して確かめる。
- 範囲外の既存問題: test の `has_text` が pipefail 下で `printf | grep -q` を使い SIGPIPE でフレークする。別件で直す（here-string か `grep -q` を使わない形など、直し方は未決）。
- 確定事項（ユーザ回答）: 第1段はコミットしてから第2段を積む。ルーブリックは techlead を1回起動して作る。統合ノートは採番した ARENA ファイルで、cleanup の対象。候補は implementer のプールの先頭から最大3件、judge は1回。候補の worktree は常に消す。実機のモデルを使う確認はせず、スタブのテストだけで完了とする。
- 後で覆せる前提: 候補が2件未満または judge が無いときは arena を起動せず人に返す。単独の ARENA（同 slug の SPEC / REVIEW / ASK が無い）は cleanup しない。retro は ARENA を対象条件にせず、根拠として読んでよい。候補の title label は `<pool名> #<n>` でモデル slug を出さない。
- 未決: 統合役が残した未コミット変更を、commit-mode が `pr` のときにどう扱うか（arena のあとの通常の完了処理に任せており、決めていない）。
- 既知の制約: 候補は HEAD から作るので、回帰の周の未コミットの変更を候補は持たない（確定仕様として扱った）。
- 未確認: pi / Cursor の実機の並列、Cursor の Task が prompt の作業ディレクトリ指定を守るか。
