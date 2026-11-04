class_name UI
extends RefCounted
## Drawing kit for the game's screens: type faces, angular glass plates, glows, keycaps, a radar
## chart, sparklines. Every function draws on a CanvasItem (`ci`) during its _draw.
##
## The look: thin lines, chamfered corners (a corner cut off, as on an arcade cabinet's panels),
## tracked small capitals for labels, a techy numeric face for numbers, and depth from soft
## light and shadow instead of thick borders and rounded pills.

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
		ci.draw_colored_polygon(pts, fill)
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
		ci.draw_colored_polygon(shape, Color(tint, 0.30 * a))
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
	ci.draw_colored_polygon(pts, col)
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
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.55, -0.75) * u, c + Vector2(0.8, 0.0) * u, c + Vector2(-0.55, 0.75) * u]), col)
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
			ci.draw_colored_polygon(pts, col)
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
		"flag":  # in practice
			line.call([[-0.55, 0.95], [-0.55, -0.9]])
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.55, -0.9) * u, c + Vector2(0.8, -0.45) * u, c + Vector2(-0.55, 0.0) * u]), col)
