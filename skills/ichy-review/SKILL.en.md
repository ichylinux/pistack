---
name: ichy-review
description: Run a structured review (code, diff, document, plan, design) and save the full findings to a dated markdown report while showing only a short summary. Internal skill started by ichy-mode; it is not a direct entry point.
---

# ichy-review

Write the review itself to a Markdown file, and return only a summary in chat. The file is the source of truth, and agents hand work off through that file.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, how subagents are started, model resolution, whether a subagent can ask the user a question, and link targets).

Write reports, summaries, and ASK files in English.

This skill is an internal skill started by `ichy-mode`; it is not a direct entry point.

## Procedure

1. **Fix the target**
   - Decide the target and the scope. It is a file, a diff, a PR, a document, or a design. When there is a judgement, do not ask here. A judgement means the task has a `判断:` line. The value is an absolute ASK path or `なし`. If a direct review with no `判断:` line has an ambiguous scope, ask one question.
   - An explicit target wins over an unfinished session. Explicit means a path, a PR, a file, or a title that is not the unfinished session's front-matter `title`. A request with no title (`レビューして`, `続き`, `レビューして直して`, `指摘に対応して`, `実装して`) resumes. A new title is new work.
   - When there is no target, first look for an unfinished session. Follow "Unfinished sessions" below. The absolute `resume` path is that work (how it is decided is in that section). Do not start a review on `choose`. Do not start a review on `busy`. Do not proceed to uncommitted changes. Ask only when there is no `判断:` line; when the line is present, do not ask, do not guess, and return that line and finish.
   - Only when the output is `no open session`, take uncommitted changes as the default target: `git status --short`, `git diff` (unstaged), `git diff --cached` (staged), and read untracked files directly. Note that `git diff` alone does not show untracked files. Exclude `.pistack/` from the default target because it is the report destination (read it only when explicitly named).
   - Write changes the session does not cite as out of scope in the summary. Do not review them. Which paths are out of scope is decided by `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` (`<ichy-cleanup-dir>` is the absolute path of `skills/ichy-cleanup`). An `in` TAB `<path>` line is a session change, and an `out` TAB `<path>` line is out of scope. Do not treat the whole `git diff` as the target.
2. **Create the report file**
   ```bash
   bash <skill-dir>/scripts/new-review-file.sh "<review title>"
   bash <skill-dir>/scripts/new-review-file.sh "<review title>" --supersede-previous   # re-review
   ```
   - On a re-review (a previous report with the same title exists), attach `--supersede-previous`. The script marks the previous report (the latest non-superseded REVIEW of the same slug, in NNN order) `superseded` and writes it into the new report's `supersedes`. stderr `supersede: <previous absolute path>` is the previous report, and the `## 対応ログ` read in "Re-review classification" is that file. `fix-log: yes` means the action log has entries. If the previous report has no `status:` line, exit 1 and create nothing.
   - Run it at the review target's project root (do not `cd` into the skill directory).
   - Immediately after creation, before starting the review, rewrite front-matter `target` and `scope` to the actual target and scope (PR number, path, commit, and so on: values that identify the target by themselves). If the run stops midway, a resumed run can still read the target. Leave the summary placeholder until the review is finished. `written: no` marks a draft. Do not change it by hand (`finish-review.sh` at the end of step 4 sets `yes`).
   - Note the path that is printed. The destination is `<cwd>/.pistack/sessions/`. The writer creates the directory automatically. `.pistack/.gitignore` is created only when ichy-mode starts. Do not git add or write .gitignore elsewhere. Cleanup does not use git tracking as a deletion condition.
   - Format: `YYYY-MM-DD-<slug>-<NNN>-REVIEW.md`. `slug` is the normalized title, **at most 40 characters (the rest is truncated)**. `NNN` is **the max NNN of SPEC and REVIEW for the same title (same slug), plus 1** (counted only inside the destination `.pistack/sessions/`). The sequence is shared with SPEC, so a REVIEW after `001-SPEC` is `002-REVIEW`. A different title is a different session and starts at 001.
   - The old format `YYYY-MM-DD-REVIEW-<slug>-<NNN>.md` is **not searched** (no backward compatibility).
   - Files left in `tmp/pistack` are not read, and `mv tmp/pistack/* .pistack/sessions/` keeps the sequence.
   - Do not assemble the file name yourself. Use the script.
