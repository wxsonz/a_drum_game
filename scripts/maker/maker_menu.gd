class_name MakerMenu
extends Control
## A list the maker opens from its top bar, drawn in the song browser's menu style: a dark slanted
## plate on its own shadow, a paper line for the row under the mouse or the arrow keys with ink on
## it, and the row in use marked with a check. Two kinds of list:
##
##   open_list(anchor, "EXPORT", [{id, label, sub, on?}], hero)   a menu: says `picked(id)`
##   open_read(anchor, "EXPORTED", ["line", "line"], hero)        what happened: Esc closes it
##
## The plate drops from `anchor` (the button that opened it), as the browser's filters do. It takes
## the screen's clicks while it is open: a click on a row picks it, a click anywhere else closes it.
## Nothing here runs an action: the screen decides what a pick means.

signal picked(id: String)  ## a row was chosen (open_list only)
signal closed  ## Esc, or a click outside the plate

const ROW_H := 28.0
const LINE_H := 20.0
const PICK_W := 440.0  ## the plate's narrowest width, a menu of rows
const READ_W := 640.0  ## ... and one of lines to read
const HEAD_H := 34.0

var title := ""
var rows: Array = []  ## pickable: [{id, label, sub, on}]; read: [String]
var pickable := true
var hero := Color.WHITE
var sel := 0
var top := 0
var anchor := Rect2()
var _hits: Array = []  ## [Rect2, row index]
var _hover := -1
var _lines: Array = []  ## read: the wrapped lines, one drawn string each
var _rect := Rect2()
var _shown := 0  ## rows that fit


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func open_list(at: Rect2, t: String, rws: Array, color: Color) -> void:
	pickable = true
	rows = rws
	_lines = []
	_begin(at, t, color)


func open_read(at: Rect2, t: String, lines: Array, color: Color) -> void:
	pickable = false
	rows = lines
	_begin(at, t, color)


func _begin(at: Rect2, t: String, color: Color) -> void:
	title = t
	hero = color
	anchor = at
	sel = 0
	top = 0
	_hover = -1
	visible = true
	_place()
	queue_redraw()


## the plate's size and where it sits: from the anchor's left edge, under it, on the screen
func _place() -> void:
	var w := PICK_W if pickable else READ_W
	for r in rows:
		if pickable:
			w = maxf(w, UI.tw(str(r.label), UI.SMALL + 1) + UI.tw(str(r.get("sub", "")), UI.SMALL) + 100.0)
	if not pickable:
		_lines.clear()
		for line in rows:
			for piece in UI.wrap(str(line), w - 40.0, UI.SMALL):
				_lines.append(piece)
	_shown = _lines.size() if not pickable else rows.size()
	var h := HEAD_H + float(_shown) * (LINE_H if not pickable else ROW_H) + 12.0
	if not pickable:
		h += 22.0  # the "Esc closes" line
	w = minf(w, maxf(size.x - 24.0, 200.0))
	var x := clampf(anchor.position.x, 8.0, maxf(8.0, size.x - w - 8.0))
	var y := anchor.end.y + 4.0
	if y + h > size.y - 8.0:
		y = maxf(8.0, anchor.position.y - h - 4.0)
	_rect = Rect2(x, y, w, minf(h, size.y - 16.0))


## the row (or read line) at a point, -1 for none
func _row_at(p: Vector2) -> int:
	for h in _hits:
		if (h[0] as Rect2).has_point(p):
			return h[1]
	return -1


func _hits_now() -> void:
	_hits.clear()
	var y := _rect.position.y + HEAD_H + 6.0
	var n: int = _lines.size() if not pickable else rows.size()
	var rh := LINE_H if not pickable else ROW_H
	for i in range(top, n):
		var r := Rect2(_rect.position.x + 10.0, y + float(i - top) * rh, _rect.size.x - 18.0, rh)
		if r.end.y > _rect.end.y - 4.0:
			break
		_hits.append([r, i])


# ---------- keys and clicks ----------

