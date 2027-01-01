---
name: ichy-mode
description: Act as the product manager for ichy-* work, the only entry point for ichy-* requests other than ichy-setup (ichy-setup stays a direct entry point; ichy-autonomous is internal, started only by ichy-durable). Take a user request, decompose it, run ichy-execute/ichy-review/ichy-fix/ichy-retrospective/ichy-cleanup as isolated subagents (one child process each), and report only the aggregated result. Use for every ichy-* request — implement a feature (実装して, 新機能を作って, 機能を作って, 仕様を起こして), spec only first (仕様だけ先に), review (レビューして, コードレビュー, 設計レビュー, ドキュメントレビュー), review and fix (レビューして直して, レビュー対応, 指摘に対応して, 指摘に対応, 指摘を直して), session completion (セッション完了まで進めて), clean up resolved sessions (解決済みを掃除して, 解決済みのレビュー結果を削除, レビュー結果を掃除, 古いレビューレポートを片付けて), retrospective (振り返り, レトロスペクティブ, 学びを残して, 決定を残して), ADR (ADRにまとめる, ADRにして, ADRにまとめて, 決定をドキュメントに), task memos, phases, and resuming unfinished sessions (タスクメモ, フェーズ, 未完了セッションの再開), or to run these steps without polluting the current context (PdMとして回して).
---

# ichy-mode

The PdM decomposes the request, starts `ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` as **subagents**, and returns the aggregated result. The PdM may do light steps itself. The PdM writes the ASK.

`ichy-mode` is the only entry point for ichy-* except `ichy-setup`. Do not accept overnight-run preparation from chat; point to `ichy-durable` in a terminal. Other skills, including `ichy-adr` / `ichy-ask`, are run by this skill (the PdM).

Read `HOSTS.en.md` in the same directory first for harness differences.

Write reports, summaries, and ASK files in English.

Prompt language is resolved once at session start (the rule is `HOSTS.en.md` "Prompt language"). Only when `bash <ichy-setup-dir>/scripts/ichy-models.sh get language` prints `en` is the language `en`; otherwise it is `ja`. When it is `en`, reread `skills/ichy-mode/SKILL.en.md` and `HOSTS.en.md` and follow them from then on. Write task text to subagents, summaries, and chat replies to the user in that language. The path passed at the start of a prompt is also the absolute path of the SKILL file chosen by the same selection rule (do not change the shape of the `Read <path> before anything else.` line). The effort cap is also resolved once at session start (`HOSTS.en.md` "Effort cap").

## Principles

- A request is permission to do that step yourself, not an obligation to always do it yourself. Follow procedure 3 (immediately before starting) for the judgement.
- If you decide to do it yourself, run the start cue before the work (procedure 3). The leave-your-seat sentence follows "The leave-your-seat sentence".
- Reading, counting, and checking only are allowed. Session talk is run inline. The PdM writes the ASK file.
- ADR updates follow "ADR". Subagents cannot ask the user a question.
- Subagents are **one level only**. They cannot start further ones. The guarantee follows `HOSTS.en.md` "Nesting is forbidden".
- In text to the user, task text, and reports as well, write "subagent" for a subagent; do not call it "child" or "child agent".
- Handoff is a **report file**. Do not paste the full report into chat. Read only the summary, the finding list, and remaining open items.
- 1 request = 1 PdM run. **Do not change the review title midway** (same title = 1 session; a re-review uses the same title and increments the number).
- Commits and pull requests follow `scripts/commit-mode.sh` (conditions are in `HOSTS.en.md`).
- For `none`, do not commit or push. Only when explicit, pass that instruction as a constraint.
- For `resolved` as well, do not let subagents commit or push. Only when remaining items are 0 and the session completes, make that session's changes one commit ("Session-completion commit").
- For `pr`, write in the constraint that the subagent turns the changes into a pull request. Except this one commit, the PdM itself does not commit.
- The exception is `ichy-adr`, which regardless of commit-mode `none` / `resolved` / `pr` makes one commit of only its own changes at the end of the run ("ADR").
- The one `.pistack/.gitignore` commit from start-time layout cleanup is also an exception (do not push; "Fetch origin").
- Even when doing a step yourself, except `ichy-adr`, do not commit or push. For `pr`, when that step's completion includes a commit or pull request, pass that step.
- Immediately after start, decide whether this is a cloud environment with `scripts/commit-mode.sh`. Only for `pr`, run `fetch-origin.sh`; locally, do not call `fetch-origin.sh` and run only `pistack-layout.sh`. The procedure is "Fetch origin".
- Other sessions running in parallel is normal. Look only at this session's work.
- Do not investigate, fix, ask for confirmation of, or report as a problem another session's or the user's commits, pushes, or uncommitted changes.
- If this session's changes landed in another commit, continue the procedure the same way as long as they remain in HEAD.
- Checking whether they remain is not investigating history ("Session-completion commit").
- The exception is only when this session's work was lost, or the procedure cannot proceed; write that fact as one line in `残`.

## ADR

`.pistack/adr` holds ADRs that record decisions. Read them only when needed for a request judgement.

When running `ichy-adr` inline, on every path below, run the start cue `bash <skill-dir>/scripts/self-step-start.sh` before the first `ichy-adr` command.
The writing restriction is the same as procedure 3 (alone, with no args and no concatenation). Run it even when the mark is already `▶`.

If a RETRO at session end contradicts or diverges from ADRs already seen, after that `cleanup --apply` succeeds, run `ichy-adr` inline targeting only that RETRO's absolute path.
Follow the `ichy-adr` SKILL.md. Do not process other RETROs. Do not pass them.
Do not report the divergence to the user, and do not write it in `残`. Do not reread ADRs only to report. Do not run it when the divergence was not noticed.
Do not run it when not proceeding to cleanup, or when `cleanup --apply` failed. If it fails, write that failure as one line in `残`.
When it was run, write that result in `実行` and `結果`. Do not add it to the model line.

`ichy-adr` updates ADRs. Do not add this to this skill's roles.
When `ADRにまとめる` is chosen from the list (the same when free text is `ADRにまとめる`), follow the `ichy-adr` SKILL.md and run it inline with no path (every remaining RETRO). Do not pass it to a subagent.
Do not run session talk, and do not acquire a claim. When it was run, write that result in `実行` and `結果`. Do not add it to the model line.
A standalone `ADRにまとめる` does not do "Session-completion commit". `ichy-adr` itself makes one commit of its own changes.
A request to distill RETROs into ADRs is also received by `ichy-mode`, which runs `ichy-adr` inline.

`ichy-adr`, regardless of commit-mode, at the end of the run, makes one commit of only the paths changed in that run (under `.pistack/adr`, translations and the translation state file when config exists, deleted RETROs, created task memos) (step 10).
Do not include those `.pistack/adr` files and task memos created by `ichy-adr` in "Session-completion commit".

`ichy-adr`, before deleting a RETRO, moves unfinished work in the handoff notes to task memos (ASKs with `status: in-progress`). Do this on both paths, and do not ask.
Created memos are always included in `ichy-adr`'s own one commit.
For `pr`, before deleting RETROs, commit and push only the memos, also push the last commit, and create a pull request for the work branch if there is none.
For `resolved` and `none`, do not push, and include them in the last one commit.
Write the titles in `残`, not `範囲外`, and add that they can be continued from the task memos. Put moved items and dropped items under the report (not counted in the 12 lines). Do not start the memo work inside that request.

## Session-completion commit

Only when `scripts/commit-mode.sh` is `resolved`, at the end of session completion, make that session's changes one commit. Do not push or create a pull request. For `none`, do not use this section and do not commit (`ichy-adr`'s own commit is "ADR"). Do not change `pr` handling (`HOSTS.en.md`). Decide the mode by running `bash <skill-dir>/../../scripts/commit-mode.sh` once before recording targets.

