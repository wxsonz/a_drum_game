# MIGRATION.md: converting this project (rules/15_convert.md)

> Status: **finished** (2026-11-04: every row is done or kept, CONVERT-10)
> Kept by the architect, then the manager. Every old part has one row.

## The project before (CONVERT-2)
A Godot 4.7 taiko practice player, ~11,000 lines of GDScript in
`scripts/` and no other code. It ports the web player in `../taiko_sim`.
It reads songs from `../taiko_library/` (TJA charts + audio) and the
catalog `../taiko_sim/catalog.json`, plus `covers/`, `sounds/argon/` and
`data/ratings.json`, all outside git. `player.gd` holds the play rules and
the drawing together. `tja.gd` parses charts for both the run and the
browser. `song_clock.gd` times keys to about 1 ms. The analysis behind
the run page, progress and diagnose screens is in `history.gd`,
`diagnosis.gd`, `rating.gd`, `song_search.gd` and `note_log.gd`. Its own
tests are `tests/*.gd`, run headless. Three of them check themselves and
must keep passing (`make old-tests`: diagnosis, history, search). The rest
print numbers for a person to read (hands, slip, library, parse_all, ...).
Several need the real library.

## Map (CONVERT-3)

| Old part | What it does | Goes to | Pin tests | Status |
|---|---|---|---|---|
| `scripts/tja.gd` `parse`, `_build`, `read_file` | reads a TJA chart for a run | `core/chart/` | `tests/game/pin_chart_*` (+ the library check, below) | done |
| `scripts/tja.gd` `path`, `assign_hands` | the branch route and the hands | `core/route/` | `tests/game/pin_run_*` | done |
| `scripts/player.gd` `setup`, `start`, `chart_now`, end in `_process`, Esc | course, span, song time, end | `core/run/` | `tests/game/pin_run_*` | done |
| `scripts/player.gd` `_lay_notes`, `_hand_of`, the flip in `_judge` | the notes in play, hand labels | `core/route/` | `tests/game/pin_run_*` | done |
| `scripts/player.gd` `if autoplay:` in `_process` | autoplay | `core/autoplay/` | `tests/game/pin_run_auto_*` | done |
| `scripts/player.gd` `_hit`, `_advance`, misses in `_process` | judging | `core/judge/` | `tests/game/pin_run_*` | done |
| `scripts/player.gd` `_decide` | branch choice | `core/branch/` | `tests/game/pin_run_branch_*` | done |
| `scripts/player.gd` `_judge` stats, `summary`, numbers in `_finish` | combo, gauge, score, slips, timing | `core/score/` | `tests/game/pin_run_*` | done |
| `scripts/player.gd` `_branch_at`, what `_draw_all` reads, the record in `_finish` | what the screen and the record get | `core/view/` | `tests/game/pin_run_*` | done |
| `scripts/player.gd` drawing, sounds, key reading, debug report | the play screen | engine side, stays; switched to `TaikoCore` | `tests/bridge_test.gd`, `tests/switch_test.gd` | done |
| `scripts/hud.gd` `prepare` (density) | the song bar's density | `core/view/` | `tests/game/pin_run_*` | done |
| `scripts/hud.gd` the rest | drawing around the lane | engine side, stays | - | kept: drawing |
| `scripts/history.gd` `timing_hist` | the run's histogram | `core/score/` | `tests/game/pin_run_*` | done |
| `scripts/history.gd` the rest | saved runs, progress numbers | engine side, stays | `tests/history_test.gd` | kept: G-002 |
| `scripts/note_log.gd` `rows_from` | per-note rows of a run | `core/view/` (`result.rows`) | `tests/game/pin_run_*` | done |
| `scripts/note_log.gd` the rest | note log files, report import | engine side, stays | `tests/diagnosis_test.gd` | kept: G-002 |
| `scripts/song_clock.gd` | the song clock | engine side, stays | - | kept: engine-owned clock, G-001 |
| `scripts/diagnosis.gd` | what's going wrong | engine side, stays | `tests/diagnosis_test.gd` | kept: G-002 |
| `scripts/rating.gd`, `rating_table.gd` | our difficulty rating | engine side, stays | `tests/rating_test.gd` | kept: G-002 |
| `scripts/song_search.gd` | the browser's search | engine side, stays | `tests/search_test.gd` | kept: G-002 |
| `scripts/library.gd` | entries for new songs | engine side, stays | `tests/library_test.gd` | kept: G-002 |
| `scripts/main.gd` | screens, command line, hot reload | engine side, stays | - | kept: UI |
| `scripts/browser.gd` | the song browser | engine side, stays | - | kept: UI (G-002) |
| `scripts/run_page.gd`, `spots.gd` | the run page | engine side, stays | - | kept: UI (G-002) |
| `scripts/diagnose_page.gd` | the diagnose page | engine side, stays | - | kept: UI (G-002) |
| `scripts/settings.gd`, `settings_page.gd` | settings, the settings screen | engine side, stays | - | kept: UI |
| `scripts/calibrate.gd` | calibration taps | engine side, stays | - | kept: measures engine latency (G-001) |
| `scripts/skin.gd`, `skin_page.gd`, `argon.gd`, `look.gd` | skins and the lane's look | engine side, stays | `tests/box_test.gd`, `mix_test.gd` | kept: drawing, sound |
| `scripts/ui.gd`, `palette.gd`, `fader.gd`, `transition.gd`, `sounds.gd`, `stats.gd`, `debug_report.gd` | drawing kit, colours, swipes, sounds, overlays, reports | engine side, stays | - | kept: engine side |
| `main.tscn`, `project.godot`, `play.sh` | the project | stays at the root | - | kept: G-003 (physics ticks set to 250 at the switch, 1000 after it: G-005) |
| `tests/*.gd`, `tests/*.tscn`, `tests/parse_all.*` | the old tests | stay | `make old-tests` | kept: old tests (CONVERT-1); `slip_test.gd` retired at cleanup-01 (it drove the deleted rules; covered by score B3/B4, route B1/B7, `pin_run_slips`) |
| `tools/rate_all.gd`, `rate_dump.gd`, `rating_calibrate.py` | rating tools | stay | - | kept: G-002 |
| `tools/covers.py`, `tools/vkey/`, `tools/vtest.sh` | cover finder, virtual keyboard tests | stay | - | kept: tools, not the game (CONVERT-9, G-002) |

