---
title: "ClaudeCode のターミナルタイトル修正"
number: 003
date: 2026-12-10
reviewer: "agent"
target: "未コミット変更（hooks/pistack-title.mjs, README.md, README.en.md, test/tooling/test-hook-title-ancestor.sh）と 002-SPEC"
scope: "全件。祖先探索の正しさ・打ち切り・遅延、安全性、macOS 代替経路、テストが修正前の実装で落ちるか"
severity: { critical: 0, high: 2, medium: 2, low: 1, info: 1 }
status: superseded
supersedes: []
---

# REVIEW: ClaudeCode のターミナルタイトル修正

## 対象と範囲

- 対象: hooks/pistack-title.mjs（writeTerminal と祖先探索 372-501 行）、README.md:129,133、README.en.md:129,133、scripts/link.sh、scripts/hook-config.mjs、test/tooling/test-hook-title-ancestor.sh（新規）、.pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md
- 範囲外: なし（未コミット変更はすべて本セッションが引用している）
- 参照した根拠: 001-ASK（Q-002 が Q-001 を上書き: CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 で Claude Code 自身のタイトル書き込みを止める）、scripts/hook-config.mjs:21-22（PreToolUse / PostToolUse を全ツールに登録）、.github/workflows/verify.yml、scripts/verify.sh、このマシンでの実測（strace、/proc の祖先鎖、実 ps での呼び出し回数）

## 要約

ASK Q-002（Claude Code 自身のタイトル書き込みを止める）が未実装で、SPEC も撤回済みの Q-001 のままである。 が ENXIO のときに祖先の pty へ書く方針は正しく、修正前の実装で新テストが落ちること（unit と e2e の両方）も確かめた。一方、探索が host の端末で止まらず、GUI セッションの VT（/dev/tty2）や IDE を起動した端末まで候補にするため、README の「IDE では何もしない」が崩れる。さらに「端末が無い」e2e は実際には祖先の端末へ書いている。判定: 要修正。

## 指摘事項

### R-001 [high] ASK Q-002 が未実装: CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 を settings.json の env に入れておらず、SPEC と README も撤回済みの Q-001 のまま
- 観点: consistency / correctness
- 場所: scripts/link.sh:27, scripts/link.sh:120-139（register_hook）, scripts/hook-config.mjs（install / uninstall）, README.md:129, README.en.md:129, .pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md:17,34
- 問題: ASK 001 の Q-002（確度: 確定。Q-001 より優先）では、「止める。止めないと Claude Code にタイトルを横取りされる」と決まり、選択肢2（link.sh などで ~/.claude/settings.json の env に CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 を入れ、README.md:129 も直す）が合意されている。しかし差分にこの設定を入れる処理は無い。SPEC は「やらないこと」に「`CLAUDE_CODE_DISABLE_TERMINAL_TITLE` の設定（ASK 001 Q-001: 現状維持）」と書いたままである。README.md:129 / README.en.md:129 も「設定せず、hook がイベントのたびに書き直す」のままである。このままでは祖先端末へ書けるようになっても、hook と hook のあいだに Claude Code がタイトルを書き戻す。
- 根拠: リポジトリ全体を `CLAUDE_CODE_DISABLE_TERMINAL_TITLE` で grep すると、README.md:129 と README.en.md:129（「設定しない」と書いた行）しか当たらない。scripts/link.sh は claude の hook を `hook-config.mjs install --host claude --file "$claude_settings_file"` で登録するだけで、`env` は触らない。
- 修正案: hook の install 経路（link.sh から呼ぶ hook-config.mjs の `--host claude`）で、settings.json の `env` に `CLAUDE_CODE_DISABLE_TERMINAL_TITLE: "1"` を入れる。既存の `env` の他のキーとファイルの他の設定は保つ。uninstall では、pistack が入れた値だけを外す（ユーザが自分で設定した値と区別できないなら、外さないと決めて README に書く）。Cursor の hooks.json には入れない。SPEC の「やらないこと」と参照根拠を Q-002 に合わせて直し、FR と AC を足す。README.md:129 / README.en.md:129 を「install 時に env へ CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 を入れ、Claude Code 自身はタイトルを書かない」という内容に直す。
- 確認方法: 自動テスト（integration）を足す。一時の settings.json（`env` に他のキーがあるもの、`env` が無いもの、既に "1" があるもの）に対して install を実行し、`env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE === "1"` になること、他のキーが残ること、2回実行しても重複や変化が無いことを確かめる。uninstall は、決めた方針どおりになることを確かめる。`--host cursor` では env を書かないことも確かめる。
- 状態: fixed