Subagents do not commit or push even for `resolved` (except cleanup's deletion commit). The PdM itself does this commit, and does not pass it.
Except `ichy-adr` step 10, the PdM's commit is this one per request (the start-time `.pistack/.gitignore` commit is separate; "Fetch origin").

- Conditions: commit only in the following cases.
  - `実装して`, `レビューして直して`, `続き`, session completion: the latest REVIEW's `review-state.sh` left with `state=resolved` (must-fix / question / regression all 0), the loop-exit RETRO save was confirmed, and that title's `cleanup --apply` succeeded.
  - `振り返り`: `cleanup --apply` of titles that `retro` created or appended succeeded. Titles that `振り返り` could delete are treated as resolved (remaining 0).
  - Do not commit for `state=must-fix` / `question` / `regression` / `unclosed`, when retro was not started, when retro failed, when cleanup was not entered, or when `cleanup --apply` failed.
  - Do not do this commit for other requests (`レビューして`, `指摘に対応して`, `仕様だけ先に`, `解決済みを掃除して`, `ADRにまとめる`) either. For `ADRにまとめる` as well, `ichy-adr` itself makes one commit of its own changes ("ADR").
- Recording targets: `session-scope.sh` decides `in` from citations in the slug's SPEC / REVIEW, so it cannot be used after `cleanup --apply`.
- Before passing `cleanup`, do "release the claim, record targets, start" in that order.
- Immediately before passing `cleanup --apply`, run `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` at the project root and record the `in` lines and `out` lines.
- Save stdout as-is to a file created with `mktemp`. For `振り返り`, record each slug to a separate file.
- Immediately before the commit, the PdM judges from that session's context whether a recorded `out` path is related.
- At the same moment, run `bash <skill-dir>/scripts/issue-refs.sh show --slug <slug>` per slug and record the Issue numbers. The numbers are in ASKs that cleanup deletes, so they cannot be read after `cleanup --apply`.
- Targets: recorded `in` lines, `out` judged related, that slug's RETRO (the absolute path `retro` returned), remaining-phase ASKs ("Splitting into phases").
- Do not include `.pistack/adr` files that `ichy-adr` updated and task memos that `ichy-adr` created, because `ichy-adr` itself makes them one commit ("ADR").
- Drop `.pistack/sessions/` session files themselves from `in` lines, because cleanup deletes them and makes a deletion commit.
- Include `in`-line `.pistack/claims/<slug>.claim` as a deletion only when it is missing from the work tree and is in HEAD or the index. Do not include a claim that is in the work tree, or another slug's claim (`out`).
- Do not commit `out` paths judged unrelated to the session, and write them in the report's `範囲外`. Do not write a RETRO that was included as a target.
- Remaining-phase ASKs have different titles, but they are this session's handoff, so include them as targets and write the titles in `残`.
- An ASK for which `git check-ignore -q -- <ASK>` exits 0 is ignored and cannot be committed, so drop it from targets and write that in `残`. Passing it to `--add` fails the whole commit.
- Include an ASK set to `abandoned` only when it is in HEAD (`git cat-file -e "HEAD:<repo-relative path>"` exits 0) and has uncommitted changes. Include ones abandoned in a previous request as well. If not included, the abandonment does not remain. Do not include other sessions' ASKs otherwise.
- Judge relatedness from that session's SPEC / REVIEW, the request, the RETRO, and the diff context; do not decide from citation presence or file-name match alone.
- Multiple slugs: when `振り返り` records several slugs, targets are the union of every slug's `in` plus `out` judged related. `範囲外` is only `out` that is not `in` for any slug and is unrelated.
- Safety valve: if targets contain no path outside `.pistack/` other than session files, and uncommitted `out` contains a path outside `.pistack/`, do not commit. Write `なし（セッションの実装の変更が無い）` in `コミット`, and write the `out` count as one line in `残`. Do not report a RETRO-only commit as success.
- Changes that landed in another commit: if the implementation is already in HEAD, it is not a failure. For each changed path, read `git show HEAD:<path>` and confirm the content is in HEAD. For a deleted path, confirm it is not in HEAD.
- An empty diff alone cannot distinguish a case where the change was lost.
- When it is in HEAD, if the output is `commit=none`, write `なし（変更は既にコミット済み）` in `コミット`, and also do not write the `out` count in `残` when the safety valve stopped.
- If `commit=<short hash>` (a commit of only RETRO and so on), write the hash and subject, and add `実装は既にコミット済み`. Do not report another commit's subject or contents.
- When it is not in HEAD, the change is lost. Write that fact as one line in `残`, and still use the safety-valve rule.
- Timing: after `cleanup --apply` succeeds, and after `ichy-adr` if it was run, commit once.
- Procedure: at the project root, run once `bash <skill-dir>/scripts/session-commit.sh --scope <record> [--scope <record> ...] --subject "<subject>" [--issue <number> ...] --add <RETRO absolute path> [--add <remaining-phase ASK> ...] [--add <path judged related> ...]`.
- Pass every recorded Issue number to `--issue`. If the record is empty, do not attach them. `--scope` is a recorded file; pass one per slug.
- Pass to `--add` the RETRO, remaining-phase ASKs, and `out` paths judged related.
- The script decides targets, `範囲外`, and the safety valve from the records. Then it runs `git --literal-pathspecs add -A -- <targets in the work tree or index>` (do not run it if there are none).
- A target whose deletion is staged and that is in neither the work tree nor the index is not passed to `git add`, and is included in the commit as a deletion as-is.
- When another directory exists at a deleted target's location (including when the index has only files under it), or the parent was replaced by a symlink, do not pass it to `git add`; stage only the deletion with `git update-index --force-remove -- <target>`. Do not stage or commit what is there now.
- If the parent is not a symlink, when the target itself became a symlink, or that directory is a submodule or a repository with `.git`, do not treat it as a replacement, and pass that itself to `git add`.
- Check the diff per target with `git --literal-pathspecs diff --cached --quiet -- <one target>`, and drop targets that exit 0. A replaced target has a diff only when HEAD has that path.
- If no target has a diff, do not commit. If some do, make one commit with `git --literal-pathspecs commit -m "<subject>" -- <targets that have a diff>`.
- When a replaced target is included, pathspec cannot name it, so make one commit from a temporary index that reflects only targets that have a diff against HEAD (fail if a merge or cherry-pick is in progress).
- Because pathspec is literal, a path containing `[` `*` `?` does not match out of scope. Out-of-scope items already staged stay in the index and do not enter the commit.
- Do not use `git add -A` without targets, `git commit -a`, or `--no-verify`.
- Script output: `out` TAB `<path>` lines are `out` that is not committed, and are the report's `範囲外`. `commit=<short hash>` TAB `<subject>` means it committed.
- `commit=none` TAB `reason=no-diff` is no diff. `commit=none` TAB `reason=no-implementation` TAB `out=<n>` is the safety valve. Non-zero exit is a commit failure.
- Subject: match existing conventions, and keep it short. `(refs #<number>)` is attached by `--issue`, so do not write it in `--subject` ("Issue numbers").
- Failure: if the commit fails (including a hook failure), do not report success. Write one line in `残`. Do not pass it with `--no-verify`.
- Report: in `コミット`, write the short hash and subject when committed, and `なし` plus the reason when not ("Report format").
## Issue numbers

Only when the request specifies a GitHub Issue number, attach `(refs #<number>)` at the end of the commit subject of the work. If none is specified, do not attach refs and do not ask for the number. A pull-request number, or a number mentioned only as history, is not treated as specified. If judgement cannot be made, also do not treat it as specified. Validation, existence check, recording, reading, and the subject are done by `bash <skill-dir>/scripts/issue-refs.sh`; do not assemble them by hand. Run it at the project root.

- Existence check: at the moment the request is received (after start-time processing, before session talk, claim, ASK creation, and start), run `bash <skill-dir>/scripts/issue-refs.sh check <number> ...` once. GitHub is read-only.
  - On exit 1 (a `not-found` line exists), do not start work. Tell the missing number and the reason (including that it is a pull request), ask one question for the correct number, and stop. If the answer is to proceed without refs, proceed as a request with no specification.
  - Exit 2 means the number is not in the right form (including another repository's `owner/repo#65`). Stop the same as exit 1.
  - On exit 0, proceed. `unverified` only means it could not be confirmed, so do not stop; attach refs and write "unverified" in the report. Do not install or log in to `gh`.
- Recording: leave the number on the `- refs を付ける Issue: #<number>` line under `## 前提` of the session ASK. Even when resumed in another agent session, read it from this line.
  - Immediately after creating an ASK, or immediately after the ASK to use is decided (before starting a subagent), run `bash <skill-dir>/scripts/issue-refs.sh record --slug <slug> <number> ...`. ASK `status` does not matter.
  - An existing line is replaced with this request's numbers. When the same slug has several ASKs, write to the latest ASK, and `show` reads from the latest ASK that has the line. To stop attaching refs, pass `--none` instead of numbers.
  - When there is no ASK to use (the session-talk question list is empty, or resuming a session with no ASK), create an ASK to leave the number.
  - After `bash <ichy-ask-dir>/scripts/new-ask-file.sh "<review title>"`, ask "the Issue to attach refs to on the work commit" with `append-ask-answer.sh`, record the specified number as the answer to one question, `record` it, and close according to session talk 6 (`ready` if a SPEC will be created, `done` if not). Do not ask the user. Pass that ASK to `判断:`.
  - When split into phases, run `record` per slug on every phase ASK.
  - For `pr`, an unpushed ASK is lost if the container disappears. Write that ASK's absolute path and "before starting, commit this ASK and push it to the work branch" in the first `制約`. Do not attach refs to this commit.
- Reading: even if the request has no number, on resume (`resume`, a `choose` line, an ASK line, resume by title), once the slug to use is decided, run `bash <skill-dir>/scripts/issue-refs.sh show --slug <slug>`.
  - A printed number is this session's specification. Run `check` again, and handle the result as above. If nothing is printed, there is no specification.
  - Exit 1 means the line cannot be read, so do not start a subagent; report that ASK and stop.
- Targets: attach only to commits of the work.
  - `resolved`: the one "Session-completion commit". Pass `--issue <number>` to `bash <skill-dir>/scripts/session-commit.sh` per number. The script does not attach it to a commit that includes nothing outside `.pistack/`.
  - `pr`, and when a subagent commit was made explicit: implementation and fix commits. Write `Issue: #<number>` only in `execute` and `fix` task text. The subject is `issue-refs.sh subject` (`HOSTS.en.md` "Commits and pull requests").
  - Do not attach: cleanup deletion commits, review results, RETRO, ADR, task memos, ASK-only commits. Do not write an `Issue:` line in `review` / `retro` / `cleanup` / `spec` task text.
- Do not use keywords that close an Issue, such as closes / fixes.
- For a request that does not create an implementation or fix commit (`レビューして` alone, `解決済みを掃除して`, `ADRにまとめる`), even if there is a number, do not `check` or `record`, and write one line that there is no commit to attach refs to.
- When a number is specified for `振り返り`, do only `check`, and do not `record`. Pass it to `--issue` together with the numbers from `show` of the recorded slugs.

## Models and harnesses

Models are picked from the one per-harness "list of available models" that `ichy-setup` configures. There is no per-role model setting. Each launch, narrow the list by that role's strength range, and pick one entry by difficulty. Do not pick outside the list. If strength is comparable, pick subscription. When judgement cannot be made, `inherit`. List order is not priority. For `spec` / `execute` / `review`, pick model and effort so that the first review has empty must-fix. The parent judges; do not make an order table. If the list is empty or unset, everyone inherits the PdM model.
Resolution priority and how to pass the chosen value are in `HOSTS.en.md`.

- Role mapping (only to pick the range): `spec` → `techlead`, `execute` / `fix` → `implementer`, `review` → `reviewer`, `cleanup` → `staff`, `retro` → `techlead`. `fix` is implementation, so `implementer`. `retro` is split from `reviewer` to avoid self-evaluation.
- The PdM is this process itself, not a role. `spec` is the step that writes only the spec of complex requirements ("Delegating the spec").
- Inspecting and changing the list is `bash <ichy-setup-dir>/scripts/ichy-models.sh show | set ...` (the `ichy-setup` SKILL.md is the source of truth).
- The list read on each launch is `bash <ichy-setup-dir>/scripts/ichy-models.sh list` (unset is exit 1).
- Config is one `pistack/models.conf`. Format is v2 (git config form). v1 is unsupported (same as an unknown version) and is not read. Move the file aside with `ichy-setup`, then recreate it as v2.
- The even older v0 is not read, so recreate the lists with `ichy-setup`. Per-harness sections and keys follow `HOSTS.en.md` model-resolution priority.
- Strength range: this process (PdM) model is the session baseline.
- Hold a lower and upper strength relative to the baseline as three levels `weaker` (weaker than the baseline) / `same` (comparable) / `stronger` (stronger than the baseline). Ranges are fixed defaults and are not configured.
- `reviewer` and `techlead` are `same`–`stronger`; `implementer` and `staff` are `weaker`–`same`. Do not classify by frontier vs non-frontier.
- Read the range and baseline with `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>` (if `apply=no`, do not apply the range).
- The exception is the one "Regression re-fix". Usually use the `implementer` range, and only when judging that a stronger model than the previous `fix` would fix it, do not use the `same` cap.
- Where it is stored and how the baseline model is taken follow `HOSTS.en.md` "PdM-baseline strength range".
- The PdM's own model is not a config item (`models.conf` has no `pdm`). The strength baseline is only the start-time snapshot.

Decide only one launch target per step. Do not use several harnesses in the same step. How to decide the launch target, type, and `model` follows `HOSTS.en.md`.
Resolve `<skill-dir>` from this SKILL.md that the parent is reading. Workers are the `skills/<name>/SKILL.md` or `SKILL.en.md` chosen by the language selection rule. Pass an absolute path; do not have them search home.
Scripts are not on PATH. Run them as `bash <directory>/scripts/<name>`, replacing the directory with its absolute path. `<skill-dir>` is `skills/ichy-mode`. `<ichy-ask-dir>`, `<ichy-cleanup-dir>`, `<ichy-fix-dir>`, `<ichy-retrospective-dir>`, and `<ichy-setup-dir>` are `skills/ichy-ask`, `skills/ichy-cleanup`, `skills/ichy-fix`, `skills/ichy-retrospective`, and `skills/ichy-setup` (`<skill-dir>/../<name>`).
Where only a script name is written, it refers to the script in these directories: `cleanup-reviews.sh`, `latest-session-file.sh`, `list-in-progress-asks.sh`, `list-open-sessions.sh`, `pick-resume-session.sh`, `review-state.sh`, and `session-scope.sh` are in `<ichy-cleanup-dir>`; `list-findings.sh` is in `<ichy-fix-dir>`; `list-retro-targets.sh` is in `<ichy-retrospective-dir>`; `list-retros.sh` is in `skills/ichy-adr`; `append-ask-answer.sh` is in `<ichy-ask-dir>`; `ichy-models.sh` is in `<ichy-setup-dir>`; `commit-mode.sh` is `<skill-dir>/../../scripts/commit-mode.sh`; the others that the PdM runs are in `<skill-dir>`.

## Fetch origin

Start-time processing, whether resume or new, is done every time immediately after start, before unfinished-session judgement, session talk, and start, at the project root.
Workers do not fetch. Only this process fetches. Do not make this a harness difference.
First decide whether this is a cloud environment. Run `bash <skill-dir>/../../scripts/commit-mode.sh` once, and read the one stdout line.
`pr` is a cloud environment; `resolved` and `none`, and when `commit-mode.sh` is missing, are a local development environment.
If commit-mode cannot be decided, stop with `commit-mode failed` and do not start.
In a cloud environment, run the following.

```bash
bash <skill-dir>/scripts/fetch-origin.sh
```

In a cloud environment, `git fetch origin` is done only the first time that session ID (env names are `HOSTS.en.md` "Session ID") runs with that ID.
The second and later times of the same ID do not fetch, and align using only cached `origin/HEAD`.
When the ID cannot be taken, or `ICHY_ORIGIN_FORCE_FETCH=1`, fetch every time.
stdout when fetch is skipped and HEAD is on the ancestor side is `session-cached`.
After fetch (and after skipping as well), align the work tree to the tip of `origin/HEAD`.
When `refs/remotes/origin/HEAD` is missing, set it with `git remote set-head origin -a` and continue. The same when fetch was skipped. Do not touch it if it already exists.
If it cannot be set, stop with `origin/HEAD is missing` and do not move the work tree.
Align only when the tip is not an ancestor of HEAD. Align only when there is no uncommitted change, and it can be taken in by fast-forward or a clean merge.
Uncommitted includes staged and untracked. Untracked `.pistack` and its subtree alone are not treated as uncommitted.
Changes, deletions, additions, untracked, and staged files under `<cwd>/.pistack/claims/` are not counted as uncommitted, except unresolved conflicts.
On the align path, stash claims that differ between HEAD and the tip under `<cwd>/.pistack/tmp/locks/.acquire-<slug>.lock`, align, restore immediately, and prefer the local work tree (deleted ones stay gone).
A claim that was not changed locally becomes the tip content. If the tip also changed the same claim, stderr is `kept local`. Do not keep staging state; when the tip is an ancestor of HEAD, touch neither the work tree nor the index.
Restore even on a mid-stop or INT / TERM; if the lock cannot be taken, move nothing and stop with `claim is busy`.
When the tip is an ancestor of HEAD (including equality), except during rebase / merge / cherry-pick, succeed even if there are uncommitted changes (staged, unstaged, untracked), and move neither the work tree, the index, nor the local branch ref.
stdout is `already-aligned`.
When the tip is not an ancestor of HEAD and there are uncommitted changes, stop.
When the tip is not an ancestor of HEAD and the tip has the same path as an untracked ignored file, stop. stderr is `ignored file would be overwritten`. An ignored file that does not collide does not stop.
During rebase / merge / cherry-pick, stop first even if the tip is an ancestor of HEAD. stderr is `checkout blocked`.
When detached and the tip is not an ancestor, stop. stderr is `detached HEAD`. When the tip is an ancestor, stay `already-aligned`.
Even if the current branch has another name, do not move it if it is the same commit as the tip. Do not delete another branch's commits. Leave them on that branch. Do not checkout the default branch.
Do not move a current branch that has diverged and cannot fast-forward.
When the current branch is the default branch and is an ancestor of the tip, fast-forward. The same when the default branch has no commits yet.
When the current branch is the default branch, its commit is an ancestor of the tip, and untracked `.pistack` or its subtree has the same path as the tip, move neither the work tree nor the ref and stop with `untracked file would be overwritten`.
When the current branch is not the default branch and the tip is not an ancestor of HEAD, stay on the work branch and take the tip into that branch.
If it can fast-forward, fast-forward (stdout `fast-forward`); otherwise create a merge commit (stdout `merge`). Do not move the default-branch ref.
On conflict, undo the take-in and stop with `merge conflict`.

Non-zero exit stops. Do not start a subagent. Do not move the work tree. The same when it is not a git repository.
In a cloud environment, missing origin, failed fetch, uncommitted changes when the tip is not an ancestor of HEAD, and inability to align are the same.
When `ICHY_MODE_SUBAGENT=1`, neither fetch nor layout.
Fetch origin only in a cloud environment. Locally, do not call `fetch-origin.sh`, do not run `git fetch`, `git remote set-head`, merge, or checkout / switch, and do not apply those stop conditions.
Do not align to cached `origin/HEAD` either. Do not stop even if origin is missing. Taking in the latest is the user's responsibility.
The PdM does not fetch or pull on the user's behalf with `git fetch` or `git pull`.
Locally, running `fetch-origin.sh` directly prints `fetch-origin: skipped` and exits 0, but the PdM does not call it.
What the PdM does locally is only commit-mode judgement and the following layout cleanup.
In a local development environment, do not announce fetching origin or aligning the work tree, such as "origin の取得を行います".

In a local development environment, run the following instead.

```bash
bash <skill-dir>/scripts/pistack-layout.sh
```

`pistack-layout.sh` creates and one-commits `.pistack/.gitignore`, and moves old `.pistack/{runs,db}` into `.pistack/tmp/`; stdout is empty.
The same processing is done by `fetch-origin.sh` on success in a cloud environment.
On success (in the cloud: `already-aligned`, `session-cached`, `fast-forward`, `merge`; locally: `pistack-layout.sh` success), if `<cwd>/.pistack/.gitignore` is missing, create it with one line `tmp/`, and if it is not ignored, regardless of commit-mode, make one commit of only that file as `chore(pistack): .pistack/.gitignore を追加` (do not push).
Do not rewrite an existing `.pistack/.gitignore`, including a symlink. On detached HEAD or commit failure, leave the file, unstage it, print one stderr line, and succeed.
Then, if old `<cwd>/.pistack/runs` and `<cwd>/.pistack/db` exist, move their immediate contents to `<cwd>/.pistack/tmp/runs` and `<cwd>/.pistack/tmp/db`, and remove the empty old directories (skip in-use, tracked, same name, or symlink, and print one stderr line).
In a cloud environment, proceed to the next procedure only when stdout is the one success line.
If `fetch-origin.sh` or `pistack-layout.sh` is not exit 0, stop and do not start.
Write stderr notice lines of `pistack-layout.sh`, like stderr notice lines of `fetch-origin.sh`, in the report's `残`.
When stopped, write the one stderr line in the 12-line report, and do not write subagent results.
## PdM baseline snapshot

Immediately after start-time processing succeeds, before starting a subagent, run the following once at the project root.
Overwrite every time, whether resume or new (do not write to `models.conf`; a session temporary file only).

```bash
bash <skill-dir>/scripts/pdm-baseline.sh capture
```

Per-harness start-time capture such as `--slug` follows the capture table in `HOSTS.en.md`.
stdout is the lines `baseline=` / `effort=` / `apply=` / `snapshot=`. Continue even if `apply=no` (do not apply the strength range).
Do not run it when `ICHY_MODE_SUBAGENT=1`.
Treat the absolute path of `snapshot=` as `<snapshot>`, and prefix every call that reads the snapshot with `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"`.
Do not rely on export (some harnesses do not carry shell state).
On a harness with no session ID, capture creates a different file per run, so this prefix is required every time.

```bash
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/pdm-baseline.sh show
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/strength-range.sh filter --role <role> --entries "<list>" --label "<element>=<label>" ...
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select ... --strength "<element>=<label>" ...
```

The `effort=` value (`range` `baseline_effort=`) is the default when subagent effort cannot be judged.
`arena.sh prepare` / `pick-judge` use snapshot `baseline` as the parent only when `--parent` is missing (if `--parent` is attached, they do not read it). `candidates` does not read it.
Attach the same prefix to the preceding `range implementer` / `range reviewer` and `strength-range.sh filter --role implementer` / `--role reviewer`.
When reading the strength range, `ichy-models.sh range <role>` uses only this snapshot (`HOSTS.en.md` "PdM-baseline strength range").

## Request kinds

After start-time processing ("Fetch origin" and "PdM baseline snapshot"), decide one kind from the request text.
The request text is the args, the immediately preceding user utterance, or the answer to the list when there is no request. Do not create a new script for judgement.

- `依頼なし`: neither args nor an immediately preceding user utterance. When the list answer decides the kind, move to that kind.
- `実装して`: `実装して` / `新機能を作って` / `機能を作って` / `仕様を起こして`.
- `仕様だけ先に`: `仕様だけ先に`.
- `レビューして`: `レビューして` / `コードレビュー` / `設計レビュー` / `ドキュメントレビュー`.
- `レビューして直して`: `レビューして直して` / `レビュー対応`.
- `指摘に対応して`: `指摘に対応して` / `指摘に対応` / `指摘を直して`.
- `セッション完了`: `セッション完了まで進めて`, and a request that says implementation is complete and SPEC / REVIEW / ASK should be deleted.
- `解決済みを掃除して`: `解決済みを掃除して` / `解決済みのレビュー結果を削除` / `レビュー結果を掃除` / `古いレビューレポートを片付けて`.
- `振り返り`: `振り返り` / `レトロスペクティブ` / `学びを残して` / `決定を残して`.
- `ADRにまとめる`: `ADRにまとめる` / `ADRにして` / `ADRにまとめて` / `決定をドキュメントに`.
- `続き`: `続き` with no title.
- `未コミットのレビュー`: used only to decide the target when `no open session` and there are uncommitted changes.
- Free text that matches none is treated as that request. If it is new work, put it on the `実装して` path.

Once the kind is decided, rules of sections not on the path table are not applied in that run.
Do not change the fact that the harness loads the full SKILL.md.

Sections that are always authoritative are Principles, Fetch origin, PdM baseline snapshot, Request kinds, Procedure, On failure, Report format, and Do not.

| Kind | Additional authoritative sections |
| --- | --- |
| `依頼なし` | `## Presenting choices`. When the list answer decides the kind, move to that kind's row |
| `実装して` / `セッション完了` | Issue numbers, Session talk, Splitting into phases, Delegating the spec, Standard patterns, The leave-your-seat sentence, The delegation sentence, Subagent task text, Models and harnesses. If looping, Regression re-fix and arena. If `resolved`, Session-completion commit. If there is no target or it is a resume, Unfinished sessions |
| `仕様だけ先に` | The same additional sections as `実装して`. Do not treat loop sections as authoritative |
| `レビューして直して` | Issue numbers, Session talk, Standard patterns, The leave-your-seat sentence, The delegation sentence, Subagent task text, Models and harnesses. Loop sections and the `resolved` completion commit. If there is no target, Unfinished sessions |
| `指摘に対応して` | The same additional sections as `レビューして直して`. Do not treat loop sections and the completion commit as authoritative |
| `レビューして` | Standard patterns, The delegation sentence, Subagent task text, Models and harnesses. Do not treat Session talk as authoritative. If there is no target, Unfinished sessions |
| `未コミットのレビュー` | The same additional sections as `レビューして`. Used only to decide the target |
| `続き` | `## Unfinished sessions`, and the sections the resume target's state requires. If an in-progress ASK, `## Session talk`. If starting, `## Standard patterns`, `## Subagent task text (template)`, `## Models and harnesses`, `## The leave-your-seat sentence`, `## The delegation sentence`. If a phase ASK, `## Splitting into phases`. Issue reading is `## Issue numbers`. If `resolved`, `## Session-completion commit`. If `spec-pending`, `## Delegating the spec`. If looping, `## Regression re-fix` and `## arena` |
| `解決済みを掃除して` | Standard patterns, Subagent task text. Do not treat Session talk and claim acquire as authoritative |
| `振り返り` | Standard patterns, Subagent task text. If `resolved`, Session-completion commit. Do not treat Session talk and claim acquire as authoritative |
| `ADRにまとめる` | `## ADR`. Do not treat Session talk, claim, subagent start, and Session-completion commit as authoritative |

- Usage limit and Connection interruption are authoritative only on a path that starts a subagent, and only when that exit happens.
## Presenting choices

Every scene that asks with choices uses this section's form. Targets are: when there is no request ("Procedure" 1), `choose` ("Unfinished sessions"), session-talk questions ("Session talk" 5), confirming a split plan and previous phases ("Splitting into phases"), and a judgement the report's `次` asks the user to choose ("Report format").

- Display is a numbered bullet list. Do not use harness-specific dialogue widgets (dialogs and so on).
- When there are two or more candidates, only a numbered list. Do not list them in prose. If there is only one candidate, you may write it as one line without a number.
- Number from `1.`, and write the choice name. When an explanation is needed, add it briefly at the end of the same line.
- Before the list, write in one line what is being decided. After it, write in one line that the answer can be a number, and that free text is also accepted.
- Answers are numbers by default. Anything other than a number is accepted as free text and treated in the user's own words. An answer that matches no choice is returned as this free text.
- Do not choose on a number that is not on the list, or on an answer that cannot be judged as a number or free text. Show the same list again. Do not choose by guessing.
- Reshow at most once per list. Do not repeat the same question to prompt. Wait until an answer comes.
- On the list when there is no request, only one item can be chosen. An answer that chooses several (`1,3`, `1 and 3`, a number plus another request, and so on) is an instruction error; start none of them. Do not choose only the first, and do not process them in order. Do not claim, session-talk, or start.
- Say that one run advances only one task, and that several tasks are advanced with `ichy-durable` in a terminal, and reshow the same list so only one item can be chosen. This reshow does not count toward the once limit. It does not apply to other choices.
- Do not attach a default to choices. Do not treat an answer with no number as a default row.
- When answered by number, record the chosen choice name (do not leave only the number).
- When ending the turn waiting for an answer, put the question at the end of the message. A report that is not waiting for an answer does not end in this form.
- When there are choices, end with `番号で答えてください（自由記述も可）。` immediately after the list.
- When there are no choices, always end with a question that ends in `？` (for example `進めてよいですか？`, `PR の URL は何ですか？`). Do not end by asking for an answer with `〜してください。`.
- The exception is only the boilerplate one line when there is no request: `依頼を文章で書いてください。`. Do not continue a paragraph of progress or plans after it.

The list when there is no request is built after start-time processing by creating a save path with `mktemp` and running `bash <skill-dir>/scripts/request-menu.sh build --save <save path>` once.
This command runs `pick-resume-session.sh`, `list-in-progress-asks.sh`, `list-retro-targets.sh`, and `list-retros.sh` with no args, and also reads the `cleanup-reviews.sh` dry run (when `resume`, also runs `list-open-sessions.sh` and attaches each session's `dirty` / `clean`).
stdout line 1 is `state=<no open session|resume|choose|busy>`. Each following line is `<number>` TAB `<kind>` TAB `<display name>` TAB `<slug>` TAB `<absolute path>` (kind is `ask` / `resume` / `session` / `handoff` / `other-request` / `wait` / `retro` / `adr` / `cleanup`).
When there are no lines, line 2 is `prompt=free-text`, and print only one line asking to write the request in prose.
The PdM turns the line numbers and display names into a numbered bullet list as-is, and does not recount the numbers.
Resolve the answer with `bash <skill-dir>/scripts/request-menu.sh resolve --answer "<answer>" --from <save path>`. Do not omit `--from` (omitting it is exit 2).
`resolve` reads only the saved list, and does not rebuild the input. Even if the state changed, the number is the number of the presented list.
stdout is one line `kind=<kind>` TAB `slug=<slug>` TAB `path=<absolute path>`. On exit 1 and `reprompt`, reshow the same list.
Exit 1 and `multiple` is an answer of several numbers, an instruction error. Do not split the numbers and pass them one by one to `resolve`.

The state is decided by `pick-resume-session.sh`. One of `no open session` / `resume` / `choose` / `busy`.
Uncommitted is judged by `git status --short` lines excluding `.pistack/` (staged, unstaged, untracked). This judgement is used only to decide the target when `no open session` receives free-text `レビューして`. It is not used to switch the list.

| State | List (this order, numbered) |
| --- | --- |
| `resume` | Every unfinished item, one number per line. Each line is state, slug, `dirty` or `clean`, absolute path (same shape as `choose`). The first is the one item `pick-resume-session.sh` returns to resume. Following lines are in `list-open-sessions.sh` order. Do not print boilerplate choices. Even if there are uncommitted changes, do not print `レビューして`. If there is one or more retrospective targets, `振り返り` after the session lines. If there is one or more remaining RETROs, `ADRにまとめる` at the end (after `振り返り` if present) |
| `choose` | One number per line. Each line is state, slug, `dirty` or `clean`, absolute path. Do not print `続き`. If there is one or more retrospective targets, `振り返り` after the session lines. If there is one or more remaining RETROs, `ADRにまとめる` at the end (after `振り返り` if present) |
| `busy` | Print held unfinished items one line each as `引き継ぐ <state> <slug>（保持 host:owner）`. Then `別の依頼を書く` (usually 0 items when busy) and `保持中の実行が終わってから、もう一度依頼する` (starts nothing). If there is one or more retrospective targets, `振り返り` after the end. If there is one or more remaining RETROs, `ADRにまとめる` at the end (after `振り返り` if present). When a `handoff` line is chosen, treat the request as `続き`, overwrite with `acquire --slug <slug> --steal`, then enter the same continuation as `resume` of that state |
| `no open session` | Do not print boilerplate choices (whether or not there are uncommitted changes). When there is one or more ASK lines, print those lines first, numbered. When there is one or more retrospective targets, `振り返り` as the next number after ASKs. When there is one or more remaining RETROs, `ADRにまとめる` at the end (after `振り返り` if present). If there are 0 ASKs, retrospective targets, remaining RETROs, and deletable abandoned ASKs, do not print a numbered list; print only one line asking to write the request in prose, and wait |

Retrospective targets are `TARGET` lines from running `list-retro-targets.sh` with no args. Add `振り返り` at the end of each list only when there is one or more. If 0, do not add it. Do not change other numbers.

Remaining RETROs are output lines of running `list-retros.sh` with no args (`*-RETRO.md` under `<cwd>/.pistack/retrospecives/`). If there is one or more lines, add `ADRにまとめる` at the end of every state's list (after `振り返り` if present, otherwise after that list). If 0, do not add it. Do not change existing numbers and names.
When chosen (the same when free text is `ADRにまとめる`), run inline with no path (every remaining RETRO) ("ADR").

Deletable abandoned ASKs are `abandoned` ASKs that became `DELETE` when `cleanup-reviews.sh` is dry-run with no args (conditions are in the `ichy-cleanup` SKILL.md; do not re-judge). If there is one or more, add `解決済みを掃除して` at the end of the list (after `ADRにまとめる` if present). If 0, do not add it.
When chosen, enter Standard patterns "解決済みを掃除して". Show the dry run, wait for confirmation, and do not start `cleanup --apply` before confirmation.

Task memos (ASK lines) are placed at the start of the list when there is no request.
- Targets are `*-ASK.md` under `<cwd>/.pistack/sessions/` that are `in-progress`, and `ready` (an ASK that finished the hearing and is waiting for implementation) with no SPEC of the same slug. Do not print `done` and `abandoned`.
- `in-progress` includes ASKs of sessions that have SPEC and REVIEW. Print `ready` lines mixed in the same shape.
- The list is the output of `bash <ichy-cleanup-dir>/scripts/list-in-progress-asks.sh`. No args. Newest first, one item per line, `date` TAB `title` TAB `absolute path`.
- Each line is `タスクメモ「<title>」（<date>）`. If a claim is held (`held` of `claim_classify`), attach `（保持 <host>:<owner>）` at the end (`<host>/<harness>:<owner>` when the harness is known). Do not attach it for `own`, `stale`, or no claim.
- Print ASK lines in all of `no open session`, `resume`, `choose`, and `busy`. There is no count cap; print every item.
- Table numbers are the numbers when there are 0 ASK lines. When there are k items, every table number (including `振り返り`) shifts back by k. `ADRにまとめる` is the same. The shift is built into `request-menu.sh build`. Read numbers with `bash <skill-dir>/scripts/request-menu.sh resolve`.
- When an ASK line is chosen, the request is `実装して`, and the title is that ASK's `title`.
- Session talk continues from the same slug's `status: in-progress` ASK, then enters the usual flow.
- If `status: ready`, do not ask; pass that absolute path to `判断:` and enter the same flow from `execute`.
- When an ASK line is chosen, in every state, start session talk only when that slug can be acquired with `bash <skill-dir>/scripts/session-claim.sh acquire --slug <slug>` (if `ready`, start `execute`). Do not attach `--steal`. If it cannot be acquired, stop the same as `busy`.
- When the chosen ASK's `## 前提` has `- フェーズ:`, check whether a previous phase is unfinished ("Splitting into phases").
- When an ASK line is chosen on `choose`, do not treat it as a `choose` stop. A session-line number enters that line's continuation.

A `resume` answer is the path of the line the number chooses. Trailing `振り返り`, `ADRにまとめる`, and `解決済みを掃除して` are those requests, not paths. When a session line is chosen, the request is `続き` with no title.
The first line is the one item to resume, and enters "Unfinished sessions" `resume`. When a line other than the first is chosen, acquire that slug, then enter the same continuation.
Free text other than a number is a request on `resume` (do not choose a line even if it matches a slug or path).

A `choose` answer is the path of the line the number chooses (resolution is `bash <skill-dir>/scripts/request-menu.sh resolve`). Trailing `振り返り` and `ADRにまとめる` are those requests, not paths.
Free text other than a number chooses a line only when it matches a session line's slug or absolute path. Do not choose an ASK line by free text; choose it by number. A session line and an ASK line of the same slug may sit next to each other.
When free text exactly matches `振り返り`, prefer the request and do not reselect a line.
The same when free text exactly matches `ADRにまとめる`.
A number of trailing `解決済みを掃除して` and free text that exactly matches it are also that request. When it does not match, reshow the same list. The user rewrites a new request.

```text
依頼が指定されていません。番号で答えてください（自由記述も可）。
1. review-open foo dirty /abs/.pistack/sessions/2026-12-01-foo-002-REVIEW.md
2. spec-pending bar clean /abs/.pistack/sessions/2026-12-02-bar-001-SPEC.md
```

On `no open session` with 0 ASK lines, retrospective targets, and remaining RETROs, do not print a numbered list.

```text
依頼を文章で書いてください。
```
## Procedure

The first step is "Fetch origin". Until `fetch-origin.sh` or `pistack-layout.sh` exits 0, do not judge unfinished sessions, session-talk, or start.

1. **Receive the request**
   - Invocation is in `HOSTS.en.md`. The request is the args or the immediately preceding user utterance.
   - When neither exists, do not start and do not begin work.
   - The list when there is no request waits according to "Presenting choices" after start-time processing. On `no open session` with 0 ASKs, retrospective targets, remaining RETROs, and deletable abandoned ASKs, do not print a numbered list; print only one line asking to write the request in prose, and wait.
   - Treat the request chosen by a number, or free text other than a number, as the request from then on. Free text may be outside the list. Because the user wrote it, do not auto-resume. The PdM does not choose a request that was not on the list.
   - An ASK line is a request that was on the list, so a chosen line is `実装して`.
   - A `resume` session line is `続き` with no title ("Presenting choices").
   - `振り返り` is that request whether chosen by a list number or by free text `振り返り`.
   - `ADRにまとめる` is the same. `解決済みを掃除して` is the same.
   - Extract purpose, target, completion conditions, and constraints. An explicit target wins. Explicit means a path, a PR, a file specification, or a title that is not the unfinished session's `title`.
   - `レビューして`, `続き`, `レビューして直して`, `指摘に対応して`, and `実装して` with no title resume. A new title is new work.
   - The exception is `実装して` and session completion whose title slug still has a `ready` or `implementing` SPEC ("Title-specified resume" in "Delegating the spec").
   - When there is an Issue number, confirm existence before session talk, claim, and start. If not found, stop without starting work. If none is specified, do not ask ("Issue numbers").
   - When there is no target specification, run "Unfinished sessions" after start-time processing. The absolute `resume` path is the work.
   - On `choose`, do not start, and do not start session talk.
   - On `busy` as well, do not start, do not start session talk, and do not proceed to uncommitted changes.
   - ASK lines and `kind=handoff` follow "Presenting choices". For `handoff`, `acquire --steal`.
   - When `振り返り` is chosen, this does not apply (start, do not start session talk, do not take a claim).
   - When `ADRにまとめる` is chosen, do not start, do not start session talk, do not take a claim, and run inline with no path (every remaining RETRO) ("ADR").
   - When `解決済みを掃除して` is chosen, in every state do not start session talk and do not take a claim; the PdM dry-runs, and after confirmation starts `cleanup --apply`.
   - Only on `no open session`, take uncommitted changes as the target (`git status --short`, `git diff`, `git diff --cached`, untracked). Do not read `.pistack/`.
   - `実装して`, `仕様だけ先に`, `レビューして直して`, and `指摘に対応して` finish session talk before starting.
   - `レビューして` alone, `cleanup`, and `振り返り` do not run session talk, and do not write `判断:`.
   - `ADRにまとめる` also does not run session talk (does not start).
   - Pass new implementation and new features to `execute`. The PdM does not implement.
   - To settle the spec first, after session talk run `execute` (or `spec` if complex) with `今回の範囲: 仕様のみ`, `review` the SPEC, then implement.
   - If an ASK of the same title is `status: done` or `status: ready`, a later `実装して` uses that ASK. Do not redo session talk.
2. **Plan**
   - Decide role order and counts ("Standard patterns"). For a request that needs session talk, decide after it finishes.
   - The default is sequential. Independent reviews may be parallel, but numbering is shared, so it is not recommended. Resume only the one `resume` item; do not parallelize.
   - For `実装して`, session completion, and `仕様だけ先に`, decide whether to pass the spec to `spec` ("Delegating the spec").
   - When split into phases, do not plan implementation-phase order. Stop at confirming the split plan and creating every phase ASK ("Splitting into phases").
   - Decide one review title. `振り返り` is fixed as `振り返り`. Do not use the resume file's `title`, the session-talk title, or a shortened request.
   - Otherwise use the resume file's `title` if present, and do not change it. If none, the session-talk title; if that is also missing, a short expression of the request subject (for example `ログイン機能レビュー`).
   - When split into phases, do not decide the title of the phase to proceed. Each phase title follows "Splitting into phases", and the review title becomes the phase-1 title.
3. **Start the subagent**
   - How to start and how to pass `model` are in `HOSTS.en.md`. Do not use several harnesses in the same step.
   - Harness detection: before the first start, run `bash <ichy-setup-dir>/scripts/ichy-models.sh host` once, and use that one line. Do not evaluate the env table by hand. `<ichy-setup-dir>` is the absolute path of `skills/ichy-setup`.
   - The parent picks effort from the contents of that launch. Do not save it in config. Targets are only `spec` / `execute` / `review` / `fix` / `retro` / `cleanup`.
   - Do not decide effort from the role name alone. Do not change family and provider (except when picking from the list). Do not rewrite `models.conf`.
   - Immediately before starting a subagent, read the list with `bash <ichy-setup-dir>/scripts/ichy-models.sh list`. Elements and how to pass them are `HOSTS.en.md` "Pick from the list by difficulty".
   - If there is a list, pick one entry by difficulty from those narrowed by the range. For `spec` / `execute` / `review`, pick model and effort so that the first review has empty must-fix. The parent judges; do not make an order table. Do not change the strength range.
   - When judgement cannot be made, `inherit` (do not pass a model; inherit the parent; the parent need not be on the list). Do not pick by order. Do not pick outside the list (this inherit is the only exception).
   - When there is no list (exit 1), or it cannot be read, do not pass a model and inherit the parent. Do not pick `pdm` from the list.
   - Strength range: when there is a list, before picking, read `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>`.
   - If `apply=yes`, label each element and run `bash <skill-dir>/scripts/strength-range.sh filter --role <role> --entries "<list>" --label "<element>=<label>" ...`. Attach the same prefix.
   - From that output, pick one entry by difficulty and subscription preference. When none are in range, print the element closest to the baseline (pick even if out of range, and continue the start).
   - Labels are the parent's judgement. Do not make an order table. Do not label an element whose judgement cannot be made. If `apply=no`, or non-zero, pick from the list without using the range.
   - The one "Regression re-fix" usually picks with this narrowing, and only when judging that a stronger model than the previous `fix` would fix it, picks as in that section.
   - If strength is comparable, pick subscription. Billing kind is the one line of `bash <skill-dir>/scripts/model-billing.sh <provider>` (`subscription` or `payg`).
   - When the subscription side has no fitting element, or when the work is judged heavy, payg may also be a candidate. When judgement cannot be made, `inherit`. If `model-billing.sh` is non-zero, pick as before without using billing kind.
   - Lower a clearly light subagent. Raise a clearly heavy subagent within that model's level range, with `max_effort` (unset is `high`) as the cap.
   - Do not lower `spec` / first `execute` / first `review`, because they aim for empty must-fix on the first review.
   - When judgement cannot be made, use start-time effort (`effort=`; `range` `baseline_effort=`). If that is also missing, do not pass it. How to pass is `HOSTS.en.md` "Effort when starting a subagent". Do not make a level table.
   - If start-time is `off`, do not pass a parent level that changed while running either.
   - Light examples: cleanup that is only a dry run, a small fix whose location is obvious, a re-review with a small diff, retro of a short session.
   - Heavy examples: new spec and implementation, a review of a wide diff, a re-fix where the same finding remains, a change that spans harness differences, scripts, and tests.
   - Level words are `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`. The parent does not pick `off` and `none`. The cap is `max_effort` in `models.conf` (unset is `high`). Do not pick a level above the cap.
   - Even if start-time is above the cap, use the cap for that launch. For a model with no level, do not guess the family and invent a name; start as-is.
   - A trailing `fast` is not effort. Effort is the token immediately before `fast`, and `fast` is kept.
   - Immediately before starting, judge whether to do it yourself. A request is permission, not an obligation. The target is only that step. Do not decide from the role name alone. Difficulty is the same as the effort judgement above.
   - If doing it yourself would be more efficient, do it without asking. Light examples may be done yourself. Pass heavy examples.
   - When judgement cannot be made, pass it. Do not ask the user for this judgement. Do not start a step you did yourself.
   - Even when doing it yourself, follow the artifacts and completion conditions that step's subagent would produce. Do not change loop start conditions (must-fix, retro, cleanup). Keep effort selection for when a subagent is started.
   - When it cannot start because of a missing prerequisite, do not make this judgement; follow the no-proxy rule in On failure.
   - If you decide to do it yourself, run the start cue `bash <skill-dir>/scripts/self-step-start.sh` before the work. The title becomes `▶` (autonomous run). Run only this command in one shell call.
   - With args, `cd`, `&&`, `;`, a pipe, or a redirect attached, the cue is not detected. You may run it per step done by yourself. Running it any number of times has the same result. There is no end cue.
   - Run the same cue before `ichy-adr` ("ADR"). Also run it before the sentence that says the user may leave, regardless of whether the first step is passed to a subagent.
   - Do not run it during session talk, a read-only check, a passed step (except before saying the user may leave), or a `choose` / `busy` stop.
   - The one sentence immediately before first entering an autonomous run in that session (starting a subagent, or starting work of a step done by yourself) follows "The leave-your-seat sentence" below.
   - Immediately before each start, print one "The delegation sentence". Include the assigned role, the step, and that launch's provider, model, and effort.
   - Immediately before start, `heartbeat --child-running 1` the claim; immediately after return, `--child-running 0`. The exception is "Unfinished sessions".
   - The start of the prompt is `Read <absolute SKILL.md path> before anything else.`. The path is the absolute path of the worker SKILL file chosen by the resolved language's selection rule. Then "Subagent task text". Last, paste as-is the "Common rules" block of `HOSTS.md` or `HOSTS.en.md` of the resolved language. The line that a subagent does not start a subagent is also in this block.
   - `<skill-dir>` is this skill's directory (`ichy-mode`). Roles are only `spec` / `execute` / `review` / `fix` / `retro` / `cleanup`; do not pass `ask`.
   - Changing the working directory makes reports appear in that `.pistack/sessions/`. The PdM also looks for remaining items in the same working directory.
   - The destination is `<cwd>/.pistack/sessions/`. The writer creates the directory automatically. `.pistack/.gitignore` is created only when ichy-mode starts. Do not git add or write .gitignore elsewhere. Cleanup does not use git tracking as a deletion condition.
   - stdout is the summary the skill defines (12 lines at most). Details are the report. Exit codes and missing prerequisites are in `HOSTS.en.md`.
4. **Verify the result** (the PdM's job)
   - Do not declare completion from the summary alone. Confirm that a report path was returned and the file exists.
   - Running tests and verification commands is the job of that step's owner (the implementer, if a subagent).
   - The PdM does not run the test suite or `scripts/verify.sh` on their behalf.
   - What the PdM looks at is the summary, the report's verification commands and results, and that the report exists.
   - If verification was not run or is insufficient, do not run it on their behalf; restart that subagent.
   - Only when you did that step yourself, verify yourself as a completion condition.
   - Count remaining items with `bash <ichy-fix-dir>/scripts/list-findings.sh <report> --open` and `--must-fix` (read only a few TSV lines). Look at `*-REVIEW.md` for remaining items (do not count `*-SPEC.md`).
   - For `ichy-fix`, also look at verification commands and results in `## 対応ログ`. "fixed without verification" is unfinished.
   - For a request with `判断:`, do not return a question to the user. Restart follows session talk. The PdM does not decide that question.
   - For a request with no `判断:`, when one question is returned, return that one to the user. The PdM does not decide it.
5. **Iterate**
   - The basic round is `review` → `fix` → `review` with the same title. New implementation starts from `execute` after session talk.
   - The next `fix` is only when `list-findings.sh --must-fix` of the passed report has one or more lines. On resume, the `resume` path; after a re-review, that new report. If empty, do not start. Report `--open` even if it remains.
   - If the same report has one or more `--regression`, do not start a normal `fix`; follow "Stopping on regression". Do not have them choose another report.
   - Immediately before `fix`, record with `bash <skill-dir>/scripts/fix-record.sh fix --report <REVIEW to pass> --model <model>`. The value is the `<provider>/<model>` (or slug) actually passed. For `inherit` and when doing it yourself, the parent model (`baseline=`).
   - When the parent model is unknown (`none`), `-`. When a usage limit or connection interruption caused a fallback, rewrite with that value immediately before the restart. Also record for a `fix` of `指摘に対応して`.
   - `指摘に対応して` starts `fix` once regardless of severity, and stops when it returns. Do not loop. Do not retro or cleanup.
   - A REVIEW whose `--must-fix` is empty is resolved. low and info (old reports only) do not leave a REVIEW as `review-open` even if they are open. Distilling leftovers is `ichy-retrospective`.
   - A loop is `review` → `fix` → re-review with the same title (at most 3 rounds; stop when must-fix did not decrease from the previous round, or when a previous-round finding remains as must-fix).
   - Round count and stopping are decided, each time `review` returns, by the one line of `bash <skill-dir>/scripts/loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once> --start <REVIEW started> --latest <latest REVIEW>`.
   - `--start` is the REVIEW of the first `review`, or the `review-open` resume file. `--latest` is the output of `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh` with `--slug <slug>`.
   - stdout is `next=<fix|retro|refix-regression|stop-regression|stop-question|stop-unclosed|stop-unfinished|stop-no-progress|stop-max-rounds|stop-not-in-loop>` TAB `round=<n>` TAB `reason=<one line>`.
   - Start the next `fix` only when `next=fix`, and proceed to the loop-exit `retro` only when `next=retro` (for a session that has a phase ASK, first look at "Continuation of spec review" in "Splitting into phases". The same when resumed from an unfinished REVIEW, and when the latest SPEC is `ready` or `implementing`).
   - `next=refix-regression` and `next=stop-regression` follow "Stopping on regression". Otherwise stop, and write `reason` in the report.
   - The one regression re-fix is not counted in `round`, and the immediately following re-review does not compare must-fix counts. When a normal `fix` was also done on that REVIEW, count it as one round and also compare counts.
   - Whether a finding is the same as the previous round is checked only by the `- 前回: R-###` line. Even if the number is the same, if there is no `- 前回:`, it is a different finding.
   - This loop is held by `実装して`, `レビューして直して`, `続き`, a `review-open` resume that entered the loop because `--must-fix` had one or more lines, or after a regression re-fix entered the loop, and a request to proceed to session completion and delete SPEC / REVIEW / ASK.
   - **Stopping on regression (cause-based)**: if the latest REVIEW has one or more `--regression`, proceed in this order. (1) If `next=refix-regression`, look at the "Regression re-fix" conditions; if they hold, re-fix once and re-review with the same title. (2) If `next=stop-regression` (re-fix already used), or the (1) conditions do not hold, look at the "arena" trigger conditions. If it triggers, run arena, look at the result, then decide whether to stop. (3) If it does not trigger (conditions do not hold, or arena cannot start), stop the round there.
   - Do not start the next `fix`. Do not start `retro` or `cleanup`. This order takes priority over the `--must-fix` count. Stop even if `--must-fix` is empty.
   - Leave the report `partial`, write the regression IDs and titles and whether re-fix was used or why it was not done in `残`.
   - The loop exit is done only by the one line of `bash <ichy-cleanup-dir>/scripts/review-state.sh <latest REVIEW>`. The exit is only when `state=resolved`.
   - stdout is `state=<resolved|must-fix|question|regression|unclosed|unfinished>` TAB `must_fix=<n>` TAB `question=<n>` TAB `regression=<n>`. Every exit written as "`--must-fix` and `--regression` are both empty" means `state=resolved`.
   - `state=question` stops because a question remains. Do not retro or cleanup. Question lines are `bash <ichy-fix-dir>/scripts/list-findings.sh <report> --question`.
   - `state=regression` is stopping on regression, `state=unclosed` is a failure because a comment or code fence is unclosed, `state=unfinished` is a REVIEW that is not finished writing (`written` is not `yes`). None of them retro or cleanup.
   - For an old REVIEW with no `written` line, treat as unfinished one with `status: open`, 0 findings, and leftover template fields.
   - Only when that loop was left with `list-findings.sh --must-fix` empty and `--regression` also empty, start `retro` once with the same title. Also start it when the first review was already empty and `fix` was 0 times.
   - This is limited to the first `review` of `実装して`, `レビューして直して`, and session completion. A `review-open` resume that is empty from the start does not enter the loop. If the request is `レビューして`, `仕様だけ先に`, or `指摘に対応して`, it stops; otherwise read it as `next=retro` and proceed to the loop exit.
   - Pass the absolute path of the latest `*-REVIEW.md`. Latest is the one line of `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug>`. NNN order. Do not choose by mtime, `ls -t`, the resume-line path, or the summary path.
   - When cleanup's `対象` also includes a SPEC, `--kind any`. Exit 1 means that slug has no REVIEW. The target and input report to pass are only that absolute path.
   - Treat as success only after confirming the returned RETRO absolute path exists. If `retro` failed, or the RETRO was not saved, do not cleanup.
   - `実装して`, `レビューして直して`, `続き`, and session completion start the loop-exit `retro` only once, and after confirming the RETRO is saved, `cleanup --apply`. Do not start `retro` twice. The same for `review-open`.
   - Cleanup only when the latest REVIEW's `list-findings.sh --must-fix` and `--regression` are both empty, and the returned RETRO exists. Do not reconfirm counts. Do not return to the user with a dry run.
   - Deletion is only that title's SPEC / REVIEW / ASK. Leave the RETRO. Do not delete other titles or unresolved sessions.
   - Pass `cleanup --apply` to a subagent. Write "the user has approved deletion" in the task text. The PdM does not delete directly.
   - For these requests' `cleanup --apply`, write the absolute path of the latest `*-REVIEW.md` or SPEC in `対象`, and `入力レポート` is n/a. Pass that path to `cleanup-reviews.sh --apply`; do not run it with no args. Do not write `--force`.
   - `ichy-adr` after `cleanup --apply` succeeds is "ADR". Before passing `cleanup`, do "release the claim, record targets, start" in that order.
   - When `commit-mode.sh` is `resolved`, record targets immediately before passing `cleanup --apply`, and after that success (and `ichy-adr`) do "Session-completion commit" once. The same for `振り返り`.
   - When leaving with must-fix remaining (`stop-max-rounds` or `stop-no-progress`), or stopping on regression, do not start retro and do not cleanup. Report with the reason and stop.
   - `ichy-retrospective` treats a session with remaining must-fix, question, or regression as out of scope. Decisions may still change, so distillation would go stale.
   - When stopping because a question remains, do not retro or cleanup even after one restart. Skipping an existing RETRO or `--force` stays with `ichy-retrospective`. The PdM does not newly request `--force`.
   - `レビューして` alone, `仕様だけ先に`, and `解決済みを掃除して` have no loop, so do not retro. `レビューして` alone and `仕様だけ先に` also do not add cleanup. `ADRにまとめる` also has no loop and does not start ("ADR").
   - `振り返り` also has no loop. After confirming the RETRO that unnamed `retro` returned is saved, without asking, `cleanup --apply` only titles whose RETRO was created or appended this time.
6. **Report** (12 lines at most)
   - The report form is "Report format". Put the conclusion (1–2 lines per role) first.
   - For `振り返り`, list skipped titles (an existing RETRO already records them, so this time do not cleanup) and titles kept because of `ASK not done` as remaining tasks.
   - Skipped is `slug=` of `status=skipped` on the `RETRO:` line. `ASK not done` is taken from the slug column of lines whose reason is `ASK not done`, after having the cleanup subagent return `KEEP` lines of `cleanup-reviews.sh --porcelain` (`KEEP` TAB `<slug>` TAB `<kind>` TAB `<absolute path>` TAB `<reason>`). Do not cut the slug from the file name.
   - Skipped continues to appear on the `振り返り` choice, so tell that it can be deleted with `解決済みを掃除して`. Write that `ASK not done` is not deleted until the ASK is set to `done` or tidied.
   - Do not paste patches, finding bodies, or a copy of the summary.
## Test resource locks

Tests that use a shared resource take a lock on `.pistack/tmp/db/locks.db` with `skills/ichy-mode/scripts/resource-lock.sh`.
The one who runs the test takes it (the subagent; the PdM when the PdM runs the test itself). The PdM does not take it on their behalf at start.
There are named locks and a whole-project lock (`--project`).
The same name is one at a time. If it cannot be taken, wait; exceeding the limit is exit 124.
A dead pid expires it; when there is no pid, heartbeat and TTL expire it. A row of another host is not treated as a conflict.
It is distinct from a claim, and is not a substitute for a claim. The procedure is in the `ichy-execute` SKILL.md.

## Run records and stats

Each launch leaves one row in the `runs` table (the DB is `.pistack/tmp/db/stats.db`, separate from the lock DB; a legacy `runs` table in `locks.db` is migrated). Stats are `ichy-stats` (`bash <skill-dir>/scripts/run-record.sh stats`).

- The recording procedure differs per harness (the pi PdM does not call it). See `HOSTS.en.md` "Run records".
- Before and after a launch, call `bash <skill-dir>/scripts/run-record.sh start --step <step> --client <client> --slug <slug> --model <model> --cwd <working directory>` and `bash <skill-dir>/scripts/run-record.sh finish --id <ID> --outcome <outcome> --exit <exit code> --cwd <working directory>` with the args of `HOSTS.en.md` "Run records".
- If `start` output is empty, do not call `finish`.
- step is one of `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` / `arena-frame` / `arena-candidate` / `arena-judge` / `arena-graft`.
- Do not stop a step because recording failed (sqlite3 missing, DB broken, lock wait exceeded the limit, and so on).
- Stats need no judgement. Run `ichy-stats` (`bash <skill-dir>/scripts/run-record.sh stats`) directly, and print the table as-is (outside the 12 lines).
- Do not use session talk, claims, or subagents. If it prints `記録がありません`, say so as-is.

## Session talk

Session talk closes questions to ask the user before starting.
Session talk (product judgements only the user knows) remains. It is not a difficulty judgement of whether to do it yourself.
Targets are only `実装して`, `仕様だけ先に`, `レビューして直して`, and `指摘に対応して`.
`レビューして` alone and `cleanup` do not run it. When unfinished sessions are `choose`, do not start session talk.

There is a judgement when the task has a `判断:` line. The value is an absolute ASK path or `なし`.
When the line is present, the subagent does not stop on a question. If a path, close with the ASK answers. If `なし`, close with `現状維持`.
Only when the line is missing may the subagent return one question.

Decide one review title first. Express the subject briefly, and use a specified one if present. For `実装して` and session completion, look at "Title-specified resume". When it matches, do not ask except questions remaining on an `in-progress` ASK, and do not judge phase split either.
After 1 of this section, before the list, judge whether to split into phases ("Splitting into phases"). When splitting, the review title becomes the phase-1 title, and how questions and ASKs are created and closed is decided by that section first. When split, do not ask, and do not start phase 1 ("Splitting into phases").
When an ASK of the same title with `status: done` or `status: ready` already exists, do not redo session talk.
This ASK is decided by the one line of `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<review title>" --status done,ready`. Use one whose `title` is the same and whose `status` is `done` or `ready`. Same title means the slug made from the title matches the slug in the file name. Exit 1 means none. Do not read front matter and compare.
When an ASK of the same title (including `in-progress`) has `- フェーズ:` under `## 前提`, do the previous-phase check before claim acquire and start ("Splitting into phases").
Write that absolute path in `判断:`, and start. Print the one sentence once, immediately before first entering an autonomous run in the procedure. Do not print it in this step.
Session talk is run inline by the PdM. Do not make `ichy-ask` a subagent. Do not pass `ask` to a start.
The next two sentences apply only during session talk. They do not apply to doing a step yourself immediately before a start after that.
The PdM does not edit code. Do not write REVIEW and SPEC.
Only the session-talk ASK file is written by the PdM. Subagents cannot ask the user a question.

1. Read the request, README, AGENTS.md, and the target diff or report. Read only.
2. List only questions that only the user knows. Do not ask what the files already answer. Include every undecided item.
   - Target. What to change, and what not to change.
   - Observable completion. Acceptance criteria checked by automated tests.
   - Judgements that change behavior. Errors, compatibility, existing data.
   - Product judgements. Wording shown on screen, whether to break compatibility, security choices.
   - Whether to leave verification that cannot be automated.
   - Prohibitions. Commits, breaking changes, out of scope.
3. For `指摘に対応して`, include existing findings whose state is question in the list. Also include open findings whose fix would change behavior.
4. If the list is empty, do not create an ASK file (when an ASK line was chosen, do not use this step; follow "When an ASK line was chosen" below). The task `判断:` is `なし`.
   - Write decided facts in `前提:`. If there are no facts, `前提: なし`. Print the one sentence once, immediately before first entering an autonomous run in the procedure. Do not print it in this step.
   - The exception is when the request specifies an Issue number. Create and close an ASK to leave the number, and pass that absolute path to `判断:` ("Issue numbers").
5. If the list is not empty, create the ASK before the first question. When an ASK of the same slug with `status: in-progress` exists, do not create a new file; append to that ASK.
   - That ASK is the one-line absolute path of `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<review title>" --status in-progress`. If exit 1, create a new one.
   - `<ichy-ask-dir>` is the absolute path of `skills/ichy-ask`. Run at the project root. Do not `cd` into the `ichy-ask` directory.
   - Run `bash <ichy-ask-dir>/scripts/new-ask-file.sh "<review title>"` before the first question. If it fails, do not start asking.
   - Write the list in the ASK's `## 未解決・追加で聞きたいこと`, then print it once. Ask one question at a time. Combine questions only when told "ask them together". Do not repeat the same question; wait until an answer comes.
   - When the ASK's `## 前提` has `- 作業:`, attach `作業: <summary>` as one line immediately before the question text on each question. The summary is 1–2 sentences, including what to do and, if written, the state that means finished and out of scope. Do not add what is not on that line, and do not paste the full text. After an answer that changes the scope, make the summary reflect that answer. When asking together, attach it once at the start. Do not attach it on an ASK with no such line, and do not guess the work.
   - When a question has choices, print them as the numbered bullet list of "Presenting choices". Ask a question with no choices without numbering.
   - Record each answer on the spot with `bash <ichy-ask-dir>/scripts/append-ask-answer.sh`. When answered by number, write the chosen choice name as the answer.
   - Before leaving session talk, add to the list only additions that change scope, behavior, acceptance criteria, or verification. Make anything else a memo, and do not make a new question.
6. Do not start execute, review, or fix until the ASK is closed.
   - How to close is decided by the answer content. If there is content to turn into a SPEC and implement, `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK absolute path>" --status ready`; otherwise `--status done`. Wait until exit 0.
   - `ready` is an ASK that finished the hearing and is waiting for implementation. `execute` sets it to `done` when it creates a SPEC from that ASK.
   - `実装して` and `仕様だけ先に` are usually `ready`. `レビューして直して` and `指摘に対応して` do not create a SPEC, so usually `done`. The answer content decides, not the request path.
   - When which one is not obvious (when what should be done is not obvious), confirm with one question.
   - If the user aborted, run `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK absolute path>" --status abandoned`. Do not start. Do not print the leave-your-seat sentence. Report unanswered items.
   - Returning a question to the user is only this abort and the closing confirmation above.
7. "Leave it to you" and "keep the current behavior" are answers. Record them. Do not leave them unanswered.
8. For a subagent after an ASK was created, pass that ASK's absolute path to `判断:`. A `実装して` after `仕様だけ先に` also passes the same ASK.

When an ASK line (task memo) was chosen ("Presenting choices"), regardless of whether the list is empty, append to that ASK. Use the same slug's `status: in-progress` ASK, and do not create a new file.
When unanswered items remain, list only those items and ask one at a time.
If every item is answered, run `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK absolute path>" --status ready` or `--status done` according to procedure 6 (usually `ready`), confirm exit 0, pass that path to `判断:`, and start.
The exception is when a question of a task memo created by `ichy-adr` (`## 前提` has `- 申し送り元:`) is answered `行わない`. Even if every item is answered, do not set `ready` or `done`; treat it the same as an abort. Record the answer, run `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK absolute path>" --status abandoned`, confirm exit 0, do not start, release the claim, report that it was decided not to do it, and finish. The same when requested by title.
When the same question is answered `別のタスクを選び直す`, do not record the answer, and leave the ASK `in-progress`. Do not start; release the claim with `bash <skill-dir>/scripts/session-claim.sh release --slug <slug>`, reshow the list when there is no request (`bash <skill-dir>/scripts/request-menu.sh build`; recreate the save path), and wait. Do not report an abort.
When a `status: ready` ASK line is chosen, do not append, and do not ask. Do not run `bash <ichy-ask-dir>/scripts/finalize-ask.sh` either. Pass that absolute path to `判断:` and start `execute`. The exception is only the previous-phase check.

After session talk, the PdM does not decide those questions itself.
When execute returns `status: blocked`, or review or fix left a question, restart the same subagent once.
Write in the task that stopping is forbidden, and close with the ASK answers or `現状維持`. This restart is not counted in review and fix rounds.
If the second time also stops, report it as a subagent failure and stop. Do not ask the user.
Do not print "The leave-your-seat sentence" on this restart. Print "The delegation sentence" immediately before the restart.
Usage-limit and connection-interruption restarts are a separate count from this one.
## Splitting into phases

A large requirement that does not finish in one session is split into phases. Create one ASK per phase, and in chat stop at the split and ASK creation.
"Delegating the spec" is the judgement that splits spec and implementation owners, and is separate from this. Both may be used, and delegating the spec is judged again inside a phase.

- Targets: only new work of `実装して`, session completion, and `仕様だけ先に`.
- Do not split: a request that does not go through session talk, `レビューして直して`, `指摘に対応して`, resuming an unfinished session, when an ASK line was chosen, when an ASK of the same title already exists (regardless of `status`), when using an ASK that has `- フェーズ:`.
- If a request that has remaining phases has the same overall purpose as that ASK, do not split again, and do not create a new ASK. The same as choosing the ASK line of the remaining phase with the smallest number.
- Judgement: do it once, after session talk 1, before building the question list. Do not make a count or line-count threshold, or a score table. If told to split or not to split, follow that. When judgement cannot be made, do not split.
- Large example: several independent features, each needing a spec and a review.
- Not-large example: the change is wide, but it is a repetition of the same change.
- How to split: each phase is a unit that can finish in one session, and stopping does not break existing features. Order them so they depend only on previous phases.
- Title: `フェーズ<n> <content>`. The number is at the start. The slug is truncated at 40 characters, so putting the number at the end collapses to the same slug. Two digits from 10.
- Title check: pass every title to `bash <ichy-cleanup-dir>/scripts/session-slug.sh "<title>"`, and confirm the outputs differ from each other.
- Confirm that `bash <ichy-ask-dir>/scripts/find-ask.sh --slug <slug> --status in-progress,ready,done,abandoned` and `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind any --include-superseded` both exit 1 for each slug. If they overlap, change `<content>`.
- Confirming the split plan: before creating ASKs, print the plan once. Per phase, write the title, scope, and dependence on previous phases in 1–2 lines. Then, in the "Presenting choices" form, print 1. `この分割案で進める` 2. `分割せずに進める`.
- Accept free text as a revision of the plan, reflect it, and proceed. If a title changed, redo the confirmation. Do not reshow the plan. This confirmation alone is asked with no ASK, and the answer is recorded immediately after the ASK is created.
- If `分割せずに進める`, do not use this section and return to usual session talk. If aborted, do not create ASKs, do not start, report, and stop.
- Creating ASKs: after approval, acquire the phase-1 slug claim (do not acquire before approval). Run `bash <ichy-ask-dir>/scripts/new-ask-file.sh "<title>"` once per phase in phase order, and create every phase ASK before questions. The review title is the phase-1 title.
- What to write in the ASK: immediately after creating, write to every phase so it can be started from that ASK alone. `## 目的`, `- フェーズ: <n>/<total>`, every phase title (execution order), this phase's scope, out of scope (which phase does it), dependence on previous phases. Also write facts decided from the request and the files read.
- When the request specifies an Issue number: the `- refs を付ける Issue:` line under `## 前提`.
- First `Q-###`: the answer to the split plan. Record it on every phase ASK with `append-ask-answer.sh`. An ASK with no answers cannot be made `ready`.
- Questions: do not ask (including whole-request questions). Open points that affect the whole are left unanswered on the phase-1 ASK with `（全体）`, and are not copied to each phase ASK. Later phase-specific questions are asked when that phase starts.
- Whole-request answers are recorded on every phase ASK in the turn they are received. When an answer changes only the scope, fix every phase's description to that answer.
- Changing order and aborting: renumber from 1 in the new execution order. For a phase whose title changes, after confirmation create an ASK with the new title, copy description, answers, and unasked items, and set the original to `abandoned`. Unused ASKs are also `abandoned`. Fix remaining ASKs' `- フェーズ:`, title list, and dependence. If the title to proceed changed, also change the review title, and reacquire the claim with the new slug.
- How to close: leave every phase ASK `in-progress` (record the answer to the split plan). Do not make them `ready`. If aborted, set every created phase ASK to `abandoned`.
- Scope to proceed: do not start phase 1, and do not implement. Stop at the split and creating every phase ASK, and tell the user to run `ichy-durable` in a terminal to prepare and run the rest. When starting a phase later, proceed only that phase and stop.
- Previous-phase check: when starting `実装して`, session completion, or `仕様だけ先に` from a phase ASK, do this whether from a list line or a title (do not do it on unfinished-session resume).
- Before claim acquire, run the same two commands as the title check for each previous-phase title. If a file is found by any of them, that phase is unfinished (cleanup deletes files of a completed session). If unfinished remains, even if `ready`, ask once in the "Presenting choices" form: 1. `前のフェーズ「<title>」を先に進める` 2. `選んだフェーズを進める`. The title is the unfinished one with the smallest number.
- For 1, treat the request as `実装して`, and acquire the claim with that phase's slug. Do not stack confirmations. If `list-open-sessions.sh` has a line, treat it as that resume.
- Even if there is no line, if there is a SPEC that is not `superseded`, treat the latest SPEC as a `spec-pending` resume even if the latest REVIEW is resolved (if `ready` or `implementing`, start from `execute` (implement only); if `implemented`, start from `review`). If neither exists, the same as choosing that ASK line. If `abandoned`, reopen with `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK absolute path>" --status in-progress`, then use it.
- For 2, write in `前提:` that the previous phase remains unfinished. If there is an unanswered `（全体）`, ask it before the chosen phase's questions. Record the answer on every `in-progress` phase, and remove the asked question from phase 1's unresolved list.
- If an ASK requested by title is `in-progress`, the same as choosing an ASK line: append to that ASK, close it, then start.
- Continuation of spec review: in a session that has a phase ASK, if `next=retro`, regardless of the request and resume state, before `retro` read the latest SPEC (`bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind SPEC`) `status`.
- If it is not `implemented` (including when there is no SPEC that is not `superseded`), implementation is not finished, so do not proceed to `retro` or `cleanup`.
- If `ready`, start `execute` (implement only); for any other `status`, continue with "Unfinished sessions" `spec-pending`; if there is no SPEC, the same as choosing that ASK line.
- In the loop after implementation, pass `--request implement` to `bash <skill-dir>/scripts/loop-next.sh`, and the REVIEW created by the first `review` after implementation as `--start`.
- If `レビューして直して` or `仕様だけ先に`, stop without implementing, and write in `残` that it is unimplemented. Even if `execute` was already started, do not start it again; stop the same way.
- In a session with no phase ASK, use this rule only when the latest SPEC is `ready` or `implementing`. For any other `status`, or when there is no SPEC, proceed to the usual loop exit.
- The exception is when resumed from an unfinished REVIEW; use it even if there is no phase ASK. In that case, if there is no SPEC that is not `superseded`, proceed to the usual loop exit.
- retro and cleanup: targets are only the title of the phase that was proceeded. Remaining ASKs have different slugs and are not `done`, so they are not deleted, and they are not retrospective targets either.
- Commit: for `pr`, write the absolute paths of every phase ASK and "before starting, commit these ASKs and push them to the work branch" in the first `制約`.
- Do not do the first step yourself; pass it. After return, see whether `git cat-file -e "origin/<work branch>:<repo-relative path>"` and `git diff --quiet "origin/<work branch>" -- <ASK>` both exit 0. Do not judge from empty output. If non-zero, write the same thing in the next `制約`; if the last is also non-zero, write it in `残`. Write in `残` that an ASK matching `git check-ignore` cannot be committed.
- `resolved`: include remaining ASKs (`in-progress` or `ready`) in "Session-completion commit". They become `out` in `session-scope.sh`, so pass them to `--add`. Pass `abandoned` only if it is in HEAD.
- `none`: do not commit.
- Report: only when remaining-phase ASKs that are `in-progress` or `ready` exist, tell the user to run `ichy-durable` in a terminal, write remaining-phase titles and `status` in order in `残`, and add that they can be continued from the task memos. Immediately after a split, announce every phase ASK as remaining. When remaining ASKs become 0, do not announce. Do not write them in `範囲外`.
## Delegating the spec

When requirements are complex, `spec` writes the SPEC, and `execute` implements from that SPEC. When not complex, `execute` does both SPEC and implementation in one run.

- Targets: `実装して`, session completion, `仕様だけ先に`. Do not use it for other requests.
- Judgement: the PdM does it once, after session talk, before starting the first subagent. Do not ask the user.
- If told to have a tech lead write, or not to, follow that. Do not make a score or count table. When judgement cannot be made, do not treat it as complex.
- Complex example: spans several components, skills, or harnesses. Decides compatibility or migration.
- Not-complex example: the places to change and the behavior are obvious from the request and the ASK.
- Write the spec: start `spec` once. The role is `techlead`; the worker is `ichy-execute` (how to pass is in `HOSTS.en.md`).
- Pass `今回の範囲: 仕様のみ`, `判断:`, and `前提:` in the task text. Pass a `draft` SPEC as `仕様書:`, and have them finish writing it without creating a new SPEC. Do not do a `spec` judged complex yourself.
- Confirm: confirm the returned SPEC exists, `title` is the same as the review title, and `status` is `ready`. If not, stop as a failure, and do not start `execute`. If `blocked`, follow the one session-talk restart.
- Handoff: then start `execute`. `仕様書:` is that SPEC, `今回の範囲: 実装のみ`, `判断:` is the same value as `spec`.
- The implementer does not create a new SPEC, and does not rewrite requirements and acceptance criteria. Do not copy the SPEC contents into the task text. Do not insert a confirmation or `review` between `spec` and `execute`.
- For `仕様だけ先に`, do not hand off; after `spec`, `review`. A later `実装して` has a `ready` SPEC, so do not start `spec`; start from `execute` (implement only).
- Title-specified resume: for `実装して` and session completion, once the review title is decided, before judging phase split, session talk, and whether it is complex, print the slug with `bash <ichy-cleanup-dir>/scripts/session-slug.sh "<review title>"`, and run `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind SPEC`.
- If the returned SPEC `status` is `ready` or `implementing`, and `list-open-sessions.sh` has no line for that slug (spec review is resolved), do not treat it as new work; it is the same as that `status` of "Unfinished sessions" `spec-pending`.
- Write that absolute path in `仕様書:`, and start `execute` with `今回の範囲: 実装のみ`. Do not start `spec`, and do not create a new SPEC.
  - Pass to `判断:` the absolute path of the ASK from `bash <ichy-ask-dir>/scripts/find-ask.sh --title "<review title>" --status done,ready`. If none, `なし`. If only `in-progress` exists, append to that ASK, close it, then pass it. If it is a phase ASK, first do "Previous-phase check".
  - In the loop after implementation, pass `--request implement` to `bash <skill-dir>/scripts/loop-next.sh`, and the REVIEW created by the first `review` after implementation as `--start`.
  - When there is no SPEC (exit 1), and when it is neither `ready` nor `implementing`, do not use this item. When that slug has a line in `list-open-sessions.sh`, treat it as that line's resume.
- Pick model and effort separately for `spec` and `execute`. Write `spec → execute` in `実行`, and `techlead` and `implementer` in start order on the model line.

## The leave-your-seat sentence

The judgement is whether this is the one time immediately before first entering an autonomous run in that session.
Entering an autonomous run is when starting a subagent, or when starting a step done by yourself. The exceptions at the end of this section take priority over this judgement.
Immediately before first entering an autonomous run in that session, the PdM prints one sentence to the user. Print it only that once.
Before the sentence, run the start cue (procedure 3). The same when passing the first step, and when doing it yourself.
Print the sentence after the cue call finishes. Do not write the sentence in the message that calls the cue.
Even if the cue fails, print the sentence and proceed.
If a step done by yourself comes first, this cue also serves as that step's start cue. Print the sentence after the cue, before the work.
Do not print it again immediately before the first subagent after that. Do not print it on the second and later steps done by yourself either.
On a resume with no ASK, `続き` with no title, and resume after a `choose` selection, print it if it is immediately before first entering an autonomous run in that session.
The meaning is that from here on there is no dialogue, and the user may leave.
Do not fix the wording. Make it one sentence on the spot. In a progress remark that includes this sentence, do not announce that fixes will continue as the default continuation. The loop remains. `fix` when must-fix appears is done at that time.
If it is the same timing as "The delegation sentence", you may combine them into one line.
It is separate from the final 12-line report. Do not add this sentence to the 12-line report.

Examples of requests that print it are requests that enter an autonomous run after session talk.
`実装して`, `レビューして直して`, `指摘に対応して`, `仕様だけ先に`, and a request to proceed to session completion and delete SPEC / REVIEW / ASK.
Immediately before the first step of `レビューして直して` (`review`) and the first step of `指摘に対応して` (`fix`), print it whether passing or doing it yourself.
Also print it when the question list is empty and no ASK file is created. Then `判断:` is `なし`.
Also on a resume where an ASK of the same title is already `status: done` or `status: ready` and session talk is not redone, print it if it is immediately before first entering an autonomous run in that session.

The following are explicit exceptions that take priority over this judgement. The same when doing it yourself.
On an exception, print neither this sentence nor the start cue for the sentence. If passing the first step, do not run the cue; if doing it yourself, run only that step's start cue.
Do not print it for `レビューして` alone.
Do not print it for `解決済みを掃除して`.
Do not print it for `振り返り`.
Do not print it for `ADRにまとめる` (does not start a subagent).
Do not print it on a session-talk abort (`abandoned`). Do not print it on a `choose` stop itself.
Do not print it when stopping without starting and without starting a step done by yourself (for example when `review-open` has empty `--must-fix` from the start).
Do not print it on a subagent restart.
Do not print it again immediately before `review` / `fix` / `retro` / `cleanup` started after the first subagent. The same for `execute` after `spec`.

## The delegation sentence

Each time a subagent is started, immediately before it, the PdM prints one sentence to the user. This is separate from "The leave-your-seat sentence".
Targets are starts of `spec` / `execute` / `review` / `fix` / `retro` / `cleanup`, the one session-talk restart, a usage-limit restart, and a connection-interruption restart. Also print it immediately before a restart.
Immediately before the first subagent, after the start cue, print "The leave-your-seat sentence", then print this sentence.
When "The leave-your-seat sentence" was already printed for a step done by yourself, or when that section's exception applies, print only this sentence. If it is the same timing, you may combine them into one line.
Do not print it for a step done by yourself (does not start). Also do not print it on an abort, a `choose` stop, or stopping without starting.

What goes in the sentence is the assigned role name (`implementer` / `reviewer` / `techlead` / `staff`), the step name (`spec` / `execute` / `review` / `fix` / `retro` / `cleanup`), and that launch's provider, model, and effort.
The values are the values actually passed to that launch. Same format as the report model line (`<provider>/<model> <effort>`; if model is empty, `inherit`; if effort is empty, do not attach it).
The source of how to take them is `HOSTS.en.md` "Subagent model display" "The delegation sentence".
They are not the list values themselves, but the model and effort chosen for that launch. Do not use a model the subagent wrote itself.
Do not fix the wording. The PdM makes it one sentence on the spot.
Do not include this sentence in the final 12-line report.

## Unfinished sessions

When there is no target specification, run this before starting.

```bash
bash <ichy-cleanup-dir>/scripts/pick-resume-session.sh
```

`<ichy-cleanup-dir>` is the absolute path of `skills/ichy-cleanup`. Run at the project root. No args, `.pistack`, `.pistack/`, and `./.pistack` mean `<cwd>/.pistack/sessions`. Do not create the directory.
stdout is `no open session`, one `resume` line, `choose` and following lines, or `busy` and following lines. Only this command decides resume. Do not acquire a claim.

`no open session` is when there is no unfinished work, and when the directory is missing. Only then fall back to uncommitted changes. Do not include `.pistack/`.

`resume` is the one item to continue. After the tab are the state, slug, and absolute path of the resume file. Once the slug is decided, read the recorded Issue number ("Issue numbers").
If there is one unfinished item, resume even if the work tree is clean or the file is tracked. When there are several, `resume` is only when exactly one session has an uncommitted diff. Do not switch to a newer clean session.
Pass that absolute path as `対象` and `入力レポート`. Read the output of `bash <ichy-cleanup-dir>/scripts/list-open-sessions.sh` only for the names of other unfinished items. Do not take them as the target. Do not parallelize.
Write out-of-scope paths from `out` lines of `bash <ichy-cleanup-dir>/scripts/session-scope.sh --slug <slug>` (`out` TAB `<path>`). `in` lines are that session's changes.

`choose` stops. Either no session has an uncommitted diff, or two or more sessions do. Do not start. Do not start session talk. Do not pick the newest row. Do not default to `clean`. Exceptions for `振り返り`, `ADRにまとめる`, and `解決済みを掃除して` follow procedure 1.
Do not print the leave-your-seat sentence on this stop itself. When an ASK line is chosen, it is not a target of this stop; follow "Presenting choices".
Print those lines as the numbered bullet list of "Presenting choices". The user's number chooses that numbered line's path.
The chosen line enters the same continuation as `resume` of that state. The sentence immediately before first entering an autonomous run in that continuation follows "The leave-your-seat sentence".

When `resume` is `review-open`, first look at `bash <ichy-cleanup-dir>/scripts/review-state.sh <resume file>`.
If `state=unfinished`, it is a draft. The same even if findings are already written; do not look at `--must-fix` or `--regression` lines.
Do not start `fix`; have `review` finish writing that file, then join `review-open` and `spec-pending`. For `指摘に対応して`, do not start `review` either; report that it is midway and stop.

- Target: pass as `対象` the first found in this order. (1) The latest SPEC of the same slug (`bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind SPEC`). (2) The resume file's `target` and `scope` (when `target` is not `TBD`). (3) The previous REVIEW in the resume file's `supersedes`. If none of those exist, do not start `review`; report that the target is unknown and that a review is possible if the target is specified with the same title, and stop. Do not make the resume file itself the `対象`.
- How to pass: write in `前提` "書きかけのレポート: <resume file absolute path>。新しく作らず、このファイルを書き上げる。既にある指摘は消さず、番号も振り直さず、対象の全体をレビューして続きを書く".
- After return: `レビューして` and `仕様だけ先に` stop after the review only. Otherwise pass the resume file as `--start` to `bash <skill-dir>/scripts/loop-next.sh --request resume`, and follow procedure 5. A regression re-fix used in a previous loop is also used up.
- Exit: `next=stop-not-in-loop` when the finished review has no must-fix is reread as `next=retro`, because this review just finished. A request that starts `retro` when `implemented`, or when there is no SPEC, is the same as `implemented` of `spec-pending` below.
- On `next=retro`, even if there is no phase ASK, before `retro` look at the latest SPEC `status` with "Continuation of spec review" in "Splitting into phases". Do not proceed to `retro` or `cleanup` while leaving a SPEC that is not `implemented`.

Otherwise, for `review-open`, first look at that report's `list-findings.sh --regression`.
If one or more lines, pass the resume file as both `--start` and `--latest` to `bash <skill-dir>/scripts/loop-next.sh --request resume` (for `指摘に対応して`, do not pass it; proceed to the stop below).
When `next=refix-regression` and the "Regression re-fix" conditions hold, re-fix, and re-review with the same title. This enters the loop, and from then on follow procedure 5 (`--start` stays the resume file).
When `next=stop-regression`, or the conditions do not hold, start neither `fix` nor arena; write the regression IDs and reason in `残` and stop.
If there is no regression, look at `list-findings.sh --must-fix`. If one or more lines, start `fix`, and when it returns, re-review with the same title.
The loop-exit `retro` and `cleanup --apply` after entering this loop follow procedure 5.
In a session that has a phase ASK, if the latest SPEC is not `implemented`, do not proceed to the loop exit ("Continuation of spec review" in "Splitting into phases").
Even in a session with no phase ASK, do not proceed if the latest SPEC is `ready` or `implementing`.
If `--must-fix` is empty from the start, do not enter the loop. If the request is `レビューして`, `仕様だけ先に`, or `指摘に対応して`, stop and report remaining open items (do not retro or cleanup). Otherwise (`実装して`, `レビューして直して`, `続き`, session completion), read `next=stop-not-in-loop` as `next=retro` and proceed to the loop exit. That REVIEW is resolved, so it will not appear as `review-open` on the next resume. Remaining low and info are targets of `ichy-retrospective`.
Pass the resume file's absolute path as `対象` and `入力レポート` to `fix` and the re-review.
What is passed to the loop-exit `retro` is only the absolute path of the latest `*-REVIEW.md` after the re-review, not the resume file.

When `resume` is `spec-pending`, read the SPEC `status`. Do not create a new SPEC.
- `draft`, `implementing`, and `blocked` continue `execute` on that SPEC. If `draft` and requirements are complex, first finish writing that SPEC with `spec` ("Delegating the spec"). `blocked` follows the one session-talk restart.
- If `ready`, and `実装して` or `続き` with no title, continue that SPEC's Phase 2 with `execute` (`今回の範囲: 実装のみ`). If `レビューして`, review that SPEC.
- `implemented` enters review, then the fix loop. This resume starts the loop-exit `retro` only for `実装して`, `レビューして直して`, `続き`, or session completion. Conditions for `retro` and `cleanup --apply` follow procedure 5.

On a resume with no ASK, and on `続き` with no title, the sentence immediately before first entering an autonomous run follows "The leave-your-seat sentence".
On `resume`, if an ASK of the same slug is `status: done` or `status: ready`, do not redo session talk. On this resume as well, the sentence immediately before first entering an autonomous run follows "The leave-your-seat sentence".
If `status: in-progress`, continue that ASK. Do not create another ASK. Same slug means the resume-line slug matches the slug in the `*-ASK.md` file name. That ASK is decided by the output of `bash <ichy-ask-dir>/scripts/find-ask.sh --slug <slug> --status done,ready` and `--status in-progress` (each the one with the max `number`).

`busy` is when there is one or more unfinished items and every one of them is held by another run. Line 1 is `busy`. Each following line is `busy`, state, slug, absolute path, `host:owner`. When only some are held, treat only the unheld sessions as `resume` and `choose`.
Only when a list `handoff` line is chosen, `acquire --steal` and resume.
Otherwise, on a `busy` stop, do not start. Do not start session talk. Do not proceed to uncommitted changes. Exceptions for `振り返り`, `ADRにまとめる`, and `解決済みを掃除して` follow procedure 1.
Print ASK lines regardless of holding. If held (`held`), attach `（保持 <host>:<owner>）`; do not attach it for `own` and `stale`. When a held ASK line is chosen, also stop without `acquire --steal`.

A claim is `<cwd>/.pistack/claims/<slug>.claim`, one file per slug. Contents are `host`, `owner` (session ID; names are `HOSTS.en.md` "Session ID"; empty if it cannot be taken), `pid` (a live pid; empty if it cannot be taken), `started_at`, `heartbeat_at` (epoch seconds), `child_running` (`0` or `1`), `harness` (only shown). `host` is the host name; `HOSTS.en.md` "Host name" says how it is decided and how an old name is treated after a rename. It is your claim when the session ID is non-empty and matches `owner`, or on the same host when `pid` matches yourself. Do not drop your own claim from candidates.
On another host, or when pid cannot be compared, it is held if within TTL from `heartbeat_at`. TTL defaults to 1800 seconds and can be overridden with `ICHY_CLAIM_TTL_SECONDS`.
If TTL has passed and `child_running` is `0`, it is expired and may be stolen. If it is still `1`, it is held, and is not stolen automatically.
On the same host, a live pid is held. A dead pid is expired regardless of `child_running`. If pid is empty or cannot be taken, fall back to heartbeat.

When starting a run, acquire the slug of the session being resumed or the new title. Do not acquire on `choose` and `busy`. When an ASK line is chosen, acquire that slug in every state.
When a `handoff` line is chosen on `busy`, acquire with `--steal`. Do not acquire for `振り返り`, `ADRにまとめる`, and `解決済みを掃除して`.

```bash
bash <skill-dir>/scripts/session-claim.sh acquire --slug <slug>
bash <skill-dir>/scripts/session-claim.sh acquire --title "<review title>"
```

When the slug is written in the output, pass that slug to `--slug`. When starting with a new title, pass the review title to `--title`; do not make the slug by hand.
When only the slug is needed, use the one-line output of `bash <ichy-cleanup-dir>/scripts/session-slug.sh "<review title>"`.
If it fails, stdout is `busy` and the exit code is not 0. Do not start. Stealing and continuing is only with `acquire --steal` or `ICHY_SESSION_STEAL=1`. Then the claim is replaced with yours.

Immediately before start, `bash <skill-dir>/scripts/session-claim.sh heartbeat --slug <slug> --child-running 1`; immediately after return, `--child-running 0`.
On normal end, error, and EXIT / INT / TERM, release with `bash <skill-dir>/scripts/session-claim.sh release --slug <slug>`.
Immediately before passing `cleanup`, release only if you hold the slug, and do not hold the claim during that step.
`振り返り` does not hold a slug, so it neither heartbeats nor releases. When wrapping in one shell, `bash <skill-dir>/scripts/session-claim.sh run --slug <slug> -- <command>` does acquire through EXIT / INT / TERM release. After return, do not reacquire that slug.
## Standard patterns

On every row, start-time processing of "Fetch origin" has already succeeded (cloud environment: `fetch-origin.sh`; local development environment: `pistack-layout.sh`).
If either is not exit 0, do not proceed to that row. Do not start a subagent.

| Request | Order to run | Gate |
| --- | --- | --- |
| レビューして | `review` | Finish. Return remaining items and severity. Session talk does not run |
| 指摘に対応して (existing report) | Session talk → identify the report → `fix` | Finish when `fix` returns. Do not loop. Do not stop on a question |
| レビューして直して | Session talk → `review` → `fix` → `review` (same title) → `retro` → `cleanup --apply` | Loop exit follows procedure 5. Do not stop on a question |
| 実装して (new feature, first implementation) | Session talk → `execute` → `review` → `fix` → `review` (same title) → `retro` → `cleanup --apply` | Start after finishing session talk. Do not stop on a question. Loop exit follows procedure 5 |
| Proceed to session completion, distill, and delete SPEC / REVIEW / ASK | Session talk → `execute` → `review` → `fix` → `review` (same title) → `retro` → `cleanup --apply` | Only when implementation completion was requested. Loop exit follows procedure 5 |
| 仕様だけ先に | Session talk → `execute` (spec only) → `review` | The implementation `execute` passes the same ASK to `判断:`. Do not redo session talk. Also hand off the SPEC path |
| 解決済みを掃除して | `cleanup` (dry run) → user confirmation → `cleanup --apply` | Confirm the deletion count with the user, then apply. The PdM does not delete directly. Session talk does not run |
| 振り返り | `retro` (unnamed, title is `振り返り`, do not acquire a slug) → `cleanup --apply` (only titles whose RETRO was created or appended this time) | Session talk does not run. If 0, report `0 sessions` and do not cleanup. If `retro` failed, or the RETRO was not saved, do not cleanup. After confirming save, apply without asking. Do not return with a dry run. Deletion targets are only created or appended titles. If none, do not cleanup. Do not delete skipped/failed, other titles, unresolved, or sessions that still have an ASK that is not `done`. Leave the RETRO. Do not delete directly |

- An existing report prefers an explicit target. If unnamed, the absolute `resume` path of `pick-resume-session.sh`.
- Pass a `review-open` path to `fix` and the re-review. Do not have them choose another report.
- On `解決済みを掃除して` confirmation, if there are abandoned ASKs (`DELETE [ASK][abandoned ]`), also show that count.
- After confirmation, have them run `cleanup-reviews.sh --apply` with no args. Only this request deletes abandoned ASKs.
- The PdM may run the dry run (`bash <ichy-cleanup-dir>/scripts/cleanup-reviews.sh` with no args) directly (read-only). Always pass `--apply` to a subagent, and write "the user has approved deletion" in the task text.
- Enter the table's "Proceed to session completion, distill, and delete SPEC / REVIEW / ASK" only when implementation completion was requested.
- Implementation completion means the same request says to proceed to session completion and to delete SPEC / REVIEW / ASK.
- Loop-exit `retro`, `cleanup --apply`, `ichy-adr`, and "Session-completion commit" of `実装して`, `レビューして直して`, `続き`, and session completion follow procedure 5.
- When a re-review in the table's loop produces a regression, if the conditions hold, insert "Regression re-fix" once. `指摘に対応して` is out of scope.
- The table's `execute` becomes `spec` → `execute` (implement only) when requirements are complex. For `仕様だけ先に`, `execute` (spec only) becomes `spec`. Judgement and handoff are "Delegating the spec".
- When split into phases, do not run the `実装して`, session completion, and `仕様だけ先に` rows on the spot; stop at confirming the split plan and creating every phase ASK ("Splitting into phases"). When starting a phase later, apply this row to that one phase.
- That `cleanup --apply` also deletes the same session's ASKs. Only ASKs already distilled into the RETRO are deleted together with the session.
## Regression re-fix

When a re-review produces a regression, before stopping, try `fix` once, aiming to finish the flow.
Using a stronger model than the previous `fix` is permission, not an obligation.
Only when judging that a stronger one would fix it, pick a stronger model; if the same model is likely to fix it, re-fix with the same model.
Do not stop only because a strong model is not on the list. Do this before arena.

- **Target**: only a round where `loop-next.sh` returned `next=refix-regression`. `指摘に対応して` is out of scope.
- **Conditions** (do it only when all hold. The PdM judges. Do not make a strength order table):
  - From the regression contents, there is a prospect of fixing it. A regression that is a spec contradiction or needs a person's judgement, or a regression caused by the environment, has no prospect.
  - Do not stop based on whether a list exists or whether a strong model exists. When there is no list, or it cannot be read, `inherit` as in procedure 3.
- **Model**: usually, narrow the list to the `implementer` range with procedure 3's rules, and pick one entry by difficulty and subscription preference.
  - Only when judging that a stronger model than the previous `fix` would fix it, for this one time do not use the `same` cap, and pick one strong element from the list without passing it through `filter`.
  - An element stronger than the PdM may also be picked. Do not pick outside the list, and do not `inherit`.
  - Read the previous `fix` model from `fix_model=` of `bash <skill-dir>/scripts/fix-record.sh show --latest <latest REVIEW>`.
  - stdout is `refix=<available|used>` TAB `refix_report=<path|->` TAB `fix_model=<model|->`. If `-`, do not pick a strong element; pick with the usual range.
  - Effort stays procedure 3's rules, and the cap is `max_effort` (unset is `high`).
- **Once only**: once per loop. Use is left in `regression_refix`, and `loop-next.sh` reads it from REVIEWs after `--start`.
  - A different loop with a new `--start` can use it once again. For `--request resume`, records before `--start` are also used up.
- **Procedure**:
  1. Immediately before start, run `bash <skill-dir>/scripts/fix-record.sh refix --report <latest REVIEW> --model <model> --start <the --start passed to loop-next.sh>`.
     Write to `--model` the value actually passed to that launch. For `inherit`, pass the parent model; when the parent model is unknown (`none`), pass `-`.
     Do not attach `--start` on a `--request resume` loop. If not exit 0, do not re-fix; treat it the same as when the conditions do not hold.
  2. Start `fix` as a subagent. Do not do it yourself. `対象` and `入力レポート` are the latest REVIEW.
     `今回の範囲` is `回帰の再 fix: <every regression ID>。同じレポートの open の指摘も直す`.
     Regression IDs are every line of `bash <ichy-fix-dir>/scripts/list-findings.sh <report> --regression`. If the same report has must-fix open items, fix them together in this one run.
     Write in `前提` the absolute path of the previous REVIEW that has the previous `fix` action log.
  3. When it returns, `review` (re-review) with the same title, and run `bash <skill-dir>/scripts/loop-next.sh`.
- **Result**: if the re-review has 0 regressions, return to the usual loop. If one or more remain, do not repeat the re-fix; proceed to (2) of "Stopping on regression".
- **question**: when both regression and question exist, look at regression first. If a question remains on the re-review, stop with `next=stop-question`.
- **Usage limit**: when picked with the usual `implementer` range, pick candidates with `--strength` attached, the same as "Usage limit".
  - When judging to use a strong model, do not attach `--strength` to `bash <skill-dir>/scripts/quota-fallback.sh select`, and pass elements not judged strong and `inherit` one by one with `--exclude`.
  - Immediately before the restart, rewrite the value with `bash <skill-dir>/scripts/fix-record.sh refix --replace`. A connection-interruption restart is the same, plus `--other-provider`.

## arena

Before stopping a round on regression, have candidates implement in parallel, judge once, and integrate. Candidates and the judge are taken from the list.

- **Trigger**: the latest REVIEW has one or more `--regression`, and "Regression re-fix" was already used or that round does not meet its conditions. Arena may also be instructed from the start. In that case, do the same procedure as a regression round after the first `execute`, against new implementation.
- **No-op**: `pick-judge` exits 3 (`--judge` is empty, or the same provider as the parent), or `prepare` exits 1 (`--pick` or `--judge` is missing, the list has fewer than 2 entries, or fewer than 2 elements entered the implementer range). Then stop on regression as before.
- **Procedure**:
  0. Decide the judge source. If `range reviewer` is `apply=yes`, label and run `bash <skill-dir>/scripts/strength-range.sh filter --role reviewer --entries "<list>" --label "<element>=<label>" ...`.
     Only when stderr is `strength-range: mode=in-range`, pick one from that output whose provider differs from the parent, by difficulty and subscription preference (do not pick by output order).
     When `mode=nearest`, a non-zero exit, or judgement cannot be made, pass `--judge ""` (exit 3, no-op; does not fall back to another element).
     If `apply=no`, pick from the whole list with the same rule. `bash <skill-dir>/scripts/arena.sh pick-judge --judge "<judge>"`. If exit 3, create neither ARENA nor worktree; return to a person on regression and stop.
  1. `bash <skill-dir>/scripts/new-arena-file.sh --session <absolute path of the latest SPEC or REVIEW of the same slug>`. Output is the ARENA absolute path.
  2. `bash <skill-dir>/scripts/arena.sh prepare --cwd <cwd> --judge "<judge>" --pick "<element>,<element>[,<element>]"`.
     Candidates are 2–3 from the list narrowed to the implementer range, by difficulty and subscription preference. Do not pick by order. Do not fill the count from outside the range.
     If `range implementer` is `apply=yes`, label and run `bash <skill-dir>/scripts/strength-range.sh filter --role implementer --entries "<list>" --label "<element>=<label>" ...` (do not attach `--count`; `--count` fills from outside the range when in-range is short). Prefix `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"`.
     Only when stderr is `strength-range: mode=in-range`, pick 2–3 from that output.
     If there is only 1 candidate, pass that one to `--pick`; when there are 0, `mode=nearest`, a non-zero exit, or judgement cannot pick 2 or more, pass `--pick ""`.
     When subscription and payg are mixed, payg may be swapped for a comparable subscription. When billing kind cannot be judged, pick by difficulty only. If `apply=yes` and an element's strength cannot be judged, pass it to `filter` without a label.
     `prepare` prefixes `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` only when `--parent` is not attached. Without the prefix and without `--parent`, the parent slug cannot be decided and it is exit 3. Prints `run=<dir>`.
     If exit 1, rewrite the ARENA `status: running` to `status: skipped`, return to a person on regression, and stop (there are no candidates, so finish is unnecessary).
  3. `bash <skill-dir>/scripts/arena.sh frame --run <dir> --arena <ARENA> --title <title> --review <REVIEW>`.
     techlead writes a rubric (3–6 items) into `## Frame` once. Pass one model picked in the techlead range for this one launch. If not passed, start-time effort. Also start-time effort when judgement cannot be made.
  4. `bash <skill-dir>/scripts/arena.sh fanout --run <dir> --arena <ARENA> --spec <SPEC> --judgement <なし or ASK absolute path> [--efforts "<level>,<level>[,<level>]"]`.
     Start candidates in parallel, and wait until every one finishes. `--efforts` lists levels in candidate order; empty is start-time effort with cap `max_effort` (unset is `high`).
     Even if some candidates fail (connection interruption, usage limit, timeout, or any other reason), it is exit 0 when two or more succeeded; go on. Do not start a failed candidate again.
     On a non-zero exit (one or fewer succeeded), do not run 6 and 7; run only `collect` and `finish`, return to a person on regression, and stop.
  5. `bash <skill-dir>/scripts/arena.sh collect --run <dir>`. Write each candidate's changes to `c<n>.patch` (diff against the base commit recorded by prepare).
     A candidate that succeeded but changed nothing is not used. Go on to 6 only when the last line is `next=judge` (two or more usable candidates). On `next=finish`, do not run 6 and 7; run only `finish`, return to a person on regression, and stop.
  6. `bash <skill-dir>/scripts/arena.sh judge --run <dir> --arena <ARENA> --title <title>`. The model is the judge `prepare` left. Do not pass it. The judge and the integration get only the patches of the usable candidates.
  7. `bash <skill-dir>/scripts/arena.sh graft --run <dir> --arena <ARENA> --spec <SPEC> --title <title>`.
     Pass one model picked in the implementer range for this one launch. The result remains uncommitted; the integration note is `## 統合`, and verification is `## 検証と残回帰`.
  8. `bash <skill-dir>/scripts/arena.sh finish --run <dir> --arena <ARENA>`. Record each candidate's result (succeeded, failed and why, changed nothing), diff stat, and patch in `## 候補差分`, and delete worktrees and branches. Even on a mid-failure, `finish` at the end.
  9. `review` (re-review) with the same title.
- **Harness**: candidate columns, how the judge is chosen, and how to start are `HOSTS.en.md` "arena". Steps 3–7 are replaced by the procedure written there (add `--parent` to 0 and 2). On a harness that does not start, do not begin arena; return to a person on regression.
- **Subagent handling**: print "The delegation sentence" immediately before start. Subagents do not create RETRO / REVIEW / SPEC.
- **Result**: if the re-review `--regression` is 0, return to the usual loop. If one or more remain, leave the REVIEW `partial`, write the regression IDs and titles in remaining, and stop. Do not retro or cleanup. ARENA remains.
- **Commit**: arena does not commit or push. `pr` and `resolved` handling follow the usual completion processing after arena.
- **Loop count**: arena is once per regression of one round. Do not do a second time in the same round. Even if the re-review after arena returns `next=refix-regression`, do not re-fix; return to a person.

## Subagent task text (template)

A subagent cannot see the current conversation. Fill in the following so it is self-contained.

```text
目的: <what this subagent should achieve>
判断: <only when session talk was done. ASK absolute path, or なし. Do not write the line for レビューして and cleanup>
前提: <facts decided from the repo and the request. なし if none>
作業ディレクトリ: <absolute path of the repo>
対象: <file / diff / PR / document. If unnamed, unfinished session. If none, uncommitted changes. For cleanup --apply of 実装して, レビューして直して, and session completion, the absolute path of the latest *-REVIEW.md or SPEC. retro of 振り返り is 名指しなし (TARGET lines of list-retro-targets.sh). cleanup of 振り返り is 名指しなし (slugs of titles whose RETRO was created or appended this time; limit with --slug)>
仕様書: <absolute path of the SPEC that spec / execute / review targets. n/a if none>
レビュータイトル: <fixed title. Do not change on resume or re-review. 振り返り is 振り返り>
入力レポート: <for fix, a review-open re-review, and loop-exit retro, the absolute path of that session's latest *-REVIEW.md. Other review / cleanup, and retro of 振り返り, are n/a>
今回の範囲: <example: critical and high only / findings R-001–R-004 / all. Regression re-fix is 回帰の再 fix: R-002, R-003. Also fix open items of the same report. spec is 仕様のみ. execute that is passed a ready SPEC is 実装のみ>
制約: if `scripts/commit-mode.sh` is `none` or `resolved`, do not commit or push (except cleanup's deletion commit). If `pr`, turn the changes into a pull request. Do not change out of scope. <copy if specified>
Issue: <only for execute and fix, when the subagent commits and there is an Issue number. Example: #65. Otherwise do not write the line>
返すもの: the SKILL.md "Summary" form (12 lines at most) and the absolute path of the created/updated report
```

- This process is non-interactive. When there is `判断:`, do not stop on a question. If an ASK path, close with those answers. If `なし`, `現状維持`.
- Only when there is no `判断:` line, gather what you want to ask into one, stop execution, and return it as a question in the final message.
- On a re-review, state explicitly "confirm whether each R-### of the previous `<path>` is resolved, and create a new report with the same title using `new-review-file.sh --supersede-previous`".
- Confirm whether the previous report became `superseded` by `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug>` returning the new report.
- Write `回帰の再 fix:` only for the one "Regression re-fix". Do not write it on a normal `fix` (if not written, do not fix regression).
- Always pass the report path to `fix`. If not passed, the subagent may choose another report.
- For loop-exit `retro`, write only that session's latest `*-REVIEW.md` absolute path in target and input report. Do not write "the user has approved deletion". Do not write `--force`.
- `cleanup --apply` of `実装して`, `レビューして直して`, and session completion, as in procedure 5, writes "the user has approved deletion", writes the absolute path of the latest `*-REVIEW.md` or SPEC in `対象`, and `入力レポート` is n/a. Do not write `--force`.
- For `retro` of `振り返り`, `レビュータイトル` is `振り返り`, `対象` is `名指しなし（list-retro-targets.sh の TARGET 行）`, and `入力レポート` is n/a. Do not acquire a slug.
- Write in `返すもの` that each `RETRO:` line is accompanied by that state (created / appended / skipped / failed).
- Titles of `cleanup --apply` of `振り返り` are `slug` of RETROs that `retro` returned as created or appended and whose existence was confirmed. If none, do not cleanup.
- `対象` is `名指しなし（今回 RETRO を作成または追記したタイトルの slug: <slug>, ...）`, and write "the user has approved deletion" in the task text.
- The subagent runs `cleanup-reviews.sh --apply --slug <slug> ...` once, attaching one `--slug <slug>` per slug. Do not use `cleanup-reviews.sh --apply` with no args.
- Deletion targets are only those titles. Do not delete skipped and failed, other titles, unresolved, or sessions that still have an ASK that is not `done`. Leave the RETRO. Do not return with a dry run. Do not write `--force`.
- Do not read these slugs by hand. Pass `RETRO:` lines to stdin and run `bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended`, and use only the slugs on that stdout. `<ichy-retrospective-dir>` is the absolute path of `skills/ichy-retrospective`. Confirm existence and `slug`, and drop skipped. If exit 1, do not cleanup.
- Write in cleanup's constraint that even for `none` or `resolved`, the commit of successfully deleted tracked files is done as specified by ichy-cleanup.
- This deletion commit is not the PdM's commit. The PdM's commit is as in the principles.
- For `resolved`, do not write "Session-completion commit" in the subagent task text. Do not have the subagent do that commit.

## Usage limit

When a subagent ends on a usage limit, if there is a list, pick the next candidate from the same list and restart the same subagent.
A usage limit is only when the exit code is 5 and stderr has `dispatch: usage limit`.
If the exit code is 5 but that line is missing, it is a subagent failure, and do not restart.
Detection, candidates, and selection are in `HOSTS.en.md` "Usage limit". Candidates are the list minus the failed model, and last is implicit inherit.
Even for fallbacks, among candidates judged comparable by price, take subscription first. The PdM does not judge billing kind itself.
Apply the strength range to fallbacks as well. If `range <role>` is `apply=yes`, label, call `bash <skill-dir>/scripts/quota-fallback.sh select`, and attach `--strength "<element>=<label>"` to `select` per element.
The script skips out of range. When none are in range, try out of range in order of closeness to the baseline (group equal distances, and take subscription first inside a group), pick even if out of range, and continue the start.
Only a "Regression re-fix" restart follows that section's "Usage limit".

If the list is unset, do nothing. Treat the exit as a normal subagent failure.

`--resolved-*` passed to selection is the parent provider and model. The inherit resolution is the value of a restart that does not attach explicit provider and model, and is always the parent.
`--failed-*` is the provider and model actually passed to the failed launch. When empty, treat this resolution as the failed model.
When the resolved provider and model both match the failed model, do not restart.

Restart once per candidate. If selection is non-zero, do not restart. 4 is a normal stop with no candidate. 1, 2, and 3 are failures.

This count is separate from session talk's "restart the same subagent once". They do not consume each other's counts.
Do not count it toward the max of 3 review and fix rounds.
Do not print the leave-your-seat sentence on this restart. Print "The delegation sentence" immediately before the restart. That sentence's values are the values actually passed to the restart.
How to write the model line and `残` follows "Report format".

Unknown models are out of scope. A temporary payg rate limit (`429` / `rate limit` / `too many requests` alone) is not a usage limit; handle it with "Connection interruption".
Subscription provider account/plan rate-limit wording is terminal, and when `dispatch: subscription-rate-limit` is present, attach `--subscription-rate-limit` to `select`.

## Connection interruption

When a subagent ends on a connection interruption or a temporary rate limit, if there is a list, continue the same step with a model of another provider.
The target is only when the exit code is 6 and stderr has `dispatch: provider interrupted`. If either is missing, do not restart.
Timeout and cancel are out of scope. Use it for all of `spec` / `execute` / `review` / `fix` / `retro` / `cleanup`. Do not use it for arena candidates.
Detection and selection are in `HOSTS.en.md` "Connection interruption".

1. Call the same `bash <skill-dir>/scripts/quota-fallback.sh select` as "Usage limit", with the same `--state` and the same way of attaching `--strength`, and add `--other-provider`.
2. If it returns non-zero, do not restart. Do not start again on the same provider. Leave mid-work changes; do not undo them.
   Report as a failure and stop, and write in `残` that the change is midway and can be resumed later. Do not delete an unfinished REVIEW either.
3. If chosen, look with `bash <ichy-cleanup-dir>/scripts/latest-session-file.sh --slug <slug> --kind any` whether this step created a SPEC / REVIEW.
4. Restart the same step with the chosen model. Do not change the original task text; add the following to `前提`.

```text
- 前のサブエージェントは、このステップの途中でプロバイダとの接続が切れて終了した。作業は途中まで済んでいることがある。
- 始める前に、作業ツリーの変更（`git status` と `git diff`、`pr` ならコミットも）と、書きかけのレポートを確かめ、続きから進める。最初からやり直さない。
- 作業ツリーの変更を取り消さない。前のサブエージェントのものか分からない変更には触らない。
- 書きかけの SPEC / REVIEW / RETRO があれば、そのファイルを書き上げる。同じ内容のファイルを新しく作らない。書きかけのレポート: <absolute path; なし if none>
```

Restart once per candidate. If it interrupts again, repeat from 1. If it ends on a usage limit, follow "Usage limit" (`--state` is the same file).
Counts (separate from the one session-talk restart, not counted toward the max of 3 rounds), not printing the leave-your-seat sentence, and printing "The delegation sentence" are the same as "Usage limit".

## On failure

Exit-code meanings are in `HOSTS.en.md`.

| Symptom | PdM response |
| --- | --- |
| Start-time origin fetch or layout cleanup is not exit 0 | Do not start a subagent. Do not move the work tree. Report the one stderr line |
| Missing prerequisite (cannot start a subagent) | **The PdM does not do the work in this process**. Fix the environment or return to the user |
| Nested start | The PdM's call is wrong. Fix it to one level |
| Timeout | Check the partial report, and rerun or return the judgement to the user |
| Usage limit | Follow "Usage limit" only when stderr has `dispatch: usage limit`. If the line is missing, do not restart. If there is no list, stop as a normal failure. Do not pick a model on your own |
| Connection interruption | Follow "Connection interruption" only when the exit code is 6 and stderr has `dispatch: provider interrupted`. If the line is missing, do not restart |
| Other | Summarize the subagent stderr tail in 1–3 lines and report. Do not retry on your own repeatedly |

- The no-proxy rule when a subagent cannot start because of a missing prerequisite (exit 3, the tool or type used to start is missing) is not the difficulty judgement immediately before start. Even for a light step, do not do it yourself when it cannot start.
- If a subagent says "could not create the report" or "could not verify", treat it as a failure. Do not treat it as success from the summary wording alone.
- If `execute` returns `status: blocked`, do not proceed to `review` and `fix`. For `spec` as well, do not proceed to the next step. Do not return the question to the user.
- As in the session-talk section, restart the same subagent once. If the second time is also `blocked`, report it as a subagent failure and stop.

## Do not

- Violate procedure 3's judgement of doing it yourself, the start cue, "The leave-your-seat sentence", or "The delegation sentence".
- Violate "Presenting choices". The PdM choosing a request that was not on the list.
- Violate "Session talk". Making `ichy-ask` a subagent. Passing `ask` to a start.
- Change procedure 5's loop start conditions (must-fix, retro, cleanup). Announcing that fixes will continue as the default continuation.
- Pick `spec` / `execute` / `review` model and effort without aiming for empty must-fix on the first review.
- Do "Regression re-fix" twice in one loop. Stop a re-fix only because a strong model is not on the list. When picking a strong model that the usual range would not pick, pick outside the list or `inherit`.
- Update ADRs outside the "ADR" section. End an ADR divergence as a report to the user.
- Violate "Splitting into phases".
- Violate "Fetch origin". Calling `fetch-origin.sh` in a local development environment.
- Run tests or verification commands on behalf of a subagent. The PdM covering insufficient verification.
- Report another session's or the user's commits, pushes, or uncommitted changes as a problem, or ask for confirmation of them (except the "Principles" exception).
- `git commit` / `git push` without a request when `commit-mode.sh` is `none` or `resolved` (except cleanup's deletion commit, "Session-completion commit", and `ichy-adr`'s own commit).
- A commit outside "Session-completion commit" conditions. Including unrelated `out` or other titles. `--no-verify`. Push or pull request for `resolved`. Having a subagent do that commit.
- Having `cleanup --apply` run without confirmation outside procedure 5 and `振り返り` conditions. Having `cleanup --apply` of `振り返り` run with no args. Deleting directly.
- Violate "Issue numbers".
- Resume `busy` when it is neither `handoff` nor `ICHY_SESSION_STEAL=1`. Stealing another claim with `--steal` except for `handoff`.
- Change the review title midway (except when changing titles because of a phase-order change).
- An infinite loop. For `pr`, failing to have a pull request created when there is a diff.
- Paste subagent output as-is, or say "done" without reading the report.
- Copy `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup` procedures into this skill and reimplement them (each SKILL.md is the source of truth).
- Do the work in this process when a subagent cannot start because of a missing prerequisite.
- Reread a dry-run-only cleanup as doing `cleanup --apply` yourself.
- Except `ichy-adr`, commit or push when doing a step yourself.
## Report format

```text
## ichy-mode
- 依頼: <one line>
- 結果: <one line per role. must-fix count, remaining open, question, regression counts>
- コミット: <short hash subject / なし (reason)>
- 実行: review → fix → review <when a regression re-fix was done, continue with → fix（回帰の再 fix）→ review>
- モデル: <role>=<provider>/<model> <effort> / <role>=<provider>/<model> <effort>
- レポート: /abs/path/to/report.md
- 残: <なし / items>
- 他: <other unfinished sessions. なし if none>
- 範囲外: <uncommitted changes the PdM judged unrelated to the session. なし if none>
- 次: <なし for 実装して, 仕様だけ先に, レビューして直して, 指摘に対応して. Only when session talk was aborted, or the same subagent stopped twice, that content. When there are two or more candidates, do not write the candidates on this line; write only what is being decided in one line, and put a numbered list below. なし if none>
```

- When `次` asks for a judgement with choices, use the numbered bullet list of "Presenting choices".
- On the `次` line, write in one line what is being decided, then continue with a numbered list and one line that the answer can be a number and that free text is also accepted.
- Do not list choices as unnumbered bullets. This list is not counted in the 12 lines. Write a judgement with no choices without numbering.
- Do not list candidate requests in prose on the `次` line. Do not write a condition-and-candidate pair on one line.
- When there are two or more candidates, the `次` line is only what is being decided, and candidate requests are written only in the numbered list below.
- Do not report other sessions' activity as an extra such as `確認してほしい点`. Write only slug and state in `他`, and only paths in `範囲外`; attach neither explanation nor evaluation ("Principles").
- "モデル" is a dedicated one line. Do not attach it to the result line. Join only started roles, in start order, with ` / `.
- Each value is `<provider>/<model> <effort>`. If model is empty, `inherit`; if effort exists, continue with a space. If provider is empty and model exists, `inherit/<model>`. If effort is empty, do not attach it.
- Do not use a model the subagent wrote itself. Write not the list value, but the value actually passed to that launch. How to take the value is in HOSTS.en.md.
- When a usage limit or connection interruption caused a fallback restart, write that fact as one line in `残`. That line's model is the value actually passed to the restart.
- "コミット" is a dedicated one line. Do not mix it into the `結果` line, and do not omit it for any request, including when not committed.
- The value starts with `<short hash> <subject>` if this request's changes were committed, and `なし（<reason>）` if not.
- Besides "Session-completion commit", also write `ichy-adr`'s own commit and a subagent's implementation or fix commit (`pr`, or when made explicit). Several are joined with ` / `.
- When it is only cleanup's deletion commit, write `なし（セッションファイルの削除コミットのみ）`. For `none`, when conditions are not met, or when there is no diff, write `なし` and the reason.
- On failure, write `なし（コミットに失敗）`, and write one line in `残`.
- When `issue-refs.sh check` printed `unverified` for a number, write `Issue=#<number> 未確認（<reason>）` in `結果`.
- For work split into phases, write remaining phases in `残` ("Splitting into phases"). Do not write them in `次`. Task memos created by `ichy-adr` are the same ("ADR").
- Test and verification results are taken from that step's subagent summary. Do not write them as if the PdM ran them.
