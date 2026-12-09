---
title: "Claude Codeのターミナルタイトル"
number: 004
date: 2026-12-09
reviewer: "agent"
target: "git diff fb19565..f1fb872（修正コミット 8c4130e〜f1fb872）と全体の git diff 820b149..f1fb872。前回レポート 003 の R-001〜R-008"
scope: "全件。003 の各 R-### の解消確認と、修正で生じた問題（回帰を含む）。SPEC 002 と ASK 001 との整合"
severity: { critical: 0, high: 0, medium: 1, low: 1, info: 0 }
status: partial
supersedes: ["2026-12-09-claude-codeのターミナルタイトル-003-REVIEW.md"]
---

# REVIEW: Claude Codeのターミナルタイトル

## 対象と範囲

- 対象: ブランチ claude/gallant-mccarthy-1i6rfj の修正コミット 8c4130e（R-001）、9fdf391（R-002）、d2b3a89（R-003）、39384cb（R-005）、c1e1619（R-004）、f1fb872（003 の対応ログ）。差分は `hooks/pistack-title.mjs`、`README.md`、`README.en.md`、SPEC 002、`test/tooling/test-hook-title.sh`、`test/tooling/test-link.sh`、`test/tooling/test-claude-agents.sh`、`test/tooling/test-hosts-doc.sh`、`test/tooling/test-tests-keep-home.sh`（新規）。
- 範囲外: 既存の失敗テスト `test/ichy-mode/test-quota-fallback.sh` と `test/tooling/test-skill-host-drift.sh`（基点 820b149 から失敗）。003 の R-006〜R-008（`現状維持` で wontfix）。
- 参照した根拠: 前回レポート 003、SPEC 002、ASK 001、上記差分の全ファイル、`scripts/link.sh`。

## 要約

003 の R-001〜R-005 はすべて解消した（テストを tmp の HOME で再実行して確認）。ただし R-003 の修正で入ったロックに、消せないロックが残ると全 hook が毎回 2 秒止まってタイトルを書かなくなる回帰（R-001）と、古いロックの回収に競合がある回帰（R-002）がある。
判定: 要修正

## 前回指摘の確認（003）

| ID | 前回の状態 | 確認結果 | 根拠 |
| --- | --- | --- | --- |
| R-001 [critical] | fixed | 解消 | `test-claude-agents.sh:54-60`、`test-hosts-doc.sh:177-183`、`test-link.sh:25-27` が hook の4つの env と `HOME` を tmp に向ける。`test-tests-keep-home.sh` が link 系 env を外した空の HOME で `link.sh` を呼ぶテストを回し、HOME 配下の書き込みを検出する（fixture で検出能力も確認）。全 `test/*/test-*.sh` を各々空の tmp HOME で回し、HOME 配下に作られたファイルは0件 |
| R-002 [medium] | fixed | 解消 | `hooks/pistack-title.mjs:278` で接頭辞は常に `CC`。冒頭コメント（:11）、README 2本、SPEC FR-001 / AC-009 / テスト表 / Q-001、`test-hook-title.sh:190-199` の期待値が一致。ASK Q-001 と整合 |
| R-003 [medium] | fixed | 解消（ただし回帰あり、下の R-001 / R-002） | `acquireLock`（:200-228）で読み・変更・書きを排他。`test-hook-title.sh` の並行 10 ラウンドが通る |
| R-004 [medium] | fixed | 解消 | (a) 期限切れ overlay（`test-hook-title.sh:210-224`）、(b) 並行 10 ラウンド、(c) node 不在の `skip:`（`test-link.sh:188-206`）、(d) 設定ファイル無しの `--unlink`（`test-link.sh:179-186`）、(e) `source: resume` の push（`test-hook-title.sh:204-207`）、(f) `test-tests-keep-home.sh` |
| R-005 [low] | fixed | 解消 | `openExclusive`（:155-163）が `wx` で作り、既存エントリはそれ自体を unlink。`test-hook-title.sh:265-274` で symlink を辿らないことを確認 |
| R-006 [low] | wontfix | 現状維持のまま | 前提どおり範囲外 |
| R-007 [info] | wontfix | 現状維持のまま | 前提どおり範囲外 |
| R-008 [info] | wontfix | 現状維持のまま | 前提どおり範囲外。ただし R-003 のロックで、各 hook に mkdir / rmdir が1組ずつ増えた |

