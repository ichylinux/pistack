---
title: "arenaと非同期dispatch"
slug: "arenaと非同期dispatch"
number: 002
date: 2026-12-08
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: arenaと非同期dispatch

## 1. 目的と背景

- 解決する問題: review が regression を出したとき、今の ichy-mode は fix を起動せず周を止めて人に返す。同じ依頼を複数のモデルに並列に実装させ、良い部分を寄せ集めれば、人に返す前に回帰を解消できる場合がある。これを arena として実装する。並列を回すために dispatch.sh に非同期モードを足す。
- なぜ今か: 第1段（ロール別 `<role>_pool`、review の `状態: regression`、回帰で周を止める規則）が 87f33e8 でコミット済み。第2段の入力は RETRO の「次回への申し送り」と ASK の確定事項である。
- 参照した根拠:
  - `.pistack/retrospecives/2026-12-08-fixの収束-RETRO.md` の「次回への申し送り」
  - `.pistack/sessions/2026-12-08-arenaと非同期dispatch-001-ASK.md` の Q-001〜Q-006（判断の入力）
  - `skills/ichy-mode/scripts/dispatch.sh`（同期の子起動、title state、終了コード）
  - `skills/ichy-setup/scripts/ichy-models.sh get <role> pool`（プールの読み出し）
  - `skills/ichy-review/scripts/new-review-file.sh` / `skills/ichy-execute/scripts/new-spec-file.sh` / `skills/ichy-ask/scripts/new-ask-file.sh`（採番の共有）
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh`（ASK をセッションの一部として消す規則）
  - `extensions/pistack-title.ts`（`pistack-subagent-title-*` の読み出し）
  - 参考元（外部）: cursor/plugins の pstack/skills/arena（Frame / Fan out / Cross-judge / Pick / Graft / Verify）

## 2. ユーザーとユースケース

- 主な利用者: ichy-mode を使う開発者（PdM としての ichy-mode を通す依頼）。
- 代表的なユースケース:
  1. review が regression を1件以上出した周で、arena が自動で走る。候補3件を並列に実装させ、judge が採点し、統合役が良い部分を1本にまとめる。統合後に再レビューし、回帰が消えれば通常ループに戻る。
  2. PdM が最初から arena を指示する（タスク内容から判断）。
  3. arena 後も回帰が残るなら、REVIEW を partial のまま残し、人に返して止める。retro も cleanup もしない。

## 3. スコープ

### やること

- `dispatch.sh` の非同期モード（`--async`、`--out-dir`、`--label`）と、並列時の状態ファイルの衝突回避。
- 非同期の子の完了待ち（`dispatch-await.sh`）。
- `arena.sh`（候補の列挙、judge の選定、候補の並列起動、候補差分の採取、後片付け）。
- `new-arena-file.sh`（ARENA ファイルの採番と作成）。
- ARENA を SPEC / REVIEW / ASK と同じ採番 namespace に入れる（`new-spec-file.sh` / `new-review-file.sh` / `new-ask-file.sh` の正規表現）。
- `ichy-cleanup` の `cleanup-reviews.sh`: ARENA は、同じ slug の SPEC / REVIEW / ASK があるセッションの一部として、そのセッションの削除と同じ条件で削除する。
- `extensions/pistack-title.ts`: `pistack-subagent-title-*` の同名接頭辞の複数ファイルのうち、期限内で最新のものを使う。
- `skills/ichy-mode/SKILL.md`: regression 検出時の arena 自動発動、PdM の手順、打ち切りの順序。
- `shared/hosts.md`: 非同期の子の起動方法（pi は `--async`、Cursor / Claude Code は arena の候補だけ `run_in_background: true`）。既定 `false` の記述を直す。
- `skills/ichy-retrospective/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-setup/SKILL.md` の ARENA と並列の記述。
- 自動テスト（スタブの pi、一時 git リポジトリ）。

### やらないこと

- 実機の pi / モデルの呼び出しを含む確認。テストはスタブで隔離する。実機の確認は記録しない（ASK Q-006）。
- 候補の評価基準（ルーブリックの中身）を SPEC に書くこと。ルーブリックは techlead が作る（ASK Q-002）。統合の観点は統合役に任せる。
- arena 専用のモデル行（arena 用の `models.conf` キー）。候補のモデルはロールのプールから取る。
- 並列の候補数の設定可能化。候補は最大3（プールの先頭から3件まで）、judge は1回（ASK Q-004）。
- ARENA ファイルを使った retro の対象条件の変更（後述 前提 P-3）。
- 候補の worktree / ブランチの保持（常に消す。ASK Q-005）。
- Cursor / Claude Code の並列の実機確認（UAT には残さない）。
- `scripts/commit-mode.sh` の変更、コミット、プッシュ。
- 回帰判定（`list-findings.sh --regression`）の規則そのものの変更。
- `test/ichy-mode/test-dispatch.sh` の verbose ケースの隔離問題（RETRO の別件）。

## 4. 要件

### 機能要件

- [x] FR-001: `dispatch.sh --async` は、子を裏で起動して即座に戻る。stdout に `dispatch-async: <out_dir>` を1行出し、exit 0 にする。
- [x] FR-002: 非同期の子の stdout / stderr は `<out_dir>/stdout` / `<out_dir>/stderr` に書く。子の終了コードは完了後に `<out_dir>/status` に書く（書き込みは一時ファイルから rename する）。
- [x] FR-003: `dispatch.sh --label <text>` は、stderr の `dispatch: model ...` 行と title state の label を、解決したモデル表示の代わりに `<text>` にする。
- [x] FR-004: 非同期の子の title state は `<base>-<runid>` に書く（`runid` は `--out-dir` の末尾のディレクトリ名）。同時に動く子が互いのファイルを上書きしない。子の終了時に自分のファイルだけ消す。
- [x] FR-005: `dispatch-await.sh <out_dir>...` は、全ての `status` が揃うまで待ち、`<out_dir> status=<n>` を1行ずつ出す。待ち時間の上限を超えたら exit 124。
- [x] FR-006: `arena.sh candidates` は、`implementer` のプールの先頭から最大3件を、そのままの順序で1行1件（`provider/model[@effort]`）出す。プールが無い、または2件未満のときは exit 1。
- [x] FR-007: `arena.sh judge` は、`reviewer` のプールのうち、親（`PI_PROVIDER`）と provider が異なる最初のエントリを `provider=` / `model=` / `thinking=` で出す。該当が無いときは exit 3（arena を起動しない）。
- [x] FR-008: `arena.sh prepare` は、候補ごとに `git worktree` と `arena/<runid>/<n>` ブランチを、現在の HEAD から作る。作業ツリーは動かさない。
- [x] FR-009: `arena.sh fanout` は、候補ごとに `dispatch.sh execute --async` を、その候補の worktree を `--cwd` にして起動する。`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` はその候補のプールのエントリで設定する。`--label` は `<pool名> #<n>` にする。候補の完了は `dispatch-await.sh` で待つ。
- [x] FR-010: `arena.sh collect` は、各候補の変更（`.pistack` を除く、追跡・未追跡すべて）を `<run>/c<n>.patch` に書く。
- [x] FR-011: judge と統合役（graft）は、既存の5ロールの `dispatch.sh` で起動する。judge は `reviewer`（親と別 provider、ロール設定ではなく FR-007 で選んだ値を ICHY_MODE_* で渡す）、ルーブリックの作成は `retro`（techlead）、統合は `execute`（implementer）を1回だけ使う。タスク文で成果物を ARENA ファイルの節に限定し、RETRO / REVIEW / SPEC を新規に作らせない。
- [x] FR-012: 統合役は、主作業ツリー（セッションの cwd）で動く。候補のパッチを入力にし、統合結果を未コミットの変更として残す。統合ノートは ARENA の `## 統合` 節に書く。
- [x] FR-013: `arena.sh finish` は、全ての候補 worktree を削除し、候補ブランチを削除する（`git worktree remove --force`、`git branch -D`、`git worktree prune`）。各候補の `diff --stat` とパッチ全文を ARENA の `## 候補差分` 節に記録してから削除する。
- [x] FR-014: `new-arena-file.sh "<タイトル>"` は `<slug>-<NNN>-ARENA.md` を作り、絶対パスを出す。NNN は SPEC / REVIEW / ASK / ARENA で共有する（同 slug の最大 + 1）。
- [x] FR-015: `ichy-mode` は、`review`（初回または再レビュー）の最新 REVIEW に `--regression` が1件以上あるとき、回帰の打ち切りより前に arena を自動で起動する（arena を1回だけ）。順序は `prepare` → `fanout` → `await` → `collect` → judge → 統合役 → `finish` → 再レビュー。途中で候補が揃わない、judge が無い、候補が2件未満のときは arena を起動せず、従来どおり回帰で止めて人に返す。
- [x] FR-016: arena のあとの再レビューで `--regression` が残るときは、REVIEW を `partial` のまま残し、regression を残し、人に返して止める。retro と cleanup を起動しない。統合ノートは ARENA に残る。
- [x] FR-017: `cleanup-reviews.sh` は、同じ slug の SPEC / REVIEW / ASK を持つセッションの ARENA を、そのセッションの ASK と同じ判定（session block、RETRO の有無）で扱う。単独の ARENA（同 slug の SPEC / REVIEW / ASK が無い）は触らない。
- [x] FR-018: `pistack-title.ts` は、`pistack-subagent-title-<key>` と `pistack-subagent-title-<key>-*` のうち、期限内で mtime が最新のファイルを使う。既存の期限・所有者・サニタイズの規則は変えない。
- [x] FR-019: Cursor / Claude Code では、arena の候補の Task / `Agent` だけ `run_in_background: true` にする。それ以外は `false`。`HOSTS.md` と `ichy-mode` の SKILL.md に、この規則を書く。

