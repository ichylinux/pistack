---
name: ichy-setup
description: Configure the list of models pistack may use, one list per harness. Roles have no model settings; ichy-mode picks one entry from the list for each child launch, narrowed by the role's fixed strength range relative to the PdM model. Also record a project's ADR canonical language, translation language, and translation directory in that project's .pistack/config, separate from the models file, and optionally set the host name that claims and locks use. Use when asked to set or inspect the models (モデルを設定, モデルの設定, 使えるモデル, モデル一覧, 使用モデルを確認, ハーネスのモデル slug) or ADR translation settings (翻訳の言語, 翻訳版の保存先, ADR の英語版) or the host name (ホスト名, マシンの名前).
---

# ichy-setup

Configure **one list of available models per harness**. Values are stored in the config file, and `ichy-mode` picks one entry from this list each time it starts a subagent. The skill itself decides the list in dialogue, and leaves deterministic reads and writes to the script.

Read `HOSTS.en.md` in the same directory first for harness differences (detection order, section names, field names, model-resolution priority, and link targets). This SKILL.en.md holds only the meaning of the lists and the commands.

Write reports, summaries, and ASK files in English.

## Roles and lists

There is no per-role model setting. Do not store provider / model / effort / slug / fallback columns / strength range per role.

| Role | Skills that use it | Strength range (relative to the PdM. Fixed) |
| --- | --- | --- |
| `implementer` | `ichy-execute` / `ichy-fix` | `weaker`〜`same` |
| `reviewer` | `ichy-review` | `same`〜`stronger` |
| `techlead` | `ichy-retrospective` / `ichy-execute` (spec only for complex requirements) | `same`〜`stronger` |
| `staff` | `ichy-cleanup` | `weaker`〜`same` |

- Subagent role differences are expressed only as a strength range relative to the PdM (`ichy-mode` itself) model. The range is fixed at the default and is not configured. The PdM is not a role and is not configured (the baseline is the snapshot at ichy-mode start).
- Each time the PdM starts a subagent, it narrows the list by that subagent role's range and picks one entry by difficulty and subscription preference (when it cannot decide, `inherit`: inherit the PdM model). The PdM also decides effort per launch (when it cannot decide, the PdM start effort).
- If the list is empty or unset, every subagent inherits the PdM model.
- Usage-limit fallbacks are also re-picked from the same list (excluding the failed model; last is parent inherit).
- Arena candidates are 2 to 3 entries the PdM picked from the list narrowed to the `implementer` range, passed with `--pick` (do not fill from outside the range). The judge is one entry the PdM picked from the `reviewer` range, from a provider other than the parent, passed with `--judge`.

Details of how to pick follow `HOSTS.en.md` "Picking from the list by difficulty" and "Strength range relative to the PdM".

## Config file

```text
explicit:  ${ICHY_SETUP_CONFIG}
default:   ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
```

- Harness detection is `ichy-models.sh host`. See `HOSTS.en.md` for the detection order (including overrides). Usually do not ask; use the detected result.
- One file, with one list in each harness section (see the model section of `HOSTS.en.md` for sections and CLI field names).
- The format is version v2, git config form. `pistack.version` is `2`, lists are multi-valued `model` in the harness section, one entry per line, and a file written by `set` sorts lists in LC_ALL=C order (reads do not reorder). Comments are allowed. The following is only the shape; an example with every harness is in the model section of `HOSTS.en.md`:
  ```text
  [pistack]
      version = 2
  [<harness section>]
      model = <entry>
      model = <entry>
  ```
