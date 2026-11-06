class_name MakerTimeline
extends RefCounted
## Drawing the timing strip (MakerTime has the layout and the pointer): under each row, in four tracks
## from the top: the sections as tapes, the go-go band with its ends, the flags (tempo, meter, barline)
## at bar starts, and the speed graph with its keyframe dots and, on an eased span, its two Bezier
## handles. The graph's speed axis is logarithmic and shared by every row, so a curve that runs on into
## the next row carries on at the same height on the next strip.
## The strip is painted into the row's MakerBody (retained); the highlight under the pointer and what a
## drag says go on the canvas's layer (paint_overlay); the speed ticks are in the row's gutter.

const H := 90.0  ## the strip's height
const GAP := 3.0  ## between a row's paper and its strip
const SEC_Y := 3.0  ## the tracks' tops, from the strip's top
const SEC_H := 12.0
const GOGO_Y := 17.0
const GOGO_H := 11.0
const FLAG_Y := 30.0
const FLAG_H := 16.0
const GY0 := 52.0  ## the graph: the fastest speed's y, and the slowest's
const GY1 := 84.0


## the strip of row `r`, drawn in the body's coordinates
static func paint(ci: CanvasItem, cv: MakerCanvas, r: int) -> void:
	var t: MakerTime = cv.time
	if t == null:
		return
	var g := cv.grid
	var doc := g.doc
	var q0 := g.row_q0(r)
	var px := cv.px_q
	var w := g.row_span(r) * px
	var top := t.strip_top()
	var mg := MakerCanvas.MARGIN
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var grey := Palette.PRINT_GREY
	var hero := cv.hero
	var sh := t.strip_h()
	var items := t.layout(r)
	var part := t.parts()
	# 1. the plate, the graph's lane, the bar lines through them: a plain rectangle
	ci.draw_rect(Rect2(-mg, top, w + cv.pad_r + mg, sh), Palette.PRINT_PLATE)
	if part.graph:
		ci.draw_rect(Rect2(-mg, top + t.gy0() - 6.0, w + mg, t.gy1() - t.gy0() + 12.0), Color(0, 0, 0, 0.22))
	var bars := PackedVector2Array()
	for bar in range(g.row_first_bar(r), g.row_last_bar(r) + 1):
		var x := (g.bar_q[bar] - q0) * px
		bars.append(Vector2(x, top))
		bars.append(Vector2(x, top + sh))
	bars.append(Vector2(w, top))
	bars.append(Vector2(w, top + sh))
	ci.draw_multiline(bars, Color(paper, 0.4), 1.0)
	# the line at speed 1, dashed
	if part.graph:
		var y1 := top + t.y_of_speed(1.0)
		var dx := 0.0
		while dx < w:
			ci.draw_line(Vector2(dx, y1), Vector2(minf(dx + 4.0, w), y1), Color(paper, 0.22), 1.0)
			dx += 9.0
	# 2. sections
	for it in items:
		if it.kind == "section":
			var rc: Rect2 = it.rect
			ci.draw_rect(rc, Color(hero, 0.32))
			if it.head:
				ci.draw_rect(Rect2(rc.position.x, rc.position.y, 3.0, rc.size.y), hero)
			var label: String = str(it.label) if it.head else "… " + str(it.label)
			UI.cut_text(ci, label, rc.position.x + 8.0, rc.position.y + 10.0, maxf(rc.size.x - 14.0, 8.0), 10, paper, UI.CAPS)
	# 3. go-go
	for it in items:
		if it.kind == "gogo":
			var rc2: Rect2 = it.rect
			ci.draw_rect(rc2, Color(MakerLook.GOGO, 0.55))
			ci.draw_rect(rc2, Color(MakerLook.GOGO, 0.9), false, 1.0)
			if rc2.size.x > 56.0:
				UI.text(ci, "GO-GO", Vector2(rc2.position.x + 8.0, rc2.position.y + 9.0), 9, paper, UI.CAPS)
		elif it.kind == "gogo_a" or it.kind == "gogo_b":
			var rc3: Rect2 = it.rect
			var ex := rc3.position.x + 5.0
			ci.draw_rect(Rect2(ex - 1.5, rc3.position.y - 1.0, 3.0, rc3.size.y + 2.0), paper)
	# 4. the flags: a tick at the place, the flag beside it
	var tick_bot := top + (t.gy0() - 8.0) if part.graph else top + sh - 2.0
	for it in items:
		if it.kind in ["tempo", "meter", "barline"]:
			var rc4: Rect2 = it.rect
			ci.draw_line(Vector2(it.x, rc4.position.y), Vector2(it.x, tick_bot), Color(paper, 0.35), 1.0)
			var fill := paper
			var text_col := ink
			match it.kind:
				"tempo":
					fill = hero
				"meter":
					fill = paper
				"barline":
					fill = Color(paper, 0.55) if it.on else grey
			ci.draw_rect(rc4, fill)
			UI.text(ci, it.text, Vector2(rc4.position.x + 6.0, rc4.position.y + 12.0), 10, text_col, UI.CAPS)
	# 5. the speed graph
	if part.graph:
		_graph(ci, cv, t, r, items, q0, px, w, top)


