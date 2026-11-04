extends SceneTree
## Mockups of a redesigned song browser ("street print"): five variations (D mixes A, B and C; E is D polished), two songs each
## (E also a third, with a very long title), as 1280x720 PNGs (and D and E once at 1920x1080).
## Design only, static frames: no input, nothing here is used by the game. Real data (catalog, ratings, covers),
## the game's own faces (UI) and theme (Palette, the Mono preset: ink / paper / greys), and the browser's own
## helpers for the two colours the screen may use: the cover's palette (Browser._palette_of / _tint_of) and the
## course colour (Browser.level_color). Everything else on screen is ink, paper or grey.
##   MOCK_OUT=DIR godot --path . --display-driver x11 --rendering-driver opengl3 --script res://tools/mock_browser.gd
## (under xvfb-run: it needs a renderer to take the pictures; see the task card for the memory limit and
## XDG_DATA_HOME). Writes DIR/mock_A_1.png, mock_A_2.png, mock_B_1.png ... mock_E_3.png, mock_D_1_1080.png, mock_E_1_1080.png (DIR defaults to user://).
## MOCK_ONLY=E (or A,B ...) draws only those variations.

const OUT_W := 1280
const OUT_H := 720
const COURSE := "Oni"
## two songs with covers of different colours and different levels, so the colours are seen to follow them
const PICKS := ["Genkai Toppa × Survivor", "Cirno’s Perfect Math Class -⑨th Anniversary Version-"]
const PICK_LONG := "DANZEN! Futari wa Pretty Cure ～Yuiitsumuni no Hikaritachi～"  ## E's third frame: a title that fills more than two lines
const ROWS_BEFORE := 6
const ROWS_AFTER := 9

var _cover_cache := {}
var _browser: GDScript  ## scripts/browser.gd, loaded at run time: it names the autoloads, which a --script run adds only after this file is compiled
var _theme  ## the Palette autoload, for the same reason


func _initialize() -> void:
	var out := OS.get_environment("MOCK_OUT")
	if out == "":
		out = ProjectSettings.globalize_path("user://")
	DirAccess.make_dir_recursive_absolute(out)
	_browser = load("res://scripts/browser.gd")
	_theme = root.get_node("Palette")
	await process_frame  # the autoloads' own _ready (which picks the saved theme) comes first
	_theme.use_preset("Mono", false)  # this run only: ink, paper and greys
	var frames := _prepare()
	var vp := SubViewport.new()
	vp.size = Vector2i(OUT_W, OUT_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var sheet := Sheet.new()
	sheet.theme_colours = _theme
	vp.add_child(sheet)
	var only := OS.get_environment("MOCK_ONLY")
	for v in ["A", "B", "C", "D", "E"]:
		if only != "" and not only.split(",").has(v):
			continue
		for i in (frames.size() if v == "E" else 2):  # the third song is E's alone
			sheet.show_frame(v, frames[i])
			await process_frame
			await process_frame
			var path := out.path_join("mock_%s_%d.png" % [v, i + 1])
			vp.get_texture().get_image().save_png(path)
			print("saved ", path)
	# D and E again at 1920x1080: the same 1280x720 design, drawn by a bigger viewport (text re-rasterised, not stretched)
	vp.size = Vector2i(1920, 1080)
	vp.size_2d_override = Vector2i(OUT_W, OUT_H)
	vp.size_2d_override_stretch = true
	for v in ["D", "E"]:
		if only != "" and not only.split(",").has(v):
			continue
		sheet.show_frame(v, frames[0])
		for k in 3:
			await process_frame
		var big := out.path_join("mock_%s_1_1080.png" % v)
		vp.get_texture().get_image().save_png(big)
		print("saved ", big)
	quit()


# ---------- data ----------

## one dictionary per picked song: everything a variation draws
func _prepare() -> Array:
	var base := ProjectSettings.globalize_path("res://")
	var top := base.path_join("..").simplify_path()
	var cat: Array = JSON.parse_string(FileAccess.get_file_as_string(top.path_join("taiko_sim/catalog.json")))
	var ratings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base.path_join("data/ratings.json")))
	var pool: Array = []
	for s in cat:
		if not s.courses.has(COURSE):
			continue
		var have: Dictionary = ratings.get(s.dir, {})
		for name in s.courses:
			if not s.courses[name].has("rt") and have.has(name):
				s.courses[name].rt = have[name]
		pool.append(s)
	pool.sort_custom(func(a, b):  # the browser's default order: by stars, then by title
		var ka: float = -a.courses[COURSE].lv
		var kb: float = -b.courses[COURSE].lv
		return ka < kb if ka != kb else a.title.naturalnocasecmp_to(b.title) < 0)
	var picks := PICKS.duplicate()
	picks.append(PICK_LONG)
	var runs := [
		{"runs": 7, "lamp": 4, "best": 612340, "acc": 96.4, "last": Time.get_unix_time_from_datetime_string("2026-11-03T20:15:00"),
			"recent": [84.0, 88.5, 87.2, 91.0, 93.4, 92.8, 96.4]},
		{"runs": 3, "lamp": 3, "best": 884100, "acc": 88.1, "last": Time.get_unix_time_from_datetime_string("2026-11-01T09:40:00"),
			"recent": [79.5, 84.0, 88.1]},
		{"runs": 12, "lamp": 2, "best": 701250, "acc": 91.7, "last": Time.get_unix_time_from_datetime_string("2026-10-29T22:05:00"),
			"recent": [86.0, 90.2, 89.5, 92.1, 90.8, 91.7]},
	]
	var pv := [58.0, 23.0, 41.0]
	var frames: Array = []
	for n in picks.size():
		var at := -1
		for i in pool.size():
			if pool[i].dir == picks[n]:
				at = i
		assert(at >= 0, "song not in the catalog: " + picks[n])
		var first := maxi(0, at - ROWS_BEFORE)
		var rows: Array = []
		for k in range(first, mini(pool.size(), at + ROWS_AFTER + 1)):
			var s: Dictionary = pool[k]
			var c: Dictionary = s.courses[COURSE]
			rows.append({"s": s, "c": c, "lc": _browser.call("level_color", c.lv), "cv": _cover(s.dir),
				"lamp": runs[n].lamp if k == at else [0, 3, 0, 0, 4, 0, 1][posmod(hash(s.dir), 7)],
				"prac": k == at and n == 0 or posmod(hash(s.dir), 11) == 0})
		var sel: Dictionary = rows[at - first]
		var length: float = sel.c.len
		frames.append({"s": sel.s, "c": sel.c, "lc": sel.lc, "cv": sel.cv, "rows": rows, "sel": at - first, "total": pool.size(),
			"hist": runs[n], "prac": sel.prac, "course": COURSE, "speed": [1.0, 0.85, 1.15][n],
			"pv_t": pv[n], "pv_prog": pv[n] / length, "beat": 0.7})
	return frames


## [texture, tiny blur, tint, palette] as the browser keeps a cover, or null
func _cover(dir: String) -> Variant:
	if _cover_cache.has(dir):
		return _cover_cache[dir]
	var got = null
	for ext in ["jpg", "jpeg", "png", "webp"]:
		var p := ProjectSettings.globalize_path("res://covers").path_join(dir).path_join("cover." + ext)
		if not FileAccess.file_exists(p):
			continue
		var img := Image.load_from_file(p)
		if img == null or img.is_empty():
			break
		if maxi(img.get_width(), img.get_height()) > 640:
			var k := 640.0 / maxi(img.get_width(), img.get_height())
			img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		var tiny := img.duplicate()
		tiny.resize(8, 8, Image.INTERPOLATE_BILINEAR)
		var tint: Color = _browser.call("_tint_of", tiny)
		tiny.resize(48, 48, Image.INTERPOLATE_CUBIC)
		got = [ImageTexture.create_from_image(img), ImageTexture.create_from_image(tiny), tint, _browser.call("_palette_of", img, tint)]
		break
	_cover_cache[dir] = got
	return got


