[日本語](README.md) | English

# pistack

ichy's skill stack for Pi / Cursor / Claude Code. The skill sources are managed in this repository.

## Origin

Started, inspired by [poteto](https://github.com/poteto) (Lauren Tan)'s [pstack](https://github.com/cursor/plugins/tree/main/pstack) (inside the Cursor plugins repository).

The code in this repository is an original implementation. Where the wording or design of an upstream file was used as a reference, the top of that file gives the source (repository URL and MIT notice). The upstream pstack skills and design philosophy are used as references, but this is not a copy of upstream.

## Setup

```bash
./scripts/link.sh --dry-run   # check
./scripts/link.sh             # link
./scripts/link.sh --unlink    # unlink
```

- Requirements: git and sqlite3 3.26.0 or newer (used by test resource locks)
- Commands: links `bin/ichy-durable` into `~/.local/bin/<name>` (changeable with `PISTACK_BIN_DIR`)
- Pi skills: `~/.agents/skills/<name>` (changeable with `PI_SKILLS_DIR`) → registered as `/skill:<name>`. Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Pi extensions: `~/.pi/agent/extensions/<file>.ts` (changeable with `PI_EXTENSIONS_DIR`). `link.sh` links each `extensions/*.ts` / `*.js` as one extension per file
- Cursor skills: `~/.cursor/skills/<name>` (changeable with `CURSOR_SKILLS_DIR`). Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Cursor agents: `~/.cursor/agents/<stem>.md` (changeable with `CURSOR_AGENTS_DIR`). `link.sh` links the five worker `.md` files
- Claude Code skills: `~/.claude/skills/<name>` (changeable with `CLAUDE_SKILLS_DIR`) → resolved as `/skill-<name>`. Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Claude Code agents: `~/.claude/agents/<stem>.md` (changeable with `CLAUDE_AGENTS_DIR`). `link.sh` links the five worker `.md` files
- Only `ichy-mode` and `ichy-setup` are distributed as links. The eight internal skills (`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`) are not linked on any of the three hosts and do not appear as slash candidates. Old internal skill links created by earlier versions are removed by `./scripts/link.sh` (or `./scripts/link.sh --unlink`). Children read `skills/<name>/SKILL.md` in the repository by absolute path
- Title hook (Claude Code): linked to `~/.claude/hooks/pistack-title.mjs` (changeable with `CLAUDE_HOOKS_DIR`) and registered under `hooks` in `~/.claude/settings.json` (changeable with `CLAUDE_SETTINGS_FILE`)
- Title hook (Cursor): linked to `~/.cursor/hooks/pistack-title.mjs` (changeable with `CURSOR_HOOKS_DIR`) and registered in `~/.cursor/hooks.json` (changeable with `CURSOR_HOOKS_FILE`)
- Hook registration uses node. Without node it is skipped with a warning. Running it again still leaves one entry per event, and other hooks and settings keys are kept. `--unlink` removes only its own entries. If a settings file is not valid JSON, it is left untouched and the script exits 1
- Host differences (invocation syntax, how child processes are started, Task parameters, model resolution, no-nesting, link targets) are defined in `shared/hosts.md`. Each skill reads the `HOSTS.md` (a symlink) in its own directory
- To apply changes to Pi, run `/reload` (or restart). Typing `/skill:` in the editor shows it as a completion candidate.

Notes for Cursor:

- Not distributed as a `.cursor-plugin`. Only the user-directory links made by `link.sh` are distributed
- The repository does not contain `.cursor/skills` or `.cursor/agents` (so no duplicate copy that has no effect after cloning). After `link.sh`, skills are read from the links at `~/.cursor/skills` and `~/.agents/skills`
- Cloud Agents are not supported (they do not read `~/.cursor/agents`, so the workers are not found)
- Cursor also reads `~/.agents/skills`. Linking to both may show the same name twice in the local skill menu. Invoke skills as given in each skill heading (Pi uses `/skill:<name>`, Cursor uses `/ichy-*`)

Notes for Claude Code:

- Skills are invoked from `~/.claude/skills/<name>` as `/skill-<name>` (resolved in the `/skill-<name>` form, as described in the `--bare` option in `claude --help`)
- Host detection uses the `CLAUDECODE` env var. Claude has Task + `subagent_type`, so judging the host as Cursor without checking `CLAUDECODE` first would be a misidentification (the order is in `shared/hosts.md`)
- Child processes are started with the `Agent` tool (`Task` is an alias since 2.1.63). `subagent_type` is the `name` in `agents/*.md`
- Preventing nesting is enforced mechanically by `disallowedTools: Agent` in `agents/*.md`. Cursor drops this unknown key, so the shared file can stay as it is
- A `model` can be passed per Task call. Priority: `ICHY_MODE_CLAUDE_MODEL` > the slug the PdM picks from the `[claude]` list (`claude_pool`) of `ichy-setup` > inherited from the parent
- Verified on the real CLI (2.1.332): from `claude -p`, `Agent` was called once with `subagent_type: ichy-review` and `model: haiku`. The child returned `NO_NEST` (it has no `Agent` / `Task` and only `Read`). The per-Task `model` was accepted, and `disallowedTools: Agent` worked

## Skill display in the title

The mark at the front of the terminal title tells you the current state and whether you can step away. It is the same on Pi, Claude Code, and Cursor.

| Mark | State | What to do |
| --- | --- | --- |
| `●` | Running. You are settling details with the PdM or having a normal conversation, and it is not running on its own yet | Stay close. A question may follow |
| `▶` | Running on its own | You can step away. Come back when it changes to `?` or `✓` |
| `?` | Stopped, waiting for your answer or action (a question, a permission prompt, a dialog, or an API error in Claude Code) | Open the screen and answer or act |
| `✓` | Finished | Check the result and send the next request |

A title without a mark means that no pistack skill has run yet.

What follows the mark depends on whether the session's slug is decided. It is decided when `ichy-mode` takes the first claim of the session.

| When | Format |
| --- | --- |
| Until the slug is decided | `<mark> <prefix> - <dir> · <skill> <model>` |
| After the slug is decided | `<mark> <slug> · <skill> <model>` |

- The slug stays after the claim is released, after the run finishes, and after compaction. It is replaced when the same session takes a claim for another slug or refreshes that claim (heartbeat). A claim that fails because another session is running does not change it
- `session-claim.sh` writes the slug to `.pistack/tmp/titles/<host>-<session id>` under the directory it runs in. The title side reads only the file for its own session id. Files not owned by the user and symlinks are not read, and control characters are removed. Each session removes its own file when it ends. A forced kill leaves the file behind, but the name differs per session, so other terminals are not affected
- When one session takes claims in several directories, the title shows the slug acquired or heartbeated last. Only the working directory (for pi, the directory it was started in) and its parents are searched, so a slug taken elsewhere without moving there, as in `(cd <elsewhere> && session-claim.sh ...)`, is not shown
- In these cases no slug is shown and the title keeps the format used until it is decided
  - Requests that take no claim, such as a retrospective
  - When the environment does not identify exactly one host session: a Pi setup whose tools do not pass `PI_SESSION_ID`, a Claude Code without `CLAUDE_CODE_SESSION_ID`, or an environment holding session ids of several hosts with no way to tell which applies
- On Claude Code and Cursor, the title changes to the slug at the parent's next hook after the claim, normally right after the tool that took it
- A terminal whose session was taken over with `--steal` keeps showing the same slug until its next claim

### Pi

On Pi, the most recently run pistack skill and that session's model appear in the terminal title. The skill name and model stay after the run ends. Only while `ichy-mode` is running a child does the title switch to the child's skill name and model; when the child finishes it goes back to ichy-mode.

```text
π - pistack                    # no skill run yet (Pi's default title. The extension leaves it alone)
● π - pistack · ichy-adr anthropic/claude-sonnet-4-5 high  # session running (the same for any run, not only pistack. Shows the most recent skill)
✓ π - pistack · ichy-adr anthropic/claude-sonnet-4-5 high  # finished (skill name and model are kept)
? π - pistack · ichy-mode anthropic/claude-sonnet-4-5 high  # waiting for you (the run ended with a question, or an extension dialog is open)
▶ π - pistack · ichy-execute cursor/grok-4.7@500k high  # on its own: a child of ichy-mode is running (the overlay takes priority)
▶ π - pistack · ichy-mode anthropic/claude-sonnet-4-5 high  # on its own: the parent is working between children or on a step it does itself
▶ login-review · ichy-execute cursor/grok-4.7@500k high  # slug decided: a child is running
✓ login-review · ichy-mode anthropic/claude-sonnet-4-5 high  # slug decided: finished
```

- Only skills from this repository are covered. Sessions where the skill is not linked show nothing
- Shown when you send `/skill:<name>` and the run starts, or when the model reads that skill's description. If the model reads it only for an explanation, it still shows and stays. Input that was not executed does not show it
- Changing the model with `/model` or Ctrl+P rewrites the model in the title immediately. Changing the thinking level does the same
- On exit, terminals that support it return to the title from before Pi started. Terminals that do not support it keep the default title written at exit. After an abnormal exit it is not restored on the spot, but the next launch in the same terminal (Pi, or Claude Code / Cursor) restores the previous title before pushing
- A name set with `/name` appears in the title until the slug is decided. Once the slug is decided, it replaces that name as well. With a rebranded distribution, only the title during a skill run becomes `π - ...`
- To disable it, remove the link at `~/.pi/agent/extensions/pistack-title.ts` (`./scripts/link.sh --unlink` also removes the skills, so use `rm ~/.pi/agent/extensions/pistack-title.ts`)

### Claude Code / Cursor

Claude Code and Cursor show a title in the same format. Until the slug is decided, the prefix is `CC` for both; after that, the slug replaces `CC - <dir>`.

```text
● CC - pistack · ichy-review anthropic/claude-opus-4-5 high  # running
✓ CC - pistack · ichy-review anthropic/claude-opus-4-5 high  # finished (after Stop)
? CC - pistack · ichy-mode anthropic/claude-opus-4-5 high    # waiting for you (the turn ended with a question or an API error, or a permission prompt or dialog is open)
▶ CC - pistack · ichy-execute sonnet                         # on its own: an ichy-mode child (Agent) is running
▶ CC - pistack · ichy-mode anthropic/claude-opus-4-5 high    # on its own: the parent is working between children or on a step it does itself
● CC - pistack · ichy-review cursor/gpt-5                    # Cursor
▶ login-review · ichy-review opus                            # slug decided: a child is running
✓ login-review · ichy-mode anthropic/claude-opus-4-5 high    # slug decided: finished
```

- Shown when you invoke a skill, or when the model reads that skill's description. Only skills from this repository count. Until a pistack skill has appeared in the session, no title is written
- In Claude Code the model is `anthropic/<model> <effort>`. In Cursor it is `cursor/<model>` without an effort. If the model is unknown, only the skill name is shown
- `./scripts/link.sh` stops Claude Code from writing the title itself. Because `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` goes into the user settings, Claude Code sessions that use no pistack skill get no title
- While an `ichy-mode` child is running, the child's skill name and model are shown. When it finishes, the title returns to the parent's most recent skill and model. If no model was passed to the child, the title shows `inherit`
- When a turn ends while a background shell or other task is still running, the running mark stays. A turn that ended with a question while only shells are left shows `?`. On Cursor, Stop shows finished or waiting even while background tasks remain
- On exit, terminals that support it return to the title from before startup. After an abnormal exit it is not restored on the spot, but the next launch in the same terminal restores the previous title before pushing
- Non-interactive launches such as `claude -p` do not touch the title
- tmux 3.3 or later needs `set -g allow-passthrough on`
- With an IDE started from a terminal, hooks inside the IDE may change the title of that terminal. This happens while the IDE keeps the terminal as its controlling terminal or standard input/output. The hook cannot tell this apart from a CLI running in the terminal, so it is not prevented. To avoid it, start the IDE from the application list or the Dock, or on Linux detach it from the terminal, for example `setsid -f cursor . </dev/null >/dev/null 2>&1`. This was checked with a stand-in process, not with a real IDE
- To disable it, run `./scripts/link.sh --unlink`. On Claude Code this also removes `CLAUDE_CODE_DISABLE_TERMINAL_TITLE`. A `"1"` you set yourself is removed too. Install overwrites any existing value such as `"0"` with `"1"`, and uninstall does not restore it

## Skills

Procedures are written in each `skills/<name>/SKILL.md`. This list covers only the skills you call directly, and only states what each one does. The direct entry points are `ichy-mode` and `ichy-setup`. The internal skills are used by `ichy-mode` and are not called directly. Only `ichy-mode` and `ichy-setup` are distributed as links to the user skill directories; the eight internal skills (including `ichy-autonomous`) are not linked on any of the three hosts and do not appear as slash candidates. Old links are removed by `./scripts/link.sh` (or `--unlink`).

The overnight queue (`.pistack/tmp/runs/<id>/queue`) is written by the internal skill `ichy-autonomous`. It is never started from chat: run `ichy-durable` in a terminal, and when no queue exists it opens this interactive session first. In the session, complete the session talk for multiple requests and unfinished items, and write the queue. When a queue was written, the same `ichy-durable` continues into the unattended run as soon as the session ends, running each task in a fresh `pi` process with `ichy-mode` and waiting across usage limits.

Operating options of `ichy-durable` (see `ichy-durable --help` for all of them):

- `--on-question stop|park`: what to do when a task stops for a question or a similar reason. The default, `stop`, ends the whole run (exit 1). `park` moves the uncommitted changes of that task into `git stash` and goes on with the next task; if a parked task, or a later phase that waits for one, remains at the end, the run ends with exit 8. The next run of the same queue puts the changes back before that task starts.
- Even with `park`, the whole run ends with exit 1 when the changes cannot be attributed to the task or the work tree cannot be made clean (for example, there were changes before the task started, the task made a commit, or the branch changed). macOS has no `/proc`, so leftover processes cannot be checked; there, `park` is not possible once `pi` has run for the task, and the run ends with exit 1.
- If another task was interrupted after a parked one and left changes, the next run does not start the earlier task on top of them: it ends with exit 1 until those changes are dealt with. Finish the interrupted task with `ichy-mode` first.
- `--payg-after HH:MM`: wait on the subscription limits only until that time, then use pay-as-you-go models as well. The time must be before `--deadline`. It cannot be combined with `--mode payg`.
- To stop it, press `Ctrl-C` in the terminal where it runs (SIGINT, exit 130), or send `kill <pid>` from another terminal (SIGTERM, exit 143). It stops the running `pi`, cleans up the descendant processes of the attempt, and exits. The running task's row goes back to `pending` (except when its session files are already gone), and the next launch of the same queue resumes from that task. There is no dedicated stop command or stop file.
- The result is written to `.pistack/tmp/runs/<id>/summary.txt`: the state of each task, why it stopped, its last output (the question), where its changes are stashed, and how to continue.

[skills/ichy-autonomous/SKILL.md](skills/ichy-autonomous/SKILL.md)

### ichy-mode

Breaks down a request, runs the internal skills, mostly as subagents, and returns only the results. Implementation, review, fixing findings, retrospectives, distilling decisions into ADRs, and cleaning up finished sessions are all requested through `ichy-mode`. When a finished session is cleaned up, its SPEC, REVIEW, and ASK files are deleted together. When you request `解決済みを掃除して`, ASKs that were abandoned without being implemented are also deleted after you confirm (those that git cannot restore and those that belong to phases are kept). When a fix introduces a regression and a stronger model is likely to resolve it, the PdM picks one from the model list and tries the fix one more time; if the regression remains, it stops and reports. When the PdM judges the requirements to be complex, a tech lead writes the SPEC first and the implementer builds from it. A request too large for one session is split into phases after the user confirms the plan, with one ASK per phase. That session finishes only the first phase, and the rest are picked from the task memos in later sessions. When a request names a GitHub issue number, the subject of the commit that holds the work ends with it, as in `(refs #65)`. If `gh` can check the number and there is no such issue, the PdM says so and stops before any work starts. If it cannot be checked, the work goes on and the report says so. The number is kept in the ASK of the session, so it need not be repeated when the session is resumed. Tests and verification are run by the implementer of each step (the child), and the PdM checks their results. Before each child starts, the user is told in one sentence which role, step, and provider/model/effort it uses. In Pi use `/skill:ichy-mode`, in Cursor `/ichy-mode`, and in Claude Code `/skill-ichy-mode`.

[skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md)

### ichy-setup

Sets one list of models the children may use, per host. There are no per-role settings: each time the PdM starts a child, it narrows the list to the role's fixed strength range and picks one entry. With an empty list, children inherit the PdM model. `models.conf` uses format v1 (`version=1`); the old v0 format without `version=1` is not read or migrated (rebuild it with ichy-setup). It writes the ADR canonical language and the translation language and directory to the project's `.pistack/config`. This is separate from the model settings. In Pi use `/skill:ichy-setup`, in Cursor `/ichy-setup`, and in Claude Code `/skill-ichy-setup`.

[skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md)

## Session flow

The entry point is `ichy-mode`. The workers in the diagram are subagents that `ichy-mode` starts one level down, and only the ASK written during the session talk is written by `ichy-mode` itself. Exceptions are described in [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md). RETROs remain after cleanup, and when you request `ADRにまとめる`, only the cross-cutting decisions are consolidated into `.pistack/adr`.

```mermaid
stateDiagram-v2
  state "ichy-mode (PdM)" as mode
  state "Session talk (PdM)" as gate
  state "ichy-execute" as execute
  state "ichy-review" as review1
  state "ichy-fix" as fix
  state "ichy-review" as review2
  state "ichy-retrospective" as retro
  state "ichy-cleanup" as cleanup
  [*] --> mode
  mode --> gate
  gate --> execute
  execute --> review1
  review1 --> fix
  fix --> review2
  review2 --> retro
  retro --> cleanup
  cleanup --> [*]
```

## License

See [MIT](LICENSE).