static func _graph(ci: CanvasItem, cv: MakerCanvas, t: MakerTime, r: int, items: Array, q0: float, px: float, w: float, top: float) -> void:
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var hero := cv.hero
	var doc := cv.grid.doc
	# the line: sampled, with a jump at each step key
	var xs: Array = []
	var step := maxf(2.0, w / 900.0)
	var x := 0.0
	while x < w:
		xs.append(x)
		x += step
	xs.append(w - 0.01)
	for it in items:
		if it.kind == "key" and it.x > 0.0:
			xs.append(it.x - 0.01)
			xs.append(it.x)
	xs.sort()
	var pts := PackedVector2Array()
	for xv in xs:
		pts.append(Vector2(xv, top + t.y_of_speed(t.speed_at_q(q0 + float(xv) / px))))
	if pts.size() >= 2:
		ci.draw_polyline(pts, Color(hero, 0.35), 5.0, true)
		ci.draw_polyline(pts, hero, 2.0, true)
	# the handles of eased spans: a line to the key each belongs to, then the handle
	for it in items:
		if it.kind == "h1" or it.kind == "h2":
			var k: int = it.idx + (0 if it.kind == "h1" else 1)
			var s: Dictionary = doc.scrolls[k]
			var ax := (t.key_q(k) - q0) * px
			var ay := top + t.y_of_speed(s.x)
			var seg := _clip_x(Vector2(ax, ay), Vector2(it.x, it.y), -MakerCanvas.MARGIN, w)
			if not seg.is_empty():
				ci.draw_line(seg[0], seg[1], Color(paper, 0.55), 1.0)
			var c := Vector2(it.x, it.y)
			ci.draw_circle(c, MakerTime.HANDLE_R, ink, true, -1.0, true)
			ci.draw_arc(c, MakerTime.HANDLE_R, 0.0, TAU, 16, paper, 1.6, true)
	# the keys
	for it in items:
		if it.kind == "key":
			var c2 := Vector2(it.x, it.y)
			ci.draw_circle(c2, MakerTime.KEY_R, hero, true, -1.0, true)
			ci.draw_arc(c2, MakerTime.KEY_R, 0.0, TAU, 20, paper, 2.0, true)
			var s2: Dictionary = doc.scrolls[it.idx]
			if s2.has("curve"):  # an eased key: a small ring says so
				ci.draw_arc(c2, MakerTime.KEY_R + 3.5, 0.0, TAU, 20, Color(paper, 0.5), 1.0, true)
			UI.text(ci, "×" + TkcDoc.fmt_decimal(it.speed), Vector2(it.x + 9.0, it.y - 7.0), 10, Color(paper, 0.85), UI.CAPS)


## the part of a segment inside x in [xmin, xmax], or []
static func _clip_x(a: Vector2, b: Vector2, xmin: float, xmax: float) -> Array:
	var d := b.x - a.x
	var t0 := 0.0
	var t1 := 1.0
	if absf(d) < 1e-9:
		return [a, b] if a.x >= xmin and a.x <= xmax else []
	var u0 := (xmin - a.x) / d
	var u1 := (xmax - a.x) / d
	t0 = maxf(t0, minf(u0, u1))
	t1 = minf(t1, maxf(u0, u1))
	if t0 > t1:
		return []
	return [a.lerp(b, t0), a.lerp(b, t1)]


# ---------- the canvas's layer: the highlight and the drag's words ----------

