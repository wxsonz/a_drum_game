class_name Stats
extends CanvasLayer
## Nerd stats (F3), over every screen: the frames actually handed to the compositor (rate,
## 1% low, worst, a frame-time graph), the game loop's own rate, CPU / GPU / present time,
## and what the frame rate settings are. "Max out" and "steady" differ: a high average with
## spiky frame times looks worse than a lower rate that never wobbles, so the graph and the
## 1% low matter more than the fps number.

const GRAPH := 240  ## frames in the graph and in the percentile window
const W := 400.0

var extra := Callable()  ## returns more lines (the player adds its audio clock)
var view := Control.new()
var font: Font
var _ms := PackedFloat32Array()  ## presented-frame intervals, newest last
var _last_present := 0
var _pre := 0
var _submit := 0.0  ## ms from pre-draw to post-draw: the submit, and any wait for the compositor
var _loops := 0
var _loop_hz := 0.0
var _loop_at := 0
var _cpu := 0.0
var _gpu := 0.0
var _agg := {}  ## avg, p99, worst, sd, fps_avg, fps_low (refreshed 4x a second)
var _agg_at := 0
var _mem := {}  ## rss MB, static MB, objects, texture MB: what holds the memory (read at most 2x a second)
var _mem_at := 0


func _ready() -> void:
	layer = 100
	font = SystemFont.new()
	font.font_names = PackedStringArray(["monospace", "DejaVu Sans Mono", "Liberation Mono"])
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.draw.connect(_paint)
	add_child(view)
	visible = false
	RenderingServer.frame_pre_draw.connect(func(): _pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_presented)


func show_stats(on: bool) -> void:
	visible = on
	RenderingServer.viewport_set_measure_render_time(get_tree().root.get_viewport_rid(), on)
	_ms.clear()
	_last_present = 0
	_mem_at = 0  # the memory line is read on the next frame, not a second later


func _presented() -> void:
	if not visible:
		return
	var now := Time.get_ticks_usec()
	_submit = (now - _pre) / 1000.0
	if _last_present > 0:
		_ms.append((now - _last_present) / 1000.0)
		if _ms.size() > GRAPH:
			_ms.remove_at(0)
	_last_present = now
	var vp := get_tree().root.get_viewport_rid()
	_cpu = RenderingServer.viewport_get_measured_render_time_cpu(vp)
	_gpu = RenderingServer.viewport_get_measured_render_time_gpu(vp)


func _process(_delta: float) -> void:
	if not visible:
		return
	_loops += 1
	var now := Time.get_ticks_usec()
	if now - _loop_at >= 500000:
		_loop_hz = _loops * 1e6 / (now - _loop_at)
		_loops = 0
		_loop_at = now
	if now - _agg_at >= 250000 and _ms.size() >= 10:
		_agg_at = now
		_aggregate()
	if now - _mem_at >= 500000:
		_mem_at = now
		_read_mem()
	if Settings.render_due:
		view.queue_redraw()


## The memory numbers, read at most twice a second: RSS from /proc/self/status (the kernel's own
## figure for this process, textures and the driver included), the engine's static memory, and
## how many objects and how much texture memory are alive.
func _read_mem() -> void:
	_mem.rss = 0.0
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f:
		while not f.eof_reached():
			var line := f.get_line()
			if line.begins_with("VmRSS:"):
				_mem.rss = float(int(line.substr(6).strip_edges().split(" ")[0])) / 1024.0
				break
	_mem.static = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	_mem.objects = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_mem.tex = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0


func _aggregate() -> void:
	var sorted := _ms.duplicate()
	sorted.sort()
	var sum := 0.0
	for x in _ms:
		sum += x
	var avg := sum / _ms.size()
	var var_sum := 0.0
	for x in _ms:
		var_sum += (x - avg) ** 2
	var p99: float = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.99))]
	_agg = {"avg": avg, "p99": p99, "worst": sorted[-1], "sd": sqrt(var_sum / _ms.size()), "fps": 1000.0 / avg, "low": 1000.0 / p99}


func _target_ms() -> float:
	return 1000.0 / Settings.render_hz


