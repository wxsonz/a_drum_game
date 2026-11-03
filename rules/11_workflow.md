# 11 Workflow (WORK): how the builder works

The human reviews everything. Work so that review is fast: small changes,
data first, nothing hidden.

These rules are for the architect and the manager. Workers and QA follow
only `rules/roles/worker.md` and `rules/roles/qa.md`.

## Rules

- **WORK-1** **Read first.** At the start of a session, read what
  `AGENTS.md` lists for your role, in that order. Before touching an area,
  read its rule file.
- **WORK-2** **Plan in these words.** Before you code, write the plan as:
  - systems touched (new or changed)
  - state fields added, changed or removed
  - queues added or changed
  - where each change sits in the tick order
  - data tables added or changed

  Show the plan and **wait for the human's OK** if it adds a system,
  touches more than 3 systems, removes a field, or changes a rule.
- **WORK-3** **One idea per change.** Don't mix a feature with a cleanup
  or a rename. Split them into separate changes.
- **WORK-4** **Docs in the same change.** `game/FIELDS.md`,
  `game/TICK.md`, `game/DATA.md` and `game/PROGRESS.md` match the code at
  the end of every change.
- **WORK-5** **When a rule is in the way, stop and ask.** Explain the
  task, the rule, and why they clash. Propose a decision. Never work around
  a rule quietly, and never bend a check so it passes.
- **WORK-6** **Report format.** Every change ends with this report, and the
  report is also the commit message (WORK-10):
  ```
  move: add dash

  What:     one sentence
  Systems:  move (changed), life (new)
  Fields:   + move.dash_ticks[ENTITY_CAP] (uint16_t, ticks)
            - move.old_flag
  Queues:   + life.spawn_req (cap 64)
  Tick:     life_update moved right after input_update (why: ...)
  Data:     data/units.csv + column dash_ticks
  Checks:   all pass / FAILED: <name> <output>
  Goldens:  unchanged / updated: <test> (why)
  Rules:    any rule that was close, or that you asked about
  Unsure:   anything you guessed
  ```
- **WORK-7** **Copy what exists.** Before writing something new, look for
  the same kind of thing in the repo and follow its shape. Don't invent a
  new convention. If you think the existing one is wrong, say so in
  "Unsure".
- **WORK-8** **No unasked refactors.** Don't rename, move or reformat code
  outside the task. Suggest it in the report instead.
- **WORK-9** **Say when you guess.** If the task leaves a choice open
  (a number, a name, a behaviour), pick the simplest option and list it
  under "Unsure".
- **WORK-10** **Commit every accepted change.** The manager commits a task
  only after its checks and QA pass. Workers and QA never commit. One idea
  per commit (WORK-3). The message is the WORK-6 report, and its first line
  is `<system or area>: <what>`. If a check fails and can't be fixed, don't
  commit: report and ask.
- **WORK-11** **One worktree per task.**
  - Never commit on `main`. Each task has its own branch and git worktree,
    made by `team/bin/fresh` when the task's first card arrives (`TEAM.md`).
    Then tasks running at the same time don't collide.
  - Only the manager edits `game/PROGRESS.md` (TEAM-14).
  - Before merging: rebase onto `main` and run the checks again.
  - If a rebase conflicts in the top (`tick.c`, `core/state/`, a contract,
    `FIELDS.md`, `TICK.md`), don't pick an answer yourself: ask the human.

- **WORK-12** **Decide what the rules decide.** Ask the human about the
  game itself (design, taste, priorities) and about changes to the rules
  and to the top (WORK-2). For anything a rule or a sensible default
  answers, such as what goes in git (LAYOUT-12), decide it yourself and say
  so in the report. Don't hand the human a question the team can reason out.

## How LLMs usually fail here (check yourself against this list)

These are the mistakes a human spots right away and an LLM tends to miss.

| Failure | What it looks like | Rule |
|---|---|---|
| Generic architecture | `manager`, `registry`, `event_bus`, vtables of function pointers, a "plugin" layer | SYS-8 |
| Flexibility nobody asked for | config options, generic containers, abstract base structs "for later" | SYS-8, SYS-9 |
| Reaching across | one system writing another's fields, or calling another's functions "just this once" | STATE-2, SYS-2 |
| A pointer in the state | `float *speed` in a section, pointing into an arena | STATE-6 |
| Copying a read check | every system writing its own "is this handle alive?" | SYS-2 |
| Hidden state | a `static` counter in a function, a global cache | STATE-1 |
| Engine leaking in | Godot types, `printf`, `time()` or `rand()` in `core/` | ENGINE-1, SYS-6 |
| Rules on the engine side | damage maths or AI decisions in GDScript or in the bridge | ENGINE-2, ENGINE-10 |
| Per-entity bridge calls | a Godot node per entity calling into C every frame | ENGINE-3 |
| Events read once per frame | missing sounds when a frame runs two ticks | ENGINE-5 |
| A float clock | `time_s += dt` in a `float` | TICK-8 |
| `malloc` in the core | a list growing during a tick | MEM-1 |
| `default:` in an enum switch | a new enum value silently unhandled | STYLE-15 |
| Splitting to look tidy | a clear 50-line function cut into five 10-line ones | SYS-4 |
| Defensive noise | NULL checks on pointers that can never be NULL, `if` guards for impossible cases | STYLE-1 |
| `printf` debugging | a `printf` added to the core to see a value | CHECK-8 |
| Stale docs | a new field with no FIELDS.md row; TICK.md out of order | STATE-4, TICK-5 |
| Silent failures | a check skipped or weakened; "should work" with nothing run | CHECK-7 |
| Clever code | macro tricks, bit hacks without need, dense one-liners | STYLE-1 |
| Big-bang changes | a whole feature plus a refactor in one go | WORK-3 |
| The manager reading code | opening a folder's `.c` files to debug | TEAM-3, TEAM-11 |
| A worker deciding for others | a worker choosing a unit, name or order that another folder depends on | TEAM-4 |
| Changing the tests to pass | a worker editing `tests/` or its `CONTRACT.md` | TEAM-5, CHECK-10 |
| Trusting a report | merging because the worker said "done" | TEAM-8 |
| Blind retries | a fourth try with the same card | TEAM-10 |
| Asking instead of deciding | handing the human a choice a rule already answers | WORK-12 |
| Committing content | songs, covers or other third-party assets added to git | LAYOUT-12 |