### R-002 [high] 祖先探索が host の端末を越えて登り、GUI セッションの VT や IDE を起動した端末へ書く
- 観点: correctness / security
- 場所: hooks/pistack-title.mjs:372-373, hooks/pistack-title.mjs:408-435, hooks/pistack-title.mjs:453-463, README.md:133, README.en.md:133
- 問題: `ancestorTerminals` は最初の端末で止まらず、16 段か pid 1 まで登ってすべての端末を集める。`findAncestorTerminal` は、近いものから順に、所有者が自分の文字デバイスを返す。`TTY_PATH` は Linux の VT（`/dev/ttyN`）も受け付ける。このため、端末を持たないホストから起動された hook でも、遠い祖先の端末が見つかれば書いてしまう。たとえば Cursor IDE の agent hook や VS Code 拡張の Claude Code をデスクトップから起動した場合、xfce4-session → gdm-x-session の `/dev/tty2`（所有者は自分）まで登り、X セッションの VT にエスケープを書く。IDE（AppImage など）を端末から直接起動した場合は、その無関係な端末のタイトルを書き換える。`claude -p` を端末からバックグラウンドで動かしたときも、修正前は何も書かなかったが、今は呼び出し元の端末へ書く。これは README の「端末がどこにも無い（IDE、CI）ときは何もしない」と食い違う。ASK にも SPEC にも、IDE や非対話の経路についての判断は無い。
- 根拠: このマシンの祖先鎖では、`claude`（fd 0,1,2 = /dev/pts/1）の上が bash → alacritty → xfce4-panel → xfce4-session → gdm-x-session（fd 0 = /dev/tty2、`crw--w---- ichy tty 4,2`）だった。`ancestorTerminals` に実 ps を渡す経路（hasProc=false）では `['/dev/pts/1', '/dev/tty2']` が返り、遠い VT も候補に入ることを確かめた。GUI から起動した IDE の鎖には pts が無く、`/dev/tty2` が最初の、しかも検査を通る候補になる。
- 修正案: 現状維持。ASK に答えの無い IDE・非対話の経路は、従来どおり何も書かない。実装の例として次の2つを挙げる。(1) Linux では `/dev/pts/N` だけを候補にする。Linux の VT は OSC 0 のタイトルを扱わないので、失うものは無い。(2) 端末を持つ最初の祖先（制御端末を持つプロセス。/proc は stat の tty_nr が 0 でないもの、ps は tty が `??` / `?` でないもの）で探索を止め、その祖先の fd が指す端末だけを使う。さらに遠い祖先へは登らない。(1) と (2) を合わせても、IDE を端末から直接起動した場合は防げない。この場合も書かないことを求めるなら、fallback を「最初に端末を持つ祖先が host のプロセス（Claude Code なら claude）である」場合に限る。README の「Linux は `/dev/pts/N` / `/dev/ttyN`」も合わせて直す。
- 確認方法: unit で、pts を持たない祖先が続き、その先に `/dev/tty2` を持つ祖先がいる鎖を作り、`findAncestorTerminal` が null を返すことを確かめる。近い祖先に pts/7 があり、さらに遠い祖先に pts/8 があるときは pts/7 だけを候補にし、pts/7 が検査に落ちても pts/8 へは行かないことも確かめる（(2) を採った場合）。
- 状態: fixed

