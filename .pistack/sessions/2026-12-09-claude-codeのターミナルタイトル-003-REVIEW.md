---
title: "Claude Codeのターミナルタイトル"
number: 003
date: 2026-12-09
reviewer: "agent"
target: "git diff 820b149..0df75ff（hooks/pistack-title.mjs, scripts/hook-config.mjs, scripts/link.sh, test/tooling/test-hook-title.sh, test/tooling/test-link.sh, README.md, README.en.md, shared/hosts.md）と SPEC 002"
scope: "全件。SPEC 002 と ASK 001 との整合、正しさ、安全性、テスト"
severity: { critical: 1, high: 0, medium: 3, low: 2, info: 2 }
status: superseded
supersedes: []
---

# REVIEW: Claude Codeのターミナルタイトル

## 対象と範囲

- 対象: コミット 0df75ff（ブランチ claude/gallant-mccarthy-1i6rfj、基点 820b149）の実装差分。仕様は `.pistack/sessions/2026-12-09-claude-codeのターミナルタイトル-002-SPEC.md`、判断は `.pistack/sessions/2026-12-08-claude-codeのターミナルタイトル-001-ASK.md`。
- 範囲外: 差分に含まれる ASK / SPEC ファイル自体の編集（文書としては読んだが、レビュー対象は実装）。既存の失敗テスト `test/ichy-mode/test-quota-fallback.sh`、`test/tooling/test-skill-host-drift.sh` の中身。
- 参照した根拠: 上記差分の全ファイル、`test/tooling/test-hosts-doc.sh`、`test/tooling/test-claude-agents.sh`、`scripts/verify.sh`、`HOSTS.md`。実行した検証は「未確認・前提」と「テスト / UAT」に記す。

## 要約

hook 本体のタイトル生成は SPEC の AC-001〜009 どおりに動き、追加テストも通る。ただし既存テスト2本が新しい env を渡さずに `link.sh` を呼ぶため、`verify.sh` を回すとユーザの実際の `~/.claude/settings.json` と `~/.cursor/hooks.json` を書き換え、既存の登録を消す（R-001）。Cursor の接頭辞が ASK の回答と違い、状態ファイルの更新に競合がある。
判定: 要修正

## 指摘事項

### R-001 [critical] 既存テストが link.sh を通してユーザのホームの hooks 設定を書き換え、登録を消す
- 観点: tests
- 場所: test/tooling/test-claude-agents.sh:48-64、test/tooling/test-hosts-doc.sh:171-186、scripts/link.sh:26-29,131-149
- 問題: `link.sh` は今回から `CLAUDE_HOOKS_DIR` / `CLAUDE_SETTINGS_FILE` / `CURSOR_HOOKS_DIR` / `CURSOR_HOOKS_FILE` を既定で `$HOME` 配下に向ける。`test-link.sh` はこの4つを tmp へ向けたが、同じく `link.sh` → `link.sh --unlink` を呼ぶ `test-claude-agents.sh` と `test-hosts-doc.sh` は向けていない。このため `./scripts/verify.sh`（全 `test/*/test-*.sh` を回す）や個別実行で、(1) `~/.claude/hooks/`・`~/.cursor/hooks/` を作り、(2) `~/.claude/settings.json` を読み直して整形し直して書き、(3) `~/.cursor/hooks.json` を作り、(4) 直後の `--unlink` で、ユーザが `link.sh` で入れていた本物のリンクと登録を消す。テストを回すたびにユーザのタイトル hook が外れ、他人の設定ファイルを再整形する。SPEC 3節「ユーザのホーム配下の実ファイルをこの作業で直接書き換えること」をやらないことに置いている点にも反する。
- 根拠: `HOME=<tmp>/fakehome` で `bash test/tooling/test-claude-agents.sh` を実行すると OK のまま、`fakehome/.claude/hooks/`、`fakehome/.cursor/hooks/`、`fakehome/.cursor/hooks.json` が作られ、1行の `{"model":"opus"}` だった `settings.json` が複数行に書き直された。この作業環境の実ホームにも `/root/.claude/hooks/`（空）と `/root/.cursor/hooks.json`（`{"version":1,"hooks":{}}`）が 09:35 付で残っており、実装時のテスト実行の跡と見られる。
- 修正案: `test-claude-agents.sh` と `test-hosts-doc.sh` の env ブロックに `CLAUDE_HOOKS_DIR` / `CLAUDE_SETTINGS_FILE` / `CURSOR_HOOKS_DIR` / `CURSOR_HOOKS_FILE` を tmp 向けで足す。再発防止に、`link.sh` を呼ぶテストが `HOME` を tmp に差し替える（または `verify.sh` が `HOME` を tmp にしてテストを回す）ようにし、ホーム配下に書いたら FAIL する検査を1本足す。
- 確認方法: `HOME=$(mktemp -d)` で `test-claude-agents.sh` / `test-hosts-doc.sh` / `test-link.sh` を回し、その HOME 配下にファイルが1つも作られないことを自動テストで確かめる。
- 状態: fixed