3. **Review**
   - Read the target to the end. Do not write by guesswork; show evidence as `path:line`.
   - Viewpoints: correctness, boundary conditions, error handling, security, performance, readability, tests, consistency with existing conventions.
   - Make a finding only when you can show a concrete failure scenario. A failure scenario is a path from an input or state to a wrong result, a crash, or a convention violation. Do not write things that are only "this would be better". If you cannot show a scenario, do not make a finding at any severity.
   - If source comments, identifiers, or literals contain pistack `Q-###` or `R-###`, make a finding. The proposed fix removes the ID. Do not copy IDs into source.
   - For a document or design: consistency with the purpose, gaps, contradictions, ambiguity, feasibility, impact.
   - Look at tests for "are they enough", not "do they exist". Do not make human UAT the default verification (see "Tests and UAT" below). When the SPEC `kind` is `bugfix`, also use "Additional viewpoints for a bug fix".
4. **Fill in the report**
   - Adjust front-matter `target` and `scope` to the range you actually saw. Do not count `severity` and `status` by hand. `finish-review.sh` in "Record that writing is finished" below writes values computed from block headings and states. Use stdout `critical=` / `high=` / `medium=` and `status=` for the summary counts and verdict. The `status` rules below are the rules this command computes.
   - Write findings as `### R-001 [high] title`, one block per finding, numbered from `R-001`. Sort by severity. Each block has `- 観点:` / `- 場所:` / `- 問題:` / `- 失敗シナリオ:` / `- 根拠:` / `- 修正案:` / `- 確認方法:` / `- 状態:`. `- 失敗シナリオ:` is required and must not be empty (the template is inside the HTML comment of `new-review-file.sh`). On a re-review (a previous report with the same title exists, and a fix landed in between), also put `- 分類:` (see "Re-review classification" below).
   - If there are no findings, write "指摘事項: なし". `finish-review.sh` sets `status` to `ok`.
   - Front-matter `status` (the report as a whole): `open` = unresolved findings remain / `ok` = no findings / `partial` = ichy-fix in progress / `fixed` = no open findings (handling complete) / `superseded` = replaced by a new report. Distinct from each finding's `状態` (open / fixed / wontfix / question / regression). If any regression (from a fix) finding exists, set the report-wide `status` to `partial`.
   - When there is a judgement, do not write state question. Do not raise a finding whose proposed fix is only to ask the user. Places that differ from the ASK answers are open findings. A behavior change with no answer in the ASK is also an open finding, and the proposed fix is `現状維持`. A direct review with no `判断:` line may use state question.
   - Leave items you cannot write blank (do not invent).
   - **Record that writing is finished**: after you have seen the whole target and written findings, the summary, tests / UAT, and every other section, run the following once, at the end. Run it even when there are 0 findings.
     ```bash
     bash <skill-dir>/scripts/finish-review.sh <report>
     ```
     It writes `severity` and `status` with the same calculation as ichy-fix's `list-findings.sh --sync-frontmatter`, and sets front-matter `written` to `yes`. Do not run it midway. Until it runs, the report is treated as unfinished even if findings are written, and neither `fix` nor cleanup proceeds. `list-findings.sh --sync-frontmatter` does not change `written`, so it is not a substitute. If exit is not 0, do not report that writing is finished.
5. **Show only the summary**
   - The display is 12 lines at most.
   - Always include: the report absolute path, counts by severity, the top 3 (`R-### [severity] one-line summary`), and the overall verdict. If there are other unfinished sessions or out-of-scope changes, also write those names.
   - Do not paste finding details or the full fix patch into chat. Quote a block only when the user asks.

## Severity

| Severity | Meaning |
| --- | --- |
| critical | Fix immediately. Data loss, security, breaking change |
| high | Must fix before merge/adoption |
| medium | Fix in the next work unit |

There are only these three severities. Do not make optional improvements or reference information into findings, and do not create a reference column. low and info remain only in old reports; do not write them in new reports.

## Re-review classification (regression and new)

On a re-review where a previous report with the same title exists and ichy-fix then put in a diff, classify each newly found finding as one of the following and write it on the `- 分類:` line.

- **Regression (from the fix)**: the cause is inside the fix diff. The fix broke behavior in the "files touched" of the previous report's `## 対応ログ`, or in the range that fix changed, or the fix introduced a new defect. As evidence, write the relevant line of that diff (`path:line`).
- **New (unrelated to the fix)**: the cause is outside the fix diff. A previous miss, a problem that was already there, or a problem found unrelated to the fix.

Decide by whether the cause is in the fix diff. Do not call something a regression only because it was found after the fix. When unsure, classify as new and write the relation to the fix diff in the evidence.

- Write a regression finding as `- 状態: regression`. `regression` is a mark that ordinary ichy-fix does not fix, and that ichy-mode either tries a regression re-fix once or stops the loop (not counted).
- If a finding that was a regression in the previous report (including one that a regression re-fix set to `fixed`) still holds, also classify it as a regression, and write `- 状態: regression` and `- 前回: R-###`. A defect newly introduced by the re-fix diff is also a regression.
- Write a new finding as `- 状態: open` as usual.
- A first review does not write a classification line.

