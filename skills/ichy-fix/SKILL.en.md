---
name: ichy-fix
description: Read an ichy-review markdown report and resolve open findings — implement fixes and tests, verify, and update the report. Internal skill started by ichy-mode; it is not a direct entry point. Re-review or verifying whether fixes landed is ichy-review, not ichy-fix.
---

# ichy-fix

Take the review report as the only input, and actually fix findings whose `状態` is `open`. The report is the source of truth for what to fix; do not widen the scope on your own.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, how subagents are started, model resolution, whether a subagent can ask the user a question, and link targets).

Write reports, summaries, and ASK files in English.

This skill is an internal skill started by `ichy-mode`; it is not a direct entry point.

## Procedure

1. **Identify the report**
   ```bash
   bash <skill-dir>/scripts/list-findings.sh          # with no args, the latest *-REVIEW.md in <cwd>/.pistack/sessions
   bash <skill-dir>/scripts/list-findings.sh <report.md> --all
   bash <skill-dir>/scripts/list-findings.sh <report.md> --must-fix # of --open, severity other than low / info
   bash <skill-dir>/scripts/list-findings.sh <report.md> --regression # findings in state regression (regressions from a fix; not counted; only a regression re-fix repairs them)
   bash <skill-dir>/scripts/list-findings.sh <report.md> --question   # findings in state question (not shown by --open or --must-fix)
   bash <skill-dir>/scripts/list-findings.sh <report.md> --strict   # warn on missing/empty location, problem, or state. Also warn when the state is not open/fixed/wontfix/question/regression (exit is unchanged)
   bash <skill-dir>/scripts/list-findings.sh .pistack --include-closed # include superseded in the selection
   ```
   - Output is TSV of `ID / severity / state / title`. When a directory is given, skip `status: superseded` and pick the newest mtime (`fixed` / `ok` and so on are not excluded and may be picked. If `--open` is empty, you may return that no action is needed). Same-second ties break by file-name dictionary order. No args, `.pistack`, `.pistack/`, and `./.pistack` search `<cwd>/.pistack/sessions/` non-recursively. Auto-selection targets only `*-REVIEW.md`; `*-SPEC.md` in the same directory is out of scope (do not touch it). If the directory is missing, finish with `not found` and do not create the directory. `tmp` is a directory named `tmp`. The destination is `<cwd>/.pistack/sessions/`. The writer creates the directory automatically. `.pistack/.gitignore` is created only when ichy-mode starts. Do not git add or write .gitignore elsewhere. Cleanup does not use git tracking as a deletion condition.
   - `--strict` warnings cover only unresolved blocks for `--open` and `--must-fix` (`--must-fix` excludes low / info). `--all` checks every block (unknown state values always warn on stderr).
   - An explicit path is read without name checks (because it is read-only). `cleanup-reviews.sh`, which deletes, requires the new-format name even for an explicit path. This asymmetry is intentional.
   - **exit 3** is not an error; it is the normal case of "the report has 0 `### R-###` finding blocks" (including an unfilled template). In that case you may return that no action is needed.
   - When several reports exist and the target is ambiguous, if there is no `判断:` line, do not guess; ask one question. When there is a judgement, do not ask. A judgement means the task has a `判断:` line. The value is an absolute ASK path or `なし`. If the task has an input report, use it. Otherwise take the latest REVIEW from the list-findings default, and write that choice as `現状維持` in the action log.
   - Do not touch findings whose `状態` is `fixed` / `wontfix` / `superseded` / `regression`. `regression` marks a regression from a fix; it appears in neither `--open` nor `--must-fix`. If you find one, write in the action log that a regression remains so a human must decide, and return the report still `partial`. A human, or a new review, repairs it. The only exception is the "regression re-fix" below.
   - **Regression re-fix**: only when the task `今回の範囲` contains `回帰の再 fix: <ID>, ...`, fix the listed IDs whose `状態` is `regression`. Do not touch regressions that were not listed. Also fix `open` findings in the same report in this one pass, under the usual rules. Before fixing, read the previous REVIEW action log in `前提` and confirm what the previous fix changed and broke. Do not undo findings the previous fix repaired. A regression that you fixed and verified becomes `fixed`. A regression you could not fix stays `regression`, not `wontfix` or `question`, and write the reason in the action log.
2. **Check against the current files**
   - The report is a snapshot from when it was written. Re-read each finding's `場所` (`path:line`) and confirm it still holds.
   - If it is already resolved, do not change code; set `状態: fixed` and write "already resolved at the diff" with evidence in the action log.
   - If the assumptions collapsed and you cannot decide, and there is no `判断:` line, set the state to question and return the question. Do not mark `wontfix` on your own. When there is a judgement, do not set state question. Set `fixed` only when you changed code. When you do not fix, set `wontfix` and write the ASK `Q-###` or `現状維持` in the reason.
3. **Fix**
   - Fix each finding with the smallest change. Do not mix in refactors, formatting, or dependency updates outside the findings.
   - Do not write in source a rationale that can be traced only inside a pistack session. Do not leave `Q-###` or `R-###` in comments, identifiers, or literals.
   - When you write an invariant, do not attach that ID. In the action log and in a requested commit message, write IDs as before.
   - If several findings touch the same place, you may fix them together, but write the action log per ID.
   - For a test finding, do nothing except "add an automated test". If you substitute a manual check or visual inspection, treat it as unresolved.
   - Severity handling. `critical` and `high` are required. Fix `medium` in this work unit. `low` and `info` appear only in old reports (ichy-review now writes only critical / high / medium). Fix an old report's `low` if you can. When there is no `判断:` line, turn an old report's `info` into question.
   - When there is a judgement, do not leave `info` as question. Close open findings as `fixed` or `wontfix`. Write the ASK `Q-###` or `現状維持` in the reason. Do not mark `fixed` a finding whose code you did not change.
