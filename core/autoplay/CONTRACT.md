# CONTRACT: core/autoplay/

## Job
When autoplay is on, hits every note on time and mashes balloons.

## Owns (writes)
`t_autoplay` (`state/state_autoplay.h`). Queue:
- `autoplay.hits` (cap 64): this tick's hits in chart time; when full,
  drop and count in `autoplay.hits_dropped`.

## Reads (const)
`run` (phase, autoplay, now_s, speed), `route` (order, version, hand),
`judge.grade` (last tick's), `chart`, `data.play.auto_balloon_s`.
Read functions: `chart/chart_read.h`.

## Update functions
- `autoplay_update`: after route, before judge (TICK.md row 4).

## Source (CONVERT-8)
`scripts/player.gd` `_process`, the `if autoplay:` part.

## Behaviours
- **B1** First `hits_count` = 0. Nothing more unless `run.autoplay` and
  phase PLAYING.
- **B2** Balloon: the first note in route order with kind BALLOON,
  has_end and t_s <= now_s <= end_s. If `mashing` is 0 or `mash_note` is
  another note, or (now_s - mash_s) / speed > auto_balloon_s: push
  {t_s now_s, DON, RIGHT}, `mash_note` = it, `mash_s` = now_s,
  `mashing` 1. With no such balloon, `mashing` = 0.
- **B3** Notes: when `route.version != route_seen`: `next` = 0 and
  `route_seen` = version. Then walk `route.order` from position `next`:
  skip notes that aren't hit notes; stop at the first hit note with
  t_s > now_s; for each other one, push {its t_s, `chart_kind_color`,
  `route.hand[note]`} if `judge.grade[note]` is NONE. `next` ends at the
  position where the walk stopped.
- **B4** Balloon hits come before note hits in the queue.
- **B5** Full queue: drop and count; `next` still moves on.

## Unlike the old code (MIGRATION.md, bug row 1)
The old game mashed every balloon on screen at 70 ms of wall time. Here
only the first balloon is mashed, in song seconds divided by speed.

## Done when
- `make test-autoplay`, `make check`, `tools/check/scope core/autoplay/ <base>`