### 非機能要件

- [x] NFR-001: 非同期の子が親の終了で死なない（親が即座に戻っても子は完了まで動く）。
- [x] NFR-002: 自分が作った worktree / ブランチ / 状態ファイル / out_dir の一部だけを消す。他の worktree と既存ブランチには触らない。
- [x] NFR-003: テストは `pi`（`ICHY_PI`）、`ICHY_SETUP_CONFIG`、`PI_PROVIDER` をスタブ・一時ファイルで与え、実モデルを呼ばない。
- [x] NFR-004: 既存の同期 dispatch（`--async` なし）の挙動、終了コード、stderr の行の形を変えない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: 遅いスタブ `pi`（sleep 後に exit 7）で `dispatch.sh execute --async --out-dir D --task x` を実行すると、戻りが 1 秒未満で、stdout が `dispatch-async: D` の1行、exit 0。その後 `D/status` が `7` になる（`dispatch-await.sh D` で確認）。
- [x] AC-002: `--label "implementer_pool #1"` で、stderr の `dispatch: model execute ichy-execute implementer_pool #1` の行が出る。`--async` の2件を並列に起動したとき、title state のファイルが2つ（`<base>-<runid>`）できる。各子の終了後にそれぞれのファイルが消える。
- [x] AC-003: `dispatch-await.sh` は、2つの out_dir の status が揃ってから `D1 status=0` / `D2 status=3` を出して exit 0。`ICHY_AWAIT_TIMEOUT=1` で status の無い out_dir を渡すと exit 124。
- [x] AC-004: 一時リポジトリの `ichy-models.sh` 設定（`ICHY_SETUP_CONFIG`）で `implementer_pool` が4件のとき、`arena.sh candidates` は先頭3件を順に出す。1件のとき exit 1。
- [x] AC-005: `reviewer_pool` の先頭が親と同じ provider、2番目が別 provider のとき、`arena.sh judge` は2番目を出す。全部同じ provider のとき exit 3。
- [x] AC-006: `arena.sh fanout` は、3候補それぞれに `--async` 相当の子を起動し、スタブ `pi` の記録（argv と環境変数）で、候補ごとに異なる `--provider` / `--model` / `--thinking` と、候補ごとの worktree を `cwd` にしたことが確認できる。
- [x] AC-007: `arena.sh collect` は、候補が作ったファイル（追跡・未追跡）を `c<n>.patch` に含め、`.pistack` 配下は含めない。
- [x] AC-008: `arena.sh finish` の後、`git worktree list` に候補の worktree が無く、`git branch --list 'arena/*'` が空。ARENA ファイルの `## 候補差分` に各候補の diff stat がある。
- [x] AC-009: SPEC 001、REVIEW 002 の同 slug に `new-arena-file.sh` を実行すると `003-ARENA.md`。その後 `new-review-file.sh` は `004-REVIEW.md` を作る（ARENA も採番に入る）。
- [x] AC-010: `cleanup-reviews.sh --apply`（引数なし、対象は一時ディレクトリ）で、解決済みで RETRO のあるセッションの ARENA は削除される。未解決のセッションの ARENA は残る。同 slug の SPEC / REVIEW / ASK の無い単独の ARENA は残る。
- [x] AC-011: `pistack-title.ts` は、`<base>-<runid>` の期限内ファイルがあるとき、それを読んでタイトルを出す（`test/tooling/test-pistack-title.sh` にケースを足す）。
- [x] AC-012: `shared/hosts.md` の `run_in_background` の行が、pi は使わない、Cursor / Claude Code は arena の候補のみ `true`、それ以外 `false` になっている。`ichy-mode` SKILL.md に arena の手順（FR-015 / FR-016）が書かれている（`test/ichy-mode/test-arena-doc.sh`）。
- [ ] AC-013: `bash scripts/verify.sh` が通る。

