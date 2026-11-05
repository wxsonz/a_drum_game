# CONTRACT: core/chart/

## Job
Parses `chart.tja` at init into every course's notes, measures and branch
groups, exactly as the old `scripts/tja.gd` (`Tja.parse`) does.

## Owns (writes, only in chart_init)
`t_chart` (`state/state_chart.h`): `const` pointers into `arena_data` and
counts. Each course's notes, measures and groups are contiguous, in the
order the old parser makes them (`c.all`, `c.measures`, `c.branches`).
`group` and the `chart_*` indexes are course-local.

## Reads
`cfg->files`, the one named `chart.tja`. Uses `lib_num`.

## Source (CONVERT-8)
`scripts/tja.gd` is the behaviour: `read_file` (bytes, BOM, `_valid_utf8`),
`parse`, `_build`, `_num`. Not `path` or `assign_hands` (that's route).
Work on bytes. Godot's text rules, as measured:
- `strip_edges` removes bytes 1..32 at both ends; `split(" ", false)`
  splits at single spaces and drops empty parts (tabs don't split).
- `_num(s, fb)`: strip, drop one trailing `,`, then `lib_num_parse_float`,
  else `fb`. `int(x)` for BALLOON values is `lib_num_to_int`.
- `to_upper` and `to_lower` touch ASCII letters only.

## Functions
- `chart_init` (core.c, after data_init).
- Read functions (`chart_read.h`): `chart_course`, `chart_note`,
  `chart_measure`, `chart_group` (pointer to course-local item i);
  `chart_is_hit` (DON, KA, DON_BIG, KA_BIG); `chart_kind_color` (INPUT_DON
  for DON/DON_BIG, INPUT_KA for KA/KA_BIG, else NONE); `chart_is_big`
  (DON_BIG, KA_BIG, ROLL_BIG).

## Behaviours
- **B1** Every course the old parser keeps (it had `#START`) is in
  `courses`, in the same order, with its name (`Oni`, `Edit`, `Oni P1`),
  base, level, bpm and end. A course is kept when a `#START` was followed
  by `#END`, even with no notes (`note_count` 0); else it is dropped. A
  header line after `#END` still changes that course (the old code kept
  one dict).
- **B2** Notes, measures and groups match the old parser field by field:
  t, end (`has_end` 0 where the old `end` stayed null), bpm, scroll, m,
  gogo, kind, g (-1 outside), br, count; measures; and each group's type
  (`by_rolls` 1 when the lowercased type is `r`), x, y, t, m, endT, endM,
  decideT, sectionT (may be -inf), `has` in written order (each branch
  once: a branch written again isn't added), and `first`.
- **B3** `offset_s` is OFFSET read with `_num`.
- **B4** Neither `chart.tja` nor `chart.tkc`: `chart.tja: missing` (the
  text as before). Over a cap
  (`CHART_*_CAP`, or one course over `NOTE_CAP`, `GROUP_CAP`, or a measure
  number of `MEASURE_CAP` or more): `chart.tja: course 'Oni' has more than
  20480 notes` (name the cap that was hit). Also refused: a measure of
  more than 65536 note characters (`... has more than 65536 tokens in a
  measure`). A BALLOON value above UINT32_MAX counts as UINT32_MAX. Init
  returns false on a refusal.
- **B5** Names and levels longer than 15 bytes are cut to 15.
- **B6** A file with no course left after B1: `chart.tja: no playable
  course`. Init returns false (the old game refused to play it).

### The .tkc format (G-006, game/CHART_FORMAT.md)
- **B7** `chart.tkc` instead of `chart.tja` (exactly one is passed; both:
  `chart: both chart.tja and chart.tkc`): parsed by CHART_FORMAT.md
  sections 1-6 into one course. Its `name` is the `kind` written as
  `Easy`, `Normal`, `Hard`, `Oni`, `Edit` (ura); `base` the same; `level`
  the level as written; `bpm` the tempo at `1:0`.
- **B8** Times: a position's time is (CHART_FORMAT.md section 4) beats
  summed through the tempo map, in seconds, plus nothing: `offset_s` is
  `-offset / rate`, so the core's OFFSET convention for TJA (B3) and a
  `.tkc` place bar 1 at the same audio time. Notes come out in time order
  with t, end, bpm, scroll, m (bar), gogo, kind, count (balloon HITS);
  g = -1, br = none (no branches in version 1); one measure per bar with
  its t, bpm, scroll, m, gogo, for bars 1 .. the last bar holding a note's
  start or a roll's or balloon's end, or the `end BAR` line's bar when that
  is later (bar 1 only with no notes and no `end`); end_s is
  the time after the last measure, as for TJA. `barline` lines are checked
  but change nothing (the TJA reader ignores `#BARLINEOFF` the same way).
- **B9** Every rule of CHART_FORMAT.md is checked; the first broken one
  refuses init with `chart.tkc: line N: <what>` (e.g. `chart.tkc: line 14:
  two notes at 9:2`), N as CHART_FORMAT.md 6b says; only N and the
  `two notes at` words are fixed. Cap refusals have no line:
  `chart.tkc: course 'Oni' has more than 20480 notes`. Header checks the core can't make (the audio file
  and its SHA-256) are the engine side's. Caps as B4, named the same way
  with `chart.tkc`.
- **B10** The same chart written as `.tkc` and as `.tja` (the maker's TJA
  export, CHART_FORMAT.md section 8) gives the same notes and measures:
  times within 1e-9 s.

- **B11** Patterns in the block form (CHART_FORMAT.md section 6:
  `pattern NAME` ... `end`, relative offsets in beats counted through the
  bars a use crosses, any note type) and quoted pattern names: expanded at
  each use like the short form, with the same overlap and cap rules (a
  roll or balloon from a block counts as one note, as everywhere). The
  short form is unchanged.

- **B12** Speed curves (G-007, CHART_FORMAT.md section 4b): an eased
  `scroll` line (`ease X1 Y1 X2 Y2` or `linear`) gives each note (a roll or
  balloon: its start) and each measure the speed worked out by section
  4b's bisection, in its order of operations, so the maker and the core
  agree bit for bit; a step `scroll` is unchanged. Refusals (with the line,
  as B9): an eased `scroll` with no later `scroll` line (named at the
  eased line), X1/X2/Y1/Y2
  outside 0..1, words after `ease` that aren't four decimals.

## Rules here
- Doubles, in the old code's order of operations, so times match bit for
  bit: `s.t += 60.0 / bpm * 4.0 * num / den / n`.

## Done when
- `make test-chart`, the `tests/game/pin_chart_*` game tests, `make check`,
  `tools/check/scope core/chart/ <base>`
