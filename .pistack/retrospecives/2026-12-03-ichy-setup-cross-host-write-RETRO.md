---
title: "ichy-setup-cross-host-write"
slug: "ichy-setup-cross-host-write"
session_date: 2026-12-03
date: 2026-12-03
sources:
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-setup-cross-host-write-002-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md"
session_id: "ichy-setup-cross-host-write/2026-12-03/2"
status: draft
---

# RETRO: ichy-setup-cross-host-write

## 対象セッション

- slug: ichy-setup-cross-host-write
- セッション開始日: 2026-12-03
- ファイル:
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-ichy-setup-cross-host-write-002-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-02-ichy-setup-cross-host-write-001-ASK.md

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 選択ホストと違う slug フラグは exit 2 で拒否する

- 背景: pi 上の `set implementer --cursor-model` は note だけで exit 0 し、`[cursor]` に書いていた。意図的仕様だったが誤動作と見えた。
- 決定: `--cursor-model` / `--claude-model` は、slug のセクションと選択ホスト（`--host` / `ICHY_SETUP_HOST` で上書きしたあと）が一致するときだけ書く。違うときは exit 2。stderr で `--host <そのホスト>` か、そのホスト上での設定を促す（ASK Q-001 A）。
- 理由: note を出すだけで書き込むと、実行中のホストでは読まれない値が残る。警告強化や `--force` は Q-001 で採らなかった。
- 影響: 拒否は書き込み・読み込みより前。`die` で止めるのでファイルを作らず変更しない。`--host pi` + `--cursor-model` も exit 2。`provider` / `model` / `thinking` を他ホスト上で書く note は範囲外のまま。

### D-002 拒否は cursor_model と claude_model の両方

- 背景: cursor だけ拒否すると claude 側の同型の書き込みが残る。
- 決定: 他ホストのフィールド両方を拒否する（Q-002 A）。検出ホストと書き込み先が違えば常に、ではない。対象は slug フラグ。
- 理由: Q-002 の選択肢 C（常に拒否）は採らなかった。
- 影響: 同じメッセージ形式。`unset` / `get` / `show` / `launch` / `validate` は変えない。`unset` が pi から他ホストの slug を消せる点は現状維持。

### D-003 既に書いた他ホストの値は残す

- 背景: 拒否に変えても、既に `[cursor] implementer_cursor_model=composer-2.5` が `~/.config/pistack/models.conf` にある。Cursor 上では有効。
- 決定: 消さない（Q-003 A）。実装は既存値を unset しない。
- 理由: 拒否はこれからの書き込みに効かせ、有効な設定は活かす。
- 影響: レビュー時点でそのキーは残っていた。mtime はレビュー中に別プロセスが更新した可能性がある、と 002 REVIEW が記録している。

### D-004 自動テストは exit 2 だけ足す。--host 明示の通過はテストしない

- 背景: 拒否にすると既存の note テスト4件が成立しない。
- 決定: exit 2 と、拒否時に既存ファイルが不変であることを固定する。`--host` を付けた通過ケースは追加しない（Q-004 B）。既存 note テストは拒否テストへ置き換える。
- 理由: 通過経路は既存の `--host` 付き呼び出しが踏む。空文字削除の `--host cursor` 通過 assert は Q-004 に反するので削除した（002 R-001）。
- 影響: `test/ichy-setup/test-ichy-models.sh`。通過を残すなら ASK の回答欄は書き換えず、新しい質問を追記する、が修正案だった。今回は削除した。

## 学び・教訓

- 「書ける」の条件は検出ホストではなく、上書き後の選択ホストと slug のセクションの一致である。HOSTS の「`--host` を明示すれば書ける」は広すぎる（002 R-002）。README の条件文に合わせる。
- 受け入れで「テストしない」と書いた経路は、後から便利でも assert を足さない。足すなら ASK に新しい質問を追記し、回答欄は履歴として残す。

## 再利用できるパターン

- ホスト固有の slug は、書き込む前に選択ホストとセクションを比較し、不一致は exit 2 でファイルを触らない。
- 文書の行数を動かさない制約があるときは、同じ行の条件語だけを差し替える（002 R-002 は `:104` の履歴引用を元の行に残した）。

## 想定外だったこと

- 期待: 拒否テストへの置き換えは exit 2 だけ増える。実際: 空文字削除の `--host cursor` 通過 assert が1件入っていた。備え: Q-004 の「通過ケースはテストしない」でその assert を削除する。
- 期待: HOSTS の「`--host` を明示すれば書ける」は実装と一致する。実際: `--host` が別ホストだと exit 2。検出ホストではなく選択ホストが条件。備え: 条件文を「slug のセクションと同じホストを `--host` で明示したときだけ」にする。

## 次回への申し送り

- SPEC 002 は移動後に削除されている。このセッションの現物は ASK（`status: done`、Q-001〜Q-004 は確度 確定）と REVIEW 002（`status: fixed`）だけ。REVIEW の次アクション「記録は ASK への追記」は、ASK 本文にその追記が無い。
- `skills/ichy-setup/SKILL.md` は exit 2 の条件をまだ「検出ホスト」と書く。明示の仕方は HOSTS に委譲。002 の追加発見で、指摘箇所ではないので未変更。次のレビューに回す。
- bash 3.2 実機と macOS の `cmp` は未確認。`verify.sh` は `ICHY_MODE_SUBAGENT` を外さないと dispatch のネスト拒否（exit 4）で止まる。
