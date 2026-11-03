# 10 Checks (CHECK): headless runs, dumps, replays

The LLM follows rules it is checked against. Rules that exist only as
prose drift. Every game builds these checks at its start (`13_start.md`)
and lists their commands in `game/GAME.md` under "Checks". The checks are
also how the manager knows a worker's result is good without reading its
code (TEAM-8).

## Rules

- **CHECK-1** **Headless run.** One program, `tools/run`, runs the core
  with no engine:
  ```
  tools/run --data DIR --seed N --ticks N [--replay FILE]
            [--dump-at T] [--dump-every N] [--dump-fields PREFIX...]
  ```
  - It reads the data files, passes them to `core_init`, sends each replay
    command before its tick, runs the ticks, and prints dumps.
  - `--dump-at T` prints the state after T ticks (0 means right after
    init).
  - The dump code lives in `tools/`, because the core can't print.
- **CHECK-2** **Dump format.** One value per line,
  `section.field[index] value`, in `game/FIELDS.md` order:
  ```
  tick 600
  move.pos_x[0] 12.5
  move.pos_x[1] 0.100000009
  ai.wants_count 0
  ```
  - Floats print with `%.9g` and doubles with `%.17g`, which print the
    exact value. `%f` hides real differences: `0.1f` and the next float both
    print `0.100000` (tested).
  - Per-slot arrays print only living slots.
  - Every new field is added to the dump in the same change (STATE-4).
- **CHECK-3** **Replay format.**
  ```
  build 3f2a9c1
  seed 42
  0 CMD_SPAWN worker 4 7
  35 CMD_MOVE 0 1 0
  ```
  - `build` is the git commit the replay was recorded with.
  - `35 CMD_MOVE ...` means the command was sent just before tick 35 ran.
    The first tick is 0.
  - Floats in commands are printed exactly, as in CHECK-2.
  - The same replay must give the same dump every time, on the same build
    (R-008). Same results on other machines or compilers are not promised.
  - On Arch, a glibc update can change what `sinf`, `cosf`, `expf` or
    `powf` return and break golden tests. If that happens, write our own
    versions in `lib_math` (needs a decision). `sqrtf` is always exact.
- **CHECK-4** **Game tests.** Golden replays of the whole game, small and
  one behaviour each. The manager writes and runs them when it integrates:
  ```
  tests/game/<name>/replay.txt      the commands
  tests/game/<name>/fields.txt      which fields to dump (prefixes)
  tests/game/<name>/expected.dump   the expected output
  ```
  A test dumps only the fields it is about, so a balance change elsewhere
  doesn't touch it. Update an `expected.dump` only with the human's OK, and
  say so in the report.
- **CHECK-5** **Structure checks.** Small scripts in `tools/check/`, all
  run by `make check`:

  | Script | Catches | Rule |
  |---|---|---|
  | `no_engine` | an `#include` in `core/` that isn't on the allowed list | ENGINE-1 |
  | `no_cross` | an include of another system's `<system>.h` or `<system>_internal.h` | SYS-2 |
  | `no_static` | a `static` or global variable in `core/` that isn't `static const` | STATE-1 |
  | `no_malloc` | `malloc`, `free`, `realloc` or `calloc` anywhere in `core/` | MEM-1 |
  | `no_mut_ptr` | a pointer member in `core/state/` that isn't `const` | STATE-6 |
  | `fields_doc` | a field in `core/state/` missing from `game/FIELDS.md` | STATE-4 |
  | `dump_complete` | a `game/FIELDS.md` field missing from `tools/run --dump-at 0` | CHECK-2 |
  | `replay_same` | the same replay run twice gives different dumps | CHECK-3 |
  | `contract_doc` | a folder without a `CONTRACT.md` | LAYOUT-11 |
  | `scope` | a task that changed files its card doesn't allow | CHECK-10 |

  The build itself, with the STYLE-10 flags, checks four more: STATE-2
  (`const`), STYLE-4 (one name, one meaning), STYLE-15 (every enum value
  handled) and ENGINE-4 (opaque state).
- **CHECK-6** **Asserts in the core.** Invariants from `game/FIELDS.md` are
  `assert`ed in the owner's update. Debug builds keep the asserts; release
  builds may drop them.
- **CHECK-7** Run every check before committing. A failing check goes in
  the report with its output. Never hide it, and never weaken a check to
  make it pass.
- **CHECK-8** **Debug with dumps, not `printf`.** For example,
  `tools/run --replay bug.txt --dump-every 1 --dump-fields move.` prints
  `move` after every tick. `grep` it, or `diff` two runs. A `printf` in
  `core/` fails `no_engine`. Dumps are also how the manager debugs without
  reading code (TEAM-11).
- **CHECK-9** **System tests.** QA tests one system alone, from its contract
  (TEAM-5). Each test is a text file in `tests/<system>/`, run by
  `tools/test_system`. `make test-<system>` runs all of them:
  ```
  # B2: a want moves its slot by dir * speed * dt (UPS 60)
  set life.alive[3] 1
  set move.speed_mps[3] 5
  set ai.wants[0].slot 3
  set ai.wants[0].dir_x 1
  set ai.wants_count 1
  run move_update 1
  expect move.pos_x[3] 0.0833333358
  ```
  - The tool zeroes a state and sets the `core` fields as at init. It applies
    each `set`, calls the update function the given number of times, then
    compares every `expect`.
  - Field names are the ones in the dumps (CHECK-2), with `.member` for a
    struct inside an array. One naming scheme serves `FIELDS.md`, dumps and
    tests.
  - This works because an update function only takes its own section and the
    `const` state (TICK-3). It needs nothing from the rest of the game.
  - On a mismatch the tool prints `FAIL <file> <field>: got <x>, want <y>`
    and exits with an error.
- **CHECK-10** **Scope check.** `tools/check/scope <folder> <base commit>`
  lists the files a task changed since its base commit, and fails if any is
  outside what the card allows. A worker may change only its folder's `.c`
  files and `<system>_internal.h`. QA may change only `tests/<system>/`. The
  check works the same whichever harness ran the task, because it checks the
  result, not the run.

## Why

Headless runs, dumps and replays turn "play the game and look" into
`diff`. The structure checks catch the mistakes an LLM makes most, so the
human reviews the design instead of hunting rule breaks by hand.
