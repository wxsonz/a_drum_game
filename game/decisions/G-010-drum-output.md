# G-010 The drum has its own sound output

- Date: 2026-11-26
- Status: accepted (the human, 2026-11-26)

## Decision
- The short sounds (drum keys, the skin's) play through the bridge's own
  PipeWire output (`TaikoDrum`, contract D1-D5), in blocks of 128 frames.
  The song and the rest stay in Godot's mixer.
- While a run is on, the key thread starts a drum key's sound itself
  (K6). Godot's `_input` then doesn't play it again.
- Without it (no PipeWire, a mixer not at 48 kHz, `--no-drum-out`) Godot
  plays them, as before.
- The block makes the whole sound server quicker, so the song is heard
  5.8 ms sooner; `SongClock` takes that off while the output is open.

## Why
A drum sound was heard 33-36 ms after its key went down (29-40), because
it waited for the loop, Godot's next mix, the driver's queue and a
256-frame block. Measured with 40 injected presses, twice each way, in the
game: now 4-5 ms (3-8). No gap in a 20 s tone at 0, 32 and 64 busy loops.

Given up: Linux with PipeWire only (the rest falls back). The bridge links
libpipewire. Godot's bus effects don't reach these sounds (there are none
on Drum).

## Rules affected
`engine/godot/CONTRACT.md` (K6, D1-D5), `game/OWNERSHIP.md` (audio).