### R-002 [medium] Cursor の接頭辞が ASK の回答（CC）と違う
- 観点: consistency
- 場所: hooks/pistack-title.mjs:205、README.md（「Claude Code / Cursor」節）、README.en.md 同節、test/tooling/test-hook-title.sh:187-203
- 問題: ASK Q-001 の回答は「pi と同じ形式で、π の代わりに CC を付ける」で、ホストによる使い分けは決めていない。Q-006 で Cursor ホストも対象に含めている。実装は Cursor のとき接頭辞を `Cursor` にしており（SPEC 8節 Q-001 の前提）、ASK の回答と違う。
- 根拠: `const prefix = host === "cursor" ? "Cursor" : "CC";`（hooks/pistack-title.mjs:205）。ASK 001 Q-001 / Q-006。
- 修正案: ASK の回答に合わせ、Cursor でも接頭辞を `CC` にする。README 2本、コメント（hooks/pistack-title.mjs:11）、SPEC の FR-001 / AC-009、テストの期待値を合わせて直す。
- 確認方法: `test-hook-title.sh` の Cursor ケースの期待値を `● CC - proj · ichy-review cursor/gpt-5` にして通ること。
- 状態: fixed

### R-003 [medium] 状態ファイルの読み書きに排他が無く、並行する hook で更新が消える
- 観点: correctness
- 場所: hooks/pistack-title.mjs:264-265,345（`readState` → 変更 → `writeState`）
- 問題: hook はイベントごとに別プロセスで動き、Claude Code は並列のツール呼び出し（複数の `Agent`、複数の `Read` など）の PreToolUse / PostToolUse を並行に走らせる。状態ファイルは読み・変更・rename の間に排他が無く、後から rename したプロセスが先の更新を上書きする。並列の `Agent` 起動で overlay が落ちる、または PostToolUse の除去が別の hook の書き込みで巻き戻り、終わった子のタイトルが Stop まで残る。
- 根拠: 同じ session_id で `PreToolUse`（`Agent`、`tool_use_id` a/b/c、pistack スキル）を3本同時に流す試行を20回行い、3回で overlay が3件未満になった。
- 修正案: 更新を排他する（例: `${file}.lock` を `mkdir` / `openSync(..., "wx")` で取り、数十 ms だけ再試行、取れなければ書かずに終わる。古いロックは mtime で捨てる）。または overlay を `tool_use_id` ごとの別ファイルにして、追加と除去を互いに競合させない。
- 確認方法: 上の並行試行を integration テストにする（3本同時の PreToolUse の後に overlay が3件、続く3本同時の PostToolUse の後に0件で親タイトルに戻る、を複数回）。
- 状態: fixed

### R-004 [medium] テストケース不十分: 期限切れ・並行・node 不在・ホーム非改変が未テスト
- 観点: tests
- 場所: test/tooling/test-hook-title.sh、test/tooling/test-link.sh
- 問題: 変更された振る舞いのうち、次が自動テストで確かめられていない。(a) overlay の6時間期限（FR-005）、(b) 並行 hook（R-003）、(c) `link.sh` の node 不在時に `skip:` を1行出して登録を飛ばす（FR-008）、(d) 設定ファイルが無い状態での `--unlink`（書かない）、(e) SessionStart `source: resume` で push する、(f) `link.sh` を呼ぶ全テストがホームを書かない（R-001）。
- 根拠: 上記ファイルに該当ケースが無い（test-hook-title.sh:53-208、test-link.sh の追加部分）。
- 修正案: 追加する自動テスト（すべて integration）: (a) 状態ファイルに `expires` を過去にした overlay を置き、次のイベントで親タイトルになる。(b) R-003 の確認方法。(c) `PATH` から node を外して `link.sh` を実行し、exit 0・stderr に `skip: node not found`・設定ファイル未作成。(d) 設定ファイルが無いまま `--unlink` してファイルが作られない。(e) `source: resume` で `ESC[22t`。(f) R-001 の確認方法。自動化できない残余: なし。
- 確認方法: 追加テストが通り、意図的に期限判定やロックを外すと落ちること。
- 状態: fixed

