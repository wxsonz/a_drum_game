class_name MakerCanvas
extends Control
## The rows of the chart, stacked down the screen, scrolled by the wheel. A few MakerRow (the left
## end of a row) and MakerBody (the rest of it) controls are reused as rows scroll past (retained: a
## row is drawn again only when its data changes); the playhead, the cursor, the brush's ghost and the
## tap card are painted every frame on one MakerLayer over them.
##
## Zoom: every row is stretched along the time axis at once (ZOOMS, 1x .. 8x of what fits the
## screen), so rows get wider than the screen and all pan sideways together by one offset `pan_q`
## (quarter notes from each row's first bar): bar columns stay lined up from row to row. Notes keep
## their size. Panning moves the bodies under a clip, it redraws nothing; zooming redraws each row
## once. The zoom keeps the column under the mouse where it was.
##
## Mouse: the cursor follows the mouse and shows the snapped position under it. The wheel scrolls
## rows, Shift+wheel pans, Ctrl+wheel steps the snap, Alt+wheel the zoom. A click on a row's ruler
## band seeks there, a drag on it pans. In the rows:
##   brush tool    left click places the brush (Shift: every note big); Shift+drag selects a range
##   roll / balloon  left drag from the start to the end of it (Shift: a big roll)
##   right click   deletes the note, roll or balloon under the cursor (a click cancels a drag)
## The canvas only says what was done (the signals); the screen turns it into a command on the
## chart. Everything else (keys, playing) is the screen's.

signal seek(t: float)  ## a click on a ruler band: audio seconds of the snapped position
signal snap_step(dir: int)  ## Ctrl+wheel: +1 finer, -1 coarser
signal zoom_step(dir: int, anchor_x: float)  ## Alt+wheel: +1 closer, -1 further, about this x
signal place(pos: Vector4i, big: bool)  ## a click with the brush: where, and Shift was held
signal span_done(tool: String, a: Vector4i, b: Vector4i, shift: bool)  ## a roll or balloon dragged
signal erase(note: Dictionary)  ## a right click on a note
signal selected(a: Vector4i, b: Vector4i)  ## a range dragged with Shift

const VIEW_ROW_H := 112.0  ## about how tall a row wants to be, px
const ZOOMS := [1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 8.0]  ## the time axis stretched this many times
const MARGIN := 16.0  ## px of paper left of each row's first bar, so a note on the downbeat is whole
const DRAG_PX := 5.0  ## a Shift+press that moves further than this is a selection, not a click

var grid: MakerGrid
var snap := 4
var hero := Color.WHITE
var scroll := 0.0  ## the row at the top, a float
var scroll_target := 0.0
var hot_row := 0  ## the row the playhead is in
var playhead_t := 0.0
var cur_row := -1  ## the row under the mouse (-1: none) and the snapped place in it
var cur_col := 0.0  ## ... as quarter notes from the row's first bar
var cur_pos := TkcPos.NONE
var card: Dictionary = {}  ## the tap card to show: {count, bpm, text}, empty for none
var row_notes: Array = []  ## [row] -> the notes drawn in it (a roll in every row it touches)

var tool := "brush"  ## "brush", "roll" or "balloon": what a left press does
var brush: MakerBrush  ## the screen's brush, for the ghost
var hand: MakerHand  ## the screen's hand, for what is in the way and the selection
var shift := false  ## Shift is held (the ghost shows every note big)
var ghost_on := true  ## the screen turns the ghost off while something else (the radial) has the mouse
var drag: Dictionary = {}  ## the drag in hand: {kind: "hold" | "span" | "select" | "ruler", a, b, px}
var zoom_i := 0
var zoom := 1.0
var px_q := 29.0  ## px per quarter note, the same for every row
var pan_q := 0.0  ## the column at the left edge, quarter notes from a row's first bar
var pan_target := 0.0

# the metrics every row reads
var view_rows := 5
var row_h := 112.0
var row_gap := 10.0
var rh := 102.0  ## a row's paper
var ruler_h := 22.0
var gutter := 112.0
var grid_w := 800.0
var pad_r := 16.0
var note_r := 13.0