### R-003 [medium] テストケース不十分: 「祖先にも端末が無い」e2e は実際には祖先の端末へ書いており、AC-004 を検証していない
- 観点: tests
- 場所: test/tooling/test-hook-title-ancestor.sh:133-135, test/tooling/test-hook-title-ancestor.sh:78-82
- 問題: `setsid node "$HOOK"` は制御端末を外すだけで、祖先（テストを動かしている bash や、その上の claude や対話シェル）の fd は残る。このため hook は祖先の pty を見つけて書き込み、exit 0 になる。テストは exit 0 しか見ないので、「何も書かない」経路は一度も通っていない。しかも、テストを端末から、あるいはエージェント経由で実行すると、実行者の端末のタイトルが `● CC - proj · ichy-review` に書き換わる。unit にも、R-002 の遠い祖先のケース、ANCESTOR_DEPTH による打ち切り、`seen` による循環の打ち切り、ps の失敗やタイムアウト（空文字や例外）のケースが無い。
- 根拠: 同じ入力を `strace -f -e openat` で実行すると、`openat("/dev/tty") = -1 ENXIO` の直後に `openat("/dev/pts/1", O_WRONLY|O_NOCTTY|O_APPEND) = 17` が出た。/dev/pts/1 は、このレビューを実行している Claude Code の端末である。
- 修正案:
  - 追加する自動テスト（e2e）: 端末の無いケースは、祖先に端末を残さない形で起動する。たとえば python3 から `subprocess.Popen(["setsid", "node", HOOK], stdin=PIPE, stdout=DEVNULL, stderr=DEVNULL, start_new_session=True)` とし、python 自身の fd 0,1,2 も pipe や /dev/null にした別プロセスとして動かす。それでも外側の祖先（テストランナー）は残るので、hook に探索の起点や上限を渡すテスト用 env を設けるか、unit の deps 差し替えで判定する。期待結果は exit 0 で、どの端末にも書かないこと（e2e では、用意した pty に何も届かないことで確かめる）。
  - 追加する自動テスト（unit）: 深さ 17 以上の鎖で 16 段目より先を読まない。`ppid` が自分を指す、または循環する鎖で止まる。`ps` が例外を投げる、または空文字を返すと空配列になる。R-002 の遠い VT・遠い pts のケース。
  - 自動化できない残余: なし（実 Claude Code での表示は SPEC のとおり残余）。
- 確認方法: 修正後に同じ strace で、端末の無いケースが `/dev/pts/*` も `/dev/tty*` も open しないこと。テストを実行しても、実行者の端末のタイトルが変わらないこと。
- 状態: fixed

### R-004 [medium] /proc が無い環境（macOS）で、hook のたびに ps を祖先の段数×2 回起動する。早期終了もキャッシュも無い
- 観点: performance
- 場所: hooks/pistack-title.mjs:408-435, hooks/pistack-title.mjs:385-391, hooks/pistack-title.mjs:446, hooks/pistack-title.mjs:495
- 問題: ps 経路では、1段ごとに `ps -o tty=` と `ps -o ppid=` の2プロセスを起動し、端末が見つかっても pid 1 か 16 段まで登り続ける。hook は scripts/hook-config.mjs:21-22 で PreToolUse / PostToolUse の全ツールに登録されているので、ツール呼び出しのたびに2回走り、PreToolUse はツールの実行を待たせる。NFR-003 の 500ms は1回の ps の上限でしかなく、最悪では 32×500ms になる。
- 根拠: Linux 上で実 ps を使い hasProc=false で探索すると、ps を 20 回起動し 332ms かかった。macOS の ps は setuid で、Linux より起動が遅い。
- 修正案: (1) 検査を通る最初の端末が見つかったら探索を止める（R-002 の (2) と合わせる）。(2) 1段につき `ps -o ppid=,tty= -p <pid>` の1回にするか、`ps -A -o pid=,ppid=,tty=` を1回だけ実行し、表から辿る。(3) 見つけた端末のパスをセッションの状態ファイルに保存し、次のイベントでは文字デバイスと所有者を確かめ直すだけにする。
- 確認方法: unit で ps の呼び出し回数を数え、祖先 N 段・端末が k 段目のとき、呼び出しが1回（または k 回以下）であること。
- 状態: fixed

