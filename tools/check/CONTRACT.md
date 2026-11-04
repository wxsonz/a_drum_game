# CONTRACT: tools/check/

## Job
Shell scripts that check the rules (CHECK-5), the game tests (CHECK-4) and
the task scope (CHECK-10). All run by `make check`.

## Files
`tools/check/*` (POSIX sh or bash, plus awk/grep/sed), except this file.

## Scripts (each exits 1 with `<script>: <file>:<line>: <what>` on failure)
- **B1** `no_engine`: an `#include` in `core/` that isn't `<stdint.h>`,
  `<stddef.h>`, `<stdbool.h>`, `<string.h>`, `<math.h>`, `<assert.h>` or a
  quoted path from `core/` (ENGINE-1).
- **B2** `no_cross`: a file in `core/<a>/` that includes `<b>/<b>.h` or
  `<b>/<b>_internal.h` of another system b (SYS-2). `core.c` and `tick.c`
  may include every `<system>.h`.
- **B3** `no_static`: a `static` or file-scope variable in `core/` that
  isn't `static const` (STATE-1). `static` functions are fine.
- **B4** `no_malloc`: `malloc`, `free`, `realloc`, `calloc` in `core/`.
- **B5** `no_mut_ptr`: a `*` member in a struct in `core/state/` that isn't
  `const T *` (STATE-6).
- **B6** `fields_doc`: a struct member in `core/state/state_*.h` with no
  row in `game/FIELDS.md` (STATE-4).
- **B7** `dump_complete`: a `game/FIELDS.md` field that no dump line
  names, over the union of: `tools/run --data data --chart
  tests/charts/basic.tja --ticks 0 --dump-at 0`, and for every
  `tests/game/*/replay.txt`, `tools/run --data data --replay <it> --ticks
  <last replay tick + 1> --dump-every 1` (CHECK-2). A row is a field when
  its type isn't a pointer and no other row names a member of it
  (`chart.notes[i].t_s` is a field; `chart.notes` and
  `input.cmds[INPUT_CMD_CAP]` are containers and are skipped). Also
  skipped: rows of type `t_arena` (memory, not game state) and
  `input.cmds[i].*` (the inbox: input_update empties it every tick, so no
  dump after a tick shows it). `[i]` and `[N]` in a row match any index.
- **B8** `replay_same`: every `tests/game/*/replay.txt` run twice gives the
  same dump (CHECK-3).
- **B9** `contract_doc`: a folder in `core/` (but `state/`), `tools/` or
  `engine/godot/` without a `CONTRACT.md` (LAYOUT-11). `tools/vkey/` is
  skipped: an old tool kept as it is (G-002). So is a folder git ignores.
- **B10** `game_tests`: each `tests/game/<name>/`: `tools/run --data data
  --replay replay.txt --ticks <last replay tick + 1> --dump-at <same>
  --dump-fields $(cat fields.txt)`, compared with `expected.dump` by
  `tools/pin_diff`. A replay with no commands counts as last tick 0
  (`--ticks 1 --dump-at 1`). Prints `ok <name>` or the difference.
- **B11** `scope <folder> <base> [extra...]`: the files changed since
  `<base>` (committed or not) must be in what the folder allows: `core/X/`
  its `*.c` and `X_internal.h`; `tests/X/` anything in it; `tools/`
  `tools/*.c`, `tools/*_internal.h`; `tools/check/` its files;
  `engine/godot/` anything under it. Never a `CONTRACT.md`. Each `extra`
  path is allowed too.
- **B12** `all`: runs B1-B10, prints each result, exits 1 if any failed.

## Done when
- each script fails on a planted break and passes on the clean tree (show
  both in the report), `tools/check/scope tools/check/ <base>`
