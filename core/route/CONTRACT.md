# CONTRACT: core/route/

## Job
Lays the notes in play (branch path and measure range, by time) and gives
each hit note its hand.

## Owns (writes)
`t_route` (`state/state_route.h`). No queues.

## Reads (const)
`run` (phase, started_now, course, from, to, speed), `chart`,
`data.play.break_reset_s`, `branch.want` and `branch.version` (last tick's),
`judge.judged` (last tick's queue). Read functions: `chart/chart_read.h`.
Gives `route_hand_shown` (`route_read.h`).

## Update functions
- `route_update`: after run, before autoplay (TICK.md row 3).

## Source (CONVERT-8)
`scripts/player.gd` `_lay_notes`, `_hand_of`, `_judge` (flip);
`scripts/tja.gd` `path`, `assign_hands`.

## Behaviours
- **B1** First, for each last-tick `judge.judged` item with hand != NONE:
  `flip[seg[note]]` = 1 if hand != `hand[note]`, else 0.
- **B2** Lay when `run.started_now`, or when phase isn't WAITING and
  `branch.version != branch_seen`. Nothing else changes the route.
- **B3** Path, per course group g: want = `branch.want[g]` (NONE is N). If
  the group has want, `path[g]` = want. Else the first of the fallbacks it
  has (M: M E N; E: E N; N: N). Else `has[0]`, or M when it has none.
- **B4** `order` = the course notes with group -1 or branch == path[group],
  and in the range, sorted by t_s; ties
  keep course order. `count` = their number; `hit_count` = how many are
  hit notes (`chart_is_hit`). The range: with a time span (run.to_s >
  run.from_s), from_s <= t_s < to_s; else from <= measure and (to == 0 or
  measure <= to).
- **B5** Hands, over the hit notes in order: a note is `free` if it's the
  first, or a note with has_end in `order` has prev.t < t < this t
  (strictly), or (t - prev.t) / speed >= break_reset_s. A free note starts
  a new `seg` (the first is 0). Inside a seg the hands go R, L, R, L...
- **B6** After laying: `version` + 1, `branch_seen` = branch.version.
  `flip` is never cleared.
- **B7** `route_hand_shown(route, note)`: `hand[note]`, swapped (L/R) when
  `flip[seg[note]]` is 1.

## Invariants (asserted)
- `count <= NOTE_CAP`, `hit_count <= count`

## Rules here
- The sort may use `arena_tick` scratch.

## Done when
- `make test-route`, `make check`, `tools/check/scope core/route/ <base>`
