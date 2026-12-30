---
title: "commandcode の ZDR 対応"
slug: "commandcode-の-zdr-対応"
session_date: 2026-12-30
date: 2026-12-30
session_id: "commandcode-の-zdr-対応/2026-12-30/2"
sessions:
  - "commandcode-の-zdr-対応/2026-12-30/2"
status: draft
---

# RETRO: commandcode の ZDR 対応

## 対象セッション

- slug: commandcode-の-zdr-対応
- セッション開始日: 2026-12-30

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 このマシンの pi の settings.json に `commandcode.enableZDR: true` を足す

- 背景: ZDR を有効にすると ZDR 非対応の commandcode モデルが 422 `cmd_zdr_no_providers` で失敗する。ユーザはこのマシンの pi の設定と pistack の対応の両方を求めた。
- 決定: `~/.pi/agent/settings.json` に既存のトップレベルキーと値を保ったまま `"commandcode": {"enableZDR": true}`（JSON のリテラル `true`）を追加する。
- 理由: 依頼の対象がこのマシンと pistack の両方に確定したため。ZDR の有効化は pi-commandcode-provider の設定契約に従う。
- 影響: settings.json の既存9キーを保持。pi の設定変更なので、ZDR リクエストを反映するには pi の再起動が要る。

### D-002 pistack は ZDR 有効時に ZDR 非対応の commandcode モデルを候補・一覧から外し、`--check` で拒否する

- 背景: 422 を避けるため、ZDR 有効時に非対応モデルが PdM や ichy-setup の候補に混ざらないようにする必要がある。
- 決定: `ichy-models.sh` に固定の判定表4件（`typesafe/jev`、`typesafe/jev-1.14.0`、`claude-fable-5`、`claude-fable-5-1`）を持ち、ZDR 有効時は `list` / `get pool` / `candidates` から除外し、`set --pool ... --check` は exit 2 で拒否して何も書かない。422 を受けての自動フォールバックはしない。
- 理由: ユーザの回答で「候補や一覧から外す」が選ばれ、自動フォールバックは却下された。判定表は文書に非対応の記載がある4件に限定し、非記載モデル（`claude-fable-5-2` など）は足さない。
- 影響: ZDR 無効時と `--check` 無しの `set`、slug 一覧、終了コードの既存契約は変えない。`show` は除外を適用しない。

### D-003 ZDR 有効判定は provider の `resolveZdr` と同じ結果にする

- 背景: pistack と provider で有効・無効の判定がずれると、除外が空振りして 422 が起きる。
- 決定: `CMD_ZDR=1` / `COMMANDCODE_ZDR=1` を設定ファイルより優先し、どちらも無ければ `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/settings.json` の `commandcode.enableZDR` がリテラル `true` のときだけ有効とする。先頭の UTF-8 BOM を許容し、ファイル無し・読めない・JSON 不正・形違い・`1`・`"true"` は無効とする。
- 理由: provider の `src/zdr.ts` の `resolveZdr` / `readZdrSetting` と齟齬を出さないため。
- 影響: python3 不在時も無効扱いで既存コマンドの終了コードを変えない。設定ファイルは読むだけで書かない。

### D-004 除外は既存の関門に集約し、保存値は書き換えない

- 背景: 一覧の読み取りで保存値を書き換えると、`models.conf` の読み書き契約と `show` の表示を壊す。
- 決定: 除外を `usable_pool` / `candidates` の一覧フィルタ / `check_pool_entries` に集約し、ZDR 判定はプロセス内で1回だけ解決してキャッシュする。ZDR の適用は pi の commandcode 一覧だけで、Cursor / Claude Code の slug 一覧には適用しない。
- 理由: 保存値不変と既存終了コードの維持が非機能要件。slug 一覧は commandcode と無関係。
- 影響: `~/.config/pistack/models.conf` は変更しない。読み取りは保存値をそのまま表示する。

## 学び・教訓

- 除外フィルタを既存の関門（`usable_pool` / 候補生成 / `--check`）に集約すると、`show`・保存値・終了コードの契約を壊さずに機能を足せる。
- レビュー指摘 ID（`R-###` など）をテストのコメント・関数名・一時ファイル名・アサーション文言に残さない。修正時はファイル全体を `grep -nE '\b[QR]-[0-9]{3}\b'` で確認する。
- レビュー指摘の失敗シナリオは、fix の前に現行コードで実測して到達可能性を確かめる。前提（形式の廃止など）が変わっていれば wontfix の根拠を実測で示す。
- provider 側の設定解決ロジックを移植するときは、まず参照実装（`resolveZdr`）と優先順・型の厳格さ・BOM 許容を突き合わせ、テストで設定ファイルを一時ディレクトリに差し替えて外側の環境変数を隔離する。

## 再利用できるパターン

- env 優先・JSON のリテラル `true`・BOM 許容・不正形は無効、という判定関数をプロセス内で1回キャッシュし、読み取り専用で使う。
- 除外対象の判定表を1箇所に固定し、全出力モード（モデル名・`--provider`・`--name`・`--annotate`）と `--check` に同じ判定を通す。同じモデル名を提供する別 provider は残す。
- テストは `PI_CODING_AGENT_DIR` を一時ディレクトリに差し替えて実 `settings.json` と外側の `CMD_ZDR` を隔離する。

## 想定外だったこと

- ZDR 有効でも `pi --list-models` は非対応モデル（`claude-fable-5` など）を列挙した。provider 側で一覧が絞られるとは限らないので、pistack 側フィルタが必要だと実機で確認した。
- 前回の指摘 ID 除去（1箇所）の後、同じテストファイルの別の箇所に別セッション由来の指摘 ID が残っていた。1箇所だけでなくファイル全体を grep する。
- 次回の備え: 実装前に `pi --list-models` などの実出力を確かめ、ID 除去は全体 grep で確認する。

## 次回への申し送り

- 判定表は文書に明記がある4件だけ。`claude-fable-5-2` など非記載モデルは追加しない。
- ZDR 仕様の2 URL の内容は今回再取得していない。判定表と 422 `cmd_zdr_no_providers` は ASK / SPEC と provider の `src/zdr.ts` を根拠にした。仕様が変わったら URL を再確認する。
- `settings.json` の更新前の値はバックアップが無く直接照合できない。既存キーの保持は現ファイルの存在確認で確認した。
- `~/.config/pistack/models.conf` は未変更（保存値不変の契約どおり）。
