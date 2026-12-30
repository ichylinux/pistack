---
title: "ZDRのon/offをmodels.confで管理"
slug: "zdrのon-offをmodels.confで管理"
session_date: 2026-12-30
date: 2026-12-30
session_id: "zdrのon-offをmodels.confで管理/2026-12-30/2"
sessions:
  - "zdrのon-offをmodels.confで管理/2026-12-30/2"
status: draft
---

# RETRO: ZDRのon/offをmodels.confで管理

## 対象セッション

- slug: zdrのon-offをmodels.confで管理
- セッション開始日: 2026-12-30

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 ZDR の有効判定は models.conf の `pistack.zdr` だけを使い、未設定は有効にする

- 背景: 判定が pistack の設定外（環境変数 `CMD_ZDR` / `COMMANDCODE_ZDR` と pi の `settings.json`）にあり、`models.conf` で読み書き・表示できなかった。
- 決定: 保存値が `off` のときだけ無効にする。環境変数と `settings.json` はフォールバックにも使わない。pi 自身の ZDR 判定は変えない。
- 理由: ユーザが ZDR を models.conf で管理することを求め、「models.conf の値だけを使い、未設定は有効」と確定した。フォールバックを残す案はこの回答に反する。
- 影響: 以前は明示しなければ無効だったが、今は未設定でも ZDR 非対応モデルが除外され `set --check` が拒否される。無効にするには `set --zdr off`。pi 側の設定とは自動で揃わないので、利用者が同じ向きに合わせる。

### D-002 値は `on` / `off` の語にする

- 背景: `models.conf` の `[pistack]` に新しいキー `zdr` を足すときの値の形。
- 決定: `true` / `false` ではなく `on` / `off`。
- 理由: 既存の語の値（`ja` / `en`、段階名）と揃い、`show` の表示で読める。
- 影響: `set` / `validate` は `on` / `off` 以外を exit 2 にする（`set --zdr ""` はキー削除）。

### D-003 `unset` は `zdr` を消さず、既定に戻すのは `set --zdr ""`

- 背景: `unset` で `zdr` も消すかの選択。
- 決定: `unset` は `zdr` に触れない。
- 理由: `unset` は選択中ホストの一覧を消すコマンドで、`language` / `max_effort` を消さない既存の契約がある。
- 影響: `unset` しても ZDR の設定は残る。

### D-004 `menu build` に `zdr` の項目を足さない

- 背景: 対話メニューから切り替えられるようにするかの選択。
- 決定: CLI（`set --zdr` / `get zdr` / `show`）だけで扱う。
- 理由: 依頼に無く、足すとメニュー4行を前提とするテストと文書の変更になる。
- 影響: メニューからは変更できない。

### D-005 不正な保存値では除外を有効のままにする

- 背景: 値の無いキーや、不正な値と `off` の重複で、`validate` / `get zdr` と除外の結果が食い違った。
- 決定: すべての保存値が `on` / `off` で、最後が `off` のときだけ無効にする。値の無いキーも不正として扱う。
- 理由: 設定の書き間違いで ZDR 非対応モデルが選ばれないようにする。
- 影響: `validate` / `get zdr` は exit 2、`show` は `(invalid)`、除外と `--check` の拒否は有効。テストで固定した。

### D-006 `candidates` も読み込み前にクラウドの models.conf を pull する

- 背景: `candidates` の結果が `zdr` に依存するようになったのに、同期前の値を読んでいた。
- 決定: `show` / `list` / `get` / `set` / `unset` と同じ pull の対象にする。
- 理由: クラウドの起動時の同期はバックグラウンドで、完了前に読まれうる。同期前だと `list` と `candidates` の結果が食い違う。
- 影響: 通知は stderr だけで stdout は変わらない。テストを追加した。

## 学び・教訓

- コマンドの出力が設定値に依存するようになったら、そのコマンドの読み込み経路（クラウド同期の pull を含む）を既存の読み取りコマンドと突き合わせる。
- 設定値の検証は、値の無いキーと重複キーを試す。最後の値だけを見る判定と全値を見る検証は食い違う。
- SPEC の「契約を変えない」の否定が抜ける誤記は、後続の fix が逆の基準で判定する原因になる。ヒアリングの完了条件と突き合わせる。

## 再利用できるパターン

- `[pistack]` の単一値キーは `language` の関数群（検証・読み取り・実効値・表示・書き込み）と同じ形で追加する。
- フェイルセーフな真偽設定は「全保存値が正しく、最後が解除値のときだけ解除」にする。
- 同じ `set` の引数で値を変えて `--check` するときは、保存前でも新しい値で判定する。

## 想定外だったこと

- 期待: `write_zdr` はどの順で呼んでもよい。実際: `git config` はキーに `_` のある `max_effort` の行を解析できず、その行を戻す前に呼ぶ必要があった。備え: `models.conf` に `git config` で書く処理は `write_max_effort` / `restore_max_effort` より前に置く。
- サブエージェント内では `test-dispatch.sh` と `test-delegation-line.sh` が nested dispatch の拒否（exit 4）で、`test-skill-shape.sh` が `tiktoken` 未インストールで実行できなかった。

## 次回への申し送り

- 実装は未コミットで、全件テストと実際の pi / Cursor Cloud では未確認（偽の pi と一時ディレクトリで確認）。
- コミット時、`session-scope.sh` が `out` と出す `shared/hosts.en.md`、`skills/ichy-setup/SKILL.en.md`、`test/ichy-setup/test-cloud-models-conf.sh` も `session-commit.sh --add` に渡す。
- 未対応: `AGENTS.md`、`shared/hosts.md`、`shared/hosts.en.md` の「pull するコマンド」の列挙に `candidates` が無い。
- `language` にも値の無いキーが検査を素通りする同じ形が残る（今回の範囲外）。