### R-005 [low] 状態ファイルの一時ファイルが共有 /tmp で symlink を辿る
- 観点: security
- 場所: hooks/pistack-title.mjs:115-118,151-155
- 問題: 一時ファイル名 `${file}.${pid}.tmp` は予測でき、`writeFileSync` は既存の symlink を辿って書く。session id が無いときは cwd が id になり、名前全体が予測できる。共有の `/tmp` で他ユーザが先に symlink を置くと、hook 実行ユーザの権限で任意ファイルを JSON で上書きされうる（`fs.protected_symlinks` が無効な環境）。
- 根拠: `fs.writeFileSync(tmp, JSON.stringify(state), { mode: 0o600 })`（:154）は `O_EXCL` / `O_NOFOLLOW` を付けていない。
- 修正案: `fs.openSync(tmp, "wx", 0o600)` で排他作成して書く。またはユーザごとの 0700 ディレクトリ（`${TMPDIR}/pistack-hook-title-<uid>/`）を作り、所有者と権限を確かめてからその中に置く。
- 確認方法: 一時ファイル名に symlink を先に置いた状態で hook を動かし、リンク先が変わらないことを integration テストで確かめる。
- 状態: fixed

### R-006 [low] link / unlink がホストを入れていないユーザにも設定ファイルを作り、外した後も残す
- 観点: edge-cases
- 場所: scripts/link.sh:80-81,131-149、scripts/hook-config.mjs:102-111,145-157
- 問題: `link.sh` は Cursor を使っていないユーザにも `~/.cursor/hooks/` と `~/.cursor/hooks.json` を作る（Claude も同様）。`--unlink` は自分の登録を外しても `{"version": 1, "hooks": {}}` のファイルとディレクトリを残し、自分が作ったファイルかどうかを区別しない。
- 根拠: 上記行。R-001 の再現で `fakehome/.cursor/hooks.json` が残った。
- 修正案: `現状維持`（ASK に答えが無い。既存の skills / agents ディレクトリも同じく作る流儀）。変えるなら、登録が空になったときに自分が作ったファイルを消す規則を ASK で決めてから。
- 確認方法: 方針が決まれば `test-link.sh` に「unlink 後に空の hooks.json が残らない」を足す。
- 状態: wontfix

### R-007 [info] Cursor の hook 入力フィールドとイベント名が未検証の前提
- 観点: correctness
- 場所: hooks/pistack-title.mjs:78-85,246-255、scripts/hook-config.mjs:26
- 問題: SPEC 8節 Q-003 の前提どおり、Cursor の `preToolUse` / `postToolUse` で `Task` と `tool_input.subagent_type` / `model`、`tool_use_id` が来ると仮定している。`sessionStart` / `sessionEnd` / `preToolUse` / `postToolUse` を Cursor が持つかも、このレビューでは確かめていない。違えば Cursor では子の表示や push / pop が出ないだけで、害は無い（exit 0、stdout 空）。また Cursor の `beforeSubmitPrompt` が空の stdout を許すかも未確認。
- 根拠: SPEC 002 8節 Q-003、9節 残課題。ASK に該当する回答は無い。
- 修正案: `現状維持`（前提として SPEC と README に書かれている）。
- 確認方法: Cursor のドキュメントか実機の hook 入力のサンプルが得られたら、それを `test-hook-title.sh` の Cursor ケースの入力に置き換える。
- 状態: wontfix

### R-008 [info] すべてのツール呼び出しで node を2回起動する
- 観点: performance
- 場所: scripts/hook-config.mjs:21-22（`PreToolUse` / `PostToolUse` の matcher `*`）、hooks/pistack-title.mjs:257-265
- 問題: pistack と無関係なセッション・リポジトリでも、ツール呼び出しごとに node の起動、`skills/` の走査、状態ファイルの読み書きが2回ずつ走る。FR-004（イベントのたびに書き直す）のための設計上の選択だが、ツール呼び出しの多いセッションでは遅延が積み上がる。
- 根拠: 上記行。
- 修正案: `現状維持`（Q-003 の回答「hook の中で毎回書き直す」に沿う）。
- 確認方法: なし。
- 状態: wontfix