- Leave parsing and editing to `git config`. Do not follow `include`, and do not take influence from repository or user git settings. Distinguish a syntax error from unset: commands that read the config and `validate` exit 2, and `set` / `unset` also exit 2 and write nothing.
- v1 (the old comma-separated format with a `version=1` line before the first section) is unsupported and treated like an unknown version. Reads warn and treat the list as unset, `set` / `unset` exit 2 and write nothing, and `validate` exits 2. Move the file aside under another name, then rebuild the list as v2.
- Compatibility policy: an existing file that matches neither format is an even older format (implicit v0). v0 has no compatibility. Do not read v0 content (old role keys, `pdm_*`, old split config files `models-*.conf`) as a list, and do not migrate, convert, delete, inspect, or report it.
- v0 handling: commands that read the config (`show` / `list` / `get` / `set` / `unset`) print the v0 warning once on stderr and treat the list as unset. `validate` reports v0 with the path and exits 2, `set` discards the v0 content and replaces it with a v2 file holding only the given lists (rebuild the lists with this skill). `unset` does not rewrite a v0 file. `convert` and `migrate` stay retired; running them exits 2 and changes nothing.
- An unknown version is unsupported. Reads warn and treat the list as unset, `set` / `unset` exit 2 and write nothing, and `validate` exits 2.
- Loading reads the whole file with an operation whose success reports I/O success, and distinguishes a mid-file read error from EOF or unset. A read error exits 2 for read commands and `validate` (the path is in the diagnostic; `validate` does not print `ok:`), and `set` / `unset` exit 2 and write nothing (do not call `mv`, and leave no temporary file).
- CLI list input and output is one comma-separated line, and `set` stores in LC_ALL=C order regardless of the order given. Order is not priority (the PdM picks the subagent model by difficulty). Do not ask the user to write in the order they want to use. Order is not used for selection (arena candidates and the judge are picked by the PdM by difficulty and passed with `--pick` / `--judge`, and usage-limit fallbacks are picked by billing kind and unit price) (harness differences are in `HOSTS.en.md`). Entry format (`provider/model` or slug) follows the model section of `HOSTS.en.md`. Write concrete values only (`inherit` is not allowed). Exact duplicate entries are dropped on write (the first stays).
- An `@` in a `provider/model` entry is part of the model id (for example `<provider>/<model>@300k`). Lists do not hold effort. Entries missing from the list CLI are dropped when the list is returned (the stored value is not rewritten).
- The ZDR on/off switch is `zdr` in `[pistack]` (`on` / `off`, `on` when unset). It is shared by every harness. `get zdr` prints the effective value, `set --zdr on|off` writes it, and `set --zdr ""` returns to the default. `unset` does not delete it. The value only tells pistack whether to drop the commandcode models that do not support ZDR; the agent's own ZDR settings (environment variables, `settings.json`) are not read.
- When `zdr` is `on`, commandcode models known not to support ZDR (`typesafe/jev`, `typesafe/jev-1.14.0`, `claude-fable-5`, `claude-fable-5-1`) are dropped from `list` / `get pool` / `candidates`, and `set --pool ... --check` refuses those entries with exit 2 (writes nothing). `--check` follows the `--zdr` of the same `set` when given. Reads do not rewrite stored values, and `show` prints stored values as-is. Which harness lists it applies to follows the model section of `HOSTS.en.md`.
- **Do not source.** Validate values to a safe character set.
- An empty string deletes that list. `unset` deletes the selected harness's list.
- The prompt language is `language` in `[pistack]` (`ja` / `en`, default `ja` when unset). It is shared by every harness. `get language` prints the effective value, `set --language ja|en` writes it, and `set --language ""` returns to the default. `unset` does not delete the language.
- The effort cap is `max_effort` in `[pistack]` (one of the eight levels, default `high` when unset). It is optional and shared by every harness. `get max_effort` prints the effective value, `set --max-effort <level>` writes it, and `set --max-effort ""` returns to the default. `unset` does not delete the cap.
- The host name is `machine-name` in `[pistack]` (the CLI calls it `machine_name`). Claims and locks use it to decide whether a record is from the same host, and it appears in holders and run records. It is optional and shared by every harness. Usable characters are ASCII letters, digits, `.`, `_`, and `-` (1 to 63, starting with a letter or a digit); unset means the OS name (`hostname`). `get machine_name` prints the effective value, `set --machine-name <name>` writes it, and `set --machine-name ""` returns to the OS name. The previous name is kept as an old name (`old-machine-name`). `unset` deletes neither. Follow `HOSTS.en.md` "Host name" for how it is compared and for the limits.
- Follow `HOSTS.en.md` "Cursor Cloud Agent and models.conf" for syncing `models.conf` with the user store on Cursor Cloud Agent.

## Choosing a setting item

Show the numbered list in this section only when the request does not already name a setting item (same contract as ichy-mode "Presenting choices": answer by number). When the request already names an item (for example only the model list, only language, or only ADR translation), skip the list and go to that procedure.

