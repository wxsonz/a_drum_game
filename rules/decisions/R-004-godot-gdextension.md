# R-004 Godot through GDExtension (godot-cpp)

- Date: 2026-11-04
- Status: proposed

## Decision
The Godot bridge is a GDExtension written with godot-cpp, in plain C-like
C++. One class wraps the five core calls. GDScript is only for scenes and UI
wiring.

## Why
GDExtension loads the C core straight into Godot: it is fast and the
standard route. Godot's docs discourage the raw C API (verbose, fragile
across versions). godot-cpp is the officially supported binding. The bridge
is small and written once. A separate process talking over pipes would be
more Unix-like, but it is awkward for real-time games. Moving logic into
GDScript would be slower, because GDScript is interpreted. What matters
for speed is crossing the bridge rarely, with whole arrays.

## Rules affected
ENGINE-3, ENGINE-8.
