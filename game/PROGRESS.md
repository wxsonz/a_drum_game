# PROGRESS.md: the board

> Kept by the manager, who is the only one to edit it (TEAM-14). One line
> per task. The history is `git log`; don't keep a log here.

| Task | Folder | Role | Who | Status | Note |
|---|---|---|---|---|---|
| lib-01 | core/lib/ | qa, then worker | worker-3 | working (fix 1) | tests/lib/*.c from B1-B9 |
| tools-01 | tools/ | worker | - | done | run, test_system, pin_diff (stubs stand in for the core) |
| check-01 | tools/check/ | worker | - | fix (queued) | B1-B12 |
| pin-chart-01 | tests/pin/, tests/game/pin_chart_* | qa | qa-1 | done | old_chart.gd + small charts |
| data-01 | core/data/ | qa, then worker | - | QA (queued) | on the lib-01 branch |
| chart-01 | core/chart/ | qa, then worker | worker-1 | working (fix 1: has once) | must pass pin_chart_* |
| input-01 | core/input/ | qa, then worker | - | QA (queued) | |
| pin-run-01 | tests/pin/, tests/game/pin_run_* | qa | qa-1 | done | old_run.gd + replays |
| run-01 | core/run/ | qa, then worker | worker-2 | working | |
| route-01 | core/route/ | qa, then worker | - | tests done | |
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

## Paused (2026-11-04 09:22): the claude-b account (qa-1, qa-2) near its limit
- No new QA cards until the human says claude-b is back.
- Fix cards ready for the first free worker (team/run/queued/;
  rewrite if lost): lib-01 (QA FAIL: arena aligns the offset, not
  the address; lib_slice_is reads past text on a NUL), check-01 (QA FAIL:
  scope misses renames; no_static false positive; small misses).
- Then QA: lib-01 (and QA adds a misaligned-base case to tests/lib/B2),
  check-01, input-01 (verify), bridge-01 (write tests/bridge_test.gd,
  verify).
- Over the ~800-line folder size (TEAM-12): core/lib/ 915 (the number
  reader, lib_num + lib_bn ~760, could be its own folder) and core/chart/
  ~1420 (the text helpers chart_text.c could join the number reader).
  Changes to the top: ask the human before splitting.
- chart-01, data-01, run-01 sit on the lib-01 branch: once lib-01 merges,
  rebase them onto main. run-01 then needs chart and data merged first.
- Next QA test cards: autoplay, judge, branch, score, view.

## Known problems
- `make check` can't pass until tools/ and tools/check/ exist (START-4);
  `make old-tests` passes today.
