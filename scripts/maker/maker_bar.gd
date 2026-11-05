class_name MakerBar
extends Control
## The top bar: a paper slab with the song and the chart (name, kind, level), then the controls
## a mapper reaches for: BPM, offset, the snap, play / pause, playback speed, the clock, the
## metronome, tap tempo, "set bar 1 here", the save state, and on a third line the chart's files
## (the menu), a test play in the real player from the bar under the cursor, and its autoplay
## switch. It only draws what the screen tells it (`set_info`) and says what was clicked (`act`);
## the screen decides what that does.
## Retained: drawn when the info changes; the clock text is on its own layer, because it changes
## every frame while the song plays.

signal act(id: String, arg: int)  ## arg: +1 a left click or a step up, -1 a right click or a step down

const H := 110.0
const SLAB_W := 420.0
const SNAPS := TkcPos.SNAPS
const SPEEDS := [0.25, 0.5, 0.75, 1.0]
const LINE3 := 84.0  ## the third line's chips: the chart's files and a test play

var info := {}
var hover := ""
var clock_text := ""
var clock_sub := ""
var clock_layer: MakerLayer
var _hits: Array = []  ## [Rect2, id, arg]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clock_layer = MakerLayer.new()
	clock_layer.painter = _paint_clock
	add_child(clock_layer)


func set_info(d: Dictionary) -> void:
	if d != info:
		info = d
		queue_redraw()


## the time, and (smaller, right) the bar and beat it falls in
func set_clock(text: String, sub: String) -> void:
	if text != clock_text or sub != clock_sub:
		clock_text = text
		clock_sub = sub
		clock_layer.queue_redraw()


## where a control is, in this bar's coordinates (the screen puts its text editor on it)
func rect_of(id: String) -> Rect2:
	for h in _hits:
		if h[1] == id:
			return h[0]
	return Rect2()


