class_name MakerDialog
extends Control
## A question in the middle of the screen with a few answers, drawn as a slab of paper on a dimmed
## screen: "Unsaved changes" with Save / Discard / Keep editing. Keys: each answer has one; Esc
## is the last answer (the way out). It covers the screen while it is open, so nothing under it
## is clicked.

signal chosen(id: String)

var title := ""
var lines: Array = []
var answers: Array = []  ## [[id, label, key code], ...]; the last is what Esc says
var hero := Color.WHITE
var _hits: Array = []
var _hover := -1


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func ask(t: String, l: Array, a: Array, c: Color) -> void:
	title = t
	lines = l
	answers = a
	hero = c
	_hover = -1
	visible = true
	queue_redraw()


## True when the key was an answer
func key(event: InputEventKey) -> bool:
	if event.keycode == KEY_ESCAPE:
		_pick(answers.size() - 1)
		return true
	for i in answers.size():
		if event.keycode == answers[i][2]:
			_pick(i)
			return true
	return true  # everything else is swallowed while the question is open


func _pick(i: int) -> void:
	visible = false
	chosen.emit(answers[i][0])


func _draw() -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.62))
	var w := 520.0
	var h := 64.0 + lines.size() * 24.0 + 70.0
	var r := Rect2((size - Vector2(w, h)) / 2.0, Vector2(w, h))
	UI.fill(self, UI.moved(UI.cut_panel_pts(r), Vector2(10, 9)), Color(0, 0, 0, 0.5))
	UI.fill(self, UI.cut_panel_pts(r), paper)
	UI.text(self, title, r.position + Vector2(28, 44), 24, ink, UI.BOLD)
	var y := r.position.y + 80.0
	for l in lines:
		UI.text(self, l, Vector2(r.position.x + 28, y), UI.SMALL + 1, Color(ink, 0.8))
		y += 24.0
	_hits.clear()
	var x := r.position.x + 28.0
	for i in answers.size():
		var label: String = answers[i][1]
		var bw := UI.tw(label, 12, UI.CAPS) + 34.0
		var br := Rect2(x, r.end.y - 52.0, bw, 30.0)
		var first := i == 0
		draw_rect(br, hero if first else Color(ink, 0.12 if i == _hover else 0.06))
		if not first:
			draw_rect(br, Color(ink, 0.5), false, 1.0)
		UI.text(self, label, Vector2(br.get_center().x, br.position.y + 20.0), 12, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append(br)
		x += bw + 10.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := -1
		for i in _hits.size():
			if _hits[i].has_point(event.position):
				h = i
		if h != _hover:
			_hover = h
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in _hits.size():
			if _hits[i].has_point(event.position):
				_pick(i)
	accept_event()
