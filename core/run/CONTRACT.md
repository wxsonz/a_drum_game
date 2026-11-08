# CONTRACT: core/run/

## Job
Starts the run from `CMD_START`, keeps its song time, and ends it.

## Owns (writes)
`t_run` (`state/state_run.h`). No queues.

## Reads (const)
`input.start`, `has_start`, `stop`, `has_now`, `now_audio_s`; `chart`;
`data.play`. Read functions: `chart_course`, `chart_measure`
(`chart/chart_read.h`), `data_clear_pct` (`data/data_read.h`).

## Update functions
- `run_update`: right after `input_update` (TICK.md row 2).

## Source (CONVERT-8)
`scripts/player.gd`: `setup` (course), `start` (span), `_process` (end),
`_input` (Esc), `chart_now`.

## Behaviours
- **B1** Every tick starts with `started_now` and `ended_now` 0.
- **B2** In `RUN_WAITING` with `has_start`: `course` is the last course
  whose name equals `start.course`, or is `Edit` when `start.course` is
  `Ura`; 0 when none matches. `from` = max(1, start.from); `to`, `speed`,
  `alternate`, `autoplay` copied; `offset_s` = offset_ms / 1000.0.
  `from_s`, `to_s` copied when start.to_s > start.from_s (a time span),
  else both 0.
- **B3** On that start: `start_s` = t of the first course measure with
  m >= from (the course's first measure when none) minus (`play.lead_s` +
  `start.extra_lead_s`). `end_s` = course end_s + `play.end_pad_s`, or,
  when to > 0, the t of the first measure with m > to (if there is one).
  With a time span (to_s > from_s): start_s = from_s minus the same lead,
  and end_s = to_s.
  `start_audio_s` = start_s - chart.offset_s. `now_s` = start_s.
  `clear_pct` = `data_clear_pct(base)`, or of the name when base is empty.
  `phase` = PLAYING, `started_now` 1. `has_now` on this tick is ignored.
- **B4** In PLAYING, on later ticks with `has_now`: `now_s` =
  now_audio_s + chart.offset_s.
- **B5** Then, in PLAYING (the start tick included, right after B3): with `input.stop`: phase OVER, `forfeit` 1,
  `ended_now` 1. Else when now_s > end_s + `play.over_pad_s`: phase OVER,
  `ended_now` 1.
- **B6** `has_start` outside WAITING and `stop` outside PLAYING are
  ignored. In OVER nothing changes but B1.

## Invariants (asserted)
- `course < chart.course_count`, `phase < RUN_PHASE_COUNT`

## Done when
- `make test-run`, `make check`, `tools/check/scope core/run/ <base>`
