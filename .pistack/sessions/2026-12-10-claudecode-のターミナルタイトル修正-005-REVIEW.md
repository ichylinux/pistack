---
title: "ClaudeCode のターミナルタイトル修正"
number: 005
date: 2026-12-10
reviewer: "agent"
target: "未コミット変更（hooks/pistack-title.mjs, scripts/hook-config.mjs, README.md, README.en.md, test/tooling/test-hook-title-ancestor.sh, test/tooling/test-hook-config-env.sh, test/tooling/test-link.sh）と 002-SPEC"
scope: "全件。004-REVIEW の R-001〜R-006 の解消確認と、fix で新しく入った問題（回帰を含む）"
severity: { critical: 0, high: 0, medium: 0, low: 2, info: 2 }
status: open
supersedes: ["2026-12-10-claudecode-のターミナルタイトル修正-004-REVIEW.md"]
---

# REVIEW: ClaudeCode のターミナルタイトル修正

## 対象と範囲

- 対象: 004 と同じ。今回の fix が触ったのは test/tooling/test-hook-title-ancestor.sh（e2e）、test/tooling/test-hook-config-env.sh、README.md:129,134、README.en.md:129,134 である。hooks/pistack-title.mjs と scripts/hook-config.mjs は前回から変わっていない。
- 範囲外: なし
- 参照した根拠: 001-ASK（Q-002 が Q-001 を上書き）、004-REVIEW と対応ログ、このマシンでの実測（4テストの実行、`git archive HEAD` の写しでの e2e、strace -f の openat）

## 要約

前回の high（R-001: e2e が祖先の pty を通っていない）と R-003（既存値の上書きの明記）は解消した。e2e は、中間プロセスが `/dev/tty` を開けないことを自分で確かめてから hook を動かす。修正前の hook の写しでは `expected ... in ''` で落ち、修正後は strace で `/dev/tty` の ENXIO のあとに `/dev/pts/4` を `O_WRONLY|O_APPEND|O_NOCTTY` で開くことを確かめた。回帰は無い。残りは low 2件と info 2件で、いずれも前回からの持ち越しである。判定: 採用してよい（任意の改善が残る）。

## 前回指摘の確認（004-REVIEW）

| 前回 | 判定 | 根拠 |
| --- | --- | --- |
| R-001 [high] e2e が /dev/tty から書いていて祖先の経路を通らない | 解消 | test/tooling/test-hook-title-ancestor.sh:132-168。python3 -I の中間プロセスを start_new_session=True、fd 0,1,2 を pty の slave で起動し、:136-141 で `/dev/tty` が開けたら exit 3 にして落とす。`git archive HEAD` の写しで e2e だけ動かすと `expected '\x1b]0;● CC - proj · ichy-review\x07' in ''` / rc=1 で落ちた。修正後は strace -f で node が `/dev/tty` の ENXIO のあと `/dev/pts/4` を `O_WRONLY\|O_NOCTTY\|O_APPEND` で開いた。sh を介さないので bash の O_NOCTTY 無し open の影響を受けない |
| R-002 [low] 実 ps のテストが弱い | 未解消 | 下の R-001 に持ち越す。:109-112 は `Array.isArray` のまま |
| R-003 [low] install が "1" 以外の値を上書きする | 解消 | README.md:134 / README.en.md:134 に「install は既存の値（"0" など）も "1" で上書きし、uninstall で元の値には戻らない」とある。test-hook-config-env.sh:68-73 が "0" -> install -> "1" -> uninstall -> 消える を確かめる（現状維持。ASK Q-002 の「止める」を優先） |
| R-004 [low] SPEC の変更ファイル欄が古い | 未解消 | 下の R-002 に持ち越す |
| R-005 [info] stat と open の2段 | 未解消 | 下の R-003 に持ち越す |
| R-006 [info] pistack を使わないセッションでタイトルが出ない | 未解消 | 下の R-004 に持ち越す |

## 指摘事項

### R-001 [low] テストケース不十分: 実 ps の経路は「配列が返る」しか見ておらず、macOS の CI も無い（004 R-002 の持ち越し）
- 観点: tests
- 分類: 新規（fix と無関係）。今回の fix はこのブロックを変えていない
- 場所: test/tooling/test-hook-title-ancestor.sh:109-112, .github/workflows/verify.yml
- 問題: `ancestorTerminals({ hasProc: false, ps: 実 ps })` は `Array.isArray` でしか見ていない。実 ps の TTY 列（`pts/1`、macOS の `ttys003`、`??`）を読み違えて常に `[]` を返しても通る。CI は ubuntu だけで、macOS（BSD ps、bash 3.2）では動かない。
- 根拠: コードの読解。verify.yml に macos ランナーは無い。
- 修正案: e2e の中間プロセスの形を流用し、中間プロセスが pty を制御端末として持つ形（ps の TTY 列に出る）で、hasProc=false に差し替えた ancestorTerminals を実 ps で呼ぶ。返り値にその pty のパスが入ることを確かめる。可能なら verify.yml に macos-latest の job を足す。任意。
- 確認方法: ttyPathFromPs が常に null を返すように壊すと落ちること。
- 状態: open