1. **Look at the current state** (procedure step 1 below). Show `harness:` and `config:` from `show` as-is. The harness is display-only and is not a menu choice.
2. **Pick a setting item by number**
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh menu build --save <save path>
   ```
   - Create the save path once (for example with `mktemp`). Offer exactly these five rows (not the harness).
     1. Model list (this harness)
     2. Prompt language
     3. Effort cap
     4. ADR translation settings
     5. Host name
   - Resolve the answer with (do not omit `--from`):
     ```bash
     bash <skill-dir>/scripts/ichy-models.sh menu resolve --answer "<answer>" --from <save path>
     ```
   - Follow `item=` from the output. `pool` / `cursor_pool` / `claude_pool` → procedure steps 3–6 (the list). `language` / `max_effort` → "Numbered value choices" below. `adr` → "ADR translation settings" (the three keys stay free-form). `machine_name` → "Host name" below.
3. **Numbered value choices** (`language` and `max_effort`)
   - Run `menu values <language|max_effort> --save <save path>` and show the numbered rows. The script puts `*` on the row that matches the effective current value.
   - `language`: `ja` / `en` / return to default (`set --language ""`). `max_effort`: the eight levels (`off` … `max`) / return to default (`set --max-effort ""`).
   - Resolve with `menu resolve-value --answer "<answer>" --from <save path>`. On `reset=yes`, `set` with an empty string; on `value=`, `set` that value.
   - The three ADR keys (`adr_canonical_lang` / `adr_translation_lang` / `adr_translation_dir`) are not numbered; ask for them in free form as before.
4. **Host name** (`machine_name`)
   - Show the `machine_name:` row of `show` and ask for the name in free form. Say in the question which characters are usable, and that an empty string clears it and returns to the OS name. Do not ask when the request already gives the name.
   - Do not make up a name. In an environment that syncs with the user store, recommend leaving it unset (the reason is in `HOSTS.en.md` "Host name").
   - Before writing, have the user confirm that no pistack run (a session in another terminal, `ichy-durable`) is active on this machine. If one is, change the name after it ends.
   - Write with `bash <skill-dir>/scripts/ichy-models.sh set --machine-name "<name>"`. Exit 2 means nothing was written: tell the reason on stderr and ask again. The `machine name changed:` line is a notice, not a failure. Then show the result with `show`.

## Procedure

1. **Look at the current state**
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh show
   ```
   - The first lines are `harness:` (detected harness) and `config:` (config file). Then `language:` (the stored value, or the default `ja` when unset) `max_effort:` (the stored value, or the default `high` when unset), and `zdr:` (the stored value, or the default `on` when unset), `machine_name:` (the host name, or the OS name when unset), `old machine names:` only when there are any, this harness's list (numbered), the other harnesses' lists, and the fixed strength range per role.
   - If stderr shows a v0 (old format) warning, tell the user that the config is not being read and that the list will be rebuilt as v2 in step 3. A v0 file is replaced by `set` with a v2 holding only the given lists (old content does not remain). Do not touch old split files.
   - If stderr shows an unsupported-version warning, tell the user that the config is not being read and that `set` also cannot write (exit 2), and before going to `set`, ask the user which of the following to use to fix it. v1 (the old format with `version=1`) is treated as the same unsupported version.
     - Fix `version = 2` in `[pistack]` (add the line if missing). After fixing, run `show` again and confirm it can be read.
     - Move the file aside under another name, then rebuild the list in step 3.
     - Do not rewrite, move aside, or delete the file without consent. If refused, finish without changing the config.
     - In an environment that syncs with the user store (`HOSTS.en.md`), the place to act changes.
       - When fixing the version line, fix the file on the store side (the local copy becomes the store content on the next `pull`). If the store has no file, fix the local file.
       - When moving aside, move aside both the store file and the local file (if the store has no file, `pull` does nothing and the local file remains).
2. **Fix the harness (do not ask)**
   - Use `harness:` from `show` as-is. The write target follows the model section of `HOSTS.en.md`.
   - Attach a harness override only when the user says detection does not match reality (see `HOSTS.en.md` for the value. Do not add a question just for this check).
