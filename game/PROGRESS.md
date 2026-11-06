# PROGRESS.md: the board

> Kept by the manager, who is the only one to edit it (TEAM-14). One line
> per task. The history is `git log`; don't keep a log here.

| Task | Folder | Role | Who | Status | Note |
|---|---|---|---|---|---|
| lib-01 | core/lib/ | qa, then worker | - | done | tests/lib/*.c from B1-B9 |
| tools-01 | tools/ | worker | - | done | run, test_system, pin_diff (stubs stand in for the core) |
| check-01 | tools/check/ | worker | - | done | B1-B12 |
| check-02 | tools/check/ | worker | - | done | contract_doc skips ignored folders |
| pin-chart-01 | tests/pin/, tests/game/pin_chart_* | qa | qa-1 | done | old_chart.gd + small charts |
| data-01 | core/data/ | qa, then worker | - | done | |
| chart-01 | core/chart/ | qa, then worker | - | done | |
| input-01 | core/input/ | qa, then worker | - | done | |
| pin-run-01 | tests/pin/, tests/game/pin_run_* | qa | qa-1 | done | old_run.gd + replays |
| run-01 | core/run/ | qa, then worker | - | done | |
| route-01 | core/route/ | qa, then worker | - | done | |
| autoplay-01 | core/autoplay/ | qa, then worker | - | done | |
| judge-01 | core/judge/ | qa, then worker | - | done | |
| branch-01 | core/branch/ | qa, then worker | - | done | |
| score-01 | core/score/ | qa, then worker | - | done | |
| view-01 | core/view/ | qa, then worker | - | done | |
| bridge-01 | engine/godot/ | worker, then qa | - | done | godot-cpp fetch OKed by the human |
| switch-01 | scripts/player.gd | qa, then worker | - | done | CONVERT-7 step 2; stacked on bridge-01 |
| run-02 | core/run/ | worker | - | done | include by path (no_engine) |
| pin-fix-01 | tests/pin/ | qa | - | done | harness: field order, exact doubles |
| check-03 | tools/check/ | worker | - | done | dump_complete over whole runs |
| library-01 | tests/pin/ | qa | - | done | 2459/2476 identical; 17 differ by 1 ulp in scroll |
| switch-02 | scripts/player.gd | worker, then qa (test _press) | - | done | QA's 3 engine-side findings |
| cleanup-01 | scripts/player.gd | worker, then qa | - | done | CONVERT-7 step 4 (stubs/ removed by the manager) |
| ups-01 | project.godot, engine/godot/, tools/ | worker-3, then qa | - | done | G-005: 1000 UPS (the human feels 250) |
| hud-01 | scripts/hud.gd, player.gd | worker-1, then qa | - | done | _ribbon indexes an empty density (seen by the human) |
| mem-01 | tools/mem_soak.gd, scripts/stats.gd | worker-1 | - | done | measure memory per screen and per repeat (step 1 of the memory plan) |
| mem-02 | scripts/browser.gd, play.sh | worker-1 | - | done | cover decodes capped at 4 in flight; trim from _process; MALLOC_ARENA_MAX |
| preview-01 | scripts/browser.gd | worker-1 | - | done | pause / resume the browser preview (M, and a button) |
| pv-01 | scripts/browser.gd | worker-3 | - | done | a null "pv" in the catalog throws in _preview_pos |
| swipe-01 | scripts/main.gd | worker-3 | - | done | Progress opens without the page swipe |
| lean-01 | scripts/browser.gd | worker-1 | - | done | nav buttons left, playback panel top right, leaner song panel (approved mockup) |
| pull-01 | scripts/transition.gd, main.gd | worker-4 | - | done | tool pages pull vertically (data from the top, setup from the bottom); the play flow stays sideways |
| lean-02 | scripts/browser.gd | worker-1 | - | done | radar always shown; nav as one icon row beside the title |
| mock-01 | tools/mock_browser.gd | worker-4 | - | done | three street-print mockups of the browser (PNG), for the human to pick |
| mock-02 | tools/mock_browser.gd | worker-4 | - | done | mockup D: B poster + A difficulty slab + C bottom band |
| mock-03 | tools/mock_browser.gd | worker-4 | - | done | mockup E: clean top (no scattered dots), courses and facts moved up under the title |
| kit-01 | scripts/ui.gd, palette.gd, tools/mock_browser.gd | worker-4 | - | done | street-print kit from mockup E (step 1 of the redesign) |
| browser-e | scripts/browser.gd | worker-4, then qa-1 | kit-01 | done | the browser rebuilt as mockup E; the poster drifts very slowly; selected row = "ink tab" (the human, not the paper strip) |
| run-e | scripts/run_page.gd, spots.gd | worker-1, then qa | kit-01 | done | run page as a scorecard poster |
| diagnose-e | scripts/diagnose_page.gd | worker-5, then qa | kit-01 | done | diagnose as a case file |
| skins-e | scripts/skin_page.gd | worker-2, then qa | kit-01 | done | skins as a workbench |
| calibrate-e | scripts/calibrate.gd | worker-3, then qa | kit-01 | done | calibrate as one big number |
| wave 2 | settings, play HUD | - | browser-e | todo | each its own shape; the play HUD last. Transitions keep their dots (the human likes them there) |

Status: `todo` → `card` → `working` → `checks` → `QA` → `done`, or `blocked`
(waiting for the human).

## Waiting for the human
- Nothing. (The map and the top were approved on 2026-11-04.)

## Now (2026-11-05 20:20) — state for the next manager context
Merged today: C core conversion; 1000 UPS; browser memory; the street-print
redesign (7 pages, mockup E); .tkc format phase A (spec game/CHART_FORMAT.md,
G-006, core reader + 46 tests, play path, browser listing, runs keyed
tkc:<id>); the maker: model, canvas (8-bar rows, timing by ear), brush
(hold-Q radial, zoom of all rows, rows break at sections), converters
(TJA/.osu/.osz both ways), test play + import/export menu + autosave;
core reads pattern blocks + quoted names + `end BAR` (chart-blocks, 46 pass);
.tkc charts show length/BPM/notes/density/rating in the browser (tkc-stats);
the maker's model reads/writes blocks, quoted names, `end`, .tkb files and
does every blueprint edit (maker-blocks: 1200 random docs equal the core);
the poster's source stamp, V1 rubber stamp (stamp-01); the blueprint UI
(maker-blueprints: shelves, drag both ways, linked/Alt copy, bands, tapes,
spill bubbles, right-click edit in place). Waiting: the human tries it.
A .tkc with a bad body lists as not playable with its reason (tkc-body).
The core plays speed curves (chart-curves, B12, 57 chart tests); the
maker's timing strip + speed curves + middle-drag pan (maker-timing; 400
random charts' speeds bit-equal to the core). Waiting: the human tries it
(graph is ~32 px high; 720p shows 3 rows now).
The maker's live preview drawer, V (maker-preview: the real lane in a
SubViewport, at the mouse's moment or while playing). No cover behind it.
Its memory is bounded (maker-mem); the chooser reads charts off the frame.
TJA import: 10183/10220 library courses (conv-end; was 9101): open rolls
(a roll the TJA never closes) end at the next note, warned; 37 refused
(23 note inside a roll, 2 two notes at one spot, 2 scroll out of range).
fumika stayed in its worktree on conv-end: trial passed.
Exports write each note's curve speed; P1/P2 balloons follow the core
(conv-curves). The maker writes every decimal in its shortest exact form
and reads like the core (tkc-decimals: 101025 library decimals exact);
tja.gd and typed numbers read correctly rounded too (tja-numbers, scan +3.7%).
MANAGER AUTOPILOT (the human, 2026-11-06 ~10:15: "keep overseeing until
everything is finished"; away for hours). Until the maker's four modes are
built and merged, on every mail:
- A report: copy its screenshots to the main reports/, LOOK at them against
  the mockups (reports/mockups/maker_mode_*.png), check main's git status
  stays clean of the worker's files, then commit in its worktree, merge,
  `godot --headless --path . --import` if new class_names, make check
  (capped GODOT). Fails or looks wrong: a note back with the exact faults.
  Then update this board and send the next card below.
- A "stopped" letter: read the pane (tmux capture-pane -t
  team-taiko_game:0.N, N = 2.. worker-1..). Finished but no report: a note
  "send your report". Stalled after a background job: a note "carry on".
  Hermes hung on "waiting for model response" (Ctrl+C is the human's, the
  manager may not send keys): wait; after ~1 h hand the card to another
  free worker (its worktree keeps the work: "finish and report" card).
- A stray "x" report: set team/run/<name>.state to running if its pane is
  still working; after the real report, set it to done.
- THE HUMAN'S BRIEFING (team/bin/brief): after every merge, decision,
  problem or picture to judge, add an entry: `team/bin/brief add
  <review|decision|problem|done|note> "<title>" [--img PATH]... --task T
  <<'EOF' ... EOF` (plain words, what it means for the human, what to look
  at). Pictures to judge = review with --img. Keep titles short.
- Decisions the human left open (sections-model's "what travels when bars
  move"): take the choice a mapper would expect, merge, and list it under
  "For the human to review" below; don't block on it.
- Restart after a Claude Code update: team/bin/restart-manager (respawns
  the manager pane with --continue; the conversation comes back).
- Never: claude-b cards (weekly limit), Argon (qa-3) except core C tests at
  low/medium, new features beyond the modes, layering, rule changes.
Order of cards (who is free takes the next):
  1. modes-frame DONE (9c3c518); audio-decode DONE (9bcaf1b);
     sections-model DONE (4ec06ac);
     blueprint-mode DONE
  2. timing-mode DONE (c1f4aed); timing-helpers DONE (8c0e8bb);
     timing-wire DONE (452b083). drift-real DONE (1d26a32; check its recompute
     cost per timing edit in the pass: a grid search in GDScript). Was:
     on merge, check worker-1's wiring (maker_screen._wire_helpers expects
     maker_snap.gd nearest(), maker_drift.gd Control setup(doc,grid,wave),
     maker_suggest.gd suggest()); a small wiring card to worker-1 if names
     differ.
     TIMING's strip shows only tempo changes (today it still shows the
     speed graph, meters, go-go: remove them there): waveform in
     the rows from TaikoAudio.peaks, head row above bar 1, zoom to sample
     dots (~100 samples at the deepest), drag bar-1 line / beat lines to set
     offset (snapped to samples) and BPM, hit markers (TaikoAudio.onsets)
     with snap (a key frees), drift graph, suggest (faint, ACCEPT), slow
     click track, tempo changes. Mockups maker_mode_1_*.
  3. sections-mode DONE (1191f32): bar
     blocks sized by meter, section + go-go bands, swap by drag, copy with
     everything (Alt), multi-select, meter inspector, partial last bar from
     the audio's end. Mockups maker_mode_3_*.
  4. blueprint-mode DONE: pattern alone in its lane
     with its own snaps, play alone at the song's tempo, where-used list
     (click = jump in NOTES), edit there (all uses follow), rename/delete;
     NOTES' right-click "edit blueprint" opens it. Mockup maker_mode_4_*.
  5. maker-pass DONE (13 faults, reports/maker_pass/FAULTS.md). Fixes:
     drift-fast DONE (1678493: 16-23 ms);
     maker-fix-screen DONE (eea2c51); maker-fix-rows F7/F8 DONE (89482a5);
     rows-full-width DONE (52cef19). timing-panel DONE (2b89b1c).
     maker-recheck DONE: 12/13 fixed, F14-F16 new. Polish running:
     sections-panel-fit (worker-3: F8/F14/F15), timing-sanity (worker-1:
     F16 + low-confidence SUGGEST). The human was told it's ready to try. Was timing-panel:
     TIMING's panel overflows with many tempo changes; rows squashed with V on. Was: maker-fix-rows
     (worker-2: F7, F8, F12 rows full width). When all merged: a short
     re-check, then tell the human it's ready. Was: a whole-maker pass (screenshots of every mode beside
     its mockup, a scripted session across modes, memory over 10 minutes),
     fix cards for what's off; then tell the human it's ready to try.
For the human to review: in the briefing (team/bin/brief), not here.

Running (worktrees ../taiko_game@<task>):
- sections-panel-fit (worker-3), timing-sanity (worker-1): last polish.
Next, in order:
1. After both: TIMING mode (worker-1: waveform rows, head row, sample
   zoom, drag beat lines, hit markers, drift graph, suggest, slow click);
   SECTIONS mode (worker-2: bar blocks, swap bars (lengths travel, bars
   between shift), copy a bar with its timing, meter shifts later bars, the
   last bar cut at the audio's end); BLUEPRINT mode (worker-3).
2. LATER (human's idea, not now): layering, blueprint over blueprint.
Decided 2026-11-05: copy/paste of bars = notes only (G-007).
Team notes:
- 2026-11-06: claude-b's WEEKLY limit is nearly out (the human): no new
  cards to worker-4/5, qa-1/2 until it resets. Reasoning -> worker-1
  (fuka), worker-2 (fumika); QA -> qa-3 (agy, gemini-4-argon-high, added):
  Argon is costly with a WEEKLY limit (the human): only core/C test cards;
  engine-side work is proved by the worker + the manager's screenshot look.
  Cards ask for proportionate proof (fewer random docs/screenshots).
- Hermes can hang on a model call (worker-1: 3h "waiting for model
  response"): the human presses Ctrl+C in its pane (the manager may not).
  A fresh start for a queued card loses the old session: report first.
- worker-2 (fumika, Hermes) once worked in the MAIN checkout; since the
  fresh message names the worktree it stays there (conv-end, 2026-11-06).
- claude-b (worker-4, worker-5, qa-1, qa-2) hits its 5-hour limit; the
  postman holds cards for limited agents; they continue by themselves.
- A stray "report" can mark an agent done and get it cleared: if an agent
  is limited, set run/<name>.state to limited.
- Every agent's first message names its worktree folder (fresh).
- library/ -> ../taiko_library, editor/ -> ../taiko_editor (both have a
  .gdignore so Godot never imports them).
- Godot class cache: run `godot --headless --path . --import` after new
  class_name scripts land on main.

## Known problems
- RSS drifts ~10-20 MB/min in a windowed session even with nothing changing
  (maker-mem's control runs); MALLOC_ARENA_MAX=2 (play.sh sets it) removes
  it when nothing draws and halves it while the lane draws. Godot-side
  static memory stays flat. A card of its own if it matters in long
  sessions.
- Two old print-only tests were already broken before the conversion and
  touch no play rule: tests/mix_test.gd (parse error, line 14) and
  tests/rating_test.gd (needs a FEATURES file). Not in make old-tests.
- scripts/note_log.gd:33 has a stale comment about r.hits.
- Godot test runs can run away in memory (switch-01, 13:16: one godot grew
  to 47 GB, OOM-killed; a second run had to be killed by hand). Every card
  that runs Godot says: systemd-run --user --scope -p MemoryMax=3G
  -p MemorySwapMax=0 timeout 300 godot ... The manager can't kill an
  agent's process (the permission system blocks it): ask the human.
- run.speed 0 or less isn't guarded anywhere (autoplay, judge, route
  divide by it). The engine side must never send it; a run contract line
  (refuse or clamp) when convenient.
- data doesn't check DATA.md's ranges (score-01 QA): hist_range_s 0 or a
  huge score_max in play.csv makes score's float-to-int casts undefined.
  The shipped data is safe. Fix: data_init refuses values out of range.
- data_init returns false with an empty err->text when arena_data is
  full (data-01 QA). It can't happen at today's sizes (264 bytes needed,
  4 MiB given); a contract line and a one-line fix when convenient.
