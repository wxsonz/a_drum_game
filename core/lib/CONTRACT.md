# CONTRACT: core/lib/

## Job
Generic helpers with no game knowledge: arenas, CSV rows, and numbers read
from text exactly as Godot's `String` reads them.

## Owns
No state. Headers: `lib_arena.h`, `lib_csv.h`, `lib_num.h` (the top).
Never includes `state/` or a system header (LAYOUT-5).

## Behaviours (QA tests each one, with a small C test in tests/lib/)
Arena (`lib_arena.h`):
- **B1** `lib_arena_init(a, base, cap)` sets base, cap and used 0.
- **B2** `lib_arena_take(a, size, align)` returns the next address aligned
  to `align` (a power of two) and moves `used` past it. Memory isn't
  cleared. If it doesn't fit, it returns NULL and `used` doesn't change.
- **B3** `lib_arena_reset(a)` sets used to 0.

CSV (`lib_csv.h`), plain cells, no quoting:
- **B4** Lines end at `\n`; a `\r` before it is dropped. Lines with only
  spaces or tabs are skipped. `row.line` is the 1-based line number.
- **B5** Cells are split at `,` and trimmed of spaces and tabs. A row with
  more than `LIB_CSV_CELL_CAP` cells keeps the first ones and sets
  `overflow`. `lib_csv_next` returns false when no row is left.
- **B6** `lib_slice_is(s, text)` is true when the slice equals `text`.

Numbers (`lib_num.h`), the old GDScript's rules (measured on Godot 4.7):
- **B7** `lib_num_is_float` is Godot's `String.is_valid_float`: an
  optional `+`/`-`, then digits with at most one `.`, then optionally `e`
  or `E` (only after a mantissa digit), an optional sign right after it,
  and exponent digits (they may be missing). There must be a mantissa
  digit. Anything else is invalid, spaces included. Valid: `120` `-1.937`
  `+0.5` `.5` `5.` `1.e2` `1e3` `1E3` `1e` `1e+` `1e-2`. Invalid: `` `-`
  `+` `.` `e3` ` 1` `1 ` `1,5` `1.2.3` `1e2-` `1ee2` `inf` `0x10`.
- **B8** `lib_num_parse_float` returns false when B7 says invalid.
  Otherwise it writes the nearest double (correctly rounded, like
  `strtod`): `1e` is 1.0, `1e400` is +inf, `171.43` is the double nearest
  171.43.
- **B9** `lib_num_to_int` is Godot's `String.to_int`: it reads up to the
  first `.`, adding every digit (`a1b2` is 12, `1e3` is 13). A `-` seen
  while the value is still 0 flips the sign (`-3` is -3, `--3` is 3, `0-3`
  is -3, `1-2` is 12). No digits gives 0. Too big gives INT64_MAX (or
  INT64_MIN when negative).

## Rules here
- Only the ENGINE-1 headers. No `strtod`, no `<stdlib.h>`.

## Done when
- `make test-lib`, `make check`, `tools/check/scope core/lib/ <base>`
