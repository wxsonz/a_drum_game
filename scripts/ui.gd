class_name UI
extends RefCounted
## Drawing kit for the game's screens: type faces, angular glass plates, glows, keycaps, a radar
## chart, sparklines. Every function draws on a CanvasItem (`ci`) during its _draw.
##
## The look: thin lines, chamfered corners (a corner cut off, as on an arcade cabinet's panels),
## tracked small capitals for labels, a techy numeric face for numbers, and depth from soft
## light and shadow instead of thick borders and rounded pills.
##
## The last section is the street-print look (the song browser's poster): paper turned on a dark wall, slanted
## slabs with one shared slant, halftone dots clipped by the cut, a dark band along the foot. Its colours come in
## as arguments (Palette.PRINT_*, the cover's palette, the course colour).

const REG := 0  ## the plain text face (also has the fallbacks for Japanese titles)
const BOLD := 1  ## the same, emboldened: titles
const NUM := 2  ## numbers and levels: Chakra Petch bold when installed
const CAPS := 3  ## small tracked capitals for labels

static var _faces: Array = []
static var _lines := {}  ## "face|size|text" -> TextLine (Font.draw_string re-shapes past 256 strings a frame)
static var _glow_tex: Texture2D


static func face(i: int) -> Font:
	if _faces.is_empty():
		# the plain face: the engine's text font, then fonts known to have kana, kanji and symbols like ♪
		# (the automatic fallback picked an odd one for ♪)
		var more := SystemFont.new()
		more.font_names = PackedStringArray(["Noto Sans CJK JP", "Noto Sans CJK", "Source Han Sans JP", "Meiryo", "Yu Gothic", "DejaVu Sans", "Arial", "sans-serif"])
		var base := FontVariation.new()
		base.base_font = ThemeDB.fallback_font
		base.fallbacks = [more]
		var bold := FontVariation.new()
		bold.base_font = base
		bold.variation_embolden = 0.45
		var num := SystemFont.new()
		num.font_names = PackedStringArray(["Chakra Petch", "Rajdhani", "Oxanium", "Exo 2"])
		num.font_weight = 700
		num.fallbacks = [bold]
		var caps_base := SystemFont.new()
		caps_base.font_names = PackedStringArray(["Chakra Petch", "Rajdhani", "Oxanium", "Exo 2"])
		caps_base.font_weight = 600
		caps_base.fallbacks = [base]
		var caps := FontVariation.new()
		caps.base_font = caps_base
		caps.spacing_glyph = 2
		_faces = [base, bold, num, caps]
	return _faces[i]


static func _line(s: String, size: int, f: int) -> TextLine:
	var k := "%d|%d|%s" % [f, size, s]
	var t = _lines.get(k)
	if t == null:
		if _lines.size() > 4000:
			_lines.clear()
		t = TextLine.new()
		t.add_string(s, face(f), size)
		_lines[k] = t
	return t


static func tw(s: String, size: int, f := REG) -> float:
	return _line(s, size, f).get_size().x


## text with its baseline at pos (alignment is about pos.x)
static func text(ci: CanvasItem, s: String, pos: Vector2, size: int, col: Color, f := REG, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if s == "" or col.a <= 0.0:
		return
	var t := _line(s, size, f)
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= t.get_size().x / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= t.get_size().x
	t.draw(ci.get_canvas_item(), Vector2(x, pos.y - t.get_line_ascent()), col)


static var _fits := {}  ## "face|size|width|text" -> the text cut to fit (a wheel of titles asks every frame)


## a string cut with … to fit `width`
static func fit(s: String, width: float, size: int, f := REG) -> String:
	var key := "%d|%d|%d|%s" % [f, size, int(width), s]
	var hit = _fits.get(key)
	if hit != null:
		return hit
	if _fits.size() > 1500:
		_fits.clear()
	var out := s
	if tw(s, size, f) > width:
		while out.length() > 1 and tw(out + "…", size, f) > width:
			out = out.left(out.length() - 1)
		out += "…"
	_fits[key] = out
	return out


## a text broken into lines that fit `width`
static func wrap(s: String, width: float, size: int, f := REG) -> Array:
	var lines: Array = []
	var cur := ""
	for word in s.split(" "):
		var trial := word if cur == "" else cur + " " + word
		if tw(trial, size, f) > width and cur != "":
			lines.append(cur)
			cur = word
		else:
			cur = trial
	if cur != "":
		lines.append(cur)
	return lines


# ---------- shapes ----------

## area of a polygon (shoelace). Godot cannot triangulate a polygon with next to no area (all
## corners on one spot, or in a line) and logs "Invalid polygon data", so fills are skipped for those.
static func area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) / 2.0


