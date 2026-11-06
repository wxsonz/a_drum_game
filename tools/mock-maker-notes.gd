extends SceneTree
## Mockups of the chart maker split into four modes (the human's design, 2026-11-06): this tool draws
## this worker's two of them, NOTES (mode 2) and BLUEPRINT (mode 4), as 1280x720 PNGs. Design only,
## static frames: no input, nothing here is used by the game. Real data: the song copy at
## reports/maker_modes/Playback Part 2/ (its .tkc built from the library TJA with TjaToTkc; the
## audio's length from the ogg). The shared frame is the one the four modes draw alike (copied from
## worker-1's tools/mock_maker.gd so the four pictures match): the paper header band with the song's
## skewed ink slab (title / ONI chip / LV / BPM · BARS), the MODE BAR (TIMING F1 · NOTES F2 ·
## SECTIONS F3 · BLUEPRINT F4, the active tab filled with the course colour), TAB CYCLES, the 2x2
## transport at the right (PLAY/PAUSE, TEST PLAY, PREVIEW V, UNSAVED), the mode's name big with its
## one-line hint, the whole-song strip at the foot. Plain rectangles everywhere else.
##   MOCK_OUT=DIR godot --path . --display-driver x11 --rendering-driver opengl3 --script res://tools/mock-maker-notes.gd
## (under xvfb-run if there is no display: it needs a renderer to take the pictures; see the task
## card for the memory limit and XDG_DATA_HOME). Writes DIR/maker_mode_2_notes.png,
## DIR/maker_mode_4_blueprint.png and 3x crops: DIR/maker_mode_2_notes_speed_3x.png (the speed
## graph's eased key and its Bezier handles) and DIR/maker_mode_4_blueprint_uses_3x.png (the
## where-used list). MOCK_ONLY=notes,blueprint draws only those.

const OUT_W := 1280
const OUT_H := 720
const MODES := ["notes", "blueprint"]

var D := {}  ## the chart, parsed from the song copy's .tkc
var audio_len := 120.0
var hero := Color.WHITE  ## the course colour (the level's, as the maker's MakerLook.hero gives it)
var pal  ## the Palette autoload, for the print colours (a --script run adds it after this file compiles)
var _browser: GDScript  ## scripts/browser.gd, loaded at run time: it names the autoloads