var layer: MakerLayer
var view: Control  ## clips the rows' bodies at the gutter
var _rows: Array[MakerRow] = []
var _bodies: Array[MakerBody] = []
var _rev := -1
var _snap_shown := -1


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK  # a click here takes the keyboard from a field being typed in
	view = Control.new()
	view.clip_contents = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	layer = MakerLayer.new()
	layer.painter = _paint
	layer.clip_contents = true  # it paints in the canvas's coordinates but shows nothing over the gutters
	add_child(layer)


func _ready() -> void:
	resized.connect(relayout)
	mouse_exited.connect(func():
		cur_row = -1
		layer.queue_redraw())


## the chart and its tables
func setup(g: MakerGrid) -> void:
	grid = g
	_rev = -1
	scroll = 0.0
	scroll_target = 0.0
	hot_row = 0
	cur_row = -1
	drag = {}
	pan_q = 0.0
	pan_target = 0.0
	relayout()


## metrics from the size, and as many rows as the screen holds
func relayout() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	view_rows = maxi(3, int(round(size.y / VIEW_ROW_H)))
	row_h = size.y / float(view_rows)
	row_gap = 10.0
	rh = row_h - row_gap
	ruler_h = 22.0
	note_r = clampf((rh - ruler_h) * 0.125, 8.0, 14.0)
	var lean := UI.SLANT * rh
	grid_w = size.x - gutter - MARGIN - pad_r - lean - 8.0
	view.position = Vector2(gutter, 0.0)
	view.size = Vector2(maxf(size.x - gutter, 1.0), size.y)
	layer.position = view.position
	layer.size = view.size
	var need := view_rows + 2
	while _rows.size() < need:
		var row := MakerRow.new()
		row.cv = self
		row.size = Vector2(gutter + lean + 6.0, row_h)
		_rows.append(row)
		add_child(row)
		var body := MakerBody.new()
		body.cv = self
		_bodies.append(body)
		view.add_child(body)
		move_child(layer, -1)
	while _rows.size() > need:
		_rows.pop_back().queue_free()
		_bodies.pop_back().queue_free()
	for row in _rows:
		row.size = Vector2(gutter + lean + 6.0, row_h)
	refresh(true)


## the scale: one screen is `fit_q` quarter notes at zoom 1, and `zoom` times fewer at zoom
func _set_scale() -> void:
	if grid == null:
		return
	px_q = grid_w / grid.fit_q * zoom
	pan_q = clampf(pan_q, 0.0, _max_pan())
	pan_target = clampf(pan_target, 0.0, _max_pan())


## quarter notes the rows show at a time
func view_q() -> float:
	return grid_w / px_q


func _max_pan() -> float:
	return maxf(0.0, grid.fit_q - view_q())


func zoom_text() -> String:
	return ("%dx" % int(zoom)) if is_equal_approx(zoom, floorf(zoom)) else ("%sx" % str(zoom))


## The zoom (an index of ZOOMS), keeping the column under screen x `anchor_x` where it is.
## True when it changed.
func set_zoom(i: int, anchor_x := -1.0) -> bool:
	i = clampi(i, 0, ZOOMS.size() - 1)
	if i == zoom_i or grid == null:
		return false
	var o := gutter + MARGIN
	var ax := clampf(anchor_x if anchor_x >= o else o + grid_w * 0.5, o, o + grid_w)
	var u := pan_q + (ax - o) / px_q
	zoom_i = i
	zoom = ZOOMS[i]
	px_q = grid_w / grid.fit_q * zoom
	pan_q = clampf(u - (ax - o) / px_q, 0.0, _max_pan())
	pan_target = pan_q
	for b in _bodies:
		b.queue_redraw()
	_place()
	_update_cursor(get_local_mouse_position())
	layer.queue_redraw()
	return true


## the rows' left edge goes to column `v` (eased unless `instant`)
func set_pan(v: float, instant := false) -> void:
	if grid == null:
		return
	pan_target = clampf(v, 0.0, _max_pan())
	if instant:
		pan_q = pan_target
		_apply_pan()


func pan_by(dq: float) -> void:
	set_pan(pan_target + dq)


func _apply_pan() -> void:
	for b in _bodies:
		b.position.x = MARGIN - pan_q * px_q
	_update_cursor(get_local_mouse_position())
	layer.queue_redraw()


## pan so a column is on screen (with a margin), it lands a third in from the left when it must
func reveal_col(col: float) -> void:
	if grid == null or zoom_i == 0:
		return
	var m := view_q() * 0.1
	if col < pan_target + m or col > pan_target + view_q() - m:
		set_pan(col - view_q() * 0.3)


