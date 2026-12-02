---
title: "ichy-setup-cross-host-write"
slug: "ichy-setup-cross-host-write"
number: 001
date: 2026-12-02
interviewer: "agent"
status: done
---

# ASK: ichy-setup-cross-host-write

## 目的

- 明らかにしたいこと: pi ホスト上で `set implementer --cursor-model composer-2.5` を実行したとき、`[cursor]` セクションに記録される現状動作を、どう変えるか（拒否するか、現状維持か）
- 回答の使い道: SPEC / 実装

## 前提

- 既知の事実:
  - 現状: `set <role> --cursor-model S` は検出ホストに関係なく `[cursor]` へ書く（`skills/ichy-setup/scripts/ichy-models.sh:698-708` は note を stderr に出すだけ、`:714` で書き込む）
  - note の文言: `ichy-models: note: cursor_model is only read on the cursor host`
  - 終了コードは 0 で、`updated implementer: ... cursor_model=composer-2.5` と表示される
  - この動作は SKILL.md と HOSTS.md に明記されている（意図的な仕様）
  - `test/ichy-setup/test-ichy-models.sh:560-572` が note の4通りを固定している
  - 実際に `[cursor] implementer_cursor_model=composer-2.5` が `~/.config/pistack/models.conf` に書かれた
- 参照した根拠: skills/ichy-setup/scripts/ichy-models.sh:693-714, skills/ichy-setup/SKILL.md, shared/hosts.md, test/ichy-setup/test-ichy-models.sh:560-572

## 質問と回答

<!--
1問1ブロック。ID は Q-001 から連番。回答はユーザの言葉を意味を変えずに書き、
推測で補わない。確度は 確定 / 暫定 / 未回答 のいずれか。
1問答えるごとに追記する（まとめて後で書かない）。

### Q-001 <質問>
- なぜ聞くか:
- 選択肢: （あれば。無ければ「なし」）
- 回答:
- 確度: 未回答
- 反映先: （SPEC / 実装 / 判断メモ / なし）
- 備考:
-->

### Q-001 ホストが pi のときに --cursor-model / --claude-model を渡したら、どうなるべきか

- なぜ聞くか: 現状は note を出すだけで exit 0 で書き込む。意図的仕様だがユーザは誤動作と見ている
- 選択肢: A: 拒否(exit 2) / B: 現状維持 / C: 書くが確認必須(--force) / D: 警告強化
- 回答: A: 拒否（exit 2）。他ホストのモデルは --host cursor を付けるか Cursor 上で設定するよう促す
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-002 拒否規則の対象範囲

- なぜ聞くか: cursor_model だけか、claude_model も同じ扱いにするか
- 選択肢: A: cursor_model と claude_model の両方 / B: cursor_model だけ / C: 検出ホストと書き込み先セクションが違えば常に拒否
- 回答: A: cursor_model / claude_model の両方（他ホストのフィールド全部）
- 確度: 確定
- 反映先: SPEC
- 備考: なし

### Q-003 既存の [cursor] implementer_cursor_model=composer-2.5 を残すか消すか

- なぜ聞くか: 拒否規則に変えても既存の書き込みは残る。Cursor 上では有効な値
- 選択肢: A: 残す / B: 消す(unset) / C: 実装後にユーザが決める
- 回答: A: 残す（Cursor 上では有効な設定なので活かす）
- 確度: 確定
- 反映先: 実装
- 備考: なし

### Q-004 自動テストの受け入れ基準

- なぜ聞くか: 拒否に変えると既存の note テスト4件が成立しなくなる。何を固定するか決める必要がある
- 選択肢: A: exit 2 と --host 明示の通過を両方固定 / B: exit 2 のテストだけ足す / C: テストは触らない
- 回答: B: exit 2 のテストだけ足す（--host 明示の通過ケースはテストしない）。既存 note テストは置き換え
- 確度: 確定
- 反映先: 実装
- 備考: なし

## わかったこと

-

## 未解決・追加で聞きたいこと

- Q-001 期待する挙動（拒否する / 現状維持 / 警告を強める）
- Q-002 対象範囲（cursor_model / claude_model の両方か、cursor だけか）
- Q-003 既存の書き込みの扱い（`[cursor] implementer_cursor_model=composer-2.5` を残すか消すか）
- Q-004 自動テストの受け入れ基準（既存 note テストを置き換えてよいか）

## 次のアクション

-
