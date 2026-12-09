---
title: "ClaudeCode のターミナルタイトル修正"
number: 004
date: 2026-12-10
reviewer: "agent"
target: "未コミット変更（hooks/pistack-title.mjs, scripts/hook-config.mjs, README.md, README.en.md, test/tooling/test-hook-title-ancestor.sh, test/tooling/test-hook-config-env.sh, test/tooling/test-link.sh）と 002-SPEC"
scope: "全件。003-REVIEW の R-001〜R-006 の解消確認と、fix で新しく入った問題（回帰を含む）"
severity: { critical: 0, high: 1, medium: 0, low: 3, info: 2 }
status: superseded
supersedes: ["2026-12-10-claudecode-のターミナルタイトル修正-003-REVIEW.md"]
---

# REVIEW: ClaudeCode のターミナルタイトル修正

## 対象と範囲

- 対象: hooks/pistack-title.mjs:369-516（祖先探索と writeTerminal）、scripts/hook-config.mjs:11-13,104-120,167-176（env の install / uninstall）、README.md:129,133-134、README.en.md:129,133-134、test/tooling/test-hook-title-ancestor.sh、test/tooling/test-hook-config-env.sh（新規）、test/tooling/test-link.sh:123-124,143、.pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md
- 範囲外: なし（未コミット変更はすべて本セッションが引用している）
- 参照した根拠: 001-ASK（Q-002 が Q-001 を上書き）、003-REVIEW と対応ログ、このマシンでの実測（strace -f の openat / readlink / write、`git archive HEAD` で作った修正前のリポジトリの写しでの e2e 実行、実 ps と実 /proc での ancestorTerminals）

## 要約

前回の R-001〜R-004 は解消した。env の install / uninstall、最初の端末での停止、VT の除外、ps の1回化、端末の無い e2e は、いずれもコードとテストで確かめた。ただし、AC-001 の e2e（祖先の pty へ届く）は、/bin/sh が bash の環境では sh が pty を制御端末として取り直す。そのため hook は `/dev/tty` から書いており、修正前の hook でも通る（strace と修正前の写しで確かめた）。中心の経路に e2e が無い。判定: 要修正。

## 前回指摘の確認（003-REVIEW）

| 前回 | 判定 | 根拠 |
| --- | --- | --- |
| R-001 [high] Q-002 未実装 | 解消 | scripts/hook-config.mjs:111-120,170-175 で claude の install が `env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE = "1"` にし、uninstall は値が "1" のときだけ外す。cursor の経路は env を触らない（:177-179）。SPEC:24,34,48 と README.md:129,134 / README.en.md:129,134 は Q-002 に合っている。test-hook-config-env.sh（他のキーの保持、2回目で不変、env 無し、ファイル無し、既に "1"、"0" を外さない、cursor）と test-link.sh:123-124,143 は通った |
| R-002 [high] 祖先探索が host の端末を越える | 解消 | hooks/pistack-title.mjs:375 で対象を `/dev/pts/N` と `/dev/ttysNNN` に絞り、:446 で端末を持つ最初のプロセスで返す。unit の test-hook-title-ancestor.sh:63-78 で、遠い VT と遠い pts を選ばないことを確かめている。IDE を端末から直接起動した場合は、前回の修正案でも条件付きの扱いだったので、指摘にしない（「未確認・前提」） |
| R-003 [medium] 端末の無い e2e が祖先へ書く | 解消 | test-hook-title-ancestor.sh:163-187 は二重 fork と setsid で init の子にし、fd を /dev/null にしている。strace では、この hook は `/dev/tty` の ENXIO のあとに `/proc/<pid>/fd/*` を読むだけで、`/dev/pts/*` を open しない。深さ・循環・自己親・ps の失敗の unit も :57-61,80-86 にある |
| R-004 [medium] ps を段数×2 回起動する | 解消 | hooks/pistack-title.mjs:416-422 で `ps -A -o pid=,ppid=,tty=` を1回だけ起動する。unit の :55 で呼び出し回数 1 を確かめている |
| R-005 [low] 実 ps で ps 経路が動かない | 未解消 | 下の R-002 に持ち越す |
| R-006 [info] stat と open の2段 | 未解消 | 下の R-005 に持ち越す |