## テスト / UAT

- 既存の自動テスト: 部分的。`test-hook-title.sh` は AC-001〜009 を出力バイト列で確かめ、`test-link.sh` は AC-010 を確かめる。どちらもこのレビューで OK を再現した（node v22.23.5）。
- 追加すべき自動テスト: R-001 / R-003 / R-004 / R-005 の「確認方法」。すべて integration（hook または link.sh を実プロセスで動かす）。
- 自動化できない残余と理由: 実端末・tmux（`allow-passthrough`）・screen が実際にタイトルを変えるか、Claude Code / Cursor が hook から `/dev/tty` を開ける実行形態か、Claude Code 自身のタイトル更新との前後関係。端末エミュレータと実ホストの挙動で、出力バイト列の外である。ASK Q-007 により手動確認は残さない。
- 手動で確認する場合の手順: なし（Q-007）。
- 合格条件: 追加テストを含む全 `test/*/test-*.sh` が、既存の2件の失敗を除いて通り、テスト実行の前後で `$HOME` 配下が変わらない。

## 良い点

- 出力先・状態ディレクトリ・ホストの設定先をすべて env で差し替えられ、hook のテストはホームに触れない。
- stdout を一切使わず、どの失敗でも exit 0 にしている。制御文字の除去、他人所有の状態ファイルの無視、リポジトリ外へコピーされた hook の無動作をテストで押さえている。
- `hook-config.mjs` は自分の登録だけを MARKER で外して足し直すので冪等で、壊れた JSON は書かずに exit 1、symlink の設定ファイルは実体を書き換える。

## 未確認・前提

- 実装者の報告を確認した: `HOME` を tmp にして全 `test/*/test-*.sh` を個別に回すと、失敗は `test/ichy-mode/test-quota-fallback.sh`（missing python3 で 127）と `test/tooling/test-skill-host-drift.sh` の2件だけ。基点 820b149 の worktree でも同じ2件が同じ理由で失敗する（既存の失敗）。`./scripts/verify.sh` 自体は R-001 のため実ホームで回していない。
- Claude Code の `SessionStart` 入力に `model` が来ること、`UserPromptSubmit` の `prompt` がスラッシュコマンドの生の文字列であることは、このレビューでは確かめていない（SPEC の前提）。
- Cursor 側の前提は R-007。
- SPEC 8節 Q-002（終了時は pop のみ）は ASK Q-005 の回答（CSI 23 t で戻す）と一致するので指摘にしていない。

## 次のアクション

- R-001 を最優先で直す（テストの env 追加と、ホーム非改変の検査）。
- R-002（接頭辞を CC に）、R-003（排他）、R-004（テスト追加）を ichy-fix で対応する。
- R-005 は同じ fix で `wx` 作成にするのが安い。R-006〜R-008 は `現状維持`。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-09 ichy-fix

