# Setup details

Link targets of `scripts/link.sh` and how each harness works. This is internal design and is not kept in the user-facing README.

- Commands: links `bin/ichy-durable` into `~/.local/bin/<name>` (changeable with `PISTACK_BIN_DIR`)
- Pi skills: `~/.agents/skills/<name>` (changeable with `PI_SKILLS_DIR`) → registered as `/skill:<name>`. Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Pi extensions: `~/.pi/agent/extensions/<file>.ts` (changeable with `PI_EXTENSIONS_DIR`). `link.sh` links each `extensions/*.ts` / `*.js` as one extension per file
- Cursor skills: `~/.cursor/skills/<name>` (changeable with `CURSOR_SKILLS_DIR`). Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Claude Code skills: `~/.claude/skills/<name>` (changeable with `CLAUDE_SKILLS_DIR`) → resolved as `/skill-<name>`. Only `ichy-mode` and `ichy-setup` are linked; internal skills are not distributed
- Subagent definitions are not distributed to Cursor or Claude Code. The `/` menu in Cursor lists every definition in `~/.cursor/agents` and `~/.claude/agents`, and a definition cannot hide itself. The links to the five worker `.md` files that earlier versions made in `~/.cursor/agents` (changeable with `CURSOR_AGENTS_DIR`) and `~/.claude/agents` (changeable with `CLAUDE_AGENTS_DIR`) are removed by `./scripts/link.sh` (or `./scripts/link.sh --unlink`). Only links that point to `agents/<name>.md` in this repository are removed; real files, links that point elsewhere, and other definitions are left alone. A real file or a link that points elsewhere at one of those five names does not make `link.sh` fail (a normal run and `--dry-run` only print `skip:`)
- Only `ichy-mode` and `ichy-setup` are distributed as links. The eight internal skills (`ichy-adr` / `ichy-ask` / `ichy-autonomous` / `ichy-cleanup` / `ichy-execute` / `ichy-fix` / `ichy-retrospective` / `ichy-review`) are not linked on any of the three harnesses and do not appear as slash candidates. Old internal skill links created by earlier versions are removed by `./scripts/link.sh` (or `./scripts/link.sh --unlink`). Children read `skills/<name>/SKILL.md` in the repository by absolute path
- Title hook (Claude Code): linked to `~/.claude/hooks/pistack-title.mjs` (changeable with `CLAUDE_HOOKS_DIR`) and registered under `hooks` in `~/.claude/settings.json` (changeable with `CLAUDE_SETTINGS_FILE`)
- Title hook (Cursor): linked to `~/.cursor/hooks/pistack-title.mjs` (changeable with `CURSOR_HOOKS_DIR`) and registered in `~/.cursor/hooks.json` (changeable with `CURSOR_HOOKS_FILE`)
- Hook registration uses node. Without node it is skipped with a warning. Running it again still leaves one entry per event, and other hooks and settings keys are kept. `--unlink` removes only its own entries. If a settings file is not valid JSON, it is left untouched and the script exits 1
- Harness differences (invocation syntax, how child processes are started, Task parameters, model resolution, no-nesting, link targets) are defined in `shared/hosts.md`. Each skill reads the `HOSTS.md` (a symlink) in its own directory
- To apply changes to Pi, run `/reload` (or restart). Typing `/skill:` in the editor shows it as a completion candidate.

## Notes for Cursor

- Not distributed as a `.cursor-plugin`. Only the user-directory links made by `link.sh` are distributed
- The repository does not contain `.cursor/skills` or `.cursor/agents` (so no duplicate copy that has no effect after cloning). After `link.sh`, skills are read from the links at `~/.cursor/skills` and `~/.agents/skills`
- For Cloud Agents, set this up in the Cursor environment settings. `models.conf` is synced as described in 「Cursor Cloud Agent と models.conf」 in `shared/hosts.md`. The sync gives several containers the same name, so leave the host name (`machine_name`) unset ("Host name" in `shared/hosts.en.md`)
- Cursor also reads `~/.agents/skills`. Linking to both may show the same name twice in the local skill menu. Invoke skills as given in each skill heading (Pi uses `/skill:<name>`, Cursor uses `/ichy-*`)

## Notes for Claude Code

- Skills are invoked from `~/.claude/skills/<name>` as `/skill-<name>` (resolved in the `/skill-<name>` form, as described in the `--bare` option in `claude --help`)
- Harness detection uses the `CLAUDECODE` env var. Claude has Task + `subagent_type`, so judging the harness as Cursor without checking `CLAUDECODE` first would be a misidentification (the order is in `shared/hosts.md`)
- Child processes are started with the `Agent` tool (`Task` is an alias since 2.1.63). `subagent_type` is the built-in `general-purpose`, and the absolute SKILL.md path at the start of the prompt decides the role (Cursor uses `generalPurpose`)
- Nesting is prevented only by the task text, which tells the child not to start subagents. Nothing enforces it mechanically
- A `model` can be passed per Task call. Priority: `ICHY_MODE_CLAUDE_MODEL` > the slug the PdM picks from the `[claude]` list (`claude_pool`) of `ichy-setup` > inherited from the parent
- Verified on the real CLI (2.1.332): from `claude -p`, `Agent` was called once with `model: haiku`, and the per-Task `model` was accepted