func _cap_text() -> String:
	var cap := int(Settings.get_v("fps_cap"))
	if Settings.args.has("render-hz"):
		return "%d Hz (--render-hz)" % Settings.render_hz
	return "screen refresh, %d Hz" % Settings.render_hz if cap == 0 else "unlimited" if cap < 0 else "%d" % cap


func _paint() -> void:
	var lines: Array = []
	var verdict := Color("#7cff9a")
	var target := _target_ms()
	if _agg.is_empty():
		lines.append(["measuring...", Color.WHITE])
	else:
		var low_ratio: float = _agg.p99 / target
		var word := "steady"
		if _agg.worst > target * 3.0:
			verdict = Color("#ff6b6b")
			word = "spikes (worst %.0f ms)" % _agg.worst
		elif low_ratio > 1.6:
			verdict = Color("#ffd34d")
			word = "uneven"
		lines.append(["%d fps   %s" % [roundi(_agg.fps), word], verdict])
		lines.append(["frame  avg %.2f  1%%-low %d fps  worst %.1f ms" % [_agg.avg, roundi(_agg.low), _agg.worst], Color.WHITE])
		lines.append(["spread %.2f ms (σ)   target %.2f ms" % [_agg.sd, target], Color.WHITE])
	lines.append(["loop   %d Hz  (a key is read within %.1f ms)" % [roundi(_loop_hz), 1000.0 / maxf(_loop_hz, 1.0)], Color.WHITE])
	lines.append(["cpu %.1f ms   gpu %.1f ms   submit %.1f ms" % [_cpu, _gpu, _submit], Color.WHITE])
	lines.append(["script %.1f ms   draw calls %d   vram %d MB" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576], Color.WHITE])
	lines.append(["mem    rss %.0f MB   static %.0f MB" % [_mem.get("rss", 0.0), _mem.get("static", 0.0)], Color.WHITE])
	lines.append(["objects %d   textures %.0f MB" % [int(_mem.get("objects", 0)), _mem.get("tex", 0.0)], Color.WHITE])
	lines.append(["render cap: %s" % _cap_text(), Color("#9fb0d0")])
	lines.append(["loop cap:   %s" % ("unlimited" if Engine.max_fps == 0 else "%d Hz" % Engine.max_fps), Color("#9fb0d0")])
	if extra.is_valid():
		for l in extra.call():
			lines.append([l, Color("#9fb0d0")])
	var line_h := 17.0
	var graph_h := 70.0
	var text_h := 10.0 + lines.size() * line_h
	var h := text_h + 6.0 + graph_h + 10.0
	var vw := get_viewport().get_visible_rect().size.x
	var x0 := vw - W - 14.0
	view.draw_rect(Rect2(x0, 14, W, h), Color(0, 0, 0, 0.72))
	for i in lines.size():
		view.draw_string(font, Vector2(x0 + 10, 14 + 14 + i * line_h), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, W - 20, 12, lines[i][1])
	# frame-time graph: one bar per presented frame, tall = slow; the line is the target
	var gy := 14.0 + text_h + 6.0
	var top := target * 3.0  # bar height scale: a frame this long fills the graph
	view.draw_rect(Rect2(x0 + 10, gy, W - 20, graph_h), Color(1, 1, 1, 0.05))
	var step := (W - 20.0) / GRAPH
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in _ms.size():
		var ms := _ms[i]
		var bx := x0 + 10 + (GRAPH - _ms.size() + i) * step + step / 2.0
		var bh := minf(graph_h, ms / top * graph_h)
		pts.append(Vector2(bx, gy + graph_h))
		pts.append(Vector2(bx, gy + graph_h - maxf(1.0, bh)))
		var c := Color("#7cff9a") if ms <= target * 1.5 else Color("#ffd34d") if ms <= target * 2.5 else Color("#ff6b6b")
		cols.append(c)  # one colour per bar (line)
	if pts.size() >= 2:
		view.draw_multiline_colors(pts, cols, maxf(1.0, step * 0.9))
	var ty := gy + graph_h - target / top * graph_h
	view.draw_line(Vector2(x0 + 10, ty), Vector2(x0 + W - 10, ty), Color(1, 1, 1, 0.35), 1.0)
