# Game decisions

This game's own choices: UPS, ownership rows, layout changes, exceptions to
rules. One file per decision, `G-NNN-short-name.md`, in the same format as
`rules/decisions/TEMPLATE.md`.

| ID | Decision | Status |
|---|---|---|
| G-001 | Song time comes from the engine's clock (`CMD_TIME`, stamped `CMD_HIT`); 250 UPS | proposed |
| G-002 | Screens and analysis stay in GDScript for now; only the run moves | proposed |
| G-003 | The Godot project stays at the repo root during the conversion | proposed |
| G-004 | Charts are TJA, parsed by `core/chart/` at init; one `core_init` is one run | proposed |
| G-005 | The core runs at 1000 UPS (was 250) | accepted |
| G-006 | Our own chart format `.tkc` (game/CHART_FORMAT.md), one file per difficulty; the core reads it | accepted |
| G-007 | Speed curves (eased `scroll`, per-note speed); maker timing strip + live preview | accepted |
| G-008 | A key is judged by when it was pressed: the bridge's key thread (`TaikoKeys`) | accepted |
| G-009 | A press too late for a note goes to the next one | accepted |
| G-010 | The drum has its own sound output (`TaikoDrum`) | accepted |
| G-011 | Songs from any folders (Settings > Songs); the game builds and caches its own catalog | accepted |
