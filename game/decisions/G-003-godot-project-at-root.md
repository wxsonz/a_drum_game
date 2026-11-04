# G-003 The Godot project stays at the repo root during the conversion

- Date: 2026-11-04
- Status: proposed

## Decision
`project.godot`, `main.tscn`, `scripts/` and the old GDScript tests in
`tests/*.gd` stay where they are. The GDExtension bridge lives in
`engine/godot/bridge/`, its built library in `engine/godot/bin/` (inside
`res://`, so Godot loads it), and `engine/godot/taiko.gdextension` points at
it. Moving the project into `engine/godot/` is a separate change once the
conversion is `finished`.

## Why
Every old path assumes the root: `res://..` is the folder holding
`taiko_library` and `taiko_sim`, `reports/` is written next to the
project, `data/ratings.json` is read from `res://data/`. Moving now would
break CONVERT-1 for no gain. The new tests use `tests/<system>/` and
`tests/game/`, which don't collide with the old `tests/*.gd`.

## Rules affected
LAYOUT-9 (layout change, this decision), `rules/02_layout.md` tree for
`engine/godot/`.
