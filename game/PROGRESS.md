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
| bridge-01 | engine/godot/ | worker, then qa | worker-1 | fix 2 (log overwrite) | godot-cpp fetch OKed by the human |
| switch-01 | scripts/player.gd | qa, then worker | qa-1 | working (acceptance test) | CONVERT-7 step 2; stacked on bridge-01 |
| run-02 | core/run/ | worker | - | done | include by path (no_engine) |
| pin-fix-01 | tests/pin/ | qa | - | done | harness: field order, exact doubles |
| check-03 | tools/check/ | worker | worker-3 | working | dump_complete over whole runs |
| library-01 | tests/pin/ | qa | qa-2 | working | every library chart, both parsers |
| cleanup-01 | scripts/player.gd, stubs/ | worker | - | todo | CONVERT-7 step 4 |

Status: `todo` → `card` → `working` → `checks` → `QA` → `done`, or `blocked`
(waiting for the human).

## Waiting for the human
- Nothing. (The map and the top were approved on 2026-11-04.)

## Now (2026-11-04 12:44)
- Every core system is merged in main, and make game-tests passes: all
  23 pins (11 chart, 12 run) give the old code's numbers exactly. Every
  rule check passes but dump_complete (check-03 redesigns it).
- Then: bridge-01 (fix, QA again with the real core), library-01, then
  switch-01 (CONVERT-7 step 2), cleanup-01. Queued cards: team/run/queued/.
- After the port: split core/lib/ and core/chart/ (the human's choice):
  core/num/, core/text/, core/chart/. Show the plan first.

## Known problems
- run.speed 0 or less isn't guarded anywhere (autoplay, judge, route
  divide by it). The engine side must never send it; a run contract line
  (refuse or clamp) when convenient.
- data doesn't check DATA.md's ranges (score-01 QA): hist_range_s 0 or a
  huge score_max in play.csv makes score's float-to-int casts undefined.
  The shipped data is safe. Fix: data_init refuses values out of range.
- data_init returns false with an empty err->text when arena_data is
  full (data-01 QA). It can't happen at today's sizes (264 bytes needed,
  4 MiB given); a contract line and a one-line fix when convenient.
- `make check` can't pass until tools/ and tools/check/ exist (START-4);
  `make old-tests` passes today.