## a rectangle with corners cut off: c = [top-left, top-right, bottom-right, bottom-left] cuts
static func cut_rect(r: Rect2, c: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	if c[0] > 0.0:
		p.append(Vector2(x0 + c[0], y0))
	else:
		p.append(Vector2(x0, y0))
	if c[1] > 0.0:
		p.append(Vector2(x1 - c[1], y0))
		p.append(Vector2(x1, y0 + c[1]))
	else:
		p.append(Vector2(x1, y0))
	if c[2] > 0.0:
		p.append(Vector2(x1, y1 - c[2]))
		p.append(Vector2(x1 - c[2], y1))
	else:
		p.append(Vector2(x1, y1))
	if c[3] > 0.0:
		p.append(Vector2(x0 + c[3], y1))
		p.append(Vector2(x0, y1 - c[3]))
	else:
		p.append(Vector2(x0, y1))
	if c[0] > 0.0:
		p.append(Vector2(x0, y0 + c[0]))
	return p


## the usual plate: top-right and bottom-left corners cut by `c`
static func plate_pts(r: Rect2, c := 8.0) -> PackedVector2Array:
	return cut_rect(r, [0.0, c, 0.0, c])


## fill + hairline. fill_to (optional) makes the fill a left-to-right gradient.
static func plate(ci: CanvasItem, r: Rect2, fill: Color, line := Color(1, 1, 1, 0.1), c := 8.0, fill_to := Color(0, 0, 0, -1)) -> PackedVector2Array:
	var pts := plate_pts(r, minf(c, minf(absf(r.size.x), absf(r.size.y)) * 0.45))  # cuts never bigger than the plate
	if area(pts) < 1.0:
		return pts
	if fill_to.a >= 0.0:
		var cols := PackedColorArray()
		for p in pts:
			cols.append(fill.lerp(fill_to, clampf((p.x - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0)))
		ci.draw_polygon(pts, cols)
	elif fill.a > 0.0:
		poly(ci, pts, fill)
	if line.a > 0.0:
		var loop := pts.duplicate()
		loop.append(pts[0])
		ci.draw_polyline(loop, line, 1.0, true)
	return pts


## a soft shadow under a plate: a few translucent growths of it
static func shadow(ci: CanvasItem, r: Rect2, depth := 10.0, alpha := 0.32) -> void:
	for i in 5:
		var g := depth * (i + 1) / 5.0
		ci.draw_rect(Rect2(r.position + Vector2(-g * 0.4, g * 0.45), r.size + Vector2(g * 0.8, g * 0.8)), Color(0, 0, 0, alpha * 0.2 / (1.0 + i * 0.5)))


## a radial glow (colour fading to nothing at `radius`), for light behind things
static func glow(ci: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_glow_tex = t
	ci.draw_texture_rect(_glow_tex, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, col)


## a vertical fade over a rectangle, from `top` colour to `bottom` colour
static func fade_v(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


## a horizontal fade, from `left` colour to `right` colour
static func fade_h(ci: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([left, right, right, left]))


## corner brackets around a rectangle (a viewfinder), `gap` outside it
static func brackets(ci: CanvasItem, r: Rect2, col: Color, size := 14.0, gap := 7.0, width := 2.0) -> void:
	var o := r.grow(gap)
	for corner in [[o.position, 1.0, 1.0], [Vector2(o.end.x, o.position.y), -1.0, 1.0], [o.end, -1.0, -1.0], [Vector2(o.position.x, o.end.y), 1.0, -1.0]]:
		var p: Vector2 = corner[0]
		ci.draw_polyline(PackedVector2Array([p + Vector2(corner[1] * size, 0), p, p + Vector2(0, corner[2] * size)]), col, width, true)


## a key cap with its action beside it; returns the x after it
static func keycap(ci: CanvasItem, key: String, label: String, x: float, y: float, col: Color, dim: Color) -> float:
	var w := maxf(22.0, tw(key, 11, CAPS) + 14.0)
	var r := Rect2(x, y - 15.0, w, 19.0)
	ci.draw_rect(r, Color(1, 1, 1, 0.07))
	ci.draw_rect(r, Color(1, 1, 1, 0.22), false, 1.0)
	ci.draw_rect(Rect2(r.position.x, r.end.y - 2.0, r.size.x, 2.0), Color(1, 1, 1, 0.1))
	text(ci, key, Vector2(x + w / 2.0, y), 11, col, CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var lw := tw(label, 12)
	text(ci, label, Vector2(x + w + 7.0, y), 12, dim)
	return x + w + 7.0 + lw + 16.0


## Radar chart of values 0..10 (first at the top, then clockwise): rings, spokes, a filled shape
## and a label with the value at each corner.
static func radar(ci: CanvasItem, center: Vector2, radius: float, values: Array, labels: Array, tint: Color, paper: Color, mist: Color, a: float) -> void:
	if radius < 6.0:  # still growing in (or gone): nothing worth drawing
		return
	var n := values.size()
	var ring := func(k: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in n:
			var ang := -PI / 2.0 + TAU * i / n
			pts.append(center + Vector2(cos(ang), sin(ang)) * radius * k)
		return pts
	for k in [0.25, 0.5, 0.75, 1.0]:
		var pts: PackedVector2Array = ring.call(k)
		pts.append(pts[0])
		ci.draw_polyline(pts, Color(1, 1, 1, (0.16 if k == 1.0 else 0.07) * a), 1.0, true)
	var outer: PackedVector2Array = ring.call(1.0)
	for p in outer:
		ci.draw_line(center, p, Color(1, 1, 1, 0.07 * a), 1.0)
	var shape := PackedVector2Array()
	for i in n:
		var ang := -PI / 2.0 + TAU * i / n
		shape.append(center + Vector2(cos(ang), sin(ang)) * radius * clampf(float(values[i]) / 10.0, 0.08, 1.0))
	if area(shape) >= 2.0:
		poly(ci, shape, Color(tint, 0.30 * a))
	var loop := shape.duplicate()
	loop.append(shape[0])
	ci.draw_polyline(loop, Color(tint.lightened(0.25), 0.95 * a), 1.6, true)
	for i in n:
		var ang := -PI / 2.0 + TAU * i / n
		var dir := Vector2(cos(ang), sin(ang))
		ci.draw_circle(shape[i], 2.4, Color(paper, a), true, -1, true)
		var lp := center + dir * (radius + 9.0)
		var label := "%s %.1f" % [labels[i], float(values[i])]
		var w := tw(label, 10, CAPS)
		var x := lp.x - w / 2.0 + dir.x * (w / 2.0 + 2.0)  # side labels sit beside the corner, top and bottom ones centred
		var y := lp.y + 4.0 + dir.y * 5.0
		text(ci, labels[i], Vector2(x, y), 10, Color(mist, a), CAPS)
		text(ci, "%.1f" % float(values[i]), Vector2(x + tw(labels[i] + " ", 10, CAPS), y), 10, Color(paper, a), CAPS)


## a small line chart of `vals` in r, with the area under it faintly filled and the last point marked
static func spark(ci: CanvasItem, r: Rect2, vals: Array, col: Color, lo := NAN, hi := NAN) -> void:
	if vals.size() < 2:
		if vals.size() == 1:
			ci.draw_circle(Vector2(r.get_center().x, r.get_center().y), 3.0, col, true, -1, true)
		return
	var mn := INF
	var mx := -INF
	for v in vals:
		mn = minf(mn, v)
		mx = maxf(mx, v)
	if not is_nan(lo):
		mn = minf(mn, lo)
	if not is_nan(hi):
		mx = maxf(mx, hi)
	if mx - mn < 1e-6:
		mn -= 1.0
		mx += 1.0
	var pts := PackedVector2Array()
	for i in vals.size():
		pts.append(Vector2(r.position.x + r.size.x * i / (vals.size() - 1), r.end.y - (vals[i] - mn) / (mx - mn) * r.size.y))
	var fill_pts := pts.duplicate()
	fill_pts.append(Vector2(r.end.x, r.end.y))
	fill_pts.append(Vector2(r.position.x, r.end.y))
	var cols := PackedColorArray()
	for p in fill_pts:  # strongest at the line, gone at the baseline
		var k := 1.0 - (p.y - r.position.y) / maxf(1.0, r.size.y)
		cols.append(Color(col, 0.30 * clampf(k, 0.0, 1.0) if p.y < r.end.y - 0.5 else 0.0))
	if area(fill_pts) >= 1.0:
		ci.draw_polygon(fill_pts, cols)
	ci.draw_polyline(pts, col, 1.6, true)
	ci.draw_circle(pts[-1], 3.0, col, true, -1, true)


# ---------- covers and chips ----------

## square crop of a cover (posters are tall, so the top part, where the faces are)
static func cover_square(tex: Texture2D) -> Rect2:
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var side := minf(w, h)
	return Rect2((w - side) / 2.0, (h - side) * 0.2, side, side)


## a small tag: tracked capitals in a plate tinted `col`; returns the x after it
static func chip(ci: CanvasItem, label: String, x: float, y: float, col: Color, a := 1.0) -> float:
	var w := tw(label, 11, CAPS) + 22.0
	plate(ci, Rect2(x, y, w, 22.0), Color(col, 0.14 * a), Color(col, 0.75 * a), 6.0)
	text(ci, label, Vector2(x + w / 2.0, y + 15.0), 11, Color(col, a), CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	return x + w + 8.0


# ---------- numbers, dates, rings ----------

## 1234567 -> "1,234,567"
static func grouped(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## unix seconds -> local "Nov 4" / "Nov 4 15:32"
static func stamp(t: float, with_time := false) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(t) + int(Time.get_time_zone_from_system().bias) * 60)
	var mon: String = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][d.month]
	var s := "%s %d" % [mon, d.day]
	return s + " %02d:%02d" % [d.hour, d.minute] if with_time else s


## One piece of a ring: the band between r_in and r_out from angle a0 to a1 (radians, clockwise from
## 3 o'clock). The ends are exactly radial; the edge is smoothed with a hairline of the same colour.
static func sector(ci: CanvasItem, center: Vector2, r_in: float, r_out: float, a0: float, a1: float, col: Color) -> void:
	if a1 - a0 < 0.004 or col.a <= 0.0:
		return
	var steps := maxi(2, int(ceil((a1 - a0) / 0.03)))
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / steps)
		pts.append(center + Vector2(cos(a), sin(a)) * r_out)
	for i in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(i) / steps)
		pts.append(center + Vector2(cos(a), sin(a)) * r_in)
	poly(ci, pts, col)
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, col, 1.2, true)


## A ring made of coloured parts [[share 0..1, colour], ...], from the top clockwise, with a small
## gap between parts. `grow` (0..1) draws only that much of the circle, for an animation.
static func ring(ci: CanvasItem, center: Vector2, radius: float, width: float, parts: Array, grow := 1.0, gap_px := 3.0) -> void:
	var live: Array = parts.filter(func(p): return p[0] > 0.0005)
	ci.draw_arc(center, radius, 0.0, TAU, 96, Color(1, 1, 1, 0.08), width, true)  # the track
	if live.is_empty() or grow <= 0.0:
		return
	if live.size() == 1:  # one colour all round: no gaps to make
		ci.draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * grow, 96, live[0][1], width, true)
		return
	var gap := gap_px / radius
	var a := -PI / 2.0
	for part in live:
		var span: float = TAU * part[0] * grow
		var a0 := a + gap / 2.0
		var a1 := maxf(a + span - gap / 2.0, a0 + 0.03)  # a sliver is still seen
		a += span
		sector(ci, center, radius - width / 2.0, radius + width / 2.0, a0, a1, part[1])


# ---------- icons ----------

## A small line icon centred at c, about `s` px wide. Drawn, so it's sharp at any size and takes any colour.
static func icon(ci: CanvasItem, name: String, c: Vector2, s: float, col: Color) -> void:
	var u := s / 2.0
	var w := maxf(1.4, s * 0.095)
	var line := func(pts: Array, closed := false):
		var p := PackedVector2Array()
		for q in pts:
			p.append(c + Vector2(q[0], q[1]) * u)
		if closed:
			p.append(p[0])
		ci.draw_polyline(p, col, w, true)
	match name:
		"search":
			ci.draw_arc(c + Vector2(-0.15, -0.15) * u, 0.6 * u, 0.0, TAU, 28, col, w, true)
			line.call([[0.28, 0.28], [0.9, 0.9]])
		"close":
			line.call([[-0.6, -0.6], [0.6, 0.6]])
			line.call([[0.6, -0.6], [-0.6, 0.6]])
		"minus":
			line.call([[-0.6, 0.0], [0.6, 0.0]])
		"plus":
			line.call([[-0.6, 0.0], [0.6, 0.0]])
			line.call([[0.0, -0.6], [0.0, 0.6]])
		"chevron":
			line.call([[-0.55, -0.25], [0.0, 0.3], [0.55, -0.25]])
		"check":
			line.call([[-0.7, 0.05], [-0.2, 0.55], [0.7, -0.5]])
		"play":
			poly(ci, PackedVector2Array([c + Vector2(-0.55, -0.75) * u, c + Vector2(0.8, 0.0) * u, c + Vector2(-0.55, 0.75) * u]), col)
		"progress":  # rising bars
			for b in [[-0.7, 0.3], [-0.1, -0.1], [0.5, -0.7]]:
				ci.draw_rect(Rect2(c + Vector2(b[0], b[1]) * u, Vector2(0.38, 0.8 - b[1]) * u), col)
		"diagnose":  # a pulse
			line.call([[-1.0, 0.1], [-0.5, 0.1], [-0.25, -0.7], [0.15, 0.75], [0.4, 0.1], [1.0, 0.1]])
		"skin":  # a brush
			line.call([[0.85, -0.85], [-0.1, 0.1]])
			line.call([[0.55, -0.9], [0.9, -0.55]])
			ci.draw_circle(c + Vector2(-0.4, 0.45) * u, 0.42 * u, col, true, -1, true)
		"calibrate":  # a target
			ci.draw_arc(c, 0.8 * u, 0.0, TAU, 28, col, w, true)
			ci.draw_circle(c, 0.24 * u, col, true, -1, true)
			for d in [[0.0, -1.0], [1.0, 0.0], [0.0, 1.0], [-1.0, 0.0]]:
				line.call([[d[0], d[1]], [d[0] * 0.6, d[1] * 0.6]])
		"settings":  # a gear
			ci.draw_arc(c, 0.3 * u, 0.0, TAU, 20, col, w, true)
			ci.draw_arc(c, 0.65 * u, 0.0, TAU, 28, col, w, true)
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c + d * 0.65 * u, c + d * 0.98 * u, col, w * 1.5, true)
		"help":
			ci.draw_arc(c, 0.9 * u, 0.0, TAU, 28, col, w, true)
			text(ci, "?", c + Vector2(0, s * 0.27), int(s * 0.72), col, NUM, HORIZONTAL_ALIGNMENT_CENTER)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2.0 + TAU * i / 10.0
				pts.append(c + Vector2(cos(a), sin(a)) * u * (0.95 if i % 2 == 0 else 0.42))
			poly(ci, pts, col)
		"sort":  # lines getting shorter
			line.call([[-0.8, -0.55], [0.8, -0.55]])
			line.call([[-0.8, 0.0], [0.3, 0.0]])
			line.call([[-0.8, 0.55], [-0.2, 0.55]])
		"tag":  # four squares: a category
			for b in [[-0.8, -0.8], [0.1, -0.8], [-0.8, 0.1], [0.1, 0.1]]:
				ci.draw_rect(Rect2(c + Vector2(b[0], b[1]) * u, Vector2(0.7, 0.7) * u), col, false, w)
		"course":  # a drum
			ci.draw_arc(c, 0.85 * u, 0.0, TAU, 28, col, w, true)
			ci.draw_circle(c, 0.42 * u, col, true, -1, true)
		"pitch", "pitch_keep":  # a note; beside it an up-down arrow (the pitch moves with the speed) or a lock (it stays)
			ci.draw_set_transform(c + Vector2(-0.55, 0.55) * u, -0.35, Vector2(1.0, 0.72))
			ci.draw_circle(Vector2.ZERO, 0.32 * u, col, true, -1, true)  # the head, leaning
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			line.call([[-0.27, 0.48], [-0.27, -0.9]])  # the stem
			line.call([[-0.27, -0.9], [0.05, -0.55]])  # the flag
			if name == "pitch":
				line.call([[0.62, -0.85], [0.62, 0.85]])
				line.call([[0.38, -0.55], [0.62, -0.9], [0.86, -0.55]])
				line.call([[0.38, 0.55], [0.62, 0.9], [0.86, 0.55]])
			else:
				ci.draw_rect(Rect2(c + Vector2(0.28, -0.05) * u, Vector2(0.7, 0.62) * u), col)  # the lock's body
				ci.draw_arc(c + Vector2(0.63, -0.1) * u, 0.23 * u, PI, TAU, 12, col, w, true)  # its shackle
				line.call([[0.4, -0.1], [0.4, -0.05]])
				line.call([[0.86, -0.1], [0.86, -0.05]])
		"flag":  # in practice
			line.call([[-0.55, 0.95], [-0.55, -0.9]])
			poly(ci, PackedVector2Array([c + Vector2(-0.55, -0.9) * u, c + Vector2(0.8, -0.45) * u, c + Vector2(-0.55, 0.0) * u]), col)


# ---------- street print ----------

## the type scale of these screens, in px: the level; a song's title; names and numbers; tracked labels and facts
const HERO := 160
const TITLE := 52
const SMALL := 14
const LABEL := 12

const SLANT := 0.171  ## px across per px down: the lean every slab, cut and cover edge shares
const POSTER_RIM := 12.0  ## px of paper left round the ink band at a poster's foot
const POSTER_SHADOW := Vector2(14.0, 12.0)  ## where the poster's shadow lies, px
const BAND_LEAD := 18.0  ## px over which ink dots grow into the ink band

static var _dot: ImageTexture


## a polygon filled flat; one with next to no area is skipped (see area)
static func fill(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	if col.a > 0.0 and area(pts) > 1.0:
		ci.draw_colored_polygon(pts, col)
		soften(ci, pts, col)


## draw_colored_polygon, with its edge softened (see soften): use this, not draw_colored_polygon
static func poly(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(pts, col)
	soften(ci, pts, col)


## draw_colored_polygon has no antialiasing (and 2D MSAA does nothing in the Compatibility renderer):
## a solid shape's edge is traced with a 1 px antialiased line of its own colour, which smooths the
## steps on its slants and curves. A see-through fill is left as it is: the line would make a rim.
static func soften(ci: CanvasItem, pts: PackedVector2Array, col: Color, closed := true) -> void:
	if col.a < 0.98 or pts.size() < 2:
		return
	var p := pts.duplicate()
	if closed:
		p.append(pts[0])
	ci.draw_polyline(p, col, 1.0, true)


## a polygon's outline, closed
static func outline(ci: CanvasItem, pts: PackedVector2Array, col: Color, width := 1.0) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, col, width, true)


## the polygon moved by `by`
static func moved(pts: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + by)
	return out


## a slab: the bottom edge is x0..x1 at y1, the top edge at y0 is pushed right by `lean` (0: a plain rectangle)
static func slab_pts(x0: float, y0: float, x1: float, y1: float, lean: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0 + lean, y0), Vector2(x1 + lean, y0), Vector2(x1, y1), Vector2(x0, y1)])


