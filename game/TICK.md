# TICK.md: tick rate and order

## Tick rate (TICK-6)
- UPS: 1000 (G-005: a miss, a branch decision or an autoplay hit lands within 1 ms of its moment)
- Godot: Physics Ticks per Second = 1000
- Model: fixed. Song time doesn't come from the tick: the engine sends
  `CMD_TIME` before every tick and stamps every `CMD_HIT` (G-001).

## Order (mirrors core/tick.c, TICK-5)
| # | Function | Reads | Writes | Queues read | Queues written | Note |
|---|---|---|---|---|---|---|
| 1 | input_update | input.cmds (inbox) | input | input.cmds | input.hits | |
| 2 | run_update | input, chart, data | run | - | - | before anything reads now_s |
| 3 | route_update | run, chart, data, branch, judge | route | judge.judged (last tick's) | - | lays notes on start or a new branch |
| 4 | autoplay_update | run, route, judge, chart, data | autoplay | - | autoplay.hits | needs this tick's route |
| 5 | judge_update | run, route, chart, data, input, autoplay | judge | input.hits, autoplay.hits | judge.judged, judge.drums | hits, then misses |
| 6 | branch_update | run, route, judge, chart, data | branch | - | branch.decisions | after judge: this tick's grades count |
| 7 | score_update | run, route, judge, chart, data | score | judge.judged, judge.drums | score.judged, score.marks | |
| 8 | view_update | everything | view | score.judged, judge.drums, branch.decisions, score.marks | view.events | always last |

## Readers that run before their producer (STATE-8)
These see last tick's items, on purpose:
- `route_update` reads `judge.judged` (the label flip after each hit) and
  `branch.want` / `branch.version` (re-lay after a decision). A branch
  starts at least a measure after it is decided, so one tick late changes
  no note.
- `autoplay_update` reads `judge.grade` (skips notes already judged).
