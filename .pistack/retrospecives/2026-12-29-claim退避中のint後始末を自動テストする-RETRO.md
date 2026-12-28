---
title: "claim退避中のint後始末を自動テストする"
slug: "claim退避中のint後始末を自動テストする"
session_date: 2026-12-29
date: 2026-12-29
session_id: "claim退避中のint後始末を自動テストする/2026-12-29/2"
sessions:
  - "claim退避中のint後始末を自動テストする/2026-12-29/2"
status: draft
---

# RETRO: claim退避中のint後始末を自動テストする

## 対象セッション

- slug: claim退避中のint後始末を自動テストする
- セッション開始日: 2026-12-29

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 claim 退避中のシグナルのテストは、TERM と INT のループにする

- 背景: fetch-origin.sh の claim 退避中の後始末は、自動テストが TERM だけを検査していた。
- 決定: 偽の `mv` でシグナルを送る既存の TERM ケースを TERM と INT のループにする。INT では exit 130 と、手元の claim が残ることを検査する。
- 理由: INT 用にブロックを複製すると重複が大きい。
- 影響: 変更は test/ichy-mode/test-fetch-origin-claims.sh だけで、fetch-origin.sh の振る舞いは変えない。TERM の検査（exit 143 と claim の残存）は弱めていない。

## 学び・教訓

- シグナル後始末のテストは、成功を確かめるだけでなく、コピー上で trap を壊して失敗することまで確かめる。INT の trap を無効にすると exit 0 で、復元を飛ばすと claim の欠落で失敗した。

## 再利用できるパターン

- 特定の操作の最中のシグナルは、その操作のコマンド（ここでは `mv`）を偽物に差し替えて送る。マーカーで介入が実際に起きたことも検査し、終了コードと残るデータの両方を見る。

## 想定外だったこと

- SIGINT を無視した状態でテストを直接起動すると、INT のケースは失敗する。`verify.sh` は `set -m` で起動するので該当しない。INT のテストは `./scripts/verify.sh` 経由で実行する。

## 次回への申し送り

- INT のケースは `./scripts/verify.sh test/ichy-mode/test-fetch-origin-claims.sh` で確かめる。このセッションでは全件のテストは実行していない（CI が実行する）。
