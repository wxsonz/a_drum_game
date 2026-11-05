class_name MakerUses
extends RefCounted
## How the uses of blueprints show on the canvas. Static, drawing for the canvas (it reads the
## canvas's metrics, nothing is kept):
##   bands()  in a row's body, under its notes: a tinted band from the use's first note to its last
##            (each blueprint its own tint, MakerLook.tint, the shelf entry's too); while that blueprint
##            is edited in place, also its edit zone (a click there changes it)
##   paint()  on the canvas's layer, over the rows: the name tape at a use's start; in each next row a
##            use carries on into, a speech bubble "... name"; the selected uses; the banner of an
##            edit in place

const TAPE_H := 15.0
const BUBBLE_H := 19.0

static var _bubble_box: StyleBoxFlat


# ---------- in a row's body ----------

static func bands(ci: CanvasItem, cv: MakerCanvas, r: int, q0: float, px: float, w: float, lane_top: float, bot: float) -> void:
	if r >= cv.row_uses.size():
		return
	var g := cv.grid
	var mg := MakerCanvas.MARGIN
	var span := g.row_span(r)
	var top := lane_top + 3.0
	var h := bot - lane_top - 6.0
	for u in cv.row_uses[r]:
		var c := cv.use_cols(u, r)
		if c.is_empty():
			continue
		var edited: bool = cv.editing != "" and u.name == cv.editing
		var dim: bool = cv.editing != "" and not edited
		var tint := MakerLook.tint(u.pi)
		var xa := clampf(float(c[0]) * px, -mg + 3.0, w + 4.0)
		var xb := clampf(float(c[1]) * px, -mg + 3.0, w + 4.0)
		var k := 0.3 if dim else 1.0
		if edited:  # where a click changes it: on to the end of the bar its last note is in
			var xz := clampf((g.bar_q[u.zone.x] - q0) * px, 0.0, w)
			if g.q_of_pos(u.z) - q0 <= span + 1e-9 and xz > xb:
				ci.draw_rect(Rect2(xb, top, xz - xb, h), Color(tint, 0.09))
				ci.draw_dashed_line(Vector2(xb, top), Vector2(xz, top), Color(tint, 0.7), 1.5, 5.0)
				ci.draw_dashed_line(Vector2(xb, top + h), Vector2(xz, top + h), Color(tint, 0.7), 1.5, 5.0)
				ci.draw_dashed_line(Vector2(xz, top), Vector2(xz, top + h), Color(tint, 0.7), 1.5, 5.0)
		ci.draw_rect(Rect2(xa, top, xb - xa, h), Color(tint, (0.3 if edited else 0.2) * k))
		ci.draw_line(Vector2(xa, top), Vector2(xb, top), Color(tint, 0.8 * k), 2.0)
		ci.draw_line(Vector2(xa, top + h), Vector2(xb, top + h), Color(tint, 0.8 * k), 2.0)
		if g.q_of_pos(u.at) - q0 >= -1e-9:  # it starts here
			ci.draw_rect(Rect2(xa, top, 3.0, h), Color(tint, k))
		if g.q_of_pos(u.z) - q0 <= span + 1e-9:  # and ends here
			ci.draw_rect(Rect2(xb - 3.0, top, 3.0, h), Color(tint, k))


# ---------- on the canvas's layer ----------

## in the canvas's coordinates (the caller has set the layer's transform)
static func paint(ci: CanvasItem, cv: MakerCanvas) -> void:
	cv.tapes.clear()
	if cv.grid == null:
		return
	var g := cv.grid
	var first := maxi(floori(cv.scroll) - 1, 0)
	var last := mini(floori(cv.scroll) + cv.view_rows + 2, g.nrows - 1)
	for u in cv.uses:
		var ra := g.row_of_bar(u.at.x)
		var rb := g.row_of_bar(u.z.x)
		if rb < first or ra > last:
			continue
		var dim: bool = cv.editing != "" and u.name != cv.editing
		for r in range(maxi(ra, first), mini(rb, last) + 1):
			if r == ra:
				_tape(ci, cv, u, r, dim)
			else:
				_bubble(ci, cv, u, r, dim)
	_selected(ci, cv, first, last)
	if cv.editing != "":
		_banner(ci, cv)


## the name tape at a use's start, on the lane's upper edge, left where a note's width puts the band's edge
static func _tape(ci: CanvasItem, cv: MakerCanvas, u: Dictionary, r: int, dim: bool) -> void:
	var tint := MakerLook.tint(u.pi)
	var x := cv.col_x(cv.grid.col_of_pos(u.at, r)) - cv.note_r - 5.0
	var y := cv._row_y(float(r)) + cv.ruler_h + 5.0
	var label := UI.fit(str(u.name).to_upper(), 150.0, 10, UI.CAPS)
	var w := UI.tw(label, 10, UI.CAPS) + 16.0
	if x + w < cv.gutter - 4.0 or x > cv.size.x:
		return
	var rect := Rect2(x, y, w, TAPE_H)
	var k := 0.35 if dim else 1.0
	var pts := UI.slab_pts(rect.position.x, rect.position.y, rect.end.x, rect.end.y, 5.0)
	UI.fill(ci, UI.moved(pts, Vector2(2.0, 2.0)), Color(0, 0, 0, 0.45 * k))
	UI.fill(ci, pts, Color(tint, k))
	UI.text(ci, label, Vector2(rect.position.x + 9.0, rect.position.y + 11.5), 10, Color(Palette.PRINT_INK, k), UI.CAPS)
	cv.tapes.append({"rect": rect, "use": u})


