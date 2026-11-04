# PROGRESS.md: the board

> Kept by the manager, who is the only one to edit it (TEAM-14). One line
> per task. The history is `git log`; don't keep a log here.

| Task | Folder | Role | Who | Status | Note |
|---|---|---|---|---|---|
| lib-01 | core/lib/ | qa, then worker | - | done | tests/lib/*.c from B1-B9 |
| tools-01 | tools/ | worker | - | done | run, test_system, pin_diff (stubs stand in for the core) |
| check-01 | tools/check/ | worker | - | done | B1-B12 |
| check-02 | tools/check/ | worker | worker-3 | working | contract_doc skips ignored folders |
| pin-chart-01 | tests/pin/, tests/game/pin_chart_* | qa | qa-1 | done | old_chart.gd + small charts |
| data-01 | core/data/ | qa, then worker | - | done | |
| chart-01 | core/chart/ | qa, then worker | qa-1 | QA (fix 2) | must pass pin_chart_* |
| input-01 | core/input/ | qa, then worker | - | done | |
| pin-run-01 | tests/pin/, tests/game/pin_run_* | qa | qa-1 | done | old_run.gd + replays |
| run-01 | core/run/ | qa, then worker | - | QA PASS, merges after chart | |
| route-01 | core/route/ | qa, then worker | - | QA PASS, merges after chart | stacked on chart + data |
| autoplay-01 | core/autoplay/ | qa, then worker | - | QA PASS, merges after chart | stacked on chart + data |
| judge-01 | core/judge/ | qa, then worker | - | QA PASS, merges after chart | stacked on chart + data |
| branch-01 | core/branch/ | qa, then worker | - | QA PASS, merges after chart | stacked on chart + data |
| score-01 | core/score/ | qa, then worker | - | QA PASS, merges after chart | stacked on chart + data |
| view-01 | core/view/ | qa, then worker | - | QA PASS, merges after chart | then every pin_run_* passes |
| bridge-01 | engine/godot/ | worker, then qa | worker-1 | fix 1 (3 defects) | godot-cpp fetch OKed by the human |
| switch-01 | scripts/player.gd | worker, then qa | - | todo | CONVERT-7 step 2 |
| cleanup-01 | scripts/player.gd, stubs/ | worker | - | todo | CONVERT-7 step 4 |

Status: `todo` → `card` → `working` → `checks` → `QA` → `done`, or `blocked`
(waiting for the human).

## Waiting for the human
- Nothing. (The map and the top were approved on 2026-11-04.)

## Resumed 2026-11-04 11:54 (was paused for account limits)
Where everything is (branches = worktrees ../taiko_game@<task>):
- Merged in main: tools, pin_chart_*, pin_run_*. Not merged: everything else.
- lib-01: built; QA FAIL (arena aligns offset not address; slice_is reads
  past text on a NUL). Fixed by worker-3 (committed on lib-01). Then QA again; QA adds a
  misaligned-base case to tests/lib/B2.
- check-01: QA FAIL (scope misses renames; no_static false positive; small
  misses). Fixed by worker-1 (committed on check-01). Then QA.
- data-01, chart-01 (11/11 pins), input-01: built, my checks pass; need QA.
- bridge-01: built; QA writes tests/bridge_test.gd and verifies.
- run-01: built (stacked on chart-01 + data-01 in its worktree). 16 run tests
  expect the wrong run.end_s: they used the old FIELDS row for
  chart.courses[i].end_s (fixed in 362c551: the time after the last
  measure). QA card needed: fix those tests' expected end_s (and the B5 end
  tests that follow from it), then the run code is checked again.
- route-01: tests committed; worktree stacked on chart-01 + data-01. No
  worker card sent yet (worker-2 is free for it). One C test of QA's
  (B3_B4_B5_hand_built) already fails on the stub as expected.
- Merge order once QA passes: lib, then chart and data (rebase onto main),
  input, check, then run and route, then bridge.
- Queued cards: team/run/queued/ (sent-* were sent).
- Next QA test cards: autoplay, judge, branch, score, view.
- Over the ~800-line folder size (TEAM-12): core/lib/ 915, core/chart/
  ~1430. The human chose (2026-11-04): split after the port, in one change
  of its own: core/num/ (float + int reading), core/text/ (Godot string
  rules), core/chart/ (parser + reader). Show the plan first.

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
