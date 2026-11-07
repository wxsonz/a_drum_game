class_name VolumeOverlay
extends CanvasLayer
## The volume knobs, as osu!lazer has them: turn the mouse wheel anywhere the screen under the pointer
## doesn't use it, and three knobs come up at the right edge: master, song and effects (every hit and
## skin sound). The wheel turns master, or the knob under the pointer. They fade out a moment after
## the last turn (not while the pointer is on them). Shift: steps of 1 instead of 5.
##
## Who gets the wheel: `wheel_free` (main.gd) says, for where the pointer is now, whether the screen
## there leaves the wheel alone; if it does, the turn is a volume turn and nobody else sees it.

const KNOBS := [["vol_master", "MASTER"], ["vol_song", "SONG"], ["vol_drum", "EFFECTS"]]
const STEP := 5
const SHOW_S := 1.4  ## how long the knobs stay after the last turn
const FADE_S := 0.25
const R_BIG := 46.0  ## master's radius; the other two are smaller
const R_SMALL := 34.0
const W := 150.0  ## the plate's width, at the right edge

var wheel_free := Callable()  ## () -> bool: the screen under the pointer leaves the wheel alone
var _view: Control
var _shown_at := -100.0
var _focus := 0  ## the knob the wheel turns: 0 master, 1 song, 2 effects
var _flash := [-100.0, -100.0, -100.0]  ## when each knob last turned
var _rects: Array = []  ## each knob's circle, in view px, from the last draw
var _accum := 0.0  ## touchpad fractions not yet a whole step


func _ready() -> void:
	layer = 90  # over every page, under nothing that matters (no modal dialogs are drawn on layers)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_knobs)
	add_child(_view)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _alpha() -> float:
	var t := _now() - _shown_at
	if t < SHOW_S:
		return 1.0
	return clampf(1.0 - (t - SHOW_S) / FADE_S, 0.0, 1.0)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]):
		return
	var on_knobs := _alpha() > 0.0 and _over_plate()
	if not on_knobs and (not wheel_free.is_valid() or not wheel_free.call()):
		return
	get_viewport().set_input_as_handled()
	var h := _hovered()
	_focus = h if h >= 0 else 0
	_accum += (event.factor if event.factor > 0.0 else 1.0) * (1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
	var notches := int(_accum)
	_accum -= notches
	if _alpha() < 0.5 and notches == 0:
		notches = 1 if _accum > 0.0 else -1  # the first touch shows the knobs and turns them a step
		_accum = 0.0
	if notches != 0:
		var key: String = KNOBS[_focus][0]
		var step := 1 if event.shift_pressed else STEP
		Settings.set_v(key, clampi(int(Settings.get_v(key)) + notches * step, 0, 100))
		_flash[_focus] = _now()
	_shown_at = _now()


func _process(_delta: float) -> void:
	if _alpha() > 0.0 and _over_plate():  # the pointer on the knobs keeps them up (never brings them up)
		_shown_at = _now()
	if _alpha() > 0.0 or _view.visible:
		_view.visible = _alpha() > 0.0
		if Settings.render_due:
			_view.queue_redraw()


func _plate() -> Rect2:
	var vs := _view.size
	return Rect2(vs.x - W - 24.0, vs.y / 2.0 - 215.0, W, 430.0)


func _over_plate() -> bool:
	return _plate().grow(12.0).has_point(_view.get_local_mouse_position())


func _hovered() -> int:
	var m := _view.get_local_mouse_position()
	for i in _rects.size():
		var c: Array = _rects[i]
		if m.distance_to(c[0]) <= c[1] + 8.0:
			return i
	return -1


func _draw_knobs() -> void:
	var a := _alpha()
	if a <= 0.0:
		return
	var ink: Color = Palette.PRINT_INK
	var paper: Color = Palette.PRINT_PAPER
	var grey: Color = Palette.PRINT_GREY
	var accent: Color = Palette.accent
	var p := _plate()
	var slide := (1.0 - a) * 30.0  # comes in from the edge
	p.position.x += slide
	var pts := UI.slab_pts(p.position.x, p.position.y, p.end.x, p.end.y, 14.0)
	UI.fill(_view, pts, Color(ink, 0.92 * a))
	UI.outline(_view, pts, Color(paper, 0.16 * a))
	UI.text(_view, "VOLUME", Vector2(p.position.x + p.size.x / 2.0, p.position.y + 26.0), UI.LABEL, Color(grey, a), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_rects.clear()
	var ys := [p.position.y + 106.0, p.position.y + 242.0, p.position.y + 352.0]
	var hov := _hovered()
	for i in KNOBS.size():
		var r: float = R_BIG if i == 0 else R_SMALL
		var c := Vector2(p.position.x + p.size.x / 2.0, ys[i])
		_rects.append([c, r])
		var v := int(Settings.get_v(KNOBS[i][0]))
		var lit: bool = i == hov or (hov < 0 and i == _focus)
		var flash := clampf(1.0 - (_now() - _flash[i]) / 0.5, 0.0, 1.0)
		var col: Color = accent.lerp(paper, 0.0 if lit else 0.55)
		# the track (from 7 o'clock round to 5), then the filled part
		var a0 := deg_to_rad(135.0)
		var sweep := deg_to_rad(270.0)
		_view.draw_arc(c, r, a0, a0 + sweep, 48, Color(paper, 0.14 * a), 6.0, true)
		if v > 0:
			_view.draw_arc(c, r, a0, a0 + sweep * v / 100.0, 48, Color(col, a), 6.0 + 2.0 * flash, true)
		var size := 30 if i == 0 else 22
		UI.text(_view, str(v), c + Vector2(0.0, size * 0.36), size, Color(paper, a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(_view, KNOBS[i][1], c + Vector2(0.0, r + 20.0), UI.LABEL, Color(paper if lit else grey, a), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
