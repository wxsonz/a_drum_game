# 02 Layout (LAYOUT): folders and names

After the README, the folder tree is the next thing a reader sees. It must
show the design: all data types in one place, one folder per job, and the
order in one file.

```
core/
  core.h              the 5 calls an engine may use (07_engine.md)
  core.c              those 5 calls
  tick.h, tick.c      the tick order (04_tick.md)
  state/              every game type in the state; headers only
    state.h           t_state: one section per system
    state_<system>.h  the section one system owns, with its capacities
  lib/                generic code with no game knowledge
    CONTRACT.md       what each lib function needs and guarantees
    lib_arena.*       arenas
    lib_rng.*         random numbers
    lib_csv.*         reading CSV bytes
  <system>/           one folder per system
    CONTRACT.md       its job, data, behaviours, small rules (TEAM-2)
    <system>.h        update functions + init (for tick.c, core.c)
    <system>_read.h   read functions (any system may include it)
    <system>_internal.h  shared by the files of this folder only
    <system>_*.c      the code
engine/
  godot/              the Godot project + the GDExtension bridge
    CONTRACT.md
  <name>/             later: my own engine, same 5 calls
tools/
  CONTRACT.md         what run and test_system do
  run.c               headless runs, replays, dumps (10_checks.md)
  test_system.c       runs one system test (CHECK-9)
  check/              check scripts
    CONTRACT.md
tests/
  <system>/           system tests, written by QA (CHECK-9)
  game/<name>/        game tests: replay + expected dump (CHECK-4)
data/                 data tables (CSV)
logs/                 replay logs written by the engine side
game/                 this game's docs
rules/                these rules
team/                 runs the team in tmux (TEAM.md)
  roster              who plays which role
  bin/                up, down, panel, status, mail, inbox, postman, poke,
                      fresh, sync, add, drop, restart, mailview, compose
  harness/            one launcher per harness: claude, hermes, agy, fake
  mail/               the mailboxes (not in git)
```

## Rules

- **LAYOUT-1** One folder per system under `core/`, named after the
  system: a short lowercase word (`move`, `craft`, `ai`).
- **LAYOUT-2** Inside a folder of `core/`, every file name starts with the
  folder name: `core/move/move_speed.c`, `core/state/state_move.h`,
  `core/lib/lib_rng.c`. The only files directly in `core/` are `core.h`,
  `core.c`, `tick.h` and `tick.c`.
- **LAYOUT-3** Every game type that is part of the state is defined in
  `core/state/`, and `core/state/` holds only headers. Read it and you have
  read all the data in the game. Generic types such as `t_arena` come from
  `core/lib/`.
- **LAYOUT-4** A system has up to three headers:
  - `<system>.h`: its update functions and `<system>_init`. Only `tick.c`
    and `core.c` include it.
  - `<system>_read.h` (optional): read functions other systems may call
    (SYS-2).
  - `<system>_internal.h` (optional): shared by the files of this folder
    only.

  Everything else in the folder is `static`.
- **LAYOUT-5** No `utils/`, `common/`, `misc/`, `helpers/` or `manager`
  anywhere. A helper belongs to one system, or it is truly generic and goes
  in `core/lib/`. Code in `core/lib/` never includes `state/` or a system
  header.
- **LAYOUT-6** Names:
  - functions: `<system>_<verb>[_<noun>]` (`move_apply_speed`, `life_is_alive`)
  - types: `t_<system>_<noun>` (`t_ai_want`)
  - enums: `e_<system>_<noun>`, with values `<SYSTEM>_<NAME>` (`MOVE_WALK`)
  - capacities: `<SYSTEM>_<NAME>_CAP` (`AI_WANT_CAP`); `ENTITY_CAP` for
    the number of entity slots
  - lib functions: `lib_<area>_<verb>` (`lib_rng_next`)
- **LAYOUT-7** A new game-wide concept gets a new system, not another file
  in an existing system. If you can't name the system in one word, the
  concept isn't clear yet. Ask.
- **LAYOUT-8** Each program in `tools/` has one job: text in, text out
  (stdin/stdout plus arguments). Tools may include `core/` headers. The core
  never includes `tools/`.
- **LAYOUT-9** If a game needs a different layout, record that first in a
  `G-NNN` decision and in `game/GAME.md`.
- **LAYOUT-10** Includes always use the path from `core/`, and the build
  uses `-I core`: `#include "state/state.h"`, `#include "life/life_read.h"`.
  No `../` in includes. Then one grep shows every connection between
  folders, and a check script can test it.
- **LAYOUT-11** Every folder in `core/` (except `state/`), in `tools/` and in
  `engine/<name>/` has a `CONTRACT.md`, made from
  `rules/templates/CONTRACT.md` (TEAM-2). A folder's `CONTRACT.md`,
  `<system>.h` and `<system>_read.h` belong to the top: only the manager
  changes them. A worker changes only its folder's `.c` files and
  `<system>_internal.h`.

- **LAYOUT-12** **Git holds only what we make.** That means code, rules,
  docs, tests, and the small data tables we write ourselves.
  - Content gathered from elsewhere never goes in git: songs, charts,
    covers, textures, any asset we may not hand out. Nor does anything a tool
    can make again.
  - It goes in `.gitignore`. `game/GAME.md` says where it comes from and how
    to gather it (with a tool in `tools/`, if there is one).
  - `team/shared` lists the folders of it that the game needs, so every
    task's worktree gets a link to them.
  - Tests never depend on that content: they use small files made for the
    test.
  - The architect decides this, and doesn't ask the human (WORK-12).

## Why

The folder is the unit you govern: you can review it, check it, and forbid
includes for each folder. File prefixes keep the structure visible even in
a flat list of compiler errors. Putting every data type in `state/` puts the
most important thing to review in one place.