## a slab on the shared slant: the top edge is x0..x1 at y0, both sides lean back (left) by SLANT per px down to y1
static func slant_pts(x0: float, x1: float, y0: float, y1: float) -> PackedVector2Array:
	var lean := SLANT * (y1 - y0)
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1 - lean, y1), Vector2(x0 - lean, y1)])


## a panel with one edge cut on the shared slant: r with its left side straight and its right side leaning back (left)
static func cut_panel_pts(r: Rect2) -> PackedVector2Array:
	var lean := SLANT * r.size.y
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - lean, r.end.y), Vector2(r.position.x, r.end.y)])


## a white disc, drawn tinted: cheaper than tessellating a circle per dot
static func dot() -> ImageTexture:
	if _dot == null:
		var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var r := Vector2(x + 0.5 - 16.0, y + 0.5 - 16.0).length()
				im.set_pixel(x, y, Color(1, 1, 1, clampf(16.0 - r, 0.0, 1.0)))
		_dot = ImageTexture.create_from_image(im)
	return _dot


const SCREEN_SCALE := 2  ## halftones are baked at twice their size: dots stay crisp drawn turned or larger
const SCREEN_STEPS := 24  ## dot sizes a screen uses, from nothing to the full radius
static var _screens := {}  ## hash of a halftone's shape -> [baked texture, the rectangle it covers]
static var _discs := {}  ## "rmax|step" -> a baked dot
static var _stamps := {}  ## "word" -> [baked ImageTexture, Rect2 bounds]


