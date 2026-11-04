# G-002 Screens and analysis stay in GDScript for now

- Date: 2026-11-04
- Status: proposed (the human chose "play rules now")

## Decision
The first conversion moves only **the run** into the core: the chart parser
and the play rules. These stay engine-side GDScript, marked `kept` in
`game/MIGRATION.md` until we decide on them again:
- analysis over saved files: `history.gd`, `diagnosis.gd`, `rating.gd`,
  `rating_table.gd`, `note_log.gd`, `song_search.gd`, `library.gd`, and the
  GDScript `tja.gd` the browser and rating still use
- the tools over the library: `tools/rate_all.gd`, `tools/rate_dump.gd`,
  `tools/rating_calibrate.py`, `tools/covers.py`, `tools/vkey/`,
  `tools/vtest.sh`

## Why
They aren't real-time and don't change a run. They read files the run
writes (`history.jsonl`, `user://notes/`) and the song library. CONVERT-9
lets parts that don't fit stay as they are, by decision. Porting them now
would make the first conversion several times bigger.

Given up, for now: ENGINE-9 (the engine side never computes game numbers
for the UI) for those screens. Two TJA parsers exist until the browser's
uses move too. The C one is pinned to the GDScript one (`game/MIGRATION.md`).

## Rules affected
ENGINE-9 and ENGINE-10 (GDScript for UI only) don't apply to the files
listed above until this is replaced.
