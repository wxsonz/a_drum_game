# CONTRACT: engine/godot/ (the bridge)

## Job
Four GDExtension classes. `TaikoCore` wraps the five calls: it copies
commands into the core and the view out into Godot types, and writes the
replay log. No game rules, no math (ENGINE-10). `TaikoAudio` decodes a
whole song to PCM for the chart maker's TIMING mode (card audio-decode,
human OK 2026-11-06): a waveform zoomable to single samples and hit
onsets, without ffmpeg. `TaikoKeys` knows when each key was really
pressed (G-008). `TaikoDrum` plays the short sounds on an output of its
own (G-010); `drum_out.c` under it is plain C on PipeWire.

## Files
`engine/godot/bridge/*.cpp|.h` (plain, C-like C++),
`engine/godot/bridge/third_party/` (vendored single-file decoders —
stb_vorbis, dr_mp3, dr_wav; pinned commits and licences in its
README.md; our glue there is `decoders.h|.c`), `engine/godot/Makefile`,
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
  alternate, autoplay, from_s = 0.0, to_s = 0.0)` (with a time span,
  to_s > from_s, its log line ends with from_s and to_s), `stop()`, `time(audio_s)`, `hit(color, hand,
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

## TaikoAudio (RefCounted). Whole-song PCM for the maker's TIMING mode.
One song alive per instance; `open` frees the previous one.
- **A1** `open(path: String) -> bool`: reads the file (plain stdio),
  sniffs the format from the bytes (`RIFF`/`WAVE` = wav, `OggS` = ogg,
  `ID3` or an MP3 frame sync = mp3, anything else fails), and decodes the
  whole file to mono float32 (the mean of the channels) at the file's
  own rate with the vendored decoders. Then builds the min/max pyramid
  (A5) and the onsets (A6). Returns false and sets `error()` on failure.
  `open` converts its String argument and then touches no Godot object
  until it returns — decode, pyramid and onsets are plain C over
  malloc'd memory — so it can run inside a WorkerThreadPool task (the
  caller keeps the instance alive and reads the results on the main
  thread). Measured 0.4–1.4 s for library songs of 74–289 s (ogg and
  mp3): seconds, not frames — the caller threads it.
- **A2** `error() -> String`: why the last `open` failed, "" if it did
  not. Main thread only.
- **A3** `rate() -> int` (the file's own rate), `length() -> int` (mono
  samples). These are the same numbers a .tkc's `rate` and `offset`
  count in (CHART_FORMAT section 2): verified against Godot's own stream
  length for 20 library songs including both mp3s, worst difference
  0.000008 s.
- **A4** `samples(from: int, count: int) -> PackedFloat32Array`: the
  exact samples `[from, from + count)`, clamped to the file. Bit-exact
  round trip for a written float32 wav and a 16-bit wav.
- **A5** `peaks(level: int, from: int, count: int) ->
  PackedFloat32Array`: min/max pairs for drawing at any zoom, built once
  at `open`. A pair at level L covers `2^(L + 1)` samples of the song
  (level 0 pairs cover 2 samples, each level up pairs two pairs below).
  Returns `2 * count` floats `min0, max0, min1, max1, ...` starting at
  pair `from`; `from`/`count` are clamped. Every level is exact:
  verified at every level against `samples()` (full for a 1.5 s sine,
  chain over the whole pyramid plus 300 sampled pairs per level for a
  3.8 M-sample song).
- **A6** `onsets() -> PackedInt64Array`: sample positions of hits.
  Spectral flux with an adaptive threshold: STFT of a Hann window (1024
  samples, hop = rate / 100, i.e. 10 ms), magnitudes, half-wave
  rectified difference summed over bins 2..N/2. A frame is an onset
  when it is a local maximum over +-2 frames, above the median of the
  flux over +-0.2 s plus a tenth of the global mean flux, and at least
  50 ms after the previous onset; the reported sample is the frame's
  window centre (a flux peak lags the attack by up to one window).
  No tuning to any one song; the share of chart notes with an onset
  within 15 ms over 20 TJA songs is in the card's report.