3. **Ask for the list only once**
   - Do not ask per role. Build this harness's list only once.
   - Put candidate lines in a code block (```` ```text ````). Bare lines are rendered as a markdown numbered list, numbers are rewritten, and `*` lines break. Number **one item per line, vertically** (for example `*2. ` / ` 3. `). Do not put two or more items on one line. Do not write "do not change" (it can be read as leaving the current setting, which is confusing).
   - The script assigns the numbers and `*`. Show them unchanged; do not count or mark rows yourself. Candidates in the current list have `*` before the number. Lines without it start with one space to align columns. In stage 1, `*` is on every row whose model name matches a list entry (there can be several). If the list is unset, `*` is on the `一覧なし` row.
   - Do not ask for effort. Do not attach `@<effort>` to list entries (an `@` in an entry is read as part of the model id).
   - Both stage 1 (model name) and stage 2 (real candidates) can select several numbers separated by commas (the stored list order is unrelated to selection order; `set` sorts ascending). Write that in the question text.
   - The values that become list entries (`provider/model id` or slug) are only the ones chosen. Which one it is, and on which harness a list can be printed, follow the model section of `HOSTS.en.md`.
   - Run `menu models --save <save path>` first (create the save path, for example with `mktemp`). If it succeeds (exit 0), settle in two stages. The script builds the model names with the same rule as `candidates`; the skill does not rebuild them.
     ```bash
     bash <skill-dir>/scripts/ichy-models.sh menu models --save <stage 1 save path>
     bash <skill-dir>/scripts/ichy-models.sh menu entries --name "<chosen model name>" --save <stage 2 save path>
     bash <skill-dir>/scripts/ichy-models.sh menu resolve-list --answer "<answer>" --from <save path of that stage>
     ```
     Do not show the first line, `kind=`. Resolve the answer of both stages with `menu resolve-list`; do not map numbers yourself (do not omit `--from`). On exit 1 (`reprompt`), ask again with the same list.
     1. Stage 1 prints every model name from `menu models`, numbered. The last number is `一覧なし` (every subagent inherits the PdM model). Several numbers can be chosen, separated by commas (for example `25, 46, 9`). Stored order is unrelated to selection order; `set` sorts ascending. The result is `name=<model name>` lines in the order chosen (one per line), or `none=yes` (`一覧なし`). An answer that mixes `一覧なし` with other numbers is `reprompt`.
     2. For each `name=` line, in the order printed, print stage 2. Print every real candidate from `menu entries --name "<chosen model name>"`, in the same numbered form. Attach the last column (family and kind) as a note on the same line, like `composer-2.5:slow  [composer-2-5, slow]`. Do not drop candidates (also print alternate spellings, :fast, :slow, and @300k). This stage can also choose several numbers separated by commas (for example ` 1, 5`). The value of each `entry=` line in the result (`provider/model id`, or slug on a harness whose candidates are slugs) becomes the list entry as-is. Stage 2 has no `一覧なし`. `*` is on the pair of provider and model id that matches a current list entry (the same slug on a slug harness). The same model id may be chosen from different providers (for example `opus` from provider A and `opus` from provider B). Drop only exact duplicate `provider/model id` (keep the first chosen; slugs the same. `resolve-list` drops them within one stage, and `set` drops them across stages).
     3. The same model name may be chosen more than once in stage 1 (`name=` is printed that many times, so print stage 2 that many times, and different providers can be picked). After stage 2 for every model name, write the settled entries as the list. If stage 1 gives `none=yes`, empty the list and finish (do not print stage 2).
     4. If `menu entries` in stage 2 exits 3, the candidates changed after stage 1 or the list CLI failed. Tell the user the reason and start again from stage 1.
   - If `menu models` / `menu entries` exits 2, the config cannot be read, the list has an invalid entry, or the save path cannot be written. Tell the user what stderr says, and do not go on as if the list were unset. Fix it and try again (rewrite the config or `unset` only with the user's consent).
   - When a list cannot be printed (`menu models` exits 3: the list CLI is missing or failed, or there are 0 model names), do not use two stages. Do not stop setup because `menu models` exited 3. Do not invent slugs to list. Ask the user to write slugs comma-separated in one message (the written order is not stored; `set` sorts ascending). If there is a current list, show it in a code block. If they answer `一覧なし`, empty the list. On a harness whose entries are `provider/model`, ask them to write that form instead of a slug.
4. **Decide the values (inside the question)**
   - If the user specified a value, use it. Do not invent a model id or slug.
   - When a list can be printed, use every line of `menu models` and `menu entries` output. Do not narrow to a few. Print all. Do not rebuild model names.
   - When a list cannot be printed, use the slug the user wrote as-is. Do not list candidates.
5. **Write**
   Order does not matter; write once with the detected harness's list flag (model section of `HOSTS.en.md`). `set` stores the list sorted in LC_ALL=C order. Write even a single entry as a list.
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --<list flag> "<entry>, <entry>"
   ```
   If `一覧なし` was chosen, empty the list (every subagent inherits the PdM model).
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --<list flag> ""
   ```
   - To confirm that entries exist, attach `--check` (only for a `provider/model` list; a slug list cannot be checked). If `--check` exits 3 because the check target is missing, tell the user, write without `--check`, and show the result with `show` (do not skip silently).
6. **Confirm and tell the user**
   - Run `show` again, and confirm every chosen entry is present and sorted in LC_ALL=C order.
   - The list takes effect from the next subagent launch. The PdM model is not a setting (change it with `/model` while running).
   - `validate` can check consistency of the 3 sections.
   - To change the prompt language, use `menu values language` from "Choosing a setting item" and write from the resolved value (if the request already gave the value, use it and skip the numbered choices).
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --language en
   ```
   - To change the effort cap, say that it is optional, use `menu values max_effort`, and write from the resolved value (if the request already gave the level, use it and skip the numbered choices).
   ```bash
   bash <skill-dir>/scripts/ichy-models.sh set --max-effort medium
   ```

## Script

```bash
bash <skill-dir>/scripts/ichy-models.sh <command>
```

| Command | Purpose |
| --- | --- |
| `show [--host H]` | Show the detected harness, config path, language, effort cap, host name, this harness's list (numbered), the other harnesses' lists, and the strength range and baseline per role |
| `host` | Show only the detected harness id |
| `path [--host H]` | Show only the config file path |
| `list` | Print the selected harness's list on one comma-separated line (exit 1 when unset; the source the PdM picks from each time it starts a subagent). When `zdr` is `on`, drop commandcode models that do not support ZDR |
| `get <pool\|cursor_pool\|claude_pool\|language\|max_effort\|zdr\|machine_name> [--host H]` | Print the named list on one line (exit 1 when unset). `get language` prints the effective value `ja` or `en` (`ja` when unset, exit 0). `get max_effort` prints the effective value (one of the eight levels, `high` when unset, exit 0). `get zdr` prints the effective value `on` or `off` (`on` when unset, exit 0). `get machine_name` prints the host name in use (the OS name when unset, exit 0; an invalid value is exit 2). A role or a role field is exit 2. `get pool` drops commandcode models that do not support ZDR when `zdr` is `on` |
| `set [--pool LIST] [--cursor-pool LIST] [--claude-pool LIST] [--language ja\|en] [--max-effort LEVEL] [--zdr on\|off] [--machine-name NAME] [--check] [--host H]` | Write lists (an empty string deletes). `--language` writes `ja` / `en`, and an empty string deletes the key. `--max-effort` writes one of the eight levels, and an empty string deletes the key. `--zdr` writes `on` / `off`, and an empty string deletes the key. `--machine-name` writes the host name, and an empty string deletes the key (the previous name is kept as an old name). Role arguments and retired flags (`--provider` / `--model` / `--thinking` / `--effort` / harness-specific slug / `--fallback` / `--strength-min` / `--strength-max` / `--inherit`) are exit 2. `--check` looks up every entry of a `provider/model` list in the list CLI, and refuses commandcode models that do not support ZDR when ZDR is `on` (the `--zdr` of the same `set` wins) |
| `unset [--host H]` | Delete the selected harness's list |
| `range <role>` | Show the role's strength range (fixed) and baseline (`min=` / `max=` / `baseline=` / `baseline_effort=` / `source=` / `apply=`. The baseline is only the ichy-mode start snapshot. See `HOSTS.en.md`) |
| `validate [--host H]` | Validate the config file format version and every section (v0, unknown version, git config syntax error, unreadable config, invalid list, or invalid host name is exit 2. A missing config is `no config` and exit 0) |
| `candidates [--name N] [--provider P] [--annotate]` | Print model names (no args. The same model name is one line, with providers on the same line if present). `--provider` prints that provider's real model ids (exit 2 on a harness whose candidates are slugs). `--name` prints the real candidates of that model name (provider and model id, or slug). `--annotate` is used with `--name` and adds family and kind in the last column (`composer-2.5:slow` → `composer-2-5, slow`). When `zdr` is `on`, drop commandcode models that do not support ZDR. A missing or failing list command, or 0 slugs, is exit 3. The source follows the model section of `HOSTS.en.md` |
| `menu build [--save <file>]` | Print the setting-item menu (first line `host=` is display-only; the next five lines are choices) |
| `menu resolve --answer "<answer>" --from <file>` | Resolve a number against a saved setting-item menu; prints `item=` / `label=` on one line |
| `menu values <language\|max_effort> [--save <file>]` | Numbered value choices for language or effort cap (`*` on the effective value) |
| `menu resolve-value --answer "<answer>" --from <file>` | Resolve a number against a saved value list; prints `value=` or `reset=yes` |
| `menu models [--save <file>]` | Stage 1 of the model list. Print every model name of `candidates`, numbered (the first line `kind=models` is not shown; on harnesses with a provider column, column 3 shows it), with `一覧なし` as the last row (column 2 is `-`). `*` on rows whose model name matches a current list entry (on `一覧なし` when unset) |
| `menu entries --name <model name> [--save <file>]` | Stage 2 of the model list. Print the real candidates of that model name (`provider/model id` or slug), numbered, with a `[family, kind]` note (the first line `kind=entries` is not shown). `*` on entries in the current list |
| `menu resolve-list --answer "<answer>" --from <file>` | Resolve one or more numbers, separated by commas or the like, against a saved stage 1 or stage 2 list. Print one line per number in the order of the answer: `name=` (repeats kept) or `entry=` (duplicates dropped). `一覧なし` alone is `none=yes`. A non-number, a number out of range, or `一覧なし` mixed with others is `reprompt` and exit 1 |

Exit codes: `0` ok / `1` unset (`get` / `list`), or a `menu` answer that cannot be resolved / `2` usage or validation error (including v0, unknown version, and unreadable for `validate`), config read failure and syntax error, `set` / `unset` on an unsupported version, retired `convert` / `migrate`, or a failed write (including when the config path is not a regular file; nothing is written), or an unwritable save path of `menu models` / `menu entries` / `3` prerequisite missing (the `--check` target is missing, or the `candidates` list command is missing, failed, or listed 0 slugs, or `menu models` / `menu entries` has no candidates, or an unwritable save path of `menu build` / `menu values`; `git` missing for v2 reads and writes).

## ADR translation settings

Separate from model settings. Write to the project's `<repo>/.pistack/config`, not to `models.conf`. Do not change the global model config file.

The keys are `adr_canonical_lang`, `adr_translation_lang`, and `adr_translation_dir`. Translation settings exist only when all three are present. If the file is missing, or all three keys are missing, the result is `absent`.

Do not ask during the list questions. Run the following only when asked for translation settings.

```bash
bash <skill-dir>/scripts/adr-config.sh set --root <repo> \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en
bash <skill-dir>/scripts/adr-config.sh show --root <repo>
```

- A language code is a non-empty short token of lowercase letters. Refuse the same language for canonical and translation. `ja` and `en` are the values used now.
- The destination is only another directory directly under the ADR directory `.pistack/adr`. `.pistack/adr/en` is allowed. Refuse an absolute path, `..`, empty, `.pistack/adr` itself, its ancestors (including `.pistack`), a deeper path, outside `.pistack/adr`, and under `.git`.
- `set` takes all three at once. `unset` deletes only those 3 keys and leaves other lines.
- `path` prints the config file path. Do not create the file if it is missing.
- `get` fields are `canonical_lang`, `translation_lang`, and `translation_dir`. Unset is exit 1.
- Do not source the file. Do not write to a symlink `.pistack` or config file.

## Do not

- Embed models by editing the subagent launch script or other SKILL.md files directly (settings are gathered in this skill).
- Ask for or write models per role (the list is one per harness. Role differences are only the fixed strength range).
- Ask for or write the strength range or effort as settings (the range is fixed; the PdM decides effort per launch).
- Ask for or write the PdM (`pdm`) as a setting target (the PdM is not a role).
- `unset` or overwrite without the user's confirmation.
- Ask for only one item in stage 1 without saying that several can be chosen. Also say that several can be chosen in stage 2.
- Forbid choosing candidates from another provider in stage 2 of the same model name (choosing the same model from two providers, and so on). Drop only exact duplicate `provider/model id`.
- Narrow candidates to a few. When a list can be printed, print every `menu models` / `menu entries` line.
- Ask for effort. Attach `@<effort>` to list entries.
- Invent slugs to list when a list cannot be printed. Or stop setup.
- List candidates without putting `*` on the current list (it becomes unclear which is the current value).
- Write a model id that does not exist when `--check` has no check target (when it cannot be checked, say so).
- Copy a model id across harnesses. Do not create a slug unless the user said one. Re-ask about the same entry only once.
- `source` the config file, or write a shell fragment as a value (treat values only as tokens).
- Write translation settings into `models.conf`. Ask for translation settings in the middle of the list questions.
