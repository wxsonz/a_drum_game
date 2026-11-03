# 13 Start (START): the first changes of a new game

The first changes set the shape that every later change copies. The
architect makes them with the human, then the team builds on them.

- **START-1** **Docs first, with the human (architect).** Fill these in
  together:
  - `game/GAME.md`: what the game is
  - `game/TICK.md`: the UPS
  - `game/OWNERSHIP.md`: every row

  Ask about anything you don't know. Don't guess the design of someone's
  game.
- **START-2** **The top (architect).** No code inside folders yet:
  1. the folders: one per system (SYS-1), plus `core/lib/`, `core/data/`,
     `tools/`, `tools/check/` and `engine/godot/`, each with its one-sentence
     job
  2. `core/state/`: every section, field, queue and capacity, and
     `game/FIELDS.md`
  3. `core/core.h`, `core/core.c`, `core/tick.h`, `core/tick.c`, and
     `game/TICK.md`
  4. a `CONTRACT.md` for every folder (LAYOUT-11), plus each system's
     `<system>.h` and `<system>_read.h`
  5. the Makefile: `libcore.a` with the STYLE-10 flags (ENGINE-12),
     `make check`, and `make test-<system>`
  6. `game/DATA.md` for the first data tables
  7. `.gitignore` and `team/shared`: only our code in git, gathered content
     and generated files out (LAYOUT-12)

  Then stop. The human reviews all of it (`12_review.md`, part 1).
- **START-3** **Tests first (QA).** One QA card per folder, to write its
  system tests from its contract (CHECK-9). The tests can be written before
  `tools/test_system` exists; they run once START-4 builds it. The manager
  writes the first game test, `tests/game/smoke/`: a replay that spawns one
  entity.
- **START-4** **Build (workers, one card per folder)**, in this order:
  1. `core/lib/`
  2. `tools/` (`run`, `test_system`, the dump code)
  3. `tools/check/` (CHECK-5, CHECK-10)
  4. `core/data/`, then the systems: `input`, `life`, `view`
  5. `engine/godot/`: the bridge (ENGINE-10), the replay log (ENGINE-11),
     one scene that draws the view, and `core_tick` in `_physics_process`
     (TICK-6)

  After each folder: the manager's checks, then QA (TEAM-8).
- **START-5** **Integrate (manager).** Run `make check`, the smoke test, and
  the game headless in Godot. Then commit.
- **START-6** **Then features, one per change:** plan (WORK-2) → change the
  top → QA tests → worker cards → QA → integrate → commit.