## one dot of radius `r` px (baked size), edge smoothed over a pixel
static func _disc(r: float) -> Image:
	var n := int(ceil(r)) * 2 + 2
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			im.set_pixel(x, y, Color(1, 1, 1, clampf(r - Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() + 0.5, 0.0, 1.0)))
	return im


## The dots of a halftone laid on its grid over the polygon's bounds: [texture, bounds]. Made once per shape.
static func _screen(pts: PackedVector2Array, pitch: float, rmax: float, ramp: Vector3) -> Array:
	var key := hash([pts, pitch, rmax, ramp])
	var hit = _screens.get(key)
	if hit != null:
		return hit
	if _screens.size() > 64:
		_screens.clear()
	var bb := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bb = bb.expand(p)
	bb = bb.grow(rmax)
	var im := Image.create(int(ceil(bb.size.x * SCREEN_SCALE)), int(ceil(bb.size.y * SCREEN_SCALE)), false, Image.FORMAT_RGBA8)
	var row := 0
	var y := bb.position.y
	while y <= bb.end.y:
		var x := bb.position.x + (pitch * 0.5 if row % 2 == 1 else 0.0)
		while x <= bb.end.x:
			var step := roundi(clampf(ramp.x + ramp.y * x + ramp.z * y, 0.0, 1.0) * SCREEN_STEPS)
			if rmax * step / SCREEN_STEPS > 0.6:
				var dk := "%f|%d" % [rmax, step]
				if not _discs.has(dk):
					_discs[dk] = _disc(rmax * step / SCREEN_STEPS * SCREEN_SCALE)
				var disc: Image = _discs[dk]
				var at := Vector2i(((Vector2(x, y) - bb.position) * SCREEN_SCALE).round()) - disc.get_size() / 2
				im.blend_rect(disc, Rect2i(Vector2i.ZERO, disc.get_size()), at)
			x += pitch
		y += pitch * 0.5
		row += 1
	var got := [ImageTexture.create_from_image(im), bb]
	_screens[key] = got
	return got