## 指摘事項

### R-001 [high] テストケース不十分: AC-001 の e2e は /dev/tty から書いて通っており、祖先の端末へ書く経路を一度も通っていない（修正前の hook でも通る）
- 観点: tests
- 分類: 新規（fix と無関係）。この e2e ブロック（test/tooling/test-hook-title-ancestor.sh:127-161）は今回の fix で変わっていない（対応ログで変えたのは端末の無い e2e だけ）。前回のレビューで見落とした
- 場所: test/tooling/test-hook-title-ancestor.sh:136-140, .pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md:56,75
- 問題: `setsid sh -c '... | node "$HOOK" ...'` では sh がセッションリーダーになり、fd 0,1,2 に pty の slave を持つ。このマシンの /bin/sh は bash で、起動時に `/dev/pts/N` を O_NOCTTY 無しで開く。セッションリーダーが制御端末を持たずに端末を開くと、Linux ではそれが制御端末になる。そのため子の node は `/dev/tty` を開けてしまい、writeTerminal の祖先の分岐（hooks/pistack-title.mjs:507-515）に入らない。AC-001 は「制御端末の無い hook で、祖先の pty に届く」ことを求めるが、この e2e はそれを検証しておらず、SPEC の `[x]` には根拠が無い。テスト冒頭のコメント（:4,136-137）も実際と食い違う。unit は ancestorTerminals / findAncestorTerminal を見ているが、writeTerminal からの呼び出し、O_NOCTTY 付きの open、実際の書き込みは、どの自動テストも通っていない。
- 根拠: `strace -f -e trace=openat,readlink,write bash test/tooling/test-hook-title-ancestor.sh` で、sh（pid 4182413）が `readlink("/proc/self/fd/0") = "/dev/pts/4"` のあと `openat("/dev/pts/4", O_RDWR|O_NONBLOCK) = 3` を実行した。続いて node（4182415）が `openat("/dev/tty", O_WRONLY|O_CREAT|O_APPEND) = 17` に成功し、そこへタイトルを書いた。祖先の fd を readlink する呼び出しは無かった。`git archive HEAD` で作った修正前のリポジトリの写しの hook で同じ e2e ブロックを動かすと、`E2E-PASS` になった（修正前の hook でも通る）。`ls -l /bin/sh` は `-> bash`。
- 修正案: 中間のプロセスに、端末を開かないものを使う。たとえば e2e で、python から `subprocess.Popen([sys.executable, "-I", "-c", MID, HOOK, payload], stdin=slave, stdout=slave, stderr=slave, start_new_session=True)` とする。MID は、まず `os.open("/dev/tty")` が失敗することを確かめ（成功したら前提違反で exit 3）、そのあと `subprocess.run(["node", HOOK], input=payload, stdout=DEVNULL, stderr=DEVNULL)` を実行する。これで、端末は祖先の fd 0,1,2 にだけあり、制御端末はどこにも無い状態を作れる。テストのコメントもこれに合わせる。
- 確認方法: 上の形の e2e を、このマシンで修正前と修正後の hook に対して試した。修正前（`git archive HEAD` の写し）は `rc 0 NO TITLE`、修正後は `rc 0 title` になり、区別できた。採った形で、(1) 修正前の hook で落ちること、(2) strace で node が `/dev/tty` の ENXIO のあとに `/dev/pts/N` を `O_WRONLY|O_APPEND|O_NOCTTY` で開くこと、の2点を確かめる。
- 状態: fixed

