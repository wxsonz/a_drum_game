class_name DebugReport
extends RefCounted
## Per-run debug report, for hunting stutters. Records every frame (interval, time in our
## update and drawing, GPU/CPU render time, the song clock and its corrections, how far the
## notes moved) and every event (keys, clock corrections, branch changes, slow frames, F9
## marks). At the end of a run it writes reports/<time>-<song>.txt (summary) and .csv (frames)
## in the game folder. F9 while playing marks "stutter here"; the summary looks at the
## second before each mark.

const DIR := "res://reports"
const KEEP := 20  ## newest report pairs kept
const SLOW_MS := 12.0  ## a frame this long is listed
const LOOKBACK := 1.5  ## s before an F9 mark that the summary examines

var info := {}
var usec := PackedInt64Array()  ## draw time of each frame
var interval := PackedFloat32Array()  ## ms since the previous frame
var proc := PackedFloat32Array()  ## ms in our _process
var draw := PackedFloat32Array()  ## ms in our _draw
var gpu := PackedFloat32Array()  ## ms GPU render (measured, of a recent frame)
var cpu := PackedFloat32Array()  ## ms CPU render submission
var chart_t := PackedFloat32Array()  ## chart time the frame was drawn at
var clock_err := PackedFloat32Array()  ## ms clock vs mixer reading
var clock_step := PackedFloat32Array()  ## ms the clock was moved this frame
var rejected := PackedByteArray()  ## 1 = mixer reading ignored as a glitch
var events: Array = []  ## [usec, chart_t, kind, text]
var marks: Array = []  ## usec of F9 presses
var path := ""
static var _writing: Array[int] = []  ## CSV-writing tasks not yet waited on (see wait_all)


func begin(fields: Dictionary) -> void:
	info = fields
	info["started"] = Time.get_datetime_string_from_system()
	var vp: RID = (Engine.get_main_loop() as SceneTree).root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	info["godot"] = Engine.get_version_info().string
	info["os"] = "%s %s" % [OS.get_name(), OS.get_version()]
	info["display driver"] = DisplayServer.get_name()
	info["renderer"] = "%s, %s" % [ProjectSettings.get_setting("rendering/renderer/rendering_method"), RenderingServer.get_video_adapter_name()]
	info["vsync"] = ["off", "on", "adaptive", "mailbox"][DisplayServer.window_get_vsync_mode()]
	info["frame cap"] = "%d fps" % Engine.max_fps if Engine.max_fps else "none"
	info["screen"] = "%s at %.0f Hz, scale %.2f" % [DisplayServer.screen_get_size(), DisplayServer.screen_get_refresh_rate(), DisplayServer.screen_get_scale()]
	info["window"] = "%s%s" % [DisplayServer.window_get_size(), {DisplayServer.WINDOW_MODE_FULLSCREEN: " fullscreen", DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN: " exclusive fullscreen"}.get(DisplayServer.window_get_mode(), " windowed")]
	info["audio"] = "%s, %d Hz, sound delay %.1f ms, driver reports %.1f ms" % [AudioServer.get_driver_name(), AudioServer.get_mix_rate(),
		SongClock.latency() * 1000.0, AudioServer.get_output_latency() * 1000.0]
	info["cpu"] = "%s, %d threads" % [OS.get_processor_name(), OS.get_processor_count()]


func frame(t: int, dt_ms: float, proc_ms: float, draw_ms: float, chart: float, clock: SongClock) -> void:
	var vp: RID = (Engine.get_main_loop() as SceneTree).root.get_viewport_rid()
	usec.append(t)
	interval.append(dt_ms)
	proc.append(proc_ms)
	draw.append(draw_ms)
	gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
	chart_t.append(chart)
	clock_err.append(clock.err_ms)
	clock_step.append(clock.step_ms)
	rejected.append(1 if clock.was_rejected else 0)
	clock.step_ms = 0.0
	clock.was_rejected = false


func event(t: int, chart: float, kind: String, text: String) -> void:
	events.append([t, chart, kind, text])


func mark(t: int, chart: float) -> void:
	marks.append(t)
	event(t, chart, "MARK", "F9: stutter seen here")


# ---------- writing ----------

