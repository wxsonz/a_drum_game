# GAME.md: Taiko Practice

> The first thing a reader (human or LLM) learns about the game. Being
> converted from a GDScript-only Godot project: see `game/MIGRATION.md`.

## What it is
A practice player for taiko drum charts (TJA files, the community format),
built to train timing and hand alternation, not to copy any arcade game.
You pick a song and a course from a library of ~2500 songs, optionally a
range of measures and a slower speed, and play it on four keys (two don,
two ka; the left pair is the left hand). Each hit is judged GOOD / OK / BAD
against a ~1 ms-accurate song clock. Every run is saved, and the run page,
progress charts and the diagnose page show where you miss and why (wrong
colour, same-hand slips, too early or late, which patterns at which speed).
The player's minute: play a passage, read what went wrong, play it again.

## Engine
- Engine: Godot 4.7 (the project at the repo root, G-003; the bridge in
  `engine/godot/`)
- UPS: 1000 (see `TICK.md`, G-005); song time comes from the engine's clock (G-001)
- Layout changes from `rules/02_layout.md`: G-003 (project at the root)

## Content outside git (LAYOUT-12)
- `../taiko_library/`: the songs (one folder per song: `.tja` + audio),
  gathered by the human. `../taiko_sim/catalog.json` lists them
  (`taiko_sim/tools/catalog.js`).
- `covers/`: song covers, found with `tools/covers.py` (docs:
  `docs/covers.md`, `docs/covers_verify.md`).
- `sounds/argon/`: hit sounds from osu!'s argon skin (`docs/sounds_credits.md`).
- `data/ratings.json`: made by `tools/rate_all.gd`.
- `skins/`: osu!taiko skins the player adds.
- `reports/`, `logs/`: written by the game.

## Build
```sh
make                    # build/libcore.a + tools/run, tools/test_system, tools/pin_diff
make bridge             # the GDExtension bridge, linked to libcore.a
```

## Run
```sh
./play.sh                                   # the game (song browser)
./play.sh --song 71 --course Oni --from 40 --to 55 --speed 0.8
# headless, one run from a replay the game logged
tools/run --data data --replay logs/replay-20261104-120000.txt --ticks 30000 --dump-at 30000 --dump-fields score.
```

## Checks
Every command here must pass before a change is committed (CHECK-7).
```sh
make check              # build + tools/check/all + system tests + game tests + old tests
```

## Systems (in tick order)
| System | Job |
|---|---|
| input | turns the inbox into this tick's start, stop, song time and hits |
| run | starts the run, keeps its song time, and ends it |
| route | lays the notes in play and gives each hit note its hand |
| autoplay | hits every note on time when autoplay is on |
| judge | grades each hit note and counts roll and balloon hits |
| branch | decides which branch each branch group plays |
| score | turns judgements into the run's numbers |
| view | builds everything the engine reads |

`data` (the CSV tables) and `chart` (`chart.tja`, G-004) load at init and
have no update function.

## Engine-side scripts (ENGINE-10)
| Script | What it does |
|---|---|
| `scripts/main.gd` | the screens and how they switch; command line; library hot reload |
| `scripts/player.gd` | the play screen: lane, notes, drum, sounds; sends inputs to TaikoCore and draws its view (its old rule functions are dead code until cleanup-01) |
| `scripts/hud.gd` | the play screen around the lane: header, score, gauge, timing bar, song bar |
| `scripts/song_clock.gd` | the song clock: maps the µs timer to the audio being heard (G-001) |
| `scripts/tja.gd` | the GDScript TJA reader, kept for the browser and rating (G-002) |
| `scripts/browser.gd` | the song browser |
| `scripts/song_search.gd` | the browser's search (G-002) |
| `scripts/library.gd` | browser entries for songs not in the catalog yet (G-002) |
| `scripts/rating.gd`, `rating_table.gd` | our difficulty rating (G-002) |
| `scripts/run_page.gd` | the run page: one run and your progress |
| `scripts/spots.gd` | "where you miss", on the run page |
| `scripts/history.gd` | the saved runs and the numbers drawn from them (G-002) |
| `scripts/note_log.gd` | the per-note log of each run (G-002) |
| `scripts/diagnosis.gd` | what is really going wrong, from the note logs (G-002) |
| `scripts/diagnose_page.gd` | the diagnose page |
| `scripts/settings.gd` | settings file, audio buses, frame pacing (autoload) |
| `scripts/settings_page.gd` | the settings screen |
| `scripts/calibrate.gd` | calibration: tap along to clicks, measure the offset |
| `scripts/skin.gd`, `skin_page.gd`, `argon.gd`, `look.gd` | the lane's look and sounds, skins |
| `scripts/ui.gd`, `palette.gd`, `fader.gd`, `transition.gd` | drawing kit, colours, crossfades, page swipes |
| `scripts/sounds.gd` | generated drum and click sounds |
| `scripts/stats.gd` | the F3 frame stats overlay |
| `scripts/debug_report.gd` | per-run stutter report in `reports/` |
| `scripts/maker/` | the chart maker (G-006, G-007). Model: TkcDoc/TkcRead/TkcWrite (exact, canonical), TkcNum (shortest exact decimals, correctly rounded reads), TkcEdit (undo/redo, blueprint, timing and bar commands), TkcBlock, TkbDoc/TkbFile (global blueprints), converters (tja/osu/osz both ways). Screen: maker_screen + maker_top/maker_modes (four modes TIMING/NOTES/SECTIONS/BLUEPRINT, F1-F4), canvas of 8-bar full-width rows, side panels, strip, preview drawer, BLUEPRINT page (maker_bp_page), SECTIONS bar blocks (maker_sections), TIMING waveform/helpers (maker_wave, maker_snap, maker_drift, maker_suggest, maker_click) on TaikoAudio |