## 6. 設計方針

- 変更するファイル / モジュール:
  - `skills/ichy-mode/scripts/dispatch.sh`（`--async` / `--out-dir` / `--label`、runid 付き title state）
  - `skills/ichy-mode/scripts/dispatch-await.sh`（新規）
  - `skills/ichy-mode/scripts/arena.sh`（新規。サブコマンド: `candidates` / `judge` / `prepare` / `fanout` / `collect` / `finish`）
  - `skills/ichy-mode/scripts/new-arena-file.sh`（新規。採番は `ichy-cleanup/scripts/number-lock.sh` を使う）
  - `skills/ichy-execute/scripts/new-spec-file.sh`、`skills/ichy-review/scripts/new-review-file.sh`、`skills/ichy-ask/scripts/new-ask-file.sh`（正規表現に ARENA を足す）
  - `skills/ichy-cleanup/scripts/cleanup-reviews.sh`（ARENA をセッションの ASK と同じ扱い）
  - `extensions/pistack-title.ts`（接頭辞の複数ファイル）
  - `shared/hosts.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-setup/SKILL.md`（記述）
  - テスト: `test/ichy-mode/test-dispatch-async.sh`、`test/ichy-mode/test-arena.sh`、`test/ichy-mode/test-new-arena-file.sh`、`test/ichy-mode/test-arena-doc.sh`、`test/ichy-cleanup/test-cleanup-arena.sh`、`test/tooling/test-pistack-title.sh`（ケース追加）