## 指摘事項

### R-001 [medium] 消せないロックが残ると、以後すべての hook が 2 秒止まりタイトルを書かない
- 観点: correctness
- 分類: 回帰（fix 由来）
- 場所: hooks/pistack-title.mjs:200-228（`acquireLock`）、hooks/pistack-title.mjs:338-339（`if (!lock) return;`）
- 問題: R-003 の修正で、状態ファイルごとに `${file}.lock` ディレクトリを取るようにした。ロックが古くても `rmdirSync` が失敗すると（他ユーザが共有 `/tmp` に置いたディレクトリはスティッキービットで消せない、中に何か入っていれば ENOTEMPTY）、hook は毎回 `LOCK_WAIT_MS`（2 秒）待って何も書かずに終わる。これはそのセッションが続く限り毎イベント起きるので、ツール呼び出し1回ごとに PreToolUse と PostToolUse で計 4 秒の遅延が加わり、タイトルは一切更新されない。状態ファイル名は `${TMPDIR}/pistack-hook-title-<host>-<session id>` で、`/tmp` は一覧できるため、他ユーザは動いているセッションの名前を見てロックを先置きできる。修正前は、他人所有の状態ファイルは `readState` が無視してタイトル自体は書いていた（003 の「良い点」）。
- 根拠: `TMPDIR=<tmp>` で `pistack-hook-title-claude-dos.lock/x` を作って mtime を1時間前にし、`UserPromptSubmit`（`/ichy-fix`）を流すと、exit 0、所要 2037 ms、タイトル出力は空、ロックは残ったまま。`rmdirSync` の失敗は `catch` で握られて待ちに戻る（:219-224）。
- 修正案: ロックが自分の所有でない、または古いのに消せないときは待たずに諦める（`lstat` の `uid` が `process.getuid()` と違えば即 `null`、`rmdirSync` が失敗したら即 `null`）。待ち時間も数百 ms 程度に縮める。あわせて、ロックと状態ファイルをユーザごとの 0700 ディレクトリ（例 `${TMPDIR}/pistack-hook-title-<uid>/`、所有者と権限を確かめてから使う）に移すと、他ユーザが名前を先置きする経路そのものが無くなる。
- 確認方法: integration テストで、消せないロック（中にファイルを置いたロックディレクトリ、mtime は古い）を置いて hook を流し、exit 0 かつ所要時間が待ち時間の上限（例 500 ms）未満であることを確かめる。ユーザごとのディレクトリにするなら、他ユーザ所有または 0700 でないディレクトリを使わないことも確かめる。
- 状態: regression

### R-002 [low] 古いロックの回収に競合があり、2つの hook が同時に排他区間に入りうる
- 観点: correctness
- 分類: 回帰（fix 由来）
- 場所: hooks/pistack-title.mjs:210-224
- 問題: 古いロックの判定（`lstat` の mtime）と `rmdirSync` の間に原子性が無い。落ちたプロセスが残したロックを B と C が同時に古いと判断し、B が `rmdir` → `mkdir` でロックを取った直後に、C の `rmdir` が B の新しいロック（同じユーザの空ディレクトリなので消せる）を消し、C も `mkdir` に成功する。B と C が同時に読み・変更・書きを行い、R-003 と同じ更新の消失が起きる。B の `releaseLock` は C のロックも消すので、後続の D も入れる。起きるのは、hook が強制終了されてロックが残り、10 秒後に複数の hook が同時に来たときに限られる。
- 根拠: 上記行。古いロックの削除は「判定したロックと同じものか」を確かめていない。
- 修正案: 古いロックは消さずに別名へ `renameSync`（例 `${lock}.stale.<pid>`）してから消す。rename は1プロセスしか成功しないので、成功した側だけが回収したことになる。または、ロックの中に取得者の pid とトークンを書いたファイルを置き、解放時に自分のトークンのときだけ消す。
- 確認方法: integration テストで、古いロックを置いた状態から `PreToolUse`（Agent、tool_use_id a/b/c）を3本同時に流し、overlay が3件になることを複数回確かめる。決定的にしにくい場合は、回収処理を関数に切り出し、「判定後に別プロセスが取ったロックを消さない」ことを unit で確かめる。
- 状態: regression

