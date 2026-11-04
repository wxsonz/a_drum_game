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
| cleanup-01 | scripts/player.gd | worker, then qa | worker-1 | working | CONVERT-7 step 4 (stubs/ removed by the manager) |

Status: `todo` → `card` → `working` → `checks` → `QA` → `done`, or `blocked`
(waiting for the human).

## Waiting for the human
- Nothing. (The map and the top were approved on 2026-11-04.)

## Now (2026-11-04 12:44)
- make check passes on main (2026-11-04 13:10): every rule check, 453
  system tests, all 23 pins (the old code's numbers exactly), the old
  tests. The bridge is merged and built; bridge_test 166/166. The library
  check: 2459 of 2476 charts identical, 17 by 1 ulp in scroll (difference 5).
- The switch is merged (2026-11-04 14:06): the game plays through
  TaikoCore. switch_test 28/28; a real library song played headless with
  autoplay through main.gd. Next: switch-02 (QA's engine-side findings),
  then cleanup-01 (CONVERT-7 step 4), then MIGRATION.md becomes finished.
- After the port: split core/lib/ and core/chart/ (the human's choice):
  core/num/, core/text/, core/chart/. Show the plan first.

## Known problems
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
