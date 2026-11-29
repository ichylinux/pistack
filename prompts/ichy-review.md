---
description: ichy-review でレビューし、詳細はファイル保存・チャットは要約のみ
argument-hint: "[対象] [レビュータイトル]"
---
ichy-review スキルに従ってレビューを実施してください。

- 手順は `~/.agents/skills/ichy-review/SKILL.md` を Read して厳守する（無ければ `skills/ichy-review/SKILL.md`）。
- レビュー対象: ${1:-未コミットの変更（git status --short / git diff / git diff --cached / 未追跡ファイル）}
- レビュータイトル: ${2:-未指定（対象から短いタイトルを生成する）}
- レポートはスキルの `scripts/new-review-file.sh` で作成し、チャットには要約のみ（12行以内）を表示する。
