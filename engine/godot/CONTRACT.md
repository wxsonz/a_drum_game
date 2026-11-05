# CONTRACT: engine/godot/ (the bridge)

## Job
A GDExtension class, `TaikoCore`, that wraps the five calls: it copies
commands into the core and the view out into Godot types, and writes the
replay log. No game rules, no math (ENGINE-10).

## Files
`engine/godot/bridge/*.cpp|.h` (plain, C-like C++), `engine/godot/Makefile`,
`engine/godot/taiko.gdextension`, `engine/godot/get_godot_cpp.sh`
(fetches godot-cpp into `engine/godot/godot-cpp/`, not in git; bindings
from `godot --dump-extension-api` for Godot 4.7). Built into
`engine/godot/bin/`, linked with `build/libcore.a` (ENGINE-12).

## TaikoCore (RefCounted). Names are the C field names.
- **B1** `open(files: Dictionary, chart_path: String, log_dir: String) ->
  String`: files maps `judge.csv`, `course.csv`, `play.csv`, and `chart.tja`
  or `chart.tkc` (G-006: by the file's first line, `taiko-chart 1` = .tkc)
  to PackedByteArray. Frees any earlier block, allocates
  `core_memory_size()`, `core_init` (seed 0, ups 1000, G-005). Returns "" or the
  error text. With log_dir != "", starts `<log_dir>/replay-YYYYMMDD-HHMMSS
  .txt` (never over an existing file: then `-1`, `-2`... before `.txt`): `build <BUILD_ID>`, `seed 0`, `chart <chart_path>`. The caller passes
  chart_path as a file path tools/run can read (globalized, not `res://`).
- **B2** `start(course, from, to, speed, offset_ms, extra_lead_s,
  alternate, autoplay)`, `stop()`, `time(audio_s)`, `hit(color, hand,
  audio_s)` (color 1 don 2 ka, hand 1 L 2 R): one `core_cmd` each, and one
  log line `<ticks run so far> CMD_...` in the tools/run replay format,
  doubles printed `%.17g`.
- **B3** `tick()`: `core_tick`.
- **B4** `state() -> Dictionary`: every scalar of `t_view` (strings as
  String), `density` (PackedFloat64Array) and `span0_s`, `span1_s`.
- **B5** `notes()`, `bars() -> Dictionary` of packed arrays, one key per
  member (PackedFloat64Array for doubles, PackedInt32Array otherwise),
  `notes_count` / `bars_count` long.
- **B6** `events() -> Array` of Dictionary, every member of each event.
  The caller reads it after every tick (ENGINE-5).
- **B7** `marks(from: int) -> Dictionary`: `t_s`, `slip` for marks
  `[from, marks_count)`.
- **B8** `result() -> Dictionary`: empty without `has_result`; else every
  scalar, `hist`, `m_good` `m_ok` `m_bad` `m_slip` (index = measure),
  `route`, and `rows` (a Dictionary of packed arrays).

## Done when
- `make -C engine/godot`, and `godot --headless --path . --script
  res://tests/bridge_test.gd` (QA writes it) passes, `make check`,
  `tools/check/scope engine/godot/ <base>`
