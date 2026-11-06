extends SceneTree
## Mockups of the chart maker's SECTIONS mode (the "macro" view), 1280x720 PNGs, in the shared
## four-mode frame: a paper header band with the song's skewed title slab at 0..330 and the mode
## bar at x 350, the mode line at y 72..112, content at y 120..668, the whole-song strip at y 676..712.
## Every other shape is a plain rectangle; colour comes only from the course (level colour), ink/paper/grey,
## and MakerLook note and go-go colours.
##
## Features shown:
##   - Each bar is a grabbable block in the rows, with its length (meter) clearly on it
##   - Non-standard meters (2/4 at bar 17, 6/4 at bar 27) with proportional block widths
##   - Every row's 8 bars scaled to fit exactly within x 352..1264
##   - Section names as ribbons/bands over bars
##   - GO-GO time as vibrant ribbons/bands over bars
##   - Barline on/off toggle states (bar 20 has barline turned off)
##   - Selection of multiple bars with macro inspector tools on the left panel
##   - Mid-drag swap mockup: bar 17 (2/4) dragged onto bar 19 (4/4), bar 18 shifting +2 beats
##   - Bars are a grid over fixed audio: no insert/delete, grid ends where audio ends, so the
##     last bar (bar 50) is PARTIAL (cut off at 82.8% where audio terminates)
##   - 3x crops of the partial last bar and of a bar block with its meter
##
##   timeout 300 systemd-run --user --scope --quiet -p MemoryMax=3G -p MemorySwapMax=0 \
##       env XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1600x1000x24" godot --path . \
##       --display-driver x11 --rendering-driver opengl3 --script res://tools/mock-maker-sections.gd

const OUT_W := 1280
const OUT_H := 720
const SONG := "Playback Part 2"
const COURSE := "oni"

const LEVEL_STOPS := [
	Color("#4aa3ff"),
	Color("#3ed1a0"),
	Color("#ffcf3d"),
	Color("#ff8a3a"),
	Color("#ff3a4f"),
	Color("#ff4fd8")
]

static func level_color(lv: float) -> Color:
	var p := clampf((lv - 1.0) / 9.0, 0.0, 1.0) * (LEVEL_STOPS.size() - 1)
	return LEVEL_STOPS[int(p)].lerp(LEVEL_STOPS[mini(int(p) + 1, LEVEL_STOPS.size() - 1)], p - int(p))


func _initialize() -> void:
	var out := OS.get_environment("MOCK_OUT")
	var base := ProjectSettings.globalize_path("res://")
	if out == "":
		out = base.path_join("reports/mockups")
	DirAccess.make_dir_recursive_absolute(out)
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
	sheet.d = d
	sheet.hero = level_color(float(d.doc.level))
	vp.add_child(sheet)

	# 1. Main mockup: SECTIONS mode normal view
	sheet.frame = "sections"
	sheet.queue_redraw()
	await process_frame
	await process_frame
	var img_sections: Image = vp.get_texture().get_image()
	var path_sections := out.path_join("maker_mode_3_sections.png")
	img_sections.save_png(path_sections)
	print("saved ", path_sections)

	# 2. Second mockup: Mid-drag swap view
	sheet.frame = "drag"
	sheet.queue_redraw()
	await process_frame
	await process_frame
	var img_drag: Image = vp.get_texture().get_image()
	var path_drag := out.path_join("maker_mode_3_sections_drag.png")
	img_drag.save_png(path_drag)
	print("saved ", path_drag)

	# 3. 3x Crop of partial last bar (Bar 50 in Row 4)
	# Bar 50 is at x 466..580, cut at 560.4, y 550..646.
	# Crop window x 445..685 captures end of Bar 49, all of Bar 50, OUTRO ribbon, audio end line and text.
	var rect_last := Rect2i(445, 540, 240, 108)
	var crop_last := img_sections.get_region(rect_last)
	crop_last.resize(rect_last.size.x * 3, rect_last.size.y * 3, Image.INTERPOLATE_NEAREST)
	var path_crop_last := out.path_join("maker_mode_3_sections_crop_last.png")
	crop_last.save_png(path_crop_last)
	print("saved ", path_crop_last)

	# 4. 3x Crop of a bar block with its meter (Bar 17 with 2/4 and Bar 18 with 4/4 in Row 0)
	# Row 0 is at y 126..222. Bar 17 is at x 352..413, Bar 18 at x 413..534.
	var rect_meter := Rect2i(350, 122, 240, 108)
	var crop_meter := img_sections.get_region(rect_meter)
	crop_meter.resize(rect_meter.size.x * 3, rect_meter.size.y * 3, Image.INTERPOLATE_NEAREST)
	var path_crop_meter := out.path_join("maker_mode_3_sections_crop_meter.png")
	crop_meter.save_png(path_crop_meter)
	print("saved ", path_crop_meter)

	quit(0)


# ---------- data preparation ----------

func _data() -> Dictionary:
	var base := ProjectSettings.globalize_path("res://")
	var work := base.path_join("reports/maker_modes").path_join(SONG)
	var tkc := work.path_join(SONG + " Oni.tkc")
	if not FileAccess.file_exists(tkc):
		printerr("missing chart: ", tkc)
		return {}

	var read := TkcRead.read_file(tkc)
	if not read.ok:
		printerr("TkcRead: ", read.why)
		return {}
	var doc: TkcDoc = read.doc

	# Define sections across the song for the macro view
	doc.sections = [
		{"label": "INTRO", "from": 1, "to": 8},
		{"label": "VERSE 1", "from": 9, "to": 16},
		{"label": "PRE-CHORUS", "from": 17, "to": 18},
		{"label": "CHORUS 1", "from": 19, "to": 27},
		{"label": "INTERLUDE", "from": 28, "to": 29},
		{"label": "SOLO", "from": 30, "to": 35},
		{"label": "BUILD-UP", "from": 36, "to": 41},
		{"label": "CLIMAX", "from": 42, "to": 47},
		{"label": "OUTRO", "from": 48, "to": 50},
	]

	var rate := doc.rate
	var raw := work.path_join("audio.f32")
	var samples := PackedFloat32Array()
	if FileAccess.file_exists(raw):
		samples = FileAccess.get_file_as_bytes(raw).to_float32_array()
	var length := float(samples.size()) / float(rate)
	var offset_s := float(doc.offset) / float(rate)

	return {
		"doc": doc,
		"path": tkc,
		"rate": rate,
		"samples": samples,
		"length": length,
		"offset_s": offset_s,
		"bpm": float(doc.tempos[0].bpm),
	}


