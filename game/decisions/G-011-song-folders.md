# G-011 Songs come from any folders; the game builds its own catalog

- Date: 2026-12-01
- Status: accepted (the human, 2026-12-01)

## Decision
- The songs are in a list of folders (Settings > Songs, or a folder dropped
  on the window; `--library PATH` for one run). Each holds one folder per
  song. Empty list = the old place (`library/` or `../taiko_library`), so
  nothing changes for an existing setup. The first folder gets the chart
  maker's new songs.
- A song is still known by its folder name (history, notes, known songs).
  A name in two folders is the first folder's. `Settings.song_path(rel)`
  turns a library-relative path into a full one, whichever folder holds it.
- The game builds its own song list (`scripts/catalog.gd`, entries from
  `Library.entry_for`) and keeps it in `<game dir>/cache/catalog.json`
  (the project folder from source, the executable's folder exported). Each
  start stamps every song folder (its files' names and times) and parses
  only new or changed ones, a batch at a time on every core but one.
  `../taiko_sim/catalog.json` is no longer read (`tests/library_test`
  still compares with it when it is there).
- No songs at all: a "No songs yet" screen with ADD SONG FOLDER.

## Why
The game only ran next to `../taiko_library` and `../taiko_sim`, so
nobody else could run a clone. Measured on the 2,476-folder library:
parsing everything takes ~137 s on one core, 44 s on the worker pool (a
first start; the list fills as it goes); stamping every folder ~130 ms, a
warm start reads the cache in ~250 ms. The built list matches the old
catalog for every song that can be played; it drops the 6 whose audio is
missing (the old one listed them, they never played) and one folder that
is gone. `meta.json` fields set to null now fall back like missing ones
(7 subtitles showed `<null>`).

Given up: two song folders with the same name can't both be listed.

## Rules affected
None. `docs/GUIDE.md` (Songs).