4. **Verify**
   - Run the report's `確認方法` / `合格条件` as written. If an existing test suite exists, always run it (for example `./scripts/verify.sh` at the repository root).
   - In a repository where CI runs the full test set, run only tests related to the change. Pick related tests roughly, for example by grepping the names of changed files. If there is no CI, or you do not know whether CI runs the full set, run everything. Write the range you ran in `## 対応ログ`.
   - Write "unverified" for checks you could not run. Do not mark `fixed` by guesswork.
**Test resource locks**

When a test uses something shared with other runs on the same host (a DB, a fixed port, a shared temporary file, and so on), take a lock before the test and release it afterwards. Do not take a lock for a test that does not use such a resource. Follow the name in the target project's documents if there is one; otherwise use `db-<database name>` for a DB and `port-<number>` for a port. When you cannot identify the resource, or you need two or more, use `--project` (taking them one by one can deadlock).

Combine acquire, test, and release in one shell call in the working directory. Replace `<ichy-mode-dir>` with the absolute path of `skills/ichy-mode`.

```bash
bash <<'EOF'
lock="$(bash <ichy-mode-dir>/scripts/resource-lock.sh acquire --resource <name> --pid "$$")" || exit
trap 'bash <ichy-mode-dir>/scripts/resource-lock.sh release --token "$lock"' EXIT
<test command> </dev/null
EOF
```

- `--pid "$$"` makes this shell the owner. The lock expires even if the shell is killed. `</dev/null` is attached so the test does not read the rest of the script as stdin.
- The wait is at most 300 seconds by default. `ICHY_TEST_LOCK_TIMEOUT` can change it. The tool time limit must be longer than the wait plus the test.
- On exit 124 (wait limit) and exit 3 (sqlite3 missing or too old), do not run the test without the lock. Mark that test "unverified" and write the stderr reason.
- The example returns the test exit code, and leaves no lock whether it succeeds or fails.

5. **Update the report**
   - You may rewrite only the following three things. **Do not edit the finding body (title, problem, evidence, proposed fix).**
     - Change each block's `- 状態: open` to `fixed`, `wontfix`, or `question`. When there is a judgement, do not use question. Only IDs listed in a regression re-fix may change `- 状態: regression` to `fixed`.
     - Append to `## 対応ログ` (date / ID / what you did / verification command and result / files touched)
     - Front-matter `status` (including the `severity` counts that `--sync-frontmatter` writes at the same time). Do not change `written` (the mark that the review is finished). Do not run ichy-review's `finish-review.sh` either
   - The report-wide `status` **follows the ichy-review definition** (`open` / `ok` / `partial` / `fixed` / `superseded`). If remaining open is 0, `fixed`; if some remain, `partial`; if none moved, leave `open`. If any regression remains, `partial`. Do not change `superseded`. Do not decide by hand; after rewriting each block's `状態`, run `bash <skill-dir>/scripts/list-findings.sh <report.md> --sync-frontmatter` so this rule's `status` and `severity` counts are written. Use stdout `open=` as the remaining-open count in the summary.
   - Use `wontfix` only when the reason is clear. Always write the reason in the action log.
   - Leave the report in `<cwd>/.pistack/sessions/`. The skill does not git add. Delete test output from `new-review-file.sh` after the work (because it is an auto-selection target).
6. **Return the summary**
   - 12 lines at most. Write the IDs you handled and the result, the verification you ran and the result, and the remaining open count. Only when there is no `判断:` line, also write remaining question content.
   - Do not paste the full patch or finding text. Show the relevant place only when asked.

## Do not

- Mix in improvements that are not in the report (if you notice one, write it as an "additional find" in the action log and leave it for the next review)
- Mark `fixed` without verifying
- `git commit` / `git push` (only when requested. In that case, one finding = one commit, and include `R-###` in the message. When the task has an `Issue:` line, build the fix commit subject with `issue-refs.sh subject` and append `(refs #<number>)` (`HOSTS.en.md` "Commits and pull requests"). If there is no such line, do not append it. Do not append it to a report-only commit)
- Re-review the report itself (that is `ichy-review`'s job)

## Meaning of states

| State | Meaning |
| --- | --- |
| open | Not yet handled |
| fixed | Fixed and verified |
| wontfix | Decided not to handle (reason required) |
| question | A decision or information is needed. Use only when there is no `判断:` line, and return it to the requester or reviewer |
| regression | A regression from a fix (written by ichy-review). A stop mark. This skill does not change the state and does not fix it. The exception is an ID the task listed as `回帰の再 fix:`; after fixing it, set `fixed` |

## Handoff

- If a re-review is needed after the fixes, run `ichy-review` with the same title (the new report is numbered, and the old report becomes `superseded`).
- If the request is "confirm the previous review's handling", use `ichy-review`, not this skill.
- When the report is no longer needed, delete it together with the SPEC via `ichy-cleanup` (a session with remaining REVIEW `open` is out of scope. SPEC `状態` is not used for the resolved check).
