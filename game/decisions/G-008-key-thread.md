# G-008 A key is judged by when it was pressed

- Date: 2026-11-26
- Status: accepted (the human, 2026-11-26)

## Decision
- `CMD_HIT`'s `audio_s` is the audio time of the key's press, not of the
  moment Godot delivered it. The core and its commands don't change.
- The bridge has a class `TaikoKeys` (contract K1-K5): a second listener on
  Godot's own Wayland connection, with its own queue and thread, that keeps
  when each key went down. Godot still delivers the key; the engine side
  asks when it happened (`Settings.pressed_usec`).
- Play, calibration and the skin page's lane all ask there, so a
  calibrated offset and the runs it is used for share one timing.
- Without it (not Wayland, or it didn't start, or a key it doesn't know)
  the moment is the delivery, as before. `--no-key-thread` forces that.

## Why
Godot hands keys over once per main loop, so a key pressed while a frame is
drawn waits for it. Measured (400 injected presses, 2560x1440 at 240 Hz,
the human's settings): 0.9 ms late in the middle, 5.1 ms at 99%, 5.7 ms at
worst; on the stress chart 1.2 / 5.3 / 7.6 ms. With the thread: within
+-0.5 ms on both. A faster loop doesn't help (unlimited: 5.5 ms at worst).
osu!lazer reads keys on a thread that never waits for drawing; Godot's
loop can't be split like that, so the press carries its own time instead.

Rejected: reading `/dev/input` (needs the `input` group, and sees keys
meant for other windows); patching Godot (a build of our own to keep up).

Given up: nothing is *handled* sooner. The drum sound and the hit effects
still wait for the loop. The bridge now links libwayland-client.

## Rules affected
G-001 ("stamped the moment the key reached the game" is now "when the key
was pressed"). `game/OWNERSHIP.md` (input mapping), `engine/godot/CONTRACT.md`.