## True when the key was used
func key(event: InputEventKey) -> bool:
	var n: int = _lines.size() if not pickable else rows.size()
	match event.keycode:
		KEY_ESCAPE:
			_close()
			return true
		KEY_UP:
			if pickable and n > 0:
				_move(-1)
			else:
				top = maxi(0, top - 1)
				queue_redraw()
			return true
		KEY_DOWN:
			if pickable and n > 0:
				_move(1)
			else:
				top = mini(maxi(0, n - 1), top + 1)
				queue_redraw()
			return true
		KEY_PAGEUP:
			top = maxi(0, top - 5)
			queue_redraw()
			return true
		KEY_PAGEDOWN:
			top = mini(maxi(0, n - 1), top + 5)
			queue_redraw()
			return true
		KEY_ENTER, KEY_KP_ENTER:
			if pickable and n > 0:
				_pick(sel)
			return true
	return true  # a menu on screen takes every key: nothing else acts under it


func _move(d: int) -> void:
	sel = posmod(sel + d, rows.size())
	if sel < top:
		top = sel
	var fit := maxi(1, _fits())
	if sel >= top + fit:
		top = sel - fit + 1
	queue_redraw()


## how many rows the plate's height holds
func _fits() -> int:
	var rh := LINE_H if not pickable else ROW_H
	return maxi(1, int((_rect.size.y - HEAD_H - 12.0) / rh))


func _pick(i: int) -> void:
	if not pickable or i < 0 or i >= rows.size():
		return
	var id := str(rows[i].id)
	_close()
	picked.emit(id)


func _close() -> void:
	visible = false
	_hits.clear()
	closed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if pickable:
			var h := _row_at(event.position)
			if h != _hover:
				_hover = h
				if h >= 0:
					sel = h
				queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				top = maxi(0, top - 1)
				queue_redraw()
				accept_event()
				return
			MOUSE_BUTTON_WHEEL_DOWN:
				top = top + 1
				queue_redraw()
				accept_event()
				return
			MOUSE_BUTTON_LEFT:
				if _rect.has_point(event.position) and pickable:
					var h := _row_at(event.position)
					if h >= 0:
						_pick(h)
						accept_event()
						return
				_close()
				accept_event()
		return
	accept_event()  # nothing under a menu gets a click


# ---------- drawing ----------

func _draw() -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var stock := Palette.PRINT_STOCK
	var grey := Palette.PRINT_GREY
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.34))
	_hits_now()
	var body := UI.slab_pts(_rect.position.x, _rect.position.y, _rect.end.x, _rect.end.y, 8.0)
	UI.fill(self, UI.moved(body, Vector2(6.0, 7.0)), Color(0, 0, 0, 0.5))
	UI.fill(self, body, Color(Palette.plate, 0.98))
	UI.outline(self, body, Color(paper, 0.22), 1.0)
	UI.text(self, title, _rect.position + Vector2(16.0, 23.0), 12, Color(paper, 0.62), UI.CAPS)
	var n: int = _lines.size() if not pickable else rows.size()
	if not pickable:
		var y := _rect.position.y + HEAD_H + 6.0 + LINE_H - 5.0
		for i in range(top, n):
			if y > _rect.end.y - 26.0:
				break
			UI.text(self, str(_lines[i]), Vector2(_rect.position.x + 16.0, y), UI.SMALL, paper)
			y += LINE_H
		UI.text(self, "ESC CLOSES", Vector2(_rect.end.x - 16.0, _rect.end.y - 12.0), 10, Color(grey, 0.9),
			UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	for h in _hits:
		var i: int = h[1]
		var row: Rect2 = h[0]
		var it: Dictionary = rows[i]
		var hot: bool = i == sel
		if hot:
			UI.fill(self, UI.slab_pts(row.position.x, row.position.y, row.end.x, row.end.y, 5.0), stock)
		if it.get("on", false):
			UI.icon(self, "check", row.position + Vector2(16, 14), 11.0, Color(ink if hot else paper))
		var fg := ink if hot else paper
		UI.text(self, UI.fit(str(it.label), row.size.x - 120.0, UI.SMALL), row.position + Vector2(30, 19), UI.SMALL, fg)
		var sub := str(it.get("sub", ""))
		if sub != "":
			UI.text(self, sub, Vector2(row.end.x - 12.0, row.position.y + 19.0), UI.SMALL, Color(fg, 0.62),
				UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	if n > _fits():
		UI.text(self, "%d / %d" % [sel + 1, n], Vector2(_rect.end.x - 16.0, _rect.position.y + 23.0), 10,
			Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
