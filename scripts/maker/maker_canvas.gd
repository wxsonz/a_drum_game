class_name MakerCanvas
extends Control
## The rows of the chart, stacked down the screen, scrolled by the wheel. A few MakerRow controls
## are reused as rows scroll past (retained: a row is drawn again only when its data changes); the
## playhead, the cursor and the tap card are painted every frame on one MakerLayer over them.
##
## Mouse: the cursor follows the mouse and shows the snapped position under it; the wheel scrolls
## rows, Ctrl+wheel steps the snap; a click on a row's ruler band seeks there. Placing notes with
## a click is the brush's job (the next card). Everything else (keys, playing) is the screen's.

signal seek(t: float)  ## a click on a ruler band: audio seconds of the snapped position
signal snap_step(dir: int)  ## Ctrl+wheel: +1 finer, -1 coarser

const VIEW_ROW_H := 112.0  ## about how tall a row wants to be, px

var grid: MakerGrid
var snap := 4
var hero := Color.WHITE
var scroll := 0.0  ## the row at the top, a float
var scroll_target := 0.0
var hot_row := 0  ## the row the playhead is in
var playhead_t := 0.0
var cur_row := -1  ## the row under the mouse (-1: none) and the snapped place in it
var cur_frac := 0.0
var cur_pos := TkcPos.NONE
var card: Dictionary = {}  ## the tap card to show: {count, bpm, text}, empty for none
var row_notes: Array = []  ## [row] -> the notes drawn in it (a roll in every row it touches)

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
var _rows: Array[MakerRow] = []
var _rev := -1
var _snap_shown := -1


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	layer = MakerLayer.new()
	layer.painter = _paint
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
	grid_w = size.x - gutter - pad_r - lean - 8.0
	var want := view_rows + 2
	while _rows.size() < want:
		var row := MakerRow.new()
		row.cv = self
		row.size = Vector2(size.x, row_h)
		_rows.append(row)
		add_child(row)
		move_child(layer, -1)
	while _rows.size() > want:
		_rows.pop_back().queue_free()
	for row in _rows:
		row.size = Vector2(size.x, row_h)
	refresh(true)


## after any change that rows draw from (the chart moved, the snap, a colour): bring the row
## data up to date and redraw the rows on screen. `force`: even if the chart has not moved.
func refresh(force := false) -> void:
	if grid == null:
		return
	var moved := grid.sync()
	if force or moved or grid.doc.revision != _rev:
		_rev = grid.doc.revision
		_gather_notes()
		scroll_target = clampf(scroll_target, 0.0, _max_scroll())
	_snap_shown = snap
	for row in _rows:
		row.queue_redraw()
	_place()
	layer.queue_redraw()


## each row's notes: the chart's notes (patterns expanded) in every row they touch
func _gather_notes() -> void:
	row_notes.clear()
	for i in grid.nrows:
		row_notes.append([])
	for n in grid.doc.expanded():
		var a := MakerGrid.row_of_bar(n.pos.x)
		var b := MakerGrid.row_of_bar(n.end.x) if n.kind >= TkcCheck.KIND_ROLL else a
		for r in range(a, mini(b, grid.nrows - 1) + 1):
			row_notes[r].append(n)


func set_snap(n: int) -> void:
	if n != snap:
		snap = n
		for row in _rows:
			row.queue_redraw()
		_update_cursor(get_local_mouse_position())
		layer.queue_redraw()


func set_hero(c: Color) -> void:
	hero = c
	for row in _rows:
		row.queue_redraw()
	layer.queue_redraw()


## rows at their places for the current scroll; a row shows the number it is at
func _place() -> void:
	var first := floori(scroll)
	for i in _rows.size():
		var row := _rows[i]
		var r := first + i
		row.visible = r >= 0 and r < grid.nrows
		row.position = Vector2(0.0, (float(r) - scroll) * row_h)
		row.show_row(r if row.visible else -1)


