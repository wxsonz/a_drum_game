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
| render-pace | scripts/settings.gd | manager | - | done | 14da6c7: frames on a fixed schedule; a true 240 fps where drawing keeps up (the human's note judder) |
| lane-fast | scripts/player.gd, hud.gd, skin.gd, argon.gd | manager | render-pace | done | 20025a8: dense stress chart 195 -> 240 fps, loop 263 -> ~510/s; --fps 0 gives the smoothest motion. Waiting for the human to try (240 vs 480 Hz, loop cap) |

Status: `todo` → `card` → `working` → `checks` → `QA` → `done`, or `blocked`
(waiting for the human).

## Waiting for the human
- Nothing. (The map and the top were approved on 2026-11-04.)

## Now (2026-11-06 17:40) — HANDOFF for the next manager context

### Where things stand
- Nothing is running. Every worktree is merged and removed (only main exists).
  main = 2c1468c+ (this board commit). make check passes; `make bridge` builds.
- The chart maker's FOUR MODES are built, reviewed (maker-pass, 13 faults) and
  re-checked (maker-recheck: 12/13 fixed, F14-F16 fixed after). The human was
  told it is READY TO TRY: ./play.sh, pick a song, E; F1 TIMING, F2 NOTES,
  F3 SECTIONS, F4 BLUEPRINT, Tab cycles.
- NEXT: wait for the human's feedback on the maker; each thing they note
  becomes a card. Read their notes in the briefing first (team/bin/brief: the
  human marks items `ok <id> [note]`; their notes show as "your note: ...").

### The human's briefing (their mailbox) — keep it up to date
- team/bin/brief (terminal), team/bin/brief open (HTML page with pictures,
  team/brief/index.html), entries in team/brief/entries/*.md.
- Add after every merge / decision / problem / picture to judge:
  team/bin/brief add <review|decision|problem|done|note> "<title>" \
    [--img PATH]... --task T <<'EOF' ...plain words... EOF
- Open for the human now (9): unclosed TJA rolls hittable to the next note
  (decision); mockup defaults (decision); slow RSS growth (problem); BLUEPRINT,
  SECTIONS, TIMING to try (review); what moves in a bar swap (decision); rows
  full width / end repair (decision); "THE MAKER IS READY TO TRY" (review).

### What was built (2026-11-05/06), all merged
- .tkc format (game/CHART_FORMAT.md, G-006) + speed curves (G-007: eased
  `scroll ... ease X1 Y1 X2 Y2|linear`, section 4b, exact-fraction progress,
  64-step bisection, bit-identical maker vs core; core/chart CONTRACT B12,
  57 chart tests).
- Browser: .tkc stats/rating (tkc-stats), bad body = not playable with its
  reason (tkc-body), source stamp V1 rubber stamp (stamp-01).
- Import/export: 10183/10220 library TJA courses import; exports exact per
  note (curves as #SCROLL / osu! points per note); TkcNum spelling/reading
  exact; tja.gd reads decimals correctly rounded (+3.7% scan).
- TaikoAudio (engine/godot/bridge, CONTRACT A1-A9): stb_vorbis/dr_mp3/dr_wav
  vendored (third_party/README.md pins), whole-song decode off the frame,
  samples(), min/max pyramid, onsets(), flux(), drift_fit in C++ (16-23 ms).
- The maker (scripts/maker/, see game/GAME.md's line):
  frame (modes-frame: plain rectangles, only the title slab skewed; mode bar
  F1-F4/Tab; mode line with PLAY/TEST PLAY/PREVIEW V/SAVE; per-mode panels
  and key lists; mode kept per chart);
  TIMING (waveform in rows, head row before bar 1 with "the hit its note
  misses", zoom to ~120 samples as joined dots with a sample ruler, drag bar
  1 = offset in samples snapped to hits (Alt free), drag a beat = BPM, drift
  strip (trend fit, +-5 ms on 10 real songs), SUGGEST from notes (17/17 songs
  within 0.05 BPM; onsets-only is a rough start, greyed under 30% and ACCEPT
  asks), slow click 0.25-0.75x, tempo list as a 4-row scrolling window);
  NOTES (brush, radial, snaps, select, copy = notes only, speed graph with
  Bezier keys, SONG/GLOBAL blueprint shelves);
  SECTIONS (bar blocks by meter, section + go-go bands, drag swap (lengths
  travel, bars between shift; sections/go-go/tempo STAY), Alt-drag copies
  everything, inspector, last bar cut at the audio's end);
  BLUEPRINT (pattern alone, edits follow every use, play alone, where-used
  jumps to NOTES; right-click "edit blueprint here" in NOTES opens it).
  Rows always full width: NOTES by quarters, TIMING by time within a row.
  Live preview drawer (V): the real lane, HUD hidden.
- Pictures of everything: reports/mockups/maker_mode_*.png (approved
  mockups), reports/{modes_frame,blueprint_mode,sections_mode,timing_mode,
  timing_wire,maker_pass,maker_recheck,rows_full_width,timing_panel,
  sections_panel_fit,timing_sanity}/ (git-ignored).

### Ideas parked / possible next cards (only if the human wants them)
- Layering (blueprint over blueprint): the human's idea, LATER, never unasked.
- SUGGEST from audio alone is weak (tempo octaves): an accurate beat tracker
  would be its own card.
- TaikoAudio keeps ~12 B/sample (~55-96 MB per song open in TIMING): could
  drop the finest pyramid levels.
- A GLOBAL blueprint's .tkb rewrite on save is not proven by a run (tests may
  not write in the real editor/ folder).
- RSS drift ~10-20 MB/min in long windowed sessions (allocator; play.sh's
  MALLOC_ARENA_MAX=2 halves it). Known problems below.
- osu! export clamps speeds outside 0.01-40 (warned).

### How the manager works this team (lessons from 2026-11-05/06)
- Mail pokes wake the manager. Read with team/bin/inbox manager.
- Per report: copy its pictures into main's reports/, LOOK at them (Read the
  PNG; crop with PIL for detail), check main's git status shows none of the
  worker's files, commit in its worktree (git add the files it lists; never
  its probes inside scripts/), `git merge main` there first if main moved
  (conflicts: ask the worker to resolve the markers in its worktree, don't
  read code yourself, TEAM-3), merge into main, `godot --headless --path .
  --import` when new class_names land, make check with
  GODOT="timeout 300 systemd-run --user --scope --quiet -p MemoryMax=3G
  -p MemorySwapMax=0 godot", `make bridge` when engine/godot changed; remove
  the worktree and branch; update this board + the briefing.
- Workers often paste mockup data into a real screen or claim things their
  pictures don't show: always look, and demand proof on a second song.
- Two workers in the same screen files: tell both to keep shared-file edits
  small and put new code in new files.
- "stopped" letters: Hermes agents (fuka/fumika) often pause after a
  "self-improvement review" without mailing: a note "send your report /
  carry on". A stray one-character "x" report: set run/<name>.state back to
  running if its pane still works.
- Hermes can hang on a model call for hours: only the human can Ctrl+C its
  pane (the manager's send-keys is denied). A queued card fresh-starts an
  idle agent and loses its old session: make it report first.
- Pane ids: team/run/manager.pane must name the manager's pane (now %62) or
  pokes go nowhere. team/bin/restart-manager respawns it with --continue
  (it failed once: the human started claude by hand; then fix manager.pane).
- fumika's mail once arrived "From: human": set its run state by hand.

### Team and budgets (2026-11-06)
- claude-b (worker-4, worker-5, qa-1, qa-2): WEEKLY limit nearly out: no
  cards until the human says it reset.
- Work goes to worker-1 (fuka, Hermes DeepSeek: strongest here for big UI
  and reasoning), worker-2 (fumika, Hermes GLM-5.3 Flash: reviews, models,
  careful probes; stays in its worktree now), worker-3 (agy Gemini 3.8 Flash:
  routine, mockups, model code with strong proof; check its pictures hard).
- qa-3 (agy Argon): expensive, weekly limit: only C core test cards; the
  card's EFFORT picks argon-low/medium/high (team/bin/fresh swaps the
  suffix; R-026 amended). Engine-side work: no QA card, worker proof + the
  manager's look.
- Team tool changes this session (uncommitted, beside the human's own team
  edits; never commit team/ or rules/): team/bin/brief (new), team/bin/
  restart-manager (new), team/harness/claude (TEAM_CONTINUE), team/bin/fresh
  (agy effort suffix), rules/decisions/R-026 amended, roster qa-3 added.
- Autopilot (the human away): the runbook below still applies whenever the
  human says "keep overseeing".

### Autopilot runbook (when the human is away)
- On each mail: the per-report steps above; a "stopped" letter: read the
  pane (tmux capture-pane -p -t team-taiko_game:0.N), nudge or reassign.
- Decisions left open: take what a mapper would expect, merge, and add a
  `decision` entry to the briefing; never block on the human.
- Never: claude-b cards, Argon beyond core tests, features the human didn't
  ask for, layering, rule changes.

Decided: copy/paste of bars = notes only (G-007). Rows full width (manager,
2026-11-06). Sections/go-go/tempo stay in a bar swap (manager, 2026-11-06).

### Team notes (standing)
- library/ -> ../taiko_library, editor/ -> ../taiko_editor (both .gdignore).
- Godot class cache: `godot --headless --path . --import` after new
  class_name scripts land on main.
- A note's audio time = t_s - offset_s (core convention); a .tkc's bar 1 is
  at sample `offset`.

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