On a re-review, when the same defect as a previous-report finding still holds, put `- 前回: R-###` (the ID in the previous report) on that block of the new report. Numbers are reassigned, so they may not match the previous numbers. Do not write it for a different defect from the previous one. Even if the number string is the same, do not write it unless it is the same defect. A first review does not write it. ichy-mode's `loop-next.sh` uses only this line to check whether the same finding as the previous loop remains.

## Tests and UAT

**Principle: do not assume manual UAT. Cover checks that can be automated with automated tests.** "The agent ran it in simulation and confirmed" and "a person looks at the screen" are not substitutes for automated tests.

Procedure:

1. For each changed behavior, first decide whether it can be automated.
2. Of those that can be automated, raise as findings only those that meet the scenario criteria below, with the layer stated (unit / integration / e2e, and the target and expected result). If tests already exist, list only the missing cases.
3. Leave only what cannot be automated (appearance, subjective UX, behavior specific to real devices or external services, final confirmation of irreversible operations, and so on) to UAT, and write **why it cannot be automated** and the procedure.

A finding with viewpoint `tests` is raised only when a changed behavior or error case has no test and you can show a concrete scenario in which a bug slips through. Missing tests alone are not a finding. There is no minimum count. Typical cases where a scenario can be shown:

- There is no automated test for a changed behavior, and a change that breaks that behavior would pass
- Error cases, boundaries, permissions, or recovery on error are untested, and a wrong result or crash there would not be detected
- Tests mock too much and do not go through the real usage path, missing a defect on the production path
- The check can be reproduced by an automated test but depends on a manual check or visual UAT, so regressions cannot be detected

Start the finding title with "テストケース不十分", write the path of the slipping bug in `- 失敗シナリオ:`, and also write: the automated test to add (layer, case, expected result) / the remainder that cannot be automated and why / the operation and pass condition if checking manually. Summarize the overall policy (what to automate, what to leave to UAT) in the report's `## テスト / UAT`, and write only the delta on the finding side.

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

## Additional viewpoints for a bug fix

Use this only when the latest SPEC of the target session has `kind` `bugfix`. Add it to the usual viewpoints. Do not use it for `feature`, a SPEC without `kind`, or a review with no SPEC.

- Repro test: Is there a test that reproduces the reported symptom, fails on code before the fix, and passes after the fix?
- Cause: Does the fix address the cause, not only hide the symptom? Is the same cause absent elsewhere in the SPEC scope?
- Regression check: Is unchanged behavior covered by automated tests that pass?
- Reason automation was ruled out: Can the target project's tests really produce the symptom? Do the SPEC repro steps and manual-check operation and pass condition exist?

- Confirm failure before the fix from the SPEC section 「不具合の再現と回帰」 or the previous report's handling log. When the record is missing or doubtful, extract a commit without the fix with `git archive` into a temporary directory, copy only the repro test into it, and run it there. Do not revert changes in the working tree.
- When automation is possible but there is no repro test, or the repro test passes before the fix, raise a `tests` finding at `high`. In `- 確認方法:`, write that it must fail before the fix and pass after.
- When the record is missing but you ran and confirmed failure and success, do not raise a finding.
- When the reason automation is impossible, repro steps, and manual check are all present, do not raise a finding for missing automated tests or unperformed manual checks. Write unperformed manual checks under `## テスト / UAT`.
- When reviewing a SPEC document whose `status` is not `implemented`, do not raise a finding for empty before/after results.
- Regression check here is not re-review regression (from a fix). Shortfalls under this viewpoint are normal `open` findings, not `regression`.

## Unfinished sessions

When there is no target, run this at the project root.

```bash
bash <ichy-cleanup-dir>/scripts/pick-resume-session.sh
```

`<ichy-cleanup-dir>` is the absolute path of `skills/ichy-cleanup`. No args, `.pistack`, `.pistack/`, and `./.pistack` mean `<cwd>/.pistack/sessions`. Do not create the directory.

stdout is `no open session`, one `resume` line, `choose` and following lines, or `busy` and following lines. Only this command decides resume. This command does not acquire a claim.

`no open session` means there is no unfinished work, or the directory is missing.

`resume` is the one item to continue. After the tab are the state, slug, and absolute path of the resume file. If there is one unfinished item, resume that one even if the work tree is clean or the file is tracked. When there are several unfinished items, `resume` is only when exactly one session has an uncommitted diff. Do not switch to a newer clean session. Take that absolute path as the target. Read `list-open-sessions.sh` only to write the names of other unfinished sessions. Write slug and state in the 12-line summary. Do not take them as the target. Do not start them. Do not run them in parallel.

