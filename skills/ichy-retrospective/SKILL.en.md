---
name: ichy-retrospective
description: Distill a finished ichy session into a retrospective — decisions and reasons (ADR-ready), lessons, reusable patterns, surprises, and handoff notes — saved under .pistack/retrospecives/ before ichy-cleanup deletes the SPEC / REVIEW / ASK files. Internal skill started by ichy-mode; it is not a direct entry point. It never deletes session files; ichy-cleanup does.
---

# ichy-retrospective

From a session (the start date is the oldest date of SPEC / REVIEW that currently exist for that slug, and currently existing files are treated as one session), distill only knowledge that helps the next work and leave it in a **RETRO**. **There is one RETRO per title (same slug)**, and later sessions append to that RETRO. Write decisions in a form that can later be cut out as an ADR (background, decision, reason, impact). Deleting session files is `ichy-cleanup`'s responsibility.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, how subagents are started, model resolution, and link targets).

Write reports, summaries, and ASK files in English.

This skill is an internal skill started by `ichy-mode`; it is not a direct entry point.

## Principles

- **Stick to distillation.** Do not summarize the session body. Keep only the five classes: decisions and reasons / lessons / reusable patterns / surprises / handoff notes.
- **Decisions become ADR material.** Fill "background, decision, reason, impact" in one block per decision. Do not create ADR files themselves (out of scope).
- **Do not write anything without evidence.** Do not fill in reasons or lessons that are not written in SPEC / REVIEW / ASK. Do not make a decision a `D-###` if its reason cannot be written from the session. Leave background and impact blank when they cannot be written.
- **Do not refer to files that will be deleted.** Cleanup deletes SPEC / REVIEW / ASK after distillation. The RETRO remains. Do not write session file paths or file names in a new RETRO. The body is only sentences that can be read even without those files. Do not point back to deleted files by numbering (`NNN`) or "which report's which number".
- **Read the ASK.** If there is a `*-ASK.md` of the same slug, pick decisions, reasons, and lessons from `Q-###` answers. Do not paste answer text. Do not record paths.
- **You may read ARENA (optional).** `*-ARENA.md` of the same slug is the arena integration note (reason for the base, source of each graft, rejected parts and reasons, rubric) and the candidate-diff record. You may read it as evidence for keeping decision reasons. ARENA presence is not a target condition (do not change SPEC / REVIEW / ASK judgement). Distill a session with no ARENA as usual. Do not paste ARENA contents (full candidate-diff patches) into the RETRO.
- **Do not delete.** Do not delete SPEC / REVIEW / ASK. Only `ichy-cleanup` deletes. A RETRO is deleted only when `new-retro-file.sh` merges same-title RETROs that were split by date into the oldest one.
- **One title, one file.** Later sessions of the same title append to the existing RETRO. Do not delete or overwrite previous decisions and lessons. Skip a session that is already recorded. Use `--force` only when recreating.
- **Subagents are non-interactive.** When there is a judgement, do not stop on a question. Return one question only when there is no judgement and there is an unknown that changes behavior.
- Commits and pull requests follow `scripts/commit-mode.sh` (conditions are in `HOSTS.en.md`). For `none` and `resolved`, do not commit or push (only when requested). For `resolved`, when remaining items are 0 and the session completes, the PdM (ichy-mode) makes one commit that includes the RETRO. For `pr`, when there is a RETRO saved or updated this time, commit, push, and create a pull request even without a request. Do not create one when there is no diff. Follow existing wording, naming, and test style.

## Input