## Once per frame: the scroll eases to its target. True while it is still moving.
func step(delta: float) -> bool:
	if grid == null or is_equal_approx(scroll, scroll_target):
		return false
	scroll = lerpf(scroll, scroll_target, 1.0 - exp(-delta * 16.0))
	if absf(scroll - scroll_target) < 0.002:
		scroll = scroll_target
	_place()
	_update_cursor(get_local_mouse_position())
	layer.queue_redraw()
	return true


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
	return mini(cur_pos.x, MakerGrid.row_first_bar(cur_row) + MakerGrid.ROW_BARS - 1)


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


# ---------- the mouse ----------

func _gui_input(event: InputEvent) -> void:
	if grid == null:
		return
	if event is InputEventMouseMotion:
		_update_cursor(event.position)
		layer.queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
				if event.ctrl_pressed:
					snap_step.emit(1 if up else -1)
				else:
					scroll_to_row(scroll_target + (-1.0 if up else 1.0))
				accept_event()
			MOUSE_BUTTON_LEFT:
				_update_cursor(event.position)
				if cur_row >= 0 and _in_ruler(event.position):
					seek.emit(grid.doc.time_of(cur_pos))
					accept_event()


func _in_ruler(p: Vector2) -> bool:
	var y := p.y - (float(floori(scroll + p.y / row_h)) - scroll) * row_h - row_gap * 0.5
	return y >= 0.0 and y <= ruler_h


## which row and snapped place the mouse is at (none over a gutter, a gap or the wall)
func _update_cursor(p: Vector2) -> void:
	cur_row = -1
	if grid == null or not Rect2(Vector2.ZERO, size).has_point(p) or p.x < gutter - 4.0:
		return
	var r := floori(scroll + p.y / row_h)
	if r < 0 or r >= grid.nrows:
		return
	var f := (p.x - gutter) / grid_w
	if f < -0.01 or f > 1.02:
		return
	cur_row = r
	cur_pos = grid.snap_at(r, f, snap)
	cur_frac = clampf(grid.frac_of_q(grid.q_of_pos(cur_pos), r), 0.0, 1.0)


# ---------- the moving parts ----------

func _row_y(r: float) -> float:
	return (r - scroll) * row_h + row_gap * 0.5


func _paint(ci: Control) -> void:
	if grid == null:
		return
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	# the cursor: a thin line down the lane with the position beside it
	if cur_row >= 0:
		var y := _row_y(float(cur_row))
		var x := gutter + cur_frac * grid_w
		ci.draw_line(Vector2(x, y), Vector2(x, y + rh), Color(hero, 0.9), 2.0)
		var label := "%s  %.3f s" % [TkcPos.text(cur_pos), grid.doc.time_of(cur_pos)]
		var lw := UI.tw(label, UI.LABEL, UI.CAPS) + 14.0
		var lx := x + 6.0 if x + 6.0 + lw < size.x - 4.0 else x - 6.0 - lw
		ci.draw_rect(Rect2(lx, y + 2.0, lw, 18.0), Color(ink, 0.92))
		UI.text(ci, label, Vector2(lx + 7.0, y + 15.0), UI.LABEL, paper, UI.CAPS)
	# the playhead: the hero, a bold line down the row it is in with a flag on top
	var at := grid.locate(playhead_t)
	var py := _row_y(at.x)
	if py > -row_h and py < size.y:
		var px := gutter + at.y * grid_w
		ci.draw_rect(Rect2(px - 1.5, py, 3.0, rh), hero)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(px - 7.0, py), Vector2(px + 7.0, py), Vector2(px, py + 10.0)]), hero)
	# the tap tempo card
	if not card.is_empty():
		var lines: Array = card.lines
		var cw := 250.0
		var chh := 24.0 + lines.size() * 20.0
		var cr := Rect2(size.x - cw - 18.0, 14.0, cw, chh)
		UI.fill(ci, UI.cut_panel_pts(cr), Color(ink, 0.95))
		UI.outline(ci, UI.cut_panel_pts(cr), Color(hero, 0.9), 1.5)
		var yy := cr.position.y + 26.0
		for i in lines.size():
			UI.text(ci, lines[i], Vector2(cr.position.x + 16.0, yy), 20 if i == 0 else UI.SMALL, paper if i == 0 else Palette.PRINT_GREY, UI.NUM if i == 0 else UI.REG)
			yy += 26.0 if i == 0 else 20.0