## Printed dots in one colour, clipped by `pts` as a print is clipped by its cut: a dot over an edge is cut by it, none
## spills out. One regular grid (staggered rows: a 45 degree screen). The dot at p has radius rmax * share, share =
## clamp(ramp.x + ramp.y * p.x + ramp.z * p.y, 0, 1). Baked into a texture the first time a shape is drawn (as a
## shape: points, pitch, rmax, ramp; not the colour), after that one textured polygon a frame.
static func halftone_in(ci: CanvasItem, pts: PackedVector2Array, pitch: float, rmax: float, ramp: Vector3, col: Color) -> void:
	if area(pts) <= 1.0 or col.a <= 0.0:
		return
	var got := _screen(pts, pitch, rmax, ramp)
	var tex: ImageTexture = got[0]
	var bb: Rect2 = got[1]
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for p in pts:
		uvs.append((p - bb.position) * SCREEN_SCALE / Vector2(tex.get_size()))
		cols.append(col)
	ci.draw_polygon(pts, cols, uvs, tex)


static var _cuts := {}  ## "face|size|width|text" -> the pieces of the cut line


## A line that does not fit `w`, as the game draws one at rest (Browser._pan_text): from its start, its end fading out
## over 24 px at the clip, which is where the pan begins. Baseline at (x, y). The pieces are worked out once per line.
static func cut_text(ci: CanvasItem, s: String, x: float, y: float, w: float, size: int, col: Color, f := REG) -> void:
	if s == "" or col.a <= 0.0:
		return
	if tw(s, size, f) <= w:
		text(ci, s, Vector2(x, y), size, col, f)
		return
	var key := "%d|%d|%f|%s" % [f, size, w, s]
	var pieces = _cuts.get(key)
	if pieces == null:
		if _cuts.size() > 1500:
			_cuts.clear()
		pieces = _cut_pieces(s, w, size, f)
		_cuts[key] = pieces
	for pc in pieces:  # [text, x offset, share of the colour]
		var t := _line(pc[0], size, f)
		t.draw(ci.get_canvas_item(), Vector2(x + pc[1], y - t.get_line_ascent()), Color(col, col.a * pc[2]))


