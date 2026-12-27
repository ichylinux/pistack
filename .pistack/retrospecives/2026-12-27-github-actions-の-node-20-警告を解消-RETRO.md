---
title: "GitHub Actions の Node 20 警告を解消"
slug: "github-actions-の-node-20-警告を解消"
session_date: 2026-12-27
date: 2026-12-27
session_id: "github-actions-の-node-20-警告を解消/2026-12-27/1"
sessions:
  - "github-actions-の-node-20-警告を解消/2026-12-27/1"
status: draft
---

# RETRO: GitHub Actions の Node 20 警告を解消

## 対象セッション

- slug: github-actions-の-node-20-警告を解消
- セッション開始日: 2026-12-27

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 GitHub Actions の action 参照をメジャータグ `@v7` に更新し、`node-version: 22` は維持する

- 背景: ランナーが Node.js 24 で動くようになり、Node 20 向けにビルドされた `actions/checkout@v4` / `actions/setup-node@v4` が CI ログに非推奨警告を出していた。将来のランナー更新で破損しうる状態だった。
- 決定: `verify.yml` の `actions/checkout` 3 箇所と `actions/setup-node` 1 箇所を `@v7` に更新する。`node-version: 22` は変えない。v6 は採用しない。
- 理由: 両 action の v7 の `action.yml` は `runs.using: node24` で、タグも実在する（`git ls-remote` と `raw.githubusercontent.com` の `action.yml` で確認）。リポジトリの従来どおりメジャータグでピンする。v6 はタスクが v7 を指定していたため。
- 影響: 変更は `verify.yml` と `test/tooling/test-verify.sh` に限定。verify ジョブの手順・条件・スクリプト、他のワークフローは触らない。`test-title-stack.sh` が Node 22.6+ の TypeScript stripping に依存するため、Node 22 を外す変更は静的テストが検出する。

### D-002 workflow の action 参照をテストスクリプトから直接読む静的検証として `case_github_actions_node24_actions` を追加する

- 背景: action のバージョン戻しや `node-version` の除去は、ローカルのテストを実行しても従来は検出できなかった。
- 決定: 既存の `case_bash32_wired` と同じ型（`$ROOT/.github/workflows/verify.yml` を `grep` と `[[ ]]` で読む）のケースを `test/tooling/test-verify.sh` に足し、`@v4` が無いこと、`checkout@v7` が 3 行、`setup-node@v7` が 1 行、`node-version: 22` が残ることを検証する。
- 理由: 既存の静的検証の規約に合わせ、bash 3.2 でもそのまま動く判定にするため。全 `@v7`→`@v4`、`node-version` 22→20、先頭の checkout だけ `@v4`、setup-node を `@v6` にする変異 4 種がすべて FAIL になることを確認した。コメント行の除外や `node-version` と setup-node ステップの紐付けは、現実的な壊し方ではすり抜けが起きないため足していない。
- 影響: ワークフロー変更時は `./scripts/verify.sh test/tooling test/tooling/test-verify.sh` で確認できる。GitHub 上で警告が実際に消えたかはローカルからは観測できず、このテストの範囲外。
## 学び・教訓

- action のアップデートは、タグの実在（`git ls-remote --tags`）と `action.yml` の `runs.using`（`raw.githubusercontent.com`）を両方確認してからバージョンを決める。警告の原因は `runs.using` の Node 版なので、タグ名だけでは判断できない。
- 静的検証を足すときは、ワークフローを一時ファイルに写してケース本体の判定を流用する変異テストで、戻し・部分戻し・隣接バージョン・`node-version` 変更が FAIL になることを確かめてから提出する。

## 再利用できるパターン

- workflow ファイルの静的検証: テストスクリプトから `$ROOT/.github/workflows/<file>` を直接読み、`grep -c` で件数、`[[ ]]` で残存を判定する。件数を検証に含めると、一部だけ戻す変更も検出できる。
- GitHub 側でしか起きない現象（ランナーの警告など）は、ローカルでは `action.yml` の確認までを自動テストの範囲とし、実行ログでの確認は申し送りに分ける。

## 想定外だったこと

- 特になし。レビューは指摘 0 件で、要件・受け入れ基準は差分とテストで満たされた。

## 次回への申し送り

- 未解決: GitHub Actions 上で Node 20 非推奨警告が実際に消えたことの実機確認は未実施。次の push または PR で `verify` ワークフローを実行し、ジョブ概要の Annotations に「Node 20 deprecation」系の警告が無いことを確認する。
- 実装差分はコミット済みかどうかを確認してから進む。セッション終了時点では `commit-mode.sh` が `resolved` で、差分は未コミットだった。
