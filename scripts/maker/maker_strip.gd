class_name MakerStrip
extends Control
## The bottom strip: the whole song in one band. How dense the notes are along it, where each row
## begins, the rows on screen as a window, and the playhead; a click seeks there. Retained: the
## band is drawn when the chart changes, the window and the playhead are on a MakerLayer.

signal seek(t: float)

const H := 46.0
const PAD := 14.0

var grid: MakerGrid
var hero := Color.WHITE
var view_first := 0.0  ## the rows on screen: the first (a float) and how many
var view_rows := 5.0
var playhead_t := 0.0
var layer: MakerLayer
var _counts := PackedInt32Array()  ## notes starting in each bar
var _rev := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	layer = MakerLayer.new()
	layer.painter = _paint
	add_child(layer)


func _ready() -> void:
	resized.connect(func():
		layer.size = size
		queue_redraw())
	layer.size = size


func setup(g: MakerGrid) -> void:
	grid = g
	_rev = -1
	refresh()


## the chart changed: count the notes by bar again
func refresh() -> void:
	if grid == null:
		return
	grid.sync()
	if grid.doc.revision == _rev:
		return
	_rev = grid.doc.revision
	_counts.resize(TkcPos.BAR_CAP)
	_counts.fill(0)
	for n in grid.doc.expanded():
		_counts[n.pos.x] += 1
	queue_redraw()
	layer.queue_redraw()


func set_view(first: float, rows: float) -> void:
	if first != view_first or rows != view_rows:
		view_first = first
		view_rows = rows
		layer.queue_redraw()


func set_playhead(t: float) -> void:
	playhead_t = t
	layer.queue_redraw()


func _x_of_t(t: float) -> float:
	return PAD + clampf(t / maxf(grid.audio_len, 0.001), 0.0, 1.0) * (size.x - PAD * 2.0)


func _draw() -> void:
	if grid == null:
		return
	var paper := Palette.PRINT_PAPER
	var band := Rect2(PAD, 9.0, size.x - PAD * 2.0, size.y - 18.0)
	draw_rect(band, Color(Palette.PRINT_PLATE))
	# the notes: a column for every bar, as tall as the notes in it are many to the quarter note
	var bars := PackedVector2Array()
	var last := mini(grid.bar_of_q(grid.q_of_t(grid.audio_len)) + 1, TkcPos.BAR_CAP - 1)
	for bar in range(1, last + 1):
		var c := _counts[bar]
		if c == 0:
			continue
		var x := _x_of_t(grid.t_of_q(grid.bar_q[bar]))
		var x1 := _x_of_t(grid.t_of_q(grid.bar_q[bar + 1]))
		var quarters := grid.bar_q[bar + 1] - grid.bar_q[bar]
		var h := clampf(float(c) / maxf(quarters, 1.0) / 3.0, 0.08, 1.0) * band.size.y
		draw_rect(Rect2(x, band.end.y - h, maxf(x1 - x - 0.5, 1.0), h), Color(paper, 0.55))
	# where each row starts
	for r in range(1, grid.nrows):
		var x := _x_of_t(grid.t_of_q(grid.row_q0(r)))
		bars.append(Vector2(x, band.position.y))
		bars.append(Vector2(x, band.position.y + 6.0))
	if not bars.is_empty():
		draw_multiline(bars, Color(paper, 0.7), 1.0)
	draw_rect(band, Color(paper, 0.25), false, 1.0)


func _paint(ci: MakerLayer) -> void:
	if grid == null:
		return
	var a := _x_of_t(grid.t_of_q(grid.row_q0(clampi(floori(view_first), 0, grid.nrows - 1))))
	var last_row := clampi(ceili(view_first + view_rows), 1, grid.nrows)
	var b := _x_of_t(grid.t_of_q(grid.row_q0(last_row))) if last_row < grid.nrows else size.x - PAD
	var win := Rect2(a, 5.0, maxf(b - a, 3.0), size.y - 10.0)
	ci.draw_rect(win, Color(hero, 0.16))
	ci.draw_rect(win, Color(hero, 0.9), false, 1.5)
	var px := _x_of_t(playhead_t)
	ci.draw_rect(Rect2(px - 1.0, 4.0, 2.0, size.y - 8.0), Palette.PRINT_PAPER)


func _gui_input(event: InputEvent) -> void:
	if grid == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var f := clampf((event.position.x - PAD) / (size.x - PAD * 2.0), 0.0, 1.0)
		seek.emit(f * grid.audio_len)
		accept_event()
