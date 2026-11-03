# Engine wishlist

Features I want in my own engine. Don't design the engine yet. Every time
Godot (or any engine or game) annoys me or impresses me, add one line here.
After a few games, this list becomes the engine's design.

The core/engine split (`rules/07_engine.md`) means my own engine only has
to implement the same five calls the Godot bridge does. Nothing in `core/`
changes when I switch.

Format: `- [date] [annoyed|impressed] [where] what, and why it matters to me`

## Already free from this architecture (any engine gets these)

- Replays: same build + same seed + same commands = same game (CHECK-3).
- Rewind and snapshots: the whole state is one `memcpy` (MEM-2).
- Headless runs for balance, tests and benchmarks, with no window (CHECK-1).
- Diffable state: the whole game state dumps as text (CHECK-2).
- Swappable engine: the core doesn't know which engine draws it (ENGINE-13).

## Collected

- 
