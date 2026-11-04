# CONTRACT: core/data/

## Job
Parses the data tables (`judge.csv`, `course.csv`, `play.csv`) at init into
`arena_data`.

## Owns (writes, only in data_init)
`t_data` (`state/state_data.h`): `const` pointers to the rows in
`arena_data`, their counts, and `row_good`, `row_ok`, `row_bad` (DATA-7).
Columns and ranges: `game/DATA.md`.

## Reads
`cfg->files` by name. Uses `lib_csv`, `lib_num_parse_float`.

## Functions
- `data_init` (core.c, before chart_init): parse all three tables.
- Read functions (`data_read.h`):
  - `data_judge(data, grade)`: the row for `JUDGE_GOOD`, `JUDGE_OK` or
    `JUDGE_BAD`.
  - `data_clear_pct(data, base)`: `clear_pct` of the `course.csv` row named
    `base`, or `play.clear_default_pct` when no row has that name.

## Behaviours
- **B1** With the three files from `data/`, `data_init` returns true and
  every field holds the file's values in file order.
- **B2** The first row of each file is the header; columns are found by
  header name, in any order. Extra columns are ignored.
- **B3** A missing file stops init: `err->text` is
  `judge.csv: missing`. A missing column: `play.csv:1: no column lead_s`.
  A cell that isn't a valid number (`lib_num_is_float`):
  `judge.csv:3: bad number 'x' in window_s`. Init returns false.
- **B4** `judge.csv` without a row named `good`, `ok` or `bad`:
  `judge.csv: no row 'ok'`. A name longer than 15 characters:
  `course.csv:4: name too long`.
- **B5** More rows than `DATA_JUDGE_CAP` or `DATA_COURSE_CAP`:
  `course.csv:18: too many rows`. `play.csv` must have exactly one row
  after the header: `play.csv: needs exactly one row`.
- **B6** `data_judge` and `data_clear_pct` as above (`Hard` gives 70; an
  unknown name gives 80 with the shipped files).

## Done when
- `make test-data`, `make check`, `tools/check/scope core/data/ <base>`