### R-002 [low] テストケース不十分: ps 経路の実 ps でのテストが「配列が返る」しか見ておらず、macOS の CI も無い（003 R-005 の持ち越し）
- 観点: tests
- 分類: 新規（fix と無関係）。003 R-005 の未対応分である。fix は実 ps の呼び出しを unit に足したが、期待結果は弱いままである
- 場所: test/tooling/test-hook-title-ancestor.sh:109-112, .github/workflows/verify.yml
- 問題: `ancestorTerminals({ pid: process.pid, hasProc: false, ps: 実 ps })` の結果は `Array.isArray` でしか見ていない。そのため、実 ps の TTY 列（`pts/1`、macOS の `ttys003`、`??`）を読み違えて常に `[]` を返しても通る。CI は ubuntu だけで、macOS（BSD ps、bash 3.2）では一度も動かない。
- 根拠: このマシンで同じ呼び出しを `/dev/null` を stdin にして実行すると `['/dev/pts/1']` が返った。実 ps でも中身を確かめられる。verify.yml に macos ランナーは無い。
- 修正案: R-001 の e2e と同じ「祖先の fd に pty を持たせた」形で、hasProc=false に差し替えた ancestorTerminals を実 ps で呼ぶ。返り値に、その pty のパスが入ることを確かめる（ps の TTY は制御端末なので、中間のプロセスは pty を制御端末として持つ形にする）。可能なら verify.yml に macos-latest の job を足し、test-hook-title-ancestor.sh を動かす。
- 確認方法: Linux の procps でこのテストが通り、TTY 列の解釈を壊すと（例: ttyPathFromPs が常に null を返す）落ちること。macOS の job があれば、そこでも通ること。
- 状態: open

### R-003 [low] install がユーザの既存値（"1" 以外）を "1" で上書きし、uninstall では元の値に戻らず消える
- 観点: edge-cases
- 分類: 新規（fix と無関係）。原因の addClaudeEnv / removeClaudeEnv（scripts/hook-config.mjs:111-120）は fix で入ったが、ASK Q-002 は「止める」とだけ決めており、既存値の扱いが欠陥かどうかは決まっていない。迷うので新規にした
- 場所: scripts/hook-config.mjs:111-120, README.md:134, README.en.md:134, test/tooling/test-hook-config-env.sh:62-66
- 問題: settings.json に `"CLAUDE_CODE_DISABLE_TERMINAL_TITLE": "0"`（あるいは別の値）があると、install は何も言わずに "1" にする。uninstall はそれを消すだけなので、ユーザが入れていた値は失われる。README は「自分で入れた "1" も外れる」とだけ書き、"1" 以外の値を上書きすることは書いていない。テストは "0" に uninstall だけをかけるケースで、install から uninstall までの往復を見ていない。
- 根拠: コードの読解。addClaudeEnv は値を見ずに代入し、removeClaudeEnv は値が "1" のときに delete する。
- 修正案: 現状維持でもよい（ASK の「止める」を優先し、上書きは仕様とする）。その場合は README.md:134 / README.en.md:134 に「install は既存の値を "1" で上書きし、uninstall で元の値には戻らない」と書く。元の値を残したいなら、既存の値が "1" 以外のときは上書きせず警告を stderr に出す、という形もある。ただしこれは ASK に答えの無い振る舞いなので、選ぶなら ASK に足す。
- 確認方法: 現状維持なら、README の記述と、test-hook-config-env.sh に「"0" → install → "1"」の期待結果があること。
- 状態: fixed

### R-004 [low] SPEC の設計方針と実装メモが今回の変更ファイルを含まず、実装メモは無い節を参照している
- 観点: consistency
- 分類: 新規（fix と無関係）。fix は SPEC の FR / AC と変更履歴を更新したが、:66 と :92-93 は初版のままである
- 場所: .pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md:66, .pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md:92-93
- 問題: 「変更するファイル」と「変更ファイル」に、scripts/hook-config.mjs、test/tooling/test-hook-config-env.sh、test/tooling/test-link.sh が無い。実装メモの「scripts/verify.sh は下記の要約を参照」が指す要約は、SPEC のどこにも無い。
- 根拠: SPEC の該当行。対応ログには、verify.sh が all checks passed だったと書かれている。
- 修正案: 両方の行に3つのファイルを足し、検証結果は「scripts/verify.sh: all checks passed」と直接書く。
- 確認方法: SPEC の「変更ファイル」と `git status --short` の変更ファイル（.pistack/ を除く）が一致すること。
- 状態: open