func _initialize() -> void:
	var out := OS.get_environment("MOCK_OUT")
	if out == "":
		out = ProjectSettings.globalize_path("user://")
	DirAccess.make_dir_recursive_absolute(out)
	var base := ProjectSettings.globalize_path("res://")
	D = _parse_tkc(base.path_join("reports/maker_modes/Playback Part 2/Playback Part 2 Oni.tkc"))
	audio_len = _audio_seconds(base.path_join("reports/maker_modes/Playback Part 2/Playback Part 2.ogg"))
	_browser = load("res://scripts/browser.gd")
	pal = root.get_node("Palette")
	hero = _browser.call("level_color", float(D.level))
	await process_frame  # the autoloads' own _ready comes first
	var vp := SubViewport.new()
	vp.size = Vector2i(OUT_W, OUT_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var sheet := Sheet.new()
	sheet.D = D
	sheet.audio_len = audio_len
	sheet.hero = hero
	sheet.pal = pal
	vp.add_child(sheet)
	var only := OS.get_environment("MOCK_ONLY")
	for mode in MODES:
		if only != "" and not only.split(",").has(mode):
			continue
		sheet.mode = mode
		sheet.queue_redraw()
		await process_frame
		await process_frame
		var img: Image = vp.get_texture().get_image()
		var path := out.path_join("maker_mode_2_notes.png" if mode == "notes" else "maker_mode_4_blueprint.png")
		img.save_png(path)
		print("saved ", path)
		for c in sheet.crops:  # [[file name, Rect2i]]: 3x crops of the pieces the card asks to see
			var crop := img.get_region(c[1])
			crop.resize(c[1].size.x * 3, c[1].size.y * 3, Image.INTERPOLATE_NEAREST)
			var cp := out.path_join(c[0])
			crop.save_png(cp)
			print("saved ", cp)
	quit()


## the song's length: the ogg's own answer, else enough time for the last note
func _audio_seconds(ogg_path: String) -> float:
	var ogg := AudioStreamOggVorbis.load_from_file(ogg_path)
	if ogg != null and ogg.get_length() > 0.0:
		return ogg.get_length()
	var last := 0.0
	for n in D.notes_q:
		last = maxf(last, n.q)
	return float(D.offset) / float(D.rate) + last * 60.0 / float(D.bpm) + 4.0


## The chart's .tkc, just what the mockups draw: header facts, the meters, the scrolls and the
## notes (hits, rolls and balloons, each with its place in quarter notes from bar 1's downbeat).
func _parse_tkc(path: String) -> Dictionary:
	var d := {"title": "", "artist": "", "name": "", "kind": "", "level": 1, "rate": 44100, "offset": 0,
		"bpm": 120.0, "meters": [], "scrolls": [], "notes": []}
	var in_notes := false
	for line in FileAccess.get_file_as_string(path).split("\n"):
		line = line.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var head := line.split(" ", false, 2)
		if not in_notes:
			var key := head[0].trim_suffix(":")
			match key:
				"taiko-chart", "id", "preview", "audio", "audio-sha256", "source", "notes":
					if key == "notes":
						in_notes = true
				"title", "artist", "name", "kind":
					d[key] = line.substr(line.find(":") + 1).strip_edges()  # the value may hold spaces
				"level", "rate", "offset":
					d[key] = int(head[1])
				"tempo":
					d.bpm = head[2].to_float()
				"meter":
					var md := head[2].split("/")
					d.meters.append({"bar": int(head[1]), "num": int(md[0]), "den": int(md[1])})
				"scroll":
					var at := _pos(head[1])
					d.scrolls.append({"bar": int(at.x), "beat": at.y, "x": head[2].to_float()})
		else:
			var parts := line.split(" ", false, 2)
			if parts.size() < 2:
				continue
			var at2 := _pos(parts[0])
			var word := parts[1]
			var n := {"bar": int(at2.x), "beat": at2.y, "kind": word, "end": Vector2.ZERO, "hits": 0}
			if word in ["roll", "ROLL", "balloon"] and parts.size() > 2:
				var rest := parts[2].split(" ")
				var ri := 0
				if word == "balloon":
					n.hits = int(rest[0])
					ri = 1
				if rest.size() > ri and rest[ri] == "to":
					n.end = _pos(rest[ri + 1])
			d.notes.append(n)
	d.meters.sort_custom(func(a, b): return a.bar < b.bar)
	# each bar's start in quarter notes, and the meter it holds (a bar: num beats of 4/den quarters)
	var qs := PackedFloat64Array()
	var nums := PackedInt32Array()
	var dens := PackedInt32Array()
	var q := 0.0
	var mi := 0
	var last_bar := 4
	for n in d.notes:
		last_bar = maxi(last_bar, int(n.bar) + 1)
		if n.end != Vector2.ZERO:
			last_bar = maxi(last_bar, int(n.end.x) + 1)
	for m in d.meters:
		last_bar = maxi(last_bar, int(m.bar) + 1)
	for bar in range(1, last_bar + 1):
		while mi + 1 < d.meters.size() and int(d.meters[mi + 1].bar) <= bar:
			mi += 1
		var m: Dictionary = d.meters[mi]
		qs.append(q)
		nums.append(m.num)
		dens.append(m.den)
		q += float(m.num) * 4.0 / float(m.den)
	d.bar_q = qs
	d.bar_num = nums
	d.bar_den = dens
	# the notes and the scrolls in absolute quarter notes, sorted
	var notes: Array = []
	for n in d.notes:
		var beat_q := 4.0 / float(dens[int(n.bar) - 1])
		var e := {"q": float(qs[int(n.bar) - 1]) + float(n.beat) * beat_q, "kind": n.kind, "bar": int(n.bar)}
		if n.end != Vector2.ZERO:
			var ebeat_q := 4.0 / float(dens[int(n.end.x) - 1])
			e.end_q = float(qs[int(n.end.x) - 1]) + float(n.end.y) * ebeat_q
		else:
			e.end_q = -1.0
		e.hits = n.hits
		notes.append(e)
	notes.sort_custom(func(a, b): return a.q < b.q)
	d.notes_q = notes
	var scrolls: Array = []
	for s in d.scrolls:
		var beat_q2 := 4.0 / float(dens[int(s.bar) - 1])
		scrolls.append({"q": float(qs[int(s.bar) - 1]) + float(s.beat) * beat_q2, "x": float(s.x)})
	scrolls.sort_custom(func(a, b): return a.q < b.q)
	d.scrolls_q = scrolls
	return d


## "13:2+1/2" -> (13, 2.5)
func _pos(s: String) -> Vector2:
	var parts := s.split(":")
	var beat := 0.0
	if parts.size() > 1 and parts[1] != "":
		var rest := parts[1]
		if rest.contains("+"):
			var b := rest.split("+")
			var fr := b[1].split("/")
			beat = float(b[0]) + float(fr[0]) / float(fr[1])
		else:
			beat = float(rest)
	return Vector2(float(int(parts[0])), beat)


# ---------- the sheet: one frame ----------
class Sheet extends Control:
	## The maker's note colours that carry meaning (scripts/maker/maker_look.gd's; copied here so
	## this mock compiles without the maker's own graph of classes: it is design only).
	const DON := Color("#eb452c")
	const KA := Color("#438ead")
	const ROLL := Color("#fcb806")
	const BALLOON := Color("#e05ab0")
	const MODE_NAMES := ["TIMING", "NOTES", "SECTIONS", "BLUEPRINT"]
	const TABS := ["F1", "F2", "F3", "F4"]

	const W := 1280.0
	const H := 720.0

	# the shared frame's metrics (the card's numbers, as worker-1's mock draws them)
	const SLAB_W := 330.0
	const TAB_X := 350.0
	const TAB_W := 150.0
	const TAB_H := 36.0
	const CONTENT_Y0 := 120.0
	const CONTENT_Y1 := 668.0
	const STRIP_BAND := Rect2(14, 678, 1252, 32)

	# the canvas's metrics: three rows, each the full width between the panels
	const ROW_X0 := 206.0  ## the row's plate, gutter included
	const LANE_X := 302.0  ## the lane, right of the gutter
	const LANE_W := 702.0
	const ROW_W := 798.0
	const ROW_H := 124.0  ## a row's lane
	const GRAPH_H := 44.0  ## the speed graph under it
	const ROW_PITCH := 174.0
	const ROWS_Y0 := 130.0
	const NOTE_R := 13.0
	const BARS_PER_ROW := 8
	const ROW_N := 3

	var mode := "notes"
	var D := {}
	var audio_len := 120.0
	var hero := Color.WHITE
	var pal
	var crops: Array = []  ## [[file name, Rect2i]]: the 3x crops of this frame, taken from the saved PNG
	var blueprints: Array = []

	var ink: Color
	var paper: Color
	var grey: Color
	var plate: Color

	func _init() -> void:
		size = Vector2(W, H)

	func _draw() -> void:
		crops.clear()
		ink = pal.PRINT_INK
		paper = pal.PRINT_PAPER
		grey = pal.PRINT_GREY
		plate = pal.PRINT_PLATE
		blueprints = _make_blueprints()
		draw_rect(Rect2(0, 0, size.x, size.y), ink)
		_header()
		_mode_line()
		if mode == "notes":
			_notes_content()
		else:
			_bp_content()
		_song_strip()

	func tx(s: String, x: float, y: float, sz: int, col: Color, f := UI.REG, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		UI.text(self, s, Vector2(x, y), sz, col, f, al)

	func tw(s: String, sz: int, f := UI.REG) -> float:
		return UI.tw(s, sz, f)

	## a plain rectangle: fill, then a hairline when `line` has alpha
	func box(r: Rect2, fill: Color, line := Color(0, 0, 0, 0), w := 1.0) -> void:
		if fill.a > 0.0:
			draw_rect(r, fill)
		if line.a > 0.0:
			draw_rect(r, line, false, w)

	## the time a quarter note sits at (one tempo in this chart)
	func t_of_q(q: float) -> float:
		return float(D.offset) / float(D.rate) + q * 60.0 / float(D.bpm)

	## a position as the maker writes it: "21:2", "14:3+1/2"
	func pos_text(q: float) -> String:
		var bar := 1
		for i in range(D.bar_q.size() - 1, -1, -1):
			if float(D.bar_q[i]) <= q + 1e-6:
				bar = i + 1
				break
		var beat := (q - float(D.bar_q[bar - 1])) * float(D.bar_den[bar - 1]) / 4.0
		var whole := floorf(beat + 1e-6)
		var f := beat - whole
		if f < 1e-6:
			return "%d:%d" % [bar, int(whole)]
		for fr in [[1.0 / 6.0, "1/6"], [0.25, "1/4"], [1.0 / 3.0, "1/3"], [0.5, "1/2"], [2.0 / 3.0, "2/3"], [0.75, "3/4"], [5.0 / 6.0, "5/6"], [11.0 / 12.0, "11/12"]]:
			if absf(f - fr[0]) < 0.015:
				return "%d:%d+%s" % [bar, int(whole), fr[1]]
		return "%d:%.3f" % [bar, beat]

	# ---------- the frame every mode shares (worker-1's, so the four pictures match) ----------

	func _header() -> void:
		box(Rect2(0, 0, W, 64), paper)
		# the title slab: today's, ink on the paper, its right side leaning on the kit's slant
		var lean := UI.SLANT * 64.0
		UI.fill(self, PackedVector2Array([Vector2(0, 0), Vector2(SLAB_W, 0), Vector2(SLAB_W - lean, 64), Vector2(0, 64)]), ink)
		tx(UI.fit(D.title, 288.0, 20, UI.BOLD), 16, 27, 20, paper, UI.BOLD)
		var kind := String(D.kind).to_upper()
		var kw := tw(kind, 10, UI.CAPS) + 18.0
		box(Rect2(16, 36, kw, 17), hero)
		tx(kind, 16 + kw * 0.5, 48.0, 10, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx("LV %d" % int(D.level), 16 + kw + 10.0, 49.0, 13, paper, UI.NUM)
		tx("%s BPM · %d BARS" % [_dec(D.bpm), _last_bar()], 16, 60.0, 7, Color(paper, 0.55), UI.CAPS)
		# the mode bar: four plain tabs, 150x36, 6 apart, the active one filled with the course colour
		var active := _active_tab()
		var x := TAB_X
		for i in 4:
			var r := Rect2(x, 14, TAB_W, TAB_H)
			var on: bool = i == active
			if on:
				box(r, hero)
			else:
				box(r, Color(paper, 0.0), Color(ink, 0.32))
			var fg := ink if on else Color(ink, 0.55)
			tx(MODE_NAMES[i], x + 14.0, 36.0, 12, fg, UI.CAPS)
			var kr := Rect2(x + TAB_W - 40.0, 23.0, 26.0, 18.0)
			box(kr, Color(fg, 0.12), Color(fg, 0.42))
			tx(TABS[i], kr.get_center().x, 36.0, 10, fg, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			x += TAB_W + 6.0
		tx("TAB CYCLES", x + 8.0, 38.0, 12, Color(ink, 0.55), UI.CAPS)
		_transport()

	func _active_tab() -> int:
		return 1 if mode == "notes" else 3

	## the header's right end: play / pause, test play, preview (V), save (its state). Four names do
	## not fit one 36 px row beside "TAB CYCLES", so they are two plain rows of two, the same words
	## whole (worker-1's block, so the four pictures match).
	func _transport() -> void:
		var x0 := 976.0 + tw("TAB CYCLES", 12, UI.CAPS) + 10.0
		var right := 1272.0
		var w := (right - x0 - 4.0) * 0.5
		var ys := [10.0, 32.0]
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
		var name: String = MODE_NAMES[_active_tab()]
		tx(name, 16.0, 110.0, UI.TITLE, paper, UI.BOLD)
		var hx := 16.0 + tw(name, UI.TITLE, UI.BOLD) + 26.0
		tx(UI.fit(_hint(), 1264.0 - hx, UI.SMALL), hx, 104.0, UI.SMALL, Color(grey, 0.85))

	func _hint() -> String:
		if mode == "notes":
			return "THE BRUSH, THE RADIAL, SNAPS, SELECT AND COPY/PASTE · DRAG USES IN FROM THE SHELF · RIGHT-CLICK A USE EDITS ITS BLUEPRINT"
		return "ONE PATTERN ALONE · PLAY IT AT THE SONG'S TEMPO · CLICK A USE IN THE LIST TO JUMP THERE IN NOTES"

	func _last_bar() -> int:
		var last := 1
		for n in D.notes_q:
			last = maxi(last, int(n.bar))
			if n.end_q > 0.0:
				for i in range(D.bar_q.size() - 1, -1, -1):
					if float(D.bar_q[i]) <= n.end_q + 1e-6:
						last = maxi(last, i + 1)
						break
		return last

	## decimals the way the maker writes them (TkcDoc.fmt_decimal's usual answers)
	func _dec(x: float) -> String:
		var s := "%.2f" % x
		s = s.rstrip("0").rstrip(".")
		return s if s != "" else "0"

	# ---------- the whole-song strip (worker-1's, so the four pictures match) ----------

	func _song_strip() -> void:
		var band := STRIP_BAND
		draw_rect(band, Color(plate, 0.9))
		var counts := {}
		for n in D.notes_q:
			counts[int(n.bar)] = 0
		for n in D.notes_q:
			counts[int(n.bar)] = int(counts[int(n.bar)]) + 1
		var last := _last_bar()
		for bar in range(1, last + 1):
			if not counts.has(bar):
				continue
			var qa := float(D.bar_q[bar - 1])
			var qb: float = D.bar_q[bar] if bar < D.bar_q.size() else qa + float(D.bar_num[bar - 1])
			var xa := _strip_x(t_of_q(qa), band)
			var xb := _strip_x(t_of_q(qb), band)
			var h := clampf(float(counts[bar]) / maxf(qb - qa, 1.0) / 3.0, 0.1, 1.0) * band.size.y
			draw_rect(Rect2(xa, band.end.y - h, maxf(xb - xa - 0.5, 1.0), h), Color(paper, 0.55))
		for r in range(1, ROW_N + 1):
			var bar2 := 1 + r * BARS_PER_ROW
			if bar2 > last:
				break
			var xx := _strip_x(t_of_q(float(D.bar_q[bar2 - 1])), band)
			draw_line(Vector2(xx, band.position.y), Vector2(xx, band.position.y + 6.0), Color(paper, 0.7), 1.0)
		draw_rect(band, Color(paper, 0.25), false, 1.0)
		# the rows on screen (or the chosen use's place) as a window, and the playhead
		var pq := float(D.bar_q[20])  # the playhead's place, 21:0
		if mode == "notes":
			_strip_window(band, t_of_q(0.0), t_of_q(float(D.bar_q[ROW_N * BARS_PER_ROW])))
		else:
			for bp in blueprints:
				if not bp.sel:
					continue
				for u in bp.uses_q:  # every use marked in the blueprint's tint
					var px2 := _strip_x(t_of_q(u), band)
					draw_rect(Rect2(px2 - 1.5, band.position.y, 3.0, band.size.y), Color(bp.tint, 0.9))
				_strip_window(band, t_of_q(bp.uses_q[0]), t_of_q(bp.uses_q[0] + bp.span_q))
				pq = bp.uses_q[0] + 2.5
		var px := _strip_x(t_of_q(pq), band)
		draw_rect(Rect2(px - 1.0, band.position.y - 2.0, 2.0, band.size.y + 4.0), paper)

	func _strip_x(t: float, band: Rect2) -> float:
		return band.position.x + clampf(t / maxf(audio_len, 0.001), 0.0, 1.0) * band.size.x

	## the rows on screen (or a use's span) as a window on the strip
	func _strip_window(band: Rect2, t0: float, t1: float) -> void:
		var a := _strip_x(t0, band)
		var b := _strip_x(t1, band)
		var win := Rect2(a, band.position.y, maxf(b - a, 3.0), band.size.y)
		draw_rect(win, Color(hero, 0.16))
		draw_rect(win, Color(hero, 0.9), false, 1.5)

	# ---------- NOTES ----------

	func _notes_content() -> void:
		_notes_side()
		for r in ROW_N:
			_notes_row(r)
		_song_shelf()
		_use_menu()

	## the side panel: the brush, the tool, the snaps, the zoom and the painting keys
	func _notes_side() -> void:
		var r := Rect2(14.0, 130.0, 184.0, CONTENT_Y1 - 130.0 - 8.0)
		box(r, Color(plate, 0.6), Color(paper, 0.12), 1.0)
		var x := r.position.x + 14.0
		var y := r.position.y + 22.0
		tx("BRUSH", x, y, 11, grey, UI.CAPS)
		tx("1/4 BEAT", r.end.x - 14.0, y, 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 26.0
		draw_circle(Vector2(x + 12.0, y - 2.0), 12.0, DON, true, -1.0, true)
		draw_arc(Vector2(x + 12.0, y - 2.0), 12.0, 0.0, TAU, 28, paper, 1.6, true)
		tx("d", x + 34.0, y + 5.0, 18, paper, UI.BOLD)
		tx("HOLD Q RADIAL", r.end.x - 14.0, y + 3.0, 9, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 30.0
		tx("TOOL", x, y, 11, grey, UI.CAPS)
		y += 10.0
		for t in ["BRUSH", "ROLL", "BALLOON"]:
			y += 22.0
			var on: bool = t == "BRUSH"
			var tr := Rect2(x, y - 14.0, tw(t, 10, UI.CAPS) + 16.0, 20.0)
			if on:
				box(tr, hero)
				tx(t, tr.get_center().x, y, 10, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				box(tr, Color(paper, 0.06), Color(paper, 0.22), 1.0)
				tx(t, tr.get_center().x, y, 10, Color(paper, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		y += 32.0
		tx("SNAP  1/N", x, y, 11, grey, UI.CAPS)
		y += 10.0
		var sx := x
		for n in [1, 2, 3, 4, 6, 8, 12, 16]:
			if sx + 38.0 > r.end.x - 8.0:
				sx = x
				y += 24.0
			var sw := 30.0 if n < 10 else 36.0
			var on2: bool = n == 4
			var sr := Rect2(sx, y, sw, 20.0)
			if on2:
				box(sr, hero)
				tx(str(n), sr.get_center().x, y + 14.0, 12, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				box(sr, Color(paper, 0.06), Color(paper, 0.22), 1.0)
				tx(str(n), sr.get_center().x, y + 14.0, 12, Color(paper, 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			sx += sw + 4.0
		y += 34.0
		tx("ZOOM", x, y, 11, grey, UI.CAPS)
		tx("1× .. 8×   ALT+WHEEL", x, y + 18.0, 10, Color(paper, 0.7), UI.CAPS)
		y += 44.0
		for k in ["Q  RADIAL", "F  SWAP D/K", "/  TYPE", "S-DRAG  SELECT", "CTRL C/V  COPY", "R-CLICK  DELETE"]:
			tx(k, x, y, 10, Color(paper, 0.62), UI.CAPS)
			y += 17.0

	## one row: 8 bars sized by their length within the row, the notes, and the speed graph under it
	func _notes_row(r: int) -> void:
		var y := ROWS_Y0 + r * ROW_PITCH
		var first := r * BARS_PER_ROW + 1
		var q0 := float(D.bar_q[first - 1])
		var q1: float = D.bar_q[first + BARS_PER_ROW - 1]  # bar (first+7)'s start: 8 bars, no more
		var span := q1 - q0
		var px_q := LANE_W / span  # every row the same width: its bars share it out by their length
		# the row's plate, gutter included, and the lane
		box(Rect2(ROW_X0, y, ROW_W, ROW_H), Color(plate, 0.55), Color(paper, 0.12))
		box(Rect2(LANE_X, y + 3.0, LANE_W, ROW_H - 6.0), Color(ink, 0.35))
		# the gutter
		tx(str(first), ROW_X0 + 6.0, y + 30.0, 20, paper, UI.NUM)
		tx("BARS", ROW_X0 + 6.0, y + 46.0, 7, Color(grey, 0.9), UI.CAPS)
		tx("%d–%d" % [first, first + BARS_PER_ROW - 1], ROW_X0 + 6.0, y + 57.0, 7, Color(grey, 0.9), UI.NUM)
		# the bar and beat lines
		var bars := PackedVector2Array()
		var beats := PackedVector2Array()
		for bar in range(first, first + BARS_PER_ROW):
			var x := LANE_X + (float(D.bar_q[bar - 1]) - q0) * px_q
			bars.append(Vector2(x, y + 3.0))
			bars.append(Vector2(x, y + ROW_H - 3.0))
			tx(str(bar), x + 5.0, y + 17.0, 10, Color(paper, 0.78), UI.CAPS)
			var n: int = D.bar_num[bar - 1]
			var step := 4.0 / float(D.bar_den[bar - 1])
			for b in range(1, n):
				var xb := x + b * step * px_q
				beats.append(Vector2(xb, y + 18.0))
				beats.append(Vector2(xb, y + ROW_H - 3.0))
		var xe := LANE_X + LANE_W
		bars.append(Vector2(xe, y + 3.0))
		bars.append(Vector2(xe, y + ROW_H - 3.0))
		draw_line(Vector2(LANE_X, y + ROW_H * 0.5), Vector2(xe, y + ROW_H * 0.5), Color(paper, 0.07), 1.0)
		draw_multiline(beats, Color(paper, 0.32), 1.0)
		draw_multiline(bars, Color(paper, 0.8), 1.5)
		_row_notes(y, q0, span, px_q, r == 0)
		_speed_graph(y, q0, span, px_q, r)
		if r == 2:  # the crop: the speed graph's eased key and its handles
			crops.append(["maker_mode_2_notes_speed_3x.png",
				Rect2i(int(ROW_X0 + 80.0), int(y + ROW_H + 4.0), 300, int(GRAPH_H + 2.0))])
		# the playhead, in row 3 at 21:0
		if r == 2:
			var pq := float(D.bar_q[20])
			var px := LANE_X + (pq - q0) * px_q
			draw_line(Vector2(px, y - 8.0), Vector2(px, y + ROW_H + GRAPH_H), Color(paper, 0.95), 2.0)
			draw_rect(Rect2(px - 4.5, y - 12.0, 9.0, 9.0), paper)
			draw_polygon(PackedVector2Array([Vector2(px - 3.0, y - 10.5), Vector2(px + 3.0, y - 10.5), Vector2(px, y - 5.0)]),
				PackedColorArray([Color(ink, 0.9), Color(ink, 0.9), Color(ink, 0.9)]))
			var label := "%s  %s s" % [pos_text(pq), "%.3f" % t_of_q(pq)]
			var lw := tw(label, 11, UI.CAPS) + 14.0
			draw_rect(Rect2(px + 8.0, y + 6.0, lw, 18.0), Color(ink, 0.92))
			tx(label, px + 15.0, y + 19.0, 11, paper, UI.CAPS)

	## a row's notes: rolls and balloons first, then the hits, each as big as the room to its
	## neighbours lets it be (today's maker's rule). A note at the row's end belongs to the next row.
	func _row_notes(y: float, q0: float, span: float, px_q: float, with_use: bool) -> void:
		var cy := y + ROW_H * 0.5
		var heads: Array = []
		var spans: Array = []
		for n in D.notes_q:
			if n.q < q0 - 1e-9 or n.q >= q0 + span - 1e-9:
				continue
			if n.kind in ["roll", "ROLL", "balloon"]:
				spans.append(n)
			else:
				heads.append(n)
		if with_use:  # a use of a blueprint: a tinted band under its notes, a name tape at its start
			var band_r := Rect2(LANE_X, y + ROW_H - 12.0, (float(D.bar_q[2]) - q0) * px_q, 8.0)
			draw_rect(band_r, Color(ROLL, 0.55))
			var tape_r := Rect2(LANE_X, y + 22.0, tw("intro hits", 12, UI.BOLD) + 18.0, 20.0)
			draw_rect(tape_r, Color(ink, 0.95))
			draw_rect(tape_r, Color(ROLL, 0.9), false, 1.2)
			tx("intro hits", tape_r.position.x + 9.0, tape_r.end.y - 5.0, 12, paper, UI.BOLD)
		for n in spans:
			_span_note(n, cy, q0, span, px_q, 1.0)
		for k in heads.size():
			var n: Dictionary = heads[k]
			var x: float = LANE_X + (n.q - q0) * px_q
			var gap := INF
			if k > 0:
				gap = x - (LANE_X + (float(heads[k - 1].q) - q0) * px_q)
			if k + 1 < heads.size():
				gap = minf(gap, LANE_X + (float(heads[k + 1].q) - q0) * px_q - x)
			var rad := minf(NOTE_R, maxf(gap * 0.5 - 0.5, 2.6))
			var col := DON if n.kind in ["d", "D"] else KA
			draw_circle(Vector2(x, cy), rad, col, true, -1.0, true)
			if rad >= 3.4:
				draw_arc(Vector2(x, cy), rad, 0.0, TAU, 28, paper, 1.4 if rad >= 6.0 else 1.0, true)
			if n.kind in ["D", "K"] and rad >= 7.0:  # a big hit: its fat face
				draw_arc(Vector2(x, cy), rad * 0.55, 0.0, TAU, 24, Color(paper, 0.65), 1.4, true)
			if with_use and n.q < float(D.bar_q[2]):  # a pattern's note: marked underneath
				draw_line(Vector2(x - rad * 0.6, cy + rad + 4.0), Vector2(x + rad * 0.6, cy + rad + 4.0), Color(paper, 0.7), 2.0)

	## a roll or balloon: its bar (on into the next row if it reaches one) and its head
	func _span_note(n: Dictionary, cy: float, q0: float, span: float, px_q: float, k: float) -> void:
		var body := BALLOON if n.kind == "balloon" else ROLL
		var xa := LANE_X + maxf(n.q - q0, 0.0) * px_q
		var xe := LANE_X + (minf(n.end_q, q0 + span) - q0) * px_q
		var half := NOTE_R * 0.85
		if xe > xa:
			draw_rect(Rect2(xa, cy - half, xe - xa, half * 2.0), Color(body, 0.85 * k))
			draw_rect(Rect2(xa, cy - half, xe - xa, half * 2.0), Color(ink, 0.9 * k), false, 1.2)
		if n.q >= q0:
			var rad := half + 2.0
			draw_circle(Vector2(xa, cy), rad, Color(body, k), true, -1.0, true)
			draw_arc(Vector2(xa, cy), rad, 0.0, TAU, 28, Color(paper, k), 1.6, true)
			if n.kind == "balloon" and n.hits > 0:
				tx(str(n.hits), xa, cy + 5.0, 13, Color(ink, k), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

	## the speed graph under one row: the scrolls' steps, and in row 3 an eased key being dragged
	## (the Bezier handles the crop shows; the demo key is a mockup-only edit at 18:0)
	func _speed_graph(y: float, q0: float, span: float, px_q: float, r: int) -> void:
		var gy := y + ROW_H + 2.0
		box(Rect2(ROW_X0, gy, ROW_W, GRAPH_H), Color(plate, 0.55), Color(paper, 0.12))
		box(Rect2(LANE_X, gy + 3.0, LANE_W, GRAPH_H - 6.0), Color(ink, 0.45))
		var gy0 := gy + 12.0
		var gy1 := gy + GRAPH_H - 12.0
		var bars := PackedVector2Array()
		for bar in range(1 + r * BARS_PER_ROW, 1 + (r + 1) * BARS_PER_ROW):
			var x := LANE_X + (float(D.bar_q[bar - 1]) - q0) * px_q
			bars.append(Vector2(x, gy + 3.0))
			bars.append(Vector2(x, gy + GRAPH_H - 3.0))
		draw_multiline(bars, Color(paper, 0.4), 1.0)
		# the line at speed 1, dashed
		var y1 := _y_of_speed(1.0, gy0, gy1)
		var dx := LANE_X
		while dx < LANE_X + LANE_W:
			draw_line(Vector2(dx, y1), Vector2(minf(dx + 4.0, LANE_X + LANE_W), y1), Color(paper, 0.22), 1.0)
			dx += 9.0
		# the curve, sampled
		var pts := PackedVector2Array()
		var x2 := 0.0
		while x2 <= LANE_W:
			pts.append(Vector2(LANE_X + x2, _y_of_speed(_speed_at(q0 + x2 / px_q), gy0, gy1)))
			x2 += 3.0
		if pts.size() >= 2:
			draw_polyline(pts, Color(hero, 0.35), 5.0, true)
			draw_polyline(pts, hero, 2.0, true)
		# the keys (and, on the demo one, its Bezier handles)
		for s in _scrolls_shown():
			if s.q < q0 - 1e-9 or s.q > q0 + span + 1e-9:
				continue
			var kx: float = LANE_X + (s.q - q0) * px_q
			var ky := _y_of_speed(s.x, gy0, gy1)
			if not s.has("demo"):
				tx("×" + _dec(s.x), kx + 9.0, ky - 7.0, 10, Color(paper, 0.85), UI.CAPS)
			else:
				draw_arc(Vector2(kx, ky), 9.5, 0.0, TAU, 20, Color(paper, 0.5), 1.0, true)  # an eased key says so
				for h in s.handles:
					draw_line(Vector2(kx, ky), Vector2(kx + h.x, ky + h.y), Color(paper, 0.55), 1.0)
				for h in s.handles:
					draw_circle(Vector2(kx + h.x, ky + h.y), 4.5, ink, true, -1.0, true)
					draw_arc(Vector2(kx + h.x, ky + h.y), 4.5, 0.0, TAU, 16, paper, 1.6, true)
				tx("×" + _dec(s.x), kx + 9.0, ky - 9.0, 10, Color(paper, 0.85), UI.CAPS)
				tx("CURVE", kx + 9.0, ky + 16.0, 9, grey, UI.CAPS)
			draw_circle(Vector2(kx, ky), 6.0, hero, true, -1.0, true)
			draw_arc(Vector2(kx, ky), 6.0, 0.0, TAU, 20, paper, 2.0, true)
		if r == 0:  # the speed ticks, in the row's gutter (the first row only: the axis is shared)
			for sp in [0.5, 1.0, 2.0]:
				tx("×" + _dec(sp), ROW_X0 + 92.0, _y_of_speed(sp, gy0, gy1) + 3.0, 9, Color(paper, 0.55), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)

	func _y_of_speed(x: float, gy0: float, gy1: float) -> float:
		var t := (log(maxf(x, 1e-6)) / log(2.0) + 1.4) / 2.8
		return lerpf(gy1, gy0, clampf(t, -0.04, 1.04))

	func _scrolls_shown() -> Array:
		var out: Array = []
		for s in D.scrolls_q:
			out.append(s)
		# the demo: an eased key at 18:0, mid-drag (its handles show the curve's grip)
		out.append({"q": float(D.bar_q[17]), "x": 0.75, "demo": true,
			"handles": [Vector2(-26.0, 12.0), Vector2(28.0, -8.0)]})
		return out

	## the speed a column gets: the scrolls' steps, the demo key eased in from the key before it
	func _speed_at(q: float) -> float:
		var ss := _scrolls_shown()
		var k0: Dictionary = ss[0]
		var k1: Dictionary = {}
		for s in ss:
			if q < s.q - 1e-9:
				k1 = s
				break
			k0 = s
		if k0.has("demo") or k1.is_empty() or not k1.has("demo"):
			return k0.x
		var k := clampf((q - k0.q) / maxf(k1.q - k0.q, 1e-6), 0.0, 1.0)
		return lerpf(k0.x, k1.x, smoothstep(0.0, 1.0, k))

	## the SONG shelf at the canvas's right (the blueprint list with its minis)
	func _song_shelf() -> void:
		var r := Rect2(1020.0, 130.0, 1266.0 - 1020.0, CONTENT_Y1 - 130.0 - 8.0)
		box(r, Color(plate, 0.6), Color(paper, 0.12), 1.0)
		tx("SONG", r.position.x + 12.0, r.position.y + 18.0, 11, paper, UI.CAPS)
		tx(str(blueprints.size()), r.end.x - 16.0, r.position.y + 18.0, 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var y := r.position.y + 30.0
		for bp in blueprints:
			var t := Rect2(r.position.x + 6.0, y, r.size.x - 14.0, 52.0)
			box(t, Color(ink, 0.9), Color(bp.tint, 0.6), 1.0)
			draw_rect(Rect2(t.position.x, t.position.y, 6.0, t.size.y), bp.tint)
			tx(bp.name, t.position.x + 14.0, t.position.y + 17.0, 12, paper, UI.BOLD)
			tx("×%d" % bp.uses_q.size(), t.end.x - 16.0, t.position.y + 17.0, 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			_mini(Rect2(t.position.x + 14.0, t.position.y + 24.0, t.size.x - 34.0, 20.0), bp.notes)
			y += 58.0
		tx("DRAG ONTO THE ROWS  =  A USE", r.position.x + 14.0, y + 14.0, 9, Color(grey, 0.8), UI.CAPS)

	## a tiny picture of a blueprint's notes (MakerShelf.paint_mini's way)
	func _mini(r: Rect2, notes: Array) -> void:
		if notes.is_empty():
			return
		var span: float = notes[-1].q - notes[0].q
		var sx := (r.size.x - 8.0) / maxf(span, 1.0)
		var cy := r.get_center().y
		draw_line(Vector2(r.position.x, cy), Vector2(r.end.x, cy), Color(paper, 0.16), 1.0)
		for n in notes:
			var x: float = r.position.x + 4.0 + (n.q - notes[0].q) * sx
			if n.kind in ["roll", "ROLL", "balloon"]:
				var col := BALLOON if n.kind == "balloon" else ROLL
				var xe: float = r.position.x + 4.0 + (minf(n.end_q, notes[-1].q) - notes[0].q) * sx
				draw_rect(Rect2(x, cy - 3.0, maxf(xe - x, 2.0), 6.0), Color(col, 0.9))
				continue
			var cc := DON if n.kind in ["d", "D"] else KA
			draw_circle(Vector2(x, cy), clampf(sx * 0.3, 1.6, r.size.y * 0.42), cc, true, -1.0, true)

	## the open right-click menu on a use: the way into this blueprint's own mode
	func _use_menu() -> void:
		var r := Rect2(620.0, 162.0, 270.0, 34.0 + 5 * 26.0)
		draw_rect(Rect2(r.position + Vector2(4.0, 4.0), r.size), Color(0, 0, 0, 0.5))
		draw_rect(r, Color(ink, 0.97))
		draw_rect(r, Color(ROLL, 0.9), false, 1.5)
		tx("BLUEPRINT  ·  INTRO HITS", r.position.x + 12.0, r.position.y + 19.0, 10, paper, UI.CAPS)
		var y := r.position.y + 30.0
		for row in [["EDIT BLUEPRINT HERE", "opens its own mode"], ["UNLINK HERE", "this use becomes written notes"],
		["REMOVE USE", "its notes go with it"], ["SELECT ALL USES", "3 of them"], ["RENAME BLUEPRINT", ""]]:
			tx(row[0], r.position.x + 12.0, y + 12.0, 10, paper, UI.CAPS)
			if row[1] != "":
				tx(row[1], r.position.x + 12.0, y + 24.0, 8, Color(grey, 0.85))
			y += 26.0

	## this chart's blueprints: each one's notes lifted from the song copy, its uses where the
	## pattern repeats
	func _make_blueprints() -> Array:
		var defs := [
			{"name": "intro hits", "a": 1, "b": 3, "tint": ROLL, "uses": [Vector2(1, 0.0), Vector2(9, 0.0), Vector2(41, 0.0)]},
			{"name": "verse run", "a": 13, "b": 15, "tint": KA, "uses": [Vector2(13, 0.0), Vector2(17, 0.0), Vector2(21, 0.0)], "sel": true},
			{"name": "break fill", "a": 30, "b": 33, "tint": BALLOON, "uses": [Vector2(30, 0.0)]},
			{"name": "chorus attack", "a": 33, "b": 35, "tint": DON, "uses": [Vector2(33, 0.0), Vector2(38, 0.0)]},
		]
		var out: Array = []
		for d in defs:
			var q0 := float(D.bar_q[int(d.a) - 1])
			var q1 := float(D.bar_q[int(d.b) - 1])
			var notes: Array = []
			for n in D.notes_q:
				if n.q >= q0 - 1e-9 and n.q < q1 - 1e-9:
					notes.append({"q": n.q - q0, "kind": n.kind, "end_q": n.end_q - q0, "hits": n.hits})
			var uses_q: Array = []
			for u in d.uses:
				uses_q.append(float(D.bar_q[int(u.x) - 1]) + u.y)
			out.append({"name": d.name, "tint": d.tint, "notes": notes, "uses_q": uses_q,
				"span_q": q1 - q0, "bars": int(d.b) - int(d.a), "sel": d.get("sel", false)})
		return out

	# ---------- BLUEPRINT ----------

	func _bp_content() -> void:
		var sel := {}
		for bp in blueprints:
			if bp.sel:
				sel = bp
		_bp_list()
		_bp_lane(sel)
		_bp_used(sel)

	## the list the one blueprint is chosen from
	func _bp_list() -> void:
		var r := Rect2(14.0, 150.0, 278.0, 356.0)
		box(r, Color(plate, 0.6), Color(paper, 0.12), 1.0)
		tx("BLUEPRINTS", r.position.x + 12.0, r.position.y + 18.0, 11, paper, UI.CAPS)
		tx(str(blueprints.size()), r.end.x - 16.0, r.position.y + 18.0, 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var y := r.position.y + 28.0
		for bp in blueprints:
			var t := Rect2(r.position.x + 6.0, y, r.size.x - 14.0, 72.0)
			box(t, Color(ink, 0.9), Color(bp.tint, 0.95 if bp.sel else 0.45), 1.0 if not bp.sel else 1.8)
			draw_rect(Rect2(t.position.x, t.position.y, 6.0, t.size.y), bp.tint)
			tx(bp.name, t.position.x + 14.0, t.position.y + 20.0, 13, paper, UI.BOLD)
			tx("%d BAR%s · %d NOTES" % [bp.bars, "" if bp.bars == 1 else "S", bp.notes.size()], t.position.x + 14.0, t.position.y + 38.0, 9, grey, UI.CAPS)
			tx("×%d" % bp.uses_q.size(), t.end.x - 14.0, t.position.y + 20.0, 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			_mini(Rect2(t.position.x + 14.0, t.position.y + 46.0, t.size.x - 34.0, 18.0), bp.notes)
			y += 78.0

	## the lane: ONLY the chosen pattern, its own length and snaps, playable alone
	func _bp_lane(bp: Dictionary) -> void:
		var lane := Rect2(302.0, 150.0, 1004.0 - 302.0, 300.0)
		box(lane, Color(plate, 0.6), Color(paper, 0.12), 1.0)
		draw_rect(Rect2(lane.position.x + 1.0, lane.position.y + 1.0, lane.size.x - 2.0, 6.0), bp.tint)
		tx(bp.name, lane.position.x + 14.0, lane.position.y + 27.0, 15, paper, UI.BOLD)
		var facts := "%d BAR%s  ·  %d BEATS  ·  %d NOTES" % [bp.bars, "" if bp.bars == 1 else "S", int(bp.span_q), bp.notes.size()]
		tx(facts, lane.end.x - 14.0, lane.position.y + 27.0, 11, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		# the lane itself: pattern quarters from its own 1:0
		var ly := lane.position.y + 44.0
		var lh := lane.size.y - 44.0 - 16.0
		var lx := lane.position.x + 14.0
		var lw := lane.size.x - 28.0
		draw_rect(Rect2(lx, ly, lw, lh), Color(0, 0, 0, 0.25))
		var px_q := lw / maxf(bp.span_q, 1.0)
		var cy := ly + lh * 0.5
		var beats := PackedVector2Array()
		var bars := PackedVector2Array()
		for b in int(bp.span_q) + 1:
			var x := lx + b * px_q
			if b % 4 == 0:
				bars.append(Vector2(x, ly))
				bars.append(Vector2(x, ly + lh))
				var bl := "1:0" if b == 0 else "%d:0" % (b / 4 + 1)
				tx(bl, minf(x + 5.0, lx + lw - tw(bl, 10, UI.CAPS) - 4.0), ly + 14.0, 10, Color(paper, 0.78), UI.CAPS)
			else:
				beats.append(Vector2(x, ly))
				beats.append(Vector2(x, ly + lh))
			for j in range(1, 4):  # its own snaps, 1/4
				var xs := x + j * 0.25 * px_q
				if xs <= lx + lw:
					draw_line(Vector2(xs, ly + 20.0), Vector2(xs, ly + lh), Color(paper, 0.13), 1.0)
		draw_line(Vector2(lx, cy), Vector2(lx + lw, cy), Color(paper, 0.07), 1.0)
		draw_multiline(beats, Color(paper, 0.42), 1.0)
		draw_multiline(bars, Color(paper, 0.95), 2.0)
		var heads: Array = []
		for n in bp.notes:
			if n.kind in ["roll", "ROLL", "balloon"]:
				var xa: float = lx + n.q * px_q
				var xe: float = lx + minf(n.end_q, bp.span_q) * px_q
				var body := BALLOON if n.kind == "balloon" else ROLL
				draw_rect(Rect2(xa, cy - NOTE_R * 0.85, maxf(xe - xa, 1.0), NOTE_R * 1.7), Color(body, 0.85))
				draw_rect(Rect2(xa, cy - NOTE_R * 0.85, maxf(xe - xa, 1.0), NOTE_R * 1.7), Color(ink, 0.9), false, 1.2)
				draw_circle(Vector2(xa, cy), NOTE_R * 0.85 + 2.0, body, true, -1.0, true)
				draw_arc(Vector2(xa, cy), NOTE_R * 0.85 + 2.0, 0.0, TAU, 28, paper, 1.6, true)
				if n.kind == "balloon" and n.hits > 0:
					tx(str(n.hits), xa, cy + 5.0, 13, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				heads.append(n)
		for k in heads.size():  # each hit as big as the room to its neighbours lets it be
			var n: Dictionary = heads[k]
			var x3: float = lx + n.q * px_q
			var gap := INF
			if k > 0:
				gap = (n.q - float(heads[k - 1].q)) * px_q
			if k + 1 < heads.size():
				gap = minf(gap, (float(heads[k + 1].q) - n.q) * px_q)
			var rad := minf(NOTE_R, maxf(gap * 0.5 - 0.5, 2.6))
			var col := DON if n.kind in ["d", "D"] else KA
			draw_circle(Vector2(x3, cy), rad, col, true, -1.0, true)
			if rad >= 3.4:
				draw_arc(Vector2(x3, cy), rad, 0.0, TAU, 28, paper, 1.4 if rad >= 6.0 else 1.0, true)
		# playable alone: the playhead part-way through, the time it sits at
		var pp := lx + 2.5 * px_q
		draw_line(Vector2(pp, ly - 4.0), Vector2(pp, ly + lh + 4.0), Color(paper, 0.95), 2.0)
		draw_rect(Rect2(pp - 4.5, ly - 8.0, 9.0, 9.0), paper)
		var label := "%s  %s s" % ["1:2+1/2", "%.3f" % (t_of_q(bp.uses_q[0]) + 2.5 * 60.0 / float(D.bpm))]
		var lw2 := tw(label, 11, UI.CAPS) + 14.0
		draw_rect(Rect2(pp + 8.0, ly + 4.0, lw2, 18.0), Color(ink, 0.92))
		tx(label, pp + 15.0, ly + 17.0, 11, paper, UI.CAPS)
		# the playback row under the lane
		var py := lane.end.y + 18.0
		var pb := Rect2(302.0, py, 96.0, 30.0)
		box(pb, hero)
		UI.icon(self, "play", pb.position + Vector2(18.0, 15.0), 12.0, ink)
		tx("PLAY", pb.position.x + 34.0, py + 20.0, 11, ink, UI.CAPS)
		tx("SPACE", pb.position.x + pb.size.x + 8.0, py + 20.0, 10, grey, UI.CAPS)
		tx("FROM 1:0  ·  AT THE SONG'S TEMPO  ·  %s BPM  ·  SNAP 1/4" % _dec(D.bpm), 478.0, py + 20.0, 11, Color(paper, 0.7), UI.CAPS)
		tx("EDITS FOLLOW EVERY USE  ·  ×%d" % bp.uses_q.size(), 302.0, py + 58.0, 11, Color(paper, 0.7), UI.CAPS)
		var bx := 1004.0
		for bl in ["DELETE", "RENAME"]:
			var w := tw(bl, 10, UI.CAPS) + 16.0
			box(Rect2(bx - w, py + 44.0, w, 22.0), Color(paper, 0.08), Color(paper, 0.3), 1.0)
			tx(bl, bx - w / 2.0, py + 59.0, 10, Color(paper, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			bx -= w + 8.0

	## the side list: where the chosen blueprint is used; a click jumps there in NOTES
	func _bp_used(bp: Dictionary) -> void:
		var r := Rect2(1012.0, 150.0, 1266.0 - 1012.0, 48.0 + bp.uses_q.size() * 62.0)
		crops.append(["maker_mode_4_blueprint_uses_3x.png", Rect2i(int(r.position.x) - 6, int(r.position.y) - 4, int(r.size.x) + 10, int(r.size.y) + 8)])
		box(r, Color(plate, 0.6), Color(paper, 0.12), 1.0)
		tx("WHERE USED", r.position.x + 12.0, r.position.y + 18.0, 11, paper, UI.CAPS)
		tx(str(bp.uses_q.size()), r.end.x - 16.0, r.position.y + 18.0, 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		tx("CLICK = JUMP THERE IN NOTES", r.position.x + 12.0, r.position.y + 34.0, 9, Color(grey, 0.85), UI.CAPS)
		var y := r.position.y + 48.0
		var k := 0
		for u in bp.uses_q:
			y += 8.0
			var hot: bool = k == 0  # the first one, under the pointer: it reads as clickable
			var t := Rect2(r.position.x + 6.0, y, r.size.x - 14.0, 46.0)
			box(t, Color(paper, 0.08) if hot else Color(ink, 0.9), Color(hero, 0.9) if hot else Color(bp.tint, 0.5), 1.0 if not hot else 1.5)
			draw_rect(Rect2(t.position.x, t.position.y, 5.0, t.size.y), bp.tint)
			tx(pos_text(u), t.position.x + 14.0, t.position.y + 21.0, 14, paper, UI.NUM)
			var bar := int(pos_text(u).split(":")[0])
			tx("BAR %d · ROW %d" % [bar, (bar - 1) / BARS_PER_ROW + 1], t.position.x + 14.0, t.position.y + 37.0, 9, grey, UI.CAPS)
			UI.icon(self, "play", Vector2(t.end.x - 20.0, t.position.y + 23.0), 11.0, Color(grey, 0.9))  # play from this use
			y += 54.0
			k += 1
