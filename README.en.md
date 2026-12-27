[日本語](README.md) | English

# pistack

ichy's skill stack for Pi / Cursor / Claude Code.

## Origin

Started, inspired by [poteto](https://github.com/poteto) (Lauren Tan)'s [pstack](https://github.com/cursor/plugins/tree/main/pstack) (inside the Cursor plugins repository).

The code is an original implementation, not a copy of upstream. The upstream pstack skills and design philosophy are used as references, and files that draw on upstream wording or design give the source at the top (repository URL and MIT notice).

## Setup

```bash
./scripts/link.sh --dry-run   # check
./scripts/link.sh             # link
./scripts/link.sh --unlink    # unlink
```

- Requirements: git and sqlite3 3.26.0 or newer (used by test resource locks)
- The title display (Claude Code / Cursor) also needs node. `link.sh` registers a hook in `~/.claude/settings.json` and `~/.cursor/hooks.json`, and `--unlink` removes it
- On Pi, run `/reload` (or restart) after linking. On the other hosts too, restart any open session if the change does not show up

## Skill display in the title

The mark at the front of the terminal title tells you the current state and whether you can step away. It is the same on Pi, Claude Code, and Cursor.

| Mark | State | What to do |
| --- | --- | --- |
| `●` | Running. You are settling details with the PdM or having a normal conversation, and it is not running on its own yet | Stay close. A question may follow |
| `▶` | Running on its own | You can step away. Come back when it changes to `?` or `✓` |
| `?` | Stopped, waiting for your answer or action (a question, a permission prompt, a dialog, or an API error in Claude Code) | Open the screen and answer or act |
| `✓` | Finished | Check the result and send the next request |

A title without a mark means that no pistack skill has run yet.

What follows the mark depends on whether the slug (a short name for the piece of work) is decided. It is decided when `ichy-mode` starts the work, and it stays after the work finishes. Starting another piece of work in the same session replaces it.

| When | Format |
| --- | --- |
| Until the slug is decided | `<mark> <prefix> - <dir> · <skill> <model>` |
| After the slug is decided | `<mark> <slug> · <skill> <model>` |

- Some requests, such as a retrospective, and some environments show no slug; the title then keeps the format used until it is decided
- When work is taken over from another terminal, the original terminal keeps showing the same slug until it starts its next piece of work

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
- With an IDE started from a terminal, the title of that terminal may change. To avoid it, start the IDE from the application list or the Dock, or on Linux detach it from the terminal, for example `setsid -f cursor . </dev/null >/dev/null 2>&1`
- To disable it, run `./scripts/link.sh --unlink`. On Claude Code this also removes `CLAUDE_CODE_DISABLE_TERMINAL_TITLE`. A `"1"` you set yourself is removed too. Install overwrites any existing value such as `"0"` with `"1"`, and uninstall does not restore it

## Skills

The direct entry points are `ichy-mode` and `ichy-setup`. The other skills are used by `ichy-mode` and are not called directly.

### ichy-mode

Breaks down a request, hands the work to subagents, and returns only the results. Implementation, review, fixing findings, retrospectives, distilling decisions into ADRs, and cleaning up finished sessions are all requested through `ichy-mode`. In Pi use `/skill:ichy-mode`, in Cursor `/ichy-mode`, and in Claude Code `/skill-ichy-mode`.

- Large requests: work too large for one session is split into phases after you confirm the plan. That session finishes only the first phase, and the rest continue in later sessions.
- GitHub issues: when a request names an issue number, the commit subject ends with it, as in `(refs #65)`. If there is no such issue, it says so and stops before any work starts. If `gh` cannot check the number, the work goes on and the report says so. The number is kept in the ASK of the session, so it need not be repeated when the session is resumed.
- Cleanup: when a finished session is cleaned up, its SPEC, REVIEW, and ASK files are deleted together. When you request `解決済みを掃除して`, ASKs that were abandoned without being implemented are also deleted after you confirm (those that git cannot restore and those that belong to phases are kept).

The full procedure is in [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md).

### ichy-setup

Sets the two things below. In Pi use `/skill:ichy-setup`, in Cursor `/ichy-setup`, and in Claude Code `/skill-ichy-setup`.

- The list of models that subagents may use, one per host. A suitable model is picked from it for each piece of work. With an empty list, subagents use the same model as the session you made the request in. A `models.conf` in the old format is not read; rebuild it with `ichy-setup`.
- The language of the project's ADRs, and the language and directory of their translation (`.pistack/config`).

The full procedure is in [skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md).

## Overnight runs (ichy-durable)

Works through several requests unattended, waiting across usage limits and resuming. Run `ichy-durable` in a terminal, not from chat. Tasks run in `pi`.

1. An interactive session opens first. Answer the questions about your requests and unfinished items, and the plan for the run (the queue, `.pistack/tmp/runs/<id>/queue`) is written
2. The same `ichy-durable` continues into the unattended run as soon as the session ends, and works through the tasks in order
3. Check the result in `.pistack/tmp/runs/<id>/summary.txt`: the state of each task, why it stopped, the question it asked, and how to continue

To stop it, press `Ctrl-C` in the terminal where it runs. The next launch of the same queue resumes from the task that was stopped.

Main options (see `ichy-durable --help` for all of them):

- `--on-question stop|park`: what to do when a task stops for a question or a similar reason. The default, `stop`, ends the whole run. `park` moves the changes of that task into `git stash` and goes on with the next task; if any task is left over, the run ends with exit 8. The next launch of the same queue puts the changes back
- `--payg-after HH:MM`: wait on the subscription limits only until that time, then use pay-as-you-go models as well. The time must be before `--deadline`. It cannot be combined with `--mode payg`
- `--no-progress`: do not show progress in the terminal

Even with `park`, the whole run stops when the changes cannot be stashed safely (for example, there were changes before the task started, the task made a commit, or the branch changed). On macOS, `park` is not possible once `pi` has run for the task. If the next launch stops because an interrupted task left changes, finish that task with `ichy-mode` in an interactive session first.

## Session flow

When you make a request to `ichy-mode`, it settles the requirements with questions and then works in the order shown. Exceptions are described in [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md). The retrospective records (RETROs) remain after cleanup, and when you request `ADRにまとめる`, only the cross-cutting decisions are consolidated into `.pistack/adr`.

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