- 既存パターンとの整合:
  - 子の起動は `dispatch.sh` の既存経路（argv・tmp・title state・終了コード）を通す。非同期は「同じ dispatch を裏で呼ぶ」だけにする。
  - dispatch.sh は自分自身をスナップショットして実行する。非同期の裏の実行も、親が消さない独自のスナップショットを使う。
  - 採番は SPEC / REVIEW / ASK と同じロック（`number-lock.sh`）で閉じる。
  - ARENA の検証は、子の検証（統合役がテストを回す）と、再レビューの回帰判定に任せる。PdM は回さない。
- データ・API・権限:
  - 非同期の `out_dir` は呼び出し側が指定し、呼び出し側が消す。既定は `${TMPDIR:-/tmp}/ichy-mode-async.XXXXXX`。
  - ARENA ファイルは `.pistack/sessions/` に置く。候補の worktree はセッションの cwd の `.pistack/claims` 等を使わない（一時ディレクトリに置く）。
- 代替案と却下理由:
  - 非同期を `arena.sh` だけに閉じる案: dispatch.sh を使う他の役割（review の並列など）で使えないため却下。
  - 統合役を専用の worktree で動かす案: 統合結果を主作業ツリーに戻す手順が増え、Q-005（候補 worktree は常に消す）と衝突するため却下。統合役は主作業ツリーで動かす。
  - ルーブリックを PdM が作る案: ASK Q-002 で techlead に決まっているため却下。
  - judge を親と同じ provider で行う案: ASK の確定事項（親と別 provider）に反するため却下。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 遅い stub pi で `--async` | 即時 exit 0、stdout 1行、`status` = 7 |
