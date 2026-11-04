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
- **B4** No `chart.tja`: `chart.tja: missing`. Over a cap
  (`CHART_*_CAP`, or one course over `NOTE_CAP`, `GROUP_CAP`, or a measure
  number of `MEASURE_CAP` or more): `chart.tja: course 'Oni' has more than
  20480 notes` (name the cap that was hit). Also refused: a measure of
  more than 65536 note characters (`... has more than 65536 tokens in a
  measure`). A BALLOON value above UINT32_MAX counts as UINT32_MAX. Init
  returns false on a refusal.
- **B5** Names and levels longer than 15 bytes are cut to 15.
- **B6** A file with no course left after B1: `chart.tja: no playable
  course`. Init returns false (the old game refused to play it).

## Rules here
- Doubles, in the old code's order of operations, so times match bit for
  bit: `s.t += 60.0 / bpm * 4.0 * num / den / n`.

## Done when
- `make test-chart`, the `tests/game/pin_chart_*` game tests, `make check`,
  `tools/check/scope core/chart/ <base>`