## テスト / UAT

- 既存の自動テスト: 部分的。003 の R-001〜R-005 の確認ケースは揃い、すべて通る。ロックが取れない場合（消せないロック）の振る舞いと、古いロックの回収の競合は未テスト。
- 追加すべき自動テスト: R-001 / R-002 の「確認方法」。どちらも integration（hook を実プロセスで動かす）。
- 自動化できない残余と理由: 003 と同じ（実端末・tmux がタイトルを表示するか、ホストが hook に `/dev/tty` を開かせるか。出力バイト列の外）。ASK Q-007 により手動確認は残さない。
- 手動で確認する場合の手順: なし（Q-007）。
- 合格条件: 追加テストを含む全 `test/*/test-*.sh` が既存の2件の失敗を除いて通り、テスト実行の前後で `$HOME` 配下が変わらない。

## 良い点

- `test-tests-keep-home.sh` は、検査器が既定値のまま `link.sh` を呼ぶテストを捕まえられることを fixture で先に確かめてから本番のテストを回しており、検査が空振りしない。
- symlink のテストは `$BASHPID` と `exec node` で hook の PID を先に知り、実際の一時ファイル名に罠を置いて確かめている。
- 並行テストはロックの残骸が残らないことまで見ている。

## 未確認・前提

- 実行した検証: tmp の HOME で `test-hook-title.sh` / `test-link.sh` / `test-claude-agents.sh` / `test-hosts-doc.sh` / `test-tests-keep-home.sh`（`OK (3 tests)`）が OK。全 `test/*/test-*.sh` を各々空の tmp HOME で実行し、失敗は既存の `test/ichy-mode/test-quota-fallback.sh` と `test/tooling/test-skill-host-drift.sh` の2件だけ、HOME 配下への書き込みは0件。
- 対応ログにある「判定を外すと FAIL する」等の変異確認は、このレビューでは再実行していない。
- `test-tests-keep-home.sh` は `scripts/link.sh"` の文字列で対象テストを選ぶ。別の書き方で `link.sh` を呼ぶテストが今後増えると対象から漏れる（現時点で漏れは無いことを grep で確認）。
- R-002 は手順からの推論で、実行による再現はしていない。
- 実ホーム（`/root`）配下のファイルは読みも書き換えもしていない。

## 次のアクション

- R-001 / R-002 は回帰（`regression`）。人が判断してから、ロックの諦め方と回収方法を直す fix を入れる。
- R-006〜R-008 は `現状維持` のまま。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-09 ichy-fix

