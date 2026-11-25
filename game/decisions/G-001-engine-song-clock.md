# G-001 Song time comes from the engine's clock

- Date: 2026-11-04
- Status: proposed (the human chose this option); the key stamp changed by G-008

## Decision
The engine side owns the song clock (`scripts/song_clock.gd`: the audio
position being *heard*). Before every tick it sends `CMD_TIME audio_s`, and
every drum key arrives as `CMD_HIT color hand audio_s`, stamped the moment
the key reached the game. The core runs at a fixed UPS (1000, G-005), but it never
derives song time from `tick × dt`. All times inside a run are song seconds
in `double`, taken from those commands and from the chart.

The view gives notes and barlines in chart seconds, and the engine places
them on the lane with its own clock every frame. It doesn't blend two ticks
(TICK-6). Notes move linearly in time, so this is the same thing at a finer
step.

## Why
The point of the game is timing to about 1 ms. Key presses are stamped in
`_input` at the microsecond; a tick-based clock would round them to the
tick and drift from the audio mixer. The mixer, latency and calibration are
engine and hardware facts (ENGINE-7: engine-owned results come back as
commands), so replays still hold everything: the same commands give the
same run.

Given up: TICK-8 (durations counted in ticks) inside a run. The tick count
is only a step counter. Judgement windows, lead-in and branch timing are
seconds of song time, as in the old code, so the port stays exact.

## Rules affected
TICK-6 (no blending: the engine draws from its own clock), TICK-8 (song
time in `double` seconds from commands), ENGINE-4 (no prev/current draw
arrays).
