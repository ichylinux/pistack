---
name: ichy-adr
description: Distill RETRO decisions into canonical ADRs under .pistack/adr — one file per genre, rewritten in place, with an index of genre, status, and path. Only decisions that are both clear and cross-cutting become ADRs; local implementation choices stay in the RETRO and vanish with it. When a later decision overturns an earlier one, append a new ADR and mark the old one superseded by default; rewrite in place only for corrections. When the project config names a canonical language, a translation language, and a translation directory, translate only genre files whose canonical bytes changed and refresh that directory's index. Before a RETRO is deleted, the unfinished work in its handoff notes (次回への申し送り) is saved as task memos, one in-progress ASK per piece of work. A RETRO is deleted once it has been evaluated. Internal skill run inline by ichy-mode; it is not a direct entry point.
---

# ichy-adr

Distill RETRO decisions into ADRs that will be referenced later. The destination is `.pistack/adr`. One genre file holds several ADRs. One RETRO may touch several genres, and several RETROs may touch the same genre.

**ADRs lose value if they only accumulate.** An index where every item is `accepted` cannot show "the current norm". So narrow the writing bar (only cross-cutting decisions that are hard to reverse), and mark overturned items `superseded` without deleting them. Following the index status column for `accepted` leaves only the current norm.

Read `HOSTS.en.md` in the same directory first for harness differences (invocation, how subagents are started, model resolution, and link targets).

Write reports, summaries, and ASK files in English.

This skill is an internal skill that `ichy-mode` runs inline; it is not a direct entry point.

## Principles

