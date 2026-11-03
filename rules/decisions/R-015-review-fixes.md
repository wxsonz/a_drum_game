# R-015 Fixes from the first review

- Date: 2026-11-04
- Status: proposed

## Decision
Fix the problems a full review of the first draft found (tested with gcc
where possible):

- **Engine boundary:** five calls are `core_memory_size`, `core_init` (with
  an error buffer), `core_cmd`, `core_tick`, `core_view`. There is no
  `core_free`. `t_state` is opaque to the engine, and `core.h` has
  `extern "C"` (ENGINE-1, ENGINE-4).
- **View:** keeps the previous and current tick for smooth drawing, plus
  events, requests to engine-owned jobs, and data for open UI panels
  (ENGINE-4, ENGINE-9). The engine reads events after every tick
  (ENGINE-5).
- **Bridge:** only copies arrays (ENGINE-10). The engine side writes a
  replay log (ENGINE-11). The core builds once, as one library (ENGINE-12).
- **Read functions:** `<system>_read.h` lets systems share read-only checks
  like `life_is_alive` (SYS-2, LAYOUT-4).
- **Commands:** the inbox exception for `core_cmd` (STATE-8).
- **Entities:** `life` runs right after `input` and lists spawned and
  despawned slots. Systems reset reused slots from that list (STATE-9).
- **Data:** tables live in a `data` section written only at init. No enum
  copies of rows (DATA-5, DATA-7).
- **Determinism:** `core_init` zeroes memory (MEM-1). The RNG seed is mixed
  with splitmix64 (STATE-7). Dumps and replays print floats exactly
  (CHECK-2, CHECK-3). Build flags `-ffp-contract=off -fPIC`, no fast-math
  (STYLE-10).
- **Memory:** two arenas, `arena_data` and `arena_tick`, replace
  `arena_game`, `arena_level` and `arena_tick` (MEM-3). Running out is
  never an assert (MEM-6).
- **Tick order:** no `if` in `tick_run`; pause and game speed belong to the
  engine side (TICK-2).
- **Style:** no `default:` in enum switches (STYLE-15). Pointer tables need
  `const` twice (STYLE-17). One struct member per line (STYLE-23). Steps
  read top-down, with prototypes first (SYS-5).
- **Layout:** files directly in `core/` are named, state/ holds only
  headers, arena code moves to `lib/`, includes start at `core/`
  (LAYOUT-2, LAYOUT-3, LAYOUT-10).
- **Checks:** one `tools/run`; small golden tests; new checks `no_mut_ptr`
  and `dump_complete`; debugging with dumps (CHECK-1, CHECK-4, CHECK-5,
  CHECK-8).
- **Process:** `13_start.md` for the first changes of a game. Decisions are
  `R-NNN` and `G-NNN`. Rule IDs are never renumbered. Rule changes start in
  the template. Typo fixes need no decision.

## Why
Each item is a place where the draft promised something that wasn't true,
left the builder to improvise, or contradicted itself. The review is in the
session of 2026-11-04.

## Rules affected
All rule files; see the list above.