- The target session. If started alone with no name, sessions that `ichy-cleanup` judges DELETE, and sessions that are resolved but KEEP because there is no RETRO yet. An unsaved RETRO only stops deletion; it does not stop distillation. A session that is KEEP because SPEC / REVIEW are resolved and an ASK that is not `done` remains is also a target (ASK only stops deletion). A session whose latest SPEC is `ready` or `implementing` is out of scope regardless of ASK `status`, because implementation is not finished (cleanup KEEP with `SPEC not implemented`). A slug with no SPEC / REVIEW is a session only when every ASK is `status: done`. `ready` (an ASK that finished the hearing and is waiting for implementation) is not `done`, so a slug with only `ready` ASKs is not a target.
- Working directory (default is the current directory).
- `--force` (recreate the RETRO of the same session; it does not apply to another session's RETRO).
- The ASK when there is a judgement. If answers are already reflected in requirements and acceptance criteria, distill within that range.

## Procedure

1. **Fix the target**
   - If the args include a session file (`YYYY-MM-DD-<slug>-<NNN>-SPEC.md` or `-REVIEW.md`, or `-ASK.md` when the session has no SPEC / REVIEW), target only that session. Even when named, if the latest SPEC (excluding `superseded`) is `ready` or `implementing`, do not create a RETRO; report `0 sessions` and that it is unimplemented, and finish.
   - If there is no name, run the following and target the sessions on `TARGET` lines. TARGET is one line per slug; read the ASK lines that immediately follow (every ASK of that slug).
     ```bash
     bash <skill-dir>/scripts/list-retro-targets.sh
     ```
   - If there are 0 targets, do not create a RETRO; report `0 sessions` and finish.
   - If an arg path cannot be read, stop without guessing the target.
2. **Read the material**
   - Read the target session's SPEC / REVIEW and that session's ASK lines. For a session with no SPEC / REVIEW, read only the ASK. For REVIEW, look at finding `状態` and `## 対応ログ` (what was fixed, verification results). For ASK, look at `Q-###` 回答 / 確度 / 反映先. Every currently existing file of the same slug is material of the same session.
   - Do not copy read paths and file names into the RETRO. What remains in "target session" is only the slug and the session start date.
3. **Distill**
   - Split into the five classes. Number decisions `D-###` and fill "background, decision, reason, impact". Impact covers the spread to diffs, tests, operations, and compatibility.
   - Make lessons show "what to do next time in the same situation". Make reusable patterns a procedure or a decision type. For surprises, write the expectation, the actual result, and next-time preparation. Make handoff notes what the next person should read first.
   - A decision whose reason cannot be written (a principle) goes into lessons, reusable patterns, or handoff notes. Listing only decision sentences is not ADR material.
   - Do not add decisions or reasons that are not in the session. Write in one line what can be written in one line. Do not write ASK items that are not confirmed (confidence `暫定` / `未回答`) as confirmed.
4. **Save**
   ```bash
   bash <skill-dir>/scripts/new-retro-file.sh "<session file>" --porcelain [--force]
   ```
   - With `--porcelain`, stdout is one line `status=<created|appended|skipped>` TAB `slug=<slug>` TAB `path=<RETRO absolute path>` TAB `next_decision=D-###`. Do not infer the state from stderr; use this `status=`. Copy this one line as-is into the summary `RETRO:` line (see "Summary" below).
   - `path=` is the RETRO absolute path (without `--porcelain`, stdout is that path). Fill the template with the distillation result (keep the template headings).
   - If stderr prints `skip (exists): <path>`, this session is already recorded. Keep the existing RETRO and skip that session. Use `--force` only when requested.
   - If stderr prints `append: <path>`, append this session to the existing RETRO of the same title. Do not delete or rewrite existing lines. Add this session's part at the end of each section. Number decisions at the end of `## 決定と理由`, starting from the next number after the existing max `D-###` (`ichy-adr` rejects duplicate numbers). Do not count that number by hand; use stderr `next-decision: D-###` (`next_decision=` with `--porcelain`). The script counts only `### D-###` outside code fences and comments in `## 決定と理由`. The script writes `sessions` and "target session" `- 追記したセッションの開始日:`.
   - If `later-work: <slug>: <n> file(s) dated after <B> were added after the RETRO; distill only them` appears together with `append:`, those are later SPEC / REVIEW added after the RETRO was created. Read only files dated after B, and add them at the end of each section of the existing RETRO. Do not rewrite the already recorded part.
   - If stderr prints `merge: <from> -> <into>`, the script merged same-title RETROs that were split by date into the oldest one. It joins bodies in oldest-first order per section, renumbers later decisions (also renumbers `D-###` references inside `決定と理由` of the same file; template decisions that were never filled are not brought over), and deletes the other files. Body outside sections of later files, and body of files with no sections, remain at the end outside sections of the merge target. Content inside code fences is not treated as headings and is kept as-is. After the merge, follow `skip (exists)` or `append` above.
   - `--force` recreates only when the RETRO records only this one session. A RETRO that records two or more sessions fails with `refusing to overwrite a merged RETRO` and the content does not change, so that previous-session distillation is not lost. If split RETROs exist, merge first and then refuse (the merge result remains).
   - Whether a session is already recorded is decided by whether the existing RETRO's `sessions` (or `session_id` if missing; the value is `<slug>/<start date>/<min NNN>`) matches, or whether a SPEC / REVIEW with the same start date and a smaller NNN still remains (ASK when the session has no SPEC / REVIEW). For an old RETRO with no `session_id`, decide by whether `sources` intersect. If neither holds, append as a later session of the same title. Do not write `sources` in a new RETRO.
   - The session start date is the oldest file-name date among SPEC / REVIEW that currently exist for that slug, and the SPEC / REVIEW with the smallest NNN on that date is the start file (it does not depend on the date of the passed report). Currently existing files are one session, excluding later files added after the RETRO was created. ASK does not decide the start date. If a smaller NNN of the same date is added later, it remains the same session as long as the recorded start file remains. Only a session with no SPEC / REVIEW uses the oldest ASK date as the start date, and the ASK with the smallest NNN on that date as the start file. That ASK's `title` becomes the title of a newly created RETRO.
   - When cleanup KEEP with `RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh` and prints a `fix:` line (an old RETRO recorded a later start date), do not rerun retro from scratch (already recorded distillation would be doubled). Fix it with the following procedure.
     1. Run `bash <skill-dir>/scripts/fix-retro-start-date.sh <start file>`. The RETRO does not change and the command exits 3; read the stderr `undistilled:` and `next-decision:` lines.
     2. Read SPEC / REVIEW / ASK of the `undistilled:` dates, and add distillation at the end of each section of the existing RETRO (do not delete or rewrite existing lines; number decisions from `next-decision:`).
     3. Run `bash <skill-dir>/scripts/fix-retro-start-date.sh --distilled <start file>`. The RETRO start date (`session_date` / `session_id` / `sessions` / file name / body start date) is corrected to the right date.
     4. Run `new-retro-file.sh <start file> --porcelain`. If `skipped`, leave it; if `appended` (`later-work:`), distill the later files.
   - If it stops with `multiple RETROs record a moved start date` (two or more RETROs of the same slug are shifted), run `new-retro-file.sh <start file>`. It proceeds through the merge (`merge:`) and the append of the S session (`append:`). Distill only files of the immediately preceding `undistilled:` dates, and do not write already recorded dates twice. Then rerun `fix-retro-start-date.sh <start file>` and confirm `ok (matches)`.
   - If save fails, do not report that session as success. If going through the PdM, do not proceed to cleanup (set the summary state to `failed`).
   - The destination is `<cwd>/.pistack/retrospecives/<first session start date>-<slug>-RETRO.md`. If a session with an older start date is appended, the script renames to that date and also sets `session_date` to that date. Use the stdout path. Sessions are limited to a real directory of `<...>/.pistack/sessions` (symlinks and paths outside are refused). The script creates the directory. `.pistack/.gitignore` is created only when ichy-mode starts. Do not git add or write .gitignore elsewhere.
5. **Reflect**
   - Run the following at the repository root (the directory that has `scripts/verify.sh`).
     ```bash
     bash scripts/commit-mode.sh
     ```
   - When stdout is `none` or `resolved`, do not commit or push, as in the principles.
   - When stdout is `pr`, commit only the RETRO saved or updated with `--force` this time, push, and create a pull request toward the default branch. A pull request is required to put it on main. Do not create one when there are 0 targets, or when every target is skip and there is no diff. Branch names and how to create the PR follow what that runtime defines.
   - Do not include files of a session whose save failed. Saved parts may be included in the pull request. Do not turn a failure into success in the summary.
6. **Report** (12 lines at most)
   - Return each session's RETRO path and state (`created` / `appended` / `skipped` / `failed`), decision count, and unresolved items. If there was a merge (`merge:`), also return that count.
   - If a pull request was created for `pr`, add one `PR:` line to the summary. 12 lines at most overall.

## Judgement

| Session state | Default target | Reason |
| --- | --- | --- |
| `ichy-cleanup` judges DELETE, or KEEP because resolved but no RETRO yet | Target | Leave knowledge before deletion. An unsaved RETRO only stops deletion. Open low and info alone are resolved, and remain in the RETRO unresolved section (low and info appear only in old reports) |
| An unresolved REVIEW remains (unfinished writing, must-fix open, `question`, or `regression`) | Out of scope | Decisions may still change, so distillation would go stale. `regression` is a regression from a fix, and is stopped until a person decides |
| No REVIEW, SPEC only | Out of scope | The spec is not settled, and it is not yet time to clean up |
| No SPEC / REVIEW, and every ASK is `status: done` | Target | Distill even a small request the PdM finished inline. Start date is the oldest ASK file-name date |
| No SPEC / REVIEW, and an ASK that is not `done` remains (including `ready`) | Out of scope | Distilling unfinished dialogue would go stale. A `ready` ASK is not implemented yet |
| SPEC / REVIEW are resolved, and the latest SPEC is `ready` or `implementing` (cleanup KEEP with `SPEC not implemented`; ASK `status` does not matter) | Out of scope | Implementation is not finished. Decisions may still change during implementation |
| SPEC / REVIEW are resolved, the latest SPEC is neither `ready` nor `implementing`, and an ASK that is not `done` remains (cleanup KEEP with `ASK not done`) | Target | Only ASK stops deletion; distillation is not stopped. Include the ASK with confidence written |
| An unreviewed SPEC exists after a resolved REVIEW | Out of scope | The spec is still moving |
| An existing RETRO of the same title records this session (`sessions` / `session_id` match, the recorded start SPEC / REVIEW of the same start date remains, or an old RETRO's `sources` intersect) | Skip (a RETRO of one session can be recreated with `--force`; two or more sessions are not recreated even with `--force`) | Do not silently lose past distillation |
| An existing RETRO of the same title exists and does not record this session | Append | Collect decisions and lessons of the same title into one. Do not delete the previous session's part |
| Two or more RETROs of the same title exist with different dates | Merge into the oldest one, then process | Collapse the old split into one. After the merge, do not leave the other files |
| There is no RETRO of the same title (including after `ichy-adr` evaluated and deleted it) | Create new | Create it with that session's start date |
| ASK is `status: done` | Include as material | Decision reasons remain in the ASK |
| ASK is `status: abandoned` / `in-progress` / `ready` | Include as material (write confidence) | Do not write unconfirmed decisions as confirmed |

- The RETRO name and `session_date` are decided by the oldest start date among sessions that RETRO recorded (the oldest date of currently existing SPEC / REVIEW, and the smallest `NNN` among SPEC / REVIEW of that date; ASK is material and does not decide start date, title, or NNN; only a session with no SPEC / REVIEW uses the oldest ASK date and the ASK with the smallest NNN on that date) and the slug. `session_id` is the value of that oldest session, and `sessions` is the value of every recorded session. Even if session start dates of the same slug differ, append to the same RETRO. Do not overwrite a same-slug session that started on a different date. When later SPEC / REVIEW are added after the RETRO was created, append that part as a later session (`later-work:`). Even if the start point moves down while the start file remains, treat it as the same session only when a smaller NNN of the same date is added later, taking the recorded `session_id` as the source of truth (`session_date` also stays the first value). The remainder after the start file is deleted is a different session and becomes an append. Keeping a file list would become a reference to files that cleanup deletes.
- Do not write `sources` in a new RETRO (do not write file paths and file names, as in the principles).
- Overwrite an existing RETRO only when `--force` is explicit. `--force` applies only to re-distilling a RETRO that records only that session. A RETRO that records two or more sessions is refused with `refusing to overwrite a merged RETRO`. `--force` does not apply to a session that is not recorded; it becomes an append.
- `sources` intersection of an old RETRO with no `session_id` cannot distinguish "the same session" from "a different session that recreated a file of the same name" (a known limit). If unsure, do not overwrite; report skipped. When merging or appending an old RETRO that has neither `sessions` nor `session_id`, record it in `sessions` as `<slug>/<that session_date>/0` (a mark that the start file is unknown). On merge, keep the union of `sources` of every old RETRO being merged. If `sources` remain, the original session is still judged recorded by `sources` intersection (do not append twice on rerun). New RETROs do not use this intersection. If the start file of an old RETRO is gone, add `session_id` by hand to the RETRO front matter, then `--force`. The value to add is `<slug>/<that date>/<that NNN>` made from the date and NNN of the remaining SPEC / REVIEW with the smallest NNN (the value the script would create this time), and align `session_date` to the same date. If SPEC / REVIEW of the recorded `session_date` remain, use that date and the smallest NNN of that date. Search those files among SPEC / REVIEW of the same slug, not limited to the target date.
- Do not delete session files. Leave ASK and SPEC / REVIEW. A RETRO is deleted only as a merge source when split same-title RETROs are merged.
- Make a decision a `D-###` only when its reason can be written. Do not create a `D-###` whose reason cannot be written. A `D-###` whose background and impact are empty may remain.

## Do not

- Delete SPEC / REVIEW / ASK (`ichy-cleanup`'s responsibility). Delete a RETRO other than a merge source.
- Write session-file (SPEC / REVIEW / ASK) paths and file names in the RETRO. Cleanup deletes them.
- Create ADR files, have an agent renumber existing `D-###` (except the renumbering the script does on merge), or copy the session body.
- Review, fix, or implement (`ichy-review` / `ichy-fix` / `ichy-execute`).
- Delete or rewrite existing RETRO lines when appending.
- Fill in decisions, reasons, or lessons without evidence. Make a decision a `D-###` when its reason cannot be written. Commit or push without a request for `none` and `resolved`. For `pr`, fail to create a pull request when there is a diff.

## Summary (12 lines at most)

```text
RETRO: status=<created|appended|skipped> TAB slug=<slug> TAB path=/abs/path/to/retrospecives/YYYY-MM-DD-<slug>-RETRO.md TAB next_decision=D-###
状態: created | appended | skipped | failed | 0 sessions
対象: <slug>（SPEC n / REVIEW n / ASK n）
決定: D-### n
学び: n / 再利用: n / 想定外: n / 申し送り: n
未解決: なし / <what was left>
次: delete SPEC / REVIEW / ASK with ichy-cleanup (after confirming the RETRO is saved)
fix: <cleanup's `fix:` line (stderr) as-is. Only when it was fixed>
PR: <url> (only when created for `pr`)
```

- After `RETRO: ` on the `RETRO:` line, copy the one stdout line of `new-retro-file.sh --porcelain` as-is (keep the tabs; do not rewrite). A session whose save failed is `RETRO: status=failed` TAB `slug=<slug>`.
- When several sessions were distilled, repeat the `RETRO:` line per session (12 lines at most overall). Sessions of the same title share the same path.
- Do not paste the RETRO body or the session body. Show a section only when asked.

## Handoff

- When going through the PdM, proceed to `ichy-cleanup --apply` only after confirming the RETRO is saved. If retro failed, do not proceed to cleanup.
- Creating an ADR from a RETRO is separate work. Decisions can be cut out per `D-###`.
- Raising to an ADR is `ichy-adr`. The unit to pass is the RETRO `D-###`. `ichy-adr` writes only `明確` decisions into ADRs, and deletes a RETRO whose evaluation is finished. A `D-###` whose reason cannot be written drops in this step without appearing in an ADR.
- To create only a RETRO first while leaving the session, specify the session in the args. Leave deletion to a separate `ichy-cleanup` run.
