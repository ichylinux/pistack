---
genre: "arena"
slug: "arena"
---

# arena

## ADR-001 統合役（graft）は主作業ツリーで動かし、候補の worktree とブランチは常に消す

- id: ADR-001
- status: accepted
- source: arenaと非同期dispatch D-002
- 背景: 候補は各自の worktree とブランチで実装する。良い部分を1本にまとめた結果をどこに置くかを決める必要があった。
- 決定: 統合役は主作業ツリーで、候補のパッチを入力にして未コミットの変更として残す。`finish` は各候補の diff stat とパッチ全文を ARENA ファイルに記録してから、worktree とブランチを常に削除する。
- 理由: 統合役を専用の worktree で動かすと、結果を主作業ツリーへ戻す手順が増え、「候補の worktree は常に消し、必要な差分は ARENA に記録する」というユーザの確定と衝突する。
- 影響: arena の途中ではコミットもプッシュもしない。ARENA はセッションの採番に入り、同 slug の SPEC / REVIEW / ASK があるときだけ cleanup がセッションと一緒に消す。

## ADR-002 arena の judge は親と別ベンダーに限り、満たせないホスト（Claude Code）では arena を起動しない

- id: ADR-002
- status: superseded
- superseded-by: ADR-008
- source: arenaと非同期dispatch D-003 ichy-setup-をモデル一覧だけにする D-004
- 背景: judge は候補を採点する。親と同じ provider で採点するのは、ユーザが確定した前提（親と別 provider）に反する。
- 決定: judge は reviewer のプールのうち親と provider（Cursor は vendor）が違う最初のエントリ。該当が無ければ exit 3 で arena を起動せず、回帰で人に返す。Claude Code は全モデルが Anthropic で別ベンダーの judge を満たせないため、arena を起動しない。Cursor は1ホストで複数ベンダーの slug を選べるので、`[cursor]` のプールで成立する。
- 理由: 別ベンダーの judge という確定事項を、ホストの制約に合わせて機械的に守るため。
- 影響: `arena.sh` の candidates / pick-judge / prepare は Claude Code で exit 3。frame / fanout / judge / graft は pi 専用で、Cursor は Task 経由の別手順になる（D-006）。 モデル設定が一覧1本になったあとは、judge を、一覧を reviewer の強さの幅で絞った中から選ぶ。`prepare` が選んだ judge を run dir に残し、`judge` はそれを使う（effort のジャンルの arena 候補の ADR を参照）。

## ADR-003 Frame（ルーブリック作成）を候補の実装より前に置く

- id: ADR-003
- status: accepted
- source: arenaと非同期dispatch D-004
- 背景: SPEC の当初の順序では Frame の位置が明示されていなかった。
- 決定: 順序は prepare → frame → fanout → collect → judge → graft → finish → 再レビュー。
- 理由: 候補がルーブリックを読んでから実装できるようにする（参考元 arena の Frame → Fan out の順に合わせた）。
- 影響: ルーブリックは techlead を1回起動して作る。

## ADR-004 arena は「始める前に止まる」「壊れた候補を先へ渡さない」「候補のコミットを取りこぼさない」を arena.sh 側で機械的に守る

- id: ADR-004
- status: accepted
- source: arenaと非同期dispatch D-005
- 背景: 初回レビューで、judge 不在が候補3件の実行後に判明する、失敗した候補が judge と統合へ流れる、候補がコミットするとパッチが空になる、が見つかった。
- 決定: `prepare` は worktree を作る前に judge を確認し、無ければ何も作らず exit 3。PdM の手順でも judge の確認を ARENA 作成より前に置く。`fanout` は候補の `status` が1件でも非0なら非0で終わり、judge・統合を行わない。`prepare` がベース commit を記録し、`collect` / `finish` はそのベースとの差分を取る。候補のタスク文でコミット・ブランチ操作・プッシュを禁じる。`prepare` が失敗したら ARENA を `status: skipped` にする。
- 理由: judge が無いなら arena を起動しないのが要件であり、後で気づくと候補の実行が無駄になり ARENA が `running` のまま残る。dispatch-await は非0でも exit 0 なので、判定しないと空のパッチが judge に渡る。HEAD との差分は候補のコミットで HEAD が進むと空になる。
- 影響: test-arena.sh に judge 無しの prepare、失敗候補を含む fanout、候補がコミットする collect のケースがある。

