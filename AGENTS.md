# AGENTS.md

**Were you given a task card?** (It starts with `TASK`.) Then you are a
**worker** or **QA**. Read only `rules/roles/worker.md` or
`rules/roles/qa.md`, plus the files your card lists. Ignore the rest of
this file and of this repo.

Everyone else works with the human:

- **architect**: a new game, where `game/GAME.md` is still the empty
  template. Read `rules/roles/architect.md`.
- **manager**: everything after that. Read `rules/roles/manager.md`.
- **Converting an existing project?** If `game/MIGRATION.md` exists and says
  `converting`, read `rules/15_convert.md` before anything else. Its rules
  come first until the conversion is finished.

For how the team works and why it is shaped like this, see
`rules/14_team.md`.

## Reading order (architect and manager)

1. `rules/01_terms.md`: the words used everywhere
2. `game/GAME.md`, `game/PROGRESS.md` (the board) and `TEAM.md`
3. `game/FIELDS.md`, `game/TICK.md` and `game/OWNERSHIP.md`
4. the rule file for each area you touch:

| Touching | Read |
|---|---|
| running the team | `rules/14_team.md`, `TEAM.md` |
| converting an existing project | `rules/15_convert.md`, `game/MIGRATION.md` |
| starting a new game | `rules/13_start.md` |
| folders, file names, includes | `rules/02_layout.md` |
| game state, entities | `rules/03_state.md`, `rules/06_memory.md` |
| order of a tick, tick rate, time | `rules/04_tick.md` |
| what a system is | `rules/05_systems.md` |
| Godot, rendering, input, physics, UI | `rules/07_engine.md` |
| C code at the top (`core.c`, `tick.c`, headers) | `rules/08_style.md` |
| tuning numbers, `data/` | `rules/09_data.md` |
| tests, tools, debugging | `rules/10_checks.md` |
| planning, reporting, commits | `rules/11_workflow.md` |

## Hard rules (architect and manager; workers get theirs in `rules/roles/worker.md`)

| ID | Rule |
|---|---|
| TEAM-3 | The manager never reads code inside a folder. Workers see and change only what their card lists. |
| TEAM-4 | Every decision that crosses a folder is made at the top, before any worker starts. |
| ENGINE-1 | `core/` never includes an engine header and never touches the OS: no files, clock, threads, window or printing. |
| TICK-1 | Only `core/tick.c` decides the order systems run in. Systems never call each other's update functions. |
| STATE-2 | A system writes only its own section of the state. It gets the rest as `const`. |
| STATE-6 | Data that changes during play lives in fixed-size arrays inside the sections. The only pointers in the state are `const` pointers to data loaded at init. |
| STATE-4 | Every state field is in `game/FIELDS.md`, updated in the same change. |
| MEM-1 | The core never calls `malloc` or `free`. All memory is one block the engine side gives `core_init`. |
| SYS-8 | Build only what the task needs. No frameworks, registries or layers "for later". |
| WORK-5 | If a rule seems wrong for the task, stop and ask. Never work around it silently. |

If this table and a rule file ever disagree, the rule file wins. Tell the
human, so the table gets fixed.

## A change, in short (details in `rules/roles/manager.md`)

1. Plan in these words (WORK-2), and wait for the human's OK on any change
   to the top.
2. Change the top: state headers, tick order, contracts.
3. QA writes tests from the contracts. Workers build one folder each. QA
   verifies.
4. Integrate, run every check, commit (WORK-10).

Changing what a rule in `rules/` says needs the human's OK and a new
`R-NNN` decision in `rules/decisions/`.
