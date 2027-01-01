---
name: ichy-autonomous
description: Internal skill started only by bin/ichy-durable, not a direct entry point, to prepare a durable task queue through an interactive session talk. Accept multiple items from the open-work menu and new free-form requests, finish every session-talk ASK to ready, release all session claims, and write .pistack/tmp/runs/<id>/queue without starting workers or implementation. Not distributed to user skill directories and not started from chat; overnight queues are prepared by running ichy-durable in a terminal.
---

# ichy-autonomous

An internal skill that settles decisions for several requests or unfinished tasks in dialogue first, and writes a **queue** (`<cwd>/.pistack/tmp/runs/<id>/queue`) for the unattended runner `ichy-durable` to execute in order.

This skill is not a direct entry point. It is not distributed to user skill directories. Only `bin/ichy-durable` starts it, loading the repository `skills/ichy-autonomous` with `--skill`. It is not started from a chat request. Overnight runs are prepared by running `ichy-durable` in a terminal.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, link targets, and the overnight runner). `<skill-dir>` is this skill's directory, and `<ichy-mode-dir>` is the absolute path of `../ichy-mode`.

Write reports, summaries, and ASK files in English.

## Sections inherited from `ichy-mode`

Do not copy the shared procedure into this file. Read `../ichy-mode/SKILL.en.md` and follow these sections as written.

- `## Fetch origin`: sync and stop conditions immediately after start
- `## Presenting choices`: building the list and resolving numbers (`request-menu.sh`)
- `## Session talk`: how to ask points that need a decision, and creating, appending, and finalizing an ASK
- `## Splitting into phases`: splitting a request that does not fit in one session, and creating an ASK per phase
- `## Issue numbers`: checking the number, and creating and recording an ASK even when the request has no questions
- `## Unfinished sessions`: acquiring and releasing a per-session claim (`session-claim.sh`)

## Differences from `ichy-mode`

Change only the following five points relative to the ichy-mode procedure.

1. **Accept several targets in one go**
   - Accept several numbers from the list (for example `1,3`) and several new free-form requests. Do not use the `## Presenting choices` rule that treats a multi-select answer as an instruction error.
   - Always build the list, including rebuilds, with `bash <ichy-mode-dir>/scripts/request-menu.sh build --kinds ask,resume,session --save <list file>`. Do not omit `--kinds`. Replace the `build` in `## Presenting choices` with this command.
   - Resolve numbers one at a time with `bash <ichy-mode-dir>/scripts/request-menu.sh resolve --answer "<answer>" --from <list file>`.
   - Only `ask` / `resume` / `session` rows and new free-form requests can be chosen. Other kinds do not appear in the list. If a free-form answer such as `振り返り` makes `resolve` return another kind, say it is out of scope and ask the user to choose again.
2. **Finish session talk for every task in sequence**
   - Run session talk for every task in the order received, and set every new or `in-progress` ASK to `status: ready` (except a resumed session that already has a SPEC / REVIEW and no open ASK).
   - On each question, attach the "work" summary from that task's ASK assumptions, as in step 5 of `## Session talk` in `../ichy-mode/SKILL.en.md`.
   - Even for a new request with no questions, still create an ASK (the same way as `## Issue numbers` in `../ichy-mode/SKILL.en.md`: record the request text as the answer to one question, and close with `status: ready`).
   - If a question is answered `別のタスクを選び直す`, drop only that task. Leave the ASK `in-progress` and release the claim. Leave finalized and not-yet-started tasks as they are. Continue the same procedure for a task chosen from the rebuilt list, as a replacement. Do not pass a dropped slug to `run-queue.sh create`.
   - Phase ASKs left `in-progress` after a chat split can be chosen together by several numbers (for example `1,2,3`). Ask the unanswered questions of the chosen ASKs in the chosen order, and set each to `status: ready`.
3. **Keep the order of a phase split**
   - When splitting into phases according to `## Splitting into phases`, replace that section's "questions", "closing", "scope to proceed", and "report" with what is written here. Confirming the split plan and creating an ASK for every phase (including recording the answer to the split plan) stay as in that section.
   - Ask once, in dialogue, the open points that affect the whole and were left on the phase-1 ASK with `（全体）`, before any phase-specific questions. Record the answer on every phase ASK in that turn, and remove the asked question from phase 1's unresolved list.
   - Then ask every phase-specific question in number order, set every phase ASK to `status: ready`, and put every phase on the queue in number order.
   - Do not start phase 1 and do not implement. Do not leave every ASK `in-progress`; set them `ready`. Do not tell the user to run `ichy-durable` in a terminal (you are already in the terminal dialogue).
4. **Start neither subagents nor implementation, and drop claims**
   - Do not start a subagent. Do not implement.
   - Release every claim acquired during the dialogue (before finishing, run `bash <ichy-mode-dir>/scripts/session-claim.sh release --slug "<slug>"` for each acquired slug. If a claim is left, the unattended runner that follows stops with `busy`).
5. **Create the queue, announce it, and finish there**
   - Line up the finalized target slugs in execution order, and run the following once.
     ```bash
     bash <skill-dir>/scripts/run-queue.sh create --slug "<slug1>" [--slug "<slug2>" ...]
     ```
   - On success, announce the stdout `queue=` and `next=` contents to the user as-is and finish (if `ICHY_DURABLE_RUN_ID` is set, say that the same runner will start the unattended loop after the session ends; otherwise announce the printed `ichy-durable --queue <id>` command).
   - If the user cancelled, do not call `run-queue.sh create`; only release acquired claims and finish.
   - The skill itself does not start the unattended run loop, and does not start a background process.

## Do not

- Start a subagent, write code or a SPEC / REVIEW / RETRO, or delete or commit.
- Copy or redefine the shared procedure of `../ichy-mode/SKILL.en.md` into this file.
- Finish while leaving a claim, or start the runner or a background process from inside the skill.
