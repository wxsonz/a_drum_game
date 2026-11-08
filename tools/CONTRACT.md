# CONTRACT: tools/ (run, test_system, pin_diff)

## Job
Command-line programs over the core: headless runs with dumps, system
tests, and comparing pin dumps. Text in, text out (LAYOUT-8).

## Files
`tools/*.c` and `tools/*_internal.h` (the C tools only; the old `.gd`,
`.py` and `vkey/` tools are kept as they are, G-002). Link `build/libcore.a`.
One table of every `game/FIELDS.md` field, shared by dump, `set` and
`expect`.

## tools/run (CHECK-1, G-004)
`tools/run --data DIR [--chart FILE] [--seed N] --ticks N [--replay FILE]
[--dump-at T]... [--dump-every N] [--dump-fields PREFIX...]`
- **B1** Reads `judge.csv`, `course.csv`, `play.csv` from DIR and the
  chart (`--chart`, else the replay's `chart` line, relative to the
  replay's folder) as `chart.tja`, or as `chart.tkc` when its first line is
  `taiko-chart 1` (G-006). core_init with ups 1000 (G-005), seed (replay's
  `seed`, else `--seed`, else 0). On failure prints `error: <text>`,
  exits 1.
- **B2** Replay (CHECK-3 + G-004): `build X`, `seed N`, `chart PATH`, then
  `<tick> CMD_START <course> <from> <to> <speed> <offset_ms>
  <extra_lead_s> <alternate 0|1> <autoplay 0|1> [<from_s> <to_s>]`, `<tick> CMD_STOP`,
  `<tick> CMD_TIME <audio_s>`, `<tick> CMD_HIT <don|ka> <L|R|-> <audio_s>`.
  `#` lines and empty lines are skipped. Commands go in before their tick.
- **B3** Dumps (CHECK-2): `tick T`, then `section.field[i].member value`
  per line, in FIELDS.md order; doubles `%.17g` (`inf`, `-inf`), strings
  as-is, enums as numbers. `--dump-at 0` is right after init.
- **B4** What prints: an array with its own count field `[0, count)`
  (queues, lists, `route.order` to `route.count`, `score.errs_s`,
  `view.result.route` to `view.result.group_count`, `view.result.m_*`
  `[1, view.result.m_total]`); other per-note arrays `[0, note_count of
  run.course)`; per-measure arrays `[1, last measure m of run.course]`;
  per-group arrays `[0, group_count of run.course)`; chart arrays all
  items. `view.result` only when `view.has_result`.

## tools/test_system (CHECK-9)
- **B5** `tools/test_system FILE...`: per file, core_init with `data/` and
  the chart named by a `chart PATH` line (default
  `tests/charts/basic.tja`), then in order: `cmd ...` (as a replay command,
  without the tick), `set FIELD VALUE`, `run <system>_update N`, `expect
  FIELD VALUE`. `data.` and `chart.` fields can't be `set`.
- **B6** A mismatch prints `FAIL <file> <field>: got <x>, want <y>`; the
  exit code is 1 if any test failed. Doubles compare as in B7; integers
  and strings must be equal as text. A bad line (unknown field, missing
  value or path) prints `<file>:<line>: <reason>` and fails the file.

## tools/pin_diff A B
- **B7** Compares two dumps line by line. Names must match; values match
  when equal as text, or when both read as doubles that are equal
  (`0.1` = `0.10000000000000001`; `inf_neg` = `-inf`, Godot's spelling).
  Prints the first difference with its line number; exit 1.

## Done when
- `make tools/run tools/test_system tools/pin_diff`, `make check`,
  `tools/check/scope tools/ <base>`
