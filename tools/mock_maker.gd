extends SceneTree
## Mockups of the chart maker's TIMING mode (and its deepest zoom), 1280x720 PNGs, in the shared
## four-mode frame the manager fixed: a paper header band with the song's skewed title slab at
## 0..330 and the mode bar at x 350, the mode line at y 72..112, the content at y 120..668, the
## whole-song strip at y 676..712. Every other shape is a plain rectangle; colour comes only from
## the course (the level colour) and ink / paper / grey.
##
##   MOCK_ONLY=timing MOCK_OUT=DIR godot --path . --display-driver x11 --script res://tools/mock_maker.gd
##   (under xvfb-run: it needs a renderer to take the pictures; the task card's memory limit and
##   a throw-away XDG_DATA_HOME)
##
## The data is one real song, a COPY under reports/maker_modes/ (its .tja, its audio, and a .tkc
## built from the .tja with TjaToTkc and read back through TkcRead); the library is only read.
## The waveform and the onsets come from the audio itself: the .ogg is decoded with ffmpeg (raw
## 32-bit float, mono, at the chart's rate) and peaks and onsets are read off those samples.
## The tempo and the offset on screen are the mapper's typed values (a wrong pair, which is what
## the mode is for): the drift graph and the suggestion are measured against the real onsets.

const OUT_W := 1280
const OUT_H := 720
const SONG := "Playback Part 2"
const COURSE := "oni"
const TYPED_BPM := 124.31  ## what the mockup's mapper typed (the audio is 124.00)
const TYPED_OFF := 8.325  ## s (90 ms late: the hit at bar 1 falls above bar 1, in the head row)

var _theme
var _browser


