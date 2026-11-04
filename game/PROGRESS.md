# PROGRESS.md: the board

> Kept by the manager, who is the only one to edit it (TEAM-14). One line
> per task. The history is `git log`; don't keep a log here.

| Task | Folder | Role | Who | Status | Note |
|---|---|---|---|---|---|
| lib-01 | core/lib/ | qa, then worker | worker-2 | working | tests/lib/*.c from B1-B9 |
| tools-01 | tools/ | worker | - | done | run, test_system, pin_diff (stubs stand in for the core) |
| check-01 | tools/check/ | worker | qa-2 | QA | B1-B12 |
| pin-chart-01 | tests/pin/, tests/game/pin_chart_* | qa | qa-1 | done | old_chart.gd + small charts |
| data-01 | core/data/ | qa, then worker | - | tests done | worker after lib-01 |
| chart-01 | core/chart/ | qa, then worker | worker-1 | working | must pass pin_chart_* |
| input-01 | core/input/ | qa, then worker | worker-3 | working | |
| pin-run-01 | tests/pin/, tests/game/pin_run_* | qa | qa-1 | done | old_run.gd + replays |
| run-01 | core/run/ | qa, then worker | - | tests done | |
| route-01 | core/route/ | qa, then worker | qa-1 | working | |
| autoplay-01 | core/autoplay/ | qa, then worker | - | todo | |
| judge-01 | core/judge/ | qa, then worker | - | todo | |
| branch-01 | core/branch/ | qa, then worker | - | todo | |
| score-01 | core/score/ | qa, then worker | - | todo | |
| view-01 | core/view/ | qa, then worker | - | todo | then every pin_run_* passes |
| bridge-01 | engine/godot/ | worker, then qa | - | QA (queued) | godot-cpp fetch OKed by the human |
| switch-01 | scripts/player.gd | worker, then qa | - | todo | CONVERT-7 step 2 |
| cleanup-01 | scripts/player.gd, stubs/ | worker | - | todo | CONVERT-7 step 4 |

Status: `todo` → `card` → `working` → `checks` → `QA` → `done`, or `blocked`
(waiting for the human).

## Waiting for the human
- Nothing. (The map and the top were approved on 2026-11-04.)

## Known problems
- `make check` can't pass until tools/ and tools/check/ exist (START-4);
  `make old-tests` passes today.
