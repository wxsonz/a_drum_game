# CONTRACT: core/view/

## Job
Builds everything the engine reads: the run's numbers, the notes and bars
near now, this tick's events, and the record when the run ends.

## Owns (writes)
`t_view` (`state/state_view.h`). Lists (full: drop and count in `_dropped`):
`notes` (4096), `bars` (256), `events` (1024, emptied every tick).
`marks` only grows (one per note at most).

## Reads (const)
Everything. Read functions: `chart/chart_read.h`, `route_hand_shown`.

## Update functions
- `view_update`: always last (TICK.md row 8).

## Source (CONVERT-8)
`scripts/player.gd` `_draw_all` (what it draws), `_branch_at`, `_finish`;
`scripts/hud.gd` `prepare` (density); `scripts/note_log.gd` `rows_from`.

## Behaviours (A = phase isn't WAITING)
- **B1** Every tick: run fields (phase, forfeit, alternate, autoplay, from,
  to, speed, now_s, start_audio_s), `chart_offset_s`, and the score
  numbers (good ok bad combo max_combo points gauge gauge_shown slips drum
  total, run.clear_pct). If A: the course's name and level.
- **B2** If A: the current measure is the last course measure with
  t_s <= now_s (course order); `has_measure`, `gogo`, `measure_t_s`,
  `measure_bpm`. `branch_now` = want (NONE as N) of the first group with
  t_s <= now_s < end_s, else NONE.
- **B3** If A: `notes` = route notes (in order) with t_s <= now_s + 12 and
  (t_s >= now_s - 3, or has_end and end_s >= now_s - 1). Each: t_s, end_s,
  bpm, scroll, id (course note index), roll_hits, count, kind, has_end,
  grade, free, hand = `route_hand_shown` (NONE for non-hit notes).
- **B4** If A: `bars` = course measures with now_s - 3 <= t_s <=
  now_s + 12, in course order: t_s, bpm, scroll.
- **B5** `events`, in this order: one JUDGE per `score.judged` (grade,
  kind, pressed, color, hand, slip, note, combo, combo_lost, note t_s,
  dt_s); one DRUM per `judge.drums` (note, kind, hits, popped, t_s); one
  BRANCH per `branch.decisions` (group, branch, value, by_rolls, x, y,
  t_s = decide_s); one OVER (forfeit) on `run.ended_now`. Unused fields 0.
- **B6** `marks`: append the `score.marks` it doesn't have yet.
- **B7** On `run.started_now`: t0 = t of the first measure with m >= from
  (0 with none), or run.from_s with a time span (to_s > from_s), t1 = max(end_s, t0 + 1.0), `span0_s` t0, `span1_s` t1.
  counts[b] + 1 for each hit note in `route.order` (the old `r.hits`), b = (int)((t - t0) / (t1 - t0) * 110),
  0 <= b < 110. `density[i]` = (counts[max(0, i-1)] + counts[i] * 2.0 +
  counts[min(109, i+1)]) / 4.0 / ((t1 - t0) / 110).
- **B8** On `run.ended_now`, once: `result` = score's counts, points,
  gauge_shown, max_combo, drum, slips, checked, total, hits (errs_count),
  mean_s, sd_s, hist, cleared, forfeit, clear_pct; partial = from > 1 or
  to > 0 or a time span or speed != 1.0; m_total = m of the course's last measure (0 with
  none); the m_* arrays; route = want per group (NONE as N); and `rows`:
  every hit note in route order with a grade (t_s, dt_s, bpm, measure,
  ghost, kind, free, pressed = key_color != NONE, color, hand, grade).
  `has_result` 1. It never changes after.

## Done when
- `make test-view`, `make check`, `tools/check/scope core/view/ <base>`
