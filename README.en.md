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
- On Pi, run `/reload` (or restart) after linking. On the other harnesses (Cursor, Claude Code) too, restart any open session if the change does not show up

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

```text
● CC - pistack · ichy-mode anthropic/claude-opus-4-5 high   # settling details. The prefix is π on Pi, and CC on Claude Code and Cursor
▶ login-review · ichy-execute sonnet                        # on its own. Shows the skill name and model of the running subagent
✓ login-review · ichy-mode anthropic/claude-opus-4-5 high   # finished
```

Notes:

- `./scripts/link.sh` stops Claude Code from showing its own title (it puts `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` into the user settings), so Claude Code sessions that use no pistack skill get no title. `--unlink` removes this setting but does not restore a value you had set yourself
- To use Claude Code / Cursor in tmux 3.3 or later, tmux needs `set -g allow-passthrough on`
- With an IDE started from a terminal, the title of that terminal may change. Starting the IDE from the application list or the Dock avoids this
- To turn off only the title display on Pi, run `rm ~/.pi/agent/extensions/pistack-title.ts`. For how to do it on Claude Code / Cursor, and for the detailed behavior, see [docs/title.en.md](docs/title.en.md)

## Skills

The direct entry points are `ichy-mode` and `ichy-setup`. The other skills are used by `ichy-mode` and are not called directly.

### ichy-mode

Breaks down a request, hands the work to subagents, and returns only the results. Implementation, review, fixing findings, retrospectives, distilling decisions into ADRs, and cleaning up finished sessions are all requested through `ichy-mode`. In Pi use `/skill:ichy-mode`, in Cursor `/ichy-mode`, and in Claude Code `/skill-ichy-mode`.

- Large requests: chat only confirms the split plan and creates an ASK for each phase; then run `ichy-durable` in a terminal to put all phases in the queue and work through them.
- GitHub issues: when a request names an issue number, the commit subject ends with it, as in `(refs #65)`. If there is no such issue, it says so and stops before any work starts. If `gh` cannot check the number, the work goes on and the report says so. The number is kept in the ASK of the session, so it need not be repeated when the session is resumed.
- Cleanup: when a finished session is cleaned up, its SPEC, REVIEW, and ASK files are deleted together. When you request `解決済みを掃除して`, ASKs that were abandoned without being implemented are also deleted after you confirm (those that git cannot restore and those that belong to phases are kept).

- Run records: each subagent launch leaves one row in the `runs` table of `stats.db` (a separate SQLite file from the test resource locks in `locks.db`), with its model, duration, outcome, and review findings. A legacy `runs` table in `locks.db` is migrated to `stats.db`. The host name is also recorded at launch (empty in older rows). The `ichy-stats` command prints the tables (`bash skills/ichy-mode/scripts/run-record.sh stats` does the same).

The full procedure is in [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md).

### ichy-setup

Sets the two things below. In Pi use `/skill:ichy-setup`, in Cursor `/ichy-setup`, and in Claude Code `/skill-ichy-setup`.

- The list of models that subagents may use, one per harness. A suitable model is picked from it for each piece of work. With an empty list, subagents use the same model as the session you made the request in. A `models.conf` in the old format v1 (with a `version=1` line) or older formats is not read; move it aside and rebuild it with `ichy-setup`.
- The language of the project's ADRs, and the language and directory of their translation (`.pistack/config`).
- The prompt language (`pistack.language` in `models.conf`: `ja` / `en`, default `ja`).
- The effort cap (`pistack.max_effort` in `models.conf`: one of the eight levels, default `high`).
- The host name (`pistack.machine-name` in `models.conf`, default `hostname`). Claims and locks compare it, and it appears in holders (`dev-pc/claude`) and run records. Usable characters, cautions on renaming, and the Cursor Cloud Agent limit are in "Host name" of [shared/hosts.en.md](shared/hosts.en.md).

When you start without naming a setting item, you can pick among model list, language, effort cap, ADR translation, and host name by number.

The full procedure is in [skills/ichy-setup/SKILL.md](skills/ichy-setup/SKILL.md).

## Session flow

When you make a request to `ichy-mode`, it settles the requirements with questions and then works in the order shown. Exceptions are described in [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md). The retrospective records (RETROs) remain after cleanup, and when you request `ADRにまとめる`, only the cross-cutting decisions are consolidated into `.pistack/adr`.

```mermaid
flowchart LR
  fix("ichy-fix")
  start(( ))
  mode("ichy-mode (PdM)")
  gate("Session talk (PdM)")
  execute("ichy-execute")
  review1("ichy-review")
  review2("ichy-review")
  retro("ichy-retrospective")
  cleanup("ichy-cleanup")
  done((( )))
  start --> mode
  mode --> gate
  gate --> execute
  execute --> review1
  review1 --> fix
  fix ~~~ review1
  fix --> review2
  review2 --> retro
  retro --> cleanup
  cleanup --> done
```

## Commands

### ichy-durable

`ichy-durable` is a command that works through several requests unattended, waiting across usage limits and resuming. It is not a skill, so it cannot be called from chat; run `ichy-durable` in a terminal. It is a good fit for running work overnight while you sleep and checking the results in the morning. Tasks run in `pi`.

1. An interactive session opens first. Answer the questions about your requests and unfinished items, and the plan for the run (the queue, `.pistack/tmp/runs/<id>/queue`) is written. Requests split into phases are all put in the queue in phase order
2. The same `ichy-durable` continues into the unattended run as soon as the session ends, and works through the tasks in order
3. Check the result in `.pistack/tmp/runs/<id>/summary.txt`: the state of each task, why it stopped, the question it asked, and how to continue

To stop it, press `Ctrl-C` in the terminal where it runs (exit 130), or send `kill <pid>` from another terminal (exit 143). It stops the running `pi` and its descendant processes, cleans up, and exits. The running task goes back to `pending` in the queue, and the next launch of the same queue resumes from that task (except when the session files of the task are already gone).

Main options (see `ichy-durable --help` for all of them):

- `--on-question stop|park`: what to do when a task stops, for example for a question or because it keeps crashing. The default, `park`, moves the changes of that task into `git stash` and goes on with the next task; if any task is left over, the run ends with exit 8. The next launch of the same queue puts the changes back. `stop` ends the whole run
- `--payg-after HH:MM`: wait on the subscription limits only until that time, then use pay-as-you-go models as well. The time must be before `--deadline`. It cannot be combined with `--mode payg`
- `--no-progress`: do not show progress in the terminal

Even with `park`, the whole run stops when the changes cannot be stashed safely (for example, it is not a git work tree, there were changes before the task started, the task made a commit, or the branch changed). On macOS, `park` is not possible once `pi` has run for the task. If the next launch stops because an interrupted task left changes, finish that task with `ichy-mode` in an interactive session first.

### ichy-stats

`ichy-stats` prints the run statistics tables for a project. It is not a skill; run it directly in a terminal, without the PdM.

```bash
ichy-stats
```

By default it reads the project in the current directory. `--cwd <dir>` selects the project in another directory. When there are no records, it prints `記録がありません`. With `--save`, instead of printing the tables, it saves them to `.pistack/tmp/stats/<YYYY-MM-DD>.md` in that project and prints only the absolute path of the file. Running it again on the same day overwrites the file. When there are no records, it creates no file and prints `記録がありません` to stderr. "サブエージェント起動数" counts subagent launches: one per launch, across all steps.

## License

See [MIT](LICENSE).