- 判断: ASK 001（Q-001 で接頭辞は `CC`）。範囲は R-001〜R-004、R-005 は小さいため同時に対応。R-006〜R-008 は `現状維持`。
- R-001 fixed: `test/tooling/test-claude-agents.sh` と `test/tooling/test-hosts-doc.sh` に `CLAUDE_HOOKS_DIR` / `CLAUDE_SETTINGS_FILE` / `CURSOR_HOOKS_DIR` / `CURSOR_HOOKS_FILE` を tmp 向けで足し、`HOME` も tmp に差し替えた（`test-link.sh` も `HOME` を差し替え）。再発防止に `test/tooling/test-tests-keep-home.sh` を追加。`scripts/link.sh"` を呼ぶ全テストを、link 系 env を外した空の `HOME` で回し、`HOME` 配下に何も作らないことを検査する。検査器が既定値のまま link.sh を呼ぶ fixture を捕まえることも確かめる。変更前の `test-claude-agents.sh` に戻すと `~/.claude/hooks`、`~/.claude/settings.json`、`~/.cursor/hooks.json` などを検出して FAIL することを確認した。コミット 8c4130e。
- R-002 fixed: `hooks/pistack-title.mjs` の接頭辞をホストによらず `CC` にし、冒頭コメント、README.md / README.en.md、SPEC 002 の FR-001 / AC-009 / テスト表 / Q-001、`test-hook-title.sh` の Cursor の期待値（`● CC - proj · ichy-review cursor/gpt-5` など）を合わせた。コミット 9fdf391。
- R-003 fixed: 状態の読み・変更・書きとタイトル書き込みを `${file}.lock` ディレクトリ（`mkdir`、0700）で排他した。5 ms 間隔で最大 2 秒再試行し、取れなければ何も書かずに終わる。10 秒より古いロックは捨てる。テスト: 3本同時の PreToolUse（Agent、tool_use_id a/b/c）の後に overlay 3件、3本同時の PostToolUse の後に0件で親タイトルに戻り、ロックが残らないことを10回。古いロックが捨てられること。ロック取得を無効にすると `round 3: expected 0 overlays ... got 1` で FAIL することを確認した。コミット d2b3a89。
- R-005 fixed: 一時ファイルを `openSync(tmp, "wx", 0o600)` で作る。既存のエントリがあればそれ自体を unlink して1回だけ作り直す（symlink を辿らない）。テスト: hook の PID（サブシェルの `$BASHPID` を `exec node` で引き継ぐ）で一時ファイル名に symlink を置き、リンク先が変わらず、状態ファイルが通常ファイルの JSON で書かれること。旧実装に戻すと `hook wrote through a planted symlink` で FAIL することを確認した。コミット 39384cb。
- R-004 fixed: (a) overlay の `expires` を過去にした状態ファイルで、次のイベントが親タイトルになる（判定を外すと FAIL を確認）。(b) R-003 のテスト。(c) node を含まない PATH で `link.sh` が exit 0、`skip: node not found` をホストごとに1行、設定ファイル未作成。(d) 設定ファイルが無いまま `--unlink` してもファイルを作らない。(e) SessionStart `source: resume` で `ESC[22t`。(f) R-001 の `test-tests-keep-home.sh`。コミット c1e1619（(b) は d2b3a89、(f) は 8c4130e）。
- R-006 wontfix: `現状維持`（ASK に答えが無く、既存の skills / agents ディレクトリと同じ流儀）。
- R-007 wontfix: `現状維持`（SPEC と README に前提として書かれている）。
- R-008 wontfix: `現状維持`（ASK Q-003 の回答「hook の中で毎回書き直す」に沿う）。
- 検証:
  - `HOME=<tmp> bash test/tooling/test-hook-title.sh` → OK。`test-link.sh` → OK。`test-claude-agents.sh` → OK。`test-hosts-doc.sh` → OK。`test-tests-keep-home.sh` → `OK (3 tests)`。
  - 全 `test/*/test-*.sh`（59本）をそれぞれ空の tmp `HOME` で実行 → 失敗は既存の2件のみ（`test/ichy-mode/test-quota-fallback.sh`: missing python3 で 127、`test/tooling/test-skill-host-drift.sh`: ichy-mode の SKILL.md のホスト固有語）。各 tmp `HOME` 配下に作られたファイルは0。
  - `HOME=<tmp> ./scripts/verify.sh` → 静的検査はすべて OK、テストは既存の `test-quota-fallback.sh` で停止（exit 1）。既存の失敗のため、verify.sh の最後までの完走は未確認。
  - 実行の前後で実ホームの `~/.claude/settings.json`（`{}`）、`~/.cursor/hooks.json`、`~/.claude/hooks/`・`~/.cursor/hooks/`（空）が変わらないことを確認（いずれも前回の実装時のテスト実行の跡で、今回は触っていない）。
- 触ったファイル: hooks/pistack-title.mjs、README.md、README.en.md、.pistack/sessions/2026-12-09-claude-codeのターミナルタイトル-002-SPEC.md、test/tooling/test-hook-title.sh、test/tooling/test-link.sh、test/tooling/test-claude-agents.sh、test/tooling/test-hosts-doc.sh、test/tooling/test-tests-keep-home.sh（新規）。
- 自動化できない残余: レビューの「テスト / UAT」のとおり（実端末・tmux の表示、ホストが `/dev/tty` を開けるか）。Q-007 により手動確認は残さない。
