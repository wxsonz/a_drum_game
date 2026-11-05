# G-006 Our own chart format (.tkc), one file per difficulty

- Date: 2026-11-05
- Status: accepted (the human, 2026-11-05)

## Decision
- `game/CHART_FORMAT.md` defines `.tkc`: one difficulty per file, exact
  musical positions (`BAR:BEAT+NUM/DEN`), a sample-exact offset, sparse
  notes, inline roll ends and balloon counts, sections and linked patterns,
  strict UTF-8 with a magic first line, metadata and an audio SHA-256
  inside. The file name never matters.
- The core reads it: `core/chart` parses `chart.tkc` as well as
  `chart.tja` (one of the two is passed to `core_init`; G-004 unchanged
  otherwise). A `.tkc` gives one course, named by its `kind`. The state
  (`chart.*` in game/FIELDS.md) is the same for both formats.
- The engine side finds charts by their first line, reads their metadata,
  checks the audio hash, and lists every chart of a song folder as a
  difficulty of that song. The bridge and `tools/run` pass a `.tkc` as
  `chart.tkc`.
- The chart maker writes `.tkc`; it exports TJA and osu! `.osu`/`.osz`, and
  imports TJA and `.osz` (osu! maps play in the game through it).

## Why
TJA has five unnamed slots per file, padded grids, cumulative timing and a
separate balloon list; `.osu` has millisecond times and encodes taiko notes
through osu!'s standard objects. The maker needs an exact source anyway;
making it the playable file removes a second project format.

## Rules affected
DATA-9 (a second non-CSV data file), CHECK-1/CHECK-3 (`--chart` takes a
`.tkc`), G-004 (the chart file may be `chart.tkc`).
