# CONTRACT: core/score/

## Job
Turns this tick's judgements into the run's numbers: counts, combo, gauge,
score, slips, per-measure counts, timing, and the final figures.

## Owns (writes)
`t_score` (`state/state_score.h`). Queues and lists:
- `score.judged` (cap 512): this tick's judgements with combo and slip,
  emptied at the start of `score_update`; one per `judge.judged` item.
- `score.marks`, `score.errs_s` (cap NOTE_CAP): grow over the run; at most
  one per note, so they can't overflow.

## Reads (const)
`judge.judged`, `judge.drums` (this tick's), `route` (free, hit_count),
`run` (alternate, ended_now, forfeit, clear_pct), `chart`, `data.judge`,
`data.play`. Read functions: `chart/chart_read.h`, `data_judge`.

## Update functions
- `score_update`: after branch, before view (TICK.md row 7).

## Source (CONVERT-8)
`scripts/player.gd` `_judge`, `summary`, `_finish`;
`scripts/history.gd` `timing_hist`.

## Behaviours (doubles, in this order of operations)
- **B1** First `total` = max(1, route.hit_count).
- **B2** For each `judge.judged` item, in order: its grade's count + 1.
  BAD: `combo_lost` = combo, combo = 0. Else combo + 1, `max_combo` =
  max, combo_lost = 0. `gauge` = clamp(gauge + row.gauge * 100.0 /
  total, 0, 100).
- **B3** Slip, only if `run.alternate`, hand != NONE, `last_hand` != NONE
  and not `route.free[note]`: `checked` + 1, and if hand == last_hand,
  `slips` + 1 and slip = 1. Then `last_hand` = hand (NONE after a miss).
- **B4** A mark {note t_s, 0} for BAD, else {t_s, 1} for a slip. The
  note's measure: `m_good`/`m_ok`/`m_bad` + 1, and `m_slip` + 1 on a slip.
  `errs_s` gets dt when pressed and not BAD. Push the `score.judged` item.
- **B5** Each `judge.drums` item: `drum` + 1.
- **B6** Every tick: `points` = round((good.points * good + ok.points *
  ok + bad.points * bad) / (good.points * total) * score_max) + drum *
  drum_points (`round` halves away from 0). `gauge_shown` =
  floor(gauge / 0.1 + 0.5) * 0.1 (Godot's `snappedf`).
- **B7** On `run.ended_now`, after B1-B6: `final` 1. mean_s = sum / n and
  sd_s = sqrt(sum of pow(e - mean, 2.0) / n) over `errs_s` (0 with none).
  `hist`: for each err, b = (int)((e + R) / (2 * R) * 40), R =
  hist_range_s, counted when 0 <= b < 40. `cleared` = not forfeit and
  gauge_shown >= clear_pct.

## Invariants (asserted)
- `gauge` within 0..100, `marks_count <= NOTE_CAP`

## Done when
- `make test-score`, `make check`, `tools/check/scope core/score/ <base>`