func reveal_pos(p: Vector4i) -> void:
	if grid != null:
		reveal_col(grid.col_of_pos(p, grid.row_of_bar(p.x)))


## after any change that rows draw from (the chart moved, the snap, a colour): bring the row
## data up to date and redraw the rows on screen. `force`: even if the chart has not moved.
func refresh(force := false) -> void:
	if grid == null:
		return
	var moved := grid.sync()
	if force or moved or grid.doc.revision != _rev:
		_rev = grid.doc.revision
		_gather_notes()
		_set_scale()
		scroll_target = clampf(scroll_target, 0.0, _max_scroll())
	_snap_shown = snap
	for row in _rows:
		row.queue_redraw()
	for b in _bodies:
		b.queue_redraw()
	_place()
	layer.queue_redraw()


## each row's notes: the chart's notes (patterns expanded) in every row they touch
func _gather_notes() -> void:
	row_notes.clear()
	for i in grid.nrows:
		row_notes.append([])
	for n in grid.doc.expanded():
		var a := grid.row_of_bar(n.pos.x)
		var b := grid.row_of_bar(n.end.x) if n.kind >= TkcCheck.KIND_ROLL else a
		for r in range(a, mini(b, grid.nrows - 1) + 1):
			row_notes[r].append(n)


func set_snap(n: int) -> void:
	if n != snap:
		snap = n
		for b in _bodies:
			b.queue_redraw()
		_update_cursor(get_local_mouse_position())
		layer.queue_redraw()


func set_hero(c: Color) -> void:
	hero = c
	for row in _rows:
		row.queue_redraw()
	for b in _bodies:
		b.queue_redraw()
	layer.queue_redraw()


## rows at their places for the current scroll; a row shows the number it is at
func _place() -> void:
	var first := floori(scroll)
	for i in _rows.size():
		var row := _rows[i]
		var body := _bodies[i]
		var r := first + i
		row.visible = r >= 0 and r < grid.nrows
		body.visible = row.visible
		var y := (float(r) - scroll) * row_h
		row.position = Vector2(0.0, y)
		row.show_row(r if row.visible else -1)
		if row.visible:
			var lean := UI.SLANT * rh
			body.size = Vector2(grid.row_span(r) * px_q + pad_r + lean + 4.0, row_h)
		body.position = Vector2(MARGIN - pan_q * px_q, y)
		body.show_row(r if row.visible else -1)


## Once per frame: the scroll and the pan ease to their targets. True while one is still moving.
func step(delta: float) -> bool:
	if grid == null:
		return false
	var moving := false
	if not is_equal_approx(scroll, scroll_target):
		scroll = lerpf(scroll, scroll_target, 1.0 - exp(-delta * 16.0))
		if absf(scroll - scroll_target) < 0.002:
			scroll = scroll_target
		_place()
		moving = true
	if not is_equal_approx(pan_q, pan_target):
		pan_q = lerpf(pan_q, pan_target, 1.0 - exp(-delta * 16.0))
		if absf(pan_q - pan_target) * px_q < 0.3:
			pan_q = pan_target
		_apply_pan()
		moving = true
	if moving:
		_update_cursor(get_local_mouse_position())
		layer.queue_redraw()
	return moving


## the last row may sit at the second place from the top, no further: not a screen of wall
func _max_scroll() -> float:
	return maxf(0.0, float(grid.nrows - view_rows + 1))


## put a row at the top (clamped to the chart)
func scroll_to_row(r: float, instant := false) -> void:
	if grid == null:
		return
	scroll_target = clampf(r, 0.0, _max_scroll())
	if instant:
		scroll = scroll_target
		_place()
		layer.queue_redraw()


## the bar under the mouse, -1 when it is not over a row's paper
func hover_bar() -> int:
	if cur_row < 0:
		return -1
	return mini(cur_pos.x, grid.row_last_bar(cur_row))


## the playhead moved: it is drawn over the rows, and the row it is in is marked
func set_playhead(t: float) -> void:
	playhead_t = t
	if grid == null:
		return
	var r := int(grid.locate(t).x)
	if r != hot_row:
		hot_row = r
		for row in _rows:
			row.queue_redraw()
	layer.queue_redraw()


# ---------- where things are on the screen ----------