func _paint_clock(ci: MakerLayer) -> void:
	UI.text(ci, clock_text, Vector2(10.0, ci.size.y * 0.5 + 6.0), 16, Palette.PRINT_PAPER, UI.NUM)
	UI.text(ci, clock_sub, Vector2(ci.size.x - 10.0, ci.size.y * 0.5 + 5.0), 12, Palette.PRINT_GREY, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw() -> void:
	if info.is_empty():
		return
	_hits.clear()
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var hero: Color = info.hero
	# 1. the slab: the song and the chart
	UI.fill(self, UI.cut_panel_pts(Rect2(0, 0, SLAB_W, H)), paper)
	UI.cut_text(self, info.title, 18.0, 32.0, SLAB_W - 70.0, 21, ink, UI.BOLD)
	var x := 18.0
	var nm: String = UI.fit(info.name, 150.0, 15, UI.BOLD)
	var nw := UI.tw(nm, 15, UI.BOLD)
	_text_hit("name", Rect2(x - 4, 46, nw + 8, 24), nm, x, 63.0, 15, ink, UI.BOLD)
	x += nw + 14.0
	var kind: String = str(info.kind).to_upper()
	var kw := UI.tw(kind, 11, UI.CAPS) + 18.0
	var kr := Rect2(x, 47, kw, 22)
	draw_rect(kr, hero)
	UI.text(self, kind, Vector2(x + kw / 2.0, 62.0), 11, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([kr, "kind", 0])
	x += kw + 12.0
	var lv := "LV %d" % info.level
	_text_hit("level", Rect2(x - 4, 46, UI.tw(lv, 15, UI.NUM) + 8, 24), lv, x, 63.0, 15, ink, UI.NUM)
	# 2. the controls: first line
	var cx := SLAB_W + 30.0
	cx = _block("bpm", "BPM", info.bpm, info.get("bpm_note", ""), cx, 20.0, 44.0)
	cx = _block("offset", "OFFSET", info.offset_ms, info.offset_smp, cx + 22.0, 20.0, 44.0)
	cx += 22.0
	UI.text(self, "SNAP  1/N", Vector2(cx, 20.0), 11, grey, UI.CAPS)
	var sx := cx
	for n in SNAPS:
		var sw := 30.0 if n < 10 else 36.0
		_chip("snap", n, Rect2(sx, 26.0, sw, 24.0), str(n), n == info.snap, hero)
		sx += sw + 4.0
	# 3. the save state, right
	var st: String = info.save_text
	var sc := hero if info.save_state == "dirty" else (Color("#ff6b5a") if info.save_state == "error" else grey)
	var stw := UI.tw(st, 12, UI.CAPS) + 32.0
	var sr := Rect2(size.x - stw - 18.0, 10.0, stw, 28.0)
	UI.fill(self, UI.plate_pts(sr, 6.0), Color(ink, 0.5))
	UI.outline(self, UI.plate_pts(sr, 6.0), Color(sc, 0.9 if hover == "save" else 0.6), 1.5)
	UI.text(self, st, Vector2(sr.position.x + stw / 2.0, sr.position.y + 19.0), 12, sc, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([sr, "save", 0])
	# 4. second line: play, speed, clock, metronome, tap, bar 1 here
	var y2 := 54.0
	var px := SLAB_W + 30.0
	var pr := Rect2(px, y2, 46.0, 24.0)
	draw_rect(pr, hero if info.playing else paper)
	if info.playing:  # a pause sign
		draw_rect(Rect2(pr.get_center() + Vector2(-5, -6), Vector2(4, 12)), ink)
		draw_rect(Rect2(pr.get_center() + Vector2(1, -6), Vector2(4, 12)), ink)
	else:
		UI.icon(self, "play", pr.get_center(), 14.0, ink)
	_hits.append([pr, "play", 0])
	px += 46.0 + 12.0
	for s in SPEEDS:
		var label := "%sx" % TkcDoc.fmt_decimal(s)
		_chip("speed", int(s * 100.0), Rect2(px, y2, 44.0, 24.0), label, is_equal_approx(s, info.speed), hero)
		px += 48.0
	px += 10.0
	var tr := Rect2(px, y2, 196.0, 24.0)
	draw_rect(tr, Color(ink, 0.55))
	draw_rect(tr, Color(paper, 0.22), false, 1.0)
	clock_layer.position = tr.position
	clock_layer.size = tr.size
	px += 196.0 + 12.0
	px = _toggle("metro", "METRO", px, y2, info.metro, hero)
	px = _toggle("tap", "TAP", px, y2, info.tap_count > 0, hero)
	px = _toggle("bar1", "SET BAR 1 HERE", px, y2, false, hero)
	# 5. third line: the chart's files (the menu), a test play, and whether it plays itself
	var mx := SLAB_W + 30.0
	mx = _toggle("menu", "MENU", mx, LINE3, false, hero)
	mx = _toggle("test", "TEST PLAY", mx, LINE3, false, hero)
	mx = _toggle("auto", "AUTOPLAY", mx, LINE3, info.get("auto", false), hero)
	UI.text(self, UI.fit(str(info.get("test_hint", "")), size.x - mx - 18.0, 10, UI.CAPS),
		Vector2(mx + 4.0, LINE3 + 16.0), 10, grey, UI.CAPS)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover != "" else Control.CURSOR_ARROW


## a label and a value (clickable to type a new one), `note` small beside it; returns the x after
func _block(id: String, label: String, value: String, note: String, x: float, ylab: float, yval: float) -> float:
	UI.text(self, label, Vector2(x, ylab), 11, Palette.PRINT_GREY, UI.CAPS)
	var vw := UI.tw(value, 20, UI.NUM)
	var col := Palette.PRINT_PAPER
	_text_hit(id, Rect2(x - 4, yval - 20.0, vw + 8, 28), value, x, yval, 20, col, UI.NUM)
	var end := x + vw
	if note != "":
		UI.text(self, note, Vector2(end + 8.0, yval), 12, Palette.PRINT_GREY)
		end += 8.0 + UI.tw(note, 12)
	return end


func _text_hit(id: String, r: Rect2, text: String, x: float, y: float, size: int, col: Color, face: int) -> void:
	if hover == id:
		draw_line(Vector2(r.position.x + 4, y + 4), Vector2(r.end.x - 4, y + 4), col, 1.0)
	UI.text(self, text, Vector2(x, y), size, col, face)
	_hits.append([r, id, 0])


func _chip(id: String, arg: int, r: Rect2, label: String, on: bool, hero: Color) -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var lit := hover == id and _hover_arg == arg
	if on:
		draw_rect(r, hero)
	else:
		draw_rect(r, Color(paper, 0.16 if lit else 0.08))
		draw_rect(r, Color(paper, 0.45 if lit else 0.22), false, 1.0)
	UI.text(self, label, Vector2(r.get_center().x, r.position.y + 16.0), 12, ink if on else paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([r, id, arg])


func _toggle(id: String, label: String, x: float, y: float, on: bool, hero: Color) -> float:
	var w := UI.tw(label, 11, UI.CAPS) + 22.0
	_chip_caps(id, Rect2(x, y, w, 24.0), label, on, hero)
	return x + w + 8.0


func _chip_caps(id: String, r: Rect2, label: String, on: bool, hero: Color) -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var lit := hover == id
	if on:
		draw_rect(r, hero)
	else:
		draw_rect(r, Color(paper, 0.16 if lit else 0.08))
		draw_rect(r, Color(paper, 0.45 if lit else 0.22), false, 1.0)
	UI.text(self, label, Vector2(r.get_center().x, r.position.y + 16.0), 11, ink if on else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([r, id, 0])


var _hover_arg := 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _hit_at(event.position)
		var id: String = h[1] if not h.is_empty() else ""
		var arg: int = h[2] if not h.is_empty() else 0
		if id != hover or arg != _hover_arg:
			hover = id
			_hover_arg = arg
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var h := _hit_at(event.position)
		if h.is_empty():
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				act.emit(h[1], h[2] if h[2] != 0 else 1)
			MOUSE_BUTTON_RIGHT:
				act.emit(h[1], h[2] if h[2] != 0 else -1)
			MOUSE_BUTTON_WHEEL_UP:
				act.emit(h[1], h[2] if h[2] != 0 else 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				act.emit(h[1], h[2] if h[2] != 0 else -1)
		accept_event()


func _hit_at(p: Vector2) -> Array:
	for h in _hits:
		if h[0].has_point(p):
			return h
	return []


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hover != "":
		hover = ""
		queue_redraw()
