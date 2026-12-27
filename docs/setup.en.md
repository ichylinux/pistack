# Setup details

Link targets of `scripts/link.sh` and how each host works. This is internal design and is not kept in the user-facing README.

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

## Notes for Cursor

- Not distributed as a `.cursor-plugin`. Only the user-directory links made by `link.sh` are distributed
- The repository does not contain `.cursor/skills` or `.cursor/agents` (so no duplicate copy that has no effect after cloning). After `link.sh`, skills are read from the links at `~/.cursor/skills` and `~/.agents/skills`
- For Cloud Agents, set this up in the Cursor environment settings. `models.conf` is synced as described in 「Cursor Cloud Agent と models.conf」 in `shared/hosts.md`
- Cursor also reads `~/.agents/skills`. Linking to both may show the same name twice in the local skill menu. Invoke skills as given in each skill heading (Pi uses `/skill:<name>`, Cursor uses `/ichy-*`)

## Notes for Claude Code

- Skills are invoked from `~/.claude/skills/<name>` as `/skill-<name>` (resolved in the `/skill-<name>` form, as described in the `--bare` option in `claude --help`)
- Host detection uses the `CLAUDECODE` env var. Claude has Task + `subagent_type`, so judging the host as Cursor without checking `CLAUDECODE` first would be a misidentification (the order is in `shared/hosts.md`)
- Child processes are started with the `Agent` tool (`Task` is an alias since 2.1.63). `subagent_type` is the `name` in `agents/*.md`
- Preventing nesting is enforced mechanically by `disallowedTools: Agent` in `agents/*.md`. Cursor drops this unknown key, so the shared file can stay as it is
- A `model` can be passed per Task call. Priority: `ICHY_MODE_CLAUDE_MODEL` > the slug the PdM picks from the `[claude]` list (`claude_pool`) of `ichy-setup` > inherited from the parent
- Verified on the real CLI (2.1.332): from `claude -p`, `Agent` was called once with `subagent_type: ichy-review` and `model: haiku`. The child returned `NO_NEST` (it has no `Agent` / `Task` and only `Read`). The per-Task `model` was accepted, and `disallowedTools: Agent` worked