func _row_y(r: float) -> float:
	return (r - scroll) * row_h + row_gap * 0.5


## the y of the middle of a row's lane (where notes sit)
func row_cy(r: int) -> float:
	return _row_y(float(r)) + ruler_h + (rh - ruler_h) * 0.5


## the x of a column (quarter notes from a row's first bar) at the current zoom and pan
func col_x(col: float) -> float:
	return gutter + MARGIN + (col - pan_q) * px_q


## where a position is drawn (x, the y of its row's middle); NAN when it is not on screen
func xy_of(p: Vector4i) -> Vector2:
	var r := grid.row_of_bar(p.x)
	var y := row_cy(r)
	if y < -row_h or y > size.y + row_h:
		return Vector2(NAN, NAN)
	var x := col_x(grid.col_of_pos(p, r))
	if x < gutter - 40.0 or x > size.x + 40.0:
		return Vector2(NAN, NAN)
	return Vector2(x, y)


## the written or pattern note under a point (a hit within a few pixels, a roll or balloon
## anywhere along it), or null
func note_at_point(p: Vector2) -> Variant:
	_update_cursor(p)
	if cur_row < 0 or cur_row >= row_notes.size():
		return null
	var q0 := grid.row_q0(cur_row)
	var span := grid.row_span(cur_row)
	var tol := maxf(note_r * 1.5, 6.0)
	var best = null
	var best_d := INF
	for n in row_notes[cur_row]:
		var qs: float = grid.q_of_pos(n.pos)
		var x := col_x(qs - q0)
		var d := INF
		if n.kind >= TkcCheck.KIND_ROLL:
			var qt: float = grid.q_of_pos(n.end)
			var xa := col_x(maxf(qs, q0) - q0)
			var xb := col_x(minf(qt, q0 + span) - q0)
			if p.x >= xa - 3.0 and p.x <= xb + 3.0:
				d = 0.0 if p.x >= xa and p.x <= xb else 3.0
		elif qs >= q0 - 1e-9 and qs < q0 + span - 1e-9:
			d = absf(p.x - x)
			if d > tol:
				d = INF
		if d < best_d:
			best_d = d
			best = n
	return best


# ---------- the mouse ----------

func _gui_input(event: InputEvent) -> void:
	if grid == null:
		return
	if event is InputEventMouseMotion:
		shift = event.shift_pressed
		_update_cursor(event.position)
		_drag_to(event.position)
		layer.queue_redraw()
	elif event is InputEventMouseButton:
		shift = event.shift_pressed
		if event.pressed:
			_press(event)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_release(event)


