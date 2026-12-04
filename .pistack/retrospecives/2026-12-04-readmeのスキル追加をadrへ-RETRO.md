---
title: "READMEのスキル追加をADRへ"
slug: "readmeのスキル追加をadrへ"
session_date: 2026-12-04
date: 2026-12-04
session_id: "readmeのスキル追加をadrへ/2026-12-04/1"
status: draft
---

# RETRO: READMEのスキル追加をADRへ

## 対象セッション

- slug: readmeのスキル追加をadrへ
- セッション開始日: 2026-12-04

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 README から「スキルを追加する」を削り、手順は正典の決定に移す前の文言で残す

- 背景: README の「スキルを追加する」は寄稿手順であり、セッションの流れのあとにあり、ライセンスの前にある。README の節として置く内容ではない。手順の所在を正典に残さないと、節を削ったときに契約が消える。依頼の表記 ARD は ADR の誤記である。
- 決定: README から「スキルを追加する」節を削除する。置き換えの文も、正典へのポインタも README に置かない。手順の所在は正典のこの決定であり、次の5項目を移す前の文言のまま残す。
  1. `skills/<skill-name>/SKILL.md` を作る（frontmatter に `name` と `description`。description に「いつ使うか」を書く）
  2. 決定論的な処理は `skills/<skill-name>/scripts/` に置き、SKILL.md からはその実行方法だけ示す。テストの置き方は次のとおり（`./scripts/verify.sh` で機械検証する）。
     - 回帰テストは `test/<skill-name>/test-*.sh` に置き、`skills/` には含めない
     - `test/<skill-name>/` の名前は `skills/` のディレクトリ名と一致させる
     - リポジトリ全体のテストだけは予約名 `test/tooling/`（対応する `skills/tooling` は不要）
     - 実行対象は各ディレクトリ直下の `test-*.sh` のみ
     - fixtures は Markdown 等に留め、`test/` 配下に `test-*.sh` 以外の `.sh` や symlink（ファイル・ディレクトリとも）を置かない
     - 上記に違反すると `verify.sh` が FAIL する
  3. `./scripts/link.sh` のあと、Pi は `/reload` して `/skill:<skill-name>` で確認する。Cursor は `/<skill-name>`、Claude Code は `/skill-<skill-name>` で確認する
  4. この README のスキル一覧に追記
  5. `./scripts/verify.sh` で README 一覧・ignore・相対リンク・`test/` 内テストを確認（外部 URL は `--links`。週次は CI `verify-links`）
- 理由: 依頼は、その節を不要として削除し、同じ手順を ADR に残すことである。節を消すときに手順の中身を落とすと、スキルを追加するときの契約が残らない。ジャンルを増やさず README にポインタを残す案は、節を削除しポインタも置かない依頼に合わない。項目4の「この README」は移す前の文言のままである。指す先は README の「## スキル一覧」である。判断が無いため、文言は変えない。要件本文は「置く」「追記する」「確認する」と要約していたが、残すと閉じたのは移す前の文言であり、実装はその文言に従った。
- 影響: README の差分はその節の14行である。図の終端の次は空行と「## ライセンス」であり、置き換えも `skill-add` へのポインタも無い。残る見出しは、由来、レイアウト、セットアップ、pistack スキルの表示、スキル一覧、セッションの流れ、ライセンスの7つである。見出し期待の doc テストの変更は、その見出しを外した1行だけである。他の README 節の本文、スキルの実行時の振る舞い、`scripts/link.sh`、`scripts/verify.sh` の検査規則は変えない。

### D-002 手順の受け皿は新規ジャンル skill-add の ADR-001 だけにする

