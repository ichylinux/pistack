---
title: "ichy-modeを唯一の入口にする"
slug: "ichy-modeを唯一の入口にする"
session_date: 2026-12-23
date: 2026-12-23
session_id: "ichy-modeを唯一の入口にする/2026-12-23/2"
sessions:
  - "ichy-modeを唯一の入口にする/2026-12-23/2"
status: draft
---

# RETRO: ichy-modeを唯一の入口にする

## 対象セッション

- slug: ichy-modeを唯一の入口にする
- セッション開始日: 2026-12-23

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 `ichy-*` の依頼の入口は `ichy-mode` だけにし、直接の入口として残すのは `ichy-setup` だけにする

- 背景: `ichy-setup` 以外のスキルの description と README に、直接起動のトリガーと呼び出し案内が残っていた。`ichy-ask` も単独の質問の入口になっていた。
- 決定: 7つのワーカー（adr / ask / cleanup / execute / fix / retrospective / review）は内部スキルとし、description から直接起動のトリガーを外し、本文にも直接の入口ではないと書く。`ichy-ask` は `ichy-mode` の序盤ゲートとタスクメモ経由でだけ使い、単独の質問は受け付けない。README の日英の一覧も、入口は `ichy-mode` と `ichy-setup` だと書く。
- 理由: トリガーや案内が残っていると、`ichy-mode` 以外の入口を選べてしまうためである。
- 影響: ワーカーの description に「Use when」「Use for」などの起動条件や依頼の語を足すと、`test/tooling/test-entry-points.sh` が失敗する。`ichy-ask` の「質問して」「聞き出して」「インタビューして」「要件を確認したい」は、どのスキルのトリガーにもならない。

### D-002 ワーカーが持っていた日本語のトリガー語は、`ichy-mode` の description に集約する

- 背景: ワーカーの description からトリガー語を外した最初の実装では、大半の語が `ichy-mode` に移されず、どのスキルにも残らなかった。
- 決定: 外した語は `ichy-mode` の description に移す。例外は、単独の質問を受け付けない `ichy-ask` の4語と、ユーザが廃止を認めた「指摘を全部片付けて」である。
- 理由: 語がどの description にも無いと、従来の言い方の依頼でスキル選択の手掛かりが減り、`ichy-mode` が呼ばれずに通常の応答や別のスキルになりうる。
- 影響: `test/tooling/test-entry-points.sh` が、移した語と `ichy-mode` に元からあった語の両方を検査する。語を廃止するときは、description と検査語の一覧を一緒に変える。

### D-003 入口の方針は `shared/hosts.md` に書かない

- 背景: 各スキルは、ホストの差分を `HOSTS.md`（`shared/hosts.md`）で共有している。
- 決定: 入口の方針は各 `SKILL.md` と README に書き、`shared/hosts.md` は変更しない。
- 理由: `shared/hosts.md` はホスト差分の正本であり、入口の方針はホストに依存しない。
- 影響: 方針を変えるときは、各 `SKILL.md`、README の日英、`test/tooling/test-entry-points.sh` を合わせて直す。

## 学び・教訓

- 文字列を別の場所へ移す変更では、移設元の語の一覧を変更前の版から取り、移設先にすべてあることを検査する。仕様に列挙した語だけを検査すると、列挙から漏れた語の消失に気付けない。
- 移設先に元からあった語も検査に入れる。description を書き直すと、移した語が揃っていても、元の語が落ちることがある。
- 失敗が既存のものかを、直前のコミットとの比較だけで判定しない。同じセッションの前のコミットが原因の場合を除外できないので、セッションの開始前から順にコミットごとに確かめる。

## 再利用できるパターン

- 語の検査を足したら、語を1つずつ外して失敗し、戻すと通ることを確かめる。検査語は短縮形ではなく全文にすると、「セッション完了まで進めて」が「セッション完了」に縮んだ場合も検出できる。
- `ichy-mode` の子の中で全体の検証を実行するときは、`env -u ICHY_MODE_SUBAGENT -u ICHY_MODE_THINKING ./scripts/verify.sh` とする。どちらかの変数が残ると、起動処理を検査する既存のテストが失敗する。
- `verify.sh` は最初の失敗のあと新しいテストを始めない。失敗の全件を知りたいときは、テストを個別に実行する。

## 想定外だったこと

- 期待: トリガー語の移設漏れを直せば、語は揃う。実際: その修正で「指摘を全部片付けて」が落ち、テストも通った。備え: 修正の前後で description の語を比べる。
- 期待: 検証コマンドから `ICHY_MODE_SUBAGENT` を外せば、子の中でも通る。実際: PdM が渡す `ICHY_MODE_THINKING` も残り、失敗した。備え: 上のコマンドで両方を外す。
- 期待: 途中のレビューで全チェックが通ったので、完了時も通る。実際: 完了時の環境では2本が失敗し、`verify.sh` は exit 1 だった。どちらもこのセッションの変更が原因ではない。備え: 完了時の環境で全体の検証をやり直す。

## 次回への申し送り

- 未対応の作業: `test/ichy-adr/test-parse-handoff.sh` が mawk の環境で失敗し、`verify.sh` が exit 1 になる。原因は `skills/ichy-adr/scripts/common.sh` の `handoff_items` にある `[。.]?` で、mawk では「なし。」に一致しない。`(。|\.)?` なら一致することは確認済みで、修正はしていない。コミット `2a6811e` で入った不具合である。
- 未対応の作業: `test/tooling/test-skill-add-adr.sh` が失敗する。コミット `6e8628b` が `.pistack/adr/skill-add.md` に ADR-003 と ADR-004 を足して4件にしたが、テストは2件を期待したままなので、期待値を合わせる。
- 未確認の検証: gawk など、mawk 以外の awk での `test/ichy-adr/test-parse-handoff.sh` の結果。
- 未確認の検証: `verify.sh --links` による外部 URL のチェック。
- 注意書き（確定事項）: 「指摘を全部片付けて」は、ユーザが廃止を認めた語である。欠落と見て `ichy-mode` の description に戻さない。
