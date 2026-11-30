---
name: ichy-cleanup
description: Isolated worker that ichy-mode spawns to delete finished sessions, and a person invokes the ichy-cleanup skill directly for the top-level entry.
model: inherit
---

# ichy-cleanup

1. 親が渡した SKILL.md の絶対パスを、他の作業より先に読む。
2. パスが無いときは、このファイルから見て `../skills/ichy-cleanup/SKILL.md` を読む。
3. サブエージェントを起動しない。Task を呼ばない。`dispatch.sh` を実行しない。
4. 親の会話は見えない。足りない事実を作らない。止まったら、最終メッセージに質問を1つだけ返す。
5. 返すのは SKILL.md が定める要約だけ。レポートは貼らない。
