---
title: "ClaudeCode のターミナルタイトル修正"
slug: "claudecode-のターミナルタイトル修正"
number: 002
date: 2026-12-10
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: ClaudeCode のターミナルタイトル修正

## 1. 目的と背景

- 解決する問題: Claude Code で pistack スキルを実行しても、ターミナルのタイトルが変わらない。hook は動き状態ファイルも正しいが、hook プロセスに制御端末が無く、`/dev/tty` の open が ENXIO で失敗して何も書かれない。
- なぜ今か: 不具合の修正。pi と同じタイトルが Claude Code で出ない。
- 参照した根拠: hooks/pistack-title.mjs の writeTerminal、README.md の Claude Code / Cursor 節、ASK 001（Q-002 が Q-001 を上書き）

## 2. ユーザーとユースケース

- 主な利用者: Claude Code / Cursor で pistack スキルを使う人
- 代表的なユースケース:
  1. Claude Code で `/skill-ichy-mode` を送ると、端末のタイトルが `● CC - <dir> · ichy-mode ...` になる。

## 3. スコープ

### やること

- `/dev/tty` を開けないとき、祖先プロセスの端末デバイスへ書く。
- link.sh（hook-config.mjs の claude install）で、~/.claude/settings.json の `env` に `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` を入れる。uninstall / --unlink は値が "1" のときだけ外す（ASK 001 Q-002）。
- README.md / README.en.md の該当記述を直す。

### やらないこと

- Cursor の hooks.json への env の追加。タイトルの書式・状態管理の変更。
- 端末を持つ最初の祖先より遠い祖先への探索。Linux の VT（/dev/ttyN）への書き込み。

## 4. 要件

### 機能要件

- [x] FR-001: `PISTACK_TITLE_TTY` があれば、今までどおりそれだけに書く（最優先）。
- [x] FR-002: 無ければ `/dev/tty` を試し、開けたらそこへ書く（今までどおり）。
- [x] FR-003: `/dev/tty` を開けないとき、自分と祖先（最大16段）の端末を探す。Linux は `/proc/<pid>/fd/0,1,2` の readlink が `/dev/pts/N`、/proc が無ければ `ps -A -o pid=,ppid=,tty=` を1回だけ実行して `/dev/ttysNNN`。端末を持つ最初のプロセスで探索を止め、その端末のうち最初の検査通過先へ書く。
- [x] FR-004: 書き込み先は文字デバイスで、所有者が自分のものだけ。端末を開くとき O_NOCTTY を付ける。
- [x] FR-005: どこにも端末が無ければ何もせず exit 0。stdout には何も書かない。
- [x] FR-006: claude の install は settings.json の `env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE` を "1" にする。他の env キーと設定は残し、再実行で変化しない。uninstall は値が "1" のときだけ外し、空になった env は消す。cursor は触らない。

### 非機能要件

- [x] NFR-001: Cursor の hook でも既存の挙動を壊さない（既存テストが通る）。
- [x] NFR-002: `ps` の起動は 500ms で打ち切り、失敗しても hook を止めない。

## 5. 受け入れ基準

- [x] AC-001: 制御端末の無い hook（setsid 下）で、祖先の pty にタイトル OSC 0 が届く。
- [x] AC-002: 祖先の探索は、`/proc` 版で comm に空白と `)` があっても親をたどり、`ps` 版（/proc 無し）で `ttys003` を `/dev/ttys003` にし、端末の無い fd・`/dev` 外・`/dev/null` は拾わない。
- [x] AC-003: 文字デバイスでない、または所有者が自分でない候補は選ばず、次の候補を選ぶ。全て不適格なら null。
- [x] AC-004: 祖先にも端末が無いとき、hook は exit 0 で終わる。
- [x] AC-005: 既存の test-hook-title.sh（`PISTACK_TITLE_TTY` 経由）が全て通る。
- [x] AC-006: install で env が入り、他のキーが残り、2回目で変わらない。uninstall で外れる。cursor は env を書かない（test-hook-config-env.sh、test-link.sh）。
- [x] AC-007: 遠い祖先の VT・pts は選ばず、近い端末が検査に落ちても遠い端末へは行かない。深さ16段・循環で止まり、ps は1回だけ起動する。

## 6. 設計方針

- 変更するファイル / モジュール: hooks/pistack-title.mjs、README.md、README.en.md、test/tooling/test-hook-title-ancestor.sh（新規）
- 既存パターンとの整合: 状態ファイルや書式は触らず、writeTerminal の書き込み先の決め方だけを変える。探索は関数を export し、/proc と ps を差し替えて試験する。
- データ・API・権限: 書き込み先は自分の文字デバイスだけ。
- 代替案と却下理由: /proc/<pid>/stat の tty_nr から求める案は、デバイス番号から /dev のパスへの対応が要るため fd の readlink を採った。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | e2e | python3 の pty と setsid で、制御端末の無い hook を動かす | 祖先の pty にタイトルが届く |
| AC-002 | unit | 差し替えた /proc と ps で探索 | 上記のとおり |
| AC-003 | unit | stat を差し替えて所有者・種別を変える | 不適格は飛ばす |
| AC-004 | e2e | 二重 fork で init の子にし fd を /dev/null にした hook | exit 0（どの端末にも開かない） |
| AC-005 | integration | test-hook-title.sh | OK |
| AC-006 | integration | 一時の settings.json に install / uninstall | 上記のとおり |
| AC-007 | unit | 差し替えた /proc と ps、実 ps | 上記のとおり |

- 自動化できない残余と理由: 実際の Claude Code での表示。実端末に依存するため。
- 手動で確認する場合の操作と合格条件: Claude Code で `/skill-ichy-mode` を送り、タイトルが変わる。

## 8. 未解決の質問

- なし

## 9. 実装メモ

- 変更ファイル: hooks/pistack-title.mjs、README.md、README.en.md、test/tooling/test-hook-title-ancestor.sh
- 検証コマンドと結果: test-hook-title-ancestor.sh OK、test-hook-title.sh OK、scripts/verify.sh は下記の要約を参照
- 残課題: 実機の Claude Code での目視は未確認。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-10 | 002 | 初版 |
| 2026-12-10 | 002 | レビュー 003 の対応: Q-002（env で止める）、探索を最初の端末で止める |