func _initialize() -> void:
	var out := OS.get_environment("MOCK_OUT")
	var base := ProjectSettings.globalize_path("res://")
	if out == "":
		out = base.path_join("reports/mockups")
	DirAccess.make_dir_recursive_absolute(out)
	_browser = load("res://scripts/browser.gd")
	_theme = root.get_node("Palette")
	await process_frame
	var d := _data()
	if d.is_empty():
		printerr("no data")
		quit(1)
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(OUT_W, OUT_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var sheet := Sheet.new()
	sheet.th = _theme
	sheet.d = d
	sheet.look = load("res://scripts/maker/maker_look.gd")  # at run time: it names the autoloads
	sheet.hero = _browser.call("level_color", float(d.doc.level))
	vp.add_child(sheet)
	var only := OS.get_environment("MOCK_ONLY")
	var shots := [["timing", "maker_mode_1_timing.png"], ["zoom", "maker_mode_1_timing_zoom.png"]]
	var imgs := {}
	for s in shots:
		if only != "" and not only.split(",").has(s[0]):
			continue
		sheet.frame = s[0]
		sheet.queue_redraw()
		await process_frame
		await process_frame
		var img: Image = vp.get_texture().get_image()
		var p := out.path_join(s[1])
		img.save_png(p)
		imgs[s[0]] = img
		print("saved ", p, "  ", img.get_width(), "x", img.get_height())
	# 3x crops of the details the manager asked for: the mode bar, the head row, the drift graph
	var crops := [
		["timing", "maker_mode_1_crop_mode_bar.png", Rect2i(336, 4, 730, 56)],
		["timing", "maker_mode_1_crop_head_row.png", Rect2i(856, 106, 424, 74)],
		["timing", "maker_mode_1_crop_drift.png", Rect2i(308, 592, 968, 72)],
	]
	for c in crops:
		if not imgs.has(c[0]):
			continue
		var src: Image = imgs[c[0]]
		var r: Rect2i = c[2]
		var crop := src.get_region(r)
		crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
		var p := out.path_join(c[1])
		crop.save_png(p)
		print("saved ", p, "  ", crop.get_width(), "x", crop.get_height())
	quit()


# ---------- the song and its audio ----------

func _data() -> Dictionary:
	var base := ProjectSettings.globalize_path("res://")
	var lib := base.path_join("library").path_join(SONG)
	var work := base.path_join("reports/maker_modes").path_join(SONG)
	DirAccess.make_dir_recursive_absolute(work)
	var tja_src := lib.path_join(SONG + ".tja")
	var ogg_src := lib.path_join(SONG + ".ogg")
	if not FileAccess.file_exists(tja_src) or not FileAccess.file_exists(ogg_src):
		printerr("missing song: ", tja_src)
		return {}
	# 1. a copy of the song (never written back to the library)
	var tja := work.path_join(SONG + ".tja")
	var ogg := work.path_join(SONG + ".ogg")
	for pair in [[tja_src, tja], [ogg_src, ogg]]:
		var src_bytes := FileAccess.get_file_as_bytes(pair[0])
		if not FileAccess.file_exists(pair[1]) or FileAccess.get_file_as_bytes(pair[1]).size() != src_bytes.size():
			var f := FileAccess.open(pair[1], FileAccess.WRITE)
			f.store_buffer(src_bytes)
			f.close()
	# 2. the .tkc of the .tja, then read back: the mockup draws the file the maker would open
	var tkc := work.path_join(SONG + " Oni.tkc")
	var made := TjaToTkc.from_file(tja, {"course": COURSE, "audio": ogg, "source": SONG + ".tja"})
	if not made.ok:
		printerr("TjaToTkc: ", made.why)
		return {}
	var why := TkcWrite.save(made.doc, tkc)
	if why != "":
		printerr("TkcWrite: ", why)
		return {}
	var read := TkcRead.read_file(tkc)
	if not read.ok:
		printerr("TkcRead: ", read.why)
		return {}
	var doc: TkcDoc = read.doc
	# 3. the audio decoded: peaks (min/max of every 64 samples) and onsets (energy steps)
	var rate := doc.rate
	var raw := work.path_join("audio.f32")
	OS.execute("ffmpeg", ["-v", "error", "-y", "-i", ogg, "-f", "f32le", "-ac", "1", "-ar", str(rate), raw])
	var samples := PackedFloat32Array()
	if FileAccess.file_exists(raw):
		samples = FileAccess.get_file_as_bytes(raw).to_float32_array()
	if samples.is_empty():
		printerr("no samples: is ffmpeg installed?")
		return {}
	var peaks := _peaks(samples)
	var onsets := _onsets(samples, rate)
	var top := 0.0
	for i in range(1, peaks.size(), 2):
		top = maxf(top, peaks[i])
	return {"doc": doc, "path": tkc, "samples": samples, "rate": rate,
		"length": float(samples.size()) / float(rate), "peaks": peaks, "onsets": onsets,
		"peak_max": maxf(top, 0.05)}


## min/max of every 64 samples: [min0, max0, min1, max1, ...]
func _peaks(s: PackedFloat32Array) -> PackedFloat32Array:
	var hop := 64
	var out := PackedFloat32Array()
	out.resize((s.size() / hop + 1) * 2)
	var n := 0
	var i := 0
	while i < s.size():
		var lo := 0.0
		var hi := 0.0
		var end := mini(i + hop, s.size())
		while i < end:
			var v := s[i]
			lo = minf(lo, v)
			hi = maxf(hi, v)
			i += 1
		out[n] = lo
		out[n + 1] = hi
		n += 2
	out.resize(n)
	return out


## Onsets: frames of 256 samples, the positive rise of the frame's RMS, a local peak, at least
## 70 ms after the last one. Times in seconds.
func _onsets(s: PackedFloat32Array, rate: int) -> PackedFloat32Array:
	var frame := 256
	var rms := PackedFloat32Array()
	var i := 0
	while i + frame <= s.size():
		var sum := 0.0
		for k in range(i, i + frame):
			sum += s[k] * s[k]
		rms.append(sqrt(sum / float(frame)))
		i += frame
	var rise := PackedFloat32Array()
	rise.resize(rms.size())
	var top := 0.0
	for k in range(1, rms.size()):
		rise[k] = maxf(rms[k] - rms[k - 1], 0.0)
		top = maxf(top, rise[k])
	var out := PackedFloat32Array()
	var last := -1e9
	for k in range(1, rms.size() - 1):
		if rise[k] < 0.02 * top or rise[k] < rise[k - 1] or rise[k] < rise[k + 1]:
			continue
		var t := float(k * frame) / float(rate)
		if t - last < 0.07:
			continue
		last = t
		out.append(t)
	return out


# ---------- the sheet ----------

class Sheet extends Control:
	const W := 1280.0
	const H := 720.0
	const GUT_X := 312.0  ## the rows' gutter: bar numbers
	const LANE_X := 360.0
	const LANE_W := 904.0
	const PANEL_X := 16.0
	const PANEL_W := 284.0
	const HEAD_Y := 120.0
	const HEAD_H := 50.0
	const ROW_Y := 176.0
	const ROW_H := 104.0
	const LANE_H := 96.0
	const ROW_N := 4
	const BARS_PER_ROW := 8
	const DRIFT_Y := 604.0
	const DRIFT_H := 52.0
	const DRIFT_RANGE := 250.0  ## ms at the top and bottom of the drift graph

	var th
	var d := {}
	var look  ## scripts/maker/maker_look.gd, loaded at run time (its consts are the notes' colours)
	var frame := "timing"
	var hero := Color.WHITE

	var ink: Color
	var paper: Color
	var grey: Color
	var plate: Color
	var don: Color
	var ka: Color
	var roll: Color
	var balloon: Color
	var doc: TkcDoc
	var grid: MakerGrid
	var rate := 44100
	var peaks: PackedFloat32Array
	var onsets: PackedFloat32Array
	var length := 0.0
	var peak_max := 1.0
	var bpm := TYPED_BPM
	var off := TYPED_OFF
	var sug_bpm := 124.0
	var sug_off := 8.24
	var by_bar := {}
	var drift := PackedFloat32Array()  ## ms, one per beat of the whole song (NAN: no hit near)
	var drift_q := PackedFloat64Array()  ## the beat's quarter note
	var sug_x := 0.0


	func _init() -> void:
		size = Vector2(W, H)

	func setup() -> void:
		ink = th.PRINT_INK
		paper = th.PRINT_PAPER
		grey = th.PRINT_GREY
		plate = th.PRINT_PLATE
		var cm: Dictionary = look.get_script_constant_map()
		don = cm.DON
		ka = cm.KA
		roll = cm.ROLL
		balloon = cm.BALLOON
		doc = d.doc
		rate = d.rate
		peaks = d.peaks
		onsets = d.onsets
		length = d.length
		peak_max = d.peak_max
		grid = MakerGrid.new(doc, length)
		for n in doc.expanded():
			if not by_bar.has(n.pos.x):
				by_bar[n.pos.x] = []
			by_bar[n.pos.x].append(n)
		_suggest()
		_measure_drift()
		print("drift: %d beats, %.0f..%.0f ms; suggest %.3f BPM at %.3f s" % [
			drift.size(), _drift_lo(), _drift_hi(), sug_bpm, sug_off])

	# ---------- the mockup's own time axis (what the mapper typed) ----------

	func t_of_q(q: float) -> float:
		return off + q * 60.0 / bpm

	func bar_t(bar: int) -> float:
		return t_of_q(grid.bar_q[bar])

	func note_t(n: Dictionary) -> float:
		return t_of_q(grid.q_of_pos(n.pos))

	func note_end_t(n: Dictionary) -> float:
		return t_of_q(grid.q_of_pos(n.end))

	## The tempo and the offset the audio's hits point at, measured: every note of the chart is
	## matched to the hit its own position names (the file's offset, the file's tempo), and a line
	## through those pairs gives the tempo and the offset the audio wants. Nothing changes until the
	## mapper accepts it.
	func _suggest() -> void:
		var sq := 0.0
		var sr := 0.0
		var sqq := 0.0
		var sqr := 0.0
		var cnt := 0
		for note in doc.expanded():
			var q := grid.q_of_pos(note.pos)
			var u := float(doc.offset) / float(rate) + q * 60.0 / float(doc.tempos[0].bpm)
			var at := _nearest_onset(u, 0.045)
			if at < 0.0:
				continue
			var r := at - u
			cnt += 1
			sq += q
			sr += r
			sqq += q * q
			sqr += q * r
		if cnt < 20:
			return
		var den := float(cnt) * sqq - sq * sq
		if absf(den) < 1e-9:
			return
		var slope := (float(cnt) * sqr - sq * sr) / den
		var a := (sr - slope * sq) / float(cnt)
		var per_q := 60.0 / float(doc.tempos[0].bpm) + slope  ## s per quarter note, as the audio has it
		if per_q <= 0.001:
			return
		sug_bpm = 60.0 / per_q
		sug_off = float(doc.offset) / float(rate) + a
		print("suggest: %d notes matched, %.3f BPM / %.3f s (typed %.3f / %.3f)" % [cnt, sug_bpm, sug_off, bpm, off])

	## the hit a note was written for: the audio's onset nearest the note in the file's own time
	func _hit_of_note(note: Dictionary) -> float:
		var u := float(doc.offset) / float(rate) + grid.q_of_pos(note.pos) * 60.0 / float(doc.tempos[0].bpm)
		return _nearest_onset(u, 0.045)

	## the nearest onset time to t, within `win` seconds, or -1
	func _nearest_onset(t: float, win: float) -> float:
		var lo := 0
		var hi := onsets.size()
		while hi - lo > 1:
			var mid := (lo + hi) >> 1
			if onsets[mid] <= t:
				lo = mid
			else:
				hi = mid
		var best := -1.0
		var bd := win
		for k in [lo - 1, lo, lo + 1]:
			if k < 0 or k >= onsets.size():
				continue
			var dd := absf(onsets[k] - t)
			if dd < bd:
				bd = dd
				best = onsets[k]
		return best

	## Every beat of the song and its distance to its hit, in ms: the mean of (the beat time the mapper
	## typed − the hit the chart's note in it was written for). The hit is the audio's onset nearest
	## the note in the file's own time, so the graph measures the typed tempo and offset, not luck.
	func _measure_drift() -> void:
		drift.clear()
		drift_q.clear()
		var notes := doc.expanded()
		var k := 0
		var last := mini(doc.last_bar() + 2, TkcPos.BAR_CAP - 2)
		for bar in range(1, last + 1):
			var bl := 4.0 / float(grid.bar_den[bar])
			for i in grid.beats(bar):
				var q := grid.bar_q[bar] + float(i) * bl
				var qe := q + bl
				var sum := 0.0
				var cnt := 0
				while k < notes.size() and grid.q_of_pos(notes[k].pos) < qe:
					if grid.q_of_pos(notes[k].pos) >= q:
						var hit := _hit_of_note(notes[k])
						if hit >= 0.0:
							sum += (note_t(notes[k]) - hit) * 1000.0
							cnt += 1
					k += 1
				if t_of_q(q) > length:
					continue
				drift_q.append(q)
				drift.append(NAN if cnt == 0 else sum / float(cnt))
				if drift.size() >= 4000:
					return

	func _drift_lo() -> float:
		var lo := 0.0
		for v in drift:
			if not is_nan(v):
				lo = minf(lo, v)
		return lo

	func _drift_hi() -> float:
		var hi := 0.0
		for v in drift:
			if not is_nan(v):
				hi = maxf(hi, v)
		return hi

	# ---------- small tools ----------

	func tx(s: String, x: float, y: float, sz: int, col: Color, f := UI.REG, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		UI.text(self, s, Vector2(x, y), sz, col, f, al)

	func tw(s: String, sz: int, f := UI.REG) -> float:
		return UI.tw(s, sz, f)

	func box(r: Rect2, fill: Color, line := Color(0, 0, 0, 0), w := 1.0) -> void:
		if fill.a > 0.0:
			draw_rect(r, fill)
		if line.a > 0.0:
			draw_rect(r, line, false, w)

	## a plain button: label in tracked capitals, optional key cap at its right; returns its width.
	## `dark`: it sits on a dark panel, so its face and label are paper, not ink.
	func button(x: float, y: float, h: float, label: String, on: bool, key := "", size := 10, dark := false) -> float:
		var kw := 0.0
		if key != "":
			kw = maxf(16.0, tw(key, 10, UI.CAPS) + 8.0) + 6.0
		var w := tw(label, size, UI.CAPS) + 20.0 + kw
		var r := Rect2(x, y, w, h)
		var fg := paper if dark else ink
		if on:
			box(r, hero)
			fg = ink
		else:
			box(r, Color(paper, 0.05), Color(fg, 0.40))
		tx(label, x + 10.0, y + h * 0.5 + size * 0.36, size, fg, UI.CAPS)
		if key != "":
			var kr := Rect2(x + w - kw - 2.0, y + (h - 17.0) * 0.5, kw, 17.0)
			box(kr, Color(fg, 0.12), Color(fg, 0.45))
			tx(key, kr.get_center().x, kr.position.y + 12.0, 10, fg, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		return w

	# ---------- the frame every mode shares ----------

	func _draw() -> void:
		if doc == null:
			setup()
		draw_rect(Rect2(0, 0, W, H), ink)
		_header()
		_mode_line()
		if frame == "zoom":
			_zoom_frame()
		else:
			_timing_frame()
		_song_strip()

	## y 0..64: a paper band; the song's skewed slab at 0..330 (the only skewed shape); the mode bar
	## at x 350; the transport at the right end
	func _header() -> void:
		box(Rect2(0, 0, W, 64), paper)
		# the title slab: today's, ink on the paper, its right side leaning on the kit's slant
		var lean := UI.SLANT * 64.0
		UI.fill(self, PackedVector2Array([Vector2(0, 0), Vector2(330, 0), Vector2(330 - lean, 64), Vector2(0, 64)]), ink)
		tx(UI.fit(doc.title, 288.0, 20, UI.BOLD), 16, 27, 20, paper, UI.BOLD)
		var kind := "ONI"
		var kw := tw(kind, 10, UI.CAPS) + 18.0
		box(Rect2(16, 36, kw, 17), hero)
		tx(kind, 16 + kw * 0.5, 48.0, 10, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx("LV %d" % doc.level, 16 + kw + 10.0, 49.0, 13, paper, UI.NUM)
		tx("124 BPM · 51 BARS", 16, 60.0, 7, Color(paper, 0.55), UI.CAPS)
		# 2. the mode bar: four plain tabs, 150x36, 6 apart, the active one filled with the course colour
		var tabs := [["TIMING", "F1"], ["NOTES", "F2"], ["SECTIONS", "F3"], ["BLUEPRINT", "F4"]]
		var active := 0
		var x := 350.0
		for i in tabs.size():
			var r := Rect2(x, 14, 150, 36)
			var on: bool = i == active
			if on:
				box(r, hero)
			else:
				box(r, Color(paper, 0.0), Color(ink, 0.32))
			var fg := ink if on else Color(ink, 0.55)
			tx(tabs[i][0], x + 14.0, 36.0, 12, fg, UI.CAPS)
			var kr := Rect2(x + 150.0 - 40.0, 23.0, 26.0, 18.0)
			box(kr, Color(fg, 0.12), Color(fg, 0.42))
			tx(tabs[i][1], kr.get_center().x, 36.0, 10, fg, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			x += 156.0
		tx("TAB CYCLES", x + 8.0, 38.0, 12, Color(ink, 0.55), UI.CAPS)
		_transport()

	## the header's right end: play / pause, test play, preview (V), save (its state). Four names do
	## not fit one 36 px row beside "TAB CYCLES" (they measure ~251 px in the 201 px left), so they
	## are two plain rows of two, the same words whole.
	func _transport() -> void:
		var x0 := 976.0 + tw("TAB CYCLES", 12, UI.CAPS) + 10.0
		var right := 1272.0
		var w := (right - x0 - 4.0) * 0.5
		var ys := [10.0, 32.0]
		print("transport: 2x2, %.0f px a button from x %.0f (%.0f px)" % [w, x0, right - x0])
		# play / pause
		box(Rect2(x0, ys[0], w, 20.0), hero)
		draw_colored_polygon(PackedVector2Array([Vector2(x0 + 8, ys[0] + 5), Vector2(x0 + 18, ys[0] + 10), Vector2(x0 + 8, ys[0] + 15)]), ink)
		tx("PLAY / PAUSE", x0 + 24.0, ys[0] + 14.0, 8, ink, UI.CAPS)
		# test play
		box(Rect2(x0 + w + 4.0, ys[0], w, 20.0), Color(paper, 0.0), Color(ink, 0.32))
		tx("TEST PLAY", x0 + w + 4.0 + (w - tw("TEST PLAY", 8, UI.CAPS)) * 0.5, ys[0] + 14.0, 8, ink, UI.CAPS)
		# preview (V)
		box(Rect2(x0, ys[1], w, 20.0), Color(paper, 0.0), Color(ink, 0.32))
		tx("PREVIEW", x0 + 8.0, ys[1] + 14.0, 8, ink, UI.CAPS)
		var vr := Rect2(x0 + w - 20.0, ys[1] + 3.0, 16.0, 14.0)
		box(vr, Color(ink, 0.09), Color(ink, 0.35))
		tx("V", vr.get_center().x, ys[1] + 13.0, 8, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		# save, and the state it is in
		box(Rect2(x0 + w + 4.0, ys[1], w, 20.0), Color(hero, 0.14), Color(hero, 0.95))
		tx("UNSAVED", x0 + w + 4.0 + 8.0, ys[1] + 14.0, 8, ink, UI.CAPS)

	## y 72..112: the mode's name in the kit's TITLE size, its one-line hint in SMALL beside it
	func _mode_line() -> void:
		var name := "TIMING"
		tx(name, 16.0, 110.0, UI.TITLE, paper, UI.BOLD)
		var hint := "DRAG A BAR LINE AND IT SNAPS TO A HIT (ALT FREES IT) · TAP OR TYPE THE TEMPO · OFFSET IN ms AND SAMPLES · METRO AT 0.5×"
		if frame == "zoom":
			hint = "THE WAVEFORM AT ONE SAMPLE A DOT · THE OFFSET SNAPPED TO A SAMPLE · THE WHEEL ZOOMS ABOUT THE CURSOR, WITHOUT LIMIT"
		var hx := 16.0 + tw(name, UI.TITLE, UI.BOLD) + 26.0
		tx(UI.fit(hint, 1264.0 - hx, UI.SMALL), hx, 104.0, UI.SMALL, Color(grey, 0.85))

	# ---------- mode 1: TIMING ----------

	func _timing_frame() -> void:
		_panel()
		_head_row()
		for i in ROW_N:
			_row(i, 1 + i * BARS_PER_ROW)
		_drift_graph()
		_cursor_and_snap()

	## The tools: the tempo and the offset big and editable, TAP, METRO with a slow click, where tempo
	## changes go, the suggestion (nothing changes until it is accepted), and the drift legend.
	func _panel() -> void:
		var r := Rect2(PANEL_X, HEAD_Y, PANEL_W, 548.0)
		box(r, Color(plate, 0.55), Color(paper, 0.12))
		var x := PANEL_X + 16.0
		# tempo
		tx("TEMPO", x, HEAD_Y + 22.0, 11, grey, UI.CAPS)
		var v := TkcDoc.fmt_decimal(bpm)
		tx(v, x, HEAD_Y + 58.0, 34, paper, UI.NUM)
		var vw := tw(v, 34, UI.NUM)
		draw_line(Vector2(x, HEAD_Y + 66.0), Vector2(x + vw, HEAD_Y + 66.0), Color(paper, 0.35), 1.0)
		tx("BPM · CLICK TO TYPE", x, HEAD_Y + 80.0, 8, grey, UI.CAPS)
		# offset, in seconds, in ms and in samples
		tx("OFFSET", x, HEAD_Y + 108.0, 11, grey, UI.CAPS)
		var ov := "%.3f s" % off
		tx(ov, x, HEAD_Y + 138.0, 26, paper, UI.NUM)
		draw_line(Vector2(x, HEAD_Y + 145.0), Vector2(x + tw(ov, 26, UI.NUM), HEAD_Y + 145.0), Color(paper, 0.35), 1.0)
		tx("%s ms · %s smp" % [UI.grouped(int(round(off * 1000.0))), UI.grouped(int(round(off * float(rate))))],
			x, HEAD_Y + 158.0, 9, grey, UI.NUM)
		# tap, metro, and the slow click
		var bw := (PANEL_W - 32.0 - 8.0) * 0.5
		button(x, HEAD_Y + 172.0, 24.0, "TAP", false, "", 10, true)
		button(x + bw + 8.0, HEAD_Y + 172.0, 24.0, "METRO", true, "", 10, true)
		var cx := x
		for s in ["0.25×", "0.5×", "0.75×"]:
			var on: bool = s == "0.5×"
			var cw := tw(s, 9, UI.CAPS) + 14.0
			box(Rect2(cx, HEAD_Y + 204.0, cw, 18.0), hero if on else Color(paper, 0.05), Color(paper, 0.25) if not on else Color(0, 0, 0, 0))
			tx(s, cx + cw * 0.5, HEAD_Y + 216.0, 9, ink if on else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			cx += cw + 6.0
		tx("CLICK", cx + 2.0, HEAD_Y + 216.0, 8, grey, UI.CAPS)
		# where tempo changes go
		tx("TEMPO CHANGES", x, HEAD_Y + 250.0, 10, grey, UI.CAPS)
		box(Rect2(x, HEAD_Y + 258.0, PANEL_W - 32.0, 20.0), Color(paper, 0.05), Color(paper, 0.16))
		tx("BAR 1", x + 8.0, HEAD_Y + 272.0, 9, grey, UI.CAPS)
		tx(TkcDoc.fmt_decimal(bpm), PANEL_X + PANEL_W - 24.0, HEAD_Y + 272.0, 10, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		box(Rect2(x, HEAD_Y + 282.0, PANEL_W - 32.0, 20.0), Color(paper, 0.0), Color(paper, 0.16))
		tx("＋ TEMPO AT BAR 12", x + 8.0, HEAD_Y + 296.0, 9, Color(paper, 0.6), UI.CAPS)
		# the suggestion: faint, and nothing changes until it is accepted
		tx("SUGGESTED, FROM THE ONSETS", x, HEAD_Y + 328.0, 9, grey, UI.CAPS)
		var sv := "%.2f BPM" % sug_bpm
		tx(sv, x, HEAD_Y + 352.0, 18, Color(paper, 0.55), UI.NUM)
		tx("%.3f s" % sug_off, x + tw(sv, 18, UI.NUM) + 12.0, HEAD_Y + 352.0, 12, Color(paper, 0.45), UI.NUM)
		box(Rect2(x, HEAD_Y + 362.0, PANEL_W - 32.0, 24.0), hero)
		tx("ACCEPT", (PANEL_X + PANEL_W * 0.5), HEAD_Y + 378.0, 11, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx("NOTHING CHANGES UNTIL ACCEPTED", x, HEAD_Y + 398.0, 7, grey, UI.CAPS)
		# the drift graph's legend, as three small graphs
		tx("DRIFT", x, HEAD_Y + 428.0, 10, grey, UI.CAPS)
		tx("±%d ms" % int(DRIFT_RANGE), PANEL_X + PANEL_W - 16.0, HEAD_Y + 428.0, 8, Color(grey, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var rows := [[[0.0, 0.0, 0.0, 0.0, 0.0], "ON ZERO: RIGHT"],
			[[0.6, 0.6, 0.6, 0.6, 0.6], "FLAT OFF ZERO: OFFSET"],
			[[0.7, 0.45, 0.2, -0.05, -0.3], "SLOPE: BPM"]]
		var yy := HEAD_Y + 440.0
		for row in rows:
			box(Rect2(x, yy, 54.0, 16.0), Color(paper, 0.05), Color(paper, 0.12))
			draw_line(Vector2(x, yy + 8.0), Vector2(x + 54.0, yy + 8.0), Color(paper, 0.22), 1.0)
			var pts := PackedVector2Array()
			for k in 5:
				pts.append(Vector2(x + 4.0 + k * 11.5, yy + 8.0 - float(row[0][k]) * 7.0))
			draw_polyline(pts, hero, 1.4, true)
			tx(row[1], x + 62.0, yy + 11.0, 7, Color(grey, 0.9), UI.CAPS)
			yy += 22.0
		tx("ZOOM", x, yy + 12.0, 9, grey, UI.CAPS)
		tx("1×", x + 34.0, yy + 12.0, 11, paper, UI.NUM)
		tx("WHEEL, ALT+WHEEL · NO LIMIT", x, yy + 24.0, 7, Color(grey, 0.9), UI.CAPS)

	## The head row: the audio before bar 1 (and the silence before the song starts). Bar 1 is its
	## right end, so a hit the offset left behind is visible above bar 1, and bar 1's line has a handle.
	func _head_row() -> void:
		var y := HEAD_Y
		var h := HEAD_H
		var t1 := bar_t(1)
		var t0 := t1 - (bar_t(1 + BARS_PER_ROW) - bar_t(1))
		box(Rect2(GUT_X, y, LANE_W + (LANE_X - GUT_X), h), Color(plate, 0.55), Color(paper, 0.12))
		box(Rect2(LANE_X, y + 4.0, LANE_W, h - 8.0), Color(ink, 0.35))
		# the part before the audio starts
		var x_audio := _x(t0, t1, 0.0)
		if x_audio > LANE_X:
			box(Rect2(LANE_X, y + 4.0, x_audio - LANE_X, h - 8.0), Color(ink, 0.55))
			draw_line(Vector2(x_audio, y + 4.0), Vector2(x_audio, y + h - 4.0), Color(paper, 0.45), 1.0)
			tx("SILENCE BEFORE THE SONG", LANE_X + 8.0, y + h * 0.5 + 3.0, 8, Color(grey, 0.75), UI.CAPS)
			tx("AUDIO 0.000", x_audio - 6.0, y + 14.0, 7, Color(paper, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		_wave(LANE_X, y + 6.0, LANE_W, h - 12.0, t0, t1, Color(paper, 0.62))
		# the beats and the bar 1 line
		var tx_line := _x(t0, t1, t1)
		draw_line(Vector2(tx_line, y + 2.0), Vector2(tx_line, y + h - 2.0), paper, 2.0)
		box(Rect2(tx_line - 34.0, y - 1.0, 46.0, 13.0), ink, Color(paper, 0.45))
		tx("BAR 1", tx_line - 11.0, y + 9.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		var handle := Rect2(tx_line - 5.0, y + h * 0.5 - 9.0, 10.0, 18.0)
		box(handle, paper, ink)
		for k in 2:
			draw_line(Vector2(tx_line - 2.0 + float(k) * 4.0, y + h * 0.5 - 4.0), Vector2(tx_line - 2.0 + float(k) * 4.0, y + h * 0.5 + 5.0), ink, 1.0)
		draw_line(Vector2(tx_line, y + h), Vector2(tx_line, y + h + 4.0), paper, 2.0)
		# the gutter: what this row is
		tx("0", GUT_X + 6.0, y + 24.0, 18, paper, UI.NUM)
		tx("BEFORE BAR 1", GUT_X + 6.0, y + 38.0, 7, Color(grey, 0.9), UI.CAPS)
		tx("ENDS AT BAR 1", GUT_X + 6.0, y + 48.0, 6, Color(grey, 0.85), UI.CAPS)
		# the onsets, and the hit the offset left behind: the first note's own hit, above bar 1
		for t in onsets:
			if t < t0 or t > t1:
				continue
			draw_line(Vector2(_x(t0, t1, t), y + h - 12.0), Vector2(_x(t0, t1, t), y + h - 4.0), Color(paper, 0.8), 1.0)
		var first_note := _first_note_t()
		var missed := _nearest_onset(first_note, 0.06) if first_note >= 0.0 else -1.0
		if missed > 0.0:
			var mx := _x(t0, t1, missed)
			box(Rect2(mx - 3.0, y + h - 16.0, 6.0, 12.0), hero)
			var lbl := "THE HIT ITS NOTE MISSES  %+d ms" % int(round((missed - t1) * 1000.0))
			var lw := tw(lbl, 9, UI.CAPS) + 12.0
			var lx := clampf(mx - lw - 12.0, LANE_X + 4.0, tx_line - 8.0 - lw)
			box(Rect2(lx, y + 6.0, lw, 15.0), ink, Color(hero, 0.9))
			tx(lbl, lx + 6.0, y + 17.0, 9, paper, UI.CAPS)
			# the note itself, where the typed offset puts it: right of the hit, at bar 1
			draw_line(Vector2(mx, y + h - 4.0), Vector2(tx_line - 3.0, y + h - 4.0), Color(hero, 0.8), 1.5)

	## the first note of the chart in the chart's own time (before the typed offset moves it)
	func _first_note_t() -> float:
		var notes := doc.expanded()
		if notes.is_empty():
			return -1.0
		return float(doc.offset) / float(rate) + grid.q_of_pos(notes[0].pos) * 60.0 / float(doc.tempos[0].bpm)

	## one row of 8 bars: the audio's waveform in the lane, the beats and bars over it, the onset
	## ticks, the click track, the chart's notes, and the faint lines of the suggestion
	func _row(i: int, first: int) -> void:
		var y := ROW_Y + float(i) * ROW_H
		var last: int = mini(first + BARS_PER_ROW - 1, doc.last_bar())
		var t0 := bar_t(first)
		var t1 := bar_t(first + BARS_PER_ROW)
		box(Rect2(GUT_X, y, LANE_W + (LANE_X - GUT_X), LANE_H), Color(plate, 0.55), Color(paper, 0.12))
		box(Rect2(LANE_X, y + 3.0, LANE_W, LANE_H - 6.0), Color(ink, 0.35))
		# the beats, then the waveform under them
		for bar in range(first, first + BARS_PER_ROW):
			var bl := 4.0 / float(grid.bar_den[bar])
			for b in grid.beats(bar):
				var q := grid.bar_q[bar] + float(b) * bl
				var x := _x(t0, t1, t_of_q(q))
				if x < LANE_X - 1.0 or x > LANE_X + LANE_W + 1.0:
					continue
				if b == 0:
					draw_line(Vector2(x, y + 3.0), Vector2(x, y + LANE_H - 3.0), Color(paper, 0.55), 1.0)
				else:
					draw_line(Vector2(x, y + 3.0), Vector2(x, y + LANE_H - 3.0), Color(paper, 0.17), 1.0)
		_wave(LANE_X, y + 6.0, LANE_W, LANE_H - 12.0, t0, t1, Color(paper, 0.55))
		# the suggestion's grid, faint and dashed
		for bar in range(first, first + BARS_PER_ROW):
			var bl := 4.0 / float(grid.bar_den[bar])
			for b in grid.beats(bar):
				var q := grid.bar_q[bar] + float(b) * bl
				var sx := _x(t0, t1, sug_off + q * 60.0 / sug_bpm)
				if sx < LANE_X - 1.0 or sx > LANE_X + LANE_W + 1.0:
					continue
				var sy := y + 3.0
				while sy < y + LANE_H - 3.0:
					draw_line(Vector2(sx, sy), Vector2(sx, sy + 3.0), Color(paper, 0.22 if b == 0 else 0.13), 1.0)
					sy += 7.0
		# the click track, on the beat, at the slow speed
		for bar in range(first, first + BARS_PER_ROW):
			var bl := 4.0 / float(grid.bar_den[bar])
			for b in grid.beats(bar):
				var cx := _x(t0, t1, t_of_q(grid.bar_q[bar] + float(b) * bl))
				if cx < LANE_X or cx > LANE_X + LANE_W:
					continue
				draw_rect(Rect2(cx - 1.0, y + 3.0, 2.5, 4.0), Color(hero, 0.65))
		# the onsets: small ticks on the waveform
		for t in onsets:
			if t < t0 or t > t1:
				continue
			draw_line(Vector2(_x(t0, t1, t), y + LANE_H - 14.0), Vector2(_x(t0, t1, t), y + LANE_H - 4.0), Color(paper, 0.75), 1.0)
		# the chart's notes
		for bar in range(first, last + 1):
			for n in by_bar.get(bar, []):
				_note(n, t0, t1, y)
		# the gutter
		tx(str(first), GUT_X + 6.0, y + 30.0, 20, paper, UI.NUM)
		tx("BARS", GUT_X + 6.0, y + 46.0, 7, Color(grey, 0.9), UI.CAPS)
		tx("%d–%d" % [first, last], GUT_X + 6.0, y + 57.0, 7, Color(grey, 0.9), UI.NUM)

	func _note(n: Dictionary, t0: float, t1: float, y: float) -> void:
		_note_at(n, t0, t1, y, LANE_H)

	## a note in a lane box of `h`, centred in it
	func _note_at(n: Dictionary, t0: float, t1: float, y: float, h: float) -> void:
		var cy := y + h * 0.5
		var x := _x(t0, t1, note_t(n))
		if x < LANE_X - 4.0 or x > LANE_X + LANE_W + 4.0:
			return
		var rr := 4.4
		if n.kind >= TkcCheck.KIND_ROLL:
			var x1 := _x(t0, t1, note_end_t(n))
			var half := rr * (1.25 if n.kind == TkcCheck.KIND_ROLL_BIG else 0.95)
			var col := balloon if n.kind == TkcCheck.KIND_BALLOON else roll
			var xa := maxf(x, LANE_X)
			draw_rect(Rect2(xa, cy - half, maxf(x1 - xa, 1.0), half * 2.0), Color(col, 0.85))
			draw_rect(Rect2(xa, cy - half, maxf(x1 - xa, 1.0), half * 2.0), Color(ink, 0.9), false, 1.0)
			return
		var is_don: bool = n.kind == TkcCheck.KIND_DON or n.kind == TkcCheck.KIND_DON_BIG
		var big: bool = n.kind == TkcCheck.KIND_DON_BIG or n.kind == TkcCheck.KIND_KA_BIG
		var r2 := rr * (1.3 if big else 1.0)
		draw_circle(Vector2(x, cy), r2, don if is_don else ka, true, -1.0, true)
		draw_arc(Vector2(x, cy), r2, 0.0, TAU, 20, paper, 1.0, true)

	## The drift graph: one point per beat of the song, its distance to the audio's nearest hit. Flat on
	## zero is right, flat off zero is a wrong offset, a slope is a wrong BPM.
	func _drift_graph() -> void:
		var r := Rect2(LANE_X, DRIFT_Y, LANE_W, DRIFT_H)
		box(Rect2(GUT_X, DRIFT_Y, LANE_W + (LANE_X - GUT_X), DRIFT_H), Color(plate, 0.55), Color(paper, 0.12))
		box(r, Color(ink, 0.45))
		var mid := r.position.y + r.size.y * 0.5
		var k := (r.size.y * 0.5 - 4.0) / DRIFT_RANGE  # px per ms
		# the in-tune band and the zero line
		box(Rect2(r.position.x, mid - 20.0 * k, r.size.x, 40.0 * k), Color(hero, 0.12))
		var xx := r.position.x
		while xx < r.end.x:
			draw_line(Vector2(xx, mid), Vector2(xx + 4.0, mid), Color(paper, 0.45), 1.0)
			xx += 9.0
		# the beats
		var pts := PackedVector2Array()
		var open := false
		for i in drift.size():
			var v := drift[i]
			if is_nan(v):
				open = false
				continue
			var t := t_of_q(drift_q[i])
			var x := r.position.x + clampf(t / maxf(length, 0.001), 0.0, 1.0) * r.size.x
			var y := mid - clampf(v, -DRIFT_RANGE, DRIFT_RANGE) * k
			pts.append(Vector2(x, y))
			if pts.size() >= 2:
				draw_line(pts[pts.size() - 2], pts[pts.size() - 1], hero, 1.6)
		# the beats' dots, thin, so the line reads as beats
		for p in pts:
			draw_circle(p, 1.3, hero, true, -1.0, true)
		# the scale
		for lab in [["+%d" % int(DRIFT_RANGE), r.position.y + 2.0], ["0", mid - 6.0], ["−%d" % int(DRIFT_RANGE), r.end.y - 10.0]]:
			var lw2 := tw(lab[0], 7, UI.NUM) + 6.0
			box(Rect2(r.end.x - lw2 - 2.0, float(lab[1]) - 1.0, lw2, 9.0), ink)
			tx(lab[0], r.end.x - 5.0, float(lab[1]) + 7.0, 7, Color(grey, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		# the gutter: what this is
		tx("DRIFT", GUT_X + 6.0, DRIFT_Y + 20.0, 11, paper, UI.CAPS)
		tx("ms TO ITS", GUT_X + 6.0, DRIFT_Y + 32.0, 7, Color(grey, 0.9), UI.CAPS)
		tx("HIT", GUT_X + 6.0, DRIFT_Y + 42.0, 7, Color(grey, 0.9), UI.CAPS)
		# the rows on screen, marked
		var on_x0 := r.position.x
		var on_x1 := r.position.x + clampf(bar_t(1 + ROW_N * BARS_PER_ROW) / length, 0.0, 1.0) * r.size.x
		draw_line(Vector2(on_x0, r.end.y - 2.0), Vector2(on_x1, r.end.y - 2.0), Color(paper, 0.5), 2.0)
		var onl := "ON SCREEN"
		var onw := tw(onl, 7, UI.CAPS) + 8.0
		var onx := (on_x0 + on_x1) * 0.5 - onw * 0.5
		box(Rect2(onx, r.end.y - 13.0, onw, 11.0), ink)
		tx(onl, onx + 4.0, r.end.y - 5.0, 7, Color(grey, 0.85), UI.CAPS)

	## the mouse: the cursor line, and a bar line being dragged, snapped to a hit
	func _cursor_and_snap() -> void:
		# the cursor, over row 2 at bar 13: where the tempo change would go
		var row := 1
		var y := ROW_Y + float(row) * ROW_H
		var t0 := bar_t(1 + row * BARS_PER_ROW)
		var t1 := bar_t(1 + (row + 1) * BARS_PER_ROW)
		var cx := _x(t0, t1, bar_t(13))
		draw_line(Vector2(cx, y + 2.0), Vector2(cx, y + LANE_H - 2.0), hero, 1.5)
		var clbl := "BAR 13"
		box(Rect2(cx + 3.0, y + 4.0, tw(clbl, 8, UI.CAPS) + 10.0, 14.0), ink, Color(hero, 0.7))
		tx(clbl, cx + 8.0, y + 14.0, 8, paper, UI.CAPS)
		# a bar line being dragged in row 3: it snaps to the nearest hit
		var drag_bar := 18
		var drag_row := 2
		var dy := ROW_Y + float(drag_row) * ROW_H
		var d0 := bar_t(1 + drag_row * BARS_PER_ROW)
		var d1 := bar_t(1 + (drag_row + 1) * BARS_PER_ROW)
		var want := t_of_q(grid.bar_q[drag_bar])
		var hit := _nearest_onset(want, 0.12)
		var dt := hit if hit > 0.0 else want
		var dx := _x(d0, d1, dt)
		draw_line(Vector2(dx, dy), Vector2(dx, dy + LANE_H), paper, 2.0)
		box(Rect2(dx - 5.0, dy - 7.0, 10.0, 12.0), hero)
		var lbl := "SNAPPED TO THE HIT · %+d ms" % int(round((dt - want) * 1000.0))
		var lw := tw(lbl, 9, UI.CAPS) + 12.0
		var lx := clampf(dx + 8.0, LANE_X + 4.0, 1264.0 - lw)
		box(Rect2(lx, dy + LANE_H - 20.0, lw, 15.0), ink, Color(paper, 0.45))
		tx(lbl, lx + 6.0, dy + LANE_H - 9.0, 9, paper, UI.CAPS)

	# ---------- mode 1, at the deepest zoom ----------

	func _zoom_frame() -> void:
		_panel_zoom()
		var r := Rect2(LANE_X, 128.0, LANE_W, 330.0)
		var s0 := int(round(off * float(rate)))  ## the offset, snapped to a sample
		var per := 1.0  ## samples per pixel: one dot, one sample
		var n := int(r.size.x * per)
		var a := s0 - n / 2
		box(Rect2(GUT_X, r.position.y, LANE_W + (LANE_X - GUT_X), r.size.y), Color(plate, 0.55), Color(paper, 0.12))
		box(r, Color(ink, 0.45))
		var mid := r.position.y + r.size.y * 0.5
		var hs := r.size.y * 0.44
		# the sample grid, every 20 samples and every 100
		for i in n + 1:
			if (a + i) % 100 != 0:
				continue
			var x := r.position.x + float(i) * per
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(paper, 0.13), 1.0)
		for i in range(0, n + 1, 20):
			var x := r.position.x + float(i) * per
			draw_line(Vector2(x, r.end.y - 8.0), Vector2(x, r.end.y), Color(paper, 0.2), 1.0)
		draw_line(Vector2(r.position.x, mid), Vector2(r.end.x, mid), Color(paper, 0.3), 1.0)
		# the graph: one dot per sample, joined
		var pts := PackedVector2Array()
		for i in n + 1:
			var s := a + i
			if s < 0 or s >= d.samples.size():
				continue
			pts.append(Vector2(r.position.x + float(i) * per, mid - d.samples[s] * hs))
		if pts.size() >= 2:
			draw_polyline(pts, Color(paper, 0.85), 1.4, true)
		for p in pts:
			draw_circle(p, 1.5, paper, true, -1.0, true)
		# the y scale
		tx("+1.0", r.position.x + 6.0, r.position.y + 12.0, 7, Color(grey, 0.7), UI.NUM)
		tx("0", r.position.x + 6.0, mid - 4.0, 7, Color(grey, 0.7), UI.NUM)
		tx("−1.0", r.position.x + 6.0, r.end.y - 6.0, 7, Color(grey, 0.7), UI.NUM)
		# the offset line, on one sample
		var ox := r.position.x + float(s0 - a) * per
		draw_line(Vector2(ox, r.position.y), Vector2(ox, r.end.y), hero, 2.0)
		var hd := Rect2(ox - 6.0, r.position.y - 8.0, 12.0, 12.0)
		box(hd, hero)
		box(Rect2(ox - 78.0, r.end.y - 46.0, 156.0, 34.0), ink, Color(hero, 0.9))
		tx("OFFSET · ONE SAMPLE", ox, r.end.y - 34.0, 8, Color(paper, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx("%s" % UI.grouped(s0), ox, r.end.y - 20.0, 12, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		# the gutter
		tx("1", GUT_X + 6.0, 158.0, 20, paper, UI.NUM)
		tx("BAR 1", GUT_X + 6.0, 174.0, 7, Color(grey, 0.9), UI.CAPS)
		tx("MAX ZOOM", GUT_X + 6.0, 186.0, 7, Color(hero, 0.9), UI.CAPS)
		# the sample ruler: a number every 100 samples, none running off the end
		var rr := Rect2(LANE_X, r.end.y, LANE_W, 26.0)
		box(rr, Color(plate, 0.55), Color(paper, 0.12))
		for i in range(0, n + 1, 100):
			var x := rr.position.x + float(i) * per
			draw_line(Vector2(x, rr.position.y), Vector2(x, rr.position.y + 6.0), Color(paper, 0.5), 1.0)
			var lbl := UI.grouped(a + i)
			if x + tw(lbl, 8, UI.NUM) < rr.end.x - 4.0:
				tx(lbl, x + 3.0, rr.position.y + 18.0, 8, Color(grey, 0.85), UI.NUM)
		_zoom_context(s0, n)

	## the same 8 bars as in the rows, with this window on it: what the zoom is a window on
	func _zoom_context(s0: int, n: int) -> void:
		var y := 500.0
		var t0 := bar_t(1)
		var t1 := bar_t(1 + BARS_PER_ROW)
		box(Rect2(GUT_X, y, LANE_W + (LANE_X - GUT_X), 148.0), Color(plate, 0.55), Color(paper, 0.12))
		box(Rect2(LANE_X, y + 4.0, LANE_W, 140.0), Color(ink, 0.35))
		_wave(LANE_X, y + 8.0, LANE_W, 132.0, t0, t1, Color(paper, 0.5))
		for bar in range(1, 1 + BARS_PER_ROW):
			var x := _x(t0, t1, bar_t(bar))
			draw_line(Vector2(x, y + 4.0), Vector2(x, y + 144.0), Color(paper, 0.45), 1.0)
			tx(str(bar), x + 4.0, y + 16.0, 8, Color(grey, 0.8), UI.CAPS)
		for bar in range(1, 1 + BARS_PER_ROW):
			for note in by_bar.get(bar, []):
				_note_at(note, t0, t1, y + 4.0, 140.0)
		var t := float(s0) / float(rate)
		var x := _x(t0, t1, t)
		var w := maxf(3.0, float(n) / float(rate) / (t1 - t0) * LANE_W)
		box(Rect2(x - w * 0.5, y + 4.0, w, 140.0), Color(hero, 0.25), hero, 1.5)
		var wlbl := "◀ THIS WINDOW: %.1f ms OF AUDIO" % (float(n) / float(rate) * 1000.0)
		var wlw := tw(wlbl, 8, UI.CAPS) + 12.0
		box(Rect2(x + 8.0, y + 122.0, wlw, 15.0), ink, Color(hero, 0.8))
		tx(wlbl, x + 14.0, y + 133.0, 8, paper, UI.CAPS)
		# the gutter: what bars these are
		tx("1", GUT_X + 6.0, y + 30.0, 20, paper, UI.NUM)
		tx("BARS 1–%d" % BARS_PER_ROW, GUT_X + 6.0, y + 46.0, 7, Color(grey, 0.9), UI.CAPS)
		tx("ROW ZOOM", GUT_X + 6.0, y + 140.0, 7, Color(grey, 0.6), UI.CAPS)

	func _panel_zoom() -> void:
		var r := Rect2(PANEL_X, HEAD_Y, PANEL_W, 548.0)
		box(r, Color(plate, 0.55), Color(paper, 0.12))
		var x := PANEL_X + 16.0
		tx("ZOOM", x, HEAD_Y + 22.0, 11, grey, UI.CAPS)
		tx("NO LIMIT", PANEL_X + PANEL_W - 16.0, HEAD_Y + 22.0, 8, Color(hero, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		tx("1 SMP", x, HEAD_Y + 62.0, 34, paper, UI.NUM)
		tx("ONE SAMPLE A DOT · SNAP: 1 SAMPLE", x, HEAD_Y + 80.0, 7, grey, UI.CAPS)
		tx("OFFSET", x, HEAD_Y + 108.0, 11, grey, UI.CAPS)
		var s0 := int(round(off * float(rate)))
		tx(UI.grouped(s0), x, HEAD_Y + 140.0, 26, paper, UI.NUM)
		tx("SAMPLE %s OF %s" % [UI.grouped(s0), UI.grouped(int(round(length * float(rate))))], x, HEAD_Y + 158.0, 8, grey, UI.NUM)
		tx("%.3f s" % off, x, HEAD_Y + 176.0, 15, paper, UI.NUM)
		tx("%s ms" % UI.grouped(int(round(off * 1000.0))), x + tw("%.3f s" % off, 15, UI.NUM) + 10.0, HEAD_Y + 176.0, 10, grey, UI.NUM)
		# the wheel's ladder: how far in this is
		tx("ZOOM LADDER", x, HEAD_Y + 206.0, 9, grey, UI.CAPS)
		var steps := ["1×", "8×", "64×", "1/16 ROW", "1 BEAT", "1 SMP"]
		var yy := HEAD_Y + 214.0
		for s in steps:
			var on: bool = s == "1 SMP"
			box(Rect2(x, yy, PANEL_W - 32.0, 18.0), hero if on else Color(paper, 0.04))
			tx(s, x + 8.0, yy + 12.0, 9, ink if on else Color(paper, 0.7), UI.CAPS)
			yy += 21.0
		tx("THE WHEEL ZOOMS ABOUT THE CURSOR ·", x, HEAD_Y + 350.0, 7, grey, UI.CAPS)
		tx("ALT+WHEEL THE SAME, STEPPED", x, HEAD_Y + 360.0, 7, grey, UI.CAPS)
		tx("A BEAT HERE IS 484 ms: 21,338 SAMPLES", x, HEAD_Y + 376.0, 7, Color(grey, 0.7), UI.CAPS)
		# the same helpers, still reachable at this zoom
		tx("OFFSET SNAP", x, HEAD_Y + 400.0, 9, grey, UI.CAPS)
		box(Rect2(x, HEAD_Y + 408.0, PANEL_W - 32.0, 20.0), Color(paper, 0.05), Color(paper, 0.16))
		tx("ON · THE LINE IS ONE SAMPLE", x + 8.0, HEAD_Y + 422.0, 8, paper, UI.CAPS)
		box(Rect2(x, HEAD_Y + 434.0, PANEL_W - 32.0, 20.0), Color(hero, 0.14), Color(hero, 0.9))
		tx("ACCEPT %.2f BPM · %.3f s" % [sug_bpm, sug_off], x + 8.0, HEAD_Y + 448.0, 8, paper, UI.CAPS)
		tx("STILL NOTHING CHANGES UNTIL IT IS", x, HEAD_Y + 470.0, 7, grey, UI.CAPS)
		tx("ACCEPTED · THE DRIFT GRAPH IS THE", x, HEAD_Y + 480.0, 7, grey, UI.CAPS)
		tx("SAME AT EVERY ZOOM", x, HEAD_Y + 490.0, 7, grey, UI.CAPS)

	# ---------- the whole-song strip ----------

	func _song_strip() -> void:
		var band := Rect2(14, 678, W - 28, 32)
		draw_rect(band, Color(plate, 0.9))
		var counts := {}
		for n in doc.expanded():
			counts[n.pos.x] = counts.get(n.pos.x, 0) + 1
		var last := mini(doc.last_bar() + 1, TkcPos.BAR_CAP - 1)
		for bar in range(1, last + 1):
			var c: int = counts.get(bar, 0)
			if c == 0:
				continue
			var x0 := band.position.x + clampf(bar_t(bar) / length, 0.0, 1.0) * band.size.x
			var x1 := band.position.x + clampf(bar_t(bar + 1) / length, 0.0, 1.0) * band.size.x
			var quarters: float = grid.bar_q[bar + 1] - grid.bar_q[bar]
			var h := clampf(float(c) / maxf(quarters, 1.0) / 3.0, 0.1, 1.0) * band.size.y
			draw_rect(Rect2(x0, band.end.y - h, maxf(x1 - x0 - 0.5, 1.0), h), Color(paper, 0.55))
		for r in range(1, ROW_N + 1):
			var x := band.position.x + clampf(bar_t(1 + r * BARS_PER_ROW) / length, 0.0, 1.0) * band.size.x
			draw_line(Vector2(x, band.position.y), Vector2(x, band.position.y + 6.0), Color(paper, 0.7), 1.0)
		draw_rect(band, Color(paper, 0.25), false, 1.0)
		# the rows on screen, as a window, and the playhead
		var a := band.position.x + clampf(bar_t(1) / length, 0.0, 1.0) * band.size.x
		var b := band.position.x + clampf(bar_t(1 + ROW_N * BARS_PER_ROW) / length, 0.0, 1.0) * band.size.x
		draw_rect(Rect2(a, band.position.y, maxf(b - a, 3.0), band.size.y), Color(hero, 0.16))
		draw_rect(Rect2(a, band.position.y, maxf(b - a, 3.0), band.size.y), Color(hero, 0.9), false, 1.5)
		var t := bar_t(13)
		var px := band.position.x + clampf(t / length, 0.0, 1.0) * band.size.x
		draw_rect(Rect2(px - 1.0, band.position.y - 2.0, 2.0, band.size.y + 4.0), paper)

	# ---------- pieces ----------

	## x of a time in a lane showing [t0, t1]
	func _x(t0: float, t1: float, t: float) -> float:
		return LANE_X + (t - t0) / maxf(t1 - t0, 1e-6) * LANE_W

	## the audio's waveform (min/max of each pixel column) in a box, from the decoded samples
	func _wave(x0: float, y0: float, w: float, h: float, t0: float, t1: float, col: Color) -> void:
		var cy := y0 + h * 0.5
		var hs := h * 0.5 * 0.95 / peak_max
		var hop := 64.0 / float(rate)
		var n := int(w)
		for i in n:
			var ta := t0 + (t1 - t0) * float(i) / w
			var tb := t0 + (t1 - t0) * float(i + 1) / w
			if tb <= 0.0 or ta >= length:
				continue
			var lo := 0.0
			var hi := 0.0
			var k := int(maxf(ta, 0.0) / hop) * 2
			var e := mini(int(minf(tb, length) / hop) * 2 + 2, peaks.size())
			while k < e:
				lo = minf(lo, peaks[k])
				hi = maxf(hi, peaks[k + 1])
				k += 2
			var x := x0 + float(i)
			if hi - lo < 0.004:
				draw_line(Vector2(x, cy), Vector2(x, cy), col, 1.0)
			else:
				draw_line(Vector2(x, cy - hi * hs), Vector2(x, cy - lo * hs), col, 1.0)
