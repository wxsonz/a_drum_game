class_name MakerGhost
extends RefCounted
## What the canvas paints for the tools, over the rows: the brush's ghost (translucent, red and
## blue, a cell that would land on a note marked with a cross), the roll or balloon being dragged,
## and the selection. Static, drawing on the canvas's layer; the canvas's metrics are read, nothing
## is kept.

const WRONG := Color("#ff3a8a")


static func paint(ci: Control, cv: MakerCanvas) -> void:
	if cv.grid == null:
		return
	_selection(ci, cv)
	var d := cv.drag
	if d.is_empty() or d.kind == "hold":
		if cv.tool == "brush" and cv.ghost_on and cv.cur_row >= 0 and cv.brush != null and cv.hand != null:
			_brush(ci, cv)
	elif d.kind == "span":
		_span(ci, cv)


## the text beside the cursor
static func label(cv: MakerCanvas) -> String:
	var grid := cv.grid
	var d := cv.drag
	if not d.is_empty() and d.kind == "span":
		var word := "BALLOON" if cv.tool == "balloon" else ("BIG ROLL" if cv.shift else "ROLL")
		var s := "%s  %s → %s" % [word, TkcPos.text(d.a), TkcPos.text(d.b)]
		if cv.tool == "balloon" and TkcPos.cmp(d.b, d.a) > 0 and cv.hand != null:
			s += "  ·  %d HITS" % cv.hand.default_hits(d.a, d.b)
		return s
	if not d.is_empty() and d.kind == "select":
		return "SELECT  %s → %s  ·  %d NOTES" % [TkcPos.text(d.a), TkcPos.text(d.b), _in_range(cv, d.a, d.b).size()]
	return "%s  %.3f s" % [TkcPos.text(cv.cur_pos), grid.doc.time_of(cv.cur_pos)]


static func _color_of(kind: int) -> Color:
	return MakerLook.DON if (kind == TkcCheck.KIND_DON or kind == TkcCheck.KIND_DON_BIG) else MakerLook.KA


# ---------- the brush ----------

static func _brush(ci: Control, cv: MakerCanvas) -> void:
	var cells := cv.brush.cells_for(cv.shift)
	var laid := cv.hand.laid(cv.cur_pos, cv.snap, cells)
	var bar := clampi(cv.cur_pos.x, 1, TkcPos.BAR_CAP - 1)
	var cell_px := 4.0 / float(cv.grid.bar_den[bar]) / float(cv.snap) * cv.px_q
	var gap := INF  # cells between the nearest two notes: they may not overlap
	for k in range(1, laid.size()):
		gap = minf(gap, float(laid[k].i - laid[k - 1].i))
	var room := maxf(gap * cell_px * 0.5 - 0.6, 1.8)
	var paper := Palette.PRINT_PAPER
	for c in laid:
		if TkcPos.is_none(c.pos):
			continue
		var xy := cv.xy_of(c.pos)
		if is_nan(xy.x):
			continue
		var big: bool = c.kind == TkcCheck.KIND_DON_BIG or c.kind == TkcCheck.KIND_KA_BIG
		var rad := minf(cv.note_r * (1.45 if big else 1.0), room)
		var bad: bool = c.why != ""
		var col := Color(Palette.PRINT_GREY, 0.55) if bad else Color(_color_of(c.kind), 0.58)
		ci.draw_circle(xy, rad, col, true, -1.0, true)
		ci.draw_arc(xy, rad, 0.0, TAU, 28, Color(paper, 0.85), 1.6 if rad >= 6.0 else 1.0, true)
		if bad:  # in the way of something: a cross, on ink so it reads on any colour
			var k := maxf(rad * 0.7, 3.0)
			for sgn in [-1.0, 1.0]:
				ci.draw_line(xy + Vector2(-k, -k * sgn), xy + Vector2(k, k * sgn), Color(Palette.PRINT_INK, 0.95), 5.0)
			for sgn in [-1.0, 1.0]:
				ci.draw_line(xy + Vector2(-k, -k * sgn), xy + Vector2(k, k * sgn), WRONG, 2.5)


# ---------- a roll or balloon being dragged ----------