- 前提: ユーザの依頼「指摘に対応して」を受け、親（ichy-mode）が R-001 / R-002 を今回の範囲として指定した。判断は ASK 001（答えの無い判断は `現状維持`）。コードは直したが、ichy-fix は `regression` の状態を変えない規則なので、両指摘の `状態` は `regression` のまま、レポートの `status` も `partial` のままにした。解消の確認は同タイトルの再レビューに委ねる。
- R-001: コミット c6457c5。
  - `acquireLock` は、ロックの所有者が自分でなければ待たずに `null` を返す。古い自分のロックは `discard`（一意な別名へ `rename` してから `rmSync`）で回収し、中身があっても名前を空ける。移せなければ待たずに `null`。待ち時間 `LOCK_WAIT_MS` を 2000 から 500 ms に縮めた。
  - `handle` はロックが取れないときもロックなしで `update` を行い、タイトルを書く（修正前の「他人の状態ファイルは無視してタイトルは書く」に戻す）。ロックなしで進むのは他人のロック・回収できないロック・待ち切れのときだけで、そのときに並行する hook と重なれば更新を失いうる。
  - ユーザごとの 0700 ディレクトリへの移動（修正案の後半）は行っていない（`現状維持`。状態ファイル名と既存テストの前提を変えないため。他人のロックは待たずにロックなしで進むので、先置きでの遅延とタイトルの停止は起きない）。
  - テスト（`test/tooling/test-hook-title.sh`）: 中身のある古い自分のロック（`lock/x`、mtime 1時間前）で、タイトルを書き、所要時間がロック無しの所要時間（3回の最大）+400 ms 未満で、`.lock` / `.lock.*` の残骸が無いこと。root のときは他人所有（uid 65534）のロックを新旧2通り置き、待たずにタイトルを書き、ロックに触らないこと。
  - 変異確認: 修正前の hook では「non-empty stale lock」でタイトルが空になり FAIL。uid の判定を外すと「foreign lock (now)」が 541 ms で FAIL。
- R-002: コミット 36569c3。
  - 回収を `reclaimStaleLock(lock, judged)` に切り出した。`${lock}.reclaim` ディレクトリを取ったプロセスだけが回収し、その中で判断したロックが同じエントリ（dev / ino / mtimeMs）のまま古いときだけ `discard` する。guard が他人のものなら回収しない（待たない）。回収途中で落ちて残った古い guard は捨てる。
  - unit で確かめられるよう `acquireLock` と `reclaimStaleLock` を export し、`process.argv[1]` の実パスが hook 自身のときだけ `main` を動かすようにした。
  - テスト: unit（`node --input-type=module` で import）で、判断後に削除・再作成されたロック、同じ inode で mtime だけ新しくなったロック、回収中（新しい guard）のロックを消さないこと、同じまま古いロックは消すこと、古い guard が残っていても取得できて残骸が無いこと。integration で、古いロックを置いた状態から PreToolUse（Agent、tool_use_id a〜f）を6本同時に流し、overlay が6件で残骸が無いことを 10 ラウンド。
  - 変異確認: 回収の中の再確認（同じエントリかつ古いか）を外すと unit が「retaken lock was removed」で FAIL。guard と再確認の両方を外しても integration の並行テストは5回とも通った（競合の窓が狭く、並行テストでは検出できない）。競合の検出は unit が担う。
- 検証:
  - `bash test/tooling/test-hook-title.sh` → `test-hook-title: OK`（R-001 のコミット時点と最終で各1回以上、最終は5回連続 OK）。
  - 全 `test/*/test-*.sh` を各々空の tmp HOME で実行 → 失敗は範囲外の既存2件（`test/ichy-mode/test-quota-fallback.sh`、`test/tooling/test-skill-host-drift.sh`）だけ。tmp HOME への書き込みは0件。
  - `HOME=<tmp> ./scripts/verify.sh` → exit 1。`verify: OK` 64 件のあと既存の `test-quota-fallback` で止まる。基点（変更前）でも同じ 64 件・同じ箇所で止まることを確認。
- 触ったファイル: `hooks/pistack-title.mjs`、`test/tooling/test-hook-title.sh`。
- 追加発見（次のレビューへ）:
  - `isMain` は `process.argv[1]` で判断するので、`node -e '<code>' <hook のパス>` のように hook のパスを最初の引数に渡すと import でも `main` が動き stdin を待つ。テストではパスを env で渡して避けた。hook の通常の起動（`node <hook>`、symlink 経由を含む）には影響しない。
  - 回収の guard 自体が古くなったときの回収には、R-002 と同じ形の競合が残る。起きるのは guard を持ったプロセスが回収の数 µs の間に落ち、10 秒後に複数の hook が同時に来たときに限られる。