### R-005 [low] テストケース不十分: macOS の代替経路（ps）が実 ps で一度も動かない
- 観点: tests
- 場所: test/tooling/test-hook-title-ancestor.sh:45-58, test/tooling/test-hook-title-ancestor.sh:85-88, .github/workflows/verify.yml
- 問題: ps 経路は、出力を模した unit だけで確かめている。e2e は /proc を前提にしており、CI は ubuntu だけで動く。そのため、実際の macOS で `ps -o tty= -p` が返す値（`??`、`ttys003`、桁揃えの空白）や、`ps` が PATH に無いときの挙動を、自動テストでは見ていない。
- 根拠: e2e の前提条件は `[[ ! -r /proc/self/stat ]]` で、/proc が無ければ skip する。verify.yml に macos ランナーは無い。
- 修正案: 追加する自動テスト（integration）として、`systemDeps()` の ps を使い、hasProc だけを false に差し替えて `ancestorTerminals` を実行し、pty を持つ祖先のパスが返ることを確かめる（Linux でも procps の ps で動く）。可能なら verify.yml に macos-latest の job を足し、このテストを動かす。自動化できない残余は、macOS の実 Claude Code での表示だけである。
- 確認方法: macos-latest の job で、test-hook-title-ancestor.sh が unit だけでなく ps 経路の integration も通ること。
- 状態: open

### R-006 [info] 端末の検査が stat と open の2段で、パスを2回引いている
- 観点: security
- 場所: hooks/pistack-title.mjs:453-463, hooks/pistack-title.mjs:497
- 問題: 所有者の検査を `statSync(path)` で行い、その後に同じパスを open している。devpts と /dev はユーザが差し替えられないうえ、他人の pty は権限（`crw--w----`）で open できないので、実害は見当たらない。それでも、open してから `fstatSync(fd)` で検査し、失敗したら閉じる形にすれば、検査した対象と書く対象が必ず同じになり、システムコールも1回減る。
- 根拠: コードの読解。
- 修正案: 任意。`writeTo` の中で open → fstat → `isOwnTerminal` → write の順にする。
- 確認方法: unit で fstat を差し替え、検査に落ちたら write しないこと。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 部分的。修正前の実装（HEAD の hooks/pistack-title.mjs）で新テストを動かすと、unit は `ancestorTerminals is not a function` で、e2e は「title did not reach the ancestor terminal」で落ちる。e2e だけを取り出しても落ちることを確かめた。修正後は test-hook-title-ancestor.sh（約 0.3 秒）と test-hook-title.sh の両方が通る。
- 追加すべき自動テスト: R-001（install で settings.json の env に CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 が入る、冪等、他のキーを保つ）、R-003（端末の無い経路、深さと循環の打ち切り、ps の失敗）、R-002（遠い VT・遠い pts を選ばない）、R-004（ps の呼び出し回数）、R-005（実 ps での integration）。
- 自動化できない残余と理由: 実際の Claude Code / Cursor IDE での表示。端末エミュレータと GUI セッションに依存する。
- 手動で確認する場合の手順: Claude Code で `/skill-ichy-mode` を送る → タイトルが `● CC - <dir> · ichy-mode ...` になる。デスクトップから起動した Cursor IDE で agent を動かす → どの端末のタイトルも変わらない。
- 合格条件: 上の2つを満たすこと。

## 良い点