Status: `todo` → `pinned` → `ported` → `switched` → `done`, or `kept`
(it stays as it is: say why).

## How the pins are made (CONVERT-5)
- QA writes two harnesses over the **old** code, `tests/pin/old_chart.gd`
  (`Tja.parse` → dump lines named as in FIELDS.md) and `tests/pin/old_run.gd`
  (a replay fed into the old `Player`, its numbers → dump lines). Each
  `tests/game/pin_*/expected.dump` is their output. `tools/check/game_tests`
  compares the core's dump with `tools/pin_diff`.
- Pin charts are small files made for the test (LAYOUT-12). Before the
  switch, the manager also runs the library check once by hand: every chart
  in `../taiko_library/` through both parsers (`old_chart.gd` and
  `tools/run --dump-at 0`), compared by `tools/pin_diff`.

## The switch (CONVERT-7)
Once every core row is `ported`: the bridge (`engine/godot/`), then
`player.gd` calls `TaikoCore` for the run instead of its own rules. Physics
ticks go to 250. The pins, `make old-tests`, and a headless autoplay run go
through the new path. Then the old rule code leaves `player.gd`.

## Bugs found while porting (CONVERT-6)
1. Autoplay mashed every balloon on screen every 70 ms of wall time. The
   core mashes the first one, in song seconds / speed (autoplay/CONTRACT.md).
   Autoplay runs aren't saved, so no score changes.
2. Old autoplay could loop forever on a hit note inside a roll's span (the
   roll took every hit, so the cursor never moved). The core's autoplay
   moves on. Seen in no chart.
3. The old note sort (`sort_custom`) isn't stable, so notes with the same
   time could swap. The core keeps chart order on ties (route B4).
4. Kept different on purpose (chart-01 QA): the old parser crashed on a
   line that is only `#` and stopped reading at a NUL byte (both: no
   course, the song refused). The core skips the `#` line and reads past a
   NUL. Godot's `to_upper` maps `ſ` to `S`; the core only maps ASCII.
   A `#BRANCHSTART` x/y piece with spaces and over 63 bytes is cut (the
   old parser read it whole).
5. Numbers: `lib_num_parse_float` is correctly rounded; Godot's isn't
   always: at the extremes (below DBL_MIN, `1e-307`, 200-digit mantissas),
   and 1 ulp off on some 16-17 digit numbers. The library check
   (library-01: 2459 of 2476 charts identical) found the second only in
   `#SCROLL` values of 17 charts: scroll is drawing only (note spacing),
   never judging or score, so the difference can't be seen. A pin can't show doubles that are exactly
   a float32 (`old_chart.gd` prints them in float32's short form).