| AC-002 | integration | `--label` と並列2件 | stderr の label、state ファイル2件、終了後に消える |
| AC-003 | integration | `dispatch-await.sh` 正常 / timeout | status 行、exit 0 / 124 |
| AC-004 | integration | `arena.sh candidates` 4件 / 1件 | 先頭3件 / exit 1 |
| AC-005 | integration | `arena.sh judge` 別 provider あり / なし | 別 provider の行 / exit 3 |
| AC-006 | integration | `arena.sh fanout` のスタブ記録 | 候補ごとの provider・model・thinking・cwd |
| AC-007 | integration | `arena.sh collect` の patch | 追跡・未追跡を含み `.pistack` を除く |
| AC-008 | integration | `arena.sh finish` | worktree・ブランチ 0、`## 候補差分` あり |
| AC-009 | unit | 共有 NNN で ARENA / REVIEW | 003-ARENA、004-REVIEW |
| AC-010 | integration | cleanup-reviews の ARENA 判定 | 解決済みは削除、未解決は残、単独は残 |
| AC-011 | unit (node) | title の接頭辞ファイル | 期限内の最新を表示 |
| AC-012 | doc | hosts.md と SKILL.md の文言 | 規則の文言あり |
| AC-013 | all | `scripts/verify.sh` | 全件 OK |

- 自動化できない残余と理由: 実モデルを使う並列実行（pi / Cursor / Claude の実機）。テストはスタブで隔離する。ASK Q-006 により、実機の確認は記録しない。
- 手動で確認する場合の操作と合格条件: なし（UAT に残さない）。

## 8. 未解決の質問

- なし

前提（non-blocking。ASK に無い判断。PdM / 人が後で覆せる）:

- P-1: judge の該当が無いとき（別 provider の reviewer が無い）と、候補が2件未満のときは、arena を起動せず回帰で人に返す（FR-007 / FR-006 の帰結）。
- P-2: ARENA は同 slug の SPEC / REVIEW / ASK があるセッションの一部として扱う。単独の ARENA は cleanup の対象外（FR-017）。
- P-3: ichy-retrospective は ARENA を対象条件（`list-retro-targets.sh`）にも蒸留の必須入力にもしない。RETRO を書くときに ARENA を根拠として読んでよい（候補の却下理由と統合の判断を残すため）。
- P-4: 候補の title label は `<pool名> #<n>`（FR-009）。タイトルは pool 名を含み、モデル slug は出さない。

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル:
  - 新規: `skills/ichy-mode/scripts/dispatch-await.sh`、`skills/ichy-mode/scripts/arena.sh`、`skills/ichy-mode/scripts/new-arena-file.sh`、`test/ichy-mode/test-dispatch-async.sh`、`test/ichy-mode/test-arena.sh`、`test/ichy-mode/test-new-arena-file.sh`、`test/ichy-mode/test-arena-doc.sh`、`test/ichy-cleanup/test-cleanup-arena.sh`
  - 更新: `skills/ichy-mode/scripts/dispatch.sh`（`--async` / `--out-dir` / `--label`、run id 付きの title state）、`skills/ichy-execute/scripts/new-spec-file.sh` / `skills/ichy-review/scripts/new-review-file.sh` / `skills/ichy-ask/scripts/new-ask-file.sh`（採番に ARENA）、`skills/ichy-cleanup/scripts/cleanup-reviews.sh`（ARENA を ASK と同じ session 判定で扱う。`kind_tag`）、`extensions/pistack-title.ts`（`<base>-<run id>` の最新を読む）、`test/tooling/test-pistack-title.sh`（AC-011 の case と shutdown）、`shared/hosts.md`、`skills/ichy-mode/SKILL.md`（「arena」の節と回帰の打ち切りの前の判定）、`skills/ichy-cleanup/SKILL.md`、`skills/ichy-retrospective/SKILL.md`、`skills/ichy-setup/SKILL.md`