## the line cut at `w`: the whole characters that fit as one piece, then the fading ones, one each
static func _cut_pieces(s: String, w: float, size: int, f: int) -> Array:
	var fnt := face(f)
	var xs := PackedFloat32Array([0.0])  # each character's left edge as the whole string sets it (kerning included)
	for i in s.length():
		xs.append(fnt.get_string_size(s.left(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var fade := 24.0
	var first := -1
	var last := -1
	var out: Array = []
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
			out.append([s[i], gx, k])
	if first >= 0:
		out.append([s.substr(first, last - first + 1), xs[first], 1.0])
	return out


## a cover drawn into the polygon `pts`; r is where its square crop (cover_square) lies, `mod` tints or fades it
static func cover_poly(ci: CanvasItem, pts: PackedVector2Array, r: Rect2, tex: Texture2D, mod := Color.WHITE) -> void:
	if area(pts) <= 1.0:
		return
	var crop := cover_square(tex)
	var iw := float(tex.get_width())
	var ih := float(tex.get_height())
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for p in pts:
		var u := (p - r.position) / r.size
		uvs.append(Vector2((crop.position.x + u.x * crop.size.x) / iw, (crop.position.y + u.y * crop.size.y) / ih))
		cols.append(mod)
	ci.draw_polygon(pts, cols, uvs, tex)


## A poster: paper (`stock`) of `size` laid on the wall, its centre at `centre`, turned by `rot` radians, with its
## shadow. Afterwards the canvas is turned with it: draw in the paper's own coordinates, (0,0) its top left corner,
## then call poster_end. Leave POSTER_RIM of paper round anything dark at the foot.
static func poster(ci: CanvasItem, centre: Vector2, size: Vector2, rot: float, stock: Color) -> void:
	ci.draw_set_transform(centre - (size / 2.0).rotated(rot), rot)
	var paper := slab_pts(0.0, 0.0, size.x, size.y, 0.0)
	fill(ci, moved(paper, POSTER_SHADOW), Color(0, 0, 0, 0.55))
	fill(ci, paper, stock)


## the canvas straight again
static func poster_end(ci: CanvasItem) -> void:
	ci.draw_set_transform(Vector2.ZERO)


## The ink band along a poster's foot, r its body: ink dots grow up out of its top edge over BAND_LEAD px (clipped to
## r's width), then solid ink (nearly: the paper shows a little through).
static func ink_band(ci: CanvasItem, r: Rect2, ink: Color) -> void:
	var top := r.position.y
	halftone_in(ci, slab_pts(r.position.x, top - BAND_LEAD, r.end.x, top, 0.0), 12.0, 5.5,
		Vector3(-(top - BAND_LEAD) / BAND_LEAD, 0.0, 1.0 / BAND_LEAD), ink)
	fill(ci, slab_pts(r.position.x, top, r.end.x, r.end.y, 0.0), Color(ink, 0.97))


## Points of a rounded rectangle with corner radius `radius`
static func rounded_rect_pts(r: Rect2, radius: float, pts_per_corner := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cr := minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var corners := [
		Vector2(r.position.x + cr, r.position.y + cr),
		Vector2(r.end.x - cr, r.position.y + cr),
		Vector2(r.end.x - cr, r.end.y - cr),
		Vector2(r.position.x + cr, r.end.y - cr)
	]
	var start_angles := [PI, 1.5 * PI, 0.0, 0.5 * PI]
	for i in 4:
		for j in pts_per_corner:
			var ang: float = start_angles[i] + (0.5 * PI * j / float(pts_per_corner - 1))
			pts.append(corners[i] + Vector2(cos(ang), sin(ang)) * cr)
	return pts


## Bakes a rubber source stamp into an ImageTexture (as halftones are baked): rounded outline, rough ink edge, lettering, and specks
static func _bake_stamp(word: String) -> Array:
	var scale := float(SCREEN_SCALE)
	var tw_val := tw(word, 10, CAPS)
	var w := maxf(50.0, tw_val + 14.0)
	var h := 24.0
	var cr := 4.0
	var pad := 6.0
	var bw := int(ceil((w + pad * 2.0) * scale))
	var bh := int(ceil((h + pad * 2.0) * scale))
	var im := Image.create(bw, bh, false, Image.FORMAT_RGBA8)
	var offset := Vector2(bw * 0.5, bh * 0.5)
	var bounds := Rect2(-w * 0.5 - pad, -h * 0.5 - pad, w + pad * 2.0, h + pad * 2.0)
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	var pts := rounded_rect_pts(r, cr)

	# 1. Outline (line width 1.8)
	var disc_line := _disc(0.9 * scale)
	var disc_sz := disc_line.get_size()
	for i in pts.size():
		var p0 := pts[i] * scale + offset
		var p1 := pts[(i + 1) % pts.size()] * scale + offset
		var seg_len := p0.distance_to(p1)
		var steps := maxi(1, int(ceil(seg_len / 0.6)))
		for s in steps:
			var pt := p0.lerp(p1, float(s) / float(steps))
			var at := Vector2i(roundi(pt.x) - disc_sz.x / 2, roundi(pt.y) - disc_sz.y / 2)
			im.blend_rect(disc_line, Rect2i(Vector2i.ZERO, disc_sz), at)

	# 2. Rough edge dots
	for i in pts.size():
		var p0 := pts[i]
		var p1 := pts[(i + 1) % pts.size()]
		var seg_len := p0.distance_to(p1)
		var steps := maxi(1, int(round(seg_len / 2.2)))
		var normal := (p1 - p0).normalized().orthogonal()
		for k in steps:
			var t := float(k + 0.5) / float(steps)
			var pt := p0.lerp(p1, t)
			var hsh := (int(absf(pt.x * 47.0 + pt.y * 89.0 + i * 17.0)) ^ 0x6b9d) & 0xffff
			if hsh % 4 != 0:
				var dist := ((float(hsh % 100) / 100.0) - 0.5) * 2.5
				var dot_r := (0.55 + 0.45 * (float((hsh >> 4) % 100) / 100.0)) * scale
				var dot_a := 0.35 + 0.45 * (float((hsh >> 8) % 100) / 100.0)
				var center := (pt + normal * dist) * scale + offset
				var d_img := _disc(dot_r)
				var d_sz := d_img.get_size()
				for dy in d_sz.y:
					for dx in d_sz.x:
						var dp := d_img.get_pixel(dx, dy)
						if dp.a > 0.0:
							dp.a *= dot_a
							d_img.set_pixel(dx, dy, dp)
				im.blend_rect(d_img, Rect2i(Vector2i.ZERO, d_sz), Vector2i(roundi(center.x) - d_sz.x / 2, roundi(center.y) - d_sz.y / 2))

	# 3. Text (UI.CAPS, font size 10 * scale)
	var f := face(CAPS)
	var ts := TextServerManager.get_primary_interface()
	var font_size := 10 * int(scale)
	var tl := TextLine.new()
	tl.add_string(word, f, font_size)
	var size := tl.get_size()
	var srid := tl.get_rid()
	var glyphs: Array = ts.shaped_text_get_glyphs(srid)

	var cur_x := offset.x - size.x * 0.5
	var base_y := offset.y + 3.0 * scale
	for g in glyphs:
		var frid: RID = g["font_rid"]
		var fsize := Vector2i(g["font_size"], 0)
		var gidx: int = g["index"]
		var adv: float = g["advance"]
		if gidx >= 0:
			ts.font_render_glyph(frid, fsize, gidx)
			var tidx: int = ts.font_get_glyph_texture_idx(frid, fsize, gidx)
			if tidx >= 0:
				var src_img := ts.font_get_texture_image(frid, fsize, tidx)
				var uv: Rect2 = ts.font_get_glyph_uv_rect(frid, fsize, gidx)
				var goff: Vector2 = ts.font_get_glyph_offset(frid, fsize, gidx)
				var dest_x := int(round(cur_x + goff.x))
				var dest_y := int(round(base_y + goff.y))
				var sw := int(round(uv.size.x))
				var sh := int(round(uv.size.y))
				var sx := int(round(uv.position.x))
				var sy := int(round(uv.position.y))
				for py in sh:
					var dy := dest_y + py
					if dy < 0 or dy >= im.get_height():
						continue
					for px in sw:
						var dx := dest_x + px
						if dx < 0 or dx >= im.get_width():
							continue
						var sp := src_img.get_pixel(sx + px, sy + py)
						var alpha: float = sp.a
						if alpha > 0.001:
							var existing := im.get_pixel(dx, dy)
							var out_a := existing.a + alpha * (1.0 - existing.a)
							im.set_pixel(dx, dy, Color(1, 1, 1, out_a))
		cur_x += adv

	# 4. Specks: cut holes into the border ink so the paper shows through (roughens border only, not letters)
	var specks := [
		Vector2(-w * 0.36, -h * 0.48),
		Vector2(w * 0.22, -h * 0.49),
		Vector2(w * 0.48, h * 0.12),
		Vector2(-w * 0.48, h * 0.22),
		Vector2(w * 0.08, h * 0.48),
		Vector2(-w * 0.18, h * 0.49),
	]
	for sp in specks:
		var c: Vector2 = sp * scale + offset
		var sr := 0.85 * scale
		var x0 := maxi(0, int(floor(c.x - sr - 1.0)))
		var x1 := mini(im.get_width() - 1, int(ceil(c.x + sr + 1.0)))
		var y0 := maxi(0, int(floor(c.y - sr - 1.0)))
		var y1 := mini(im.get_height() - 1, int(ceil(c.y + sr + 1.0)))
		for sy in range(y0, y1 + 1):
			for sx in range(x0, x1 + 1):
				var d: float = (Vector2(sx + 0.5, sy + 0.5) - c).length()
				if d <= sr + 0.5:
					var cut := clampf(sr + 0.5 - d, 0.0, 1.0)
					var p := im.get_pixel(sx, sy)
					p.a *= (1.0 - cut)
					im.set_pixel(sx, sy, p)

	return [ImageTexture.create_from_image(im), bounds]


## A rubber source stamp: "MADE HERE", "TJA", "OSU!". Baked once per word into a texture (as halftones are).
static func source_stamp(ci: CanvasItem, centre: Vector2, rot: float, word: String, ink: Color) -> void:
	if word == "":
		return
	var hit = _stamps.get(word)
	if hit == null:
		hit = _bake_stamp(word)
		_stamps[word] = hit
	var tex: ImageTexture = hit[0]
	var bounds: Rect2 = hit[1]
	ci.draw_set_transform(centre, rot)
	ci.draw_texture_rect(tex, bounds, false, Color(ink, 0.88))
	ci.draw_set_transform(Vector2.ZERO, 0.0)