## ADR-005 Cursor の arena 手順は SKILL.md ではなく HOSTS.md（shared/hosts.md）に置く

- id: ADR-005
- status: accepted
- source: arenaと非同期dispatch D-006
- 背景: Cursor では pi 専用の frame / fanout / judge / graft が使えず、`pick-judge --parent` → `prepare --parent` → `task frame` → `tasks`（候補は Task の `run_in_background: true`）→ `collect` → `task judge` → `task graft` の順で回す。
- 決定: この手順（C0〜C7）を HOSTS.md の arena の節に書き、SKILL.md からは誘導だけにする。各 Task の prompt の先頭に `Read <SKILL.md の絶対パス> before anything else.` を置く。
- 理由: SKILL.md にホスト固有の語を入れることは host-drift のテストが禁じている。ホスト差分は HOSTS.md にだけ書く規約に合わせた。
- 影響: doc テストの対象は hosts.md。Read 行は C3 / C4 / C6 / C7 の各行に行単位で確認している。

## ADR-006 Cursor の候補が主作業ツリーを書き換えていないことを、状態の文字列だけでなく差分のハッシュでも確かめる

- id: ADR-006
- status: accepted
- source: arenaと非同期dispatch D-007 決定的判断のツール化レビュー D-004
- 背景: Task には cwd を渡す引数が無く、候補が worktree ではなく主作業ツリーを書き換えうる。arena は回帰の周で動くので、主作業ツリーはすでに未コミットの変更を持つ。
- 決定: 候補の起動前後に `git status --porcelain` と `git diff HEAD | sha256sum` を控えて比べる。Task の「失敗の戻り」は、Task がエラーで終わったとき、または戻りに最終要約が無いときとする。
- 理由: `git status --short` の比較だけでは、すでに変更済みのファイルへの書き込みが同じ出力になり検出できない。Task の戻りには終了コードが無いので、失敗の定義を書かないと判定できない。
- 影響: 未追跡ファイルへの書き込みは、まだ検出できない（申し送り参照）。実機の Task 挙動はスタブ以外で確認しない。 比較は候補パッチと同じく `.pistack` を除いた範囲で行い、未追跡ファイルの中身も見る。PdM の heartbeat が書く claim を候補の改変と誤認しないためである。

## ADR-007 arena の Cursor judge は pdm 設定ではなく開始時スナップショットの baseline を親にする

- id: ADR-007
- status: accepted
- source: pdm基準の取得とpdm設定の整理 D-004
- 背景: arena.sh pick-judge / prepare の Cursor は [pdm] cursor_model を親にしていた。
- 決定: --parent が無ければスナップショットの baseline を親にし、読めなければ exit 3。
- 理由: pdm の設定は models.conf から削除され、PdM の基準はスナップショットだけになったため。
- 影響: prepare も内部で pick-judge を呼ぶので、セッション ID が無い Cursor では prepare にも ICHY_MODE_PDM_BASELINE_FILE=<snapshot> の前置が要る。SKILL.md / shared/hosts.md をこの挙動に合わせ、test-arena と test-pool-docs で固定した。

## ADR-008 arena の judge は `--judge` で1件だけ渡し、スクリプトは検査だけをする

- id: ADR-008
- status: accepted
- source: models.conf-の一覧をアルファベット順にする D-003
- 背景: `--judge-from` は、渡された列から親と別 provider の最初の1件を選んでいた。
- 決定: `--judge-from` を廃止し、`pick-judge` と `prepare` は `--judge "<要素>"` を必須にする。省略、一覧に無い値、複数の値は exit 1、空、親の provider が不明、親と同じ provider は exit 3 とし、ほかの要素を代わりに選ばない。`arena.sh judge` は `prepare` が残した記録だけを使う。
- 理由: `strength-range.sh filter` の出力は一覧の順なので、列で渡すと並び順が選択に戻り、その間違いをスクリプトが検出できない。1件なら検査だけで済む。
- 影響: `--judge-from` を使う呼び出しは未知のオプションとして exit 1 になる。`prepare` は両方の検査が通るまで worktree、ブランチ、run dir を作らない。