- 設計からの差分（理由つき）:
  - FR-015 の順序は `prepare → frame → fanout → collect → judge → graft → finish → 再レビュー`。techlead の Frame を候補の実装より前に置き、候補がルーブリックを読めるようにした（pstack の Frame → Fan out の順に合わせた）。
  - FR-009 の `--label`、FR-011 の起動先は実装どおり。`arena.sh` に `tasks` と `task` を足した（Cursor / Claude Code の Task 起動で task 文を取るため。pi の経路と同じ文）。
  - プールの `@effort` を省いたエントリは、`ICHY_MODE_THINKING` を空で渡し、dispatch の既定解決（ロールの一次の thinking、無ければ `PI_REASONING_LEVEL`）に任せる。
  - judge は `PI_PROVIDER` が空のとき選べないので exit 3（arena を起動しない）。
  - 統合役（graft）は未コミットのまま残す。arena の途中ではコミットもプッシュもしない。`pr` のときの扱いは arena のあとの通常の完了処理に任せる（この SPEC では決めない）。
  - ichy-retrospective は ARENA を対象条件にしない（前提 P-3 のとおり）。cleanup は同 slug の SPEC / REVIEW / ASK があるときだけ ARENA を消す（P-2）。
- 検証コマンドと結果:
  - 新規・更新したテスト（スタブの pi、一時 git リポジトリ。実モデルは呼ばない）: `test/ichy-mode/test-dispatch-async.sh`、`test/ichy-mode/test-arena.sh`、`test/ichy-mode/test-new-arena-file.sh`、`test/ichy-mode/test-arena-doc.sh`、`test/ichy-cleanup/test-cleanup-arena.sh`、`test/tooling/test-pistack-title.sh` → すべて OK。
  - 全テスト（`test/*/test-*.sh`、56件。`test/tooling/test-skill-add-adr.sh` のみ除外）: 55 PASS / 0 FAIL。
  - `bash scripts/verify.sh`: そのままでは未達（AC-013）。`test/tooling/test-skill-add-adr.sh` で止まる。HEAD 87f33e8 の一時 worktree でも同じ FAIL を確認済み（既存）。`81ae1a9` が `docs/adr/skill-add.md` に ADR-002 を足し、そのテストの「ADR は1件」と「`- source:` を書かない」の期待と食い違う。範囲外（docs/adr は ichy-adr の正典）のため直していない。
  - 同じ除外を入れた copy で `bash scripts/verify.sh`: exit 0（全件 OK）。
  - HEAD で FAIL だったもの（今回の変更で直したもの）: `test/ichy-mode/test-effort-slug.sh`（SKILL.md に dispatch.sh が入っていた）と `test/tooling/test-skill-host-drift.sh`（SKILL.md に host 固有語が入っていた）。どちらも修正して PASS。
- 残課題:
  - AC-013: `scripts/verify.sh` の全件 OK は、既存の test-skill-add-adr.sh の失敗（範囲外）が解消されるまで未達。除外した copy では全件 OK。
  - 実機の並列（pi / モデルの実呼び出し）は確認していない（ASK Q-006 により記録しない）。
  - 後から判明した点（対応済み）: Cursor は1ホストで複数ベンダーの slug を選べるので、[cursor] のプール（`implementer_cursor_pool` / `reviewer_cursor_pool`）と vendor 比較で arena が成り立つ。候補と子は Task の `run_in_background: true`。Claude Code は全モデルが Anthropic で別ベンダーの judge を満たせないため、arena は起動しない（candidates / pick-judge / prepare が exit 3、理由は HOSTS.md の arena 節）。frame / fanout / judge / graft は dispatch（pi）専用で、他のホストでは exit 1。
  - AC-014（claude は exit 3）と AC-015（cursor のプール、vendor で judge を選ぶ、prepare / tasks / finish）を test/ichy-mode/test-arena.sh に追加。ichy-models.sh に cursor_pool フィールドと `set --cursor-pool` を追加（test-ichy-models OK）。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-08 | 002 | 初版 |
| 2026-12-08 | 002 | 実装（AC-001〜012 をテストで確認。AC-013 は既存の失敗で未達） |