- 背景: 既存の12ジャンルに、この手順の意味は乗らない。`verify` は検証と文書契約であり、手順を消すときの doc テスト更新は既にある。今回残すのはスキル追加の5項目であり、検証契約ではない。`diagram` は README のセッションの流れ図だけである。他は削除、同期、表示、設定、RETRO、レポート、タイトル、ADR 運用である。
- 決定: 新規ジャンルは1つにする。slug は `skill-add`、表示名は「スキルの追加」、ADR は ADR-001 だけ、状態は `accepted` とする。`--source` は渡さない。経緯は足さない。分割しない。索引は手で編集せず、`skills/ichy-adr/scripts/apply-adr.sh` がジャンルファイルと索引を書く。
- 理由: 判断が無く、曖昧さは現状維持で閉じた。既存ジャンルに意味が乗らないので新規は1つである。書き込みは `apply-adr.sh` だけが行い、索引はスクリプトが更新する。
- 影響: 正典のジャンルファイルは1つ、ADR は ADR-001 だけ、`status: accepted`、`- source:` も経緯節も無い。モードは 0644 である。索引の追加行は slug のバイト順で `setup` と `title` の間にあり、再生成とバイト一致する。継続行の2スペースと、導入文と項目1の間の空行は書き込みの形であり、同じ引数の再実行とバイト一致する。決定の5項目、`- source:` の不在、見出しの不在、図の終端からライセンスまでの空白、索引リンクは `test/tooling/test-skill-add-adr.sh`（モード 0755）が固定する。`scripts/link.sh`、`scripts/verify.sh`、`skills/` は差分に無い。

## 学び・教訓

- 寄稿手順を README の節から外すときは、正典の決定へ文言ごと残し、節も置き換えもポインタも README に置かない。ポインタを残す案は、節を削りポインタも置かない依頼では採らない。
- 既存ジャンルへ混ぜる前に、そのジャンルの意味（検証契約、図、削除、同期、表示、設定、RETRO、レポート、タイトル、ADR 運用）に手順が乗るか見る。乗らなければ新規は1つに限る。
- 要件の要約動詞と「移す前の文言のまま残す」が並んだら、実装と検査の正は移す前の文言にする。
- 判断が無い項目は現状維持のまま閉じる。`--source`、経緯、分割、索引の手編集、他の節、実行時、検査規則は、実装で開かない。
- この環境で `./scripts/verify.sh` の合否を見るときは `ICHY_SETUP_HOST=pi` を付け、GitHub Actions と同じ pi 解決にする。`CURSOR_AGENT` があるとホストは cursor になり、範囲外のモデル期待が落ちて、自分の変更の合否が見えない。

## 再利用できるパターン

- README の手順節を正典へ移す手順: 節を削除してポインタを置かない。`apply-adr.sh --new-genre` で1ジャンル、ADR-001、`accepted`、`--source` なし、経緯なしにする。索引はスクリプトに任せる。見出し期待テストからその見出しを1行外す。`test/tooling/test-*.sh` に実行ビットを付け、`grep -qF` で決定の文言、`- source:` の不在、削った区間の空白、索引リンクを固定する。
- 正典の書き手がスクリプトだけであることの確認: 同じ引数で `apply-adr.sh` を一時ディレクトリに再実行し、ジャンルファイルがバイト一致すること。索引は一時コピーで `render-index.sh` を再実行し、バイト一致すること。

## 想定外だったこと

- 期待: 受け入れの `./scripts/verify.sh` が exit 0 になる。実際: ホストを上書きしない実行は、`CURSOR_AGENT` があるとホストを cursor と判定し、範囲外の `test/ichy-setup/test-ichy-models.sh` が `techlead_model=inherit` を欠くとして exit 1 になる。`ICHY_SETUP_HOST=pi ./scripts/verify.sh` は exit 0 で、`verify: all checks passed` に見出しテストと skill-add の doc テストの OK が含まれる。備え: この環境の再実行は pi 上書きで行う。上書きしない実行と `--links` は未実行のまま残す。そのテストと `skills/ichy-setup` は変更していない。

## 次回への申し送り

- 未解決はなし。指摘はなし。重大度はすべて 0。レビュー状態は ok。初回の must-fix は空。fix は 0 回。対応ログは空。次のアクションはなし。残課題はなし。判断はなし。ASK は無い。
- 正典にはジャンル `skill-add` の ADR-001 が1つ、`accepted` で既にある。同じ手順の ADR を増やさない。項目4「この README のスキル一覧に追記」は移す前の文言のままである。指すのは README の「## スキル一覧」である。
- 合格として確認済みは、見出しテスト、`test/tooling/test-skill-add-adr.sh`、`ICHY_SETUP_HOST=pi ./scripts/verify.sh` の exit 0 である。ホストを上書きしない `./scripts/verify.sh` と `./scripts/verify.sh --links` は未実行である。後者は受け入れに含まれない。
- 別依頼「readmeのセッションの流れをゴールデンルートに」は未完了で、この蒸留の対象外である。その依頼の「見出しを変えない」はその依頼の範囲である。
- `scripts/link.sh`、`scripts/verify.sh` の検査規則、`skills/` は変えていない。