`choose` stops. Either no session has an uncommitted diff, or two or more sessions do. Do not start the review. Do not pick the newest row. Do not default to `clean`. Each following line is state, slug, `dirty` or `clean`, and absolute path. Only when the task has no `判断:` line, ask one question with those lines as choices. The user's answer picks a path. The chosen row continues the same way as `resume` of that state. When there is a `判断:` line, do not ask, do not guess, and return that line and finish.

When `resume` is `review-open` and `bash <ichy-cleanup-dir>/scripts/review-state.sh <resume file>` is `state=unfinished`, it is a draft report. Findings may already be written. Do not create a new report; finish that file ("Continuing a draft" below). The target is decided by the latest SPEC of the same slug if there is one, the same way as `spec-pending` below, from the SPEC `status`. If there is none, use that file's `target` and `scope` (when `target` is not `TBD`), and if that is also missing, the previous report in `supersedes` and the paths it cites. If none of those exist, do not review, do not rewrite the file, and return that the target is unknown and finish. Do not guess the target from uncommitted changes or the title. If `supersedes` has a previous report, also check each previous `R-###` as a re-review.

**Continuing a draft**: also follow this when the task `前提` has a "書きかけのレポート" path.

- The file does not show how far the review got. Do not stop at the range of findings already written; review the whole target.
- Do not delete existing finding blocks, and do not renumber them. Do not write the same defect under another number. Fill missing items of a truncated block. Close unclosed comments or code fences.
- Check whether existing findings still hold; for those that do not, do not delete them, set `- 状態: wontfix`, and add the reason to `- 根拠:`. Return a `fixed` / `wontfix` finding to `open` only when it still holds.
- Add new findings from the next number after the max. You need not re-sort by severity in this case.
- At the end, run `finish-review.sh` from step 4.

Otherwise, when `resume` is `review-open`, re-review. Create a new report, and keep front-matter `title` the same as the resume file. Check each `R-###`. The target is that report and the paths it cites. That target remains even if the work tree is clean.

When `resume` is `spec-pending`, read the SPEC `status`.

- `draft`, `implementing`, `blocked`, and `ready` review the SPEC as a document.
- `implemented` reviews the SPEC and the paths written in its "implementation notes". Do not make an empty review even if the work tree is clean.

On `resume`, if an ASK of the same slug is `status: done` or `status: ready`, do not redo session talk. If `status: in-progress`, continue that ASK. Do not create another ASK. Same slug means the resume-line slug matches the slug in the `*-ASK.md` file name.

`busy` is when there is one or more unfinished items and every one of them is held by another run. Line 1 is only `busy`. Each following line joins `busy`, state, slug, absolute path of the resume file, and `host:owner` with tabs. `host` is the claim host name, and `owner` is the claim session ID. Names follow `HOSTS.en.md` "Session ID". Do not start the review. It is not `no open session`. When only some are held, treat only the unheld sessions as `resume` and `choose` as before.

A claim is at `<cwd>/.pistack/claims/<slug>.claim`. Lifetime is TTL from `heartbeat_at`, default 1800 seconds, overridable with `ICHY_CLAIM_TTL_SECONDS`. On another host, do not steal automatically while `child_running` is `1` even after TTL. On the same host, a dead pid means expired. Only ichy-mode `--steal` or `ICHY_SESSION_STEAL=1` steals and continues. This skill does not acquire a claim. Do not use `--steal` or `ICHY_SESSION_STEAL`.

## Re-review and handoff

- To re-review the same subject, create a new numbered file with `new-review-file.sh "<review title>" --supersede-previous`. The script writes the old file's `status` as `superseded` and the new file's `supersedes` as the old file name. Do not rewrite by hand. Without the flag, `new-review-file.sh` does not write `supersedes` and does not change the old report's `status`.
- Another agent reads the report and acts. Do not rewrite finding bodies; append to `## 対応ログ`, and update the finding's `状態` from `open` to `fixed` / `wontfix` / `question`. `regression` is changed to `fixed` by ichy-fix only when ichy-mode listed the ID in a regression re-fix. Otherwise it stays until a human decides and a new review is made.
- If the request is "confirm the previous review's handling", read the existing report, verify each `R-###` state, and write the result in a new report.
- When every REVIEW of the session (same title) is resolved, clean `<cwd>/.pistack/sessions/` with `ichy-cleanup`. REVIEW and SPEC are deleted together. A session with an unresolved REVIEW, and a session that contains a SPEC other than `superseded` (a spec-only session not yet reviewed, or one created after a resolved REVIEW), are not deletion targets. A spec-only session whose SPECs are all `superseded` is a deletion target.

## Notes

- Write in English.
- Do not write "confirmed" for a target you did not review. List unverified items under `## 未確認・前提`.
- Put reports in `<cwd>/.pistack/sessions/`. The skill does not git add.