static func paint_overlay(ci: CanvasItem, cv: MakerCanvas) -> void:
	var t: MakerTime = cv.time
	if t == null or cv.grid == null:
		return
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var hero := cv.hero
	var it: Dictionary = t.drag.item if not t.drag.is_empty() else t.hover
	if it.is_empty():
		return
	var live: bool = not t.drag.is_empty() and t.drag.live
	var shown := it
	if live:  # the item has moved since it was pressed: find it where it is now
		shown = {}
		if it.kind in ["key", "h1", "h2"]:
			for r in range(maxi(int(cv.scroll) - 1, 0), mini(int(cv.scroll) + cv.view_rows + 2, cv.grid.nrows)):
				for cand in t.layout(r):
					if cand.kind == it.kind and cand.idx == _live_idx(t, it):
						shown = cand
	if not shown.is_empty():
		if shown.kind in ["key", "h1", "h2"]:
			var c: Vector2 = t.to_canvas(shown.row, Vector2(shown.x, shown.y))
			ci.draw_arc(c, 10.0, 0.0, TAU, 24, Color(paper, 0.9), 2.0, true)
		else:
			ci.draw_rect(t.rect_to_canvas(shown.row, shown.rect).grow(2.0), Color(paper, 0.95), false, 1.5)
	if t.drag.is_empty() or not t.drag.live:
		return
	var text := _readout(cv, t, it)
	var why: String = t.drag.why
	var lw := UI.tw(text, UI.LABEL, UI.CAPS) + 14.0
	var at: Vector2 = t._mp + Vector2(14.0, -34.0)
	at.x = clampf(at.x, cv.gutter + 4.0, cv.size.x - lw - 4.0)
	at.y = maxf(at.y, 4.0)
	ci.draw_rect(Rect2(at, Vector2(lw, 18.0)), Color(ink, 0.95))
	UI.text(ci, text, at + Vector2(7.0, 13.0), UI.LABEL, paper, UI.CAPS)
	if why != "":
		var ww := minf(UI.tw(why, UI.LABEL) + 14.0, cv.size.x - cv.gutter - 20.0)
		ci.draw_rect(Rect2(at + Vector2(0.0, 20.0), Vector2(ww, 18.0)), Color(hero, 0.95))
		UI.cut_text(ci, why, at.x + 7.0, at.y + 33.0, ww - 12.0, UI.LABEL, ink, UI.REG)


## the index in doc.scrolls of the key a drag holds (a key moves in the list only past its neighbours)
static func _live_idx(t: MakerTime, it: Dictionary) -> int:
	if it.kind == "key":
		return TkcPos.lower_bound(t.cv.grid.doc.scrolls, "pos", t.drag.get("to", it.pos))
	return it.idx


static func _readout(cv: MakerCanvas, t: MakerTime, it: Dictionary) -> String:
	var doc := cv.grid.doc
	match it.kind:
		"key":
			var to: Vector4i = t.drag.get("to", it.pos)
			var s = t.edit.scroll_at_pos(to)
			return "%s  ×%s" % [TkcPos.text(to), TkcDoc.fmt_decimal(s.x) if s != null else "?"]
		"h1", "h2":
			var s2 = t.edit.scroll_at_pos(it.pos)
			if s2 == null or not s2.has("curve"):
				return "curve"
			var c: Array = s2.curve
			var o := 0 if it.kind == "h1" else 2
			return "X%d %s  Y%d %s" % [o / 2 + 1, TkcDoc.fmt_decimal(c[o]), o / 2 + 1, TkcDoc.fmt_decimal(c[o + 1])]
		"tempo":
			return "TEMPO  %s" % TkcPos.text(t.pos_at(t._mp))
		"meter", "barline":
			return "BAR %d" % t.bar_at(t._mp)
		"gogo_a", "gogo_b":
			return "GO-GO  %s" % TkcPos.text(t.pos_at(t._mp))
		"section", "sec_end":
			return "BAR %d" % t.bar_at(t._mp)
	return ""


# ---------- the row's gutter ----------

## the speed ticks of the graph, to the left of each strip, and its name
static func paint_gutter(ci: CanvasItem, cv: MakerCanvas, x0: float) -> void:
	var t: MakerTime = cv.time
	if t == null:
		return
	var top := t.strip_top()
	var sh := t.strip_h()
	var part := t.parts()
	var paper := Palette.PRINT_PAPER
	ci.draw_rect(Rect2(0, top, x0, sh), Palette.PRINT_PLATE)
	ci.draw_rect(Rect2(0, top, x0 - 10.0, sh), Color(Palette.PRINT_INK, 0.55))
	UI.text(ci, MakerModes.GUTTER.get(cv.mode, "TIMING"), Vector2(14.0, top + 26.0), UI.LABEL, Palette.PRINT_GREY, UI.CAPS)
	if not part.graph:
		return
	var last_y := -100.0
	var gap := 13.0 if sh < 60.0 else 11.0  # a short strip's ticks would sit on each other
	for sp in [8.0, 4.0, 2.0, 1.0, 0.5, 0.25]:
		var y: float = top + t.y_of_speed(sp)
		if y < top + t.gy0() - 1.0 or y > top + t.gy1() + 1.0 or y - last_y < gap:
			continue
		last_y = y
		UI.text(ci, "×" + TkcDoc.fmt_decimal(sp), Vector2(x0 - 22.0, y + 4.0), 10, Color(paper, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
