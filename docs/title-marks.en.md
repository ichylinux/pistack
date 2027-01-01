# How the mark is chosen

Priority and constraints of the leading mark in the terminal title. This is internal design and is not kept in the user-facing README.

On all three harnesses the leading mark is the first of these that applies.

1. A permission prompt or dialog is waiting for an answer: `?`
2. A child of ichy-mode is shown or the session is running (including a Stop with background tasks left, except when only shells are left and the turn ended with a question), and it is running on its own: `▶`
3. A child is shown or the session is running, and it is not running on its own: `●`
4. The last turn ended with a question or, in Claude Code, an API error: `?`
5. Otherwise: `✓`

Running on its own starts when a pistack child starts or when the PdM runs the start signal (before telling you that you can step away, before a step it does itself, and before distilling ADRs with `ichy-adr`), and ends when the turn finishes, ends with a question or an API error, or is interrupted. The kind of request does not matter. Children that are not from pistack do not start it. Your next input starts with `●` again, and it becomes `▶` when a child starts or the signal is run.

The signal is `skills/ichy-mode/scripts/self-step-start.sh`, which `ichy-mode` runs before telling you that you can step away, before a step it does itself, and before distilling ADRs. Because it runs before the message, the mark is already `▶` when the message appears. The hook and the extension detect only a command that runs this script alone (`bash <absolute path>`). A command that merely contains the path, one chained with other commands, or one run inside a subagent does not switch the mark to `▶`. The script itself changes nothing.

| Harness | Turn that ended with a question | Permission prompt | Question dialog |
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