- **ADR location is `.pistack/adr`.** The index is `.pistack/adr/README.md`. Scripts automatically update genre, ADR, heading, status, and location. The ADR column is a Markdown link to that ADR's heading anchor. The location column stays a relative path. Do not edit by hand.
- **Reuse existing genre names first.** A new genre is a last resort, and the script is given `--new-genre`. Do not pass `--new-genre` when appending to an existing genre.
- **When the same norm is overturned, add a new ADR and mark the old one superseded.** Passing `--supersedes <old id>` to the new ADR sets the old ADR's `- status:` to `superseded` and adds `- superseded-by: <new id>`. In-place (rewriting the same id) is only for typos, wording of translations, and extra impact notes. Do not use in-place when the judgement changed.
- **`--supersedes` is limited to the same file.** An id in another part of a split genre fails with `adr is in another part`.
- **Keep history only when reversals are decision material.** When keeping it, use `--history`. `--history` fully replaces `### 経緯`. To keep past history as well, pass the existing history too. If a later rewrite omits the history flag, the existing `### 経緯` remains. Use `--clear-history` only when deleting it.
- **Do not set a split threshold.** Call `split-genre.sh` only when you judge at runtime that decision units can no longer be followed in one file. The script does not split by count or line count.
- **Write only clear decisions.** Make an ADR only from a decision whose background and reason explain "why that action was taken". Do not write a decision whose background or reason is empty, or whose reason is only a restatement of the decision.
- **Make ADRs only from cross-cutting decisions that are hard to reverse.** The writing bar is `明確` and `横断` (the procedure's judgement).
- **Do not make local decisions into ADRs.** Values of one function, one test, or one fixture, work order, and content that a commit message is enough for are judged `局所`, not written to an ADR, and passed to `--skipped`. They vanish with the RETRO.
- **Do not add decisions without evidence.** Do not fill in beyond the RETRO background, decision, reason, and impact. Even for a `明確` decision, pass items that cannot be written as empty.
- **Do not refer to files that will be deleted.** Do not make `--source` a path. Write the RETRO slug and `D-###` separated by a space. `source must not be a path` rejects a slash.
- **Delete a RETRO whose evaluation is finished.** Also delete a RETRO that was skipped whole because there were 0 clear items. Do not delete a RETRO whose evaluation is not finished.
- **Move unfinished work to task memos before deleting a RETRO.** Collect handoff notes from every RETRO, classify them, and create one ASK per piece of work. Do not ask the user; report moved items and dropped items.
- **When there is no config, update only ADRs.** Do not create a translation, and do not add a translation link to the ADR index.
- **When there is config, translate only genre files that differ from the record.** Do not translate a file whose canonical sha256 matches `<repo>/.pistack/adr-translation.state` and whose same-named translation file exists. Do not translate every file every time. Do not add a canonical note at the start or end of the translation.
- **At the end of the run, make one commit of only the paths changed in that run.** Always do this regardless of commit-mode (`none` / `resolved` / `pr`) (step 10). Targets are `.pistack/adr` files updated or created in this run (index, genre, part), translation-directory files and the translation state file when config exists (`.pistack/adr-translation.state`, when updated in this run), RETROs deleted from `.pistack/retrospecives/`, task memos created or updated (ASKs in `.pistack/sessions/`), and uncommitted task memos that hold handoff notes of RETROs deleted in this run (including ones created in a previous run). Only for `pr`, push the step-7 task memos and the step-10 commit to the work branch, and create a pull request for the work branch if there is none. For `resolved` and `none`, do not push and do not create a pull request.

## Input

- RETRO. Default is `YYYY-MM-DD-<slug>-RETRO.md` under `<cwd>/.pistack/retrospecives/`. When a path is passed, only that file.
- ADR directory. Default is `<cwd>/.pistack/adr`. Tests and trial writes use a temporary directory for this path.
- The ASK when there is a judgement. Answers are already reflected in genre reuse, in-place, history, and how to split. Do not ask again.

## Procedure

1. **List the material**
   - Run `list-genres.sh` even when a RETRO path is passed. Regardless of whether a path is given, list existing genres before step 3.
   ```bash
   bash <skill-dir>/scripts/list-genres.sh --docs <cwd>/.pistack/adr
   ```
   - When a RETRO path is passed, do not call `list-retros.sh`. Pass only that path to `parse-retro.sh` in step 2. Do not process other RETROs.
   - When there is no path, list every RETRO with the following.
   ```bash
   bash <skill-dir>/scripts/list-retros.sh
   ```
   - If the ADR directory is missing, genres are 0. Do not create the directory.
   - If there are 0 RETROs, do not create ADRs; report `0 retros` and finish.
2. **Read the decisions**
   ```bash
   bash <skill-dir>/scripts/parse-retro.sh <RETRO>
   ```
   - Read only `### D-###` under `## 決定と理由`. Use each block's background, decision, reason, and impact.
   - Missing section, duplicate id, or symlink is a failure. Do not report that RETRO as success.
   - First split each `D-###` into `明確` or `不明確`. The judgement looks only at background and reason.
     - `明確`: the reason touches a constraint, an alternative, or an observation (test, review, spec, measurement) and explains why that action was taken.
     - `不明確`: background or reason is empty. The reason is only a restatement of the decision. The reason is only "because ..." and why it was done cannot be read. Only lessons or impact are written, and why that decision was made cannot be read.
   - Further split a `明確` decision into `横断` or `局所`.
     - `横断`: it spreads across several scripts, skills, or harnesses. It decides an external spec, compatibility, or data shape. Changing it later would break past artifacts or user procedures. An alternative was consciously discarded. Any one of these.
     - `局所`: a value of one function, one test, or one fixture, work order, wording of the moment. A commit message is enough.
   - Write to an ADR only decisions that are `明確` and `横断`. Do not write `不明確` and `局所` in step 4. Do not fill them in, as in the principles.
   - Pass `不明確` and `局所` to `--skipped` in step 8. A file that has decisions not written to an ADR is still deleted once evaluation is finished.
   - If every decision of that RETRO is `不明確` or `局所`, skip `apply-adr.sh` and go to step 7. That is a whole-file skip. Handoff notes of a whole-file-skip RETRO are still handled in step 7.
3. **Decide the genre**
   - Reuse the slugs listed by `list-genres.sh` in step 1 first. Do not skip that listing even when a path is passed. Create a new slug only when the meaning does not fit any existing one, and attach `--new-genre`.
   - Omitting `--new-genre` when there is no existing genre fails with `refusing new genre`. `--new-genre` on an existing genre fails with `genre already exists`.
4. **Write the ADR**
   ```bash
   bash <skill-dir>/scripts/apply-adr.sh --docs <cwd>/.pistack/adr \
     --genre <slug> --adr <next | ADR-00N> --heading "<heading>" \
     --background "<background>" --decision "<decision>" --reason "<reason>" --impact "<impact>" \
     [--title "<genre display name>"] [--status accepted] [--source "<slug> D-00N"] \
     [--history "<history>"] [--new-genre] [--part <part>] [--replace] \
     [--supersedes "ADR-001 ADR-002"]
   bash <skill-dir>/scripts/list-genres.sh --docs <cwd>/.pistack/adr --ids <slug>   # ADR-NNN<TAB>heading<TAB>part (flat is -)
   ```
   - Pass only decisions judged `明確` and `横断` in step 2. Do not pass `不明確` and `局所` decisions.
   - Write a new norm with `--adr next`. Do not count numbers by hand. The script assigns the next number after the max across every part of that genre as `ADR-` with 3 or more digits, and prints `adr=ADR-0NN` TAB `<genre file>` to stdout. Reuse an existing id for the same norm, and attach `--replace`. Reuse is an in-place rewrite. Choose the in-place target from the ids and headings of `list-genres.sh --ids <slug>`. An existing id without `--replace` fails with `adr already exists` and does not change the file. Passing a missing id with `--replace` fails with `adr not found`.
   - When overturning a past ADR judgement, assign a new id with `--adr next` and pass the old id to `--supersedes`. Do not replace the judgement in place.
   - In-place rewrite with `--replace` is only for typos, wording of translations, and extra impact notes. Reusing an existing id is limited to cases that do not change the norm itself.
   - `--supersedes` takes only ids in the same file. An id in another part fails with `adr is in another part`, a missing id with `superseded adr not in file`, and a section with no `- status:` with `superseded adr has no status`, and nothing is written. Do not pass it together with `--new-genre`. Do not pass the same id as `--adr`.
   - Running the same `--supersedes` twice does not add another `- superseded-by:`. The status stays `superseded`.
   - An update that omits `--status` keeps the current status. The default for a new ADR is `accepted`.
   - An update that omits `--source` keeps the current source. Do not put `/` in the value.
   - When a file and a directory coexist with the same slug, stop with `ambiguous genre path` and do not write until it is resolved by hand. `apply-adr.sh` and `split-genre.sh` check before writing, and if the index update fails they change neither the genre file nor the index. After resolving the coexistence by hand, rerun `render-index.sh`.
5. **Split by density**
   - There is no threshold. Only when you decide to split, assign every ADR id to two or more parts at once.
   ```bash
   bash <skill-dir>/scripts/split-genre.sh --docs <cwd>/.pistack/adr --genre <slug> --map <map>
   ```
   - One map line is `<part> ADR-001 ADR-002`. A missing id fails with `unassigned adr`, and the original file remains.
   - Updates after the split use `--part <part>`. If the same ADR id is in another part, fail with `adr is in another part` and update the owning part. Passing `--part` to a genre that is still a file fails with `genre is a file`. A new part's display name uses the sibling part's display name.
   - Do not pass `--new-genre` and `--part` together. Together they fail and no file is created. A new genre is created as a flat file, and only `split-genre.sh` splits.
   - Passing `--title` on a split genre aligns every part's display name to that value. The index genre column also uses that name.
6. **Check the index**
   - `apply-adr.sh` and `split-genre.sh` call `render-index.sh`. To fix only the index, run the following.
   ```bash
   bash <skill-dir>/scripts/render-index.sh --docs <cwd>/.pistack/adr
   ```
7. **Move handoff notes to task memos**
   - Do this before deleting any RETRO. Targets are every RETRO this run plans to delete (those that meet step 8). Handoff notes of RETROs that are not deleted are handled the next time they are evaluated.
   - At the project root, list items for each target RETRO. Each line is `H-###` TAB `<path of a task memo that already holds that item, or ->` TAB `<body>`. If the handoff section is missing, still the template, or only `なし`, there are 0 lines and nothing to do. An item that is only a heading is also printed as one item. Unclosed comments or fences, and a heading written differently from `## 次回への申し送り`, fail. If it fails, do not delete that RETRO, and write it under unresolved.
   ```bash
   bash <skill-dir>/scripts/parse-handoff.sh <RETRO>
   ```
   - Collect items from every RETRO, then classify. Do not classify closed per RETRO. Do not ask the user.
     - Move: unfinished work. Unfixed bugs, leftover work, missing tests or checks.
     - Drop: unverified checks (not seen on a real device, and so on), notes, records of settled facts, already resolved items.
   - Decide whether something is resolved from the current code, tests, ADRs, and `git log`, not from the RETRO text. If it cannot be confirmed, move it, and write that it could not be confirmed in `--state`.
   - Combine the same work across RETROs into one memo. If one item contains separate pieces of work, split memos per piece of work, and pass the same item to `--source`.
   - Before creating, look for the same work that already exists. Look at the list from `bash <skill-dir>/../ichy-cleanup/scripts/list-in-progress-asks.sh` and SPEC / REVIEW in `.pistack/sessions/`. If it exists, do not create a new one, do not rewrite the other file, put that item on the drop side, and write the other title in the reason. An item whose second column from `parse-handoff.sh` has a path was already moved in a previous run. Read that memo, and create only when there is missing work. Memos created in a previous run and left uncommitted are also included in the step-10 commit.
   - Run the following once per piece of work.
   ```bash
   bash <skill-dir>/scripts/new-handoff-memo.sh --title "<work title>" \
     --work "<what to do. Scope, and the state that means finished>" \
     --background "<why it remains>" \
     --state "<facts confirmed in the current code. path:line>" \
     --source <RETRO> <H-001> [--source <RETRO> <H-002> ...]
   ```
   - The memo is an ASK with `status: in-progress`, and it appears in the ichy-mode list when there is no request. A PdM of another session cannot see the RETRO or this conversation. Write so it can be started from the memo alone, and do not refer to the RETRO or session files that will be deleted. The script copies the original handoff text.
   - If it fails with `slug already used`, change the title and run again. The slug is the first 40 characters of the title, so put the difference toward the front. If it could not be created for another reason, do not delete the RETRO that holds that item, and write it under unresolved.
   - When `<skill-dir>/../../scripts/commit-mode.sh` is `pr`, memos are lost if the container disappears. Before deleting RETROs, commit only the created memos (including memos created in a previous run that have not arrived yet: `git --literal-pathspecs add -- <memo>` and `git --literal-pathspecs commit -m "<subject>" -- <memo>`), and push to the work branch. Confirm that `git cat-file -e "origin/<work branch>:<repo-relative path>"` exits 0 for each memo. Do this commit and push even without a request. Create a pull request for the work branch if there is none. Do not delete the original RETRO of a memo that did not arrive, and write it under unresolved. For `resolved` and `none`, do not commit here; include them in the one step-10 commit.
8. **Delete RETROs whose evaluation is finished**
   - When every decision was evaluated in step 2, every `明確` and `横断` decision was written to an ADR, and `不明確` and `局所` can be passed to `--skipped`, delete that file. A whole-file skip that needed no apply is also deleted if parse and slug succeeded.
   - Pass each decision's `--source` as the RETRO slug and `D-###` separated by a space. `delete-retro.sh` deletes only when a genre file's `- source:` (flat file and parts after a split) contains `<slug> <id>`, or the id was passed to `--skipped`. Index rows are not evidence.
   - Pass to `--skipped` the `D-###` judged `不明確` or `局所` in step 2, separated by spaces. Do not pass it when there are none. Decisions not written to an ADR are cleaned up with the RETRO.
   - Do not delete on parse failure, symlink, duplicate id, missing slug, 0 decisions, a failure of this run's `apply-adr.sh`, or an id in `--skipped` that is not in the RETRO.
   - A file for which even one `apply-adr.sh` of this run failed is not success. Do not pass that file to `delete-retro.sh`. A file whose source is missing because of a failure is not deleted even if passed.
   - Do not delete a RETRO that was not in the input.
   - A run that was given a path deletes that file only when that file succeeded.
   ```bash
   bash <skill-dir>/scripts/delete-retro.sh --docs <cwd>/.pistack/adr [--skipped "D-002 D-005"] [--dropped "H-001 H-003"] <RETRO>
   ```
   - Pass to `--dropped` the `H-###` decided to drop in step 7, separated by spaces. The script deletes only when every item is held by a task memo or is in `--dropped`. If it remains with `handoff item not settled`, go back to step 7. Do not add to `--dropped` without checking. Run at the project root.
   - Even a run with no path deletes one file at a time by passing a path. `不明確` and `局所` ids differ per file, so do not use the no-args form for a delete that includes `--skipped`. `--dropped` is the same. If listing fails, delete nothing.
   - Do not delete the `retrospecives` directory itself. Do not `git rm`.
9. **Sync translations**
   - When there is no config, do not run this step. ADR updates and the index stay as before.
   - When the ADR directory is missing, do not run this step either.
   - Reading config depends on the sibling skill `ichy-setup`'s `adr-config.sh`. A distribution without `<skill-dir>/../ichy-setup` cannot read translation settings.
   - Read whether config exists with the following. Output `absent` means there is no config. The three lines are `canonical_lang`, `translation_lang`, and `translation_dir`.
   ```bash
   bash <skill-dir>/../ichy-setup/scripts/adr-config.sh show --root <cwd>
   ```
   - Translate only files on the target list. Each line is a path relative to `.pistack/adr`. If empty, do not translate genre files.
   ```bash
   bash <skill-dir>/scripts/list-translation-targets.sh --docs <cwd>/.pistack/adr --root <cwd>
   ```
   - The runner of this skill translates. Scripts do not translate the body.
   - Read the canonical file, and write to the same relative path under `translation_dir`. If the parent directory is missing, create it with `0755`. Make the file `0644`. Do not write to a symlink.
   - Do not change ADR id, the values of `- id:` and `- status:`, `- source:`, `slug:`, or heading level. Make the genre display name, the `#` title, heading wording, and the body of background, decision, reason, impact, and history `translation_lang`. Field names 「背景」「決定」「理由」「影響」「経緯」 may be translated.
   - Do not add a canonical note. Do not write it at the start or the end.
   - After finishing each file, record that relative path. Do not record a path whose translation file is missing.
   ```bash
   bash <skill-dir>/scripts/record-translation.sh --docs <cwd>/.pistack/adr --root <cwd> --file <relative path>
   ```
   - When the destination directory exists, regenerate the translation index with English boilerplate. If there are 0 targets and the destination does not exist yet, do not create it.
   ```bash
   bash <skill-dir>/scripts/render-index.sh --docs <cwd>/<translation_dir> --root <cwd> --labels en
   ```
   - Then regenerate the ADR index, and keep the link to the translation README.
   ```bash
   bash <skill-dir>/scripts/render-index.sh --docs <cwd>/.pistack/adr --root <cwd>
   ```
10. **Commit the changes**
   - Regardless of commit-mode (`none` / `resolved` / `pr`), at the end of the run make one commit of only the paths changed in this run. Do not commit when there are `0 retros` or no diff.
   - Targets are files under `.pistack/adr` updated or created in this run (index, genre, part), translation-directory files and the translation state file when config exists (`.pistack/adr-translation.state`, when updated in this run), RETROs deleted from `.pistack/retrospecives/` in this run, task memos created or updated in this run (ASKs in `.pistack/sessions/`), and uncommitted task memos that hold handoff notes of RETROs deleted in this run (including ones created in a previous run). Deleted RETROs are also included in the commit.
   - Limit paths so other uncommitted changes are not swept in. List target paths relative to the project root.
   - Drop target paths that exist in neither the work tree, the index, nor HEAD (for example a RETRO deleted while untracked). A path that is in neither the index nor the work tree but is in HEAD (a staged deletion) is not passed to `git add`, and is passed only to `git commit`.
   - An untracked path for which `git check-ignore -q -- <path>` exits 0 is ignored and cannot be committed, so drop it from targets and write that under unresolved.
   ```bash
   git --literal-pathspecs add -A -- <target paths...>
   git --literal-pathspecs commit -m "<subject>" -- <target paths...>
   ```
   - After `add`, check the diff per target path with `git --literal-pathspecs diff --cached --quiet -- <one target>`, and drop targets that exit 0 (no diff). If no target has a diff, do not commit. If some do, pass only the targets that have a diff to `commit`.
   - Do not use `git add -A` or `git commit -a` without target paths. Do not use `--no-verify`.
   - Match the subject to existing conventions (for example `docs(adr): ...`). Do not attach Issue refs.
   - For `pr`, after the commit, push to the work branch, and create a pull request for the work branch if there is none. If nothing was committed, do not push or create a pull request. For `resolved` and `none`, do not push and do not create a pull request.
   - If the commit fails (including a hook failure), do not report success, and write it under unresolved.
11. **Report** (12 lines at most)
   - Write every moved item and dropped item, one item per line, under the summary ("Summary").

## Judgement

| Situation | Handling |
| --- | --- |
| The meaning fits an existing slug | Reuse that slug. Do not attach `--new-genre` |
| The meaning fits no existing slug | `--new-genre`. Last resort |
| A RETRO that overturns a past ADR judgement | Assign a new ADR-id, and pass the old id to `--supersedes`. Leave the old ADR as `superseded` |
| Only typos, wording, or extra impact notes | In-place with the same ADR id. Do not change the norm itself |
| A decision reversed, and history is decision material | Fully replace `### 経緯` with `--history`. To keep past history as well, pass the existing text too |
| History is not decision material | Do not add a history section. Keep existing history unless there is an instruction to delete it |
| Background and reason explain why that action was taken | `明確`. Then split into `横断` or `局所` |
| Spreads across several files or skills, decides an external spec, compatibility, or data shape, hard to reverse, or discarded an alternative | `横断`. Write to an ADR |
| A value of one function, one test, or one fixture, work order, wording of the moment | `局所`. Do not write to an ADR; pass to `--skipped`. Vanish with the RETRO |
| Background or reason is empty, or a restatement of the decision, and why cannot be read | `不明確`. Do not write. Do not fill in |
| 0 items that are `明確` and `横断` | Skip the whole file. Do not call `apply-adr.sh`. Delete the RETRO |
| A handoff note that is an unfixed bug, leftover work, or missing tests or checks | Move to a task memo. The same work is one memo across RETROs |
| A handoff note that is an unverified check, a note, a record of a settled fact, already resolved, or work that already has a task memo or unfinished session | Do not move. Pass to `--dropped`, and report the reason |
| The handoff section is missing, still the template, or only `なし` | Do not create a memo. Do not pass `--dropped` either |
| Units cannot be followed in one file | `split-genre.sh`. Do not decide by count or line count |
| 0 RETROs | Do not create ADRs. Delete nothing |
| A RETRO whose evaluation is finished (including a whole-file skip) | Delete only that file |
| Parse failure, symlink, duplicate id, apply failure, 0 decisions, missing slug, an id in `--skipped` or `--dropped` that is not in the RETRO, or a memo that cannot be saved | Do not delete that file |
| There is no config | Do not translate. Do not add a translation link to the ADR index |
| Config exists, the hash matches, and the translation exists | Do not translate that file |
| Config exists, the translation is missing, or the canonical bytes differ from the record | Translate only that file |
| Translation body | The runner translates. Do not add a canonical note |

- Genre order is slug byte order; within a genre, ADR number order.
- New directories are `0755`, written files are `0644`. Do not change the mode of existing directories.
- A symlink ADR directory, genre, or RETRO is refused with `refusing symlink`.

## Do not

- Grow a superseded chain without changing the judgement. Split by a count or line-count threshold.
- Delete SPEC / REVIEW / ASK. Delete a RETRO that did not succeed. Delete the `retrospecives` directory itself. `git rm`. Write session-file paths into an ADR.
- Add searching or deleting `.pistack/retrospecives/` to `ichy-cleanup`.
- Add roles to ichy-mode. Do not change start procedure, the source of harness differences, or distribution links.
- Fill in decisions without evidence. Fail to commit this run's changes in step 10. Sweep uncommitted changes other than paths changed in this run into the one step-10 commit. Push except for `pr`. Use `--no-verify`.
- Ask the user how to handle handoff notes. Delete a RETRO before saving task memos. Rewrite an existing ASK. Start the moved work in this skill.
- Put real-data ADRs in the repository `.pistack/adr` for trial writes of this work.
- Translate when there is no config. Add a canonical note to a translation. Retranslate a genre file whose content did not change.
- Generate translation bodies with a script. Delete a translation file of a genre that disappeared from the canonical side.

## Summary (12 lines at most)

```text
ADR: /abs/path/to/.pistack/adr/README.md
状態: updated | unchanged | 0 retros
入力: RETRO n / 決定 n（明確 n / 不明確 n）
ジャンル: n（新規 n / 再利用 n）
ADR: 追加 n / 書き換え n
分割: なし / <genre>
翻訳: なし | <n>
申し送り: 移動 n（メモ n） / 破棄 n
未解決: なし
次: read the index and check the ADRs
```

- When there is no config, or when no ADR is created, write `翻訳: なし`. When there is config, set `<n>` to the number of files translated and recorded in this run.

- When there is one or more handoff notes, write every item one line each under the summary. This list is not counted in the 12 lines. When ichy-mode runs this skill inline, put the same list under the PdM report.

```text
移した: <RETRO slug> H-001 → 「<memo title>」 /abs/path/to/ASK.md
捨てた: <RETRO slug> H-002 <gist of the body> — <unverified check | note | settled fact | resolved (evidence) | existing (title)>
```

- Do not paste ADR bodies. Show a section only when asked.
- When the input is 0 items, do not write `ADR:`, and set the state to `0 retros`.

## Handoff

- Read ADRs only when needed for a request judgement. Do not reread them only to report.
- When a RETRO at session end contradicts or diverges from ADRs the PdM has already seen, the ichy-mode PdM, after that session's `cleanup --apply` succeeds, runs this skill inline targeting only that RETRO's absolute path. Do not report the divergence to the user. Do not run it when the divergence was not noticed. Do not run it when not proceeding to cleanup, or when `cleanup --apply` failed. This skill is the side that updates ADRs.
- Start a task memo by choosing it from the ichy-mode list when there is no request. Format and closing follow `ichy-ask`.
- Decision material is the RETRO from `ichy-retrospective`. Deleting a RETRO whose evaluation is finished is this skill. `ichy-cleanup` neither searches nor deletes `.pistack/retrospecives/`. Deleting session files (SPEC / REVIEW / ASK) remains `ichy-cleanup`.