- `/proc/<pid>/stat` の comm に `)` や空白があっても、最後の `)` の後ろを読んで親を正しく取っている（hooks/pistack-title.mjs:383-391）。
- `PISTACK_TITLE_TTY` を最優先にし、`/dev/tty` を先に試す順序で、既存の経路を変えていない。O_NOCTTY も付けている。
- `seen`、16 段の上限、pid>1 の3つで、ループは必ず止まる。
- 探索を deps の差し替えで試験できる形に切り出している。

## 未確認・前提

- macOS の実機（bash 3.2 と BSD ps）では動かしていない。
- scripts/verify-bash32.sh（docker 上の Alpine / BusyBox）では動かしていない。BusyBox の ps は `-p` を持たないことがあるが、コンテナには /proc があるので ps 経路は通らない、という前提で見た。
- Cursor IDE の hook の実際の祖先鎖は確かめていない。R-002 は、このマシンの GUI セッションの祖先鎖と実 ps の結果から推した。

## 次のアクション

- ichy-fix で R-001 から R-004 に対応し、R-001 / R-003 / R-005 のテストを足す。SPEC を Q-002 に合わせて改める。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

### 2026-12-10 ichy-fix（R-001〜R-004）

判断: ASK 001 の Q-002（Q-001 より優先）。

- R-001 fixed: scripts/hook-config.mjs の claude install が settings.json の `env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE` を "1" にする（他のキーは保持、再実行で不変、cursor は触らない）。uninstall / `link.sh --unlink` は値が "1" のときだけ外し、空の env は消す（登録解除と対称。自分で入れた "1" も外れる旨を README に明記）。SPEC の「やらないこと」・FR-006・AC-006・AC-007 と README.md / README.en.md の129行目付近を Q-002 に合わせて修正。テスト: test/tooling/test-hook-config-env.sh（新規）、test/tooling/test-link.sh に確認を追加。
- R-002 fixed: hooks/pistack-title.mjs の ancestorTerminals を、端末を持つ最初のプロセスで止める形に変更。対象は /dev/pts/N と /dev/ttysNNN のみで、Linux の VT（/dev/ttyN）は除外。近い端末が検査に落ちても遠い祖先へは行かない。README の記述も修正。テスト: 遠い VT、遠い pts、深さ16段の境界（16段目は見つかり17段目は見つからない）の unit。
- R-003 fixed: 端末の無い e2e を、二重 fork + setsid で init の子にし fd を /dev/null にした hook に変更（祖先の端末へ書かない）。unit に循環・自己親・深さ・ps の例外/空出力/不正出力を追加。`strace -f -e trace=openat` で、この経路の hook は /dev/tty の ENXIO のあと /dev/pts/* を open しないことを確認。
- R-004 fixed: /proc が無い経路は `ps -A -o pid=,ppid=,tty=` を1回だけ起動して表から辿る。unit で呼び出し回数 1 を確認。見つけた端末のキャッシュは入れていない（1回の ps と最初の端末での停止で足りるため）。
- R-005 / R-006: 今回の範囲外のため open のまま。ただし R-005 の一部（実 ps で hasProc=false の探索が例外なく配列を返す）は unit に入れた。macOS の CI job は未追加。
- 検証: `bash test/tooling/test-hook-title-ancestor.sh` OK、`bash test/tooling/test-hook-config-env.sh` OK、`./scripts/verify.sh` は all checks passed（test-link.sh、test-hook-title.sh を含む全テスト OK）。未確認: 実機 macOS（bash 3.2、BSD ps）、実 Claude Code / Cursor IDE での表示。実機の ~/.claude/settings.json は書き換えていない（一時ファイルのみ）。
- 触ったファイル: hooks/pistack-title.mjs、scripts/hook-config.mjs、README.md、README.en.md、test/tooling/test-hook-title-ancestor.sh、test/tooling/test-hook-config-env.sh、test/tooling/test-link.sh、.pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md