# ---------- Sheet Drawing Component ----------

class Sheet extends Control:
	const W := 1280.0
	const H := 720.0

	const PANEL_X := 16.0
	const PANEL_W := 284.0
	const GUT_X := 306.0
	const GUT_W := 40.0
	const LANE_X := 352.0
	const LANE_W := 912.0  ## fits exactly inside x 352..1264 (1264 - 352 = 912)

	const ROW_N := 5
	const ROW_Y0 := 126.0
	const ROW_H := 96.0
	const ROW_GAP := 10.0

	# Colours from street-print palette and maker look
	const PRINT_INK := Color("#121212")
	const PRINT_PAPER := Color(0.98, 0.98, 0.98)
	const PRINT_GREY := Color(0.8, 0.8, 0.8)
	const PRINT_PLATE := Color(0.19058824, 0.19058824, 0.19058824)

	const NOTE_DON := Color("#eb452c")
	const NOTE_KA := Color("#438ead")
	const NOTE_ROLL := Color("#fcb806")
	const NOTE_BALLOON := Color("#e05ab0")
	const COLOR_GOGO := Color("#ff3a8a")

	var d := {}
	var frame := "sections"  ## "sections" or "drag"
	var hero := Color.WHITE

	var ink := PRINT_INK
	var paper := PRINT_PAPER
	var grey := PRINT_GREY
	var plate := PRINT_PLATE
	var doc: TkcDoc
	var rate := 44100
	var length := 0.0
	var offset_s := 0.0
	var bpm := 124.0
	var by_bar := {}

	# Row bar definitions for the visible window (Rows 3..7 of the song, showing up to bar 50)
	var row_defs := [
		{"first": 17, "bars": [17, 18, 19, 20, 21, 22, 23, 24]},
		{"first": 25, "bars": [25, 26, 27, 28, 29, 30, 31, 32]},
		{"first": 33, "bars": [33, 34, 35, 36, 37, 38, 39, 40]},
		{"first": 41, "bars": [41, 42, 43, 44, 45, 46, 47, 48]},
		{"first": 49, "bars": [49, 50]},  ## Outro & Partial Last Bar!
	]

	# Meter map for quick lookup
	var bar_meters := {}
	# Barline override map (bar 20 has barline turned off)
	var barline_on := {}


	func _init() -> void:
		size = Vector2(W, H)


	func setup() -> void:
		doc = d.doc
		rate = d.rate
		length = d.length
		offset_s = d.offset_s
		bpm = d.bpm

		by_bar.clear()
		for n in doc.expanded():
			if not by_bar.has(n.pos.x):
				by_bar[n.pos.x] = []
			by_bar[n.pos.x].append(n)

		# Setup meter lookup
		for b in range(1, 100):
			bar_meters[b] = Vector2i(4, 4)
		for m in doc.meters:
			var mb: int = m.bar
			var num: int = m.num
			var den: int = m.den
			for b in range(mb, 100):
				bar_meters[b] = Vector2i(num, den)

		# Barlines: all on except bar 20
		for b in range(1, 100):
			barline_on[b] = true
		barline_on[20] = false


	func bar_beats(bar: int) -> float:
		var m: Vector2i = bar_meters.get(bar, Vector2i(4, 4))
		return float(m.x) * (4.0 / float(m.y))


	func is_gogo(bar: int) -> bool:
		for g in doc.gogos:
			if bar >= g.from.x and bar < g.to.x:
				return true
		return false


	func section_of_bar(bar: int) -> Dictionary:
		for s in doc.sections:
			if bar >= s.from and bar <= s.to:
				return s
		return {}


	# ---------- drawing helpers ----------

	func tx(s: String, x: float, y: float, sz: int, col: Color, f := UI.REG, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		UI.text(self, s, Vector2(x, y), sz, col, f, al)


	func tw(s: String, sz: int, f := UI.REG) -> float:
		return UI.tw(s, sz, f)


	func box(r: Rect2, fill: Color, line := Color(0, 0, 0, 0), w := 1.0) -> void:
		if fill.a > 0.0:
			draw_rect(r, fill)
		if line.a > 0.0:
			draw_rect(r, line, false, w)


	# ---------- top level draw ----------

	func _draw() -> void:
		if doc == null:
			setup()
		draw_rect(Rect2(0, 0, W, H), ink)
		_header()
		_mode_line()
		_panel()
		_rows()
		if frame == "drag":
			_mid_drag_overlay()
		_song_strip()


	# ---------- Shared Frame: Header Band y 0..64 ----------

	func _header() -> void:
		box(Rect2(0, 0, W, 64), paper)
		# 1. The title slab: skewed shape top-left x 0..330 (the ONLY skewed shape)
		var lean := UI.SLANT * 64.0
		UI.fill(self, PackedVector2Array([
			Vector2(0, 0),
			Vector2(330, 0),
			Vector2(330 - lean, 64),
			Vector2(0, 64)
		]), ink)

		tx(UI.fit(doc.title, 288.0, 20, UI.BOLD), 16, 27, 20, paper, UI.BOLD)
		var kind := "ONI"
		var kw := tw(kind, 10, UI.CAPS) + 18.0
		box(Rect2(16, 36, kw, 17), hero)
		tx(kind, 16 + kw * 0.5, 48.0, 10, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx("LV %d" % doc.level, 16 + kw + 10.0, 49.0, 13, paper, UI.NUM)
		tx("124 BPM · 50 BARS", 16, 60.0, 7, Color(paper, 0.55), UI.CAPS)

		# 2. Mode bar at x 350, y 14: four plain tabs 150x36, gap 6
		var tabs := [["TIMING", "F1"], ["NOTES", "F2"], ["SECTIONS", "F3"], ["BLUEPRINT", "F4"]]
		var active := 2  ## Mode 3 SECTIONS is active!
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


	## Header right end: exactly matching worker-1 merged tools/mock_maker.gd
	func _transport() -> void:
		var x0 := 976.0 + tw("TAB CYCLES", 12, UI.CAPS) + 10.0
		var right := 1272.0
		var w := (right - x0 - 4.0) * 0.5
		var ys := [10.0, 32.0]

		# play / pause
		box(Rect2(x0, ys[0], w, 20.0), hero)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x0 + 8.0, ys[0] + 5.0),
			Vector2(x0 + 18.0, ys[0] + 10.0),
			Vector2(x0 + 8.0, ys[0] + 15.0)
		]), ink)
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

		# save (and unsaved state)
		box(Rect2(x0 + w + 4.0, ys[1], w, 20.0), Color(hero, 0.14), Color(hero, 0.95))
		tx("UNSAVED", x0 + w + 4.0 + 8.0, ys[1] + 14.0, 8, ink, UI.CAPS)


	# ---------- Shared Frame: Mode Line y 72..112 ----------

	func _mode_line() -> void:
		var name := "SECTIONS"
		tx(name, 16.0, 110.0, UI.TITLE, paper, UI.BOLD)
		var hx := 16.0 + tw(name, UI.TITLE, UI.BOLD) + 26.0

		var hint := "DRAG BARS TO REORDER · RESIZE CHANGES METER · SHIFT+CLICK SELECTS · BARS REST ON FIXED AUDIO GRID"
		if frame == "drag":
			hint = "DRAGGING BAR 17 (2/4) ONTO BAR 19 (4/4) · BARS 18 SHIFT +2 BEATS · ESC CANCELS"
		tx(hint, hx, 104.0, UI.SMALL, Color(grey, 0.85))


	# ---------- Mode 3: Left Panel (Macro Tools & Inspector) ----------

	func _panel() -> void:
		var r := Rect2(PANEL_X, ROW_Y0 - 2.0, PANEL_W, 532.0)
		box(r, Color(plate, 0.60), Color(paper, 0.14))
		var x := PANEL_X + 14.0

		# 1. Macro Arrangement Header
		tx("MACRO ARRANGEMENT", x, ROW_Y0 + 16.0, 10, grey, UI.CAPS)
		tx("50 BARS", x, ROW_Y0 + 44.0, 24, paper, UI.NUM)
		tx("104.68 s AUDIO", PANEL_X + PANEL_W - 14.0, ROW_Y0 + 44.0, 11, Color(grey, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_line(Vector2(x, ROW_Y0 + 52.0), Vector2(PANEL_X + PANEL_W - 14.0, ROW_Y0 + 52.0), Color(paper, 0.15), 1.0)

		# 2. Selected Bars Inspector
		if frame == "drag":
			tx("SWAP IN PROGRESS", x, ROW_Y0 + 72.0, 10, hero, UI.CAPS)
			var sel_r := Rect2(x, ROW_Y0 + 80.0, PANEL_W - 28.0, 142.0)
			box(sel_r, Color(paper, 0.04), Color(hero, 0.8), 1.5)
			tx("BAR 17 ⇄ BAR 19", x + 10.0, ROW_Y0 + 100.0, 14, hero, UI.NUM)
			tx("SWAPPING 2/4 WITH 4/4", x + 10.0, ROW_Y0 + 114.0, 8, Color(grey, 0.9), UI.CAPS)
			tx("LENGTH MISMATCH", PANEL_X + PANEL_W - 24.0, ROW_Y0 + 100.0, 8, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)

			tx("INTERVENING BARS", x + 10.0, ROW_Y0 + 134.0, 9, grey, UI.CAPS)
			var shift_box := Rect2(x + 10.0, ROW_Y0 + 142.0, PANEL_W - 48.0, 24.0)
			box(shift_box, Color(hero, 0.16), hero, 1.0)
			tx("BARS 18 SHIFT +2 BEATS", shift_box.get_center().x, ROW_Y0 + 158.0, 9, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			tx("WHEN LENGTHS DIFFER, BARS BETWEEN SHIFT", x + 10.0, ROW_Y0 + 178.0, 7, Color(grey, 0.75), UI.CAPS)

			var btn_esc := Rect2(x + 10.0, ROW_Y0 + 188.0, PANEL_W - 48.0, 22.0)
			box(btn_esc, Color(paper, 0.08), Color(paper, 0.35))
			tx("ESC · CANCEL SWAP", btn_esc.get_center().x, ROW_Y0 + 203.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			tx("SELECTION INSPECTOR", x, ROW_Y0 + 72.0, 10, grey, UI.CAPS)
			var sel_r := Rect2(x, ROW_Y0 + 80.0, PANEL_W - 28.0, 142.0)
			box(sel_r, Color(paper, 0.04), Color(hero, 0.8), 1.5)
			tx("BARS 21–24", x + 10.0, ROW_Y0 + 100.0, 14, hero, UI.NUM)
			tx("4 BARS SELECTED", x + 10.0, ROW_Y0 + 114.0, 8, Color(grey, 0.9), UI.CAPS)
			tx("28 NOTES · 7.74 s", PANEL_X + PANEL_W - 24.0, ROW_Y0 + 100.0, 9, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)

			# Meter changer
			tx("METER", x + 10.0, ROW_Y0 + 134.0, 9, grey, UI.CAPS)
			var meters := ["4/4", "3/4", "2/4", "6/8", "8/4"]
			var mx := x + 10.0
			for m in meters:
				var on: bool = m == "4/4"
				var mw := 36.0
				var mr := Rect2(mx, ROW_Y0 + 142.0, mw, 20.0)
				box(mr, hero if on else Color(paper, 0.05), Color(hero if on else paper, 0.3))
				tx(m, mr.get_center().x, ROW_Y0 + 156.0, 9, ink if on else paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
				mx += mw + 5.0
			tx("CHANGING METER SHIFTS LATER BARS OVER AUDIO", x + 10.0, ROW_Y0 + 174.0, 7, Color(grey, 0.65), UI.CAPS)

			# Toggles: Barline & Go-Go
			var tog_w := (PANEL_W - 48.0) * 0.5
			var b_barline := Rect2(x + 10.0, ROW_Y0 + 184.0, tog_w, 24.0)
			box(b_barline, Color(paper, 0.08), Color(paper, 0.35))
			tx("✓ BARLINE ON", b_barline.get_center().x, ROW_Y0 + 199.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

			var b_gogo := Rect2(x + 10.0 + tog_w + 8.0, ROW_Y0 + 184.0, tog_w, 24.0)
			box(b_gogo, Color(COLOR_GOGO, 0.25), Color(COLOR_GOGO, 0.9))
			tx("★ GO-GO TIME", b_gogo.get_center().x, ROW_Y0 + 199.0, 8, COLOR_GOGO, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# 3. Quick Action Buttons
		var ax := x
		var btn_w := (PANEL_W - 36.0) * 0.5
		var btn_swap := Rect2(ax, ROW_Y0 + 232.0, btn_w, 24.0)
		box(btn_swap, Color(paper, 0.06), Color(paper, 0.3))
		tx("⇄ SWAP BARS", btn_swap.get_center().x, ROW_Y0 + 247.0, 9, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		var btn_copy := Rect2(ax + btn_w + 8.0, ROW_Y0 + 232.0, btn_w, 24.0)
		box(btn_copy, Color(paper, 0.06), Color(paper, 0.3))
		tx("⎘ COPY (ALT+DRAG)", btn_copy.get_center().x, ROW_Y0 + 247.0, 8, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# 4. Sections Overview List
		tx("SECTIONS IN SONG", x, ROW_Y0 + 278.0, 10, grey, UI.CAPS)
		tx("9 SECTIONS", PANEL_X + PANEL_W - 14.0, ROW_Y0 + 278.0, 8, Color(grey, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var sy := ROW_Y0 + 288.0
		for s in doc.sections:
			var is_cur: bool = s.label == "CHORUS 1"
			var sr := Rect2(x, sy, PANEL_W - 28.0, 16.0)
			box(sr, Color(hero if is_cur else paper, 0.08 if is_cur else 0.02))
			var col: Color = hero if is_cur else Color(paper, 0.85)
			tx(s.label, x + 6.0, sy + 12.0, 8, col, UI.CAPS)
			if s.label.contains("CHORUS") or s.label == "SOLO" or s.label == "CLIMAX":
				tx("★", x + 115.0, sy + 12.0, 8, COLOR_GOGO, UI.CAPS)
			tx("BARS %d–%d" % [s.from, s.to], PANEL_X + PANEL_W - 20.0, sy + 12.0, 8, Color(grey, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
			sy += 18.0

		# 5. Fixed Audio Grid Notice & Partial Last Bar Legend
		var grid_box := Rect2(x, ROW_Y0 + 460.0, PANEL_W - 28.0, 62.0)
		box(grid_box, Color(ink, 0.4), Color(Color("#ffcf3d"), 0.7), 1.2)
		tx("FIXED AUDIO GRID RULE", x + 8.0, ROW_Y0 + 476.0, 8, Color("#ffcf3d"), UI.CAPS)
		tx("BARS NEVER INSERT OR DELETE OVER FIXED AUDIO", x + 8.0, ROW_Y0 + 489.0, 7, paper, UI.CAPS)
		tx("LAST BAR (50) IS PARTIAL · CUTS AT 82.8%", x + 8.0, ROW_Y0 + 501.0, 8, hero, UI.CAPS)
		tx("AUDIO ENDS AT BEAT 3.3 / 4.0 · 104.68 s", x + 8.0, ROW_Y0 + 513.0, 7, grey, UI.NUM)


	# ---------- Mode 3: Rows Area (5 Rows of 8-Bar Layout) ----------

	func _rows() -> void:
		for r in ROW_N:
			_row(r)


	func _row(r: int) -> void:
		var y := ROW_Y0 + float(r) * (ROW_H + ROW_GAP)
		var def: Dictionary = row_defs[r]
		var first: int = def.first
		var bars: Array = def.bars
		var last: int = bars[-1]

		# Gutter: Row label and bar range
		box(Rect2(GUT_X, y, GUT_W, ROW_H), Color(plate, 0.55), Color(paper, 0.12))
		tx("R%d" % (r + 3), GUT_X + 6.0, y + 26.0, 16, paper, UI.NUM)
		tx("%d–%d" % [first, last], GUT_X + 6.0, y + 42.0, 8, Color(grey, 0.85), UI.CAPS)
		tx("8 BARS" if bars.size() >= 8 else "%d BARS" % bars.size(), GUT_X + 6.0, y + 56.0, 7, Color(grey, 0.6), UI.CAPS)

		# Lane background: exact bounds x 352..1264
		box(Rect2(LANE_X, y, LANE_W, ROW_H), Color(ink, 0.45), Color(paper, 0.12))

		# Compute bar widths and positions:
		var bar_x := {}
		var bar_w := {}
		var cur_x := LANE_X

		if r < 4:
			# Rows 0..3: Full 8-bar rows scaled to LANE_W by their lengths (Fix 1)
			var total_beats := 0.0
			for b in bars:
				total_beats += bar_beats(b)
			var px_per_beat := LANE_W / total_beats
			for b in bars:
				var beats := bar_beats(b)
				var bw := beats * px_per_beat
				bar_x[b] = cur_x
				bar_w[b] = bw
				cur_x += bw
		else:
			# Row 4: Partial outro row (bars 49..50)
			# Standard 8-bar row scale (32 beats = 912 px -> 28.5 px/beat)
			var px_per_beat := LANE_W / 32.0
			for b in bars:
				var beats := bar_beats(b)
				var bw := beats * px_per_beat
				bar_x[b] = cur_x
				bar_w[b] = bw
				cur_x += bw

		# First pass: Draw Section and Go-Go bands above the bars
		_draw_bands_for_row(y, bars, bar_x, bar_w)

		# Second pass: Draw each bar block
		for b in bars:
			var bx: float = float(bar_x[b])
			var bw: float = float(bar_w[b])

			if b == 50:
				_draw_partial_last_bar(bx, y, bw)
			elif frame == "drag" and r == 0:
				if b == 17:
					# Origin placeholder at beats 0..2 (x = 352.0 .. 412.8)
					_draw_drag_origin(bx, y, bw)
					# Ghost gap at beats 2..4 vacated by Bar 18 shifting (x = 412.8 .. 473.6)
					_draw_drag_gap(bx + bw, y, 60.8)
				elif b == 18:
					# Shifted Bar 18 at beats 4..8 (x = 473.6 .. 595.2)
					_draw_drag_shifted_bar18(bx + 60.8, y, bw)
				elif b == 19:
					# Drop target slot at beats 8..10 (x = 595.2 .. 656.0, width 60.8 px = 2 beats)
					_draw_drag_target_slot(595.2, y, 60.8)
				else:
					_draw_bar_block(b, bx, y, bw, false, false, false, false)
			else:
				var is_selected: bool = (b >= 21 and b <= 24 and frame == "sections")
				_draw_bar_block(b, bx, y, bw, is_selected, false, false, false)

		# Only for Row 4 (Outro): draw the empty audio termination area beyond Bar 50
		if r == 4:
			var cut_x: float = float(bar_x[50]) + float(bar_w[50])
			var rem_w: float = (LANE_X + LANE_W) - cut_x
			var rem_r := Rect2(cut_x, y + 26.0, rem_w, ROW_H - 28.0)
			box(rem_r, Color(ink, 0.7), Color(paper, 0.08))
			_draw_diagonal_hatch(rem_r, Color(paper, 0.05), 16.0)
			tx("SONG AUDIO ENDED AT 104.68 s", cut_x + 16.0, y + ROW_H * 0.5 + 8.0, 8, Color(grey, 0.5), UI.CAPS)
			tx("FIXED AUDIO GRID TERMINATION", cut_x + 16.0, y + ROW_H * 0.5 + 22.0, 7, Color(grey, 0.35), UI.CAPS)


	func _draw_bands_for_row(y: float, bars: Array, bar_x: Dictionary, bar_w: Dictionary) -> void:
		# Single-pass 1: Section Ribbons
		var i := 0
		while i < bars.size():
			var b: int = bars[i]
			var sec := section_of_bar(b)
			var j := i
			var sec_x0: float = float(bar_x[b])
			var sec_w := 0.0
			while j < bars.size() and section_of_bar(bars[j]).get("label") == sec.get("label"):
				sec_w += float(bar_w[bars[j]])
				j += 1

			if not sec.is_empty():
				var s_rect := Rect2(sec_x0 + 1.0, y + 2.0, sec_w - 2.0, 11.0)
				var sec_col := hero.lerp(paper, 0.2)
				box(s_rect, Color(sec_col, 0.18), Color(sec_col, 0.6))
				var s_lbl: String = sec.label
				if sec.from < bars[0]:
					s_lbl = "← " + s_lbl
				if sec.to > bars[-1]:
					s_lbl = s_lbl + " →"
				var tx_x := s_rect.position.x + 6.0
				if s_lbl.contains("OUTRO"):
					tx_x = maxf(s_rect.position.x + 6.0, 470.0)
				tx(s_lbl, tx_x, s_rect.position.y + 9.0, 8, sec_col, UI.CAPS)

			i = j

		# Single-pass 2: Go-Go Ribbons
		i = 0
		while i < bars.size():
			var b: int = bars[i]
			var gogo := is_gogo(b)
			var j := i
			var gogo_x0: float = float(bar_x[b])
			var gogo_w := 0.0
			while j < bars.size() and is_gogo(bars[j]) == gogo:
				gogo_w += float(bar_w[bars[j]])
				j += 1

			if gogo:
				var g_rect := Rect2(gogo_x0 + 1.0, y + 14.0, gogo_w - 2.0, 10.0)
				box(g_rect, Color(COLOR_GOGO, 0.35), Color(COLOR_GOGO, 0.9))
				tx("★ GO-GO TIME ★", g_rect.position.x + 6.0, g_rect.position.y + 8.0, 7, paper, UI.CAPS)

			i = j


	# ---------- Drag Mode Specialized Helpers (Fix 3: Zero Overlap) ----------

	func _draw_drag_origin(bx: float, y: float, bw: float) -> void:
		var gap := 2.5
		var r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)
		box(r, Color(ink, 0.65), Color(hero, 0.6), 1.0)
		_draw_dashed_rect(r, Color(hero, 0.75), 4.0)
		tx("[ BAR 17 ]", r.get_center().x, r.get_center().y - 2.0, 10, Color(hero, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		tx("ORIGIN · 2/4", r.get_center().x, r.get_center().y + 12.0, 7, Color(grey, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


	func _draw_drag_gap(gx: float, y: float, gw: float) -> void:
		var gap := 2.5
		var r := Rect2(gx + gap * 0.5, y + 26.0, gw - gap, ROW_H - 28.0)
		box(r, Color(ink, 0.35), Color(hero, 0.3), 1.0)
		_draw_dashed_rect(r, Color(hero, 0.4), 4.0)
		tx("▶ +2 BEATS", r.get_center().x, r.get_center().y + 4.0, 7, Color(hero, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


	func _draw_drag_shifted_bar18(bx: float, y: float, bw: float) -> void:
		var gap := 2.5
		var r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)
		box(r, Color(plate, 0.85), hero, 1.5)

		# Barline on left
		draw_line(Vector2(r.position.x, r.position.y), Vector2(r.position.x, r.end.y), hero, 2.0)

		# Top banner: ONE clear label ("bars 18 shift +2 beats")
		var badge := Rect2(r.position.x + 3.0, r.position.y + 3.0, r.size.x - 6.0, 13.0)
		box(badge, Color(hero, 0.22), hero, 1.0)
		tx("bars 18 shift +2 beats", badge.get_center().x, badge.position.y + 9.5, 7, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# Row 2: Bar number, grab dots, meter badge (cleanly aligned)
		tx("18", r.position.x + 6.0, r.position.y + 30.0, 13, hero, UI.NUM)
		var gx := r.get_center().x - 7.0
		var gy := r.position.y + 22.0
		for row_i in 2:
			for col_i in 3:
				draw_circle(Vector2(gx + col_i * 6.0, gy + row_i * 4.0), 1.0, Color(paper, 0.35))
		var mr := Rect2(r.end.x - 32.0, r.position.y + 19.0, 26.0, 14.0)
		box(mr, Color(paper, 0.05), Color(paper, 0.25), 1.0)
		tx("4/4", mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.85), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

		# Row 3: Mini rhythm notes
		_draw_mini_notes(18, r, Vector2i(4, 4))

		# Row 4: Note count
		tx("8 NOTES", r.end.x - 4.0, r.end.y - 4.0, 7, Color(grey, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


	func _draw_drag_target_slot(bx: float, y: float, bw: float) -> void:
		var gap := 2.5
		var r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)
		box(r, Color(hero, 0.12), hero, 2.0)
		_draw_dashed_rect(r, Color(hero, 0.5), 4.0)

		# Clear drop target label at bottom of slot (visible below the lifted card)
		var badge := Rect2(r.position.x + 1.0, r.end.y - 14.0, r.size.x - 2.0, 12.0)
		box(badge, hero)
		tx("▼ DROP TARGET", badge.get_center().x, badge.position.y + 8.0, 5, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


	# ---------- A Grabbable Bar Block ----------

	func _draw_bar_block(b: int, bx: float, y: float, bw: float, is_sel: bool, is_origin: bool, is_target: bool, is_shifting: bool) -> void:
		var gap := 2.5
		var block_r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)

		# State: Mid-drag origin placeholder (Bar 17)
		if is_origin:
			box(block_r, Color(ink, 0.6), Color(hero, 0.6), 1.0)
			_draw_dashed_rect(block_r, Color(hero, 0.75), 4.0)
			tx("[ BAR 17 ]", block_r.get_center().x, block_r.get_center().y - 2.0, 10, Color(hero, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			tx("ORIGIN · 2/4", block_r.get_center().x, block_r.get_center().y + 12.0, 7, Color(grey, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			return

		# State: Mid-drag shifting intervening bar (Bar 18 shifts right by +2 beats = +60.8 px)
		if is_shifting:
			var shift_dx := 60.8
			# Draw ghost box at original 2-beat space left behind
			var ghost_r := Rect2(bx + gap * 0.5, y + 26.0, shift_dx, ROW_H - 28.0)
			box(ghost_r, Color(ink, 0.3), Color(hero, 0.25), 1.0)
			_draw_dashed_rect(ghost_r, Color(hero, 0.4), 4.0)
			tx("▶ +2 BEATS", ghost_r.get_center().x, ghost_r.get_center().y + 4.0, 7, Color(hero, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

			# Shift Bar 18 block position
			block_r.position.x += shift_dx

		# Normal / Selected / Target Fill and Outline
		var fill_col := Color(plate, 0.70)
		var line_col := Color(paper, 0.25)
		var line_w := 1.0

		if is_sel:
			fill_col = Color(hero, 0.16)
			line_col = hero
			line_w = 2.0
		elif is_shifting:
			fill_col = Color(plate, 0.85)
			line_col = hero
			line_w = 1.5
		elif is_target:
			fill_col = Color(hero, 0.18)
			line_col = hero
			line_w = 2.0

		box(block_r, fill_col, line_col, line_w)

		# State: Target drop indicator (Fix 3: non-overlapping clear banner)
		if is_target:
			var drop_badge := Rect2(block_r.position.x + 3.0, block_r.position.y + 2.0, block_r.size.x - 6.0, 12.0)
			box(drop_badge, hero)
			tx("▼ DROP TARGET", drop_badge.get_center().x, drop_badge.position.y + 9.0, 7, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# Barline: Left vertical edge
		var bl_on: bool = barline_on.get(b, true)
		if bl_on:
			draw_line(Vector2(block_r.position.x, block_r.position.y),
				Vector2(block_r.position.x, block_r.end.y),
				Color(paper, 0.85) if not (is_sel or is_shifting or is_target) else hero, 2.0)
		else:
			# Barline turned OFF: Dashed line and small [✕ NO BL] badge at bottom-left
			_draw_dashed_line(Vector2(block_r.position.x, block_r.position.y),
				Vector2(block_r.position.x, block_r.end.y), Color(paper, 0.3), 1.5, 4.0)
			var nbl_r := Rect2(block_r.position.x + 4.0, block_r.end.y - 15.0, 42.0, 11.0)
			box(nbl_r, Color(ink, 0.85), Color(paper, 0.35))
			tx("✕ NO BL", nbl_r.get_center().x, nbl_r.position.y + 8.0, 6, Color(paper, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# Top row of block: Bar number, Grab handle, Meter badge
		var ty := block_r.position.y + (26.0 if (is_target or is_shifting) else 14.0)
		var num_col := hero if (is_sel or is_target or is_shifting) else paper
		tx(str(b), block_r.position.x + 6.0, ty, 13, num_col, UI.NUM)

		# Fix 3: Intervening bar single clear label ("bars 18 shift +2 beats")
		if is_shifting:
			var shift_badge := Rect2(block_r.position.x + 3.0, block_r.position.y + 2.0, block_r.size.x - 6.0, 12.0)
			box(shift_badge, Color(hero, 0.22), hero, 1.0)
			tx("bars 18 shift +2 beats", shift_badge.get_center().x, shift_badge.position.y + 9.0, 7, hero, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# Grab handle: 6 dots (two rows of 3) for standard bars, 3 vertical dots for narrow bars
		if block_r.size.x > 75.0:
			var gx := block_r.get_center().x - 7.0
			var gy := block_r.position.y + (18.0 if (is_target or is_shifting) else 6.0)
			for row_i in 2:
				for col_i in 3:
					draw_circle(Vector2(gx + col_i * 6.0, gy + row_i * 4.0), 1.0, Color(paper, 0.35))
		elif block_r.size.x > 45.0:
			var gx := block_r.position.x + 23.0
			for row_i in 3:
				draw_circle(Vector2(gx, block_r.position.y + 6.0 + row_i * 4.0), 1.0, Color(paper, 0.35))

		# Meter badge: e.g. [ 4/4 ], or highlighted [ 2/4 ] / [ 6/4 ]
		var m: Vector2i = bar_meters.get(b, Vector2i(4, 4))
		var m_str := "%d/%d" % [m.x, m.y]
		var is_odd_meter: bool = (m.x != 4 or m.y != 4)
		var mw := tw(m_str, 8, UI.NUM) + 8.0
		var my := block_r.position.y + (15.0 if (is_target or is_shifting) else 3.0)
		var mr := Rect2(block_r.end.x - mw - 4.0, my, mw, 14.0)
		if is_odd_meter:
			box(mr, Color(hero, 0.25), Color(hero, 0.9), 1.0)
			tx(m_str, mr.get_center().x, mr.position.y + 11.0, 8, hero, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			box(mr, Color(paper, 0.05), Color(paper, 0.20), 1.0)
			tx(m_str, mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

		# Mini rhythm notes inside the bar block
		_draw_mini_notes(b, block_r, m)

		# Bottom row of block: Note count badge
		var notes: Array = by_bar.get(b, [])
		var n_cnt := notes.size()
		if n_cnt > 0:
			var cnt_str := "%d NOTES" % n_cnt
			tx(cnt_str, block_r.end.x - 4.0, block_r.end.y - 4.0, 7, Color(grey, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


	func _draw_mini_notes(b: int, r: Rect2, m: Vector2i) -> void:
		var notes: Array = by_bar.get(b, [])
		var cy := r.position.y + r.size.y * 0.62
		var beats_total := float(m.x) * (4.0 / float(m.y))
		var track_x0 := r.position.x + 6.0
		var track_w := r.size.x - 12.0

		# Central track line
		draw_line(Vector2(track_x0, cy), Vector2(track_x0 + track_w, cy), Color(paper, 0.12), 1.0)

		# Beat subdivision ticks
		for beat_i in range(1, int(beats_total)):
			var bx := track_x0 + (float(beat_i) / beats_total) * track_w
			draw_line(Vector2(bx, cy - 4.0), Vector2(bx, cy + 4.0), Color(paper, 0.16), 1.0)

		# Draw note markers
		for n in notes:
			var beat_pos: float = float(n.pos.y) + (float(n.pos.z) / float(n.pos.w))
			var frac := clampf(beat_pos / beats_total, 0.0, 1.0)
			var nx := track_x0 + frac * track_w
			var kind: int = n.kind

			if kind == TkcCheck.KIND_DON or kind == TkcCheck.KIND_DON_BIG:
				var rad: float = 4.2 if kind == TkcCheck.KIND_DON_BIG else 3.2
				draw_circle(Vector2(nx, cy), rad, NOTE_DON)
				draw_arc(Vector2(nx, cy), rad, 0.0, TAU, 12, paper, 1.0)
			elif kind == TkcCheck.KIND_KA or kind == TkcCheck.KIND_KA_BIG:
				var rad: float = 4.2 if kind == TkcCheck.KIND_KA_BIG else 3.2
				draw_circle(Vector2(nx, cy), rad, NOTE_KA)
				draw_arc(Vector2(nx, cy), rad, 0.0, TAU, 12, paper, 1.0)
			elif kind >= TkcCheck.KIND_ROLL:
				var pill_w := 14.0
				var col := NOTE_BALLOON if kind == TkcCheck.KIND_BALLOON else NOTE_ROLL
				draw_rect(Rect2(nx, cy - 3.0, pill_w, 6.0), col)
				draw_rect(Rect2(nx, cy - 3.0, pill_w, 6.0), ink, false, 1.0)


	# ---------- The Partial Last Bar (Bar 50) ----------

	func _draw_partial_last_bar(bx: float, y: float, bw: float) -> void:
		var gap := 2.5
		var full_r := Rect2(bx + gap * 0.5, y + 26.0, bw - gap, ROW_H - 28.0)

		# Bar 50: 4/4 meter = 4.0 beats. Audio stops at 3.31 beats (82.76%)
		var frac_audio := 0.8276
		var audio_w := (bw - gap) * frac_audio
		var dead_w := (bw - gap) * (1.0 - frac_audio)

		# 1. Active audio portion of the bar
		var active_r := Rect2(full_r.position.x, full_r.position.y, audio_w, full_r.size.y)
		box(active_r, Color(plate, 0.75), Color(paper, 0.35))

		# Barline on left
		draw_line(Vector2(active_r.position.x, active_r.position.y),
			Vector2(active_r.position.x, active_r.end.y), Color(paper, 0.85), 2.0)

		# Bar number & meter
		tx("50", active_r.position.x + 6.0, active_r.position.y + 14.0, 13, Color("#ffcf3d"), UI.NUM)
		var mr := Rect2(active_r.end.x - 30.0, active_r.position.y + 3.0, 26.0, 14.0)
		box(mr, Color(paper, 0.05), Color(paper, 0.2))
		tx("4/4", mr.get_center().x, mr.position.y + 11.0, 8, Color(paper, 0.7), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

		# Grab handle dots on active portion
		var gx := active_r.position.x + active_r.size.x * 0.45
		for row_i in 2:
			for col_i in 3:
				draw_circle(Vector2(gx + col_i * 6.0, active_r.position.y + 6.0 + row_i * 4.0), 1.0, Color(paper, 0.35))

		# Mini notes in active section
		_draw_mini_notes(50, active_r, Vector2i(4, 4))

		# Partial badge (cleanly positioned inside active portion)
		var badge_r := Rect2(active_r.position.x + 6.0, active_r.end.y - 16.0, active_r.size.x - 12.0, 13.0)
		box(badge_r, Color(Color("#ffcf3d"), 0.20), Color("#ffcf3d", 0.8), 1.0)
		tx("PARTIAL · 83%", badge_r.get_center().x, badge_r.position.y + 10.0, 7, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)

		# 2. Audio End Boundary Barrier Line
		var cut_x := active_r.end.x
		draw_line(Vector2(cut_x, active_r.position.y - 6.0), Vector2(cut_x, active_r.end.y + 4.0), Color("#ffcf3d"), 2.5)

		# Top warning flag & label: placed above the bar block
		var flag_pts := PackedVector2Array([
			Vector2(cut_x, active_r.position.y - 10.0),
			Vector2(cut_x + 8.0, active_r.position.y - 5.0),
			Vector2(cut_x, active_r.position.y)
		])
		draw_colored_polygon(flag_pts, Color("#ffcf3d"))
		tx("▲ AUDIO END (104.68 s)", cut_x + 10.0, active_r.position.y - 2.0, 7, Color("#ffcf3d"), UI.CAPS)

		# 3. Missing Audio portion (Hatched / Cut off)
		var dead_r := Rect2(cut_x, full_r.position.y, dead_w, full_r.size.y)
		box(dead_r, Color(ink, 0.85), Color(Color("#ffcf3d"), 0.5), 1.0)
		_draw_diagonal_hatch(dead_r, Color(Color("#ffcf3d"), 0.35), 8.0)

		# Cutoff label
		var cut_lbl := Rect2(dead_r.position.x + 2.0, dead_r.position.y + 6.0, dead_r.size.x - 4.0, 14.0)
		box(cut_lbl, Color(ink, 0.9), Color("#ffcf3d", 0.7))
		tx("CUT", cut_lbl.get_center().x, cut_lbl.position.y + 11.0, 6, Color("#ffcf3d"), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


	# ---------- Mid-Drag Overlay: Swap Mechanics (Fix 3) ----------

	func _mid_drag_overlay() -> void:
		# Floating dragged Bar 17 (2/4 meter, compact width ~58 px)
		# Positioned hovering directly over the drop target slot (Bar 19 at x 595..656)
		# Lifted to y 124 px so drop target indicator is completely visible at slot bottom
		var cur_pos := Vector2(596.5, 124.0)
		var float_w := 60.8 - 2.5
		var float_h := ROW_H - 28.0

		# Motion guide curve from Slot 17 curving cleanly above the lane to Floating Bar 17
		var p0 := Vector2(395.0, ROW_Y0 + 24.0)
		var p1 := Vector2(500.0, ROW_Y0 + 6.0)
		var p2 := Vector2(cur_pos.x + 10.0, cur_pos.y + 8.0)
		var prev := p0
		for step_i in range(1, 13):
			var t := float(step_i) / 12.0
			var pt := p0.lerp(p1, t).lerp(p1.lerp(p2, t), t)
			if step_i % 2 == 1:
				draw_line(prev, pt, Color(hero, 0.65), 1.5)
			prev = pt

		# Drop shadow under dragged block
		var shadow_r := Rect2(cur_pos.x + 4.0, cur_pos.y + 6.0, float_w, float_h)
		box(shadow_r, Color(0, 0, 0, 0.75))

		# The floating block
		var float_r := Rect2(cur_pos.x, cur_pos.y, float_w, float_h)
		box(float_r, Color(plate, 0.96), hero, 2.0)

		# Barline on left
		draw_line(Vector2(float_r.position.x, float_r.position.y),
			Vector2(float_r.position.x, float_r.end.y), hero, 2.0)

		# Bar number & meter
		tx("17", float_r.position.x + 5.0, float_r.position.y + 14.0, 12, hero, UI.NUM)
		var mr := Rect2(float_r.end.x - 28.0, float_r.position.y + 3.0, 24.0, 14.0)
		box(mr, Color(hero, 0.25), hero, 1.0)
		tx("2/4", mr.get_center().x, mr.position.y + 11.0, 8, hero, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

		# Mini notes inside dragged block
		_draw_mini_notes(17, float_r, Vector2i(2, 4))

		# Drag handle / Cursor arrow at top-left
		var ptr_pts := PackedVector2Array([
			Vector2(cur_pos.x - 2.0, cur_pos.y - 2.0),
			Vector2(cur_pos.x + 14.0, cur_pos.y + 10.0),
			Vector2(cur_pos.x + 7.0, cur_pos.y + 10.0),
			Vector2(cur_pos.x + 10.0, cur_pos.y + 18.0),
			Vector2(cur_pos.x + 6.0, cur_pos.y + 19.0),
			Vector2(cur_pos.x + 3.0, cur_pos.y + 12.0),
			Vector2(cur_pos.x - 2.0, cur_pos.y + 16.0)
		])
		draw_colored_polygon(ptr_pts, paper)
		draw_polyline(ptr_pts, ink, 1.2, true)


	# ---------- Whole-Song Strip y 676..712 ----------

	func _song_strip() -> void:
		var band := Rect2(14, 678, W - 28, 32)
		draw_rect(band, Color(plate, 0.9))

		# Bar note counts & density
		var counts := {}
		for n in doc.expanded():
			counts[n.pos.x] = counts.get(n.pos.x, 0) + 1

		var total_bars := 50
		var bar_w_strip := band.size.x / float(total_bars)

		for b in range(1, total_bars + 1):
			var c: int = counts.get(b, 0)
			var bx := band.position.x + float(b - 1) * bar_w_strip
			if is_gogo(b):
				draw_rect(Rect2(bx, band.position.y + 1.0, bar_w_strip, 4.0), Color(COLOR_GOGO, 0.8))
			if c > 0:
				var h := clampf(float(c) / 12.0, 0.15, 1.0) * (band.size.y - 8.0)
				draw_rect(Rect2(bx, band.end.y - h, bar_w_strip - 0.5, h), Color(paper, 0.55))
			# Subtle barline ticks
			if b % 8 == 1:
				draw_line(Vector2(bx, band.position.y), Vector2(bx, band.position.y + 6.0), Color(paper, 0.7), 1.0)

		# Outline
		draw_rect(band, Color(paper, 0.25), false, 1.0)

		# Active Viewport Window: Rows 3..7 (Bars 17–50)
		var win_x0 := band.position.x + (16.0 / float(total_bars)) * band.size.x
		var win_x1 := band.position.x + band.size.x
		var win_r := Rect2(win_x0, band.position.y, win_x1 - win_x0, band.size.y)
		box(win_r, Color(hero, 0.16), Color(hero, 0.95), 1.5)

		# Playhead line
		var play_bar := 17.0
		var px := band.position.x + (play_bar / float(total_bars)) * band.size.x
		draw_rect(Rect2(px - 1.0, band.position.y - 2.0, 2.0, band.size.y + 4.0), paper)


	# ---------- Line and Shape Utilities ----------

	func _draw_dashed_line(from: Vector2, to: Vector2, col: Color, width := 1.0, step := 6.0) -> void:
		var dist := from.distance_to(to)
		var dir := (to - from).normalized()
		var cur := 0.0
		while cur < dist:
			var p0 := from + dir * cur
			var p1 := from + dir * minf(cur + step * 0.5, dist)
			draw_line(p0, p1, col, width)
			cur += step


	func _draw_dashed_rect(r: Rect2, col: Color, step := 6.0) -> void:
		_draw_dashed_line(r.position, Vector2(r.end.x, r.position.y), col, 1.0, step)
		_draw_dashed_line(Vector2(r.end.x, r.position.y), r.end, col, 1.0, step)
		_draw_dashed_line(r.end, Vector2(r.position.x, r.end.y), col, 1.0, step)
		_draw_dashed_line(Vector2(r.position.x, r.end.y), r.position, col, 1.0, step)


	func _draw_diagonal_hatch(r: Rect2, col: Color, spacing := 10.0) -> void:
		var x0 := r.position.x
		var y0 := r.position.y
		var x1 := r.end.x
		var y1 := r.end.y
		var h := r.size.y

		var sx := x0 - h
		while sx < x1:
			var p0 := Vector2(clampf(sx, x0, x1), y0 + clampf(x0 - sx, 0.0, h))
			var p1 := Vector2(clampf(sx + h, x0, x1), y0 + clampf(x1 - sx, 0.0, h))
			if p0.x < x1 and p1.x > x0:
				draw_line(p0, p1, col, 1.0)
			sx += spacing