func _press(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
			if event.alt_pressed:
				zoom_step.emit(1 if up else -1, event.position.x)
			elif event.ctrl_pressed:
				snap_step.emit(1 if up else -1)
			elif event.shift_pressed:
				pan_by(view_q() * (-0.2 if up else 0.2))
			else:
				scroll_to_row(scroll_target + (-1.0 if up else 1.0))
			accept_event()
		MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:  # a sideways wheel pans too
			pan_by(view_q() * (-0.2 if event.button_index == MOUSE_BUTTON_WHEEL_LEFT else 0.2))
			accept_event()
		MOUSE_BUTTON_LEFT:
			_update_cursor(event.position)
			if cur_row < 0:
				return
			accept_event()
			if _in_ruler(event.position):  # a click seeks (when it is let go), a drag pans
				drag = {"kind": "ruler", "px": event.position, "pan0": pan_q, "t": grid.doc.time_of(cur_pos), "moved": false}
			elif tool != "brush":
				drag = {"kind": "span", "a": cur_pos, "b": cur_pos, "px": event.position}
			elif event.shift_pressed:
				drag = {"kind": "hold", "a": cur_pos, "b": cur_pos, "px": event.position}
			else:
				place.emit(cur_pos, false)
			layer.queue_redraw()
		MOUSE_BUTTON_RIGHT:
			accept_event()
			if not drag.is_empty():
				cancel_drag()
				return
			var n = note_at_point(event.position)
			if n != null:
				erase.emit(n)


func _release(event: InputEventMouseButton) -> void:
	if drag.is_empty():
		return
	var d := drag
	drag = {}
	match d.kind:
		"hold":
			place.emit(d.a, true)
		"select":
			selected.emit(d.a, d.b)
		"span":
			span_done.emit(tool, d.a, d.b, event.shift_pressed)
		"ruler":
			if not d.moved:
				seek.emit(d.t)
	layer.queue_redraw()


func _drag_to(p: Vector2) -> void:
	if drag.is_empty():
		return
	if drag.kind == "ruler":
		if drag.moved or p.distance_to(drag.px) > DRAG_PX:
			drag.moved = true
			pan_target = clampf(drag.pan0 - (p.x - drag.px.x) / px_q, 0.0, _max_pan())
			pan_q = pan_target
			_apply_pan()
		return
	if drag.kind == "hold" and p.distance_to(drag.px) > DRAG_PX:
		drag.kind = "select"
	if drag.kind != "hold" and cur_row >= 0:
		drag.b = cur_pos


func cancel_drag() -> void:
	if not drag.is_empty():
		drag = {}
		layer.queue_redraw()


func set_shift(on: bool) -> void:
	if on != shift:
		shift = on
		layer.queue_redraw()


func _in_ruler(p: Vector2) -> bool:
	var y := p.y - (float(floori(scroll + p.y / row_h)) - scroll) * row_h - row_gap * 0.5
	return y >= 0.0 and y <= ruler_h


## which row and snapped place the mouse is at (none over a gutter, a gap, the wall, or past the end
## of a short row)
func _update_cursor(p: Vector2) -> void:
	cur_row = -1
	if grid == null or not Rect2(Vector2.ZERO, size).has_point(p) or p.x < gutter:
		return
	var r := floori(scroll + p.y / row_h)
	if r < 0 or r >= grid.nrows:
		return
	var col := pan_q + (p.x - gutter - MARGIN) / px_q
	if col < -0.15 or col > grid.row_span(r) + 0.15:
		return
	cur_row = r
	cur_pos = grid.snap_at(r, col, snap)
	cur_col = clampf(grid.col_of_pos(cur_pos, r), 0.0, grid.row_span(r))


# ---------- the moving parts ----------

func _paint(ci: Control) -> void:
	if grid == null:
		return
	ci.draw_set_transform(Vector2(-gutter, 0.0))  # the layer starts at the gutter's edge; draw in the canvas's coordinates
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	# the selection and the brush's ghost, under the cursor
	MakerGhost.paint(ci, self)
	# the cursor: a thin line down the row with the position beside it
	if cur_row >= 0 and ghost_on:
		var y := _row_y(float(cur_row))
		var x := col_x(cur_col)
		ci.draw_line(Vector2(x, y), Vector2(x, y + rh), Color(hero, 0.9), 2.0)
		var label := MakerGhost.label(self)
		var lw := UI.tw(label, UI.LABEL, UI.CAPS) + 14.0
		var lx := x + 6.0 if x + 6.0 + lw < size.x - 4.0 else x - 6.0 - lw
		ci.draw_rect(Rect2(lx, y + 2.0, lw, 18.0), Color(ink, 0.92))
		UI.text(ci, label, Vector2(lx + 7.0, y + 15.0), UI.LABEL, paper, UI.CAPS)
	# the playhead: the hero, a bold line down the row it is in with a flag on top
	var at := grid.locate(playhead_t)
	var py := _row_y(at.x)
	var px := col_x(at.y)
	if py > -row_h and py < size.y and px > gutter - 8.0 and px < size.x + 8.0:
		ci.draw_rect(Rect2(px - 1.5, py, 3.0, rh), hero)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(px - 7.0, py), Vector2(px + 7.0, py), Vector2(px, py + 10.0)]), hero)
	# the tap tempo card
	if not card.is_empty():
		var lines_t: Array = card.lines
		var cw := 250.0
		var chh := 24.0 + lines_t.size() * 20.0
		var cr := Rect2(size.x - cw - 18.0, 14.0, cw, chh)
		UI.fill(ci, UI.cut_panel_pts(cr), Color(ink, 0.95))
		UI.outline(ci, UI.cut_panel_pts(cr), Color(hero, 0.9), 1.5)
		var yy := cr.position.y + 26.0
		for i in lines_t.size():
			UI.text(ci, lines_t[i], Vector2(cr.position.x + 16.0, yy), 20 if i == 0 else UI.SMALL, paper if i == 0 else Palette.PRINT_GREY, UI.NUM if i == 0 else UI.REG)
			yy += 26.0 if i == 0 else 20.0