### R-002 [low] SPEC の設計方針・実装メモ・AC-001 の文言が実装と合っていない（004 R-004 の持ち越し）
- 観点: consistency
- 分類: 新規（fix と無関係）。SPEC は今回の fix で触られていない
- 場所: .pistack/sessions/2026-12-10-claudecode-のターミナルタイトル修正-002-SPEC.md:56,66,75,92-93
- 問題: 「変更するファイル」（:66）と「変更ファイル」（:92）に scripts/hook-config.mjs、test/tooling/test-hook-config-env.sh、test/tooling/test-link.sh が無い。:93 の「下記の要約を参照」が指す要約は無い。:56 と :75 は「setsid 下」「setsid で」と書くが、実際の e2e は python の start_new_session で、/bin/sh が bash の環境では setsid + sh が制御端末を取り直すため、そのやり方は成り立たない（004 R-001）。
- 根拠: SPEC の該当行と test-hook-title-ancestor.sh:150-153。
- 修正案: 3つのファイルを足し、検証結果は「scripts/verify.sh: all checks passed」と直接書く。:56 と :75 を「端末を開かない中間プロセス（新しいセッション、fd 0,1,2 が pty）」に直す。
- 確認方法: SPEC の変更ファイルが `git status --short`（.pistack/ を除く）と一致すること。
- 状態: open

### R-003 [info] 端末の検査が stat と open の2段で、パスを2回引いている（004 R-005 の持ち越し）
- 観点: security
- 分類: 新規（fix と無関係）
- 場所: hooks/pistack-title.mjs:468-478, 480-497, 513
- 問題: 前回と同じ。devpts と /dev はユーザが差し替えられないので実害は見当たらない。open -> fstat -> 検査 -> write の順にすれば、検査した対象と書く対象が必ず同じになる。
- 根拠: コードの読解。
- 修正案: 任意。前回と同じ。
- 確認方法: 前回と同じ。
- 状態: open

### R-004 [info] env で Claude Code のタイトルを止めると、pistack のスキルを使わないセッションではタイトルが誰にも書かれない（004 R-006 の持ち越し）
- 観点: consistency
- 分類: 新規（fix と無関係）。ASK Q-002 の決定から出る結果で、実装の欠陥ではない
- 場所: README.md:127,129, README.en.md:127,129
- 問題: settings.json の env はすべての Claude Code セッションに効く。一方で hook は pistack のスキルが出ていないセッションでは書かない。README はこの結果を書いていない。
- 根拠: README.md:127 と :129 の組み合わせ。
- 修正案: 任意。README に「pistack のスキルを使わないセッションでは、Claude Code のタイトルも出なくなる」と1文足す。振る舞いは現状維持。
- 確認方法: README の記述。
- 状態: open

## テスト / UAT

- 既存の自動テスト: 十分。test-hook-title-ancestor.sh（unit と、端末を開かない中間プロセスの e2e、端末の無い e2e）、test-hook-config-env.sh、test-hook-title.sh、test-link.sh は今回すべて通った（rc=0）。AC-001 の e2e は修正前の hook で落ちることを確かめた。
- 追加すべき自動テスト: R-001（integration。実 ps で祖先の pty のパスが返る。任意）。
- 自動化できない残余と理由: 実際の Claude Code / Cursor での表示と、env で Claude Code が本当にタイトルを書かなくなるか。macOS の実機での表示。外部の製品と端末エミュレータ、OS に依存する。いずれもユーザが後で確かめる前提。
- 手動で確認する場合の手順: `./scripts/link.sh` のあと Claude Code を起動し `/skill-ichy-mode` を送る -> タイトルが `● CC - <dir> · ichy-mode ...` になり、ツールの実行中も Claude Code のタイトルに戻らない。macOS の Terminal / iTerm2 でも同じ。
- 合格条件: 上のとおり表示されること。

## 良い点

- e2e が前提（制御端末が無いこと）を自分で検査し、崩れたら exit 3 で落ちるので、再び黙って弱いテストになりにくい。
- 修正前の hook で落ちることを fix 側が確かめ、こちらでも再現できた。
- 上書きの挙動を README とテストの両方で固定した。

## 未確認・前提

- macOS の実機（bash 3.2、BSD ps の `tty` 列）では動かしていない。
- settings.json の env が Claude Code のタイトル書き込みを実際に止めるかは確かめていない（実機の ~/.claude/settings.json は書き換えていない）。
- IDE を端末から直接起動し、IDE が端末の fd を持ち続ける場合は、その端末のタイトルを書き換えうる（ASK に判断は無い）。
- scripts/verify.sh の全体と scripts/verify-bash32.sh は動かしていない。個別の4テストだけを動かした。

## 次のアクション

- ブロッカーは無い。R-001〜R-004 はすべて任意または文書の整合で、ichy-fix で R-002（SPEC の文言）だけ直せば足りる。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えず、該当指摘の状態を更新する。 -->