# ---------- the sheet: one frame ----------

class Sheet extends Control:
	const HERO := 160  ## the three sizes: hero, title, small (and a 12 for labels)
	const TITLE := 52
	const SM := 14
	const XS := 12
	const COURSES := ["Easy", "Normal", "Hard", "Oni", "Ura"]
	const NAV := [["diagnose", "diagnose", "Diagnose"], ["skins", "skin", "Skins"], ["calibrate", "calibrate", "Calibrate"], ["settings", "settings", "Settings"], ["help", "help", ""]]
	const RADAR_LABELS := ["SPD", "STM", "RHY", "CLR", "RDG", "SPL"]
	const SKY_CHARS := "0123456789abcdefghijklmnopqrstuvwxyz"
	const LAMPS := ["", "PRACTICED", "NOT CLEARED", "CLEARED", "FULL COMBO", "ALL GOOD"]  # History.LAMP_NAMES, minus "not played"

	var theme_colours  ## the Palette autoload
	var variant := "A"
	var d := {}
	var ink: Color  ## Palette.bg
	var paper: Color
	var mist: Color
	var plate: Color
	var rim: Color
	var cc: Color  ## the course colour
	var tint: Color  ## the cover's colour
	var pal: Array = []  ## the cover's palette [[colour, share]]
	var dot_tex: ImageTexture
	var pan_cut := false  ## E: a line that does not fit is drawn as the game draws it at rest (its end fading out where the pan starts), not cut with …

	func _init() -> void:
		size = Vector2(1280, 720)
		var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for yy in 32:
			for xx in 32:
				var r := Vector2(xx + 0.5 - 16.0, yy + 0.5 - 16.0).length()
				im.set_pixel(xx, yy, Color(1, 1, 1, clampf(16.0 - r, 0.0, 1.0)))
		dot_tex = ImageTexture.create_from_image(im)

	func show_frame(v: String, data: Dictionary) -> void:
		variant = v
		d = data
		queue_redraw()

	func _draw() -> void:
		ink = theme_colours.bg
		paper = theme_colours.paper
		mist = theme_colours.mist
		plate = theme_colours.plate
		rim = theme_colours.rim
		cc = d.lc
		var cv = d.cv
		tint = cv[2] if cv else d.lc
		pal = cv[3] if cv else [[d.lc, 1.0]]
		draw_rect(Rect2(0, 0, 1280, 720), ink)
		match variant:
			"A":
				_a()
			"B":
				_b()
			"C":
				_c()
			"D":
				_d()
			"E":
				pan_cut = true
				_e()
				pan_cut = false

	# ---------- small tools ----------

	func tx(s: String, x: float, y: float, sz: int, col: Color, f := UI.REG, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		UI.text(self, s, Vector2(x, y), sz, col, f, al)

	func fill(pts: PackedVector2Array, col: Color) -> void:
		if col.a > 0.0 and UI.area(pts) > 1.0:
			draw_colored_polygon(pts, col)

	func outline(pts: PackedVector2Array, col: Color, w := 1.0) -> void:
		var l := pts.duplicate()
		l.append(pts[0])
		draw_polyline(l, col, w, true)

	## a parallelogram: the top edge is pushed right by `lean`
	func para(x0: float, y0: float, x1: float, y1: float, lean: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0 + lean, y0), Vector2(x1 + lean, y0), Vector2(x1, y1), Vector2(x0, y1)])

	func shifted(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
		var o := PackedVector2Array()
		for p in pts:
			o.append(p + by)
		return o

	## a palette colour for dot (row, k): each as common as its share in the cover
	func pick(row: int, k: int) -> Color:
		var f := float(((row + 1000) * 73856093 ^ (k + 1) * 19349663) & 0xFFFF) / 65536.0
		for c in pal:
			f -= c[1]
			if f < 0.0:
				return c[0]
		return pal[pal.size() - 1][0]

	## printed dots on a staggered grid, only inside `pts`: radius rmax * fall(p), fall 0..1; col is a Color,
	## or "pal" for the cover's colours
	func halftone(pts: PackedVector2Array, pitch: float, rmax: float, fall: Callable, col: Variant, alpha := 1.0) -> void:
		var bb := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			bb = bb.expand(p)
		var row := 0
		var y := bb.position.y
		while y <= bb.end.y:
			var x := bb.position.x + (pitch * 0.5 if row % 2 == 1 else 0.0)
			while x <= bb.end.x:
				var p := Vector2(x, y)
				var r: float = rmax * float(fall.call(p))
				if r > 0.9 and Geometry2D.is_point_in_polygon(p, pts):
					var cl: Color = pick(row, int(x / pitch)) if typeof(col) == TYPE_STRING else col
					cl.a *= alpha
					draw_texture_rect(dot_tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, cl)
				x += pitch
			y += pitch * 0.5
			row += 1

	## the same dots, clipped by `pts` as a print is clipped by its cut: a dot over an edge is cut by it, none spills out. One
	## colour, one regular grid (staggered rows, which is a 45 degree screen), the radius stepping with `fall`
	func halftone_in(pts: PackedVector2Array, pitch: float, rmax: float, fall: Callable, col: Color) -> void:
		var bb := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			bb = bb.expand(p)
		bb = bb.grow(rmax)
		var row := 0
		var y := bb.position.y
		while y <= bb.end.y:
			var x := bb.position.x + (pitch * 0.5 if row % 2 == 1 else 0.0)
			while x <= bb.end.x:
				var p := Vector2(x, y)
				var r: float = rmax * float(fall.call(p))
				if r > 0.6:
					var gap := _edge_gap(p, pts)
					if gap >= r:
						draw_texture_rect(dot_tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)
					elif gap > -r:
						var ring := PackedVector2Array()
						for k in 20:
							ring.append(p + Vector2.from_angle(TAU * k / 20.0) * r)
						for piece in Geometry2D.intersect_polygons(ring, pts):
							fill(piece, col)
				x += pitch
			y += pitch * 0.5
			row += 1

	## how far inside `pts` the point is (negative: outside)
	func _edge_gap(p: Vector2, pts: PackedVector2Array) -> float:
		var best := INF
		for i in pts.size():
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])))
		return best if Geometry2D.is_point_in_polygon(p, pts) else -best

	## a line that does not fit `w` as the game draws it at rest (Browser._pan_text): drawn from its start, the end fading out over
	## PAN_FADE px at the clip, which is where the pan begins
	func cut_text(s: String, x: float, y: float, w: float, sz: int, col: Color, f := UI.REG) -> void:
		if s == "" or col.a <= 0.0:
			return
		if UI.tw(s, sz, f) <= w:
			tx(s, x, y, sz, col, f)
			return
		var fnt := UI.face(f)
		var xs := PackedFloat32Array([0.0])  # each character's left edge as the whole string sets it (kerning included)
		for i in s.length():
			xs.append(fnt.get_string_size(s.left(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
		var fade := 24.0
		var first := -1
		var last := -1
		for i in s.length():
			var gx := xs[i]
			var gw := xs[i + 1] - xs[i]
			if gx > w:
				break
			if gx + gw <= w - fade:
				if first < 0:
					first = i
				last = i
				continue
			var k := clampf((w - gx - gw) / fade, 0.0, 1.0)
			if k > 0.0:
				draw_string(fnt, Vector2(x + gx, y), s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(col, col.a * k))
		if first >= 0:
			draw_string(fnt, Vector2(x + xs[first], y), s.substr(first, last - first + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

	## text that must fit `w`: cut with … (the other variations), or cut as the game's pan would at rest (E)
	func ftx(s: String, x: float, y: float, w: float, sz: int, col: Color, f := UI.REG) -> void:
		if pan_cut:
			cut_text(s, x, y, w, sz, col, f)
		else:
			tx(UI.fit(s, w, sz, f), x, y, sz, col, f)

	## the cover (or, without one, a plate with the initial) drawn in polygon `pts`; r is where the square crop sits
	func cover_fill(pts: PackedVector2Array, r: Rect2, cv: Variant, mod := Color.WHITE) -> void:
		if cv == null:
			fill(pts, Color(plate, mod.a))
			return
		var crop := UI.cover_square(cv[0])
		var tw := float(cv[0].get_width())
		var th := float(cv[0].get_height())
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		for p in pts:
			var u := (p - r.position) / r.size
			uvs.append(Vector2((crop.position.x + u.x * crop.size.x) / tw, (crop.position.y + u.y * crop.size.y) / th))
			cols.append(mod)
		if UI.area(pts) > 1.0:
			draw_polygon(pts, cols, uvs, cv[0])

	func level_text() -> String:
		return str(int(d.c.lv))

	func bpm_text() -> String:
		var b: Array = d.c.bpm
		return str(roundi(b[0])) if roundi(b[0]) == roundi(b[1]) else "%d–%d" % [roundi(b[0]), roundi(b[1])]

	func facts_text() -> String:
		var l := int(d.c.len)
		return "%d:%02d  ·  %s BPM  ·  %d NOTES" % [l / 60, l % 60, bpm_text(), int(d.c.n)]

	func rating() -> float:
		return float(d.c.rt[0]) if d.c.has("rt") else -1.0

	# ---------- pieces every variation uses (colours are passed: ink on paper or paper on ink) ----------

	func brand(x: float, y: float, col: Color) -> void:
		fill(para(x, y - 8.0, x + 20.0, y - 4.0, 6.0), col)
		tx("TAIKO PRACTICE", x + 30.0, y, XS, Color(col, 0.85), UI.CAPS)

	## the other screens, right-aligned at x_right
	func nav(x_right: float, y: float, col: Color) -> void:
		var x := x_right
		for i in range(NAV.size() - 1, -1, -1):
			var n: Array = NAV[i]
			var w: float = 18.0 if n[2] == "" else 24.0 + UI.tw(n[2], XS)
			x -= w
			UI.icon(self, n[1], Vector2(x + 7.0, y - 4.0), 14.0, Color(col, 0.9))
			if n[2] != "":
				tx(n[2], x + 22.0, y, XS, Color(col, 0.85))
			x -= 18.0

	## the search box: a cut plate, the placeholder, the / key
	func search(x: float, y: float, w: float, col: Color, fill_col: Color) -> void:
		var pts := PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w - 10.0, y + 32.0), Vector2(x - 10.0, y + 32.0)])
		fill(pts, fill_col)
		UI.icon(self, "search", Vector2(x + 12.0, y + 16.0), 15.0, col)
		tx("Search songs, artists, series", x + 34.0, y + 21.0, SM, Color(col, 0.6))
		key("/", x + w - 34.0, y + 22.0, col)

	## a key cap: a small slanted outline, the key in it; returns the x after it
	func key(label: String, x: float, y: float, col: Color) -> float:
		var w := maxf(20.0, UI.tw(label, XS, UI.CAPS) + 12.0)
		outline(para(x, y - 15.0, x + w, y + 3.0, 4.0), Color(col, 0.45), 1.0)
		tx(label, x + w / 2.0 + 2.0, y - 2.0, XS, Color(col, 0.85), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		return x + w + 8.0

	## the filters: course (in its colour), stars, category, sort, in-practice, as slanted chips; returns the x after them
	func filters(x: float, y: float, col: Color, chip: Color) -> float:
		var items := [["course", "course", String(d.course).to_upper(), cc], ["star", "star", "ALL", col], ["tag", "tag", "CATEGORY", col], ["sort", "sort", "STARS", col]]
		for it in items:
			var w := 26.0 + UI.tw(it[2], XS, UI.CAPS) + 22.0
			var is_course: bool = it[0] == "course"
			fill(para(x, y, x + w, y + 24.0, 6.0), Color(cc, 0.28) if is_course else chip)
			UI.icon(self, it[1], Vector2(x + 17.0, y + 12.0), 12.0, it[3])
			tx(it[2], x + 28.0, y + 17.0, XS, col, UI.CAPS)
			UI.icon(self, "chevron", Vector2(x + w - 5.0, y + 13.0), 8.0, Color(col, 0.7))
			x += w + 8.0
		fill(para(x, y, x + 28.0, y + 24.0, 6.0), chip)
		UI.icon(self, "flag", Vector2(x + 17.0, y + 12.0), 12.0, Color(col, 0.8))
		return x + 36.0

	func count_text() -> String:
		return "%s SONGS" % UI.grouped(d.total)

	## the wheel's rows around the selected one (which the variation draws itself): the selected row's strip
	## spans [sel_y0, sel_y1]; rows above and below it, `pitch` apart, shrink away into the dark
	func rows(x: float, x1: float, sel_y0: float, sel_y1: float, pitch: float, col: Color, dim: Color, top: float, bottom: float) -> void:
		var list: Array = d.rows
		for i in list.size():
			if i == d.sel:
				continue
			var k: int = i - int(d.sel)
			var yc: float = sel_y0 - 8.0 - pitch * (-k - 0.5) if k < 0 else sel_y1 + 8.0 + pitch * (k - 0.5)
			var edge := clampf(minf((yc - top) / 40.0, (bottom - yc) / 40.0), 0.0, 1.0)
			var a := pow(clampf(1.0 - absf(k) / 9.0, 0.0, 1.0), 0.9) * edge
			if a <= 0.02:
				continue
			row(list[i], x + 26.0 * (cos(clampf(k, -7.0, 7.0) * 0.2) - 1.0), x1, yc, col, dim, a)

	## one plain row: a small slanted cover, title, artist, level and our rating
	func row(r: Dictionary, x: float, x1: float, yc: float, col: Color, dim: Color, a: float) -> void:
		var th := 30.0
		var pts := para(x, yc - th / 2.0, x + th, yc + th / 2.0, 6.0)
		cover_fill(pts, Rect2(x, yc - th / 2.0, th, th), r.cv, Color(1, 1, 1, a))
		if r.lamp > 0:
			fill(para(x - 8.0, yc - th / 2.0, x - 5.0, yc + th / 2.0, 3.0), Color(col, a * (0.35 + 0.13 * r.lamp)))
		var tx0 := x + th + 18.0
		var w := x1 - tx0 - 60.0
		tx(UI.fit(r.s.title, w, SM), tx0, yc - 1.0, SM, Color(col, 0.92 * a))
		tx(UI.fit(r.s.get("sub", ""), w, XS), tx0, yc + 15.0, XS, Color(dim, 0.85 * a))
		tx(str(int(r.c.lv)), x1, yc - 1.0, SM, Color(r.lc, a), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		if r.c.has("rt"):
			tx("◆ %.1f" % r.c.rt[0], x1, yc + 15.0, XS, Color(dim, 0.85 * a), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		if r.prac:
			draw_circle(Vector2(x1 - 34.0, yc - 6.0), 2.5, Color(col, a), true, -1, true)

	## the playback panel: beat bars, title, time, pause
	func panel(x: float, y: float, w: float, col: Color, back: Color, bars: Color) -> void:
		fill(para(x, y, x + w, y + 32.0, 10.0), back)
		var shape := [1.0, 0.52, 0.78, 0.4, 0.66]
		for i in shape.size():
			var bh := maxf(3.0, 20.0 * (0.22 + 0.78 * d.beat * shape[i]))
			draw_rect(Rect2(x + 22.0 + i * 8.0, y + 16.0 - bh / 2.0, 4.5, bh), bars)
		var t0 := x + 22.0 + shape.size() * 8.0 + 10.0
		ftx(d.s.title, t0, y + 21.0, w - (t0 - x) - 120.0, SM, col)
		var at := int(d.pv_t)
		tx("%d:%02d" % [at / 60, at % 60], x + w - 62.0, y + 21.0, SM, col, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		fill(para(x + w - 52.0, y + 6.0, x + w - 24.0, y + 26.0, 4.0), Color(col, 0.16))
		for i in 2:
			draw_rect(Rect2(x + w - 42.0 + i * 7.0, y + 11.0, 3.4, 10.0), col)

	## the five courses, one row each: name, level, our rating; the shown one on a bar in its colour
	func ladder_rows(x: float, y: float, w: float, rh: float, col: Color, dim: Color, bar_text: Color) -> void:
		for j in COURSES.size():
			var name: String = COURSES[j]
			var cd = d.s.courses.get(name)
			var yy := y + j * rh
			var on: bool = name == d.course
			if on:
				fill(para(x - 8.0, yy, x + w, yy + rh - 2.0, 6.0), cc)
			var c1 := bar_text if on else (col if cd else Color(dim, 0.5))
			tx(name.to_upper(), x, yy + rh - 7.0, XS, c1, UI.CAPS)
			if cd == null:
				tx("—", x + 92.0, yy + rh - 6.0, SM, c1, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
				continue
			tx(str(int(cd.lv)), x + 92.0, yy + rh - 6.0, SM, c1, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
			if cd.has("rt"):
				tx("◆ %.1f" % cd.rt[0], x + w - 8.0, yy + rh - 7.0, XS, bar_text if on else dim, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)

	## the density over the song: bars as tall as the notes a second (0..14), played part in the course colour
	func density(r: Rect2, col: Color, played: Color) -> void:
		var sky: String = d.c.get("sky", "")
		var n := sky.length()
		if n < 2:
			return
		var bw := r.size.x / n
		for i in n:
			var nps := SKY_CHARS.find(sky[i]) / 2.0
			var h := maxf(2.0, r.size.y * clampf(nps / 14.0, 0.0, 1.0))
			var on: bool = (i + 0.5) / n <= float(d.pv_prog)
			draw_rect(Rect2(r.position.x + i * bw + 0.5, r.end.y - h, bw - 1.5, h), played if on else col)
		var px: float = r.position.x + r.size.x * float(d.pv_prog)
		draw_line(Vector2(px, r.position.y - 4.0), Vector2(px, r.end.y + 4.0), played.lightened(0.2) if played.get_luminance() < 0.5 else played, 2.0)
		draw_line(Vector2(r.position.x, r.end.y + 0.5), Vector2(r.end.x, r.end.y + 0.5), Color(col, 0.6), 1.0)

	## the difficulty radar, labels at 12 px
	func radar(c: Vector2, rad: float, fg: Color, dim: Color, shape_col: Color) -> void:
		var rt: Array = d.c.rt if d.c.has("rt") else [0, 0, 0, 0, 0, 0, 0]
		var n := 6
		for k in [0.5, 1.0]:
			var ring := PackedVector2Array()
			for i in n:
				var ang := -PI / 2.0 + TAU * i / n
				ring.append(c + Vector2(cos(ang), sin(ang)) * rad * k)
			outline(ring, Color(dim, 0.5 if k == 1.0 else 0.25), 1.0)
		var shp := PackedVector2Array()
		for i in n:
			var ang := -PI / 2.0 + TAU * i / n
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(c, c + dir * rad, Color(dim, 0.25), 1.0)
			shp.append(c + dir * rad * clampf(float(rt[i + 1]) / 10.0, 0.08, 1.0))
		fill(shp, Color(shape_col, 0.55))
		outline(shp, shape_col.lightened(0.2) if shape_col.get_luminance() < 0.6 else shape_col.darkened(0.3), 1.6)
		for i in n:
			var ang := -PI / 2.0 + TAU * i / n
			var dir := Vector2(cos(ang), sin(ang))
			var lp := c + dir * (rad + 8.0)
			var s := "%s %.1f" % [RADAR_LABELS[i], float(rt[i + 1])]
			var w := UI.tw(s, XS, UI.CAPS)
			tx(RADAR_LABELS[i], lp.x - w / 2.0 + dir.x * (w / 2.0 + 2.0), lp.y + 4.0 + dir.y * 6.0, XS, dim, UI.CAPS)
			tx("%.1f" % float(rt[i + 1]), lp.x - w / 2.0 + dir.x * (w / 2.0 + 2.0) + UI.tw(RADAR_LABELS[i] + " ", XS, UI.CAPS), lp.y + 4.0 + dir.y * 6.0, XS, fg, UI.CAPS)

	## your runs on this chart, w wide: lamp (and the H key), best, GOOD, runs and last, the sparkline
	func runs(x: float, y: float, w: float, fg: Color, dim: Color, spark_col: Color) -> void:
		var h: Dictionary = d.hist
		fill(para(x - 8.0, y - 12.0, x - 4.0, y + 4.0, 3.0), Color(fg, 0.9))
		tx(LAMPS[h.lamp], x + 4.0, y, XS, fg, UI.CAPS)
		tx("BEST %s" % UI.grouped(h.best), x, y + 22.0, SM, fg)
		tx("%.1f%% GOOD" % h.acc, x, y + 40.0, XS, dim, UI.CAPS)
		tx("%d RUNS  ·  %s" % [h.runs, UI.stamp(h.last).to_upper()], x, y + 56.0, XS, dim, UI.CAPS)
		UI.spark(self, Rect2(x, y + 66.0, w - 34.0, 18.0), h.recent, spark_col, 40.0, 100.0)
		key("H", x + w - 24.0, y + 84.0, fg)

	## PLAY (a slanted button with the F J keys) and the practice speed beside it
	func play_row(x: float, y: float, btn: Color, on_btn: Color, fg: Color, stacked := false) -> void:
		var pw := 146.0
		fill(para(x, y, x + pw, y + 44.0, 12.0), btn)
		UI.icon(self, "play", Vector2(x + 28.0, y + 22.0), 15.0, on_btn)
		tx("PLAY", x + 44.0, y + 27.0, SM, on_btn, UI.CAPS)
		var kx := key("F", x + 94.0, y + 29.0, on_btn)
		key("J", kx - 4.0, y + 29.0, on_btn)
		var sx := x if stacked else x + pw + 18.0
		var sy := y + 52.0 if stacked else y
		for k in 2:
			var bx := sx + k * 78.0
			fill(para(bx, sy + 11.0, bx + 20.0, sy + 33.0, 4.0), Color(fg, 0.14))
			UI.icon(self, "minus" if k == 0 else "plus", Vector2(bx + 12.0, sy + 22.0), 11.0, fg)
		tx(("%.2f" % d.speed) + "×", sx + 20.0 + 29.0, sy + 28.0, SM, fg, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)

	# ---------- A: the manager's sketch ----------

	func _a() -> void:
		var sel_y0 := 292.0
		var sel_y1 := 400.0
		var cover_c := Vector2(1040.0, 252.0)
		# halftone: the cover's colours, shrinking away from the tilted cover
		halftone(PackedVector2Array([Vector2(800, 432), Vector2(940, 96), Vector2(1280, 96), Vector2(1280, 432)]), 16.0, 7.5,
			func(p): return clampf(1.0 - p.distance_to(cover_c) / 400.0, 0.0, 1.0), "pal", 0.7)
		# header
		brand(40, 36, paper)
		nav(1240, 34, paper)
		panel(740, 54, 500, paper, Color(plate, 0.9), tint)
		search(50, 56, 380, paper, Color(paper, 0.08))
		filters(40, 106, paper, Color(paper, 0.08))
		tx(count_text(), 40, 156, XS, mist, UI.CAPS)
		rows(62, 440, sel_y0, sel_y1, 40.0, paper, mist, 166.0, 712.0)
		# the tilted cover: a block of the cover's colour behind it, a paper frame, the picture
		draw_set_transform(cover_c, deg_to_rad(7.0))
		fill(PackedVector2Array([Vector2(-130, -130) + Vector2(10, 12), Vector2(130, -130) + Vector2(10, 12), Vector2(130, 130) + Vector2(10, 12), Vector2(-130, 130) + Vector2(10, 12)]), pal[0][0])
		draw_set_transform(cover_c, deg_to_rad(-5.0))
		fill(PackedVector2Array([Vector2(-134, -134), Vector2(134, -134), Vector2(134, 134), Vector2(-134, 134)]), paper)
		var r := Rect2(-126, -126, 252, 252)
		cover_fill(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), r, d.cv)
		draw_set_transform(Vector2.ZERO)
		# the strip: sticks out right and points at the cover; cover-coloured misprint under it
		var yc := (sel_y0 + sel_y1) / 2.0
		var strip := PackedVector2Array([Vector2(46, sel_y0), Vector2(932, sel_y0), Vector2(1004, yc), Vector2(908, sel_y1), Vector2(22, sel_y1)])
		fill(shifted(strip, Vector2(10, 9)), pal[0][0])
		fill(strip, paper)
		halftone(PackedVector2Array([Vector2(1004, sel_y0 - 20), Vector2(1100, sel_y0 - 20), Vector2(1100, sel_y1 + 20), Vector2(960, sel_y1 + 20)]), 12.0, 4.5,
			func(p): return clampf(1.0 - (p.x - 1004.0) / 100.0, 0.0, 1.0), "pal", 0.0)
		var cat_s := UI.fit(str(d.s.get("cat", "")).to_upper(), 400.0, XS, UI.CAPS)
		tx(cat_s, 74, sel_y0 + 26.0, XS, Color(ink, 0.6), UI.CAPS)
		if d.prac:
			var gx := 74.0 + UI.tw(cat_s, XS, UI.CAPS) + 16.0
			fill(para(gx, sel_y0 + 11.0, gx + 98.0, sel_y0 + 29.0, 6.0), ink)
			tx("IN PRACTICE", gx + 52.0, sel_y0 + 25.0, XS, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx(UI.fit(d.s.title, 800.0, TITLE, UI.BOLD), 68, sel_y0 + 76.0, TITLE, ink, UI.BOLD)
		tx(UI.fit(d.s.get("sub", ""), 800.0, SM), 70, sel_y0 + 98.0, SM, Color(ink, 0.7))
		# the slab: the level, the hero, on the course colour with a printed edge
		var slab := PackedVector2Array([Vector2(512, 436), Vector2(738, 436), Vector2(700, 692), Vector2(474, 692)])
		fill(slab, cc)
		halftone(slab, 14.0, 5.6, func(p): return clampf((p.y - 436.0) / 256.0 * 0.75 + (p.x - 474.0) / 264.0 * 0.45 - 0.3, 0.0, 1.0), cc.darkened(0.32))
		halftone(PackedVector2Array([Vector2(738, 436), Vector2(800, 436), Vector2(762, 692), Vector2(700, 692)]), 14.0, 6.0,
			func(p): return clampf(1.0 - (p.x - (738.0 - (p.y - 436.0) * 0.149)) / 62.0, 0.0, 1.0), cc)
		tx(level_text(), 604, 640, HERO, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		tx(String(d.course).to_upper(), 538, 468, XS, ink, UI.CAPS)
		if rating() >= 0.0:
			tx("◆ %.1f" % rating(), 536, 490, SM, ink, UI.NUM)
			tx("OUR RATING", 536 + UI.tw("◆ %.1f " % rating(), SM, UI.NUM) + 4.0, 490, XS, Color(ink, 0.7), UI.CAPS)
		# cluster 1: the courses, the numbers, the density
		ladder_rows(780, 446, 160.0, 22.0, paper, mist, ink)
		tx(facts_text(), 780, 590, XS, mist, UI.CAPS)
		density(Rect2(780, 606, 190, 44), Color(paper, 0.4), cc)
		tx("%d:%02d" % [int(d.pv_t) / 60, int(d.pv_t) % 60], 780, 672, XS, mist, UI.CAPS)
		# cluster 2: the radar, your runs, play
		radar(Vector2(1040, 512), 38.0, paper, mist, tint)
		runs(1158, 464, 96.0, paper, mist, tint.lightened(0.15))
		play_row(984, 644, paper, ink, paper)

	# ---------- B: a poster pasted on the wall ----------

	## B's wall, which D keeps: the search and filters, the list, the playback panel and the nav, all small, in one
	## column; and the selected row's strip, which runs into the poster (one piece of paper)
	func wall(sel_y0: float, sel_y1: float) -> void:
		var yc := (sel_y0 + sel_y1) / 2.0
		brand(40, 36, paper)
		search(50, 52, 360, paper, Color(paper, 0.08))
		filters(40, 100, paper, Color(paper, 0.08))
		tx(count_text(), 40, 150, XS, mist, UI.CAPS)
		rows(60, 424, sel_y0, sel_y1, 38.0, paper, mist, 160.0, 640.0)
		panel(34, 640, 392, paper, Color(plate, 0.9), tint)
		nav(424, 702, paper)
		var strip := PackedVector2Array([Vector2(46, sel_y0), Vector2(520, sel_y0), Vector2(500, sel_y1), Vector2(22, sel_y1)])
		fill(shifted(strip, Vector2(6, 6)), pal[0][0])
		fill(strip, paper)
		cover_fill(para(36, yc - 15, 66, yc + 15, 6), Rect2(36, yc - 15, 30, 30), d.cv)
		ftx(d.s.title, 84, yc - 2.0, 330.0, SM, ink, UI.BOLD)
		ftx(d.s.get("sub", ""), 84, yc + 15.0, 290.0, XS, Color(ink, 0.65))
		tx(level_text(), 440, yc - 2.0, SM, ink, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		if rating() >= 0.0:
			tx("◆ %.1f" % rating(), 440, yc + 15.0, XS, Color(ink, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)

	func _b() -> void:
		var sel_y0 := 312.0
		var sel_y1 := 368.0
		wall(sel_y0, sel_y1)
		# the poster, turned a little
		var pw := 730.0
		var ph := 664.0
		var centre := Vector2(862.0, 366.0)
		var rot := deg_to_rad(-2.0)
		var o := centre - Vector2(pw / 2.0, ph / 2.0).rotated(rot)
		draw_set_transform(o, rot)
		fill(shifted(para(0, 0, pw, ph, 0.0), Vector2(14, 12)), Color(0, 0, 0, 0.55))
		fill(para(0, 0, pw, ph, 0.0), paper.darkened(0.05))
		var pi := ink
		var pd := Color(ink, 0.6)
		# the cover, flush with the poster's corner, its right edge cut; dots in its colours fade into the paper
		var cvp := PackedVector2Array([Vector2(0, 0), Vector2(310, 0), Vector2(262, 280), Vector2(0, 280)])
		cover_fill(cvp, Rect2(0, -10, 300, 300), d.cv)
		halftone(PackedVector2Array([Vector2(310, 0), Vector2(400, 0), Vector2(352, 280), Vector2(262, 280)]), 12.0, 5.0,
			func(p): return clampf(1.0 - (p.x - (310.0 - p.y * 0.171)) / 90.0, 0.0, 1.0), "pal")
		# the hero: the level in the course colour, misregistered over ink
		tx(level_text(), 690.0 + 8.0, 222.0 + 7.0, HERO, pi, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		tx(level_text(), 690.0, 222.0, HERO, cc, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		tx(String(d.course).to_upper(), 690.0, 56.0, XS, pi, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		radar(Vector2(496, 142), 40.0, pi, pd, tint.darkened(0.1))
		if rating() >= 0.0:
			tx("◆ %.1f" % rating(), 690.0, 254.0, SM, pi, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
			tx("OUR RATING", 690.0 - UI.tw("◆ %.1f " % rating(), SM, UI.NUM) - 4.0, 254.0, XS, pd, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		# the title, big, and under it the artist
		var cat_s := UI.fit(str(d.s.get("cat", "")).to_upper(), 400.0, XS, UI.CAPS)
		tx(cat_s, 34, 316, XS, pd, UI.CAPS)
		if d.prac:
			var gx := 34.0 + UI.tw(cat_s, XS, UI.CAPS) + 16.0
			fill(para(gx, 302, gx + 98, 320, 6), pi)
			tx("IN PRACTICE", gx + 52.0, 315.0, XS, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		var lines := UI.wrap(str(d.s.title), pw - 68.0, TITLE, UI.BOLD)
		var by := 366.0
		for i in mini(lines.size(), 2):
			var s: String = lines[i]
			if i == 1 and lines.size() > 2:
				s = UI.fit(" ".join(lines.slice(1)), pw - 68.0, TITLE, UI.BOLD)
			tx(s, 34, by, TITLE, pi, UI.BOLD)
			by += 54.0
		tx(UI.fit(d.s.get("sub", ""), pw - 68.0, SM), 36, by - 54.0 + 28.0, SM, Color(pi, 0.7))
		# the density across the poster
		density(Rect2(34, 464, pw - 68.0, 34), Color(pi, 0.3), cc)
		tx("%d:%02d" % [int(d.pv_t) / 60, int(d.pv_t) % 60], 34, 516, XS, pd, UI.CAPS)
		tx(facts_text(), pw - 34.0, 516, XS, pd, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		# bottom row: the courses, the radar, runs and play
		ladder_rows(34, 544, 220.0, 21.0, pi, pd, ink)
		runs(306, 560, 170.0, pi, pd, tint.darkened(0.1))
		play_row(512, 556, cc, ink, pi, true)
		draw_set_transform(Vector2.ZERO)

	# ---------- C: cover-led ----------

	func _c() -> void:
		# the cover, very large, bleeding off the right, top and bottom; its left edge cut
		var cover_poly := PackedVector2Array([Vector2(520, 0), Vector2(1280, 0), Vector2(1280, 720), Vector2(380, 720)])
		var r := Rect2(470, -50, 820, 820)
		cover_fill(cover_poly, r, d.cv)
		# the halftone fade: ink dots grow toward the left edge and swallow the picture
		var edge := func(y: float) -> float: return 520.0 - 140.0 * y / 720.0
		halftone(cover_poly, 12.0, 8.6, func(p): return clampf(1.0 - (p.x - edge.call(p.y)) / 300.0, 0.0, 1.0), ink)
		fill(PackedVector2Array([Vector2(520, 0), Vector2(560, 0), Vector2(425, 720), Vector2(380, 720)]), ink)
		# dark at the top and at the bottom, so the small text reads over the picture
		UI.fade_v(self, Rect2(560, 0, 720, 110), Color(ink, 0.8), Color(ink, 0.0))
		# header
		brand(40, 36, paper)
		nav(1240, 34, paper)
		panel(700, 54, 540, paper, Color(ink, 0.82), tint)
		search(50, 56, 330, paper, Color(paper, 0.08))
		filters(40, 106, paper, Color(paper, 0.08))
		tx(count_text(), 40, 156, XS, mist, UI.CAPS)
		# the list: narrow, its selected row on a strip that cuts toward the cover
		var sel_y0 := 292.0
		var sel_y1 := 346.0
		rows(62, 392, sel_y0, sel_y1, 38.0, paper, mist, 166.0, 712.0)
		var yc := (sel_y0 + sel_y1) / 2.0
		var strip := PackedVector2Array([Vector2(46, sel_y0), Vector2(470, sel_y0), Vector2(500, yc), Vector2(446, sel_y1), Vector2(22, sel_y1)])
		fill(strip, paper)
		cover_fill(para(36, yc - 15, 66, yc + 15, 6), Rect2(36, yc - 15, 30, 30), d.cv)
		tx(UI.fit(d.s.title, 300.0, SM, UI.BOLD), 84, yc - 2.0, SM, ink, UI.BOLD)
		tx(UI.fit(d.s.get("sub", ""), 300.0, XS), 84, yc + 15.0, XS, Color(ink, 0.65))
		tx(level_text(), 428, yc - 2.0, SM, ink, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		# the hero level, stamped over the cover: ink all round, then the course colour
		draw_set_transform(Vector2(1110, 0), deg_to_rad(-4.0))
		for k in 16:
			var a := TAU * k / 16.0
			tx(level_text(), Vector2.from_angle(a).x * 7.0, 232.0 + Vector2.from_angle(a).y * 7.0, HERO, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		tx(level_text(), 0, 232.0, HERO, cc, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		draw_set_transform(Vector2.ZERO)
		fill(para(1046, 250, 1176, 276, 6), Color(ink, 0.92))
		tx(String(d.course).to_upper() + (("   ◆ %.1f" % rating()) if rating() >= 0.0 else ""), 1112, 268, XS, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		# the title, stamped on a tape across the lower cover
		var tape := PackedVector2Array([Vector2(496, 396), Vector2(1280, 396), Vector2(1280, 504), Vector2(458, 504)])
		fill(shifted(tape, Vector2(0, 9)), pal[0][0])
		fill(tape, Color(ink, 0.94))
		var cat_s := UI.fit(str(d.s.get("cat", "")).to_upper(), 400.0, XS, UI.CAPS)
		tx(cat_s, 520, 422, XS, mist, UI.CAPS)
		if d.prac:
			var gx := 520.0 + UI.tw(cat_s, XS, UI.CAPS) + 16.0
			fill(para(gx, 407, gx + 98, 425, 6), paper)
			tx("IN PRACTICE", gx + 52.0, 420.0, XS, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		tx(UI.fit(d.s.title, 720.0, TITLE, UI.BOLD), 514, 474, TITLE, paper, UI.BOLD)
		tx(UI.fit(d.s.get("sub", ""), 720.0, SM), 516, 497, SM, Color(paper, 0.75))
		# the bottom band: the courses across, the density, the radar, runs, play
		var band := PackedVector2Array([Vector2(430, 548), Vector2(1280, 548), Vector2(1280, 720), Vector2(388, 720)])
		halftone(PackedVector2Array([Vector2(436, 508), Vector2(1280, 508), Vector2(1280, 548), Vector2(430, 548)]), 12.0, 5.5,
			func(p): return clampf((p.y - 508.0) / 40.0, 0.0, 1.0), ink)
		fill(band, Color(ink, 0.96))
		# the courses, as five columns
		var x0 := 466.0
		var cw := 66.0
		for j in COURSES.size():
			var name: String = COURSES[j]
			var cd = d.s.courses.get(name)
			var on: bool = name == d.course
			var cx := x0 + j * cw
			if on:
				fill(para(cx - 4.0, 566.0, cx + cw - 8.0, 636.0, 8.0), cc)
			var c1 := ink if on else (paper if cd else Color(mist, 0.5))
			tx(name.to_upper(), cx + 6.0, 584.0, XS, c1, UI.CAPS)
			tx(str(int(cd.lv)) if cd else "—", cx + 6.0, 610.0, SM, c1, UI.NUM)
			if cd and cd.has("rt"):
				tx("◆ %.1f" % cd.rt[0], cx + 6.0, 628.0, XS, ink if on else mist, UI.CAPS)
		tx(facts_text(), 466, 664, XS, mist, UI.CAPS)
		density(Rect2(466, 676, 270, 26), Color(paper, 0.4), cc)
		radar(Vector2(872, 612), 38.0, paper, mist, tint)
		runs(1030, 570, 190.0, paper, mist, tint.lightened(0.2))
		play_row(994, 664, paper, ink, paper)

	# ---------- D: B's poster, A's slab, C's band ----------

	## B's wall and turned poster (the cover in its corner, the title big across it, calm space between); the
	## level on A's slanted slab in the course colour with the printed edge, bleeding off the poster's top; C's
	## dark band packed along the poster's foot with the courses, numbers, density, radar, runs and PLAY.
	## Chose: the radar moved from B's top right into the band (C has it there); A's "OUR RATING" sits on the
	## slab beside ONI; the slab and the cover's edge share one slant so the top reads as one print; the band
	## is ink on the paper (C's was ink on the picture), with ink dots growing into it as in C.
	func _d() -> void:
		var sel_y0 := 312.0
		var sel_y1 := 368.0
		wall(sel_y0, sel_y1)
		var pw := 730.0
		var ph := 664.0
		var centre := Vector2(862.0, 366.0)
		var rot := deg_to_rad(-2.0)
		var o := centre - Vector2(pw / 2.0, ph / 2.0).rotated(rot)
		draw_set_transform(o, rot)
		fill(shifted(para(0, 0, pw, ph, 0.0), Vector2(14, 12)), Color(0, 0, 0, 0.55))
		fill(para(0, 0, pw, ph, 0.0), paper.darkened(0.05))
		var pi := ink
		var pd := Color(ink, 0.6)
		var slant := 0.171
		# the cover in the poster's corner, its right edge cut; dots in its colours fade into the paper
		var cover_h := 270.0
		var cvp := PackedVector2Array([Vector2(0, 0), Vector2(290, 0), Vector2(290.0 - slant * cover_h, cover_h), Vector2(0, cover_h)])
		cover_fill(cvp, Rect2(0, -15, 300, 300), d.cv)
		halftone(PackedVector2Array([Vector2(290, 0), Vector2(366, 0), Vector2(366.0 - slant * cover_h, cover_h), Vector2(290.0 - slant * cover_h, cover_h)]), 12.0, 5.0,
			func(p): return clampf(1.0 - (p.x - (290.0 - p.y * slant)) / 76.0, 0.0, 1.0), "pal")
		# A's slab: the level, the hero, on the course colour; shaded dots inside, course-colour dots off its edge
		var sx0 := 420.0
		var sx1 := 660.0
		var slab := PackedVector2Array([Vector2(sx0, 0), Vector2(sx1, 0), Vector2(sx1 - slant * cover_h, cover_h), Vector2(sx0 - slant * cover_h, cover_h)])
		fill(slab, cc)
		halftone(slab, 14.0, 5.6, func(p): return clampf(p.y / cover_h * 0.75 + (p.x - (sx0 - slant * cover_h)) / (sx1 - sx0) * 0.45 - 0.3, 0.0, 1.0), cc.darkened(0.32))
		halftone(PackedVector2Array([Vector2(sx1, 0), Vector2(sx1 + 56.0, 0), Vector2(sx1 + 56.0 - slant * cover_h, cover_h), Vector2(sx1 - slant * cover_h, cover_h)]), 14.0, 6.0,
			func(p): return clampf(1.0 - (p.x - (sx1 - p.y * slant)) / 56.0, 0.0, 1.0), cc)
		tx(level_text(), 528, 216, HERO, pi, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		tx(String(d.course).to_upper(), 442, 34, XS, pi, UI.CAPS)
		if rating() >= 0.0:
			tx("◆ %.1f" % rating(), 440, 58, SM, pi, UI.NUM)
			tx("OUR RATING", 440 + UI.tw("◆ %.1f " % rating(), SM, UI.NUM) + 4.0, 58, XS, Color(pi, 0.7), UI.CAPS)
		# the title, big, and under it the artist
		var cat_s := UI.fit(str(d.s.get("cat", "")).to_upper(), 400.0, XS, UI.CAPS)
		tx(cat_s, 34, 298, XS, pd, UI.CAPS)
		if d.prac:
			var gx := 34.0 + UI.tw(cat_s, XS, UI.CAPS) + 16.0
			fill(para(gx, 284, gx + 98, 302, 6), pi)
			tx("IN PRACTICE", gx + 52.0, 297.0, XS, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		var lines := UI.wrap(str(d.s.title), pw - 68.0, TITLE, UI.BOLD)
		var by := 348.0
		for i in mini(lines.size(), 2):
			var s: String = lines[i]
			if i == 1 and lines.size() > 2:
				s = UI.fit(" ".join(lines.slice(1)), pw - 68.0, TITLE, UI.BOLD)
			tx(s, 34, by, TITLE, pi, UI.BOLD)
			by += 54.0
		tx(UI.fit(d.s.get("sub", ""), pw - 68.0, SM), 36, by - 54.0 + 28.0, SM, Color(pi, 0.7))
		# C's band along the foot: ink dots grow into it, then the courses, the numbers, the density, the radar,
		# runs and play, packed
		var bt := 478.0
		halftone(PackedVector2Array([Vector2(0, bt - 30.0), Vector2(pw, bt - 30.0), Vector2(pw, bt), Vector2(0, bt)]), 12.0, 5.5,
			func(p): return clampf((p.y - (bt - 30.0)) / 30.0, 0.0, 1.0), pi)
		fill(para(0, bt, pw, ph, 0.0), Color(ink, 0.97))
		var x0 := 34.0
		var cw := 64.0
		var ty := bt + 18.0
		for j in COURSES.size():
			var name: String = COURSES[j]
			var cd = d.s.courses.get(name)
			var on: bool = name == d.course
			var cx := x0 + j * cw
			if on:
				fill(para(cx - 4.0, ty, cx + cw - 8.0, ty + 70.0, 8.0), cc)
			var c1 := ink if on else (paper if cd else Color(mist, 0.5))
			tx(name.to_upper(), cx + 6.0, ty + 18.0, XS, c1, UI.CAPS)
			tx(str(int(cd.lv)) if cd else "—", cx + 6.0, ty + 44.0, SM, c1, UI.NUM)
			if cd and cd.has("rt"):
				tx("◆ %.1f" % cd.rt[0], cx + 6.0, ty + 62.0, XS, ink if on else mist, UI.CAPS)
		tx(facts_text(), x0, bt + 112.0, XS, mist, UI.CAPS)
		density(Rect2(x0, bt + 126.0, 316.0, 34.0), Color(paper, 0.4), cc)
		radar(Vector2(436, bt + 70.0), 34.0, paper, mist, tint)
		runs(548, bt + 22.0, 150.0, paper, mist, tint.lightened(0.2))
		play_row(432, ph - 56.0, paper, ink, paper)
		draw_set_transform(Vector2.ZERO)

	# ---------- E: D polished ----------

	## D with the top cleaned, the paper used and the foot given an edge. The cover has a clean slanted cut (no dots); the
	## slab's halftone stays inside it, clipped by its edges, one ink-tinted course colour on one regular grid. The five
	## courses and the facts (length, BPM, notes) moved up from the band onto the paper under the artist line, in one row of
	## columns (the facts as three columns of the same make: a label over a number), the course columns as wide as
	## "NORMAL" needs. The band keeps the density, the radar, your runs and PLAY, is shorter, and sits inside a paper rim
	## so the poster has a bottom edge. The paper's blocks (title, courses and facts) are spread over it with equal gaps,
	## whether the title takes one line or two; a third line is not drawn: the second one is cut as the game cuts a long
	## line at rest (see cut_text).
	func _e() -> void:
		var sel_y0 := 312.0
		var sel_y1 := 368.0
		wall(sel_y0, sel_y1)
		var pw := 730.0
		var ph := 664.0
		var centre := Vector2(862.0, 366.0)
		var rot := deg_to_rad(-2.0)
		var o := centre - Vector2(pw / 2.0, ph / 2.0).rotated(rot)
		draw_set_transform(o, rot)
		fill(shifted(para(0, 0, pw, ph, 0.0), Vector2(14, 12)), Color(0, 0, 0, 0.55))
		fill(para(0, 0, pw, ph, 0.0), paper.darkened(0.05))
		var pi := ink
		var pd := Color(ink, 0.6)
		var slant := 0.171
		var mx := 34.0  ## the paper's side margin
		# 1. the cover in the poster's corner: a clean slanted cut, nothing printed beside it
		var cover_h := 270.0
		var cvp := PackedVector2Array([Vector2(0, 0), Vector2(290, 0), Vector2(290.0 - slant * cover_h, cover_h), Vector2(0, cover_h)])
		cover_fill(cvp, Rect2(0, -15, 300, 300), d.cv)
		# 2. the slab: the level on the course colour; its dots (ink-tinted course colour, smooth, regular) clipped by its edges
		var sx0 := 420.0
		var sx1 := 660.0
		var slab := PackedVector2Array([Vector2(sx0, 0), Vector2(sx1, 0), Vector2(sx1 - slant * cover_h, cover_h), Vector2(sx0 - slant * cover_h, cover_h)])
		fill(slab, cc)
		halftone_in(slab, 14.0, 6.2, func(p): return clampf(p.y / cover_h * 0.8 + (p.x - (sx0 - slant * cover_h)) / (sx1 - sx0) * 0.5 - 0.38, 0.0, 1.0), cc.lerp(ink, 0.3))
		tx(level_text(), 528, 216, HERO, pi, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		tx(String(d.course).to_upper(), 442, 34, XS, pi, UI.CAPS)
		if rating() >= 0.0:
			tx("◆ %.1f" % rating(), 440, 58, SM, pi, UI.NUM)
			tx("OUR RATING", 440 + UI.tw("◆ %.1f " % rating(), SM, UI.NUM) + 4.0, 58, XS, Color(pi, 0.7), UI.CAPS)
		# 3. the foot: a dark band inside a paper rim; its height, and so the paper's, is known before the paper is laid out
		var rim_w := 12.0
		var band_h := 118.0
		var bt := ph - rim_w - band_h
		var lead := 18.0  ## the ink dots that grow into the band
		# 4. the paper: the title block, then the courses and facts, equal gaps
		var wrap_w := pw - 2.0 * mx
		var tsz := TITLE  ## the title steps down from 52 until it sits in two lines; one that cannot is 52 and cut
		var lines := UI.wrap(str(d.s.title), wrap_w, tsz, UI.BOLD)
		for sz in [52, 50, 48, 46]:
			var trial := UI.wrap(str(d.s.title), wrap_w, sz, UI.BOLD)
			var fits := trial.size() <= 2
			for t in trial:
				fits = fits and UI.tw(t, sz, UI.BOLD) <= wrap_w
			if fits:
				tsz = sz
				lines = trial
				break
		var n := mini(lines.size(), 2)
		var group_h := 90.0 + 54.0 * (n - 1)  ## the tag line's top to the artist line's foot
		var stats_h := 60.0
		var gap := (bt - lead - cover_h - group_h - stats_h) / 3.0
		var c0 := cover_h + gap + 14.0  ## the category line's baseline
		var cat_s := UI.fit(str(d.s.get("cat", "")).to_upper(), 400.0, XS, UI.CAPS)
		tx(cat_s, mx, c0, XS, pd, UI.CAPS)
		if d.prac:
			var gx := mx + UI.tw(cat_s, XS, UI.CAPS) + 16.0
			fill(para(gx, c0 - 14.0, gx + 98.0, c0 + 4.0, 6.0), pi)
			tx("IN PRACTICE", gx + 52.0, c0 - 1.0, XS, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		var by := c0 + 46.0
		for i in n:
			var s: String = lines[i]
			if i == 1 and lines.size() > 2:
				s = " ".join(lines.slice(1))
			cut_text(s, mx, by, wrap_w, tsz, pi, UI.BOLD)
			by += 54.0
		by -= 54.0
		cut_text(str(d.s.get("sub", "")), mx + 2.0, by + 26.0, wrap_w, SM, Color(pi, 0.7))
		# 5. the courses and the facts, one row of columns
		var ty := by + 26.0 + 4.0 + gap
		var cp := 80.0  ## a course column: "NORMAL" is 57 px wide
		for j in COURSES.size():
			var name: String = COURSES[j]
			var cd = d.s.courses.get(name)
			var on: bool = name == d.course
			var cx := mx + j * cp
			if on:
				fill(para(cx - 6.0, ty, cx + cp - 14.0, ty + stats_h, 8.0), cc)
			var c1 := ink if on else (pi if cd else Color(pd, 0.5))
			tx(name.to_upper(), cx + 4.0, ty + 16.0, XS, c1, UI.CAPS)
			tx(str(int(cd.lv)) if cd else "—", cx + 4.0, ty + 38.0, SM, c1, UI.NUM)
			if cd and cd.has("rt"):
				tx("◆ %.1f" % cd.rt[0], cx + 4.0, ty + 54.0, XS, ink if on else pd, UI.CAPS)
		var fp := 74.0
		var fx0 := pw - mx - 3.0 * fp + 8.0
		draw_line(Vector2(fx0 - 22.0 + 6.0, ty), Vector2(fx0 - 22.0, ty + stats_h), Color(pi, 0.25), 1.0)
		var l := int(d.c.len)
		var facts := [["LENGTH", "%d:%02d" % [l / 60, l % 60]], ["BPM", bpm_text()], ["NOTES", str(int(d.c.n))]]
		for j in facts.size():
			var fx := fx0 + j * fp
			tx(facts[j][0], fx, ty + 16.0, XS, pd, UI.CAPS)
			tx(facts[j][1], fx, ty + 38.0, SM, pi, UI.NUM)
		# 6. the band: ink dots grow into it, then the density and PLAY on the left, the radar, your runs
		halftone_in(PackedVector2Array([Vector2(rim_w, bt - lead), Vector2(pw - rim_w, bt - lead), Vector2(pw - rim_w, bt), Vector2(rim_w, bt)]), 12.0, 5.5,
			func(p): return clampf((p.y - (bt - lead)) / lead, 0.0, 1.0), pi)
		fill(PackedVector2Array([Vector2(rim_w, bt), Vector2(pw - rim_w, bt), Vector2(pw - rim_w, bt + band_h), Vector2(rim_w, bt + band_h)]), Color(ink, 0.97))
		density(Rect2(mx, bt + 14.0, 296.0, 32.0), Color(paper, 0.4), cc)
		play_row(mx, bt + band_h - 14.0 - 44.0, paper, ink, paper)
		radar(Vector2(436, bt + band_h / 2.0), 30.0, paper, mist, tint)
		runs(548, bt + 22.0, 150.0, paper, mist, tint.lightened(0.2))
		draw_set_transform(Vector2.ZERO)