## Writes both files (the frame CSV in the background) and returns the summary's path.
func finish(result: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "-")
	var name := "%s-%s" % [stamp, str(info.get("song", "song")).validate_filename().left(40)]
	path = ProjectSettings.globalize_path(DIR).path_join(name)
	var f := FileAccess.open(path + ".txt", FileAccess.WRITE)
	f.store_string(_summary(result))
	f.close()
	var csv := path + ".csv"
	var cols := [usec, interval, proc, draw, gpu, cpu, chart_t, clock_err, clock_step, rejected]
	wait_all()  # the previous run's CSV, if still going
	_writing.append(WorkerThreadPool.add_task(func(): _write_csv(csv, cols)))
	_prune()
	return path + ".txt"


## Wait for (and release) CSV writers: Godot needs every task waited on, and quitting
## mid-write would cut the file short.
static func wait_all() -> void:
	for t in _writing:
		WorkerThreadPool.wait_for_task_completion(t)
	_writing.clear()


static func _write_csv(file: String, c: Array) -> void:
	var lines := PackedStringArray(["usec,interval_ms,process_ms,draw_ms,gpu_ms,cpu_render_ms,chart_s,clock_err_ms,clock_step_ms,reading_ignored"])
	for i in c[0].size():
		lines.append("%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.4f,%.2f,%.3f,%d" % [c[0][i], c[1][i], c[2][i], c[3][i], c[4][i], c[5][i], c[6][i], c[7][i], c[8][i], c[9][i]])
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()


func _prune() -> void:
	var d := ProjectSettings.globalize_path(DIR)
	var txt := Array(DirAccess.get_files_at(d)).filter(func(x): return x.ends_with(".txt"))
	txt.sort()
	while txt.size() > KEEP:
		var old: String = txt.pop_front()
		DirAccess.remove_absolute(d.path_join(old))
		DirAccess.remove_absolute(d.path_join(old.get_basename() + ".csv"))


## first frame after the run's start-up (loading the first frames is always slow)
func _settled() -> int:
	for i in usec.size():
		if usec[i] - usec[0] > 250000:
			return i
	return usec.size()


static func _pct(a: Array, p: float) -> float:
	return a[clampi(int(a.size() * p), 0, a.size() - 1)] if a.size() else 0.0