- **A7** `flux() -> PackedFloat32Array`: the spectral flux envelope
  (computed during find_onsets, 100 frames a second: hop = rate / 100).
- **A8** `drift_fit(points_t: PackedFloat64Array, points_q: PackedFloat64Array) -> Dictionary`:
  straight-line trend search of chart times against onsets, returning `a`
  (offset error in seconds) and `slope` (seconds per quarter note). Grid
  search over `a` in [-0.100, +0.100] s and `slope` in [-0.008, +0.008] s/q
  with precomputed onset binning and iterative least-squares refinement.
  Static method `drift_trend(points_t, points_q, onsets, rate)` provides
  the same search for callers holding onsets directly.
- **A10** Static `stretch(path: String, rate: float) -> AudioStreamWAV`: the
  song at `rate` x its tempo with its pitch kept (WSOLA on the stereo
  decode, 16-bit stereo at the file's rate), to be played at 1x; null when
  the file can't be read. Plain C until the stream is made, so it may run
  on a worker thread. Used for TEMPO speed (scripts/stretch.gd caches it).
- **A9** Memory: mono 4 bytes per sample plus the pyramid (2x that)
  ≈ 96 MB for a 3-minute 44.1 kHz song; onsets 8 bytes each; flux 4 bytes
  per 10 ms frame (≈ 72 KB for 3 minutes). One song alive at a time per
  instance.

## TaikoKeys (RefCounted). When a key went down (G-008).
- **K1** `start(display_handle: int) -> bool`: listens to the keyboard on
  Godot's `wl_display` (`DisplayServer.window_get_native_handle(
  DISPLAY_HANDLE)`; only under Wayland), on its own queue and thread.
  False when there is nothing to listen to. Only focused keys arrive, as
  for Godot itself; no permission is needed.
- **K2** A press is stamped with the compositor's time (CLOCK_MONOTONIC in
  whole ms) plus 0.5 ms, never after it arrived here. A stamp in the future
  or 100 ms old is another clock: then the arrival is the moment.
- **K3** `age(physical_keycode: int) -> int`: how many usec ago the oldest
  press of that key nobody asked for went down, and takes it. 0 when none
  is known (a key not in the table, or Godot was first: the press still on
  its way is then dropped, never taken for the next one). Ask once per
  press. Presses not asked for within 60 ms are dropped.
- **K4** At most 64 presses wait; when full, the oldest is dropped.
- **K6** `sounds(slot_of_key: Dictionary)` (physical key -> `TaikoDrum`
  slot) and `arm(on: bool)`: while armed, a press of one of those keys
  starts its slot at once, on the key thread. `sounded() -> bool`: whether
  the press the last `age` handed out was started so (the caller then
  plays nothing). Disarmed at first.
- **K5** `stop()`: ends the thread; call it before Godot closes the
  connection (`Settings._exit_tree`).

## TaikoDrum (RefCounted). Short sounds, soon (G-010).
One output per process: make one instance.
- **D1** `start(frames: int) -> bool`: a PipeWire output (48 kHz stereo
  float) asking for blocks of `frames`, with its own thread. False when
  there is no PipeWire.
- **D2** `sample(slot: int, frames: PackedVector2Array)`: a copy of the
  48 kHz stereo frames into slot 0..127; empty clears it. A sound of that
  slot still playing is cut.
- **D3** `play(slot: int)`: starts it in the next block, over what plays;
  32 at once, then the oldest gives way. An empty slot plays nothing.
- **D4** `gain(value: float)`: 0..1, on everything; the sum is clipped.
- **D5** `stop()`: closes the output and frees the samples. A key thread
  still running may call it meanwhile: nothing plays.

## Done when
- `make -C engine/godot`, and `godot --headless --path . --script
  res://tests/bridge_test.gd` (QA writes it) passes, `make check`,
  `tools/check/scope engine/godot/ <base>`