### R-005 [info] 端末の検査が stat と open の2段で、パスを2回引いている（003 R-006 の持ち越し）
- 観点: security
- 分類: 新規（fix と無関係）。003 R-006 の未対応分である
- 場所: hooks/pistack-title.mjs:468-478, hooks/pistack-title.mjs:480-497, hooks/pistack-title.mjs:513
- 問題: 前回と同じ。devpts と /dev はユーザが差し替えられないので実害は見当たらないが、open → fstat → 検査 → write の順にすれば、検査した対象と書く対象が必ず同じになる。
- 根拠: コードの読解。
- 修正案: 任意。前回と同じ。
- 確認方法: 前回と同じ。
- 状態: open

### R-006 [info] env で Claude Code のタイトルを止めると、pistack のスキルを使わないセッションではタイトルが誰にも書かれない
- 観点: consistency
- 分類: 新規（fix と無関係）。ASK Q-002 の決定から出る結果で、実装の欠陥ではない
- 場所: README.md:127,129, README.en.md:127,129
- 問題: settings.json の env はすべての Claude Code セッションに効く。一方で hook は「pistack のスキルがまだ出ていないセッションではタイトルを書かない」（README.md:127）。このため、pistack を使わないセッションでは、Claude Code 自身のタイトルも hook のタイトルも出ず、端末には直前のタイトルが残る。README はこの結果を書いていない。
- 根拠: README.md:127 と :129 の組み合わせ。
- 修正案: 任意。README.md:129 / README.en.md:129 に「pistack のスキルを使わないセッションでは、Claude Code のタイトルも出なくなる」と1文足す。振る舞いは現状維持。
- 確認方法: README の記述。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 部分的。test-hook-title-ancestor.sh（約 0.3 秒）、test-hook-config-env.sh、test-hook-title.sh、test-link.sh はこのマシンで通った。探索の unit（/proc 版、ps 版、深さ、循環、VT、遠い pts、検査）と env の integration は足りている。足りないのは、祖先の pty へ実際に書く e2e（R-001）と、実 ps での中身の確認（R-002）である。
- 追加すべき自動テスト: R-001（e2e。端末を開かない中間プロセスで、制御端末の無い hook が祖先の pty へ書く。修正前の hook で落ちる）、R-002（integration。実 ps で hasProc=false のとき、祖先の pty のパスが返る）、R-003（integration。"0" → install → "1" の期待結果。現状維持を採る場合）。
- 自動化できない残余と理由: 実際の Claude Code / Cursor での表示と、settings.json の env で Claude Code が本当にタイトルを書かなくなるか。外部の製品と端末エミュレータに依存する。macOS の実機での表示は、CI に macOS の job が無い限り残る。
- 手動で確認する場合の手順: `./scripts/link.sh` のあと Claude Code を起動し、`/skill-ichy-mode` を送る → タイトルが `● CC - <dir> · ichy-mode ...` になり、ツールの実行中も Claude Code のタイトルに戻らない。macOS の Terminal / iTerm2 でも同じ。Cursor の agent CLI でも、タイトルが `● ... · <skill>` になる。
- 合格条件: 上の3つを満たすこと。

## 良い点

