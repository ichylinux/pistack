---
name: ichy-ask
description: Interview the user to collect answers — ask questions only, save the Q&A to a dated ASK markdown report, and show only a short summary in chat. Internal skill that the PdM runs inline in ichy-mode's session talk and through task memos; it is not a direct entry point and does not accept standalone question requests. It never implements, reviews, or fixes code.
---

# ichy-ask

A skill that only asks questions and records the answers. It keeps what was asked and answered in an **ASK file**, and returns only a summary in chat. The file is the source of truth, and agents hand work off through that file.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, whether a subagent may start this skill, whether a subagent can ask the user a question, and link targets).

Write reports, summaries, and ASK files in English.

This skill is not a standalone entry point. In ichy-mode session talk the PdM runs it inline, and it is also used from ichy-mode through task memos. It does not accept standalone question requests.

## Principles

- **Stick to recording questions and answers.** Do not implement, review, fix, or finalize a spec. The caller (`ichy-execute` / `ichy-review`, and so on) decides how the answers are used.
- **Do not invent answers.** Leave unanswered items unanswered, and leave vague answers vague. Distinguish confidence (`confirmed` / `tentative` / `unanswered`).
- **Ask one question at a time.** After an answer, ask the next single question. Combine questions only when the user says to ask them together.
- **Do not repeat the same question to nag.** Ask each question once and wait for the answer. If the answer is vague, re-ask only that one question, briefly.
- **Do not answer for the user.** Offering choices is fine, but do not fill in "probably this".
- **Interactive only.** Do not start this skill from a subagent (one started by `ichy-mode`, or a similar task launch). A subagent cannot ask the user a question. A subagent does not run this skill. If the request arrived through a subagent, return the question so the parent can ask the user.
- **The PdM runs session talk inline.** ichy-mode session talk is this skill run by the PdM. Close the question list before the first question.
- **Write the record to the file on the spot.** Do not leave answers only in chat; append them to the ASK file with `append-ask-answer.sh` in the turn they arrive. Do not call an answer "recorded" until it has been appended.
- Do not ask what can be learned by reading. Read README / AGENTS.md / existing code / existing SPECs first, and ask only what **only the user knows**.

## Procedure

1. **Fix the purpose**
   - Restate in one or two lines what you want to clarify and how the answers will be used. If that is vague, ask only one question: what do you want to know?
   - Decide the ASK title (topic name). Do not use the question text as the title. If the user named it, use that.
2. **Create the ASK file (always before the first question)**
   ```bash
   bash <skill-dir>/scripts/new-ask-file.sh "<title>"
   ```
   - Run this before asking the first question. If it fails, report why and stop; do not start asking (do not interview without a record).
   - Run it at the target project root (do not `cd` into the skill directory). Note the absolute path that is printed.
   - The destination is `<cwd>/.pistack/sessions/`. The writer creates the directory automatically. `.pistack/.gitignore` is created only when ichy-mode starts. Do not git add or write .gitignore elsewhere. Cleanup does not use git tracking as a deletion condition. Priority is `--dir`, then a non-empty `$ASK_DIR`, then `<cwd>/.pistack/sessions`.
   - Naming is `YYYY-MM-DD-<slug>-<NNN>-ASK.md`. `slug` is at most 40 characters (the rest is truncated). `NNN` is the **shared sequence of SPEC / REVIEW / ASK for the same slug** (max + 1, starting at 001, continuing across dates).
   - Do not assemble the file name yourself. Use the script.
   - Fill in Purpose and Assumptions at creation time, so a long interview is not lost if context is cut.
3. **Design the questions**
   - One topic per question. Do not combine questions. If Yes/No is enough, ask Yes/No.
   - Attach why you are asking (what changes if it is not decided). If there are choices, offer 2 to 4.
   - First list the whole picture of what you need to know, then ask from the highest priority. The list may live in the ASK "unresolved" section.
4. **Ask one at a time, and write each time**
   - When the ASK `## 前提` has a `- 作業:` line, put `作業: <summary>` on one line immediately before each question. The summary is one or two sentences; do not add anything that is not on that line, and do not paste the full text. If that line is absent, do not add it.
   - After an answer arrives, append it in that turn (do not write `Q-###` later by hand in a batch).
     ```bash
     bash <skill-dir>/scripts/append-ask-answer.sh "<ASK path>" \
       --question "<question>" --answer "<answer>" \
       [--why "<why ask>"] [--options "<choices>"] \
       [--confidence 確定|暫定|未回答] [--target "<applies to>"] [--notes "<notes>"]
     ```
   - Append a `Q-###` block: `なぜ聞くか` / `選択肢` / `回答` / `確度` / `反映先` / `備考`. The script fills an empty block (the template `Q-001`) and, if it is already filled, adds the next number before `## わかったこと`. Note the `Q-###` that is printed.
   - Keep the user's words without changing the meaning. If long, compress while keeping the point (do not add interpretation). If unanswered, leave `--answer ""` as confidence unanswered (do not invent an answer).
   - If something else must be asked, continue as the next `Q-###`. Do not renumber in the order asked.
   - Write in "what we learned" only what the answers directly say. Put inference in notes or unresolved.
   - If the append fails, do not proceed to the next question as if it succeeded (report that it was not created or not recorded, recover, then continue).
