---
genre: "ichy-setup のホスト別設定"
slug: "setup"
---

# ichy-setup のホスト別設定

## ADR-001 他ホストの slug フラグは exit 2 で拒否する

- id: ADR-001
- status: accepted
- source: ichy-setup-cross-host-write D-001
- 背景: `set <role> --cursor-model S` は、検出ホストに関係なく `[cursor]` へ書き、note を stderr に出すだけで exit 0 だった。SKILL.md と HOSTS.md に明記された意図的な仕様だったが、利用者は誤動作と見ていた。
- 決定: note を出して書き込む挙動をやめ、exit 2 で拒否する。stderr は `--host <そのホスト>` を付けるか、そのホスト上で設定するよう促す。`--cursor-model` / `--claude-model` の両方が対象。書き込み・読み込みより前に判定し、設定ファイルは作られも変更もされない。
- 理由: 書いた値が現在のホストでは読まれない。成功に見える書き込みは混乱を作る。
- 影響: 設定ファイルの受理条件は、slug のセクションと同じホストを `--host` で明示したときだけ書ける、である。

## ADR-002 既存の他ホストの slug 設定は残す

- id: ADR-002
- status: accepted
- source: ichy-setup-cross-host-write D-002
- 背景: 拒否規則に変えても、既に書かれた他ホストの値は残る。Cursor 上では有効な設定である。
- 決定: 既存値を消さない。移行処理は書かない。`init` / `unset` の挙動も変えない。
- 理由: 拒否は今後の書き込みを止める規則であり、既存の有効な設定を破壊しない。
- 影響: 例として `[cursor] implementer_cursor_model` は残る。

## ADR-003 テストは exit 2 の拒否だけを足し、--host 明示の通過ケースは足さない

- id: ADR-003
- status: accepted
- source: ichy-setup-cross-host-write D-003
- 背景: 拒否に変えると、note を固定していた既存テスト4件が成立しなくなる。
- 決定: 既存の note テストを拒否テストに置き換える。`--host` 明示の通過ケースは新規テストとして足さない。通過経路は既存の `--host` 付き呼び出しが踏む。
- 理由: 追加の通過 assert は決定の範囲外の固定を増やす。
- 影響: 実装者がついでに足した通過 assert はレビューで削除された。テストの追加範囲は ASK の回答で決める。

## ADR-004 受理条件は slug フラグのセクションと選択したホストの一致

- id: ADR-004
- status: accepted
- source: ichy-setup-cross-host-write D-004
- 背景: HOSTS.md は `--host <書き込み先>` を明示すれば書けると書いていたが、実装はフラグのセクションと `--host` が一致するときだけ通す。`--host pi` と `--cursor-model` は exit 2。
- 決定: 文言を、slug のセクションと同じホストを `--host` で明示したときだけ書ける（例: `--host cursor` と `--cursor-model`）。`--host` が別ホストなら exit 2、に直す。判定の言い方も検出ホストではなく、選択したホスト（`--host` / `ICHY_SETUP_HOST` で上書き可）にする。
- 理由: README は正確に書いており、正本の HOSTS.md と食い違っていた。読む人が受理条件を誤解する。
- 影響: 文言のみ。挙動は変えない。`test-hosts-doc.sh` は見出しと信号だけを見るので、テスト追加はしない。