- 前回の指摘に、修正案のうちいちばん狭い形で応えている。端末を持つ最初のプロセスで止め、擬似端末だけを対象にしている（hooks/pistack-title.mjs:375,446）。
- ps 経路を1回の `ps -A` と表の辿りにし、表の循環も `seen` で止まる（:416-422,437-444）。
- env の install / uninstall は `JSON.stringify` の前後比較で冪等になり、cursor の経路と分かれている（scripts/hook-config.mjs:167-179）。test-hook-config-env.sh の境界ケース（env 無し、ファイル無し、既に "1"、"0"）が揃っている。
- 端末の無い e2e は、二重 fork と fd の付け替えで、テストを動かす端末を汚さない形になった（strace で確かめた）。

## 未確認・前提

- macOS の実機（bash 3.2、BSD ps の `tty` 列）では動かしていない。依頼のとおり、実機での表示はユーザが後で確かめる。
- settings.json の `env` に入れた CLAUDE_CODE_DISABLE_TERMINAL_TITLE が、Claude Code のタイトル書き込みを実際に止めるかは確かめていない（実機の ~/.claude/settings.json は書き換えていない）。
- IDE（Cursor など）を端末から直接起動し、IDE が端末の fd を持ち続ける場合は、その端末のタイトルを書き換えうる。前回の R-002 で条件付きとされた残りで、ASK に判断は無い。Cursor IDE の hook の実際の祖先鎖は確かめていない。
- Linux の VT（/dev/ttyN）を持つプロセスは「端末を持つ」と数えず、その上へ登り続ける。VT の上に pty を持つ祖先がいる鎖（pty から openvt で起動したなど）は確かめていない。
- scripts/verify-bash32.sh（docker 上の Alpine / BusyBox）と scripts/verify.sh の全体は、このレビューでは動かしていない。個別の4テストだけを動かした。

## 次のアクション

- ichy-fix で R-001 に対応する（e2e を、端末を開かない中間プロセスに変え、修正前の hook で落ちることを確かめる）。R-002〜R-004 も合わせて直すとよい。R-005 / R-006 は任意。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-10 ichy-fix（R-001, R-003）

- R-001: fixed。test/tooling/test-hook-title-ancestor.sh の e2e を、端末を開かない中間プロセス（python3 -I -c、start_new_session=True、fd 0,1,2 が pty の slave）に変えた。中間は先に /dev/tty を開いて失敗することを確かめ（開けたら exit 3 で前提違反として落ちる）、そのあと node で hook を実行する。コメントも実際に合わせた。
  - 修正後の hook: `bash test/tooling/test-hook-title-ancestor.sh` -> OK。`strace -f -e trace=openat` で hook の node が `/dev/tty` の ENXIO のあと `/dev/pts/4` を `O_WRONLY|O_APPEND|O_NOCTTY` で開くことを確認。
  - 修正前の hook（`git archive HEAD` の写し。unit は修正前に export が無いので e2e 部分だけ）: `expected '\x1b]0;● CC - proj · ichy-review\x07' in ''` / `FAIL: e2e: title did not reach the ancestor terminal`、rc=1。落ちることを確認した。
- R-003: fixed（現状維持。上書きは仕様で、ASK Q-002 の「止める」を優先）。README.md / README.en.md の該当行に「install は既存の値を "1" で上書きし、uninstall で元の値には戻らない」と追記。test-hook-config-env.sh に「"0" -> install -> "1" -> uninstall -> 消える」を追加。`bash test/tooling/test-hook-config-env.sh` -> OK。
- 検証: `./scripts/verify.sh` -> `verify: all checks passed`（rc=0）。1回目は test-session-claim.sh が負荷由来で一度落ちたが（`inherited poll ignored the failed probe`）、単体で2回 OK、verify 全体の再実行も通った（本変更とは無関係の flake）。2回目は私の追加テストの期待値（env 自体が消える）の書き方の誤りで落ち、直して通した。
- 触ったファイル: test/tooling/test-hook-title-ancestor.sh, test/tooling/test-hook-config-env.sh, README.md, README.en.md
- 未対応（open のまま）: R-002, R-004, R-005, R-006。未確認: macOS 実機、実機の settings.json。