5. **Finish**
   - Stop when there is nothing left to ask, or when the user says "that's enough" or "that's all".
   - Update `status` with the script (do not edit the front matter by hand). If everything is answered, `ready` or `done`; if aborted or answers are missing, `abandoned` (do not leave it `in-progress`). Exceptions are the ASK of a split phase (the `## 前提` has a `- フェーズ:` line). When the split happens in chat, unique questions are asked when that phase starts, so the ASK stays `in-progress` until then. When the split happens in the terminal dialogue (`ichy-autonomous`), or a remaining phase ASK is selected in that dialogue, its unique questions are asked there and it becomes `ready`. A task memo that `ichy-adr` created from RETRO handoff notes (the `## 前提` has a `- 申し送り元:` line) also stays `in-progress` until work starts, because questions are asked then. If that question is answered `行わない`, mark it `abandoned` even if answered. If it is answered `別のタスクを選び直す`, do not record the answer, do not mark it `abandoned`, and leave it `in-progress` (ichy-mode returns it to the list).
   - `ready` is an ASK whose interview is finished and that is waiting for implementation. If the answers contain work this project should implement and there is no SPEC yet, set `ready`. If there is nothing to implement, set `done`. The PdM (or whoever runs ichy-ask) decides from the answers. If it is not clear what the app running pistack should do, ask the user one question.
   - A `ready` ASK is set to `done` when `ichy-execute` creates a SPEC from that ASK. A `ready` ASK with no SPEC appears as a task memo in ichy-mode's no-request list.
     ```bash
     bash <skill-dir>/scripts/finalize-ask.sh "<ASK path>" --status ready     # wait for implementation; fails if any question is unanswered
     bash <skill-dir>/scripts/finalize-ask.sh "<ASK path>" --status done      # fails if any question is unanswered
     bash <skill-dir>/scripts/finalize-ask.sh "<ASK path>" --status abandoned # aborted or answers missing
     ```
   - List unanswered items and further questions under "unresolved / further questions".
6. **Show only the summary** (format below, 12 lines at most)
   - Before the summary, confirm existence and counts with the script: `bash <skill-dir>/scripts/finalize-ask.sh "<ASK path>" --check` (if anything is unanswered it exits 1 and prints the count).
   - If the file is missing, report "not created" and start again from creation (do not finish by returning only a summary).

## How to write questions

| Good | Bad |
| --- | --- |
| "If it fails, should processing stop, or continue?" | "What about saving?" |
| "Is the target only the uncommitted diff (Yes/No)?" | "Tell me the target, the tests, and the deadline" |
| "Which do you choose, A or B? One sentence of reason too" | "What do you want?" |

- Do not ask two or more things at once. If the answer is vague, rephrase that one topic as a single question.
- After writing the user's answer into the ASK, restate the point in one line before the next question (catch misunderstandings early).

## ASK file

- Append and finalize with scripts: `append-ask-answer.sh` (fill or add `Q-###`), `finalize-ask.sh` (`--status` / `--check`). Hand-written files cannot detect answers that exist only in chat.
- Front matter: `title` / `slug` / `number` / `date` / `interviewer` / `status` (`in-progress` → `ready` / `done` / `abandoned`, `ready` → `done`). `ready` / `done` / `abandoned` are closed records, and `append-ask-answer.sh` refuses to append. To reopen, `finalize-ask.sh --status in-progress`.
- Body: `## 目的` / `## 前提` / `## 質問と回答` (`Q-###` blocks) / `## わかったこと` / `## 未解決・追加で聞きたいこと` / `## 次のアクション`.
- When continuing an existing ASK, append to the same path (do not create a new file). If the topic changes, create a new title.
- `ichy-cleanup` deletes ASKs of the same slug when it deletes a session (the content is assumed to have moved into the `ichy-retrospective` RETRO). An ASK-only session with no SPEC / REVIEW is also deleted by cleanup if every ASK is `status: done` and a RETRO is saved. `ready` is not `done`, so a session of only `ready` ASKs appears in neither retrospective nor cleanup deletion.

## Stop conditions

Stop on any of the following, and return the reason and the next step.

- The questions have been answered (`status: ready` if waiting for implementation, otherwise `status: done`).
- The user aborted (`status: abandoned`, list unanswered items).
- The user does not have the answer (leave it in unresolved, and write who should be asked).

## Summary (12 lines at most)

```text
ASK: /abs/path/to/YYYY-MM-DD-<slug>-<NNN>-ASK.md
状態: in-progress | ready | done | abandoned
質問: n（回答済み n / 未回答 n）
要点: Q-001 <one line> / Q-002 <one line> / Q-003 <one line> (at most 3)
未解決: なし / <further questions>
次: なし / SPEC via ichy-execute / apply to implementation
```

Do not paste the ASK body or full answers into chat. Quote a block only when asked.

## Handoff

- To turn answers into a spec, pass the ASK path to `ichy-execute` (do not duplicate the SPEC "unresolved questions"). Close that ASK as `ready`. `ichy-execute` sets it to `done` after creating the SPEC from that ASK.
- If answers affect a review decision, pass the ASK path to `ichy-review`.
- For a split decision, return choices and trade-offs in the ASK unresolved section. Do not decide on your own.

## Do not

- Implement or fix code, review, or delete reports (`ichy-execute` / `ichy-fix` / `ichy-review` / `ichy-cleanup`).
- Invent answers, fill in unanswered items, or speak for the user.
- Finish with answers only in chat (if they are not in the ASK file, the work is unfinished).
- Start as a subagent, or commit without a request.