static func _span(ci: Control, cv: MakerCanvas) -> void:
	var a: Vector4i = cv.drag.a
	var b: Vector4i = cv.drag.b
	var xy := cv.xy_of(a)
	var body := MakerLook.BALLOON if cv.tool == "balloon" else MakerLook.ROLL
	var half := cv.note_r * (1.25 if (cv.tool == "roll" and cv.shift) else 0.85)
	var bad: bool = cv.hand != null and cv.hand.span_why(a, b) != "" and TkcPos.cmp(b, a) > 0
	var col := Color(Palette.PRINT_GREY, 0.55) if bad else Color(body, 0.6)
	_bands(ci, cv, a, b, func(r: Rect2):
		ci.draw_rect(Rect2(r.position.x, r.get_center().y - half, r.size.x, half * 2.0), col)
		ci.draw_rect(Rect2(r.position.x, r.get_center().y - half, r.size.x, half * 2.0), Color(Palette.PRINT_PAPER, 0.8), false, 1.5))
	if not is_nan(xy.x):
		ci.draw_circle(xy, half + 2.0, col, true, -1.0, true)
		ci.draw_arc(xy, half + 2.0, 0.0, TAU, 28, Color(Palette.PRINT_PAPER, 0.85), 2.0, true)
	if bad:
		var xe := cv.xy_of(b)
		if not is_nan(xe.x):
			var k := 6.0
			for sgn in [-1.0, 1.0]:
				ci.draw_line(xe + Vector2(-k, -k * sgn), xe + Vector2(k, k * sgn), WRONG, 3.0)


## calls `draw(Rect2)` for the part of a..b in each row it touches that is on screen: the rect
## spans the row's width there and its body height
static func _bands(ci: Control, cv: MakerCanvas, a: Vector4i, b: Vector4i, draw: Callable) -> void:
	if TkcPos.cmp(b, a) <= 0:
		return
	var g := cv.grid
	var ra := g.row_of_bar(a.x)
	var rb := g.row_of_bar(b.x)
	for r in range(maxi(floori(cv.scroll) - 1, ra), mini(floori(cv.scroll) + cv.view_rows + 2, rb + 1)):
		if r >= g.nrows:
			break
		var xa := cv.col_x(g.col_of_pos(a, r)) if r == ra else cv.col_x(0.0)
		var xb := cv.col_x(g.col_of_pos(b, r)) if r == rb else cv.col_x(g.row_span(r))
		var top := cv._row_y(float(r)) + cv.ruler_h
		draw.call(Rect2(xa, top, xb - xa, cv.rh - cv.ruler_h))


# ---------- the selection ----------

## the written notes starting in a..b, for the count while it is dragged
static func _in_range(cv: MakerCanvas, a: Vector4i, b: Vector4i) -> Array:
	if TkcPos.cmp(a, b) > 0:
		var t := a
		a = b
		b = t
	var out: Array = []
	var notes := cv.grid.doc.notes
	var i := TkcPos.lower_bound(notes, "pos", a)
	while i < notes.size() and TkcPos.cmp(notes[i].pos, b) <= 0:
		out.append(notes[i])
		i += 1
	return out


static func _selection(ci: Control, cv: MakerCanvas) -> void:
	var d := cv.drag
	var live: bool = not d.is_empty() and d.kind == "select"
	if not live and (cv.hand == null or not cv.hand.has_selection()):
		return
	var a: Vector4i = d.a if live else cv.hand.sel_a
	var b: Vector4i = d.b if live else cv.hand.sel_b
	if TkcPos.cmp(a, b) > 0:
		var t := a
		a = b
		b = t
	var hero := cv.hero
	if TkcPos.cmp(a, b) < 0:
		_bands(ci, cv, a, b, func(r: Rect2): ci.draw_rect(r, Color(hero, 0.2)))
	var picked: Array = []
	if live:
		for n in _in_range(cv, a, b):
			picked.append(n.pos)
	else:
		picked = cv.hand.picked
	for p in picked:
		var xy := cv.xy_of(p)
		if is_nan(xy.x):
			continue
		ci.draw_arc(xy, cv.note_r * 1.75, 0.0, TAU, 32, Color(Palette.PRINT_INK, 0.9), 5.0, true)
		ci.draw_arc(xy, cv.note_r * 1.75, 0.0, TAU, 32, hero, 2.5, true)
