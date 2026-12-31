---
title: "ichy-ask のフェーズの ASK の説明を夜間準備の流れに合わせる"
slug: "ichy-ask-のフェーズの-ask-の説明を夜間準備の流れに合わせる"
session_date: 2026-12-31
date: 2026-12-31
session_id: "ichy-ask-のフェーズの-ask-の説明を夜間準備の流れに合わせる/2026-12-31/2"
sessions:
  - "ichy-ask-のフェーズの-ask-の説明を夜間準備の流れに合わせる/2026-12-31/2"
status: draft
---

# RETRO: ichy-ask のフェーズの ASK の説明を夜間準備の流れに合わせる

## 対象セッション

- slug: ichy-ask-のフェーズの-ask-の説明を夜間準備の流れに合わせる
- セッション開始日: 2026-12-31

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 フェーズの ASK の status の扱いを、分割した場所ごとに ichy-ask に書く

- 背景: `ichy-ask` は、分割したフェーズの ASK を常に `in-progress` で残すと書いており、端末の対話で全フェーズを `ready` にする `ichy-autonomous` と矛盾していた。
- 決定: チャットで分割したときは開始時まで `in-progress` で残し、端末の対話で分割したとき、または残りを端末の対話で選んだときは、その対話で質問を聞いて `ready` にする、と `ichy-ask` に両方書く。
- 理由: `ichy-autonomous` を参照するだけの文では、`ichy-ask` だけを読んだときに扱いが分からない。
- 影響: `ichy-ask` の日英の SKILL と `test/ichy-mode/test-phase-split.sh` だけ。分割の手順は変えない。

## 学び・教訓

- フェーズ分割の流れを変えるときは、`ichy-mode`、`ichy-autonomous`、`ichy-ask` の日英の説明を同じ変更で揃える。

## 再利用できるパターン

- なし

## 想定外だったこと

- `test/ichy-mode/test-skill-shape.sh` は tiktoken が無い手元では失敗する。CI で確かめる。

## 次回への申し送り

- なし
