# Harness differences (pi / Cursor / Claude Code)

pistack skills run on three harnesses. Invocation, how subagents are started, model resolution, and how nesting is forbidden differ per harness, so the differences are written only in this file. Each `SKILL.md` reads `HOSTS.md` in the same directory first (a symlink to this file). Do not put harness differences back into SKILL.md.

## Terms

- **Harness** (ハーネス): the environment an agent runs in. One of `pi` / `cursor` / `claude`.
- **Host** (ホスト): a machine. The `host` of claims, locks, and run records is the host name set in `models.conf`, or the name taken with `hostname` (the OS name) when it is unset ("Host name").

Some names keep host in the harness sense: the names of this file (`HOSTS.md`, `shared/hosts.md`), `--host` and the `host` subcommand of `ichy-models.sh`, `ICHY_SETUP_HOST`, `host=` of `menu build`, and so on. Renaming them would break existing calls and settings, so they stay. Prose and text shown to people use the two words above separately.

## Prompt language

The language of a pistack session is `pistack.language` in `models.conf`. Values are `ja` / `en`, and unset is `ja`. It is one key shared by every harness.

Resolution is the one-line output of the following command. Only when the output is `en` is the language `en`. Everything else (`ja`, missing script, non-zero exit, empty output) is `ja`. The PdM resolves it once per session. `<ichy-setup-dir>` is the absolute path of `skills/ichy-setup`.

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh get language
```

Selection rule: when the effective language is `en` and `SKILL.en.md` (`HOSTS.en.md`) exists, use it; otherwise fall back to `SKILL.md` (`HOSTS.md`). `ja` always uses the Japanese files. Do not treat a missing English file as an error. Each `skills/<name>/HOSTS.en.md` is a symlink to `../../shared/hosts.en.md`.

When the language is `en`, the PdM rereads `skills/ichy-mode/SKILL.en.md` and `HOSTS.en.md` and follows them from then on. Task text to subagents, summaries, and chat replies to the user are written in that language. The path passed at the start of a Cursor / Claude Code prompt is also this selection result (do not change the shape of the `Read <path> before anything else.` line). When the language is `en`, paste the English "Common rules" block from `shared/hosts.en.md` as-is.

## Effort cap

The cap on a level passed to a subagent is `pistack.max_effort` in `models.conf`. Values are the eight levels `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`, and unset is `high`. It is one key shared by every harness.

Resolution is the one-line output of the following command. When the output is one of the eight levels, that is the cap. Everything else (missing script, non-zero exit, empty output) is `high`. The PdM resolves it once per session. `<ichy-setup-dir>` is the absolute path of `skills/ichy-setup`.

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh get max_effort
```

The cap means lowering the level decided for that launch to the lower of that level and the cap. Level order is `off` = `none` < `minimal` < `low` < `medium` < `high` < `xhigh` < `max`. Capping only lowers; it does not raise a decided level up to the cap. When the cap or the decided level is `off` / `none`, pass no level. `dispatch.sh` and `arena.sh` continue with the default `high` when the cap cannot be read, is non-zero, empty, or not one of the eight levels. The PdM's own start-time effort (`range` `baseline_effort=`) is not capped.

## Harness detection (decide one, in this order)

Detection is the one-line output of the following command (`pi` / `cursor` / `claude`). The PdM runs it once before starting a subagent, and branches on that value. Do not read env yourself and evaluate the table by hand. `<ichy-setup-dir>` is the absolute path of `skills/ichy-setup`.

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh host
```

The table below describes the order this command (internal `detect_host`) looks at. The first match from the top is the result.

| Order | Signal | Result |
| --- | --- | --- |
| 1 | `ICHY_SETUP_HOST` | That value (override to `pi` / `cursor` / `claude`) |
| 2 | Any of `PI_CODING_AGENT` / `PI_SESSION_ID` / `PI_MODEL` | `pi` |
| 3 | `CLAUDECODE` | `claude` |
| 4 | `TERM_PROGRAM` is `Cursor*` (case-insensitive), or any of `CURSOR_TRACE_ID` / `CURSOR_AGENT` / `CURSOR_SESSION_ID` | `cursor` |
| 5 | None of the above | `pi` |

Look at `CLAUDECODE` before Cursor env. Claude also has Task + `subagent_type`, so reversing the order misdetects Claude as Cursor. If detection is unsure, do not guess; ask the user in one line.

When the PdM decides where to start a subagent, branch on the detected harness. Do not drop pi because of whether a Tool exists.

- `pi`: regardless of whether Task exists, `dispatch.sh` (`bash <skill-dir>/scripts/dispatch.sh <review|fix|spec|execute|retro|cleanup> --title "<title>" --task "<task text>"`). The model is `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` (one entry the PdM picked from `[pi] pool`), otherwise the parent's `PI_*`. Effort is decided by the judgement of that launch. How to pass it is "Effort when starting a subagent".
- `cursor`: when Task exists and `subagent_type` has the built-in `generalPurpose`, start with Task. The role (`ichy-execute` / `ichy-review` / `ichy-fix` / `ichy-retrospective` / `ichy-cleanup`) is decided by the absolute SKILL.md path passed at the start of the prompt. The model is `ICHY_MODE_CURSOR_MODEL` > a slug the PdM picked from `cursor_pool` > inherit the parent. Effort is decided by the judgement of that launch. How to pass it is "Effort when starting a subagent".
- `claude`: when Task (alias `Agent`) exists and `subagent_type` has the built-in `general-purpose`, start with `Agent`. How the role is decided is the same as `cursor`. The model is `ICHY_MODE_CLAUDE_MODEL` > a slug the PdM picked from `claude_pool` > inherit the parent. Effort is decided by the judgement of that launch. How to pass it is "Effort when starting a subagent".
- On `cursor` / `claude`, when the matching tool (Task / `Agent`) is missing, or the built-in generic type is missing, do not do the subagent's work in this process; return it as a missing environment. This rule does not apply to `pi`.

### Session ID

In a cloud environment (commit-mode is `pr`), the agent session ID used for the first origin-fetch decision is read as `CURSOR_SESSION_ID`, then `PI_SESSION_ID`. If neither exists, treat it as no ID and fetch every time. Local development environments do not fetch origin. The claim `owner` is also read in the same order. If neither exists, it is empty.

The session ID used when writing the terminal-title slug is decided by `session-claim.sh` with a different rule. If exactly one of `CURSOR_SESSION_ID`, `PI_SESSION_ID`, and `CLAUDE_CODE_SESSION_ID` exists, use it. When both pi and Claude Code are present, use the ID of the harness in `AI_AGENT` (`pi`, or a value that starts with `claude-code`). Do not write when it cannot be decided as one, when `ICHY_MODE_SUBAGENT=1`, or in non-interactive Claude Code, so that another terminal's title is not changed.

## List

| Item | pi | Cursor | Claude Code |
| --- | --- | --- | --- |
| Invocation | `/skill:<name> <request>` | `/<name> <request>` | `/skill-<name> <request>` |
| Skill link target | `~/.agents/skills/<name>` (`PI_SKILLS_DIR`) | `~/.cursor/skills/<name>` (`CURSOR_SKILLS_DIR`) | `~/.claude/skills/<name>` (`CLAUDE_SKILLS_DIR`) |
| Subagent definitions | Not used | Not distributed (old links are unlinked from `~/.cursor/agents` by `link.sh`. `CURSOR_AGENTS_DIR`) | Not distributed (old links are unlinked from `~/.claude/agents` by `link.sh`. `CLAUDE_AGENTS_DIR`) |
| How subagents are started | `dispatch.sh <role>` starts a child pi process | in-process Task tool | in-process `Agent` tool (`Task` is an alias from 2.1.63) |
| `subagent_type` | Not used (`dispatch.sh` role) | Built-in `generalPurpose`. The role is passed as the SKILL.md at the start of the prompt | Built-in `general-purpose`. How the role is passed is the same |
| `run_in_background` | Not used (`dispatch.sh --async` for parallel) | `false` (only arena candidates are `true`) | `false` (only arena candidates are `true`; Claude does not start arena) |
| Per-Task `model` | Not used (`pi --model`) | Can be passed. Omitted inherits the parent | Can be passed. Omitted inherits the parent |
| Subagent tool set | Fixed to `--tools read,bash,edit,write,grep,find,ls` (`dispatch.sh`) | The built-in generic type as-is. Restriction is only the task-text instruction | Same |
| How nesting is forbidden | `dispatch.sh` rejects `ICHY_MODE_SUBAGENT=1` (exit 4) | Pass "Do not start a subagent." in the task text ("Common rules") | Same (no mechanical ban) |
| Can a subagent ask the user a question | No (`pi -p`) | No | No |
| Default execution | Sequential | Sequential | Sequential (only the 3 arena candidates are parallel) |

## How subagents are started

### pi

`bash <skill-dir>/scripts/dispatch.sh <review|fix|spec|execute|retro|cleanup> --title "<title>" --task "<task text>"`. When `--task` is omitted, read from stdin. `--task-file` / `--cwd` / `--timeout` / `--dry-run` / `--keep-tmp` / `--verbose` can also be used. `--title` is required for `review` / `fix` / `retro` / `spec` (exit 2 if missing). `spec` starts `ichy-execute` as techlead and adds `今回の範囲: 仕様のみ` to the subagent instruction. Do not pass `ask` (session talk is run inline by the PdM).

With `--async`, start the subagent in the background, print one line `dispatch-async: <out_dir>`, and return (exit 0). The subagent's stdout / stderr are written to `<out_dir>/stdout` / `<out_dir>/stderr`, and the exit code to `<out_dir>/status`. Wait for completion with `dispatch-await.sh <out_dir>...` (prints `<out_dir> status=<n>`. The wait limit is `ICHY_AWAIT_TIMEOUT`; exceeding it is exit 124). `--label <text>` is used instead of the model display on the stderr `dispatch: model` line and the title display (parallel candidates are `<pool name> #<n>`). `--async` title state is written to `<base>-<run id>` so concurrently running subagents do not collide. `arena.sh` uses `--async` only for parallel candidate launches.