## in a row a use carries on into: a speech bubble "... name" at the row's start, its tail down at
## the notes, so it reads as the same use going on
static func _bubble(ci: CanvasItem, cv: MakerCanvas, u: Dictionary, r: int, dim: bool) -> void:
	var tint := MakerLook.tint(u.pi)
	var label := "…  " + UI.fit(str(u.name), 150.0, 11, UI.BOLD)
	var w := UI.tw(label, 11, UI.BOLD) + 30.0
	var x := maxf(cv.col_x(0.0), cv.gutter + 2.0) + 4.0
	var y := cv._row_y(float(r)) + cv.ruler_h + 3.0
	if x > cv.size.x:
		return
	if _bubble_box == null:
		_bubble_box = StyleBoxFlat.new()
		_bubble_box.set_corner_radius_all(10)
		_bubble_box.set_border_width_all(2)
		_bubble_box.anti_aliasing = true
	var k := 0.4 if dim else 1.0
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var tip := Vector2(x + 6.0, y + BUBBLE_H + 11.0)  # the tail points down and back at where it carries on
	var a := Vector2(x + 10.0, y + BUBBLE_H - 1.0)
	var b := Vector2(x + 24.0, y + BUBBLE_H - 1.0)
	ci.draw_colored_polygon(PackedVector2Array([a + Vector2(-2.0, 1.0), b + Vector2(2.0, 1.0), tip + Vector2(-1.0, 2.0)]), Color(ink, k))
	_bubble_box.bg_color = Color(paper, k)
	_bubble_box.border_color = Color(ink, k)
	ci.draw_style_box(_bubble_box, Rect2(x, y, w, BUBBLE_H))
	ci.draw_colored_polygon(PackedVector2Array([a, b, tip + Vector2(0.0, -1.0)]), Color(paper, k))
	ci.draw_circle(Vector2(x + 10.0, y + BUBBLE_H * 0.5), 3.5, Color(tint, k), true, -1.0, true)
	UI.text(ci, label, Vector2(x + 19.0, y + 13.5), 11, Color(ink, k), UI.BOLD)


## the selected uses: a hero outline round each band
static func _selected(ci: CanvasItem, cv: MakerCanvas, first: int, last: int) -> void:
	if cv.use_sel.is_empty():
		return
	var g := cv.grid
	for u in cv.uses:
		if u.name != cv.use_sel.name or not u.at in cv.use_sel.ats:
			continue
		for r in range(maxi(g.row_of_bar(u.at.x), first), mini(g.row_of_bar(u.z.x), last) + 1):
			var c := cv.use_cols(u, r)
			if c.is_empty():
				continue
			var top := cv._row_y(float(r)) + cv.ruler_h + 1.0
			var rect := Rect2(cv.col_x(float(c[0])), top, cv.col_x(float(c[1])) - cv.col_x(float(c[0])), cv.rh - cv.ruler_h - 2.0)
			ci.draw_rect(rect, Color(Palette.PRINT_INK, 0.9), false, 5.0)
			ci.draw_rect(rect, cv.hero, false, 2.5)


## where the banner sits: the right end of the top row, so the start of a chart stays in view
static func banner_rect(cv: MakerCanvas) -> Rect2:
	var w := minf(500.0, cv.size.x - cv.gutter - 40.0)
	return Rect2(cv.size.x - w - 24.0, 4.0, w, 46.0)


## the banner of an edit in place: which blueprint, how to finish, and that the other uses follow
static func _banner(ci: CanvasItem, cv: MakerCanvas) -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var n := 0
	var tint := cv.hero
	for u in cv.uses:
		if u.name == cv.editing:
			n += 1
			tint = MakerLook.tint(u.pi)
	var r := banner_rect(cv)
	var w := r.size.x
	UI.fill(ci, UI.moved(UI.cut_panel_pts(r), Vector2(5.0, 5.0)), Color(0, 0, 0, 0.5))
	UI.fill(ci, UI.cut_panel_pts(r), Color(ink, 0.97))
	UI.outline(ci, UI.cut_panel_pts(r), tint, 2.0)
	UI.text(ci, "EDITING BLUEPRINT", r.position + Vector2(16.0, 17.0), 10, Palette.PRINT_GREY, UI.CAPS)
	UI.cut_text(ci, cv.editing, r.position.x + 148.0, r.position.y + 18.0, w - 170.0, 16, tint, UI.BOLD)
	var how := "%d USE%s CHANGE%s AS YOU EDIT  ·  ESC OR ENTER WHEN DONE" % [n, "" if n == 1 else "S", "S" if n == 1 else ""]
	UI.text(ci, how, r.position + Vector2(16.0, 36.0), 10, paper, UI.CAPS)
