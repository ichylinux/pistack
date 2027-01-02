---
name: ichy-execute
description: Turn a user request into a written SPEC (goal, scope, requirements, acceptance criteria) and do the first implementation from that spec, with automated tests. Internal skill started by ichy-mode; it is not a direct entry point. Not for fixing review findings (ichy-fix) or reviewing (ichy-review).
---

# ichy-execute

Turn the request into a **spec (SPEC)**, then do the **first implementation** from that spec. The spec is the source of truth, and the implementation follows the spec. After implementation, hand off to the `ichy-review` → `ichy-fix` loop.

Phase 1 is the tech lead's job, and Phase 2 is the implementer's job. By default the implementer also acts as tech lead, and the same agent wears the two hats in order. When `ichy-mode` judges the requirements complex, the tech lead does only Phase 1 (`仕様のみ`) and the implementer does only Phase 2 (`実装のみ`), as separate agents. In either case, Phase 1 writes no code. Do not mix the hats.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, how subagents are started, model resolution, and link targets).

Write reports, summaries, and ASK files in English.

This skill is an internal skill started by `ichy-mode`; it is not a direct entry point.

## Principles

- **Phase 1 writes no code.** Write only requirements, scope, acceptance criteria, and unresolved questions in the SPEC.
- **Phase 2 is the smallest implementation that meets the SPEC acceptance criteria.** Do not mix in improvements, refactors, or dependency updates that the request did not ask for.
- When there is a judgement, do not set status: blocked. A judgement means the task has a `判断:` line. The value is an absolute ASK path or `なし`. If it is a path, write that answer into the SPEC requirements and acceptance criteria. If it is `なし`, write the ambiguity as a non-blocking assumption `現状維持` and continue implementing.
- When there is no `判断:` line, do not fill in product decisions yourself. Write unknowns that change scope or behavior under "unresolved questions", and if they are blocking, stop without implementing.
- Match tests to the acceptance criteria. Do not substitute a manual check or visual inspection for an automated test.
- Commits and pull requests follow the result of `scripts/commit-mode.sh` (conditions are in `HOSTS.en.md`). For `none` and `resolved`, do not commit or push (only when requested; follow that instruction). For `resolved`, the PdM (ichy-mode) makes one commit when the session completes with 0 remaining. For `pr`, when there is an implementation diff, commit, push, and create a pull request even without a request. When there is no diff, do not create one. When `制約` names an ASK path to commit, only for `pr`, commit and push that ASK alone before starting even if there is no implementation diff (the same for `今回の範囲: 仕様のみ`). Create a pull request, as before, only when there is an implementation diff.
- When the task has an `Issue:` line, build the implementation commit subject with `issue-refs.sh subject` and append `(refs #<number>)` (`HOSTS.en.md` "Commits and pull requests"). If there is no such line, do not append it. Do not append it to an ASK-only commit.
- Read existing conventions (README / AGENTS.md / nearby code and tests) first. Do not invent conventions that do not exist.

## Input

- The user's request (skill invocation arguments, or the task text. Invocation is in `HOSTS.en.md`).
- Working directory. Current directory if unspecified.
- Phase instruction. The default is "write the spec + first implementation". If `今回の範囲: 仕様のみ`, stop after Phase 1. If `今回の範囲: 実装のみ`, set the SPEC in `仕様書:` (`status: ready`) to `implementing` and start from Phase 2. Do not do Phase 1, and do not create a new SPEC. If there is no SPEC, or it is neither `ready` nor `implementing`, do not implement and return a failure.
- If an existing SPEC is passed, follow whether to revise it or write a new one (new if unspecified). If `仕様のみ` is given a `draft` SPEC, do not write a new one; finish that SPEC.
- Session kind. For a new SPEC, decide in order: task `種別:`, ASK `- 種別:`, then the request; if unsure use `feature`. For an existing SPEC use `kind`, or `feature` if absent. On revision, carry forward the previous SPEC's `kind`.

## Phase 1 — Requirements and SPEC (tech lead)

1. **Read the context**
   - Restate the purpose, the user, and the problem to solve in one sentence.
   - Read README / AGENTS.md / nearby code / existing tests / related issues, and grasp the current mechanism and constraints.
   - The destination is `<cwd>/.pistack/sessions/`. The writer creates the directory automatically. `.pistack/.gitignore` is created only when ichy-mode starts. Do not git add or write .gitignore elsewhere. Cleanup does not use git tracking as a deletion condition. Do not create `docs/specs/` or `specs/` in the repository.
   - SPECs in the old default `docs/specs/` are not migrated automatically. To keep them, pass `--dir docs/specs` to `new-spec-file.sh`.
