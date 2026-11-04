# G-004 Charts are TJA files; one core_init is one run

- Date: 2026-11-04
- Status: proposed

## Decision
- The chart is passed to `core_init` like a data file, named `chart.tja`
  (its raw bytes). `core/chart/` parses it at init into `arena_data`,
  every course of the file. It is the one data file that isn't CSV
  (DATA-9).
- One `core_init` is one run. `CMD_START` picks the course and the practice
  options. A restart or a new song means a new `core_init`. Nothing is
  reset during play.
- The replay format (CHECK-3) gets one more header line, `chart <path>`,
  after `seed`. A relative path is relative to the replay file.
  `tools/run` takes `--chart FILE`, which wins over the replay's line.
  Game tests keep their own small `chart.tja` next to `replay.txt`.

## Why
The core can't read files (ENGINE-1). The chart is fixed for the whole
run, which is exactly what init data is (DATA-5). One run per init keeps
every system free of reset code, and each replay is one whole run. The TJA
format is the library's. Converting 2479 songs to CSV would be a second copy
to keep in sync.

## Rules affected
DATA-9 (a non-CSV file), CHECK-1 (`--chart`), CHECK-3 (`chart` line).
