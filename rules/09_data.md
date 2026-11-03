# 09 Data (DATA): data tables

Numbers that someone tunes while balancing the game live in data files,
not in code. As Eric Raymond's Unix rule puts it: make the data
complicated when it has to be, never the program.

## Rules

- **DATA-1** Tunable values (speeds, costs, health, spawn rates, item and
  unit stats) go in `data/*.csv`. Code holds only real constants (array
  capacities, maths).
- **DATA-2** One CSV per table. The first row is the header. Every table
  and every column is described in `game/DATA.md`: name, type, unit,
  allowed range, meaning.
- **DATA-3** The engine side or a tool reads the files and passes their
  bytes to `core_init` (`t_core_config.files`). The core parses them with
  `lib_csv` (ENGINE-1: no file access in the core).
- **DATA-4** Rows refer to each other **by name** in the CSV
  (`iron_plate`). At init, names become row indexes. An unknown name, a
  missing column or a bad number stops init with `file:line: reason` in
  `t_core_error`.
- **DATA-5** The tables live in the `data` section. `data_init`, called by
  `core_init`, parses them into `arena_data`. The section holds `const`
  pointers to the tables, and their row counts. Only `data_init` writes
  them, and after init they never change.
- **DATA-6** **Rows, not branches.** If two kinds of thing differ only in
  numbers, they are one kind with two rows, not two code paths.
- **DATA-7** **No enum copies of the rows.** Code never lists the rows of a
  table in an enum: that is two lists to keep in sync. When code needs one
  specific row (the player's unit, say), `data_init` looks it up by name
  once and stores its index (`data.row_player`). A missing name is an init
  error.
- **DATA-8** A data table is not a programming language: no formulas, no
  scripts, no conditions in cells. If you need behaviour, write a system.
  Changing this needs a decision.
- **DATA-9** Use the plainest format that works: CSV first. Moving to
  something else (TSV, a custom text format) needs a decision.

## Why

Balancing then means editing a spreadsheet and rerunning a headless replay,
with no code to rebuild. Name-based references keep the files readable by
a human and checkable at load time.
