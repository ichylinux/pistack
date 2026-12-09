---
title: "Claude Codeのターミナルタイトル"
slug: "claude-codeのターミナルタイトル"
number: 001
date: 2026-12-08
interviewer: "agent"
status: done
---

# ASK: Claude Codeのターミナルタイトル

## 目的

- 明らかにしたいこと: Claude Code ホストで実行中にも、pi の `extensions/pistack-title.ts` 相当のターミナルタイトル（実行中のスキル名・モデル・状態）を出すための未決事項。
- 回答の使い道: SPEC（あとで同じタイトルで `実装して` / `仕様だけ先に` を依頼したとき、序盤ゲートをこの ASK から続ける）
- 位置づけ: タスクメモ（2026-12-08 時点では質問していない。ユーザ指示「書き留めるだけ」）。

## 前提

- 既知の事実:
  - pi では `extensions/pistack-title.ts` が `● / ✓ π - <dir> · <skill> <provider>/<model> <effort>` を出す。子の実行中は dispatch の状態ファイル経由（docs/adr/title.md ADR-003〜006）。終了時は CSI 22 t / 23 t でタイトルを戻す（RETRO「pi終了時のタイトル復元」）。
  - Claude Code は既定で会話内容からタイトルを自動で書き換える。`CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` で止められる。
  - Claude Code には pi の拡張 API に当たるものが無い。候補は hooks（UserPromptSubmit / PreToolUse / Stop など）から `/dev/tty` へ OSC 0 を書く方法、または status line。
- 参照した根拠: `extensions/pistack-title.ts`、`docs/adr/title.md`、`.pistack/retrospecives/2026-12-05-pi終了時のタイトル復元-RETRO.md`、README.md:93-94

## 質問と回答

<!--
1問1ブロック。ID は Q-001 から連番。回答はユーザの言葉を意味を変えずに書き、
推測で補わない。確度は 確定 / 暫定 / 未回答 のいずれか。
1問答えるごとに追記する（まとめて後で書かない）。
-->

### Q-001 表示内容: タイトルの形式と接頭辞をどうするか

- なぜ聞くか: pi の π に当たる接頭辞と形式を決める
- 選択肢: 1. pi と同形式+✻ / 2. pi と同形式+CC / 3. 接頭辞なし / 4. 状態とスキル名だけ
- 回答: pi と同じ形式で、π の代わりに CC を付ける（● / ✓ CC - <dir> · <skill> <provider>/<model> <effort>）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 実装手段: hooks から /dev/tty に書くか、status line で代替するか、両方か

- なぜ聞くか: Claude Code には pi の拡張 API が無い
- 選択肢: 1. hooks から /dev/tty / 2. status line / 3. 両方
- 回答: hooks から /dev/tty にタイトル（OSC）を書く
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-003 Claude Code の自動タイトル: CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 をどこで設定するか

- なぜ聞くか: 自動タイトルが hook のタイトルを上書きする
- 選択肢: 1. link.sh が settings.json の env に書く / 2. README で手動 / 3. 設定せず hook で毎回書き直す
- 回答: 設定しない。hook の中で毎回書き直して上書きし返す
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-004 子（サブエージェント）実行中の表示: 子の skill / model を出すか

- なぜ聞くか: pi は dispatch の状態ファイルで子を出している
- 選択肢: 1. 子のスキルとモデルを出す（Agent の PreToolUse/PostToolUse） / 2. 親の表示のまま
- 回答: 子のスキルとモデルを出す（Agent の起動前と終了後に動く hook で subagent_type と model からタイトルを作る）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-005 終了時の復元: 起動前のタイトルへ戻すか

- なぜ聞くか: pi は CSI 22/23 t で戻している
- 選択肢: 1. 戻す（SessionStart で CSI 22 t、SessionEnd で CSI 23 t） / 2. 戻さない
- 回答: pi と同じく起動前のタイトルに戻す（SessionStart で CSI 22 t、SessionEnd で CSI 23 t）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-006 対象範囲: tmux/screen と Cursor ホストを含めるか

- なぜ聞くか: 対象外の範囲を決める
- 選択肢: 1. tmux/screen 対応 / 2. Cursor ホストも対象 / 3. どちらも対象外（複数可）
- 回答: 1, 2（tmux/screen の中でもタイトルを出す。Cursor ホストも対象にする）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-007 受け入れ基準: 自動テストで何を見るか。手動確認を残すか

- なぜ聞くか: 完了の観測を決める
- 選択肢: 1. 自動テストだけ（hook スクリプトの出力バイト列） / 2. 自動テスト+手動確認
- 回答: 自動テストだけ。hook スクリプトに入力 JSON を渡し、出力バイト列（OSC 0、CSI 22 t / 23 t、tmux パススルー）を確かめる。手動確認は残さない
- 確度: 確定
- 反映先: SPEC
- 備考: なし

## わかったこと

- なし（まだ質問していない）

## 未解決・追加で聞きたいこと

- 表示内容: pi と同じ形式（`●/✓ · <skill> <provider>/<model> <effort>`）にするか。接頭辞（`π -` の代わり）を何にするか。
- 実装手段: hooks から `/dev/tty` に書くか、status line で代替するか、両方か。
- Claude Code の自動タイトル: `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` を pistack 側（link.sh や settings.json）で設定するか、ユーザの手動設定に任せるか。
- 子（サブエージェント）実行中の表示: ichy-mode の子の skill / model を出すか（pi の状態ファイル方式を流用するか）。
- 終了時の復元: pi と同じく起動前のタイトルへ戻すか（CSI 22/23 t）。
- 対象外: tmux など非対応端末での扱い、Cursor ホストを含めるか。
- 受け入れ基準: 自動テストで何を見るか（hook スクリプトが出すバイト列など）。手動確認を残すか。

## 次のアクション

- 同じタイトル「Claude Codeのターミナルタイトル」で `/ichy-mode 実装して` または `仕様だけ先に` を依頼すると、序盤ゲートがこの ASK の続きから上の未解決を1問ずつ聞く。
