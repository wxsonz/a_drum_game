# A Drum Game: the full guide

A drum rhythm practice game (Godot 4): the practice player (replacing the web player in `../taiko_sim`, which
keeps working until this catches up).

## Songs
Bring your own: any folder that holds one folder per song, each with a `.tja` chart and its
audio (`.ogg` / `.mp3`), or `.tkc` charts (game/CHART_FORMAT.md). Add it on the "No songs yet"
screen, in Settings (F4) > Songs (any number of folders), or drop it on the window;
`./play.sh --library PATH` uses one folder for that run. Without a folder set, the game
looks in `library/` here, then `../taiko_library`.

The game builds its own song list (G-011) and keeps it in `cache/catalog.json`: the first
start reads every chart (about 45 s for 2,500 songs, the list fills as it goes), later starts
only new or changed songs. Your runs are kept by song folder name, so moving a folder keeps them.

## Run
```
./play.sh                 # song browser
./play.sh --calibrate     # straight to calibration
./play.sh --song 71 --course Oni --from 40 --to 55 --speed 0.8
```
Needs Godot 4.7 (`godot` on PATH). Settings are saved in
`~/.local/share/a_drum_game/settings.cfg` (the first start copies them over from
`~/.local/share/godot/app_userdata/Taiko Practice/`, the game's old name; that folder is left as it was).

## Keys
- Browser: D K / ↑↓ move (hold to scroll), PgUp PgDn jump, F J / Enter play, ←→ course,
  `/` search, 1–9 0 toggle star filters, C category, P only songs in practice, Tab sort,
  Backspace clear filters, H progress, G diagnose, F1 all keys, F2 calibrate, F4 settings.
  Colour theme (also in F4): Night purple, Ocean, Sakura, Forest, Ember, Mono, or Custom:
  pick a background and an accent and every other shade is worked out from them (themes stay
  dark so text reads; note, star, density and judgement colours never change).
  Mouse: wheel or touchpad scrolls the songs, click a row to select it and again to play,
  click a difficulty (Easy … Ura) to switch, click Your runs for progress, click Play.
- Playing: four drum keys (`D F J K` = ka don don ka by default; F4 -> Keys), Esc stop (results), Space or ` (the key left of 1) restart, F3 timing overlay,
  F9 mark a stutter in the debug report.
- Run page (after a run, or H in the song list): ← → run, 1-5 measure, Tab scope, W runs shown, P / L filters, G map counts, D diagnose, Space or ` play again, C copy the log row (paste into the chart's `progress.md`), Esc back.

## New songs (hot reload)
The game watches the song folders every 3 s. A new song folder is parsed in the background
(`scripts/catalog.gd`; `tests/catalog_test.tscn`, and `tests/library_test.tscn` against the
web player's catalog when it is there) and
added to the browser, with a notice at the top right that stays until clicked; clicking it
shows the song (clearing filters that hide it). Songs added while the game was closed are
announced at the next start (`user://known_songs.json` remembers what was announced; the
first launch counts the whole library as known). Removed folders leave the list; new or
changed covers show up too.

## Browser
The look: angular glass plates (a corner cut off, hairline borders), tracked small capitals for
labels, a techy numeric face for numbers (Chakra Petch if installed), and the selected song's
cover filling the screen, blurred, crossfading from song to song; its colour is sampled and
tints the glows and accents. Colour themes (F4) still apply.
- **Wheel** (left): the list curves toward the stage; the selected song opens into a card with its
  cover, level, notes / BPM / length and your clear lamp. Other rows show a thumbnail, title,
  level and our rating. A thin marker at the left edge shows where you are in the list.
  Resting on a song plays its preview (decoded in the background; the last few stay loaded).
- **Stage** (right): the cover with viewfinder corners; title, official ★ and our rating, and a
  radar of the six rating factors (speed, stamina, rhythm, colour, reading, special); the
  **difficulty ladder**, all five courses side by side with their own level, rating and density
  sparkline (click one, or ←→). Changing course or song **morphs** the stage instead of redrawing it: the numbers, the rating, the radar, the density bar and the ladder's cells ease from one chart to the next, the cover, title and Your runs card crossfade, and the ladder's highlight slides, so two charts are easy to compare by eye (the entrance animation plays only when the list first appears); note density as a bar coloured by notes a second (brighter
  as the preview plays); the numbers; **Your runs** (clear lamp, best score, best GOOD %, a sparkline of
  recent runs; click it or press H for the progress screen); Play and the practice speed.
- **Search** (`/`, `scripts/song_search.gd`): words in any order, case and accents ignored (`pokemon`
  finds Pokémon). Results are grouped by where they matched, each group with a header in the
  wheel and a chip with its count above it: **Title**, **Artist** (one group per name; `Azu♪ & Masahiro
  Aoki` counts for both), **Series** (the anime or game after the `/` in the subtitle), **Category**,
  or **Combined** (`azu dragon`: one word in the artist, one in the title). Best matches first: the
  name that *is* the query, then one that starts with it, then a word starting with it, then the
  query inside a word. The matched text is highlighted, a song is listed once, and typing jumps to
  the first result. PgUp / PgDn (or a click on a chip) jump between groups. With no match at all,
  a **Close matches** group tolerates typos (the letters in order). Test:
  `godot --headless --path . --audio-driver Dummy --script res://tests/search_test.gd`.
- **Buttons, not a wall of keys.** The filter row under the search box is clickable: course, stars (pick any
  number of levels), category and sort each open a menu; the flag is "in practice"; the × clears everything.
  Top right: Progress, Diagnose, Skins, Calibrate, Settings and `?`, which lists all the keys (or F1). Every key
  still works, and hovering a button shows what it does and its key. Also clickable: the density bar (the
  preview jumps there), − and + on the practice speed (click the number to reset), and the scroll
  marker at the left edge (drag it to run through the list). Hover the radar for the factor names.
- **Clear lamps** (a bar on the song's row and the card, named on the Your runs card), from
  whole-song runs at normal speed (`History.chart_stats`): ALL GOOD (no OK, no BAD), FULL COMBO
  (no BAD), CLEARED, NOT CLEARED; PRACTICED when only partial runs or ones left early exist.
Gold dots = songs in `taiko_coach/charts/`.
A preview starts at the song's DEMOSTART, kept inside the audio: four songs have a negative one (Hololive Ondo's is
-0.287 s) and the vorbis decoder fails on every mix when asked to play from before 0.
Covers: `covers/<song folder>/cover.jpg` (with its `source.md`; see `covers/README.md`); songs
without one get their star colour and the title's first letter.
Code: `scripts/browser.gd` (the screen), `scripts/ui.gd` (typefaces, plates, glows, keycaps, radar,
sparklines: the drawing kit, free to use from other screens).

## Play screen, results, settings
The same look as the browser: the song's cover blurred behind everything, glass plates, tracked
capitals, the numeric face.
- **Play** (`scripts/hud.gd`; the lane, notes, drum and skins are still `player.gd`): cover, title and
  tags (course, practice speed, measure range, autoplay); the score top right with your best on
  the chart (and NEW BEST once you pass it); a 50-segment gauge with the clear line marked; and
  under the lane a panel with accuracy and the GOOD / OK / BAD counts, a **FAST / SLOW timing bar**
  (your last hits as ticks, fading, with the average of the recent ones marked) and a **song
  bar** along the bottom edge, out of the way (its density, the playhead, and every miss and same-hand slip so far ticked under it).
  The built-in lane and left panel are translucent glass (`look.gd`); installed skins draw their
  own lane as before.
- **Results**: there is no separate screen any more; a run ends on the **run page** (below), with that run selected.
- **Settings** (F4, `scripts/settings_page.gd`): a full screen in the browser's language, not a drawer: a
  wheel of seven categories on the left, each with a live summary (Practice, Timing, Sound, Look, Skin,
  Play screen, Display), and one glass plate on the right holding only that category's settings, drawn
  with the game's own sliders, switches and steppers. Timing has a **moving preview lane** at the
  current scroll speed; Sound plays a test hit when you change a volume (and the song preview keeps
  playing behind, so you can set the song volume by ear); Look has **theme swatches** and, for Custom,
  hue / strength sliders with colour gradients. Everything saves as you change it.
  Keys: ↑↓ row · ←→ change (Shift = coarse) · Enter / Space switch or press · Tab / Shift+Tab, PgUp / PgDn
  or 1-7 category · Esc or F4 back. The mouse works too: click, drag the sliders, wheel to scroll.
Not restyled yet: calibration, the skin page.

Finding covers: `tools/covers.py` looks up candidates for a reviewer, a person or a small
model, to accept or reject one song at a time; nothing is saved until accepted. Anime art
comes first so a song's anime shows at a glance: anime-edition jackets of the song's
releases, then the anime's poster from AniList (series taken from the subtitle), then the
regular release covers (iTunes Japan, VocaDB, Deezer). NAMCO Original songs get the
Taiko no Tatsujin soundtrack they're on instead (earliest first, pre-indexed in
`covers/taiko_soundtracks.json`), and nothing else unless it's by the song's own artist. Rules
for the reviewer: `covers/VERIFY.md`.
```
python3 tools/covers.py search --cat Anime     # candidates for every Anime song (fast parallel search)
python3 tools/covers.py next --thumbs          # next song to review, with preview images
python3 tools/covers.py accept 'Song' 2 --note "why"   /   reject 'Song' --reason "why"
python3 tools/covers.py status
```
Search and review can run at the same time; review state is `covers/review.json`.

## Timing (why this is a game now)
- Each key press is timed by when it went down, not by when Godot hands it over (once per loop,
  so after the frame being drawn: median 0.9 ms late, up to 5-8 ms). A thread in the bridge
  (`TaikoKeys`, G-008) listens on Godot's Wayland connection: measured within ±0.5 ms. Off
  Wayland, or with `--no-key-thread`, it is the moment the key reaches `_input`.
- `SongClock` turns that time into "what you were hearing": a smooth clock on the same
  microsecond timer, kept in line with the mixer (playback position + time since last mix −
  the sound delay). It lines up once during the lead-in, then only ever runs up to 0.5%
  faster/slower to stay in line (the line-up itself eases in at up to 10%); single bad
  mixer readings are ignored. (Following the
  mixer directly made the notes stutter, and Godot's reported output latency for
  PulseAudio/PipeWire swung 0–670 ms, so the buffer size is used instead.) Measured: no
  steps after the lead-in, clock within ±5 ms of the mixer.
- Audio: 48 kHz (the sound card's own rate) and a 5 ms buffer setting
  (`audio/driver/output_latency`) → 256 frames ≈ 5 ms. Smaller gains nothing. Sound then still goes
  through the driver's queue, PipeWire and the sound card: the Audio delay setting (F4, 32 ms, as
  measured on the laptop output). `SongClock` adds both, so the notes meet the music as heard;
  before, they ran 55 ms ahead of it. Other outputs (Bluetooth) need their own value.
- The drum and skin sounds have their own PipeWire output (`TaikoDrum`, `scripts/hit_sounds.gd`,
  G-010), and the key thread starts a drum key's sound itself: heard 4-5 ms after the key goes down
  (~35 ms through Godot, which is the fallback and `--no-drum-out`).
- Calibrate measures what's left (your own feel, the sound hardware). Results show your
  average early/late in ms and the spread, so you can see your timing directly.
- F3 shows fps, the audio buffer, and the clock-vs-mixer difference while playing.
- Display: native Wayland, vsync off, capped at 1000 fps (a key is read within 1 ms; the
  compositor shows whole frames only, so no tearing). Through X11/XWayland it can judder.
- EasyEffects (or any PipeWire effects chain) adds its own sound delay; bypass it to play.

## The run page (results and progress, one page)
Every finished run is saved (also ones left early with Esc, once 10 notes were judged) to
`~/.local/share/a_drum_game/history.jsonl`, one JSON line per run: song,
course, speed and measure range, GOOD/OK/BAD, score, gauge, longest combo, alternation slips, hit
timing (mean, spread and a histogram), the counts per measure and the branches taken. Plain text,
so it can be read or backed up as is.

When a run ends you land on the **run page** with that run selected; **H** in the song list opens it
on a song's latest run. One page, two halves, and one run in view at a time:
- **Left: this run.** Cover and title, the clear lamp (ALL GOOD / FULL COMBO / CLEARED / NOT CLEARED /
  LEFT EARLY), the score counting up and how it compares with your best on that chart (same course,
  range and speed), an accuracy ring with the counts, a **timing histogram** (early to late, your
  average marked), alternation (slips, max combo, drumroll, gauge, branches) and a **miss map** of the
  run measure by measure with its worst measures tagged. Runs saved before per-hit times were
  recorded show their average and spread instead of the histogram.
- **Right: your progress.** Five tiles (score · accuracy · alternation · timing · longest combo): the
  latest value, whether the last 5 runs are better or worse than the 5 before, and a sparkline; click
  one (or 1-5) to chart it large, a dot per run and a line for the 5-run average (timing is one
  chart: a dot where your hits land, a bar for how wide they spread). Under it **where you miss**:
  the song from start to end, brighter = worse, one heat row over the shown runs and a grid with a row
  per run (oldest on top) so a trouble spot that fades shows as a patch going dark; your rate in
  the start / middle / end third (do you fade late?) and the worst spots, each marked improving /
  worse / steady (newer half of the runs against the older, only when the change is bigger than
  chance). Missed / Not GOOD / Slips (or G) picks what is counted.
- **Linked.** The selected run is marked in the chart and its row lit in the miss map. ← → (Shift: 5 at
  a time), a click on a dot or on a row, moves to another run and the left half follows.
- **The song plays on.** A run that plays to its end doesn't cut the music: the page opens and the song carries on from
  where it was, to its own end, and then stays silent (it never loops). Leaving the page fades it out; leaving a run
  early with Esc stops it at once.
- Controls: Tab scope (this chart / all songs) · W how many runs · P practice runs · L left-early
  runs · Space or ` play it again · C copy the log row · Esc back. Everything is clickable too.
Code: `scripts/run_page.gd` (the page), `scripts/spots.gd` (the miss map), `scripts/history.gd` (the
file, numbers per run), `scripts/fader.gd` (crossfades). Tests:
`godot --headless --path . --audio-driver Dummy --script res://tests/history_test.gd`;
`./play.sh --progress [--song ID --course NAME]` opens the page directly (`--autoplay` runs
are shown, marked NOT SAVED, and never saved).

## Keys and layouts
F4 -> Keys. Six layouts, the colour of each key left to right: kddk (the default), dkkd, kdkd, dkdk, kkdd, ddkk,
and any four keys of your own (click one, press its new key; a key already in use swaps places). The first
two keys count as the left hand, the last two as the right. **Each layout has its own scores**: best scores,
clear lamps, the new-best check, the progress page and the diagnose page only look at runs on that layout
(`layout` in the history; older runs count as kddk). On those two pages the KEYS button (or Y) looks at another
layout's runs without changing yours. On kkdd and ddkk each colour has its own hand, so the colour decides the
hand: hand labels and same-hand slips are off, alternation isn't scored, and the diagnose page words itself
accordingly. Test option: `--layout NAME` for one run.

## Transitions
Song list -> play -> run page: a swipe from A straight to B (`scripts/transition.gd`). One big diagonal stripe wipes the old
page away from right to left, leaving a black band, a white band and comic-panel dots in the song cover's colours (each colour as common as it is in the cover), and the new page is already there underneath. It eases out
(quick, then slowing) and takes 0.3 s by default. No page in between: the song loads on a worker while the list stays alive, and keys go
straight through. A run started this way gets the swipe's length more lead-in so the count-in is whole; restarting mid-run is instant.
Esc on the run page swipes back to the list. The run page ignores keys for its first 0.6 s, so a stray drum hit as the song
ends can't press D (diagnose) or anything else. `--no-swipe` cuts instead. Settings > Display > Page swipe sets how long it takes (0 = cut), default 300 ms.

## The diagnose page
**G** in the song list, or **D** on the run page (which opens that run). It answers "what is the real
problem?", from runs recorded note by note in `user://notes/` (one small file per run, read only here).
Runs from before this existed are imported once from their debug reports, rebuilt from the key presses
and only kept if the counts match the report and the run is in your history.
- **Left**: how many misses, first misses against knock-ons, what the first misses were (no key, wrong
  colour with the right or the wrong hand, too early, too late), then **what to work on**: ranked
  findings in plain language, with the numbers and a drill.
- **Patterns**: bursts (notes at one spacing; `d.KKd.K` holds the burst `KKd`), long streams through
  4-note windows. Wrong % against what you'd miss at the same speed, extra misses, how sure the numbers
  are, which note of the pattern, which starting hand, and a place to practise.
- **Misses**: every first miss in a run: the notes around it to scale, the hand used, the colour pressed,
  and what happened in words. PgUp / PgDn change run.
- **Speed**: how often notes go wrong and how spread your timing is at each speed.
- **Hands**: each of the four fingers, colour changes, where in a burst, how deep into one, slips.
Keys: ← → finding · ↑↓ row · 1-4 view · Tab this run / chart / all songs · W runs · G misses / not GOOD ·
Space practise that spot · Esc back.

How it stays honest (`scripts/diagnosis.gd`): a note within 2 of a miss is a knock-on and isn't blamed on
its pattern. Patterns are compared with your own rate at the same speed, so fast isn't mistaken for
hard, and ranked by misses beyond that. Findings must beat chance, counted per burst since one bad
burst is several notes. A speed wall must hold at every faster speed. With too little data it says so.
Test: `godot --headless --path . --audio-driver Dummy --script res://tests/diagnosis_test.gd`;
`./play.sh --diagnose [--song ID --course NAME]` opens the page directly.

## Debug reports
Every run writes `reports/<time>-<song>.txt` (summary) and `.csv` (one row per frame); the
newest 20 are kept, and the results screen shows the name. **Press F9 the moment you see a
stutter**: the summary then looks at the 1.5 s before each mark. It covers:
- system: display driver, renderer and GPU, vsync, frame cap, screen refresh, audio driver
  and buffer, CPU;
- frames: interval percentiles, frames over 8/12/16.7/33 ms, and for each slow frame where
  the time went: our update, our drawing (by part), GPU, or "elsewhere" (engine, driver,
  compositor, or the system pausing the game);
- note motion: any frame where the notes jumped against real time (clock corrections);
- the song clock: its line-up, any stall jumps, readings ignored as glitches;
- events (branch choices, slow frames) and every key with its judgement and ms.

## Skins
Picked in the song list: Built-in, **osu! argon (lazer)** (Argon Pro looks the same; drawn in
`scripts/argon.gd` from osu!'s source, its hit sounds in `sounds/argon/`, CC BY-NC 4.0), or
any osu!taiko skin: `.osk`/`.zip` or a folder in `skins/` or `../taiko_sim/skins/`, or
"Load skin file…/folder…". As in the web player: only the folder with `skin.ini` is read,
images are fitted by their visible size to the Taiko layout, drum halves use osu!'s legacy
offsets, no judgement sprites, and the skin's sounds are used (don/ka, big notes, combo
break, combo milestones).

## Hands (R/L)
Full alternate, R L R L, in stretches. The first note, the first after a drumroll or balloon,
and the first after 1.5 s of real time without notes are **free**: labelled "R/L", either hand
is fine and never a slip. Whichever hand you use there, the stretch's labels follow it; they
also re-anchor after a slip, so they always match how you're playing. A slip is still the
same hand twice inside a stretch. (`taiko_coach/tools/tja.py` and the web sim still show the
plain R L R L.) Tests: `godot --headless --path . --audio-driver Dummy res://tests/slip_test.tscn`.

## Balloons
As in Taiko: at the judge mark a balloon stops and shows the don hits it still needs (ka
doesn't count), swelling and bouncing with each hit while a ring counts down its time; at
its count it bursts and is gone, and if time runs out it shrinks away.

## Hit effects
Hit notes jump off the judge mark and arc to the right end of the gauge, which flashes as
they land (drumroll hits launch small ones), as in Taiko. GOOD/OK also ring at the judge
mark (Argon has its own burst and GREAT/OK/MISS text instead).

## Status
Done: song browser, player (judging, gauge, score, branches, strict alternation,
rolls/balloons, hit flight), calibration, volumes, measure-range practice and speed, skins.
Next: LAN multiplayer.

## Layout
- `scripts/tja.gd` chart reader (port of `taiko_sim/src/tja.js`; `tests/parse_all.*`
  compare both over the whole library)
- `scripts/song_clock.gd` key-time → heard-time clock
- `scripts/player.gd` lane, judging, results · `scripts/calibrate.gd` · `scripts/sounds.gd`
- `scripts/debug_report.gd` per-run debug reports
- `scripts/skin.gd` (`TaikoSkin`) skin loading and drawing · `scripts/argon.gd` the argon look
- `scripts/palette.gd` colour themes (autoload `Palette`) · `scripts/library.gd` entries for new songs
- `scripts/browser.gd` song browser · `scripts/main.gd` screens and settings panel · `scripts/settings.gd` settings, audio buses
- Test options (after `--`): `--mute` (real audio driver, silent), `--autoplay`,
  `--skin VALUE`, `--theme NAME`, `--fps N`, `--timing-log`, `--clock-log`, `--no-key-thread`, `--no-drum-out` (skin and
  theme from the command line apply to that run only).
- `tools/vtest.sh ARGS` runs the game on the headless test desktop (wayland-2), never on
  the real screen.
- `tools/vkey/` types keys and moves/clicks/scrolls a pointer (`move X Y`, `click`, `wheel N`) in a Wayland session (sway) for testing: `./build.sh`, then
  `printf 'tap down\ntap enter\nevery 250 40 f j\n' | WAYLAND_DISPLAY=wayland-2 tools/vkey/vkey`