Exit codes: `0` success / `2` bad args / `3` missing prerequisite (pi missing or the target skill's `SKILL.md` missing) / `4` nested start / `5` usage limit (only when `[pi] pool` is set and the subagent stderr matches a terminal pattern. Prints `dispatch: usage limit` to stderr. Exit 5 without that line is a subagent failure. If unset, do not change the exit code. `0` and `124` are not changed even if the pattern matches) / `6` connection interruption (same conditions, not a usage limit, and the tail of stderr is a connection interruption or a temporary rate limit. Prints `dispatch: provider interrupted (<connection|rate_limit>)` to stderr. Exit 6 without that line is a subagent failure) / `124` timeout / anything else is a subagent failure. Do not do `3` in this process.

`dispatch.sh` passes `--tools read,bash,edit,write,grep,find,ls` to the subagent. `grep` / `find` / `ls` are pi built-ins but disabled by default, so they are enabled by explicit specification. This fixed list is also the subagent capability difference (the list's "Subagent tool set").

### Cursor / Claude Code

Start with Task (`Agent` on Claude). Do not run `dispatch.sh`. The start of the prompt is `Read <absolute SKILL.md path> before anything else.`, then "Subagent task text". Last, put the "Common rules" block below.

`subagent_type` is the built-in generic type on every step. Cursor passes `generalPurpose`, and Claude Code passes `general-purpose`, explicitly. Step differences are expressed only by the SKILL.md passed at the start of the prompt. Do not change the shape of the first line from `Read` through `before anything else.` (the title hook also reads the role from this line).

| Step | Role (strength range) | `skills/<name>/SKILL.md` or `SKILL.en.md` passed first |
| --- | --- | --- |
| `spec` | `techlead` | `ichy-execute` (task text is `今回の範囲: 仕様のみ`) |
| `execute` | `implementer` | `ichy-execute` |
| `review` | `reviewer` | `ichy-review` |
| `fix` | `implementer` | `ichy-fix` |
| `retro` | `techlead` | `ichy-retrospective` |
| `cleanup` | `staff` | `ichy-cleanup` |

`run_in_background` defaults to `false`. Numbering and reports under `.pistack/sessions/` are shared, so the default is sequential. The exception is only arena candidates (`ichy-mode` SKILL.md "arena"): start a Task / `Agent` per candidate with `run_in_background: true`, and wait until every one returns. Candidates do not use numbering and do not create new SPEC / REVIEW files. Candidates are at most 3 entries from the harness list narrowed by the implementer range (do not fill from outside the range), and the list differs per harness (pi is `[pi]` `pool`, Cursor is `[cursor]` `cursor_pool`; the table in the "arena" section). Claude Code has no judge from another vendor, so do not start arena and return to a person. On pi / Cursor, when the list has fewer than 2 entries, or there is no judge from a vendor other than the parent, also do not start arena and return to a person. Parallel independent reviews are still not recommended.

When Task / `Agent` is missing, or `subagent_type` has no generic type, do not do the subagent's work in this process. Tell the user what is missing. Same handling as pi exit 3.

### Common rules

Subagent definitions are not distributed, so rules that every subagent needs are passed by writing the following block as-is at the end of the prompt. Do not omit or rephrase. Arena prompts are the same. On pi, `dispatch.sh` attaches the instruction to the subagent, so this block is not needed.

```text
Common rules:
- Read the SKILL.md on the first line before any other work. If the absolute path is missing or unreadable, do not start work, and return that in the final message. Do not search the home skill directory.
- The parent conversation is not visible. Do not invent missing facts.
- When there is a `判断:` line, do not stop on a question. Return one question in the final message only when there is no such line.
- Return only the summary that SKILL.md defines. Do not paste the report.
- Do not start a subagent.
```

## Model-resolution priority

`models.conf` holds one "list of available models" per harness. It does not hold per-role settings (provider / model / effort / slug / fallback column / strength range). Subagent role differences are expressed only by "PdM-baseline strength range" (fixed defaults).

| Harness | List (section and CLI field name) | Element |
| --- | --- | --- |
| pi | `[pi]` `pool` | `provider/model` (`@` is part of the model ID) |
| Cursor | `[cursor]` `cursor_pool` | slug |
| Claude Code | `[claude]` `claude_pool` | slug |

Field names are used only by the CLI and diagnostics. File keys are `pi.model` for `pool`, `cursor.model` for `cursor_pool`, and `claude.model` for `claude_pool`.

- The CLI receives and prints the list as one comma-separated line. Order is LC_ALL=C ascending (`set` writes it; the passed order is not saved). Do not make `inherit` an element.
- How to read: `ichy-models.sh list` prints the selected harness's list on one line (unset is exit 1). `get pool` / `get cursor_pool` / `get claude_pool` print that list regardless of harness.
- If the list is empty or unset, every subagent inherits the PdM (parent) model.
- Each time the PdM starts a subagent, it narrows the list by "PdM-baseline strength range", picks one entry by difficulty and subscription preference, and passes it to that launch ("Pick from the list by difficulty"). When it does not pick, or there is no list, inherit the parent.

### pi (`dispatch.sh`)

1. Explicit env: `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` (one entry the PdM picked from the list, and that launch's effort)
2. Parent `PI_PROVIDER` / `PI_MODEL`. Effort is the start-time effort (snapshot `effort=`; `range` `baseline_effort=`. A level above `max_effort` (unset is `high`) becomes that cap; `off` / `none` pass no level), and only when that is not recorded, the parent's `PI_REASONING_LEVEL`

`dispatch.sh` does not resolve model or effort from `models.conf` (do not default to the first list entry). Step roles (used only to pick the strength range) are `implementer` for `execute` / `fix`, `reviewer` for `review`, `staff` for `cleanup`, and `techlead` for `retro` / `spec` (`cfg_role=` of `dispatch.sh --dry-run`). If only `provider` is decided and `model` is missing, warn and drop `provider`.

`get pool` and `list` drop elements that are not in `pi --list-models` (order is kept). When pi is missing, or listing fails, return the stored column as-is. A column with 0 remaining entries is treated as unset. When `zdr` is `on`, even if pi is missing or listing fails, drop ZDR-incompatible commandcode models from the stored column.

Candidates are confirmed with `pi --list-models`. `ichy-models.sh set --pool ... --check` matches each element against `pi --list-models`, and returns exit 3 if pi is missing. The model-name list is built by `ichy-models.sh candidates` from the same `pi --list-models`. It drops the provider, groups one line per model name, and prints the providers that offer that model name on the same line. Passing one `--provider` prints that provider's real model IDs. Passing `--name` prints the real candidates (provider and model ID) of that model name. Passing `--annotate` together with `--name` prints family and kind in column 3 (`.`→`-`, drop a leading `claude-`, and split `:fast`/`:slow`/`@<n>k` as kind). Candidates are not reduced. Missing pi and a failed `pi --list-models` are exit 3. pi has a list CLI (`pi --list-models`). On pi, ichy-setup does the two-stage numbered selection once: pick several model names from `candidates`, then pick several real `--name` candidates per chosen model name, and build the list from the chosen elements (`set` sorts ascending). The same model name may be chosen from different providers.

The commandcode ZDR on/off switch is `zdr` in the `[pistack]` section of `models.conf` (`on` / `off`, `on` when unset), shared by every harness. `ichy-models.sh get zdr` prints the effective value, `set --zdr on|off` writes it, and `set --zdr ""` returns to the default (`unset` does not delete it). A stored value other than `on` / `off` makes `get zdr` and `validate` exit 2, and the exclusion treats it as `on`. The value only tells pistack whether to drop and refuse; the environment variables `CMD_ZDR` / `COMMANDCODE_ZDR` and `commandcode.enableZDR` in the pi `settings.json` are not read (pi's own ZDR resolution follows the provider settings). When `zdr` is `on`, commandcode models known to be ZDR-incompatible (`typesafe/jev`, `typesafe/jev-1.14.0`, `claude-fable-5`, `claude-fable-5-1`) are dropped from `list` / `get pool` / `candidates`, and `set --pool ... --check` rejects those elements with exit 2 and writes nothing (a `--zdr` in the same `set` decides). Reads do not rewrite stored values, and `show` prints stored values as-is. This exclusion applies only to pi commandcode lists, not to Cursor / Claude Code slug lists.

### Cursor

1. `ICHY_MODE_CURSOR_MODEL`
2. A slug the PdM picked from `[cursor] cursor_pool` (Task `model`)
3. Omit `model` and inherit the parent model

Cursor's list CLI is `agent --list-models` (`agent` on PATH, otherwise `cursor-agent`; `ICHY_CURSOR_AGENT` can override). `ichy-models.sh candidates` groups slugs from this list one line per model name (there is no provider column; `--provider` is exit 2). Passing `--name` prints every real slug of that model name (Fast-suffixed slugs are not reduced). Passing `--annotate` together with `--name` prints family and kind in column 2.

- When the list can be printed, ichy-setup does the same two-stage numbered selection as pi, once. The chosen slugs become the list elements as-is.
- When the CLI is missing, fails, or yields 0 slugs, `candidates` prints nothing and exits 3. In that case do not do the two stages; the user writes slugs comma-separated.
- Do not invent slugs. pi `cursor` provider model IDs (for example `grok-4.7@256k`) have a different form from Cursor slugs (for example `grok-4.7-high`), so do not copy them into slugs.

### Claude Code

1. `ICHY_MODE_CLAUDE_MODEL`
2. A slug the PdM picked from `[claude] claude_pool` (`Agent` `model`)
3. Omit `model` and inherit the parent model

`ichy-models.sh candidates` tries `claude --list-models` (`ICHY_CLAUDE` can override the executable). Versions that do not accept this option fail.

- Only when one or more slugs can be printed, print candidates in the same shape as Cursor, and ichy-setup does the same two-stage numbered selection.
- When they cannot be printed, `candidates` prints nothing and exits 3. In that case do not do the two stages; the user writes slugs comma-separated.
- Do not invent slugs.

`models.conf` is one file, format version v2 (git config form). `pistack.version` is `2`, lists are multi-valued `pi.model` / `cursor.model` / `claude.model`, one value is one element, and lists written by `set` are LC_ALL=C ascending (reads do not reorder; only lists specified to `set` are sorted, and unspecified lists are not reordered). A file created by `set` writes `[pistack]` and `version = 2` after the header comment. List flags (`--pool` / `--cursor-pool` / `--claude-pool`) can be written regardless of the detected harness (the field decides the section). An empty string deletes that list. `unset` deletes the selected harness's list (overridable with `--host` / `ICHY_SETUP_HOST`). Role args and retired flags (`--provider` / `--model` / `--thinking` / `--effort` / `--cursor-model` / `--claude-model` / `--fallback` / `--strength-min` / `--strength-max` / `--inherit`) are exit 2. `launch` is retired.

Example (not real model IDs):

```text
[pistack]
	version = 2
[pi]
	model = <provider>/<model>
	model = <provider>/<model>
[cursor]
	model = <slug>
[claude]
	model = <slug>
	model = <slug>
```

Format compatibility:

- v1 (the old form with a `version=1` line before the first section) is unsupported and treated the same as an unknown version. Reads warn and treat lists as unset, `set` / `unset` exit 2 and write nothing, and `validate` is exit 2. Move the file aside under another name, then recreate the lists as v2.
- An existing file that matches no format is an even older form (implicit v0), and v0 has no compatibility. v0 content (old per-role setting lines, `pdm_*` lines, old split config files in the config directory `models-pi.conf` / `models-cursor.conf`) is not read as lists, and is not migrated, converted, deleted, inspected, or reported. Commands that read config (`show` / `list` / `get` / `set` / `unset`) print one v0 warning to stderr and treat lists as unset. `validate` reports v0 with the path and exits 2, `set` discards v0 content and replaces it with a new v2 file of only the specified lists, and `unset` does not rewrite a v0 file. Recreate lists as v2 with ichy-setup. `ichy-models.sh convert` and `migrate` remain retired; running them exits 2 and changes nothing.
- An unknown version is unsupported: reads warn and treat lists as unset, `set` / `unset` exit 2 and write nothing, and `validate` is exit 2.
- A git config syntax error is distinguished from unset. Commands that read config and `validate` exit 2, and `set` / `unset` also exit 2 and write nothing.

`set` replaces every list with one `mv` from a temporary file, and keeps comments and lines other than lists. Loading reads the whole file and judges I/O success, and distinguishes a mid-read error from EOF or unset. A read error is exit 2 on read commands and `validate` (`validate` does not print `ok:`), and `set` / `unset` exit 2, write nothing, do not call `mv`, and leave no temporary file. Parsing and editing use `git config`, do not follow `include`, and are not affected by repository or user git config. Without `git`, v2 reads and writes are exit 3. No lock is taken.

### Host name

The host name is stored as `machine-name` in `[pistack]`. It is one key shared by every harness, with one value for each machine. Unset means the OS name (`hostname`, or `uname -n` without it).

```bash
bash <ichy-setup-dir>/scripts/ichy-models.sh get machine_name
bash <ichy-setup-dir>/scripts/ichy-models.sh set --machine-name dev-pc
bash <ichy-setup-dir>/scripts/ichy-models.sh set --machine-name ""
```

- Usable characters are ASCII letters, digits, `.`, `_`, and `-`: 1 to 63 characters, starting with a letter or a digit. Case matters. An empty string returns to the OS name. `unset` does not delete the host name.
- **Only the host name is compared.** Claims, numbering locks, and test resource locks treat the same host name as the same host, even from another harness. After a name is set, records with the OS name still count as the same host.
- **It is shown as `<host name>/<harness>:<session ID>`** (for example `dev-pc/claude:<id>`). The harness comes from `harness` of the claim or of the `locks` table; when it is not known, the form is `<host name>:<session ID>`. Output that scripts read, such as the `busy` lines and `--porcelain`, is always `host:owner`. Run records are told apart by the two columns `host` and `client` of the `runs` table.
- **Old names**: when `set` changes or deletes the name, the previous one is kept in `old-machine-name` (multi-valued). A record with an old name is held while its pid is alive. When the pid is dead, another host may be using that name, so the record does not expire at once; the TTL (1800 seconds by default) decides. A claim is the exception: while `child_running` is `1`, it does not expire automatically even after the TTL. After confirming that the run no longer exists, remove it by taking it over (a `引き継ぐ` row in the list, or `session-claim.sh acquire --slug <slug> --steal`). Old names are never deleted automatically. Delete one by hand when no project has a record with it.
- When the config cannot be read or a value is invalid, taking or refreshing a claim or a lock fails without writing anything. Going on with the OS name would miss locks taken under the set name and take them twice. Operations that only judge, such as listing and cleanup, go on and treat what they cannot decide as held. Run records use the OS name.

Limits:

- Give each machine a different name. Do not use the OS name, the current name, or an old name of another host.
- Change the name while no pistack session runs on the same host. A run that has already read the old config may miss a lock under the new name.
- Editing `models.conf` directly, or replacing it by sync, does not keep the old name. Use `set`.
- On Cursor Cloud Agent, leaving the host name unset is recommended. `models.conf` is synced, so several containers get the same name. If they share `.pistack`, a container takes another one for the same host and may treat the claims and locks of a live run as expired.

### Cursor Cloud Agent and models.conf

Cursor Cloud Agent VMs are reclaimed, so `models.conf` treats the user store `/cursor/stores/user/pistack/models.conf` as the source of truth. Sync is done by the pistack repository's `scripts/cloud-models-conf.sh`.

- `ichy-models.sh` syncs automatically. Before `show` / `list` / `get` / `set` / `unset` / `candidates` and `menu` `values` / `models` / `entries` it pulls from the user store, and after `set` / `unset` it writes back. Manual sync is not needed.
- Before making v2 with `set`, update pistack in every environment that uses the same user store. Old pistack treats v2 as v0, treats lists as unset, and discards the contents on `set`.
- Editing the config file directly is overwritten and lost on the next pull. Use `set` / `unset` to change it.
- When `ICHY_SETUP_CONFIG` is set, or `scripts/cloud-models-conf.sh` is missing, do not sync. Environments without a user store (local, Claude Code on the web, and so on) do nothing.

## Pick from the list by difficulty

Each time a subagent is started, pick one entry from the harness list by difficulty. The PdM is out of scope (it cannot be changed while running).

| Harness | List | How to pass |
| --- | --- | --- |
| pi | `[pi] pool` | `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL`; effort is `ICHY_MODE_THINKING` |
| Cursor | `[cursor] cursor_pool` | Pass the chosen slug as Task `model` |
| Claude Code | `[claude] claude_pool` | Pass the chosen slug as `Agent` `model` |

- How to read the list: `ichy-models.sh list` (selected harness) prints the list deterministically (unset is exit 1).
- pi elements: an element is `provider/model`. model is everything after the first `/`, and `@` is part of the model ID (for example `cursor/claude-opus-5.5@300k`). The list does not hold effort. `list` drops elements that are not in `pi --list-models` (only `set --check` rejects missing elements at write time).
- How to pick: narrow the list by "PdM-baseline strength range" to that subagent role's range. From that, pick one entry by difficulty and subscription preference. The PdM judges difficulty (scripts do not). For `spec` / `execute` / `review`, pick so that the first review has empty must-fix. When judgement cannot be made, `inherit` (do not pass a model; inherit the parent; the parent need not be on the list). List order is not priority; do not pick by order. Do not pick a model outside the list (this inherit is the only exception). When there is no list, or it cannot be read, inherit the parent. The judgement procedure is in ichy-mode SKILL.md.
- Subscription preference (all 3 harnesses): if strength is comparable, pick the subscription element. Strength comparison is the PdM's judgement; do not make an order table. When the subscription side has no element that fits the difficulty, or when the work is judged heavy, payg may also be a candidate. Billing kind is returned by `bash <ichy-mode-dir>/scripts/model-billing.sh <provider> [--auth <path>]` as one stdout line `subscription` or `payg` (`<ichy-mode-dir>` is the absolute path of `skills/ichy-mode`). When it exits non-zero (2: bad args, 3: auth.json unreadable, broken, or python3 missing), it prints nothing to stdout, so pick as before without using billing kind.
- Billing-kind inference: a provider on the known-subscription provider table is `subscription` regardless of auth.json. The table is every entry in pi `docs/subscriptions.md` (`openai` / `openai-codex` / `github-copilot` / `google-ai-ultra` / `kimi-coding` / `meta` / `xai` / `opencode-go` / `zai` / `zai-coding-cn` / `qwen-token-plan` / `qwen-token-plan-cn` / `qwen-token-plan-individual` / `qwen-token-plan-individual-cn` / `xiaomi-token-plan-ams` / `xiaomi-token-plan-sgp` / `xiaomi-token-plan-cn`) plus `claude-code` / `cursor`. `commandcode` is not on the table, so `api_key` is payg. A provider not on the table is decided by auth.json: if that entry's `type` is `oauth` then `subscription`; otherwise, missing entry, or missing auth.json is `payg`. auth.json is `--auth`, otherwise `${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json`. Read only `type`; do not print keys.
- Slug pools: Cursor / Claude Code slug lists treat every element as the same billing kind. Do not call `model-billing.sh`; in practice the pick is by difficulty only.
- Effort: after picking one entry, the PdM judges per launch as in "Effort when starting a subagent". For `spec` / `execute` / `review`, pick a level so that the first review has empty must-fix. When judgement cannot be made, use the PdM start-time effort (snapshot `effort=`; `range` `baseline_effort=`). The cap is `max_effort` (unset is `high`; "Effort cap").
- Relation to ADR: ADR-001 of `.pistack/adr/effort.md`, "do not change model family and provider", changes only when picking from inside the list. Do not pick a model outside the list. The PdM updates the ADR wording with `ichy-adr`.
- Relation to regression re-fix: all 3 harnesses do this. The model is picked as usual by narrowing the list to the `implementer` range. Only when judging that a stronger model than the previous `fix` would fix it, pick a strong element from the list without narrowing to the `implementer` range (it may be stronger than the PdM; do not pick outside the list or `inherit`). Do not stop only because a strong model is not on the list. How to pass is the same as the table above. Write to `fix-record.sh --model`: pi is `provider/model`; Cursor and Claude Code are the passed slug (when inherited, the parent model; for both a normal `fix` and a regression re-fix, `-` if the parent model is also unknown). Conditions and procedure are defined by ichy-mode SKILL.md "Regression re-fix".
- Relation to arena: the PdM picks 2–3 candidates from the list narrowed to the implementer range, by difficulty and subscription preference, and always passes `--pick "<element>,<element>[,<element>]"` (`candidates` and `prepare` exit 1 without `--pick`). Do not pick by list order. Do not fill the count with elements outside the range. `--pick` elements must be on the list, unique, and the count must be at least 2 and at most `min(3, list count)`; a violation is exit 1 (create neither worktree nor branch). Empty `--pick ""` is also exit 1. The judge is one entry the PdM picks from the reviewer range, from a provider other than the parent, and passed as `--judge "<element>"` (the other-provider constraint takes priority). Omitting `--judge` is exit 1; empty `--judge ""` is exit 3 and does not fall back to another element. Claude Code does not start arena.

## PdM-baseline strength range

Treat the PdM model as the session baseline, and decide a lower and upper strength relative to that baseline for each subagent role (`implementer` / `reviewer` / `techlead` / `staff`). Do not classify by frontier vs non-frontier.

- Labels: three levels `weaker` (weaker than the baseline) / `same` (comparable) / `stronger` (stronger than the baseline). Order is `weaker` < `same` < `stronger`. There is no strength order table. Which label to attach to each element is the PdM's judgement.
- Ranges are fixed defaults and are not configured (not stored in `models.conf`; old strength lines are neither read nor rewritten): `reviewer` and `techlead` are `same`–`stronger`, `implementer` and `staff` are `weaker`–`same`. The one regression re-fix usually uses the `implementer` range, and only when judging that a stronger model than the previous `fix` would fix it, does not use the `implementer` range (ichy-mode SKILL.md "Regression re-fix"). The PdM is not a role, so there is no `pdm` range (unknown role is exit 2).
- Baseline model: `ichy-models.sh range <role>` prints `min=` / `max=` / `baseline=` / `baseline_effort=` / `source=` / `apply=`. The baseline uses only the snapshot taken at ichy-mode start by `bash <ichy-mode-dir>/scripts/pdm-baseline.sh capture` (`source=snapshot`). Do not update it even if `/model` and so on change while running. Do not refer to pdm values in `models.conf`. Treat the absolute path of `snapshot=` that capture prints to stdout as `<snapshot>`, and prefix every read with `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"` (for example `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range <role>`, `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/pdm-baseline.sh show`). Do not rely on export, and do not carry shell state from the previous call. When an agent session ID ("Session ID" above) exists, reads can also come from `$TMPDIR` `pistack-pdm-baseline-<repo>_<id>` without prefixing capture output, but on a harness with no ID, capture creates a different `mktemp` file per run, so always prefix this env. If there is no snapshot, or a concrete model could not be taken at start, then `baseline=none` `source=none` `apply=no`, and the range is not applied. Even when there is no snapshot, do not use env `ICHY_MODE_PDM_BASELINE` / `ICHY_MODE_PDM_BASELINE_EFFORT` as the baseline or effort (all of show / range / lookup). PdM effort is recorded and displayed as `baseline_effort=`, and used as the default when subagent effort cannot be judged. Range judgement stays the three model levels.

| Harness | Start-time capture (`capture`) |
| --- | --- |
| pi | `PI_MODEL` (`provider/model` if `PI_PROVIDER` exists). Effort is `PI_REASONING_LEVEL` |
| Cursor | The slug if `--slug` is given. Otherwise `model` in the JSON of the title-hook (`hooks/pistack-title.mjs`) state file `${TMPDIR:-/tmp}/pistack-hook-title-cursor-<`CURSOR_SESSION_ID` with `/` and `:` replaced by `_`>`. If the state file is missing, `model` is missing, or it is `inherit`, then `baseline=none` `apply=no`. Effort is the slug suffix |
| Claude Code | `ANTHROPIC_MODEL`. Effort is `CLAUDE_CODE_EFFORT_LEVEL`. If missing, the PdM passes its own start-time level with `capture --effort <level>`. If both are missing, `effort=` is empty (do not fill a level from the model name) |

`capture --effort <level>` takes priority over env and slug as the start-time effort on all 3 harnesses. Even when the model cannot be taken (`baseline=none` / `apply=no`), record the passed level (do not guess the model).

- How to narrow: `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter --role <role> --entries "<list>" --label "<element>=<label>" ...` prints in-range elements (including elements with no label) in list order. When none are in range, fall back to the element closest to the baseline (`same` is distance 0, `weaker` / `stronger` are distance 1) and print those. stderr is `strength-range: mode=<off|in-range|nearest>`. If `apply=no`, print the list as-is. `--count <n>` prints in-range first, then fills the rest in order of closeness to the baseline, for `min(n, count)` entries. A label on an element not on the list, an invalid label, or a duplicate is exit 2; no element to print is exit 1.
- Selection when starting a subagent: narrow the list (`list`) with `filter` to the subagent role's range, and pick one entry from that output by difficulty and subscription preference. When judgement cannot be made, `inherit` (do not pass a model; inherit the parent). If `filter` exits non-zero, pick from the list without using the range.
- Arena candidates: run `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-setup-dir>/scripts/ichy-models.sh range implementer` and `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/strength-range.sh filter --role implementer --entries "<list>" --label "<element>=<label>" ...` (do not attach `--count`), and only when stderr is `mode=in-range`, the PdM picks 2–3 from that output by difficulty and subscription preference and passes them to `arena.sh candidates` / `prepare` with `--pick` (do not pick by output order). When `apply=no`, pick from the whole list with the same rule. If there is only 1 candidate, pass that one to `--pick`. When there are 0, `mode=nearest`, a non-zero exit, or judgement cannot pick 2 or more, pass `--pick ""` (exit 1, no-op). The judge source is the output of `strength-range.sh filter --role reviewer --entries "<list>" ...` whose provider differs from the parent; the PdM picks one by difficulty and subscription preference and passes `--judge "<element>"` to `arena.sh prepare` / `pick-judge`. When none match, `mode=nearest`, a non-zero exit, or judgement cannot be made, pass `--judge ""` (exit 3, no-op). `arena.sh` `prepare` / `pick-judge` read the snapshot only when `--parent` is missing (on Cursor, prefix `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"`; `candidates` does not read it). Elements whose strength cannot be judged are filtered without a label (they remain in range); when billing kind cannot be judged, pick by difficulty only.
- Usage limit (pi): attach `--strength "<element>=<label>"` per element to `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <ichy-mode-dir>/scripts/quota-fallback.sh select ...` (may also attach to `inherit`). Skip out-of-range elements. When no in-range candidate can be taken, group out-of-range candidates by equal distance from the baseline and try nearer groups first (inside a group, take by the selection order below). After every concrete candidate has been tried, try implicit inherit once (last regardless of the `inherit` label; stop if the resolution equals the failed model, inherit is already excluded, or the resolved parent pair is already excluded). Even when the failed model's price cannot be judged, skip comparing concrete candidates and go to the same last judgement. Validate labels, including `inherit`, before selection and state update. An invalid label, an element not on the list, or a duplicate on the same element is exit 2. When `--strength` is not attached, or `apply=no`, do not use the range. When a regression re-fix picks with the usual `implementer` range, attach `--strength` like other launches. Only when judging to use a strong model, do not attach `--strength`, and drop elements not judged strong and `inherit` with `--exclude`.

## arena

Arena candidate columns, how the judge is chosen, and how subagents are started differ per harness. The judge is one reviewer from a vendor other than the parent, run once (ASK confirmed item). `arena.sh` behaves as follows per harness.

| Harness | Candidate column | How the judge is chosen | Candidate / subagent launch | arena |
| --- | --- | --- | --- | --- |
| pi | 2–3 entries the PdM picked from `[pi]` `pool` in the implementer range (`--pick` is required; do not take from the head of the list) | One entry the PdM picked from the reviewer range with `--judge` (a provider different from `PI_PROVIDER`; do not pick by list order) | `arena.sh fanout` / `frame` / `judge` / `graft` (`dispatch.sh --async` and `dispatch.sh`) | Start |
| cursor | 2–3 entries the PdM picked from `[cursor]` `cursor_pool` in the implementer range (slugs; `--pick` is required) | One entry the PdM picked from the reviewer range with `--judge` (vendor differs from the parent slug (`--parent`, otherwise snapshot `baseline`; exit 3 if unreadable); do not pick by list order) | Get task text with `arena.sh tasks` / `task`; candidates are Task `run_in_background: true`; frame / judge / graft are Task (`model` is the slug) | Start |
| claude | None | None. Every Claude Code model is Anthropic, so there is no judge from another vendor | — | Do not start (exit 3) |

Vendor is decided by the slug prefix (`claude*` → anthropic, `gpt*` / `o1*` / `o3*` / `o4*` / `codex*` → openai, `gemini*` → google, `grok*` → xai, otherwise up to the first separator).

- `arena.sh` stops `candidates` / `pick-judge` / `prepare` on a harness that does not start, with exit 3. `frame` / `fanout` / `judge` / `graft` are exit 1 except on pi (direct to the Task launch procedure).
- Cursor candidate parallelism uses Task `run_in_background: true`. The candidate column is slugs, and `provider` is treated as vendor.
- The table's `run_in_background` row (Cursor / Claude `true`) applies only to Cursor arena candidates.
- `prepare` leaves the chosen judge in the run dir `judge`. pi `judge` uses that, and Cursor uses `model=` from `arena.sh show-judge --run <dir>`. `--judge ""` (empty) is exit 3 and does not fall back to another element. Omitting `--judge` is exit 1. `judge` with no `<run>/judge` is exit 1 and does not start.
- pi subagent model and effort: `frame` / `graft` prefix, for that one launch only, one entry the PdM picked from the list in that launch's role range as `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` (for example `ICHY_MODE_PROVIDER=<p> ICHY_MODE_MODEL=<m> ICHY_MODE_THINKING=<level> ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh frame ...`) (do not prefix if there is no list). The `judge` model is the record from `prepare`. Pass the level as prefixed `ICHY_MODE_THINKING` (`frame` / `judge` / `graft`) or `fanout --efforts "<level>,..."` (candidate order; empty is the default). A launch that does not pass it uses the start-time effort (`range` `baseline_effort=`). Both lower a level above `max_effort` (unset is `high`) to that cap, and do not pass `off` / `none`. When the cap cannot be read, continue with `high`.

### Cursor arena procedure

Of ichy-mode SKILL.md steps 0–9, replace 3–7 with the following. 0 and 2 attach `--parent`; 1, 8, and 9 stay as in SKILL.md. The parent slug is `--parent`, otherwise snapshot `baseline` (`pick-judge` and `prepare` without `--parent` prefix `ICHY_MODE_PDM_BASELINE_FILE="<snapshot>"`). `arena.sh` `frame` / `fanout` / `judge` / `graft` are exit 1 on cursor.

- C0 (step 0): `arena.sh pick-judge --parent <parent slug> --judge "<one entry picked from the reviewer range>"`. Use only for the no-op pre-check; do not use this `model=` for the launch. If exit 3, stop. How to pick `--judge`, and `--judge ""` when `mode=nearest`, are the same as SKILL.md step 0.
- C2 (step 2): `arena.sh prepare --cwd <cwd> --parent <parent slug> --judge "<same element as C0>" --pick "<2–3 entries picked from the implementer range>"`. Always attach `--judge` and `--pick` (omitting them is exit 1). Slug lists treat every element as the same billing kind, so do not swap for subscription preference.
- Effort (every candidate, judge, and graft of C3–C7): change the suffix of the slug passed as Task `model` as in "Effort when starting a subagent", as for a normal launch, then pass it. Pass the level judged for that launch, or the start-time effort (`baseline_effort=`) if judgement cannot be made, to `effort-slug.sh --slug <slug> --effort <level>`, and use the stdout slug. The cap is `max_effort` (unset is `high`; when the cap is `high`, do not leave a `…-xhigh` slug as-is; make it `high`). The report model line is the slug actually passed.
- C3 (step 3): use the output of `arena.sh task frame --run <dir> --arena <ARENA> --title <title> --review <REVIEW>` as the prompt of a Task (`subagent_type`: `generalPurpose`, `model`: the suffix-adjusted slug picked by narrowing `cursor_pool` to the techlead range; omit if there is no list, `run_in_background`: `false`), start it, and wait for the return. The start of the prompt is `Read <absolute path of ichy-retrospective SKILL.md or SKILL.en.md chosen by the language selection rule> before anything else.`.
- C4 (step 4): `arena.sh tasks --run <dir> --arena <ARENA> --spec <SPEC> --judgement <なし or ASK absolute path>` prints `c<n>|<slug>|<worktree>|<task file>` one line each. Start one Task per line (`subagent_type`: `generalPurpose`, `model`: the suffix-adjusted slug of that line, `run_in_background`: `true`). The prompt is, first, `Read <absolute path of ichy-execute SKILL.md or SKILL.en.md chosen by the language selection rule> before anything else.`, then "The working directory is this line's worktree (absolute path). Do not touch the main work tree", then the contents of `<task file>`, and last the "Common rules" block. Before starting, run `bash <skill-dir>/scripts/arena.sh snapshot --run <dir>` and have it record the main work tree state in `<run>/main.snapshot` (values corresponding to `git status --porcelain` and `git diff HEAD | sha256sum`, plus hashes of untracked file contents, so writes to already-changed files are also detected). The PdM does not record this itself.
- C5 (judgement of step 4, and step 5): wait until every candidate Task returns (do not collect until every completion notice is received). After they return, run `bash <skill-dir>/scripts/arena.sh verify-main --run <dir>`. Proceed only on exit 0 (`main=unchanged`). On exit 1 (`main=changed` and the changed items), a candidate wrote to the main work tree, so run only `collect` and `finish`, return to a person on regression, and stop. The PdM does not compare itself. A failed return is when the Task ended with an error, or the return has no final summary. For each failed return, run `bash <skill-dir>/scripts/arena.sh mark-failed --run <dir> --candidate c<n> --reason "<short reason>"` (do not start a failed candidate again). Then, whether or not any failed, run `arena.sh collect --run <dir>` and follow `next=` as in SKILL.md step 5. On `next=judge` (two or more usable candidates), go on to C6. On `next=finish`, do not run C6 and C7; run only `finish`, return to a person on regression, and stop.
- C6 (step 6): use the output of `arena.sh task judge --run <dir> --arena <ARENA> --title <title>` as the prompt of a Task (`subagent_type`: `generalPurpose`, `model`: the suffix-adjusted `model=` of `arena.sh show-judge --run <dir>` (the judge `prepare` saved; not the C0 value), `run_in_background`: `false`). The start of the prompt is `Read <absolute path of ichy-review SKILL.md or SKILL.en.md chosen by the language selection rule> before anything else.`.
- C7 (step 7): use the output of `arena.sh task graft --run <dir> --arena <ARENA> --spec <SPEC> --title <title> --judgement <なし or ASK absolute path>` as the prompt of a Task (`subagent_type`: `generalPurpose`, `model`: the suffix-adjusted slug picked by narrowing `cursor_pool` to the implementer range; omit if there is no list, `run_in_background`: `false`). The start of the prompt is `Read <absolute path of ichy-execute SKILL.md or SKILL.en.md chosen by the language selection rule> before anything else.`. The working directory is the main work tree.
- Write the "Common rules" block at the end of the frame, candidate, judge, and graft prompts. `run_in_background: true` is only for candidate Tasks.

## Nesting is forbidden

- pi: `dispatch.sh` rejects `ICHY_MODE_SUBAGENT=1` (exit 4). It stops mechanically via the environment variable.
- Cursor / Claude Code: write "Do not start a subagent." in the task-text "Common rules". Subagents do not call Task / `Agent`. There is no mechanical ban.
- History: previously, per-worker subagent definitions were distributed, and Claude Code nesting was forbidden mechanically with `disallowedTools: Agent`. The original decision was "write `tools:` in the Claude agent definition (shared file)", but Cursor's parser actually reads a one-line comma-separated `tools:`, so `disallowedTools: Agent` was adopted. The evidence is `tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md`. Later, Cursor's `/` candidates listed every definition in `~/.cursor/agents` and `~/.claude/agents`, and they could not be hidden on the definition side, so distribution was stopped on both harnesses. The user accepted that Claude Code's guarantee became task text only.

## Subagent questions

On all 3 harnesses, a subagent cannot ask the user a question. `ichy-ask` is dialogue-only and is not started from a subagent. Session talk is run inline by the PdM, and only the PdM writes the ASK file. Only when there is no `判断:` line may a subagent return one confirmation as a question in the final message.

## Link targets and distribution

`scripts/link.sh` links to the following. Only two skills, `ichy-mode` and `ichy-setup`, are linked into user skill directories, and the rule is the same on all 3 harnesses. The 8 internal skills (`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`) are not distributed on any of the 3 harnesses (they are not linked into user skill directories and do not appear in slash candidates). `--dry-run` creates and deletes nothing (if there is a delete target it prints `would unlink <path>`; if there is a link target it prints `would link <path> -> <src>`). `--unlink` unlinks only symlinks.

| Kind | pi | Cursor | Claude Code |
| --- | --- | --- | --- |
| bin | `~/.local/bin/<name>` (`PISTACK_BIN_DIR`) | — | — |
| skills | `~/.agents/skills/<name>` (`ichy-mode` / `ichy-setup` only) | `~/.cursor/skills/<name>` (`ichy-mode` / `ichy-setup` only) | `~/.claude/skills/<name>` (`ichy-mode` / `ichy-setup` only) |
| extensions | `~/.pi/agent/extensions/<file>` | — | — |
| hooks | — | `~/.cursor/hooks/pistack-title.mjs` (registered in `~/.cursor/hooks.json`) | `~/.claude/hooks/pistack-title.mjs` (registered in `hooks` of `~/.claude/settings.json`) |

- Old internal-skill links created by an older `link.sh` are cleaned from the three user skill directories by a normal link run and by `--unlink`. Targets are only symlinks at an internal-skill name whose destination, made absolute relative to the directory that holds the link and with `.` / `..` folded lexically, matches the repository `skills/<name>` (whether the destination exists does not matter).
- If an internal-skill name holds a non-symlink real file or a symlink that points elsewhere, do not delete or overwrite it. A normal run prints `skip:` to stderr and exits 1; `--unlink` leaves it and exits 0. `--dry-run` prints `skip:` on a collision, exits 1, and changes nothing.
- Subagent definitions are not distributed on any harness. The five links an older `link.sh` created in `~/.cursor/agents` and `~/.claude/agents` (`ichy-cleanup.md` / `ichy-execute.md` / `ichy-fix.md` / `ichy-retrospective.md` / `ichy-review.md`) are unlinked by a normal link run and by `--unlink`. The judgement is the same as the internal-skill links above, and the comparison target is the repository `agents/<name>.md` (now absent). If those five names hold a non-symlink real file or a symlink that points elsewhere, also do not delete or overwrite, but because nothing is placed there it is not treated as a collision. A normal run and `--dry-run` only print `skip:` to stderr and do not change the exit code; `--unlink` leaves them. Do not touch other definitions.
- `skills/<name>/HOSTS.md` is placed as a symlink to `../../shared/hosts.md` (all 10 skills). It can be read from the distributed `ichy-mode` / `ichy-setup` and from an absolute path inside the repository.
- Subagents on all 3 harnesses do not look at user skill directories; they read the absolute path of the repository `skills/<name>/SKILL.md` or `SKILL.en.md` (the absolute-path specification in "How subagents are started"; language selection rule).

## Subagent model display

The "model" line of the PdM's final report does not use a model the subagent wrote itself. The format is `<provider>/<model> <effort>`. If model is empty, `inherit` (if effort exists, `inherit <effort>`). If provider is empty and model exists, `inherit/<model>`. If effort is empty, do not attach it.

### pi

`dispatch.sh`, when not `--dry-run`, prints one line to stderr before starting the subagent. The values are the same resolved values as dry-run `provider` / `model` / `thinking`.

`ICHY_MODE_THINKING` that the parent prefixed for that one launch enters this resolution as explicit env. The report uses this resolved value, not the list value itself.

`dispatch: model <role> <skill> <label>`

`role` is `review` / `fix` / `spec` / `execute` / `cleanup` / `retro`. `skill` is `ichy-review` / `ichy-fix` / `ichy-execute` / `ichy-cleanup` / `ichy-retrospective`. The skill of `retro` is `ichy-retrospective`; the skill of `spec` is `ichy-execute`.

The same skill, label, and role are written to a state file. The path is that file if `ICHY_MODE_TITLE_STATE` is non-empty. If empty, `${TMPDIR:-/tmp}/pistack-subagent-title-<key>`, where `<key>` is the real path of the repository root and the parent session id (or the real path of the parent cwd if empty) joined by `/`, with `/` and `:` replaced by `_`. Line 1 is skill, line 2 is label, line 3 is the deadline (epoch seconds; `--timeout` + 60 seconds), line 4 is role. `bin/ichy-durable` treats the step as `spec` when line 4's role is `spec`, even if the skill is `ichy-execute`. If it cannot be written, print one warning line and continue; the subagent still starts. Delete it when the subagent ends (success, failure, timeout, signal). `--dry-run` prints neither the line nor the file.

Both sides use the same session id. `dispatch.sh` reads `PI_SESSION_ID` that the bash tool injects into the child. pi injects `PI_SESSION_ID` only into child processes of the bash / powershell tools, not into an extension's `process.env`. Therefore the extension keys on `ctx.sessionManager.getSessionId()` of `ExtensionContext`, not the environment variable (the environment variable is used only as an override when it cannot be taken from ctx). This match assumes a configuration where the bash tool injects `PI_SESSION_ID` into the child (pi default). In a configuration that rebuilds the bash tool with `exposeSessionEnvironment: false`, the title is not shown (the stderr model line and the PdM report are unaffected).

`extensions/pistack-title.ts` reads this file. It does not parse bash output. The command looks only at execution of the start cue of a step the PdM does itself ("Start cue of a step done by yourself" below). While the file exists, the title becomes the subagent skill and label, and the leading mark is `▶`. While a dialog is shown it is `?`; a leftover file from before an interrupt is `●` on the next run as well (if a new subagent starts it is `▶`). When it disappears, restore the most recent pistack skill name. If ichy-mode is running, restore `ichy-mode`. Do not leave the subagent skill name. A leftover file from SIGKILL and so on is ignored after the deadline on line 3. A file with no deadline (old dispatch or handwritten) is ignored after 6 hours from its update. Drop control characters before using it in the title, and do not read a file whose owner is not yourself.

When the session slug is decided, both parent and subagent displays show the slug instead of `π - <dir>`. `session-claim.sh`, when `acquire` and `run` acquire succeed and when `heartbeat` succeeds, writes the slug as one line to `.pistack/tmp/titles/pi-<id>` of the directory that ran. `<id>` is the session ID with `/` and `:` replaced by `_`. If it cannot be written, print one warning line and continue. `release` does not touch it. The extension searches upward from `ctx.cwd` for only its own session ID's file, and if several are found uses the newest. Read only a regular file whose owner is yourself; if the value is unusable, keep the current slug. Read only when rewriting the title, when starting the subagent display, and when a bash result arrives. If `session_shutdown` reason is `quit`, delete every found file of yourself.

`--verbose` argv is separate from this line. Tail the subagent stderr only on `--verbose` or a subagent failure.

### Cursor / Claude Code

Do not use `dispatch.sh` or the state file `dispatch.sh` writes. The report value is the model slug passed to Task / `Agent`. When omitted, `inherit`. Do not attach effort. The passed slug is after the effort suffix was changed for that launch. It is not the list slug itself.

The terminal title is shown by `hooks/pistack-title.mjs`. On the hook before `Agent` (`Task`) starts, it shows the subagent title from the skill pointed to by `Read <absolute SKILL.md path> before anything else.` at the start of the prompt and `model` (omitted is `inherit`); a synchronous call returns to the parent on PostToolUse after it ends; a background start (Claude Code `tool_response` is `isAsync` / `async_launched`) deletes the matching subagent on `SubagentStop` when `agent_id` matches and returns to the parent. The value is the passed slug, same as the report. `SubagentStop` is also registered by `scripts/link.sh`.

When the session slug is decided, both parent and subagent displays show the session slug instead of `CC - <dir>`. The writer is the same `session-claim.sh` as pi, and the file is `.pistack/tmp/titles/claude-<id>` or `.pistack/tmp/titles/cursor-<id>`. The hook searches only the file of the input `session_id` (Cursor is `conversation_id`), upward from the input working directory, then `CLAUDE_PROJECT_DIR`. Read conditions are the same as pi. Do not use a file older than one already ingested. A hook with `agent_id` does not read. The read slug is kept in the hook state file, so even when it is not found the previous slug is shown. `SessionEnd` deletes its own file.

The leading mark is `●` while running, `▶` from the first subagent start or the start cue of a step the PdM does itself until the turn ends by completion, a question, an interrupt, or an API error (autonomous run), and `✓` on completion. A turn that ended on a question, and while a permission prompt or dialog waiting for an answer is shown, become `?`. A Claude Code turn that ended on an API error also becomes `?` on `StopFailure` (while a background subagent remains, that display's mark takes priority; not confirmed on a real device). Whether it is a question is an approximation from the last sentence of the last reply; Claude Code looks at `last_assistant_message` of `Stop`, and Cursor looks at `text` of `afterAgentResponse`. A Claude Code `Stop` with remaining background tasks is `?` if the remainder is only a shell question, otherwise the running mark (`▶` during an autonomous run). After a background subagent ends, automatic resume continues `▶`, and distinguishes user input by the start of `prompt` of `UserPromptSubmit` (`<task-notification>` or `<agent-message>`). Permission prompts and dialogs are Claude Code only, using `PermissionRequest`, `PostToolBatch`, `Notification` (`permission_prompt`), `Elicitation`, `ElicitationResult`, and `Interrupt`. API errors use `StopFailure`. Cursor has no hook that reports displays, so they cannot be detected. All of these are registered by `scripts/link.sh`. Mark priority and constraints are in `docs/title-marks.md` "How marks are decided". How titles are written is in `docs/title.md`.

### The delegation sentence

The one sentence the PdM prints immediately before starting a subagent (ichy-mode SKILL.md "The delegation sentence") also follows the same format and the same way of taking values as the report. It is the value actually passed to that launch, not the list value. Do not use a model the subagent wrote itself.

- pi: before starting the subagent, run `dispatch.sh --dry-run` once with the same args (`--title` / `--task` and so on) and the same prefixed environment variables (`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING`), and read `provider=` / `model=` / `thinking=` from the output. `--dry-run` does not start the subagent, and creates neither the stderr line nor the state file. Build the value in the report's pi format (if model is empty, `inherit`; if provider is empty and model exists, `inherit/<model>`; if thinking is empty, do not attach it). Then actually start with the same prefix.
- Cursor / Claude Code: use the model slug passed to Task / `Agent` (the value after effort was changed) as-is. When omitted, `inherit`. Do not attach effort.

### Start cue of a step done by yourself

If the PdM runs `bash <skill-dir>/scripts/self-step-start.sh` (`<skill-dir>` is the absolute path of `skills/ichy-mode`) alone before a step it does itself and before "The leave-your-seat sentence", the title mark becomes `▶`. When to run it is defined by ichy-mode SKILL.md procedure 3 and "The leave-your-seat sentence". This section writes only detection.

- Claude Code / Cursor: the hook looks at `command` of `Bash` / `Shell` on `PreToolUse` (`preToolUse`). Do not look at a call with `agent_id` (inside a subagent).
- pi: the extension looks at `command` of `bash` on `tool_execution_start`, only during a run.
- A match is only when the whole command is this script's execution (`bash <path>` or `<path>`) and the real path is this repository's script. Args, concatenation, and redirects do not match.
- The script changes nothing and prints nothing. It exits 0 even in an environment with no hook. `ICHY_MODE_SUBAGENT=1` rejects with exit 3.

## Effort when starting a subagent

Effort is not saved in config. Only the effort the parent picked from the contents of that launch is used for that launch. When judgement cannot be made, use the PdM start-time effort (snapshot `effort=`; `range` `baseline_effort=`). The same after picking a model from the list ("Pick from the list by difficulty"). Except when picking from inside the list, do not change model family and provider. Do not rewrite `models.conf`. The judgement procedure is in ichy-mode SKILL.md. This section writes only how to pass it.

### pi

For that one `dispatch.sh` only, prefix the chosen value as `ICHY_MODE_THINKING` on the command. Do not export it to later subagents. Priority is explicit env > start-time effort > parent `PI_REASONING_LEVEL`. When there is no prefix, `dispatch.sh` reads start-time effort from `range` `baseline_effort=`, lowers a level above `max_effort` (unset is `high`) to that cap and passes it, and if `off` / `none` passes no level (also do not pass a `PI_REASONING_LEVEL` that changed while running). When the cap cannot be read, continue with `high`. Use the parent `PI_REASONING_LEVEL` only when start-time effort is not recorded. A launch that uses start-time effort because judgement cannot be made does not prefix. Also do not prefix when the chosen value equals the value that this priority would attach. When neither the chosen value, start-time effort, nor the parent value exists, do not add thinking. Do not prefix `off` and `none`.

### Cursor / Claude Code

Change only the effort suffix of the resolved slug, then pass it as Task / `Agent` `model`. Explicit env (`ICHY_MODE_CURSOR_MODEL` / `ICHY_MODE_CLAUDE_MODEL`) is also a base slug, not a fixed effort. List slugs are the same.

How to change is `bash <skill-dir>/scripts/effort-slug.sh --slug <slug> --effort <level>`. The one stdout line is the new slug. The script does not judge difficulty. If the effort is the same, the original slug is returned. If there is no suffix, do not guess the family and invent a slug; start as-is. If level is outside the 8 words, or args are invalid, exit 2 and print no slug to stdout. Even then, do not guess the family and invent a slug; start with the resolved value. `inherit` and a model name with no suffix are the same.

A trailing `fast` is not effort. Effort is the token immediately before `fast`, and `fast` is kept. If the token immediately before is not an effort word, treat it as exit 2 and start as-is.

Usable level words are `off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`. The parent does not pick `off` and `none`. The cap of levels the parent picks is `max_effort` (unset is `high`). Do not pick a level above the cap. Even if start-time effort or the slug level is above that, use the cap for that launch.

`--show --slug <slug>` prints only the current effort token to stdout. If there is none, exit 2.

### Report

The report model line is not the list value, but the value actually passed to that launch. Do not use a model the subagent wrote itself. On pi it is the label `dispatch.sh` printed to stderr. Prefixed `ICHY_MODE_THINKING` enters that label as explicit env. On Cursor / Claude Code it is only the slug passed to Task / `Agent`. Do not add effort separately. When omitted, `inherit`.

## Run records

- pi: `dispatch.sh` records automatically per launch (step is `ICHY_RUN_STEP`, otherwise role; slug is `ICHY_RUN_SLUG`, otherwise `--title`). The PdM does not call `start` / `finish` (it would double). Pass `--title` even for `execute` and `cleanup` on a step that has a slug.
- Cursor / Claude Code: immediately before a Task / `Agent` launch (including restarts and arena), the PdM runs, in that session's working directory, `bash <skill-dir>/scripts/run-record.sh start --step <step> --client <cursor|claude> --slug <slug> --model <slug actually passed (omitted is inherit)> --cwd <working directory>` and notes the output ID. Immediately after return, run `bash <skill-dir>/scripts/run-record.sh finish --id <ID> --outcome <outcome> --exit <exit code> --cwd <working directory>`. `<outcome>` is one of `ok` / `fail` / `usage-limit` / `interrupted` / `timeout` / `canceled`. Mapping: a normal return is `ok`, an error end is `fail`, a usage limit is `usage-limit`, a connection interruption is `interrupted`, a timeout is `timeout`, a cancel is `canceled`. When there is no exit code (Task / `Agent` does not return one), omit `--exit`.
- Records are the `runs` table of `<project>/.pistack/tmp/db/stats.db` (a legacy `runs` table in `locks.db` is migrated). They can be stopped with `ICHY_RUN_RECORD=0`. Do not stop a step because recording failed.

## Commits and pull requests

Only how changes that go onto main are handled differs by environment. The judgement is the repository `scripts/commit-mode.sh`, which prints one of `pr` / `resolved` / `none` to stdout.

| Condition | Result |
| --- | --- |
| `ICHY_COMMIT_MODE` is one of `pr` / `resolved` / `none` | That value. Any other value is exit 2 |
| Unset, `CURSOR_AGENT` is set, and `CURSOR_CONVERSATION_ID` starts with `bc-` | `pr` (Cursor Cloud Agent. A pull request is required to put it on main) |
| Unset, and `CLAUDE_CODE_REMOTE` is `true` | `pr` (cloud Claude Code. A pull request is required to put it on main) |
| Otherwise (pi, local Cursor, local Claude Code) | `resolved` |

- `resolved`: only when remaining items are 0 and the session completes, `ichy-mode` (PdM) makes that session's changes one commit. Do not push or create a pull request. The exception is `ichy-adr`, which regardless of commit-mode makes one commit of only its own changes at the end of the run (does not push). ichy-mode start-time layout cleanup also (does not fetch origin locally) creates `.pistack/.gitignore` if missing, and if it is not ignored, regardless of commit-mode, makes one commit of only that one file (does not push). Other commits and pushes are done only when requested. This is the default for the development environment the user uses locally. Conditions and targets are defined by ichy-mode SKILL.md "Session-completion commit".
- `none`: the PdM and subagents do not commit or push. Do so only when requested. This value is used only when `ICHY_COMMIT_MODE=none` is explicit. The exception is `ichy-adr`, which regardless of commit-mode makes one commit of only its own changes at the end of the run (does not push). The one `.pistack/.gitignore` commit from ichy-mode start-time layout cleanup is also an exception (does not push).
- `pr`: when work that left changes is finished, commit, push, and create a pull request even without a request. Do not create one when there is no diff. Branch names and how to create the PR follow what that cloud runtime defines. Subagent commits do not include `.pistack/claims/`. `ichy-adr` regardless of commit-mode makes one commit of only its own changes at the end of the run, and for `pr` also pushes that commit and creates a pull request for the work branch if there is none. The one `.pistack/.gitignore` commit from ichy-mode start-time layout cleanup is not pushed.
- Issue numbers: a subagent (`ichy-execute` / `ichy-fix`), only when the task has an `Issue:` line and it itself commits, makes the implementation or fix commit subject the output of `bash <ichy-mode-dir>/scripts/issue-refs.sh subject --subject "<subject>" <number> ...`. `(refs #65)` is attached at the end of the subject (`<ichy-mode-dir>` is the absolute path of `skills/ichy-mode`; `../ichy-mode` from each skill directory). Do not attach it to commits of only `.pistack/` (ASK before starting, review results, RETRO, and so on) or to cleanup deletion commits. If there is no line, do not attach, do not ask for the number, and do not guess. Do not use keywords that close an Issue (closes / fixes and so on). The PdM attaches it to the `resolved` completion commit with `session-commit.sh --issue`. Checking and recording the number is defined by ichy-mode SKILL.md "Issue numbers".

`ichy-retrospective` creates one only when a RETRO saved or updated this time is in the diff. Do not create one when there are 0 targets, or when every target is skip and there is no diff. `ichy-execute` also creates one only when there is an implementation diff. As an exception, for `pr` when `制約` names an ASK path to commit, commit and push that ASK before starting (ichy-mode SKILL.md "Splitting into phases"). `ichy-mode` itself makes only the session-completion commit for `resolved`, and otherwise does not commit. For `pr` and `none` it does not commit (except `ichy-adr`'s own commit when `ichy-adr` is run inline, and the one `.pistack/.gitignore` commit from ichy-mode start-time layout cleanup). `ichy-adr` regardless of commit-mode, at the end of the run, makes one commit of only the paths changed in that run (under `.pistack/adr`, translations and the translation state file when config exists, deleted RETROs, created task memos). For `pr`, ichy-adr commits and pushes only the memos created before deleting RETROs (ichy-adr SKILL.md step 7), also pushes the last commit, and creates a pull request for the work branch if there is none. For `none` and `resolved` it does not push. Subagents do not commit or push even for `resolved` (except the deletion commit that `ichy-cleanup` does as specified). Even when a subagent commits, do not include `.pistack/claims/`. For `none` and `resolved`, the constraint passed to a subagent is "Do not commit or push". For `pr` it is "Turn the changes into a pull request".

## Usage limit

Restart count, separation from the one session-talk restart, not counting toward the max of 3 rounds, not printing the leave-your-seat sentence, the model line being the value actually passed, and the one `残` line are defined by ichy-mode SKILL.md. This section writes only detection and how candidates are passed.

### pi

`dispatch.sh` returns exit 5 and prints `dispatch: usage limit` to stderr only when `[pi]` `pool` (the list) is set, the subagent exit is neither 0 nor 124, and the subagent stderr matches a terminal pattern. If unset, or the value cannot be read, do not change the exit code. Do not change the meaning of dispatch's own 2 / 3 / 4. A subagent exit code other than 0 and 124 may become 5. `0` and `124` are not changed even if the pattern matches. A usage limit is only exit 5 and `dispatch: usage limit` on stderr. Exit 5 without that line is a subagent failure and is not restarted.

Terminal patterns are held only by `skills/ichy-mode/scripts/quota-fallback.sh`. They are case-sensitive substrings. `GoUsageLimitError` / `FreeUsageLimitError` / `Monthly usage limit reached` / `available balance` / `insufficient_quota` / `out of budget` / `quota exceeded` / `billing` / `subscription_sharing_usage_limit_exceeded` / `subscription_sharing_workplace_individual_usage_limit_exceeded` / `code 1308`. In addition, only when `match` is given a subscription provider with `--failed-provider`, subscription account/plan rate-limit wording (for example `exceed your account's rate limit` / `Monthly Google AI Ultra allowance reached` / `is not available on the Google AI Ultra plan` / `reached your monthly` / `reached today's` / `hit your 5-hour limit` / `hit your session limit` / `hit your weekly limit`) is also terminal. rate limit / too many requests / 429 alone are not included (handled by "Connection interruption"). unknown model is also not included. dispatch passes the failed provider when detecting subagent stderr. When the kind is a subscription rate limit, add `dispatch: subscription-rate-limit` to stderr.

Fallback candidates are the same list (`[pi]` `pool`), with implicit `inherit` at the end. Order is not search order. Fallbacks are picked by the selection order below (billing kind, presence of unit price, cheaper unit price, then provider/model). There is no per-role fallback column. `--role` only picks the strength range: `execute` / `fix` are `implementer`, `review` is `reviewer`, `cleanup` is `staff`, `retro` / `spec` are `techlead`. If the list is unset, no restart happens. Exclude the failed model. Even for fallbacks, take subscription first (same as subscription preference in "Pick from the list by difficulty"; if strength is comparable, subscription). Out of the strength range ("PdM-baseline strength range") is skipped with `--strength`. Whether strength is comparable is decided by the price-difference rule below, and billing kind is decided by `model-billing.sh` (auth.json `type` and the known-subscription provider table). Both are judged by `quota-fallback.sh`, not by the PdM.

Example config (not real model IDs):

```text
[pi]
	model = <provider>/<model>
	model = <provider>/<model>
```

The PdM runs the following for selection, and does not judge prices or the list itself.

```bash
ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/quota-fallback.sh select --role <implementer|reviewer|staff|techlead> \
  --failed-provider "<provider of the failed launch>" --failed-model "<model of the failed launch>" \
  --resolved-provider "<parent provider>" --resolved-model "<parent model>" \
  --effort "<level passed to the failed launch>" \
  --state "<cwd>/.pistack/tmp/state/fallback-<slug>-<step>.state" \
  [--strength "<element>=<weaker|same|stronger>"]... [--subscription-rate-limit]
```

When stderr has `dispatch: subscription-rate-limit`, attach `--subscription-rate-limit` to the command above.

`--failed-*` is the value actually passed to the failed launch. When empty, treat the inherit resolution as the failed model. `--resolved-*` is the parent (`PI_PROVIDER` / `PI_MODEL`); if empty, leave empty. The inherit resolution is the provider and model actually chosen by a restart that does not attach explicit provider and model, and is always `--resolved-*` (the parent) (`models.conf` has no role models). If the resolved provider and model both match the failed model, stop. Also stop when the resolved pair is already excluded by a state line (failed or selected) or `--exclude` (the parent already failed in this launch sequence; do not rerun the parent). `--effort` is the level passed to the failed launch; if empty, leave empty. `--state` is one file per launch sequence. A launch sequence is the restarts from the first start of a step's subagent until that subagent returns successfully or stops. If the loop round changes, even a `fix` of the same slug is a different launch sequence. The script appends the failed model and fallbacks already chosen in this launch sequence (including `inherit`) to that file, and the next `select` excludes them automatically. The PdM does not remember previous launches and list them in `--exclude` (`--exclude` remains for compatibility). The last stdout line `attempt=<n>` is the number of fallbacks chosen in that launch sequence. So that exclusions and `attempt` of a previous launch sequence are not carried over, the PdM runs `bash <skill-dir>/scripts/quota-fallback.sh clear --state "<same file>"` before first starting the step's subagent, and runs it again when that step finishes (success, stop, or failure). Do not omit it. `clear` prints `state=cleared` and exits 0 even if the file is missing.

If stdout is the three lines `provider=` / `model=` / `thinking=`, prefix `ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` on the command for that one launch. Do not export them to later subagents. Do not rewrite `models.conf`. If stdout is `inherit`, do not attach explicit provider and model env for that one launch. Keep thinking at the level passed to the failed launch. Only when the candidate does not support that level is stdout thinking the rounded level. Do not re-pick difficulty.

Exit codes: `0` adopt / `1` list unset / `2` bad args or values / `3` missing prerequisite (`pi --list-models` or python3) / `4` stop. Non-zero does not restart. `4` is a normal stop with no candidate; `1` / `2` / `3` report stderr as a failure and stop.

Selection order: collect concrete list candidates that do not hit a skip rule (exclude, list, same base id, price; if the failed model's price cannot be judged, do not pick a concrete candidate), and take the first one in the following order (do not use list order). 1. A candidate that `model-billing.sh` says is `subscription` and whose provider differs from the failed model. 2. A candidate whose unit price is positive (candidates whose unit price is 0 or missing come later). 3. Cheaper unit price (compare numerically). 4. `provider/model` LC_ALL=C ascending. A candidate whose billing kind cannot be judged is treated as payg. `--auth <path>` is passed to `model-billing.sh`. With `--subscription-rate-limit`, skip concrete candidates of the same provider as the failure from the start (subscription rate limits are shared per provider).

Skip rules are as follows; remaining candidates are picked by the selection order above. Last, try implicit inherit. Skip a concrete candidate that is not in `pi --list-models` (line 1 is a heading). Skip a variant of the same provider with the same base id. Base id is the result of repeatedly stripping trailing `@256k` / `@500k` / `@300k` / `@1m` / `-fast` / `:fast` / `:slow` / `:free`. If the failed model's output unit price is 0 or missing, the rest cannot be judged, so stop the search and go to the last inherit judgement. A provider missing from the price file is also missing, so that failure does not pick a concrete candidate. Skip a candidate whose output is 0 or missing. Skip if `|candidate - failed| / failed >= 0.5`. Otherwise keep it as a candidate. If all are skipped, inherit. If that inherit resolution equals the failed model, inherit is already excluded, or the resolved pair is already excluded, stop.

Output unit price is provider → models[].cost.output (USD per million tokens) in `~/.pi/agent/models-store.json`. `pi --list-models` has no price column. Missing cost, missing output, or a provider missing from the file is missing. Do not embed 0 in code.

Supported effort levels are, when the provider is cursor, the values of parameters[].id == `reasoning_effort` in `~/.pi/agent/cursor-sdk-model-list.json`. Otherwise they are thinkingLevelMap in models-store.json, and a level whose value is null is unsupported. A model with no supported-level information keeps the passed level. Equal-distance levels take the earlier of `off none minimal low medium high xhigh max`.

### Cursor / Claude Code

Not detected in v1. Do not change the exit code or restart the subagent. Slugs have no provider, so prices and the list cannot be matched.

## Connection interruption

How to continue, the lines added to the task text, and how to stop are defined by ichy-mode SKILL.md "Connection interruption". This section writes only detection and how candidates are passed.

### pi

`dispatch.sh`, under the same conditions as a usage limit (the list can be read, the subagent exit is neither 0 nor 124), passes stderr that did not match a usage limit to `quota-fallback.sh interrupted`. If it matches, return exit 6 and print `dispatch: provider interrupted (connection)` (connection interruption) or `dispatch: provider interrupted (rate_limit)` (temporary rate limit) to stderr. When usage-limit wording is present on both, prefer the usage limit. Do not write to `ICHY_USAGE_LIMIT_LOG`, so overnight usage-limit waiting does not happen.

Patterns are held only by `quota-fallback.sh`. pi retries temporary failures itself, and prints the last error that did not recover at the end of stderr. Therefore look only at the last 20 lines after dropping the following lines: timestamped SDK log lines (Cursor SDK prints even sync failures that do not affect the run as WARN `NGHTTP2_INTERNAL_ERROR`), `Extension error (`, `Warning: `, `[pi-cursor-sdk:`. When `Cancelled: ...` or `... aborted` is present, do not treat it as an interruption. Server errors unrelated to the connection (`500` / `503` / overloaded) are out of scope.

Selection is the "Usage limit" `select` plus `--other-provider`. Other args and the `--state` file are the same. The differences are only the following.

- Drop every candidate of the failed provider and of providers that remain as failures in state. A dropped provider remains in state as `blocked`, and a later `select` of the same launch sequence does not return it even without `--other-provider`.
- Do not drop candidates by price. Pick even if the failed model or a candidate has no price, or the prices are far apart. A candidate with a unit price is picked before a candidate with no unit price. Use the strength range (`--strength`) and the selection order.
- Take `inherit` only when the parent provider is known and is not a dropped provider, after every concrete candidate has been tried.
- When the failed provider is unknown, or there is no candidate, stop with exit 4.

### Cursor / Claude Code

Not detected. Same reason as "Usage limit".

## Overnight runs

- `ichy-autonomous`, which creates a queue (`.pistack/tmp/runs/<id>/queue`) in dialogue, is an internal skill and is not distributed to user skill directories. Only `bin/ichy-durable` starts it; it is not started from chat.
- The unattended-loop runner `bin/ichy-durable` (`~/.local/bin/ichy-durable`) always starts `pi`, both for a dialogue start with no queue (`pi --skill <repo>/skills/ichy-autonomous "/skill:ichy-autonomous"`) and for running each queue task (`pi -p --no-skills --skill <repo>/skills/ichy-mode "<prompt>"`). It does not start the Cursor or Claude Code CLI.
- `dispatch.sh` appends `<epoch>` TAB `<role>` TAB `<provider; empty is ->` TAB `<terminal|subscription_rate>` to the file only when `ICHY_USAGE_LIMIT_LOG` is non-empty and it prints `dispatch: usage limit`. If it cannot write, print only a warning to stderr and keep exit code 5. When `ICHY_USAGE_LIMIT_LOG` is unset or empty, do not change output or exit code, and do not pass it to started child processes.
- By default (`--on-question park`), `ichy-durable` stashes the changes of a task that stopped on a question and so on, or that reached the resume limit (`--max-resumes`) by crashing repeatedly, into one stash entry with `skills/ichy-autonomous/scripts/park-worktree.sh`, confirms the work tree is clean, then proceeds to the next task. The entry message is `ichy-durable-parked:<run_id>/<nn> <slug>` (`<nn>` is the queue line number), and this is the only record. Do not stash `.pistack/sessions`, `.pistack/claims`, `.pistack/tmp` (and `.pistack/runs`, `.pistack/db` that may remain from an old version), or ignored files. These 5 directories may be ignored or tracked. On the next start, restore before that task's first attempt, and drop only the entry that succeeded. Restore even if session files are staged, and do not change that staging.
- Do not park, and stop the whole run with `stopped` and exit 1, when: it is not a git work tree; there were changes at the moment the task started; HEAD moved outside origin's default branch (the one commit that start-time layout cleanup added of only `.pistack/.gitignore` does not count as moved); the branch changed; rebase, merge, or cherry-pick is in progress; the 5 directories above have staged changes; stash failed or changes remain after stash; leftover processes cannot be scanned (on macOS with no `/proc`, after starting `pi`). A stop that cannot confirm the completion commit, and reaching the resume limit on a usage limit, also do not park. With `--on-question stop`, no stop parks; the whole run stops.
- Restore first tries the same apply in a temporary-directory work tree, and applies to the real work tree only when that succeeds. Treat as a conflict (`restore-conflict`) without applying when: the trial apply conflicts or fails for another reason; there is an ignored file, an expanded submodule, or another repository at a path being written, at a parent of that path, or inside a directory at that path; session files such as `.pistack/sessions` move. If another process wrote during the trial, stop the whole run with `restore-dirty`; if git refused because something was written immediately before apply and changes remain, stop with `restore-undo-failed`. Neither deletes work-tree changes.
- Before a task's first attempt, if the work tree is not clean and the last unfinished task that used the work tree (decided from `attempt` / `restore` / `park` / `done` in `runner.log`) is a different task, stop with `other-task-changes` and exit 1 regardless of the `--on-question` value. Do not stop the continuation of the interrupted task itself.
- Phases after a parked task are not started by judging from the ASK `- フェーズ:` line and the title list; they remain `pending`. If park or pending remains, finish with exit 8.
- `--payg-after HH:MM` switches `wait` to `payg` from attempts started after that time. Usage-limit waiting is cut off at this time, and even if the 7-day window is reached, wait without stopping.
- Results are written to `.pistack/tmp/runs/<id>/summary.txt`. Overwrite per start; past progress remains in `runner.log`.
- usage API tokens are read on macOS from Keychain (`security find-generic-password -s "Claude Code-credentials" -w`, up to 10 seconds), then `~/.claude/.credentials.json`. On other OSes, read only the file. If neither can be read, wait as if the reset time is unknown.
- A usage-limit wait lasts until the reset time when that is in the future. When it is unknown or past, the wait starts at 900 seconds and doubles (up to 7200 seconds). A crash in between, moving to the next task, or the switch to `payg` puts it back to 900 seconds.
