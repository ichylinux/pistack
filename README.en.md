[日本語](README.md) | English

# pistack

ichy's skill stack for Pi / Cursor / Claude Code. The skill sources are managed in this repository. For Pi, they are used by symlinking them into `~/.agents/skills/`.

## Origin

Started, inspired by [poteto](https://github.com/poteto) (Lauren Tan)'s [pstack](https://github.com/cursor/plugins/tree/main/pstack) (inside the Cursor plugins repository).

pstack collects skills in a single directory and distributes them as an agent plugin (`/add-plugin pstack`, etc.). Pi has no plugin mechanism, so pistack distributes the skills in this repository by symlinking them into `~/.agents/skills/`.

The code in this repository is an original implementation. Where the wording or design of an upstream file was used as a reference, the top of that file gives the source (repository URL and MIT notice). The upstream pstack skills and design philosophy are used as references, but this is not a copy of upstream.

## Layout

```
pistack/
├── agents/
│   ├── ichy-execute.md
│   ├── ichy-review.md
│   ├── ichy-fix.md
│   ├── ichy-retrospective.md
│   └── ichy-cleanup.md
├── bin/
│   └── ichy-durable            # unattended runner (interactive queue intake + unattended Pi loop)
├── shared/
│   └── hosts.md                # source of truth for host differences (Pi / Cursor / Claude Code)
├── scripts/
│   ├── link.sh                 # links skills to all three hosts, agents and hooks to Cursor and Claude Code, extensions and bin
│   ├── hook-config.mjs         # registers / unregisters the title hook in Claude Code / Cursor hook settings
│   └── verify.sh               # machine checks: README lists, ignore rules, links, test/*/test-*.sh
├── extensions/
│   └── pistack-title.ts        # shows the most recent pistack skill in the terminal title (Pi only)
├── hooks/
│   └── pistack-title.mjs       # writes the same title from hooks (Claude Code / Cursor)
├── test/
│   ├── <skill-name>/           # regression tests for skill scripts (test-*.sh only directly in this directory)
│   └── tooling/                # reserved name: tests for repository tooling (verify, etc.)
├── .pistack/                   # namespace root
│   ├── .gitignore              # ignores tmp/ (created automatically when ichy-mode starts)
│   ├── sessions/               # REVIEW / SPEC / ASK
│   ├── claims/                 # owners of running sessions
│   ├── tmp/                    # runtime data not committed to the repository (runs / db / locks / state / titles)
│   └── retrospecives/          # RETRO (ichy-retrospective)
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        ├── HOSTS.md            # symlink to ../../shared/hosts.md
        └── scripts/            # optional (tests go under test/)
```

Session files are kept in `sessions/`, and RETRO files go in its sibling `retrospecives/`. The owners of running sessions go in `claims/`, and runtime data that does not go into the repository (`tmp/runs/` for queues and logs of unattended runs, `tmp/db/` for the test resource lock DB, `tmp/locks/` for locks, `tmp/state/` for usage-limit state, and `tmp/titles/` for the slugs shown in the terminal title) goes under `tmp/` beneath the same root. When `ichy-mode` starts, if `.pistack/.gitignore` (containing `tmp/`) is missing, it creates the file and, unless ignored, commits that file alone. Users who do not want `.pistack/` in Git at all should add `.pistack/` to their root `.gitignore` themselves. Do not share the namespace root with other pistack directories.

## Setup

```bash
./scripts/link.sh --dry-run   # check
./scripts/link.sh             # link
./scripts/link.sh --unlink    # unlink
```

- Requirements: git and sqlite3 3.26.0 or newer (used by test resource locks)
- Commands: links `bin/ichy-durable` into `~/.local/bin/<name>` (changeable with `PISTACK_BIN_DIR`)
- Skills: `~/.agents/skills/<name>` (changeable with `PI_SKILLS_DIR`) → registered as `/skill:<name>` (`enableSkillCommands` defaults to true). Only `ichy-mode` and `ichy-setup` are distributed as links. The eight internal skills (`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`) are not linked on any of the three hosts and do not appear as slash candidates. Old internal skill links created by earlier versions are removed by `./scripts/link.sh` (or `./scripts/link.sh --unlink`). Children read `skills/<name>/SKILL.md` in the repository by absolute path
- Extensions: `~/.pi/agent/extensions/<file>.ts` (changeable with `PI_EXTENSIONS_DIR`). `link.sh` links each `extensions/*.ts` / `*.js` as one extension per file
- Cursor skills: `~/.cursor/skills/<name>` (changeable with `CURSOR_SKILLS_DIR`). Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Cursor agents: `~/.cursor/agents/<stem>.md` (changeable with `CURSOR_AGENTS_DIR`). `link.sh` links the five worker `.md` files
- Claude Code skills: `~/.claude/skills/<name>` (changeable with `CLAUDE_SKILLS_DIR`) → resolved as `/skill-<name>`. Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Claude Code agents: `~/.claude/agents/<stem>.md` (changeable with `CLAUDE_AGENTS_DIR`). `link.sh` links the five worker `.md` files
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
| `▶` | Running on its own. From the start of the first child, of a step the PdM does itself, or of distilling ADRs, until it finishes or stops with a question | You can step away. Come back when it changes to `?` or `✓` |
| `?` | Stopped, waiting for your answer or action (a question, a permission prompt, a dialog, or an API error in Claude Code) | Open the screen and answer or act |
| `✓` | Finished | Check the result and send the next request |

A title without a mark means that no pistack skill has run yet. Some hosts cannot detect every kind of wait, so also see the table in "How the mark is chosen".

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

`extensions/pistack-title.ts` shows the most recently run pistack skill and that session's model in the terminal window title. The skill name and model are not reset after the run ends. The exception is only while ichy-mode is running a child: during that time the title switches to the child's skill name and model, and when the child finishes it goes back to the parent's most recent skill and model.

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

- Only skills loaded from `skills/` in this repository are covered. Sessions where the skill is not linked show nothing
- The model is built as `<provider>/<model> <effort>` from `ctx.model`'s provider / id and `ctx.thinkingLevel`. If the thinking level is empty, it is just `<provider>/<model>`, with no trailing space. If there is no model, or the provider / id is empty, the title stays `<base> · <skill>`. Control characters are removed before inserting. Changes made with `/model` and Ctrl+P (`model_select`) or the thinking level (`thinking_level_select`) are rewritten immediately
- Shown when Pi expands the `/skill:<name>` you sent (since it appears once the run starts, input that was not executed, for example because of an authentication error, does not show it), and when the model successfully reads that skill's `SKILL.md` (implicit invocation). A failed read does not show it
- When the agent settles (`agent_settled`), the title is not reset: the most recent skill name and model stay, and only the leading mark changes to `✓` (`?` if the run ended with a question). Even when tmux's `rename-window` or another external tool changes the title, the title is restored on the next run. Each time a run starts, the most recent skill name and model are rewritten with `●` (a retry while running on its own keeps `▶`). The title remains until another pistack skill starts or the extension is recreated by `/reload` / session switch. When the UI is present and stdout is a TTY, the extension writes `CSI 22 t` once to the title stack at the first `session_start` in the process, and at exit (when the `session_shutdown` reason is `quit`) it writes Pi's default title, and then writes `CSI 23 t` once on the process `exit` event (Pi writes its default title again after `session_shutdown`). On terminals that support it, the title returns to what it was before Pi started. After an abnormal exit it is not restored on the spot, but the next launch in the same terminal (Pi, or Claude Code / Cursor) restores the previous title before pushing. On terminals that do not support it, the sequences are ignored and the default title written at exit remains. `/reload` and session switches do not push again, and the title is not restored for anything other than `quit`. No sequences are written when stdout is not a TTY or when there is no UI
- `/name` is applied immediately (`session_info_changed`). Session switches and `/reload` create a new extension instance, so no reapplication is needed
- "Running" is an approximation based on `/skill:` invocations and reads of `SKILL.md`. So if the model reads `SKILL.md` only for an explanation, it still shows and stays
- The prefix used until the slug is decided copies Pi's default title (`π - <session> - <dir>`). Once the slug is decided, it replaces the whole prefix, including the `/name` name. With a rebranded distribution (where `piConfig.name` is set) the prefix differs from Pi's, and only the title during a skill run becomes `π - ...`
- The child Pi processes that `ichy-mode` starts run with `--mode text` (no UI), and they do not touch the title. Only while a child runs, the parent replaces the title with the child's skill name and model, and the leading mark is `▶` (`?` while a dialog is open, `●` for a child left from before an interrupt, also in the next run). When the child finishes, control returns to ichy-mode. The title it returns to includes the parent's model at that point. The mark on return is `▶` if the parent is still running, or `✓` or `?` after `agent_settled`. If another pistack skill became active during the overlay, the return target is that skill. The child's values go through a state file, which is deleted when the child exits. A file left behind by a forced termination is ignored after the deadline written by dispatch (`--timeout` + 60 seconds). A file without a deadline is ignored 6 hours after its last update. The policy of keeping the most recent skill name and model is not used for this replacement. The format and mechanism are unchanged
- To disable it, remove the link at `~/.pi/agent/extensions/pistack-title.ts` (`./scripts/link.sh --unlink` also removes the skills, so use `rm ~/.pi/agent/extensions/pistack-title.ts`)

### How the mark is chosen

On all three hosts the leading mark is the first of these that applies.

1. A permission prompt or dialog is waiting for an answer: `?`
2. A child of ichy-mode is shown or the session is running (including a Stop with background tasks left, except when only shells are left and the turn ended with a question), and it is running on its own: `▶`
3. A child is shown or the session is running, and it is not running on its own: `●`
4. The last turn ended with a question or, in Claude Code, an API error: `?`
5. Otherwise: `✓`

Running on its own starts when a pistack child starts or when the PdM signals the start of a step it does itself or of distilling ADRs (`ichy-adr`), and ends when the turn finishes, ends with a question or an API error, or is interrupted. The kind of request does not matter. Children that are not from pistack do not start it. Your next input starts with `●` again, and it becomes `▶` when a child starts or the signal is run.

The signal is `skills/ichy-mode/scripts/self-step-start.sh`, which `ichy-mode` runs before a step it does itself and before distilling ADRs. The hook and the extension detect only a command that runs this script alone (`bash <absolute path>`). A command that merely contains the path, one chained with other commands, or one run inside a subagent does not switch the mark to `▶`. The script itself changes nothing.

| Host | Turn that ended with a question | Permission prompt | Question dialog |
| --- | --- | --- | --- |
| Claude Code | Supported | Supported | Supported (`AskUserQuestion`, `ExitPlanMode`, MCP elicitation) |
| Pi | Supported | Only those that go through an extension's `ctx.ui` (Pi itself has no per-tool permission prompt) | Only those that go through an extension's `ctx.ui` |
| Cursor | Supported | Not supported (no hook reports that it is shown) | Not supported (same reason) |

- Whether a turn ended with a question is an approximation from the last sentences of the final response (a question mark, "reply with a number", and similar). A question can show `✓`, and a report can show `?`. Unclear forms lean toward `?`. If the text is not available, the mark is `✓`
- While background children remain, the running mark (`▶` when running on its own, otherwise `●`) stays even if the turn ended with a question (the session resumes by itself when they finish). If only shells such as a dev server are left, a turn that ended with a question shows `?` and one that ended with a report keeps the running mark
- When Claude Code resumes by itself, `▶` continues. An automatic resume is recognized by the start of the input (`<task-notification>` or `<agent-message>`). If you send input yourself while no background child is running, the mark is `●` until the next child starts or the signal is run
- If a background child is still running after an interrupt or an API error, its title shows `●` (`?` if that child is waiting for a permission prompt or similar). After an API error, the mark becomes `?` when the child finishes
- Pi checks for children every 50 ms. A child that fails right after it starts can be missed, and the mark stays `●`
- Claude Code has no hook for the moment you allow a tool. After you allow a long command, `?` stays until it finishes. When another hook allows the tool automatically, `?` also shows until the tool finishes
- In Claude Code, pressing Esc while it is running on its own, or denying a permission prompt so that the turn ends, shows `✓`. With `●`, pressing Esc while nothing is waiting for an answer leaves `●` until the next hook
- In Claude Code, when an API error ends the turn, the `StopFailure` hook shows `?`, and your next input brings back `●`. It cannot be told apart from the `?` of a question. This follows the official hooks documentation: we have not confirmed it on a real session, or whether an API error inside a subagent sends it
- Claude Code's sandbox network permission is only known from a notification, so `?` appears about 6 seconds late
- Pi's `ctx.ui.custom` is also used for progress displays. They cannot be told apart, so it shows `?`. Pi's own screens, such as the trust prompt at startup, cannot be detected
- Required versions: Claude Code 2.1.335 or later for `Interrupt` (shows `✓` after an interrupt or a denied permission), and Pi 0.84.4 or later for `ui_prompt_start` / `ui_prompt_end` (dialogs). The version needed for `StopFailure` is not confirmed
- More hooks are registered than before, so run `./scripts/link.sh` again in an environment linked earlier. Until then, permission prompts, dialogs, and API errors in Claude Code and questions in Cursor do not show `?`

### Claude Code / Cursor

`hooks/pistack-title.mjs` writes a title in the same format from hooks, as OSC 0 to `/dev/tty`. Until the slug is decided, the prefix is `CC` for both Claude Code and Cursor; after that, the slug replaces `CC - <dir>`.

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

- The skill name comes from sending `/skill-<name>` or `/<name>`, the `Skill` tool, or a read of `skills/<name>/SKILL.md`. Only skills under this repository's `skills/` count. Hooks inside a subagent (input with `agent_id`) do not change the skill name or the slug. Until a pistack skill has appeared in the session, the hook writes no title
- In Claude Code the model is `anthropic/<model> <effort>`. The model is the hook input's `model`, else `ANTHROPIC_MODEL`. The effort is the hook input's `effort.level`, else `CLAUDE_EFFORT`, then `CLAUDE_CODE_EFFORT_LEVEL`. With `CLAUDE_CODE_USE_BEDROCK` / `CLAUDE_CODE_USE_VERTEX` the provider is `bedrock` / `vertex`. In Cursor it is `cursor/<model>` without an effort. If the model is unknown, only the skill name is shown. Control characters are removed first
- Claude Code also writes the title itself and would overwrite the hook's. So `scripts/link.sh` (`hook-config.mjs install --host claude`) puts `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` into the `env` of `~/.claude/settings.json` together with the hook registration, which stops Claude Code from writing the title. Other `env` keys are kept, and running it twice changes nothing. Cursor's hooks.json is not touched
- Because `CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1` goes into the user settings, Claude Code sessions that use no pistack skill get no title: Claude Code does not write one, and the hook writes none until a pistack skill has appeared
- Before an `Agent` (`Task`) call whose `subagent_type` is a pistack skill, the title becomes `▶ <prefix> - <dir> · <subagent_type> <model>` (`▶ <slug> · <subagent_type> <model>` once the slug is decided) until that call ends. The model is the slug passed to `Agent`, or `inherit` when omitted. Afterwards it returns to the parent's most recent skill and model. Synchronous calls are cleared on PostToolUse. For a background launch (in Claude Code, when the PostToolUse `tool_response` has `isAsync: true` or `status: async_launched`, or when `tool_input.run_in_background: true`), PostToolUse keeps it and `SubagentStop` removes the child whose `agent_id` matches. `scripts/link.sh` (`hook-config.mjs install --host claude`) registers `SubagentStop` too. A pending launch with no recorded `agent_id` is cleared by matching `agent_type`. Stop and the next prompt submit clear only synchronous leftovers; a background child stays until `SubagentStop`. Entries older than 6 hours are ignored
- When a turn ends while a background shell or other task is still running (Claude Code's Stop input has a non-empty `background_tasks`), the running mark (`▶` when running on its own, otherwise `●`) stays. The exception is a turn that ended with a question while only shells are left, which shows `?`. When the task finishes, Claude Code resumes by itself and that turn's Stop changes it to `✓` (`?` if it ends with a question). If you stop the task by hand and no turn follows, that mark stays until the next hook. Something that keeps running, such as a dev server, also keeps it unless the turn ended with a question. Cursor's input has no such field, so Stop shows `✓` or `?` even while background tasks remain
- SessionStart (`source` other than `clear` / `compact`) writes `CSI 22 t`, and SessionEnd (`reason` other than `clear`) writes `CSI 23 t`. Terminals that support it return to the title from before startup. Claude Code cuts SessionEnd hooks off after a short time, so that registration carries a `timeout` (5 seconds). A forced kill (SIGKILL) does not restore the title on the spot, but the next launch in the same terminal restores the previous title before pushing
- Non-interactive Claude Code (`claude -p` and the Agent SDK, where `CLAUDE_CODE_ENTRYPOINT` starts with `sdk-` and `CLAUDE_CODE_SESSION_ATTENDED` is not `1`) does not touch the title, because a run started inside an interactive session would upset the title of the parent's terminal
- With `TMUX` set, each sequence is written raw and again through tmux passthrough (`ESC P tmux; ... ESC \`). tmux 3.3 or later needs `set -g allow-passthrough on`. With `STY` (screen) it is also wrapped in DCS
- The hook writes nothing to stdout and always exits 0. When `/dev/tty` cannot be opened (hooks started by Claude Code have no controlling terminal), it writes to a terminal held by an ancestor process (only the first process among itself and its ancestors that holds one; it does not climb past that. On Linux a `/dev/pts/N` found through `/proc/<pid>/fd/0,1,2`; where /proc is missing, one run of `ps -A -o pid=,ppid=,tty=` giving `/dev/ttysNNN`. Linux VTs `/dev/ttyN` are ignored). The target must be a character device owned by the user. When no terminal exists anywhere (IDE, CI) it does nothing. `PISTACK_TITLE_TTY` always takes priority. State lives in `${TMPDIR:-/tmp}/pistack-hook-title-<host>-<session id>`, and files not owned by the user are not read
- With an IDE started from a terminal, hooks inside the IDE may change the title of that terminal. This happens while the IDE keeps the terminal as its controlling terminal or standard input/output. The hook cannot tell this apart from a CLI running in the terminal, so it is not prevented. To avoid it, start the IDE from the application list or the Dock, or on Linux detach it from the terminal, for example `setsid -f cursor . </dev/null >/dev/null 2>&1`. This was checked with a stand-in process, not with a real IDE
- To disable it, remove the registration and the `env` entry `CLAUDE_CODE_DISABLE_TERMINAL_TITLE` (only when its value is `"1"`; a `"1"` you set yourself is removed too; install also overwrites any existing value such as `"0"` with `"1"`, and uninstall does not restore it; `./scripts/link.sh --unlink` does the same) with `node scripts/hook-config.mjs uninstall --host claude --file ~/.claude/settings.json` (Cursor: `--host cursor --file ~/.cursor/hooks.json`)

## Skills

Procedures are written in each `skills/<name>/SKILL.md`. This list covers only the skills you call directly, and only states what each one does. The direct entry points are `ichy-mode` and `ichy-setup`. The internal skills are used by `ichy-mode` and are not called directly. Only `ichy-mode` and `ichy-setup` are distributed as links to the user skill directories; the eight internal skills (including `ichy-autonomous`) are not linked on any of the three hosts and do not appear as slash candidates. Old links are removed by `./scripts/link.sh` (or `--unlink`).

The overnight queue (`.pistack/tmp/runs/<id>/queue`) is written by the internal skill `ichy-autonomous`. It is never started from chat: run `ichy-durable` in a terminal, and when no queue exists it opens this interactive session first. In the session, complete the session talk for multiple requests and unfinished items, write the queue, and exit. It starts neither workers nor implementation and releases every acquired claim before returning. `ichy-durable` then executes the queued tasks unattended, running each task in a fresh `pi` process with `ichy-mode` and waiting across usage limits.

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
