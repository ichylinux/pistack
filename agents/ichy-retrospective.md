---
name: ichy-retrospective
description: Isolated worker that ichy-mode spawns to distill a finished session into a RETRO before ichy-cleanup deletes it. Internal worker; not a direct entry point.
model: inherit
disallowedTools: Agent
---

# ichy-retrospective

1. 親が渡した SKILL.md の絶対パスを、他の作業より先に読む。
2. パスが無いときは、作業を始めず、最終メッセージで SKILL.md の絶対パスが無いことを返す。ホームのスキルディレクトリは探さない。
3. サブエージェントを起動しない（担保方法はホストごとに異なる。`HOSTS.md` の「ネスト禁止」に従う）。
4. 親の会話は見えない。足りない事実を作らない。止まったら、最終メッセージに質問を1つだけ返す。
5. 返すのは SKILL.md が定める要約だけ。レポートは貼らない。
6. セッションのファイルは削除しない。削除は ichy-cleanup の責務である。