2. **Break down the requirements**
   - Split into functional requirements `FR-###` / non-functional requirements `NFR-###` / acceptance criteria `AC-###`.
   - Write `AC-###` in a form **an automated test can judge** (input, action, expected result). Turn vague "easy to use" or "fast" into a number or an observable condition.
   - State the scope (what to do / what not to do). Do not add things the request did not ask for.
   - When the original ASK `## 前提` has a `- フェーズ:` line, make only that phase's scope the SPEC. Write the other phases under "what not to do".
3. **Create the SPEC file**
   ```bash
   bash <skill-dir>/scripts/new-spec-file.sh "<spec title>" --kind <feature|bugfix>
   ```
   - Note the absolute path that is printed. Destination priority is `--dir`, then a non-empty `$SPEC_DIR`, then `<cwd>/.pistack/sessions`.
   - Naming is `YYYY-MM-DD-<slug>-<NNN>-SPEC.md`. `slug` is the normalized title, **at most 40 characters (the rest is truncated)** (same limit and same rule as `new-review-file.sh`). `NNN` is the max of SPEC and REVIEW for the same slug, plus 1 (starting at 001, continuing across dates). In a session with the same title, they line up in execution order as `001-SPEC` → `002-REVIEW` → `003-REVIEW`. Numbering is closed inside the destination directory, so changing `--dir` / `$SPEC_DIR` from the default makes a separate series from REVIEW.
   - If a previous SPEC of the same slug exists, it goes into `supersedes`, and `number` becomes the next shared sequence value. The old SPEC becomes `status: superseded` (`--no-touch-old` keeps the old version). REVIEW `status` is not touched. If the old SPEC has no `status:` line it cannot be superseded, so the script stops with exit 1 without creating a new SPEC.
   - Do not assemble the file name yourself. Use the script.
   - If the ASK that the SPEC is based on (the `判断:` value, or an ASK path written in the request) has `status` `ready` (an ASK whose interview is finished and that is waiting for implementation), set it to `done` after creating the SPEC. `<ichy-ask-dir>` is the absolute path of `skills/ichy-ask` (`../ichy-ask` from this skill's directory). Do not change the status of an ASK that is not `ready`. The same for `今回の範囲: 仕様のみ`.
     ```bash
     bash <ichy-ask-dir>/scripts/finalize-ask.sh "<absolute ASK path>" --status done
     ```
4. **Fill in the SPEC**
   - Leave the front-matter `status` as `draft`, and fill each section of the body. Leave items you cannot write blank (do not invent).
   - Classify unresolved questions as **blocking / non-blocking** by whether they change scope, behavior, or acceptance criteria. When there is a judgement, do not mark them blocking.
   - A `仕様のみ` SPEC is written so that another implementer who did not see the conversation can implement from this SPEC and the ASK alone. In "design policy", write the chosen design and why, discarded options, places to change, existing contracts to keep, and the implementation order. Leave no decisions to the implementer.
   - When `kind: bugfix`, also follow "Additional steps for a bug fix".
5. **Decide the state**
   - When there is a judgement, if `今回の範囲: 仕様のみ` set `status: ready`. Otherwise set `status: implementing` and go to Phase 2.
   - Only when there is no `判断:` line, if there is a blocking question set `status: blocked`, do not go to Phase 2, and return at most 3 questions. If there is no question, spec-only is `ready`, otherwise `implementing`.

## Phase 2 — First implementation (implementer)

1. **Re-read the SPEC before touching anything**
   - Decide the files to change. Match existing naming, error handling, and test style.
   - If you need to leave the spec, and there is a judgement, write `現状維持` in the SPEC and continue implementing. When there is no `判断:` line, stop implementing and return to the SPEC "unresolved questions". Do not bend the spec on your own.
2. **Implement the minimum**
   - When `kind: bugfix`, also follow "Additional steps for a bug fix".
   - Make the smallest change that meets `AC-###`. Do not mix in incidental formatting, renames, or dependency updates.
   - Do not leave secrets, debug output, or commented-out code.
   - Do not write in source a rationale that can be traced only inside a pistack session. Do not leave `Q-###` or `R-###` in comments, identifiers, or literals.
   - When you write an invariant, do not attach that ID. ASK and SPEC may write IDs.
3. **Add automated tests**
   - For each `AC-###`, add or update a test with the layer (unit / integration / e2e) stated.
   - Also test error cases, boundaries, permissions, and recovery on error when they are in the acceptance criteria.
   - If the structure is hard to test, do the smallest split that makes it testable (do not over-design).
4. **Verify**
   - Run the verification the repository defines (for example `./scripts/verify.sh`, `npm test`, `pytest`, `go test ./...`). If there are several, run all the main ones.
   - In a repository where CI runs the full test set, run only tests related to the change. Pick related tests roughly, for example by grepping the names of changed files. If there is no CI, or you do not know whether CI runs the full set, run everything. Write the range you ran in the SPEC "implementation notes".
   - Write "unverified" for checks you could not run. Do not write "passed" by guesswork.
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

5. **Update the SPEC**
   - Set `status` to `implemented`.
   - Write changed files, verification commands and results, and remaining issues in "implementation notes".
   - Append a version to "change history".
   - Check `- [x]` for acceptance criteria that are met (leave unmet ones as `- [ ]`).
   - **Do not rewrite requirements, scope, or acceptance criteria to match the implementation.** To change them, create a new SPEC version.

## Additional steps for a bug fix

Do these only when the SPEC `kind` is `bugfix`, in addition to the usual steps. Write results in the SPEC section 「不具合の再現と回帰」. Filling this block is not rewriting requirements or acceptance criteria.

- In Phase 1, write symptom, expected behavior and basis, repro steps, whether repro can be automated, a repro-test plan, and regression-check scope. Write cause when known. Leave before/after results blank.
- Decide whether automation is possible from whether the target project's tests can produce the symptom. Effort alone does not mean "cannot".
- When repro can be automated, proceed in this order:
  1. Before fixing, write and run the repro test and confirm it fails. Confirm the failure reason matches the reported symptom. Syntax errors and setup failures are not reproduction.
  2. Fix the cause. Do not only hide the symptom.
  3. Confirm the same repro test passes. Do not change the repro test's expectations to match the fix.
  4. Run regression checks. Run existing tests related to the change; add tests for unchanged behavior when missing. Follow Phase 2 step 4 for what to run.
- When the working tree already has fixes, do not revert them. Use `git archive` to extract a commit without the fix into a temporary directory, copy only the repro test into it, and run it there to confirm failure.
- When repro cannot be automated, write the reason, repro steps, and manual-check operation and pass condition. Write results when you can run manual checks; otherwise write 未実施. You may still set `implemented`. Do not skip regression checks. Note unperformed manual checks in the summary `テスト:` line.
- When you cannot reproduce the symptom or find the cause in code, do not fix by guesswork. Write what you tried in the SPEC, do not set `implemented`, and return as unverified.

## Stop conditions

Stop on any of the following, and return the reason and the next decision.

- There is a blocking unresolved question (`status: blocked`). Use this stop only when there is no `判断:` line.
- A spec-only request is finished (`status: ready`).
- A spec assumption collapsed during implementation. When there is a judgement, continue with `現状維持`. When there is no such line, return to `status: blocked`.
- Verification cannot run because of the environment (except unperformed manual checks for `bugfix`) (do not set `status: implemented`; return it as unverified).

## Summary (12 lines at most)

```text
SPEC: /abs/path/to/spec.md
状態: implemented | ready | blocked
要件: FR n / NFR n / AC n (unmet AC: n)
変更: path1, path2, ...
テスト: <command run> — pass/fail (reason if not run)
未解決: なし / <questions only when there is no `判断:` line. At most 3>
次: review the SPEC and the diff with ichy-review
```

Do not paste the full patch or the SPEC body into chat. Show a section only when asked. When there is a judgement, do not write questions under unresolved.

## Handoff

- After implementation, pass **the SPEC path and the change diff** to `ichy-review`. The review also checks consistency with the spec.
- Fixing review findings is `ichy-fix` (not this skill). If a defect in the spec itself is found, create a new SPEC version and implement again.
- To review only the spec first, finish Phase 1 with `今回の範囲: 仕様のみ` and pass the SPEC to `ichy-review`.

## Do not

- Fix review findings (`ichy-fix`), review (`ichy-review`), or delete reports (`ichy-cleanup`).
- Add features that are not in the SPEC, or widen the scope. Commit without a request for `none` and `resolved`. For `pr`, fail to create a pull request when there is a diff.
- Declare completion from a manual check alone, or set `implemented` without verifying.
