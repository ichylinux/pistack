# Layout

Repository directory layout and the placement of `.pistack/`. This is internal design and is not kept in the user-facing README.

```
pistack/
├── bin/
│   ├── ichy-durable            # unattended runner (interactive queue intake + unattended Pi loop)
│   └── ichy-stats              # prints the run statistics tables
├── docs/
│   ├── durable.md              # how overnight runs (ichy-durable) work
│   ├── durable.en.md           # English version
│   ├── layout.md               # Japanese layout
│   ├── layout.en.md            # this document
│   ├── setup.md                # link targets and how each harness works
│   ├── setup.en.md             # English version
│   ├── title-marks.md          # priority and constraints of the title mark
│   ├── title-marks.en.md       # English version
│   ├── title.md                # how the title is written
│   └── title.en.md             # English version
├── shared/
│   └── hosts.md                # source of truth for harness differences (Pi / Cursor / Claude Code)
├── scripts/
│   ├── link.sh                 # links skills to all three harnesses, hooks to Cursor and Claude Code, extensions and bin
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
│   ├── tmp/                    # runtime data not committed to the repository (runs / db (locks.db, stats.db) / stats / locks / state / titles)
│   └── retrospecives/          # RETRO (ichy-retrospective)
└── skills/
    └── <skill-name>/
        ├── SKILL.md
        ├── HOSTS.md            # symlink to ../../shared/hosts.md
        └── scripts/            # optional (tests go under test/)
```

Session files are kept in `sessions/`, and RETRO files go in its sibling `retrospecives/`. The owners of running sessions go in `claims/`, and runtime data that does not go into the repository (`tmp/runs/` for queues and logs of unattended runs, `tmp/db/` for the test resource lock DB (`locks.db`) and run-record DB (`stats.db`), `tmp/stats/` for the statistics tables saved by `ichy-stats --save`, `tmp/locks/` for locks, `tmp/state/` for usage-limit state, and `tmp/titles/` for the slugs shown in the terminal title) goes under `tmp/` beneath the same root. When `ichy-mode` starts (via `pistack-layout.sh` in a local development environment, or `fetch-origin.sh` in a cloud environment), if `.pistack/.gitignore` (containing `tmp/`) is missing, it creates the file and, unless ignored, commits that file alone. Users who do not want `.pistack/` in Git at all should add `.pistack/` to their root `.gitignore` themselves. Do not share the namespace root with other pistack directories.
