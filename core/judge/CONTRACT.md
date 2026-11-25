# CONTRACT: core/judge/

## Job
Grades each hit note from the hits and the clock, and counts the hits on
rolls and balloons.

## Owns (writes)
`t_judge` (`state/state_judge.h`); per-note arrays by course note index.
Queues (emptied at the start of `judge_update`):
- `judge.judged` (cap 512): this tick's judgements, in order. When full,
  stop judging misses; the rest wait for the next tick (nothing is lost).
- `judge.drums` (cap 128): this tick's roll and balloon hits; when full,
  drop and count in `judge.drums_dropped`.

## Reads (const)
`run` (phase, ended_now, forfeit, now_s, speed, offset_s), `chart`,
`route` (order, version), `input.hits`, `autoplay.hits`, `data.judge`.
Read functions: `chart/chart_read.h`, `data_judge`.

## Update functions
- `judge_update`: after autoplay, before branch (TICK.md row 5).

## Source (CONVERT-8)
`scripts/player.gd` `_hit`, `_judge` (the grade only), `_advance`,
`_process` (misses). Windows: `data/judge.csv` (good, ok, bad window_s).

## Behaviours
- **B1** Every tick, in any phase, when `route.version != route_seen`: `cursor` = the first position
  in `route.order` holding a hit note with grade NONE (or `route.count`),
  `route_seen` = version. "Advance" below means the same search onward.
- **B2** Hits are handled when phase is PLAYING or `ended_now` is 1:
  `input.hits` in order, each at chart time t = audio_s + chart.offset_s
  - run.offset_s * run.speed; then `autoplay.hits` at t = t_s.
- **B3** A hit inside a roll: the first note in route order with has_end
  and t_s <= t <= end_s takes it. A BALLOON counts it only if color is DON
  and roll_hits < count; a roll always counts it. Counted: `roll_hits` + 1
  and a `drums` item {note, hits, popped = 1 when a BALLOON's hits reached
  count, 0 for a roll}. Either way
  the hit ends there.
- **B4** Otherwise, with no hit note at `cursor` the hit is ignored. Else
  dt = (t - note t_s) / speed. If dt < -bad: `ghost[note]` + 1, nothing
  else. Else the grade: BAD if color != `chart_kind_color(kind)`; GOOD if
  |dt| <= good; OK if |dt| <= ok; else BAD. Set `grade`, `dt_s`,
  `key_color`, `key_hand` of the note, push {note, grade, pressed 1,
  color, hand, dt}, and advance.
- **B7** Before B4 grades, with a hit note at `cursor`: when dt > ok and
  the next hit note in route order with grade NONE has the key's colour
  and |t - its t_s| / speed <= ok, the note at `cursor` is missed (grade
  BAD, push {note, BAD, pressed 0}, advance) and the press is graded on
  that next note instead. At most one note is passed over. With `judged`
  full the press stays on the note at `cursor` (G-009).
- **B5** Misses, when phase is PLAYING, or `ended_now` and not `forfeit`:
  while the note at `cursor` has (now_s - t_s) / speed > bad: grade BAD,
  push {note, BAD, pressed 0}, advance.
- **B6** Nothing in judge changes when neither B2 nor B5 applies, except
  B1 and the emptied queues. A miss item has color and hand NONE, dt 0.

## Invariants (asserted)
- `judged_count <= JUDGE_JUDGED_CAP`, `cursor <= route.count`

## Done when
- `make test-judge`, `make check`, `tools/check/scope core/judge/ <base>`
