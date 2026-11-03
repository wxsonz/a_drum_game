# R-014 Fixed tick by default; Godot's physics loop drives the core

- Date: 2026-11-04
- Status: proposed
- Replaces: R-007

## Decision
Every game uses a fixed tick, with UPS chosen per game. With Godot,
`core_tick` runs in `_physics_process` at Godot's Physics Ticks per Second.
A variable tick needs a G decision, and then `dt` enters the core as a
command. Time is counted in ticks.

## Why
R-007 said action games on engine physics should use a variable tick. But
Godot's physics is itself fixed-step (60 per second by default, at most 8
steps per frame), so driving the core from it gives a fixed tick for free,
including the catch-up loop and the step cap. Sending `dt` as a command
keeps variable-tick replays working with no special format. Adding `dt`
into a float clock drifts by 45 seconds in 4 hours (tested), so time is an
integer tick count.

## Rules affected
TICK-2, TICK-6, TICK-7, TICK-8, ENGINE-5.