func _summary(result: String) -> String:
	var out := PackedStringArray()
	out.append("Taiko Practice debug report")
	out.append("=".repeat(60))
	for k in info:
		if not k.begins_with("_"):
			out.append("%-16s %s" % [k, info[k]])
	out.append("result           " + result)
	out.append("(the first 0.25 s of the run, start-up, is left out of the analysis; the .csv has every frame)")
	var n := usec.size()
	if n < 40:
		out.append("\n(no frames recorded)")
		return "\n".join(out)
	var secs := (usec[n - 1] - usec[0]) / 1e6

	# frames
	var iv := Array(interval.slice(_settled()))
	iv.sort()
	out.append("\nFRAMES")
	out.append("%d frames in %.1f s (%.0f fps). Interval median %.2f ms, 90%% %.2f, 99%% %.2f, max %.1f ms." % [
		n, secs, n / secs, _pct(iv, 0.5), _pct(iv, 0.9), _pct(iv, 0.99), iv[-1]])
	var over := func(ms): return iv.filter(func(x): return x > ms).size()
	out.append("Over 8 ms: %d   over 12 ms: %d   over 16.7 ms: %d   over 33 ms: %d" % [over.call(8.0), over.call(12.0), over.call(16.7), over.call(33.0)])
	var pr := Array(proc)
	pr.sort()
	var dr := Array(draw)
	dr.sort()
	var gp := Array(gpu)
	gp.sort()
	out.append("Typical frame: our update %.2f ms, our drawing %.2f ms, GPU %.2f ms (99%%: %.2f / %.2f / %.2f)." % [
		_pct(pr, 0.5), _pct(dr, 0.5), _pct(gp, 0.5), _pct(pr, 0.99), _pct(dr, 0.99), _pct(gp, 0.99)])

	# note motion: did the chart time advance evenly between drawn frames?
	var speed: float = info.get("_speed", 1.0)
	var jerky := []
	for i in range(_settled(), n):
		var real := (usec[i] - usec[i - 1]) / 1e6
		if real <= 0.0 or chart_t[i - 1] < -100.0:
			continue
		var moved := chart_t[i] - chart_t[i - 1]
		var off_ms := (moved - real * speed) * 1000.0
		if absf(off_ms) > 1.0:
			jerky.append("  %7.2f s  notes jumped %.1f ms %s" % [chart_t[i], absf(off_ms), "ahead" if off_ms > 0 else "back"])
	out.append("\nNOTE MOTION")
	out.append("Frames where the notes jumped by more than 1 ms of song: %d%s" % [jerky.size(), " (clock corrections)" if jerky.size() else " (motion follows real time)"])
	out.append_array(PackedStringArray(jerky.slice(0, 15)))

	# clock
	var steps := Array(clock_step).filter(func(x): return x != 0.0)
	var rej := 0
	for r in rejected:
		rej += r
	var err := Array(clock_err).slice(n / 10)
	err.sort()
	out.append("\nSONG CLOCK")
	out.append("Clock vs mixer: median %+.1f ms, 5%% %+.1f, 95%% %+.1f ms. Mixer readings ignored as glitches: %d (%.2f%%)." % [
		_pct(err, 0.5), _pct(err, 0.05), _pct(err, 0.95), rej, 100.0 * rej / n])
	var big := steps.filter(func(x): return absf(x) > 0.5)
	out.append("Clock nudged (at most 0.5%% faster/slower) on %d frames; single moves over 0.5 ms: %d. Line-up and stalls are under EVENTS." % [steps.size(), big.size()])

	# slow frames, with where the time went
	out.append("\nSLOW FRAMES (> %d ms)" % SLOW_MS)
	out.append("  song time   interval   our update   our drawing   GPU    elsewhere")
	var slow := 0
	for i in range(_settled(), n):
		if interval[i] > SLOW_MS:
			slow += 1
			if slow <= 40:
				var ours := proc[i] + draw[i]
				out.append("  %8.2f s  %7.1f ms  %8.1f ms  %9.1f ms  %5.1f  %6.1f ms" % [chart_t[i], interval[i], proc[i], draw[i], gpu[i], maxf(0.0, interval[i] - ours)])
	if slow == 0:
		out.append("  none")
	elif slow > 40:
		out.append("  … %d more (all in the .csv)" % (slow - 40))
	out.append("  'elsewhere' = time outside our code: the engine, the GPU driver, the compositor, or the")
	out.append("  system pausing the game. Large 'our' times point at the game's own work.")

	# F9 marks
	out.append("\nF9 MARKS (looking %.1f s back from each)" % LOOKBACK)
	if marks.is_empty():
		out.append("  none (press F9 when you see a stutter)")
	for m in marks:
		var lo: int = m - int(LOOKBACK * 1e6)
		var found := []
		for i in n:
			if usec[i] >= lo and usec[i] <= m:
				if interval[i] > 8.0:
					found.append("frame %.1f ms (our %.1f, GPU %.1f)" % [interval[i], proc[i] + draw[i], gpu[i]])
				if absf(clock_step[i]) > 0.5:
					found.append("clock moved %+.1f ms" % clock_step[i])
		for e in events:
			if e[0] >= lo and e[0] <= m and e[2] in ["CLOCK", "BRANCH", "SLOW"]:
				found.append("%s %s" % [e[2].to_lower(), e[3]])
		var ct := 0.0
		for e in events:
			if e[0] == m:
				ct = e[1]
		out.append("  at %.2f s: %s" % [ct, "; ".join(found) if found.size() else
			"nothing slow inside the game: frames were on time and the clock steady, so the hitch was after the game (display/compositor) or in the sound"])

	# events
	out.append("\nEVENTS")
	var keys := 0
	for e in events:
		if e[2] == "KEY":
			keys += 1
			continue
		out.append("  %8.2f s  %-6s %s" % [e[1], e[2], e[3]])
	out.append("  (%d key presses, listed under KEYS)" % keys)
	out.append("\nKEYS  (song time, key, judged, ms early-/late+)")
	for e in events:
		if e[2] == "KEY":
			out.append("  %8.3f s  %s" % [e[1], e[3]])
	return "\n".join(out) + "\n"
