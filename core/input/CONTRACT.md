# CONTRACT: core/input/

## Job
Turns the inbox into this tick's start, stop, song time and hits.

## Owns (writes)
`t_input` (`state/state_input.h`). Queues:
- `input.cmds` (cap 256): the inbox, filled by `input_push` between ticks;
  when full, drop and count in `input.cmds_dropped`.
- `input.hits` (cap 64): this tick's drum hits; when full, drop and count in
  `input.hits_dropped`.

## Reads
Only its inbox.

## Functions
- `input_push` (core_cmd only): append one command to `cmds`.
- `input_update`: first in the tick order (TICK.md row 1).

## Behaviours
- **B1** `input_update` first clears `hits_count`, `has_start`, `stop` and
  `has_now`, then reads `cmds` in order and empties it (`cmds_count` 0).
- **B2** `CMD_START`: copies course (always 0-terminated), from, to, speed,
  offset_ms, extra_lead_s, from_s, to_s, alternate, autoplay into `input.start` and sets
  `has_start`. Only the first `CMD_START` of a tick counts.
- **B3** `CMD_TIME`: `now_audio_s` = its audio_s, `has_now` 1. The last
  one of the tick wins.
- **B4** `CMD_HIT` with color DON or KA: appended to `hits` (audio_s,
  color, hand). Other colors are ignored.
- **B5** `CMD_STOP`: `stop` 1. The `CMD_HIT`s after it in the same tick are
  ignored (the old game ended the run on Esc, before later keys).
- **B6** `CMD_NONE` and unknown types are ignored.
- **B7** Full `cmds` or `hits`: the item is dropped and its `_dropped`
  counter goes up by one. Dropped counters are never reset.

## Invariants (asserted)
- `cmds_count <= INPUT_CMD_CAP`, `hits_count <= INPUT_HIT_CAP`

## Done when
- `make test-input`, `make check`, `tools/check/scope core/input/ <base>`
